///|
priv struct StreamRead {
  burst_length : @wire.Signal?
  arvalid : @wire.Signal
  address : @wire.Signal
  rready : @wire.Signal
  bad_axi : @wire.Signal
  valid : @wire.Signal
  fault : @wire.Signal
  last : @wire.Signal
  done : @wire.Signal
  words : Array[@wire.Signal]
}

///|
/// Issue same-ID reads with up to sixteen outstanding. At 1024 bits a
/// 512-byte burst takes four beats. A 32 KiB group issues 64 such bursts.
/// Each burst fits one 4 KiB page. An elastic register delivers ordered beats.
fn stream_read(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  start : @wire.Signal,
  active : @wire.Signal,
  running : @wire.Signal,
  address : @wire.Signal,
  batch : @wire.Signal,
  stride : @wire.Signal,
  healthy : @wire.Signal,
  ready : @wire.Signal,
  arready : @wire.Signal,
  rvalid : @wire.Signal,
  rresp : @wire.Signal,
  rlast : @wire.Signal,
  read_words : Array[@wire.Signal],
  deep_batch~ : Bool = false,
  strided_rows~ : Bool = false,
  group64~ : @wire.Signal? = None,
  slice1k~ : @wire.Signal? = None,
  prefetch~ : @wire.Signal? = None,
  e14~ : @wire.Signal? = None,
  e13~ : @wire.Signal? = None,
  adaptive~ : @wire.Signal? = None,
  adaptive_half~ : @wire.Signal? = None,
  metadata_prefetch~ : @wire.Signal? = None,
  capture~ : @wire.Signal? = None,
) -> StreamRead raise {
  fn reg(w : Int32) -> @wire.RegisterHandle raise {
    b.register_state_in(
      d,
      if w == 1 {
        @wire.bits(1)
      } else {
        @wire.uint(w)
      },
      reset~,
    )
  }
  let beats_per_row = 32 / read_words.length()
  let last_beat = (beats_per_row - 1).to_uint64()
  let row_bits = if prefetch is Some(_) {
    10
  } else if deep_batch {
    7
  } else {
    5
  }
  let packet_bits = if prefetch is Some(_) {
    12
  } else if deep_batch {
    8
  } else {
    6
  }
  // Only an idle stream may capture unchecked private payload. Keep the
  // previously published address/mode intact until all old reads drain,
  // including a stalled AR after the caller consumed fault replies.
  // The same empty-stream event initializes private bookkeeping. Only the
  // separately checked start below may set pending and publish ARVALID.
  let early_owner = if capture is Some(_) {
    Some((reg(1), reg(row_bits), reg(row_bits)))
  } else {
    None
  }
  let payload_start = match (capture, early_owner) {
    (Some(take), Some((pending, issued, completed))) =>
      both(b, [
        take,
        b.bit_not(pending.value()),
        b.equal(issued.value(), completed.value()),
      ])
    _ => start
  }
  let long = if read_words.length() == 32 {
    let flag = reg(1)
    update(b, flag, payload_start, b.bit_and(batch, b.slice(stride, 30, 30)))
    Some(flag.value())
  } else {
    None
  }
  let spaced = if strided_rows {
    Some(b.bit_or(eq(b, stride, 0xe0001000UL), eq(b, stride, 0xe0001800UL)))
  } else {
    None
  }
  let group32 = if deep_batch {
    let contiguous = eq(b, stride, 0xe0000200UL)
    Some(
      if spaced is Some(wider) {
        b.bit_or(contiguous, wider)
      } else {
        contiguous
      },
    )
  } else {
    None
  }
  let group32 = if group64 is Some(g) {
    Some(b.bit_or(g, group32.unwrap()))
  } else {
    group32
  }
  let pending = match early_owner {
    Some((pending, _, _)) => pending
    None => reg(1)
  }
  let ar_address = reg(32)
  let row_stride = reg(32)
  let rows = reg(row_bits)
  let issued = match early_owner {
    Some((_, issued, _)) => issued
    None => reg(row_bits)
  }
  let completed = match early_owner {
    Some((_, _, completed)) => completed
    None => reg(row_bits)
  }
  let wide_row = if slice1k is Some(w) {
    let flag = reg(1)
    update(b, flag, payload_start, w)
    Some(flag.value())
  } else {
    None
  }
  let e13_mode = if e13 is Some(selected) {
    let mode = reg(1)
    update(b, mode, payload_start, selected)
    Some(mode.value())
  } else {
    None
  }
  // Metadata requests precede payload requests and retain independent AXI
  // ownership. Registered lookup cursors keep format/ARLEN stable under stall.
  let metadata = if adaptive is Some(selected) {
    let mode = reg(1)
    update(b, mode, payload_start, selected)
    let map = adaptive_metadata(
      b,
      d,
      reset,
      b.bit_and(start, selected),
      running,
      healthy,
      address,
      prefetch.unwrap(),
      issued.value(),
      completed.value(),
      arready,
      rvalid,
      rresp,
      rlast,
      read_words,
      prefetch=metadata_prefetch,
      half=adaptive_half,
    )
    let ar_format = reg(8)
    let return_format = reg(8)
    let ar_index = reg(row_bits)
    let return_index = reg(row_bits)
    let formats_valid = reg(1)
    let capture_format = both(b, [mode.value(), map.ready])
    update(b, ar_format, capture_format, map.issue_format)
    update(b, return_format, capture_format, map.return_format)
    update(b, ar_index, capture_format, issued.value())
    update(b, return_index, capture_format, completed.value())
    b.connect_next(
      formats_valid,
      b.mux(
        payload_start,
        n(b, 1, 0UL),
        b.bit_or(formats_valid.value(), capture_format),
      ),
    )
    let issue_ready = both(b, [
      formats_valid.value(),
      b.equal(ar_index.value(), issued.value()),
    ])
    let return_ready = both(b, [
      formats_valid.value(),
      b.equal(return_index.value(), completed.value()),
    ])
    let bad = both(b, [
      mode.value(),
      issue_ready,
      b.less_than(issued.value(), rows.value()),
      adaptive_metadata_bad(b, ar_format.value()),
    ])
    Some(
      (
        mode.value(),
        map,
        ar_format.value(),
        return_format.value(),
        issue_ready,
        return_ready,
        bad,
        formats_valid.value(),
      ),
    )
  } else {
    None
  }
  let beat_bits = if e13 is Some(_) {
    4
  } else if wide_row is Some(_) {
    3
  } else {
    2
  }
  let beat = reg(beat_bits)
  let stopped = reg(2)
  let held = reg(1)
  let held_fault = reg(2)
  let delivered = reg(packet_bits)
  let final_packet = reg(packet_bits)
  let valid = both(b, [active, running, held.value()])
  let consume = b.bit_and(valid, ready)
  let last = b.equal(delivered.value(), final_packet.value())
  let done = b.bit_and(consume, last)
  let room = both(b, [
    active,
    b.bit_or(b.bit_not(held.value()), ready),
    b.bit_not(done),
  ])
  let outstanding = b.not_equal(issued.value(), completed.value())
  let failed = b.bit_not(eq(b, stopped.value(), 0UL))
  let decoded = if e14 is Some(selected) {
    let mode = reg(1)
    update(b, mode, payload_start, selected)
    let live = both(b, [active, running, mode.value(), b.bit_not(failed)])
    let original = e14_stream(
      b,
      d,
      reset,
      b.bit_or(payload_start, failed),
      if e13_mode is Some(paired) {
        b.bit_and(live, b.bit_not(paired))
      } else {
        live
      },
      both(b, [rvalid, outstanding]),
      rlast,
      read_words,
      room,
    )
    let decoded = if e13_mode is Some(paired) {
      let s = if metadata is Some((mode, _, _, format, _, format_ready, _, _)) {
        // E13 is the adaptive code with width=13 and exponent base=96.
        // One local phase/holding pipeline therefore serves both encodings.
        // Sharing removes a second wide output bank and its mode-select mux;
        // it does not change packet order, rounding, latency, or throughput.
        let selected_ready = b.bit_or(b.bit_not(mode), format_ready)
        let a = adaptive_stream(
          b,
          d,
          reset,
          b.bit_or(payload_start, failed),
          b.bit_and(live, paired),
          b.mux(mode, format, n(b, 8, 0x50UL)),
          both(b, [rvalid, outstanding, selected_ready]),
          rlast,
          read_words,
          room,
        )
        E14Stream::{
          ready: b.bit_and(a.decoded.ready, selected_ready),
          valid: a.decoded.valid,
          last: a.decoded.last,
          bad_last: b.bit_or(a.decoded.bad_last, a.bad_format),
          words: a.decoded.words,
        }
      } else {
        e13_stream(
          b,
          d,
          reset,
          b.bit_or(payload_start, failed),
          b.bit_and(live, paired),
          both(b, [rvalid, outstanding]),
          rlast,
          read_words,
          room,
        )
      }
      E14Stream::{
        ready: b.mux(paired, s.ready, original.ready),
        valid: b.mux(paired, s.valid, original.valid),
        last: b.mux(paired, s.last, original.last),
        bad_last: b.mux(paired, s.bad_last, original.bad_last),
        words: Array::makei(32, i => {
          b.mux(paired, s.words[i], original.words[i])
        }),
      }
    } else {
      original
    }
    Some((mode.value(), decoded))
  } else {
    None
  }
  // Drain already addressed reads on a fault. A previously stalled AR stays
  // valid until handshake, even if the source has consumed all fault replies.
  let rready = both(b, [running, outstanding, b.bit_or(room, failed)])
  let rready = if decoded is Some((selected, s)) {
    b.mux(
      selected,
      both(b, [running, outstanding, b.bit_or(s.ready, failed)]),
      rready,
    )
  } else {
    rready
  }
  let physical_receive = b.bit_and(rready, rvalid)
  let receive = if decoded is Some((selected, s)) {
    b.mux(selected, b.bit_and(s.valid, room), physical_receive)
  } else {
    physical_receive
  }
  let read_words = if decoded is Some((selected, s)) {
    Array::makei(read_words.length(), i => {
      b.mux(selected, s.words[i], read_words[i])
    })
  } else {
    read_words
  }
  let bad_axi = both(b, [
    physical_receive,
    any(b, [
      b.bit_not(eq(b, rresp, 0UL)),
      b.bit_xor(
        rlast,
        if long is Some(flag) {
          b.bit_or(
            b.bit_not(flag),
            if wide_row is Some(w) {
              b.mux(
                w,
                eq(b, beat.value(), 7UL),
                eq(b, b.slice(beat.value(), 1, 0), 3UL),
              )
            } else {
              eq(b, beat.value(), 3UL)
            },
          )
        } else {
          eq(b, beat.value(), last_beat)
        },
      ),
    ]),
  ])
  let bad_axi = if decoded is Some((selected, s)) {
    b.mux(
      selected,
      any(b, [
        s.bad_last,
        b.bit_and(physical_receive, b.bit_not(eq(b, rresp, 0UL))),
        b.bit_and(
          receive,
          b.bit_xor(
            s.last,
            if e13_mode is Some(paired) {
              b.mux(paired, eq(b, beat.value(), 15UL), eq(b, beat.value(), 7UL))
            } else {
              eq(b, beat.value(), 7UL)
            },
          ),
        ),
      ]),
      bad_axi,
    )
  } else {
    bad_axi
  }
  // Credit belongs to the physical response, not to the next metadata lookup.
  // A correctly framed final R beat still completes its transaction when a
  // same-edge map/health fault stops the stream. Retain ownership only when
  // this response itself is malformed or the stream was already poisoned.
  let physical_bad_axi = bad_axi
  let bad_axi = if metadata is Some((mode, map, _, _, _, _, bad, _)) {
    any(b, [bad_axi, bad, b.bit_and(mode, map.failed)])
  } else {
    bad_axi
  }
  let fault_now = b.mux(
    failed,
    stopped.value(),
    b.mux(
      b.bit_not(healthy),
      n(b, 2, 2UL),
      b.mux(bad_axi, n(b, 2, 3UL), n(b, 2, 0UL)),
    ),
  )
  let stop = b.bit_not(eq(b, fault_now, 0UL))
  let arvalid = b.bit_and(running, pending.value())
  // Across a 32 KiB group keep at most sixteen AXI read transactions
  // outstanding. Credit can only increase while ARVALID is stalled.
  let arvalid = if deep_batch {
    b.bit_and(
      arvalid,
      b.less_than(
        b.sub(issued.value(), completed.value()),
        n(b, row_bits, 16UL),
      ),
    )
  } else {
    arvalid
  }
  let arvalid = if metadata is Some((mode, _, _, _, format_ready, _, bad, _)) {
    b.bit_and(
      arvalid,
      b.bit_or(b.bit_not(mode), both(b, [format_ready, b.bit_not(bad)])),
    )
  } else {
    arvalid
  }
  let issue = b.bit_and(arvalid, arready)
  let new_count = b.add(issued.value(), n(b, row_bits, 1UL))
  b.connect_next(
    pending,
    b.mux(
      start,
      n(b, 1, 1UL),
      if metadata is Some((mode, map, _, _, _, _, bad, formats_valid)) {
        b.mux(
          both(b, [
            mode,
            b.bit_or(bad, b.bit_and(map.failed, b.bit_not(formats_valid))),
          ]),
          n(b, 1, 0UL),
          b.mux(
            issue,
            both(b, [b.less_than(new_count, rows.value()), b.bit_not(stop)]),
            pending.value(),
          ),
        )
      } else {
        b.mux(
          issue,
          both(b, [b.less_than(new_count, rows.value()), b.bit_not(stop)]),
          pending.value(),
        )
      },
    ),
  )
  // After the fourth 512-byte burst advance to the next physical row.
  // Both the issue index and current address stay stable under AR stalls.
  let step = if spaced is Some(wider) {
    let striped = reg(1)
    update(b, striped, payload_start, wider)
    b.mux(
      b.bit_and(
        striped.value(),
        b.bit_not(eq(b, b.slice(issued.value(), 1, 0), 3UL)),
      ),
      n(b, 32, 512UL),
      row_stride.value(),
    )
  } else {
    row_stride.value()
  }
  let step = if e13_mode is Some(paired) {
    b.mux(paired, n(b, 32, 2048UL), step)
  } else {
    step
  }
  b.connect_next(
    ar_address,
    b.mux(
      payload_start,
      address,
      b.mux(issue, b.add(ar_address.value(), step), ar_address.value()),
    ),
  )
  update(
    b,
    row_stride,
    payload_start,
    {
      let encoded = b.zero_extend(
        u(
          b,
          b.slice(stride, if read_words.length() == 32 { 29 } else { 30 }, 0),
        ),
        32,
      )
      if group32 is Some(g) {
        let delta = if strided_rows {
          b.mux(
            eq(b, stride, 0xe0001000UL),
            n(b, 32, 2560UL),
            b.mux(
              eq(b, stride, 0xe0001800UL),
              n(b, 32, 4608UL),
              n(b, 32, 512UL),
            ),
          )
        } else {
          n(b, 32, 512UL)
        }
        let delta = if group64 is Some(tag) {
          b.mux(tag, b.zero_extend(u(b, b.slice(stride, 12, 0)), 32), delta)
        } else {
          delta
        }
        b.mux(g, delta, encoded)
      } else {
        encoded
      }
    },
  )
  let row_count = b.mux(
    batch,
    if group32 is Some(g) {
      b.mux(
        g,
        if slice1k is Some(w) {
          let count = if prefetch is Some(early) {
            b.mux(
              early,
              if adaptive_half is Some(half) {
                b.mux(half, n(b, row_bits, 256UL), n(b, row_bits, 512UL))
              } else {
                n(b, row_bits, 512UL)
              },
              n(b, row_bits, 32UL),
            )
          } else {
            n(b, row_bits, 32UL)
          }
          b.mux(w, count, n(b, row_bits, 64UL))
        } else {
          n(b, row_bits, 64UL)
        },
        n(b, row_bits, 16UL),
      )
    } else {
      n(b, row_bits, 16UL)
    },
    n(b, row_bits, 1UL),
  )
  update(
    b,
    rows,
    payload_start,
    if e13 is Some(selected) {
      b.mux(
        selected,
        b.zero_extend(u(b, b.slice(row_count, row_bits - 1, 1)), row_bits),
        row_count,
      )
    } else {
      row_count
    },
  )
  b.connect_next(
    issued,
    b.mux(
      payload_start,
      n(b, row_bits, 0UL),
      b.mux(issue, new_count, issued.value()),
    ),
  )
  b.connect_next(
    completed,
    b.mux(
      payload_start,
      n(b, row_bits, 0UL),
      b.mux(
        if decoded is Some((selected, _)) {
          // Framing is no longer trustworthy after poison. Do not mint new
          // read credits from malformed RLAST beats while draining to reset.
          both(b, [
            physical_receive,
            rlast,
            b.bit_not(b.bit_and(selected, b.bit_or(physical_bad_axi, failed))),
          ])
        } else {
          b.bit_and(physical_receive, rlast)
        },
        b.add(completed.value(), n(b, row_bits, 1UL)),
        completed.value(),
      ),
    ),
  )
  b.connect_next(
    beat,
    b.mux(
      payload_start,
      n(b, beat_bits, 0UL),
      b.mux(
        receive,
        if beats_per_row == 2 {
          b.bit_xor(beat.value(), n(b, beat_bits, 1UL))
        } else if e13_mode is Some(paired) {
          b.mux(
            paired,
            b.add(beat.value(), n(b, 4, 1UL)),
            b.zero_extend(
              b.add(u(b, b.slice(beat.value(), 2, 0)), n(b, 3, 1UL)),
              4,
            ),
          )
        } else {
          b.add(beat.value(), n(b, beat_bits, 1UL))
        },
        beat.value(),
      ),
    ),
  )
  b.connect_next(
    stopped,
    b.mux(
      payload_start,
      n(b, 2, 0UL),
      b.mux(active, fault_now, stopped.value()),
    ),
  )
  let publish = b.bit_and(room, b.bit_or(receive, stop))
  b.connect_next(
    held,
    b.mux(
      payload_start,
      n(b, 1, 0UL),
      b.bit_or(publish, both(b, [held.value(), b.bit_not(consume)])),
    ),
  )
  update(b, held_fault, publish, fault_now)
  update(
    b,
    final_packet,
    payload_start,
    b.mux(
      batch,
      if read_words.length() == 32 {
        b.mux(
          b.slice(stride, 30, 30),
          if group32 is Some(g) {
            let last_group_beat = if prefetch is Some(early) {
              b.mux(
                early,
                if adaptive_half is Some(half) {
                  b.mux(
                    half,
                    n(b, packet_bits, 2047UL),
                    n(b, packet_bits, 4095UL),
                  )
                } else {
                  n(b, packet_bits, 4095UL)
                },
                n(b, packet_bits, 255UL),
              )
            } else {
              n(b, packet_bits, 255UL)
            }
            b.mux(g, last_group_beat, n(b, packet_bits, 63UL))
          } else {
            n(b, packet_bits, 63UL)
          },
          n(b, packet_bits, 15UL),
        )
      } else {
        n(b, packet_bits, (16 * beats_per_row - 1).to_uint64())
      },
      n(b, packet_bits, last_beat),
    ),
  )
  b.connect_next(
    delivered,
    b.mux(
      payload_start,
      n(b, packet_bits, 0UL),
      b.mux(
        consume,
        b.add(delivered.value(), n(b, packet_bits, 1UL)),
        delivered.value(),
      ),
    ),
  )
  let words = read_words.map(word => {
    let slot = reg(32)
    update(b, slot, publish, word)
    b.mux(eq(b, held_fault.value(), 0UL), slot.value(), n(b, 32, 0UL))
  })
  {
    burst_length: match long {
      Some(flag) =>
        Some(
          {
            let length = b.mux(
              flag,
              if wide_row is Some(w) {
                let length = if decoded is Some((selected, _)) {
                  b.mux(
                    selected,
                    if e13_mode is Some(paired) {
                      b.mux(
                        paired,
                        match metadata {
                          Some((mode, _, format, _, _, _, _, _)) =>
                            b.mux(
                              mode,
                              b.add(
                                n(b, 8, 11UL),
                                b.zero_extend(u(b, b.slice(format, 7, 6)), 8),
                              ),
                              n(b, 8, 12UL),
                            )
                          None => n(b, 8, 12UL)
                        },
                        n(b, 8, 6UL),
                      )
                    } else {
                      n(b, 8, 6UL)
                    },
                    n(b, 8, 7UL),
                  )
                } else {
                  n(b, 8, 7UL)
                }
                b.mux(w, length, n(b, 8, 3UL))
              } else {
                n(b, 8, 3UL)
              },
              n(b, 8, 0UL),
            )
            match metadata {
              Some((_, map, _, _, _, _, _, _)) =>
                b.mux(map.arvalid, n(b, 8, 0UL), length)
              None => length
            }
          },
        )
      None => None
    },
    arvalid: match metadata {
      Some((_, map, _, _, _, _, _, _)) => b.bit_or(map.arvalid, arvalid)
      None => arvalid
    },
    address: match metadata {
      Some((_, map, _, _, _, _, _, _)) =>
        b.mux(map.arvalid, map.address, ar_address.value())
      None => ar_address.value()
    },
    rready: match metadata {
      Some((mode, map, _, _, _, _, _, _)) =>
        b.bit_or(rready, b.bit_and(mode, map.rready))
      None => rready
    },
    bad_axi,
    valid,
    fault: held_fault.value(),
    last,
    done,
    words,
  }
}

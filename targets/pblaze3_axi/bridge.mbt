///|
/// One-owner AXI4 adapter for the 2GiB PBlaze3 aperture. The clock is the core
/// clock. The board clock converter connects it to MIG's 200 MHz domain.
/// The wrapper packs little-endian 32-bit lanes into AXI data.
/// Scalar, serial line/burst, sixteen-row strided and eight-word delivery modes
/// retain the Qwen memory protocol. The optional streaming port uses 256-bit
/// AXI and four-beat bursts for wide reads. The 512-bit option delivers
/// sixteen words per response with two beats per row. The 1024-bit option
/// returns 32 words per beat and supports one- or four-beat rows. Its
/// width converter runs on the MIG side. The legacy port uses 128 bits.
/// Faults: 1 malformed request, 2 calibration unavailable/lost, 3 AXI response.
/// AXI faults poison the bridge until coordinated bridge/interconnect reset.
///
/// ```mbt check
/// test {
///   assert_eq(@pblaze3_axi.bridge().name(), "Pblaze3AxiBridge")
/// }
/// ```
pub fn bridge(
  streaming~ : Bool = false,
  wide512~ : Bool = false,
  wide1024~ : Bool = false,
  deep_batch~ : Bool = false,
  strided_rows~ : Bool = false,
  store_bursts~ : Bool = false,
  staged_fill~ : Bool = false,
  logits_overlap~ : Bool = false,
  group64_rows~ : Bool = false,
  stripe512~ : Bool = false,
  prefetch_row_blocks~ : Bool = false,
  staged_response_last~ : Bool = false,
  lossless_e14~ : Bool = false,
  contiguous_weights~ : Bool = false,
  paired_e13~ : Bool = false,
  adaptive_weights~ : Bool = false,
  metadata_prefetch~ : Bool = false,
  compact_extent~ : Bool = false,
  capture_stream_header~ : Bool = false,
) -> @ir.Module raise {
  assert_true(!strided_rows || deep_batch)
  assert_true(!deep_batch || wide1024)
  assert_true(!wide1024 || wide512)
  assert_true(!store_bursts || wide1024)
  assert_true(!logits_overlap || (store_bursts && staged_fill && wide1024))
  assert_true(!staged_fill || store_bursts)
  assert_true(!group64_rows || deep_batch)
  assert_true(!stripe512 || group64_rows)
  assert_true(!prefetch_row_blocks || stripe512)
  assert_true(
    !contiguous_weights || (lossless_e14 && prefetch_row_blocks && strided_rows),
  )
  assert_true(!lossless_e14 || stripe512)
  assert_true(!paired_e13 || contiguous_weights)
  assert_true(!adaptive_weights || paired_e13)
  assert_true(!metadata_prefetch || adaptive_weights)
  assert_true(!wide512 || streaming)
  assert_true(!capture_stream_header || streaming)
  let b = @wire.ModuleBuilder::new("Pblaze3AxiBridge")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let r = b.synchronous_reset(reset, 0UL)
  let running = b.bit_not(b.reset_asserted(reset))
  let valid = input(b, d, "request_valid", 1)
  let write = input(b, d, "request_write", 1)
  let address = input(b, d, "request_address", 32)
  let line = input(b, d, "request_line", 1)
  let burst = input(b, d, "request_burst", 1)
  let wide = input(b, d, "request_wide", 1)
  let data = Array::makei(4, i => {
    input(
      b,
      d,
      if i == 0 {
        "request_data"
      } else {
        "request_data" + i.to_string()
      },
      32,
    )
  })
  let ready = input(b, d, "response_ready", 1)
  let calibrated = input(b, d, "calibrated", 1)
  let awready = input(b, d, "m_axi_awready", 1)
  let wready = input(b, d, "m_axi_wready", 1)
  let bvalid = input(b, d, "m_axi_bvalid", 1)
  let bresp = input(b, d, "m_axi_bresp", 2)
  let arready = input(b, d, "m_axi_arready", 1)
  let rvalid = input(b, d, "m_axi_rvalid", 1)
  let rresp = input(b, d, "m_axi_rresp", 2)
  let rlast = input(b, d, "m_axi_rlast", 1)
  let lanes = if wide1024 {
    32
  } else if wide512 {
    16
  } else if streaming {
    8
  } else {
    4
  }
  let address_bits = if wide1024 {
    7
  } else if wide512 {
    6
  } else if streaming {
    5
  } else {
    4
  }
  let read_words = Array::makei(lanes, i => {
    input(b, d, "m_axi_rword" + i.to_string(), 32)
  })
  let state = b.register_state_in(d, @wire.uint(3), reset=r)
  let idle = eq(b, state.value(), 0UL)
  let launch = eq(b, state.value(), 1UL)
  let reading = eq(b, state.value(), 2UL)
  let writing = eq(b, state.value(), 3UL)
  let responding_write = eq(b, state.value(), 4UL)
  let replying = eq(b, state.value(), 5UL)
  let address_reg = b.register_state_in(d, @wire.uint(32), reset=r)
  let row_base = b.register_state_in(d, @wire.uint(32), reset=r)
  let stride = b.register_state_in(d, @wire.uint(32), reset=r)
  let batch = b.register_state_in(d, @wire.bits(1), reset=r)
  let wide_reg = b.register_state_in(d, @wire.bits(1), reset=r)
  let write_reg = b.register_state_in(d, @wire.bits(1), reset=r)
  let line_reg = b.register_state_in(d, @wire.bits(1), reset=r)
  let word_lane = b.register_state_in(d, @wire.uint(2), reset=r)
  let line_index = b.register_state_in(d, @wire.uint(3), reset=r)
  let half = b.register_state_in(d, @wire.bits(1), reset=r)
  let sent = b.register_state_in(d, @wire.uint(10), reset=r)
  let limit = b.register_state_in(d, @wire.uint(10), reset=r)
  let fault = b.register_state_in(d, @wire.uint(2), reset=r)
  let poisoned = b.register_state_in(d, @wire.bits(1), reset=r)
  let seen_calibration = b.register_state_in(d, @wire.bits(1), reset=r)
  let awsent = b.register_state_in(d, @wire.bits(1), reset=r)
  let wsent = b.register_state_in(d, @wire.bits(1), reset=r)
  let write_data = Array::makei(4, _ => {
    b.register_state_in(d, @wire.uint(32), reset=r)
  })
  let buffer = Array::makei(8, _ => {
    b.register_state_in(d, @wire.uint(32), reset=r)
  })
  let calibration_lost = both(b, [
    seen_calibration.value(),
    b.bit_not(calibrated),
  ])
  let healthy = both(b, [calibrated, b.bit_not(poisoned.value())])
  let wb = if logits_overlap {
    Some(
      (input(b, d, "request_wb_owner", 1), input(b, d, "request_wb_start", 1)),
    )
  } else {
    None
  }
  let request_ready = b.bit_and(idle, running)
  let request_ready = if wb is Some((owned, _)) {
    b.bit_and(request_ready, b.bit_not(b.bit_and(owned, write)))
  } else {
    request_ready
  }
  let accept = b.bit_and(valid, request_ready)
  let valid_line = both(b, [line, b.bit_not(write)])
  let valid_burst = b.bit_and(burst, valid_line)
  let valid_wide = b.bit_and(wide, valid_burst)
  let valid_batch = b.bit_and(valid_wide, b.slice(data[0], 31, 31))
  let adaptive_half = if adaptive_weights {
    Some(eq(b, data[0], 0xf5000400UL))
  } else {
    None
  }
  let adaptive = if adaptive_weights {
    Some(
      any(b, [
        adaptive_half.unwrap(),
        eq(b, data[0], 0xf9000400UL),
        eq(b, data[0], 0xfd000400UL),
      ]),
    )
  } else {
    None
  }
  let e13 = if paired_e13 {
    let paired = b.bit_or(
      eq(b, data[0], 0xfb000400UL),
      eq(b, data[0], 0xff000400UL),
    )
    Some(if adaptive is Some(a) { b.bit_or(a, paired) } else { paired })
  } else {
    None
  }
  let header = if e13 is Some(selected) {
    b.mux(selected, b.bit_and(data[0], n(b, 32, 0xfeffffffUL)), data[0])
  } else {
    data[0]
  }
  let header = if adaptive is Some(a) {
    b.mux(
      a,
      b.mux(
        adaptive_half.unwrap(),
        n(b, 32, 0xfe000400UL),
        b.bit_xor(data[0], n(b, 32, 0x03000000UL)),
      ),
      header,
    )
  } else {
    header
  }
  let e14 = if lossless_e14 {
    Some(
      any(
        b,
        ([
          0xfa000800UL, 0xfa001000UL, 0xfa001800UL, 0xfe000800UL, 0xfe001000UL, 0xfe001800UL,
        ] +
        (if contiguous_weights { [0xfa000400UL, 0xfe000400UL] } else { [] })).map(tag => {
            eq(b, header, tag)
          },
        ),
      ),
    )
  } else {
    None
  }
  // The E14 flag only applies to exact, admitted 1 KiB shapes. Unknown tags
  // retain the original checked extent rather than silently losing a bit.
  let shape = if e14 is Some(selected) {
    b.mux(selected, b.bit_and(header, n(b, 32, 0xfdffffffUL)), header)
  } else {
    data[0]
  }
  let group64 = if group64_rows {
    Some(
      any(
        b,
        [0xf0000800UL, 0xf0001000UL, 0xf0001800UL].map(h => eq(b, data[0], h)),
      ),
    )
  } else {
    None
  }
  let slice1k = if stripe512 {
    Some(
      any(
        b,
        ([0xf8000800UL, 0xf8001000UL, 0xf8001800UL] +
        (if contiguous_weights { [0xf8000400UL] } else { [] })).map(tag => {
          eq(b, shape, tag)
        }),
      ),
    )
  } else {
    None
  }
  let prefetch = if prefetch_row_blocks {
    Some(
      any(
        b,
        ([0xfc000800UL, 0xfc001000UL, 0xfc001800UL] +
        (if contiguous_weights { [0xfc000400UL] } else { [] })).map(tag => {
          eq(b, shape, tag)
        }),
      ),
    )
  } else {
    None
  }
  let slice1k = if prefetch is Some(w) {
    Some(b.bit_or(slice1k.unwrap(), w))
  } else {
    slice1k
  }
  let malformed = if lossless_e14 && prefetch_row_blocks && strided_rows {
    // This complete profile is proven equivalent for all raw request bits.
    // Keep raw extent arithmetic independent of E141 header normalization.
    e14_parallel_invalid(
      b,
      address,
      data[0],
      write,
      line,
      burst,
      wide,
      compact_extent~,
      contiguous_weights~,
    )
  } else {
    invalid_request(
      b,
      address,
      shape,
      write,
      line,
      burst,
      wide,
      wide1024~,
      deep_batch~,
      strided_rows~,
      group64~,
      slice1k~,
      prefetch~,
      compact_extent~,
    )
  }
  let writer = if store_bursts {
    let selected = both(b, [write, line, burst, b.bit_not(wide)])
    Some(
      (
        selected,
        if wb is Some((owned, start)) {
          burst_writer(
            b,
            d,
            r,
            b.bit_or(owned, idle),
            healthy,
            b.mux(owned, start, accept),
            b.bit_or(owned, selected),
            staged_fill,
          )
        } else {
          burst_writer(b, d, r, idle, healthy, accept, selected, staged_fill)
        },
      ),
    )
  } else {
    None
  }
  let malformed = if e13 is Some(selected) {
    b.mux(
      selected,
      e13_invalid(
        b,
        address,
        if adaptive is Some(a) {
          b.mux(a, b.bit_or(data[0], n(b, 32, 0x02000000UL)), data[0])
        } else {
          data[0]
        },
        write,
        line,
        burst,
        wide,
      ),
      malformed,
    )
  } else {
    malformed
  }
  let malformed = if adaptive is Some(a) {
    b.mux(
      a,
      adaptive_invalid(b, address, data[0], write, line, burst, wide),
      malformed,
    )
  } else {
    malformed
  }
  let malformed = if writer is Some((selected, p)) {
    b.mux(
      selected,
      any(b, [
        b.slice(address, 31, 31),
        b.bit_not(eq(b, b.slice(address, 7, 0), 0UL)),
        b.bit_not(p.complete),
      ]),
      malformed,
    )
  } else {
    malformed
  }
  let rejected = b.bit_or(malformed, b.bit_not(healthy))
  let stream = if streaming {
    Some(
      stream_read(
        b,
        d,
        r,
        both(b, [accept, valid_wide, b.bit_not(rejected)]),
        eq(b, state.value(), 6UL),
        running,
        address,
        valid_batch,
        shape,
        healthy,
        ready,
        arready,
        rvalid,
        rresp,
        rlast,
        read_words,
        capture=if capture_stream_header {
          // Payload capture does not authorize an AXI request. Only the
          // original checked start above may set pending or enter state 6.
          // Health prevents a rejected header from changing a poisoned
          // stream's still-outstanding transactions during fault drainage.
          Some(both(b, [accept, valid_wide, healthy]))
        } else {
          None
        },
        deep_batch~,
        strided_rows~,
        group64=if slice1k is Some(w) {
          Some(b.bit_or(group64.unwrap(), w))
        } else {
          group64
        },
        slice1k~,
        prefetch~,
        e14~,
        e13~,
        adaptive~,
        adaptive_half~,
        metadata_prefetch=if metadata_prefetch {
          Some(input(b, d, "metadata_prefetch_enable", 1))
        } else {
          None
        },
      ),
    )
  } else {
    None
  }
  let side = if wb is Some((owner, start)) {
    let (_, payload) = writer.unwrap()
    Some(
      logits_writer(
        b,
        d,
        r,
        start,
        owner,
        payload.complete,
        both(b, [healthy, b.bit_not(writing), b.bit_not(responding_write)]),
        running,
        awready,
        wready,
        bvalid,
        bresp,
      ),
    )
  } else {
    None
  }
  let arvalid = b.bit_and(launch, running)
  let awvalid = both(b, [writing, b.bit_not(awsent.value()), running])
  let wvalid = both(b, [writing, b.bit_not(wsent.value()), running])
  let arfire = b.bit_and(arvalid, arready)
  let awfire = b.bit_and(awvalid, awready)
  let wfire = b.bit_and(wvalid, wready)
  let last_write = if writer is Some((_, p)) {
    b.connect_next(
      p.second,
      b.mux(
        accept,
        n(b, 1, 0UL),
        b.bit_or(p.second.value(), b.bit_and(wfire, p.active)),
      ),
    )
    Some(b.bit_or(b.bit_not(p.active), p.second.value()))
  } else {
    None
  }
  let final_wfire = if last_write is Some(last) {
    b.bit_and(wfire, last)
  } else {
    wfire
  }
  let write_sent = both(b, [
    writing,
    b.bit_or(awsent.value(), awfire),
    b.bit_or(wsent.value(), final_wfire),
  ])
  let read_fire = both(b, [reading, rvalid, running])
  let write_fire = both(b, [responding_write, bvalid, running])
  let bad_read = both(b, [
    read_fire,
    any(b, [b.bit_not(eq(b, rresp, 0UL)), b.bit_not(rlast)]),
  ])
  let bad_write = both(b, [write_fire, b.bit_not(eq(b, bresp, 0UL))])
  let bad_axi = b.bit_or(bad_read, bad_write)
  let poison_axi = if stream is Some(s) {
    b.bit_or(bad_axi, s.bad_axi)
  } else {
    bad_axi
  }
  let poison_axi = if side is Some(p) {
    b.bit_or(poison_axi, p.poison)
  } else {
    poison_axi
  }
  let io_fault = b.mux(
    b.bit_not(healthy),
    n(b, 2, 2UL),
    b.mux(bad_axi, n(b, 2, 3UL), n(b, 2, 0UL)),
  )
  let io_failed = b.bit_not(eq(b, io_fault, 0UL))
  let response_valid = b.bit_and(replying, running)
  let response_fire = b.bit_and(response_valid, ready)
  let step = b.mux(wide_reg.value(), n(b, 10, 8UL), n(b, 10, 1UL))
  let next_sent = b.add(sent.value(), step)
  // Predict the next response's terminal flag on the preceding handshake.
  // No response edge is added: this removes the carry/comparison chain from
  // the controller's same-cycle protocol-fault and BRAM-enable paths.
  let last = if staged_response_last {
    let predicted = b.register_state_in(
      d,
      @wire.bits(1),
      reset=b.synchronous_reset(reset, 1UL),
    )
    let accepted_limit = b.mux(
      valid_batch,
      n(b, 10, 512UL),
      b.mux(
        valid_burst,
        n(b, 10, 32UL),
        b.mux(valid_line, n(b, 10, 4UL), n(b, 10, 1UL)),
      ),
    )
    b.connect_next(
      predicted,
      b.mux(
        accept,
        b.greater_equal(
          b.mux(valid_wide, n(b, 10, 8UL), n(b, 10, 1UL)),
          accepted_limit,
        ),
        b.mux(
          response_fire,
          b.greater_equal(b.add(next_sent, step), limit.value()),
          predicted.value(),
        ),
      ),
    )
    predicted.value()
  } else {
    b.greater_equal(next_sent, limit.value())
  }
  let more = both(b, [response_fire, b.bit_not(last)])
  let need_read = both(b, [
    more,
    b.bit_or(wide_reg.value(), eq(b, word_lane.value(), 3UL)),
    eq(b, fault.value(), 0UL),
    healthy,
  ])
  let next_half = both(b, [
    read_fire,
    wide_reg.value(),
    b.bit_not(half.value()),
    b.bit_not(io_failed),
  ])
  let row_end = both(b, [batch.value(), eq(b, line_index.value(), 7UL)])
  let next_row = b.add(row_base.value(), stride.value())
  let increment_address = b.mux(
    row_end,
    next_row,
    b.add(address_reg.value(), n(b, 32, 16UL)),
  )
  let aligned_address = u(b, b.concat(b.slice(address, 31, 4), n(b, 4, 0UL)))
  update(b, seen_calibration, calibrated, n(b, 1, 1UL))
  update(b, poisoned, b.bit_or(calibration_lost, poison_axi), n(b, 1, 1UL))
  update(b, wide_reg, accept, valid_wide)
  update(b, write_reg, accept, write)
  update(b, line_reg, accept, line)
  update(b, batch, accept, valid_batch)
  update(b, stride, accept, b.zero_extend(u(b, b.slice(data[0], 30, 0)), 32))
  b.connect_next(
    row_base,
    b.mux(
      accept,
      aligned_address,
      b.mux(b.bit_and(read_fire, row_end), next_row, row_base.value()),
    ),
  )
  b.connect_next(
    address_reg,
    b.mux(
      accept,
      aligned_address,
      b.mux(read_fire, increment_address, address_reg.value()),
    ),
  )
  b.connect_next(
    line_index,
    b.mux(
      accept,
      n(b, 3, 0UL),
      b.mux(
        read_fire,
        b.add(line_index.value(), n(b, 3, 1UL)),
        line_index.value(),
      ),
    ),
  )
  b.connect_next(
    word_lane,
    b.mux(
      accept,
      b.mux(valid_line, n(b, 2, 0UL), u(b, b.slice(address, 3, 2))),
      b.mux(more, b.add(word_lane.value(), n(b, 2, 1UL)), word_lane.value()),
    ),
  )
  b.connect_next(
    half,
    b.mux(
      b.bit_or(accept, response_fire),
      n(b, 1, 0UL),
      b.mux(read_fire, b.bit_not(half.value()), half.value()),
    ),
  )
  b.connect_next(
    sent,
    b.mux(accept, n(b, 10, 0UL), b.mux(response_fire, next_sent, sent.value())),
  )
  update(
    b,
    limit,
    accept,
    b.mux(
      valid_batch,
      n(b, 10, 512UL),
      b.mux(
        valid_burst,
        n(b, 10, 32UL),
        b.mux(valid_line, n(b, 10, 4UL), n(b, 10, 1UL)),
      ),
    ),
  )
  b.connect_next(
    awsent,
    b.mux(accept, n(b, 1, 0UL), b.bit_or(awsent.value(), awfire)),
  )
  b.connect_next(
    wsent,
    b.mux(accept, n(b, 1, 0UL), b.bit_or(wsent.value(), final_wfire)),
  )
  for i, reg in write_data {
    update(b, reg, accept, data[i])
  }
  for i, reg in buffer {
    update(
      b,
      reg,
      both(b, [
        read_fire,
        if i < 4 {
          b.bit_or(b.bit_not(wide_reg.value()), b.bit_not(half.value()))
        } else {
          b.bit_and(wide_reg.value(), half.value())
        },
      ]),
      if wide512 {
        table(
          b,
          b.slice(address_reg.value(), address_bits - 1, 4),
          Array::makei(lanes / 4, q => read_words[q * 4 + i % 4]),
        )
      } else if streaming {
        b.mux(
          b.slice(address_reg.value(), 4, 4),
          read_words[4 + i % 4],
          read_words[i % 4],
        )
      } else {
        read_words[i % 4]
      },
    )
  }
  b.connect_next(
    fault,
    b.mux(
      accept,
      b.mux(
        malformed,
        n(b, 2, 1UL),
        b.mux(b.bit_not(healthy), n(b, 2, 2UL), n(b, 2, 0UL)),
      ),
      b.mux(
        b.bit_or(read_fire, write_fire),
        io_fault,
        b.mux(
          both(b, [more, eq(b, fault.value(), 0UL), b.bit_not(healthy)]),
          n(b, 2, 2UL),
          fault.value(),
        ),
      ),
    ),
  )
  let mut next_state = state.value()
  next_state = b.mux(
    response_fire,
    b.mux(last, n(b, 3, 0UL), b.mux(need_read, n(b, 3, 1UL), n(b, 3, 5UL))),
    next_state,
  )
  next_state = b.mux(write_fire, n(b, 3, 5UL), next_state)
  next_state = b.mux(
    read_fire,
    b.mux(next_half, n(b, 3, 1UL), n(b, 3, 5UL)),
    next_state,
  )
  next_state = b.mux(write_sent, n(b, 3, 4UL), next_state)
  next_state = b.mux(arfire, n(b, 3, 2UL), next_state)
  next_state = b.mux(
    accept,
    b.mux(
      rejected,
      n(b, 3, 5UL),
      b.mux(
        write,
        n(b, 3, 3UL),
        if streaming {
          b.mux(valid_wide, n(b, 3, 6UL), n(b, 3, 1UL))
        } else {
          n(b, 3, 1UL)
        },
      ),
    ),
    next_state,
  )
  if stream is Some(s) {
    next_state = b.mux(s.done, n(b, 3, 0UL), next_state)
  }
  b.connect_next(state, next_state)
  out(b, d, "request_ready", request_ready)
  out(b, d, "memory_healthy", healthy)
  out(b, d, "bridge_poisoned", poisoned.value())
  out(
    b,
    d,
    "response_valid",
    if stream is Some(s) {
      b.bit_or(s.valid, response_valid)
    } else {
      response_valid
    },
  )
  out(
    b,
    d,
    "response_fault",
    if stream is Some(s) {
      b.mux(s.valid, s.fault, fault.value())
    } else {
      fault.value()
    },
  )
  out(
    b,
    d,
    "response_last",
    if stream is Some(s) {
      b.mux(s.valid, s.last, last)
    } else {
      last
    },
  )
  out(b, d, "response_wide", wide_reg.value())
  let zero_data = b.bit_or(
    write_reg.value(),
    b.bit_not(eq(b, fault.value(), 0UL)),
  )
  for i in 0..<(if wide1024 { 32 } else if wide512 { 16 } else { 8 }) {
    let selected = if i >= 8 {
      n(b, 32, 0UL)
    } else if i == 0 {
      b.mux(
        wide_reg.value(),
        buffer[0].value(),
        table(b, word_lane.value(), buffer[0:4].map(x => x.value())),
      )
    } else {
      b.mux(wide_reg.value(), buffer[i].value(), n(b, 32, 0UL))
    }
    out(
      b,
      d,
      if i == 0 {
        "response_data"
      } else {
        "response_data" + i.to_string()
      },
      if stream is Some(s) {
        b.mux(s.valid, s.words[i], b.mux(zero_data, n(b, 32, 0UL), selected))
      } else {
        b.mux(zero_data, n(b, 32, 0UL), selected)
      },
    )
  }
  for prefix in ["m_axi_aw", "m_axi_ar"] {
    let a = if streaming {
      u(
        b,
        b.concat(
          b.slice(address_reg.value(), 31, address_bits),
          n(b, address_bits, 0UL),
        ),
      )
    } else {
      address_reg.value()
    }
    if prefix == "m_axi_ar" && stream is Some(s) {
      let selected_address = b.mux(s.arvalid, s.address, a)
      // Accepted streamed bases/strides are bus aligned. Make those constant
      // wires visible to the vendor width converter instead of relying on
      // propagation of a sequential admission invariant through its FIFO.
      // Unrestricted PDR proves the original E141 ARVALID address alignment.
      let selected_address = if lossless_e14 {
        u(
          b,
          b.concat(
            b.slice(selected_address, 31, address_bits),
            n(b, address_bits, 0UL),
          ),
        )
      } else {
        selected_address
      }
      out(b, d, prefix + "addr", selected_address)
      out(
        b,
        d,
        prefix + "len",
        b.mux(
          s.arvalid,
          match s.burst_length {
            Some(length) => length
            None => n(b, 8, (32 / lanes - 1).to_uint64())
          },
          n(b, 8, 0UL),
        ),
      )
    } else {
      let a = if prefix == "m_axi_aw" && side is Some(p) {
        b.mux(p.active, p.address, a)
      } else {
        a
      }
      out(b, d, prefix + "addr", a)
      if prefix == "m_axi_aw" && writer is Some((_, p)) {
        out(b, d, prefix + "len", b.mux(p.active, n(b, 8, 1UL), n(b, 8, 0UL)))
      } else {
        constant_output(b, prefix + "len", 8, 0UL)
      }
    }
    constant_output(b, prefix + "size", 3, address_bits.to_uint64())
    constant_output(b, prefix + "burst", 2, 1UL)
  }
  let awvalid = if side is Some(p) { b.bit_or(awvalid, p.aw) } else { awvalid }
  out(b, d, "m_axi_awvalid", awvalid)
  out(
    b,
    d,
    "m_axi_arvalid",
    if stream is Some(s) {
      b.bit_or(s.arvalid, arvalid)
    } else {
      arvalid
    },
  )
  let wvalid = if side is Some(p) { b.bit_or(wvalid, p.w) } else { wvalid }
  out(b, d, "m_axi_wvalid", wvalid)
  if last_write is Some(last) {
    let last = if side is Some(p) {
      b.mux(p.active, p.second, last)
    } else {
      last
    }
    out(b, d, "m_axi_wlast", last)
  } else {
    constant_output(b, "m_axi_wlast", 1, 1UL)
  }
  let bready = b.bit_and(responding_write, running)
  out(
    b,
    d,
    "m_axi_bready",
    if side is Some(p) {
      b.bit_or(bready, p.ready)
    } else {
      bready
    },
  )
  let legacy_ready = b.bit_and(reading, running)
  out(
    b,
    d,
    "m_axi_rready",
    if stream is Some(s) {
      b.bit_or(s.rready, legacy_ready)
    } else {
      legacy_ready
    },
  )
  let mask = b.mux(
    line_reg.value(),
    n(b, 16, 0xffffUL),
    table(b, word_lane.value(), [
      n(b, 16, 0xfUL),
      n(b, 16, 0xf0UL),
      n(b, 16, 0xf00UL),
      n(b, 16, 0xf000UL),
    ]),
  )
  fn strobe_half(first : Int32) -> @wire.Signal raise {
    let select = b.slice(address_reg.value(), 6, 4)
    let mut word = b.mux(eq(b, select, first.to_uint64()), mask, n(b, 16, 0UL))
    for i in 1..<4 {
      word = u(
        b,
        b.concat(
          b.mux(eq(b, select, (first + i).to_uint64()), mask, n(b, 16, 0UL)),
          word,
        ),
      )
    }
    word
  }
  if wide1024 {
    let upper = strobe_half(4)
    out(
      b,
      d,
      "m_axi_wstrb_hi",
      if writer is Some((_, p)) {
        b.mux(p.active, n(b, 64, 0xffffffffffffffffUL), upper)
      } else {
        upper
      },
    )
  }
  out(
    b,
    d,
    "m_axi_wstrb",
    if wide1024 {
      let lower = strobe_half(0)
      if writer is Some((_, p)) {
        b.mux(p.active, n(b, 64, 0xffffffffffffffffUL), lower)
      } else {
        lower
      }
    } else if wide512 {
      let select = b.slice(address_reg.value(), 5, 4)
      let quarters = Array::makei(4, i => {
        b.mux(eq(b, select, i.to_uint64()), mask, n(b, 16, 0UL))
      })
      u(
        b,
        b.concat(
          b.concat(quarters[3], quarters[2]),
          b.concat(quarters[1], quarters[0]),
        ),
      )
    } else if streaming {
      let zero = n(b, 16, 0UL)
      b.mux(
        b.slice(address_reg.value(), 4, 4),
        u(b, b.concat(mask, zero)),
        u(b, b.concat(zero, mask)),
      )
    } else {
      mask
    },
  )
  for i in 0..<lanes {
    out(
      b,
      d,
      "m_axi_wword" + i.to_string(),
      {
        let scalar = b.mux(
          line_reg.value(),
          write_data[i % 4].value(),
          write_data[0].value(),
        )
        if writer is Some((_, p)) {
          let second = if side is Some(wb) {
            b.mux(wb.active, wb.second, p.second.value())
          } else {
            p.second.value()
          }
          b.mux(p.active, b.mux(second, p.words[i + 32], p.words[i]), scalar)
        } else {
          scalar
        }
      },
    )
  }
  b.finish()
}

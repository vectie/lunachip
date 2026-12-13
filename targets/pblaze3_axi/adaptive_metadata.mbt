///|
priv struct AdaptiveMetadata {
  ready : @wire.Signal
  failed : @wire.Signal
  arvalid : @wire.Signal
  address : @wire.Signal
  rready : @wire.Signal
  issue_format : @wire.Signal
  return_format : @wire.Signal
}

///|
// Read the separate one-byte-per-2KiB map at 0x7ff00000. Each AXI request is
// exactly one 128-byte beat, so map reads never cross a 4 KiB boundary.
// The enclosing adapter admits only data extents below the reserved map.
fn adaptive_metadata(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  start : @wire.Signal,
  running : @wire.Signal,
  healthy : @wire.Signal,
  data_address : @wire.Signal,
  full : @wire.Signal,
  issued : @wire.Signal,
  completed : @wire.Signal,
  arready : @wire.Signal,
  rvalid : @wire.Signal,
  rresp : @wire.Signal,
  rlast : @wire.Signal,
  words : ArrayView[@wire.Signal],
  prefetch~ : @wire.Signal? = None,
  half~ : @wire.Signal? = None,
) -> AdaptiveMetadata raise {
  if prefetch is Some(enable) {
    return adaptive_window_prefetch(
      b,
      d,
      reset,
      start,
      running,
      healthy,
      data_address,
      full,
      issued,
      completed,
      arready,
      rvalid,
      rresp,
      rlast,
      words,
      enable,
      half~,
    )
  }
  assert_eq(words.length(), 32)
  let state = b.register_state_in(d, @wire.uint(3), reset~)
  let offset = b.register_state_in(d, @wire.uint(7), reset~)
  let beat = b.register_state_in(d, @wire.uint(2), reset~)
  let final_beat = b.register_state_in(d, @wire.uint(2), reset~)
  let address = b.register_state_in(d, @wire.uint(32), reset~)
  let owned = b.register_state_in(d, @wire.bits(1), reset~)
  let launch = eq(b, state.value(), 1UL)
  let receive = eq(b, state.value(), 2UL)
  let poison = eq(b, state.value(), 4UL)
  let arvalid = b.bit_and(running, launch)
  let arfire = b.bit_and(arvalid, arready)
  let rready = both(b, [running, owned.value(), b.bit_or(receive, poison)])
  let take = both(b, [rready, rvalid, receive])
  let bad = both(b, [
    take,
    any(b, [b.not_equal(rresp, n(b, 2, 0UL)), b.bit_not(rlast)]),
  ])
  let unhealthy = both(b, [
    b.bit_not(healthy),
    b.not_equal(state.value(), n(b, 3, 0UL)),
  ])
  // A fault after the final successful metadata beat owns no AXI response.
  // Malformed beats retain ownership until coordinated reset.
  b.connect_next(
    owned,
    b.mux(
      start,
      n(b, 1, 0UL),
      b.mux(
        arfire,
        n(b, 1, 1UL),
        b.mux(b.bit_and(take, b.bit_not(bad)), n(b, 1, 0UL), owned.value()),
      ),
    ),
  )
  let fault = any(b, [poison, bad, unhealthy])
  // A stalled AR remains published after health loss. After acceptance its
  // response is drained in poisoned state, and no later map read is issued.
  let next = b.mux(
    launch,
    b.mux(arfire, b.mux(fault, n(b, 3, 4UL), n(b, 3, 2UL)), state.value()),
    b.mux(
      fault,
      n(b, 3, 4UL),
      b.mux(
        take,
        b.mux(
          b.equal(beat.value(), final_beat.value()),
          n(b, 3, 3UL),
          n(b, 3, 1UL),
        ),
        state.value(),
      ),
    ),
  )
  b.connect_next(state, b.mux(start, n(b, 3, 1UL), next))
  update(b, offset, start, u(b, b.slice(data_address, 17, 11)))
  let last_index = b.add(
    b.zero_extend(u(b, b.slice(data_address, 17, 11)), 9),
    if half is Some(h) {
      b.mux(h, n(b, 9, 127UL), b.mux(full, n(b, 9, 255UL), n(b, 9, 15UL)))
    } else {
      b.mux(full, n(b, 9, 255UL), n(b, 9, 15UL))
    },
  )
  update(b, final_beat, start, u(b, b.slice(last_index, 8, 7)))
  b.connect_next(
    beat,
    b.mux(
      start,
      n(b, 2, 0UL),
      b.mux(take, b.add(beat.value(), n(b, 2, 1UL)), beat.value()),
    ),
  )
  // data_address[30:18] selects an aligned 128-byte block in the 1 MiB map.
  let initial = b.bit_or(
    n(b, 32, 0x7ff00000UL),
    b.zero_extend(
      u(b, b.concat(b.slice(data_address, 30, 18), n(b, 7, 0UL))),
      32,
    ),
  )
  b.connect_next(
    address,
    b.mux(
      start,
      initial,
      b.mux(take, b.add(address.value(), n(b, 32, 128UL)), address.value()),
    ),
  )
  let cache = Array::makei(96, i => {
    let slot = b.register_state_in(d, @wire.uint(32), reset~)
    update(
      b,
      slot,
      b.bit_and(take, eq(b, beat.value(), (i / 32).to_uint64())),
      words[i % 32],
    )
    slot.value()
  })
  fn lookup(index : @wire.Signal) -> @wire.Signal raise {
    let position = b.add(
      b.zero_extend(offset.value(), 9),
      u(b, b.slice(index, 8, 0)),
    )
    let mut values = cache + Array::make(32, n(b, 32, 0UL))
    for bit in 0..<7 {
      let previous = values
      values = Array::makei(previous.length() / 2, i => {
        b.mux(
          b.slice(position, bit + 2, bit + 2),
          previous[2 * i + 1],
          previous[2 * i],
        )
      })
    }
    let mut bytes = Array::makei(4, i => {
      u(b, b.slice(values[0], i * 8 + 7, i * 8))
    })
    for bit in 0..<2 {
      let previous = bytes
      bytes = Array::makei(previous.length() / 2, i => {
        b.mux(b.slice(position, bit, bit), previous[2 * i + 1], previous[2 * i])
      })
    }
    bytes[0]
  }
  {
    ready: both(b, [running, eq(b, state.value(), 3UL), b.bit_not(fault)]),
    failed: fault,
    arvalid,
    address: address.value(),
    rready,
    issue_format: lookup(issued),
    return_format: lookup(completed),
  }
}

///|
/// Experimental metadata reader in isolation. Data requests remain the
/// enclosing bridge's responsibility; ready only authorizes cached metadata.
pub fn adaptive_metadata_reader(prefetch~ : Bool = false) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3AdaptiveMetadata")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let m = adaptive_metadata(
    b,
    d,
    b.synchronous_reset(reset, 0UL),
    input(b, d, "start", 1),
    b.bit_not(b.reset_asserted(reset)),
    input(b, d, "healthy", 1),
    input(b, d, "data_address", 32),
    input(b, d, "full", 1),
    input(b, d, "issued", 10),
    input(b, d, "completed", 10),
    input(b, d, "arready", 1),
    input(b, d, "rvalid", 1),
    input(b, d, "rresp", 2),
    input(b, d, "rlast", 1),
    Array::makei(32, i => input(b, d, "word\{i}", 32)),
    prefetch=if prefetch {
      Some(input(b, d, "prefetch_enable", 1))
    } else {
      None
    },
  )
  out(b, d, "ready", m.ready)
  out(b, d, "failed", m.failed)
  out(b, d, "arvalid", m.arvalid)
  out(b, d, "address", m.address)
  out(b, d, "rready", m.rready)
  out(b, d, "issue_format", m.issue_format)
  out(b, d, "return_format", m.return_format)
  b.finish()
}

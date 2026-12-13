///|
// A request-local, bounded prefetch window. No metadata survives into another
// stream. Same-ID map responses complete in order before payload is authorized.
fn adaptive_window_prefetch(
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
  enable : @wire.Signal,
  half~ : @wire.Signal? = None,
) -> AdaptiveMetadata raise {
  assert_eq(words.length(), 32)
  fn reg(width : Int32) -> @wire.RegisterHandle raise {
    b.register_state_in(
      d,
      if width == 1 {
        @wire.bits(1)
      } else {
        @wire.uint(width)
      },
      reset~,
    )
  }
  let active = reg(1)
  let mode = reg(1)
  let launch = reg(1)
  let sent = reg(2)
  let beat = reg(2)
  let final_beat = reg(2)
  let offset = reg(7)
  let address = reg(32)
  let owned = reg(2)
  let done = reg(1)
  let poison = reg(1)
  let arvalid = b.bit_and(running, launch.value())
  let arfire = b.bit_and(arvalid, arready)
  let rready = b.bit_and(running, b.not_equal(owned.value(), n(b, 2, 0UL)))
  let take = both(b, [rready, rvalid, b.bit_not(poison.value())])
  let bad = both(b, [
    take,
    b.bit_or(b.not_equal(rresp, n(b, 2, 0UL)), b.bit_not(rlast)),
  ])
  let fault = any(b, [
    poison.value(),
    bad,
    b.bit_and(active.value(), b.bit_not(healthy)),
  ])
  let good = b.bit_and(take, b.bit_not(bad))
  update(b, active, start, n(b, 1, 1UL))
  update(b, mode, start, enable)
  b.connect_next(poison, b.mux(start, n(b, 1, 0UL), fault))
  b.connect_next(
    sent,
    b.mux(
      start,
      n(b, 2, 0UL),
      b.mux(arfire, b.add(sent.value(), n(b, 2, 1UL)), sent.value()),
    ),
  )
  b.connect_next(
    beat,
    b.mux(
      start,
      n(b, 2, 0UL),
      b.mux(take, b.add(beat.value(), n(b, 2, 1UL)), beat.value()),
    ),
  )
  b.connect_next(
    owned,
    b.mux(
      start,
      n(b, 2, 0UL),
      b.mux(
        b.bit_xor(arfire, good),
        b.mux(
          arfire,
          b.add(owned.value(), n(b, 2, 1UL)),
          b.sub(owned.value(), n(b, 2, 1UL)),
        ),
        owned.value(),
      ),
    ),
  )
  // A published AR is never withdrawn on a fault. Once it handshakes, no
  // further address is published; already owned responses remain drainable.
  let next_launch = b.mux(
    arfire,
    both(b, [
      mode.value(),
      b.less_than(sent.value(), final_beat.value()),
      b.bit_not(fault),
    ]),
    b.bit_or(
      launch.value(),
      both(b, [
        good,
        b.bit_not(mode.value()),
        b.less_than(beat.value(), final_beat.value()),
        b.bit_not(fault),
      ]),
    ),
  )
  b.connect_next(launch, b.mux(start, n(b, 1, 1UL), next_launch))
  b.connect_next(
    done,
    b.mux(
      start,
      n(b, 1, 0UL),
      b.bit_or(
        done.value(),
        b.bit_and(good, b.equal(beat.value(), final_beat.value())),
      ),
    ),
  )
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
      b.mux(arfire, b.add(address.value(), n(b, 32, 128UL)), address.value()),
    ),
  )
  let cache = Array::makei(96, i => {
    let slot = reg(32)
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
    ready: both(b, [running, done.value(), b.bit_not(fault)]),
    failed: fault,
    arvalid,
    address: address.value(),
    rready,
    issue_format: lookup(issued),
    return_format: lookup(completed),
  }
}

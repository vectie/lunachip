///|
// Passive, same-ID response attribution. All requests, including those outside
// the measured scope, update ownership. Overflow invalidates evidence rather
// than applying any backpressure to the real interface.
fn metadata_classification(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  scope : @wire.Signal,
  address : @wire.Signal,
  av : @wire.Signal,
  aid : @wire.Signal,
  rv : @wire.Signal,
  take_ar : @wire.Signal,
  take_r : @wire.Signal,
  take_last : @wire.Signal,
  astall : @wire.Signal,
  pending : @wire.Signal,
) -> Array[@wire.Signal] raise {
  let meta = b.greater_equal(u(b, address), n(b, 31, 0x7ff00000UL))
  let head = b.register_state_in(d, @wire.uint(5), reset~)
  let tail = b.register_state_in(d, @wire.uint(5), reset~)
  update(b, head, take_last, b.add(head.value(), n(b, 5, 1UL)))
  update(b, tail, take_ar, b.add(tail.value(), n(b, 5, 1UL)))
  let mut tags = Array::makei(32, i => {
    let tag = b.register_state_in(d, @wire.bits(1), reset~)
    update(b, tag, b.bit_and(take_ar, eq(b, tail.value(), i.to_uint64())), meta)
    tag.value()
  })
  for bit in 0..<5 {
    let prev = tags
    tags = Array::makei(prev.length() / 2, i => {
      b.mux(b.slice(head.value(), bit, bit), prev[2 * i + 1], prev[2 * i])
    })
  }
  let empty = eq(b, pending, 0UL)
  let oldest = b.mux(empty, meta, tags[0])
  let seen = b.register_state_in(d, @wire.bits(1), reset~)
  let previous = b.register_state_in(d, @wire.bits(1), reset~)
  update(b, seen, take_last, n(b, 1, 1UL))
  update(b, previous, take_last, oldest)
  let error = b.register_state_in(d, @wire.bits(1), reset~)
  b.connect_next(
    error,
    any(b, [
      error.value(),
      both(b, [take_r, empty, b.bit_not(take_ar)]),
      both(b, [
        take_ar,
        b.greater_equal(pending, n(b, 9, 32UL)),
        b.bit_not(take_last),
      ]),
    ]),
  )
  let pending_gap = both(b, [b.bit_not(rv), b.bit_not(empty)])
  let empty_gap = both(b, [b.bit_not(rv), empty])
  let offered = b.bit_and(av, aid)
  let idle_gap = b.bit_and(empty_gap, b.bit_not(offered))
  let events = [
    b.bit_and(take_ar, meta),
    b.bit_and(take_ar, b.bit_not(meta)),
    b.bit_and(take_r, oldest),
    b.bit_and(take_r, b.bit_not(oldest)),
    b.bit_and(take_last, oldest),
    b.bit_and(take_last, b.bit_not(oldest)),
    b.bit_and(pending_gap, oldest),
    b.bit_and(pending_gap, b.bit_not(oldest)),
    both(b, [empty_gap, offered, meta]),
    both(b, [empty_gap, offered, b.bit_not(meta)]),
    both(b, [idle_gap, seen.value(), previous.value()]),
    both(b, [idle_gap, seen.value(), b.bit_not(previous.value())]),
    b.bit_and(idle_gap, b.bit_not(seen.value())),
    b.bit_and(astall, meta),
    b.bit_and(astall, b.bit_not(meta)),
  ]
  let result = events.map(event => {
    let count = b.register_state_in(d, @wire.uint(32), reset~)
    update(
      b,
      count,
      b.bit_and(scope, event),
      b.add(count.value(), n(b, 32, 1UL)),
    )
    count.value()
  })
  result.push(b.zero_extend(u(b, error.value()), 32))
  result
}

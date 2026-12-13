///|
// Two independent upper sums run beside the lower half. a - ~b is exactly
// a + b + 1 modulo 2^32 and infers one carry chain with its carry-in set.
fn add_counter64(
  b : @wire.ModuleBuilder,
  a : @wire.Signal,
  c : @wire.Signal,
) -> @wire.Signal raise {
  let lo = b.add(
    b.zero_extend(u(b, b.slice(a, 31, 0)), 33),
    b.zero_extend(u(b, b.slice(c, 31, 0)), 33),
  )
  let ah = u(b, b.slice(a, 63, 32))
  let ch = u(b, b.slice(c, 63, 32))
  let hi = b.mux(b.slice(lo, 32, 32), b.sub(ah, b.bit_not(ch)), b.add(ah, ch))
  u(b, b.concat(hi, b.slice(lo, 31, 0)))
}

///|
// pending is allocated before admission/DONE logic. Capture all deltas with
// their event, so the next core launch cannot replace the completed segment's
// statistics. A clear has priority over a simultaneous segment completion.
fn chain_statistics(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  accept : @wire.Signal,
  end_segment : @wire.Signal,
  values : Array[(UInt64, @wire.Signal)],
  pending : @wire.RegisterHandle,
) -> Array[(UInt64, @wire.Signal)] raise {
  b.connect_next(pending, b.bit_or(accept, end_segment))
  let clear = b.register_in(d, accept, reset~)
  let captured = values.map(pair => (pair.0, b.register_in(d, pair.1, reset~)))
  let registers = []
  for (offset, delta) in captured {
    let width = delta.signal_type().width().bits()
    assert_true(width == 32 || width == 64)
    let sum = b.register_state_in(d, @wire.uint(width), reset~)
    let added = if width == 64 {
      add_counter64(b, sum.value(), delta)
    } else {
      b.add(sum.value(), delta)
    }
    update(b, sum, pending.value(), b.mux(clear, n(b, width, 0UL), added))
    if width == 64 {
      registers.push((offset, b.slice(sum.value(), 31, 0)))
      registers.push((offset + 4UL, b.slice(sum.value(), 63, 32)))
    } else {
      registers.push((offset, sum.value()))
    }
  }
  registers
}

///|
/// Observe successful scalar DDR writes within one armed, contiguous FP32
/// vector. The ordered store stream makes "first maximum" deterministic.
fn streaming_argmax(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  writable : @wire.Signal,
  config_address : @wire.Signal,
  config_data : @wire.Signal,
  committed : @wire.Signal,
  address : @wire.Signal,
  value : @wire.Signal,
  pipeline~ : ArgmaxCommitPipe? = None,
  transaction~ : ArgmaxTransaction? = None,
  config_offset~ : UInt64 = 0x44UL,
  transaction_control~ : Bool = true,
) -> (@wire.Signal, Array[(UInt64, @wire.Signal)]) raise {
  let length = b.register_state_in(d, @wire.uint(18), reset~)
  let base = b.register_state_in(d, @wire.uint(32), reset~)
  let end_addr = b.register_state_in(d, @wire.uint(32), reset~)
  let next_addr = b.register_state_in(d, @wire.uint(32), reset~)
  let seen = b.register_state_in(d, @wire.uint(18), reset~)
  let best = b.register_state_in(d, @wire.uint(32), reset~)
  let index = b.register_state_in(d, @wire.uint(18), reset~)
  let invalid = b.register_state_in(d, @wire.bits(1), reset~)
  let set_length = both(b, [
    writable,
    eq(b, config_address, config_offset),
    b.less_equal(config_data, n(b, 32, 151936UL)),
  ])
  let limit = b.add(
    b.zero_extend(config_data, 33),
    b.shift_left(b.zero_extend(length.value(), 33), n(b, 33, 2UL)),
  )
  let arm = both(b, [
    writable,
    eq(b, config_address, config_offset + 4UL),
    eq(b, b.slice(config_data, 1, 0), 0UL),
    b.bit_not(eq(b, length.value(), 0UL)),
    b.less_equal(limit, n(b, 33, 0x80000000UL)),
  ])
  update(b, length, set_length, b.truncate(config_data, 18))
  update(b, base, arm, config_data)
  let clear = b.bit_or(set_length, arm)
  let flush = if transaction is Some(t) {
    if transaction_control {
      b.connect_next(
        t.active,
        b.mux(
          any(b, [clear, t.abort, t.finish]),
          n(b, 1, 0UL),
          b.bit_or(t.active.value(), t.begin),
        ),
      )
    }
    b.bit_or(clear, t.abort)
  } else {
    clear
  }
  let (committed, address, value) = if pipeline is Some(p) {
    b.connect_next(p.captured, b.bit_and(p.committed, b.bit_not(flush)))
    (p.captured.value(), p.address, p.value)
  } else {
    (committed, address, value)
  }
  update(b, end_addr, clear, b.mux(arm, b.truncate(limit, 32), n(b, 32, 0UL)))
  let hit = both(b, [
    committed,
    b.greater_equal(address, base.value()),
    b.less_than(address, end_addr.value()),
  ])
  let finite = b.bit_not(eq(b, b.slice(value, 30, 23), 255UL))
  let valid = both(b, [hit, finite, b.equal(address, next_addr.value())])
  let bad = b.bit_and(hit, b.bit_not(valid))
  b.connect_next(
    invalid,
    observer_checkpoint(
      b,
      d,
      reset,
      invalid.value(),
      b.mux(clear, n(b, 1, 0UL), b.bit_or(invalid.value(), bad)),
      transaction,
    ),
  )
  b.connect_next(
    next_addr,
    observer_checkpoint(
      b,
      d,
      reset,
      next_addr.value(),
      b.mux(
        arm,
        config_data,
        b.mux(valid, b.add(next_addr.value(), n(b, 32, 4UL)), next_addr.value()),
      ),
      transaction,
    ),
  )
  b.connect_next(
    seen,
    observer_checkpoint(
      b,
      d,
      reset,
      seen.value(),
      b.mux(
        clear,
        n(b, 18, 0UL),
        b.mux(valid, b.add(seen.value(), n(b, 18, 1UL)), seen.value()),
      ),
      transaction,
    ),
  )
  // Both signed zeros have one ordering key. Negative floats sort in
  // reverse magnitude order, positive floats in forward magnitude order.
  let key = b.mux(
    eq(b, b.slice(value, 30, 0), 0UL),
    n(b, 32, 0x80000000UL),
    b.mux(
      b.slice(value, 31, 31),
      b.bit_not(value),
      b.bit_xor(value, n(b, 32, 0x80000000UL)),
    ),
  )
  let (candidate, key, ordinal, first) = if pipeline is Some(p) {
    b.connect_next(p.prepared, b.bit_and(valid, b.bit_not(flush)))
    (
      // A simultaneous clear makes best/index private by clearing seen and
      // both valid stages. The first new candidate overwrites both registers
      // unconditionally. Avoid a host-config path into this feedback enable.
      p.prepared.value(),
      b.register_in(d, key, reset~),
      b.register_in(d, seen.value(), reset~),
      b.register_in(d, eq(b, seen.value(), 0UL), reset~),
    )
  } else {
    (valid, key, seen.value(), eq(b, seen.value(), 0UL))
  }
  let win = both(b, [candidate, b.bit_or(first, b.less_than(best.value(), key))])
  b.connect_next(
    best,
    observer_checkpoint(
      b,
      d,
      reset,
      best.value(),
      b.mux(win, key, best.value()),
      transaction,
    ),
  )
  b.connect_next(
    index,
    observer_checkpoint(
      b,
      d,
      reset,
      index.value(),
      b.mux(win, ordinal, index.value()),
      transaction,
    ),
  )
  let complete = both(b, [
    b.equal(seen.value(), length.value()),
    b.bit_not(eq(b, seen.value(), 0UL)),
    b.bit_not(invalid.value()),
    if pipeline is Some(p) {
      b.bit_not(p.pending)
    } else {
      n(b, 1, 1UL)
    },
  ])
  let complete = if transaction is Some(t) {
    b.bit_and(complete, b.bit_not(t.pending))
  } else {
    complete
  }
  let registers = [
    (config_offset, b.zero_extend(length.value(), 32)),
    (config_offset + 4UL, base.value()),
    (
      config_offset + 8UL,
      b.mux(complete, b.zero_extend(index.value(), 32), n(b, 32, 0xffffffffUL)),
    ),
  ]
  if config_offset == 0x44UL {
    registers.push((0x94UL, n(b, 32, 1UL)))
  }
  (clear, registers)
}

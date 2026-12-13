///|
/// Experimental fast-clock command expander for one to three causal inputs.
/// Counts 1 and 2 leave unused phases idle. A stall skips to the next turn
/// of the same phase because the MAC feedback registers always advance.
/// Clear cancels a held packet. The consumer must also invalidate its MAC
/// and in-flight result tags on cancellation.
pub fn triple_vector_issue() -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("qwen_triple_vector_issue")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let rst = b.synchronous_reset(reset, 0UL)
  fn input(name : String, width : Int32) -> @wire.Signal raise {
    let s = b.input(
      name,
      if width == 1 {
        @wire.bits(1)
      } else {
        @wire.uint(width)
      },
    )
    b.input_timing(s, SampledIn(d.id()))
    s
  }
  fn output(name : String, s : @wire.Signal) -> Unit raise {
    let p = b.output(name, s.signal_type())
    b.output_timing(p, ProducedIn(d.id()))
    b.connect(p, s)
  }
  let clear = input("clear", 1)
  let running = input("running", 1)
  let valid = input("input_valid", 1)
  let count = input("input_count", 2)
  let row = input("input_row", 3)
  let ring = b.register_state_in(d, @wire.uint(5), reset=rst)
  let active = b.register_state_in(d, @wire.bits(1), reset=rst)
  let held = b.register_state_in(d, @wire.bits(1), reset=rst)
  let vector = b.register_state_in(d, @wire.uint(2), reset=rst)
  let width = b.register_state_in(d, @wire.uint(2), reset=rst)
  let base = b.register_state_in(d, @wire.uint(5), reset=rst)
  let phase = b.add(base.value(), b.zero_extend(vector.value(), 5))
  let live = all(b, [
    running,
    b.bit_not(clear),
    b.bit_not(b.reset_asserted(reset)),
  ])
  let fire = all(b, [live, held.value(), b.equal(ring.value(), phase)])
  let next_vector = b.add(vector.value(), u(b, 2, 1UL))
  let finish = b.bit_and(fire, b.equal(next_vector, width.value()))
  let ready = all(b, [
    live,
    b.bit_or(b.bit_not(held.value()), finish),
    b.bit_or(b.bit_not(valid), b.not_equal(count, u(b, 2, 0UL))),
  ])
  let take = b.bit_and(ready, valid)
  let zero = b.constant(@wire.bits(1), 0UL)
  b.connect_next(active, b.mux(clear, zero, b.bit_or(active.value(), take)))
  let wrap = b.equal(
    ring.value(),
    u(b, 5, (TRIPLE_MAC_ROW_SLOTS - 1).to_uint64()),
  )
  b.connect_next(
    ring,
    b.mux(
      either(b, [clear, b.bit_not(active.value()), wrap]),
      u(b, 5, 0UL),
      b.add(ring.value(), u(b, 5, 1UL)),
    ),
  )
  b.connect_next(
    held,
    b.mux(
      clear,
      zero,
      b.bit_or(take, b.bit_and(held.value(), b.bit_not(finish))),
    ),
  )
  b.connect_next(
    vector,
    b.mux(
      b.bit_or(clear, finish),
      u(b, 2, 0UL),
      b.mux(fire, next_vector, vector.value()),
    ),
  )
  b.connect_next(width, b.mux(take, count, width.value()))
  let r = b.zero_extend(row, 5)
  let three_r = b.add(r, b.shift_left(r, u(b, 1, 1UL)))
  b.connect_next(base, b.mux(take, three_r, base.value()))
  fn hold(s : @wire.Signal) -> @wire.Signal raise {
    let reg = b.register_state_in(d, s.signal_type(), reset=rst)
    b.connect_next(reg, b.mux(take, s, reg.value()))
    reg.value()
  }
  let a0 = hold(input("activation0", 32))
  let a1 = hold(input("activation1", 32))
  let a2 = hold(input("activation2", 32))
  output(
    "activation",
    b.mux(
      bit(b, vector.value(), 1),
      a2,
      b.mux(bit(b, vector.value(), 0), a1, a0),
    ),
  )
  output("input_ready", ready)
  output("issue", fire)
  output("ring", ring.value())
  output("slot", phase)
  output("first", hold(input("input_first", 1)))
  output("last", hold(input("input_last", 1)))
  for i in 0..<32 {
    output("mac_weight\{i}", hold(input("weight\{i}", 32)))
  }
  b.finish()
}

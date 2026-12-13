///|
/// Experimental fast-domain issue expander. A shared weight packet owns two
/// activations. Eight row groups use sixteen of the existing eighteen MAC
/// feedback phases. This module does not implement a CDC or board capability.
pub fn paired_vector_issue(
  single_vector_fallback~ : Bool = false,
) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new(
    if single_vector_fallback {
      "qwen_paired_vector_issue_fallback"
    } else {
      "qwen_paired_vector_issue"
    },
  )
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
  fn reg(width : Int32) -> @wire.RegisterHandle raise {
    b.register_state_in(
      d,
      if width == 1 {
        @wire.bits(1)
      } else {
        @wire.uint(width)
      },
      reset=rst,
    )
  }
  let clear = input("clear", 1)
  let running = input("running", 1)
  let valid = input("input_valid", 1)
  let row = input("input_row", 3)
  let first = input("input_first", 1)
  let last = input("input_last", 1)
  let a0 = input("activation0", 32)
  let a1 = input("activation1", 32)
  let weights = Array::makei(32, i => input("weight\{i}", 32))
  let ring = reg(5)
  let held = reg(1)
  let half = reg(1)
  let row_q = reg(3)
  let paired_input = if single_vector_fallback {
    Some(input("input_pair", 1))
  } else {
    None
  }
  let paired_q = if single_vector_fallback { Some(reg(1)) } else { None }
  let paired = paired_q.map(r => r.value())
  let live = all(b, [
    running,
    b.bit_not(clear),
    b.bit_not(b.reset_asserted(reset)),
  ])
  let base = b.add(
    b.shift_left(b.zero_extend(row_q.value(), 5), u(b, 1, 1UL)),
    b.zero_extend(b.reinterpret(bit(b, row_q.value(), 2), @wire.uint(1)), 5),
  )
  let phase = b.add(
    base,
    b.zero_extend(b.reinterpret(half.value(), @wire.uint(1)), 5),
  )
  let fire = all(b, [live, held.value(), b.equal(ring.value(), phase)])
  let finish = b.bit_and(
    fire,
    if single_vector_fallback {
      b.bit_or(b.bit_not(paired.unwrap()), half.value())
    } else {
      half.value()
    },
  )
  let ready = all(b, [live, b.bit_or(b.bit_not(held.value()), finish)])
  let take = b.bit_and(ready, valid)
  if paired_q is Some(r) {
    b.connect_next(r, b.mux(take, paired_input.unwrap(), r.value()))
  }
  b.connect_next(
    ring,
    b.mux(
      b.bit_or(clear, b.equal(ring.value(), u(b, 5, 17UL))),
      u(b, 5, 0UL),
      b.add(ring.value(), u(b, 5, 1UL)),
    ),
  )
  b.connect_next(
    held,
    b.mux(
      clear,
      b.constant(@wire.bits(1), 0UL),
      b.bit_or(take, b.bit_and(held.value(), b.bit_not(finish))),
    ),
  )
  b.connect_next(
    half,
    b.mux(
      b.bit_or(clear, finish),
      b.constant(@wire.bits(1), 0UL),
      b.bit_or(half.value(), fire),
    ),
  )
  b.connect_next(row_q, b.mux(take, row, row_q.value()))
  fn hold(x : @wire.Signal) -> @wire.Signal raise {
    let r = b.register_state_in(d, x.signal_type(), reset=rst)
    b.connect_next(r, b.mux(take, x, r.value()))
    r.value()
  }
  let a0_q = hold(a0)
  let a1_q = hold(a1)
  output("input_ready", ready)
  output("issue", fire)
  output(
    "slot",
    if single_vector_fallback {
      b.mux(
        paired.unwrap(),
        cat(b, row_q.value(), half.value()),
        b.zero_extend(row_q.value(), 4),
      )
    } else {
      cat(b, row_q.value(), half.value())
    },
  )
  output("phase", phase)
  output("ring", ring.value())
  output("first", hold(first))
  output("last", hold(last))
  output("activation", b.mux(half.value(), a1_q, a0_q))
  for i, w in weights {
    output("mac_weight\{i}", hold(w))
  }
  b.finish()
}

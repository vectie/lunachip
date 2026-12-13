///|
test "matrix return capture preserves all lanes, continuous slots, ReadOld and fault cancellation" {
  let b = @wire.ModuleBuilder::new("matrix_result_capture_fixture")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let rs = b.input("reset", @wire.reset())
  b.input_timing(rs, SampledIn(d.id()))
  fn input(name : String, width : Int32) -> @wire.Signal raise {
    let x = b.input(
      name,
      if width == 1 {
        @wire.bits(1)
      } else {
        @wire.uint(width)
      },
    )
    b.input_timing(x, SampledIn(d.id()))
    x
  }
  let incoming = input("incoming", 1)
  let healthy = input("healthy", 1)
  let permit = all(b, [healthy, b.bit_not(b.reset_asserted(rs))])
  let slot = input("slot", 3)
  let read_slot = input("read_slot", 3)
  let words = Array::makei(64, i => input("data" + i.to_string(), 32))
  let (valid, stored_slot, stored_words) = capture_ordered_result(
    b,
    d,
    b.synchronous_reset(rs, 0UL),
    b.bit_and(incoming, permit),
    permit,
    slot,
    words,
  )
  for lane in 0..<64 {
    let mem = b.synchronous_memory(
      "result" + lane.to_string(),
      @wire.uint(32),
      8,
      d,
      read_write_policy=ReadOld,
      multi_write_policy=Reject,
    )
    b.memory_write(mem, "return", stored_slot, stored_words[lane], enable=valid)
    let read = b.memory_read(
      mem,
      "inspect",
      read_slot,
      enable=b.bit_not(b.reset_asserted(rs)),
      enable_behavior=HoldLast,
    )
    let out = b.output("read" + lane.to_string(), @wire.uint(32))
    b.output_timing(out, ProducedIn(d.id()))
    b.connect(out, read)
  }
  let design = b.finish()
  let sim = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  let memory = Array::makei(8, _ => Array::make(64, 0UL))
  let initialized = Array::make(8, false)
  let mut pending : (Int32, Array[UInt64])? = None
  let mut checked = 0
  for cycle in 0..<540 {
    let resetting = cycle == 0 || (cycle > 12 && cycle % 53 == 0)
    let healthy = cycle <= 12 || cycle % 31 != 0
    let accepting = cycle > 0 && (cycle <= 8 || cycle % 7 != 0)
    let permit = !resetting && healthy
    let slot = (cycle - 1 + 8) % 8
    let read_slot = (cycle + cycle / 8) % 8
    let values = Array::makei(64, i => {
      cycle.to_uint64() * 65537UL + i.to_uint64() * 257UL + 0x80000000UL
    })
    put("reset", 1, if resetting { 1UL } else { 0UL })
    put("healthy", 1, if healthy { 1UL } else { 0UL })
    put("incoming", 1, if accepting { 1UL } else { 0UL })
    put("slot", 3, slot.to_uint64())
    put("read_slot", 3, read_slot.to_uint64())
    for i, value in values {
      put("data" + i.to_string(), 32, value)
    }
    sim.rising_edge("clock")
    // ReadOld observes the pre-commit RAM, including same-slot collisions.
    if !resetting && initialized[read_slot] {
      for lane in 0..<64 {
        let observed = sim.output("read" + lane.to_string())
        assert_true(observed.is_fully_known())
        assert_eq(
          observed.value_bits(),
          memory[read_slot][lane],
          msg="cycle=\{cycle} lane=\{lane}",
        )
        checked += 1
      }
    }
    if permit && pending is Some((previous_slot, previous_words)) {
      memory[previous_slot] = previous_words
      initialized[previous_slot] = true
    }
    pending = if permit && accepting { Some((slot, values)) } else { None }
  }
  assert_true(checked > 32000)
  println(
    "MATRIX_RESULT_CAPTURE_PASS edges540 lanes64 II1 ReadOld reset_fault_cancel",
  )
}

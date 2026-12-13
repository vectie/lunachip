///|
test "shared adaptive E13 pipeline matches fixed decoder every cycle" {
  let b = @wire.ModuleBuilder::new("shared_e13_equivalence")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let rst = b.synchronous_reset(reset, 0UL)
  let clear = input(b, d, "clear", 1)
  let running = input(b, d, "running", 1)
  let valid = input(b, d, "valid", 1)
  let last = input(b, d, "last", 1)
  let ready = input(b, d, "ready", 1)
  let words = Array::makei(32, i => input(b, d, "word\{i}", 32))
  let old = e13_stream(b, d, rst, clear, running, valid, last, words, ready)
  let next = adaptive_stream(
    b,
    d,
    rst,
    clear,
    running,
    n(b, 8, 0x50UL),
    valid,
    last,
    words,
    ready,
  )
  let equal = both(
    b,
    [
      b.equal(old.ready, next.decoded.ready),
      b.equal(old.valid, next.decoded.valid),
      b.equal(old.last, next.decoded.last),
      b.equal(old.bad_last, next.decoded.bad_last),
      b.bit_not(next.bad_format),
    ] +
    Array::makei(32, i => b.equal(old.words[i], next.decoded.words[i])),
  )
  out(b, d, "equivalent", equal)
  out(b, d, "input_ready", next.decoded.ready)
  out(b, d, "output_valid", next.decoded.valid)
  let hw = b.finish()
  let emitted = @sv.emit_design(@ir.Design::single("shared-e13/v1", hw))
  if @env.get_env_var("LUNACHIP_SHARED_E13_PRINT") == Some("1") {
    println("SHARED-E13-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "SHARED-E13-PORT " + entry.source_name() + " " + entry.identifier(),
        )
      }
    }
    println("SHARED-E13-SV-BEGIN")
    println(emitted.source())
    println("SHARED-E13-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      sim.set_input(
        name,
        @wave.LogicValue::from_uint64(
          width=node.signal_type().width().bits(),
          value=0UL,
        ),
      )
    }
  }
  let mut seed = 0x71b89c52U
  let mut accepted = 0
  let mut delivered = 0
  for tick in 0..<4096 {
    seed = seed * 1664525U + 1013904223U
    let warming = tick < 2
    // First cover sustained one-packet-per-cycle output, then arbitrary
    // backpressure, invalid LAST, interrupted live periods, clears and resets.
    let continuous = tick >= 2 && tick < 1026
    for
      (name, value) in [
        ("reset", warming || (tick > 1026 && tick % 97 == 0)),
        ("clear", !continuous && seed % 23U == 0U),
        ("running", continuous || seed % 7U != 0U),
        ("valid", continuous || seed % 5U != 0U),
        ("last", seed % 13U == 0U),
        ("ready", continuous || seed % 11U < 7U),
      ] {
      sim.set_input(
        name,
        @wave.LogicValue::from_uint64(
          width=1,
          value=if value { 1UL } else { 0UL },
        ),
      )
    }
    for i in 0..<32 {
      seed = seed * 1664525U + 1013904223U
      sim.set_input(
        "word\{i}",
        @wave.LogicValue::from_uint64(width=32, value=seed.to_uint64()),
      )
    }
    sim.settle()
    if tick > 1 {
      assert_eq(sim.output("equivalent").value_bits(), 1UL, msg="cycle \{tick}")
    }
    if continuous {
      accepted += sim.output("input_ready").value_bits().to_int()
      delivered += sim.output("output_valid").value_bits().to_int()
    }
    sim.apply_event(
      @sim.TimestampEvent::checked(
        @sim.SimulationTime::from_uint64(tick.to_uint64()),
        [],
        [@ir.ClockDomainId::new(0)],
      ),
    )
  }
  assert_eq(accepted, 832)
  assert_eq(delivered, 1023)
}

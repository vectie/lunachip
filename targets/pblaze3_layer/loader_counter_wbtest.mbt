///|
test "private loader clear preserves every visible counter transition" {
  let b = @wire.ModuleBuilder::new("loader_counter_transition_equivalence")
  let raw = b.input("raw", @wire.uint(32))
  let pending = b.input("pending", @wire.bits(1))
  let clear = b.input("clear", @wire.bits(1))
  let inc = b.input("increment", @wire.bits(1))
  let reset = b.input("reset", @wire.bits(1))
  let before = b.mux(pending, n(b, 32, 0UL), raw)
  let old = b.mux(
    b.bit_or(reset, clear),
    n(b, 32, 0UL),
    b.mux(inc, b.add(before, n(b, 32, 1UL)), before),
  )
  let next = loader_counter_private_next(b, raw, pending, inc)
  let new = b.mux(b.bit_or(reset, clear), n(b, 32, 0UL), next)
  b.connect(b.output("old", @wire.uint(32)), old)
  b.connect(b.output("new", @wire.uint(32)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_LOADER_COUNTER_PRINT") == Some("1") {
    let emitted = @sv.emit_design(
      @ir.Design::single("loader-counter-transition/v1", hw),
    )
    println("LOADER-COUNTER-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "LOADER-COUNTER-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("LOADER-COUNTER-SV-BEGIN")
    println(emitted.source())
    println("LOADER-COUNTER-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  for raw in [0UL, 1UL, 0x7fffffffUL, 0xfffffffeUL, 0xffffffffUL] {
    for flags in 0..<16 {
      sim.set_input("raw", @wave.LogicValue::from_uint64(width=32, value=raw))
      for i, name in ["pending", "clear", "increment", "reset"] {
        sim.set_input(
          name,
          @wave.LogicValue::from_uint64(
            width=1,
            value=(flags.to_uint64() >> i) & 1UL,
          ),
        )
      }
      sim.settle()
      assert_eq(sim.output("new"), sim.output("old"))
      assert_eq(sim.output("equivalent").value_bits(), 1UL)
    }
  }
}

///|
test "loader clear pipeline has identical cycle observations across continuous clears stalls and reset" {
  let b = @wire.ModuleBuilder::new("loader_counter_continuous")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let rs = b.input("reset", @wire.reset())
  b.input_timing(rs, SampledIn(d.id()))
  let reset = b.synchronous_reset(rs, 0UL)
  let clear = input(b, d, "clear", 1)
  let inc = input(b, d, "increment", 1)
  for (name, pipelined) in [("old", false), ("new", true)] {
    let counter = LoaderCounter::new(b, d, reset, pipelined)
    counter.bind(b, clear, inc)
    out(b, name, counter.value())
  }
  let sim = @sim.Simulator::prepare(b.finish())
  let mut expected = 0UL
  let mut seed = 17U
  for edge in 0..<6003 {
    seed = seed * 1664525U + 1013904223U
    let reset = edge % 257 == 0
    let clear = edge % 97 < 5 || (seed & 31U) == 0U
    let inc = (seed & 128U) != 0U
    for
      (name, value) in [("reset", reset), ("clear", clear), ("increment", inc)] {
      sim.set_input(
        name,
        @wave.LogicValue::from_uint64(
          width=1,
          value=if value { 1UL } else { 0UL },
        ),
      )
    }
    sim.rising_edge("clock")
    expected = if reset || clear {
      0UL
    } else if inc {
      expected + 1UL
    } else {
      expected
    }
    assert_eq(sim.output("new").value_bits(), expected)
    assert_eq(sim.output("new"), sim.output("old"))
  }
  println(
    "LOADER_COUNTER_VISIBLE_EXACT_PASS edges=6003 extra_visible_latency=0",
  )
}

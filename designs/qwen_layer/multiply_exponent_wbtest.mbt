///|
test "prepared multiplier exponent retains three edges and exact reset tail" {
  let b = @wire.ModuleBuilder::new("multiply_exponent_equivalence")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let rs = b.input("reset", @wire.reset())
  let a = b.input("a", @wire.uint(8))
  let c = b.input("c", @wire.uint(8))
  for port in [rs, a, c] {
    b.input_timing(port, SampledIn(d.id()))
  }
  let reset = b.synchronous_reset(rs, 0UL)
  let normalized_a = b.mux(b.equal(a, u(b, 8, 0UL)), u(b, 8, 1UL), a)
  let normalized_c = b.mux(b.equal(c, u(b, 8, 0UL)), u(b, 8, 1UL), c)
  let mut old = b.sub(
    b.add(
      b.reinterpret(b.zero_extend(normalized_a, 11), @wire.sint(11)),
      b.reinterpret(b.zero_extend(normalized_c, 11), @wire.sint(11)),
    ),
    signed_constant(b, 126),
  )
  for _ in 0..<3 {
    old = b.register_in(d, old, reset~)
  }
  let new = prepared_multiply_exponent(b, d, reset, a, c)
  for
    (name, value) in [
      ("old", old),
      ("new", new),
      ("equivalent", b.equal(old, new)),
    ] {
    let out = b.output(name, value.signal_type())
    b.output_timing(out, ProducedIn(d.id()))
    b.connect(out, value)
  }
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_MULTIPLY_EXPONENT_PRINT") == Some("1") {
    let emitted = @sv.emit_design(
      @ir.Design::single("multiply-exponent/v1", hw),
    )
    println("MULTIPLY-EXPONENT-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "MULTIPLY-EXPONENT-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("MULTIPLY-EXPONENT-SV-BEGIN")
    println(emitted.source())
    println("MULTIPLY-EXPONENT-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  put("clock", 1, 0UL)
  put("a", 8, 0UL)
  put("c", 8, 0UL)
  put("reset", 1, 1UL)
  sim.rising_edge("clock")
  // Exhaustive pairs drain for five reset-free edges before the reset stress
  // sequence starts. Every edge also compares the exact reset tail.
  for cycle in 0..<66563 {
    let pair = if cycle < 65536 { cycle } else { cycle * 7919 }
    put("a", 8, pair.to_uint64() & 255UL)
    put("c", 8, (pair.to_uint64() >> 8) & 255UL)
    put("reset", 1, if cycle >= 65536 && cycle % 7 < 2 { 1UL } else { 0UL })
    sim.rising_edge("clock")
    assert_true(sim.output("new").is_fully_known())
    assert_eq(sim.output("new"), sim.output("old"), msg="edge=\{cycle}")
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
  println(
    "MULTIPLY_EXPONENT_RETIME_PASS pairs65536 edges66563 latency3 II1 exact_reset_tail",
  )
}

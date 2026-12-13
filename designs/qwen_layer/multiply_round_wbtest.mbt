///|
test "multiply lookahead rounding preserves all exponent encodings and RNE boundaries" {
  let b = @wire.ModuleBuilder::new("multiply_round_equivalence")
  let sign = b.input("sign", @wire.bits(1))
  let exponent = b.input("exponent", @wire.sint(11))
  let sig = b.input("sig", @wire.uint(27))
  let old = pack(b, sign, exponent, sig, compact_shift=true)
  let new = multiply_pack_lookahead(b, sign, exponent, sig)
  b.connect(b.output("old", @wire.uint(32)), old)
  b.connect(b.output("new", @wire.uint(32)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_MULTIPLY_ROUND_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("multiply-round/v1", hw))
    println("MULTIPLY-ROUND-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "MULTIPLY-ROUND-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("MULTIPLY-ROUND-SV-BEGIN")
    println(emitted.source())
    println("MULTIPLY-ROUND-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  // Every signed exponent, both signs, normalized/unnormalized significands,
  // exact halves, carries, subnormal promotion and eleven-bit wraparound.
  for exponent in 0..<2048 {
    put("exponent", 11, exponent.to_uint64())
    for sign in [0UL, 1UL] {
      put("sign", 1, sign)
      for
        sig in [
          0UL, 1UL, 3UL, 4UL, 5UL, 7UL, 0x3fffffbUL, 0x3fffffcUL, 0x3fffffdUL, 0x3ffffffUL,
          0x4000000UL, 0x4000004UL, 0x400000cUL, 0x7fffffbUL, 0x7fffffcUL, 0x7ffffffUL,
        ] {
        put("sig", 27, sig)
        sim.settle()
        assert_eq(sim.output("new"), sim.output("old"))
        assert_eq(sim.output("equivalent").value_bits(), 1UL)
      }
    }
  }
}

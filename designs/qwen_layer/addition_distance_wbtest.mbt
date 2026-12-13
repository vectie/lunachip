///|
test "parallel addition distance preserves bounded cancellation normalization" {
  let b = @wire.ModuleBuilder::new("addition_distance_equivalence")
  let sig = b.input("significand", @wire.uint(27))
  let exponent = b.input("exponent", @wire.uint(9))
  let (old_value, old_exp) = addition_normalize(b, sig, exponent)
  let (new_value, new_exp) = addition_normalize(
    b,
    sig,
    exponent,
    parallel_count=true,
  )
  let old = cat(b, old_value, old_exp)
  let new = cat(b, new_value, new_exp)
  b.connect(b.output("old", @wire.uint(36)), old)
  b.connect(b.output("new", @wire.uint(36)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_ADDITION_DISTANCE_PRINT") == Some("1") {
    let emitted = @sv.emit_design(
      @ir.Design::single("addition-distance/v1", hw),
    )
    println("ADDITION-DISTANCE-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "ADDITION-DISTANCE-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("ADDITION-DISTANCE-SV-BEGIN")
    println(emitted.source())
    println("ADDITION-DISTANCE-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  let mask = 0x7ffffffUL
  let mut random = 0x1234567UL
  for i in 0..<4608 {
    random = (random * 6364136223846793005UL + 1442695040888963407UL) & mask
    let value = if i < 512 {
      0UL
    } else if i < 1024 {
      1UL << ((i - 512) % 27)
    } else if i < 1536 {
      mask >> ((i - 1024) % 27)
    } else {
      random
    }
    sim.set_input(
      "significand",
      @wave.LogicValue::from_uint64(width=27, value~),
    )
    sim.set_input(
      "exponent",
      @wave.LogicValue::from_uint64(width=9, value=i.to_uint64() & 511UL),
    )
    sim.settle()
    assert_eq(sim.output("new"), sim.output("old"))
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
  println(
    "ADDITION_DISTANCE_BINARY_BITS_PASS cases4608 full27_and_unsigned9 no_added_edge",
  )
}

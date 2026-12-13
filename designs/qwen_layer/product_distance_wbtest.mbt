///|
test "parallel product distance preserves full normalization and exponent" {
  let b = @wire.ModuleBuilder::new("product_distance_equivalence")
  let product = b.input("product", @wire.uint(48))
  let exponent = b.input("exponent", @wire.sint(11))
  let (old_value, old_exp) = fast_normalize_product(b, product, exponent)
  let (new_value, new_exp) = fast_normalize_product(
    b,
    product,
    exponent,
    parallel_count=true,
  )
  let old = cat(b, old_value, b.reinterpret(old_exp, @wire.uint(11)))
  let new = cat(b, new_value, b.reinterpret(new_exp, @wire.uint(11)))
  b.connect(b.output("old", @wire.uint(59)), old)
  b.connect(b.output("new", @wire.uint(59)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_PRODUCT_DISTANCE_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("product-distance/v1", hw))
    println("PRODUCT-DISTANCE-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "PRODUCT-DISTANCE-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("PRODUCT-DISTANCE-SV-BEGIN")
    println(emitted.source())
    println("PRODUCT-DISTANCE-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  let mask = 0xffffffffffffUL
  let mut random = 0x123456789abcUL
  for i in 0..<4200 {
    random = (random * 6364136223846793005UL + 1442695040888963407UL) & mask
    let sig = if i == 0 {
      0UL
    } else if i <= 48 {
      1UL << (i - 1)
    } else if i <= 96 {
      mask >> (i - 49)
    } else {
      random
    }
    sim.set_input("product", @wave.LogicValue::from_uint64(width=48, value=sig))
    sim.set_input(
      "exponent",
      @wave.LogicValue::from_uint64(width=11, value=i.to_uint64() & 2047UL),
    )
    sim.settle()
    assert_eq(sim.output("new"), sim.output("old"))
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
  println(
    "PRODUCT_DISTANCE_BINARY_BITS_PASS cases4200 full48_and_signed11 no_added_edge",
  )
}

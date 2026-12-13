///|
test "split product merge normalization preserves all result and exponent bits" {
  let b = @wire.ModuleBuilder::new("product_retime_equivalence")
  let low = b.input("low", @wire.uint(36))
  let high = b.input("high", @wire.uint(36))
  let exponent = b.input("exponent", @wire.sint(11))
  let merged = b.add(b.zero_extend(low, 48), cat(b, high, u(b, 12, 0UL)))
  let (old_value, old_exp) = fast_normalize_product(b, merged, exponent)
  let (coarse, count) = coarse_normalize_product(
    b,
    merge_product_halves(b, low, high),
  )
  let (new_value, new_exp) = fine_normalize_product(b, coarse, count, exponent)
  let old = cat(b, old_value, b.reinterpret(old_exp, @wire.uint(11)))
  let new = cat(b, new_value, b.reinterpret(new_exp, @wire.uint(11)))
  b.connect(b.output("old", @wire.uint(59)), old)
  b.connect(b.output("new", @wire.uint(59)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_PRODUCT_RETIME_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("product-retime/v1", hw))
    println("PRODUCT-RETIME-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "PRODUCT-RETIME-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("PRODUCT-RETIME-SV-BEGIN")
    println(emitted.source())
    println("PRODUCT-RETIME-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  let mask = 0xfffffffffUL
  let mut random = 0x123456789UL
  for i in 0..<8400 {
    random = (random * 6364136223846793005UL + 1442695040888963407UL) & mask
    let lo = if i == 0 || (i > 36 && i <= 72) {
      0UL
    } else if i <= 36 {
      1UL << (i - 1)
    } else {
      random
    }
    random = (random * 6364136223846793005UL + 1442695040888963407UL) & mask
    let hi = if i <= 36 {
      0UL
    } else if i <= 72 {
      1UL << (i - 37)
    } else if i % 3 == 0 {
      mask
    } else {
      random
    }
    for
      (name, width, value) in [
        ("low", 36, lo),
        ("high", 36, hi),
        ("exponent", 11, i.to_uint64() & 2047UL),
      ] {
      sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
    }
    sim.settle()
    assert_eq(sim.output("new"), sim.output("old"))
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
  println(
    "PRODUCT_RETIME_BINARY_BITS_PASS cases8400 partial36x2_signed11 no_added_edge",
  )
}

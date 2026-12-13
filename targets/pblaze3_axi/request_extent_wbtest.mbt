///|
test "carry save request extent equals original for arbitrary 36 bit operands" {
  let b = @wire.ModuleBuilder::new("request_extent_equivalence")
  let base = b.input("base", @wire.uint(36))
  let stride = b.input("stride", @wire.uint(36))
  let long = b.input("long", @wire.bits(1))
  let old = b.add(
    b.add(base, b.mul_low(stride, n(b, 36, 15UL))),
    b.mux(long, n(b, 36, 511UL), n(b, 36, 127UL)),
  )
  let new = compact_request_extent(b, base, stride, long)
  b.connect(b.output("old", @wire.uint(36)), old)
  b.connect(b.output("new", @wire.uint(36)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_REQUEST_EXTENT_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("request-extent/v1", hw))
    println("REQUEST-EXTENT-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "REQUEST-EXTENT-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("REQUEST-EXTENT-SV-BEGIN")
    println(emitted.source())
    println("REQUEST-EXTENT-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  let mut seed = 0xbb67ae8584caa73bUL
  let mask = 0xfffffffffUL
  let edges = [0UL, 1UL, 127UL, 512UL, 0x7fffffffUL, mask]
  for i in 0..<10003 {
    seed = seed * 6364136223846793005UL + 1442695040888963407UL
    let x = if i < 72 { edges[i / 12] } else { seed & mask }
    seed = seed * 6364136223846793005UL + 1442695040888963407UL
    let y = if i < 72 { edges[i / 2 % 6] } else { seed & mask }
    let flag = i.to_uint64() & 1UL
    for
      (name, width, value) in [
        ("base", 36, x),
        ("stride", 36, y),
        ("long", 1, flag),
      ] {
      sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
    }
    sim.settle()
    assert_eq(
      sim.output("new").value_bits(),
      (x + 15UL * y + (if flag == 1UL { 511UL } else { 127UL })) & mask,
    )
    assert_eq(sim.output("new"), sim.output("old"))
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
}

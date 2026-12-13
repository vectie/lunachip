///|
test "speculative FP32 alignment preserves every selected sticky bit" {
  let b = @wire.ModuleBuilder::new("addition_alignment_equivalence")
  let a = b.input("a", @wire.uint(32))
  let c = b.input("b", @wire.uint(32))
  let swap = b.less_than(field(b, a, 30, 0), field(b, c, 30, 0))
  let x = b.mux(swap, c, a)
  let y = b.mux(swap, a, c)
  let xe = field(b, x, 30, 23)
  let ye = field(b, y, 30, 23)
  let xn = b.not_equal(xe, u(b, 8, 0UL))
  let yn = b.not_equal(ye, u(b, 8, 0UL))
  let ex = b.mux(xn, xe, u(b, 8, 1UL))
  let ey = b.mux(yn, ye, u(b, 8, 1UL))
  let small = cat(
    b,
    cat(b, b.reinterpret(yn, @wire.uint(1)), field(b, y, 22, 0)),
    u(b, 3, 0UL),
  )
  let old = compact_jam27(b, small, b.sub(ex, ey))
  let new = speculative_add_small(b, a, c, swap)
  b.connect(b.output("old", @wire.uint(27)), old)
  b.connect(b.output("new", @wire.uint(27)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let hw = b.finish()
  if @env.get_env_var("LUNACHIP_ADDITION_ALIGN_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("addition-align/v1", hw))
    println("ADDITION-ALIGN-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "ADDITION-ALIGN-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("ADDITION-ALIGN-SV-BEGIN")
    println(emitted.source())
    println("ADDITION-ALIGN-SV-END")
  }
  let sim = @sim.Simulator::prepare(hw)
  let mut seed = 0x10203040U
  let edges = [
    0U, 0x80000000U, 1U, 0x80000001U, 0x007fffffU, 0x00800000U, 0x3f800000U, 0x7f7fffffU,
    0x7f800000U, 0xff800000U, 0x7fc00001U, 0xffffffffU,
  ]
  for i in 0..<10003 {
    seed = seed * 1664525U + 1013904223U
    let x = if i < 144 { edges[i / 12] } else { seed }
    seed = seed * 1664525U + 1013904223U
    let y = if i < 144 { edges[i % 12] } else { seed }
    for (name, value) in [("a", x), ("b", y)] {
      sim.set_input(
        name,
        @wave.LogicValue::from_uint64(width=32, value=value.to_uint64()),
      )
    }
    sim.settle()
    assert_eq(sim.output("new"), sim.output("old"))
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
}

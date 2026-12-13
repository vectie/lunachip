///|
test "counter carry selection preserves unsigned 64 bit addition" {
  let b = @wire.ModuleBuilder::new("counter_add_equivalence")
  let a = b.input("a", @wire.uint(64))
  let c = b.input("b", @wire.uint(64))
  let old = b.add(a, c)
  let new = add_counter64(b, a, c)
  b.connect(b.output("old", @wire.uint(64)), old)
  b.connect(b.output("new", @wire.uint(64)), new)
  b.connect(b.output("equivalent", @wire.bits(1)), b.equal(old, new))
  let design = b.finish()
  if @env.get_env_var("LUNACHIP_COUNTER_ADD_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("counter-add/v1", design))
    println("COUNTER-ADD-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "COUNTER-ADD-PORT " + entry.source_name() + " " + entry.identifier(),
        )
      }
    }
    println("COUNTER-ADD-SV-BEGIN")
    println(emitted.source())
    println("COUNTER-ADD-SV-END")
  }
  let sim = @sim.Simulator::prepare(design)
  let mut seed = 0xbb67ae8584caa73bUL
  let edges = [
    0UL, 1UL, 0xffffffffUL, 0x100000000UL, 0xffffffff00000000UL, 0xffffffffffffffffUL,
  ]
  for i in 0..<10003 {
    seed = seed * 6364136223846793005UL + 1442695040888963407UL
    let x = if i < 36 { edges[i / 6] } else { seed }
    seed = seed * 6364136223846793005UL + 1442695040888963407UL
    let y = if i < 36 { edges[i % 6] } else { seed }
    for (name, value) in [("a", x), ("b", y)] {
      sim.set_input(name, @wave.LogicValue::from_uint64(width=64, value~))
    }
    sim.settle()
    assert_eq(sim.output("new").value_bits(), x + y)
    assert_eq(sim.output("new"), sim.output("old"))
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
}

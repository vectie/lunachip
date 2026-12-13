///|
test "bounded LOAD line predicate retains every legal request boundary" {
  let b = @wire.ModuleBuilder::new("load_line_bound_proof")
  let count = b.input("count", @wire.uint(32))
  let cursor = b.input("cursor", @wire.uint(32))
  let expected = b.greater_equal(b.sub(count, cursor), u(b, 32, 32UL))
  let actual = load_line_full_block(b, count, cursor)
  let legal = all(b, [
    b.greater_equal(count, u(b, 32, 1UL)),
    b.less_equal(count, u(b, 32, 4096UL)),
    b.less_than(cursor, count),
  ])
  b.connect(b.output("block", @wire.bits(1)), actual)
  b.connect(
    b.output("equivalent", @wire.bits(1)),
    b.bit_or(b.bit_not(legal), b.equal(actual, expected)),
  )
  let hardware = b.finish()
  let simulation = @sim.Simulator::prepare(hardware)
  for n in [1, 31, 32, 33, 63, 64, 65, 127, 128, 129, 4095, 4096] {
    for i in [0, 1, 30, 31, 32, n - 33, n - 32, n - 31, n - 1] {
      if i < 0 || i >= n {
        continue
      }
      simulation.set_input(
        "count",
        @wave.LogicValue::from_uint64(width=32, value=n.to_uint64()),
      )
      simulation.set_input(
        "cursor",
        @wave.LogicValue::from_uint64(width=32, value=i.to_uint64()),
      )
      simulation.settle()
      let value = simulation.output("block")
      assert_true(value.is_fully_known())
      assert_eq(value.value_bits(), if n - i >= 32 { 1UL } else { 0UL })
      assert_eq(simulation.output("equivalent").value_bits(), 1UL)
    }
  }
  if @env.get_env_var("LUNACHIP_LOAD_LINE_PROOF_PRINT") == Some("1") {
    let emitted = @sv.emit_design(
      @ir.Design::single("bounded-line/v1", hardware),
    )
    println("LOAD-LINE-PROOF-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is OutputPort && entry.source_name() == "equivalent" {
        println("LOAD-LINE-PROOF-PORT " + entry.identifier())
      }
    }
    println("LOAD-LINE-SV-BEGIN")
    println(emitted.source())
    println("LOAD-LINE-SV-END")
  }
}

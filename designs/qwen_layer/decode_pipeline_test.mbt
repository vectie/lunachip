///|
test "registered descriptor admission rejects every reserved field and reset cancels pending admission" {
  let design = deep_add_machine(
    true,
    pipeline_decode=true,
    staged_weight_geometry=true,
    lossless_e14=true,
  )
  let s = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let v = s.output(name)
    assert_true(v.is_fully_known(), msg=name)
    v.value_bits()
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  for broken in [11, 12, 13, 14, 15, -1] {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("program_write", 1, 1UL)
    let row = [
      4UL, 8192UL, 0UL, 0UL, 64UL, 1024UL, 1UL, 1024UL, 1024UL, 0UL, 2UL, 0UL, 0UL,
      0UL, 0UL, 0UL,
    ]
    for i, word in row {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, if i == broken { 1UL } else { word })
      s.rising_edge("clock")
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 1UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let mut fetch_edges = 0
    while get("state") != 3UL && fetch_edges < 40 {
      assert_eq(get("ddr_request_valid"), 0UL)
      s.rising_edge("clock")
      fetch_edges += 1
    }
    assert_eq(get("state"), 3UL)
    // Check decision captures now, but none of its effects may commit yet.
    s.rising_edge("clock")
    assert_eq(get("state"), 3UL)
    assert_eq(get("ddr_request_valid"), 0UL)
    if broken == -1 {
      put("reset", 1, 1UL)
      s.rising_edge("clock")
      put("reset", 1, 0UL)
      for _ in 0..<3 {
        s.rising_edge("clock")
        assert_eq(get("state"), 0UL)
        assert_eq(get("ddr_request_valid"), 0UL)
        assert_eq(get("mac_issue"), 0UL)
      }
    } else {
      s.rising_edge("clock")
      assert_eq(get("fault"), 1UL)
      assert_eq(get("error"), 1UL)
      assert_eq(get("ddr_request_valid"), 0UL)
      assert_eq(get("mac_issue"), 0UL)
    }
  }
}

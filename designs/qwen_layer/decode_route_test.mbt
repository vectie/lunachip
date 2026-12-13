///|
test "prefetched descriptor routing preserves exact eligibility and admission latency" {
  let design = deep_add_machine(
    true,
    pipeline_decode=true,
    staged_weight_geometry=true,
    lossless_e14=true,
    pipeline_weight_fill=true,
    pipeline_matrix_ports=true,
    lookahead_multiply_pack=true,
    staged_multiply_round=true,
  )
  let s = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let value = s.output(name)
    assert_true(value.is_fully_known(), msg=name)
    value.value_bits()
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  // op,dst,a,b,n,k,flags,next state. Both sides of alias and length
  // boundaries matter: staging must not select a different execution path.
  let cases = [
    [1UL, 128UL, 0UL, 0UL, 4UL, 1UL, 0UL, 29UL],
    [1UL, 128UL, 0UL, 0UL, 3UL, 1UL, 0UL, 4UL],
    [1UL, 0UL, 0UL, 0UL, 8UL, 1UL, 0UL, 29UL],
    [1UL, 8UL, 0UL, 0UL, 8UL, 1UL, 0UL, 29UL],
    [1UL, 7UL, 0UL, 0UL, 8UL, 1UL, 0UL, 4UL],
    [1UL, 0UL, 8UL, 0UL, 8UL, 1UL, 0UL, 29UL],
    [1UL, 0UL, 7UL, 0UL, 8UL, 1UL, 0UL, 4UL],
    [3UL, 0UL, 0UL, 4UL, 8UL, 1UL, 1UL, 4UL],
    [3UL, 0UL, 0UL, 8UL, 8UL, 1UL, 1UL, 29UL],
    [9UL, 128UL, 0UL, 0UL, 64UL, 1UL, 0UL, 24UL],
    [9UL, 0UL, 0UL, 0UL, 64UL, 1UL, 0UL, 24UL],
    [9UL, 1UL, 0UL, 0UL, 64UL, 1UL, 0UL, 4UL],
    [6UL, 128UL, 0UL, 0UL, 8UL, 1UL, 0UL, 29UL],
    [6UL, 128UL, 0UL, 0UL, 8UL, 1UL, 1UL, 4UL],
    [4UL, 8192UL, 0UL, 0UL, 64UL, 1024UL, 2UL, 18UL],
    [4UL, 0UL, 8192UL, 0UL, 64UL, 1024UL, 2UL, 18UL],
  ]
  for index, c in cases {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("program_write", 1, 1UL)
    let words = [
      c[0],
      c[1],
      c[2],
      c[3],
      c[4],
      c[5],
      1UL,
      c[5],
      1024UL,
      0UL,
      c[6],
      0UL,
      0UL,
      0UL,
      0UL,
      0UL,
    ]
    for i, word in words {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, word)
      s.rising_edge("clock")
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 1UL)
    put("unary_legacy", 1, 0UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let mut edges = 0
    while get("state") != 3UL && edges < 40 {
      assert_eq(get("ddr_request_valid"), 0UL)
      s.rising_edge("clock")
      edges += 1
    }
    assert_eq(get("state"), 3UL, msg="fetch case \{index}")
    s.rising_edge("clock")
    assert_eq(get("state"), 3UL, msg="same admission latency")
    // This live input is intentionally NOT part of the prefetched checks.
    put("unary_legacy", 1, 1UL)
    s.rising_edge("clock")
    assert_eq(get("state"), c[7], msg="route case \{index}")
    assert_eq(get("fault"), 0UL, msg="route fault \{index}")
  }
  // Opposite consecutive routes catch use of a previous descriptor's
  // eligibility. Complete both copies and HALT without an intervening reset.
  for lengths in [[4UL, 3UL], [3UL, 4UL]] {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("scratch_write", 1, 1UL)
    for i in 0..<4 {
      put("scratch_address", 15, i.to_uint64())
      put("scratch_data", 32, 0x3f800000UL)
      s.rising_edge("clock")
    }
    put("scratch_write", 1, 0UL)
    put("program_write", 1, 1UL)
    for descriptor in 0..<3 {
      let words = if descriptor == 2 {
        Array::make(16, 0UL)
      } else {
        [
          1UL,
          (64 + descriptor * 64).to_uint64(),
          0UL,
          0UL,
          lengths[descriptor],
          1UL,
          1UL,
          1UL,
          0UL,
          0UL,
          0UL,
          0UL,
          0UL,
          0UL,
          0UL,
          0UL,
        ]
      }
      for i, word in words {
        put("program_address", 15, (descriptor * 16 + i).to_uint64())
        put("program_data", 32, word)
        s.rising_edge("clock")
      }
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 3UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    for length in lengths {
      let mut edges = 0
      while get("state") != 3UL && edges < 600 {
        s.rising_edge("clock")
        edges += 1
        assert_eq(get("fault"), 0UL)
      }
      assert_eq(get("state"), 3UL)
      s.rising_edge("clock")
      assert_eq(get("state"), 3UL)
      s.rising_edge("clock")
      assert_eq(get("state"), if length == 4UL { 29UL } else { 4UL })
    }
    let mut drain = 0
    while get("state") != 14UL && drain < 600 {
      s.rising_edge("clock")
      drain += 1
      assert_eq(get("fault"), 0UL)
    }
    assert_eq(get("state"), 14UL)
  }
  println(
    "DESCRIPTOR_ROUTE_PREFETCH_PASS cases16 consecutive_opposite_routes2 no_extra_admission_edge",
  )
}

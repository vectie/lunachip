///|
test "descriptor geometry settles before first request without extra cycles and preserves fault priority" {
  let designs = [false, true].map(staged => {
    deep_add_machine(true, staged_weight_geometry=staged, lossless_e14=true)
  })
  let units = designs.map(design => @sim.Simulator::prepare(design))
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    for s in units {
      s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
    }
  }
  fn get(s : @sim.Simulator, name : String) -> UInt64 raise {
    let value = s.output(name)
    assert_true(value.is_fully_known(), msg=name)
    value.value_bits()
  }
  fn compare() -> Unit raise {
    for
      name in [
        "state", "busy", "fault", "error", "ddr_request_valid", "mac_issue", "mac_flush",
      ] {
      assert_eq(get(units[0], name), get(units[1], name), msg=name)
    }
    if get(units[0], "ddr_request_valid") == 1UL {
      for
        name in [
          "ddr_request_address", "ddr_request_data", "ddr_request_write", "ddr_request_wide",
        ] {
        assert_eq(get(units[0], name), get(units[1], name), msg=name)
      }
    }
  }
  fn edge() -> Unit raise {
    for s in units {
      s.rising_edge("clock")
    }
    compare()
  }
  for node in designs[0].nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  for
    (n, k, flags, address) in [
      (16UL, 64UL, 1UL, 128UL),
      (32UL, 1024UL, 0UL, 1024UL),
      (96UL, 1024UL, 0UL, 1024UL),
      (64UL, 1024UL, 0UL, 512UL),
      (64UL, 1024UL, 2UL, 1024UL),
      (128UL, 1024UL, 2UL, 1024UL),
      (256UL, 2048UL, 2UL, 2048UL),
      (384UL, 2048UL, 2UL, 2048UL),
      (512UL, 2048UL, 2UL, 2048UL),
      (1024UL, 3072UL, 0UL, 4096UL),
      (64UL, 1024UL, 3UL, 0UL),
      (64UL, 1024UL, 2UL, 512UL),
    ] {
    put("reset", 1, 1UL)
    edge()
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("ddr_response_valid", 1, 0UL)
    put("ddr_response_last", 1, 0UL)
    put("ddr_request_ready", 1, 0UL)
    put("program_write", 1, 1UL)
    let descriptor = [
      4UL, 8192UL, 0UL, 0UL, n, k, 1UL, k, address, 0UL, flags, 0UL, 0UL, 0UL, 0UL,
      0UL,
    ]
    for i, word in descriptor {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, word)
      edge()
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 1UL)
    put("start", 1, 1UL)
    edge()
    put("start", 1, 0UL)
    for _ in 0..<40 {
      edge()
    }
    let invalid = flags == 3UL || (flags == 2UL && address == 512UL)
    assert_eq(get(units[1], "fault"), if invalid { 1UL } else { 0UL })
    assert_eq(
      get(units[1], "ddr_request_valid"),
      if invalid {
        0UL
      } else {
        1UL
      },
    )
    if !invalid {
      // A held request must stay identical, then an early LAST must abort
      // on the same edge, without issuing a product from partial weights.
      for _ in 0..<4 {
        edge()
      }
      put("ddr_request_ready", 1, 1UL)
      edge()
      put("ddr_request_ready", 1, 0UL)
      put("ddr_response_valid", 1, 1UL)
      put("ddr_response_last", 1, 1UL)
      edge()
      assert_eq(get(units[1], "fault"), 1UL)
      assert_eq(get(units[1], "error"), 4UL)
      assert_eq(get(units[1], "mac_issue"), 0UL)
    }
  }
}

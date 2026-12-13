///|
test "registered core returns keep all lanes aligned at one beat per edge" {
  let h = Harness::new(pipeline_core_returns=true)
  h.tick()
  h.set("c_ddr_request_valid", 1, 1UL)
  h.set("c_ddr_request_line", 1, 1UL)
  h.set("c_ddr_request_burst", 1, 1UL)
  h.set("c_ddr_request_wide", 1, 1UL)
  h.set("c_ddr_request_address", 32, 0x1000UL)
  h.tick()
  h.set("c_ddr_request_valid", 1, 0UL)
  h.set("ddr_request_ready", 1, 1UL)
  h.tick()
  h.set("ddr_request_ready", 1, 0UL)
  for beat in 0..<4 {
    h.set("ddr_response_valid", 1, 1UL)
    h.set("ddr_response_last", 1, if beat == 3 { 1UL } else { 0UL })
    for lane in 0..<8 {
      let name = "ddr_response_data" +
        (if lane == 0 { "" } else { lane.to_string() })
      h.set(name, 32, (beat * 100 + lane + 1).to_uint64())
    }
    assert_eq(
      h.get("ddr_response_valid_to_core"),
      if beat == 0 {
        0UL
      } else {
        1UL
      },
    )
    h.tick()
    assert_eq(h.get("ddr_response_valid_to_core"), 1UL)
    assert_eq(h.get("memory_healthy_to_core"), 1UL)
    assert_eq(
      h.get("ddr_response_last_to_core"),
      if beat == 3 {
        1UL
      } else {
        0UL
      },
    )
    for lane in 0..<8 {
      let name = "ddr_response_data" +
        (if lane == 0 { "" } else { lane.to_string() })
      assert_eq(h.get(name + "_to_core"), (beat * 100 + lane + 1).to_uint64())
    }
  }
  h.set("ddr_response_valid", 1, 0UL)
  h.tick()
  assert_eq(h.get("ddr_response_valid_to_core"), 0UL)
  assert_eq(h.get("memory_healthy_to_core"), 1UL)
}

///|
test "registered core returns align faults and malformed LAST with health and flush on reset" {
  for kind in 0..<4 {
    let h = Harness::new(pipeline_core_returns=true)
    h.tick()
    h.set("c_ddr_request_valid", 1, 1UL)
    h.set("c_ddr_request_address", 32, 0x1000UL)
    h.tick()
    h.set("c_ddr_request_valid", 1, 0UL)
    h.set("ddr_request_ready", 1, 1UL)
    h.tick()
    h.set("ddr_request_ready", 1, 0UL)
    h.set("ddr_response_valid", 1, 1UL)
    h.set("ddr_response_data", 32, 0xdeadbeefUL)
    h.set("ddr_response_last", 1, if kind == 0 { 0UL } else { 1UL })
    h.set("ddr_response_fault", 2, if kind == 1 { 2UL } else { 0UL })
    if kind == 2 {
      h.set("memory_healthy", 1, 0UL)
    }
    if kind == 3 {
      h.set("reset", 1, 1UL)
    }
    assert_eq(h.get("ddr_response_valid_to_core"), 0UL)
    h.tick()
    assert_eq(
      h.get("ddr_response_valid_to_core"),
      if kind == 3 {
        0UL
      } else {
        1UL
      },
    )
    assert_eq(
      h.get("memory_healthy_to_core"),
      if kind == 1 {
        1UL
      } else {
        0UL
      },
    )
    assert_eq(
      h.get("ddr_response_fault_to_core"),
      if kind == 1 {
        2UL
      } else {
        0UL
      },
    )
    if kind != 3 {
      assert_eq(h.get("ddr_response_data_to_core"), 0xdeadbeefUL)
    }
    h.set("ddr_response_valid", 1, 0UL)
    h.set("reset", 1, 1UL)
    h.tick()
    h.set("reset", 1, 0UL)
    assert_eq(h.get("ddr_response_valid_to_core"), 0UL)
    assert_eq(h.get("memory_healthy_to_core"), 0UL)
  }
}

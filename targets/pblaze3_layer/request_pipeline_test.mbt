///|
test "registered store fill keeps consecutive packets aligned before request acceptance" {
  let h = Harness::new(pipeline_memory_requests=true, store_bursts=true)
  for index in 0..<64 {
    h.set("c_store_fill_valid", 1, 1UL)
    h.set("c_store_fill_index", 6, index.to_uint64())
    h.set("c_store_word", 32, 0x3f800000UL + index.to_uint64())
    assert_eq(
      h.get("ddr_request_fill_valid"),
      if index == 0 {
        0UL
      } else {
        1UL
      },
    )
    if index > 0 {
      assert_eq(h.get("ddr_request_fill_index"), (index - 1).to_uint64())
      assert_eq(
        h.get("ddr_request_fill_data"),
        0x3f800000UL + (index - 1).to_uint64(),
      )
    }
    h.tick()
  }
  h.set("c_store_fill_valid", 1, 0UL)
  h.set("c_store_word", 32, 0xdeadbeefUL)
  h.set("c_ddr_request_valid", 1, 1UL)
  h.set("c_ddr_request_write", 1, 1UL)
  h.set("c_ddr_request_line", 1, 1UL)
  h.set("c_ddr_request_burst", 1, 1UL)
  h.set("c_ddr_request_address", 32, 0x1000UL)
  h.set("ddr_request_ready", 1, 1UL)
  assert_eq(h.get("ddr_request_fill_index"), 63UL)
  assert_eq(h.get("ddr_request_fill_data"), 0x3f80003fUL)
  assert_eq(h.get("ddr_request_valid"), 0UL)
  h.tick() // Bridge can consume the final fill word on this edge.
  h.set("c_ddr_request_valid", 1, 0UL)
  assert_eq(h.get("ddr_request_fill_valid"), 0UL)
  for _ in 0..<2 {
    assert_eq(h.get("ddr_request_valid"), 0UL)
    h.tick()
  }
  assert_eq(h.get("ddr_request_valid"), 1UL)
  assert_eq(h.get("ddr_request_address"), 0x1000UL)
  h.set("c_store_fill_valid", 1, 1UL)
  h.set("reset", 1, 1UL)
  h.tick()
  h.set("reset", 1, 0UL)
  h.set("c_store_fill_valid", 1, 0UL)
  for _ in 0..<4 {
    assert_eq(h.get("ddr_request_fill_valid"), 0UL)
    assert_eq(h.get("ddr_request_valid"), 0UL)
    h.tick()
  }
  println("STORE_FILL_PACKET_PIPELINE_PASS words=64 interval=1 reset=cancel")
}

///|
test "registered request fields retain one owner and stable payload under bridge stalls" {
  let h = Harness::new(pipeline_memory_requests=true)
  h.set("c_ddr_request_valid", 1, 1UL)
  h.set("c_ddr_request_write", 1, 1UL)
  h.set("c_ddr_request_address", 32, 0x1234UL)
  h.set("c_ddr_request_data", 32, 0xdeadbeefUL)
  assert_eq(h.get("ddr_request_ready_to_core"), 1UL)
  h.tick()
  h.set("c_ddr_request_valid", 1, 0UL)
  h.set("c_ddr_request_address", 32, 0x9876UL)
  h.set("c_ddr_request_data", 32, 0x12345678UL)
  assert_eq(h.get("ddr_request_valid"), 0UL)
  assert_eq(h.get("ddr_request_ready_to_core"), 0UL)
  h.tick() // queued descriptor becomes the sole DDR owner
  assert_eq(h.get("ddr_request_valid"), 0UL)
  h.tick() // outgoing fields have settled
  for _ in 0..<5 {
    assert_eq(h.get("ddr_request_valid"), 1UL)
    assert_eq(h.get("ddr_request_write"), 1UL)
    assert_eq(h.get("ddr_request_address"), 0x1234UL)
    assert_eq(h.get("ddr_request_data"), 0xdeadbeefUL)
    assert_eq(h.get("ddr_request_ready_to_core"), 0UL)
    h.tick()
  }
  h.set("ddr_request_ready", 1, 1UL)
  h.tick()
  h.set("ddr_request_ready", 1, 0UL)
  assert_eq(h.get("ddr_request_valid"), 0UL)
  assert_eq(h.get("observe_issued"), 1UL)
  h.set("ddr_response_valid", 1, 1UL)
  h.set("ddr_response_last", 1, 1UL)
  h.tick()
  h.set("ddr_response_valid", 1, 0UL)
  assert_eq(h.get("observe_owner"), 0UL)
  assert_eq(h.get("ddr_request_ready_to_core"), 1UL)
}

///|
test "request capture rejects malformed packets before DDR and gates prepared fields on faults" {
  for kind in 0..<3 {
    let h = Harness::new(
      pipeline_memory_requests=true,
      pipeline_core_returns=true,
    )
    h.tick()
    h.set("c_ddr_request_valid", 1, 1UL)
    h.set("c_ddr_request_line", 1, if kind == 0 { 1UL } else { 0UL })
    h.set("c_ddr_request_address", 32, 0x1000UL)
    h.tick()
    h.set("c_ddr_request_valid", 1, 0UL)
    h.set("c_ddr_request_line", 1, 0UL)
    if kind == 0 {
      assert_eq(h.get("observe_protocol"), 1UL)
      h.tick()
      assert_eq(h.get("memory_healthy_to_core"), 0UL)
    } else {
      h.tick()
      h.tick()
      assert_eq(h.get("ddr_request_valid"), 1UL)
      if kind == 1 {
        h.set("memory_healthy", 1, 0UL)
      } else {
        // An unsolicited reply before external request acceptance is fatal.
        h.set("ddr_response_valid", 1, 1UL)
        h.set("ddr_response_last", 1, 1UL)
      }
    }
    assert_eq(h.get("ddr_request_valid"), 0UL)
    h.tick()
    assert_eq(h.get("observe_issued"), 0UL)
    assert_eq(h.get("ddr_request_valid"), 0UL)
  }
}

///|
test "reset cancels queued and prepared requests without a late DDR command" {
  for edges in 0..<3 {
    let h = Harness::new(pipeline_memory_requests=true)
    h.set("c_ddr_request_valid", 1, 1UL)
    h.set("c_ddr_request_address", 32, 0x1000UL)
    h.tick()
    h.set("c_ddr_request_valid", 1, 0UL)
    for _ in 0..<edges {
      h.tick()
    }
    h.set("reset", 1, 1UL)
    h.tick()
    h.set("reset", 1, 0UL)
    for _ in 0..<4 {
      h.tick()
      assert_eq(h.get("ddr_request_valid"), 0UL)
      assert_eq(h.get("observe_owner"), 0UL)
      assert_eq(h.get("observe_issued"), 0UL)
    }
  }
}

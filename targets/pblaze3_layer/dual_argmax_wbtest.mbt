///|
test "DUV1 two argmax observers isolate configuration and rollback" {
  let hw = store_observer_fixture(dual=true)
  let s = @sim.Simulator::prepare(hw)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    argmax_put(s, name, width, value)
  }
  fn get(name : String) -> UInt64 raise {
    argmax_get(s, name)
  }
  fn edge() -> Unit raise {
    s.rising_edge("clock")
  }
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  put("reset", 1, 1UL)
  edge()
  put("reset", 1, 0UL)
  put("configure", 1, 1UL)
  for
    (offset, data) in [
      (0x44UL, 4UL),
      (0x48UL, 0x1000UL),
      (0x2d0UL, 4UL),
      (0x2d4UL, 0x2000UL),
    ] {
    put("config_address", 32, offset)
    put("config_data", 32, data)
    edge()
  }
  put("configure", 1, 0UL)
  for trial in 0..<3 {
    let lane = if trial == 0 { 0 } else { 1 }
    let fail_attempt = trial == 1
    put("begin", 1, 1UL)
    for i in 0..<4 {
      put("commit", 1, 1UL)
      put(
        "address",
        32,
        0x1000UL + lane.to_uint64() * 0x1000UL + i.to_uint64() * 4UL,
      )
      let value = if fail_attempt {
        0x7fc00001UL
      } else if i == (if lane == 0 { 1 } else { 2 }) {
        0x40000000UL
      } else {
        0x3f800000UL
      }
      put("value", 32, value)
      edge()
      put("begin", 1, 0UL)
      assert_eq(get("pending"), 1UL)
    }
    put("commit", 1, 0UL)
    for _ in 0..<3 {
      edge()
    }
    assert_eq(
      get(if lane == 0 { "csr_76" } else { "csr_728" }),
      0xffffffffUL,
      msg="uncommitted result stays private",
    )
    put(if fail_attempt { "failed" } else { "finish" }, 1, 1UL)
    edge()
    put("failed", 1, 0UL)
    put("finish", 1, 0UL)
    for _ in 0..<3 {
      edge()
    }
    assert_eq(get("pending"), 0UL)
    assert_eq(
      get("csr_76"),
      1UL,
      msg="first result retained while second is retried",
    )
    assert_eq(get("csr_728"), if trial == 2 { 2UL } else { 0xffffffffUL })
  }
  // Rearming only lane one invalidates its old result, without touching lane zero.
  put("configure", 1, 1UL)
  put("config_address", 32, 0x2d4UL)
  put("config_data", 32, 0x3000UL)
  edge()
  put("configure", 1, 0UL)
  edge()
  assert_eq(get("csr_76"), 1UL)
  assert_eq(get("csr_728"), 0xffffffffUL)
  put("reset", 1, 1UL)
  edge()
  assert_eq(get("csr_76"), 0xffffffffUL)
  assert_eq(get("csr_728"), 0xffffffffUL)
}

///|
test "E142 admits only its paired layout and aborts malformed weight responses before issue" {
  for
    (eager, contiguous, subtile, paired_e13, adaptive_weights) in [
      (false, false, false, false, false),
      (true, false, false, false, false),
      (true, true, false, false, false),
      (true, true, true, false, false),
      (true, true, true, true, false),
      (true, true, true, true, true),
    ] {
    let design = deep_add_machine(
      true,
      lossless_e14=true,
      context16=true,
      eager_stripe_prefetch=eager,
      contiguous_weights=contiguous,
      subtile_weights=subtile,
      paired_e13~,
      adaptive_weights~,
      pipeline_weight_fill=subtile,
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
    for
      (rows, columns, flag, address, valid) in [
        (64UL, 1024UL, 4UL, 1024UL, true),
        (384UL, 2048UL, 4UL, 2048UL, true),
        (1024UL, 3072UL, 4UL, 4096UL, true),
        (4096UL, 1024UL, 4UL, 1024UL, true),
        (64UL, 1024UL, 0UL, 1024UL, false),
        (64UL, 1024UL, 2UL, 1024UL, false),
        (64UL, 1024UL, 4UL, 512UL, false),
        (64UL, 512UL, 4UL, 1024UL, false),
        (32UL, 1024UL, 4UL, 1024UL, false),
        (64UL, 1024UL, 6UL, 1024UL, false),
      ] {
      let flag = if adaptive_weights && flag == 4UL {
        8UL
      } else if paired_e13 && flag == 4UL {
        7UL
      } else if subtile && flag == 4UL {
        6UL
      } else if subtile && flag == 6UL {
        5UL
      } else if contiguous && flag == 4UL {
        5UL
      } else if contiguous && flag == 6UL {
        4UL
      } else {
        flag
      }
      let valid = valid &&
        !(paired_e13 && (flag == 7UL || flag == 8UL) && address % 2048UL != 0UL)
      put("reset", 1, 1UL)
      s.rising_edge("clock")
      put("reset", 1, 0UL)
      put("memory_healthy", 1, 1UL)
      put("ddr_response_valid", 1, 0UL)
      put("ddr_response_last", 1, 0UL)
      put("ddr_request_ready", 1, 0UL)
      put("program_write", 1, 1UL)
      for
        i, word in [
          4UL, 8192UL, 0UL, 0UL, rows, columns, 1UL, columns, address, 0UL, flag,
          0UL, 0UL, 0UL, 0UL, 0UL,
        ] {
        put("program_address", 15, i.to_uint64())
        put("program_data", 32, word)
        s.rising_edge("clock")
      }
      put("program_write", 1, 0UL)
      put("program_count", 12, 1UL)
      put("start", 1, 1UL)
      s.rising_edge("clock")
      put("start", 1, 0UL)
      for _ in 0..<40 {
        s.rising_edge("clock")
      }
      let error = get("error")
      assert_eq(
        get("fault"),
        if valid {
          0UL
        } else {
          1UL
        },
        msg="rows=\{rows} K=\{columns} flag=\{flag} address=\{address} error=\{error}",
      )
      assert_eq(get("ddr_request_valid"), if valid { 1UL } else { 0UL })
      assert_eq(get("mac_issue"), 0UL)
      if valid {
        let request = get("ddr_request_data")
        let initial_address = get("ddr_request_address")
        for _ in 0..<4 {
          s.rising_edge("clock")
          assert_eq(get("ddr_request_data"), request)
          assert_eq(get("ddr_request_address"), initial_address)
        }
        put("ddr_request_ready", 1, 1UL)
        s.rising_edge("clock")
        put("ddr_request_ready", 1, 0UL)
        put("ddr_response_valid", 1, 1UL)
        put("ddr_response_last", 1, 1UL)
        s.rising_edge("clock")
        assert_eq(get("fault"), 1UL)
        assert_eq(get("error"), 4UL)
        assert_eq(get("mac_issue"), 0UL)
      }
    }
    println("E142_ADMISSION_RESET_HELD_REQUEST_BAD_LAST_PASS cases10")
  }
}

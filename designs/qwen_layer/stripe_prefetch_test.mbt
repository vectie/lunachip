///|
test "E142 reuses a weight bank before held MAC retirement without overwriting unread weights" {
  for (eager, contiguous) in [(false, false), (true, false), (true, true)] {
    let design = deep_add_machine(
      true,
      lossless_e14=true,
      context16=true,
      eager_stripe_prefetch=eager,
      contiguous_weights=contiguous,
      pipeline_weight_fill=true,
      pipeline_matrix_ports=true,
      staged_weight_geometry=true,
      pipeline_decode=true,
      pipeline_pointer_check=true,
      pipeline_program_read=true,
      short_reduction_feedback=true,
      eager_weight_reads=true,
    )
    let s = @sim.Simulator::prepare(design)
    fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
      s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
    }
    fn get(name : String) -> UInt64 raise {
      let x = s.output(name)
      assert_true(x.is_fully_known(), msg=name)
      x.value_bits()
    }
    for node in design.nodes() {
      if node.kind() is Input(name) {
        put(name, node.signal_type().width().bits(), 0UL)
      }
    }
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("mac_credit", 1, 1UL)
    put("program_write", 1, 1UL)
    for
      i, value in [
        4UL,
        8192UL,
        0UL,
        0UL,
        64UL,
        1024UL,
        1UL,
        1024UL,
        0x40000000UL,
        0UL,
        if contiguous {
          5UL
        } else {
          4UL
        },
        0UL,
        0UL,
        0UL,
        0UL,
        0UL,
      ] {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, value)
      s.rising_edge("clock")
    }
    for i in 16..<32 {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, 0UL)
      s.rising_edge("clock")
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 2UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let mut requested = 0
    let mut remaining = 0
    let mut received = 0
    let mut issued = 0
    let mut retired = 0
    let mut third_before_retirement = false
    let mut saw_both_full = false
    let mut done = false
    let mut held_address : UInt64? = None
    // Keep retirement held long enough to fill both available future banks.
    // Periodically stall AR and R independently, including around final beats.
    for edge in 0..<5000 {
      let requesting = get("ddr_request_valid") == 1UL
      if requesting {
        if held_address is Some(address) {
          assert_eq(get("ddr_request_address"), address)
        }
        held_address = Some(get("ddr_request_address"))
      }
      let accept = requesting && remaining == 0 && edge % 7 != 3
      put("ddr_request_ready", 1, if accept { 1UL } else { 0UL })
      let response = remaining > 0 && edge % 11 != 4
      put("ddr_response_valid", 1, if response { 1UL } else { 0UL })
      put(
        "ddr_response_last",
        1,
        if response && remaining == 1 {
          1UL
        } else {
          0UL
        },
      )
      // A different BF16 value for each stripe detects premature reuse at the
      // actual bank read port, independently of our dummy return-data source.
      let bits = 0x3f80UL + (requested - 1).max(0).to_uint64() * 128UL
      for word in 0..<32 {
        put(
          "ddr_response_data" + (if word == 0 { "" } else { word.to_string() }),
          32,
          bits | (bits << 16),
        )
      }
      let returning = issued >= (retired + 1) * 256 &&
        (retired > 0 || edge >= 1500)
      put("mac_retire", 1, if returning { 1UL } else { 0UL })
      if get("mac_issue") == 1UL {
        assert_eq(get("mac_slot"), 0UL)
        assert_eq(get("mac_first"), if issued == 0 { 1UL } else { 0UL })
        assert_eq(get("mac_last"), if issued % 256 == 255 { 1UL } else { 0UL })
        for row in 0..<64 {
          assert_eq(
            get("mac_weight" + row.to_string()),
            0x3f80UL + (issued / 256).to_uint64() * 128UL,
            msg="eager=\{eager} issue=\{issued} row=\{row}",
          )
        }
        issued += 1
      }
      if accept {
        assert_true(requested < 4, msg="no reads beyond matrix")
        let offset = if contiguous {
          requested.to_uint64() * 32768UL
        } else {
          [0UL, 1024UL, 65536UL, 66560UL][requested]
        }
        assert_eq(get("ddr_request_address"), 0x40000000UL + offset)
        assert_eq(
          get("ddr_request_data"),
          if contiguous {
            0xfa000400UL
          } else {
            0xfa000800UL
          },
        )
        requested += 1
        if requested == 3 && retired == 0 {
          third_before_retirement = true
        }
        assert_false(
          requested == 4 && retired == 0,
          msg="unread next bank cannot be reused",
        )
        held_address = None
      }
      s.rising_edge("clock")
      if response {
        remaining -= 1
        received += 1
      }
      if accept {
        remaining = 256
      }
      if returning {
        retired += 1
      }
      if eager && edge > 1200 && edge < 1500 {
        assert_eq(requested, 3)
        assert_eq(issued, 256)
        saw_both_full = true
      }
      let error = get("error")
      let state = get("state")
      assert_eq(
        get("fault"),
        0UL,
        msg="eager=\{eager} edge=\{edge} error=\{error} state=\{state} requested=\{requested} received=\{received} issued=\{issued} retired=\{retired}",
      )
      if get("busy") == 0UL {
        done = true
        break
      }
    }
    assert_true(done)
    assert_eq(requested, 4)
    assert_eq(received, 1024)
    assert_eq(issued, 1024)
    assert_eq(retired, 4)
    assert_eq(third_before_retirement, eager)
    assert_eq(saw_both_full, eager)
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    assert_eq(get("ddr_request_valid"), 0UL)
    assert_eq(get("mac_issue"), 0UL)
  }
  println("E142_EARLY_BANK_REUSE_HELD_RETIREMENT_EXACT_WEIGHTS_PASS")
}

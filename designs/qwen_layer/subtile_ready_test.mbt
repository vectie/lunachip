///|
fn subtile_ready_check(
  paired_e13~ : Bool = false,
  adaptive_weights~ : Bool = false,
) -> Unit raise {
  let design = deep_add_machine(
    true,
    lossless_e14=true,
    context16=true,
    contiguous_weights=true,
    subtile_weights=true,
    paired_e13~,
    adaptive_weights~,
    eager_stripe_prefetch=true,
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
  fn weight(row : Int32, column : Int32) -> UInt64 {
    0x3f00UL + ((row * 17 + column * 3) % 128).to_uint64()
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  for restart in 0..<2 {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("mac_credit", 1, 1UL)
    put("mac_retire", 1, 0UL)
    put("ddr_response_valid", 1, 0UL)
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
        if adaptive_weights {
          8UL
        } else if paired_e13 {
          7UL
        } else {
          6UL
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
    let mut wait_edges = 0
    let mut early_issue = false
    let mut finished = false
    for edge in 0..<6500 {
      let request = get("ddr_request_valid") == 1UL &&
        remaining == 0 &&
        edge % 7 != 3
      let valid = remaining > 0 &&
        edge % 5 != 2 &&
        (received % 64 != 63 || edge % 17 == 0)
      put("ddr_request_ready", 1, if request { 1UL } else { 0UL })
      put("ddr_response_valid", 1, if valid { 1UL } else { 0UL })
      put(
        "ddr_response_last",
        1,
        if valid && remaining == 1 {
          1UL
        } else {
          0UL
        },
      )
      put("mac_credit", 1, if edge % 13 == 7 { 0UL } else { 1UL })
      let row = received % 64
      let column = received / 64 * 64
      for word in 0..<32 {
        put(
          "ddr_response_data" + (if word == 0 { "" } else { word.to_string() }),
          32,
          weight(row, column + word * 2) |
          (weight(row, column + word * 2 + 1) << 16),
        )
      }
      let returning = issued >= (retired + 1) * 256 &&
        (retired > 0 || edge >= 1700)
      put("mac_retire", 1, if returning { 1UL } else { 0UL })
      if get("subtile_wait") == 1UL {
        wait_edges += 1
      }
      if get("mac_issue") == 1UL {
        early_issue = early_issue || (issued == 0 && received < 256)
        assert_true(
          received >= (issued / 64 + 1) * 64,
          msg="read only a committed complete subtile",
        )
        assert_eq(get("mac_slot"), 0UL)
        assert_eq(get("mac_first"), if issued == 0 { 1UL } else { 0UL })
        assert_eq(get("mac_last"), if issued % 256 == 255 { 1UL } else { 0UL })
        for row in 0..<64 {
          assert_eq(
            get("mac_weight" + row.to_string()),
            weight(row, issued),
            msg="column=\{issued} row=\{row}",
          )
        }
        issued += 1
      }
      if request {
        assert_true(requested < 4)
        assert_eq(
          get("ddr_request_address"),
          0x40000000UL + requested.to_uint64() * 32768UL,
        )
        assert_eq(
          get("ddr_request_data"),
          if adaptive_weights {
            0xf9000400UL
          } else if paired_e13 {
            0xfb000400UL
          } else {
            0xfa000400UL
          },
        )
        requested += 1
      }
      assert_eq(get("fault"), 0UL, msg="edge=\{edge}")
      s.rising_edge("clock")
      if valid {
        received += 1
        remaining -= 1
      }
      if request {
        remaining = 256
      }
      if returning {
        retired += 1
      }
      // Reset while compute has begun but the first bank is still incomplete.
      if restart == 0 && issued >= 64 && received < 256 {
        break
      }
      if get("busy") == 0UL {
        finished = true
        break
      }
    }
    assert_true(early_issue)
    if restart == 0 {
      assert_false(finished)
      assert_true(issued >= 64 && received < 256)
    } else {
      assert_true(finished)
      assert_eq(requested, 4)
      assert_eq(received, 1024)
      assert_eq(issued, 1024)
      assert_eq(retired, 4)
      assert_true(wait_edges > 0)
    }
  }
  println("E144_PARTIAL_READY_ORDERED_BANK_READ_RESET_GAPS_AND_CREDIT_PASS")
}

///|
test "E144 waits for committed subtiles and starts before the complete bank" {
  subtile_ready_check()
}

///|
test "E13 publishes paired tags and preserves subtile issue under reset and credit stalls" {
  subtile_ready_check(paired_e13=true)
}

///|
test "adaptive publishes new demand and prefetch tags with unchanged issue order" {
  subtile_ready_check(paired_e13=true, adaptive_weights=true)
}

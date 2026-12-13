///|
test "single pass STORE retains every write word scalar tail and failed response ownership" {
  for observer in [false, true] {
    let hw = deep_add_machine(true, vector4=true, store_observer=observer)
    let s = @sim.Simulator::prepare(hw)
    fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
      s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
    }
    fn get(name : String) -> UInt64 raise {
      s.settle()
      let v = s.output(name)
      assert_true(v.is_fully_known(), msg=name)
      v.value_bits()
    }
    for node in hw.nodes() {
      if node.kind() is Input(name) {
        put(name, node.signal_type().width().bits(), 0UL)
      }
    }
    for
      (count, offset, fault) in [
        (64, 0, 0),
        (128, 0, 0),
        (65, 0, 0),
        (129, 4, 0),
        (129, 252, 0),
        (128, 0, 1),
        (64, 0, 2),
        (64, 0, 3),
      ] {
      put("reset", 1, 1UL)
      s.rising_edge("clock")
      put("reset", 1, 0UL)
      put("memory_healthy", 1, 1UL)
      put("ddr_request_ready", 1, 0UL)
      put("ddr_response_valid", 1, 0UL)
      put("ddr_response_fault", 2, 0UL)
      put("scratch_write", 1, 1UL)
      for i in 0..<count {
        put("scratch_address", 15, (1024 + i).to_uint64())
        put("scratch_data", 32, 0x3f000000UL + i.to_uint64())
        s.rising_edge("clock")
      }
      put("scratch_write", 1, 0UL)
      let program : Array[Array[UInt32]] = []
      let base = 0x40000000UL + offset.to_uint64()
      emit(
        program,
        15U,
        0U,
        1024U,
        0U,
        count.reinterpret_as_uint(),
        ddr=base.to_uint(),
      )
      emit(program, 0U, 0U, 0U, 0U, 0U)
      put("program_write", 1, 1UL)
      for i, row in program {
        for j, word in row {
          put("program_address", 15, (i * 16 + j).to_uint64())
          put("program_data", 32, word.to_uint64())
          s.rising_edge("clock")
        }
      }
      put("program_write", 1, 0UL)
      put("program_count", 12, 2UL)
      put("start", 1, 1UL)
      s.rising_edge("clock")
      put("start", 1, 0UL)
      let mut pending = 0
      let mut cursor = 0
      let mut fill_count = 0
      let mut bursts = 0
      let mut commits = 0
      let mut stage_edges = 0
      let mut cancelled = false
      let mut complete = false
      for edge in 0..<6000 {
        let response = pending == 1
        let accept = pending == 0 &&
          edge % 5 != 2 &&
          get("ddr_request_valid") == 1UL
        put("ddr_request_ready", 1, if accept { 1UL } else { 0UL })
        put("ddr_response_valid", 1, if response { 1UL } else { 0UL })
        put("ddr_response_last", 1, 1UL)
        put(
          "ddr_response_fault",
          2,
          if response && fault == 1 {
            3UL
          } else {
            0UL
          },
        )
        if fault >= 2 && !cancelled && fill_count == 7 {
          put(
            if fault == 2 {
              "reset"
            } else {
              "memory_healthy"
            },
            1,
            if fault == 2 {
              1UL
            } else {
              0UL
            },
          )
          cancelled = true
        }
        if get("store_fill_valid") == 1UL {
          assert_true(!cancelled || !observer)
          assert_eq(get("store_fill_index"), fill_count.to_uint64())
          assert_eq(
            get("store_word"),
            0x3f000000UL + (cursor + fill_count).to_uint64(),
          )
          assert_eq(
            get("store_commit_address"),
            base + (cursor + fill_count).to_uint64() * 4UL,
          )
          fill_count += 1
        }
        if get("state") == 17UL {
          stage_edges += 1
        }
        if get("store_commit_valid") == 1UL {
          commits += 1
        }
        if accept {
          assert_eq(get("ddr_request_address"), base + cursor.to_uint64() * 4UL)
          assert_eq(get("ddr_request_write"), 1UL)
          if get("ddr_request_line") == 1UL {
            assert_eq(fill_count, 64)
            fill_count = 0
            cursor += 64
            bursts += 1
          } else {
            assert_eq(
              get("ddr_request_data"),
              0x3f000000UL + cursor.to_uint64(),
            )
            cursor += 1
          }
        }
        s.rising_edge("clock")
        if pending > 0 {
          pending -= 1
        }
        if accept {
          pending = 2 + edge % 7
        }
        if get("busy") == 0UL {
          complete = true
          break
        }
      }
      assert_true(complete)
      if fault == 0 {
        assert_eq(get("fault"), 0UL)
        assert_eq(cursor, count)
        assert_eq(stage_edges, bursts * (if observer { 64 } else { 128 }))
        assert_eq(commits, bursts * (if observer { 1 } else { 64 }))
      } else {
        assert_eq(commits, 0)
        if fault != 2 {
          assert_eq(get("fault"), 1UL)
        }
      }
    }
  }
}

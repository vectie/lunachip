///|
test "four-row retirement preserves contexts group transitions fallback and cancellation" {
  let design = deep_add_machine(
    true,
    lossless_e14=true,
    context16=true,
    eager_stripe_prefetch=true,
    pipeline_weight_fill=true,
    pipeline_matrix_ports=true,
    staged_weight_geometry=true,
    pipeline_decode=true,
    pipeline_pointer_check=true,
    pipeline_program_read=true,
    short_reduction_feedback=true,
    eager_weight_reads=true,
    vector4=true,
    row_write4=true,
    state_scratch_mux=true,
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
  for
    (n, dst, cancel) in [
      (2048, 8192, 0),
      (128, 8193, 0),
      (64, 8192, 1),
      (64, 8192, 2),
    ] {
    let group_rows = (n & -n).min(1024)
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("mac_credit", 1, 1UL)
    put("mac_retire", 1, 0UL)
    put("ddr_response_valid", 1, 0UL)
    put("ddr_request_ready", 1, 0UL)
    put("scratch_read", 1, 0UL)
    put("scratch_write", 1, 1UL)
    for i in (dst - 1)..<(dst + n + 1) {
      put("scratch_address", 15, i.to_uint64())
      put("scratch_data", 32, 0x43abcdefUL)
      s.rising_edge("clock")
    }
    put("scratch_write", 1, 0UL)
    let program : Array[Array[UInt32]] = []
    emit(
      program,
      4U,
      dst.reinterpret_as_uint(),
      0U,
      0U,
      n.reinterpret_as_uint(),
      k=1024U,
      ddr=0x40000000U,
      flags=4U,
    )
    // Read all four banks with both operand copies immediately after retirement.
    emit(
      program,
      2U,
      20000U,
      dst.reinterpret_as_uint(),
      dst.reinterpret_as_uint(),
      n.reinterpret_as_uint(),
    )
    emit(program, 0U, 0U, 0U, 0U, 0U)
    put("program_write", 1, 1UL)
    for i, row in program {
      for j, value in row {
        put("program_address", 15, (16 * i + j).to_uint64())
        put("program_data", 32, value.to_uint64())
        s.rising_edge("clock")
      }
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 3UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let queue : Array[(Int32, UInt64, Int32)] = []
    let mut remaining = 0
    let mut issued = 0
    let mut writes = 0
    let mut beats = 0
    let mut requests = 0
    let mut interrupted = false
    let mut completed = false
    for edge in 0..<60000 {
      let accept = remaining == 0 &&
        edge % 7 != 2 &&
        get("ddr_request_valid") == 1UL
      let packet_count = if (get("ddr_request_data") & 0x04000000UL) != 0UL {
        4096
      } else {
        256
      }
      let response = remaining > 0 && edge % 11 != 5
      put("ddr_request_ready", 1, if accept { 1UL } else { 0UL })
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
      for i in 0..<32 {
        put(
          "ddr_response_data" + (if i == 0 { "" } else { i.to_string() }),
          32,
          0x3f803f80UL,
        )
      }
      if get("mac_issue") == 1UL {
        if get("mac_last") == 1UL {
          queue.push(
            (
              edge + 32,
              get("mac_slot"),
              issued / (group_rows * 16) * group_rows,
            ),
          )
        }
        issued += 1
      }
      let returning = !queue.is_empty() && queue[0].0 <= edge
      put("mac_retire", 1, if returning { 1UL } else { 0UL })
      if returning {
        let (_, slot, base) = queue.remove(0)
        put("mac_retired_slot", 4, slot)
        for i in 0..<64 {
          put(
            "mac_sum" + i.to_string(),
            32,
            0x3f800000UL + ((base + i).to_uint64() + 64UL * slot) * 256UL,
          )
        }
      }
      if get("state") == 23UL {
        if cancel != 0 {
          if cancel == 1 {
            put("reset", 1, 1UL)
          } else {
            put("memory_healthy", 1, 0UL)
          }
          interrupted = true
        } else {
          writes += 1
        }
      }
      s.rising_edge("clock")
      if response {
        remaining -= 1
        beats += 1
      }
      if accept {
        remaining = packet_count
        requests += 1
      }
      if interrupted {
        put("reset", 1, 0UL)
        put("mac_retire", 1, 0UL)
        put("ddr_response_valid", 1, 0UL)
        put("ddr_request_ready", 1, 0UL)
        for _ in 0..<30 {
          s.rising_edge("clock")
        }
        completed = true
        break
      }
      assert_eq(
        get("fault"),
        0UL,
        msg="n=\{n} edge=\{edge} state=\{get("state")}",
      )
      if get("busy") == 0UL {
        completed = true
        break
      }
    }
    assert_true(completed)
    if cancel == 0 {
      assert_eq(writes, if dst % 4 == 0 { n / 4 } else { n })
      assert_eq(issued, n * 16)
      assert_eq(beats, n * 16)
      assert_eq(requests, if n % 1024 == 0 { n / 256 } else { n / 16 })
    } else {
      assert_true(interrupted)
    }
    if cancel != 0 {
      put("reset", 1, 1UL)
      s.rising_edge("clock")
      put("reset", 1, 0UL)
    }
    put("memory_healthy", 1, 1UL)
    put("scratch_read", 1, 1UL)
    for i in -1..<=n {
      put("scratch_read_address", 15, (dst + i).to_uint64())
      s.rising_edge("clock")
      let expected = if cancel != 0 || i < 0 || i == n {
        0x43abcdefUL
      } else {
        0x3f800000UL + i.to_uint64() * 256UL
      }
      assert_eq(
        get("scratch_read_data"),
        expected,
        msg="row=\{i} dst=\{dst} cancel=\{cancel}",
      )
      if cancel == 0 && i >= 0 && i < n {
        put("scratch_read_address", 15, (20000 + i).to_uint64())
        s.rising_edge("clock")
        assert_eq(
          get("scratch_read_data"),
          expected + 0x00800000UL,
          msg="dependent dual operand row=\{i}",
        )
      }
    }
    println(
      "ROW4_CANONICAL_PASS n=\{n} dst=\{dst} cancel=\{cancel} writes=\{writes} beats=\{beats}",
    )
  }
}

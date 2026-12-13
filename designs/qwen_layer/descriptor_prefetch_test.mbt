///|
fn descriptor_prefetch_design() -> @ir.Module raise {
  deep_add_machine(
    true,
    lossless_e14=true,
    context16=true,
    contiguous_weights=true,
    subtile_weights=true,
    paired_e13=true,
    adaptive_weights=true,
    descriptor_prefetch=true,
    eager_stripe_prefetch=true,
    pipeline_weight_fill=true,
    pipeline_matrix_ports=true,
    staged_weight_geometry=true,
    pipeline_decode=true,
    pipeline_program_read=true,
    program_fetch4=true,
    eager_weight_reads=true,
  )
}

///|
test "DPF1 admits complete bounded hints and rejects malformed reserved tails" {
  let design = descriptor_prefetch_design()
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
  let original = [
    4UL, 8192UL, 0UL, 0UL, 2048UL, 1024UL, 1UL, 1024UL, 0UL, 0UL, 8UL, 0x44504631UL,
    0x400000UL, 1024UL, 1024UL, 8UL,
  ]
  let cases = [(original, true)]
  for
    (field, value) in [
      (11, 1UL),
      (12, 1024UL),
      (12, 0x7fec0000UL),
      (12, 0xfffff800UL),
      (13, 0UL),
      (13, 64UL),
      (13, 5120UL),
      (14, 2048UL),
      (15, 7UL),
      (4, 64UL),
    ] {
    let words = original.copy()
    words[field] = value
    cases.push((words, false))
  }
  let empty = original.copy()
  for i in 11..<16 {
    empty[i] = 0UL
  }
  cases.push((empty, true))
  for (words, valid) in cases {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("program_write", 1, 1UL)
    for i, word in words {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, word)
      s.rising_edge("clock")
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 2UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    for _ in 0..<35 {
      s.rising_edge("clock")
    }
    assert_eq(
      get("fault"),
      if valid {
        0UL
      } else {
        1UL
      },
      msg="hint=\{words[11]} address=\{words[12]}",
    )
    assert_eq(get("ddr_request_valid"), if valid { 1UL } else { 0UL })
    if valid {
      assert_eq(get("ddr_request_data"), 0xfd000400UL)
      for _ in 0..<5 {
        s.rising_edge("clock")
        assert_eq(get("ddr_request_address"), 0UL)
      }
    }
  }
}

///|
test "DPF1 transfers the future bank across fetch without duplicate reads or changed MAC order" {
  let design = descriptor_prefetch_design()
  let s = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let x = s.output(name)
    assert_true(x.is_fully_known(), msg=name)
    x.value_bits()
  }
  fn weight(matrix : Int32, row : Int32, column : Int32) -> UInt64 {
    0x3e00UL + ((matrix * 83 + row * 17 + column * 3) % 384).to_uint64()
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  // Fast returns fill the future bank before adoption. Gapped returns keep
  // the same request alive while the next descriptor overwrites its fields.
  for slow_return in [false, true] {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("program_write", 1, 1UL)
    let words = [
      4UL, 8192UL, 0UL, 0UL, 2048UL, 1024UL, 1UL, 1024UL, 0UL, 0UL, 8UL, 0x44504631UL,
      0x400000UL, 1024UL, 1024UL, 8UL, 4UL, 12288UL, 0UL, 0UL, 1024UL, 1024UL, 1UL,
      1024UL, 0x400000UL, 0UL, 8UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL,
      0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL,
    ]
    for i, word in words {
      put("program_address", 15, i.to_uint64())
      put("program_data", 32, word)
      s.rising_edge("clock")
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, 3UL)
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let mut requested = 0
    let mut remaining = 0
    let mut packet = 0
    let mut received = 0
    let mut issued = 0
    let mut retired = 0
    let mut fill_matrix = 0
    let mut fill_group = 0
    let mut fill_chunk = 0
    let mut early = false
    let mut crossed_fetch = false
    let mut finished = false
    let returns : Array[(Int32, UInt64)] = []
    let mut head = 0
    for edge in 0..<150000 {
      let request = get("ddr_request_valid") == 1UL &&
        remaining == 0 &&
        edge % 7 != 3
      let valid = remaining > 0 && (!slow_return || edge % 3 != 1)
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
      put(
        "mac_credit",
        1,
        if !slow_return && edge % 2 == 0 {
          0UL
        } else {
          1UL
        },
      )
      for i in 0..<32 {
        let row = fill_group * 1024 + packet % 1024
        let column = fill_chunk * 256 + packet / 1024 * 64 + i * 2
        put(
          "ddr_response_data" + (if i == 0 { "" } else { i.to_string() }),
          32,
          weight(fill_matrix, row, column) |
          (weight(fill_matrix, row, column + 1) << 16),
        )
      }
      let returning = head < returns.length() && returns[head].0 <= edge
      put("mac_retire", 1, if returning { 1UL } else { 0UL })
      put("mac_retired_slot", 4, if returning { returns[head].1 } else { 0UL })
      if get("mac_issue") == 1UL {
        let matrix = if issued < 32768 { 0 } else { 1 }
        let matrix_issue = if matrix == 0 { issued } else { issued - 32768 }
        let group = matrix_issue / 16384
        let column = matrix_issue / 16 % 1024
        let slot = matrix_issue % 16
        assert_eq(get("mac_slot"), slot.to_uint64())
        assert_eq(get("mac_first"), if column == 0 { 1UL } else { 0UL })
        assert_eq(get("mac_last"), if column % 256 == 255 { 1UL } else { 0UL })
        for lane in 0..<64 {
          assert_eq(
            get("mac_weight" + lane.to_string()),
            weight(matrix, group * 1024 + slot * 64 + lane, column),
            msg="issue=\{issued} lane=\{lane} slow=\{slow_return}",
          )
        }
        if column % 256 == 255 {
          returns.push((edge + 5, slot.to_uint64()))
        }
        issued += 1
      }
      if request {
        assert_true(requested < 12)
        assert_eq(get("ddr_request_address"), requested.to_uint64() * 524288UL)
        assert_eq(get("ddr_request_data"), 0xfd000400UL)
        assert_eq(get("ddr_request_wide"), 1UL)
        if requested == 8 {
          early = get("pc") == 0UL
        }
      }
      if valid &&
        requested == 9 &&
        (get("state") == 1UL || get("state") == 2UL || get("state") == 3UL) {
        crossed_fetch = true
      }
      assert_eq(get("fault"), 0UL, msg="edge=\{edge} slow=\{slow_return}")
      s.rising_edge("clock")
      if valid {
        packet += 1
        remaining -= 1
        received += 1
      }
      if request {
        fill_matrix = if requested < 8 { 0 } else { 1 }
        fill_group = if requested < 8 { requested / 4 } else { 0 }
        fill_chunk = requested % 4
        packet = 0
        remaining = 4096
        requested += 1
      }
      if returning {
        head += 1
        retired += 1
      }
      if get("busy") == 0UL {
        finished = true
        break
      }
    }
    assert_true(finished)
    assert_true(early)
    if slow_return {
      assert_true(crossed_fetch)
    }
    assert_eq(requested, 12)
    assert_eq(received, 49152)
    assert_eq(issued, 49152)
    assert_eq(retired, 192)
  }
}

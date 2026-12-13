///|
fn fetch4_design(enabled : Bool) -> @ir.Module raise {
  deep_add_machine(
    true,
    pipeline_program_read=true,
    program_fetch4=enabled,
    pipeline_decode=true,
    pipeline_pointer_check=true,
    staged_weight_geometry=true,
    lossless_e14=true,
  )
}

///|
test "four-word current descriptor bounds equal legacy across all packed groups" {
  let designs = [false, true].map(fetch4_design)
  let units = designs.map(x => @sim.Simulator::prepare(x))
  fn put(
    s : @sim.Simulator,
    name : String,
    width : Int32,
    value : UInt64,
  ) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(s : @sim.Simulator, name : String) -> UInt64 raise {
    let v = s.output(name)
    assert_true(v.is_fully_known(), msg=name)
    v.value_bits()
  }
  for i, s in units {
    for node in designs[i].nodes() {
      if node.kind() is Input(name) {
        put(s, name, node.signal_type().width().bits(), 0UL)
      }
    }
  }
  let base = [
    4UL, 8192UL, 0UL, 0UL, 64UL, 1024UL, 1UL, 1024UL, 1024UL, 0UL, 2UL, 0UL, 0UL,
    0UL, 0UL, 0UL,
  ]
  let cases = [base]
  for
    (field, value) in [
      (0, 0x1000000eUL),
      (1, 32768UL),
      (2, 0xffffffffUL),
      (3, 32768UL),
      (4, 0UL),
      (4, 4097UL),
      (5, 0UL),
      (5, 4097UL),
      (5, 1023UL),
      (6, 32769UL),
      (7, 32769UL),
      (8, 4UL),
      (8, 0x80000000UL),
      (8, 0xffffff80UL),
      (8, 0x7ffe0000UL),
      (8, 0x7ffe0080UL),
      (10, 3UL),
      (11, 1UL),
      (12, 1UL),
      (13, 1UL),
      (14, 1UL),
      (15, 1UL),
    ] {
    let words = base.copy()
    words[field] = value
    cases.push(words)
  }
  for flags in [0UL, 1UL] {
    for
      address in [
        0UL, 4UL, 0x7fffff80UL, 0x7fffff84UL, 0x7ffffffcUL, 0x80000000UL, 0xfffffffcUL,
      ] {
      cases.push([
        14UL, 128UL, 0UL, 0UL, 64UL, 1UL, 1UL, 1UL, address, 0UL, flags, 0UL, 0UL,
        0UL, 0UL, 0UL,
      ])
    }
  }
  for words in cases {
    let outputs : Array[Array[UInt64]] = []
    for index, s in units {
      put(s, "reset", 1, 1UL)
      s.rising_edge("clock")
      put(s, "reset", 1, 0UL)
      put(s, "memory_healthy", 1, 1UL)
      put(s, "program_write", 1, 1UL)
      for i, word in words {
        put(s, "program_address", 15, i.to_uint64())
        put(s, "program_data", 32, word)
        s.rising_edge("clock")
      }
      put(s, "program_write", 1, 0UL)
      put(s, "program_count", 12, 1UL)
      put(s, "start", 1, 1UL)
      s.rising_edge("clock")
      put(s, "start", 1, 0UL)
      let mut fetch_edges = 0
      while get(s, "state") != 3UL && fetch_edges < 60 {
        assert_eq(get(s, "ddr_request_valid"), 0UL)
        assert_eq(get(s, "mac_issue"), 0UL)
        s.rising_edge("clock")
        fetch_edges += 1
      }
      assert_eq(fetch_edges, if index == 0 { 48 } else { 13 })
      s.rising_edge("clock")
      assert_eq(get(s, "state"), 3UL)
      s.rising_edge("clock")
      outputs.push([
        get(s, "state"),
        get(s, "fault"),
        get(s, "error"),
        get(s, "ddr_request_valid"),
        get(s, "ddr_request_address"),
        get(s, "mac_issue"),
      ])
    }
    assert_eq(outputs[0], outputs[1], msg="all current bounds and routing")
  }
}

///|
test "four-word reset and memory failure cancel each partial fetch and final settle edge" {
  let design = fetch4_design(true)
  let s = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let v = s.output(name)
    assert_true(v.is_fully_known(), msg=name)
    v.value_bits()
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  for reset in [false, true] {
    for offset in 0..<15 {
      put("reset", 1, 1UL)
      s.rising_edge("clock")
      put("reset", 1, 0UL)
      put("memory_healthy", 1, 1UL)
      put("program_write", 1, 1UL)
      let row = [
        14UL, 128UL, 0UL, 0UL, 64UL, 1UL, 1UL, 1UL, 0x40000000UL, 0UL, 0UL, 0UL,
        0UL, 0UL, 0UL, 0UL,
      ]
      for i, word in row {
        put("program_address", 15, i.to_uint64())
        put("program_data", 32, word)
        s.rising_edge("clock")
      }
      put("program_write", 1, 0UL)
      put("program_count", 12, 1UL)
      put("start", 1, 1UL)
      s.rising_edge("clock")
      put("start", 1, 0UL)
      for _ in 0..<offset {
        s.rising_edge("clock")
      }
      if reset {
        put("reset", 1, 1UL)
      } else {
        put("memory_healthy", 1, 0UL)
      }
      s.rising_edge("clock")
      put("reset", 1, 0UL)
      for _ in 0..<3 {
        assert_eq(get("ddr_request_valid"), 0UL)
        assert_eq(get("mac_issue"), 0UL)
        assert_eq(get("state"), if reset { 0UL } else { 15UL })
        s.rising_edge("clock")
      }
    }
  }
}

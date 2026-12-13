///|
test "prefetched descriptor bounds match legacy decisions at unchanged admission latency" {
  let modules = [false, true].map(pipeline_decode => {
    deep_add_machine(
      true,
      pipeline_decode~,
      staged_weight_geometry=true,
      lossless_e14=true,
    )
  })
  let units = modules.map(m => @sim.Simulator::prepare(m))
  fn put(
    s : @sim.Simulator,
    name : String,
    width : Int32,
    value : UInt64,
  ) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(s : @sim.Simulator, name : String) -> UInt64 raise {
    let value = s.output(name)
    assert_true(value.is_fully_known(), msg=name)
    value.value_bits()
  }
  for k, s in units {
    for node in modules[k].nodes() {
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
      (1, 32768UL),
      (1, 0xffffffffUL),
      (2, 32768UL),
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
      (15, 1UL),
    ] {
    let row = Array::makei(16, i => base[i])
    row[field] = value
    cases.push(row)
  }
  for
    address in [
      0UL, 4UL, 0x7fffff80UL, 0x7fffff84UL, 0x80000000UL, 0xfffffffcUL,
    ] {
    cases.push([
      14UL, 128UL, 0UL, 0UL, 32UL, 1UL, 1UL, 1UL, address, 0UL, 0UL, 0UL, 0UL, 0UL,
      0UL, 0UL,
    ])
  }
  for n in [1UL, 4UL, 4096UL, 4097UL] {
    cases.push([
      1UL, 8192UL, 0UL, 0UL, n, 1UL, 1UL, 1UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL, 0UL,
      0UL,
    ])
  }
  let mut accepted = 0
  let mut rejected = 0
  for index, row in cases {
    let observations : Array[Array[UInt64]] = []
    for k, s in units {
      put(s, "reset", 1, 1UL)
      s.rising_edge("clock")
      put(s, "reset", 1, 0UL)
      put(s, "memory_healthy", 1, 1UL)
      put(s, "program_write", 1, 1UL)
      for i, word in row {
        put(s, "program_address", 15, i.to_uint64())
        put(s, "program_data", 32, word)
        s.rising_edge("clock")
      }
      put(s, "program_write", 1, 0UL)
      put(s, "program_count", 12, 1UL)
      put(s, "start", 1, 1UL)
      s.rising_edge("clock")
      put(s, "start", 1, 0UL)
      let mut edges = 0
      while get(s, "state") != 3UL && edges < 40 {
        assert_eq(get(s, "ddr_request_valid"), 0UL)
        s.rising_edge("clock")
        edges += 1
      }
      assert_eq(get(s, "state"), 3UL)
      s.rising_edge("clock")
      if k == 1 {
        assert_eq(get(s, "state"), 3UL, msg="admission capture edge unchanged")
        assert_eq(get(s, "ddr_request_valid"), 0UL)
        s.rising_edge("clock")
      }
      observations.push([
        get(s, "state"),
        get(s, "fault"),
        get(s, "error"),
        get(s, "ddr_request_valid"),
        get(s, "mac_issue"),
      ])
    }
    assert_eq(observations[0], observations[1], msg="descriptor case \{index}")
    if observations[1][1] == 1UL {
      rejected += 1
      assert_eq(observations[1][2], 1UL)
      assert_eq(observations[1][3], 0UL)
      assert_eq(observations[1][4], 0UL)
    } else {
      accepted += 1
    }
  }
  assert_eq(cases.length(), 30)
  assert_true(accepted >= 6 && rejected >= 16)
  println(
    "DESCRIPTOR_BOUNDS_PREFETCH_PASS cases30 legacy_decisions exact_aperture overflow reserved no_extra_admission_edge",
  )
}

///|
test "G2R1 pairs original-order FP32 rows with odd tails and strided operands" {
  let modules = [false, true].map(pair => {
    deep_add_machine(
      true,
      short_reduction_feedback=true,
      direct_reduction_writeback=true,
      store_observer=true,
      gemv_rows2=pair,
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
    let x = s.output(name)
    assert_true(x.is_fully_known(), msg=name)
    x.value_bits()
  }
  let raw = [
    0x4b800000U, 0x3f800000U, 0xcb800000U, 0x80000000U, 1U, 0x80000001U, 0x007fffffU,
    0x00800000U, 0x3f800001U, 0xbf800000U, 0x3eaaaaabU, 0xbeaaaaabU, 0x7f7fffffU,
    0xff7fffffU, 0U, 0x3f000000U,
  ]
  for
    (rows, cols, transpose, exceptional) in [
      (2, 4, false, false),
      (3, 5, false, false),
      (4, 17, true, false),
      (5, 65, false, false),
      (16, 4, true, false),
      (3, 17, true, true),
    ] {
    let a = Array::makei(cols, i => {
      if exceptional && i == 1 {
        0x7fc00001U
      } else {
        raw[i % raw.length()]
      }
    })
    let weights = Array::makei(rows * cols, i => {
      Float::from_double((i % 7 - 3).to_double() / 4.0).reinterpret_as_uint()
    })
    let (br, bs) = if transpose { (1, rows) } else { (cols, 1) }
    let expected = Array::makei(rows, r => {
      let mut sum : Float = 0.0
      for c in 0..<cols {
        let term = Float::reinterpret_from_uint(a[c]) *
          Float::reinterpret_from_uint(weights[r * cols + c])
        sum = sum + term
      }
      if sum.is_nan() {
        0x7fc00000U
      } else {
        sum.reinterpret_as_uint()
      }
    })
    let measured = []
    for variant, s in units {
      for node in modules[variant].nodes() {
        if node.kind() is Input(name) {
          put(s, name, node.signal_type().width().bits(), 0UL)
        }
      }
      put(s, "reset", 1, 1UL)
      s.rising_edge("clock")
      put(s, "reset", 1, 0UL)
      put(s, "memory_healthy", 1, 1UL)
      put(s, "scratch_write", 1, 1UL)
      for c, x in a {
        put(s, "scratch_address", 15, c.to_uint64())
        put(s, "scratch_data", 32, x.to_uint64())
        s.rising_edge("clock")
      }
      for r in 0..<rows {
        for c in 0..<cols {
          put(s, "scratch_address", 15, (128 + r * br + c * bs).to_uint64())
          put(s, "scratch_data", 32, weights[r * cols + c].to_uint64())
          s.rising_edge("clock")
        }
      }
      put(s, "scratch_write", 1, 0UL)
      let p = []
      emit(
        p,
        5U,
        4096U,
        0U,
        128U,
        rows.reinterpret_as_uint(),
        k=cols.reinterpret_as_uint(),
        br=br.reinterpret_as_uint(),
        bs=bs.reinterpret_as_uint(),
        flags=if variant == 1 { 4U } else { 0U },
      )
      // A following scalar descriptor observes every completed row.
      emit(p, 1U, 4200U, 4096U, 0U, rows.reinterpret_as_uint())
      emit(p, 0U, 0U, 0U, 0U, 0U)
      put(s, "program_write", 1, 1UL)
      for i, op in p {
        for j, x in op {
          put(s, "program_address", 15, (i * 16 + j).to_uint64())
          put(s, "program_data", 32, x.to_uint64())
          s.rising_edge("clock")
        }
      }
      put(s, "program_write", 1, 0UL)
      put(s, "program_count", 12, p.length().to_uint64())
      put(s, "start", 1, 1UL)
      s.rising_edge("clock")
      put(s, "start", 1, 0UL)
      let mut elapsed = 0
      while get(s, "busy") == 1UL && elapsed < 10000 {
        s.rising_edge("clock")
        elapsed += 1
      }
      assert_eq(
        get(s, "error"),
        0UL,
        msg="rows=\{rows} cols=\{cols} variant=\{variant}",
      )
      assert_eq(get(s, "done"), 1UL)
      assert_eq(get(s, "products"), (rows * cols).to_uint64())
      measured.push(get(s, "cycles_low"))
      put(s, "scratch_read", 1, 1UL)
      for base in [4096, 4200] {
        for r, x in expected {
          put(s, "scratch_read_address", 15, (base + r).to_uint64())
          s.rising_edge("clock")
          assert_eq(
            get(s, "scratch_read_data"),
            x.to_uint64(),
            msg="rows=\{rows} cols=\{cols} row=\{r} variant=\{variant}",
          )
        }
      }
      if variant == 0 && rows == 2 {
        put(s, "scratch_read", 1, 0UL)
        put(s, "reset", 1, 1UL)
        s.rising_edge("clock")
        put(s, "reset", 1, 0UL)
        put(s, "program_write", 1, 1UL)
        put(s, "program_address", 15, 10UL)
        put(s, "program_data", 32, 4UL)
        s.rising_edge("clock")
        put(s, "program_write", 1, 0UL)
        put(s, "start", 1, 1UL)
        s.rising_edge("clock")
        put(s, "start", 1, 0UL)
        for _ in 0..<200 {
          s.rising_edge("clock")
        }
        assert_eq(get(s, "error"), 1UL)
        assert_eq(get(s, "products"), 0UL)
      }
    }
    assert_true(
      measured[1] < measured[0],
      msg="pair must reduce complete workload cycles",
    )
    println(
      "G2R1_ROWS \{rows} K \{cols} BEFORE \{measured[0]} AFTER \{measured[1]}",
    )
  }
}

///|
test "G2R1 faults, reset, row commit boundaries, restart and unsafe descriptor rejection" {
  let design = deep_add_machine(
    true,
    short_reduction_feedback=true,
    direct_reduction_writeback=true,
    store_observer=true,
    gemv_rows2=true,
  )
  let s = @sim.Simulator::prepare(design)
  fn put(
    s : @sim.Simulator,
    name : String,
    width : Int32,
    value : UInt64,
  ) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(s : @sim.Simulator, name : String) -> UInt64 raise {
    let x = s.output(name)
    assert_true(x.is_fully_known(), msg=name)
    x.value_bits()
  }
  for
    (state, slot, health) in [
      (29, 0, false),
      (29, 0, true),
      (31, 0, false),
      (31, 0, true),
      (8, 0, false),
      (8, 0, true),
      (8, 1, false),
      (8, 1, true),
      (8, 2, false),
      (8, 2, true),
    ] {
    for node in design.nodes() {
      if node.kind() is Input(name) {
        put(s, name, node.signal_type().width().bits(), 0UL)
      }
    }
    put(s, "reset", 1, 1UL)
    s.rising_edge("clock")
    put(s, "reset", 1, 0UL)
    put(s, "memory_healthy", 1, 1UL)
    put(s, "scratch_write", 1, 1UL)
    for base in [0, 128, 136, 144, 4096] {
      for i in 0..<(if base == 4096 { 3 } else { 8 }) {
        put(s, "scratch_address", 15, (base + i).to_uint64())
        put(
          s,
          "scratch_data",
          32,
          if base == 4096 {
            0xdeadbeefUL
          } else {
            Float::from_double(
              (if base >= 128 { (base - 128) / 8 + 1 } else { 1 }).to_double(),
            )
            .reinterpret_as_uint()
            .to_uint64()
          },
        )
        s.rising_edge("clock")
      }
    }
    put(s, "scratch_write", 1, 0UL)
    let p = []
    emit(p, 5U, 4096U, 0U, 128U, 3U, k=8U, br=8U, flags=4U)
    emit(p, 0U, 0U, 0U, 0U, 0U)
    put(s, "program_write", 1, 1UL)
    for i, op in p {
      for j, x in op {
        put(s, "program_address", 15, (i * 16 + j).to_uint64())
        put(s, "program_data", 32, x.to_uint64())
        s.rising_edge("clock")
      }
    }
    put(s, "program_write", 1, 0UL)
    put(s, "program_count", 12, 2UL)
    put(s, "start", 1, 1UL)
    s.rising_edge("clock")
    put(s, "start", 1, 0UL)
    let mut writes = 0
    let mut injected = false
    let mut cycles = 0
    while get(s, "busy") == 1UL && cycles < 1000 {
      let current = get(s, "state")
      if !injected &&
        current == state.to_uint64() &&
        (state != 8 || writes == slot) {
        put(
          s,
          if health {
            "memory_healthy"
          } else {
            "reset"
          },
          1,
          if health {
            0UL
          } else {
            1UL
          },
        )
        injected = true
      }
      if current == 8UL && (!injected || health) {
        writes += 1
      }
      s.rising_edge("clock")
      cycles += 1
    }
    assert_true(injected)
    assert_true(cycles < 1000)
    assert_eq(get(s, "error"), if health { 8UL } else { 0UL })
    assert_eq(
      writes,
      if state == 8 {
        slot + (if health { 1 } else { 0 })
      } else {
        0
      },
    )
    put(s, "reset", 1, 1UL)
    s.rising_edge("clock")
    put(s, "reset", 1, 0UL)
    put(s, "memory_healthy", 1, 1UL)
    for _ in 0..<24 {
      s.rising_edge("clock")
    }
    put(s, "scratch_read", 1, 1UL)
    for r in 0..<3 {
      put(s, "scratch_read_address", 15, (4096 + r).to_uint64())
      s.rising_edge("clock")
      assert_eq(
        get(s, "scratch_read_data"),
        if r < writes {
          Float::from_double((8 * (r + 1)).to_double())
          .reinterpret_as_uint()
          .to_uint64()
        } else {
          0xdeadbeefUL
        },
      )
    }
    put(s, "scratch_read", 1, 0UL)
    put(s, "start", 1, 1UL)
    s.rising_edge("clock")
    put(s, "start", 1, 0UL)
    cycles = 0
    while get(s, "busy") == 1UL && cycles < 1000 {
      s.rising_edge("clock")
      cycles += 1
    }
    assert_eq(get(s, "done"), 1UL)
    assert_eq(get(s, "products"), 24UL)
    put(s, "scratch_read", 1, 1UL)
    for r in 0..<3 {
      put(s, "scratch_read_address", 15, (4096 + r).to_uint64())
      s.rising_edge("clock")
      assert_eq(
        get(s, "scratch_read_data"),
        Float::from_double((8 * (r + 1)).to_double())
        .reinterpret_as_uint()
        .to_uint64(),
      )
    }
  }
  // Rejection must occur before the first product or scratch commit.
  for
    (dst, n, k) in [
      (0U, 3U, 8U),
      (128U, 3U, 8U),
      (140U, 3U, 8U),
      (4096U, 1U, 8U),
      (4096U, 3U, 3U),
    ] {
    put(s, "scratch_read", 1, 0UL)
    put(s, "reset", 1, 1UL)
    s.rising_edge("clock")
    put(s, "reset", 1, 0UL)
    let p = []
    emit(p, 5U, dst, 0U, 128U, n, k~, br=8U, flags=4U)
    emit(p, 0U, 0U, 0U, 0U, 0U)
    put(s, "program_write", 1, 1UL)
    for i, op in p {
      for j, x in op {
        put(s, "program_address", 15, (i * 16 + j).to_uint64())
        put(s, "program_data", 32, x.to_uint64())
        s.rising_edge("clock")
      }
    }
    put(s, "program_write", 1, 0UL)
    put(s, "start", 1, 1UL)
    s.rising_edge("clock")
    put(s, "start", 1, 0UL)
    for _ in 0..<200 {
      s.rising_edge("clock")
    }
    assert_eq(get(s, "error"), 1UL)
    assert_eq(get(s, "products"), 0UL)
  }
}

///|
test "two-edge reduction feedback preserves ordered raw bits, chained rows, fallback and cancellation" {
  let designs = [
    (false, false, false, false),
    (true, false, false, false),
    (true, true, false, false),
    (true, true, true, false),
    (true, true, true, true),
  ].map(options => {
    let (short, memory_ports, observer, direct) = options
    deep_add_machine(
      true,
      short_reduction_feedback=short,
      staged_weight_geometry=memory_ports,
      pipeline_decode=!short || memory_ports,
      pipeline_pointer_check=memory_ports,
      pipeline_program_read=memory_ports,
      pipeline_weight_fill=!short || memory_ports,
      pipeline_matrix_ports=!short || memory_ports,
      lookahead_multiply_pack=!short || memory_ports,
      staged_multiply_round=!short,
      store_observer=observer,
      direct_reduction_writeback=direct,
    )
  })
  let units = designs.map(design => @sim.Simulator::prepare(design))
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
  for j, s in units {
    for node in designs[j].nodes() {
      if node.kind() is Input(name) {
        put(s, name, node.signal_type().width().bits(), 0UL)
      }
    }
  }
  fn bits(x : Float) -> UInt64 {
    (if x.is_nan() { 0x7fc00000U } else { x.reinterpret_as_uint() }).to_uint64()
  }
  let raw = [
    0x4b800000U, 0x3f800000U, 0xcb800000U, 0x80000000U, 1U, 0x80000001U, 0x007fffffU,
    0x00800000U, 0x3f800001U, 0xbf800000U, 0x3eaaaaabU, 0xbeaaaaabU, 0x7f7fffffU,
    0xff7fffffU, 0U, 0x3f000000U,
  ]
  for
    (n, special, cancel) in [
      (3, false, 0),
      (4, false, 0),
      (9, false, 0),
      (17, false, 0),
      (17, true, 0),
      (17, false, 1),
      (17, false, 2),
      (17, false, 3),
      (17, false, 4),
    ] {
    let a = Array::makei(2 * n, i => {
      if special && i == 1 {
        0x7fc00001U
      } else {
        raw[i % raw.length()]
      }
    })
    let b = Array::makei(2 * n, i => {
      Float::from_double((i % 5 - 2).to_double() / 4.0).reinterpret_as_uint()
    })
    let expected : Array[UInt64] = []
    for op in 0..<4 {
      let mut sum : Float = 0.0
      for i in 0..<n {
        let x = Float::reinterpret_from_uint(a[i])
        let term = if op == 0 {
          x
        } else if op == 1 {
          x * x
        } else {
          x * Float::reinterpret_from_uint(b[if op == 3 { n + i } else { i }])
        }
        sum = sum + term
      }
      expected.push(bits(sum))
    }
    expected.push(
      bits(
        Float::reinterpret_from_uint(expected[0].to_uint()) +
        Float::reinterpret_from_uint(expected[1].to_uint()),
      ),
    )
    let measured = []
    let control_traces : Array[Array[UInt64]] = []
    for s in units {
      put(s, "reset", 1, 1UL)
      s.rising_edge("clock")
      put(s, "reset", 1, 0UL)
      put(s, "memory_healthy", 1, 1UL)
      put(s, "scratch_read", 1, 0UL)
      put(s, "scratch_write", 1, 1UL)
      for
        (base, values) in [(0, a), (128, b), (256, Array::make(5, 0xdeadbeefU))] {
        for i, word in values {
          put(s, "scratch_address", 15, (base + i).to_uint64())
          put(s, "scratch_data", 32, word.to_uint64())
          s.rising_edge("clock")
        }
      }
      put(s, "scratch_write", 1, 0UL)
      let p = []
      emit(p, 6U, 256U, 0U, 0U, n.reinterpret_as_uint())
      emit(p, 7U, 257U, 0U, 0U, n.reinterpret_as_uint())
      emit(
        p,
        5U,
        258U,
        0U,
        128U,
        2U,
        k=n.reinterpret_as_uint(),
        br=n.reinterpret_as_uint(),
      )
      emit(p, 2U, 260U, 256U, 257U, 1U)
      emit(p, 0U, 0U, 0U, 0U, 0U)
      put(s, "program_write", 1, 1UL)
      for i, row in p {
        for j, word in row {
          put(s, "program_address", 15, (i * 16 + j).to_uint64())
          put(s, "program_data", 32, word.to_uint64())
          s.rising_edge("clock")
        }
      }
      put(s, "program_write", 1, 0UL)
      put(s, "program_count", 12, p.length().to_uint64())
      put(s, "start", 1, 1UL)
      s.rising_edge("clock")
      put(s, "start", 1, 0UL)
      let mut cycles = 0
      let mut cancelled = false
      let trace : Array[UInt64] = []
      while get(s, "busy") == 1UL && cycles < 3000 {
        trace.push(get(s, "state"))
        trace.push(get(s, "products"))
        trace.push(get(s, "instructions"))
        if cancel != 0 &&
          !cancelled &&
          get(s, "state") == (if cancel <= 2 { 30UL } else { 8UL }) {
          put(
            s,
            if cancel % 2 == 1 {
              "reset"
            } else {
              "memory_healthy"
            },
            1,
            if cancel % 2 == 1 {
              1UL
            } else {
              0UL
            },
          )
          cancelled = true
        }
        s.rising_edge("clock")
        cycles += 1
      }
      assert_true(cycles < 3000)
      assert_eq(
        get(s, "error"),
        if cancel != 0 && cancel % 2 == 0 {
          8UL
        } else {
          0UL
        },
      )
      if cancel == 0 {
        assert_eq(get(s, "products"), (3 * n).to_uint64())
        // HALT is not included in the retired work-descriptor counter.
        assert_eq(get(s, "instructions"), 4UL)
      } else {
        assert_true(cancelled)
      }
      measured.push(get(s, "cycles_low"))
      control_traces.push(trace)
      // Clear any fault then let all old valid tokens drain without a start.
      put(s, "reset", 1, 1UL)
      s.rising_edge("clock")
      put(s, "reset", 1, 0UL)
      put(s, "memory_healthy", 1, 1UL)
      for _ in 0..<24 {
        s.rising_edge("clock")
      }
      put(s, "scratch_read", 1, 1UL)
      for i in 0..<5 {
        put(s, "scratch_read_address", 15, (256 + i).to_uint64())
        s.rising_edge("clock")
        assert_eq(get(s, "scratch_read_valid"), 1UL)
        assert_eq(
          get(s, "scratch_read_data"),
          // Reset cancels this edge. Health loss reports error 8, but the
          // existing state-8 scalar scratch write commits locally on that
          // edge, then the machine stops. Preserve this boundary exactly;
          // no later rows may write.
          if cancel == 0 || (cancel == 4 && i == 0) {
            expected[i]
          } else {
            0xdeadbeefUL
          },
          msg="n=\{n} result=\{i} cancel=\{cancel}",
        )
      }
    }
    // Parallel cancellation-distance calculation has identical latency and
    // ordering, including reset and health-loss paths, to the admitted II=2 core.
    assert_eq(
      measured[3],
      measured[2],
      msg="parallel normalization must not add an edge",
    )
    assert_eq(
      measured[4],
      measured[3],
      msg="accumulator writeback must not add an edge",
    )
    assert_eq(
      control_traces[4],
      control_traces[3],
      msg="same issue, write state, retirement and cancellation edges",
    )
    if cancel == 0 {
      // At the proposed 240 MHz clock, the four-edge schedule must take no
      // longer than this same complete workload at two edges / 120 MHz.
      // Compare integer clock budgets; output bits above remain identical.
      assert_true(
        measured[0] <= 2UL * measured[1],
        msg="240 MHz deep feedback must not regress wall-time throughput",
      )
      assert_eq(
        measured[0] - measured[1],
        if n >= 4 {
          // Four admission edges, four reduction-row tails and one scalar
          // execute edge; the recurrence still accounts for exactly 8*n.
          (8 * n + 9).to_uint64()
        } else {
          // Four scalar reduction rows plus the final scalar addition.
          (4 * n + 5).to_uint64()
        },
      )
      // Four admitted work descriptors and five internally fetched descriptors
      // (including HALT). Memory-port cuts must add only these fixed edges,
      // never an n-dependent penalty in the ordered arithmetic recurrence.
      assert_eq(measured[2] - measured[1], 84UL)
    }
  }
  println("E142_MEMORY_PORTS_REDUCTION_II2_EXACT_BITS_PASS")
  println("E142_PARALLEL_NORMALIZE_REDUCTION_II2_SAME_CYCLES_PASS")
  println(
    "REDUCTION_ACCUMULATOR_WRITEBACK_II2_EXACT_BITS_SAME_CONTROL_EDGES_PASS",
  )
}

///|
test "short reduction feedback rejects an incompatible hardware profile" {
  try
    @qwen_layer.interleaved_layer_machine(short_reduction_feedback=true)
  catch {
    _ => ()
  } noraise {
    _ => fail("invalid reduction profile was accepted")
  }
}

///|
test "four banks preserve exact vector arithmetic scalar fallback and ordered reductions" {
  let modules = [false, true].map(vector4 => {
    deep_add_machine(
      true,
      vector4~,
      eager_weight_reads=true,
      state_scratch_mux=true,
      fused_swiglu=true,
      short_reduction_feedback=true,
      pipeline_decode=true,
      lookahead_multiply_pack=true,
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
  for j, s in units {
    for node in modules[j].nodes() {
      if node.kind() is Input(name) {
        put(s, name, node.signal_type().width().bits(), 0UL)
      }
    }
  }
  let samples : Array[UInt32] = [
    0U, 0x80000000U, 1U, 0x80000001U, 0x007fffffU, 0x00800000U, 0x3f800000U, 0xbf800000U,
    0x3f800001U, 0x3f7fffffU, 0x7f7fffffU, 0xff7fffffU, 0x7f800000U, 0xff800000U,
    0x7fc00001U, 0x7f800001U,
  ]
  fn run(
    s : @sim.Simulator,
    op : UInt32,
    n : UInt32,
    a : UInt32,
    b : UInt32,
    dst : UInt32,
    flags : UInt32,
    interrupt : Bool,
  ) -> (Array[UInt64], UInt64, UInt64, Int32) raise {
    put(s, "reset", 1, 1UL)
    s.rising_edge("clock")
    put(s, "reset", 1, 0UL)
    put(s, "memory_healthy", 1, 1UL)
    put(s, "scratch_read", 1, 0UL)
    put(s, "scratch_write", 1, 1UL)
    for address in 0..<384 {
      put(s, "scratch_address", 15, address.to_uint64())
      put(
        s,
        "scratch_data",
        32,
        samples[(address * 7 + address / 64) % samples.length()].to_uint64(),
      )
      s.rising_edge("clock")
    }
    put(s, "scratch_write", 1, 0UL)
    let p : Array[Array[UInt32]] = []
    emit(p, op, dst, a, b, n, flags~, imm=0x3f000000U)
    // An immediate dependent vector observes all retiring banks, then a
    // scalar copy observes an arbitrary lane. A final reduction is ordered.
    emit(p, 3U, 256U, dst, 0U, n, flags=2U, imm=0x3f800000U)
    emit(p, 1U, 380U, 259U, 0U, 1U)
    emit(p, 6U, 381U, 256U, 0U, n)
    emit(p, 0U, 0U, 0U, 0U, 0U)
    put(s, "program_write", 1, 1UL)
    for i, row in p {
      for j, w in row {
        put(s, "program_address", 15, (i * 16 + j).to_uint64())
        put(s, "program_data", 32, w.to_uint64())
        s.rising_edge("clock")
      }
    }
    put(s, "program_write", 1, 0UL)
    put(s, "program_count", 12, p.length().to_uint64())
    put(s, "start", 1, 1UL)
    s.rising_edge("clock")
    put(s, "start", 1, 0UL)
    let mut cycles = 0
    while get(s, "busy") == 1UL && cycles < 6000 {
      s.rising_edge("clock")
      cycles += 1
      if interrupt && get(s, "state") == 29UL {
        // Reset after the first synchronous read, before any pipeline result.
        s.rising_edge("clock")
        put(s, "reset", 1, 1UL)
        s.rising_edge("clock")
        put(s, "reset", 1, 0UL)
        for _ in 0..<20 {
          s.rising_edge("clock")
        }
        break
      }
    }
    assert_true(cycles < 6000)
    let error = get(s, "error")
    let products = get(s, "products")
    put(s, "scratch_read", 1, 1UL)
    let words = []
    for i in 0..<384 {
      put(s, "scratch_read_address", 15, i.to_uint64())
      s.rising_edge("clock")
      words.push(get(s, "scratch_read_data"))
    }
    (words, error, products, cycles)
  }
  for
    (op, n, a, b, dst, flags) in [
      (1U, 64U, 0U, 0U, 128U, 0U),
      (2U, 64U, 0U, 64U, 128U, 0U),
      (3U, 64U, 0U, 64U, 128U, 0U),
      (3U, 64U, 0U, 0U, 0U, 2U),
      (2U, 64U, 0U, 67U, 128U, 1U),
      (3U, 64U, 0U, 66U, 128U, 1U),
      (12U, 64U, 0U, 0U, 128U, 0U),
      (13U, 64U, 0U, 64U, 128U, 0U),
      (2U, 63U, 1U, 65U, 129U, 0U),
      (3U, 64U, 1U, 65U, 129U, 0U),
      (1U, 64U, 0U, 0U, 1U, 0U),
      (2U, 3U, 1U, 65U, 129U, 0U),
    ] {
    let old = run(units[0], op, n, a, b, dst, flags, false)
    let next = run(units[1], op, n, a, b, dst, flags, false)
    assert_eq(next.0, old.0, msg="all scratch words, opcode \{op}")
    assert_eq(next.1, old.1)
    assert_eq(next.2, old.2)
    if op == 2U && n == 64U && flags == 0U {
      assert_eq(old.3 - next.3, 96)
    }
    println(
      "VECTOR4_EXACT_CASE_PASS op=\{op} n=\{n} a=\{a} b=\{b} dst=\{dst} flags=\{flags} saved=\{old.3-next.3}",
    )
  }
  let old = run(units[0], 3U, 64U, 0U, 64U, 128U, 0U, true)
  let next = run(units[1], 3U, 64U, 0U, 64U, 128U, 0U, true)
  assert_eq(next.0, old.0)
  assert_eq(next.1, old.1)
  println("VECTOR4_EXACT_BANKS_SCALAR_FALLBACK_REDUCTIONS_RESET_PASS")
}

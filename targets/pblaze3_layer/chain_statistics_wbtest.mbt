///|
test "segment statistics accept continuous events and preserve overflow clear and reset" {
  let b = @wire.ModuleBuilder::new("ChainStatisticsFixture")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let rs = b.input("reset", @wire.reset())
  b.input_timing(rs, SampledIn(d.id()))
  let reset = b.synchronous_reset(rs, 0UL)
  let accept = input(b, d, "accept", 1)
  let finish = input(b, d, "finish", 1)
  let cycles = input(b, d, "cycles", 64)
  let words = input(b, d, "words", 32)
  let pending = b.register_state_in(d, @wire.bits(1), reset~)
  for
    (offset, value) in chain_statistics(
      b,
      d,
      reset,
      accept,
      finish,
      [(0UL, cycles), (8UL, words)],
      pending,
    ) {
    out(b, "sum_" + offset.to_string(), value)
  }
  out(b, "pending", pending.value())
  let design = b.finish()
  let trace = @env.get_env_var("LUNACHIP_CHAIN_STATS_PRINT") == Some("1")
  if trace {
    let emitted = @sv.emit_design(
      @ir.Design::single("chain-statistics/v1", design),
    )
    println("STATS-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println("STATS-PORT " + entry.source_name() + " " + entry.identifier())
      }
    }
    println("STATS-SV-BEGIN")
    println(emitted.source())
    println("STATS-SV-END")
  }
  let sim = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
    if trace {
      println(
        "STATS-SET " + name + " " + width.to_string() + " " + value.to_string(),
      )
    }
  }
  fn check(name : String, value : UInt64) -> Unit raise {
    assert_eq(sim.output(name).value_bits(), value)
    if trace {
      println("STATS-CHECK " + name + " " + value.to_string())
    }
  }
  let mut expected_cycles = 0UL
  let mut expected_words = 0UL
  let mut old_valid = false
  let mut old_clear = false
  let mut old_cycles = 0UL
  let mut old_words = 0UL
  let mut seed = 0x6a09e667f3bcc909UL
  for edge in 0..<2003 {
    seed = seed * 6364136223846793005UL + 1442695040888963407UL
    let reset_now = [0, 1, 17, 1000, 2000].contains(edge)
    let clear_now = edge % 11 == 0
    let finish_now = edge % 7 != 0
    let cycles_now = if edge % 5 == 0 { 0xffffffffffffffffUL } else { seed }
    let words_now = seed & 0xffffffffUL
    put("reset", 1, if reset_now { 1UL } else { 0UL })
    put("accept", 1, if clear_now { 1UL } else { 0UL })
    put("finish", 1, if finish_now { 1UL } else { 0UL })
    put("cycles", 64, cycles_now)
    put("words", 32, words_now)
    sim.rising_edge("clock")
    if trace {
      println("STATS-EDGE")
    }
    if reset_now {
      expected_cycles = 0UL
      expected_words = 0UL
    } else if old_valid {
      expected_cycles = if old_clear {
        0UL
      } else {
        expected_cycles + old_cycles
      }
      expected_words = if old_clear {
        0UL
      } else {
        (expected_words + old_words) & 0xffffffffUL
      }
    }
    old_valid = !reset_now && (clear_now || finish_now)
    old_clear = clear_now
    old_cycles = cycles_now
    old_words = words_now
    check("sum_0", expected_cycles & 0xffffffffUL)
    check("sum_4", expected_cycles >> 32)
    check("sum_8", expected_words)
    check("pending", if old_valid { 1UL } else { 0UL })
  }
  println("CHAIN_STATISTICS_CONTINUOUS_RESET_PASS edges=2003 event_interval=1")
}

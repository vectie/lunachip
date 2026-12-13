///|
fn store_observer_fixture(dual~ : Bool = false) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("StoreObserverFixture")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let rs = b.input("reset", @wire.reset())
  b.input_timing(rs, SampledIn(d.id()))
  let reset = b.synchronous_reset(rs, 0UL)
  let sample = input(b, d, "commit", 1)
  let address = input(b, d, "address", 32)
  let value = input(b, d, "value", 32)
  let p = ArgmaxCommitPipe::new(b, d, reset, sample, address, value)
  let t = ArgmaxTransaction::new(
    b,
    d,
    reset,
    input(b, d, "begin", 1),
    input(b, d, "finish", 1),
    input(b, d, "failed", 1),
  )
  let configure = input(b, d, "configure", 1)
  let config_address = input(b, d, "config_address", 32)
  let config_data = input(b, d, "config_data", 32)
  let (clear, registers) = streaming_argmax(
    b,
    d,
    reset,
    configure,
    config_address,
    config_data,
    sample,
    address,
    value,
    pipeline=Some(p),
    transaction=Some(t),
  )
  let pending = if dual {
    let p2 = ArgmaxCommitPipe::new(b, d, reset, sample, address, value)
    let (_, r2) = streaming_argmax(
      b,
      d,
      reset,
      configure,
      config_address,
      config_data,
      sample,
      address,
      value,
      pipeline=Some(p2),
      transaction=Some(t),
      config_offset=0x2d0UL,
      transaction_control=false,
    )
    for r in r2 {
      registers.push(r)
    }
    b.bit_or(p.pending, p2.pending)
  } else {
    p.pending
  }
  out(b, "clear", clear)
  out(b, "pending", b.bit_or(pending, t.pending))
  for (address, value) in registers {
    if address != 0x94UL {
      out(b, "csr_" + address.to_string(), value)
    } else {
      let port = b.output("csr_148", value.signal_type())
      b.output_timing(port, Static)
      b.connect(port, value)
    }
  }
  b.finish()
}

///|
test "single pass STORE checkpoints rollback exact argmax and suppress premature publication" {
  let hw = store_observer_fixture()
  let s = @sim.Simulator::prepare(hw)
  let emit = @env.get_env_var("LUNACHIP_STORE_OBSERVER_PRINT") == Some("1")
  if emit {
    let rtl = @sv.emit_design(@ir.Design::single("store-observer/v1", hw))
    println("STORE-OBSERVER-TOP " + rtl.modules()[0].identifier())
    for entry in rtl.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "STORE-OBSERVER-PORT " +
          entry.source_name() +
          " " +
          entry.identifier(),
        )
      }
    }
    println("STORE-OBSERVER-SV-BEGIN")
    println(rtl.source())
    println("STORE-OBSERVER-SV-END")
  }
  fn put(
    s : @sim.Simulator,
    emit : Bool,
    name : String,
    width : Int32,
    value : UInt64,
  ) -> Unit raise {
    argmax_put(s, name, width, value)
    if emit {
      println("STORE-OBSERVER-SET \{name} \{width} \{value}")
    }
  }
  fn tick(s : @sim.Simulator, emit : Bool) -> Unit raise {
    s.rising_edge("clock")
    if emit {
      println("STORE-OBSERVER-EDGE")
      for name in ["pending", "csr_68", "csr_72", "csr_76"] {
        println(
          "STORE-OBSERVER-CHECK " + name + " " + argmax_get(s, name).to_string(),
        )
      }
    }
  }
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      put(s, emit, name, node.signal_type().width().bits(), 0UL)
    }
  }
  put(s, emit, "reset", 1, 1UL)
  tick(s, emit)
  put(s, emit, "reset", 1, 0UL)
  let mut seed = 0x51892173U
  for trial in 0..<48 {
    put(s, emit, "configure", 1, 1UL)
    put(s, emit, "config_address", 32, 0x44UL)
    put(s, emit, "config_data", 32, 192UL)
    tick(s, emit)
    put(s, emit, "config_address", 32, 0x48UL)
    put(s, emit, "config_data", 32, 0x1000UL)
    tick(s, emit)
    put(s, emit, "configure", 1, 0UL)
    let mut best = 0U
    let mut expected = 0UL
    for block in 0..<3 {
      // First attempt must contribute nothing, including NaNs and an out-of-order
      // address. Retry without re-arming proves every mutable register rolls back.
      for attempt in 0..<2 {
        let fail_attempt = attempt == 0
        let interrupt = fail_attempt && trial % 3 == 0
        let count = if interrupt { 1 + trial % 63 } else { 64 }
        put(s, emit, "begin", 1, 1UL)
        for i in 0..<count {
          seed = seed * 1664525U + 1013904223U
          let word = if fail_attempt {
            if i == 2 {
              0x7fc01234U
            } else {
              0x7f7fffffU
            }
          } else if trial % 4 == 0 {
            if i % 2 == 0 {
              0U
            } else {
              0x80000000U
            }
          } else {
            (seed & 0x807fffffU) | 0x3f000000U
          }
          let key = if (word & 0x7fffffffU) == 0U {
            0x80000000U
          } else if (word & 0x80000000U) != 0U {
            word.lnot()
          } else {
            word ^ 0x80000000U
          }
          if !fail_attempt && ((block == 0 && i == 0) || key > best) {
            best = key
            expected = (block * 64 + i).to_uint64()
          }
          put(s, emit, "commit", 1, 1UL)
          put(
            s,
            emit,
            "address",
            32,
            0x1000UL +
            (block * 64 + (if fail_attempt && i == 3 { 2 } else { i })).to_uint64() *
            4UL,
          )
          put(s, emit, "value", 32, word.to_uint64())
          tick(s, emit)
          put(s, emit, "begin", 1, 0UL)
          assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
          if trial % 5 == 0 {
            put(s, emit, "commit", 1, 0UL)
            tick(s, emit)
          }
        }
        put(s, emit, "commit", 1, 0UL)
        // Exercise both failure while stages are live and delayed B responses.
        for _ in 0..<(if interrupt { 0 } else { 3 + trial % 7 }) {
          tick(s, emit)
        }
        assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
        put(s, emit, if fail_attempt { "failed" } else { "finish" }, 1, 1UL)
        tick(s, emit)
        put(s, emit, "failed", 1, 0UL)
        put(s, emit, "finish", 1, 0UL)
        for _ in 0..<3 {
          tick(s, emit)
        }
        assert_eq(argmax_get(s, "pending"), 0UL)
        assert_eq(
          argmax_get(s, "csr_76"),
          if block == 2 && !fail_attempt {
            expected
          } else {
            0xffffffffUL
          },
        )
      }
    }
    // An open transaction is erased by reset, including in-flight data.
    put(s, emit, "begin", 1, 1UL)
    put(s, emit, "commit", 1, 1UL)
    tick(s, emit)
    put(s, emit, "begin", 1, 0UL)
    put(s, emit, "commit", 1, 0UL)
    put(s, emit, "reset", 1, 1UL)
    tick(s, emit)
    put(s, emit, "reset", 1, 0UL)
    for _ in 0..<3 {
      tick(s, emit)
    }
    assert_eq(argmax_get(s, "pending"), 0UL)
    assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
  }
}

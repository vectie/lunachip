///|
fn argmax_pipeline_fixture(pipelined : Bool) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("ArgmaxPipelineFixture")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let rs = b.input("reset", @wire.reset())
  b.input_timing(rs, SampledIn(d.id()))
  let reset = b.synchronous_reset(rs, 0UL)
  let commit = input(b, d, "commit", 1)
  let address = input(b, d, "address", 32)
  let value = input(b, d, "value", 32)
  let pipeline = if pipelined {
    Some(ArgmaxCommitPipe::new(b, d, reset, commit, address, value))
  } else {
    None
  }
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
    commit,
    address,
    value,
    pipeline~,
  )
  out(b, "clear", clear)
  for (address, value) in registers {
    if address == 0x94UL {
      let port = b.output("csr_" + address.to_string(), value.signal_type())
      b.output_timing(port, Static)
      b.connect(port, value)
    } else {
      out(b, "csr_" + address.to_string(), value)
    }
  }
  if pipeline is Some(p) {
    out(b, "pending", p.pending)
  } else {
    out_static(b, "pending", 1, 0UL)
  }
  let (_, reference) = streaming_argmax(
    b, d, reset, configure, config_address, config_data, commit, address, value,
  )
  for (address, value) in reference {
    if address == 0x4cUL {
      continue
    }
    let port = b.output(
      "reference_csr_" + address.to_string(),
      value.signal_type(),
    )
    b.output_timing(
      port,
      if address == 0x94UL {
        Static
      } else {
        ProducedIn(d.id())
      },
    )
    b.connect(port, value)
  }
  let actual = Map::from_iter(registers.iter())[0x4cUL]
  let expected = Map::from_iter(reference.iter())[0x4cUL]
  out(b, "reference", expected)
  let equal = b.equal(actual, expected)
  out(b, "equal_now", equal)
  out(
    b,
    "equivalent",
    if pipeline is Some(p) {
      b.bit_or(p.pending, equal)
    } else {
      equal
    },
  )
  b.finish()
}

///|
test "argmax pipeline seeded stream agrees with the unpipelined observer after drainage" {
  let hw = argmax_pipeline_fixture(true)
  let s = @sim.Simulator::prepare(hw)
  let emit = @env.get_env_var("LUNACHIP_ARGMAX_PROOF_PRINT") == Some("1")
  fn set(
    s : @sim.Simulator,
    emit : Bool,
    name : String,
    width : Int32,
    value : UInt64,
  ) -> Unit raise {
    argmax_put(s, name, width, value)
    if emit {
      println(
        "ARGMAX-SET " + name + " " + width.to_string() + " " + value.to_string(),
      )
    }
  }
  fn tick(s : @sim.Simulator, emit : Bool) -> Unit raise {
    s.rising_edge("clock")
    if emit {
      println("ARGMAX-EDGE")
    }
    for
      name in [
        "csr_68", "csr_72", "csr_76", "pending", "reference", "equivalent", "clear",
      ] {
      let x = argmax_get(s, name)
      if emit {
        println("ARGMAX-CHECK " + name + " " + x.to_string())
      }
    }
    assert_eq(argmax_get(s, "equivalent"), 1UL)
  }
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      set(s, emit, name, node.signal_type().width().bits(), 0UL)
    }
  }
  set(s, emit, "reset", 1, 1UL)
  tick(s, emit)
  set(s, emit, "reset", 1, 0UL)
  let mut seed = 0x82612731U
  for trial in 0..<64 {
    let count = 1 + trial % 17
    set(s, emit, "configure", 1, 1UL)
    set(s, emit, "config_address", 32, 0x44UL)
    set(s, emit, "config_data", 32, count.to_uint64())
    tick(s, emit)
    set(s, emit, "config_address", 32, 0x48UL)
    set(s, emit, "config_data", 32, 0x1000UL)
    tick(s, emit)
    set(s, emit, "configure", 1, 0UL)
    for i in 0..<count {
      seed = seed * 1664525U + 1013904223U
      set(s, emit, "commit", 1, 1UL)
      set(
        s,
        emit,
        "address",
        32,
        0x1000UL +
        (if trial % 7 == 0 && i == 1 { 0 } else { i }).to_uint64() * 4UL,
      )
      set(s, emit, "value", 32, seed.to_uint64())
      tick(s, emit)
      if trial % 5 == 0 {
        set(s, emit, "commit", 1, 0UL)
        tick(s, emit)
      }
    }
    set(s, emit, "commit", 1, 0UL)
    if trial % 11 == 0 {
      set(s, emit, "reset", 1, 1UL)
      tick(s, emit)
      set(s, emit, "reset", 1, 0UL)
    }
    for _ in 0..<3 {
      tick(s, emit)
    }
    assert_eq(argmax_get(s, "pending"), 0UL)
  }
}

///|
fn argmax_put(
  s : @sim.Simulator,
  name : String,
  width : Int32,
  value : UInt64,
) -> Unit raise {
  s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
}

///|
fn argmax_get(s : @sim.Simulator, name : String) -> UInt64 raise {
  s.settle()
  let x = s.output(name)
  assert_true(x.is_fully_known(), msg=name)
  x.value_bits()
}

///|
fn argmax_configure(
  s : @sim.Simulator,
  address : UInt64,
  data : UInt64,
) -> Unit raise {
  argmax_put(s, "configure", 1, 1UL)
  argmax_put(s, "config_address", 32, address)
  argmax_put(s, "config_data", 32, data)
  s.rising_edge("clock")
  argmax_put(s, "configure", 1, 0UL)
}

///|
test "argmax pipeline accepts consecutive commits and drains before publishing the exact first maximum" {
  let hw = argmax_pipeline_fixture(true)
  if @env.get_env_var("LUNACHIP_ARGMAX_PROOF_PRINT") == Some("1") {
    let emitted = @sv.emit_design(@ir.Design::single("argmax-pipeline/v1", hw)) catch {
      @sv.UnreachableNode(module_name~, node~) =>
        fail("unreachable node \{node} in \{module_name}")
      e => raise e
    }
    println("ARGMAX-PROOF-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is InputPort || entry.kind() is OutputPort {
        println(
          "ARGMAX-PROOF-PORT " + entry.source_name() + " " + entry.identifier(),
        )
      }
    }
    println("ARGMAX-SV-BEGIN")
    println(emitted.source())
    println("ARGMAX-SV-END")
  }
  let s = @sim.Simulator::prepare(hw)
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      argmax_put(s, name, node.signal_type().width().bits(), 0UL)
    }
  }
  argmax_put(s, "reset", 1, 1UL)
  s.rising_edge("clock")
  argmax_put(s, "reset", 1, 0UL)
  for
    (values, expected) in [
      ([0x3f800000UL, 0x40000000UL, 0x40400000UL], 2UL),
      ([0xc0400000UL, 0xc0000000UL, 0xc0000000UL], 1UL),
      ([0x80000000UL, 0UL, 0xbf800000UL], 0UL),
      ([0x80000001UL, 1UL, 0UL], 1UL),
      ([0x7f800000UL, 1UL, 2UL], 0xffffffffUL),
      ([1UL, 2UL, 0x7fc00001UL], 0xffffffffUL),
      ([0x7f7fffffUL], 0UL),
    ] {
    argmax_configure(s, 0x44UL, values.length().to_uint64())
    argmax_configure(s, 0x48UL, 0x1000UL)
    for i, value in values {
      argmax_put(s, "commit", 1, 1UL)
      argmax_put(s, "address", 32, 0x1000UL + i.to_uint64() * 4UL)
      argmax_put(s, "value", 32, value)
      s.rising_edge("clock")
      assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
    }
    argmax_put(s, "commit", 1, 0UL)
    assert_eq(argmax_get(s, "pending"), 1UL)
    s.rising_edge("clock")
    assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
    s.rising_edge("clock")
    assert_eq(argmax_get(s, "pending"), 0UL)
    assert_eq(argmax_get(s, "csr_76"), expected)
  }
  // A duplicate first address invalidates the complete ordered stream.
  argmax_configure(s, 0x44UL, 2UL)
  argmax_configure(s, 0x48UL, 0x1000UL)
  for address in [0x1000UL, 0x1000UL, 0x1004UL] {
    argmax_put(s, "commit", 1, 1UL)
    argmax_put(s, "address", 32, address)
    argmax_put(s, "value", 32, 0x3f800000UL)
    s.rising_edge("clock")
  }
  argmax_put(s, "commit", 1, 0UL)
  for _ in 0..<3 {
    s.rising_edge("clock")
  }
  assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
  // Configuration or reset must cancel captured and prepared old candidates.
  for cancel in 0..<3 {
    argmax_configure(s, 0x44UL, 2UL)
    argmax_configure(s, 0x48UL, 0x1000UL)
    for i in 0..<2 {
      argmax_put(s, "commit", 1, 1UL)
      argmax_put(s, "address", 32, 0x1000UL + i.to_uint64() * 4UL)
      argmax_put(s, "value", 32, 0x7f7fffffUL)
      s.rising_edge("clock")
    }
    argmax_put(s, "commit", 1, 0UL)
    if cancel == 2 {
      argmax_put(s, "reset", 1, 1UL)
      s.rising_edge("clock")
      argmax_put(s, "reset", 1, 0UL)
    } else {
      argmax_configure(
        s,
        if cancel == 0 {
          0x44UL
        } else {
          0x48UL
        },
        if cancel == 0 {
          1UL
        } else {
          0x2000UL
        },
      )
    }
    for _ in 0..<3 {
      s.rising_edge("clock")
    }
    assert_eq(argmax_get(s, "pending"), 0UL)
    assert_eq(argmax_get(s, "csr_76"), 0xffffffffUL)
    argmax_configure(s, 0x44UL, 1UL)
    argmax_configure(s, 0x48UL, 0x2000UL)
    argmax_put(s, "commit", 1, 1UL)
    argmax_put(s, "address", 32, 0x2000UL)
    argmax_put(s, "value", 32, 0xbf800000UL)
    s.rising_edge("clock")
    argmax_put(s, "commit", 1, 0UL)
    for _ in 0..<2 {
      s.rising_edge("clock")
    }
    assert_eq(argmax_get(s, "csr_76"), 0UL)
  }
}

///|
test "SWG1 matches all seven instructions with in-place output and rejects alias and NaN" {
  let design = deep_add_machine(
    true,
    eager_weight_reads=true,
    state_scratch_mux=true,
    fused_swiglu=true,
  )
  let s = @sim.Simulator::prepare(design)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let value = s.output(name)
    assert_true(value.is_fully_known(), msg=name)
    value.value_bits()
  }
  for node in design.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  let inputs : Array[UInt32] = [
    0U, 0x80000000U, 0x3e800000U, 0xbe800000U, 0x3f800000U, 0xbf800000U, 0x41800000U,
    0xc1800000U, 0x42000000U, 0xc2000000U, 0x42200000U, 0xc2200000U, 1U, 0x80000001U,
    0x00800000U, 0x80800000U,
  ]
  fn run(
    fused : Bool,
    dst : UInt32,
    bad : Bool,
    overlaps : Bool,
    mixed : Bool,
  ) -> (Array[UInt64], UInt64) raise {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("scratch_read", 1, 0UL)
    put("scratch_write", 1, 1UL)
    for i in 0..<256 {
      let bits = if i < 64 {
        if bad && i == 7 {
          0x7fc00001U
        } else {
          inputs[i % inputs.length()]
        }
      } else if i < 128 {
        Float::from_double((i % 13 - 6).to_double() / 4.0).reinterpret_as_uint()
      } else {
        0xdeadbeefU
      }
      put("scratch_address", 15, i.to_uint64())
      put("scratch_data", 32, bits.to_uint64())
      s.rising_edge("clock")
    }
    put("scratch_write", 1, 0UL)
    let p : Array[Array[UInt32]] = []
    for pass in 0..<(if mixed { 2 } else { 1 }) {
      if pass == 1 {
        // Switch from fused ownership to both ordinary unary pipelines and
        // back, with no reset or host intervention between descriptors.
        emit(p, 11U, 64U, 64U, 0U, 64U)
        emit(p, 9U, 64U, 64U, 0U, 64U)
      }
      if fused {
        emit(p, 13U, if overlaps { 1U } else { dst }, 0U, 64U, 64U, flags=1U)
      } else {
        emit(p, 12U, 128U, 0U, 0U, 64U)
        emit(p, 11U, 128U, 128U, 0U, 64U)
        emit(p, 2U, 192U, 128U, 0U, 64U, flags=2U, imm=0x3f800000U)
        emit(p, 9U, 192U, 192U, 0U, 64U)
        emit(p, 13U, 128U, 0U, 128U, 64U)
        emit(p, 3U, 128U, 128U, 192U, 64U)
        emit(p, 3U, dst, 128U, 64U, 64U)
      }
    }
    emit(p, 0U, 0U, 0U, 0U, 0U)
    put("program_write", 1, 1UL)
    for i, row in p {
      for j, w in row {
        put("program_address", 15, (i * 16 + j).to_uint64())
        put("program_data", 32, w.to_uint64())
        s.rising_edge("clock")
      }
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, p.length().to_uint64())
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let mut cycles = 0
    while get("busy") == 1UL && cycles < 6000 {
      s.rising_edge("clock")
      cycles += 1
    }
    assert_true(cycles < 6000)
    let error = get("error")
    if bad || overlaps {
      assert_eq(error, if overlaps { 1UL } else { 3UL })
    } else {
      assert_eq(error, 0UL)
    }
    put("scratch_read", 1, 1UL)
    let output = []
    for i in 0..<64 {
      put("scratch_read_address", 15, dst.to_uint64() + i.to_uint64())
      s.rising_edge("clock")
      output.push(get("scratch_read_data"))
    }
    (output, get("cycles_low"))
  }
  for dst in [0U, 64U] {
    let (reference, legacy_cycles) = run(false, dst, false, false, false)
    let (fused, fused_cycles) = run(true, dst, false, false, false)
    assert_eq(fused, reference)
    assert_true(fused_cycles < legacy_cycles)
  }
  let (reference, _) = run(false, 0U, false, false, true)
  let (fused, _) = run(true, 0U, false, false, true)
  assert_eq(fused, reference)
  ignore(run(true, 0U, true, false, false))
  ignore(run(true, 0U, false, true, false))
}

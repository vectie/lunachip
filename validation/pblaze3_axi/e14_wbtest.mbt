///|
test "E14 restores every admitted BF16 bit pattern across packet boundaries and stalls" {
  for stalls in [false, true] {
    e14_check(stalls~, corrupt_last=false)
  }
}

///|
test "E14 detects incorrect physical framing without changing decoded data" {
  e14_check(stalls=true, corrupt_last=true)
}

///|
fn e14_check(
  stalls~ : Bool,
  corrupt_last~ : Bool,
  paired_e13~ : Bool = false,
) -> Unit raise {
  let bits = if paired_e13 { 13 } else { 14 }
  let code_count = 1 << bits
  let input_beats = if paired_e13 { 13 } else { 7 }
  let output_beats = if paired_e13 { 16 } else { 8 }
  let hw = if paired_e13 { @axi.e13_decoder() } else { @axi.e14_decoder() }
  ignore(
    @systemverilog.emit_design(@ir.Design::single("weight-decoder-test/v1", hw)),
  )
  let sim = @sim.Simulator::prepare(hw)
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      set(sim, name, node.signal_type().width().bits(), 0UL)
    }
  }
  let mut tick = 0
  fn edge() -> Unit raise {
    sim.apply_event(
      @sim.TimestampEvent::checked(
        @sim.SimulationTime::from_uint64(tick.to_uint64()),
        [],
        [@ir.ClockDomainId::new(0)],
      ),
    )
    tick += 1
  }
  set(sim, "reset", 1, 1UL)
  edge()
  set(sim, "reset", 1, 0UL)
  // One sweep of all codes in permuted order gives all signs, mantissas and
  // exponents at every packing alignment. This oracle packs individual bits.
  let codes = Array::makei(code_count, i => {
    ((i * 4051 + 137) % code_count).to_uint64()
  })
  let packed = Array::make(code_count * bits / 32, 0UL)
  let expected = Array::make(code_count / 2, 0UL)
  for i, code in codes {
    for bit in 0..<bits {
      if (code & (1UL << bit)) != 0UL {
        let offset = i * bits + bit
        packed[offset / 32] = packed[offset / 32] | (1UL << (offset % 32))
      }
    }
    let bf16 = (code & 127UL) |
      (((code >> 8) + (if paired_e13 { 96UL } else { 80UL })) << 7) |
      ((code & 128UL) << 8)
    expected[i / 2] = expected[i / 2] | (bf16 << (16 * (i % 2)))
  }
  let mut sent = 0
  let mut received = 0
  let mut bad = 0
  let mut random = 0x673a152U
  let mut presenting = false
  let mut held : Array[UInt64]? = None
  let mut first_output = -1
  let mut last_output = -1
  while tick < 3000 && received < expected.length() / 32 {
    random = random * 1664525U + 1013904223U
    if sent < packed.length() / 32 && (!stalls || random % 4U != 0U) {
      presenting = true
    }
    let ready = !stalls || random % 7U >= 2U
    set(sim, "input_valid", 1, if presenting { 1UL } else { 0UL })
    let last = sent % input_beats == input_beats - 1
    set(sim, "input_last", 1, if last != corrupt_last { 1UL } else { 0UL })
    set(sim, "output_ready", 1, if ready { 1UL } else { 0UL })
    for i in 0..<32 {
      set(sim, "input_word\{i}", 32, packed.get(sent * 32 + i).unwrap_or(0UL))
    }
    sim.settle()
    let outputs = Array::makei(32, i => value(sim, "output_word\{i}"))
    if held is Some(old) {
      assert_eq(value(sim, "output_valid"), 1UL)
      assert_eq(outputs, old)
    }
    held = None
    if value(sim, "output_valid") == 1UL {
      assert_eq(
        value(sim, "output_last"),
        if received % output_beats == output_beats - 1 {
          1UL
        } else {
          0UL
        },
      )
      if ready {
        if first_output < 0 {
          first_output = tick
        }
        last_output = tick
        for i, word in outputs {
          assert_eq(
            word,
            expected[received * 32 + i],
            msg="packet \{received} word \{i}",
          )
        }
        received += 1
      } else {
        held = Some(outputs)
      }
    }
    if presenting && value(sim, "input_ready") == 1UL {
      sent += 1
      presenting = false
      assert_eq(value(sim, "bad_last"), if corrupt_last { 1UL } else { 0UL })
      if value(sim, "bad_last") == 1UL {
        bad += 1
      }
    } else {
      assert_eq(value(sim, "bad_last"), 0UL)
    }
    edge()
  }
  assert_eq(sent, packed.length() / 32)
  assert_eq(received, expected.length() / 32)
  assert_eq(bad, if corrupt_last { sent } else { 0 })
  if !stalls {
    assert_eq(last_output - first_output + 1, received)
  }
  set(sim, "input_valid", 1, 0UL)
  set(sim, "output_ready", 1, 1UL)
  for _ in 0..<10 {
    sim.settle()
    assert_eq(value(sim, "output_valid"), 0UL)
    edge()
  }
  // Reset/clear at every logical generation phase, including buffered outputs.
  for clear in ["clear", "reset"] {
    for count in 0..<output_beats {
      set(sim, "output_ready", 1, 1UL)
      set(sim, "input_valid", 1, 1UL)
      for i in 0..<count {
        set(sim, "input_last", 1, if i == input_beats - 1 { 1UL } else { 0UL })
        edge()
      }
      set(sim, clear, 1, 1UL)
      edge()
      set(sim, clear, 1, 0UL)
      set(sim, "input_valid", 1, 0UL)
      for _ in 0..<10 {
        sim.settle()
        assert_eq(value(sim, "output_valid"), 0UL)
        edge()
      }
    }
  }
}

///|
test "paired E13 restores all codes at II1 and arbitrary backpressure" {
  for stalls in [false, true] {
    e14_check(stalls~, corrupt_last=false, paired_e13=true)
  }
}

///|
test "paired E13 checks physical framing including buffered output phases" {
  e14_check(stalls=true, corrupt_last=true, paired_e13=true)
}

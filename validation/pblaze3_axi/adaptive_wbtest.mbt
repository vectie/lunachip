///|
test "adaptive decoder exact mixed formats full codes stalls and held final metadata" {
  for stalls in [false, true] {
    adaptive_check(stalls~)
  }
}

///|
fn adaptive_check(stalls~ : Bool) -> Unit raise {
  let hw = @axi.adaptive_decoder()
  ignore(
    @systemverilog.emit_design(
      @ir.Design::single("adaptive-decoder-test/v1", hw),
    ),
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
  let packets : Array[Array[UInt64]] = []
  let tags : Array[UInt64] = []
  let lasts : Array[Bool] = []
  let expected : Array[Array[UInt64]] = []
  // Every code for each width, including min/max admitted base and sign.
  for
    (width, base) in [
      (12, 80),
      (13, 80),
      (14, 80),
      (12, 128),
      (13, 112),
      (12, 107),
    ] {
    let tag = (((width - 12) << 6) | (base - 80)).to_uint64()
    for slot in 0..<((1 << width) / 1024) {
      let packed = Array::make(width * 32, 0UL)
      let results = Array::make(512, 0UL)
      for lane in 0..<1024 {
        let i = slot * 1024 + lane
        let code = ((i * 4051 + 137) % (1 << width)).to_uint64()
        for bit in 0..<width {
          if (code & (1UL << bit)) != 0UL {
            let at = lane * width + bit
            packed[at / 32] = packed[at / 32] | (1UL << (at % 32))
          }
        }
        let word = (code & 127UL) |
          ((code & 128UL) << 8) |
          ((base.to_uint64() + (code >> 8)) << 7)
        results[lane / 2] = results[lane / 2] | (word << (16 * (lane % 2)))
      }
      for i in 0..<width {
        packets.push(packed[i * 32:i * 32 + 32].to_owned())
        tags.push(tag)
        lasts.push(i == width - 1)
      }
      for i in 0..<16 {
        expected.push(results[i * 32:i * 32 + 32].to_owned())
      }
    }
  }
  let mut sent = 0
  let mut received = 0
  let mut presenting = false
  let mut held : (Array[UInt64], UInt64)? = None
  let mut random = 0x6715923U
  let mut first_output = -1
  let mut last_output = -1
  while tick < 10000 && received < expected.length() {
    random = random * 1664525U + 1013904223U
    if sent < packets.length() && (!stalls || random % 4U != 0U) {
      presenting = true
    }
    let ready = !stalls || random % 7U >= 2U
    set(sim, "input_valid", 1, if presenting { 1UL } else { 0UL })
    set(
      sim,
      "input_last",
      1,
      if lasts.get(sent).unwrap_or(false) {
        1UL
      } else {
        0UL
      },
    )
    // Switch immediately after physical LAST, before the buffered logical LAST.
    set(sim, "metadata", 8, tags.get(sent).unwrap_or(255UL))
    set(sim, "output_ready", 1, if ready { 1UL } else { 0UL })
    for i in 0..<32 {
      set(
        sim,
        "input_word\{i}",
        32,
        if sent < packets.length() {
          packets[sent][i]
        } else {
          0UL
        },
      )
    }
    sim.settle()
    assert_eq(value(sim, "bad_last"), 0UL)
    assert_eq(value(sim, "bad_format"), 0UL)
    let actual = Array::makei(32, i => value(sim, "output_word\{i}"))
    if held is Some((old, last)) {
      assert_eq(value(sim, "output_valid"), 1UL)
      assert_eq(actual, old)
      assert_eq(value(sim, "output_last"), last)
    }
    held = None
    if value(sim, "output_valid") == 1UL {
      assert_eq(
        value(sim, "output_last"),
        if received % 16 == 15 {
          1UL
        } else {
          0UL
        },
      )
      if ready {
        assert_eq(actual, expected[received], msg="packet \{received}")
        if first_output < 0 {
          first_output = tick
        }
        last_output = tick
        received += 1
      } else {
        held = Some((actual, value(sim, "output_last")))
      }
    }
    if presenting && value(sim, "input_ready") == 1UL {
      sent += 1
      presenting = false
    }
    edge()
  }
  assert_eq(sent, packets.length())
  assert_eq(received, expected.length())
  if !stalls {
    assert_eq(last_output - first_output + 1, expected.length())
  }
}

///|
test "adaptive decoder invalid metadata framing reset and cancellation" {
  let hw = @axi.adaptive_decoder()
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
  for tag in 0..<256 {
    set(sim, "reset", 1, 1UL)
    edge()
    set(sim, "reset", 1, 0UL)
    set(sim, "input_valid", 1, 1UL)
    set(sim, "input_last", 1, 0UL)
    set(sim, "output_ready", 1, 1UL)
    set(sim, "metadata", 8, tag.to_uint64())
    sim.settle()
    let legal = tag <= 48 || (tag >= 64 && tag <= 96) || tag == 128
    assert_eq(value(sim, "input_ready"), 1UL)
    assert_eq(value(sim, "bad_format"), if legal { 0UL } else { 1UL })
  }
  for phase in 0..<16 {
    set(sim, "reset", 1, 1UL)
    edge()
    set(sim, "reset", 1, 0UL)
    set(sim, "metadata", 8, 0UL)
    set(sim, "input_valid", 1, 1UL)
    set(sim, "input_last", 1, 0UL)
    set(sim, "output_ready", 1, 1UL)
    for _ in 0..<phase {
      edge()
    }
    sim.settle()
    if phase == 14 {
      assert_eq(value(sim, "bad_last"), 1UL)
    }
    set(sim, "clear", 1, 1UL)
    sim.settle()
    assert_eq(value(sim, "input_ready"), 0UL)
    assert_eq(value(sim, "output_valid"), 0UL)
    edge()
    set(sim, "clear", 1, 0UL)
    set(sim, "input_valid", 1, 0UL)
    sim.settle()
    assert_eq(value(sim, "output_valid"), 0UL)
  }
}

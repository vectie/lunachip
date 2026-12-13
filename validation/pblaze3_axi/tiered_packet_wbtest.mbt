///|
test "tiered packet expander retains bits order and one packet per clock" {
  let hw = @axi.tiered_packet_decoder()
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
  let pending : Array[(Array[UInt64], Bool, UInt64)] = []
  let mut head = 0
  let mut seed = 0x891f72c3U
  let mut continuous_sent = 0
  let mut continuous_received = 0
  let mut held : (Array[UInt64], UInt64, UInt64)? = None
  for t in 0..<768 {
    seed = seed * 1664525U + 1013904223U
    let continuous = t < 256
    let clear = t == 320 || t == 480
    let reset = t == 600
    let running = continuous || seed % 9U != 0U
    let ready = continuous || seed % 7U > 1U
    let valid = continuous || seed % 5U != 0U
    let base = if t % 31 == 0 { 129 } else { 80 + t % 49 }
    let offset = if t % 29 == 0 { 2047 } else { t % 1100 }
    let side = Array::makei(32, _ => {
      seed = seed * 1664525U + 1013904223U
      seed.to_uint64()
    })
    let codes = Array::makei(64, _ => {
      seed = seed * 1664525U + 1013904223U
      (seed & 1023U).to_uint64()
    })
    let mut cursor = offset
    let expected = codes.map(code => {
      let kind = (code >> 8).to_int()
      let count = if kind == 2 { 1 } else if kind == 3 { 4 } else { 0 }
      let mut extra = 0UL
      for i in 0..<count {
        let at = (cursor + i) % 1024
        extra = extra | (((side[at / 32] >> (at % 32)) & 1UL) << i)
      }
      cursor += count
      let exp = match kind {
        0 => 120UL
        1 => 121UL
        2 => if extra == 0UL { 122UL } else { 119UL }
        _ => base.to_uint64() + extra
      }
      (code & 127UL) | ((code & 128UL) << 8) | (exp << 7)
    })
    let bad = base > 128 || offset > 1024 || cursor > 1024
    let last = t % 16 == 15
    for
      (name, flag) in [
        ("reset", reset),
        ("clear", clear),
        ("running", running),
        ("input_valid", valid),
        ("input_last", last),
        ("output_ready", ready),
      ] {
      set(sim, name, 1, if flag { 1UL } else { 0UL })
    }
    set(sim, "offset", 11, offset.to_uint64())
    set(sim, "base", 8, base.to_uint64())
    for i, w in codes {
      set(sim, "code\{i}", 10, w)
    }
    for i, w in side {
      set(sim, "side\{i}", 32, w)
    }
    sim.settle()
    if clear || reset {
      pending.clear()
      head = 0
      held = None
    }
    if !clear && !reset {
      let output = value(sim, "output_valid") == 1UL
      let actual = Array::makei(64, i => value(sim, "word\{i}"))
      if running && held is Some((words, last, bad)) {
        assert_true(output)
        assert_eq(actual, words)
        assert_eq(value(sim, "output_last"), last)
        assert_eq(value(sim, "bad"), bad)
      }
      if output {
        assert_true(head < pending.length())
        let (words, want_bad, want_last) = pending[head]
        assert_eq(value(sim, "bad"), if want_bad { 1UL } else { 0UL })
        // Invalid packets are poisoned; their wrapped data is unspecified.
        if !want_bad {
          assert_eq(actual, words)
        }
        assert_eq(value(sim, "output_last"), want_last)
        if ready {
          head += 1
          if continuous {
            continuous_received += 1
          }
        }
        held = if ready {
          None
        } else {
          Some((actual, value(sim, "output_last"), value(sim, "bad")))
        }
      }
      if valid && value(sim, "input_ready") == 1UL {
        assert_eq(value(sim, "next_offset"), (cursor % 2048).to_uint64())
        pending.push((expected, bad, if last { 1UL } else { 0UL }))
        if continuous {
          continuous_sent += 1
        }
      }
    }
    edge()
  }
  assert_eq(continuous_sent, 256)
  assert_eq(continuous_received, 254)
}

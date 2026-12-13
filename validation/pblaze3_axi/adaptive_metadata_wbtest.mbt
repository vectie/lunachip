///|
test "adaptive metadata all offsets short full windows and two lookup cursors" {
  let hw = @axi.adaptive_metadata_reader()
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
  fn byte(at : UInt64) -> UInt64 {
    (at * 37UL + 19UL) & 255UL
  }
  for full in [false, true] {
    for offset in 0..<128 {
      set(sim, "reset", 1, 1UL)
      edge()
      set(sim, "reset", 1, 0UL)
      set(sim, "healthy", 1, 1UL)
      set(sim, "arready", 1, 0UL)
      set(sim, "rvalid", 1, 0UL)
      set(sim, "rresp", 2, 0UL)
      set(sim, "rlast", 1, 1UL)
      let address = 0x7fe00000UL + offset.to_uint64() * 2048UL
      let first = 0x7ff00000UL + ((address >> 11) & 0xffffff80UL)
      let count = if full { 256 } else { 16 }
      let beats = (offset + count + 127) / 128
      set(sim, "data_address", 32, address)
      set(sim, "full", 1, if full { 1UL } else { 0UL })
      set(sim, "start", 1, 1UL)
      edge()
      set(sim, "start", 1, 0UL)
      for beat in 0..<beats {
        sim.settle()
        assert_eq(value(sim, "arvalid"), 1UL)
        let addr = first + beat.to_uint64() * 128UL
        for _ in 0..<3 {
          assert_eq(value(sim, "address"), addr)
          assert_eq(value(sim, "ready"), 0UL)
          edge()
        }
        set(sim, "arready", 1, 1UL)
        edge()
        set(sim, "arready", 1, 0UL)
        for _ in 0..<3 {
          edge()
        }
        sim.settle()
        assert_eq(value(sim, "rready"), 1UL)
        for i in 0..<32 {
          let at = addr - 0x7ff00000UL + i.to_uint64() * 4UL
          set(
            sim,
            "word\{i}",
            32,
            byte(at) |
            (byte(at + 1UL) << 8) |
            (byte(at + 2UL) << 16) |
            (byte(at + 3UL) << 24),
          )
        }
        set(sim, "rvalid", 1, 1UL)
        edge()
        set(sim, "rvalid", 1, 0UL)
      }
      sim.settle()
      assert_eq(value(sim, "ready"), 1UL)
      assert_eq(value(sim, "arvalid"), 0UL)
      assert_eq(value(sim, "failed"), 0UL)
      for i in 0..<count {
        set(sim, "issued", 10, i.to_uint64())
        set(sim, "completed", 10, (count - 1 - i).to_uint64())
        sim.settle()
        assert_eq(
          value(sim, "issue_format"),
          byte((address >> 11) + i.to_uint64()),
        )
        assert_eq(
          value(sim, "return_format"),
          byte((address >> 11) + (count - 1 - i).to_uint64()),
        )
      }
    }
  }
}

///|
test "adaptive metadata fault holds stalled address and drains until reset" {
  let hw = @axi.adaptive_metadata_reader()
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
  for reason in 0..<3 {
    set(sim, "reset", 1, 1UL)
    edge()
    set(sim, "reset", 1, 0UL)
    set(sim, "healthy", 1, 1UL)
    set(sim, "arready", 1, 0UL)
    set(sim, "rvalid", 1, 0UL)
    set(sim, "rresp", 2, 0UL)
    set(sim, "rlast", 1, 1UL)
    set(sim, "data_address", 32, 0x12380000UL)
    set(sim, "full", 1, 1UL)
    set(sim, "start", 1, 1UL)
    edge()
    set(sim, "start", 1, 0UL)
    if reason == 0 {
      set(sim, "healthy", 1, 0UL)
    }
    sim.settle()
    let address = value(sim, "address")
    for _ in 0..<5 {
      edge()
      assert_eq(value(sim, "arvalid"), 1UL)
      assert_eq(value(sim, "address"), address)
    }
    set(sim, "arready", 1, 1UL)
    edge()
    set(sim, "arready", 1, 0UL)
    set(sim, "rvalid", 1, 1UL)
    if reason == 1 {
      set(sim, "rresp", 2, 2UL)
    }
    if reason == 2 {
      set(sim, "rlast", 1, 0UL)
    }
    edge()
    set(sim, "rvalid", 1, 0UL)
    sim.settle()
    for _ in 0..<5 {
      assert_eq(value(sim, "ready"), 0UL)
      assert_eq(value(sim, "failed"), 1UL)
      assert_eq(value(sim, "arvalid"), 0UL)
      assert_eq(value(sim, "rready"), 1UL)
      edge()
    }
    set(sim, "reset", 1, 1UL)
    edge()
    set(sim, "reset", 1, 0UL)
    sim.settle()
    assert_eq(value(sim, "failed"), 0UL)
    assert_eq(value(sim, "ready"), 0UL)
    assert_eq(value(sim, "arvalid"), 0UL)
  }
}

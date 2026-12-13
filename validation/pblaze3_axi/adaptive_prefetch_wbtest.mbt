///|
test "metadata prefetch queues three reads without changing either format cursor" {
  let hw = @axi.adaptive_metadata_reader(prefetch=true)
  let sim = @sim.Simulator::prepare(hw)
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      set(sim, name, node.signal_type().width().bits(), 0UL)
    }
  }
  fn edge() -> Unit raise {
    sim.rising_edge("clock")
  }
  fn byte(at : UInt64) -> UInt64 {
    (at * 37UL + 19UL) & 255UL
  }
  let totals = [0, 0]
  for mode in 0..<2 {
    for full in [false, true] {
      for offset in 0..<128 {
        set(sim, "reset", 1, 1UL)
        edge()
        set(sim, "reset", 1, 0UL)
        set(sim, "healthy", 1, 1UL)
        set(sim, "prefetch_enable", 1, mode.to_uint64())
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
        // A caller changing the input during a stream cannot alter captured mode.
        set(sim, "prefetch_enable", 1, (1 - mode).to_uint64())
        let due : Array[Int32] = []
        let mut returned = 0
        let mut stalled : UInt64? = None
        let mut ready = false
        for cycle in 0..<180 {
          let ar = cycle % 7 != 2 && cycle % 7 != 3
          let rv = returned < due.length() &&
            due[returned] <= cycle &&
            cycle % 5 != 1
          set(sim, "arready", 1, if ar { 1UL } else { 0UL })
          set(sim, "rvalid", 1, if rv { 1UL } else { 0UL })
          for i in 0..<32 {
            let at = first -
              0x7ff00000UL +
              returned.to_uint64() * 128UL +
              i.to_uint64() * 4UL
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
          sim.settle()
          let av = value(sim, "arvalid") == 1UL
          let addr = value(sim, "address")
          if stalled is Some(previous) {
            assert_true(av)
            assert_eq(addr, previous)
          }
          stalled = if av && !ar { Some(addr) } else { None }
          if av && ar {
            assert_eq(addr, first + due.length().to_uint64() * 128UL)
            if mode == 0 {
              assert_eq(due.length(), returned)
            }
            assert_true(due.length() < beats)
            due.push(cycle + 17)
          }
          if rv && value(sim, "rready") == 1UL {
            returned += 1
          }
          edge()
          if value(sim, "ready") == 1UL {
            assert_eq(returned, beats)
            assert_eq(due.length(), beats)
            totals[mode] += cycle + 1
            ready = true
            break
          }
        }
        assert_true(ready)
        assert_eq(value(sim, "failed"), 0UL)
        assert_eq(value(sim, "arvalid"), 0UL)
        assert_eq(value(sim, "rready"), 0UL)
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
        set(sim, "healthy", 1, 0UL)
        set(sim, "rvalid", 1, 1UL)
        edge()
        assert_eq(value(sim, "rready"), 0UL)
        assert_eq(value(sim, "failed"), 1UL)
      }
    }
  }
  assert_true(totals[1] < totals[0] * 3 / 5, msg="bounded map latency overlap")
}

///|
test "metadata prefetch poison preserves published AR and outstanding drain ownership" {
  let hw = @axi.adaptive_metadata_reader(prefetch=true)
  let sim = @sim.Simulator::prepare(hw)
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      set(sim, name, node.signal_type().width().bits(), 0UL)
    }
  }
  for reason in 0..<3 {
    set(sim, "reset", 1, 1UL)
    sim.rising_edge("clock")
    set(sim, "reset", 1, 0UL)
    set(sim, "healthy", 1, 1UL)
    set(sim, "prefetch_enable", 1, 1UL)
    set(sim, "start", 1, 1UL)
    set(sim, "data_address", 32, 2048UL)
    set(sim, "full", 1, 1UL)
    set(sim, "arready", 1, 0UL)
    set(sim, "rvalid", 1, 0UL)
    set(sim, "rresp", 2, 0UL)
    set(sim, "rlast", 1, 1UL)
    sim.rising_edge("clock")
    set(sim, "start", 1, 0UL)
    set(sim, "arready", 1, 1UL)
    sim.rising_edge("clock")
    set(sim, "arready", 1, 0UL)
    let held = value(sim, "address")
    if reason == 0 {
      set(sim, "healthy", 1, 0UL)
    } else {
      set(sim, "rvalid", 1, 1UL)
      if reason == 1 {
        set(sim, "rresp", 2, 2UL)
      } else {
        set(sim, "rlast", 1, 0UL)
      }
    }
    for _ in 0..<5 {
      sim.rising_edge("clock")
      assert_eq(value(sim, "arvalid"), 1UL)
      assert_eq(value(sim, "address"), held)
      assert_eq(value(sim, "ready"), 0UL)
      assert_eq(value(sim, "failed"), 1UL)
    }
    set(sim, "arready", 1, 1UL)
    sim.rising_edge("clock")
    for _ in 0..<5 {
      assert_eq(value(sim, "arvalid"), 0UL)
      assert_eq(value(sim, "rready"), 1UL)
      assert_eq(value(sim, "ready"), 0UL)
      sim.rising_edge("clock")
    }
    set(sim, "reset", 1, 1UL)
    sim.rising_edge("clock")
    set(sim, "reset", 1, 0UL)
    assert_eq(value(sim, "failed"), 0UL)
    assert_eq(value(sim, "rready"), 0UL)
    assert_eq(value(sim, "arvalid"), 0UL)
  }
}

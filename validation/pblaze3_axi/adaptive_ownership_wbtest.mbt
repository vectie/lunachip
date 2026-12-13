///|
test "adaptive metadata health failure after completed AR cannot consume unowned response" {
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
  for finished in [false, true] {
    set(sim, "reset", 1, 1UL)
    set(sim, "start", 1, 0UL)
    set(sim, "healthy", 1, 1UL)
    set(sim, "arready", 1, 0UL)
    set(sim, "rvalid", 1, 0UL)
    set(sim, "rresp", 2, 0UL)
    set(sim, "rlast", 1, 1UL)
    set(sim, "data_address", 32, 0UL)
    set(sim, "full", 1, 0UL)
    set(sim, "issued", 10, 0UL)
    set(sim, "completed", 10, 0UL)
    edge()
    set(sim, "reset", 1, 0UL)
    if finished {
      set(sim, "start", 1, 1UL)
      edge()
      set(sim, "start", 1, 0UL)
      set(sim, "arready", 1, 1UL)
      edge()
      set(sim, "arready", 1, 0UL)
      set(sim, "rvalid", 1, 1UL)
      edge()
      set(sim, "rvalid", 1, 0UL)
      assert_eq(value(sim, "ready"), 1UL)
    }
    set(sim, "healthy", 1, 0UL)
    set(sim, "rvalid", 1, 1UL)
    for _ in 0..<5 {
      edge()
      assert_eq(value(sim, "rready"), 0UL)
      assert_eq(value(sim, "arvalid"), 0UL)
    }
  }
}

///|
test "adaptive final physical R retires ownership during calibration loss" {
  let b = bench(
    streaming=true,
    wide512=true,
    wide1024=true,
    deep_batch=true,
    strided_rows=true,
    group64_rows=true,
    stripe512=true,
    prefetch_row_blocks=true,
    lossless_e14=true,
    contiguous_weights=true,
    paired_e13=true,
    adaptive_weights=true,
    compact_extent=true,
    capture_stream_header=true,
    staged_fill=true,
    staged_response_last=true,
    latency=2,
    read_credits=1,
  )
  for width in [12, 13, 14] {
    b.ar_pause = false
    b.reset()
    b.reads.clear()
    let tag = ((width - 12) << 6).to_uint64()
    for i in 0..<32 {
      b.memory[0x7ff00000UL + i.to_uint64() * 4UL] = tag * 0x01010101UL
    }
    for i in 0..<(width * 32) {
      b.memory[i.to_uint64() * 4UL] = 0UL
    }
    b.begin(0UL, line=true, burst=true, wide=true, data=[
      0xf9000400UL, 0UL, 0UL, 0UL,
    ])
    set(b.sim, "response_ready", 1, 1UL)
    let mut completed = false
    for _ in 0..<300 {
      if b.reads.length() == 2 {
        b.ar_pause = true
      }
      if b.reads.length() == 2 &&
        b.rd.get(0) is Some((_, due, true)) &&
        due <= b.cycle &&
        value(b.sim, "m_axi_rready") == 1UL {
        assert_eq(b.outstanding, 1)
        set(b.sim, "calibrated", 1, 0UL)
        b.step()
        assert_eq(b.outstanding, 0)
        assert_eq(
          value(b.sim, "m_axi_rready"),
          0UL,
          msg="good physical RLAST must retire the last owned transaction",
        )
        for _ in 0..<5 {
          b.step()
          assert_eq(value(b.sim, "m_axi_rready"), 0UL)
        }
        completed = true
        break
      }
      b.step()
    }
    assert_true(completed, msg="reached final beat for all adaptive widths")
  }
}

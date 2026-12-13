///|
test "stream header capture cannot overwrite a stalled poisoned AXI read" {
  for capture_stream_header in [false, true] {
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
      compact_extent=true,
      staged_fill=true,
      staged_response_last=true,
      capture_stream_header~,
    )
    b.ar_pause = true
    b.begin(0x100000UL, line=true, burst=true, wide=true, data=[
      0xfa000800UL, 0UL, 0UL, 0UL,
    ])
    for _ in 0..<4 {
      b.step()
    }
    assert_eq(value(b.sim, "m_axi_arvalid"), 1UL)
    assert_eq(value(b.sim, "m_axi_araddr"), 0x100000UL)
    assert_eq(value(b.sim, "m_axi_arlen"), 6UL)
    set(b.sim, "calibrated", 1, 0UL)
    let replies = b.finish(hold=0)
    assert_eq(replies.length(), 256)
    assert_true(replies.all(x => x.1 == 2UL))
    assert_eq(b.reads.length(), 0)
    assert_eq(value(b.sim, "bridge_poisoned"), 1UL)
    set(b.sim, "calibrated", 1, 1UL)
    // Admission of a rejected new header must not change the old AR or
    // its mode while the bus still holds that transaction under backpressure.
    b.begin(0x7ffffc00UL, line=true, burst=true, wide=true, data=[
      0xfc001800UL, 0UL, 0UL, 0UL,
    ])
    assert_true(b.finish(hold=0).all(x => x.1 != 0UL))
    assert_eq(value(b.sim, "m_axi_arvalid"), 1UL)
    assert_eq(value(b.sim, "m_axi_araddr"), 0x100000UL)
    assert_eq(value(b.sim, "m_axi_arlen"), 6UL)
    b.ar_pause = false
    for _ in 0..<80 {
      b.step()
    }
    assert_eq(b.reads, [0x100000UL])
    assert_eq(value(b.sim, "m_axi_arvalid"), 0UL)
    b.reset()
    b.begin(4092UL)
    assert_eq(b.finish()[0].0[0], b.word(4092UL))
  }
  println("STREAM_HEADER_CAPTURE_HELD_FAULT_PASS baseline_and_candidate")
}

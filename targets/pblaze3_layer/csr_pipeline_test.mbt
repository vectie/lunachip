///|
test "registered CSR groups preserve aliases unknown reads and captured AR under R stalls" {
  let h = Harness::new(profile=true, chain=true, pipeline_csr_reads=true)
  h.set("c_cycles_low", 32, 0x12345678UL)
  h.set("c_products", 32, 0x89abcdefUL)
  for
    (address, expected) in [
      (0UL, 0x50423330UL),
      (4UL, 0x10001UL),
      (0x80UL, 0x80000000UL),
      (0x100UL, 0x50465231UL),
      (0x24UL, 0x12345678UL),
      (0xbcUL, 0x12345678UL),
      (0x30UL, 0x89abcdefUL),
      (0xc8UL, 0x89abcdefUL),
      (0x200UL, 0UL),
    ] {
    assert_eq(h.read(address), (0UL, expected))
  }
  assert_eq(h.read(0x2fcUL), (2UL, 0UL))
  assert_eq(h.read(0x25UL), (2UL, 0UL))
  h.set("s_axi_araddr", 32, 0x24UL)
  h.set("s_axi_arvalid", 1, 1UL)
  h.tick()
  h.set("s_axi_arvalid", 1, 0UL)
  h.set("s_axi_araddr", 32, 0x30UL)
  h.tick() // one-hot decode
  h.set("c_cycles_low", 32, 0x10203040UL)
  h.tick() // common CSR sampling edge
  h.set("c_cycles_low", 32, 0x55667788UL)
  assert_eq(h.get("s_axi_rvalid"), 0UL)
  h.tick()
  assert_eq(h.get("s_axi_rvalid"), 1UL)
  assert_eq(h.get("s_axi_rdata"), 0x10203040UL)
  for _ in 0..<8 {
    h.tick()
    assert_eq(h.get("s_axi_rvalid"), 1UL)
    assert_eq(h.get("s_axi_rdata"), 0x10203040UL)
    assert_eq(h.get("s_axi_arready"), 0UL)
  }
  h.set("s_axi_rready", 1, 1UL)
  h.tick()
  h.set("s_axi_rready", 1, 0UL)
  for _ in 0..<4 {
    h.tick()
    assert_eq(h.get("s_axi_rvalid"), 0UL)
  }
}

///|
test "reset cancels every CSR pipeline stage and local RAM reads retain ownership" {
  for edges in 0..<3 {
    let h = Harness::new(pipeline_csr_reads=true)
    h.set("s_axi_araddr", 32, 0UL)
    h.set("s_axi_arvalid", 1, 1UL)
    h.tick()
    h.set("s_axi_arvalid", 1, 0UL)
    for _ in 0..<edges {
      h.tick()
    }
    h.set("reset", 1, 1UL)
    h.tick()
    h.set("reset", 1, 0UL)
    for _ in 0..<5 {
      h.tick()
      assert_eq(h.get("s_axi_rvalid"), 0UL)
    }
    assert_eq(h.read(0UL), (0UL, 0x50423330UL))
  }
  let h = Harness::new(pipeline_commands=true, pipeline_csr_reads=true)
  h.set("s_axi_araddr", 32, 0x4000cUL)
  h.set("s_axi_arvalid", 1, 1UL)
  h.tick()
  h.set("s_axi_arvalid", 1, 0UL)
  h.tick()
  assert_eq(h.get("scratch_read"), 1UL)
  assert_eq(h.get("scratch_read_address"), 3UL)
  for _ in 0..<4 {
    h.tick()
    assert_eq(h.get("s_axi_rvalid"), 0UL)
  }
  h.set("c_scratch_read_data", 32, 0xabcdef12UL)
  h.set("c_scratch_read_valid", 1, 1UL)
  h.tick()
  h.set("c_scratch_read_valid", 1, 0UL)
  assert_eq(h.get("s_axi_rvalid"), 1UL)
  assert_eq(h.get("s_axi_rdata"), 0xabcdef12UL)
}

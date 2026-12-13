///|
test "registered local writes keep authorization address and data on the same edge" {
  for (base, prefix) in [(0x20000UL, "program"), (0x40000UL, "scratch")] {
    let h = Harness::new(pipeline_commands=true)
    h.set("s_axi_awaddr", 32, base + 12UL)
    h.set("s_axi_awvalid", 1, 1UL)
    h.set("s_axi_wdata", 32, 0x12345678UL)
    h.set("s_axi_wstrb", 4, 15UL)
    h.set("s_axi_wvalid", 1, 1UL)
    h.tick()
    h.set("s_axi_awvalid", 1, 0UL)
    h.set("s_axi_wvalid", 1, 0UL)
    assert_eq(h.get(prefix + "_write"), 0UL)
    h.tick()
    assert_eq(h.get("s_axi_bresp"), 0UL)
    assert_eq(h.get(prefix + "_write"), 1UL)
    assert_eq(h.get(prefix + "_address"), 3UL)
    assert_eq(h.get(prefix + "_data"), 0x12345678UL)
    h.set("s_axi_wdata", 32, 0xdeadbeefUL)
    h.tick()
    assert_eq(h.get(prefix + "_write"), 0UL)
    for _ in 0..<3 {
      h.tick()
      assert_eq(h.get(prefix + "_write"), 0UL)
    }
  }
}

///|
test "registered local reads wait for the core response and reset cancels queued commands" {
  for (base, prefix) in [(0x20000UL, "program"), (0x40000UL, "scratch")] {
    let h = Harness::new(pipeline_commands=true)
    h.set("s_axi_araddr", 32, base + 20UL)
    h.set("s_axi_arvalid", 1, 1UL)
    h.tick()
    h.set("s_axi_arvalid", 1, 0UL)
    assert_eq(h.get(prefix + "_read"), 0UL)
    h.tick()
    assert_eq(h.get(prefix + "_read"), 1UL)
    assert_eq(h.get(prefix + "_read_address"), 5UL)
    assert_eq(h.get("s_axi_rvalid"), 0UL)
    h.tick()
    assert_eq(h.get(prefix + "_read"), 0UL)
    assert_eq(h.get("s_axi_rvalid"), 0UL)
    h.set("c_" + prefix + "_read_valid", 1, 1UL)
    h.set("c_" + prefix + "_read_data", 32, 0xabcde123UL)
    h.tick()
    h.set("c_" + prefix + "_read_valid", 1, 0UL)
    assert_eq(h.get("s_axi_rvalid"), 1UL)
    assert_eq(h.get("s_axi_rdata"), 0xabcde123UL)
    h.tick()
    assert_eq(h.get("s_axi_rdata"), 0xabcde123UL)
    h.set("reset", 1, 1UL)
    h.tick()
    h.set("reset", 1, 0UL)
    h.set("s_axi_arvalid", 1, 1UL)
    h.tick()
    h.set("s_axi_arvalid", 1, 0UL)
    h.set("reset", 1, 1UL)
    h.tick()
    assert_eq(h.get(prefix + "_read"), 0UL)
    assert_eq(h.get("s_axi_rvalid"), 0UL)
  }
}

///|
test "metadata prefetch mode is idle only, capability gated and cleared on health loss" {
  for pipeline in [false, true] {
    let h = Harness::new(
      subtile_weights=true,
      paired_e13=true,
      adaptive_weights=true,
      metadata_prefetch=true,
      pipeline_host_admission=pipeline,
      pipeline_csr_reads=pipeline,
    )
    assert_eq(h.read(0x2c0UL), (0UL, 0x4d465031UL))
    assert_eq(h.read(0x2c4UL), (0UL, 0UL))
    assert_eq(h.write(0x2c4UL, 1UL), 0UL)
    assert_eq(h.get("ddr_metadata_prefetch_enable"), 1UL)
    assert_eq(h.read(0x2c4UL), (0UL, 1UL))
    assert_eq(h.write(0x2c4UL, 2UL), 2UL)
    assert_eq(h.write(0x2c4UL, 0UL, strobe=1UL), 2UL)
    assert_eq(h.get("ddr_metadata_prefetch_enable"), 1UL)
    h.set("c_busy", 1, 1UL)
    assert_eq(h.write(0x2c4UL, 0UL), 2UL)
    assert_eq(h.get("ddr_metadata_prefetch_enable"), 1UL)
    h.set("c_busy", 1, 0UL)
    h.set("memory_healthy", 1, 0UL)
    h.tick()
    assert_eq(h.get("ddr_metadata_prefetch_enable"), 0UL)
    assert_eq(h.write(0x2c4UL, 1UL), 2UL)
  }
  let old = Harness::new()
  assert_eq(old.read(0x2c0UL), (2UL, 0UL))
  assert_eq(old.write(0x2c4UL, 1UL), 2UL)
}

///|
test "DPF1 is a readonly explicit capability and does not alias metadata mode" {
  let h = Harness::new(
    subtile_weights=true,
    paired_e13=true,
    adaptive_weights=true,
    metadata_prefetch=true,
    descriptor_prefetch=true,
    pipeline_csr_reads=true,
    pipeline_host_admission=true,
  )
  assert_eq(h.read(0x2c8UL), (0UL, 0x44504631UL))
  assert_eq(h.write(0x2c8UL, 1UL), 2UL)
  assert_eq(h.write(0x2c4UL, 1UL), 0UL)
  assert_eq(h.read(0x2c8UL), (0UL, 0x44504631UL))
  assert_eq(h.read(0x2c4UL), (0UL, 1UL))
  let legacy = Harness::new()
  assert_eq(legacy.read(0x2c8UL), (2UL, 0UL))
  println("DPF1_CAPABILITY_READ_ONLY_LEGACY_ABSENT_PASS")
}

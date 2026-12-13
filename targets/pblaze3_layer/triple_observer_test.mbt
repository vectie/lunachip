///|
test "TV31 third observer is independent and capability is read-only" {
  for triple in [false, true] {
    let h = Harness::new(
      subtile_weights=true,
      paired_e13=true,
      adaptive_weights=true,
      adaptive_stream512=true,
      shared_load=true,
      gemv_rows2=true,
      triple_vector=triple,
      pipeline_argmax=true,
      store_bursts=true,
    )
    assert_eq(h.write(0x2e8UL, 0UL), 2UL)
    if !triple {
      assert_eq(h.read(0x2e8UL), (2UL, 0UL))
      assert_eq(h.write(0x2ecUL, 3UL), 2UL)
      continue
    }
    assert_eq(h.read(0x2e8UL), (0UL, 0x54563331UL))
    for i, offset in [0x44UL, 0x2d0UL, 0x2ecUL] {
      assert_eq(h.write(offset, 3UL + i.to_uint64()), 0UL)
      assert_eq(h.write(offset + 4UL, 0x1000UL * (1UL + i.to_uint64())), 0UL)
    }
    for i, offset in [0x44UL, 0x2d0UL, 0x2ecUL] {
      assert_eq(h.read(offset), (0UL, 3UL + i.to_uint64()))
      assert_eq(h.read(offset + 4UL), (0UL, 0x1000UL * (1UL + i.to_uint64())))
      assert_eq(h.read(offset + 8UL), (0UL, 0xffffffffUL))
    }
  }
}

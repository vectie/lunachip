///|
test "adaptive prefetch whole bridge preserves decoded BF16 packets and fault ownership" {
  ignore(adaptive_bridge_check(metadata_prefetch=true))
}

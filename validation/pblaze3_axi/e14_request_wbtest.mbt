///|
test "parallel E14 request check preserves raw flags and logical slot boundaries" {
  for
    (compact_extent, contiguous_weights) in [
      (false, false),
      (true, false),
      (true, true),
    ] {
    let good = @sim.Simulator::prepare(
      @axi.e14_request_equivalence(compact_extent~, contiguous_weights~),
    )
    let bad = @sim.Simulator::prepare(
      @axi.e14_request_equivalence(
        negative=true,
        compact_extent~,
        contiguous_weights~,
      ),
    )
    let mut negative_seen = false
    for (prefix, rows) in [(0xfa000000UL, 32UL), (0xfe000000UL, 512UL)] {
      for pitch in [1024UL, 2048UL, 4096UL, 6144UL] {
        let limit = 0x80000000UL - (rows - 1UL) * pitch - 1024UL
        for
          header in [
            prefix | pitch,
            (prefix | pitch) & 0xfdffffffUL,
            prefix | pitch | 0x200UL,
          ] {
          for
            address in [
              0UL,
              4UL,
              16UL,
              128UL,
              512UL,
              limit - 1UL,
              limit,
              limit + 1UL,
              limit + 1024UL,
              0x80000000UL,
              0xffffffffUL,
            ] {
            for flags in 0..<16 {
              for sim in [good, bad] {
                set(sim, "address", 32, address)
                set(sim, "header", 32, header)
                for i, name in ["write", "line", "burst", "wide"] {
                  set(sim, name, 1, (flags.to_uint64() >> i) & 1UL)
                }
                sim.settle()
              }
              assert_eq(value(good, "original"), value(good, "parallel"))
              if value(bad, "original") != value(bad, "parallel") {
                negative_seen = true
              }
            }
          }
        }
      }
    }
    assert_true(negative_seen)
  }
}

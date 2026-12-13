///|
test "E144 partial readiness stalls count as weight wait without fake handoffs" {
  let h = Harness::new(profile=true, subtile_weights=true)
  h.set("c_busy", 1, 1UL)
  h.set("c_opcode", 32, 4UL)
  for
    (state, wait) in [
      (18, 0),
      (18, 0),
      (18, 0),
      (20, 0),
      (20, 1),
      (20, 1),
      (20, 1),
      (20, 0),
      (21, 0),
      (22, 0),
      (23, 0),
    ] {
    h.set("c_state", 5, state.to_uint64())
    h.set("c_subtile_wait", 1, wait.to_uint64())
    h.tick()
  }
  h.set("c_busy", 1, 0UL)
  h.set("c_state", 5, 14UL)
  assert_eq(h.read(0x2a8UL), (0UL, 0x45313434UL))
  for
    (index, expected) in [
      (0, 11),
      (1, 6),
      (2, 2),
      (3, 1),
      (4, 1),
      (5, 1),
      (11, 1),
    ] {
    assert_eq(
      h.read(0x108UL + index.to_uint64() * 4UL),
      (0UL, expected.to_uint64()),
    )
  }
  // Exclusive wait=bank-handoff=5, handoff=1; all eleven core edges reconcile.
  h.set("reset", 1, 1UL)
  h.tick()
  h.set("reset", 1, 0UL)
  assert_eq(h.read(0x10cUL), (0UL, 0UL))
}

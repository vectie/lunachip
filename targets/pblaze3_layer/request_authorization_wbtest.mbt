///|
test "unissued request authorization preserves every protocol input combination" {
  let b = @wire.ModuleBuilder::new("unissued_request_equivalence")
  let names = [
    "vacant", "issued", "healthy", "poisoned", "wire_valid", "malformed", "chain_failed",
    "loader_busy", "loader_failed", "loader_expired", "expected_last", "response_last",
    "response_fault", "read_owner",
  ]
  let inputs = Map([])
  for name in names {
    inputs[name] = b.input(name, @wire.bits(1))
  }
  let bad = both(b, [
    inputs["wire_valid"],
    any(b, [
      inputs["vacant"],
      b.bit_not(inputs["issued"]),
      b.bit_xor(inputs["expected_last"], inputs["response_last"]),
    ]),
  ])
  let loader_word = both(b, [
    inputs["wire_valid"],
    inputs["issued"],
    inputs["read_owner"],
  ])
  let loader_fault = both(b, [
    inputs["loader_busy"],
    any(b, [
      b.bit_not(inputs["healthy"]),
      bad,
      b.bit_and(loader_word, inputs["response_fault"]),
      inputs["loader_failed"],
      inputs["loader_expired"],
    ]),
  ])
  let protocol = any(b, [
    inputs["poisoned"],
    bad,
    inputs["malformed"],
    loader_fault,
    inputs["chain_failed"],
  ])
  let original = both(b, [
    b.bit_not(inputs["vacant"]),
    b.bit_not(inputs["issued"]),
    inputs["healthy"],
    b.bit_not(protocol),
  ])
  let factored = unissued_request_authorized(
    b,
    inputs["vacant"],
    inputs["issued"],
    inputs["healthy"],
    inputs["poisoned"],
    inputs["wire_valid"],
    inputs["malformed"],
    inputs["chain_failed"],
    inputs["loader_busy"],
    inputs["loader_failed"],
    inputs["loader_expired"],
  )
  b.connect(b.output("original", @wire.bits(1)), original)
  b.connect(b.output("factored", @wire.bits(1)), factored)
  let design = b.finish()
  let sim = @sim.Simulator::prepare(design)
  let mut admitted = 0
  // Exhaustive 14-bit truth table includes illegal owner combinations and
  // simultaneous faults. No reachable-state assumption is needed.
  for pattern in 0..<16384 {
    for i, name in names {
      sim.set_input(
        name,
        @wave.LogicValue::from_uint64(
          width=1,
          value=((pattern >> i) & 1).to_uint64(),
        ),
      )
    }
    sim.settle()
    assert_eq(sim.output("factored"), sim.output("original"), msg="\{pattern}")
    if sim.output("factored").value_bits() == 1UL {
      admitted += 1
    }
  }
  // Four non-participating response bits; all four loader fault combinations
  // when idle, and just the non-faulting combination when busy.
  assert_eq(admitted, 16 * 5)
  println("REQUEST_AUTHORIZATION_ALL14_PASS combinations=16384 admitted=80")
}

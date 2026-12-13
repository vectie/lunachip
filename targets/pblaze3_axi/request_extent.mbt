///|
// Four operands reduced without carry propagation until the final sum.
// All operations are unsigned modulo 2^36; no address-range assumption.
fn compact_request_extent(
  b : @wire.ModuleBuilder,
  base : @wire.Signal,
  stride : @wire.Signal,
  long : @wire.Signal,
) -> @wire.Signal raise {
  fn reduce(
    a : @wire.Signal,
    c : @wire.Signal,
    d : @wire.Signal,
  ) -> (@wire.Signal, @wire.Signal) raise {
    let sum = b.bit_xor(b.bit_xor(a, c), d)
    let majority = b.bit_or(b.bit_and(a, c), b.bit_and(b.bit_xor(a, c), d))
    let carry = u(b, b.concat(b.slice(majority, 34, 0), n(b, 1, 0UL)))
    (sum, carry)
  }
  let shifted = u(b, b.concat(b.slice(stride, 31, 0), n(b, 4, 0UL)))
  let (s, c) = reduce(base, shifted, b.bit_not(stride))
  let (s, c) = reduce(s, c, b.mux(long, n(b, 36, 512UL), n(b, 36, 128UL)))
  b.add(s, c)
}

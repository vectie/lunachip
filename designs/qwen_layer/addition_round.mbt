///|
// Exact RNE packing for the bounded adder. Determine mantissa carry and
// subnormal promotion in parallel with the fraction increment, then select
// between precomputed exponents. No rounded value feeds another carry chain.
fn addition_pack_lookahead(
  b : @wire.ModuleBuilder,
  sign : @wire.Signal,
  exponent : @wire.Signal,
  sig : @wire.Signal,
) -> @wire.Signal raise {
  let up = b.bit_and(
    bit(b, sig, 2),
    either(b, [bit(b, sig, 3), b.not_equal(field(b, sig, 1, 0), u(b, 2, 0UL))]),
  )
  let fraction = field(b, sig, 25, 3)
  let promotion = b.bit_and(up, b.equal(fraction, u(b, 23, 0x7fffffUL)))
  let carry = b.bit_and(bit(b, sig, 26), promotion)
  let normal = b.bit_or(bit(b, sig, 26), promotion)
  let rounded = b.add(
    fraction,
    b.zero_extend(b.reinterpret(up, @wire.uint(1)), 23),
  )
  // Explicit nine-bit addition also preserves the reference's wrap behavior
  // for arbitrary test inputs, although valid nonzero sums have exponent>=1.
  let next_exp = b.add(exponent, u(b, 9, 1UL))
  let encoded = b.mux(carry, field(b, next_exp, 7, 0), field(b, exponent, 7, 0))
  let overflow = b.mux(
    carry,
    b.greater_equal(next_exp, u(b, 9, 255UL)),
    b.greater_equal(exponent, u(b, 9, 255UL)),
  )
  // If mantissa carry occurs, all low 24 rounded bits are zero, so the
  // reference's carry-selected fraction equals these low 23 bits as well.
  b.mux(
    overflow,
    cat(b, sign, u(b, 31, 0x7f800000UL)),
    cat(b, sign, cat(b, b.mux(normal, encoded, u(b, 8, 0UL)), rounded)),
  )
}

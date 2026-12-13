///|
// Preserve pack's signed eleven-bit exponent and gradual-underflow semantics.
// Mantissa rounding and exponent selection are independent: a fraction of
// all ones predicts carry without waiting for the fraction incrementer.
fn multiply_pack_lookahead(
  b : @wire.ModuleBuilder,
  sign : @wire.Signal,
  exponent : @wire.Signal,
  sig : @wire.Signal,
  pipeline~ : (@wire.ClockDomain, @wire.SynchronousReset)? = None,
) -> @wire.Signal raise {
  let tiny = b.less_than(exponent, signed_constant(b, 1))
  let distance = b.reinterpret(
    b.sub(signed_constant(b, 1), exponent),
    @wire.uint(11),
  )
  let adjusted = b.mux(tiny, compact_jam27(b, sig, distance), sig)
  let (sign, exponent, tiny, adjusted) = match pipeline {
    Some((domain, reset)) =>
      (
        b.register_in(domain, sign, reset~),
        b.register_in(domain, exponent, reset~),
        b.register_in(domain, tiny, reset~),
        b.register_in(domain, adjusted, reset~),
      )
    None => (sign, exponent, tiny, adjusted)
  }
  let fraction = field(b, adjusted, 25, 3)
  let hidden = bit(b, adjusted, 26)
  let up = b.bit_and(
    bit(b, adjusted, 2),
    either(b, [
      bit(b, adjusted, 3),
      b.not_equal(field(b, adjusted, 1, 0), u(b, 2, 0UL)),
    ]),
  )
  let promotion = b.bit_and(up, b.equal(fraction, u(b, 23, 0x7fffffUL)))
  let carry = b.bit_and(hidden, promotion)
  let rounded = b.add(
    fraction,
    b.zero_extend(b.reinterpret(up, @wire.uint(1)), 23),
  )
  let next_exp = b.add(exponent, signed_constant(b, 1))
  let encoded = b.mux(carry, field(b, next_exp, 7, 0), field(b, exponent, 7, 0))
  let overflow = b.mux(
    carry,
    b.greater_equal(next_exp, signed_constant(b, 255)),
    b.greater_equal(exponent, signed_constant(b, 255)),
  )
  // XOR is exact even for arbitrary, unnormalized test inputs. In a genuine
  // tiny product the shifted hidden bit is zero and promotion makes it one.
  let tiny_exp = b.reinterpret(
    b.zero_extend(b.bit_xor(hidden, promotion), 8),
    @wire.uint(8),
  )
  // A full mantissa carry only occurs when every fraction bit was one.
  // Its shifted fraction is zero, just like this modulo-23-bit increment.
  b.mux(
    b.bit_and(b.bit_not(tiny), overflow),
    cat(b, sign, u(b, 31, 0x7f800000UL)),
    cat(b, sign, cat(b, b.mux(tiny, tiny_exp, encoded), rounded)),
  )
}

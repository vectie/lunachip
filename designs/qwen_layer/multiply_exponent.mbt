///|
// The prepared-significand profile already has three sideband edges before
// normalization. Use one for operand exponents, one for their sum and one for
// bias subtraction. Valid bits preserve the original zero-filled reset tail.
fn prepared_multiply_exponent(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  a : @wire.Signal,
  c : @wire.Signal,
) -> @wire.Signal raise {
  fn reg(x : @wire.Signal) -> @wire.Signal raise {
    b.register_in(d, x, reset~)
  }
  fn exponent(x : @wire.Signal) -> @wire.Signal raise {
    reg(b.mux(b.equal(x, u(b, 8, 0UL)), u(b, 8, 1UL), x))
  }
  let ae = exponent(a)
  let ce = exponent(c)
  let sum = reg(b.add(b.zero_extend(ae, 9), b.zero_extend(ce, 9)))
  let valid = reg(reg(b.reinterpret(u(b, 1, 1UL), @wire.bits(1))))
  reg(
    b.mux(
      valid,
      b.sub(
        b.reinterpret(b.zero_extend(sum, 11), @wire.sint(11)),
        signed_constant(b, 126),
      ),
      signed_constant(b, 0),
    ),
  )
}

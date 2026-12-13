///|
// Prepare both possible smaller operands independently of the magnitude
// comparator. Only the final mux depends on swap, so comparison, exponent
// subtraction and sticky alignment no longer form one serial path.
fn speculative_add_small(
  b : @wire.ModuleBuilder,
  a : @wire.Signal,
  c : @wire.Signal,
  swap : @wire.Signal,
) -> @wire.Signal raise {
  fn parts(value : @wire.Signal) -> (@wire.Signal, @wire.Signal) raise {
    let exponent = field(b, value, 30, 23)
    let normal = b.not_equal(exponent, u(b, 8, 0UL))
    (
      b.mux(normal, exponent, u(b, 8, 1UL)),
      cat(
        b,
        cat(b, b.reinterpret(normal, @wire.uint(1)), field(b, value, 22, 0)),
        u(b, 3, 0UL),
      ),
    )
  }
  let (ae, am) = parts(a)
  let (ce, cm) = parts(c)
  let a_small = compact_jam27(b, am, b.sub(ce, ae))
  let c_small = compact_jam27(b, cm, b.sub(ae, ce))
  b.mux(swap, a_small, c_small)
}

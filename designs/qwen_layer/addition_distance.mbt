///|
// Compute the cancellation distance directly from the unshifted sum. Keep
// zero's original distance 31, including arbitrary exponent wrap behavior.
// This tree is independent of the mantissa shifter and adds no register.
fn parallel_addition_distance(
  b : @wire.ModuleBuilder,
  sum : @wire.Signal,
) -> @wire.Signal raise {
  let mut layer : Array[(@wire.Signal, @wire.Signal)] = []
  for index in 0..<32 {
    layer.push(
      if index < 27 {
        (bit(b, sum, 26 - index), u(b, 5, index.to_uint64()))
      } else {
        (b.constant(@wire.bits(1), 0UL), u(b, 5, 31UL))
      },
    )
  }
  while layer.length() > 1 {
    let next : Array[(@wire.Signal, @wire.Signal)] = []
    for index in 0..<(layer.length() / 2) {
      let (high_valid, high_code) = layer[index * 2]
      let (low_valid, low_code) = layer[index * 2 + 1]
      next.push(
        (
          b.bit_or(high_valid, low_valid),
          b.mux(high_valid, high_code, low_code),
        ),
      )
    }
    layer = next
  }
  b.mux(layer[0].0, layer[0].1, u(b, 5, 31UL))
}

///|
// Balanced priority tree for the highest set product bit. Zero keeps the
// original six-stage normalizer's distance 63, including its exponent value.
// This is a binary arithmetic identity; no FP32 exceptional case is dropped.
fn parallel_product_distance(
  b : @wire.ModuleBuilder,
  product : @wire.Signal,
) -> @wire.Signal raise {
  let mut layer : Array[(@wire.Signal, @wire.Signal)] = []
  for index in 0..<64 {
    layer.push(
      if index < 48 {
        (bit(b, product, 47 - index), u(b, 6, index.to_uint64()))
      } else {
        (b.constant(@wire.bits(1), 0UL), u(b, 6, 63UL))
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
  b.mux(layer[0].0, layer[0].1, u(b, 6, 63UL))
}

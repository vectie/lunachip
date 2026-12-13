///|
// Exact modulo-48 partial-product sum. The low twelve bits cannot receive
// carry from the shifted high product; only the upper 36 bits need addition.
fn merge_product_halves(
  b : @wire.ModuleBuilder,
  low : @wire.Signal,
  high : @wire.Signal,
) -> @wire.Signal raise {
  cat(
    b,
    b.add(high, b.zero_extend(field(b, low, 35, 12), 36)),
    field(b, low, 11, 0),
  )
}

///|
// Move these coarse choices before the existing product-sum register. There
// is no extra edge; the two shift bits must cross that register with value.
fn coarse_normalize_product(
  b : @wire.ModuleBuilder,
  product : @wire.Signal,
) -> (@wire.Signal, @wire.Signal) raise {
  let mut value = product
  let shifts : Array[@wire.Signal] = []
  for distance in [32, 16] {
    let empty = b.equal(field(b, value, 47, 48 - distance), u(b, distance, 0UL))
    value = b.mux(
      empty,
      b.shift_left(value, u(b, 6, distance.to_uint64())),
      value,
    )
    shifts.push(b.reinterpret(empty, @wire.uint(1)))
  }
  (value, cat(b, shifts[0], shifts[1]))
}

///|
fn fine_normalize_product(
  b : @wire.ModuleBuilder,
  coarse_value : @wire.Signal,
  coarse_count : @wire.Signal,
  exponent : @wire.Signal,
) -> (@wire.Signal, @wire.Signal) raise {
  let mut value = coarse_value
  for distance in [8, 4, 2, 1] {
    let empty = b.equal(field(b, value, 47, 48 - distance), u(b, distance, 0UL))
    value = b.mux(
      empty,
      b.shift_left(value, u(b, 6, distance.to_uint64())),
      value,
    )
  }
  // Count directly from the upper sixteen input bits, independently of the
  // four value shifts. All-zero retains 15, matching all four empty choices.
  let mut layer : Array[(@wire.Signal, @wire.Signal)] = Array::makei(16, i => {
    (bit(b, coarse_value, 47 - i), u(b, 4, i.to_uint64()))
  })
  while layer.length() > 1 {
    let previous = layer
    layer = Array::makei(previous.length() / 2, i => {
      let (high_valid, high_count) = previous[2 * i]
      let (low_valid, low_count) = previous[2 * i + 1]
      (
        b.bit_or(high_valid, low_valid),
        b.mux(high_valid, high_count, low_count),
      )
    })
  }
  // Consume validity explicitly so every constructed node remains reachable.
  let count = cat(b, coarse_count, b.mux(layer[0].0, layer[0].1, u(b, 4, 15UL)))
  (
    value,
    b.sub(exponent, b.reinterpret(b.zero_extend(count, 11), @wire.sint(11))),
  )
}

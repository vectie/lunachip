///|
fn context_weight_flag(m : Machine) -> UInt64 {
  if m.subtile_weights {
    6UL
  } else if m.contiguous_weights {
    5UL
  } else if m.context16 {
    4UL
  } else {
    2UL
  }
}

///|
// E14 is an exact memory encoding, not an arithmetic precision. Keep all
// address pitches and ordered BF16/FP32 arithmetic identical to raw rows.
fn row_major_weights(m : Machine) -> @wire.Signal raise {
  let b = m.b
  if m.context16 {
    return context_weight_selected(m)
  }
  let raw = b.equal(m.v("flags"), u(b, 32, 0UL))
  if m.lossless_e14 {
    b.bit_or(raw, b.equal(m.v("flags"), u(b, 32, 2UL)))
  } else {
    raw
  }
}

///|
fn context_weight_selected(m : Machine) -> @wire.Signal raise {
  let b = m.b
  let original = b.equal(m.v("flags"), u(b, 32, context_weight_flag(m)))
  let selected = if m.paired_e13 {
    b.bit_or(original, b.equal(m.v("flags"), u(b, 32, 7UL)))
  } else {
    original
  }
  if m.dual_vector {
    either(b, [
      selected,
      b.equal(m.v("flags"), u(b, 32, 8UL)),
      dual_vector_selected(m),
    ])
  } else if m.adaptive_weights {
    b.bit_or(selected, b.equal(m.v("flags"), u(b, 32, 8UL)))
  } else {
    selected
  }
}

///|
fn e14_shape(m : Machine) -> @wire.Signal raise {
  let b = m.b
  let shape = all(b, [
    context_weight_selected(m),
    b.equal(field(b, m.v("ddr"), 9, 0), u(b, 10, 0UL)),
    b.equal(field(b, m.v("n"), 5, 0), u(b, 6, 0UL)),
    either(b, [1024UL, 2048UL, 3072UL].map(k => b.equal(m.v("k"), u(b, 32, k)))),
    either(b, [
      b.less_equal(b.add(m.v("dst"), m.v("n")), m.v("a")),
      b.less_equal(b.add(m.v("a"), m.v("k")), m.v("dst")),
    ]),
  ])
  let shape = if m.dual_vector {
    all(b, [
      shape,
      b.bit_not(bit(b, m.v("ddr"), 10)),
      b.less_equal(m.v("n"), u(b, 32, 512UL)),
    ])
  } else if m.adaptive_weights {
    b.bit_and(
      shape,
      b.bit_or(
        b.not_equal(m.v("flags"), u(b, 32, 8UL)),
        b.bit_not(bit(b, m.v("ddr"), 10)),
      ),
    )
  } else {
    shape
  }
  if m.paired_e13 {
    b.bit_and(
      shape,
      b.bit_or(
        b.not_equal(m.v("flags"), u(b, 32, 7UL)),
        b.bit_not(bit(b, m.v("ddr"), 10)),
      ),
    )
  } else {
    shape
  }
}

///|
fn weight_encoding_tag(m : Machine, raw : @wire.Signal) -> @wire.Signal raise {
  let b = m.b
  if m.lossless_e14 {
    b.bit_or(
      raw,
      b.mux(
        context_weight_selected(m),
        if m.adaptive_weights {
          b.mux(
            if m.dual_vector {
              b.bit_or(
                b.equal(m.v("flags"), u(b, 32, 8UL)),
                dual_vector_selected(m),
              )
            } else {
              b.equal(m.v("flags"), u(b, 32, 8UL))
            },
            u(b, 32, 0x01000000UL),
            b.mux(
              b.equal(m.v("flags"), u(b, 32, 7UL)),
              u(b, 32, 0x03000000UL),
              u(b, 32, 0x02000000UL),
            ),
          )
        } else if m.paired_e13 {
          b.mux(
            b.equal(m.v("flags"), u(b, 32, 7UL)),
            u(b, 32, 0x03000000UL),
            u(b, 32, 0x02000000UL),
          )
        } else {
          u(b, 32, 0x02000000UL)
        },
        u(b, 32, 0UL),
      ),
    )
  } else {
    raw
  }
}

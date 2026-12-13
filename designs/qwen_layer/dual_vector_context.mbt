///|
fn dual_vector_selected(m : Machine) -> @wire.Signal raise {
  let pair = m.b.bit_and(m.is_op(4UL), m.b.equal(m.v("flags"), u(m.b, 32, 9UL)))
  if m.triple_vector {
    m.b.bit_or(pair, triple_matrix_selected(m))
  } else {
    pair
  }
}

///|
fn shared_load_selected(m : Machine) -> @wire.Signal raise {
  if m.shared_load {
    let pair = m.b.bit_and(
      m.is_op(14UL),
      m.b.equal(m.v("flags"), u(m.b, 32, 3UL)),
    )
    if m.triple_vector {
      m.b.bit_or(pair, triple_load_selected(m))
    } else {
      pair
    }
  } else {
    m.b.constant(@wire.bits(1), 0UL)
  }
}

///|
fn both_contexts_selected(m : Machine) -> @wire.Signal raise {
  if m.shared_load {
    m.b.bit_or(dual_vector_selected(m), shared_load_selected(m))
  } else {
    dual_vector_selected(m)
  }
}

///|
// Address selection only; existing write permits remain the sole commit gate.
// Host scratch access is always context zero, even after a context-one command.
fn dual_scratch_address(
  m : Machine,
  address : @wire.Signal,
  writing~ : Bool,
  second_read~ : Bool = false,
) -> @wire.Signal raise {
  if !m.dual_vector {
    return address
  }
  let b = m.b
  let paired = dual_vector_selected(m)
  let context = b.mux(
    either(b, [m.is_state(0UL), m.is_state(14UL), m.is_state(15UL)]),
    b.constant(@wire.bits(1), 0UL),
    b.mux(
      paired,
      if writing {
        bit(b, m.v("p_write"), 6)
      } else {
        b.constant(@wire.bits(1), if second_read { 1UL } else { 0UL })
      },
      bit(b, m.v("reserved15"), 0),
    ),
  )
  cat(b, context, address)
}

///|
fn triple_matrix_selected(m : Machine) -> @wire.Signal raise {
  m.b.bit_and(m.is_op(4UL), m.b.equal(m.v("flags"), u(m.b, 32, 10UL)))
}

///|
fn triple_load_selected(m : Machine) -> @wire.Signal raise {
  m.b.bit_and(m.is_op(14UL), m.b.equal(m.v("flags"), u(m.b, 32, 4UL)))
}

///|
// Local op4 also supports a nonzero word15. In this case only activation0
// participates and the ordinary descriptor context owns the write.
fn triple_last_context(m : Machine) -> @wire.Signal raise {
  let b = m.b
  b.mux(
    triple_matrix_selected(m),
    u(b, 2, 2UL),
    b.mux(dual_vector_selected(m), u(b, 2, 1UL), u(b, 2, 0UL)),
  )
}

///|
fn triple_slot(
  m : Machine,
  group : @wire.Signal,
  context : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  let r = b.zero_extend(group, 5)
  b.add(b.add(r, b.shift_left(r, u(b, 1, 1UL))), b.zero_extend(context, 5))
}

///|
fn triple_scratch_context(
  m : Machine,
  writing~ : Bool,
  complementary~ : Bool,
) -> @wire.Signal raise {
  let b = m.b
  b.mux(
    either(b, [m.is_state(0UL), m.is_state(14UL), m.is_state(15UL)]),
    u(b, 2, 0UL),
    b.mux(
      dual_vector_selected(m),
      if writing {
        m.v("write_context")
      } else {
        u(b, 2, if complementary { 1UL } else { 0UL })
      },
      b.truncate(m.v("reserved15"), 2),
    ),
  )
}

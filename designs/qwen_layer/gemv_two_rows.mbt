///|
fn gemv_two_rows_selected(m : Machine) -> @wire.Signal raise {
  if m.gemv_rows2 {
    all(m.b, [m.is_op(5UL), m.b.equal(m.v("flags"), u(m.b, 32, 4UL))])
  } else {
    m.b.constant(@wire.bits(1), 0UL)
  }
}

///|
fn gemv_two_rows_registers(m : Machine) -> Unit raise {
  for
    (name, width) in [
      ("g2_lane", 1),
      ("g2_has_second", 1),
      ("g2_write_second", 1),
      ("g2_other_b", 32),
    ] {
    ignore(m.reg(name, width))
  }
}

///|
// The bounding interval is conservative for strided matrices. Reordering reads
// across output rows is legal only when all outputs are disjoint from inputs.
fn gemv_two_rows_shape(
  m : Machine,
  last_b : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  let end = b.add(m.v("dst"), m.v("n"))
  all(b, [
    b.greater_equal(m.v("n"), u(b, 32, 2UL)),
    b.greater_equal(m.v("k"), u(b, 32, 4UL)),
    either(b, [
      b.less_equal(end, m.v("a")),
      b.less_equal(b.add(m.v("a"), m.v("k")), m.v("dst")),
    ]),
    either(b, [b.less_equal(end, m.v("b")), b.less_than(last_b, m.v("dst"))]),
  ])
}

///|
fn gemv_two_rows_admit(m : Machine, accepted : @wire.Signal) -> Unit raise {
  let b = m.b
  let admit = b.bit_and(accepted, gemv_two_rows_selected(m))
  let other = b.register_in(m.d, b.add(m.v("b"), m.v("br")), reset=m.reset)
  m.put("g2_other_b", admit, other)
  m.set("g2_lane", admit, 0UL)
  m.set("g2_has_second", admit, 1UL)
  m.set("g2_write_second", admit, 0UL)
  m.jump(admit, 29UL)
}

///|
// One issue per edge for a pair, one per two edges for an odd trailing row.
// Swapping registered B cursors avoids an extra stride adder on the BRAM port.
fn gemv_two_rows_schedule(
  m : Machine,
  last : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  let selected = gemv_two_rows_selected(m)
  let issue = all(b, [selected, m.is_state(29UL)])
  let second = m.v("g2_has_second")
  let lane = m.v("g2_lane")
  let column = b.bit_or(lane, b.bit_not(second))
  let finished = b.bit_and(last, column)
  m.put(
    "state",
    issue,
    b.mux(finished, u(b, 5, 31UL), b.mux(second, u(b, 5, 29UL), u(b, 5, 30UL))),
  )
  m.jump(all(b, [selected, m.is_state(30UL)]), 29UL)
  increment(m, "i", b.bit_and(issue, column), 1UL)
  increment(m, "ai", b.bit_and(issue, column), 1UL)
  let next_b = b.add(m.v("bi"), m.v("bs"))
  m.put("bi", issue, b.mux(second, m.v("g2_other_b"), next_b))
  m.put("g2_other_b", issue, next_b)
  m.put("g2_lane", issue, b.bit_and(second, b.bit_not(lane)))
  // Generic state8 commits one row and advances row/di/brow/bi. Override only
  // its next-state decision: first commit holds state8 for the second row.
  let write = all(b, [selected, m.is_state(8UL)])
  let first = b.bit_and(second, b.bit_not(m.v("g2_write_second")))
  let more = b.less_than(b.add(m.v("row"), u(b, 32, 1UL)), m.v("n"))
  m.put(
    "state",
    write,
    b.mux(first, u(b, 5, 8UL), b.mux(more, u(b, 5, 29UL), u(b, 5, 13UL))),
  )
  m.put("g2_write_second", write, first)
  let advance = b.bit_and(write, b.bit_not(first))
  m.set("g2_lane", advance, 0UL)
  m.put(
    "g2_has_second",
    advance,
    b.less_than(b.add(m.v("row"), u(b, 32, 2UL)), m.v("n")),
  )
  m.put("g2_other_b", advance, b.add(m.v("brow"), b.add(m.v("br"), m.v("br"))))
  issue
}

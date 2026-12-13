///|
fn fused_swiglu_op(m : Machine) -> @wire.Signal raise {
  m.b.bit_and(m.is_op(13UL), m.b.equal(m.v("flags"), u(m.b, 32, 1UL)))
}

///|
fn fused_swiglu_safe_span(
  m : Machine,
  source : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  either(b, [
    b.equal(source, m.v("dst")),
    b.less_equal(b.add(source, m.v("n")), m.v("dst")),
    b.less_equal(b.add(m.v("dst"), m.v("n")), source),
  ])
}

///|
fn stream_product(
  m : Machine,
  a : UnaryStageValue,
  c : UnaryStageValue,
) -> UnaryStageValue raise {
  let edge = a.edge.max(c.edge)
  stream_value(
    fp32_multiply_pipeline3(
      m.b,
      m.d,
      m.reset,
      a.at(m, edge),
      c.at(m, edge),
      fast=true,
      compact_pack=m.compact_multiply_pack,
      lookahead_pack=m.lookahead_multiply_pack,
      staged_round=m.staged_multiply_round,
      staged_product=m.staged_multiply_product,
      registered_inputs=m.registered_multiply_inputs,
    ),
    edge +
    (if m.staged_multiply_round {
      6
    } else if m.registered_multiply_inputs {
      5
    } else if m.staged_multiply_product {
      4
    } else {
      3
    }),
  )
}

///|
priv struct SwigluArithmetic {
  polynomial : UnaryStageValue
  inverse : UnaryStageValue
  exponential : UnaryStageValue
  fused_inverse : UnaryStageValue
}

///|
// Ordinary unary instructions and SWG1 execute exclusively. Share their two
// arithmetic pipelines, selecting inputs while the descriptor is stable.
// inverse.edge is relative to its input mux for ordinary reciprocal; the
// fused view instead counts from the original gate's scratch read.
fn shared_swiglu_arithmetic(
  m : Machine,
  gate : @wire.Signal,
) -> SwigluArithmetic raise {
  let b = m.b
  let fused = fused_swiglu_op(m)
  let magnitude = field(b, gate, 30, 0)
  let negative = b.bit_or(gate, u(b, 32, 0x80000000UL))
  let polynomial = stream_unary_arithmetic(
    m,
    b.mux(fused, negative, gate),
    true,
  )
  let clipped = stream_value(
    b.greater_than(magnitude, u(b, 31, 0x42000000UL)),
    0,
  )
  let exponential = stream_value(
    b.mux(
      clipped.at(m, polynomial.edge),
      u(b, 32, 0UL),
      polynomial.at(m, polynomial.edge),
    ),
    polynomial.edge,
  )
  let denominator = b.register_in(
    m.d,
    add(
      b,
      exponential.at(m, exponential.edge),
      u(b, 32, 0x3f800000UL),
      fast=true,
      bounded=m.bounded_add,
      stage_aligned=m.deep_fp32_add,
      stage_normalized=m.deep_fp32_add,
      pipeline=Some((m.d, m.reset)),
    ),
    reset=m.reset,
  )
  let denominator_edge = exponential.edge +
    (if m.deep_fp32_add { 4 } else { 2 })
  let inverse = stream_unary_arithmetic(
    m,
    b.mux(fused, denominator, gate),
    false,
  )
  let fused_inverse = stream_value(
    inverse.at(m, inverse.edge),
    denominator_edge + inverse.edge,
  )
  { polynomial, inverse, exponential, fused_inverse, }
}

///|
// Preserve the seven-instruction stable SiLU sequence, including separate
// product rounding before each following operation. This is deliberately
// not a fused multiply-add and does not change the approximate unary program.
fn swiglu_arithmetic(
  m : Machine,
  gate : @wire.Signal,
  up : @wire.Signal,
  shared : SwigluArithmetic,
) -> UnaryStageValue raise {
  let b = m.b
  let x = stream_value(gate, 0)
  let exponential = shared.exponential
  let factor = stream_value(
    b.mux(
      bit(b, x.at(m, exponential.edge), 31),
      exponential.at(m, exponential.edge),
      u(b, 32, 0x3f800000UL),
    ),
    exponential.edge,
  )
  let numerator = stream_product(m, x, factor)
  let silu = stream_product(m, numerator, shared.fused_inverse)
  stream_product(m, silu, stream_value(up, 0))
}

///|
// Both operands are read before an exact in-place result can retire. Partial
// overlaps are rejected during decode. Domain, health and reset gate every
// retirement so a failed launch cannot publish later pipeline elements.
fn fused_swiglu_path(
  m : Machine,
  gate : @wire.Signal,
  up : @wire.Signal,
  healthy : @wire.Signal,
  shared : SwigluArithmetic,
) -> (@wire.Signal, @wire.Signal, @wire.Signal, @wire.Signal) raise {
  let b = m.b
  let owner = b.bit_and(m.is_state(24UL), fused_swiglu_op(m))
  let live = all(b, [owner, healthy, b.bit_not(b.reset_asserted(m.rs))])
  let issue = b.bit_and(live, b.less_than(m.v("i"), m.v("n")))
  increment(m, "i", issue, 1UL)
  increment(m, "bi", issue, 1UL)
  let result = swiglu_arithmetic(m, gate, up, shared)
  let valid = b.less_equal(field(b, gate, 30, 0), u(b, 31, 0x7f800000UL))
  let retire = b.bit_and(live, stream_value(issue, 0).at(m, result.edge + 1))
  let domain = stream_value(valid, 0).at(m, result.edge)
  let write = b.bit_and(retire, domain)
  let last = b.equal(
    b.add(m.v("di"), u(b, 32, 1UL)),
    b.add(m.v("dst"), m.v("n")),
  )
  increment(m, "di", write, 1UL)
  increment(m, "products", write, 3UL)
  m.jump(b.bit_and(write, last), 13UL)
  let fault = b.bit_and(retire, b.bit_not(domain))
  m.jump(fault, 15UL)
  m.set("error", fault, 3UL)
  (write, b.truncate(m.v("di"), 15), result.at(m, result.edge), owner)
}

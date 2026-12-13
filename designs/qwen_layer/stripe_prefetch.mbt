///|
fn weight_bank_full(m : Machine, bank : @wire.Signal) -> @wire.Signal raise {
  m.b.mux(bank, m.v("weight_full1"), m.v("weight_full0"))
}

///|
// Only the final accepted synchronous RAM read releases a bank. Its output
// registers and the independent MAC/result pipeline no longer need that RAM.
// The fill-complete token already includes the write-pipeline drain; compute
// retains the existing separate begin edge before its first synchronous read.
fn eager_stripe_loader(
  m : Machine,
  filled : @wire.Signal,
  released : @wire.Signal,
  live : @wire.Signal,
  rows : @wire.Signal,
  group_stride : @wire.Signal,
) -> Unit raise {
  let b = m.b
  for bank in 0..<2 {
    let selector = b.constant(@wire.bits(1), bank.to_uint64())
    let active = b.equal(m.v("o_active"), selector)
    let filling = b.equal(m.v("o_bank"), selector)
    m.set("weight_full" + bank.to_string(), b.bit_and(released, active), 0UL)
    m.set("weight_full" + bank.to_string(), b.bit_and(filled, filling), 1UL)
  }
  // State 3 waits for ownership of the next destination, not for compute's
  // begin event. Both buffers can therefore hold future weight stripes.
  let start_next = all(b, [
    live,
    b.equal(m.v("o_state"), u(b, 2, 3UL)),
    b.bit_not(weight_bank_full(m, m.v("o_bank"))),
  ])
  let start_next = if m.descriptor_prefetch {
    b.bit_and(
      start_next,
      b.bit_not(b.bit_and(m.v("dp_valid"), m.v("dp_filled"))),
    )
  } else {
    start_next
  }
  m.set("o_state", start_next, 1UL)
  let next_chunk = b.add(m.v("prefetch_chunk"), u(b, 32, 256UL))
  let more_chunks = b.less_than(next_chunk, descriptor_fill_field(m, "k"))
  let next_row = b.add(m.v("prefetch_row"), rows)
  let more_rows = b.less_than(next_row, descriptor_fill_field(m, "n"))
  let next_group = b.add(m.v("prefetch_group_base"), group_stride)
  let next_address = if m.contiguous_weights {
    b.add(m.v("prefetch_stripe_base"), b.shift_left(rows, u(b, 4, 9UL)))
  } else {
    let half = b.zero_extend(field(b, m.v("k"), 31, 1), 32)
    let upper = b.greater_equal(next_chunk, half)
    let column = b.mux(upper, b.sub(next_chunk, half), next_chunk)
    b.add(
      m.v("prefetch_group_base"),
      b.add(
        b.mux(upper, m.v("context_half_bytes"), u(b, 32, 0UL)),
        b.shift_left(column, u(b, 2, 2UL)),
      ),
    )
  }
  m.put("p_address", filled, b.mux(more_chunks, next_address, next_group))
  if m.contiguous_weights {
    m.put(
      "prefetch_stripe_base",
      filled,
      b.mux(more_chunks, next_address, next_group),
    )
  }
  m.put("prefetch_chunk", filled, b.mux(more_chunks, next_chunk, u(b, 32, 0UL)))
  let advance_group = b.bit_and(filled, b.bit_not(more_chunks))
  m.put("prefetch_group_base", advance_group, next_group)
  m.put("prefetch_row", advance_group, next_row)
  m.put("o_bank", filled, b.bit_not(m.v("o_bank")))
  m.set("p_lane", filled, 0UL)
  m.put(
    "o_state",
    filled,
    b.mux(b.bit_or(more_chunks, more_rows), u(b, 2, 3UL), u(b, 2, 0UL)),
  )
  if m.descriptor_prefetch {
    descriptor_prefetch_advance(
      m,
      filled,
      b.bit_not(b.bit_or(more_chunks, more_rows)),
    )
  }
}

///|
fn machine_decode(
  m : Machine,
  matrix : @wire.Signal,
  reduction : @wire.Signal,
  load : @wire.Signal,
  external_matrix : @wire.Signal,
  parallel~ : Bool = false,
  overlap~ : Bool = false,
) -> Unit raise {
  let b = m.b
  let decode = if m.logits_overlap { wb_decode(m) } else { m.is_state(3UL) }
  let halt = m.is_op(0UL)
  let one = u(b, 32, 1UL)
  let zero = u(b, 32, 0UL)
  let count = b.mux(matrix, m.v("k"), m.v("n"))
  let dest_count = b.mux(reduction, one, m.v("n"))
  let b_count = b.mux(b.equal(m.v("flags"), one), one, m.v("n"))
  // The 16 descriptor words are fetched serially. In the high-clock profile
  // their shape, strides and base are stable well before the reserved tail.
  // Pipeline this address arithmetic during fetch, before it fans out to all
  // 64 accumulator clears. All operations retain the existing widths.
  fn stage(x : @wire.Signal) -> @wire.Signal raise {
    if m.staged_decode {
      b.register_in(m.d, x, reset=m.reset)
    } else {
      x
    }
  }
  // Fast-path eligibility is descriptor-only, but used to bypass the
  // registered admission decision below. Compute it while words 11..15 are
  // still being fetched; every input field is already stable then. The
  // live admission token (and external unary_legacy input) stays undelayed.
  fn descriptor_stage(x : @wire.Signal) -> @wire.Signal raise {
    if m.pipeline_decode {
      b.register_in(m.d, x, reset=m.reset)
    } else {
      x
    }
  }
  let last_b = stage(
    b.add(
      m.v("b"),
      b.add(
        stage(b.mul_low(stage(b.sub(m.v("n"), one)), m.v("br"))),
        stage(b.mul_low(stage(b.sub(m.v("k"), one)), m.v("bs"))),
      ),
    ),
  )
  let memory_size = b.mux(
    external_matrix,
    b.mul_low(stage(b.mul_low(m.v("n"), m.v("k"))), u(b, 32, 2UL)),
    if m.indirect_bf16 {
      b.mux(indirect_load(m), u(b, 32, 4UL), b.mul_low(m.v("n"), u(b, 32, 4UL)))
    } else {
      b.mul_low(m.v("n"), u(b, 32, 4UL))
    },
  )
  // These fields settle before the five reserved descriptor words. Divide
  // the product/selection, end-address addition and comparison across that
  // fetch tail instead of putting them all before the admission register.
  let memory_size = descriptor_stage(memory_size)
  // Shape checks below bound memory_size to 32 MiB. Widen the address/end
  // addition in the 2 GiB profile so a UInt32 wrap cannot pass the aperture.
  // Preserve the original PRX100 graph and overflow guard in its default.
  let (memory_base, memory_extent, extent_width) = match m.memory {
    MiB256 => (m.v("ddr"), b.add(m.v("ddr"), memory_size), 32)
    GiB2 => {
      let base = b.zero_extend(m.v("ddr"), 33)
      (base, b.add(base, b.zero_extend(memory_size, 33)), 33)
    }
  }
  let memory_base = descriptor_stage(memory_base)
  let memory_extent = descriptor_stage(memory_extent)
  let valid : Array[@wire.Signal] = [
    b.less_equal(m.v("op"), u(b, 32, 15UL)),
    b.greater_equal(m.v("n"), one),
    b.less_equal(m.v("n"), u(b, 32, 4096UL)),
    b.less_than(m.v("dst"), u(b, 32, 32768UL)),
    b.less_than(m.v("a"), u(b, 32, 32768UL)),
    b.less_than(m.v("b"), u(b, 32, 32768UL)),
    b.less_equal(b.add(m.v("dst"), dest_count), u(b, 32, 32768UL)),
    b.less_equal(b.add(m.v("a"), count), u(b, 32, 32768UL)),
    if m.context16 {
      b.bit_or(
        if m.shared_load {
          b.bit_or(
            b.less_equal(m.v("flags"), u(b, 32, 2UL)),
            shared_load_selected(m),
          )
        } else {
          b.less_equal(m.v("flags"), u(b, 32, 2UL))
        },
        b.bit_and(external_matrix, context_weight_selected(m)),
      )
    } else {
      b.less_equal(m.v("flags"), u(b, 32, 2UL))
    },
    b.mux(
      matrix,
      all(b, [
        b.greater_equal(m.v("k"), one),
        b.less_equal(m.v("k"), u(b, 32, 4096UL)),
        b.less_equal(m.v("bs"), u(b, 32, 32768UL)),
        b.less_equal(m.v("br"), u(b, 32, 32768UL)),
        b.mux(
          external_matrix,
          b.equal(field(b, m.v("k"), 5, 0), u(b, 6, 0UL)),
          b.less_than(last_b, u(b, 32, 32768UL)),
        ),
      ]),
      b.less_equal(b.add(m.v("b"), b_count), u(b, 32, 32768UL)),
    ),
    b.mux(
      either(b, [external_matrix, load, m.is_op(15UL)]),
      all(b, [
        match m.memory {
          MiB256 => b.equal(field(b, m.v("ddr"), 31, 28), u(b, 4, 0UL))
          GiB2 => b.less_than(m.v("ddr"), u(b, 32, m.memory.capacity_bytes()))
        },
        b.equal(field(b, m.v("ddr"), 1, 0), u(b, 2, 0UL)),
        b.less_equal(
          memory_extent,
          u(b, extent_width, m.memory.capacity_bytes()),
        ),
        b.greater_equal(memory_extent, memory_base),
        b.mux(
          external_matrix,
          b.equal(field(b, m.v("ddr"), 6, 0), u(b, 7, 0UL)),
          b.constant(@wire.bits(1), 1UL),
        ),
      ]),
      b.constant(@wire.bits(1), 1UL),
    ),
  ]
  if m.indirect_bf16 {
    let indirect = indirect_load(m)
    valid.push(
      b.bit_or(
        b.bit_not(indirect),
        b.equal(field(b, m.v("n"), 5, 0), u(b, 6, 0UL)),
      ),
    )
    m.put("bf16_pointer", decode, indirect)
  }
  if m.gemv_rows2 {
    // Entry 8 is the common flag admission. Other descriptor bounds remain.
    valid[8] = b.bit_or(valid[8], gemv_two_rows_selected(m))
    valid.push(
      b.bit_or(
        b.bit_not(gemv_two_rows_selected(m)),
        gemv_two_rows_shape(m, last_b),
      ),
    )
  }
  if m.fused_swiglu {
    valid.push(
      b.bit_or(
        b.bit_not(fused_swiglu_op(m)),
        all(b, [
          b.less_equal(b.add(m.v("b"), m.v("n")), u(b, 32, 32768UL)),
          fused_swiglu_safe_span(m, m.v("a")),
          fused_swiglu_safe_span(m, m.v("b")),
        ]),
      ),
    )
  }
  for
    name in [
      "reserved11", "reserved12", "reserved13", "reserved14", "reserved15",
    ] {
    if !m.staged_decode && !m.descriptor_prefetch {
      valid.push(
        if m.dual_vector && name == "reserved15" {
          b.less_equal(
            m.v(name),
            b.mux(
              both_contexts_selected(m),
              zero,
              if m.triple_vector {
                u(b, 32, 2UL)
              } else {
                one
              },
            ),
          )
        } else {
          b.equal(m.v(name), zero)
        },
      )
    }
  }
  if m.descriptor_prefetch && !m.staged_decode {
    valid.push(descriptor_tail_valid(m))
  }
  if m.packed_weights {
    valid.push(
      b.mux(
        external_matrix,
        if m.context16 {
          e14_shape(m)
        } else {
          either(b, [
            if m.lossless_e14 {
              b.bit_or(b.equal(m.v("flags"), zero), e14_shape(m))
            } else {
              b.equal(m.v("flags"), zero)
            },
            all(b, [
              b.equal(m.v("flags"), one),
              b.equal(field(b, m.v("n"), 3, 0), u(b, 4, 0UL)),
              either(b, [
                b.less_equal(b.add(m.v("dst"), m.v("n")), m.v("a")),
                b.less_equal(b.add(m.v("a"), m.v("k")), m.v("dst")),
              ]),
            ]),
          ])
        },
        b.constant(@wire.bits(1), 1UL),
      ),
    )
  }
  let valid = valid.map(descriptor_stage)
  let (accepted, rejected) = if m.staged_decode {
    let checks = [stage(all(b, valid))]
    for
      name in [
        "reserved11", "reserved12", "reserved13", "reserved14", "reserved15",
      ] {
      if !m.descriptor_prefetch {
        checks.push(
          if m.dual_vector && name == "reserved15" {
            b.less_equal(
              m.v(name),
              b.mux(
                both_contexts_selected(m),
                zero,
                if m.triple_vector {
                  u(b, 32, 2UL)
                } else {
                  one
                },
              ),
            )
          } else {
            b.equal(m.v(name), zero)
          },
        )
      }
    }
    if m.descriptor_prefetch {
      checks.push(descriptor_tail_valid(m))
    }
    let checked = all(b, checks)
    (
      all(b, [decode, b.bit_not(halt), checked]),
      all(b, [decode, b.bit_not(halt), b.bit_not(checked)]),
    )
  } else {
    (
      all(b, [decode, b.bit_not(halt), all(b, valid)]),
      all(b, [decode, b.bit_not(halt), b.bit_not(all(b, valid))]),
    )
  }
  // Separate full descriptor validation from its wide execution fanout.
  // State 3 remains active for one extra edge. Qualify delayed decisions
  // with current ownership so they cannot execute again after leaving decode.
  // All descriptor fields remain stable; arithmetic recurrence is unchanged.
  let (accepted, rejected) = if m.pipeline_decode {
    (
      b.bit_and(decode, b.register_in(m.d, accepted, reset=m.reset)),
      b.bit_and(decode, b.register_in(m.d, rejected, reset=m.reset)),
    )
  } else {
    (accepted, rejected)
  }
  m.jump(rejected, 15UL)
  m.set("error", rejected, 1UL)
  m.jump(b.bit_and(decode, halt), 14UL)
  if m.descriptor_prefetch {
    let bad_halt = all(b, [decode, halt, m.v("dp_valid")])
    m.jump(bad_halt, 15UL)
    m.set("error", bad_halt, 1UL)
  }
  for
    (dst, src) in [
      ("ai", "a"),
      ("bi", "b"),
      ("brow", "b"),
      ("di", "dst"),
      ("ext", "ddr"),
    ] {
    m.put(dst, accepted, m.v(src))
  }
  for name in ["i", "row", "fill", "product", "out"] {
    m.set(name, accepted, 0UL)
  }
  m.put("sum", accepted, b.mux(m.is_op(8UL), u(b, 32, 0xff800000UL), zero))
  m.put(
    "state",
    accepted,
    b.mux(b.bit_or(external_matrix, load), u(b, 5, 9UL), u(b, 5, 4UL)),
  )
  if parallel {
    let alignment_bits = if m.wide512 { 4 } else { m.lane_width }
    let fast = all(b, [
      accepted,
      descriptor_stage(
        all(b, [
          external_matrix,
          b.equal(
            field(b, m.v("n"), alignment_bits - 1, 0),
            u(b, alignment_bits, 0UL),
          ),
          either(b, [
            b.less_equal(b.add(m.v("dst"), m.v("n")), m.v("a")),
            b.less_equal(b.add(m.v("a"), m.v("k")), m.v("dst")),
          ]),
        ]),
      ),
    ])
    m.jump(fast, 18UL)
    let fresh = if m.descriptor_prefetch {
      descriptor_prefetch_adopt(m, fast)
    } else {
      fast
    }
    m.put("p_address", fresh, m.v("ddr"))
    if m.contiguous_weights {
      m.put("prefetch_stripe_base", fresh, m.v("ddr"))
    }
    if m.subtile_weights {
      for i in 0..<8 {
        m.set("subtile_ready" + i.to_string(), fresh, 0UL)
      }
    }
    if m.incremental_row_address && !m.eager_stripe_prefetch {
      m.put("p_group_base", fast, m.v("ddr"))
    }
    if overlap {
      m.set("o_state", fresh, 1UL)
      m.set("o_bank", fresh, 0UL)
      m.set("o_active", fresh, 0UL)
    }
    if m.eager_stripe_prefetch {
      for
        name in [
          "prefetch_row", "prefetch_chunk", "weight_full0", "weight_full1",
        ] {
        m.set(name, fresh, 0UL)
      }
      m.put("prefetch_group_base", fresh, m.v("ddr"))
    }
    for name in ["p_row", "p_chunk", "p_index", "p_lane", "p_write"] {
      m.set(name, if name == "p_lane" { fresh } else { fast }, 0UL)
    }
    for lane in 0..<(if m.ordered_array { 0 } else { m.accumulator_count() }) {
      m.set("p_sum" + lane.to_string(), fast, 0UL)
    }
  }
  if m.interleaved {
    let unary = either(b, [m.is_op(9UL), m.is_op(10UL), m.is_op(11UL)])
    let safe_alias = either(b, [
      b.equal(m.v("dst"), m.v("a")),
      b.less_equal(b.add(m.v("dst"), m.v("n")), m.v("a")),
      b.less_equal(b.add(m.v("a"), m.v("n")), m.v("dst")),
    ])
    let fast = b.bit_and(
      accepted,
      descriptor_stage(b.bit_and(unary, safe_alias)),
    )
    if m.stream_unary {
      let legacy = b.input("unary_legacy", @wire.bits(1))
      b.input_timing(legacy, SampledIn(m.d.id()))
      m.put(
        "u_stream",
        accepted,
        all(b, [
          fast,
          b.bit_not(legacy),
          b.bit_or(m.is_op(9UL), m.is_op(11UL)),
          b.greater_equal(m.v("n"), u(b, 32, 64UL)),
        ]),
      )
    }
    m.jump(fast, 24UL)
    m.set("u_lane", fast, 0UL)
    m.put(
      "u_count",
      fast,
      b.truncate(
        b.mux(b.less_than(m.v("n"), u(b, 32, 4UL)), m.v("n"), u(b, 32, 4UL)),
        3,
      ),
    )
  }
  if m.pipelined_vectors {
    m.jump(
      b.bit_and(accepted, descriptor_stage(vector_pipeline_eligible(m))),
      29UL,
    )
  }
  if m.stream_reductions {
    m.jump(
      b.bit_and(accepted, descriptor_stage(reduction_stream_eligible(m))),
      29UL,
    )
  }
  if m.fused_swiglu {
    let fused = b.bit_and(accepted, fused_swiglu_op(m))
    m.jump(fused, 24UL)
    m.set("u_stream", fused, 1UL)
    m.set("u_lane", fused, 0UL)
  }
  if m.gemv_rows2 {
    gemv_two_rows_admit(m, accepted)
  }
  if m.logits_overlap {
    wb_admit(m, accepted)
  }
  let next = m.is_state(13UL)
  let more = b.less_than(
    b.add(b.zero_extend(m.v("pc"), 12), u(b, 12, 1UL)),
    m.v("limit"),
  )
  increment(m, "instructions", next, 1UL)
  increment(m, "pc", next, 1UL)
  m.set("fetch", next, 0UL)
  m.put("state", next, b.mux(more, u(b, 5, 1UL), u(b, 5, 15UL)))
  m.set("error", b.bit_and(next, b.bit_not(more)), 2UL)
}

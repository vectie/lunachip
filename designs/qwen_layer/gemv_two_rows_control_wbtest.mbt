///|
// A bounded control cut around the production G2R1 scheduler. FP32 arithmetic
// and scratch memories are independently checked in complete RTL replay.
test "G2R1 control issues each row column once and commits in order" {
  for negative in [false, true] {
    let b = @wire.ModuleBuilder::new("gemv_two_rows_control")
    let d = b.rising_edge(b.input("clock", @wire.clock()))
    let rs = b.input("reset", @wire.reset())
    let m : Machine = {
      b,
      d,
      rs,
      reset: b.synchronous_reset(rs, 0UL),
      regs: Map([]),
      next: Map([]),
      order: [],
      row_lanes: 64,
      lane_width: 10,
      fast_arithmetic: true,
      short_unary: true,
      bf16_weights: true,
      packed_weights: true,
      feedback: true,
      delivery: true,
      wide512: true,
      banked64: true,
      prefetch256: true,
      interleaved: true,
      stream_unary: true,
      fused_swiglu: true,
      staged_decode: true,
      staged_weight_geometry: true,
      pipeline_decode: true,
      pipeline_program_read: true,
      pipeline_pointer_check: true,
      pipeline_weight_fill: true,
      pipeline_matrix_ports: true,
      stream_reductions: true,
      paired_rows: true,
      full_rows: true,
      dual_read: true,
      indirect_bf16: true,
      bounded_add: true,
      deep_batch: true,
      strided_rows: true,
      group64_rows: true,
      stripe512: true,
      prefetch_row_blocks: true,
      staged_unary_inputs: true,
      staged_reduction_term: true,
      staged_scalar_add: true,
      staged_scalar_alignment: true,
      deep_fp32_add: true,
      short_reduction_feedback: false,
      lossless_e14: true,
      context16: true,
      contiguous_weights: true,
      subtile_weights: true,
      paired_e13: false,
      adaptive_weights: true,
      triple_vector: false,
      logits_overlap: false,
      dual_vector: false,
      adaptive_stream512: false,
      shared_load: false,
      gemv_rows2: true,
      descriptor_prefetch: false,
      eager_stripe_prefetch: true,
      compact_multiply_pack: true,
      lookahead_multiply_pack: false,
      staged_multiply_round: false,
      staged_multiply_product: true,
      incremental_row_address: true,
      registered_multiply_inputs: true,
      eager_weight_reads: true,
      ordered_array: true,
      pipelined_vectors: true,
      memory: GiB2,
    }
    let healthy = b.input("healthy", @wire.bits(1))
    let extra = b.input("extra_stage", @wire.bits(1))
    let n = b.zero_extend(b.input("rows", @wire.uint(4)), 32)
    let k = b.zero_extend(b.input("columns", @wire.uint(4)), 32)
    for
      (name, width) in [
        ("state", 5),
        ("opcode_5", 1),
        ("flags", 32),
        ("n", 32),
        ("k", 32),
        ("a", 32),
        ("b", 32),
        ("br", 32),
        ("bs", 32),
        ("ai", 32),
        ("bi", 32),
        ("brow", 32),
        ("di", 32),
        ("row", 32),
        ("i", 32),
      ] {
      ignore(m.reg(name, width))
    }
    gemv_two_rows_registers(m)
    let age = b.register_state_in(d, @wire.uint(8), reset=m.reset)
    b.connect_next(
      age,
      b.mux(
        b.less_than(age.value(), u(b, 8, 150UL)),
        b.add(age.value(), u(b, 8, 1UL)),
        age.value(),
      ),
    )
    let always = b.constant(@wire.bits(1), 1UL)
    m.set("opcode_5", always, 1UL)
    m.set("flags", always, 4UL)
    m.put("n", always, n)
    m.put("k", always, k)
    for (name, value) in [("a", 0UL), ("b", 128UL), ("br", 16UL), ("bs", 1UL)] {
      m.set(name, always, value)
    }
    let start = b.equal(age.value(), u(b, 8, 4UL))
    for name in ["i", "row", "ai"] {
      m.set(name, start, 0UL)
    }
    m.set("bi", start, 128UL)
    m.set("brow", start, 128UL)
    m.set("di", start, 1024UL)
    gemv_two_rows_admit(m, start)
    let write = m.is_state(8UL)
    let next_row = all(b, [
      write,
      b.less_than(b.add(m.v("row"), u(b, 32, 1UL)), n),
    ])
    for name in ["row", "di"] {
      increment(m, name, next_row, 1UL)
    }
    m.set("i", next_row, 0UL)
    m.set("ai", next_row, 0UL)
    for name in ["bi", "brow"] {
      m.put(name, next_row, b.add(m.v("brow"), u(b, 32, 16UL)))
    }
    let last = b.equal(b.add(m.v("i"), u(b, 32, 1UL)), k)
    let issue = gemv_two_rows_schedule(m, last)
    if negative {
      m.set("g2_lane", issue, 0UL)
    }
    fn delay(
      b : @wire.ModuleBuilder,
      m : Machine,
      x : @wire.Signal,
      n : Int32,
    ) -> @wire.Signal raise {
      let mut v = x
      for _ in 0..<n {
        v = b.register_in(m.d, v, reset=m.reset)
      }
      v
    }
    let live = either(b, [m.is_state(29UL), m.is_state(30UL), m.is_state(31UL)])
    fn retirement(x : @wire.Signal) -> @wire.Signal raise {
      b.mux(extra, delay(b, m, x, 8), delay(b, m, x, 7))
    }
    let retired = all(b, [live, healthy, retirement(issue)])
    let lane = retirement(m.v("g2_lane"))
    let done = all(b, [
      retired,
      retirement(last),
      b.bit_or(lane, b.bit_not(m.v("g2_has_second"))),
    ])
    m.jump(done, 8UL)
    m.jump(b.bit_not(healthy), 15UL)
    let issued = Array::makei(2, _ => {
      b.register_state_in(d, @wire.uint(32), reset=m.reset)
    })
    let returned = Array::makei(2, _ => {
      b.register_state_in(d, @wire.uint(32), reset=m.reset)
    })
    let committed = b.register_state_in(d, @wire.uint(32), reset=m.reset)
    b.connect_next(
      committed,
      b.mux(write, b.add(committed.value(), u(b, 32, 1UL)), committed.value()),
    )
    let group_end = all(b, [
      write,
      b.bit_or(
        bit(b, committed.value(), 0),
        b.equal(b.add(committed.value(), u(b, 32, 1UL)), n),
      ),
    ])
    for r in 0..<2 {
      let sel = b.equal(
        m.v("g2_lane"),
        b.constant(@wire.bits(1), r.to_uint64()),
      )
      let ret = b.equal(lane, b.constant(@wire.bits(1), r.to_uint64()))
      b.connect_next(
        issued[r],
        b.mux(
          group_end,
          u(b, 32, 0UL),
          b.mux(
            b.bit_and(issue, sel),
            b.add(issued[r].value(), u(b, 32, 1UL)),
            issued[r].value(),
          ),
        ),
      )
      b.connect_next(
        returned[r],
        b.mux(
          group_end,
          u(b, 32, 0UL),
          b.mux(
            b.bit_and(retired, ret),
            b.add(returned[r].value(), u(b, 32, 1UL)),
            returned[r].value(),
          ),
        ),
      )
    }
    let bad = b.register_state_in(d, @wire.bits(1), reset=m.reset)
    b.connect_next(bad, b.bit_or(bad.value(), b.bit_not(healthy)))
    fn implies(
      b : @wire.ModuleBuilder,
      p : @wire.Signal,
      q : @wire.Signal,
    ) -> @wire.Signal raise {
      b.bit_or(b.bit_not(p), q)
    }
    let which = m.v("g2_lane")
    let column = b.mux(which, issued[1].value(), issued[0].value())
    let props = [
      implies(
        b,
        issue,
        all(b, [
          b.less_than(column, k),
          b.equal(m.v("ai"), column),
          b.equal(
            m.v("bi"),
            b.add(
              u(b, 32, 128UL),
              b.add(
                b.shift_left(
                  b.add(
                    committed.value(),
                    b.reinterpret(b.zero_extend(which, 32), @wire.uint(32)),
                  ),
                  u(b, 3, 4UL),
                ),
                column,
              ),
            ),
          ),
          b.equal(
            which,
            b.bit_and(
              b.less_than(b.add(committed.value(), u(b, 32, 1UL)), n),
              b.less_than(issued[1].value(), issued[0].value()),
            ),
          ),
        ]),
      ),
      implies(
        b,
        b.bit_and(issue, delay(b, m, issue, 1)),
        b.not_equal(which, delay(b, m, which, 1)),
      ),
      implies(
        b,
        write,
        all(b, [
          b.less_than(committed.value(), n),
          b.equal(m.v("di"), b.add(u(b, 32, 1024UL), committed.value())),
          b.equal(
            b.mux(
              bit(b, committed.value(), 0),
              returned[1].value(),
              returned[0].value(),
            ),
            k,
          ),
        ]),
      ),
      implies(b, bad.value(), b.bit_not(b.bit_or(issue, write))),
      implies(
        b,
        all(b, [b.equal(age.value(), u(b, 8, 140UL)), b.bit_not(bad.value())]),
        all(b, [m.is_state(13UL), b.equal(committed.value(), n)]),
      ),
    ]
    for name in m.order {
      b.connect_next(m.regs[name], m.next[name])
      b.connect(b.output("debug_" + name, m.v(name).signal_type()), m.v(name))
    }
    b.connect(b.output("equivalent", @wire.bits(1)), all(b, props))
    let hw = b.finish()
    let emitted = @sv.emit_design(@ir.Design::single("g2r1-control/v1", hw))
    if @env.get_env_var("LUNACHIP_G2R1_PROOF_PRINT") == Some("1") {
      println(
        "G2R1-PROOF-BEGIN " + (if negative { "negative" } else { "positive" }),
      )
      println("G2R1-PROOF-TOP " + emitted.modules()[0].identifier())
      for e in emitted.manifest().mappings() {
        match e.kind() {
          InputPort | OutputPort =>
            println("G2R1-PORT " + e.source_name() + " " + e.identifier())
          _ => ()
        }
      }
      println("G2R1-SV-BEGIN")
      println(emitted.source())
      println("G2R1-SV-END")
      println("G2R1-PROOF-END")
    }
  }
}

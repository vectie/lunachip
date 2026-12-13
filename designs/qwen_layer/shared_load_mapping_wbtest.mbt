///|
// The proof uses the actual production RAM helpers at full depth. A symbolic
// tracked logical word records independent last-writer state in each context.
// Controller commit eligibility is an explicit input to this local contract;
// full-core reset/fault admission remains covered by the system replays.
test "SLD1 full-depth scratch mapping formal source" {
  for negative in [false, true] {
    let b = @wire.ModuleBuilder::new("shared_load_mapping")
    let d = b.rising_edge(b.input("clock", @wire.clock()))
    let rs = b.input("reset", @wire.reset())
    let reset = b.synchronous_reset(rs, 0UL)
    let m : Machine = {
      b,
      d,
      rs,
      reset,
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
      staged_decode: false,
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
      short_reduction_feedback: true,
      lossless_e14: true,
      context16: true,
      contiguous_weights: true,
      subtile_weights: true,
      paired_e13: true,
      adaptive_weights: true,
      triple_vector: false,
      logits_overlap: false,
      dual_vector: true,
      adaptive_stream512: true,
      shared_load: !negative,
      gemv_rows2: false,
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
    for
      (name, width) in [
        ("state", 5),
        ("op", 32),
        ("flags", 32),
        ("reserved15", 32),
        ("p_write", 10),
      ] {
      ignore(m.reg(name, width))
      b.connect_next(m.regs[name], b.input(name, m.v(name).signal_type()))
    }
    let read = b.input("read_enable", @wire.bits(1))
    let write = b.bit_and(
      b.input("write_enable", @wire.bits(1)),
      b.bit_not(b.reset_asserted(rs)),
    )
    let ra = b.input("read_address", @wire.uint(15))
    let wa = b.input("write_address", @wire.uint(15))
    let data = b.input("write_data", @wire.uint(32))
    let tracked = b.input("tracked", @wire.uint(15))
    // Independent ABI definition, without calling the DUT selection helpers.
    let host = either(b, [
      b.equal(m.v("state"), u(b, 5, 0UL)),
      b.equal(m.v("state"), u(b, 5, 14UL)),
      b.equal(m.v("state"), u(b, 5, 15UL)),
    ])
    let pair = all(b, [
      b.equal(m.v("op"), u(b, 32, 4UL)),
      b.equal(m.v("flags"), u(b, 32, 9UL)),
    ])
    let wctx = b.mux(
      host,
      b.constant(@wire.bits(1), 0UL),
      b.mux(pair, bit(b, m.v("p_write"), 6), bit(b, m.v("reserved15"), 0)),
    )
    let broadcast = all(b, [
      b.equal(m.v("state"), u(b, 5, 8UL)),
      b.equal(m.v("op"), u(b, 32, 14UL)),
      b.equal(m.v("flags"), u(b, 32, 3UL)),
    ])
    let values = []
    let known = []
    for c in 0..<2 {
      let value = b.register_state_in(d, @wire.uint(32), reset~)
      let valid = b.register_state_in(d, @wire.bits(1), reset~)
      let commit = all(b, [
        write,
        b.equal(wa, tracked),
        b.bit_or(
          broadcast,
          b.equal(wctx, b.constant(@wire.bits(1), c.to_uint64())),
        ),
      ])
      b.connect_next(value, b.mux(commit, data, value.value()))
      b.connect_next(valid, b.bit_or(commit, valid.value()))
      values.push(value.value())
      known.push(valid.value())
      b.connect(
        b.output("tracked_value" + c.to_string(), @wire.uint(32)),
        value.value(),
      )
      b.connect(
        b.output("tracked_known" + c.to_string(), @wire.bits(1)),
        valid.value(),
      )
    }
    let props = []
    for complementary in [false, true] {
      let storage = split_context_scratch(
        m,
        if complementary {
          "mirror"
        } else {
          "primary"
        },
        ra,
        read,
        complementary~,
      )
      split_context_scratch_write(
        m,
        storage,
        wa,
        data,
        write,
        complementary~,
        vector=None,
      )
      let rctx = b.mux(
        host,
        b.constant(@wire.bits(1), 0UL),
        b.mux(
          pair,
          b.constant(@wire.bits(1), if complementary { 1UL } else { 0UL }),
          bit(b, m.v("reserved15"), 0),
        ),
      )
      let expected = b.register_state_in(d, @wire.uint(32), reset~)
      let valid = b.register_state_in(d, @wire.bits(1), reset~)
      b.connect_next(
        expected,
        b.mux(read, b.mux(rctx, values[1], values[0]), expected.value()),
      )
      b.connect_next(
        valid,
        b.mux(
          read,
          b.bit_and(b.equal(ra, tracked), b.mux(rctx, known[1], known[0])),
          valid.value(),
        ),
      )
      props.push(
        b.bit_or(
          b.bit_not(valid.value()),
          b.equal(storage.word, expected.value()),
        ),
      )
    }
    b.connect(b.output("equivalent", @wire.bits(1)), all(b, props))
    let hw = b.finish()
    let emitted = @sv.emit_design(@ir.Design::single("sld1-mapping/v1", hw))
    if @env.get_env_var("LUNACHIP_SLD1_PROOF_PRINT") == Some("1") {
      println(
        "SLD1-PROOF-BEGIN " + (if negative { "negative" } else { "positive" }),
      )
      println("SLD1-PROOF-TOP " + emitted.modules()[0].identifier())
      for entry in emitted.manifest().mappings() {
        match entry.kind() {
          InputPort | OutputPort =>
            println(
              "SLD1-PORT " + entry.source_name() + " " + entry.identifier(),
            )
          Memory =>
            println(
              "SLD1-MEMORY " + entry.source_name() + " " + entry.identifier(),
            )
          _ => ()
        }
      }
      println("SLD1-SV-BEGIN")
      println(emitted.source())
      println("SLD1-SV-END")
      println("SLD1-PROOF-END")
    }
  }
}

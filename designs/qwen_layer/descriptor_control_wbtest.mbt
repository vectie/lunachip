///|
// A cut around the production DPF1 helpers, not a whole-core proof. Seed ports
// permit arbitrary old state; the formal task leaves every initial register
// unconstrained and proves the combinational transition contract for all bits.
test "DPF1 control cone preserves ownership admission and adoption" {
  let b = @wire.ModuleBuilder::new("descriptor_control_proof")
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
    gemv_rows2: false,
    descriptor_prefetch: true,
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
  descriptor_prefetch_registers(m)
  for
    (name, width) in [
      ("state", 5),
      ("opcode_4", 1),
      ("n", 32),
      ("k", 32),
      ("ddr", 32),
      ("flags", 32),
      ("pc", 11),
      ("limit", 12),
      ("reserved11", 32),
      ("reserved12", 32),
      ("reserved13", 32),
      ("reserved14", 32),
      ("reserved15", 32),
      ("o_active", 1),
      ("o_bank", 1),
      ("o_state", 2),
      ("weight_full0", 1),
      ("weight_full1", 1),
      ("p_lane", 10),
      ("p_address", 32),
      ("prefetch_stripe_base", 32),
      ("prefetch_group_base", 32),
      ("prefetch_row", 32),
      ("prefetch_chunk", 32),
    ] {
    ignore(m.reg(name, width))
  }
  let fast = b.input("fast", @wire.bits(1))
  let filled = b.input("filled", @wire.bits(1))
  let released = b.input("released", @wire.bits(1))
  let live = b.input("live", @wire.bits(1))
  let zero = b.constant(@wire.bits(1), 0UL)
  let one = b.constant(@wire.bits(1), 1UL)
  let properties : Array[@wire.Signal] = []
  fn implies(
    b : @wire.ModuleBuilder,
    a : @wire.Signal,
    c : @wire.Signal,
  ) -> @wire.Signal raise {
    b.bit_or(b.bit_not(a), c)
  }
  let admitted = descriptor_hint_valid(m)
  let addr = b.zero_extend(m.v("reserved12"), 33)
  properties.push(
    implies(
      b,
      admitted,
      all(b, [
        b.less_equal(addr, u(b, 33, 0x7fe80000UL)),
        b.equal(field(b, m.v("reserved12"), 10, 0), u(b, 11, 0UL)),
        b.less_than(
          b.zero_extend(m.v("pc"), 12),
          b.sub(m.v("limit"), u(b, 12, 1UL)),
        ),
        b.greater_equal(m.v("limit"), u(b, 12, 2UL)),
      ]),
    ),
  )
  let match_target = descriptor_target_matches(m)
  properties.push(
    implies(
      b,
      all(b, [m.v("dp_valid"), b.bit_not(match_target)]),
      b.bit_not(descriptor_tail_valid(m)),
    ),
  )
  for
    (name, shadow) in [
      ("n", "dp_rows"),
      ("k", "dp_columns"),
      ("ddr", "dp_address"),
    ] {
    properties.push(
      b.equal(
        descriptor_fill_field(m, name),
        b.mux(m.v("dp_valid"), m.v(shadow), m.v(name)),
      ),
    )
  }
  let fresh = descriptor_prefetch_adopt(m, fast)
  let hit = b.bit_and(fast, m.v("dp_valid"))
  properties.push(b.equal(fresh, b.bit_and(fast, b.bit_not(m.v("dp_valid")))))
  properties.push(
    b.equal(m.next["o_active"], b.mux(hit, m.v("dp_bank"), m.v("o_active"))),
  )
  properties.push(
    b.equal(m.next["dp_valid"], b.mux(hit, zero, m.v("dp_valid"))),
  )
  // Adoption cannot clear or reinitialize an in-flight fill or ready bank.
  for
    name in [
      "o_bank", "o_state", "p_lane", "p_address", "prefetch_row", "prefetch_chunk",
      "weight_full0", "weight_full1",
    ] {
    properties.push(b.equal(m.next[name], m.v(name)))
  }
  let more_columns = b.less_than(
    b.add(m.v("prefetch_chunk"), u(b, 32, 256UL)),
    descriptor_fill_field(m, "k"),
  )
  let more_rows = b.less_than(
    b.add(m.v("prefetch_row"), u(b, 32, 1024UL)),
    descriptor_fill_field(m, "n"),
  )
  let cross = all(b, [
    filled,
    b.bit_not(more_columns),
    b.bit_not(more_rows),
    m.v("dp_hint"),
    b.bit_not(m.v("dp_valid")),
  ])
  eager_stripe_loader(
    m,
    filled,
    released,
    live,
    u(b, 32, 1024UL),
    b.shift_left(descriptor_fill_field(m, "k"), u(b, 4, 11UL)),
  )
  properties.push(
    implies(
      b,
      cross,
      all(b, [
        m.next["dp_valid"],
        b.bit_not(m.next["dp_filled"]),
        b.bit_not(m.next["dp_hint"]),
        b.equal(m.next["dp_pc"], b.add(m.v("pc"), u(b, 11, 1UL))),
        b.equal(m.next["dp_bank"], b.bit_not(m.v("o_bank"))),
        b.equal(m.next["dp_bank"], m.next["o_bank"]),
        b.equal(m.next["dp_address"], m.v("dp_hint_address")),
        b.equal(m.next["p_address"], m.v("dp_hint_address")),
        b.equal(m.next["prefetch_chunk"], u(b, 32, 0UL)),
        b.equal(m.next["prefetch_row"], u(b, 32, 0UL)),
      ]),
    ),
  )
  properties.push(
    implies(b, b.bit_and(filled, m.v("dp_valid")), m.next["dp_filled"]),
  )
  properties.push(
    implies(
      b,
      all(b, [
        m.v("dp_valid"),
        m.v("dp_filled"),
        b.bit_not(filled),
        b.equal(m.v("o_state"), u(b, 2, 3UL)),
      ]),
      b.equal(m.next["o_state"], u(b, 2, 3UL)),
    ),
  )
  for bank in 0..<2 {
    let name = "weight_full" + bank.to_string()
    let owned = b.equal(
      m.v("o_bank"),
      b.constant(@wire.bits(1), bank.to_uint64()),
    )
    let active = b.equal(
      m.v("o_active"),
      b.constant(@wire.bits(1), bank.to_uint64()),
    )
    properties.push(
      b.equal(
        m.next[name],
        b.mux(
          b.bit_and(filled, owned),
          one,
          b.mux(b.bit_and(released, active), zero, m.v(name)),
        ),
      ),
    )
  }
  b.connect(b.output("equivalent", @wire.bits(1)), all(b, properties))
  let seed = b.input("seed", @wire.bits(1))
  for name in m.order {
    b.connect(b.output("old_" + name, m.v(name).signal_type()), m.v(name))
    b.connect(
      b.output("next_" + name, m.next[name].signal_type()),
      m.next[name],
    )
    m.next[name] = b.mux(
      seed,
      b.input("in_" + name, m.v(name).signal_type()),
      m.next[name],
    )
  }
  m.commit()
  let hardware = b.finish()
  let replay = descriptor_control_replay(hardware)
  let sim = replay.sim
  for node in hardware.nodes() {
    if node.kind() is Input(name) {
      replay.put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  replay.put("reset", 1, 1UL)
  replay.edge()
  replay.put("reset", 1, 0UL)
  for n in 0..<128 {
    replay.put("seed", 1, 1UL)
    for name in m.order {
      let width = m.v(name).signal_type().width().bits()
      let value = (
          n.to_uint64() * 104729UL + name.length().to_uint64() * 65537UL
        ) &
        ((1UL << width) - 1UL)
      replay.put("in_" + name, width, value)
    }
    replay.edge()
    for i, name in ["fast", "filled", "released", "live"] {
      replay.put(name, 1, ((n >> i) & 1).to_uint64())
    }
    replay.sample(n)
    assert_eq(sim.output("equivalent").value_bits(), 1UL)
  }
  if @env.get_env_var("LUNACHIP_DPF_CONTROL_PRINT") == Some("1") {
    let emitted = replay.emitted
    println("DPF-CONTROL-PROOF-TOP " + emitted.modules()[0].identifier())
    for entry in emitted.manifest().mappings() {
      if entry.kind() is OutputPort && entry.source_name() == "equivalent" {
        println("DPF-CONTROL-PROOF-PORT " + entry.identifier())
      }
    }
    println("DPF-CONTROL-SV-BEGIN")
    println(emitted.source())
    println("DPF-CONTROL-SV-END")
    println("DPF-CONTROL-TB-BEGIN")
    println(replay.bench())
    println("DPF-CONTROL-TB-END")
  }
}

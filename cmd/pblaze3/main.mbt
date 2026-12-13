///|
fn save(root : String, name : String, text : String) -> Unit raise {
  @fs.write_string_to_file(root + "/" + name, text)
}

///|
fn export_target(
  root : String,
  streaming~ : Bool = false,
  profile~ : Bool = false,
  vectors~ : Bool = false,
  wide512~ : Bool = false,
  rows64~ : Bool = false,
  banked64~ : Bool = false,
  prefetch256~ : Bool = false,
  scalar_lines~ : Bool = false,
  store_bursts~ : Bool = false,
  chain~ : Bool = false,
  program_bursts~ : Bool = false,
  stream_unary~ : Bool = false,
  staged_decode~ : Bool = false,
  stream_reductions~ : Bool = false,
  paired_rows~ : Bool = false,
  full_rows~ : Bool = false,
  dual_read~ : Bool = false,
  indirect_bf16~ : Bool = false,
  bounded_add~ : Bool = false,
  deep_batch~ : Bool = false,
  strided_rows~ : Bool = false,
  ordered_array~ : Bool = false,
  staged_fill~ : Bool = false,
  staged_add_inputs~ : Bool = false,
  group64_rows~ : Bool = false,
  stripe512~ : Bool = false,
  prefetch_row_blocks~ : Bool = false,
  staged_unary_inputs~ : Bool = false,
  staged_reduction_term~ : Bool = false,
  staged_scalar_add~ : Bool = false,
  staged_scalar_alignment~ : Bool = false,
  deep_fp32_add~ : Bool = false,
  registered_payload~ : Bool = false,
  staged_response_last~ : Bool = false,
  staged_broadcast~ : Bool = false,
  compact_multiply_pack~ : Bool = false,
  staged_multiply_product~ : Bool = false,
  incremental_row_address~ : Bool = false,
  registered_multiply_inputs~ : Bool = false,
  staged_issue~ : Bool = false,
  full_mac_product~ : Bool = false,
  eager_weight_reads~ : Bool = false,
  state_scratch_mux~ : Bool = false,
  direct_reduction_writeback~ : Bool = false,
  fused_swiglu~ : Bool = false,
  short_reduction_feedback~ : Bool = false,
  lossless_e14~ : Bool = false,
  context16~ : Bool = false,
  contiguous_weights~ : Bool = false,
  subtile_weights~ : Bool = false,
  paired_e13~ : Bool = false,
  adaptive_weights~ : Bool = false,
  metadata_prefetch~ : Bool = false,
  descriptor_prefetch~ : Bool = false,
  dual_vector~ : Bool = false,
  triple_vector~ : Bool = false,
  local_transport~ : Bool = false,
  logits_overlap~ : Bool = false,
  adaptive_stream512~ : Bool = false,
  shared_load~ : Bool = false,
  gemv_rows2~ : Bool = false,
  program_fetch4~ : Bool = false,
  eager_stripe_prefetch~ : Bool = false,
  pipeline_scheduler_memory~ : Bool = false,
  expanded_command_credit~ : Bool = false,
  vector4~ : Bool = false,
  row_write4~ : Bool = false,
  store_observer~ : Bool = false,
  pipeline_argmax~ : Bool = false,
) -> Unit raise {
  guard !@fs.path_exists(root) else { fail("fresh output directory required") }
  // Memory/descriptor cuts are independent of the scalar arithmetic profile.
  // In particular E142 retains its two-edge ordered FP32 feedback recurrence.
  let memory_ports = pipeline_argmax || pipeline_scheduler_memory
  let core = if vectors {
    @fp.interleaved_layer_machine(
      memory=GiB2,
      pipelined_vectors=true,
      wide512~,
      rows64~,
      banked64~,
      prefetch256~,
      scalar_lines~,
      store_bursts~,
      stream_unary~,
      staged_decode~,
      staged_weight_geometry=memory_ports,
      pipeline_decode=memory_ports,
      pipeline_pointer_check=memory_ports,
      pipeline_program_read=memory_ports,
      program_fetch4~,
      pipeline_weight_fill=memory_ports,
      pipeline_matrix_ports=memory_ports,
      stream_reductions~,
      paired_rows~,
      full_rows~,
      dual_read~,
      indirect_bf16~,
      bounded_add~,
      deep_batch~,
      strided_rows~,
      ordered_array~,
      staged_add_inputs~,
      group64_rows~,
      stripe512~,
      prefetch_row_blocks~,
      staged_unary_inputs~,
      staged_reduction_term~,
      staged_scalar_add~,
      staged_scalar_alignment~,
      deep_fp32_add~,
      compact_multiply_pack~,
      lookahead_multiply_pack=memory_ports,
      staged_multiply_round=pipeline_argmax,
      staged_multiply_product~,
      incremental_row_address~,
      registered_multiply_inputs~,
      eager_weight_reads~,
      state_scratch_mux~,
      direct_reduction_writeback~,
      fused_swiglu~,
      short_reduction_feedback~,
      lossless_e14~,
      context16~,
      contiguous_weights~,
      subtile_weights~,
      paired_e13~,
      adaptive_weights~,
      descriptor_prefetch~,
      dual_vector~,
      triple_vector~,
      logits_overlap~,
      adaptive_stream512~,
      shared_load~,
      gemv_rows2~,
      eager_stripe_prefetch~,
      vector4~,
      row_write4~,
      store_observer~,
    )
  } else {
    @fp.feedback_layer_machine(delivery=true, memory=GiB2)
  }
  let control = @target.controller(
    metadata_prefetch~,
    descriptor_prefetch~,
    dual_vector~,
    triple_vector~,
    logits_overlap~,
    adaptive_stream512~,
    shared_load~,
    gemv_rows2~,
    pipeline_argmax=memory_ports,
    store_observer~,
    pipeline_commands=memory_ports,
    pipeline_host_admission=memory_ports,
    pipeline_core_returns=memory_ports,
    pipeline_csr_reads=memory_ports,
    pipeline_memory_requests=memory_ports,
    pipeline_chain_statistics=memory_ports,
    lossless_e14~,
    context16~,
    contiguous_weights~,
    subtile_weights~,
    paired_e13~,
    adaptive_weights~,
    fused_swiglu~,
    group64_rows~,
    stripe512~,
    prefetch_row_blocks~,
    deep_batch~,
    strided_rows~,
    indirect_bf16~,
    stream_unary~,
    chain~,
    program_bursts~,
    profile~,
    wide512~,
    wide1024=prefetch256,
    scalar_lines~,
    store_bursts~,
  )
  let bridge = @axi.bridge(
    logits_overlap~,
    metadata_prefetch~,
    paired_e13~,
    adaptive_weights~,
    contiguous_weights~,
    compact_extent=memory_ports,
    capture_stream_header=memory_ports,
    lossless_e14~,
    staged_response_last~,
    group64_rows~,
    stripe512~,
    prefetch_row_blocks~,
    staged_fill~,
    deep_batch~,
    strided_rows~,
    streaming~,
    wide512~,
    wide1024=prefetch256,
    store_bursts~,
  )
  @fs.create_dir(root)
  let names : Array[String] = []
  let emitted = [
    (core, "core", "pblaze3-qwen-layer/v1"),
    (control, "controller", "pblaze3-layer-control/v1"),
    (bridge, "bridge", "pblaze3-axi-memory/v1"),
  ].map(item => {
    let (hw, name, semantic) = item
    let design = @ir.Design::single(semantic, hw)
    save(root, name + ".lcir", @codec.serialize(design))
    let e = @sv.emit_design(design) catch {
      UnreachableNode(module_name~, node~) =>
        fail("unreachable node \{node} in \{module_name}")
      e => raise e
    }
    save(root, name + "-ordinary.sv", e.source())
    save(
      root,
      name + ".sv",
      if name == "core" {
        memory_style(normalize(optimized(e.source())))
      } else {
        normalize(optimized(e.source()))
      },
    )
    save(root, name + ".names", e.manifest().to_canonical_text())
    for suffix in [".lcir", "-ordinary.sv", ".sv", ".names"] {
      names.push(name + suffix)
    }
    e
  })
  if ordered_array {
    let design = if triple_vector {
      @ir.Design::single("qwen-triple-bf16-mac/v1", @fp.triple_bf16_mac_lane())
    } else {
      @ir.Design::single(
        "qwen-ordered-bf16-mac/v1",
        @fp.ordered_bf16_mac_lane(full_product=full_mac_product),
      )
    }
    let lane = @sv.emit_design(design)
    let array = @system.ordered_array_rtl(
      lane,
      normalize(optimized(lane.source())),
      staged_broadcast~,
      local_reset=local_transport,
    )
    save(root, "ordered-array.sv", array)
    save(root, "ordered-lane.lcir", @codec.serialize(design))
    names.push("ordered-array.sv")
    names.push("ordered-lane.lcir")
    let clock_bridge = if dual_vector {
      let issue_design = if triple_vector {
        @ir.Design::single(
          "qwen-triple-vector-issue/v1",
          @fp.triple_vector_issue(),
        )
      } else {
        @ir.Design::single(
          "qwen-paired-vector-issue-fallback/v1",
          @fp.paired_vector_issue(single_vector_fallback=true),
        )
      }
      let issue = @sv.emit_design(issue_design)
      let issue_file = if triple_vector {
        "triple-issue.lcir"
      } else {
        "paired-issue.lcir"
      }
      save(root, issue_file, @codec.serialize(issue_design))
      names.push(issue_file)
      @system.paired_clock_bridge_rtl(
        issue,
        normalize(optimized(issue.source())),
        triple_vector~,
        local_transport~,
        staged_broadcast~,
      )
    } else {
      @system.ordered_clock_bridge_rtl(
        registered_payload~,
        staged_broadcast~,
        staged_issue~,
        free_running_ingress=pipeline_argmax,
        block_results=pipeline_argmax,
        context16~,
        expanded_command_credit~,
      )
    }
    let scalar = @fs.read_file_to_string(root + "/core.sv")
    save(root, "core.sv", scalar + "\n" + array + "\n" + clock_bridge + "\n")
  }
  save(
    root,
    "pblaze3_layer_system.sv",
    @system.wrapper(core, emitted[0], control, emitted[1], bridge, emitted[2]),
  )
  names.push("pblaze3_layer_system.sv")
  let sources = [
    "core.sv", "controller.sv", "bridge.sv", "pblaze3_layer_system.sv",
  ]
  let job : Json = {
    "schema": "pblaze3-digital-export/v1",
    "top": "pblaze3_layer_system",
    "part": "xc7k325tffg900-2",
    "memory_bytes": "2147483648",
    "profile": "provisional-8x256MiB",
    "accelerator_axi_data_bits": if prefetch256 {
      1024
    } else if wide512 {
      512
    } else if streaming {
      256
    } else {
      128
    },
    "core_period_ns": "30.000",
    "axi_lite_base": "0x40000000",
    "axi_lite_bytes": 1048576,
    "control_abi": "0x00010001",
    "accepted_launch_sequence_offset": "0x38",
    "sources": sources.map(name => {
      "path": name,
      "sha256": @v.sha256_hex(@fs.read_file_to_string(root + "/" + name)),
    }),
    "evidence": {
      "elaborated": true,
      "synthesized": false,
      "routed": false,
      "board_tested": false,
    },
  }
  if vectors && job is Object(fields) {
    if fused_swiglu {
      fields["fused_swiglu"] = true
      fields["fused_swiglu_capability"] = "SWG1"
    }
    if state_scratch_mux {
      fields["state_owned_scratch_write_selection"] = true
      fields["scratch_write_latency_unchanged"] = true
    }
    if eager_weight_reads {
      fields["eager_ordered_weight_reads"] = true
      fields["ordered_weight_read_edges"] = 1
      fields["ordered_weight_payload_valid_only"] = true
    }
    if full_mac_product {
      fields["ordered_full_significand_product"] = true
      fields["ordered_significand_edges"] = 13
    }
    if staged_decode {
      fields["staged_descriptor_validation"] = true
    }
    if stream_reductions {
      fields["stream_ordered_reductions"] = true
    }
    if paired_rows {
      fields["matrix_accumulator_rows"] = if ordered_array { 512 } else { 128 }
    }
    if full_rows && !ordered_array {
      fields["contiguous_weight_row_columns"] = 1024
    }
    if dual_read {
      fields["scratch_operand_read_ports"] = 2
    }
    if vector4 {
      fields["elementwise_lanes"] = 4
      fields["scratch_banks_per_operand"] = 4
      fields["scratch_bank_words"] = 8192
      fields["aligned_vector_words"] = 4
      fields["ordered_reduction_unchanged"] = true
    }
    if row_write4 {
      fields["row_write4"] = true
      fields["matrix_write_lanes"] = 4
      fields["matrix_unaligned_scalar_fallback"] = true
    }
    if store_observer {
      fields["store_observer"] = true
      fields["store_observer_contract"] = "provisional-fill-rollback-on-failed-write/v1"
      fields["store_replay_words_per_burst"] = 0
      fields["parallel_reduction_normalize"] = true
      fields["reduction_normalize_contract"] = "parallel-distance-exact-27-plus-9/v1"
    }
    if program_fetch4 {
      fields["program_fetch4"] = true
      fields["program_fetch_words"] = 4
      fields["program_fetch_edges_per_descriptor"] = 13
      fields["program_fetch_final_settle_edges"] = 1
    }
    if strided_rows && !ordered_array {
      fields["strided_weight_rows"] = true
    }
    if deep_batch && !ordered_array {
      fields["contiguous_weight_group_bytes"] = 32768
    }
    if bounded_add {
      fields["bounded_adder_pipeline"] = true
    }
    if indirect_bf16 {
      fields["indirect_bf16_load"] = true
    }
    if stream_unary {
      fields["stream_unary_min_elements"] = 64
    }
    if program_bursts {
      fields["resident_program_burst_bytes"] = 512
    }
    if chain {
      fields["resident_chain_max_descriptors"] = 65535
    }
    if group64_rows {
      fields["strided_weight_group_rows"] = 64
      fields["strided_weight_group_bytes"] = 32768
    }
    if stripe512 {
      fields["aligned_weight_group_rows"] = 32
      fields["aligned_weight_burst_bytes"] = 1024
    }
    if prefetch_row_blocks {
      fields["aligned_full_stripe_group_rows"] = 512
      fields["aligned_full_stripe_max_outstanding_bursts"] = 16
    }
    if staged_add_inputs {
      fields["vector_add_input_stage"] = true
    }
    if staged_unary_inputs {
      fields["shared_unary_add_input_stage"] = true
    }
    if direct_reduction_writeback {
      fields["reduction_writeback_from_accumulator"] = true
    }
    if staged_scalar_add {
      fields["registered_scalar_add_normalization"] = true
    }
    if staged_scalar_alignment {
      fields["registered_scalar_add_alignment"] = true
    }
    if deep_fp32_add {
      fields["deep_fp32_add"] = true
      fields["ordered_reduction_issue_interval"] = 4
      fields["shared_unary_context_interval"] = 6
    }
    if registered_payload {
      fields["ordered_payload_read_edges"] = 2
    }
    if staged_response_last {
      fields["predicted_response_last"] = true
    }
    if staged_broadcast {
      fields["ordered_broadcast_edges"] = 1
      fields["ordered_activation_groups"] = 8
    }
    if compact_multiply_pack {
      fields["compact_multiply_pack"] = true
    }
    if staged_multiply_product {
      fields["scheduler_multiply_edges"] = 4
      fields["scheduler_scalar_execute_phase"] = 5
      fields["scheduler_reduction_retire_edges"] = 8
    }
    if incremental_row_address {
      fields["incremental_row_address"] = true
      fields["descriptor_group_stride_edges"] = 2
    }
    if registered_multiply_inputs {
      fields["scheduler_multiply_input_edges"] = 1
      fields["scheduler_multiply_edges"] = 5
      fields["scheduler_scalar_execute_phase"] = 6
      fields["scheduler_reduction_retire_edges"] = 9
    }
    if short_reduction_feedback {
      fields["short_reduction_feedback"] = true
      fields["short_reduction_speculative_alignment"] = true
      fields["short_reduction_exponent_lookahead"] = true
      fields["ordered_reduction_issue_interval"] = 2
      fields["scheduler_reduction_retire_edges"] = 7
    }
    if pipeline_scheduler_memory {
      fields["pipeline_scheduler_memory"] = true
      fields["pipeline_scheduler_controller"] = true
      fields["lookahead_multiply_pack"] = true
      fields["parallel_product_normalization"] = true
      fields["product_normalization_extra_edges"] = 0
      fields["multiply_round_extra_edges"] = 0
      fields["compact_request_extent"] = true
      fields["parallel_request_bounds"] = true
      fields["request_bounds_extra_edges"] = 0
      fields["capture_stream_header"] = true
      fields["stream_header_authorization_extra_edges"] = 0
      fields["pipeline_argmax"] = true
      fields["argmax_commit_pipeline_edges"] = 2
      fields["argmax_issue_interval"] = 1
      fields["argmax_completion_drains_pipeline"] = true
      fields["pipeline_core_commands"] = true
      fields["core_command_extra_edges"] = 1
      fields["pipeline_host_admission"] = true
      fields["host_write_admission_extra_edges"] = 1
      fields["pipeline_core_returns"] = true
      fields["core_return_extra_edges"] = 1
      fields["pipeline_csr_reads"] = true
      fields["csr_read_extra_edges"] = 2
      fields["pipeline_memory_requests"] = true
      fields["core_request_capture_extra_edges"] = 1
      fields["bridge_request_prepare_extra_edges"] = 1
      fields["store_fill_packet_extra_edges"] = 1
      fields["store_fill_packet_issue_interval"] = 1
      fields["pipeline_chain_statistics"] = true
      fields["chain_statistics_extra_edges"] = 1
      fields["chain_counter_carry_select"] = true
      fields["chain_elapsed_includes_statistics_drain"] = true
      fields["loader_counter_private_clear"] = true
      fields["loader_counter_visible_extra_edges"] = 0
      fields["unissued_request_authorization_factored"] = true
      fields["staged_weight_geometry"] = true
      fields["pipeline_decode"] = true
      fields["prefetched_descriptor_route"] = true
      fields["prefetched_descriptor_bounds"] = true
      fields["descriptor_bounds_extra_admission_edges"] = 0
      fields["descriptor_route_extra_edges"] = 0
      fields["descriptor_admission_extra_edges"] = 1
      fields["pipeline_pointer_check"] = true
      fields["pointer_check_extra_edges"] = 1
      fields["pipeline_program_read"] = true
      fields["program_fetch_extra_edges_per_descriptor"] = 16
      fields["pipeline_weight_fill"] = true
      fields["weight_fill_extra_edges"] = 2
      fields["weight_ready_extra_edges"] = 1
      fields["weight_fill_issue_interval"] = 1
      fields["pipeline_matrix_ports"] = true
      fields["matrix_issue_extra_edges"] = 2
      fields["matrix_bank_output_extra_edges"] = 1
      fields["matrix_result_prime_extra_edges"] = 1
      fields["matrix_result_write_interval"] = 1
    }
    if pipeline_argmax {
      fields["lookahead_multiply_pack"] = true
      fields["staged_multiply_round"] = true
      fields["parallel_product_normalization"] = true
      fields["prepared_multiply_significands"] = true
      fields["retimed_multiply_exponent"] = true
      fields["multiply_exponent_sideband_edges"] = 3
      fields["product_sum_coarse_normalization"] = true
      fields["product_normalization_extra_edges"] = 0
      fields["matrix_result_capture_extra_edges"] = 1
      fields["matrix_result_capture_issue_interval"] = 1
      fields["multiply_round_extra_edges"] = 1
      fields["scheduler_multiply_edges"] = 6
      fields["scheduler_scalar_execute_phase"] = 7
      fields["scheduler_reduction_retire_edges"] = 10
      fields["shared_unary_context_interval"] = 7
      fields["pipeline_argmax"] = true
      fields["speculative_add_alignment"] = true
      fields["loader_counter_private_clear"] = true
      fields["loader_counter_visible_extra_edges"] = 0
      fields["matrix_ingress_free_running_payload"] = true
      fields["pipeline_pointer_check"] = true
      fields["pointer_check_extra_edges"] = 1
      fields["pipeline_program_read"] = true
      fields["program_fetch_extra_edges_per_descriptor"] = 16
      fields["matrix_result_fifo_storage"] = "block"
      fields["pipeline_core_commands"] = true
      fields["pipeline_host_admission"] = true
      fields["pipeline_core_returns"] = true
      fields["core_return_extra_edges"] = 1
      fields["pipeline_csr_reads"] = true
      fields["csr_read_extra_edges"] = 2
      fields["pipeline_memory_requests"] = true
      fields["store_fill_packet_extra_edges"] = 1
      fields["store_fill_packet_issue_interval"] = 1
      fields["compact_request_extent"] = true
      fields["parallel_request_bounds"] = true
      fields["request_bounds_extra_edges"] = 0
      fields["capture_stream_header"] = true
      fields["stream_header_authorization_extra_edges"] = 0
      fields["staged_matrix_row_geometry"] = true
      fields["argmax_private_feedback_clear_removed"] = true
      fields["unissued_request_authorization_factored"] = true
      fields["pipeline_chain_statistics"] = true
      fields["chain_statistics_extra_edges"] = 1
      fields["chain_counter_carry_select"] = true
      fields["chain_elapsed_includes_statistics_drain"] = true
      fields["core_request_capture_extra_edges"] = 1
      fields["bridge_request_prepare_extra_edges"] = 1
      fields["host_write_admission_extra_edges"] = 1
      fields["core_command_extra_edges"] = 1
      fields["staged_weight_geometry"] = true
      fields["pipeline_decode"] = true
      fields["prefetched_descriptor_route"] = true
      fields["prefetched_descriptor_bounds"] = true
      fields["descriptor_bounds_extra_admission_edges"] = 0
      fields["descriptor_route_extra_edges"] = 0
      fields["pipeline_weight_fill"] = true
      fields["weight_fill_extra_edges"] = 2
      fields["weight_ready_extra_edges"] = 1
      fields["weight_fill_issue_interval"] = 1
      fields["pipeline_matrix_ports"] = true
      fields["matrix_issue_extra_edges"] = 2
      fields["matrix_bank_output_extra_edges"] = 1
      fields["matrix_result_prime_extra_edges"] = 1
      fields["matrix_result_write_interval"] = 1
      fields["descriptor_admission_extra_edges"] = 1
      fields["argmax_commit_pipeline_edges"] = 2
      fields["argmax_issue_interval"] = 1
      fields["argmax_completion_drains_pipeline"] = true
    }
    if staged_issue {
      fields["ordered_issue_edges"] = 1
    }
    if lossless_e14 {
      fields["lossless_e14"] = true
      fields["weight_memory_encoding"] = if dual_vector {
        "adaptive-12-13-14-dual-vector-row512-k256-subtile64/v1"
      } else if adaptive_weights {
        "adaptive-12-13-14-context16-k256-subtile64/v1"
      } else if paired_e13 {
        "e13-e14-context16-k256-subtile64/v1"
      } else if subtile_weights {
        "e14-context16-k256-subtile64/v1"
      } else if contiguous_weights {
        "e14-context16-k256-contiguous/v1"
      } else if context16 {
        "e14-context16-k256-pair-half/v1"
      } else {
        "e14-80-143-slot1024/v1"
      }
      fields["weight_slot_payload_bytes"] = 896
      fields["context16"] = Json(context16)
      if contiguous_weights {
        fields["contiguous_weights"] = true
        fields["matrix_weight_slot_pitch_bytes"] = 1024
        fields["matrix_descriptor_flags"] = if subtile_weights {
          Json(6)
        } else {
          Json(5)
        }
      }
      if subtile_weights {
        fields["subtile_weights"] = true
        fields["matrix_ready_columns"] = 64
        fields["matrix_retirement_columns"] = 256
      }
      if paired_e13 {
        fields["paired_e13"] = true
        fields["supported_matrix_descriptor_flags"] = Json([6, 7])
        fields["paired_weight_slot_bytes"] = 2048
        fields["paired_weight_payload_bytes"] = 1664
        fields["paired_weight_exponent_min"] = 96
        fields["paired_weight_exponent_max"] = 127
      }
      if adaptive_weights {
        fields["adaptive_weights"] = true
        fields["supported_matrix_descriptor_flags"] = Json([6, 7, 8])
        fields["adaptive_metadata_base"] = Json(2146435072L)
        fields["adaptive_metadata_bytes_per_slot"] = 1
        fields["adaptive_payload_beats"] = Json([12, 13, 14])
      }
      if metadata_prefetch {
        fields["metadata_prefetch"] = true
        fields["metadata_prefetch_capability_offset"] = Json(704)
        fields["metadata_prefetch_enable_offset"] = Json(708)
        fields["metadata_prefetch_reset_enabled"] = false
        fields["metadata_prefetch_max_outstanding"] = Json(3)
      }
      if descriptor_prefetch {
        fields["descriptor_prefetch"] = true
        fields["descriptor_prefetch_capability_offset"] = Json(712)
        fields["descriptor_prefetch_abi"] = "DPF1"
        fields["descriptor_prefetch_max_future_stripes"] = Json(1)
      }
      if eager_stripe_prefetch {
        fields["eager_stripe_prefetch"] = true
        fields["weight_bank_release"] = "last-synchronous-read"
      }
      if context16 {
        fields["matrix_accumulator_rows"] = if dual_vector { 512 } else { 1024 }
        fields["matrix_contexts"] = 16
      }
      if dual_vector {
        fields["dual_vector"] = true
        fields["adaptive_stream512"] = Json(adaptive_stream512)
        fields["shared_load"] = Json(shared_load)
        fields["gemv_rows2"] = Json(gemv_rows2)
        if gemv_rows2 {
          fields["gemv_rows2_capability_offset"] = Json(740)
          fields["gemv_rows2_abi"] = "G2R1"
        }
        if shared_load {
          fields["shared_load_capability_offset"] = Json(736)
          fields["shared_load_abi"] = "SLD1"
        }
        if adaptive_stream512 {
          fields["adaptive_stream512_capability_offset"] = Json(732)
          fields["adaptive_stream512_abi"] = "S512"
          fields["adaptive_stream512_slots"] = Json(128)
        }
        fields["dual_vector_capability_offset"] = Json(716)
        fields["dual_vector_abi"] = "DUV1"
        fields["dual_argmax_length_offset"] = Json(720)
        fields["dual_argmax_base_offset"] = Json(724)
        fields["dual_argmax_result_offset"] = Json(728)
        fields["scratch_contexts"] = Json(2)
        fields["descriptor_context_word"] = Json(15)
        fields["dual_matrix_descriptor_flag"] = Json(9)
        fields["supported_matrix_descriptor_flags"] = Json([6, 7, 8, 9])
        if triple_vector {
          if local_transport {
            fields["local_mac_reset_groups"] = 8
            fields["command_head_depth"] = 1
            fields["matrix_fifo_memory"] = "distributed"
          }
          if logits_overlap {
            fields["logits_overlap"] = true
            fields["logits_writeback_capability_offset"] = 768
          }
          fields["triple_vector"] = true
          fields["triple_vector_abi"] = "TV31"
          fields["triple_vector_capability_offset"] = 744
          fields["triple_argmax_length_offset"] = 748
          fields["triple_argmax_base_offset"] = 752
          fields["triple_argmax_result_offset"] = 756
          fields["scratch_contexts"] = 3
          fields["matrix_contexts"] = 24
          fields["triple_matrix_descriptor_flag"] = 10
          fields["triple_load_descriptor_flag"] = 4
          fields["supported_matrix_descriptor_flags"] = Json([6, 7, 8, 9, 10])
        }
      }
    }
    if staged_reduction_term {
      fields["registered_reduction_term"] = true
    }
    if staged_fill {
      fields["store_fill_bank_words"] = 8
    }
    if store_bursts {
      fields["scalar_store_burst_bytes"] = 256
    }
    if scalar_lines {
      fields["scalar_load_line_bytes"] = 128
    }
    if prefetch256 {
      fields["row_major_prefetch_columns"] = 256
    }
    if banked64 {
      fields["weight_buffer_banks"] = 64
    }
    if rows64 {
      fields["row_major_product_lanes"] = 64
    }
    if ordered_array {
      fields["ordered_command_near_full_threshold"] = if expanded_command_credit &&
        !dual_vector {
        20
      } else {
        16
      }
      fields["ordered_command_fifo_entries"] = 32
      fields["ordered_command_payload_entries"] = if dual_vector {
        32
      } else {
        64
      }
      fields["ordered_command_metadata_bits"] = if triple_vector {
        7
      } else if dual_vector {
        6
      } else if context16 {
        17
      } else {
        16
      }
      if dual_vector {
        fields["ordered_command_packet_bits"] = Json(1094)
      }
      fields["ordered_mac_row_slots"] = 18
      if triple_vector {
        fields["ordered_command_packet_bits"] = 1127
        fields["ordered_result_packet_bits"] = 2053
        fields["ordered_mac_row_slots"] = 24
      }
      fields["ordered_mac_pipeline_edges"] = 46
      fields["matrix_stripe_max_columns"] = if stripe512 && !context16 {
        512
      } else {
        256
      }
      fields["contiguous_weight_group_bytes"] = 8192
    }
    fields["jtag_inference_core_hz"] = if ordered_array {
      75000000
    } else if paired_rows {
      80000000
    } else if staged_decode {
      50000000
    } else {
      40000000
    }
  }
  save(root, "job.json", job.stringify(indent=2) + "\n")
  names.push("job.json")
  names.sort()
  save(
    root,
    "SHA256SUMS",
    names
    .map(name => {
      @v.sha256_hex(@fs.read_file_to_string(root + "/" + name)) +
      "  " +
      name +
      "\n"
    })
    .join(""),
  )
  println("exported provisional PBlaze3 2 GiB digital target: " + root)
}

///|
fn main raise {
  let argv = @env.args()[1:].to_owned()
  if argv is ["export-throughput-probe", kind, root] {
    export_throughput_probe(kind, root)
    return
  }
  let logits_overlap = argv
    is [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "triple-vector-stream512-load-share-gemv2-writeback",
    ]
  let local_transport = logits_overlap ||
    argv
    is [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "triple-vector-stream512-load-share-gemv2-local",
    ]
  let triple_vector = match argv {
    _ if local_transport => true
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "triple-vector-stream512-load-share-gemv2",
    ] => true
    _ => false
  }
  let gemv_rows2 = match argv {
    _ if triple_vector => true
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "dual-vector-stream512-load-share-gemv2",
    ] => true
    _ => false
  }
  let shared_load = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "dual-vector-stream512-load-share",
    ] => true
    _ if gemv_rows2 => true
    _ => false
  }
  let adaptive_stream512 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "dual-vector-stream512",
    ] => true
    _ if shared_load => true
    _ => false
  }
  let dual_vector = match argv {
    ["export-inference-ordered-array-fast-scheduler", _, "dual-vector"] => true
    _ if adaptive_stream512 => true
    _ => false
  }
  if dual_vector {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive-writeback-metaprefetch"
  }
  let descriptor_prefetch = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive-writeback-metaprefetch-descriptor",
    ] => true
    _ => false
  }
  if descriptor_prefetch {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive-writeback-metaprefetch"
  }
  let metadata_prefetch = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive-writeback-metaprefetch",
    ] => true
    _ => false
  }
  if metadata_prefetch {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive-writeback"
  }
  let accumulator_writeback = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive-writeback",
    ] => true
    _ => false
  }
  if accumulator_writeback {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive"
  }
  let adaptive_weights = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-adaptive",
    ] => true
    _ => false
  }
  if adaptive_weights {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-e13"
  }
  let paired_e13 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4-e13",
    ] => true
    _ => false
  }
  if paired_e13 {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4"
  }
  let program_fetch4 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile-fetch4",
    ] => true
    _ => false
  }
  if program_fetch4 {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile"
  }
  let subtile_weights = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-subtile",
    ] => true
    _ => false
  }
  if subtile_weights {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-contiguous"
  }
  let contiguous_weights = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1-contiguous",
    ] => true
    _ => false
  }
  if contiguous_weights {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1"
  }
  let store_observer = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4-store1",
    ] => true
    _ => false
  }
  if store_observer {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4"
  }
  let row_write4 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4-row4",
    ] => true
    _ => false
  }
  if row_write4 {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4"
  }
  let vector4 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4",
    ] => true
    _ => false
  }
  if vector4 {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports-credit20"
  }
  let expanded_command_credit = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports-credit20",
    ] => true
    _ => false
  }
  if expanded_command_credit {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch-ports"
  }
  let pipeline_scheduler_memory = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch-ports",
    ] => true
    _ => false
  }
  if pipeline_scheduler_memory {
    argv[2] = "fused-swiglu-reduce2-e142-prefetch"
  }
  let eager_stripe_prefetch = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-prefetch",
    ] => true
    _ => false
  }
  if eager_stripe_prefetch {
    argv[2] = "fused-swiglu-reduce2-e142-context16"
  }
  let context16 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e142-context16",
    ] => true
    _ => false
  }
  if context16 {
    argv[2] = "fused-swiglu-reduce2-e14"
  }
  let pipeline_argmax = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-e14-pipe240",
    ] => true
    _ => false
  }
  let lossless_e14 = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-reduce2-e14",
    ] => true
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "fused-swiglu-e14-pipe240",
    ] => true
    _ => false
  }
  if lossless_e14 {
    argv[2] = if pipeline_argmax {
      "fused-swiglu"
    } else {
      "fused-swiglu-reduce2"
    }
  }
  let short_reduction_feedback = match argv {
    ["export-inference-ordered-array-fast-scheduler", _, "fused-swiglu-reduce2"] =>
      true
    _ => false
  }
  if short_reduction_feedback {
    argv[2] = "fused-swiglu"
  }
  let fused_swiglu = match argv {
    ["export-inference-ordered-array-fast-scheduler", _, "fused-swiglu"] => true
    _ => false
  }
  if fused_swiglu {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress-dsp-eager-owner"
  }
  let state_scratch_mux = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress-dsp-eager-owner",
    ] => true
    _ => false
  }
  if state_scratch_mux {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress-dsp-eager"
  }
  let eager_weight_reads = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress-dsp-eager",
    ] => true
    _ => false
  }
  if eager_weight_reads {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress-dsp"
  }
  let full_mac_product = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress-dsp",
    ] => true
    _ => false
  }
  if full_mac_product {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress"
  }
  let registered_multiply_inputs = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address-ingress",
    ] => true
    _ => false
  }
  let staged_issue = registered_multiply_inputs
  if registered_multiply_inputs {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address"
  }
  let incremental_row_address = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product-address",
    ] => true
    _ => false
  }
  if incremental_row_address {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product"
  }
  let staged_multiply_product = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack-product",
    ] => true
    _ => false
  }
  if staged_multiply_product {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack"
  }
  let compact_multiply_pack = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast-pack",
    ] => true
    _ => false
  }
  if compact_multiply_pack {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast"
  }
  let staged_broadcast = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last-broadcast",
    ] => true
    _ => false
  }
  if staged_broadcast {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload-last"
  }
  let staged_response_last = match argv {
    [
      "export-inference-ordered-array-fast-scheduler",
      _,
      "staged-reduction-stripe512-prefetch-scalar-deep-payload-last",
    ] => true
    _ => false
  }
  if staged_response_last {
    argv[2] = "staged-reduction-stripe512-prefetch-scalar-deep-payload"
  }
  let (
    args,
    staged_add_inputs,
    group64_rows,
    staged_unary_inputs,
    stripe512,
    prefetch_row_blocks,
    staged_reduction_term,
    staged_scalar_add,
    staged_scalar_alignment,
    deep_fp32_add,
    registered_payload,
    direct_reduction_writeback,
  ) = match argv[:] {
    ["export-inference-ordered-array-fast-scheduler" as kind, root, mode] if mode ==
      "staged-add" ||
      mode == "staged-add-group32" ||
      mode == "staged-add-group32-unary" ||
      mode == "staged-add-stripe512" ||
      mode == "staged-reduction" ||
      mode == "staged-reduction-stripe512" ||
      mode == "staged-reduction-stripe512-prefetch" ||
      mode == "staged-reduction-stripe512-prefetch-scalar" ||
      mode == "staged-reduction-stripe512-prefetch-scalar-payload" ||
      mode == "staged-reduction-stripe512-prefetch-scalar-deep-payload" ||
      mode == "staged-reduction-stripe512-scalar" ||
      mode == "staged-reduction-stripe512-writeback" ||
      mode == "staged-reduction-stripe512-prefetch-writeback" =>
      (
        [kind, root],
        true,
        mode != "staged-add",
        mode != "staged-add" && mode != "staged-add-group32",
        mode == "staged-add-stripe512" ||
        mode.has_prefix("staged-reduction-stripe512"),
        mode.has_prefix("staged-reduction-stripe512-prefetch"),
        mode.has_prefix("staged-reduction"),
        mode == "staged-reduction-stripe512-scalar" ||
        mode.has_prefix("staged-reduction-stripe512-prefetch-scalar") ||
        mode.has_suffix("-writeback"),
        mode.has_prefix("staged-reduction-stripe512-prefetch-scalar"),
        mode == "staged-reduction-stripe512-prefetch-scalar-deep-payload",
        mode.has_suffix("-payload"),
        mode.has_suffix("-writeback"),
      )
    other =>
      (
        other.to_owned(),
        false,
        false,
        false,
        false,
        false,
        false,
        false,
        false,
        false,
        false,
        false,
      )
  }
  match args {
    ["export-compact-multiply-formal", root] =>
      export_compact_multiply_formal(root, false)
    ["export-compact-multiply-formal-negative", root] =>
      export_compact_multiply_formal(root, true)
    ["export-full-product-formal", root] =>
      export_full_product_formal(root, false)
    ["export-full-product-formal-negative", root] =>
      export_full_product_formal(root, true)
    ["export-mig-monitor", root] => export_mig_monitor(root)
    ["export-mig-monitor-classified", root] =>
      export_mig_monitor(root, classify_metadata=true)
    ["contract"] => println(@host.device_contract_json())
    ["export", root] => export_target(root)
    ["export-streaming-baseline", root] => export_target(root, streaming=true)
    ["export-profile", root] =>
      export_target(root, streaming=true, profile=true)
    ["export-inference-512", root] | ["export-inference", root] =>
      export_target(
        root,
        streaming=true,
        profile=true,
        vectors=true,
        wide512=true,
      )
    ["export-inference-64", root] =>
      export_target(
        root,
        streaming=true,
        profile=true,
        vectors=true,
        wide512=true,
        rows64=true,
      )
    [kind, root] if kind == "export-inference-64-prefetch" ||
      kind == "export-inference-64-load-lines" ||
      kind == "export-inference-64-store-bursts" ||
      kind == "export-inference-64-chain" ||
      kind == "export-inference-64-program-bursts" ||
      kind == "export-inference-64-stream-unary" ||
      kind == "export-inference-64-staged-decode" ||
      kind == "export-inference-64-stream-reductions" ||
      kind == "export-inference-64-paired-rows" ||
      kind == "export-inference-64-full-rows" ||
      kind == "export-inference-64-dual-read" ||
      kind == "export-inference-64-bf16-load" ||
      kind == "export-inference-64-bounded-add" ||
      kind == "export-inference-64-group32k" ||
      kind == "export-inference-64-strided-rows" ||
      kind == "export-inference-ordered-array" ||
      kind == "export-inference-ordered-array-fast-scheduler" => {
      let staged_fill = kind == "export-inference-ordered-array-fast-scheduler"
      let ordered_array = staged_fill ||
        kind == "export-inference-ordered-array"
      let strided_rows = ordered_array ||
        kind == "export-inference-64-strided-rows"
      let deep_batch = strided_rows || kind == "export-inference-64-group32k"
      let bounded_add = deep_batch || kind == "export-inference-64-bounded-add"
      let indirect_bf16 = bounded_add || kind == "export-inference-64-bf16-load"
      let dual_read = indirect_bf16 || kind == "export-inference-64-dual-read"
      let full_rows = dual_read || kind == "export-inference-64-full-rows"
      let paired_rows = full_rows || kind == "export-inference-64-paired-rows"
      let stream_reductions = paired_rows ||
        kind == "export-inference-64-stream-reductions"
      let staged_decode = stream_reductions ||
        kind == "export-inference-64-staged-decode"
      let stream_unary = staged_decode ||
        kind == "export-inference-64-stream-unary"
      export_target(
        root,
        streaming=true,
        profile=true,
        vectors=true,
        wide512=true,
        rows64=true,
        banked64=true,
        prefetch256=true,
        scalar_lines=kind != "export-inference-64-prefetch",
        store_bursts=kind == "export-inference-64-store-bursts" ||
          kind == "export-inference-64-chain" ||
          kind == "export-inference-64-program-bursts" ||
          stream_unary,
        chain=kind == "export-inference-64-chain" ||
          kind == "export-inference-64-program-bursts" ||
          stream_unary,
        program_bursts=kind == "export-inference-64-program-bursts" ||
          stream_unary,
        stream_unary~,
        staged_decode~,
        stream_reductions~,
        paired_rows~,
        full_rows~,
        dual_read~,
        indirect_bf16~,
        bounded_add~,
        deep_batch~,
        strided_rows~,
        ordered_array~,
        staged_fill~,
        staged_add_inputs~,
        group64_rows~,
        stripe512~,
        prefetch_row_blocks~,
        staged_unary_inputs~,
        staged_reduction_term~,
        staged_scalar_add~,
        staged_scalar_alignment~,
        deep_fp32_add~,
        registered_payload~,
        staged_response_last~,
        staged_broadcast~,
        compact_multiply_pack~,
        staged_multiply_product~,
        incremental_row_address~,
        registered_multiply_inputs~,
        staged_issue~,
        full_mac_product~,
        eager_weight_reads~,
        state_scratch_mux~,
        direct_reduction_writeback=direct_reduction_writeback ||
          accumulator_writeback,
        fused_swiglu~,
        short_reduction_feedback~,
        lossless_e14~,
        context16~,
        contiguous_weights~,
        subtile_weights~,
        paired_e13~,
        adaptive_weights~,
        metadata_prefetch~,
        descriptor_prefetch~,
        dual_vector~,
        triple_vector~,
        local_transport~,
        logits_overlap~,
        adaptive_stream512~,
        shared_load~,
        gemv_rows2~,
        program_fetch4~,
        eager_stripe_prefetch~,
        pipeline_scheduler_memory~,
        expanded_command_credit~,
        vector4~,
        row_write4~,
        store_observer~,
        pipeline_argmax~,
      )
    }
    ["export-inference-64-banked", root] =>
      export_target(
        root,
        streaming=true,
        profile=true,
        vectors=true,
        wide512=true,
        rows64=true,
        banked64=true,
      )
    ["export-inference-256", root] | ["export-vector-profile", root] =>
      export_target(root, streaming=true, profile=true, vectors=true)
    _ =>
      fail(
        "usage: pblaze3 contract | export|export-inference|export-inference-256|export-inference-512|export-inference-64|export-inference-64-banked|export-inference-64-prefetch|export-inference-64-load-lines|export-inference-64-store-bursts|export-inference-64-chain|export-inference-64-program-bursts|export-inference-64-stream-unary|export-inference-64-staged-decode|export-inference-64-stream-reductions|export-inference-64-paired-rows|export-inference-64-full-rows|export-inference-64-dual-read|export-inference-64-bf16-load|export-inference-ordered-array|export-inference-ordered-array-fast-scheduler|export-streaming-baseline|export-profile|export-vector-profile NEW_OUTPUT_DIRECTORY",
      )
  }
}

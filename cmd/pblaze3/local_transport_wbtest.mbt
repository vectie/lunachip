///|
test "local TV31 transport isolates XPM head and distributes synchronous clear" {
  let ir = @ir.Design::single("tv31-issue", @fp.triple_vector_issue())
  let design = @sv.emit_design(ir)
  let rtl = normalize(optimized(design.source()))
  let baseline = @system.paired_clock_bridge_rtl(
    design,
    rtl,
    triple_vector=true,
  )
  let candidate = @system.paired_clock_bridge_rtl(
    design,
    rtl,
    triple_vector=true,
    local_transport=true,
  )
  assert_true(baseline.contains(".FIFO_MEMORY_TYPE(\"block\")"))
  assert_false(baseline.contains("head_valid"))
  for
    fragment in [
      ".dest_rst(clear_sync)", "mac_clear <= clear_sync;", "result_clear <= clear_sync;",
      ".reset(clear_sync)", ".rst(result_clear),.push(send_result && !result_clear",
      "wire pop = head_open && !mac_clear && !cmd_rd_busy && !cmd_empty;", "if(pop) cmd <= fifo_word;",
      ".dout(fifo_word)", "(head_valid && !cmd_rd_busy)", ".FIFO_MEMORY_TYPE(\"distributed\")",
    ] {
    assert_eq(candidate.split(fragment).count(), 2, msg=fragment)
  }
  let lane = @sv.emit_design(
    @ir.Design::single("tv31-lane", @fp.triple_bf16_mac_lane()),
  )
  let source = normalize(optimized(lane.source()))
  let array = @system.ordered_array_rtl(
    lane,
    source,
    staged_broadcast=true,
    local_reset=true,
  )
  assert_true(array.contains("lane_clear <= {8{reset}};"))
  assert_true(array.contains("(lane_clear[i/8])"))
  assert_true(array.contains("valid_stage <= valid && !lane_clear[0];"))
  let original = @system.ordered_array_rtl(lane, source, staged_broadcast=true)
  assert_false(original.contains("lane_clear"))
}

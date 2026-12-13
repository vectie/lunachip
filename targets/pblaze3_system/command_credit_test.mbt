///|
test "expanded credit changes only the command threshold across bridge profiles" {
  for context16 in [false, true] {
    for block_results in [false, true] {
      let base = @pblaze3_system.ordered_clock_bridge_rtl(
        registered_payload=true,
        staged_broadcast=true,
        staged_issue=true,
        block_results~,
        context16~,
      )
      let candidate = @pblaze3_system.ordered_clock_bridge_rtl(
        registered_payload=true,
        staged_broadcast=true,
        staged_issue=true,
        block_results~,
        context16~,
        expanded_command_credit=true,
      )
      let width = if context16 { "17" } else { "16" }
      assert_eq(candidate.split(".COMMAND_THRESHOLD(20)").count(), 2)
      assert_eq(
        candidate.split(".PROG_FULL_THRESH(COMMAND_THRESHOLD)").count(),
        2,
      )
      let restored = candidate
        .replace(old=", parameter COMMAND_THRESHOLD=16", new="")
        .replace(
          old=".PROG_FULL_THRESH(COMMAND_THRESHOLD)",
          new=".PROG_FULL_THRESH(16)",
        )
        .replace(
          old=".WIDTH(" + width + "),.COMMAND_THRESHOLD(20)) commands",
          new=".WIDTH(" + width + ")) commands",
        )
      assert_eq(restored, base)
    }
  }
}

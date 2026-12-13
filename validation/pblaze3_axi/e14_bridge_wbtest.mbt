///|
test "E14 AXI bridge separates physical credits from decoded packets" {
  ignore(e14_bridge_check())
}

///|
test "compact extent production bridge preserves complete E14 and raw streams" {
  ignore(e14_bridge_check(compact_extent=true))
}

///|
test "independent stream header capture preserves E14 raw rejection and fault drainage" {
  ignore(e14_bridge_check(compact_extent=true, capture_stream_header=true))
  println("STREAM_HEADER_CAPTURE_COMPLETE_REPLAY_PASS")
}

///|
test "contiguous E143 slots preserve credits boundary faults and exact decoder words" {
  ignore(
    e14_bridge_check(
      compact_extent=true,
      capture_stream_header=true,
      contiguous_weights=true,
    ),
  )
  println("E143_CONTIGUOUS_BRIDGE_EXACT_BOUNDARIES_CREDITS_RESET_PASS")
}

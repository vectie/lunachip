///|
test "SLD1 commits one DDR load to both contexts before paired matrix and dependent vector stores" {
  dual_vector_core_check(true, shared_load=true)
}

///|
test "SLD1 requires dual-vector banked scratch and line loads" {
  try @qwen_layer.interleaved_layer_machine(shared_load=true) catch {
    _ => ()
  } noraise {
    _ => fail("SLD1 incompatible profile admitted")
  }
}

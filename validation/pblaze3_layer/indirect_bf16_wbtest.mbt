///|
test "indirect BF16 pointer and payload are checked independently and every bit expands exactly" {
  exercise_indirect_bf16(indirect_fixture(false))
}

///|
fn indirect_fixture(pipeline_pointer_check : Bool) -> Bench raise {
  bench(
    streaming=true,
    profile=true,
    vectors=true,
    wide512=true,
    rows64=true,
    banked64=true,
    prefetch256=true,
    scalar_lines=true,
    store_bursts=true,
    chain=true,
    program_bursts=true,
    stream_unary=true,
    staged_decode=true,
    stream_reductions=true,
    paired_rows=true,
    full_rows=true,
    dual_read=true,
    indirect_bf16=true,
    pipeline_pointer_check~,
  )
}

///|
test "registered indirect span check preserves aperture rejection and exact BF16 expansion" {
  exercise_indirect_bf16(indirect_fixture(true))
  println(
    "POINTER_SPAN_PIPELINE_BITS_PASS valid_end_boundary alignment overflow no_invalid_read",
  )
}

///|
test "pending indirect verdict is cancelled by reset or lost DDR health" {
  let b = indirect_fixture(true)
  for reset in [false, true] {
    b.reset()
    b.memory[0x40000004UL] = 0x7fffff00UL
    b.upload(
      [
        ..row(14U, 256U, 0U, 128U, ddr=0x40000004U, flags=1U),
        ..row(0U, 0U, 0U, 0U),
      ],
    )
    let reads = b.reads
    b.write(0x10UL, 1UL)
    let mut found = false
    for _ in 0..<180 {
      b.step()
      // The native bench exposes the actual core-to-controller boundary.
      // A response still visible after settling has not been sampled yet.
      if b.core.get("state") == 10UL &&
        known(b.core.inputs["ddr_response_valid"]) == 1UL {
        b.step()
        assert_eq(b.core.get("state"), 10UL)
        assert_eq(b.core.get("ddr_request_valid"), 0UL)
        found = true
        break
      }
    }
    assert_true(found)
    if reset {
      b.drive("reset", 1UL)
    } else {
      b.drive("memory_healthy", 0UL)
    }
    for _ in 0..<8 {
      b.step()
    }
    assert_eq(b.reads - reads, 1)
    assert_eq(b.core.get("ddr_request_valid"), 0UL)
    if reset {
      assert_eq(b.core.get("busy"), 0UL)
    } else {
      assert_eq(b.core.get("fault"), 1UL)
      assert_eq(b.core.get("error"), 8UL)
    }
  }
  println("POINTER_SPAN_CANCEL_PASS reset health_loss no_read_after_abort")
}

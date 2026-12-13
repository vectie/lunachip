///|
fn fetch4_bench(enabled : Bool) -> Bench raise {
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
    pipeline_program_read=true,
    program_fetch4=enabled,
  )
}

///|
test "four-word fetch preserves scalar host addressing and dependent instructions with exact saving" {
  let cycles : Array[UInt64] = []
  for enabled in [false, true] {
    let b = fetch4_bench(enabled)
    let words = [0UL, 0x80000000UL, 0x3f810001UL, 0x7fc12345UL]
    for i, word in words {
      b.write(0x40000UL + 4UL * i.to_uint64(), word)
    }
    for i in 32760..<32768 {
      b.write(0x20000UL + 4UL * i.to_uint64(), 0x12340000UL + i.to_uint64())
    }
    let program = [
      ..row(1U, 64U, 0U, 4U),
      ..row(1U, 128U, 64U, 4U),
      ..row(0U, 0U, 0U, 0U),
    ]
    b.upload(program)
    for i, word in program {
      assert_eq(b.read(0x20000UL + 4UL * i.to_uint64()), word.to_uint64())
    }
    for i in 32760..<32768 {
      assert_eq(
        b.read(0x20000UL + 4UL * i.to_uint64()),
        0x12340000UL + i.to_uint64(),
      )
    }
    b.write(0x10UL, 1UL)
    b.complete()
    assert_eq(b.core.get("instructions"), 2UL)
    cycles.push(b.core.get("cycles_low"))
    for i, word in words {
      assert_eq(b.read(0x40100UL + 4UL * i.to_uint64()), word)
      assert_eq(b.read(0x40200UL + 4UL * i.to_uint64()), word)
    }
  }
  assert_eq(cycles[0] - cycles[1], 105UL)
  println(
    "PROGRAM_FETCH4_EXACT_HOST_AND_DEPENDENT_BITS_PASS descriptors3 saved105",
  )
}

///|
test "four-word fetch rejects every inherited malformed admission and count exhaustion" {
  let b = fetch4_bench(true)
  exercise_staged_decode(b)
  b.upload(row(1U, 64U, 0U, 1U))
  b.write(0x10UL, 1UL)
  for _ in 0..<200 {
    b.step()
  }
  assert_eq(b.core.get("error"), 2UL)
  assert_eq(b.core.get("instructions"), 1UL)
  println("PROGRAM_FETCH4_INVALID_AND_EXHAUSTION_PASS")
}

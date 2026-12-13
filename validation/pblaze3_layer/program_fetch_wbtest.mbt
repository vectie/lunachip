///|
fn fetch_bench(pipeline_program_read : Bool) -> Bench raise {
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
    pipeline_program_read~,
  )
}

///|
test "program read pipeline preserves host reads and exact multi-instruction data" {
  let cycles : Array[UInt64] = []
  for pipelined in [false, true] {
    let b = fetch_bench(pipelined)
    let words = [0UL, 0x80000000UL, 0x3f810001UL, 0x7fc12345UL]
    for i, word in words {
      b.write(0x40000UL + 4UL * i.to_uint64(), word)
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
    b.write(0x10UL, 1UL)
    b.complete()
    assert_eq(b.core.get("instructions"), 2UL)
    assert_eq(b.core.get("cycles_high"), 0UL)
    cycles.push(b.core.get("cycles_low"))
    for i, word in words {
      assert_eq(b.read(0x40100UL + 4UL * i.to_uint64()), word)
      assert_eq(b.read(0x40200UL + 4UL * i.to_uint64()), word)
    }
  }
  assert_eq(cycles[1] - cycles[0], 48UL)
  println(
    "PROGRAM_FETCH_PIPELINE_BITS_PASS descriptors3 extra_edges48 host_reads_unchanged",
  )
}

///|
test "program read pipeline rejects current malformed descriptors" {
  let b = fetch_bench(true)
  exercise_staged_decode(b)
  println(
    "PROGRAM_FETCH_PIPELINE_REJECT_PASS reserved_last shape overflow opcode_context",
  )
}

///|
test "reset in either program fetch wait edge cancels partial instruction" {
  let b = fetch_bench(true)
  for delay in [0, 1] {
    b.reset()
    b.write(0x40000UL, 0x3f810001UL)
    b.write(0x40100UL, 0xdeadbeefUL)
    b.upload([..row(1U, 64U, 0U, 1U), ..row(0U, 0U, 0U, 0U)])
    b.write(0x10UL, 1UL)
    let mut found = false
    for _ in 0..<100 {
      if b.core.get("state") == 2UL {
        found = true
        break
      }
      b.step()
    }
    assert_true(found)
    b.step()
    assert_eq(b.core.get("state"), 1UL)
    for _ in 0..<delay {
      b.step()
      assert_eq(b.core.get("state"), 1UL)
    }
    b.reset()
    for _ in 0..<80 {
      b.step()
      assert_eq(b.core.get("busy"), 0UL)
    }
    assert_eq(b.read(0x40100UL), 0xdeadbeefUL)
    b.upload([..row(1U, 64U, 0U, 1U), ..row(0U, 0U, 0U, 0U)])
    b.write(0x10UL, 1UL)
    b.complete()
    assert_eq(b.read(0x40100UL), 0x3f810001UL)
  }
  println("PROGRAM_FETCH_PIPELINE_CANCEL_PASS both_wait_edges reset restart")
}

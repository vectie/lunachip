///|
pub fn e13_replay_bundle() -> ReadOnlyArray[@projection.Artifact] raise {
  e13_bridge_check(recording=true).replay_artifacts()
}

///|
fn e13_bridge_check(recording~ : Bool = false) -> Bench raise {
  let b = bench(
    recording~,
    streaming=true,
    wide512=true,
    wide1024=true,
    deep_batch=true,
    strided_rows=true,
    group64_rows=true,
    stripe512=true,
    prefetch_row_blocks=true,
    lossless_e14=true,
    contiguous_weights=true,
    paired_e13=true,
    compact_extent=true,
    capture_stream_header=true,
    staged_fill=true,
    staged_response_last=true,
    latency=48,
    read_credits=64,
  )
  fn code(row : Int32, word : Int32) -> UInt64 {
    ((row * 1553 + word * 4051 + 137) % 8192).to_uint64()
  }
  fn expanded(x : UInt64) -> UInt64 {
    (x & 127UL) | (((x >> 8) + 96UL) << 7) | ((x & 128UL) << 8)
  }
  for rows in [16, 256] {
    let base = 0x80000000UL - rows.to_uint64() * 2048UL
    let tag = if rows == 256 { 0xff000400UL } else { 0xfb000400UL }
    for row in 0..<rows {
      let packed = Array::make(416, 0UL)
      for word in 0..<1024 {
        let v = code(row, word)
        for bit in 0..<13 {
          if (v & (1UL << bit)) != 0UL {
            let offset = word * 13 + bit
            packed[offset / 32] = packed[offset / 32] | (1UL << (offset % 32))
          }
        }
      }
      for i, v in packed {
        b.memory[base + row.to_uint64() * 2048UL + i.to_uint64() * 4UL] = v
      }
    }
    let before = b.reads.length()
    b.begin(base, line=true, burst=true, wide=true, data=[tag, 0UL, 0UL, 0UL])
    let replies = b.finish(hold=4)
    assert_eq(replies.length(), rows * 16)
    assert_eq(b.reads.length() - before, rows)
    for row in 0..<rows {
      assert_eq(b.reads[before + row], base + row.to_uint64() * 2048UL)
    }
    for i, (words, fault, last) in replies {
      assert_eq(fault, 0UL)
      assert_eq(last, if i == rows * 16 - 1 { 1UL } else { 0UL })
      for j, v in words {
        let w = i % 16 * 64 + 2 * j
        assert_eq(
          v,
          expanded(code(i / 16, w)) | (expanded(code(i / 16, w + 1)) << 16),
        )
      }
    }
    assert_true(b.peak_outstanding > 1 && b.peak_outstanding <= 16)
    for
      (address, header) in [
        (base + 1024UL, tag),
        (base + 2048UL, tag),
        (base, tag | 0x200UL),
        (base, tag | 0x800UL),
      ] {
      b.begin(address, line=true, burst=true, wide=true, data=[
        header, 0UL, 0UL, 0UL,
      ])
      assert_eq(b.finish()[0].1, 1UL)
      assert_eq(b.reads.length(), before + rows)
    }
    // The same bridge must switch back to seven-beat E14 without reset.
    b.begin(base, line=true, burst=true, wide=true, data=[
      0xfa000400UL, 0UL, 0UL, 0UL,
    ])
    let raw = b.finish(hold=2)
    assert_eq(raw.length(), 256)
    for (words, fault, _) in raw {
      assert_eq(fault, 0UL)
      assert_eq(words.length(), 32)
    }
    assert_eq(b.reads.length(), before + rows + 32)
  }
  for (fault, bad_last) in [(2UL, false), (0UL, true)] {
    b.reset()
    b.read_fault = fault
    b.bad_last = bad_last
    b.begin(0UL, line=true, burst=true, wide=true, data=[
      0xfb000400UL, 0UL, 0UL, 0UL,
    ])
    let replies = b.finish(hold=4)
    assert_eq(replies.length(), 256)
    for (words, fault, _) in replies {
      assert_eq(fault, 3UL)
      assert_true(words.all(v => v == 0UL))
    }
  }
  // Repeated cancellation covers partially packed/decoded blocks and held AR.
  for count in [1, 7, 14, 25, 60, 72, 89] {
    b.reset()
    b.begin(0UL, line=true, burst=true, wide=true, data=[
      0xfb000400UL, 0UL, 0UL, 0UL,
    ])
    for _ in 0..<count {
      b.step()
    }
    b.reset()
    b.begin(4092UL)
    assert_eq(b.finish()[0].0[0], b.word(4092UL))
  }
  b
}

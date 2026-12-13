///|
pub fn e14_replay_bundle(
  compact_extent~ : Bool = false,
  capture_stream_header~ : Bool = false,
  contiguous_weights~ : Bool = false,
) -> ReadOnlyArray[@projection.Artifact] raise {
  e14_bridge_check(
    recording=true,
    compact_extent~,
    capture_stream_header~,
    contiguous_weights~,
  ).replay_artifacts()
}

///|
fn e14_bridge_check(
  recording~ : Bool = false,
  compact_extent~ : Bool = false,
  capture_stream_header~ : Bool = false,
  contiguous_weights~ : Bool = false,
) -> Bench raise {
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
    contiguous_weights~,
    compact_extent~,
    capture_stream_header~,
    staged_fill=compact_extent,
    staged_response_last=compact_extent,
    latency=48,
    read_credits=64,
  )
  fn code(row : Int32, word : Int32) -> UInt64 {
    ((row * 1553 + word * 4051 + 137) % 16384).to_uint64()
  }
  fn expanded(x : UInt64) -> UInt64 {
    (x & 127UL) | (((x >> 8) + 80UL) << 7) | ((x & 128UL) << 8)
  }
  for
    (rows, stride) in [(32, 2048UL), (32, 4096UL), (512, 6144UL)] +
    (if contiguous_weights { [(32, 1024UL), (512, 1024UL)] } else { [] }) {
    let base = 0x80000000UL - (rows - 1).to_uint64() * stride - 1024UL
    let tag = (if rows == 512 { 0xfe000000UL } else { 0xfa000000UL }) | stride
    for row in 0..<rows {
      let packed = Array::make(224, 0UL)
      for word in 0..<512 {
        let v = code(row, word)
        for bit in 0..<14 {
          if (v & (1UL << bit)) != 0UL {
            let offset = word * 14 + bit
            packed[offset / 32] = packed[offset / 32] | (1UL << (offset % 32))
          }
        }
      }
      for i, v in packed {
        b.memory[base + row.to_uint64() * stride + i.to_uint64() * 4UL] = v
      }
    }
    let before = b.reads.length()
    b.begin(base, line=true, burst=true, wide=true, data=[tag, 0UL, 0UL, 0UL])
    let replies = b.finish(hold=3)
    assert_eq(replies.length(), rows * 8)
    assert_eq(b.reads.length() - before, rows)
    for row in 0..<rows {
      assert_eq(b.reads[before + row], base + row.to_uint64() * stride)
    }
    for i, (words, fault, last) in replies {
      assert_eq(fault, 0UL)
      assert_eq(last, if i == rows * 8 - 1 { 1UL } else { 0UL })
      for j, v in words {
        let w = i % 8 * 64 + 2 * j
        assert_eq(
          v,
          expanded(code(i / 8, w)) | (expanded(code(i / 8, w + 1)) << 16),
        )
      }
    }
    assert_true(b.peak_outstanding > 1 && b.peak_outstanding <= 16)
    for
      (address, header) in [
        (base + 1024UL, tag),
        (base + 512UL, tag),
        (base, tag | 0x200UL),
      ] {
      b.begin(address, line=true, burst=true, wide=true, data=[
        header, 0UL, 0UL, 0UL,
      ])
      assert_eq(b.finish()[0].1, 1UL)
      assert_eq(b.reads.length(), before + rows)
    }
    // Raw requests on the same image remain raw and need no reset.
    b.begin(base, line=true, burst=true, wide=true, data=[
      tag & 0xfdffffffUL,
      0UL,
      0UL,
      0UL,
    ])
    let raw = b.finish(hold=1)
    if stride == 1024UL {
      // The new protocol adds encoded headers only; raw equivalents remain
      // unsupported and must not inherit new command meaning accidentally.
      assert_eq(raw[0].1, 1UL)
      assert_eq(b.reads.length(), before + rows)
      continue
    }
    assert_eq(raw.length(), rows * 8)
    for i, (words, fault, _) in raw {
      assert_eq(fault, 0UL)
      for j, v in words {
        assert_eq(
          v,
          b.word(
            base +
            (i / 8).to_uint64() * stride +
            (i % 8 * 128 + j * 4).to_uint64(),
          ),
        )
      }
    }
  }
  for (fault, bad_last) in [(2UL, false), (0UL, true)] {
    b.reset()
    b.read_fault = fault
    b.bad_last = bad_last
    b.begin(0UL, line=true, burst=true, wide=true, data=[
      if contiguous_weights {
        0xfa000400UL
      } else {
        0xfa000800UL
      },
      0UL,
      0UL,
      0UL,
    ])
    let replies = b.finish(hold=4)
    assert_eq(replies.length(), 256)
    for (words, fault, _) in replies {
      assert_eq(fault, 3UL)
      assert_true(words.all(v => v == 0UL))
    }
  }
  b.reset()
  b.begin(0UL, line=true, burst=true, wide=true, data=[
    if contiguous_weights {
      0xfa000400UL
    } else {
      0xfa000800UL
    },
    0UL,
    0UL,
    0UL,
  ])
  for _ in 0..<70 {
    b.step()
  }
  b.reset()
  b.begin(4092UL)
  assert_eq(b.finish()[0].0[0], b.word(4092UL))
  b
}

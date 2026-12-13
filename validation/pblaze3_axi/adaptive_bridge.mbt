///|
pub fn adaptive_replay_bundle(
  metadata_prefetch~ : Bool = false,
) -> ReadOnlyArray[@projection.Artifact] raise {
  adaptive_bridge_check(recording=true, metadata_prefetch~).replay_artifacts()
}

///|
fn adaptive_bridge_check(
  recording~ : Bool = false,
  metadata_prefetch~ : Bool = false,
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
    contiguous_weights=true,
    paired_e13=true,
    adaptive_weights=true,
    metadata_prefetch~,
    compact_extent=true,
    capture_stream_header=true,
    staged_fill=true,
    staged_response_last=true,
    latency=12,
    read_credits=64,
  )
  fn spec(slot : Int32) -> (Int32, Int32, UInt64) {
    let (width, base) = match slot % 5 {
      0 => (12, 80)
      1 => (13, 80)
      2 => (14, 80)
      3 => (12, 128)
      _ => (13, 112)
    }
    (width, base, (((width - 12) << 6) | (base - 80)).to_uint64())
  }
  fn code(slot : Int32, i : Int32, width : Int32) -> UInt64 {
    ((slot * 1553 + i * 4051 + 137) % (1 << width)).to_uint64()
  }
  fn restored(slot : Int32, i : Int32) -> UInt64 {
    let (width, base, _) = spec(slot)
    let c = code(slot, i, width)
    (c & 127UL) | ((c & 128UL) << 8) | ((base.to_uint64() + (c >> 8)) << 7)
  }
  fn prepare(base : UInt64, slots : Int32) -> Unit {
    let map = 0x7ff00000UL + (base >> 11)
    let begin = map & 0xffffff80UL
    let end = (map + slots.to_uint64() + 127UL) & 0xffffff80UL
    // Overfetched metadata must never be interpreted as another data slot.
    for i in 0..<((end - begin) / 4UL).to_int() {
      b.memory[begin + i.to_uint64() * 4UL] = 0xffffffffUL
    }
    for slot in 0..<slots {
      let (width, _, tag) = spec(slot)
      let address = map + slot.to_uint64()
      let aligned = address & 0xfffffffcUL
      let shift = ((address & 3UL) * 8UL).to_int()
      b.memory[aligned] = (
          b.memory[aligned] & (0xffffffffUL ^ (255UL << shift))
        ) |
        (tag << shift)
      let packed = Array::make(width * 32, 0UL)
      for i in 0..<1024 {
        let c = code(slot, i, width)
        for bit in 0..<width {
          if (c & (1UL << bit)) != 0UL {
            let at = i * width + bit
            packed[at / 32] = packed[at / 32] | (1UL << (at % 32))
          }
        }
      }
      for i, v in packed {
        b.memory[base + slot.to_uint64() * 2048UL + i.to_uint64() * 4UL] = v
      }
    }
  }
  for slots in [16, 128, 256] {
    for offset in [0, 1, 127, 4095, -1] {
      b.reset()
      if metadata_prefetch {
        set(b.sim, "metadata_prefetch_enable", 1, 1UL)
      }
      let base = if offset < 0 {
        0x7ff00000UL - slots.to_uint64() * 2048UL
      } else {
        0x40000000UL + offset.to_uint64() * 2048UL
      }
      prepare(base, slots)
      let header = if slots == 256 {
        0xfd000400UL
      } else if slots == 128 {
        0xf5000400UL
      } else {
        0xf9000400UL
      }
      let before = b.reads.length()
      b.begin(base, line=true, burst=true, wide=true, data=[
        header, 0UL, 0UL, 0UL,
      ])
      let replies = b.finish(hold=3)
      let headers = (((base >> 11) & 127UL).to_int() + slots + 127) / 128
      assert_eq(b.reads.length() - before, headers + slots)
      for h in 0..<headers {
        assert_eq(
          b.reads[before + h],
          0x7ff00000UL + ((base >> 11) & 0xffffff80UL) + h.to_uint64() * 128UL,
        )
        assert_eq(b.read_lengths[before + h], 0)
      }
      for slot in 0..<slots {
        let (width, _, _) = spec(slot)
        assert_eq(
          b.reads[before + headers + slot],
          base + slot.to_uint64() * 2048UL,
        )
        assert_eq(b.read_lengths[before + headers + slot], width - 1)
      }
      assert_eq(replies.length(), slots * 16)
      for i, (words, fault, last) in replies {
        assert_eq(fault, 0UL, msg="adaptive response \{i}")
        assert_eq(last, if i == slots * 16 - 1 { 1UL } else { 0UL })
        for j, actual in words {
          let at = i % 16 * 64 + j * 2
          assert_eq(
            actual,
            restored(i / 16, at) | (restored(i / 16, at + 1) << 16),
            msg="packet \{i} lane \{j}",
          )
        }
      }
      assert_true(b.peak_outstanding > 1 && b.peak_outstanding <= 16)
    }
  }
  for header in [0xf5000400UL, 0xf9000400UL, 0xfd000400UL] {
    b.reset()
    b.begin(0x7ffff000UL, write=true, data=[header, 0UL, 0UL, 0UL])
    assert_eq(b.finish()[0].1, 0UL)
    assert_eq(b.memory[0x7ffff000UL], header)
  }
  for
    (base, header) in [
      (0x7fe80800UL, 0xfd000400UL),
      (0x7fef8800UL, 0xf9000400UL),
      (0x7fec0800UL, 0xf5000400UL),
      (1024UL, 0xf5000400UL),
      (1024UL, 0xf9000400UL),
    ] {
    b.reset()
    let before = b.reads.length()
    b.begin(base, line=true, burst=true, wide=true, data=[header, 0UL, 0UL, 0UL])
    assert_eq(b.finish()[0].1, 1UL)
    assert_eq(b.reads.length(), before)
  }
  for reason in 0..<4 {
    b.reset()
    if metadata_prefetch {
      set(b.sim, "metadata_prefetch_enable", 1, 1UL)
    }
    prepare(0UL, 16)
    if reason == 0 {
      b.memory[0x7ff00000UL] = b.memory[0x7ff00000UL] | 255UL
    }
    if reason == 1 {
      b.read_fault = 2UL
    }
    if reason == 2 {
      b.bad_last = true
    }
    if reason == 3 {
      b.ar_pause = true
    }
    let before = b.reads.length()
    b.begin(0UL, line=true, burst=true, wide=true, data=[
      0xf9000400UL, 0UL, 0UL, 0UL,
    ])
    if reason == 3 {
      for _ in 0..<20 {
        b.step()
      }
      set(b.sim, "calibrated", 1, 0UL)
      for _ in 0..<5 {
        b.step()
      }
      b.ar_pause = false
    }
    let replies = b.finish(hold=2)
    assert_eq(replies.length(), 256)
    for (words, fault, _) in replies {
      assert_eq(fault, if reason == 3 { 2UL } else { 3UL })
      assert_true(words.all(x => x == 0UL))
    }
    assert_eq(b.reads.length() - before, 1)
  }
  b.reset()
  b
}

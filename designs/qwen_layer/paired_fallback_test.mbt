///|
test "paired expander mixes single packets and rejects stale halves after clear" {
  let replay = pair_replay(
    @qwen_layer.paired_vector_issue(single_vector_fallback=true),
  )
  let s = replay.sim
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let value = s.output(name)
    assert_true(value.is_fully_known())
    value.value_bits()
  }
  for node in replay.hw.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  put("reset", 1, 1UL)
  replay.edge()
  put("reset", 1, 0UL)
  let queue : Array[(Int32, Int32, Bool)] = []
  let mut sent = 0
  let mut issued = 0
  let mut cleared = false
  for edge in 0..<1600 {
    // Alternate modes per eight-row column, including a pair followed by a
    // single at the same edge as the second vector is consumed.
    let pair = sent / 8 % 3 != 1
    let present = sent < 80 && edge % 7 != 2
    let clear = !cleared && issued == 11
    put("clear", 1, if clear { 1UL } else { 0UL })
    put("running", 1, if edge % 41 < 35 { 1UL } else { 0UL })
    put("input_valid", 1, if present { 1UL } else { 0UL })
    put("input_row", 3, (sent % 8).to_uint64())
    put("input_pair", 1, if pair { 1UL } else { 0UL })
    put("input_first", 1, if sent < 8 { 1UL } else { 0UL })
    put("input_last", 1, if sent >= 72 { 1UL } else { 0UL })
    put("activation0", 32, (2 * sent).to_uint64())
    put("activation1", 32, (2 * sent + 1).to_uint64())
    for i in 0..<32 {
      put("weight\{i}", 32, (100 * sent + i).to_uint64())
    }
    s.settle()
    let take = present && get("input_ready") == 1UL
    if clear {
      assert_eq(get("issue"), 0UL)
      assert_false(take)
      queue.clear()
      cleared = true
    }
    if get("issue") == 1UL {
      assert_false(queue.is_empty())
      let (id, half, both) = queue.remove(0)
      assert_eq(get("activation"), (2 * id + half).to_uint64())
      assert_eq(
        get("slot"),
        (if both { id % 8 * 2 + half } else { id % 8 }).to_uint64(),
      )
      assert_eq(get("phase"), get("ring"))
      assert_eq(get("first"), if id < 8 { 1UL } else { 0UL })
      assert_eq(get("last"), if id >= 72 { 1UL } else { 0UL })
      for i in 0..<32 {
        assert_eq(get("mac_weight\{i}"), (100 * id + i).to_uint64())
      }
      issued += 1
    }
    if take {
      queue.push((sent, 0, pair))
      if pair {
        queue.push((sent, 1, pair))
      }
      sent += 1
    }
    replay.edge()
    if sent == 80 && queue.is_empty() {
      break
    }
  }
  assert_eq(sent, 80)
  assert_true(queue.is_empty())
  assert_true(cleared)
  replay.emit("fallback")
}

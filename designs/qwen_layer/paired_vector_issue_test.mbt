///|
test "two vector phases share each weight and preserve the original ordered MAC" {
  for stalls in [false, true] {
    let replay = pair_replay(@qwen_layer.paired_vector_issue())
    let control = replay.sim
    let mac = @sim.Simulator::prepare(
      @qwen_layer.ordered_bf16_mac_lane(full_product=true),
    )
    fn put(
      s : @sim.Simulator,
      name : String,
      width : Int32,
      v : UInt64,
    ) -> Unit raise {
      s.set_input(name, @wave.LogicValue::from_uint64(width~, value=v))
    }
    fn get(s : @sim.Simulator, name : String) -> UInt64 raise {
      let value = s.output(name)
      assert_true(value.is_fully_known())
      value.value_bits()
    }
    for
      (name, width) in [
        ("clock", 1),
        ("reset", 1),
        ("clear", 1),
        ("running", 1),
        ("input_valid", 1),
        ("input_row", 3),
        ("input_first", 1),
        ("input_last", 1),
        ("activation0", 32),
        ("activation1", 32),
      ] {
      put(control, name, width, 0UL)
    }
    for i in 0..<32 {
      put(control, "weight\{i}", 32, 0UL)
    }
    for
      (name, width) in [
        ("clock", 1),
        ("reset", 1),
        ("valid", 1),
        ("first", 1),
        ("activation", 32),
        ("weight", 16),
      ] {
      put(mac, name, width, 0UL)
    }
    put(control, "reset", 1, 1UL)
    put(mac, "reset", 1, 1UL)
    replay.edge()
    mac.rising_edge("clock")
    put(control, "reset", 1, 0UL)
    put(mac, "reset", 1, 0UL)
    let sums = Array::make(16, 0.0F)
    let expected : Map[Int32, UInt64] = Map([])
    let mut sent = 0
    let mut issued = 0
    let mut retired = 0
    let mut tick = 0
    let mut first_issue = -1
    let mut last_issue = -1
    while retired < 512 && tick < 10000 {
      let column = sent / 8
      let row = sent % 8
      let present = sent < 256 && (!stalls || tick % 7 != 0)
      let running = !stalls || tick % 47 < 39
      put(control, "running", 1, if running { 1UL } else { 0UL })
      put(control, "input_valid", 1, if present { 1UL } else { 0UL })
      put(control, "input_row", 3, row.to_uint64())
      put(control, "input_first", 1, if column == 0 { 1UL } else { 0UL })
      put(control, "input_last", 1, if column == 31 { 1UL } else { 0UL })
      let a0 = Float::from_double((column % 11).to_double() / 8.0 - 0.5).reinterpret_as_uint()
      let a1 = Float::from_double((column % 13).to_double() / 4.0 - 1.25).reinterpret_as_uint()
      put(control, "activation0", 32, a0.to_uint64())
      put(control, "activation1", 32, a1.to_uint64())
      for i in 0..<32 {
        let w = (((row * 11 + column * 3 + i) % 2) << 15) |
          (120 << 7) |
          ((row * 17 + column * 13 + i) % 128)
        let pair = w.to_uint64() | (w.to_uint64() << 16)
        put(control, "weight\{i}", 32, pair)
      }
      control.settle()
      let take = present && get(control, "input_ready") == 1UL
      let fire = get(control, "issue") == 1UL
      let slot = get(control, "slot").to_int()
      let activation = get(control, "activation")
      let weight = get(control, "mac_weight0") & 65535UL
      if fire {
        assert_eq(slot, issued / 2 % 8 * 2 + issued % 2)
        assert_eq(get(control, "phase"), get(control, "ring"))
        let col = issued / 16
        let r = issued / 2 % 8
        let w = (((r * 11 + col * 3) % 2) << 15) |
          (120 << 7) |
          ((r * 17 + col * 13) % 128)
        assert_eq(weight, w.to_uint64())
        let a = Float::from_double(
          if issued % 2 == 0 {
            (col % 11).to_double() / 8.0 - 0.5
          } else {
            (col % 13).to_double() / 4.0 - 1.25
          },
        )
        assert_eq(activation, a.reinterpret_as_uint().to_uint64())
        assert_eq(get(control, "first"), if col == 0 { 1UL } else { 0UL })
        assert_eq(get(control, "last"), if col == 31 { 1UL } else { 0UL })
        let product = a * Float::reinterpret_from_uint(weight.to_uint() << 16)
        let sum = sums[slot] + product
        sums[slot] = sum
        expected[tick + @qwen_layer.ORDERED_MAC_EDGES - 1] = sum
          .reinterpret_as_uint()
          .to_uint64()
        if first_issue < 0 {
          first_issue = tick
        }
        last_issue = tick
        issued += 1
      }
      put(mac, "valid", 1, if fire { 1UL } else { 0UL })
      put(mac, "first", 1, get(control, "first"))
      put(mac, "activation", 32, activation)
      put(mac, "weight", 16, weight)
      replay.edge()
      mac.rising_edge("clock")
      if take {
        sent += 1
      }
      match expected.get(tick) {
        Some(bits) => {
          assert_eq(get(mac, "result_valid"), 1UL)
          assert_eq(
            get(mac, "result"),
            bits,
            msg="ordered paired result \{retired}",
          )
          retired += 1
        }
        None => assert_eq(get(mac, "result_valid"), 0UL)
      }
      tick += 1
    }
    assert_eq(sent, 256)
    assert_eq(issued, 512)
    assert_eq(retired, 512)
    if !stalls {
      assert_eq(last_issue - first_issue, 31 * 18 + 16)
    }
    replay.emit(if stalls { "slow" } else { "fast" })
  }
}

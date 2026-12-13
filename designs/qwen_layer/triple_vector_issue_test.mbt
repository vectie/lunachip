///|
test "triple issue keeps 24 independent FP32 sums in original column order" {
  for (width, stalls) in [(3, false), (3, true), (2, false), (1, false)] {
    let replay = pair_replay(@qwen_layer.triple_vector_issue())
    let controller = replay.sim
    let mac = @sim.Simulator::prepare(@qwen_layer.triple_bf16_mac_lane())
    fn put(
      s : @sim.Simulator,
      name : String,
      bits : Int32,
      v : UInt64,
    ) -> Unit raise {
      s.set_input(name, @wave.LogicValue::from_uint64(width=bits, value=v))
    }
    fn get(s : @sim.Simulator, name : String) -> UInt64 raise {
      let v = s.output(name)
      assert_true(v.is_fully_known())
      v.value_bits()
    }
    fn activation(v : Int32, k : Int32) -> Float {
      Float::from_double(((v + 1) * 7 - k % 29).to_double() / 13.0)
    }
    fn weight(packet : Int32, lane : Int32) -> UInt64 {
      let sign = (packet + lane) % 2
      ((sign << 15) |
      ((119 + (packet * 7 + lane) % 15) << 7) |
      ((packet * 13 + lane * 19) % 128)).to_uint64()
    }
    for node in replay.hw.nodes() {
      if node.kind() is Input(name) {
        put(controller, name, node.signal_type().width().bits(), 0UL)
      }
    }
    for
      (name, bits) in [
        ("clock", 1),
        ("first", 1),
        ("valid", 1),
        ("activation", 32),
        ("weight", 16),
      ] {
      put(mac, name, bits, 0UL)
    }
    put(controller, "reset", 1, 1UL)
    put(mac, "reset", 1, 1UL)
    replay.edge()
    mac.rising_edge("clock")
    let sums = Array::make(24, 0.0F)
    let expected : Map[Int32, UInt64] = Map([])
    let columns = 64
    let packets = 8 * columns
    let mut sent = 0
    let mut issued = 0
    let mut retired = 0
    let mut tick = 0
    let mut cancelled = false
    let mut first_tick = -1
    let mut last_tick = -1
    while retired < packets * width && tick < 20000 {
      // Cancel a partially used command with results already in flight.
      let clear = stalls && !cancelled && issued == 73
      if clear {
        cancelled = true
        sent = 0
        issued = 0
        retired = 0
        expected.clear()
        sums.fill(0.0F)
      }
      let present = sent < packets && (!stalls || tick % 17 != 0)
      let running = !stalls || tick % 41 < 38
      let column = sent / 8
      put(controller, "reset", 1, 0UL)
      put(controller, "clear", 1, if clear { 1UL } else { 0UL })
      put(controller, "running", 1, if running { 1UL } else { 0UL })
      put(controller, "input_valid", 1, if present { 1UL } else { 0UL })
      put(controller, "input_count", 2, width.to_uint64())
      put(controller, "input_row", 3, (sent % 8).to_uint64())
      put(controller, "input_first", 1, if column == 0 { 1UL } else { 0UL })
      put(
        controller,
        "input_last",
        1,
        if column == columns - 1 {
          1UL
        } else {
          0UL
        },
      )
      for v in 0..<3 {
        put(
          controller,
          "activation\{v}",
          32,
          activation(v, column).reinterpret_as_uint().to_uint64(),
        )
      }
      for i in 0..<32 {
        put(
          controller,
          "weight\{i}",
          32,
          weight(sent, 2 * i) | (weight(sent, 2 * i + 1) << 16),
        )
      }
      controller.settle()
      let take = present && get(controller, "input_ready") == 1UL
      let fire = get(controller, "issue") == 1UL
      if clear || !running {
        assert_false(fire || take)
      }
      if fire {
        let id = issued / width
        let v = issued % width
        let slot = id % 8 * 3 + v
        assert_true(id < sent)
        assert_eq(get(controller, "slot"), slot.to_uint64())
        assert_eq(get(controller, "ring"), slot.to_uint64())
        assert_eq(get(controller, "first"), if id < 8 { 1UL } else { 0UL })
        assert_eq(
          get(controller, "last"),
          if id >= packets - 8 {
            1UL
          } else {
            0UL
          },
        )
        let a = activation(v, id / 8)
        assert_eq(
          get(controller, "activation"),
          a.reinterpret_as_uint().to_uint64(),
        )
        for i in 0..<32 {
          assert_eq(
            get(controller, "mac_weight\{i}"),
            weight(id, 2 * i) | (weight(id, 2 * i + 1) << 16),
          )
        }
        let product = a *
          Float::reinterpret_from_uint(weight(id, 0).to_uint() << 16)
        sums[slot] = sums[slot] + product
        expected[tick + @qwen_layer.ORDERED_MAC_EDGES - 1] = sums[slot]
          .reinterpret_as_uint()
          .to_uint64()
        if issued == 0 {
          first_tick = tick
        }
        issued += 1
        last_tick = tick
      }
      put(mac, "reset", 1, if clear { 1UL } else { 0UL })
      put(mac, "valid", 1, if fire { 1UL } else { 0UL })
      put(mac, "first", 1, get(controller, "first"))
      put(mac, "activation", 32, get(controller, "activation"))
      put(mac, "weight", 16, get(controller, "mac_weight0") & 65535UL)
      replay.edge()
      mac.rising_edge("clock")
      if take {
        sent += 1
      }
      if expected.get(tick) is Some(bits) {
        assert_eq(get(mac, "result_valid"), 1UL)
        assert_eq(
          get(mac, "result"),
          bits,
          msg="width \{width}, retirement \{retired}",
        )
        retired += 1
      } else {
        assert_eq(get(mac, "result_valid"), 0UL)
      }
      tick += 1
    }
    assert_eq(sent, packets)
    assert_eq(issued, packets * width)
    assert_eq(retired, issued)
    assert_eq(stalls, cancelled)
    if !stalls {
      assert_eq(last_tick - first_tick + 1, 24 * columns - 3 + width)
    }
    println(
      "TRIPLE24 width=\{width} stalls=\{stalls} packets=\{sent} issues=\{issued} span=\{last_tick-first_tick+1} retired=\{retired}",
    )
  }
}

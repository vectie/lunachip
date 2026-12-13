///|
test "pipelined bank fill sustains consecutive packets and cancels queued writes on reset" {
  let modules = [(false, false), (true, false), (true, true)].map(options => {
    eager_weight_fixture(
      true,
      pipeline_weight_fill=options.0,
      pipeline_matrix_ports=options.1,
    )
  })
  let units = modules.map(m => @sim.Simulator::prepare(m))
  fn set(
    s : @sim.Simulator,
    name : String,
    width : Int32,
    value : UInt64,
  ) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    for s in units {
      set(s, name, width, value)
    }
  }
  fn edge() -> Unit raise {
    for s in units {
      s.rising_edge("clock")
    }
  }
  fn data(
    bank : Int32,
    slot : Int32,
    row : Int32,
    packet : Int32,
    word : Int32,
  ) -> UInt64 {
    (bank.to_uint64() << 29) |
    (slot.to_uint64() << 26) |
    (row.to_uint64() << 20) |
    (packet.to_uint64() << 16) |
    (word.to_uint64() << 8) |
    (word + 1).to_uint64()
  }
  for node in modules[0].nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  put("reset", 1, 1UL)
  edge()
  put("reset", 1, 0UL)
  // Controls in this fixture are registers; present the next row metadata
  // alongside the current packet. Exercise every rotation, both banks,
  // the first/last row groups and all eight 128-byte packets per 1 KiB row.
  for step in 0..<=2048 {
    let next = if step < 2048 { step } else { 2047 }
    let next_slot = if next / 512 % 2 == 0 { 0 } else { 7 }
    put("o_bank", 1, (next / 1024).to_uint64())
    put("p_lane", 9, (next_slot * 64 + next % 64).to_uint64())
    put("packet_in_row", 3, (next / 64 % 8).to_uint64())
    put("accept", 1, if step == 0 { 0UL } else { 1UL })
    let current = if step == 0 { 0 } else { step - 1 }
    let slot = if current / 512 % 2 == 0 { 0 } else { 7 }
    for word in 0..<32 {
      put(
        "ddr_response_data" + (if word == 0 { "" } else { word.to_string() }),
        32,
        data(current / 1024, slot, current % 64, current / 64 % 8, word),
      )
    }
    edge()
  }
  put("accept", 1, 0UL)
  for _ in 0..<3 {
    edge()
  }
  put("state", 5, 20UL)
  put("healthy", 1, 1UL)
  put("credit", 1, 1UL)
  for step in 0..<=2050 {
    let next = if step < 2048 { step } else { 2047 }
    put("o_active", 1, (next / 1024).to_uint64())
    put("ordered_slot", 3, if next / 512 % 2 == 0 { 0UL } else { 7UL })
    put("p_index", 10, (next % 512).to_uint64())
    edge()
    for unit, s in units {
      let current = step - (if unit == 2 { 3 } else { 1 })
      if current < 0 || current >= 2048 {
        continue
      }
      let column = current % 512
      let slot = if current / 512 % 2 == 0 { 0 } else { 7 }
      assert_eq(s.output("valid").value_bits(), 1UL)
      for row in 0..<64 {
        let expected = data(
          current / 1024,
          slot,
          row,
          column / 64,
          column / 2 % 32,
        )
        let expected = (expected >> (16 * (column % 2))) & 65535UL
        let actual = s.output("weight" + row.to_string())
        assert_true(actual.is_fully_known())
        assert_eq(
          actual.value_bits(),
          expected,
          msg="row=\{row} column=\{column} slot=\{slot}",
        )
      }
    }
  }
  // Reset after capture but before RAM commit must discard the queued packet.
  // The other instance remains the reference for its original stored values.
  let piped = units[1]
  for queued_edges in [1, 2] {
    set(piped, "state", 5, 0UL)
    set(piped, "o_bank", 1, 0UL)
    set(piped, "p_lane", 9, 0UL)
    set(piped, "packet_in_row", 3, 0UL)
    piped.rising_edge("clock")
    set(piped, "accept", 1, 1UL)
    for word in 0..<32 {
      set(
        piped,
        "ddr_response_data" + (if word == 0 { "" } else { word.to_string() }),
        32,
        0xffffffffUL,
      )
    }
    piped.rising_edge("clock")
    set(piped, "accept", 1, 0UL)
    if queued_edges == 2 {
      piped.rising_edge("clock")
    }
    set(piped, "reset", 1, 1UL)
    set(piped, "accept", 1, 0UL)
    piped.rising_edge("clock")
    set(piped, "reset", 1, 0UL)
    for _ in 0..<3 {
      piped.rising_edge("clock")
    }
    set(piped, "state", 5, 20UL)
    set(piped, "o_active", 1, 0UL)
    set(piped, "ordered_slot", 3, 0UL)
    for column in 0..<64 {
      set(piped, "p_index", 10, column.to_uint64())
      piped.rising_edge("clock")
      piped.rising_edge("clock")
      for row in 0..<64 {
        let expected = (data(0, 0, row, 0, column / 2) >> (16 * (column % 2))) &
          65535UL
        assert_eq(
          piped.output("weight" + row.to_string()).value_bits(),
          expected,
        )
      }
    }
  }
  let read_pipe = units[2]
  set(read_pipe, "reset", 1, 1UL)
  read_pipe.rising_edge("clock")
  assert_eq(read_pipe.output("valid").value_bits(), 0UL)
  set(read_pipe, "reset", 1, 0UL)
  set(read_pipe, "state", 5, 0UL)
  for _ in 0..<3 {
    read_pipe.rising_edge("clock")
    assert_eq(read_pipe.output("valid").value_bits(), 0UL)
  }
}

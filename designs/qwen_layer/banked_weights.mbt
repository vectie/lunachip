///|
// At each stage a shared selector bit rotates an entire vector by 2^stage.
fn rotate_weight_lanes(
  b : @wire.ModuleBuilder,
  words : Array[@wire.Signal],
  selector : @wire.Signal,
  stages : Int32,
  subtract~ : Bool,
  start_stage~ : Int32 = 0,
) -> Array[@wire.Signal] raise {
  let mut result = words
  for stage in start_stage..<stages {
    let distance = 1 << stage
    let offset = if subtract { words.length() - distance } else { distance }
    let select = bit(b, selector, stage)
    let previous = result
    result = Array::makei(words.length(), i => {
      b.mux(select, previous[(i + offset) % words.length()], previous[i])
    })
  }
  result
}

///|
// In each 64-column segment, pair p in row r lives in bank (r+p) mod 64.
// Longer stripes prepend the segment index to the pair address. One packet
// writes 16 or 32 distinct banks. An issue reads all 64 rows in parallel.
fn banked_weights(
  m : Machine,
  inputs : Map[String, @wire.Signal],
  accept : @wire.Signal,
  issue : @wire.Signal,
  select_high : @wire.Signal,
) -> Array[@wire.Signal] raise {
  let b = m.b
  // RAM reads have no externally committed side effect. During a credit
  // stall reread the current address; the independently registered issue bit
  // still controls consumption. Reset must suppress the initial read before
  // the state/address registers are known. Keep protocol, health and credit
  // off this high-fanout BRAM enable path.
  let reading = if m.eager_weight_reads {
    all(b, [b.bit_not(b.reset_asserted(m.rs)), m.is_state(20UL)])
  } else {
    issue
  }
  let subtile = if m.subtile_weights {
    Some(subtile_fill_location(m))
  } else {
    None
  }
  let row = if subtile is Some((row, _)) {
    row
  } else if m.context16 {
    cat(b, field(b, m.v("p_lane"), 8, 0), bit(b, m.v("packet_in_row"), 2))
  } else {
    m.v("p_lane")
  }
  let packet_words = if m.prefetch256 { 32 } else { 16 }
  let packet_position = if m.prefetch256 {
    Some(
      if subtile is Some((_, segment)) {
        b.zero_extend(segment, 4)
      } else {
        m.v("packet_in_row")
      },
    )
  } else {
    None
  }
  let packet = Array::makei(packet_words, i => {
    inputs[if i == 0 {
      "ddr_response_data"
    } else {
      "ddr_response_data" + i.to_string()
    }]
  })
  let stages = if m.prefetch256 { 5 } else { 4 }
  let first = rotate_weight_lanes(
    b,
    packet,
    row,
    if m.pipeline_weight_fill {
      2
    } else {
      stages
    },
    subtract=true,
  )
  // Cut the global return mux plus bank rotation, then register each bank's
  // complete write command next to its RAM. Valid tokens travel with both
  // stages; row/bank counters may advance on every incoming packet.
  let (write_words, row, accept, fill_bank, packet_in_row) = if m.pipeline_weight_fill {
    let row = b.register_in(m.d, row)
    let first = first.map(x => b.register_in(m.d, x))
    (
      rotate_weight_lanes(b, first, row, stages, subtract=true, start_stage=2),
      row,
      b.register_in(m.d, accept, reset=m.reset),
      b.register_in(m.d, m.v("o_bank")),
      Some(b.register_in(m.d, packet_position.unwrap())),
    )
  } else {
    (
      first,
      row,
      accept,
      m.v("o_bank"),
      if m.prefetch256 {
        packet_position
      } else {
        None
      },
    )
  }
  let row_in_half = if m.paired_rows { field(b, row, 5, 0) } else { row }
  let pair = field(b, m.v("p_index"), 5, 1)
  let read_address = cat(
    b,
    if m.ordered_array {
      cat(
        b,
        m.v("o_active"),
        if m.dual_vector {
          b.truncate(m.v("ordered_slot"), 3)
        } else {
          m.v("ordered_slot")
        },
      )
    } else if m.paired_rows {
      cat(b, m.v("o_active"), m.v("p_issue_gap"))
    } else {
      m.v("o_active")
    },
    if m.ordered_array {
      field(
        b,
        m.v("p_index"),
        if m.stripe512 && !m.context16 {
          8
        } else {
          7
        },
        1,
      )
    } else if m.full_rows {
      field(b, m.v("p_index"), 9, 1)
    } else if m.prefetch256 {
      field(b, m.v("p_index"), 7, 1)
    } else {
      pair
    },
  )
  let values = Array::makei(64, bank => {
    let address = b.sub(u(b, 6, bank.to_uint64()), row_in_half)
    let writing = all(b, [
      accept,
      b.bit_not(bit(b, address, 5)),
      if m.prefetch256 {
        b.constant(@wire.bits(1), 1UL)
      } else {
        b.equal(bit(b, address, 4), bit(b, m.v("fill"), 4))
      },
    ])
    let ram = b.synchronous_memory(
      "matrix_bank_" + bank.to_string(),
      @wire.uint(32),
      if m.dual_vector {
        2048
      } else if m.stripe512 {
        4096
      } else if m.full_rows {
        2048
      } else if m.paired_rows {
        512
      } else if m.prefetch256 {
        256
      } else {
        64
      },
      m.d,
      read_write_policy=ReadOld,
      multi_write_policy=Reject,
    )
    let write_address = cat(
      b,
      if m.ordered_array {
        cat(
          b,
          fill_bank,
          field(b, row, if m.dual_vector { 8 } else { m.lane_width - 1 }, 6),
        )
      } else if m.paired_rows {
        cat(b, fill_bank, bit(b, row, 6))
      } else {
        fill_bank
      },
      if m.ordered_array {
        cat(
          b,
          field(
            b,
            packet_in_row.unwrap(),
            if m.stripe512 && !m.context16 {
              2
            } else {
              1
            },
            0,
          ),
          field(b, address, 4, 0),
        )
      } else if m.prefetch256 {
        cat(b, packet_in_row.unwrap(), field(b, address, 4, 0))
      } else {
        field(b, address, 4, 0)
      },
    )
    let word = write_words[bank % packet_words]
    let (write_address, word, writing) = if m.pipeline_weight_fill {
      (
        b.register_in(m.d, write_address, enable=writing),
        b.register_in(m.d, word, enable=writing),
        b.bit_and(
          b.register_in(m.d, writing, reset=m.reset),
          b.bit_not(b.reset_asserted(m.rs)),
        ),
      )
    } else {
      (write_address, word, writing)
    }
    b.memory_write(ram, "ddr", write_address, word, enable=writing)
    let data = b.memory_read(
      ram,
      "weight",
      read_address,
      enable=reading,
      enable_behavior=HoldLast,
    )
    b.mux(select_high, field(b, data, 31, 16), field(b, data, 15, 0))
  })
  let delayed_pair = b.register_in(m.d, pair, reset=m.reset)
  if m.pipeline_matrix_ports {
    // Capture beside each BRAM before any cross-bank rotation. Pair and all
    // MAC issue tags receive the same extra edge; one issue per edge remains.
    let values = values.map(x => b.register_in(m.d, x))
    let delayed_pair = b.register_in(m.d, delayed_pair)
    let partial = rotate_weight_lanes(
      b,
      values,
      delayed_pair,
      3,
      subtract=false,
    )
    rotate_weight_lanes(
      b,
      partial.map(x => b.register_in(m.d, x)),
      b.register_in(m.d, delayed_pair),
      5,
      subtract=false,
      start_stage=3,
    )
  } else {
    rotate_weight_lanes(b, values, delayed_pair, 5, subtract=false)
  }
}

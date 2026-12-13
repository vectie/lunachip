///|
fn ordered_input(
  m : Machine,
  name : String,
  width : Int32,
) -> @wire.Signal raise {
  let port = m.b.input(
    name,
    if width == 1 {
      @wire.bits(1)
    } else {
      @wire.uint(width)
    },
  )
  m.b.input_timing(port, SampledIn(m.d.id()))
  port
}

///|
// The issue port follows the synchronous activation and bank RAM reads by one
// core edge, or three with pipelined bank ports. The 32-entry clock bridge's
// programmable-full threshold of 16 reserves space for all in-flight issues
// plus its own ingress register; the extra stage must not reduce issue rate.
fn ordered_row_interface(
  m : Machine,
  weights : Array[@wire.Signal],
  activation : @wire.Signal,
  issue : @wire.Signal,
  last_column : @wire.Signal,
  last_row : @wire.Signal,
  long_stripe : @wire.Signal,
  stripe512 : @wire.Signal?,
  live : @wire.Signal,
  bad : @wire.Signal,
  healthy : @wire.Signal,
  write_step : @wire.Signal,
  row_write4~ : Bool = false,
  second_activation~ : @wire.Signal? = None,
  third_activation~ : @wire.Signal? = None,
) -> (@wire.Signal, Array[@wire.Signal], @wire.Signal) raise {
  let b = m.b
  fn output(name : String, value : @wire.Signal) -> Unit raise {
    let port = b.output(name, value.signal_type())
    b.output_timing(port, ProducedIn(m.d.id()))
    b.connect(port, value)
  }
  let slot = m.v("ordered_slot")
  let slot_width = if m.context16 { 4 } else { 3 }
  let last_slot = field(b, last_row, m.lane_width - 1, 6)
  let retired_last_slot = if m.triple_vector {
    triple_slot(m, last_slot, triple_last_context(m))
  } else if m.dual_vector {
    b.mux(
      dual_vector_selected(m),
      b.bit_or(b.shift_left(last_slot, u(b, 1, 1UL)), u(b, slot_width, 1UL)),
      last_slot,
    )
  } else {
    last_slot
  }
  // Distribute 1/2/4/8 row contexts evenly around the 18-edge feedback loop.
  let index = if m.context16 {
    b.mux(
      bit(b, last_slot, 3),
      slot,
      b.mux(
        bit(b, last_slot, 2),
        b.shift_left(slot, u(b, 2, 1UL)),
        b.mux(
          bit(b, last_slot, 1),
          b.shift_left(slot, u(b, 2, 2UL)),
          b.shift_left(slot, u(b, 2, 3UL)),
        ),
      ),
    )
  } else {
    b.mux(
      bit(b, last_slot, 2),
      slot,
      b.mux(
        bit(b, last_slot, 1),
        b.shift_left(slot, u(b, 2, 1UL)),
        b.shift_left(slot, u(b, 2, 2UL)),
      ),
    )
  }
  let phase = if m.context16 {
    b.add(
      b.zero_extend(index, 5),
      b.zero_extend(b.reinterpret(bit(b, index, 3), @wire.uint(1)), 5),
    )
  } else {
    b.add(
      b.shift_left(b.zero_extend(index, 5), u(b, 1, 1UL)),
      b.zero_extend(b.reinterpret(bit(b, index, 2), @wire.uint(1)), 5),
    )
  }
  let first = b.bit_and(
    b.equal(m.v("p_chunk"), u(b, 32, 0UL)),
    b.equal(m.v("p_index"), u(b, 10, 0UL)),
  )
  let issued = b.register_in(m.d, issue, reset=m.reset)
  output(
    "mac_issue",
    if m.pipeline_matrix_ports {
      b.register_in(
        m.d,
        b.register_in(m.d, issued, reset=m.reset),
        reset=m.reset,
      )
    } else {
      issued
    },
  )
  for
    (name, value) in [
      ("mac_slot", slot),
      ("mac_phase", phase),
      ("mac_first", first),
      ("mac_last", last_column),
    ] {
    let value = b.register_in(m.d, value)
    output(
      name,
      if m.pipeline_matrix_ports {
        b.register_in(m.d, b.register_in(m.d, value))
      } else {
        value
      },
    )
  }
  output(
    "mac_activation",
    if m.pipeline_matrix_ports {
      b.register_in(m.d, b.register_in(m.d, activation))
    } else {
      activation
    },
  )
  if m.dual_vector {
    let other = second_activation.unwrap()
    output("mac_activation1", b.register_in(m.d, b.register_in(m.d, other)))
    if m.triple_vector {
      output(
        "mac_activation2",
        b.register_in(m.d, b.register_in(m.d, third_activation.unwrap())),
      )
      let count = b.add(triple_last_context(m), u(b, 2, 1UL))
      output(
        "mac_count",
        b.register_in(m.d, b.register_in(m.d, b.register_in(m.d, count))),
      )
    } else {
      output(
        "mac_pair",
        b.register_in(
          m.d,
          b.register_in(m.d, b.register_in(m.d, dual_vector_selected(m))),
        ),
      )
    }
  }
  for i, weight in weights {
    output("mac_weight" + i.to_string(), weight)
  }
  output("mac_flush", either(b, [bad, b.bit_not(healthy), m.is_state(15UL)]))
  let fault = ordered_input(m, "mac_fault", 1)
  m.jump(b.bit_and(live, fault), 15UL)
  m.set("error", b.bit_and(live, fault), 4UL)
  let permit = all(b, [
    live,
    healthy,
    b.bit_not(bad),
    b.bit_not(fault),
    either(b, [m.is_state(20UL), m.is_state(21UL)]),
  ])
  let ret = b.bit_and(ordered_input(m, "mac_retire", 1), permit)
  let row_slot = ordered_input(
    m,
    "mac_retired_slot",
    if m.triple_vector {
      5
    } else {
      slot_width
    },
  )
  let result_words = Array::makei(64, i => {
    ordered_input(m, "mac_sum" + i.to_string(), 32)
  })
  let (ret, row_slot, result_words) = if m.pipeline_matrix_ports {
    capture_ordered_result(b, m.d, m.reset, ret, permit, row_slot, result_words)
  } else {
    (ret, row_slot, result_words)
  }
  let lanes = b.mux(
    b.equal(last_row, u(b, m.lane_width, 15UL)),
    u(b, 32, 16UL),
    b.mux(
      b.equal(last_row, u(b, m.lane_width, 31UL)),
      u(b, 32, 32UL),
      u(b, 32, 64UL),
    ),
  )
  let count = b.shift_left(
    lanes,
    if stripe512 is Some(w) {
      b.mux(
        w,
        u(b, 4, if m.context16 { 8UL } else { 9UL }),
        b.mux(long_stripe, u(b, 4, 8UL), u(b, 4, 6UL)),
      )
    } else {
      b.mux(long_stripe, u(b, 4, 8UL), u(b, 4, 6UL))
    },
  )
  m.put("products", ret, b.add(m.v("products"), count))
  // State 22 primes row zero (two edges with the result-selection register).
  // The pipelined mux selects the following row while writing the current
  // one, so its synchronous RAM needs two-row lookahead at slot boundaries.
  let write = m.v("p_write")
  let next_address = b.mux(
    m.is_state(23UL),
    field(
      b,
      b.add(
        write,
        if m.pipeline_matrix_ports {
          b.shift_left(write_step, u(b, 1, 1UL))
        } else {
          write_step
        },
      ),
      m.lane_width - 1,
      6,
    ),
    u(b, slot_width, 0UL),
  )
  let next_address = if m.triple_vector {
    triple_slot(m, next_address, m.v("write_context"))
  } else {
    next_address
  }
  let words = Array::makei(64, i => {
    let mem = b.synchronous_memory(
      "ordered_result_" + i.to_string(),
      @wire.uint(32),
      if m.triple_vector {
        32
      } else if m.context16 {
        16
      } else {
        8
      },
      m.d,
      read_write_policy=ReadOld,
      multi_write_policy=Reject,
    )
    b.memory_write(mem, "retire", row_slot, result_words[i], enable=ret)
    b.memory_read(
      mem,
      "writeback",
      next_address,
      enable=all(b, [
        b.bit_not(b.reset_asserted(m.rs)),
        either(b, [m.is_state(22UL), m.is_state(23UL)]),
      ]),
      enable_behavior=HoldLast,
    )
  })
  let selection = if m.pipeline_matrix_ports {
    b.mux(m.is_state(23UL), b.add(write, write_step), u(b, m.lane_width, 0UL))
  } else {
    write
  }
  let high_selection = if m.pipeline_matrix_ports {
    Some(b.register_in(m.d, field(b, selection, 5, 3)))
  } else {
    None
  }
  let selected = ordered_result_select(
    b,
    m.d,
    words,
    selection,
    high_selection,
    row_write4~,
  )
  (b.bit_and(ret, b.equal(row_slot, retired_last_slot)), selected, fault)
}

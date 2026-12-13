///|
// One append-only group per scratch region. Entries keep the original context
// and DDR destination. A new region cannot take ownership until every burst
// has received B. Counters never wrap within a group (three TV31 entries).
fn logits_registers(m : Machine) -> Unit raise {
  for
    (name, width) in [
      ("wb_count", 2),
      ("wb_head", 2),
      ("wb_bank", 1),
      ("wb_phase", 2),
      ("wb_ctx", 2),
      ("wb_addr", 32),
      ("wb_block", 6),
      ("wb_lane", 6),
      ("wb_index", 6),
      ("wb_index2", 6),
      ("wb_valid", 1),
      ("wb_fill", 1),
      ("wb_start", 1),
      ("wb_ack", 1),
      ("wb_committed", 32),
    ] {
    ignore(m.reg(name, width))
  }
  for c in 0..<3 {
    for (name, width) in [("wb_target", 32), ("wb_owner", 2), ("wb_value", 32)] {
      ignore(m.reg(name + c.to_string(), width))
    }
  }
}

///|
fn wb_busy(m : Machine) -> @wire.Signal raise {
  m.b.not_equal(m.v("wb_count"), u(m.b, 2, 0UL))
}

///|
fn wb_store(m : Machine) -> @wire.Signal raise {
  let b = m.b
  all(b, [
    m.is_op(15UL),
    b.equal(m.v("flags"), u(b, 32, 0UL)),
    b.equal(m.v("n"), u(b, 32, 4096UL)),
    b.equal(field(b, m.v("a"), 31, 13), u(b, 19, 2UL)),
    b.equal(field(b, m.v("a"), 11, 0), u(b, 12, 0UL)),
    b.equal(field(b, m.v("ddr"), 31, 28), u(b, 4, 6UL)),
    b.equal(field(b, m.v("ddr"), 7, 0), u(b, 8, 0UL)),
    b.less_equal(m.v("ddr"), u(b, 32, 0x6fffc000UL)),
  ])
}

///|
// When occupied, only append another store of this bank or run a disjoint
// head matrix. Its weights are below 1 GiB, map at 0x7ff00000, and all
// activations at 1024..2047. A 512-aligned tile stays inside one 4K bank.
fn wb_decode(m : Machine) -> @wire.Signal raise {
  let b = m.b
  let append = all(b, [
    wb_store(m),
    b.equal(bit(b, m.v("a"), 12), m.v("wb_bank")),
    b.less_than(m.v("wb_count"), u(b, 2, 3UL)),
  ])
  let independent = all(b, [
    triple_matrix_selected(m),
    b.equal(m.v("a"), u(b, 32, 1024UL)),
    b.equal(m.v("k"), u(b, 32, 1024UL)),
    b.equal(m.v("n"), u(b, 32, 512UL)),
    b.equal(field(b, m.v("dst"), 31, 13), u(b, 19, 2UL)),
    b.equal(field(b, m.v("dst"), 8, 0), u(b, 9, 0UL)),
    b.not_equal(bit(b, m.v("dst"), 12), m.v("wb_bank")),
    b.equal(field(b, m.v("ddr"), 31, 30), u(b, 2, 0UL)),
  ])
  let permit = b.register_in(m.d, b.bit_or(append, independent), reset=m.reset)
  b.bit_and(m.is_state(3UL), b.bit_or(b.bit_not(wb_busy(m)), permit))
}

///|
fn wb_read(m : Machine) -> @wire.Signal raise {
  m.b.equal(m.v("wb_phase"), u(m.b, 2, 1UL))
}

///|
// One of the two existing scratch replicas is idle for each context during
// a three-position GEMV. Select a word only after the synchronous RAM read.
fn wb_words(
  m : Machine,
  context : Int32,
  words : Array[@wire.Signal],
) -> Unit raise {
  let b = m.b
  let high = bit(b, m.v("wb_index"), 1)
  let low = bit(b, m.v("wb_index"), 0)
  let value = b.mux(
    high,
    b.mux(low, words[3], words[2]),
    b.mux(low, words[1], words[0]),
  )
  m.next["wb_value" + context.to_string()] = value
}

///|
fn wb_stream(
  m : Machine,
  start : @wire.Signal,
  healthy : @wire.Signal,
) -> Unit raise {
  let b = m.b
  let count = m.v("wb_count")
  let head = m.v("wb_head")
  let idle = b.equal(m.v("wb_phase"), u(b, 2, 0UL))
  let has = b.less_than(head, count)
  let take = b.bit_and(idle, has)
  let read = wb_read(m)
  let ack = ordered_input(m, "wb_done", 1)
  m.next["wb_ack"] = b.bit_and(ack, b.equal(m.v("wb_phase"), u(b, 2, 2UL)))
  let ok = m.v("wb_ack")
  let end_block = b.equal(m.v("wb_block"), u(b, 6, 63UL))
  let last = b.bit_and(ok, end_block)
  for c in 0..<3 {
    let select = b.bit_and(take, b.equal(head, u(b, 2, c.to_uint64())))
    m.put("wb_ctx", select, m.v("wb_owner" + c.to_string()))
    m.put("wb_addr", select, m.v("wb_target" + c.to_string()))
  }
  m.set("wb_phase", take, 1UL)
  m.set("wb_block", take, 0UL)
  increment(m, "wb_lane", read, 1UL)
  m.set(
    "wb_phase",
    b.bit_and(read, b.equal(m.v("wb_lane"), u(b, 6, 63UL))),
    2UL,
  )
  m.next["wb_index"] = m.v("wb_lane")
  m.next["wb_index2"] = m.v("wb_index")
  m.next["wb_valid"] = read
  m.next["wb_fill"] = m.v("wb_valid")
  m.next["wb_start"] = b.bit_and(
    m.v("wb_fill"),
    b.equal(m.v("wb_index2"), u(b, 6, 63UL)),
  )
  m.put("wb_phase", ok, b.mux(end_block, u(b, 2, 0UL), u(b, 2, 1UL)))
  increment(m, "wb_block", ok, 1UL)
  increment(m, "wb_addr", ok, 256UL)
  increment(m, "wb_head", last, 1UL)
  increment(m, "wb_committed", ok, 64UL)
  m.set("wb_committed", start, 0UL)
  let live = all(b, [
    healthy,
    b.bit_not(b.reset_asserted(m.rs)),
    b.bit_not(m.is_state(15UL)),
  ])
  let matrix = either(b, [
    m.is_state(18UL),
    m.is_state(20UL),
    m.is_state(21UL),
    m.is_state(22UL),
    m.is_state(23UL),
  ])
  for
    (name, value) in [
      ("wb_owner", wb_busy(m)),
      ("wb_start", b.bit_and(live, m.v("wb_start"))),
      ("wb_address", m.v("wb_addr")),
      ("wb_overlap", all(b, [live, m.v("wb_fill"), matrix])),
      ("wb_matrix_ack", all(b, [live, ok, matrix])),
      ("wb_retire", b.bit_and(live, ok)),
      ("wb_fence", all(b, [m.is_state(3UL), b.bit_not(wb_decode(m))])),
    ] {
    let p = b.output(name, value.signal_type())
    b.output_timing(p, ProducedIn(m.d.id()))
    b.connect(p, value)
  }
}

///|
fn wb_admit(m : Machine, accepted : @wire.Signal) -> Unit raise {
  let b = m.b
  let push = b.bit_and(accepted, wb_store(m))
  let count = m.v("wb_count")
  let clear = all(b, [
    b.equal(m.v("wb_phase"), u(b, 2, 0UL)),
    b.equal(m.v("wb_head"), count),
    b.bit_not(push),
  ])
  m.set("wb_head", clear, 0UL)
  m.set("wb_count", clear, 0UL)
  increment(m, "wb_count", push, 1UL)
  m.put("wb_bank", push, bit(b, m.v("a"), 12))
  for c in 0..<3 {
    let capture = b.bit_and(push, b.equal(count, u(b, 2, c.to_uint64())))
    m.put("wb_owner" + c.to_string(), capture, b.truncate(m.v("reserved15"), 2))
    m.put("wb_target" + c.to_string(), capture, m.v("ddr"))
  }
  m.jump(push, 13UL)
}

///|
fn wb_mux(
  m : Machine,
  name : String,
  normal : @wire.Signal,
  healthy : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  let lane = m.v("wb_index2")
  fn live() -> @wire.Signal raise {
    all(b, [
      healthy,
      b.bit_not(b.reset_asserted(m.rs)),
      b.bit_not(m.is_state(15UL)),
    ])
  }
  let side = match name {
    "store_fill_valid" => b.bit_and(m.v("wb_fill"), live())
    "store_fill_index" => lane
    "store_word" =>
      b.mux(
        bit(b, m.v("wb_ctx"), 1),
        m.v("wb_value2"),
        b.mux(bit(b, m.v("wb_ctx"), 0), m.v("wb_value1"), m.v("wb_value0")),
      )
    "store_commit_valid" => b.bit_and(m.v("wb_ack"), live())
    "store_commit_address" =>
      cat(b, field(b, m.v("wb_addr"), 31, 8), cat(b, lane, u(b, 2, 0UL)))
    _ => fail("writeback signal")
  }
  b.mux(wb_busy(m), side, normal)
}

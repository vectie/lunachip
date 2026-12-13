///|
// DPF1 owns one future stripe in the existing weight banks. The target is
// the immediately following descriptor in the same START/program window.
fn descriptor_prefetch_registers(m : Machine) -> Unit raise {
  for
    (name, width) in [
      ("dp_hint", 1),
      ("dp_hint_address", 32),
      ("dp_hint_rows", 32),
      ("dp_hint_columns", 32),
      ("dp_valid", 1),
      ("dp_filled", 1),
      ("dp_address", 32),
      ("dp_rows", 32),
      ("dp_columns", 32),
      ("dp_pc", 11),
      ("dp_bank", 1),
    ] {
    ignore(m.reg(name, width))
  }
}

///|
fn descriptor_hint_valid(m : Machine) -> @wire.Signal raise {
  let b = m.b
  let address = m.v("reserved12")
  let end = b.add(b.zero_extend(address, 33), u(b, 33, 524288UL))
  all(b, [
    m.is_op(4UL),
    b.equal(m.v("flags"), u(b, 32, 8UL)),
    b.equal(m.v("reserved11"), u(b, 32, 0x44504631UL)),
    b.equal(m.v("reserved15"), u(b, 32, 8UL)),
    b.equal(m.v("reserved14"), m.v("k")),
    either(b, [1024UL, 2048UL, 3072UL].map(k => b.equal(m.v("k"), u(b, 32, k)))),
    b.equal(field(b, m.v("n"), 9, 0), u(b, 10, 0UL)),
    b.greater_equal(m.v("n"), u(b, 32, 1024UL)),
    b.less_equal(m.v("n"), u(b, 32, 4096UL)),
    b.equal(field(b, m.v("reserved13"), 9, 0), u(b, 10, 0UL)),
    b.greater_equal(m.v("reserved13"), u(b, 32, 1024UL)),
    b.less_equal(m.v("reserved13"), u(b, 32, 4096UL)),
    b.equal(field(b, address, 10, 0), u(b, 11, 0UL)),
    b.less_equal(end, u(b, 33, 0x7ff00000UL)),
    b.less_than(
      b.add(b.zero_extend(m.v("pc"), 12), u(b, 12, 1UL)),
      m.v("limit"),
    ),
  ])
}

///|
fn descriptor_target_matches(m : Machine) -> @wire.Signal raise {
  let b = m.b
  all(b, [
    m.is_op(4UL),
    b.equal(m.v("pc"), m.v("dp_pc")),
    b.equal(m.v("ddr"), m.v("dp_address")),
    b.equal(m.v("n"), m.v("dp_rows")),
    b.equal(m.v("k"), m.v("dp_columns")),
    b.equal(m.v("flags"), u(b, 32, 8UL)),
  ])
}

///|
fn descriptor_tail_valid(m : Machine) -> @wire.Signal raise {
  let b = m.b
  let empty = all(
    b,
    [11, 12, 13, 14, 15].map(i => {
      b.equal(m.v("reserved" + i.to_string()), u(b, 32, 0UL))
    }),
  )
  all(b, [
    b.bit_or(empty, descriptor_hint_valid(m)),
    b.bit_or(b.bit_not(m.v("dp_valid")), descriptor_target_matches(m)),
  ])
}

///|
// Only fill geometry is shadowed. Compute still retires the original N/K.
// This keeps in-flight packets independent of fields overwritten by fetch.
fn descriptor_fill_field(m : Machine, name : String) -> @wire.Signal raise {
  if !m.descriptor_prefetch {
    return m.v(name)
  }
  let target = match name {
    "n" => m.v("dp_rows")
    "k" => m.v("dp_columns")
    "ddr" => m.v("dp_address")
    "flags" => u(m.b, 32, 8UL)
    _ => fail("unsupported descriptor fill field")
  }
  m.b.mux(m.v("dp_valid"), target, m.v(name))
}

///|
fn descriptor_loader_live(
  m : Machine,
  compute : @wire.Signal,
) -> @wire.Signal raise {
  if !m.descriptor_prefetch {
    return compute
  }
  let b = m.b
  b.bit_or(
    compute,
    all(b, [
      b.bit_not(b.reset_asserted(m.rs)),
      m.v("dp_valid"),
      either(b, [
        m.is_state(1UL),
        m.is_state(2UL),
        m.is_state(3UL),
        m.is_state(13UL),
      ]),
    ]),
  )
}

///|
fn descriptor_fill_row_major(m : Machine) -> @wire.Signal raise {
  let original = row_major_weights(m)
  if m.descriptor_prefetch {
    m.b.bit_or(m.v("dp_valid"), original)
  } else {
    original
  }
}

///|
// Return the fresh-initialization token. A hit preserves all fill cursors,
// bank-full/ready bits and in-flight writes, even if adoption and fill coincide.
fn descriptor_prefetch_adopt(
  m : Machine,
  fast : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  let hit = b.bit_and(fast, m.v("dp_valid"))
  m.put("o_active", hit, m.v("dp_bank"))
  m.set("dp_valid", hit, 0UL)
  m.put("dp_hint", fast, b.equal(m.v("reserved11"), u(b, 32, 0x44504631UL)))
  m.put("dp_hint_address", fast, m.v("reserved12"))
  m.put("dp_hint_rows", fast, m.v("reserved13"))
  m.put("dp_hint_columns", fast, m.v("reserved14"))
  b.bit_and(fast, b.bit_not(m.v("dp_valid")))
}

///|
// Called after ordinary cursor advancement. Only the current descriptor's
// terminal fill can transfer the cursor to the admitted future target.
fn descriptor_prefetch_advance(
  m : Machine,
  filled : @wire.Signal,
  terminal : @wire.Signal,
) -> Unit raise {
  let b = m.b
  let cross = all(b, [
    filled,
    terminal,
    m.v("dp_hint"),
    b.bit_not(m.v("dp_valid")),
  ])
  m.set("dp_hint", cross, 0UL)
  m.set("dp_valid", cross, 1UL)
  m.set("dp_filled", b.bit_and(filled, m.v("dp_valid")), 1UL)
  m.set("dp_filled", cross, 0UL)
  m.put("dp_address", cross, m.v("dp_hint_address"))
  m.put("dp_rows", cross, m.v("dp_hint_rows"))
  m.put("dp_columns", cross, m.v("dp_hint_columns"))
  m.put("dp_pc", cross, b.add(m.v("pc"), u(b, 11, 1UL)))
  m.put("dp_bank", cross, b.bit_not(m.v("o_bank")))
  for name in ["p_address", "prefetch_stripe_base", "prefetch_group_base"] {
    m.put(name, cross, m.v("dp_hint_address"))
  }
  m.set("prefetch_row", cross, 0UL)
  m.set("prefetch_chunk", cross, 0UL)
  m.set("o_state", cross, 3UL)
}

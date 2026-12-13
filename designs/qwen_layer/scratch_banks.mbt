///|
// The scalar selected read and its bank tag have identical HoldLast behavior.
// Wide vector reads address all four rows at once, without another RAM copy.
fn scratch_read_banks(
  m : Machine,
  name : String,
  address : @wire.Signal,
  enable : @wire.Signal,
  vector4~ : Bool = false,
  complementary~ : Bool = false,
) -> ScratchMirror raise {
  if m.shared_load {
    return split_context_scratch(m, name, address, enable, complementary~)
  }
  let b = m.b
  let rams = []
  let words = []
  for lane in 0..<(if vector4 { 4 } else { 1 }) {
    let ram = if vector4 {
      b.synchronous_memory(
        name + "_bank" + lane.to_string(),
        @wire.uint(32),
        if m.dual_vector {
          16384
        } else {
          8192
        },
        m.d,
        read_write_policy=ReadOld,
        multi_write_policy=Reject,
      )
    } else {
      m.word_ram(name)
    }
    let address = dual_scratch_address(
      m,
      address,
      writing=false,
      second_read=complementary,
    )
    let row = if vector4 {
      field(b, address, if m.dual_vector { 15 } else { 14 }, 2)
    } else {
      address
    }
    rams.push(ram)
    words.push(
      b.memory_read(
        ram,
        if complementary {
          "b"
        } else {
          "a"
        },
        if complementary {
          b.bit_not(row)
        } else {
          row
        },
        enable~,
        enable_behavior=HoldLast,
      ),
    )
  }
  let word = if vector4 {
    let bank = b.register_state_in(m.d, @wire.uint(2), reset=m.reset)
    b.connect_next(bank, b.mux(enable, b.truncate(address, 2), bank.value()))
    b.mux(
      bit(b, bank.value(), 1),
      b.mux(bit(b, bank.value(), 0), words[3], words[2]),
      b.mux(bit(b, bank.value(), 0), words[1], words[0]),
    )
  } else {
    words[0]
  }
  { rams, word, words, third: None, }
}

///|
fn scratch_write_banks(
  m : Machine,
  storage : ScratchMirror,
  address : @wire.Signal,
  data : @wire.Signal,
  enable : @wire.Signal,
  complementary~ : Bool,
  vector~ : VectorWrite?,
) -> Unit raise {
  if m.shared_load {
    split_context_scratch_write(
      m,
      storage,
      address,
      data,
      enable,
      complementary~,
      vector~,
    )
    return
  }
  let b = m.b
  for lane, ram in storage.rams {
    let banked = storage.rams.length() == 4
    let selected = if banked {
      b.bit_and(
        enable,
        b.equal(b.truncate(address, 2), u(b, 2, lane.to_uint64())),
      )
    } else {
      enable
    }
    let (address, data, selected) = match vector {
      Some(v) => {
        assert_true(banked)
        let wide_write = b.bit_and(v.write, v.wide)
        let wide_owner = b.bit_and(v.owner, v.wide)
        (
          b.mux(wide_owner, v.address, address),
          b.mux(wide_owner, v.values[lane], data),
          b.bit_or(wide_write, selected),
        )
      }
      None => (address, data, selected)
    }
    let address = dual_scratch_address(m, address, writing=true)
    let row = if banked {
      field(b, address, if m.dual_vector { 15 } else { 14 }, 2)
    } else {
      address
    }
    b.memory_write(
      ram,
      "write",
      if complementary {
        b.bit_not(row)
      } else {
        row
      },
      data,
      enable=selected,
    )
  }
}

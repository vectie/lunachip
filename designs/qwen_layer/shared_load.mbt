///|
// SLD1 keeps the existing two 128 KiB contexts and four word banks, but
// gives each context its own 1R1W leaves. One admitted LOAD may therefore
// commit the same word to both contexts on one edge without a third RAM port.
fn split_context_scratch(
  m : Machine,
  name : String,
  address : @wire.Signal,
  enable : @wire.Signal,
  complementary~ : Bool,
) -> ScratchMirror raise {
  let b = m.b
  let physical = dual_scratch_address(
    m,
    address,
    writing=false,
    second_read=complementary,
  )
  let context = if m.triple_vector {
    triple_scratch_context(m, writing=false, complementary~)
  } else {
    bit(b, physical, 15)
  }
  let selected = b.register_state_in(m.d, context.signal_type(), reset=m.reset)
  b.connect_next(selected, b.mux(enable, context, selected.value()))
  let row = field(b, physical, 14, 2)
  let rams = []
  let data = []
  for c in 0..<(if m.triple_vector { 3 } else { 2 }) {
    for bank in 0..<4 {
      let ram = b.synchronous_memory(
        name + "_context" + c.to_string() + "_bank" + bank.to_string(),
        @wire.uint(32),
        8192,
        m.d,
        read_write_policy=ReadOld,
        multi_write_policy=Reject,
      )
      rams.push(ram)
      let borrowed = m.logits_overlap && complementary == (c == 0)
      let row = if borrowed {
        let wb_row = cat(
          b,
          cat(b, u(b, 2, 2UL), m.v("wb_bank")),
          cat(b, m.v("wb_block"), field(b, m.v("wb_lane"), 5, 2)),
        )
        b.mux(wb_read(m), wb_row, row)
      } else {
        row
      }
      data.push(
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
          enable={
            let normal = b.bit_and(
              enable,
              if m.triple_vector {
                let owns = b.equal(context, u(b, 2, c.to_uint64()))
                if c == 2 && complementary {
                  b.bit_or(owns, triple_matrix_selected(m))
                } else {
                  owns
                }
              } else {
                b.equal(context, b.constant(@wire.bits(1), c.to_uint64()))
              },
            )
            if borrowed {
              b.bit_or(wb_read(m), normal)
            } else {
              normal
            }
          },
          enable_behavior=HoldLast,
        ),
      )
    }
  }
  if m.logits_overlap {
    for c in 0..<3 {
      if complementary == (c == 0) {
        wb_words(m, c, data[c * 4:c * 4 + 4].to_owned())
      }
    }
  }
  let words = Array::makei(4, i => {
    if m.triple_vector {
      b.mux(
        bit(b, selected.value(), 1),
        data[8 + i],
        b.mux(bit(b, selected.value(), 0), data[4 + i], data[i]),
      )
    } else {
      b.mux(selected.value(), data[4 + i], data[i])
    }
  })
  let bank = b.register_state_in(m.d, @wire.uint(2), reset=m.reset)
  b.connect_next(bank, b.mux(enable, b.truncate(address, 2), bank.value()))
  let word = b.mux(
    bit(b, bank.value(), 1),
    b.mux(bit(b, bank.value(), 0), words[3], words[2]),
    b.mux(bit(b, bank.value(), 0), words[1], words[0]),
  )
  let third = if m.triple_vector && complementary {
    Some(
      b.mux(
        bit(b, bank.value(), 1),
        b.mux(bit(b, bank.value(), 0), data[11], data[10]),
        b.mux(bit(b, bank.value(), 0), data[9], data[8]),
      ),
    )
  } else {
    None
  }
  { rams, word, words, third, }
}

///|
fn split_context_scratch_write(
  m : Machine,
  storage : ScratchMirror,
  address : @wire.Signal,
  data : @wire.Signal,
  enable : @wire.Signal,
  complementary~ : Bool,
  vector~ : VectorWrite?,
) -> Unit raise {
  let b = m.b
  // An idle host write must remain context-zero only even when the previous
  // instruction was SLD1. Fault, reset and commit permits remain upstream.
  let both = all(b, [m.is_state(8UL), shared_load_selected(m)])
  for index, ram in storage.rams {
    let lane = index % 4
    let scalar = b.bit_and(
      enable,
      b.equal(b.truncate(address, 2), u(b, 2, lane.to_uint64())),
    )
    let (address, data, selected) = match vector {
      Some(v) => {
        let owner = b.bit_and(v.owner, v.wide)
        (
          b.mux(owner, v.address, address),
          b.mux(owner, v.values[lane], data),
          b.bit_or(b.bit_and(v.write, v.wide), scalar),
        )
      }
      None => (address, data, scalar)
    }
    let physical = dual_scratch_address(m, address, writing=true)
    let selected = all(b, [
      selected,
      b.bit_or(
        if m.triple_vector && index >= 8 {
          b.bit_and(m.is_state(8UL), triple_load_selected(m))
        } else {
          both
        },
        if m.triple_vector {
          b.equal(
            triple_scratch_context(m, writing=true, complementary~),
            u(b, 2, (index / 4).to_uint64()),
          )
        } else {
          b.equal(
            bit(b, physical, 15),
            b.constant(@wire.bits(1), (index / 4).to_uint64()),
          )
        },
      ),
    ])
    let row = field(b, physical, 14, 2)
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

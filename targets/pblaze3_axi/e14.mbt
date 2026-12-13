///|
priv struct E14Stream {
  ready : @wire.Signal
  valid : @wire.Signal
  last : @wire.Signal
  bad_last : @wire.Signal
  words : Array[@wire.Signal]
}

///|
// Select a statically wired fourteen-bit window; no wide dynamic shifter.
fn e14_window(
  b : @wire.ModuleBuilder,
  words : ArrayView[@wire.Signal],
  offset : Int32,
) -> @wire.Signal raise {
  let lane = offset / 32
  let bit = offset % 32
  u(
    b,
    if bit <= 18 {
      b.slice(words[lane], bit + 13, bit)
    } else {
      b.concat(
        b.slice(words[lane + 1], bit - 19, 0),
        b.slice(words[lane], 31, bit),
      )
    },
  )
}

///|
// All codes denote finite, normal BF16 values. Admission of the original
// exponent (80..143 inclusive) belongs to the encoder, never truncation here.
fn e14_expand(
  b : @wire.ModuleBuilder,
  code : @wire.Signal,
) -> @wire.Signal raise {
  let exponent = b.add(
    b.zero_extend(u(b, b.slice(code, 13, 8)), 8),
    n(b, 8, 80UL),
  )
  u(b, b.concat(b.concat(b.slice(code, 7, 7), exponent), b.slice(code, 6, 0)))
}

///|
// Seven physical 128-byte beats contain 512 little-endian fourteen-bit codes.
// Eight logical beats reproduce the original 1024 BF16 bytes. One previous
// input and one elastic output register suffice. The eighth output consumes
// no input; a burst's RLAST is therefore checked on input phase six.
fn e14_stream(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  clear : @wire.Signal,
  running : @wire.Signal,
  valid : @wire.Signal,
  last : @wire.Signal,
  words : Array[@wire.Signal],
  ready : @wire.Signal,
) -> E14Stream raise {
  assert_eq(words.length(), 32)
  let phase = b.register_state_in(d, @wire.uint(3), reset~)
  let held = b.register_state_in(d, @wire.bits(1), reset~)
  let held_last = b.register_state_in(d, @wire.bits(1), reset~)
  // The lowest 128 bits of the previous beat are never revisited.
  let previous = Array::makei(28, _ => {
    b.register_state_in(d, @wire.uint(32), reset~)
  })
  let live = both(b, [running, b.bit_not(clear)])
  let terminal = eq(b, phase.value(), 7UL)
  let room = both(b, [live, b.bit_or(b.bit_not(held.value()), ready)])
  let input_ready = b.bit_and(room, b.bit_not(terminal))
  let take = b.bit_and(input_ready, valid)
  let generate = b.bit_and(room, b.bit_or(terminal, valid))
  let output_valid = b.bit_and(live, held.value())
  b.connect_next(
    phase,
    b.mux(
      clear,
      n(b, 3, 0UL),
      b.mux(generate, b.add(phase.value(), n(b, 3, 1UL)), phase.value()),
    ),
  )
  b.connect_next(
    held,
    b.mux(
      clear,
      n(b, 1, 0UL),
      b.bit_or(
        generate,
        both(b, [held.value(), b.bit_not(b.bit_and(output_valid, ready))]),
      ),
    ),
  )
  update(b, held_last, generate, terminal)
  for i, r in previous {
    update(b, r, take, words[i + 4])
  }
  let joined = Array::makei(32, i => {
    if i < 4 {
      words[i]
    } else {
      previous[i - 4].value()
    }
  })
  for w in words {
    joined.push(w)
  }
  let expanded = Array::makei(64, lane => {
    let mut choices = Array::makei(8, p => {
      e14_window(b, joined, 1024 - 128 * p + 14 * lane)
    })
    // Balanced three-level mux, then one six-bit exponent rebias.
    for bit in 0..<3 {
      let input = choices
      choices = Array::makei(input.length() / 2, i => {
        b.mux(b.slice(phase.value(), bit, bit), input[2 * i + 1], input[2 * i])
      })
    }
    e14_expand(b, choices[0])
  })
  let outputs = Array::makei(32, i => {
    let slot = b.register_state_in(d, @wire.uint(32), reset~)
    update(
      b,
      slot,
      generate,
      u(b, b.concat(expanded[2 * i + 1], expanded[2 * i])),
    )
    slot.value()
  })
  {
    ready: input_ready,
    valid: output_valid,
    last: held_last.value(),
    bad_last: b.bit_and(take, b.bit_xor(last, eq(b, phase.value(), 6UL))),
    words: outputs,
  }
}

///|
/// Exact E14 to BF16 stream decoder. Input/output words are little-endian
/// 32-bit lanes of 128-byte beats. Clear flushes a partially received block;
/// the enclosing transport must reset its transaction ownership as well.
/// `bad_last` pulses on an accepted physical beat with incorrect RLAST.
pub fn e14_decoder() -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3E14Decoder")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let s = e14_stream(
    b,
    d,
    b.synchronous_reset(reset, 0UL),
    input(b, d, "clear", 1),
    b.bit_not(b.reset_asserted(reset)),
    input(b, d, "input_valid", 1),
    input(b, d, "input_last", 1),
    Array::makei(32, i => input(b, d, "input_word\{i}", 32)),
    input(b, d, "output_ready", 1),
  )
  out(b, d, "input_ready", s.ready)
  out(b, d, "output_valid", s.valid)
  out(b, d, "output_last", s.last)
  out(b, d, "bad_last", s.bad_last)
  for i, word in s.words {
    out(b, d, "output_word\{i}", word)
  }
  b.finish()
}

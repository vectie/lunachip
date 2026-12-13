///|
fn e13_window(
  b : @wire.ModuleBuilder,
  words : ArrayView[@wire.Signal],
  offset : Int32,
) -> @wire.Signal raise {
  let lane = offset / 32
  let bit = offset % 32
  u(
    b,
    if bit <= 19 {
      b.slice(words[lane], bit + 12, bit)
    } else {
      b.concat(
        b.slice(words[lane + 1], bit - 20, 0),
        b.slice(words[lane], 31, bit),
      )
    },
  )
}

///|
// Thirteen physical beats become sixteen ordered logical beats. Phases 5,
// 10 and 15 need no new input. Admission preserves every sign/mantissa bit
// and permits exactly biased exponents 96..127; it never rounds a value.
fn e13_stream(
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
  let phase = b.register_state_in(d, @wire.uint(4), reset~)
  let held = b.register_state_in(d, @wire.bits(1), reset~)
  let held_last = b.register_state_in(d, @wire.bits(1), reset~)
  // No output revisits the first 64 bits of the previous input beat.
  let previous = Array::makei(30, _ => {
    b.register_state_in(d, @wire.uint(32), reset~)
  })
  let live = both(b, [running, b.bit_not(clear)])
  let buffered = any(b, [5UL, 10UL, 15UL].map(p => eq(b, phase.value(), p)))
  let room = both(b, [live, b.bit_or(b.bit_not(held.value()), ready)])
  let input_ready = b.bit_and(room, b.bit_not(buffered))
  let take = b.bit_and(input_ready, valid)
  let generate = b.bit_and(room, b.bit_or(buffered, valid))
  let output_valid = b.bit_and(live, held.value())
  b.connect_next(
    phase,
    b.mux(
      clear,
      n(b, 4, 0UL),
      b.mux(generate, b.add(phase.value(), n(b, 4, 1UL)), phase.value()),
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
  update(b, held_last, generate, eq(b, phase.value(), 15UL))
  for i, r in previous {
    update(b, r, take, words[i + 2])
  }
  let joined = [words[0], words[1]] + previous.map(r => r.value()) + words
  let expanded = Array::makei(64, lane => {
    let mut choices = Array::makei(16, p => {
      let consumed = (p * 13 + 15) / 16
      e13_window(b, joined, 1024 + p * 832 - consumed * 1024 + 13 * lane)
    })
    for bit in 0..<4 {
      let input = choices
      choices = Array::makei(input.length() / 2, i => {
        b.mux(b.slice(phase.value(), bit, bit), input[2 * i + 1], input[2 * i])
      })
    }
    let code = choices[0]
    // 96 is 0b01100000: the admitted exponent needs concatenation only.
    let exponent = b.concat(n(b, 3, 3UL), b.slice(code, 12, 8))
    u(b, b.concat(b.concat(b.slice(code, 7, 7), exponent), b.slice(code, 6, 0)))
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
    bad_last: b.bit_and(take, b.bit_xor(last, eq(b, phase.value(), 14UL))),
    words: outputs,
  }
}

///|
/// Exact paired E13 decoder: 13 input beats to 16 output beats, each 128 bytes.
/// Clear cancels partial data; the enclosing transport must also cancel or
/// drain transaction ownership. `bad_last` checks accepted physical framing.
pub fn e13_decoder() -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3E13Decoder")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let s = e13_stream(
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

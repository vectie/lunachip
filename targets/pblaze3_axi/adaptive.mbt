///|
priv struct AdaptiveStream {
  decoded : E14Stream
  bad_format : @wire.Signal
}

///|
fn adaptive_metadata_bad(
  b : @wire.ModuleBuilder,
  metadata : @wire.Signal,
) -> @wire.Signal raise {
  let kind = u(b, b.slice(metadata, 7, 6))
  let base = u(b, b.slice(metadata, 5, 0))
  any(b, [
    eq(b, kind, 3UL),
    both(b, [eq(b, kind, 0UL), b.greater_than(base, n(b, 6, 48UL))]),
    both(b, [eq(b, kind, 1UL), b.greater_than(base, n(b, 6, 32UL))]),
    both(b, [eq(b, kind, 2UL), b.not_equal(base, n(b, 6, 0UL))]),
  ])
}

///|
fn adaptive_window(
  b : @wire.ModuleBuilder,
  words : ArrayView[@wire.Signal],
  offset : Int32,
  width : Int32,
) -> @wire.Signal raise {
  let lane = offset / 32
  let bit = offset % 32
  let code = if bit + width <= 32 {
    b.slice(words[lane], bit + width - 1, bit)
  } else {
    b.concat(
      b.slice(words[lane + 1], bit + width - 33, 0),
      b.slice(words[lane], 31, bit),
    )
  }
  if width == 14 {
    u(b, code)
  } else {
    b.zero_extend(u(b, code), 14)
  }
}

///|
// Metadata accompanies the first accepted physical beat of each logical slot.
// Keep it until all sixteen logical packets are generated, including buffered
// phase 15 after the physical RLAST. Next-slot metadata must not affect it.
fn adaptive_stream(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  clear : @wire.Signal,
  running : @wire.Signal,
  metadata : @wire.Signal,
  valid : @wire.Signal,
  last : @wire.Signal,
  words : Array[@wire.Signal],
  ready : @wire.Signal,
) -> AdaptiveStream raise {
  assert_eq(words.length(), 32)
  let phase = b.register_state_in(d, @wire.uint(4), reset~)
  let format = b.register_state_in(d, @wire.uint(8), reset~)
  let held = b.register_state_in(d, @wire.bits(1), reset~)
  let held_last = b.register_state_in(d, @wire.bits(1), reset~)
  let previous = Array::makei(30, _ => {
    b.register_state_in(d, @wire.uint(32), reset~)
  })
  let first = eq(b, phase.value(), 0UL)
  let current = b.mux(first, metadata, format.value())
  let kind = u(b, b.slice(current, 7, 6))
  let live = both(b, [running, b.bit_not(clear)])
  let buffered12 = eq(b, b.slice(phase.value(), 1, 0), 3UL)
  let buffered13 = any(b, [5UL, 10UL, 15UL].map(p => eq(b, phase.value(), p)))
  let buffered14 = eq(b, b.slice(phase.value(), 2, 0), 7UL)
  let buffered = b.mux(
    eq(b, kind, 0UL),
    buffered12,
    b.mux(eq(b, kind, 1UL), buffered13, buffered14),
  )
  let room = both(b, [live, b.bit_or(b.bit_not(held.value()), ready)])
  let input_ready = b.bit_and(room, b.bit_not(buffered))
  let take = b.bit_and(input_ready, valid)
  let generate = b.bit_and(room, b.bit_or(buffered, valid))
  let output_valid = b.bit_and(live, held.value())
  update(b, format, b.bit_and(take, first), metadata)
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
  let base = b.add(
    n(b, 8, 80UL),
    b.zero_extend(u(b, b.slice(current, 5, 0)), 8),
  )
  let expanded = Array::makei(64, lane => {
    let formats = [12, 13, 14].map(width => {
      let mut choices = Array::makei(16, p => {
        let consumed = (p * width + 15) / 16
        adaptive_window(
          b,
          joined,
          1024 + p * width * 64 - consumed * 1024 + width * lane,
          width,
        )
      })
      for bit in 0..<4 {
        let previous = choices
        choices = Array::makei(previous.length() / 2, i => {
          b.mux(
            b.slice(phase.value(), bit, bit),
            previous[2 * i + 1],
            previous[2 * i],
          )
        })
      }
      choices[0]
    })
    let code = b.mux(
      eq(b, kind, 0UL),
      formats[0],
      b.mux(eq(b, kind, 1UL), formats[1], formats[2]),
    )
    let exponent = b.add(base, b.zero_extend(u(b, b.slice(code, 13, 8)), 8))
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
    decoded: {
      ready: input_ready,
      valid: output_valid,
      last: held_last.value(),
      bad_last: b.bit_and(take, b.bit_xor(last, eq(b, phase.value(), 14UL))),
      words: outputs,
    },
    bad_format: both(b, [take, first, adaptive_metadata_bad(b, metadata)]),
  }
}

///|
/// Standalone experimental exact decoder. This does not advertise a board
/// capability; the metadata reader and enclosing fault/ownership path must
/// be qualified before enabling the encoding on a physical device.
pub fn adaptive_decoder() -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3AdaptiveDecoder")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let result = adaptive_stream(
    b,
    d,
    b.synchronous_reset(reset, 0UL),
    input(b, d, "clear", 1),
    b.bit_not(b.reset_asserted(reset)),
    input(b, d, "metadata", 8),
    input(b, d, "input_valid", 1),
    input(b, d, "input_last", 1),
    Array::makei(32, i => input(b, d, "input_word\{i}", 32)),
    input(b, d, "output_ready", 1),
  )
  let s = result.decoded
  out(b, d, "input_ready", s.ready)
  out(b, d, "output_valid", s.valid)
  out(b, d, "output_last", s.last)
  out(b, d, "bad_last", s.bad_last)
  out(b, d, "bad_format", result.bad_format)
  for i, word in s.words {
    out(b, d, "output_word\{i}", word)
  }
  b.finish()
}

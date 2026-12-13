///|
priv struct TieredPacket {
  ready : @wire.Signal
  valid : @wire.Signal
  last : @wire.Signal
  bad : @wire.Signal
  next_offset : @wire.Signal
  words : Array[@wire.Signal]
}

///|
// A balanced exclusive scan gives each lane its position in the side plane.
// The scan is independent of payload bits and retains original lane order.
fn tiered_prefixes(
  b : @wire.ModuleBuilder,
  codes : ArrayView[@wire.Signal],
) -> (Array[@wire.Signal], @wire.Signal) raise {
  let mut sums = codes.map(code => {
    let kind = u(b, b.slice(code, 9, 8))
    b.mux(
      eq(b, kind, 2UL),
      n(b, 9, 1UL),
      b.mux(eq(b, kind, 3UL), n(b, 9, 4UL), n(b, 9, 0UL)),
    )
  })
  for distance in [1, 2, 4, 8, 16, 32] {
    let previous = sums
    sums = Array::makei(64, i => {
      if i < distance {
        previous[i]
      } else {
        b.add(previous[i], previous[i - distance])
      }
    })
  }
  (
    Array::makei(64, i => if i == 0 { n(b, 9, 0UL) } else { sums[i - 1] }),
    sums[63],
  )
}

///|
fn tiered_side_bits(
  b : @wire.ModuleBuilder,
  side : ArrayView[@wire.Signal],
  offset : @wire.Signal,
) -> @wire.Signal raise {
  let index = u(b, b.slice(offset, 9, 5))
  let mut windows = Array::makei(32, i => {
    let upper = if i == 31 {
      n(b, 3, 0UL)
    } else {
      u(b, b.slice(side[i + 1], 2, 0))
    }
    u(b, b.concat(upper, side[i]))
  })
  for bit in 0..<5 {
    let previous = windows
    windows = Array::makei(previous.length() / 2, i => {
      b.mux(b.slice(index, bit, bit), previous[i * 2 + 1], previous[i * 2])
    })
  }
  u(
    b,
    b.slice(
      b.logical_shift_right(windows[0], u(b, b.slice(offset, 4, 0))),
      3,
      0,
    ),
  )
}

///|
// Two elastic stages. Stage one captures indices and a coherent side plane;
// stage two expands exponents. No combinational feedback from decoded data.
fn tiered_packet(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  clear : @wire.Signal,
  running : @wire.Signal,
  valid : @wire.Signal,
  last : @wire.Signal,
  ready : @wire.Signal,
  codes : Array[@wire.Signal],
  side : Array[@wire.Signal],
  offset : @wire.Signal,
  base : @wire.Signal,
) -> TieredPacket raise {
  assert_eq(codes.length(), 64)
  assert_eq(side.length(), 32)
  let a = b.register_state_in(d, @wire.bits(1), reset~)
  let z = b.register_state_in(d, @wire.bits(1), reset~)
  let live = both(b, [running, b.bit_not(clear)])
  let room_z = both(b, [live, b.bit_or(b.bit_not(z.value()), ready)])
  let room_a = both(b, [live, b.bit_or(b.bit_not(a.value()), room_z)])
  let take = b.bit_and(room_a, valid)
  let advance = b.bit_and(room_z, a.value())
  b.connect_next(a, b.mux(clear, n(b, 1, 0UL), b.mux(room_a, valid, a.value())))
  b.connect_next(
    z,
    b.mux(clear, n(b, 1, 0UL), b.mux(room_z, a.value(), z.value())),
  )
  fn hold(x : @wire.Signal, enable : @wire.Signal) -> @wire.Signal raise {
    let r = b.register_state_in(d, x.signal_type(), reset~)
    update(b, r, enable, x)
    r.value()
  }
  let (prefix, total) = tiered_prefixes(b, codes)
  let next_offset = b.add(offset, b.zero_extend(total, 11))
  let indices = prefix.map(p => hold(b.add(offset, b.zero_extend(p, 11)), take))
  let codes_a = codes.map(c => hold(c, take))
  let side_a = side.map(s => hold(s, take))
  let base_a = hold(base, take)
  let bad_a = hold(
    any(b, [
      b.greater_than(offset, n(b, 11, 1024UL)),
      b.greater_than(next_offset, n(b, 11, 1024UL)),
      b.greater_than(base, n(b, 8, 128UL)),
      b.less_than(base, n(b, 8, 80UL)),
    ]),
    take,
  )
  let last_a = hold(last, take)
  let words = Array::makei(64, i => {
    let code = codes_a[i]
    let kind = u(b, b.slice(code, 9, 8))
    let extra = tiered_side_bits(b, side_a, indices[i])
    let exponent = b.mux(
      eq(b, kind, 0UL),
      n(b, 8, 120UL),
      b.mux(
        eq(b, kind, 1UL),
        n(b, 8, 121UL),
        b.mux(
          eq(b, kind, 2UL),
          b.mux(b.slice(extra, 0, 0), n(b, 8, 119UL), n(b, 8, 122UL)),
          b.add(base_a, b.zero_extend(extra, 8)),
        ),
      ),
    )
    hold(
      u(
        b,
        b.concat(b.concat(b.slice(code, 7, 7), exponent), b.slice(code, 6, 0)),
      ),
      advance,
    )
  })
  {
    ready: room_a,
    valid: b.bit_and(live, z.value()),
    last: hold(last_a, advance),
    bad: hold(bad_a, advance),
    next_offset,
    words,
  }
}

///|
/// Experimental T11 packet expander; no deployed capability is advertised.
pub fn tiered_packet_decoder() -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3TieredPacketDecoder")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let p = tiered_packet(
    b,
    d,
    b.synchronous_reset(reset, 0UL),
    input(b, d, "clear", 1),
    input(b, d, "running", 1),
    input(b, d, "input_valid", 1),
    input(b, d, "input_last", 1),
    input(b, d, "output_ready", 1),
    Array::makei(64, i => input(b, d, "code\{i}", 10)),
    Array::makei(32, i => input(b, d, "side\{i}", 32)),
    input(b, d, "offset", 11),
    input(b, d, "base", 8),
  )
  out(b, d, "input_ready", p.ready)
  out(b, d, "output_valid", p.valid)
  out(b, d, "output_last", p.last)
  out(b, d, "bad", p.bad)
  out(b, d, "next_offset", p.next_offset)
  for i, w in p.words {
    out(b, d, "word\{i}", w)
  }
  b.finish()
}

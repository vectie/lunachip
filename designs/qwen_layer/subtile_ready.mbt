///|
// E144 returns one logical row x 64 columns per decoded packet. The existing
// slot/packet counters enumerate the whole 256-column stripe monotonically.
fn subtile_fill_location(m : Machine) -> (@wire.Signal, @wire.Signal) raise {
  let b = m.b
  let packet = cat(
    b,
    field(b, m.v("p_lane"), 8, 0),
    field(b, m.v("packet_in_row"), 2, 0),
  )
  let mut row = field(b, packet, 9, 0)
  let mut segment = field(b, packet, 11, 10)
  for width in [9, 8, 7, 6] {
    let selected = bit(b, descriptor_fill_field(m, "n"), width)
    row = b.mux(
      selected,
      b.zero_extend(field(b, packet, width - 1, 0), 10),
      row,
    )
    segment = b.mux(selected, field(b, packet, width + 1, width), segment)
  }
  (row, segment)
}

///|
fn subtile_ready(
  m : Machine,
  bank : @wire.Signal,
  segment : @wire.Signal,
) -> @wire.Signal raise {
  let b = m.b
  let mut selected = m.v("subtile_ready0")
  let index = cat(b, bank, segment)
  for i in 1..<8 {
    selected = b.mux(
      b.equal(index, u(b, 3, i.to_uint64())),
      m.v("subtile_ready" + i.to_string()),
      selected,
    )
  }
  selected
}

///|
fn subtile_publish(
  m : Machine,
  accepted_packet : @wire.Signal,
  last_row : @wire.Signal,
  released : @wire.Signal,
) -> Unit raise {
  let b = m.b
  let (row, segment) = subtile_fill_location(m)
  let complete = b.bit_and(accepted_packet, b.equal(row, last_row))
  // The packet traverses two write-data registers before committing to RAM.
  // Publish on that commit edge; a read authorized by readiness occurs later.
  let complete = b.register_in(
    m.d,
    b.register_in(m.d, complete, reset=m.reset),
    reset=m.reset,
  )
  let destination = cat(b, m.v("o_bank"), segment)
  let destination = b.register_in(m.d, b.register_in(m.d, destination))
  for i in 0..<8 {
    let name = "subtile_ready" + i.to_string()
    m.set(
      name,
      b.bit_and(
        released,
        b.equal(m.v("o_active"), b.constant(@wire.bits(1), (i / 4).to_uint64())),
      ),
      0UL,
    )
    m.set(
      name,
      b.bit_and(complete, b.equal(destination, u(b, 3, i.to_uint64()))),
      1UL,
    )
  }
}

///|
priv struct CsrReply {
  done : @wire.Signal
  known : @wire.Signal
  data : @wire.Signal
}

///|
fn csr_or_tree(
  b : @wire.ModuleBuilder,
  signals : Array[@wire.Signal],
) -> @wire.Signal raise {
  assert_true(!signals.is_empty())
  let mut layer = signals
  while layer.length() > 1 {
    let next : Array[@wire.Signal] = []
    for i in 0..<((layer.length() + 1) / 2) {
      next.push(
        if i * 2 + 1 < layer.length() {
          b.bit_or(layer[i * 2], layer[i * 2 + 1])
        } else {
          layer[i * 2]
        },
      )
    }
    layer = next
  }
  layer[0]
}

///|
// Decode into one-hot registers, snapshot eight selected CSR values per
// group, then combine registered groups at the AXI response register.
// All source values are sampled on the same edge, including status/counters.
fn csr_reply(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  request : @wire.Signal,
  address : @wire.Signal,
  registers : Array[(UInt64, @wire.Signal)],
) -> CsrReply raise {
  let decoded = b.register_state_in(d, @wire.bits(1), reset~)
  let sampled = b.register_in(d, decoded.value(), reset~)
  let capture = both(b, [
    request,
    b.bit_not(decoded.value()),
    b.bit_not(sampled),
  ])
  b.connect_next(decoded, capture)
  let seen : Map[UInt64, Bool] = Map([])
  let selected : Array[@wire.Signal] = []
  let words : Array[@wire.Signal] = []
  for (offset, value) in registers {
    assert_true(!seen.contains(offset), msg="CSR addresses must be unique")
    seen[offset] = true
    let hit = b.register_in(
      d,
      b.bit_and(capture, eq(b, address, offset)),
      reset~,
    )
    selected.push(hit)
    let word = u(b, value)
    let word = if word.signal_type().width().bits() < 32 {
      b.zero_extend(word, 32)
    } else {
      word
    }
    words.push(b.mux(hit, word, n(b, 32, 0UL)))
  }
  let groups : Array[@wire.Signal] = []
  for i in 0..<((words.length() + 7) / 8) {
    let part : Array[@wire.Signal] = []
    for j in 0..<8 {
      if i * 8 + j < words.length() {
        part.push(words[i * 8 + j])
      }
    }
    groups.push(b.register_in(d, csr_or_tree(b, part), reset~))
  }
  {
    done: sampled,
    known: b.register_in(d, csr_or_tree(b, selected), reset~),
    data: csr_or_tree(b, groups),
  }
}

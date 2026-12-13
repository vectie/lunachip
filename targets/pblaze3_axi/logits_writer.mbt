///|
priv struct LogitsWriter {
  active : @wire.Signal
  address : @wire.Signal
  aw : @wire.Signal
  w : @wire.Signal
  second : @wire.Signal
  ready : @wire.Signal
  poison : @wire.Signal
}

///|
// One independent 256-byte write, sharing the staged burst payload registers.
// AW and W can stall in either order. Only one B response may release ownership.
fn logits_writer(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  r : @wire.SynchronousReset,
  start : @wire.Signal,
  owner : @wire.Signal,
  complete : @wire.Signal,
  safe : @wire.Signal,
  running : @wire.Signal,
  awready : @wire.Signal,
  wready : @wire.Signal,
  bvalid : @wire.Signal,
  bresp : @wire.Signal,
) -> LogitsWriter raise {
  let address = input(b, d, "request_wb_address", 32)
  let saved = b.register_state_in(d, @wire.uint(32), reset=r)
  let active = b.register_state_in(d, @wire.bits(1), reset=r)
  let awsent = b.register_state_in(d, @wire.bits(1), reset=r)
  let wsent = b.register_state_in(d, @wire.bits(1), reset=r)
  let second = b.register_state_in(d, @wire.bits(1), reset=r)
  let allow = both(b, [
    safe,
    owner,
    complete,
    b.bit_not(active.value()),
    eq(b, b.slice(address, 31, 28), 6UL),
    eq(b, b.slice(address, 7, 0), 0UL),
  ])
  let take = b.bit_and(start, allow)
  let live = b.bit_and(active.value(), running)
  let aw = b.bit_and(live, b.bit_not(awsent.value()))
  let w = b.bit_and(live, b.bit_not(wsent.value()))
  let ready = both(b, [live, awsent.value(), wsent.value()])
  let response = b.bit_and(ready, bvalid)
  let success = eq(b, bresp, 0UL)
  let beat = b.bit_and(w, wready)
  update(b, saved, take, address)
  update(b, active, b.bit_or(take, response), take)
  for
    (reg, fire) in [
      (awsent, b.bit_and(aw, awready)),
      (wsent, b.bit_and(beat, second.value())),
      (second, beat),
    ] {
    update(b, reg, b.bit_or(take, fire), fire)
  }
  out(b, d, "response_wb_done", b.bit_and(response, success))
  {
    active: active.value(),
    address: saved.value(),
    aw,
    w,
    second: second.value(),
    ready,
    poison: b.bit_or(
      b.bit_and(start, b.bit_not(allow)),
      b.bit_and(response, b.bit_not(success)),
    ),
  }
}

///|
// Provisional observation uses the existing ordered argmax datapath. Only
// its five mutable data registers need checkpoints; configuration is idle-only.
priv struct ArgmaxTransaction {
  active : @wire.RegisterHandle
  begin : @wire.Signal
  finish : @wire.Signal
  abort : @wire.Signal
  pending : @wire.Signal
}

///|
fn ArgmaxTransaction::new(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  begin : @wire.Signal,
  finish : @wire.Signal,
  failed : @wire.Signal,
) -> ArgmaxTransaction raise {
  let active = b.register_state_in(d, @wire.bits(1), reset~)
  {
    active,
    begin,
    finish,
    abort: b.bit_and(active.value(), failed),
    pending: b.bit_or(active.value(), begin),
  }
}

///|
fn observer_checkpoint(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  current : @wire.Signal,
  next : @wire.Signal,
  transaction : ArgmaxTransaction?,
) -> @wire.Signal raise {
  match transaction {
    None => next
    Some(t) => {
      let saved = b.register_state_in(d, current.signal_type(), reset~)
      update(b, saved, t.begin, current)
      b.mux(t.abort, saved.value(), next)
    }
  }
}

///|
// AXI-Lite retains the accepted AW/W payload until axi_finish. Capture the
// command's permission before decoding/executing it on the following edge.
// Both successful and rejected writes retire exactly once. Reset cancels the
// pending command; B-channel backpressure cannot replay its side effects.
priv struct HostAdmission {
  pending : @wire.RegisterHandle
  granted : @wire.RegisterHandle
}

///|
fn HostAdmission::new(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
) -> HostAdmission raise {
  {
    pending: b.register_state_in(d, @wire.bits(1), reset~),
    granted: b.register_state_in(d, @wire.bits(1), reset~),
  }
}

///|
fn HostAdmission::bind(
  p : HostAdmission,
  b : @wire.ModuleBuilder,
  a : Axi,
  eligible : @wire.Signal,
) -> @wire.Signal raise {
  let capture = b.bit_and(a.write, b.bit_not(p.pending.value()))
  b.connect_next(p.pending, capture)
  update(b, p.granted, capture, eligible)
  b.bit_and(p.pending.value(), p.granted.value())
}

///|
priv struct LoaderCounter {
  raw : @wire.RegisterHandle
  pending_clear : @wire.RegisterHandle?
  visible : @wire.Signal
}

///|
fn LoaderCounter::new(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  pipelined : Bool,
) -> LoaderCounter raise {
  let raw = b.register_state_in(d, @wire.uint(32), reset~)
  let pending_clear = if pipelined {
    Some(b.register_state_in(d, @wire.bits(1), reset~))
  } else {
    None
  }
  let visible = if pending_clear is Some(p) {
    b.mux(p.value(), n(b, 32, 0UL), raw.value())
  } else {
    raw.value()
  }
  { raw, pending_clear, visible, }
}

///|
fn LoaderCounter::value(self : LoaderCounter) -> @wire.Signal {
  self.visible
}

///|
// A prior clear represents a visible zero. Catch up to zero or one on this
// edge, according to the same increment that the original counter consumes.
fn loader_counter_private_next(
  b : @wire.ModuleBuilder,
  raw : @wire.Signal,
  pending : @wire.Signal,
  increment : @wire.Signal,
) -> @wire.Signal raise {
  b.mux(
    pending,
    b.mux(increment, n(b, 32, 1UL), n(b, 32, 0UL)),
    b.mux(increment, b.add(raw, n(b, 32, 1UL)), raw),
  )
}

///|
fn LoaderCounter::bind(
  self : LoaderCounter,
  b : @wire.ModuleBuilder,
  clear : @wire.Signal,
  increment : @wire.Signal,
) -> Unit raise {
  if self.pending_clear is Some(p) {
    b.connect_next(p, clear)
    b.connect_next(
      self.raw,
      loader_counter_private_next(b, self.raw.value(), p.value(), increment),
    )
  } else {
    b.connect_next(
      self.raw,
      b.mux(
        clear,
        n(b, 32, 0UL),
        b.mux(
          increment,
          b.add(self.raw.value(), n(b, 32, 1UL)),
          self.raw.value(),
        ),
      ),
    )
  }
}

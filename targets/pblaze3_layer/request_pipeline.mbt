///|
priv struct CoreRequestQueue {
  valid : @wire.RegisterHandle
  fields : Map[String, @wire.Signal]
  captures : Array[(@wire.RegisterHandle, @wire.Signal)]
}

///|
fn CoreRequestQueue::new(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  c : Map[String, @wire.Signal],
) -> CoreRequestQueue raise {
  let valid = b.register_state_in(d, @wire.bits(1), reset~)
  let fields = Map([("ddr_request_valid", valid.value())])
  let captures = []
  for suffix in ["address", "data", "write", "line", "burst", "wide"] {
    let name = "ddr_request_" + suffix
    let value = c[name]
    let r = b.register_state_in(d, value.signal_type(), reset~)
    fields[name] = r.value()
    captures.push((r, value))
  }
  { valid, fields, captures, }
}

///|
fn CoreRequestQueue::bind(
  q : CoreRequestQueue,
  b : @wire.ModuleBuilder,
  capture : @wire.Signal,
  take : @wire.Signal,
) -> Unit raise {
  b.connect_next(
    q.valid,
    b.mux(capture, n(b, 1, 1UL), b.mux(take, n(b, 1, 0UL), q.valid.value())),
  )
  for (r, value) in q.captures {
    update(b, r, capture, value)
  }
}

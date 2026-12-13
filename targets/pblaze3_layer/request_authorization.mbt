///|
// Authorization before a request has been issued. An incoming response here
// is unsolicited irrespective of LAST. Keep this immediate: capturing only
// protocol health would permit a request on the edge that detects a fault.
fn unissued_request_authorized(
  b : @wire.ModuleBuilder,
  vacant : @wire.Signal,
  issued : @wire.Signal,
  healthy : @wire.Signal,
  poisoned : @wire.Signal,
  wire_valid : @wire.Signal,
  malformed : @wire.Signal,
  chain_failed : @wire.Signal,
  loader_busy : @wire.Signal,
  loader_failed : @wire.Signal,
  loader_expired : @wire.Signal,
) -> @wire.Signal raise {
  both(b, [
    b.bit_not(vacant),
    b.bit_not(issued),
    healthy,
    b.bit_not(poisoned),
    b.bit_not(wire_valid),
    b.bit_not(malformed),
    b.bit_not(chain_failed),
    b.bit_not(b.bit_and(loader_busy, b.bit_or(loader_failed, loader_expired))),
  ])
}

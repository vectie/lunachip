///|
// A one-edge, initiation-interval-one return boundary. The caller's permit
// includes live ownership, reset and current health/fault rejection. A fault
// after capture must still cancel the pending write before it reaches RAM.
fn capture_ordered_result(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  accepted : @wire.Signal,
  permit : @wire.Signal,
  slot : @wire.Signal,
  words : Array[@wire.Signal],
) -> (@wire.Signal, @wire.Signal, Array[@wire.Signal]) raise {
  let valid = b.register_in(d, accepted, reset~)
  let slot = b.register_in(d, slot)
  let words = words.map(x => b.register_in(d, x))
  (b.bit_and(valid, permit), slot, words)
}

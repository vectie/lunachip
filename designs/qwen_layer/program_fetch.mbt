///|
// The host read port retains its original latency. Only the internal fetch
// consumes this optional edge, leaving ordered arithmetic recurrence intact.
fn Machine::fetch_instruction(
  m : Machine,
  raw : @wire.Signal,
) -> @wire.Signal raise {
  if !m.pipeline_program_read {
    m.jump(m.is_state(1UL), 2UL)
    return raw
  }
  let waiting = m.reg("program_fetch_wait", 1)
  let fetching = m.is_state(1UL)
  m.put(
    "program_fetch_wait",
    m.b.constant(@wire.bits(1), 1UL),
    m.b.bit_and(fetching, m.b.bit_not(waiting)),
  )
  m.jump(m.b.bit_and(fetching, waiting), 2UL)
  m.b.register_in(m.d, raw)
}

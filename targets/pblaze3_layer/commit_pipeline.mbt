///|
// These registers are allocated before command admission so pending events
// can hold DONE and the next START without a combinational feedback loop.
priv struct ArgmaxCommitPipe {
  captured : @wire.RegisterHandle
  prepared : @wire.RegisterHandle
  committed : @wire.Signal
  address : @wire.Signal
  value : @wire.Signal
  pending : @wire.Signal
}

///|
fn ArgmaxCommitPipe::new(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  reset : @wire.SynchronousReset,
  committed : @wire.Signal,
  address : @wire.Signal,
  value : @wire.Signal,
) -> ArgmaxCommitPipe raise {
  let captured = b.register_state_in(d, @wire.bits(1), reset~)
  let prepared = b.register_state_in(d, @wire.bits(1), reset~)
  {
    captured,
    prepared,
    committed,
    address: b.register_in(d, address, reset~),
    value: b.register_in(d, value, reset~),
    pending: any(b, [committed, captured.value(), prepared.value()]),
  }
}

///|
fn committed_store(
  b : @wire.ModuleBuilder,
  terminated : @wire.Signal,
  job_owner : @wire.Signal,
  job_write : @wire.Signal,
  job_line : @wire.Signal,
  job_address : @wire.Signal,
  job_data : @wire.Signal,
  healthy : @wire.Signal,
  protocol : @wire.Signal,
  response_fault : @wire.Signal,
  c : Map[String, @wire.Signal],
  bursts : Bool,
  provisional~ : Bool = false,
) -> (@wire.Signal, @wire.Signal, @wire.Signal) raise {
  let write_ok = both(b, [
    terminated,
    job_owner,
    job_write,
    healthy,
    b.bit_not(protocol),
    eq(b, response_fault, 0UL),
  ])
  if bursts {
    let replay = c[if provisional {
        "store_fill_valid"
      } else {
        "store_commit_valid"
      }]
    (
      b.bit_or(b.bit_and(write_ok, b.bit_not(job_line)), replay),
      b.mux(replay, c["store_commit_address"], job_address),
      b.mux(replay, c["store_word"], job_data),
    )
  } else {
    (write_ok, job_address, job_data)
  }
}

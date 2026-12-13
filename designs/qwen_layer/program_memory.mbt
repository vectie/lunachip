///|
// Preserve the original scalar graph when disabled. Four banks change only
// internal descriptor fetch; the host still sees one synchronous word port.
fn machine_program(
  m : Machine,
  inputs : Map[String, @wire.Signal],
  host : @wire.Signal,
  safe : @wire.Signal,
  fields : ArrayView[String],
  fetch4 : Bool,
) -> Unit raise {
  let b = m.b
  let d = m.d
  if !fetch4 {
    let program = m.word_ram("program")
    b.memory_write(
      program,
      "host",
      inputs["program_address"],
      inputs["program_data"],
      enable=b.bit_and(host, inputs["program_write"]),
    )
    let program_read = b.bit_and(host, inputs["program_read"])
    let instruction = b.memory_read(
      program,
      "fetch",
      b.mux(
        program_read,
        inputs["program_read_address"],
        cat(b, m.v("pc"), m.v("fetch")),
      ),
      enable=either(b, [program_read, b.bit_and(m.is_state(1UL), safe)]),
      enable_behavior=HoldLast,
    )
    let program_valid = b.register_in(d, program_read, reset=m.reset)
    for
      (name, x) in [
        ("program_read_valid", program_valid),
        ("program_read_data", instruction),
      ] {
      let o = b.output(name, x.signal_type())
      b.output_timing(o, ProducedIn(d.id()))
      b.connect(o, x)
    }
    let instruction = m.fetch_instruction(instruction)
    if m.staged_decode {
      let first = b.bit_and(
        m.is_state(2UL),
        b.equal(m.v("fetch"), u(b, 4, 0UL)),
      )
      for opcode in 1..<=15 {
        m.put(
          "opcode_" + opcode.to_string(),
          first,
          b.equal(instruction, u(b, 32, opcode.to_uint64())),
        )
      }
    }
    for i, name in fields {
      m.put(
        name,
        all(b, [m.is_state(2UL), b.equal(m.v("fetch"), u(b, 4, i.to_uint64()))]),
        instruction,
      )
    }
    increment(m, "fetch", m.is_state(2UL), 1UL)
    m.put(
      "state",
      m.is_state(2UL),
      b.mux(b.equal(m.v("fetch"), u(b, 4, 15UL)), u(b, 5, 3UL), u(b, 5, 1UL)),
    )
    return
  }
  assert_true(m.staged_decode && m.pipeline_program_read)
  let host_write = b.bit_and(host, inputs["program_write"])
  let host_read = b.bit_and(host, inputs["program_read"])
  let address = b.mux(
    host_read,
    inputs["program_read_address"],
    cat(b, m.v("pc"), m.v("fetch")),
  )
  let enable = either(b, [host_read, b.bit_and(m.is_state(1UL), safe)])
  let words : Array[@wire.Signal] = []
  for lane in 0..<4 {
    let ram = b.synchronous_memory(
      "program_bank" + lane.to_string(),
      @wire.uint(32),
      8192,
      m.d,
      read_write_policy=ReadOld,
      multi_write_policy=Reject,
    )
    b.memory_write(
      ram,
      "host",
      field(b, inputs["program_address"], 14, 2),
      inputs["program_data"],
      enable=b.bit_and(
        host_write,
        b.equal(
          field(b, inputs["program_address"], 1, 0),
          u(b, 2, lane.to_uint64()),
        ),
      ),
    )
    words.push(
      b.memory_read(
        ram,
        "fetch",
        field(b, address, 14, 2),
        enable~,
        enable_behavior=HoldLast,
      ),
    )
  }
  let bank = b.register_state_in(d, @wire.uint(2), reset=m.reset)
  b.connect_next(
    bank,
    b.mux(
      host_read,
      field(b, inputs["program_read_address"], 1, 0),
      bank.value(),
    ),
  )
  let word = b.mux(
    bit(b, bank.value(), 1),
    b.mux(bit(b, bank.value(), 0), words[3], words[2]),
    b.mux(bit(b, bank.value(), 0), words[1], words[0]),
  )
  let valid = b.register_in(d, host_read, reset=m.reset)
  for (name, x) in [("program_read_valid", valid), ("program_read_data", word)] {
    let o = b.output(name, x.signal_type())
    b.output_timing(o, ProducedIn(d.id()))
    b.connect(o, x)
  }
  let instruction = [
    m.fetch_instruction(words[0]),
    ..words[1:].map(x => b.register_in(d, x)),
  ]
  let capture = m.is_state(2UL)
  let first = b.bit_and(capture, b.equal(m.v("fetch"), u(b, 4, 0UL)))
  for opcode in 1..<=15 {
    m.put(
      "opcode_" + opcode.to_string(),
      first,
      b.equal(instruction[0], u(b, 32, opcode.to_uint64())),
    )
  }
  for i, name in fields {
    m.put(
      name,
      b.bit_and(
        capture,
        b.equal(m.v("fetch"), u(b, 4, (i / 4 * 4).to_uint64())),
      ),
      instruction[i % 4],
    )
  }
  // One extra final-group edge allows flags-dependent indirect extents and
  // all registered admission predicates to settle before decode can act.
  let last = b.equal(m.v("fetch"), u(b, 4, 12UL))
  let settled = b.register_in(d, b.bit_and(capture, last), reset=m.reset)
  increment(
    m,
    "fetch",
    all(b, [capture, b.bit_or(b.bit_not(last), settled)]),
    4UL,
  )
  m.put(
    "state",
    capture,
    b.mux(last, b.mux(settled, u(b, 5, 3UL), u(b, 5, 2UL)), u(b, 5, 1UL)),
  )
}

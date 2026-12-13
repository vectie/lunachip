///|
// Lane zero retains the scalar selector for unaligned destinations. The other
// three lanes select fixed low bank bits, and share the registered high tag.
// Both paths preserve the original RAM-read plus selector-register latency.
fn ordered_result_select(
  b : @wire.ModuleBuilder,
  d : @wire.ClockDomain,
  words : Array[@wire.Signal],
  selection : @wire.Signal,
  high_selection : @wire.Signal?,
  row_write4~ : Bool,
) -> Array[@wire.Signal] raise {
  Array::makei(if row_write4 { 4 } else { 1 }, lane => {
    let mut values = if lane == 0 {
      words
    } else {
      Array::makei(16, i => words[4 * i + lane])
    }
    for index in (if lane == 0 { 0 } else { 2 })..<6 {
      if high_selection is Some(_) && index == 3 {
        values = values.map(x => b.register_in(d, x))
      }
      let previous = values
      let select = if index >= 3 && high_selection is Some(high) {
        bit(b, high, index - 3)
      } else {
        bit(b, selection, index)
      }
      values = Array::makei(previous.length() / 2, i => {
        b.mux(select, previous[2 * i + 1], previous[2 * i])
      })
    }
    values[0]
  })
}

///|
// Matrix retirement and vector retirement have disjoint FSM owners. Health
// and reset authorize enables; they do not drive the bank address/data mux.
fn matrix_vector_write(
  m : Machine,
  ports : Map[String, @wire.Signal],
  vector : VectorWrite,
  enabled : @wire.Signal,
) -> VectorWrite raise {
  let b = m.b
  let owner = m.is_state(23UL)
  {
    write: b.bit_or(vector.write, b.bit_and(owner, enabled)),
    owner: b.bit_or(vector.owner, owner),
    wide: b.mux(owner, ports["row_write_wide"], vector.wide),
    address: b.mux(owner, ports["write_address"], vector.address),
    values: Array::makei(4, i => {
      b.mux(owner, ports["write_data" + i.to_string()], vector.values[i])
    }),
  }
}

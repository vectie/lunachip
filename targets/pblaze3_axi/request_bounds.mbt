///|
// Range checks are only observed for legal batch reads. The common legality
// gates below already reject every unaligned address/stride. Rounding those
// private range operands down to 128 bytes therefore removes low carry work
// without admitting any previously rejected request. Compare each fixed
// extent before selecting its one-bit result, rather than selecting 36 bits
// and then comparing. No register, handshake or authorization edge changes.
fn parallel_request_invalid(
  b : @wire.ModuleBuilder,
  address : @wire.Signal,
  data : @wire.Signal,
  write : @wire.Signal,
  line : @wire.Signal,
  burst : @wire.Signal,
  wide : @wire.Signal,
  wide1024~ : Bool,
  deep_batch~ : Bool,
  strided_rows~ : Bool,
  group64~ : @wire.Signal?,
  slice1k~ : @wire.Signal?,
  prefetch~ : @wire.Signal?,
) -> @wire.Signal raise {
  let batch = both(b, [
    wide,
    burst,
    line,
    b.bit_not(write),
    b.slice(data, 31, 31),
  ])
  let stride = b.zero_extend(
    u(b, b.slice(data, if wide1024 { 29 } else { 30 }, 0)),
    36,
  )
  let long = if wide1024 { Some(b.slice(data, 30, 30)) } else { None }
  let aligned_base = b.zero_extend(
    u(b, b.concat(b.slice(address, 31, 7), n(b, 7, 0UL))),
    36,
  )
  let aligned_stride = u(b, b.concat(b.slice(stride, 35, 7), n(b, 7, 0UL)))
  let generic_end = compact_request_extent(
    b,
    aligned_base,
    aligned_stride,
    long.unwrap_or_else(() => n(b, 1, 0UL)),
  )
  let mut outside = b.greater_equal(generic_end, n(b, 36, 0x80000000UL))
  fn beyond(last_offset : UInt64) -> @wire.Signal raise {
    b.greater_than(address, n(b, 32, 0x7fffffffUL - last_offset))
  }
  if deep_batch {
    outside = b.mux(eq(b, data, 0xe0000200UL), beyond(32767UL), outside)
  }
  if strided_rows {
    outside = b.mux(
      eq(b, data, 0xe0001000UL),
      beyond(63487UL),
      b.mux(eq(b, data, 0xe0001800UL), beyond(94207UL), outside),
    )
  }
  if group64 is Some(g) {
    let selected = b.mux(
      eq(b, data, 0xf0000800UL),
      beyond(63UL * 2048UL + 511UL),
      b.mux(
        eq(b, data, 0xf0001000UL),
        beyond(63UL * 4096UL + 511UL),
        beyond(63UL * 6144UL + 511UL),
      ),
    )
    outside = b.mux(g, selected, outside)
  }
  if slice1k is Some(w) {
    let mut selected = b.mux(
      eq(b, data, 0xf8000800UL),
      beyond(31UL * 2048UL + 1023UL),
      b.mux(
        eq(b, data, 0xf8001000UL),
        beyond(31UL * 4096UL + 1023UL),
        beyond(31UL * 6144UL + 1023UL),
      ),
    )
    if prefetch is Some(early) {
      let full = b.mux(
        eq(b, data, 0xfc000800UL),
        beyond(511UL * 2048UL + 1023UL),
        b.mux(
          eq(b, data, 0xfc001000UL),
          beyond(511UL * 4096UL + 1023UL),
          beyond(511UL * 6144UL + 1023UL),
        ),
      )
      selected = b.mux(early, full, selected)
    }
    outside = b.mux(w, b.bit_or(b.slice(address, 9, 9), selected), outside)
  }
  any(b, [
    b.slice(address, 31, 31),
    b.bit_not(eq(b, b.slice(address, 1, 0), 0UL)),
    both(b, [line, b.bit_not(eq(b, b.slice(address, 3, 0), 0UL))]),
    both(b, [
      burst,
      any(b, [
        b.bit_not(line),
        write,
        b.bit_not(eq(b, b.slice(address, 6, 0), 0UL)),
      ]),
    ]),
    both(b, [wide, b.bit_not(both(b, [burst, line, b.bit_not(write)]))]),
    both(b, [
      batch,
      any(b, [
        if long is Some(flag) {
          b.bit_or(
            eq(b, stride, 0UL),
            both(b, [
              flag,
              any(b, [
                b.bit_not(eq(b, b.slice(address, 8, 0), 0UL)),
                b.bit_not(eq(b, b.slice(data, 8, 0), 0UL)),
              ]),
            ]),
          )
        } else {
          eq(b, stride, 0UL)
        },
        b.bit_not(eq(b, b.slice(data, 6, 0), 0UL)),
        outside,
      ]),
    ]),
  ])
}

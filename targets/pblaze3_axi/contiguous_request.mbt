///|
// Independent widened inclusive-endpoint expression for the two new encoded
// headers. Other headers use the original validator in the equivalence seam.
// A non-wide access still treats DATA as ordinary data, not a command header.
fn contiguous_request_oracle(
  b : @wire.ModuleBuilder,
  address : @wire.Signal,
  header : @wire.Signal,
  write : @wire.Signal,
  line : @wire.Signal,
  burst : @wire.Signal,
  wide : @wire.Signal,
) -> @wire.Signal raise {
  let endpoint = b.add(
    b.zero_extend(address, 36),
    b.mux(eq(b, header, 0xfe000400UL), n(b, 36, 524287UL), n(b, 36, 32767UL)),
  )
  let read_shape = both(b, [line, burst, b.bit_not(write)])
  any(b, [
    b.greater_equal(address, n(b, 32, 0x80000000UL)),
    b.not_equal(b.bit_and(address, n(b, 32, 3UL)), n(b, 32, 0UL)),
    b.bit_and(
      line,
      b.not_equal(b.bit_and(address, n(b, 32, 15UL)), n(b, 32, 0UL)),
    ),
    b.bit_and(
      burst,
      any(b, [
        b.bit_not(line),
        write,
        b.not_equal(b.bit_and(address, n(b, 32, 127UL)), n(b, 32, 0UL)),
      ]),
    ),
    b.bit_and(wide, b.bit_not(read_shape)),
    both(b, [
      wide,
      read_shape,
      any(b, [
        b.not_equal(b.bit_and(address, n(b, 32, 1023UL)), n(b, 32, 0UL)),
        b.greater_equal(endpoint, n(b, 36, 0x80000000UL)),
      ]),
    ]),
  ])
}

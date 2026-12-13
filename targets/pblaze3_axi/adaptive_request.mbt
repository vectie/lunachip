///|
// Called only for f5/f9/fd headers. Metadata reservation applies to encoded reads,
// never to scalar DATA that happens to equal an encoded-read header.
fn adaptive_invalid(
  b : @wire.ModuleBuilder,
  address : @wire.Signal,
  header : @wire.Signal,
  write : @wire.Signal,
  line : @wire.Signal,
  burst : @wire.Signal,
  wide : @wire.Signal,
  negative~ : Bool = false,
) -> @wire.Signal raise {
  let limit = b.mux(
    eq(b, header, 0xf5000400UL),
    n(b, 32, 0x7fec0000UL),
    b.mux(
      eq(b, header, 0xfd000400UL),
      n(b, 32, 0x7fe80000UL),
      n(b, 32, 0x7fef8000UL),
    ),
  )
  b.bit_or(
    e13_invalid(
      b,
      address,
      b.bit_or(header, n(b, 32, 0x02000000UL)),
      write,
      line,
      burst,
      wide,
    ),
    both(b, [
      wide,
      burst,
      line,
      b.bit_not(write),
      if negative {
        b.greater_equal(address, limit)
      } else {
        b.greater_than(address, limit)
      },
    ]),
  )
}

///|
/// Independent widened endpoint oracle; all 68 request bits are unconstrained.
pub fn adaptive_request_equivalence(
  negative~ : Bool = false,
) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3AdaptiveRequestEquivalence")
  let address = b.input("address", @wire.uint(32))
  let header = b.input("header", @wire.uint(32))
  let write = b.input("write", @wire.bits(1))
  let line = b.input("line", @wire.bits(1))
  let burst = b.input("burst", @wire.bits(1))
  let wide = b.input("wide", @wire.bits(1))
  let selected = any(b, [
    eq(b, header, 0xf5000400UL),
    eq(b, header, 0xf9000400UL),
    eq(b, header, 0xfd000400UL),
  ])
  let endpoint = b.add(
    b.zero_extend(address, 36),
    b.mux(
      eq(b, header, 0xf5000400UL),
      n(b, 36, 262143UL),
      b.mux(eq(b, header, 0xfd000400UL), n(b, 36, 524287UL), n(b, 36, 32767UL)),
    ),
  )
  let original = b.bit_or(
    contiguous_request_oracle(
      b,
      address,
      b.mux(
        eq(b, header, 0xf5000400UL),
        n(b, 32, 0xfa000400UL),
        b.bit_xor(header, n(b, 32, 0x03000000UL)),
      ),
      write,
      line,
      burst,
      wide,
    ),
    both(b, [
      wide,
      burst,
      line,
      b.bit_not(write),
      b.bit_or(
        b.slice(address, 10, 10),
        b.greater_equal(endpoint, n(b, 36, 0x7ff00000UL)),
      ),
    ]),
  )
  b.connect(b.output("original", @wire.bits(1)), b.bit_and(selected, original))
  b.connect(
    b.output("parallel", @wire.bits(1)),
    b.bit_and(
      selected,
      adaptive_invalid(b, address, header, write, line, burst, wide, negative~),
    ),
  )
  b.finish()
}

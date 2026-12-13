///|
fn e13_invalid(
  b : @wire.ModuleBuilder,
  address : @wire.Signal,
  header : @wire.Signal,
  write : @wire.Signal,
  line : @wire.Signal,
  burst : @wire.Signal,
  wide : @wire.Signal,
  negative~ : Bool = false,
) -> @wire.Signal raise {
  let legal_wide = both(b, [burst, line, b.bit_not(write)])
  let limit = b.mux(
    eq(b, header, 0xff000400UL),
    n(b, 32, 0x7ff80000UL),
    n(b, 32, 0x7fff8000UL),
  )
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
    b.bit_and(wide, b.bit_not(legal_wide)),
    both(b, [
      wide,
      legal_wide,
      any(b, [
        b.bit_not(eq(b, b.slice(address, 10, 0), 0UL)),
        if negative {
          b.greater_equal(address, limit)
        } else {
          b.greater_than(address, limit)
        },
      ]),
    ]),
  ])
}

///|
/// All raw request bits: independent original-extent oracle versus E13 admission.
pub fn e13_request_equivalence(negative~ : Bool = false) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3E13RequestEquivalence")
  let address = b.input("address", @wire.uint(32))
  let header = b.input("header", @wire.uint(32))
  let write = b.input("write", @wire.bits(1))
  let line = b.input("line", @wire.bits(1))
  let burst = b.input("burst", @wire.bits(1))
  let wide = b.input("wide", @wire.bits(1))
  let selected = b.bit_or(
    eq(b, header, 0xfb000400UL),
    eq(b, header, 0xff000400UL),
  )
  let old = e14_parallel_invalid(
    b,
    address,
    header,
    write,
    line,
    burst,
    wide,
    compact_extent=true,
    contiguous_weights=true,
  )
  let paired_original = b.bit_or(
    contiguous_request_oracle(
      b,
      address,
      b.bit_and(header, n(b, 32, 0xfeffffffUL)),
      write,
      line,
      burst,
      wide,
    ),
    both(b, [wide, burst, line, b.bit_not(write), b.slice(address, 10, 10)]),
  )
  b.connect(
    b.output("original", @wire.bits(1)),
    b.mux(selected, paired_original, old),
  )
  b.connect(
    b.output("parallel", @wire.bits(1)),
    b.mux(
      selected,
      e13_invalid(b, address, header, write, line, burst, wide, negative~),
      old,
    ),
  )
  b.finish()
}

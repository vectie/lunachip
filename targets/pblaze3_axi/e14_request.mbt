///|
fn full_stripe_invalid(
  b : @wire.ModuleBuilder,
  address : @wire.Signal,
  header : @wire.Signal,
  write : @wire.Signal,
  line : @wire.Signal,
  burst : @wire.Signal,
  wide : @wire.Signal,
  compact_extent~ : Bool = false,
) -> @wire.Signal raise {
  fn tags(prefix : UInt64) -> @wire.Signal raise {
    any(b, [2048UL, 4096UL, 6144UL].map(pitch => eq(b, header, prefix | pitch)))
  }
  let prefetch = tags(0xfc000000UL)
  invalid_request(
    b,
    address,
    header,
    write,
    line,
    burst,
    wide,
    wide1024=true,
    deep_batch=true,
    strided_rows=true,
    group64=Some(tags(0xf0000000UL)),
    slice1k=Some(b.bit_or(tags(0xf8000000UL), prefetch)),
    prefetch=Some(prefetch),
    compact_extent~,
  )
}

///|
// Check the unmodified raw-header path in parallel with the six exact E141
// cases. This removes header normalization from the generic extent arithmetic.
// The encoded path still reserves each complete logical 1 KiB slot, including
// its padding, and applies the original scalar/line/burst legality rules.
// This helper requires the full strided_rows + prefetch_row_blocks profile.
// Other bridge profiles must retain their own parameterized validator.
fn e14_parallel_invalid(
  b : @wire.ModuleBuilder,
  address : @wire.Signal,
  header : @wire.Signal,
  write : @wire.Signal,
  line : @wire.Signal,
  burst : @wire.Signal,
  wide : @wire.Signal,
  negative~ : Bool = false,
  compact_extent~ : Bool = false,
  contiguous_weights~ : Bool = false,
) -> @wire.Signal raise {
  let selected : Array[@wire.Signal] = []
  let outside : Array[@wire.Signal] = []
  for (prefix, rows) in [(0xfa000000UL, 32UL), (0xfe000000UL, 512UL)] {
    for
      pitch in [2048UL, 4096UL, 6144UL] +
      (if contiguous_weights { [1024UL] } else { [] }) {
      let tag = eq(b, header, prefix | pitch)
      let limit = 0x80000000UL - (rows - 1UL) * pitch - 1024UL
      selected.push(tag)
      outside.push(
        b.bit_and(
          tag,
          if negative {
            b.greater_equal(address, n(b, 32, limit))
          } else {
            b.greater_than(address, n(b, 32, limit))
          },
        ),
      )
    }
  }
  let legal_wide = both(b, [burst, line, b.bit_not(write)])
  let encoded = any(b, [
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
      any(b, [b.bit_not(eq(b, b.slice(address, 9, 0), 0UL)), any(b, outside)]),
    ]),
  ])
  b.mux(
    any(b, selected),
    encoded,
    full_stripe_invalid(
      b,
      address,
      header,
      write,
      line,
      burst,
      wide,
      compact_extent~,
    ),
  )
}

///|
/// Full strided/prefetch profile evidence seam for all 68 raw request bits. The negative
/// control rejects the last valid logical 1 KiB slot of an E141 request.
///
/// ```mbt check
/// test {
///   assert_eq(@pblaze3_axi.e14_request_equivalence().outputs().length(), 2)
/// }
/// ```
pub fn e14_request_equivalence(
  negative~ : Bool = false,
  compact_extent~ : Bool = false,
  contiguous_weights~ : Bool = false,
) -> @ir.Module raise {
  let b = @wire.ModuleBuilder::new("Pblaze3E14RequestEquivalence")
  let address = b.input("address", @wire.uint(32))
  let header = b.input("header", @wire.uint(32))
  let write = b.input("write", @wire.bits(1))
  let line = b.input("line", @wire.bits(1))
  let burst = b.input("burst", @wire.bits(1))
  let wide = b.input("wide", @wire.bits(1))
  let selected = any(
    b,
    [
      0xfa000800UL, 0xfa001000UL, 0xfa001800UL, 0xfe000800UL, 0xfe001000UL, 0xfe001800UL,
    ].map(tag => eq(b, header, tag)),
  )
  let shape = b.mux(selected, b.bit_and(header, n(b, 32, 0xfdffffffUL)), header)
  let original = full_stripe_invalid(
    b, address, shape, write, line, burst, wide,
  )
  let original = if contiguous_weights {
    b.mux(
      b.bit_or(eq(b, header, 0xfa000400UL), eq(b, header, 0xfe000400UL)),
      contiguous_request_oracle(b, address, header, write, line, burst, wide),
      original,
    )
  } else {
    original
  }
  let parallel = e14_parallel_invalid(
    b,
    address,
    header,
    write,
    line,
    burst,
    wide,
    negative~,
    compact_extent~,
    contiguous_weights~,
  )
  b.connect(b.output("original", @wire.bits(1)), original)
  b.connect(b.output("parallel", @wire.bits(1)), parallel)
  b.finish()
}

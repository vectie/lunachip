///|
// Source response counting uses the original 1024-byte logical row even
// though E141 reads only 896 physical bytes. Rejecting a request remains the
// AXI bridge's responsibility; only exact supported tags are normalized.
fn e14_request_header(
  b : @wire.ModuleBuilder,
  header : @wire.Signal,
  contiguous_weights~ : Bool = false,
  paired_e13~ : Bool = false,
  adaptive_weights~ : Bool = false,
) -> @wire.Signal raise {
  let header = if adaptive_weights {
    let header = b.mux(
      eq(b, header, 0xf5000400UL),
      n(b, 32, 0xfd000400UL),
      header,
    )
    let selected = b.bit_or(
      eq(b, header, 0xf9000400UL),
      eq(b, header, 0xfd000400UL),
    )
    b.mux(selected, b.bit_xor(header, n(b, 32, 0x03000000UL)), header)
  } else {
    header
  }
  let header = if paired_e13 {
    let paired = b.bit_or(
      eq(b, header, 0xfb000400UL),
      eq(b, header, 0xff000400UL),
    )
    b.mux(paired, b.bit_and(header, n(b, 32, 0xfeffffffUL)), header)
  } else {
    header
  }
  let selected = any(
    b,
    ([
      0xfa000800UL, 0xfa001000UL, 0xfa001800UL, 0xfe000800UL, 0xfe001000UL, 0xfe001800UL,
    ] +
    (if contiguous_weights { [0xfa000400UL, 0xfe000400UL] } else { [] })).map(tag => {
      eq(b, header, tag)
    }),
  )
  b.mux(selected, b.bit_and(header, n(b, 32, 0xfdffffffUL)), header)
}

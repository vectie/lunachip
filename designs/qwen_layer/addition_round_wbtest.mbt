///|
test "lookahead addition packing preserves RNE promotion and exponent wrap" {
  let b = @wire.ModuleBuilder::new("addition_round_equivalence")
  let sign = b.input("sign", @wire.bits(1))
  let exponent = b.input("exponent", @wire.uint(9))
  let sig = b.input("sig", @wire.uint(27))
  b.connect(
    b.output("old", @wire.uint(32)),
    addition_pack(b, sign, exponent, sig),
  )
  b.connect(
    b.output("new", @wire.uint(32)),
    addition_pack_lookahead(b, sign, exponent, sig),
  )
  let s = @sim.Simulator::prepare(b.finish())
  for sign in [0UL, 1UL] {
    s.set_input("sign", @wave.LogicValue::from_uint64(width=1, value=sign))
    for exponent in [0UL, 1UL, 2UL, 253UL, 254UL, 255UL, 256UL, 510UL, 511UL] {
      s.set_input(
        "exponent",
        @wave.LogicValue::from_uint64(width=9, value=exponent),
      )
      for hidden in [0UL, 1UL] {
        for fraction in [0UL, 1UL, 0x3fffffUL, 0x7ffffeUL, 0x7fffffUL] {
          for grs in 0..<8 {
            let sig = (hidden << 26) | (fraction << 3) | grs.to_uint64()
            s.set_input(
              "sig",
              @wave.LogicValue::from_uint64(width=27, value=sig),
            )
            s.settle()
            assert_eq(s.output("new"), s.output("old"))
          }
        }
      }
    }
  }
}

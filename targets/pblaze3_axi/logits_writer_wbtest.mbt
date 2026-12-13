///|
test "WB11 independent AW W B stalls, address capture, errors and reset" {
  let b = @wire.ModuleBuilder::new("wb11_writer")
  let d = b.rising_edge(b.input("clock", @wire.clock()))
  let reset = b.input("reset", @wire.reset())
  b.input_timing(reset, SampledIn(d.id()))
  let r = b.synchronous_reset(reset, 0UL)
  fn pin(s : String) -> @wire.Signal raise {
    input(b, d, s, 1)
  }
  let p = logits_writer(
    b,
    d,
    r,
    pin("start"),
    pin("owner"),
    pin("complete"),
    pin("safe"),
    b.bit_not(b.reset_asserted(reset)),
    pin("awready"),
    pin("wready"),
    pin("bvalid"),
    input(b, d, "bresp", 2),
  )
  for
    (name, signal) in [
      ("active", p.active),
      ("aw", p.aw),
      ("w", p.w),
      ("second", p.second),
      ("ready", p.ready),
      ("poison", p.poison),
      ("address", p.address),
    ] {
    out(b, d, name, signal)
  }
  let sim = @sim.Simulator::prepare(b.finish())
  fn set(name : String, width : Int32, value : UInt64) -> Unit raise {
    sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn check(name : String, value : Bool) -> Unit raise {
    assert_eq(
      sim.output(name).value_bits(),
      if value {
        1UL
      } else {
        0UL
      },
      msg=name,
    )
  }
  set("clock", 1, 0UL)
  let mut time = 0UL
  for mode in 0..<10 {
    let mut aw = false
    let mut beats = 0
    let mut live = false
    for tick in 0..<32 {
      let start = tick == 1
      let cancel = tick == 0 || (mode == 9 && tick == 5)
      let awready = tick >= (if mode % 2 == 0 { 4 } else { 12 })
      let wready = tick % 3 == 0 && (mode % 2 == 1 || tick > 7)
      let valid = tick >= 19
      let success = mode != 2
      let allow = mode < 3 || mode >= 8
      for
        (name, x) in [
          ("reset", cancel),
          ("start", start),
          ("owner", mode != 3),
          ("complete", mode != 4),
          ("safe", mode != 5),
          ("awready", awready),
          ("wready", wready),
          ("bvalid", valid),
        ] {
        set(name, 1, if x { 1UL } else { 0UL })
      }
      set("bresp", 2, if success { 0UL } else { 2UL })
      set(
        "request_wb_address",
        32,
        if !start {
          0UL
        } else if mode == 6 {
          0x60000004UL
        } else if mode == 7 {
          0x50000000UL
        } else {
          0x60000100UL
        },
      )
      sim.settle()
      let running = live && !cancel
      let response = running && aw && beats == 2 && valid
      if tick > 0 {
        check("active", live)
        check("aw", running && !aw)
        check("w", running && beats < 2)
        check("ready", running && aw && beats == 2)
        if running {
          check("second", beats > 0)
          assert_eq(sim.output("address").value_bits(), 0x60000100UL)
        }
        check("response_wb_done", response && success)
        check("poison", (response && !success) || (start && !allow))
      }
      if running {
        if awready {
          aw = true
        }
        if wready && beats < 2 {
          beats += 1
        }
      }
      live = !cancel && !response && (live || (allow && start))
      sim.apply_event(
        @sim.TimestampEvent::checked(
          @sim.SimulationTime::from_uint64(time),
          [],
          [@ir.ClockDomainId::new(0)],
        ),
      )
      time += 1UL
    }
    assert_false(live)
  }
}

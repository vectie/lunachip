///|
test "MIG metadata classification reconciles with an independent transaction queue" {
  let h = monitor_harness(classify_metadata=true)
  let counts = Array::make(15, 0)
  let sync = Array::make(3, false)
  let mut tap = Array::make(8, false)
  let traffic : Array[Int32] = []
  let classes : Array[Bool] = []
  let mut consumed = 0
  let mut retired = 0
  let mut previous : Bool? = None
  let mut seed = 0x719b3eUL
  for cycle in 0..<3000 {
    seed = seed * 1664525UL + 1013904223UL
    let active = cycle < 1500
    let available = consumed < traffic.length()
    let av = active && traffic.length() - consumed < 16 && (seed & 15UL) < 2UL
    let ar = (seed & 24UL) != 8UL
    let rv = available && (!active || (seed & 96UL) != 32UL)
    let rr = !active || (seed & 384UL) != 128UL
    let last = traffic.get(consumed) == Some(1)
    let other = !av && !available && active && cycle % 17 == 0
    let meta = cycle % 5 < 2
    let raw = [
      av || other,
      ar,
      !other,
      rv || other,
      rr,
      !other,
      last || other,
      meta,
    ]
    let scope = active && cycle % 97 < 65
    if av && ar {
      traffic.push(((seed >> 9) & 3UL).to_int() + 1)
    }
    if rv && rr {
      traffic[consumed] -= 1
      if traffic[consumed] == 0 {
        consumed += 1
      }
    }
    let accepted = tap[0] && tap[1] && tap[2]
    let read = tap[3] && tap[4] && tap[5]
    let complete = read && tap[6]
    let empty = classes.length() == retired
    let oldest = if empty { tap[7] } else { classes[retired] }
    let pending_gap = !tap[3] && !empty
    let empty_gap = !tap[3] && empty
    let offered = tap[0] && tap[2]
    let idle = empty_gap && !offered
    let stalled = tap[0] && tap[2] && !tap[1]
    let events = [
      accepted && tap[7],
      accepted && !tap[7],
      read && oldest,
      read && !oldest,
      complete && oldest,
      complete && !oldest,
      pending_gap && oldest,
      pending_gap && !oldest,
      empty_gap && offered && tap[7],
      empty_gap && offered && !tap[7],
      idle && previous == Some(true),
      idle && previous == Some(false),
      idle && previous == None,
      stalled && tap[7],
      stalled && !tap[7],
    ]
    for i, event in events {
      if sync[2] && event {
        counts[i] += 1
      }
    }
    if accepted {
      classes.push(tap[7])
    }
    if complete {
      previous = Some(oldest)
      retired += 1
    }
    for
      i, name in [
        "arvalid", "arready", "arselect", "rvalid", "rready", "rselect", "rlast",
      ] {
      h.set("mig_" + name, 1, if raw[i] { 1UL } else { 0UL })
    }
    h.set("mig_araddr", 31, if meta { 0x7ff00000UL } else { 0x12340000UL })
    h.set("weight_scope", 1, if scope { 1UL } else { 0UL })
    h.tick()
    sync[2] = sync[1]
    sync[1] = sync[0]
    sync[0] = scope
    tap = raw
  }
  assert_eq(retired, classes.length())
  assert_eq(h.read(12UL), (0UL, 2UL))
  for i, count in counts {
    assert_eq(
      h.read(0x15cUL + i.to_uint64() * 4UL),
      (0UL, count.to_uint64()),
      msg="counter \{i}",
    )
  }
  assert_eq(h.read(0x198UL), (0UL, 0UL))
  for
    (offset, expected) in [
      (0x124UL, counts[0] + counts[1]),
      (0x12cUL, counts[2] + counts[3]),
      (0x134UL, counts[6] + counts[7]),
      (0x138UL, counts[8] + counts[9] + counts[10] + counts[11] + counts[12]),
    ] {
    assert_eq(h.read(offset), (0UL, expected.to_uint64()))
  }
  assert_true(
    counts[6] > 0 && counts[7] > 0 && counts[10] > 0 && counts[11] > 0,
  )
}

///|
test "MIG metadata classification fails closed on overflow and unowned R" {
  for overflow in [false, true] {
    let h = monitor_harness(classify_metadata=true)
    if overflow {
      for name in ["arvalid", "arready", "arselect"] {
        h.set("mig_" + name, 1, 1UL)
      }
      for _ in 0..<34 {
        h.tick()
      }
      h.set("mig_arvalid", 1, 0UL)
    } else {
      for name in ["rvalid", "rready", "rselect"] {
        h.set("mig_" + name, 1, 1UL)
      }
      h.tick()
      h.tick()
      h.set("mig_rvalid", 1, 0UL)
    }
    h.tick()
    assert_eq(h.read(0x198UL), (0UL, 1UL))
    h.set("reset", 1, 1UL)
    h.tick()
    h.set("reset", 1, 0UL)
    assert_eq(h.read(0x198UL), (0UL, 0UL))
  }
}

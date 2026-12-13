///|
priv struct ScratchMirror {
  rams : Array[@wire.Memory]
  word : @wire.Signal
  words : Array[@wire.Signal]
  third : @wire.Signal?
}

///|
fn Machine::word_ram(m : Machine, name : String) -> @wire.Memory raise {
  m.b.synchronous_memory(
    name,
    @wire.uint(32),
    32768,
    m.d,
    read_write_policy=ReadOld,
    multi_write_policy=Reject,
  )
}

///|
// Give each operand its own 1R1W block-RAM leaf. Both observe the same
// committed host, DMA, matrix and vector writes. The complementary address
// mapping preserves separate physical write-address nets for the two leaves.
fn scratch_mirror(m : Machine, vector4~ : Bool = false) -> ScratchMirror? raise {
  if !m.dual_read {
    return None
  }
  let b = m.b
  Some(
    scratch_read_banks(
      m,
      "scratch_b",
      b.truncate(
        if m.dual_vector {
          b.mux(
            dual_vector_selected(m),
            b.add(
              m.v("a"),
              b.add(m.v("p_chunk"), b.zero_extend(m.v("p_index"), 32)),
            ),
            m.v("bi"),
          )
        } else {
          m.v("bi")
        },
        15,
      ),
      b.bit_and(
        if m.dual_vector {
          either(b, [
            m.is_state(29UL),
            b.bit_and(m.is_state(24UL), fused_swiglu_op(m)),
            b.bit_and(m.is_state(20UL), dual_vector_selected(m)),
          ])
        } else if m.fused_swiglu {
          b.bit_or(
            m.is_state(29UL),
            b.bit_and(m.is_state(24UL), fused_swiglu_op(m)),
          )
        } else {
          m.is_state(29UL)
        },
        b.bit_not(b.reset_asserted(m.rs)),
      ),
      vector4~,
      complementary=true,
    ),
  )
}

///|
fn write_scratch(
  m : Machine,
  scratch : ScratchMirror,
  mirror : ScratchMirror?,
  address : @wire.Signal,
  data : @wire.Signal,
  enable : @wire.Signal,
  vector~ : VectorWrite? = None,
) -> Unit raise {
  for (storage, complementary) in [(Some(scratch), false), (mirror, true)] {
    if storage is Some(other) {
      scratch_write_banks(
        m,
        other,
        address,
        data,
        enable,
        complementary~,
        vector~,
      )
    }
  }
}

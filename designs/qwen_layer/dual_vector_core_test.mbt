///|
test "DUV1 shared reads preserve two activations, retirement banks and dependent vectors" {
  dual_vector_core_check(false)
}

///|
test "TV31 three independent activation reads, all 24 retirement slots and dependent stores" {
  dual_vector_core_check(true, shared_load=true, triple=true)
}

///|
fn dual_vector_core_check(
  stream512 : Bool,
  shared_load~ : Bool = false,
  triple~ : Bool = false,
) -> Unit raise {
  let contexts = if triple { 3 } else { 2 }
  let hw = deep_add_machine(
    triple_vector=triple,
    gemv_rows2=triple,
    direct_reduction_writeback=triple,
    true,
    lossless_e14=true,
    context16=true,
    contiguous_weights=true,
    subtile_weights=true,
    paired_e13=true,
    adaptive_weights=true,
    dual_vector=true,
    adaptive_stream512=stream512,
    shared_load~,
    eager_stripe_prefetch=true,
    pipeline_weight_fill=true,
    pipeline_matrix_ports=true,
    staged_weight_geometry=true,
    pipeline_decode=true,
    pipeline_pointer_check=true,
    pipeline_program_read=true,
    short_reduction_feedback=true,
    eager_weight_reads=true,
    vector4=true,
    row_write4=true,
    state_scratch_mux=true,
    fused_swiglu=true,
    store_observer=true,
  ) catch {
    @ir.IrError::WidthMismatch(operation~, expected~, actual~) =>
      fail(
        "DUV1 elaborate width \{operation}: expected \{expected}, actual \{actual}",
      )
    e => raise e
  }
  let s = @sim.Simulator::prepare(hw)
  fn put(name : String, width : Int32, value : UInt64) -> Unit raise {
    s.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  }
  fn get(name : String) -> UInt64 raise {
    let x = s.output(name)
    assert_true(x.is_fully_known(), msg=name)
    x.value_bits()
  }
  fn activation(context : Int32, col : Int32) -> Float {
    Float::from_double(
      if triple && context == 2 {
        -0.5 - (col % 9).to_double() / 16.0
      } else if context == 0 && (!shared_load || triple) {
        1.0 + (col % 7).to_double() / 8.0
      } else {
        2.0 + (col % 5).to_double() / 4.0
      },
    )
  }
  fn weight(row : Int32, col : Int32) -> UInt32 {
    (((row + col) % 2).reinterpret_as_uint() << 15) |
    (120U << 7) |
    ((row * 17 + col * 13) % 128).reinterpret_as_uint()
  }
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      put(name, node.signal_type().width().bits(), 0UL)
    }
  }
  for n in [64, 128, 512] {
    put("reset", 1, 1UL)
    s.rising_edge("clock")
    put("reset", 1, 0UL)
    put("memory_healthy", 1, 1UL)
    put("mac_credit", 1, 1UL)
    put("scratch_read", 1, 0UL)
    put("scratch_write", 1, 1UL)
    for col in 0..<1024 {
      put("scratch_address", 15, col.to_uint64())
      put(
        "scratch_data",
        32,
        if shared_load {
          0xdeadbeefUL
        } else {
          activation(0, col).reinterpret_as_uint().to_uint64()
        },
      )
      s.rising_edge("clock")
    }
    put("scratch_write", 1, 0UL)
    let program : Array[Array[UInt32]] = []
    emit(program, 14U, 0U, 0U, 0U, 1024U, ddr=0x10000000U)
    if shared_load {
      program[0][10] = if triple { 4U } else { 3U }
      if triple {
        // Common vector is retained by context 1. Overwrite 0 and 2 only.
        for c in [0U, 2U] {
          emit(program, 14U, 0U, 0U, 0U, 1024U, ddr=0x10001000U + c * 4096U)
          program.last().unwrap()[15] = c
        }
      }
    } else {
      program[0][15] = 1U
    }
    emit(
      program,
      4U,
      8192U,
      0U,
      0U,
      n.reinterpret_as_uint(),
      k=1024U,
      ddr=0x40000000U,
      flags=if triple { 10U } else { 9U },
    )
    for context in 0..<contexts {
      emit(program, 2U, 10000U, 8192U, 8192U, n.reinterpret_as_uint())
      program.last().unwrap()[15] = context.reinterpret_as_uint()
      emit(
        program,
        15U,
        0U,
        10000U,
        0U,
        n.reinterpret_as_uint(),
        ddr=0x60000000U + context.reinterpret_as_uint() * 4096U,
      )
      program.last().unwrap()[15] = context.reinterpret_as_uint()
    }
    emit(program, 0U, 0U, 0U, 0U, 0U)
    put("program_write", 1, 1UL)
    for i, row in program {
      for j, word in row {
        put("program_address", 15, (i * 16 + j).to_uint64())
        put("program_data", 32, word.to_uint64())
        s.rising_edge("clock")
      }
    }
    put("program_write", 1, 0UL)
    put("program_count", 12, program.length().to_uint64())
    put("start", 1, 1UL)
    s.rising_edge("clock")
    put("start", 1, 0UL)
    let sums = Array::make(contexts * n, 0.0F)
    let returned : Array[(Int32, Int32, Array[Float])] = []
    let mut left = 0
    let mut matrix_response = false
    let mut load_address = 0UL
    let mut writes_response = false
    let mut weight_beats = 0
    let mut issued = 0
    let mut stored = 0
    let mut requests = 0
    let mut done = false
    let mut credit_low_edges = 0
    let mut credit_stall_edges = 0
    for edge in 0..<40000 {
      // Sustained and short backpressure across every row/column boundary.
      // The bridge reserves FIFO capacity for the three already issued
      // packet stages; all packets still have
      // to appear exactly once and in their original order below.
      let credit = edge % 31 < 22
      put("mac_credit", 1, if credit { 1UL } else { 0UL })
      if credit {
        credit_low_edges = 0
      } else {
        credit_low_edges += 1
        if credit_low_edges > 4 {
          assert_eq(get("mac_issue"), 0UL, msg="credit pipeline must drain")
          credit_stall_edges += 1
        }
      }
      let accept = left == 0 && edge % 7 != 2 && get("ddr_request_valid") == 1UL
      let response = left > 0 && edge % 11 != 5
      let req_address = get("ddr_request_address")
      let req_write = get("ddr_request_write") == 1UL
      if accept && req_address >= 0x40000000UL && !req_write {
        assert_eq(
          get("ddr_request_data"),
          if stream512 && n == 512 {
            0xf5000400UL
          } else {
            0xf9000400UL
          },
          msg="DUV1 must request adaptive decoding",
        )
      }
      put("ddr_request_ready", 1, if accept { 1UL } else { 0UL })
      put("ddr_response_valid", 1, if response { 1UL } else { 0UL })
      put("ddr_response_last", 1, if response && left == 1 { 1UL } else { 0UL })
      for i in 0..<32 {
        let bits = if matrix_response {
          let packet = weight_beats % (4 * n)
          let row = packet % n
          let col = weight_beats / (4 * n) * 256 + packet / n * 64 + 2 * i
          weight(row, col).to_uint64() |
          (weight(row, col + 1).to_uint64() << 16)
        } else if writes_response {
          0UL
        } else {
          let offset = (load_address - 0x10000000UL).to_int()
          activation(
            if offset < 4096 {
              1
            } else {
              offset / 4096 - 1
            },
            offset % 4096 / 4 + i,
          )
          .reinterpret_as_uint()
          .to_uint64()
        }
        put(
          "ddr_response_data" + (if i == 0 { "" } else { i.to_string() }),
          32,
          bits,
        )
      }
      if get("mac_issue") == 1UL {
        let col = issued / (n / 64)
        let slot = issued % (n / 64)
        if triple {
          assert_eq(get("mac_count"), 3UL)
          assert_eq(
            get("mac_activation2"),
            activation(2, col).reinterpret_as_uint().to_uint64(),
          )
        } else {
          assert_eq(get("mac_pair"), 1UL)
        }
        assert_eq(get("mac_slot"), slot.to_uint64())
        assert_eq(
          get("mac_activation"),
          activation(0, col).reinterpret_as_uint().to_uint64(),
          msg="first activation col=\{col}",
        )
        assert_eq(
          get("mac_activation1"),
          activation(1, col).reinterpret_as_uint().to_uint64(),
          msg="second activation col=\{col}",
        )
        for lane in 0..<64 {
          let row = 64 * slot + lane
          assert_eq(
            get("mac_weight\{lane}"),
            weight(row, col).to_uint64(),
            msg="weight row=\{row} col=\{col}",
          )
          for context in 0..<contexts {
            let product = activation(context, col) *
              Float::reinterpret_from_uint(weight(row, col) << 16)
            sums[context * n + row] = sums[context * n + row] + product
          }
        }
        if get("mac_last") == 1UL {
          for context in 0..<contexts {
            returned.push(
              (
                edge + 32 + context,
                slot * contexts + context,
                Array::makei(64, i => sums[context * n + slot * 64 + i]),
              ),
            )
          }
        }
        issued += 1
      }
      let retire = !returned.is_empty() && returned[0].0 <= edge
      put("mac_retire", 1, if retire { 1UL } else { 0UL })
      if retire {
        let (_, slot, words) = returned.remove(0)
        put("mac_retired_slot", if triple { 5 } else { 4 }, slot.to_uint64())
        for i, word in words {
          put("mac_sum\{i}", 32, word.reinterpret_as_uint().to_uint64())
        }
      }
      if get("store_fill_valid") == 1UL {
        assert_true(stored < contexts * n)
        let expected = sums[stored] + sums[stored]
        assert_eq(
          get("store_word"),
          expected.reinterpret_as_uint().to_uint64(),
          msg="dependent store context=\{stored/n} row=\{stored%n}",
        )
        stored += 1
      }
      s.rising_edge("clock")
      if response {
        left -= 1
        if matrix_response {
          weight_beats += 1
        }
      }
      if accept {
        matrix_response = req_address >= 0x40000000UL && !req_write
        writes_response = req_write
        load_address = req_address
        left = if matrix_response {
          if stream512 && n == 512 {
            2048
          } else {
            256
          }
        } else {
          1
        }
        if matrix_response {
          requests += 1
        }
      }
      assert_eq(get("fault"), 0UL, msg="edge=\{edge} error=\{get("error")}")
      if get("busy") == 0UL {
        done = true
        break
      }
    }
    assert_true(done)
    assert_true(credit_stall_edges > 0)
    assert_eq(issued, n * 16)
    assert_eq(weight_beats, n * 16)
    assert_eq(requests, if stream512 && n == 512 { 4 } else { n / 16 })
    assert_eq(stored, contexts * n)
    // Host access returns to context zero after the final nonzero context.
    put("scratch_read", 1, 1UL)
    for i in 0..<n {
      put("scratch_read_address", 15, (8192 + i).to_uint64())
      s.rising_edge("clock")
      assert_eq(
        get("scratch_read_data"),
        sums[i].reinterpret_as_uint().to_uint64(),
      )
    }
    println(
      (if triple { "TV31" } else { "DUV1" }) +
      "_CANONICAL_CORE_PASS rows=\{n} shared_packets=\{weight_beats} context_store_words=\{stored}",
    )
  }
}

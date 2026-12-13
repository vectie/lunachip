///|
/// Preserve the XPM synchronizer. Add an equal register stage to every
/// consumer in the fast domain, including the eight groups in mac_array.
fn local_matrix_transport(
  prefix : String,
  suffix : String,
) -> (String, String) raise {
  fn replace(s : String, old : String, next : String) -> String raise {
    assert_eq(s.split(old).count(), 2, msg=old)
    s.replace(old~, new=next)
  }
  let reset =
    #| wire clear_sync;
    #| (* dont_touch = "yes" *) reg mac_clear = 1'b1;
    #| (* dont_touch = "yes" *) reg result_clear = 1'b1;
    #| always @(posedge mac_clock) begin
    #|   mac_clear <= clear_sync;
    #|   result_clear <= clear_sync;
    #| end
  // Empty or simultaneous consume enables a refill. The XPM read enable
  // depends only on registered data, occupancy and FIFO status.
  let head =
    #| wire [1126:0] fifo_word;
    #| reg [1126:0] cmd;
    #| reg head_valid;
    #| wire ready;
    #| wire head_open = !head_valid || ready;
    #| wire pop = head_open && !mac_clear && !cmd_rd_busy && !cmd_empty;
    #| always @(posedge mac_clock) begin
    #|   if(mac_clear || cmd_rd_busy) head_valid <= 1'b0;
    #|   else if(head_open) head_valid <= !cmd_empty;
    #|   if(pop) cmd <= fifo_word;
    #| end
  let old =
    #| wire [1126:0] cmd;
    #| wire ready;
    #| wire pop = ready && !mac_clear && !cmd_rd_busy && !cmd_empty;
  let p = replace(
    prefix, ".FIFO_MEMORY_TYPE(\"block\")", ".FIFO_MEMORY_TYPE(\"distributed\")",
  )
  let p = replace(p, " wire mac_clear;", reset)
  let p = replace(p, ".dest_rst(mac_clear)", ".dest_rst(clear_sync)")
  let p = replace(p, old, head)
  let p = replace(p, ".dout(cmd)", ".dout(fifo_word)")
  let s = replace(suffix, ".reset(mac_clear)", ".reset(clear_sync)")
  let s = replace(
    s, "send_result <= !mac_clear", "send_result <= !result_clear",
  )
  let s = replace(
    s, ".rst(mac_clear),.push(send_result && !mac_clear", ".rst(result_clear),.push(send_result && !result_clear",
  )
  let s = replace(
    s, "if(mac_clear) result_fault", "if(result_clear) result_fault",
  )
  (p, s)
}

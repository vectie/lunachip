///|
/// DUV1 vendor CDC boundary. Scheduling is emitted from canonical LunaWire
/// paired_vector_issue; XPM owns only clock-domain storage and reset transfer.
/// Each FIFO entry carries both activations and one shared weight packet.
pub fn paired_clock_bridge_rtl(
  e : @sv.EmittedDesign,
  issue_rtl : String,
  staged_broadcast~ : Bool = true,
  triple_vector~ : Bool = false,
  local_transport~ : Bool = false,
) -> String raise {
  assert_true(!local_transport || (triple_vector && staged_broadcast))
  let ports : Array[String] = []
  for
    (name, pin) in [
      ("clock", "mac_clock"),
      ("reset", "mac_clear"),
      ("clear", "mac_clear"),
      ("running", "!mac_clear && !cmd_rd_busy"),
      (
        "input_valid",
        if local_transport {
          "head_valid && !cmd_rd_busy"
        } else {
          "!cmd_empty && !cmd_rd_busy"
        },
      ),
      if triple_vector {
        ("input_count", "cmd[1126:1125]")
      } else {
        ("input_pair", "cmd[1093]")
      },
      (
        "input_row",
        if triple_vector {
          "cmd[1124:1122]"
        } else {
          "cmd[1092:1090]"
        },
      ),
      ("input_first", if triple_vector { "cmd[1121]" } else { "cmd[1089]" }),
      ("input_last", if triple_vector { "cmd[1120]" } else { "cmd[1088]" }),
      ("activation0", "cmd[1055:1024]"),
      ("activation1", "cmd[1087:1056]"),
    ] {
    ports.push("." + mapped(e, name, InputPort) + "(" + pin + ")")
  }
  if triple_vector {
    assert_true(staged_broadcast)
    ports.push("." + mapped(e, "activation2", InputPort) + "(cmd[1119:1088])")
  }
  for i in 0..<32 {
    ports.push("." + mapped(e, "weight\{i}", InputPort) + "(cmd[\{32*i}+:32])")
    ports.push(
      "." +
      mapped(e, "mac_weight\{i}", OutputPort) +
      "(mac_weights[\{32*i}+:32])",
    )
  }
  for
    (name, pin) in [
      ("input_ready", "ready"),
      ("issue", "mac_issue"),
      ("slot", "mac_slot"),
      ("first", "mac_first"),
      ("last", "mac_last"),
      ("activation", "mac_activation"),
      ("phase", ""),
      ("ring", ""),
    ] {
    if triple_vector && name == "phase" {
      continue
    }
    ports.push("." + mapped(e, name, OutputPort) + "(" + pin + ")")
  }
  let prefix =
    #|module paired_packet_fifo #(parameter WIDTH=1)(
    #| input wire wr_clk, rd_clk, rst, push, pop, input wire [WIDTH-1:0] din,
    #| output wire [WIDTH-1:0] dout, output wire full, near_full, empty, wr_busy, rd_busy);
    #| xpm_fifo_async #(.FIFO_MEMORY_TYPE("block"),.FIFO_WRITE_DEPTH(32),
    #|   .WRITE_DATA_WIDTH(WIDTH),.READ_DATA_WIDTH(WIDTH),.CDC_SYNC_STAGES(2),
    #|   .READ_MODE("fwft"),.FIFO_READ_LATENCY(0),.PROG_FULL_THRESH(16),
    #|   .USE_ADV_FEATURES("0002"),.ECC_MODE("no_ecc")) storage(
    #|   .wr_clk(wr_clk),.rd_clk(rd_clk),.rst(rst),.din(din),.dout(dout),
    #|   .wr_en(push),.rd_en(pop),.full(full),.prog_full(near_full),.empty(empty),
    #|   .wr_rst_busy(wr_busy),.rd_rst_busy(rd_busy),.sleep(1'b0),
    #|   .injectsbiterr(1'b0),.injectdbiterr(1'b0));
    #|endmodule
    #|module ordered_clock_bridge(
    #| input wire clock, mac_clock, reset, flush, issue, first, last_col, pair,
    #| input wire [3:0] slot, input wire [4:0] phase,
    #| input wire [31:0] activation, activation1,
    #| input wire [1023:0] weights, output wire credit, fault, retire,
    #| output wire [3:0] retired_slot, output wire [2047:0] sums);
    #| reg [15:0] reset_hold = '1;
    #| always @(posedge clock) reset_hold <= (reset || flush) ? '1 : {reset_hold[14:0],1'b0};
    #| wire core_clear = reset_hold[15];
    #| wire mac_clear;
    #| xpm_cdc_sync_rst #(.DEST_SYNC_FF(3),.INIT(1),.INIT_SYNC_FF(1)) fast_reset(
    #|   .src_rst(core_clear),.dest_clk(mac_clock),.dest_rst(mac_clear));
    #| wire cmd_full,cmd_near,cmd_empty,cmd_wr_busy,cmd_rd_busy;
    #| wire capture = issue && !core_clear && !cmd_wr_busy && !cmd_full;
    #| reg ingress_valid;
    #| reg [1093:0] ingress;
    #| always @(posedge clock) begin
    #|   ingress_valid <= !core_clear && capture;
    #|   ingress <= {pair,slot[2:0],first,last_col,activation1,activation,weights};
    #| end
    #| wire push = ingress_valid && !core_clear && !cmd_wr_busy && !cmd_full;
    #| wire [1093:0] cmd;
    #| wire ready;
    #| wire pop = ready && !mac_clear && !cmd_rd_busy && !cmd_empty;
    #| assign credit = !(reset || flush || core_clear || cmd_wr_busy || cmd_near || cmd_full);
    #| paired_packet_fifo #(.WIDTH(1094)) commands(.wr_clk(clock),.rd_clk(mac_clock),
    #|   .rst(core_clear),.push(push),.pop(pop),.din(ingress),.dout(cmd),.full(cmd_full),
    #|   .near_full(cmd_near),.empty(cmd_empty),.wr_busy(cmd_wr_busy),.rd_busy(cmd_rd_busy));
    #| wire mac_issue,mac_first,mac_last;
    #| wire [3:0] mac_slot;
    #| wire [31:0] mac_activation;
    #| wire [1023:0] mac_weights;
    #|
  let suffix =
    #| wire retired;
    #| wire [2047:0] raw_sums;
    #| mac_array array_i(.clock(mac_clock),.reset(mac_clear),.valid(mac_issue),.first(mac_first),
    #|   .activation(mac_activation),.weights(mac_weights),.sums(raw_sums),.result_valid(retired));
    #| reg [4:0] tag [0:46];
    #| always @(posedge mac_clock) begin
    #|   tag[0] <= {mac_last,mac_slot};
    #|   for(integer i=1;i<47;i=i+1) tag[i]<=tag[i-1];
    #| end
    #| reg send_result;
    #| reg [2051:0] result_packet;
    #| always @(posedge mac_clock) begin
    #|   send_result <= !mac_clear && retired && tag[46][4];
    #|   result_packet <= {tag[46][3:0],raw_sums};
    #| end
    #| wire ret_full,ret_empty,ret_wr_busy,ret_rd_busy;
    #| assign retire = !(reset || flush || core_clear || ret_empty || ret_rd_busy);
    #| paired_packet_fifo #(.WIDTH(2052)) results(.wr_clk(mac_clock),.rd_clk(clock),
    #|   .rst(mac_clear),.push(send_result && !mac_clear && !ret_full && !ret_wr_busy),.pop(retire),
    #|   .din(result_packet),.dout({retired_slot,sums}),.full(ret_full),.near_full(),
    #|   .empty(ret_empty),.wr_busy(ret_wr_busy),.rd_busy(ret_rd_busy));
    #| reg command_fault, result_fault;
    #| wire synced_result_fault;
    #| always @(posedge clock)
    #|   if(core_clear) command_fault <= 0;
    #|   else if((issue || ingress_valid) && (cmd_full || cmd_wr_busy) || (capture && slot[3])) command_fault <= 1;
    #| always @(posedge mac_clock)
    #|   if(mac_clear) result_fault <= 0;
    #|   else if(send_result && (ret_full || ret_wr_busy)) result_fault <= 1;
    #| xpm_cdc_single #(.DEST_SYNC_FF(3),.SRC_INPUT_REG(0)) result_fault_crossing(
    #|   .src_clk(mac_clock),.src_in(result_fault),.dest_clk(clock),.dest_out(synced_result_fault));
    #| assign fault = command_fault || synced_result_fault;
    #|endmodule
  let suffix = if staged_broadcast {
    suffix
  } else {
    suffix
    .replace(old="tag [0:46]", new="tag [0:45]")
    .replace(old="i<47", new="i<46")
    .replace_all(old="tag[46]", new="tag[45]")
  }
  // Only vendor-boundary widths and field ordering differ. The expander,
  // ring and all numerical state remain emitted from canonical IR.
  let prefix = if triple_vector {
    prefix
    .replace(old="last_col, pair,", new="last_col, input wire [1:0] count,")
    .replace(
      old="activation, activation1,",
      new="activation, activation1, activation2,",
    )
    .replace(old="[3:0] retired_slot", new="[4:0] retired_slot")
    .replace_all(old="[1093:0]", new="[1126:0]")
    .replace(
      old="{pair,slot[2:0],first,last_col,activation1,",
      new="{count,slot[2:0],first,last_col,activation2,activation1,",
    )
    .replace(old="WIDTH(1094)", new="WIDTH(1127)")
    .replace(old="[3:0] mac_slot", new="[4:0] mac_slot")
  } else {
    prefix
  }
  let suffix = if triple_vector {
    suffix
    .replace(old="[4:0] tag", new="[5:0] tag")
    .replace(old="tag[46][4]", new="tag[46][5]")
    .replace(old="tag[46][3:0]", new="tag[46][4:0]")
    .replace(old="[2051:0]", new="[2052:0]")
    .replace(old="WIDTH(2052)", new="WIDTH(2053)")
    .replace(old="capture && slot[3]", new="capture && (slot[3] || count == 0)")
  } else {
    suffix
  }
  let (prefix, suffix) = if local_transport {
    local_matrix_transport(prefix, suffix)
  } else {
    (prefix, suffix)
  }
  issue_rtl +
  "\n" +
  prefix +
  e.modules()[0].identifier() +
  " expander_i(" +
  ports.join(",") +
  ");\n" +
  suffix +
  "\n"
}

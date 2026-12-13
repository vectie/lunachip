///|
/// Export a combinational equality assertion with no input assumptions.
///
/// ```mbt check
/// test {
///   assert_eq(@pblaze3_axi.e14_request_formal_bundle().length(), 5)
/// }
/// ```
pub fn e14_request_formal_bundle(
  negative~ : Bool = false,
  compact_extent~ : Bool = false,
  contiguous_weights~ : Bool = false,
  paired_e13~ : Bool = false,
  adaptive_weights~ : Bool = false,
) -> ReadOnlyArray[@projection.Artifact] raise {
  let hw = if adaptive_weights {
    @axi.adaptive_request_equivalence(negative~)
  } else if paired_e13 {
    @axi.e13_request_equivalence(negative~)
  } else {
    @axi.e14_request_equivalence(
      negative~,
      compact_extent~,
      contiguous_weights~,
    )
  }
  let design = @ir.Design::single("pblaze3-e14-request-equivalence/v1", hw)
  let emitted = @systemverilog.emit_design(design)
  let inputs : Array[String] = []
  let wires : Array[String] = []
  let bindings : Array[String] = []
  for p in @verilator.collect_ports(hw, emitted.manifest()) {
    let range = if p.width() == 1 { "" } else { "[\{p.width() - 1}:0] " }
    if p.is_input() {
      inputs.push("input wire " + range + p.source_name())
    } else {
      wires.push("wire " + range + p.source_name() + ";")
    }
    bindings.push("." + p.emitted_name() + "(" + p.source_name() + ")")
  }
  let wrapper = "module request_equivalence(" +
    inputs.join(",\n") +
    ");\n" +
    wires.join("\n") +
    "\n" +
    emitted.modules()[0].identifier() +
    " dut(" +
    bindings.join(",\n") +
    ");\n" +
    "always @* assert(original == parallel);\nendmodule\n"
  ReadOnlyArray::from_array([
    { path: "dut.sv", content: emitted.source(), },
    { path: "design.lcir", content: @codec.serialize(design), },
    { path: "formal.sv", content: wrapper, },
    {
      path: "job.sby",
      content: "[options]\nmode bmc\ndepth 1\ntimeout 300\nexpect " +
      (if negative { "fail" } else { "pass" }) +
      "\n[engines]\nsmtbmc bitwuzla\n[script]\nread_verilog -formal -sv dut.sv formal.sv\nprep -top request_equivalence\n[files]\ndut.sv\nformal.sv\n",
    },
    {
      path: "claim.txt",
      content: "Combinational equality over every 32-bit address, 32-bit header and four request flags. No assumptions, clock, register or bounded sequential behavior. Negative rejects an exact aperture boundary. Adaptive mode proves only the f9/fd branch; outside it both sides are false. This does not establish whole-bridge safety or physical timing. compact_extent=\{compact_extent} contiguous_weights=\{contiguous_weights} paired_e13=\{paired_e13} adaptive_weights=\{adaptive_weights}\n",
    },
  ])
}

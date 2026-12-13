///|
fn export_throughput_probe(kind : String, root : String) -> Unit raise {
  guard !@fs.path_exists(root) else { fail("fresh output required") }
  let hw = match kind {
    "pair" => @fp.paired_vector_issue()
    "pair-fallback" => @fp.paired_vector_issue(single_vector_fallback=true)
    "triple" => @fp.triple_vector_issue()
    "triple-mac" => @fp.triple_bf16_mac_lane()
    "ordered-mac" => @fp.ordered_bf16_mac_lane(full_product=true)
    "tiered" => @axi.tiered_packet_decoder()
    _ => fail("pair, pair-fallback, triple, triple-mac, ordered-mac or tiered")
  }
  let design = @ir.Design::single("pblaze3-throughput-probe/v1", hw)
  let emitted = @sv.emit_design(design)
  let ports : Map[String, String] = Map([])
  let inputs : Map[String, Int32] = Map([])
  let outputs : Map[String, Int32] = Map([])
  for node in hw.nodes() {
    if node.kind() is Input(name) {
      inputs[name] = node.signal_type().width().bits()
    }
  }
  for p in hw.outputs() {
    outputs[p.name()] = p.signal_type().width().bits()
  }
  for entry in emitted.manifest().mappings() {
    if entry.kind() is InputPort || entry.kind() is OutputPort {
      ports[entry.source_name()] = entry.identifier()
    }
  }
  @fs.create_dir(root)
  let synthesis = normalize(optimized(emitted.source()))
  save(root, "ordinary.sv", emitted.source())
  save(root, "design.sv", synthesis)
  if kind == "triple-mac" || kind == "ordered-mac" {
    save(
      root,
      "array.sv",
      @system.ordered_array_rtl(emitted, synthesis, staged_broadcast=true),
    )
  }
  save(root, "design.lcir", @codec.serialize(design))
  save(
    root,
    "probe.json",
    (
      {
        "status": "EXPERIMENTAL_NOT_BOARD_QUALIFIED",
        "kind": kind,
        "top": emitted.modules()[0].identifier(),
        "ports": ToJson::to_json(ports),
        "inputs": ToJson::to_json(inputs),
        "outputs": ToJson::to_json(outputs),
        "rtl_sha256": @v.sha256_hex(synthesis),
        "ordinary_rtl_sha256": @v.sha256_hex(emitted.source()),
        "scope": "Isolated module probe for simulation and synthesis.",
      } : Json).stringify(indent=2) +
    "\n",
  )
}

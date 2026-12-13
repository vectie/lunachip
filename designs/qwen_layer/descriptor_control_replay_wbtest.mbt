///|
priv struct DescriptorControlReplay {
  sim : @sim.Simulator
  hardware : @ir.Module
  emitted : @sv.EmittedDesign
  names : Map[String, String]
  declarations : StringBuilder
  connections : Array[String]
  body : StringBuilder
}

///|
fn descriptor_control_replay(
  hardware : @ir.Module,
) -> DescriptorControlReplay raise {
  let emitted = @sv.emit_design(@ir.Design::single("dpf1-control/v1", hardware))
  let names : Map[String, String] = Map([])
  for entry in emitted.manifest().mappings() {
    if entry.kind() is InputPort || entry.kind() is OutputPort {
      names[entry.source_name()] = entry.identifier()
    }
  }
  let declarations = StringBuilder()
  let connections : Array[String] = []
  for node in hardware.nodes() {
    if node.kind() is Input(name) {
      let id = names[name]
      let width = node.signal_type().width().bits()
      declarations.write_string("logic [\{width-1}:0] " + id + "=0;\n")
      connections.push("." + id + "(" + id + ")")
    }
  }
  for port in hardware.outputs() {
    let id = names[port.name()]
    let width = port.signal_type().width().bits()
    declarations.write_string("wire [\{width-1}:0] " + id + ";\n")
    connections.push("." + id + "(" + id + ")")
  }
  {
    sim: @sim.Simulator::prepare(hardware),
    hardware,
    emitted,
    names,
    declarations,
    connections,
    body: StringBuilder(),
  }
}

///|
fn DescriptorControlReplay::put(
  self : Self,
  name : String,
  width : Int32,
  value : UInt64,
) -> Unit raise {
  self.sim.set_input(name, @wave.LogicValue::from_uint64(width~, value~))
  self.body.write_string(self.names[name] + "=\{width}'d\{value};\n")
}

///|
fn DescriptorControlReplay::edge(self : Self) -> Unit raise {
  self.sim.rising_edge("clock")
  self.body.write_string(
    "#1;" + self.names["clock"] + "=1;#1;" + self.names["clock"] + "=0;\n",
  )
}

///|
fn DescriptorControlReplay::sample(self : Self, step : Int32) -> Unit raise {
  self.sim.settle()
  self.body.write_string("#1;\n")
  for port in self.hardware.outputs() {
    let v = self.sim.output(port.name())
    assert_true(v.is_fully_known())
    let width = port.signal_type().width().bits()
    let value = v.value_bits()
    self.body.write_string(
      "if(" +
      self.names[port.name()] +
      "!==\{width}'d\{value}) $fatal(1,\"canonical mismatch step=\{step} " +
      port.name() +
      "\");\n",
    )
  }
}

///|
fn DescriptorControlReplay::bench(self : Self) -> String {
  "module dpf_control_tb;\n" +
  self.declarations.to_string() +
  self.emitted.modules()[0].identifier() +
  " dut(" +
  self.connections.join(",") +
  ");\ninitial begin\n" +
  self.body.to_string() +
  "$display(\"DPF1_CANONICAL_VERILATOR_ALL_CONTROL_BITS_128_EDGES_PASS\");$finish;end\nendmodule\n"
}

///|
priv struct PairReplay {
  hw : @ir.Module
  sim : @sim.Simulator
  emitted : @sv.EmittedDesign
  names : Map[String, String]
  body : StringBuilder
}

///|
fn pair_replay(hw : @ir.Module) -> PairReplay raise {
  let emitted = @sv.emit_design(
    @ir.Design::single("pblaze3-throughput-probe/v1", hw),
  )
  let names : Map[String, String] = Map([])
  for entry in emitted.manifest().mappings() {
    if entry.kind() is InputPort || entry.kind() is OutputPort {
      names[entry.source_name()] = entry.identifier()
    }
  }
  {
    hw,
    sim: @sim.Simulator::prepare(hw),
    emitted,
    names,
    body: StringBuilder(),
  }
}

///|
fn PairReplay::edge(self : Self) -> Unit raise {
  for node in self.hw.nodes() {
    if node.kind() is Input(name) {
      let bits = self.sim.value(node.id())
      assert_true(bits.is_fully_known())
      self.body.write_string(
        self.names[name] +
        "=\{node.signal_type().width().bits()}'d\{bits.value_bits()};\n",
      )
    }
  }
  self.body.write_string(
    "#1;" + self.names["clock"] + "=1;#1;" + self.names["clock"] + "=0;\n",
  )
  self.sim.rising_edge("clock")
  for port in self.hw.outputs() {
    let bits = self.sim.output(port.name())
    assert_true(bits.is_fully_known())
    self.body.write_string(
      "if(" +
      self.names[port.name()] +
      "!==\{port.signal_type().width().bits()}'d\{bits.value_bits()}) $fatal(1,\"control replay " +
      port.name() +
      "\");\n",
    )
  }
}

///|
fn PairReplay::emit(self : Self, label : String) -> Unit {
  if @env.get_env_var("LUNACHIP_PAIR_REPLAY") != Some("1") {
    return
  }
  let declarations = StringBuilder()
  let connections : Array[String] = []
  for node in self.hw.nodes() {
    if node.kind() is Input(name) {
      let id = self.names[name]
      declarations.write_string(
        "reg [\{node.signal_type().width().bits()-1}:0] " + id + "=0;\n",
      )
      connections.push("." + id + "(" + id + ")")
    }
  }
  for port in self.hw.outputs() {
    let id = self.names[port.name()]
    declarations.write_string(
      "wire [\{port.signal_type().width().bits()-1}:0] " + id + ";\n",
    )
    connections.push("." + id + "(" + id + ")")
  }
  println("PAIR_" + label + "_SV_BEGIN")
  println(self.emitted.source())
  println("PAIR_" + label + "_SV_END")
  println("PAIR_" + label + "_TB_BEGIN")
  println(
    "module pair_" +
    label +
    "_tb;\n" +
    declarations.to_string() +
    self.emitted.modules()[0].identifier() +
    " dut(" +
    connections.join(",\n") +
    ");\ninitial begin\n" +
    self.body.to_string() +
    "$display(\"PAIR_" +
    label +
    "_CANONICAL_RTL_PASS\");$finish;end\nendmodule",
  )
  println("PAIR_" + label + "_TB_END")
}

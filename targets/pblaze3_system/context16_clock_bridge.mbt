///|
// Widen only metadata. The 64-lane payload, eighteen-phase recurrence,
// command credit reserve and 32-packet result FIFO retain their semantics.
fn context16_clock_bridge(source : String) -> String {
  let mut text = source
  for
    (old, replacement) in [
      ("[2:0] slot", "[3:0] slot"),
      ("[2:0] retired_slot", "[3:0] retired_slot"),
      ("[15:0] cmd;", "[16:0] cmd;"),
      ("cmd[9:5]", "cmd[10:6]"),
      (".WIDTH(16)) commands", ".WIDTH(17)) commands"),
      ("[4:0] flags", "[5:0] flags"),
      ("[1060:0] operands", "[1061:0] operands"),
      ("cmd[4:0]", "cmd[5:0]"),
      ("cmd[15:10]", "cmd[16:11]"),
      ("[3:0] tag", "[4:0] tag"),
      ("operands[1060:1058]", "operands[1061:1058]"),
      ("[2050:0] result_packet", "[2051:0] result_packet"),
      ("tag[45][3]", "tag[45][4]"),
      ("tag[46][3]", "tag[46][4]"),
      ("tag[45][2:0]", "tag[45][3:0]"),
      ("tag[46][2:0]", "tag[46][3:0]"),
      (".WIDTH(2051)", ".WIDTH(2052)"),
      ("[1071:0] ingress", "[1072:0] ingress"),
      ("ingress[1071:1066]", "ingress[1072:1067]"),
      ("ingress[1071:1056]", "ingress[1072:1056]"),
    ] {
    text = text.replace_all(old~, new=replacement)
  }
  text
}

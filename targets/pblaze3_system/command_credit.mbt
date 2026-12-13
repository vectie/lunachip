///|
// Only command credit changes. The result FIFO keeps its previous threshold.
// A depth of 32 leaves twelve entries after the threshold, covering the
// scheduler's three issued-but-not-captured packets, one ingress packet and
// the vendor prog_full latency. The 64-entry payload ring is unchanged.
fn command_credit20_bridge(source : String, context16~ : Bool) -> String {
  let width = if context16 { "17" } else { "16" }
  source
  .replace(
    old="parameter WIDTH=1",
    new="parameter WIDTH=1, parameter COMMAND_THRESHOLD=16",
  )
  .replace(
    old=".PROG_FULL_THRESH(16)",
    new=".PROG_FULL_THRESH(COMMAND_THRESHOLD)",
  )
  .replace(
    old=".WIDTH(" + width + ")) commands",
    new=".WIDTH(" + width + "),.COMMAND_THRESHOLD(20)) commands",
  )
}

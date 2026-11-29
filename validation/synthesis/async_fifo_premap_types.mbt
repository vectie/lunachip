///|
/// A canonical bit in Yosys JSON. Connection arrays are least-significant bit
/// first; constants remain typed so an unknown cannot be mistaken for a wire.
#derive(Debug, Eq, Hash)
enum PreMapBit {
  Wire(Int32)
  Zero
  One
  Unknown
  HighImpedance
}

///|
#derive(Debug, Eq)
struct PreMapSignal {
  bits : Array[PreMapBit]
}

///|
fn PreMapSignal::width(self : PreMapSignal) -> Int32 {
  self.bits.length()
}

///|
#derive(Debug, Eq)
struct PreMapPort {
  direction : String
  signal : PreMapSignal
}

///|
#derive(Debug, Eq)
struct PreMapCell {
  name : String
  cell_type : String
  parameters : Map[String, String]
  connections : Map[String, PreMapSignal]
  directions : Map[String, String]
}

///|
#derive(Debug, Eq)
struct PreMapModule {
  name : String
  ports : Map[String, PreMapPort]
  cells : Array[PreMapCell]
  netnames : Map[String, PreMapSignal]
}

///|
#derive(Debug, Eq)
struct PreMapDocument {
  creator : String
  hardware_module : PreMapModule
}

///|
#derive(Debug, Eq)
struct AsyncFifoResetRole {
  signal : String
  kind : String
  polarity : String
  value : String
}

///|
#derive(Debug, Eq)
struct AsyncFifoDomainRole {
  clock : String
  edge : String
  reset : AsyncFifoResetRole
}

///|
#derive(Debug, Eq)
struct AsyncFifoLaneRole {
  index : Int32
  memory : String
  width : Int32
  source_payload : String
  raw_read : String
  visible_payload : String
}

///|
#derive(Debug, Eq)
struct AsyncFifoRoleInventoryV2 {
  fixture : String
  top_module : String
  depth : Int32
  synchronizer_stages : Int32
  pointer_width : Int32
  address_width : Int32
  source_domain : AsyncFifoDomainRole
  destination_domain : AsyncFifoDomainRole
  source_valid : String
  source_ready : String
  destination_ready : String
  destination_valid : String
  source_transfer : String
  destination_transfer : String
  write_binary : String
  write_binary_next : String
  write_gray : String
  write_gray_next : String
  read_binary : String
  read_binary_next : String
  read_gray : String
  read_gray_next : String
  full : String
  full_next : String
  nonempty : String
  nonempty_next : String
  write_address : String
  read_address : String
  read_gray_pipeline : Array[String]
  write_gray_pipeline : Array[String]
  lanes : Array[AsyncFifoLaneRole]
}

///|
#derive(Debug, Eq)
pub struct AsyncFifoPreMapIssue {
  code : String
  role : String
  expected : String
  observed : String
}

///|
#derive(Debug, Eq)
pub struct AsyncFifoPreMapReport {
  fixture : String
  top_module : String
  creator : String
  checks : Array[String]
  issues : Array[AsyncFifoPreMapIssue]
  sequential_bits : Int32
  memory_bits : Int32
}

///|
fn AsyncFifoPreMapReport::completed_checks_passed(
  self : AsyncFifoPreMapReport,
) -> Bool {
  self.issues.is_empty()
}

///|
pub fn AsyncFifoPreMapReport::issues(
  self : AsyncFifoPreMapReport,
) -> ReadOnlyArray[AsyncFifoPreMapIssue] {
  ReadOnlyArray::from_array(self.issues)
}

///|
pub fn AsyncFifoPreMapIssue::code(self : AsyncFifoPreMapIssue) -> String {
  self.code
}

///|
pub fn AsyncFifoPreMapIssue::role(self : AsyncFifoPreMapIssue) -> String {
  self.role
}

///|
pub fn AsyncFifoPreMapIssue::expected(self : AsyncFifoPreMapIssue) -> String {
  self.expected
}

///|
pub fn AsyncFifoPreMapIssue::observed(self : AsyncFifoPreMapIssue) -> String {
  self.observed
}

///|
#derive(Debug, Eq)
suberror AsyncFifoPreMapError {
  InvalidJson(String)
  UnknownKey(path~ : String, key~ : String)
  MissingKey(path~ : String, key~ : String)
  WrongType(path~ : String, expected~ : String)
  InvalidValue(path~ : String, value~ : String)
}

///|
pub extend PreMapBit with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PreMapBit with Eq::{not_equal, equal}

///|
pub extend PreMapBit with Hash::{hash, hash_combine}

///|
pub extend PreMapSignal with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PreMapSignal with Eq::{not_equal, equal}

///|
pub extend PreMapPort with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PreMapPort with Eq::{not_equal, equal}

///|
pub extend PreMapCell with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PreMapCell with Eq::{not_equal, equal}

///|
pub extend PreMapModule with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PreMapModule with Eq::{not_equal, equal}

///|
pub extend PreMapDocument with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend PreMapDocument with Eq::{not_equal, equal}

///|
pub extend AsyncFifoResetRole with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AsyncFifoResetRole with Eq::{not_equal, equal}

///|
pub extend AsyncFifoDomainRole with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AsyncFifoDomainRole with Eq::{not_equal, equal}

///|
pub extend AsyncFifoLaneRole with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AsyncFifoLaneRole with Eq::{not_equal, equal}

///|
pub extend AsyncFifoRoleInventoryV2 with @moonbitlang/core/debug.Debug::{
  to_repr,
}

///|
pub extend AsyncFifoRoleInventoryV2 with Eq::{not_equal, equal}

///|
pub extend AsyncFifoPreMapIssue with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AsyncFifoPreMapIssue with Eq::{not_equal, equal}

///|
pub extend AsyncFifoPreMapReport with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AsyncFifoPreMapReport with Eq::{not_equal, equal}

///|
pub extend AsyncFifoPreMapError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AsyncFifoPreMapError with Eq::{not_equal, equal}

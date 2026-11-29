///|
/// A stable module-local memory identifier.
#derive(Debug, Eq, Compare)
pub struct MemoryId(Int32)

///|
pub fn MemoryId::new(ordinal : Int32) -> MemoryId raise IrError {
  if ordinal < 0 {
    raise InvalidMemoryId(ordinal)
  }
  MemoryId(ordinal)
}

///|
pub fn MemoryId::ordinal(self : MemoryId) -> Int32 {
  let MemoryId(ordinal) = self
  ordinal
}

///|
/// A typed memory-port role used by validation diagnostics.
#derive(Debug, Eq)
pub(all) enum MemoryPortRole {
  ReadPort
  WritePort
}

///|
/// A stable identifier in one memory's ordered read-port namespace.
#derive(Debug, Eq, Compare)
pub struct MemoryReadPortId(Int32)

///|
pub fn MemoryReadPortId::new(ordinal : Int32) -> MemoryReadPortId raise IrError {
  if ordinal < 0 {
    raise InvalidMemoryPortId(role=ReadPort, ordinal~)
  }
  MemoryReadPortId(ordinal)
}

///|
pub fn MemoryReadPortId::ordinal(self : MemoryReadPortId) -> Int32 {
  let MemoryReadPortId(ordinal) = self
  ordinal
}

///|
/// A stable identifier in one memory's ordered write-port namespace.
#derive(Debug, Eq, Compare)
pub struct MemoryWritePortId(Int32)

///|
pub fn MemoryWritePortId::new(
  ordinal : Int32,
) -> MemoryWritePortId raise IrError {
  if ordinal < 0 {
    raise InvalidMemoryPortId(role=WritePort, ordinal~)
  }
  MemoryWritePortId(ordinal)
}

///|
pub fn MemoryWritePortId::ordinal(self : MemoryWritePortId) -> Int32 {
  let MemoryWritePortId(ordinal) = self
  ordinal
}

///|
/// A strictly positive number of elements in a memory.
#derive(Debug, Eq, Compare)
pub struct MemoryDepth(Int32)

///|
pub fn MemoryDepth::new(elements : Int32) -> MemoryDepth raise IrError {
  if elements <= 0 {
    raise InvalidMemoryDepth(elements)
  }
  MemoryDepth(elements)
}

///|
pub fn MemoryDepth::elements(self : MemoryDepth) -> Int32 {
  let MemoryDepth(elements) = self
  elements
}

///|
/// The exact canonical address width, `max(1, ceil(log2(depth)))`.
pub fn MemoryDepth::address_width(self : MemoryDepth) -> Width {
  let mut value = self.elements() - 1
  let mut bits = 0
  while value > 0 {
    bits += 1
    value = value >> 1
  }
  Width(bits.max(1))
}

///|
/// Phase 4 supports exactly one registered read result per request.
#derive(Debug, Eq)
pub(all) enum MemoryReadLatency {
  OneCycle
}

///|
/// Behavior of the registered read result when its enable is deasserted.
#derive(Debug, Eq)
pub(all) enum MemoryReadEnableBehavior {
  HoldLast
  Undefined
}

///|
/// Same-edge, same-address behavior between a read and a resolved write.
/// `ReadNew` observes the result after per-granule write priority is applied.
#derive(Debug, Eq)
pub(all) enum MemoryReadWritePolicy {
  ReadOld
  ReadNew
  NoChange
  Undefined
  Reject
}

///|
/// Same-edge policy for two enabled writes to the same address.
/// `LowerPortIdWins` resolves each written granule independently after masks.
#derive(Debug, Eq)
pub(all) enum MemoryMultiWritePolicy {
  Reject
  LowerPortIdWins
}

///|
/// Runtime behavior for an address outside `[0, depth)`. `Fault` raises a
/// simulation fault and a generated property failure. `Undefined` returns X
/// for a read and suppresses a write.
#derive(Debug, Eq)
pub(all) enum MemoryBoundsPolicy {
  Fault
  Undefined
}

///|
/// An explicit write-mask shape. `All` writes the entire element. A granular
/// mask contains one bit per contiguous `granularity` bits of the element.
#derive(Debug, Eq)
pub(all) enum MemoryWriteMask {
  All
  Granular(signal~ : NodeId, granularity~ : Width)
}

///|
/// One synchronous read port. The result node is a registered state output;
/// it and all uninitialized memory cells begin unknown (X).
#derive(Debug, Eq)
pub struct MemoryReadPort {
  id : MemoryReadPortId
  name : String
  domain : ClockDomain
  address : NodeId
  enable : NodeId?
  latency : MemoryReadLatency
  enable_behavior : MemoryReadEnableBehavior
  result : NodeId
}

///|
pub fn MemoryReadPort::new(
  id : MemoryReadPortId,
  name : String,
  domain : ClockDomain,
  address : NodeId,
  enable? : NodeId,
  latency : MemoryReadLatency,
  enable_behavior : MemoryReadEnableBehavior,
  result : NodeId,
) -> MemoryReadPort {
  { id, name, domain, address, enable, latency, enable_behavior, result, }
}

///|
pub fn MemoryReadPort::id(self : MemoryReadPort) -> MemoryReadPortId {
  self.id
}

///|
pub fn MemoryReadPort::name(self : MemoryReadPort) -> String {
  self.name
}

///|
pub fn MemoryReadPort::domain(self : MemoryReadPort) -> ClockDomain {
  self.domain
}

///|
pub fn MemoryReadPort::address(self : MemoryReadPort) -> NodeId {
  self.address
}

///|
pub fn MemoryReadPort::enable(self : MemoryReadPort) -> NodeId? {
  self.enable
}

///|
pub fn MemoryReadPort::latency(self : MemoryReadPort) -> MemoryReadLatency {
  self.latency
}

///|
pub fn MemoryReadPort::enable_behavior(
  self : MemoryReadPort,
) -> MemoryReadEnableBehavior {
  self.enable_behavior
}

///|
pub fn MemoryReadPort::result(self : MemoryReadPort) -> NodeId {
  self.result
}

///|
/// One synchronous write port.
#derive(Debug, Eq)
pub struct MemoryWritePort {
  id : MemoryWritePortId
  name : String
  domain : ClockDomain
  address : NodeId
  data : NodeId
  enable : NodeId?
  mask : MemoryWriteMask
}

///|
pub fn MemoryWritePort::new(
  id : MemoryWritePortId,
  name : String,
  domain : ClockDomain,
  address : NodeId,
  data : NodeId,
  enable? : NodeId,
  mask : MemoryWriteMask,
) -> MemoryWritePort {
  { id, name, domain, address, data, enable, mask, }
}

///|
pub fn MemoryWritePort::id(self : MemoryWritePort) -> MemoryWritePortId {
  self.id
}

///|
pub fn MemoryWritePort::name(self : MemoryWritePort) -> String {
  self.name
}

///|
pub fn MemoryWritePort::domain(self : MemoryWritePort) -> ClockDomain {
  self.domain
}

///|
pub fn MemoryWritePort::address(self : MemoryWritePort) -> NodeId {
  self.address
}

///|
pub fn MemoryWritePort::data(self : MemoryWritePort) -> NodeId {
  self.data
}

///|
pub fn MemoryWritePort::enable(self : MemoryWritePort) -> NodeId? {
  self.enable
}

///|
pub fn MemoryWritePort::mask(self : MemoryWritePort) -> MemoryWriteMask {
  self.mask
}

///|
/// First-class canonical module state for one synchronous memory. The declared
/// domain is repeated on every port and checked for exact equality, preventing
/// accidental cross-domain memories before Phase 5.
#derive(Debug, Eq)
pub struct MemorySpec {
  id : MemoryId
  name : String
  element_type : SignalType
  depth : MemoryDepth
  domain : ClockDomain
  read_ports : ReadOnlyArray[MemoryReadPort]
  write_ports : ReadOnlyArray[MemoryWritePort]
  read_write_policy : MemoryReadWritePolicy
  multi_write_policy : MemoryMultiWritePolicy
  bounds_policy : MemoryBoundsPolicy
}

///|
pub fn MemorySpec::new(
  id : MemoryId,
  name : String,
  element_type : SignalType,
  depth : MemoryDepth,
  domain : ClockDomain,
  read_ports : ArrayView[MemoryReadPort],
  write_ports : ArrayView[MemoryWritePort],
  read_write_policy : MemoryReadWritePolicy,
  multi_write_policy : MemoryMultiWritePolicy,
  bounds_policy : MemoryBoundsPolicy,
) -> MemorySpec {
  {
    id,
    name,
    element_type,
    depth,
    domain,
    read_ports: ReadOnlyArray::from_array(read_ports),
    write_ports: ReadOnlyArray::from_array(write_ports),
    read_write_policy,
    multi_write_policy,
    bounds_policy,
  }
}

///|
pub fn MemorySpec::id(self : MemorySpec) -> MemoryId {
  self.id
}

///|
pub fn MemorySpec::name(self : MemorySpec) -> String {
  self.name
}

///|
pub fn MemorySpec::element_type(self : MemorySpec) -> SignalType {
  self.element_type
}

///|
pub fn MemorySpec::depth(self : MemorySpec) -> MemoryDepth {
  self.depth
}

///|
pub fn MemorySpec::domain(self : MemorySpec) -> ClockDomain {
  self.domain
}

///|
pub fn MemorySpec::read_ports(
  self : MemorySpec,
) -> ReadOnlyArray[MemoryReadPort] {
  self.read_ports
}

///|
pub fn MemorySpec::write_ports(
  self : MemorySpec,
) -> ReadOnlyArray[MemoryWritePort] {
  self.write_ports
}

///|
pub fn MemorySpec::read_write_policy(
  self : MemorySpec,
) -> MemoryReadWritePolicy {
  self.read_write_policy
}

///|
pub fn MemorySpec::multi_write_policy(
  self : MemorySpec,
) -> MemoryMultiWritePolicy {
  self.multi_write_policy
}

///|
pub fn MemorySpec::bounds_policy(self : MemorySpec) -> MemoryBoundsPolicy {
  self.bounds_policy
}

///|
pub extend MemoryId with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryId with Eq::{not_equal, equal}

///|
pub extend MemoryId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend MemoryPortRole with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryPortRole with Eq::{not_equal, equal}

///|
pub extend MemoryReadPortId with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryReadPortId with Eq::{not_equal, equal}

///|
pub extend MemoryReadPortId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend MemoryWritePortId with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryWritePortId with Eq::{not_equal, equal}

///|
pub extend MemoryWritePortId with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend MemoryDepth with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryDepth with Eq::{not_equal, equal}

///|
pub extend MemoryDepth with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend MemoryReadLatency with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryReadLatency with Eq::{not_equal, equal}

///|
pub extend MemoryReadEnableBehavior with @moonbitlang/core/debug.Debug::{
  to_repr,
}

///|
pub extend MemoryReadEnableBehavior with Eq::{not_equal, equal}

///|
pub extend MemoryReadWritePolicy with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryReadWritePolicy with Eq::{not_equal, equal}

///|
pub extend MemoryMultiWritePolicy with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryMultiWritePolicy with Eq::{not_equal, equal}

///|
pub extend MemoryBoundsPolicy with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryBoundsPolicy with Eq::{not_equal, equal}

///|
pub extend MemoryWriteMask with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryWriteMask with Eq::{not_equal, equal}

///|
pub extend MemoryReadPort with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryReadPort with Eq::{not_equal, equal}

///|
pub extend MemoryWritePort with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemoryWritePort with Eq::{not_equal, equal}

///|
pub extend MemorySpec with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend MemorySpec with Eq::{not_equal, equal}

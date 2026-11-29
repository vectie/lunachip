///|
/// Stable failures raised while constructing or decoding replay artifacts.
#derive(Debug, Eq)
pub(all) suberror ReplayError {
  CdcRejected(@cdc.CdcError)
  EmptySemanticVersion
  EmptyOptionKey
  DuplicateOption(String)
  EmptyInputName
  EmptyDrive
  DuplicateInput(String)
  EmptyAtomicEvent
  DuplicateDomain(Int32)
  InvalidTimebase(UInt64)
  NonMonotonicEventTime(previous~ : UInt64, actual~ : UInt64)
  NonMonotonicEventBoundary(previous~ : UInt64, actual~ : UInt64)
  UnknownReplayDomain(Int32)
  MissingReplayTopModule
  UnsupportedSchema1Stop
  MigrationRequiresSchema1
  UnmappedLegacyClock(String)
  EmptyClockName
  EmptyOutputName
  DuplicateTap(path~ : String, name~ : String)
  NonMonotonicStimulus
  UnsupportedDigestAlgorithm(String)
  InvalidDigestHex(String)
  IrDigestMismatch(expected~ : String, actual~ : String)
  InvalidInteger(line~ : Int32, field~ : String, value~ : String)
  InvalidEncodedText(line~ : Int32, value~ : String)
  InvalidUtf8Text(line~ : Int32)
  UnexpectedEnd(expected~ : String)
  UnexpectedLine(line~ : Int32, expected~ : String, actual~ : String)
  UnsupportedVersion(String)
  InvalidCanonicalIr(String)
  NonCanonical
}

///|
/// Stable failures that can occur after a replay bundle has been decoded.
/// Decoding is lossless migration; execution separately rejects unsafe IR.
#derive(Debug, Eq)
pub(all) suberror ReplayExecutionError {
  CdcRejected(@cdc.CdcError)
  MissingTopModule
  UnknownTap(path~ : String, name~ : String)
  AmbiguousTap(path~ : String, name~ : String)
  TapWidthMismatch(
    path~ : String,
    name~ : String,
    expected~ : Int32,
    actual~ : Int32,
  )
  ScheduledCycleMismatch(
    boundary~ : UInt64,
    expected~ : UInt64,
    actual~ : UInt64,
  )
}

///|
/// Complete deterministic result of replay execution.
#derive(Debug, Eq)
pub struct ReplayResult {
  trace : @trace.Trace
  digest : ReplayDigest
  expected_matches : Bool
  stop_reached : Bool
}

///|
pub fn ReplayResult::trace(self : ReplayResult) -> @trace.Trace {
  self.trace
}

///|
pub fn ReplayResult::digest(self : ReplayResult) -> ReplayDigest {
  self.digest
}

///|
pub fn ReplayResult::expected_matches(self : ReplayResult) -> Bool {
  self.expected_matches
}

///|
pub fn ReplayResult::stop_reached(self : ReplayResult) -> Bool {
  self.stop_reached
}

///|
/// A named, deterministic semantic option.
#derive(Debug, Eq)
pub struct ReplayOption {
  key : String
  value : String
}

///|
pub fn ReplayOption::checked(
  key : String,
  value : String,
) -> ReplayOption raise ReplayError {
  if key.length() == 0 {
    raise EmptyOptionKey
  }
  { key, value, }
}

///|
pub fn ReplayOption::key(self : ReplayOption) -> String {
  self.key
}

///|
pub fn ReplayOption::value(self : ReplayOption) -> String {
  self.value
}

///|
/// A checked digest reference. Phase 2 deliberately supports only the same
/// deterministic FNV-1a-64 bootstrap algorithm as canonical IR.
#derive(Debug, Eq)
pub struct ReplayDigest {
  algorithm : String
  hex : String
}

///|
pub fn ReplayDigest::checked(
  algorithm : String,
  hex : String,
) -> ReplayDigest raise ReplayError {
  if algorithm != "fnv1a-64" {
    raise UnsupportedDigestAlgorithm(algorithm)
  }
  if hex.length() != 16 {
    raise InvalidDigestHex(hex)
  }
  for code in hex {
    if !((code >= '0' && code <= '9') || (code >= 'a' && code <= 'f')) {
      raise InvalidDigestHex(hex)
    }
  }
  { algorithm, hex, }
}

///|
pub fn ReplayDigest::algorithm(self : ReplayDigest) -> String {
  self.algorithm
}

///|
pub fn ReplayDigest::hex(self : ReplayDigest) -> String {
  self.hex
}

///|
/// One named input value inside a simultaneous drive event.
#derive(Debug, Eq)
pub struct NamedInput {
  name : String
  value : @wave.LogicValue
}

///|
pub fn NamedInput::checked(
  name : String,
  value : @wave.LogicValue,
) -> NamedInput raise ReplayError {
  if name.length() == 0 {
    raise EmptyInputName
  }
  { name, value, }
}

///|
pub fn NamedInput::name(self : NamedInput) -> String {
  self.name
}

///|
pub fn NamedInput::value(self : NamedInput) -> @wave.LogicValue {
  self.value
}

///|
/// The action applied at one replay boundary.
#derive(Debug, Eq)
pub(all) enum ReplayAction {
  Drive(ReadOnlyArray[NamedInput])
  RisingEdge(String)
}

///|
/// One ordered deterministic replay stimulus.
#derive(Debug, Eq)
pub struct ReplayStimulus {
  cycle : UInt64
  boundary : UInt64
  action : ReplayAction
}

///|
/// Construct a simultaneous named-input drive, canonicalized by input name.
pub fn ReplayStimulus::drive(
  cycle : UInt64,
  boundary : UInt64,
  declared : ArrayView[NamedInput],
) -> ReplayStimulus raise ReplayError {
  if declared.length() == 0 {
    raise EmptyDrive
  }
  let inputs = declared.to_owned()
  inputs.sort_by((left, right) => replay_compare_text(left.name(), right.name()))
  for index, input in inputs {
    if index > 0 && inputs[index - 1].name() == input.name() {
      raise DuplicateInput(input.name())
    }
  }
  { cycle, boundary, action: Drive(ReadOnlyArray::from_array(inputs)), }
}

///|
/// The canonical replay artifact generation.
#derive(Debug, Eq)
pub(all) enum ReplaySchema {
  Legacy1
  Atomic2
}

///|
/// One canonical schema-2 atomic timestamp event.
#derive(Debug, Eq)
pub struct AtomicReplayEvent {
  time : UInt64
  boundary : UInt64
  drives : ReadOnlyArray[NamedInput]
  domains : ReadOnlyArray[@ir.ClockDomainId]
}

///|
/// Construct an event and canonicalize drives and domains independently.
pub fn AtomicReplayEvent::checked(
  time : UInt64,
  boundary : UInt64,
  declared_drives : ArrayView[NamedInput],
  declared_domains : ArrayView[@ir.ClockDomainId],
) -> AtomicReplayEvent raise ReplayError {
  if declared_drives.is_empty() && declared_domains.is_empty() {
    raise EmptyAtomicEvent
  }
  let drives = declared_drives.to_owned()
  drives.sort_by((left, right) => replay_compare_text(left.name(), right.name()))
  for index, drive in drives {
    if index > 0 && drives[index - 1].name() == drive.name() {
      raise DuplicateInput(drive.name())
    }
  }
  let domains = declared_domains.to_owned()
  domains.sort_by((left, right) => left.ordinal() - right.ordinal())
  for index, domain in domains {
    if index > 0 && domains[index - 1] == domain {
      raise DuplicateDomain(domain.ordinal())
    }
  }
  {
    time,
    boundary,
    drives: ReadOnlyArray::from_array(drives),
    domains: ReadOnlyArray::from_array(domains),
  }
}

///|
pub fn AtomicReplayEvent::time(self : AtomicReplayEvent) -> UInt64 {
  self.time
}

///|
pub fn AtomicReplayEvent::boundary(self : AtomicReplayEvent) -> UInt64 {
  self.boundary
}

///|
pub fn AtomicReplayEvent::drives(
  self : AtomicReplayEvent,
) -> ReadOnlyArray[NamedInput] {
  self.drives
}

///|
pub fn AtomicReplayEvent::domains(
  self : AtomicReplayEvent,
) -> ReadOnlyArray[@ir.ClockDomainId] {
  self.domains
}

///|
/// Construct one named rising-edge event.
pub fn ReplayStimulus::rising_edge(
  cycle : UInt64,
  boundary : UInt64,
  clock : String,
) -> ReplayStimulus raise ReplayError {
  if clock.length() == 0 {
    raise EmptyClockName
  }
  { cycle, boundary, action: RisingEdge(clock), }
}

///|
pub fn ReplayStimulus::cycle(self : ReplayStimulus) -> UInt64 {
  self.cycle
}

///|
pub fn ReplayStimulus::boundary(self : ReplayStimulus) -> UInt64 {
  self.boundary
}

///|
pub fn ReplayStimulus::action(self : ReplayStimulus) -> ReplayAction {
  self.action
}

///|
/// A deterministic replay termination rule.
#derive(Debug, Eq)
pub(all) enum StopCondition {
  AfterBoundary(UInt64)
  AtCycle(UInt64)
  AtTime(UInt64)
  AtDomainEdge(domain~ : @ir.ClockDomainId, count~ : UInt64)
  OutputEquals(name~ : String, value~ : @wave.LogicValue)
}

///|
/// Immutable replay artifact carrying canonical hardware and stimulus context.
#derive(Debug, Eq)
pub struct ReplayBundle {
  schema : ReplaySchema
  canonical_ir : String
  ir_digest : ReplayDigest
  semantic_version : String
  options : ReadOnlyArray[ReplayOption]
  stimuli : ReadOnlyArray[ReplayStimulus]
  timebase : UInt64?
  events : ReadOnlyArray[AtomicReplayEvent]
  stop : StopCondition
  taps : ReadOnlyArray[@trace.TraceSignal]
  expected_result : ReplayDigest
}

///|
pub fn ReplayBundle::schema(self : ReplayBundle) -> ReplaySchema {
  self.schema
}

///|
pub fn ReplayBundle::canonical_ir(self : ReplayBundle) -> String {
  self.canonical_ir
}

///|
pub fn ReplayBundle::ir_digest(self : ReplayBundle) -> ReplayDigest {
  self.ir_digest
}

///|
pub fn ReplayBundle::semantic_version(self : ReplayBundle) -> String {
  self.semantic_version
}

///|
pub fn ReplayBundle::options(
  self : ReplayBundle,
) -> ReadOnlyArray[ReplayOption] {
  self.options
}

///|
pub fn ReplayBundle::stimuli(
  self : ReplayBundle,
) -> ReadOnlyArray[ReplayStimulus] {
  self.stimuli
}

///|
pub fn ReplayBundle::timebase(self : ReplayBundle) -> UInt64? {
  self.timebase
}

///|
pub fn ReplayBundle::events(
  self : ReplayBundle,
) -> ReadOnlyArray[AtomicReplayEvent] {
  self.events
}

///|
pub fn ReplayBundle::stop(self : ReplayBundle) -> StopCondition {
  self.stop
}

///|
pub fn ReplayBundle::taps(
  self : ReplayBundle,
) -> ReadOnlyArray[@trace.TraceSignal] {
  self.taps
}

///|
pub fn ReplayBundle::expected_result(self : ReplayBundle) -> ReplayDigest {
  self.expected_result
}

///|
pub extend ReplayError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayError with Eq::{not_equal, equal}

///|
pub extend ReplayExecutionError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayExecutionError with Eq::{not_equal, equal}

///|
pub extend ReplayResult with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayResult with Eq::{not_equal, equal}

///|
pub extend ReplayOption with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayOption with Eq::{not_equal, equal}

///|
pub extend ReplayDigest with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayDigest with Eq::{not_equal, equal}

///|
pub extend NamedInput with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend NamedInput with Eq::{not_equal, equal}

///|
pub extend ReplayAction with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayAction with Eq::{not_equal, equal}

///|
pub extend ReplayStimulus with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayStimulus with Eq::{not_equal, equal}

///|
pub extend ReplaySchema with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplaySchema with Eq::{not_equal, equal}

///|
pub extend AtomicReplayEvent with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AtomicReplayEvent with Eq::{not_equal, equal}

///|
pub extend StopCondition with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend StopCondition with Eq::{not_equal, equal}

///|
pub extend ReplayBundle with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ReplayBundle with Eq::{not_equal, equal}

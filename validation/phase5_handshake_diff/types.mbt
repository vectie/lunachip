///|
#derive(Debug, Eq)
pub(all) enum HandshakeFixtureKind {
  DirectedScalar
  MultiLeafRational
  CoincidentRefill
  CoordinatedResetFlush
  SeededRational
}

///|
pub fn HandshakeFixtureKind::id(self : HandshakeFixtureKind) -> String {
  match self {
    DirectedScalar => "directed-2-stage-scalar"
    MultiLeafRational => "rational-3-stage-multi-leaf"
    CoincidentRefill => "coincident-4-stage-refill"
    CoordinatedResetFlush => "coordinated-reset-unilateral-flush"
    SeededRational => "seeded-rational-stream"
  }
}

///|
pub fn HandshakeFixtureKind::evidence_class(
  self : HandshakeFixtureKind,
) -> String {
  match self {
    CoordinatedResetFlush => "expected-reset-flush-loss"
    _ => "lossless-coordinated-operation"
  }
}

///|
#derive(Debug, Eq)
pub struct BundleArtifact {
  path : String
  content : String
}

///|
pub fn BundleArtifact::path(self : BundleArtifact) -> String {
  self.path
}

///|
pub fn BundleArtifact::content(self : BundleArtifact) -> String {
  self.content
}

///|
#derive(Debug, Eq)
pub struct AtomicMismatch {
  time : UInt64
  boundary : UInt64
  output : String
  expected : String
  actual : String
}

///|
pub fn AtomicMismatch::time(self : AtomicMismatch) -> UInt64 {
  self.time
}

///|
pub fn AtomicMismatch::boundary(self : AtomicMismatch) -> UInt64 {
  self.boundary
}

///|
pub fn AtomicMismatch::output(self : AtomicMismatch) -> String {
  self.output
}

///|
pub fn AtomicMismatch::expected(self : AtomicMismatch) -> String {
  self.expected
}

///|
pub fn AtomicMismatch::actual(self : AtomicMismatch) -> String {
  self.actual
}

///|
#derive(Debug, Eq)
pub struct HandshakeFixtureBundle {
  kind : HandshakeFixtureKind
  design : @ir.Design
  emitted : @systemverilog.EmittedDesign
  stimulus : @verilator.AtomicStimulus
  expected_tsv : String
  sequential_tsv : String
  artifacts : ReadOnlyArray[BundleArtifact]
}

///|
pub fn HandshakeFixtureBundle::kind(
  self : HandshakeFixtureBundle,
) -> HandshakeFixtureKind {
  self.kind
}

///|
pub fn HandshakeFixtureBundle::design(
  self : HandshakeFixtureBundle,
) -> @ir.Design {
  self.design
}

///|
pub fn HandshakeFixtureBundle::emitted(
  self : HandshakeFixtureBundle,
) -> @systemverilog.EmittedDesign {
  self.emitted
}

///|
pub fn HandshakeFixtureBundle::stimulus(
  self : HandshakeFixtureBundle,
) -> @verilator.AtomicStimulus {
  self.stimulus
}

///|
pub fn HandshakeFixtureBundle::expected_tsv(
  self : HandshakeFixtureBundle,
) -> String {
  self.expected_tsv
}

///|
pub fn HandshakeFixtureBundle::sequential_tsv(
  self : HandshakeFixtureBundle,
) -> String {
  self.sequential_tsv
}

///|
pub fn HandshakeFixtureBundle::artifacts(
  self : HandshakeFixtureBundle,
) -> ReadOnlyArray[BundleArtifact] {
  self.artifacts
}

///|
#derive(Debug, Eq)
pub(all) suberror HandshakeFixtureError {
  MissingTopModule
  MissingDomainClock(Int32)
  MissingPortMapping(String)
  InvalidActualResult(reason~ : String, row~ : Int32)
  MissingRequiredNegativeMismatch
  UnexpectedMismatch(AtomicMismatch)
}

///|
pub extend HandshakeFixtureKind with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend HandshakeFixtureKind with Eq::{not_equal, equal}

///|
pub extend BundleArtifact with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend BundleArtifact with Eq::{not_equal, equal}

///|
pub extend AtomicMismatch with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AtomicMismatch with Eq::{not_equal, equal}

///|
pub extend HandshakeFixtureBundle with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend HandshakeFixtureBundle with Eq::{not_equal, equal}

///|
pub extend HandshakeFixtureError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend HandshakeFixtureError with Eq::{not_equal, equal}

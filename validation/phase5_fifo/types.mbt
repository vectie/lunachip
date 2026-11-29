///|
/// Canonical Phase 5 asynchronous-FIFO differential fixtures.
#derive(Debug, Eq)
pub(all) enum FifoFixtureKind {
  Depth4ScalarTwoStage
  Depth8AggregateThreeStage
  Depth4AsymmetricFourStage
}

///|
pub fn FifoFixtureKind::id(self : FifoFixtureKind) -> String {
  match self {
    Depth4ScalarTwoStage => "depth4-coprime-scalar-2stage"
    Depth8AggregateThreeStage => "depth8-noncoprime-aggregate64-3stage"
    Depth4AsymmetricFourStage => "depth4-asymmetric-coincident-4stage"
  }
}

///|
fn FifoFixtureKind::depth(self : FifoFixtureKind) -> Int32 {
  match self {
    Depth8AggregateThreeStage => 8
    _ => 4
  }
}

///|
fn FifoFixtureKind::stages(self : FifoFixtureKind) -> Int32 {
  match self {
    Depth4ScalarTwoStage => 2
    Depth8AggregateThreeStage => 3
    Depth4AsymmetricFourStage => 4
  }
}

///|
fn FifoFixtureKind::aggregate(self : FifoFixtureKind) -> Bool {
  self == Depth8AggregateThreeStage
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
struct FifoCoverage {
  enqueues : Int32
  dequeues : Int32
  enqueue_only : Int32
  dequeue_only : Int32
  simultaneous : Int32
  coincidences : Int32
  backpressure : Int32
  full_entries : Int32
  full_exits : Int32
  empty_entries : Int32
  empty_exits : Int32
  write_wraps : Int32
  read_wraps : Int32
  source_reset_assertions : Int32
  source_reset_releases : Int32
  destination_reset_assertions : Int32
  destination_reset_releases : Int32
}

///|
#derive(Debug, Eq)
pub struct FifoFixtureBundle {
  expected_tsv : String
  artifacts : ReadOnlyArray[BundleArtifact]
}

///|
#derive(Debug, Eq)
struct BuiltFifoFixture {
  kind : FifoFixtureKind
  design : @ir.Design
  emitted : @systemverilog.EmittedDesign
  stimulus : @verilator.AtomicStimulus
  expected_tsv : String
  sequential_tsv : String
  coverage : FifoCoverage
  artifacts : ReadOnlyArray[BundleArtifact]
  bundle : FifoFixtureBundle
}

///|
pub fn FifoFixtureBundle::artifacts(
  self : FifoFixtureBundle,
) -> ReadOnlyArray[BundleArtifact] {
  self.artifacts
}

///|
#derive(Debug, Eq)
suberror FifoFixtureError {
  MissingTopModule
  MissingDomainClock(Int32)
  MissingPortMapping(String)
  InvalidActualResult(reason~ : String, row~ : Int32)
  LedgerUnderflow(boundary~ : UInt64)
  LedgerMismatch(
    boundary~ : UInt64,
    leaf~ : Int32,
    expected~ : UInt64,
    actual~ : UInt64,
  )
  IncompleteCoverage(String)
  MissingRequiredNegativeMismatch
  UnexpectedMismatch(AtomicMismatch)
}

///|
pub extend FifoFixtureKind with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FifoFixtureKind with Eq::{not_equal, equal}

///|
pub extend BundleArtifact with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend BundleArtifact with Eq::{not_equal, equal}

///|
pub extend AtomicMismatch with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AtomicMismatch with Eq::{not_equal, equal}

///|
pub extend FifoCoverage with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FifoCoverage with Eq::{not_equal, equal}

///|
pub extend FifoFixtureBundle with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FifoFixtureBundle with Eq::{not_equal, equal}

///|
pub extend BuiltFifoFixture with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend BuiltFifoFixture with Eq::{not_equal, equal}

///|
pub extend FifoFixtureError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FifoFixtureError with Eq::{not_equal, equal}

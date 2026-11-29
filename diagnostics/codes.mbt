///|
/// Stable, machine-readable diagnostic categories.
///
/// Consumers must persist `stable_id()`, never an enum ordinal or debug text.
/// New variants may be added, but an existing stable ID never changes meaning.
#derive(Debug, Eq)
pub(all) enum DiagnosticCode {
  InvalidWidth
  InvalidReference
  DuplicateDriver
  MissingDriver
  CombinationalCycle
  TypeMismatch
  WidthMismatch
  InvalidClock
  InvalidConstant
  UnsupportedFeature
  InvalidExternalToolManifest
  InvalidName
  DuplicateName
  InvalidSlice
  InvalidSignedness
  MissingTopModule
  InvalidBuilderState
  InvalidMemory
  InternalInvariantViolation
}

///|
/// Return the permanent wire identifier for a diagnostic category.
pub fn DiagnosticCode::stable_id(self : DiagnosticCode) -> String {
  match self {
    InvalidWidth => "LC0001"
    InvalidReference => "LC0002"
    DuplicateDriver => "LC0003"
    MissingDriver => "LC0004"
    CombinationalCycle => "LC0005"
    TypeMismatch => "LC0006"
    WidthMismatch => "LC0007"
    InvalidClock => "LC0008"
    InvalidConstant => "LC0009"
    UnsupportedFeature => "LC0010"
    InvalidExternalToolManifest => "LC0011"
    InvalidName => "LC0012"
    DuplicateName => "LC0013"
    InvalidSlice => "LC0014"
    InvalidSignedness => "LC0015"
    MissingTopModule => "LC0016"
    InvalidBuilderState => "LC0017"
    InvalidMemory => "LC0018"
    InternalInvariantViolation => "LC9999"
  }
}

///|
/// User-facing importance. Severity is intentionally independent of code so a
/// policy layer may promote warnings without changing their stable identity.
#derive(Debug, Eq, Compare)
pub(all) enum Severity {
  Error
  Warning
  Note
}

///|
/// Stable lowercase spelling for machine-readable output.
pub fn Severity::stable_name(self : Severity) -> String {
  match self {
    Error => "error"
    Warning => "warning"
    Note => "note"
  }
}

///|
pub extend DiagnosticCode with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend DiagnosticCode with Eq::{not_equal, equal}

///|
pub extend Severity with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend Severity with Eq::{not_equal, equal}

///|
pub extend Severity with Compare::{op_lt, op_le, op_ge, compare, op_gt}

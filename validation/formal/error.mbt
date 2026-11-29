///|
/// Checked failures at the Phase 4 FIFO formal-evidence boundary.
#derive(Debug, Eq)
pub(all) suberror FormalGateError {
  MissingTopModule
  MissingPort(kind~ : String, name~ : String)
  DuplicatePort(kind~ : String, name~ : String)
  MissingEmittedTop
  DuplicateEmittedTop
  FormalContract(@formal_core.FormalError)
  PropertyContract(@property.PropertyError)
  MemoryContract(@memory.MemoryComponentError)
  IrContract(@ir.IrError)
  EmitContract(@rtl.EmitError)
  InvalidEvidenceName(String)
  MissingCounterexample(String)
  MissingCoverWitness(String)
  UnexpectedEvidence(String)
  UnsupportedSbyStatus(String)
  TaskPropertyBindingMismatch(String)
  InvalidFormalBundleIdentity(String)
  InvalidSynchronizerBundle(String)
  InvalidToggleHandshakeBundle(String)
  InvalidAsyncFifoFormalBundle(String)
}

///|
pub extend FormalGateError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FormalGateError with Eq::{not_equal, equal}

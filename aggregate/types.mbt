///|
/// Checked construction and access failures for LunaChip host aggregates.
#derive(Debug, Eq)
pub(all) suberror AggregateError {
  EmptyVec
  EmptyBundle
  EmptyFieldName
  DuplicateFieldName(String)
  VecIndexOutOfBounds(index~ : Int32, length~ : Int32)
  LeafCountMismatch(expected~ : Int32, actual~ : Int32)
}

///|
/// One typed step from an aggregate root to a ground leaf.
///
/// Bundle field names and vector indices are kept distinct, so debug tools do
/// not need to parse a display string to recover aggregate structure.
#derive(Debug, Eq)
pub(all) enum AggregatePathSegment {
  Field(String)
  Index(Int32)
}

///|
/// An immutable path from an aggregate root to one ground leaf.
///
/// The empty path identifies an aggregate that is itself a single leaf.
#derive(Debug, Eq)
pub struct AggregatePath(ReadOnlyArray[AggregatePathSegment])

///|
/// Return a root path with no segments.
pub fn AggregatePath::root() -> AggregatePath {
  AggregatePath(ReadOnlyArray::from_array([]))
}

///|
/// Return the path segments in root-to-leaf order.
pub fn AggregatePath::segments(
  self : AggregatePath,
) -> ReadOnlyArray[AggregatePathSegment] {
  let AggregatePath(segments) = self
  segments
}

///|
/// Whether this path identifies the aggregate root itself.
pub fn AggregatePath::is_root(self : AggregatePath) -> Bool {
  self.segments().is_empty()
}

///|
/// One value and its exact structural identity in deterministic flatten order.
#derive(Debug, Eq)
pub struct FlattenedLeaf[T] {
  ordinal : Int32
  path : AggregatePath
  value : T
}

///|
/// Return this leaf's zero-based depth-first ordinal.
pub fn[T] FlattenedLeaf::ordinal(self : FlattenedLeaf[T]) -> Int32 {
  self.ordinal
}

///|
/// Return this leaf's typed structural path.
pub fn[T] FlattenedLeaf::path(self : FlattenedLeaf[T]) -> AggregatePath {
  self.path
}

///|
/// Return the payload stored at this leaf.
pub fn[T] FlattenedLeaf::value(self : FlattenedLeaf[T]) -> T {
  self.value
}

///|
pub extend AggregateError with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AggregateError with Eq::{not_equal, equal}

///|
pub extend AggregatePathSegment with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AggregatePathSegment with Eq::{not_equal, equal}

///|
pub extend AggregatePath with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AggregatePath with Eq::{not_equal, equal}

///|
pub extend FlattenedLeaf with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FlattenedLeaf with Eq::{not_equal, equal}

# LunaChip architecture decisions

This file is the initial architecture decision log. Decisions are immutable in
meaning: a replacement adds a new entry and marks the old entry superseded.

## ADR-001: One product with two version-locked components

**Status:** Accepted

**Decision:** LunaWire and LunaWave live in one LunaChip repository and release.

**Reason:** They share one semantics and canonical IR. Releasing them
independently would create an immediate compatibility matrix and allow language
changes without a matching reference execution.

## ADR-002: LunaWire is an embedded MoonBit construction library

**Status:** Accepted

**Decision:** The first frontend is a MoonBit API, not a standalone HDL parser.

**Reason:** Host-language execution provides parameterization, abstraction,
packages, testing, and tooling while preserving a static hardware graph after
elaboration. Chisel and Amaranth validate the broad approach.

**Consequence:** Hardware and host values require visibly distinct types and
operations. Generator code is trusted build-time executable code.

## ADR-003: MoonBit-owned canonical Core RTL IR

**Status:** Accepted

**Decision:** A small, versioned, deterministic Core RTL IR is the semantic
source of truth. SystemVerilog and CIRCT are backends.

**Reason:** This keeps LunaWire and LunaWave stable and testable without making
an external compiler version or broad HDL syntax authoritative.

## ADR-004: Strict explicit semantics

**Status:** Accepted

**Decision:** Exactly one driver. No implicit widths, casts, clocks, resets, or
memory collision behavior. Combinational cycles are rejected.

**Reason:** Convenient ambiguity becomes backend divergence and simulation/
synthesis mismatch. Explicitness improves diagnostics, formal reasoning, and
deterministic lowering.

## ADR-005: Known-mask values, no internal Z initially

**Status:** Accepted

**Decision:** Reference values contain bits plus a known mask, representing
`0`, `1`, and `X`. Internal `Z` and analog resolution are excluded initially.

**Reason:** Unknown-state behavior is necessary for reset and uninitialized
state correctness. Full four-state/strength semantics would greatly expand
scope. Physical bidirectional IO can use explicit input/output/enable signals.

## ADR-006: Reference simulation owns semantics

**Status:** Accepted

**Decision:** LunaWave begins as a clear deterministic MoonBit reference
engine. Compiled simulation is a later conforming optimization.

**Reason:** Debuggability and an executable oracle matter before maximum speed.
Multiple engines without a reference would allow silent semantic drift.

## ADR-007: Deterministic event queue, not wall-clock concurrency

**Status:** Accepted

**Decision:** Hardware time is integer simulated time and stable event order.
MoonBit async scheduling may support UI or file IO but never defines simulated
ordering.

**Reason:** Reproducible hardware behavior, snapshots, and differential tests
require independence from host scheduling and timing.

## ADR-008: Conservative SystemVerilog interoperability

**Status:** Accepted

**Decision:** Emit a small explicit synthesizable SystemVerilog subset and use
pinned Verilator and Yosys as independent tools. Do not implement arbitrary
SystemVerilog parsing.

**Reason:** Standard RTL unlocks verification, synthesis, FPGA, and ASIC flows
without turning LunaChip into a full standards implementation.

## ADR-009: External tools are pinned evidence producers

**Status:** Accepted

**Decision:** Verilator, Yosys, SymbiYosys, CIRCT, FPGA tools, and OpenROAD are
external, version-pinned, isolated tools. Results include artifact digests,
versions, commands/configuration, and reports.

**Reason:** Reproducibility and independent checking are more valuable than
hidden host-global integrations. LunaChip does not claim ownership of their
capabilities.

## ADR-010: Host-attached FluxTile-0 before CPU/SoC integration

**Status:** Accepted

**Decision:** The first accelerator uses a memory command ring and abstract
memory port, not a custom CPU instruction interface.

**Reason:** This isolates the tensor architecture and device ABI from a CPU,
ISA, cache hierarchy, and SoC generator. It also gives an external LunaFlux
adapter a portable contract.

## ADR-011: INT8/INT32 systolic array first

**Status:** Accepted

**Decision:** FluxTile-0 begins with an 8×8 signed INT8 array and INT32
accumulation. BF16 begins only as a later functional model.

**Reason:** Integer arithmetic reduces datapath and numerical-verification
scope while proving elaboration, simulation, memories, control, RTL, and
synthesis. It is a toolchain proof, not the final LunaFlux performance target.

## ADR-012: Radically separate evidence levels

**Status:** Accepted

**Decision:** Constructed, simulated, differentially simulated, formally
checked, synthesized, FPGA demonstrated, GDS produced, fabricated, and silicon
validated are distinct project states.

**Reason:** Hardware projects commonly overstate downstream maturity. Precise
claims protect technical decisions, users, and future investment.

## ADR-013: LunaFlux adapter remains external

**Status:** Accepted

**Decision:** LunaChip publishes a generic device ABI. LunaFlux owns any
compiler/runtime adapter. LunaNexa observes only LunaFlux's generic hardware
capability.

**Reason:** Hardware construction and simulation must not couple to model
serving or fleet control. This preserves independent release and permits other
software stacks to target LunaChip devices.

## ADR-014: No silent target fallback

**Status:** Accepted

**Decision:** If a backend cannot preserve a requested clock, memory,
arithmetic, or property semantic, capability validation fails with a checked
diagnostic.

**Reason:** Silent rewrites are a direct path to simulation/synthesis mismatch.
Users may explicitly select a documented transformation, whose effect then
enters the artifact digest.

## ADR-015: One canonical implementation per concept

**Status:** Accepted

**Decision:** Experiments are either promoted and old paths removed, or kept in
clearly experimental packages outside stable artifacts. Permanent parallel
“v1/v2” elaborators, IRs, and simulators are prohibited.

**Reason:** Compatibility branches and global option interactions are the main
technical-debt pattern LunaChip is designed to avoid.

## ADR-016: Explicit per-register sequential controls

**Status:** Accepted

**Decision:** A register owns an immutable `RegisterSpec` containing one
explicit rising-edge `ClockDomain`, next-state node, optional active-high
synchronous reset/value, optional one-bit enable, and optional initial value.
Reset has priority over enable, and unknown controls use the shared bit-precise
mux merge. No builder installs an ambient clock or reset.

**Reason:** Clock identity belongs to a reusable domain, while reset value and
enable behavior belong to each state element. This permits mixed reset policy
inside one clock domain and makes every state transition reconstructable from
canonical IR.

**Consequence:** Canonical IR schema 2 encodes every control explicitly. The
strict schema-1 reader upgrades legacy registers to rising-edge registers with
no reset or enable. New serialization never emits schema 1.

## ADR-017: Failure artifacts retain exact trace results

**Status:** Accepted

**Decision:** LunaWave records canonical changed-only traces at deterministic
event boundaries. Replay bundles carry canonical IR and digest, semantic
options, stimuli, stop condition, selected taps, and expected result digest.
Execution returns the actual trace and digest even when expectation comparison
fails.

**Reason:** A failure that only reports prose cannot be reproduced or reduced.
Keeping the observed trace makes determinism testable and avoids a second
ad-hoc failure format.

## ADR-018: Separate structural decode from operational admission

**Status:** Accepted

**Decision:** Canonical IR decoding validates syntax, canonical bytes, and IR
structure while preserving byte-stable legacy migration. Decoding alone never
authorizes execution. Every public simulator, replay executor, RTL emitter,
and formal integration entry point runs the one canonical fail-closed CDC pass
before operating on a design.

**Reason:** A decoder must be able to inspect and migrate older canonical
artifacts whose multi-clock timing intent was not expressible, while an
operational sink must never treat missing timing or an implicit crossing as
safe. Combining those responsibilities would either destroy compatibility or
create an unchecked execution path.

**Consequence:** Codecs do not duplicate CDC logic, and successfully decoding
an artifact is deliberately a weaker statement than admitting it to a backend.

## ADR-019: Split ready/valid into explicit forward and backward handles

**Status:** Accepted

**Decision:** LunaWire represents a ready/valid interface with two minimal
builder-owned types. `ReadyValidForward` carries the producer-to-consumer
one-bit `valid` signal and an unpacked `Aggregate[Signal]` payload.
`ReadyValidBackward` carries the consumer-to-producer one-bit `ready` signal.
Their checked builder constructors require exact one-bit data controls,
data-only aggregate leaves, canonical homogeneous hardware vectors, and one
builder owner. They add no IR node kind and no hidden simulator rule.

The first reusable combinator is a one-entry aggregate elastic buffer. It
stores each payload leaf in an ordinary enabled register and stores occupancy
in one resettable bit. A known transfer is an observation made only when ready
and valid are both known one at the active edge. The hardware enable remains
the ordinary bitwise conjunction: if a control is unknown, four-state
simulation conservatively merges possible hold/accept outcomes and never
reports a known transfer. Protocol diagnostics remain explicit properties,
not behavior embedded in the interface handles.

**Reason:** A single record would visually place ready in the same direction
as valid and payload, obscuring the defining direction reversal. Packing an
aggregate would discard leaf identity and duplicate lowering rules. Treating X
as false would create unjustified known state, while treating X as a transfer
would contradict the protocol contract.

**Consequence:** Components compose ordinary LunaWire signals and retain exact
aggregate paths in canonical metadata. Additional queues, skid buffers,
arbiters, forks, joins, and protocol-property helpers remain open until they
have their own conformance evidence.

## Open decisions

These require implementation evidence before acceptance:

- binary versus canonical textual IR serialization format.
- digest algorithm and long-term canonicalization rules.
- exact post-Phase-2 aggregate and hierarchy API shape.
- native compiled-simulator strategy versus CIRCT Arc.
- first FPGA board and host transport.
- first physical-design target, if Phase 9 is authorized.
- stable foreign-module contract.
- additional ready/valid combinators and the complete CDC primitive set.

Each open decision must be resolved by a focused experiment, conformance
fixtures, and a new ADR, not by an undocumented implementation accident.

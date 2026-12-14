# LunaChip implementation guide

LunaChip is a documentation-first MoonBit-native hardware construction and
simulation product. Read README.mbt.md, docs/PRODUCT_CONTRACT.md,
docs/ARCHITECTURE.md, docs/PLAN.md, and docs/SEMANTICS.md before implementation.

## Working style

- Work from first principles: establish the real user goal, constraints, and
  success criteria before choosing an implementation. Use the existing task
  context to resolve routine choices and continue authorized work.
- Fix bugs at the root cause; do not cover symptoms with unrelated patches.
- Read `docs/project/HANDOFF.md` before each new task when it exists, and record
  newly discovered pitfalls there. Create it when there is a pitfall to record.
- Include performance cost in production design and acceptance, including
  startup, rendering, interaction latency, and build/link time where relevant.
- Use focused checks while iterating. Complete the required checks for the
  finished change; broaden or repeat testing when a failure, new change, or
  unresolved risk warrants it.

## UI/UX

- Avoid unnecessary secondary labels and descriptions; let the layout explain
  relationships and the next action.
- Every element must serve a clear user purpose. Remove slogans, decoration,
  duplicate information, and repeated status or counts.
- Show explanations for abnormal states or required actions. Put secondary
  details behind progressive disclosure, close to the work they explain.
  Keep errors, recovery actions, and consequential choices visible.
- Stay consistent with existing screens. Prefer removing or simplifying over
  adding; a local change should not trigger a whole-page redesign.
- A first-time user should understand what to click next and what will happen.
  Keep task, sources, and output connected; open related tools locally and
  provide a clear return path when navigation is necessary.
- Follow `../moonvis/docs/ICON_LANGUAGE.md`. Use this project's existing shared styles and icon
  helpers; refer to MoonDesk's
  `../moondesk/ui/rabbita-desk/styles/type-hierarchy.css` for the shared control
  hierarchy. Align typography, control heights, spacing, corners, and row/column
  baselines across pages, drawers, and dialogs.
- Use the established icon set for familiar, repeated actions, with localized
  accessible names and tooltips. Keep meaningful names and necessary form
  labels; do not make users guess an unfamiliar action from an icon.
- Localize system labels consistently in the selected language. Preserve
  actual filenames, paths, identifiers, and user-authored content.
- Give empty, loading, and error states distinct behavior with concise copy.
  Avoid duplicate empty messages, filters with nothing to filter, and actions
  that only open an empty surface.
- Verify changed layouts and interactions in the relevant UI states. When the
  task includes a packaged-app update, install the new resources and verify
  the actual app as well as the browser preview.

## Product boundary

LunaChip contains two version-locked components:

- LunaWire elaborates MoonBit hardware generators into canonical RTL IR.
- LunaWave simulates that IR deterministically and emits debug evidence.

LunaChip owns hardware construction, RTL semantics, simulation, standard RTL
emission, formal-property export, and reference accelerator designs. It does
not own model serving, fleet management, synthesis, place-and-route, PDKs, or
foundry services.

LunaFlux may consume a published LunaChip device contract through a LunaFlux
adapter. LunaChip must not import LunaFlux, LunaNexa, MoonGate, or another
MoonSuite product.

## Language and structure

- Write first-party elaboration, IR, simulation, diagnostics, and CLI code in
  MoonBit.
- Use moon.mod and focused packages with their own moon.pkg.
- Public concrete types belong to the public package that owns them.
- Keep the canonical IR independent of the construction API and simulator.
- Hardware time is deterministic simulation state, never wall-clock async time.
- Use checked errors for invalid widths, drivers, cycles, clocks, and states.
- Prefer files below 500 lines; files above 800 lines require an ADR.

## Semantic rules

- Exactly one driver per signal.
- No implicit width truncation, sign conversion, clock, or reset.
- Reject combinational cycles before simulation or emission.
- Register updates commit simultaneously on a clock edge.
- Memory read latency and collision policy are explicit.
- Every elaborated design and serialized IR is deterministic.
- SystemVerilog and CIRCT are backends, not the source of truth.

## Validation

The Mac workspace is for editing, reading and file transport only (user
instruction, 2026-11-20). Run all builds, checks, tests, simulations and Vivado
jobs on `192.168.2.191` or its existing build VM. Keep active compiler caches
on that host's NVMe; put verified recovery archives on its archive HDD.
Do not recreate a local compiler cache or validation VM.

Use targeted checks while working. At a completed phase boundary run:

~~~sh
moon info
moon fmt
moon check --target native --deny-warn
moon test --target native --deny-warn
~~~

Emission and simulator phases additionally require differential tests against
pinned Verilator, synthesis through pinned Yosys, and formal gates defined in
docs/PLAN.md.

## Artifact retention

- Reuse one active native working cache. Keep compiler and Verilator caches
  outside evidence archives rather than creating a full cache per proof run.
- New archives retain unique task inputs, emitted RTL, solver models, logs,
  traces, source identities and tool versions. Do not bundle copied regression
  archives or regenerable build outputs.
- Keep existing sealed archives immutable, including unsuccessful attempts.
  Remove a redundant temporary copy only after verifying the retained archive's
  checksum inventory and a complete byte-for-byte directory comparison.
- Record exact removed paths and their retained recovery locations. The
  2026-10-08 cleanup map is `docs/evidence/storage-cleanup-20261008.json`.
  Restore a historical driver's expected temporary path from its mapped archive
  when necessary; never weaken its path checks or compile inside a sealed archive.
- Remove obsolete unsealed compiled caches only after confirming they contain
  no unique source, scripts, traces or proof inputs. Preserve the current cache
  and unrelated user files.

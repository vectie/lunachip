# PBlaze3 240 MHz register-boundary retiming

2026-11-23, single agent. All compilation, simulation, formal and Vivado work
runs on .191 or its existing VM. The Mac is for editing, reading and transport.

## Starting evidence and acceptance

The previous board-v19 completed routing but failed 240 MHz setup at -1.519 ns.
Its operand-to-DSP path has 3.248 ns external delay plus a 2.655 ns DSP setup
check. Product normalization follows at -1.518 ns. Result-FIFO tag bits each
drive 2945 loads. All twelve constrained module-boundary classes still fail.
See [the preserved experiment](PBLAZE3_PIPELINE_240.md). Its sealed archive and
the accepted 120/300/200 MHz E141 image are immutable.

The measured baseline remains 7.764794490 tokens/s, 128.786409 ms/output,
123.520807 ms FPGA time, 14822496.875 scheduler cycles/output, and physical
matrix weight bandwidth 10.673413 GB/s (83.386041% of MIG peak; wall-time
utilization 63.269285%). No new result is implied by these starting numbers.

## Implemented register changes

1. In the staged-rounding profile, move the existing input register from raw
   FP32 operands to prepared 24-bit DSP significands. Capture exponent, sign
   and exceptional-value metadata on the same edge. Preserve the six-edge
   multiplier and initiation interval one; do not add an accumulation edge.
2. Move normalization's coarse 32/16-bit shifts before the existing product
   merge register. Keep the 8/4/2/1-bit fine shifts after it. Carry the two
   coarse shift bits with the product and reconstruct the full six-bit
   distance for exponent correction. Zero retains distance 63. Express the
   exact partial-product merge as a 36-bit upper sum plus untouched low bits.
   This may trade one critical path for another; only physical results can
   establish a gain.
3. Capture the complete returning matrix result, slot and accepted-valid token
   before writing the distributed row-result memories. Keep one packet per
   edge, health/reset/fault cancellation and final-result drainage explicit.
   This targets the measured BRAM-to-many-consumer path without another large
   BRAM allocation. Inspect remaining local fanout after actual implementation.

## Validation and measurement

Prove the merge plus split-normalization identity for all 83 input bits
(two arbitrary 36-bit partial products and an 11-bit exponent). Replay full
FP32 multiplication against CPU rounding, including exceptional values,
subnormals, continuous inputs and reset. Preserve original-order dependent
accumulation II=4 and complete row outputs; 240 MHz/4 equals the accepted
120 MHz/2 term rate. No timing qualification follows from that arithmetic.

Test consecutive result packets, slot boundaries, reset/faults with a captured
packet, exact result storage, final drainage and uninterrupted writeback.
Require canonical/native, pinned independent RTL/formal, vendor XPM and frozen
native-regression gates before accepting a new physical design. Inspect DSP
register mapping and all clock groups in the full 240/300/200 MHz route.

Only after setup, hold, pulse-width, full-route and CDC/reset acceptance may
the board be programmed. Run full Qwen3-0.6B through PCIe with resident E141
weights/programs, one start per output and reference/logits readback outside
timing. Compare every one of 151936 FP32 logits at each measured position.
Retain the established Hello/four-position/six-trial workload and actual clock
conversion. Report host/FPGA time, cycles, physical bytes and both matrix-scoped
and wall-time bandwidth; do not report a frequency-derived tokens/s estimate.

Current status: implementation and validation in progress. No new bitstream
has been accepted or programmed, and no new full-model performance is measured.

## Targeted evidence, 2026-11-23

Working evidence: `/work/builds/pblaze3-retime240-20261123-a1` on .191.
The exact old routed checkpoint was reopened read-only. Its critical DSP
`core_i/lc_n4857_reg` has AREG=0, BREG=0, MREG=0, PREG=1; the DSP-input
change therefore targets an observed mapping, not an assumed one. The new
mapping still requires a fresh synthesis and physical report.

- `product-retime-proof-v1/PASS`: pinned Yosys proves merge and normalization
  equivalence for all 83 input bits, with a failing negative witness.
- `product-retime-native-v1.log`: 8400 directed/random cases pass.
- `multiply-native-v1.log`: five multiplier profiles pass CPU FP32 RNE bit
  comparisons, including continuous pipeline inputs, exceptional values and
  reset. The target retains six edges and initiation interval one.
- `result-capture-native-v1.log`: 540 edges and 64 lanes pass uninterrupted
  packet capture, ReadOld collisions and reset/fault cancellation.
- `ordered-reduction-native-v1.log`: both ordered-reduction tests pass;
  target feedback remains II=4, including chained rows and fallback/reset.
- `check-v2.log`: native deny-warn checking passes after these changes.

Pinned Yosys lowering/memory/SCC checks and the exact new core's 1072-bit
ingress induction proof also pass. `system-replay-v1/PASS` records complete
Verilator replay of the explicit synthesis branch, exact E141 matrices,
SWG1, argmax drainage, reset/fault handling and reduction II=4. The cumulative
`validation-v1/SIMULATION_COMPLETE` includes the new retiming receipt.

The complete 512x3072 E141 matrix test changes from 52996 to 53008 testbench
edges (+12, approximately 0.023%); the 64x1024 case remains 16030 edges.
This is extra result-drain latency, not a changed accumulation issue interval.
It is not a whole-model timing measurement. The compared old log is
`pblaze3-pipeline240-20261122-a1/system-replay-v20/replay.log`.

These are functional checks. They do not establish 240 MHz closure or a new
tokens/s result. The vendor XPM SWG1/E141 replay now also passes
(`xsim-v1/SIMULATION_COMPLETE`), including in-flight reset and 64/384/512-row
E141 cases plus the uncompressed comparison.

The new accelerator synthesis checkpoint is
`opt-v1/project/pblaze3.runs/pblaze3_accelerator_0_synth_1/pblaze3_accelerator_0.dcp`,
SHA256 `c34a7cfb3efce2668b459e9aac20954353de85e062d74323209a40a9185d7222`.
`dsp-synth-v1/dsp-registers.tsv` finds 69 core DSPs: all have AREG enabled,
and 68 have BREG enabled. The remaining `inst/core_i/lc_n11095_reg` has
AREG=1, BREG=0, MREG=0, PREG=1. This is an out-of-context synthesis mapping;
it must not be presented as final routed timing or proof that all DSP input
paths have closed. Frozen native regression and physical timing are pending.

The first full native regression was deliberately interrupted with exit 130
before the next source change; it is not a passing regression. Its empty
buffered log and exact owned process inventory are retained. The preceding
campaign's completed full regression took about 78 minutes. Run it again on
the final frozen candidate; targeted proofs and exact whole-system replay
remain required on every intermediate board.

The first candidate's unplaced optimized report identifies the unchanged
request-header-to-bridge-state path at -2.164 ns, 19 logic levels. This is
an estimate, not a completed-route result. The next control candidate checks
each fixed extent before selecting the one-bit range result and removes
low-seven-bit arithmetic from private generic range operands. Explicit
alignment rejection remains unchanged. It adds no handshake or pipeline
edge and is restricted to the full compact strided/prefetch profile.
All 68 raw request bits must pass equivalence without assumptions, followed
by the exact new bridge's bounded proof, negative control and replay.
The first two native request test attempts used a filename as a test-name
glob and ran zero tests; `request-bounds-native-v1.log` and `v2` are not
qualification evidence. The corrected file-path invocation in
`request-bounds-native-v3.log` runs and passes the intended test.

`digital-v2` changes only bridge RTL; its core and controller files compare
byte-for-byte with `digital-v1`. `request-bounds-formal-v1/receipt.json`
passes all 68 unconstrained input bits. The corresponding negative proof
fails with a counterexample as intended. The actual optimized bridge's
replay and protocol negative control pass. Positive BMC40 also passes for the
exact emitted bridge (907 seconds). The second candidate's functional source
is preserved in `source-v2`. Its full native regression was also interrupted
with exit 130 before the descriptor-routing fix below. Neither interrupted
run qualifies a candidate; the final frozen source still requires a complete
regression.

The second bundle is `board-v2`, inventory SHA256
`b54d927208bbbdc15437c4ef0d5b23d129726a799ea26507d0225fc0a361cdc1`.
Its exact native-multiply guard proof, 1072-bit ingress proof, Yosys checks and
complete Verilator system replay pass. `validation-v2/SIMULATION_COMPLETE`
records their cumulative receipt, including the new parallel bounds check.
`xsim-v2/SIMULATION_COMPLETE` also passes both vendor XPM groups, including
E141 reset, all matrix sizes and the uncompressed comparison. The simulated
periods are rounded to 240.038/299.940 MHz; hardware remains constrained to
exactly 240/300 MHz. Physical implementation remains a separate gate.

## First candidate placement, not timing qualification

The completed placed checkpoint SHA256 is
`fa2b3d00c454585c8ae8d9bf1ea2b7cd027d4fe8edb0c6a0053ef606654be394`.
Its WNS is -2.862 ns, TNS -31527.324 ns, with 34033 failing setup endpoints;
unfixed placed hold is -2.045 ns. The prior board-v19's corresponding placed
WNS was -3.031 ns. Neither placed estimate is a routed acceptance or Fmax.
All twelve constrained module-boundary classes still fail setup at placement.

The first candidate's worst placed path is core state to result-FIFO RAM
enable: 7.067 ns data delay, six logic levels, 93.194% estimated routing.
The worst DSP operand path is now a BRAM read through three LUT levels to
a registered DSP input (-1.608 ns). The worst unregistered DSP operand path
is +0.430 ns at this stage. These observations do not establish routed closure.

The three result-slot bits now have FDRE drivers rather than RAMB18E1 drivers,
but each still has 2945 sinks at placement. The default physical optimizer
moves these FFs without splitting their load. The next route driver
`scripts/pblaze3-result-tag-route.mbtx` requests vendor physical replication
only for these three measured, nonclock FDRE-driven nets when fanout exceeds
128. It records before/after loads, adds no pipeline edge or timing exception,
and retains all clock, reset, setup, hold and full-route acceptance checks.
No replication gain is claimed before that driver actually runs.

At the same accelerator synthesis boundary, LUTs change from 88060 to 87306
(-754), FFs from 127242 to 129951 (+2709), while BRAM tiles remain 396 and
DSPs remain 133. These counts exclude top-level transport/debug overhead and
later physical replication; they are not whole-board utilization figures.

## Descriptor route bypass found after routing

The first route's `before-retime-setup.rpt` identifies descriptor `n`
(`core_i/lc_n76`) to FSM state (`lc_n51`) at -2.183 ns, with 17 logic levels.
Its 5.981 ns data path comprises 1.632 ns logic and 4.349 ns routing.
This is a routed intermediate checkpoint, before final physical optimization.

The main descriptor admission decision was already registered, but matrix,
unary, vector and reduction fast-path eligibility was still recomputed after
that boundary. It includes full-width span sums and comparisons. The third
candidate registers these descriptor-only decisions during serial fetch;
words 0..10 are stable before the reserved tail finishes. Current admission,
reset and the external `unary_legacy` input retain their existing ownership.
There is no added admission edge or accumulation recurrence edge.

`decode-route-native-v1.log` passes both the existing reserved-word/reset
test and the new sixteen-route boundary test, including two complete programs
with opposite consecutive vector/scalar routes and no intervening reset.
`system-replay-v3/PASS`, `yosys-v3/PASS` and the new exact ingress proof pass.
The cumulative `validation-v3/SIMULATION_COMPLETE` contains the descriptor
route receipt. Both vendor XPM groups also pass in `xsim-v3`; the complete
512x3072 E141 matrix remains 53008 testbench edges, preserving the preceding
candidate's latency. Frozen full native regression and physical qualification
are still required.

`digital-v3` was launched before the CLI rebuild finished and lacks the new
route metadata; it is retained as a stale, nonqualifying export. The board
builder requires that metadata. Re-export only after the build has completed,
to the fresh `digital-v4` directory; never substitute the stale export.

The first helper rebuilds accidentally used a target directory already
ending in the `.mbtx` filename. Moon appended that filename again, leaving
the invoked canonical executable stale. The changed route driver's argument
guard rejected execution. Rebuild with parent directory
`/work/cache/pblaze3-automation`, wait for completion, then regenerate the
bundle/driver and compare exact files before reusing any existing replay.
Preserve failed preparation logs; no programming used these attempts.

After correcting the cache path, the new builder's `board-base-v4` compares
byte-for-byte with `board-base-v3` (completed `diff -rq`, exit zero). Thus the
already generated `board-v3` RTL and its exact arithmetic/replay evidence
remain usable; no metadata or RTL discrepancy is hidden by the retry.
The new route driver resolves the captured slot to `lc_n3931` from this IR,
and checks that IR's hash before operating on the implemented FDRE drivers.

The superseded first and second physical jobs were stopped with exit 143
after the descriptor bypass was identified. The first retains a complete
pre-physical-retiming routed checkpoint, SHA256
`d3a7828be3640389ed47f7c9ff5a7a9d19487ade724e1c428d5a91756a9c13ff`;
its top setup report SHA256 is
`5b40566c928e816d759ad8ec66cc1bc0fe8cab0bf78ec4b07c11770f61ac865d`.
Do not describe either stopped job as a completed final timing qualification.
The third candidate (`board-v3`, from `digital-v4`) is the active physical run.

Read-only DSP diagnosis of the retained routed checkpoint identifies a
different bottleneck: `lc_n177_reg[14]` directly drives a registered DSP
operand over a 24-load net. Slack is -1.602 ns; data delay is 5.384 ns,
including 5.161 ns routing (95.858%) and zero combinational logic levels.
The worst unregistered DSP operand path is +0.003 ns in this checkpoint.
The original large unregistered-DSP setup problem has moved; enabled AREG
and BREG alone do not establish closure.

The active physical driver also selects actual failing direct FDRE-driven
core DSP operand nets with at least two loads. It uses vendor replication,
records the selected endpoints and before/after timing, and excludes clocks,
LUT-driven operands and unrelated IP. This does not add a numerical or
pipeline change and therefore does not invalidate the frozen native source.
No gain is claimed before the candidate's physical run measures it.

The retained routed checkpoint has 275269/275269 routable nets connected and
zero routing errors. Setup still fails: WNS -2.183 ns, TNS -29945.551 ns,
37474 failing endpoints. Hold is +0.039 ns with zero failures; pulse-width
checks have zero failures. All twelve constrained accelerator boundary
classes fail setup. Whole-board utilization at this checkpoint is 127802
LUTs (62.71%), 185055 registers (45.40%), 47776 slices (93.77%), 421 BRAM
tiles (94.61%) and 133 DSPs (15.83%). Slice/BRAM occupancy, rather than the
DSP count alone, is relevant when assessing placement and long nets.
`report_qor_suggestions` is unavailable with the selected BASIC license;
that optional advisory is explicitly caught and is separate from the actual
timing, utilization and route-status reports above.

The same routed control-set report has 4229 control sets (2795 minimum,
239 added by synthesis replication, 1195 by physical replication) and
11289 unused register sites in slices containing registers. These counters
do not prove one cause for every long path, but they show why aggregate LUT
and DSP percentages alone cannot describe the remaining placement freedom.

Third-candidate synthesis and logic optimization completed. Its top optimized
checkpoint SHA256 is
`25304ae32e109bc4b1d7f3c1ac57828b6357c5c5273a13cd96ffb4cbf127d536`
(`opt-v3/OPTIMIZE_COMPLETE`). `route-tags-v3.tcl` is the active strict-clock
physical flow, including the measured DSP and captured-tag replication.
The frozen final functional regression is `native-regression-v3.log`.

## Exponent-sideband follow-up

Third-candidate placement completes at WNS -3.293 ns, TNS -31760.393 ns,
29375 failing setup endpoints. This is still a placed estimate. The worst
path starts at scratch BRAM and ends at `core_i/lc_n20459_reg[9]`: 7.005 ns,
13 logic levels, 3.061 ns logic and 3.944 ns estimated routing. Canonical IR
identifies this register as the prepared multiplier's signed exponent, whose
operand selection, addition and bias subtraction moved ahead of its first
sideband register when significand preparation was retimed.

The follow-up distributes exponent selection, sum and bias subtraction over
the existing three sideband edges. It uses two resettable valid bits to
preserve the original zero-filled reset tail exactly. No multiplier or
accumulator edge is added. Required gates are all-16-bit sequential exponent
equivalence with arbitrary reset, a nonconstant witness, exhaustive native
exponent pairs, five complete multiplier profiles and the actual new system
replay. These edits are initially local only: the remote third-candidate
source and test binaries remain frozen until its full regression ends.

The third physical flow actually replicates all three captured-tag nets and
23 selected direct-register DSP operand nets. Each tag's 2945 loads becomes
five drivers carrying 589, 788, 664, 580 and 324 loads. The worst DSP path
before and after this scoped operation remains -1.623 ns: it is a scratch
BRAM read through three LUT levels, outside the selected direct-FDRE scope.
These are post-placement observations; final routing is still required.

The third initial routed checkpoint is SHA256
`22f3dc470151ff67364eb31b913549355ad47de3817b7a2c4cc208fb4dbfac80`.
Its worst setup path is -2.401 ns, ending at `core_i/lc_n606_reg/D`, the
descriptor-validity register. It has 26 logic levels (12 CARRY4 and 14 LUTs),
6.490 ns data delay, 2.443 ns logic and 4.047 ns routing. Final post-route
optimization is still running. The source follow-up divides memory-size
selection, end-address addition and individual validity predicates across
existing reserved-word fetch time, retaining live reserved-word checks and
the existing admission edge. The legacy profile is unchanged. Thirty paired
legacy/candidate cases cover valid limits, overflow, alignment and reserved
fields; their tests and the full new system replay are still pending.

The earlier **23-level** report was a different 120 MHz path: from
`core_i/lc_n76_reg[4]` through request/health/commit logic to
`control_i/lc_n909_reg[8]/CE`. In the accepted `carry-retime-v1/worst-setup.rpt`
it has 7.912 ns data delay (1.813 ns logic, 6.099 ns routing), +0.004 ns slack
and an 8.333 ns period. The 240 MHz path above has a 4.167 ns period. Neither
level count is a maximum-depth inventory of the entire chip. Different
primitive mixes and routes prevent inferring delay from the level count;
these two paths must not be presented as a like-for-like optimization result.

The third frozen source completes **1472/1472** native tests. Its log SHA256
is `f56853b760761a79a82712144f205f554a4ffad16b59ed8315b6d3e5892b25ce`;
`source-freeze-v3/receipt.json` checks 1696 functional files against the
pre-regression inventory. Only after that receipt was recorded were the
fourth-candidate exponent and descriptor-bound edits copied to the host.

Fourth-candidate targeted gates now pass: `exponent-native-v2.log` covers all
65536 exponent pairs plus reset stress, `exponent-proof-v1/PASS` proves exact
three-edge behavior by induction from reset-zero state with arbitrary input
and reset sequences, and `multiply-native-v4.log` passes all five complete
multiplier profiles. `decode-bounds-native-v2.log` passes three tests, including
30 legacy/candidate bounds cases, 16 execution-route cases, two consecutive
opposite-route programs and reserved-word/reset admission checks. Complete
new system replay, frozen regression and physical timing are still required.

Two initial test-fixture attempts are retained as failures, not qualification:
`exponent-native-v1.log` omitted the explicit startup reset and observed unknown
register state; `decode-bounds-native-v1.log` placed the DDR address in word 9
(immediate) instead of word 8, so its intended rejection-coverage assertion
failed. The corrected tests explicitly reset and use the published descriptor
layout; the coverage assertions remain enabled.

Fourth-candidate export is `digital-v5`, with frozen source inventory
`c7379355135a4b50b8c73ef816996b778adc79934daac79e62b5622270d9ef59`.
The completed `board-v4/SHA256SUMS` inventory hashes to
`59018638bdd1962781f74ece63be142d53d55b1f1ad4ccfa23289f8d0276200f`.
Its all-48-bit native multiplier mapping proof passes for all 60 replacements.
Yosys checks and all-1072-bit ingress equivalence pass for this exact bundle.
Full native regression, exact synthesis-branch replay, vendor XPM simulation
and synthesis are running on `.191` and its existing VM. The source and native
test binaries remain frozen during the
regression. No fourth-candidate timing result or board performance is available.

For the level-count comparison, keep the actual path budgets together:

| Reported path | Logic levels | Logic delay | Route delay | Data delay | Period | Slack |
|---|---:|---:|---:|---:|---:|---:|
| Accepted request/commit path, 120 MHz | 23 | 1.813 ns | 6.099 ns | 7.912 ns | 8.333 ns | +0.004 ns |
| Third-candidate descriptor validity, 240 MHz, initial route | 26 | 2.443 ns | 4.047 ns | 6.490 ns | 4.167 ns | -2.401 ns |

Here “logic levels” counts combinational primitive stages between registers,
not pipeline clock edges. The first path contains six CARRY4 and seventeen
LUT stages; the second contains twelve CARRY4 and fourteen LUT stages. Their
counts and delays cannot establish how the same function improved. Closure
requires every constrained path to fit its own clock budget, including net
delay, clock uncertainty and setup time; adding pipeline registers elsewhere
does not establish that. The fourth candidate must measure the exponent and
descriptor paths again, along with the remaining DSP and control boundaries.

# Four-way exact elementwise execution

## Decision and scope — 2026-12-01

The accepted baseline is `pblaze3-credit-flow-20261201-a1/candidate-run-v1`:
8.077595 tokens/s, 17,885,368.54 scheduler cycles/output at 150 MHz. Its
`core-detail` counters report 7.925547 ms of stream issue and 2.790400 ms of
store staging. These are overlapping with opcode counters, not extra costs.

Parsing the four actually measured position programs yields 900,640 independent
vector elements and 288,192 ordered reduction terms per output. Their sum
exactly predicts the measured stream-issue counter. All eligible vector elements
have four-word-aligned input/output spans and counts divisible by four. Array
second operands are aligned too. Broadcast scalars need not be aligned.

Candidate issue-time ceilings, before new control/drain overhead:

| Change | Removable time/output |
| --- | ---: |
| Four independent vector lanes | 4.503200 ms |
| Two independent vector lanes | 3.002133 ms |
| Eliminate post-commit store replay | 1.395200 ms |
| Adjacent normalization multiply fusion | 0.961707 ms |

Implement four lanes first. This alone does not predict 10 tokens/s: even the
ideal 4.5032 ms saving would leave about 119.30 ms of the baseline host time.
Measurements, not this ceiling, decide acceptance.

## Hardware/software contract

Partition each existing 32,768-word scratch copy into four 8,192-word banks.
Word address bits 1:0 select the bank. Bits 14:2 select the row. Keep the second
operand mirror with complementary row addresses. Total scratch capacity remains
128 KiB logical / 256 KiB physical. No extra full scratch copy is permitted.

An opt-in four-lane profile advances aligned vector descriptors by four words.
Each lane uses the existing FP32 multiply/add and explicit rounding boundaries.
No multiply-add contraction or reassociation is introduced. Ordered reductions,
matrix row contexts, DDR weight layout and SWG1 semantics remain unchanged.
Unaligned counts/addresses and scalar operations retain one-element execution.
Existing decoder bounds and alias checks remain authoritative. A broadcast scalar
must remain outside the destination span. Reset/unhealthy memory must inhibit
every bank write, including delayed vector retirement.

LunaFlux should expose and verify the aligned-vector planning opportunity at
preparation time, without rescanning descriptors in timed token execution.
Published descriptor bytes and legacy execution stay valid. Software must not
claim the fast hardware profile merely because a program is aligned.

## Acceptance gates

All compilation, simulations, profiling and Vivado run on `.191` or its VM.
Require exact scalar-vs-four-lane differential tests for arithmetic boundaries,
broadcast/immediate modes, aliases, tails, descriptor transitions, host access,
reset/fault inhibition and ordered reductions. Re-run emitted RTL replay, pinned
synthesis and applicable formal gates. Require resource and full setup/hold/CDC
closure before programming. Compare full Qwen3-0.6B under resident weights and
programs with reference checking outside timing. Check all 151,936 FP32 logits
for each measured output. Record actual cycles, host tokens/s and useful physical
weight bandwidth. Failed routes are evidence, never accepted images.

Initial program analysis: host
`/work/builds/pblaze3-credit-flow-20261201-a1/vector-store-profile-v1.json`.
Driver `scripts/pblaze3-vector-store-profile.mbtx`. The implementation and digital
results follow below. Physical qualification is still required for a new image.

## Implemented digital candidate

The opt-in export profile is
`fused-swiglu-reduce2-e142-prefetch-ports-credit20-vector4`. Scratch banking lives
in `designs/qwen_layer/scratch_banks.mbt`. Each bank retains canonical synchronous
ReadOld/HoldLast semantics and one explicit write port. The selected scalar read's
bank tag holds when its memory read is disabled. Four independent instances use
the existing FP32 arithmetic generators. Reductions and SWG1 keep their original
paths. Legacy profiles default to one lane.

LunaFlux retains preparation-time `VectorIssuePlan` counts through program
concatenation and emits them in the diagnostic manifest. Five prepared positions'
program/constant bytes match the accepted baseline exactly. Preparation predicts
900640 to 225160 independent vector issue edges per output.

The canonical simulator comparison passes arithmetic boundary values including
NaNs, infinities, subnormals and signed zero, binary/broadcast/immediate paths,
in-place writes, partial-overlap scalar copy, unaligned/tail fallback, dependent
descriptors, ordered reductions and reset cancellation. The emitted RTL suite
also observes exactly 16 issue edges for 64 aligned elements, 65 for a 65-element
tail, and 64 for an unaligned 64-element span. All output words and high-address
canaries pass. The full ordered matrix replay and pinned Yosys checks pass.
The completed native phases pass all 1478 LunaChip and 5558 LunaFlux tests,
including `moon info`, formatting and warning-denied native checks/tests. Frozen
functional-source inventories match both regressions. Vivado Xsim passes both
the four-lane focused cases and the E142 matrix replay at 150/300 MHz. The digital
receipt retains the unchanged bridge/formal and ordered-arithmetic proof chain.
Physical qualification and complete board inference also pass, as recorded below.

The accelerator-only Vivado synthesis report (not whole-card routed utilization)
changes LUTs 92048→95511, registers 133499→135261, and DSPs 132→138. BRAM remains
367 RAMB36 plus one RAMB18, or 367.5 tiles. Thus the additional lanes cost 3463
LUTs, 1762 registers and six DSPs without increasing scratch BRAM usage. Whole-card
placement, routing and timing results are recorded separately below.

## Physical qualification record

`route-v1` completed routing at 150 MHz scheduler / 300 MHz array / 200 MHz MIG
with setup +0.036 ns and hold +0.015 ns. Whole-card utilization is 134574 LUT,
190163 FF, 391 RAMB36 plus 3 RAMB18 (392.5 tiles), and 138 DSP. The tightest
setup path is the PCIe hard block to RX BRAM, not the new vector lanes.

The first acceptance attempt correctly stopped at the complete transport-reset
fanout check: Vivado had added one `user_reset_int_reg_replica`, in addition to
the already supported output-reset replicas. Its failure log remains immutable.
The fully routed checkpoint SHA-256 is
`763ebc97129fe350c5c150e504800d11dbcf9201f88103f49b3771b4457b3987`.

`scripts/pblaze3-vector4-reset-proof.mbtx` generates a read-only supplemental
check for that exact checkpoint and the one observed internal-reset replica.
It requires matching FDPE primitive, exact `CRITICAL_CELL_OPT` replication
provenance on original and copy, INIT and
inversion properties, and identical C/CE/D/PRE nets. The original complete
fanout and release-chain checks remain active. It changes no netlist, route,
clock or exception. The supplemental check is hash-bound to the image and must
pass again in the independently reopened audit before programming. The first
supplemental attempt (`reset-qualified-v1`) stopped because its inherited helper
only admitted `FANOUT_OPT`. This failed evidence is retained too. The narrowed
`CRITICAL_CELL_OPT` check in `reset-proof-input-v3` passes with one internal copy,
and all original release-chain, complete-fanout and timing checks still pass.

Accepted image: `.191:/work/builds/pblaze3-vector-store-20261201-a1-reset-qualified-v2`.
Independent audit: the same prefix with `-audit-v2`. It reopens the final DCP,
passes setup +0.036 ns / hold +0.015 ns, reset equivalence, monitor-clock and
timed synchronizer/CDC checks. Full route, DRC, timing coverage, bus skew and
pulse-width gates pass. Bitgen reports zero critical warnings/errors.

- Bitstream SHA-256: `c2aa36e8d184159893ea3e5736447269cbbf8317a6a6aca9d0e9e3cba5bcd74c`.
- Accepted DCP SHA-256: `08896517ef81725d3d417123ec9b79b11072ae2558402bfd0a9d22868c1a29e5`.
- Frequency receipt SHA-256: `bf28d84cf5e021a6d8db52503241855f8c3d9cb44210327d1dca50b3a189a0b3`.

The first programming invocation stopped before touching the FPGA because a
copied replay receipt used a different absolute directory. Restoring its original
recorded path resolved the strict identity check without changing the receipt.
`program-v3` then programmed at 30 MHz JTAG with DONE=1, CRC=0. PCIe re-enumerated
at 5 GT/s x8 with XDMA. The existing JTAG debug-hub discovery warning remains.
This campaign does not claim a new ILA waveform qualification.

## Complete Qwen3-0.6B board result

Six measured trials produce four outputs each from `Hello` (token 9707). The
first output includes one-token prefill. The same 150/300/200 MHz clocks,
lossless E142 weights, 16 contexts × 256 columns and 1 KiB weight bursts apply.
Model/programs remain resident, one FPGA START executes each output, and both
warm invocations report zero uploaded weight bytes. Cold loading and all
reference comparisons are outside generation timing. Every one of the 24 full
151936-entry FP32 logits arrays matches the accepted reference byte-for-byte.

| Metric per output | Credit20 baseline | Four vector lanes |
| --- | ---: | ---: |
| Host tokens/s | 8.077595 | **8.371356** |
| Host time, ms | 123.799228 | **119.454968** |
| FPGA cycles at 150 MHz | 17885368.542 | **17209816.875** |
| FPGA time, ms | 119.235790 | **114.732113** |
| Stream issue including ordered reductions, ms | 7.925547 | **3.422347** |
| Store staging, ms | 2.790400 | 2.790400 |
| Other-core partition, ms | 14.233580 | **9.730380** |
| Matrix phase, ms | 96.970090 | 96.970493 |
| Exclusive weight wait, ms | 30.645014 | 30.645476 |
| Matrix physical-weight bandwidth, GB/s | 10.755612 | 10.755567 |
| Matrix weight bandwidth / 12.8 GB/s MIG peak | 84.028220% | 84.027870% |
| Whole-output physical-weight bandwidth, GB/s | 8.424711 | **8.731095** |
| Whole-output weight bandwidth / MIG peak | 65.818052% | **68.211680%** |

The measured stream-issue saving is **exactly 4.5032 ms**, or 675480 scheduler
cycles/output, matching the LunaFlux preparation plan. The unchanged ordered
reduction terms contribute 1.921280 ms to that counter. Independent vector
issue falls from 6.004267 to 1.501067 ms. All other first-eleven detail-counter
partitions are unchanged, including store commit staging and drain latency.
Total FPGA time improves by 4.503678 ms. The extra 0.000478 ms is outside stream
issue and is not attributed to arithmetic. Host overhead increases 0.159417 ms
in this sample, leaving a 4.344261 ms host saving and **3.636735% throughput gain**.

This reaches **8.371 tokens/s, not 10**. The measured workload still needs
19.454968 ms/output removed to reach 100 ms/output. The remaining independent
vector issue is only 1.501067 ms, so widening it alone cannot close this gap.
Store staging's committed-observer second pass remains a 1.3952 ms candidate,
with DDR write-response fault semantics to preserve. Matrix/transfer overlap
and host scheduling remain necessary targets alongside further fusion. Even
an ideal uninterrupted MIG payload with every other measured cost fixed would
give 9.618463 tokens/s. This is a conditional analysis, not a hardware ceiling.

Evidence root: `.191:/work/builds/pblaze3-vector-store-20261201-a1`.
`candidate-run-v1/performance.json` retains all logits hashes, six trial rates and
per-position cycles. `comparison.json` reconciles the core/loader partition.
`candidate-detail-v1.json` and `measured-vector4-v1.json` reconcile measured issue
counts with the preparation plan. `candidate-bound-v1.json` records the explicit
fixed-rest assumptions. Compact local copies are under
`artifacts/pblaze3-vector-store-20261201-a1/`. Large images, model data and build
caches stay on `.191`/its VM.

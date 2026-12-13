# E142 matrix issue clock experiment

2026-12-01. Single agent; all builds, simulation, implementation and board work
run on `.191` or its existing VM. The accepted starting point is the early
weight-bank reuse image from `PBLAZE3_CONTEXT16_PREFETCH.md`: 120 MHz scheduler,
300 MHz ordered array, 200 MHz MIG, sixteen contexts, 256-column stripes,
lossless E142 weights and unchanged ordered BF16/FP32 arithmetic.

Measured baseline: 7.722487880 tokens/s, 129.491948 ms host time/output,
14913149.75 FPGA cycles (124.276248 ms), 15.812323 ms exclusive weight wait,
10.591741 GB/s useful matrix weight bandwidth (82.747977% of 12.8 GB/s).
The complete 24-output reference is retained unchanged.

Matrix issue occupies 77.730764 ms, but 9312256 accepted issue edges already
require 77.602133 ms at 120 MHz. Only 0.128631 ms is command-credit waiting.
Removing those bubbles alone cannot materially approach 10 tokens/s. Compare
a higher scheduler clock with wider/multiple issue and faster matrix-only
dispatch before choosing an implementation. The array bridge's eighteen-phase
ring permits one packet on an eligible MAC edge; the scalar reduction's II=2
must not be mistaken for a two-edge matrix array initiation interval.

All candidates retain exact per-row FP32 rounding and accumulation order.
Physical bytes remain 1042972672/output, whose ideal MIG payload floor is
81.482240 ms. Higher issue rate is not a proportional model-speed prediction:
weight wait can grow while shorter compute consumes a bank sooner. Report
actual frequency, counters, host time and both matrix/wall bandwidth scopes.

First inspect the exact accepted routed checkpoint and existing higher-clock
experiments. Do not rerun an already completed build or call a relaxed timing
estimate a passing image. Require all clock/reset/CDC, full-route, setup/hold,
native and numerical gates before programming. Board validation retains the
Hello/four-output/six-trial workload, resident weights/programs, one start per
token and full 151936-entry logits comparison outside timing.

Working evidence: `/work/builds/pblaze3-issue-clock-20261201-a1`.
Result of this clock experiment: **150/300/200 MHz is timing-qualified: measured
8.066758748 tokens/s, +4.458% versus the requested 7.722487880 baseline, and
+3.848% versus this session's 7.767866300 control.** All 24 complete
151936-entry FP32 logits vectors match the accepted reference bit for bit.
The 10 tokens/s target is not reached. The detailed comparison and the newly
exposed command-credit limitation are recorded at the end of this document.
The subsequent [command-credit campaign](PBLAZE3_COMMAND_CREDIT.md) retains
the same clocks and now owns the board image/resident model. Its 8.077595
tokens/s result shows that most removed FIFO waiting moves into weight-bank
waiting; complete FPGA time improves by only 0.608046 ms against its fresh
150 MHz control. That record is the current deployment status.

Earlier attempt: the clock-only 200 MHz candidate failed its first complete route
(setup WNS -3.141 ns, hold +0.015 ns, 39582 failing setup endpoints).
Complete Verilator clock-ratio replay, pinned Yosys checks, vendor XPM replay
and the complete native phases passed for this unchanged-functional-RTL
candidate (LunaChip 1476/1476; LunaFlux 5554/5554). At that point no new clock
or physical performance result was accepted. These receipts do not qualify later
functional pipeline changes.
The first routed checkpoint and timing report are retained. Its subsequently
started post-route physical optimization was stopped after inspecting that
result, to prioritize the structural pipeline candidate; no accepted DCP,
bitstream or programming approval is claimed for the clock-only image.

## Choice of implementation

The accepted image's matrix interval is 98.470370 ms, with 25.805877 ms of
nonmatrix FPGA work and a measured 5.215700 ms host/start-to-done gap. The
array can accept a packet on each eligible MAC edge: sixteen contexts across
an eighteen-edge recurrence permit 266.667 million packets/s for a full group
at 300 MHz. Smaller groups have a lower recurrence limit. Scalar reduction
II=2 does not halve this matrix packet capacity.

An E142 packet represents 128 decoded bytes and 112 physical DDR bytes.
The ideal 12.8 GB/s MIG supplies 114.286 million decoded packets/s. Therefore
the current 120 MHz issue port already exceeds the continuous DDR feed rate;
the task is also about overlapping finite bursts/banks and shortening work
outside matrix issue. Raising only matrix dispatch, including dual issue,
does not accelerate the latter.

The first candidate requests **200/300/200 MHz scheduler/array/MIG**, retaining
the byte-identical core, controller and bridge RTL and canonical IR. It
changes wrapper clock metadata, MMCM configuration and matching clock guards.
It adds no arithmetic edge and retains scalar II=2. Unlike matrix-only wider
issue, this also targets nonmatrix scheduler work. It is a first experiment,
not a declaration that 200 MHz closes timing or reaches 10 tokens/s.

`capacity-v1.json` records these optimistic scenarios. They assume ideal
matrix overlap, no matrix transition overhead, linearly scaling nonmatrix
FPGA time, and unchanged measured host gap:

| Scheduler | Accepted issue floor | Optimistic total | Optimistic rate |
| --- | ---: | ---: | ---: |
| 120 MHz | 77.602 ms | 112.504 ms | 8.889 tokens/s |
| 150 MHz | 62.082 ms | 107.343 ms | 9.316 tokens/s |
| 200 MHz | 46.561 ms | 102.181 ms | 9.787 tokens/s |
| 240 MHz | 38.801 ms | 99.601 ms | 10.040 tokens/s |

These are conditional estimates, **not architectural upper limits or board
results**. Fixed-clock memory latency, refresh, small groups and finite buffers
make results worse; reducing host overhead or changing other work invalidates
the fixed-overhead assumptions. The cycle-paced synthetic DDR testbench is
used only for functional/CDC replay, never for these performance predictions.

## Measured physical path and proposed repair

The exact accepted checkpoint was reopened read-only. Its scheduler group
has +0.030 ns slack at 120 MHz. The worst path runs from `core_i/lc_n112_reg`
to a weight-buffer BRAM address, with 260 sinks: 8.254 ns data delay, of which
7.995 ns (96.862%) is routing, with zero intermediate logic levels. Other
near-critical paths include weight addresses, ingress reset/control and one
17-level scalar path. The array group has +0.046 ns slack at 300 MHz.

The new physical recipe performs ordinary placement from fresh synthesis,
retains the qualified interface floorplan and DDR carry remapping, and requests
vendor physical replication for actual high-fanout FDRE-to-BRAM address nets
and failing accelerator control drivers. It does not add pipeline edges or
weaken clock/reset/CDC, full-route, setup/hold, pulse-width or DRC gates.
Before/after path reports and the exact selected nets are retained. A fresh
independent reopen audit and exact-clock functional receipt are required
before programming. The inherited stale `board.json` scalar-II metadata is
corrected from the checked E142 job; the accepted baseline stays immutable.

## Same-session control

Before changing the image, two warm commands reused the existing resident
weights/programs on `.191`. Six trials, 24 generated outputs and all complete
151936-entry logits vectors passed against the retained reference. Weight
uploads during these warm runs were zero. The repeat measured **7.767866300
tokens/s**, 128.735480 ms host time, 14913135.75 FPGA cycles (124.276131 ms),
15.812274 ms exclusive weight wait and 82.748013% useful matrix weight
bandwidth. Against the requested 7.722487880 baseline, FPGA time differs by
only 0.000117 ms; the host rate differs by about 0.59%. Keep both controls
when reporting the eventual candidate, rather than attributing this host
variation to a hardware change.

The 200 MHz optimized checkpoint is
`362f3c4b80473018ec8cf43d597a55b54fba9e0b569dce474244364b5cd4e793`;
source inventory `218d3ee9a3e4251e191184563216233185d7cc3cd2b46a96aeb74917c5b09610`.
Preplacement resources are 137427 LUT, 177128 FF, 391 RAMB36 plus 3 RAMB18,
and 132 DSP. These counts are not the final routed utilization.

## Memory-port pipeline follow-up

The 200 MHz post-placement physical optimization exposed another long path:
bridge return selection to a weight-buffer BRAM write port, 7.602 ns data
delay, of which 7.121 ns (93.673%) is routing. A return-selection LUT drives
1044 sinks. The earlier direct BRAM-address finding is not the only limit;
the clock-only candidate subsequently failed its first route and is rejected.

The next candidate enables the existing descriptor/weight-memory cuts with
the new `fused-swiglu-reduce2-e142-prefetch-ports` export. It registers weight
rotation and complete bank write commands (two stages), drains the final
write before bank readiness, and pipelines bank output/read commands and
result selection. Descriptor geometry, admission, program reads and indirect
pointer checks use their existing explicit pipeline options. The scalar
multiply/rounding profile remains five edges and ordered FP32 reduction II=2;
the matrix issue interval remains one packet per edge. In the first memory-only
assembly, controller, DDR bridge, ordered lane/array and clock bridge remain
byte-identical to the clock-only candidate. This is not the old four-edge scalar
`pipe240` profile.

The added latency and ownership transitions require fresh full RTL replay,
vendor XPM replay, native phase checks and physical timing gates. The native
reduction comparison includes the combined short-feedback/memory-pipeline
configuration and checks its fixed descriptor overhead separately from the
length-dependent recurrence; the early bank-reuse test includes these same
memory options and short feedback. No repeated weight reads or packing changes
are introduced. All failed attempts and the previous accepted image remain
retained.

The memory-pipeline assembly `board-memory200-v1` is rejected: it retained
the old generated wrapper's canonical pin IDs after replacing the core.
Verilator and vendor elaboration caught the mismatch; the associated Vivado
job was stopped before synthesis. `board-memory200-v2` uses the newly emitted
wrapper and applies only the established PCIe base and clock annotations.
Its complete Verilator replay and pinned Yosys checks pass. The 13 matrix
shapes, full Q vector, SWG1 fault/reset cases, exact physical weight bytes and
15 II=2 reduction pairs all pass. Native and vendor checks and complete
physical implementation still need to finish before board programming.

A per-module diagnostic of the clock-only refined checkpoint also found a
7.581 ns controller CSR return path (12 LUT levels, 6.743 ns routing), and a
controller-to-bridge request path with -2.973 ns estimated slack. These are
independent of weight-memory cuts. The next `digital-memory200-v2` /
`board-memory200-v3` composition additionally enables the existing controller
command/admission, core-response, CSR-read, memory-request, statistics and
argmax pipelines. DDR bridge and ordered arithmetic remain unchanged. The
memory-only native phase was superseded after 16 minutes, without being
claimed as passing; the complete native phase restarts against the final
composition. `board-memory200-v2` optimization and vendor replay remain useful
retained diagnostic evidence, not qualification for the changed controller.

## LunaFlux cycle accounting

The old resident client assumed `elapsed = core + loader + segments` for every
image. That equality only describes the direct-launch controller. The registered
launch plus statistics controller adds one launch edge per segment and one final
statistics-drain edge: `elapsed = core + loader + 2 * segments + 1`.
The controller's existing two-segment regression checks these edges explicitly.
The DDR/core-return pipeline changes execution latency, which remains inside
the core counter; it does not justify subtracting time from the elapsed counter.

LunaFlux's device-owned launch state now recognizes these two exact contracts
from the first completed qualification/warm-up launch and requires the same
contract for the connection's later launches. Unknown overhead, wrong segment
count, counter underflow/overflow and a changed contract fail the run. Benchmark
metadata records the detected contract. Raw hardware elapsed cycles remain
unchanged, and no extra device transaction is added to the timed path. Dedicated
counter-boundary and loopback transport tests cover both profiles. Their final
native phase and the new image's physical checks are required before a new
performance claim.

## Two-edge feedback critical path

The complete native phase for the controller/memory composition passed 1476/1476
tests before further edits (`chip-phase-memory-v2`, source freeze receipt retained).
Its 200 MHz placed checkpoint still has -3.226 ns scheduler slack: reduction
operand register `lc_n9672[3]` to first-stage exponent `lc_n9857[8]`, 8.194 ns
data delay, 29 logic levels (12 CARRY4, 17 LUT), 5.865 ns routing. This is a
placed estimate, not a routed timing result. It demonstrates that interface
cuts alone do not close the two-edge accumulator at 200 MHz.
Post-placement physical optimization improved the same first-stage endpoint to
-2.190 ns (7.158 ns data delay, 24 levels), still failing. Its `placed.dcp`,
`refined.dcp` and path reports are retained; the superseded v3 process was stopped
before completing route so resources could serve the adder repair. It has no
accepted checkpoint or bitstream and was not programmed.

The next bounded-adder implementation computes both sticky alignments in
parallel with magnitude comparison, then selects the smaller operand. This
existing exact alignment construction had previously been enabled only with
an additional alignment register; it now also serves the two-edge feedback
configuration without adding that register. Sign difference is calculated
directly from the input signs. A precomputed `exponent + 1` is selected by the
late significand carry, avoiding a serial exponent increment after the large
add/subtract. Arithmetic order, rounding points, feedback II=2 and array RTL
remain unchanged; all numerical and timing gates must be rerun for this source.

The same v3 refined checkpoint has an independent controller-to-DDR-bridge
request path: 6.985 ns, 25 levels, -2.045 ns slack. The following composition
also enables the already implemented compact/parallel request-bound calculation
and stream-header capture. These add no authorization edge and must match a
retained exact-bridge formal/replay receipt or receive fresh proofs. The adder-only
native phase is superseded after its targeted four-test pass and complete RTL
replay; its unfinished full native phase is not called passing. A scratch-BRAM
to store-fill capture path also measures 6.938 ns with zero intermediate logic.
The actual v3 RTL maps controller `lc_n98` to registered `c_store_word`, not a
CSR value: the physical net name alone was misleading. Its 5.138 ns routing
crosses from RAMB36_X4Y63 to SLICE_X55Y41 with 21 sinks. Check placement and
replication of this first write-payload capture in the final implementation;
additional FP32 feedback edges would not address this path.

The compact production bridge differs from the older pipeline-240 receipt.
Fresh fixtures match its canonical RTL byte for byte; production RTL is
substituted only after that identity check, preserving every property and
stimulus. The new campaign reruns all73-bit extent equivalence, all68-bit
request equivalence, exact-bridge BMC40, deliberately failing counterexamples,
and full timestamp/output replay. An initial invocation used an incompatible
Moon test argument combination; its failed logs and successfully generated
fixtures remain in `compact-proof-v1`, with the corrected proof run in
`compact-proof-v2`. These are digital qualifications, not timing or speed claims.

`compact-proof-v2` passed all gates, including the 40-step production-RTL BMC
(1154 seconds), negative trace at step 9, complete bridge replay and both
unconstrained combinational equivalence proofs. Actual bridge SHA-256 is
`ee2a89332a67841e6b202e667b6f03fb283a087d58ee159b8664adaf7aa7c7fb`.
Assembly/synthesis may run concurrently with proof; the complete digital gate
requires the exact compact-bridge qualification before programming.

`board-memory200-v5` was not built: its explanatory scope text incorrectly
implied the compact receipt was already embedded. The corrected assembly is
`board-memory200-v6`, inventory
`5bb22351f1d62b7ae06bb901fa4998bdf68e3ad9182fce23d9a8bfae53ef9511`.
Its complete Verilator replay (all 13 matrix shapes, complete ordered output,
SWG1 transitions/fault/reset and fifteen II2 reduction pairs) and pinned Yosys
checks pass. The v4 adder-only optimized checkpoint is retained with SHA-256
`faea245dd1e335dcafea7e05f4b872947e33b0d16b97e43eb85b0b167542edfc`;
it supplies qualified IP cache entries to v6, and is not routed or programmed.
The LunaFlux complete phase (`flux-phase-memory-v2`) passes 5557/5557 tests,
including the three new counter-contract and loopback tests; the tested
functional source matches `source-memory-v5` (freeze receipt retained).
Optional unrelated real-media asset tests report their existing skips.
The v6 vendor XPM replay passes the scalar/fused tests, in-flight reset and all
five E142 matrix shapes through 2048 rows with 2500/1667 ps half-periods
(200 MHz / approximately 299.940 MHz simulation clocks). Physical clock
guards independently require 200/300 MHz. The optimized v6 DCP is
`c8884a5292c1d8740da1e0223c5dceb990c44c13d0895c640a4889d3f637323a`;
layout/routing is now running from that checkpoint. The final LunaChip native
phase (`chip-phase-memory-v4`) passes 1476/1476 tests, including early bank
reuse, the combined memory/II2 profile and descriptor/program/pointer checks.
Its final source matches `source-memory-v5`, with a retained freeze receipt.
Physical timing and board inference remain pending. No new tokens/s result
is claimed.

## Multiply packing follow-up

The v6 placed checkpoint moves the longest scheduler path to normalized scalar
FP32 product packing: 6.503 ns data delay, 20 logic levels and -1.589 ns slack.
Its post-placement physical optimization still reports -1.383 ns scheduler
slack (6.329 ns, 20 levels, 69.490% routing). The refined checkpoint and reports
are retained. The superseded process was stopped during initial routing after
writing `refined.dcp`; there is no accepted v6 routed checkpoint or bitstream.
The v6 digital receipt passes, but does not authorize programming this failed
physical candidate.

The v7 composition enables the existing lookahead multiply rounding and
parallel product normalization-distance calculation in the memory-port profile.
These changes shorten combinational dependencies without inserting the old
extra rounding register: scalar multiply remains five edges, scalar execute
phase six, reduction retirement edge seven and ordered reduction II=2. The
ordered array, lanes, clock FIFO, controller and exact compact bridge remain
unchanged from v6; only scheduler arithmetic and its descriptive metadata change.

`multiply-proof-v1` passes all39-input-bit rounding equivalence and
all59-input-bit normalization-distance equivalence. The native targeted run
passes four tests, including 10003 product pairs in each packing configuration
and the combined memory-port/short-feedback reduction regression. The complete
digital receipt now requires these exact retained proof inputs whenever this
profile enables lookahead packing. Fresh complete native, Verilator, vendor XPM
and physical checks are running for v7. The validated LunaFlux counter contract
and unchanged compact-bridge proof are reused only after source/RTL identity
checks. No new board performance or 200 MHz timing success is claimed.

The same v7 functional RTL is also assembled as `board-memory150-v7` for a
150/300/200 MHz fallback. Its core/controller/bridge identities are unchanged;
clock metadata and the MMCM configuration differ. Both implementation runs use
the completed v6 IP cache, with no new local cache. A fallback is not accepted
by relaxing the 200 MHz constraints: it needs its own full physical audit and
150/300 MHz functional replay before any board comparison.

The v7 200 MHz optimized checkpoint is
`f72b2df11c68c42cc597498a5080734e6853fe8558406c2a3a79b335d8eebd1e`,
with source inventory
`dbe6c14d4efc4444fe6f8739fe9f36a09a75eaabdcbb7c6553ff0d0e5e1ec52d`.
Preplacement resources are 136774 LUT, 187939 FF, 391 RAMB36 plus 3 RAMB18,
and 132 DSP. Its complete Verilator replay, pinned Yosys checks, unchanged
array/clock-FIFO identity and 200/300 MHz vendor XPM replay all pass. The vendor
run checks five complete matrix shapes through 2048 rows, scalar/fused work
and in-flight reset. These results still require the final native regression
and physical gates; they are not a 200 MHz timing or performance claim.

The v7 complete LunaChip native phase (`chip-phase-memory-v5`) now passes
1476/1476 tests; its functional source matches `source-memory-v6`. The unchanged
LunaFlux source also matches that snapshot and its retained 5557/5557 regression.
`digital-receipt-memory200-v7` passes, including both new multiply equivalence
proofs. The 150 MHz optimized DCP is
`6d404eb16a427b5c43a815ed0df16114526a4eaa7acb9eb2cb6896105ab0da9d`,
inventory `577628839ef5364491eeeb37157f85ff99b9281ea2956bdd14f95d7b5b91e6ff`.
Both physical implementations are running. The 150 MHz clock-ratio simulations
remain separate required gates; no native regression is repeated for unchanged
functional source.

The v7 200 MHz placed checkpoint still fails: worst scheduler slack is
-2.018 ns from `core_i/lc_n10680[21]` to `core_i/lc_n65[14]`. Checking the emitted
RTL identifies the source as the registered 27-bit reduction significand and
the destination as `out`, not the accumulator register. The path includes
bounded normalization, rounding and the final reduction-output selection:
6.843 ns, 16 levels, 1.311 ns logic and 5.532 ns routing (80.842%). Scalar
multiply packing is no longer the worst reported path. Controller and bridge
worst placed paths are respectively -1.654 ns (6.338 ns, 89.334% routing) and
-1.159 ns (6.169 ns, 89.528% routing). These are placed diagnostics, not routed
acceptance. The 200 MHz physical optimization and independent 150 MHz layout
continue without changing the frozen functional source or reduction II.

Post-placement optimization improves v7 200 MHz scheduler WNS to -1.254 ns,
still failing. Its refined worst path is another bounded-adder normalization
path, from 27-bit `lc_n6237[23]` to the synchronous-reset pin of the nine-bit
normalized exponent register `lc_n6301[5]`: 5.772 ns data delay, ten levels,
81.757% routing. The complete `refined.dcp` and reports are retained; the run
was stopped at route initialization to prioritize the independent 150 MHz
candidate, whose placed WNS is -0.212 ns. No completed routed timing result,
accepted bitstream or board speed is claimed for 200 MHz. The 150 MHz complete
Verilator replay also passes; its vendor replay and full physical route remain
required before programming.

The 150 MHz vendor XPM replay and complete digital receipt now pass. After
physical optimization its estimated setup WNS is +0.014 ns globally and
+0.023 ns in the scheduler group, while hold still requires routing repair.
Full routing remains the acceptance gate. The additional command pipeline
tail stays in matrix state21 (drain), and final result-port priming stays in
state22 (advance); both are included by the existing matrix cycle partition
and therefore in the useful-weight bandwidth denominator. No new latency is
subtracted from raw FPGA elapsed time.

The complete 150 MHz route has scheduler setup slack +0.024 ns, global hold
+0.013 ns, no hold or pulse-width failures and no unrouted nets. One global
setup endpoint still fails by 0.025 ns: PCIe hard-block data to the TX BRAM
`DIBDI[16]`, a zero-intermediate-logic path with 1.404 ns data delay
(0.513 ns primitive delay, 0.891 ns routing). The ordinary post-route physical
optimization leaves this unchanged. The retained `routed-candidate.dcp` SHA is
`0cfe33d13e7eb0baa8880e8cd2d896196342382050ab52402927a441b2035e2c`.
The repair experiment targets only that data sink, checking its actual driver,
clock exclusion and setup/hold before routing. It retains every full-design
acceptance gate and does not rerun synthesis or alter the frozen RTL.

The old audit template assumed the previous image's nine enable-LUT ECO clones.
Fresh memory-port synthesis contains no such ECO. The memory-profile audit now
explicitly rejects those clone cells/claims and records the reopened no-ECO
identity; programming requires that receipt. Clock, route, setup/hold, reset,
monitor CDC and complete digital qualification gates remain mandatory.

The first single-sink minimum-delay route (`pcie-repair150-v1`) passes global
setup at +0.024 ns but fails hold at the repaired sink by 0.028 ns; it is
rejected and retained. The sink's fast-corner route delay fell from 0.451 ns
to 0.291 ns. `pcie-repair150-v2` uses Vivado's `-auto_delay` pin router to
consider both setup and hold constraints, starting from the same retained
input checkpoint. No XDC constraint or clock period is changed. Repeated
pre-repair reset inspection is omitted because the exact checkpoint SHA is
pinned; full post-repair reset, clock and timing acceptance remains required.

The second repair closes full routed timing: setup +0.024 ns and hold
+0.013 ns, with complete routing, zero untimed internal endpoints, passing
bus skew and no error/critical-warning DRC. Bitstream generation completes
without errors or critical warnings. Final resources are 131201 LUT,
188416 FF, 391 RAMB36 plus 3 RAMB18, and 132 DSP. The accepted DCP SHA is
`935b2210a4cdc6b5ec5ac4300f0baa995ff374c25aef896b8858e0607f745f27`;
the bitstream SHA is
`69a0e926553784b24697e42a32ef03a1221af84c801131caeb64d5fb5ccda690`.
Both remain in `/work/builds/pblaze3-issue-clock-20261201-a1-pcie-repair150-v2`.
Independent reopened physical audit and complete board comparison follow;
timing closure alone is not a performance result.

## Complete board comparison

The independent reopened audit `...-audit-memory150-v8` passes, including
setup/hold, exact clocks, transport reset, monitor CDC and absence of the old
enable ECO. The first programming preflight rejected a receipt copied to a
different absolute directory; its bytes were unchanged. Copying it to its
recorded path resolved that provenance failure without modifying the receipt
or weakening the check. `program-memory150-v9.console.log` records successful
30 MHz JTAG programming, DONE=1 and CRC error=0. PCIe `0000:b3:00.0` and XDMA
returned normally. Only the volatile FPGA configuration was programmed.

`board-run150-v1` records one PCIe cold load followed by two independent warm
commands, each with three trials of four generated tokens. All 24 full logits
vectors match the same reference outside timing. Timed weight uploads are
zero; weights/programs stay in DDR and each token has one start. The workload,
prompt, output count, polling policy and reference are unchanged. The
four positions' mean FPGA times differ; the table reports the 24-output mean.

| Metric per output | Requested 120 MHz baseline | Accepted 150 MHz |
| --- | ---: | ---: |
| End-to-end tokens/s | 7.722488 | 8.066759 |
| Host start-to-result | 129.491948 ms | 123.965527 ms |
| Raw FPGA elapsed cycles | 14913149.75 | 17976524.17 |
| FPGA elapsed time at actual clock | 124.276248 ms | 119.843494 ms |
| Matrix issue state | 77.730764 ms | 69.969736 ms |
| Accepted-issue edge time | 77.602133 ms | 62.081707 ms |
| Remaining issue-state credit wait | 0.128631 ms | 7.888029 ms |
| Exclusive weight-bank wait | 15.812323 ms | 23.528910 ms |
| Complete matrix interval | 98.470370 ms | 97.577556 ms |
| Useful matrix weight bandwidth | 10.591741 GB/s | 10.688653 GB/s |
| Matrix weight bandwidth / MIG peak | 82.747977% | 83.505104% |
| Weight bandwidth over host wall time / MIG peak | 62.924561% | 65.729757% |

Raw cycle count increases because the scheduler clock changes and more edges
wait for credit/memory. Actual FPGA time improves by 4.432753 ms. Host time
improves by 5.526421 ms against the requested baseline; the concurrent-session
120 MHz control gives a more conservative +3.847806% throughput improvement.
The six 150 MHz trial rates range from 8.046773 to 8.108765 tokens/s.

The ideal issue-edge reduction is 15.520427 ms, but extra command-credit
waiting consumes 7.759398 ms of it. Weight wait increases another 7.716586 ms;
with row-write and drain improvements, the whole matrix interval improves
only 0.892814 ms. Nonmatrix FPGA work improves from 25.806 to 22.266 ms.
The old optimistic 150 MHz scenario's assumed ideal overlap and unrestricted
issue delivery are therefore not observed. It must not be quoted as a
measured rate or an architectural limit.

`shapes.json` decodes the actual resident descriptors: each output executes
65 matrices of 4096x1024, 28 of 1024x2048, 56 of 3072x1024, 28 of 1024x3072,
and one of 384x1024. Exactly 9306112 packets use sixteen row contexts and 6144
use two. The extra credit wait is not explained by an old eight-context
compiler cap. In healthy state20, the RTL issues only when `mac_credit` is
asserted; the one-issue-per-weight-packet correspondence is checked by the
complete program/replay accounting. Thus issue minus packet count identifies
the aggregate credit stall. There is no separate on-board count yet for
command FIFO near-full, empty-at-ring-phase, or phase mismatch: attributing
their individual shares would be speculation. The theoretical sixteen-of-
eighteen array capacity is not the achieved FIFO/phase delivery throughput.

The next focused experiment should split those MAC-domain conditions and
evaluate command lookahead/credit reserve together with DDR prefetch. Merely
widening the issue port or assuming another clock increase removes these
waits is unsupported. Saved issue wait may become bank wait, so accept an
optimization only on full-model elapsed time and complete logits, not one
counter alone. The remaining host-time gap to 10 tokens/s is 23.965527 ms.

Machine-readable results: `board-run150-v1/performance.json`, `result.json`,
`requested-comparison.json`, `same-session-comparison.json` and `shapes.json`
under the campaign directory. Source-native gates remain LunaChip 1476/1476
and LunaFlux 5557/5557; subsequent changes are documentation/automation only.

The Mac ran out of writable disk space during evidence transport. Complete
results and the original 555-file board run remain on `.191`. Every one of
523 partially copied local files was uploaded and byte-compared against its
retained original; both checksum inventories were verified, and a checksum
transport comparison found no differences. Only this task's incomplete local
`board-run150-v1/{cold,warm1,warm2}` copies were removed. Exact paths and
recovery locations are recorded in `partial-copy-byte-comparison.json` beside
the campaign evidence. Small local result/comparison JSON files remain; no
local build or unrelated-file cleanup was performed.

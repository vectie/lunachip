# E142 command-credit delivery investigation

2026-12-01. Single agent. All validation and FPGA implementation run on
`192.168.2.191` or its existing build VM; the Mac is for editing/reading only
and small-file transport. Do not copy large run archives back to the Mac.

## Verified board result

The command FIFO threshold 16→20 change is digitally and physically
qualified and retained on the board. It removes most command-credit waiting
but gives only a small total improvement: **8.077595 tokens/s** versus the
same-session **8.063569** control. **10 tokens/s is not reached.**

| Per output | Accepted150 control | Credit20 candidate |
|---|---:|---:|
| Real tokens/s | 8.063569 | 8.077595 |
| Host time, ms | 124.014559 | 123.799228 |
| FPGA start-to-DONE cycles | 17,976,575.375 | 17,885,368.542 |
| FPGA time at 150 MHz, ms | 119.843836 | 119.235790 |
| Matrix phase, ms | 97.577658 | 96.970090 |
| Command-credit wait, ms | 7.887084 | 0.137143 |
| Exclusive weight-bank wait, ms | 23.529954 | 30.645014 |
| Matrix useful weight payload, GB/s | 10.688642 | 10.755612 |
| Matrix useful payload / 12.8 GB/s | 83.505017% | 84.028220% |
| Whole-output useful payload / 12.8 GB/s | 65.703769% | 65.818052% |

Both use scheduler/array/MIG clocks 150/300/200 MHz, sixteen contexts ×
256 columns, lossless E142 weights, the same `Hello` prompt, four generated
positions per trial and six headline trials (24 outputs). The first position
includes the one-token prefill output, matching earlier campaigns. All 24
complete candidate vectors of 151936 FP32 logits match the same accepted
reference byte for byte, outside timing. Weights and programs are resident;
timed weight upload is zero bytes and there is one start per output.

Credit waiting falls by 7.749941 ms, but bank waiting grows by 7.115059 ms
and matrix drain grows by 0.027313 ms. Total FPGA time therefore improves
by only **0.608046 ms / 91206.833 cycles**. Host time improves by 0.215331 ms;
the observed +0.173936% tokens/s difference is within the six-trial wall-time
variation, so this is not evidence of a meaningful end-to-end acceleration.
The FPGA improvement is visible at each of the four output positions.
No weight rereading or arithmetic reassociation was introduced.

Evidence under `/work/builds/pblaze3-credit-flow-20261201-a1`:
`candidate-run-v1/{PASS,performance.json,comparison.json}`,
`candidate-{detail,bound}-v1.json`, and the corresponding baseline reports.
Complete raw logits, counters and transport records stay on `.191`; compact
reports are mirrored under `artifacts/pblaze3-credit-flow-20261201-a1`.

The remaining credit wait is only 0.137143 ms, so further FIFO-threshold
increases are a low priority. Nonmatrix work remains 22.265701 ms, including
7.925547 ms stream issue and 2.790400 ms store staging. The next investigation
should quantify exact-order normalization/RoPE fusion and vector/writeback
parallelism, alongside the remaining memory-delivery overhead. Preserve each
separate FP32 rounding boundary. No such fusion or extra lane is implemented
in this campaign. The current fixed-rest ideal-memory scenario is 9.232640
tokens/s, not a universal ceiling; reaching 10 requires reducing additional
nonmatrix/host time or changing the overlap/physical-byte assumptions.

The accepted starting point is the 150/300/200 MHz scheduler/array/MIG image
recorded in `PBLAZE3_MATRIX_ISSUE_CLOCK.md`: 8.066758748 tokens/s, 123.965527 ms
host time, 17976524.17 FPGA cycles / 119.843494 ms per output, complete logits
bit-identical. The same-session control below was measured before replacing
that image; the qualified candidate now remains programmed with the model
and programs resident.

Of 69.969736 ms in matrix issue state20, 62.081707 ms accounts for the
9312256 accepted packets; 7.888029 ms is aggregate credit waiting. Weight-bank
wait is separately 23.528910 ms. Matrix useful weight bandwidth is
10.688653 GB/s, or 83.505104% of 12.8 GB/s. Almost all actual instructions
use sixteen contexts: 9306112 packets versus 6144 packets in the two-context
logits tail. A stale eight-context compiler cap has been excluded.

First observe the exact accepted RTL with AMD XPM simulation: core near-full,
full and reset/busy credit blocks; MAC FIFO empty, phase mismatch and pop;
and the spacing between repeated phases. These diagnostic counters are
testbench observations, not yet board counters or performance predictions.
Include an exact 2:1 clock ratio: historical 3333/1667 ps half periods slowly
drift relative to the physical 150/300 MHz ratio. Keep full arithmetic and
payload checking in the existing matrix replay.

Only after identifying the dominant mechanism choose a delivery/credit
change. Retain FIFO overflow, in-flight ownership, reset and ordered FP32
accumulation guarantees. A candidate needs digital and physical acceptance
before programming, then full Qwen comparison with resident weights/programs,
one launch per token and complete logits outside timing. A smaller issue-wait
counter alone is not sufficient: it can shift time into weight-bank waiting.

Campaign: `/work/builds/pblaze3-credit-flow-20261201-a1`.

## Candidate selected from the delivery experiment

The first exact 2:1, sixteen-context continuous-delivery test issued 16384
packets. Near-full threshold 16 caused 2045 credit-wait edges; thresholds
20, 24 and 25 each caused zero in this test. All packets retained their
metadata order and 1056-bit payload. Maximum accepted-but-not-consumed count
was 17 and maximum not-yet-published count was four. This is an actual XPM
FIFO/production bridge test with a deliberately inactive arithmetic stub,
not a full-core numerical or DDR throughput result.

Select threshold 20 for qualification. The command FIFO remains depth 32;
the 64-entry payload ring, clock domains, arithmetic, command order and
result FIFO remain unchanged. Twelve FIFO entries remain beyond the
threshold, versus three scheduler issue edges plus one ingress edge in
flight. Vendor flag latency must also fit this reserve; stress tests must
check actual full/overflow behavior rather than assuming instantaneous flags.
The old profile stays reproducible. The new opt-in export profile is
`fused-swiglu-reduce2-e142-prefetch-ports-credit20`.

This selection preceded full-model measurements. Full-core replay, reset,
physical timing and real Qwen logits/performance were all acceptance gates;
the completed result is recorded above.

## Qualification checkpoint

The accepted full core at an exact 2:1 ratio reproduced 2038 near-full waits
for 16384 packets in a 1024x1024 matrix. Full/reset/busy waits were zero.
Command slots 0..15 and phases 0..7,9..16 were observed; some repeated phases
were 54 array edges apart. This is not an eight-context compiler limit.

The independent delivery sweep passed all 256 cases: four thresholds, four
clock ratios, four context counts, two start phases and two source patterns.
Every 16384-packet stream passed metadata/payload checks and ownership bounds.
There were no full/fault assertions. Arithmetic was deliberately inactive.

| Core/MAC half periods (ps), 16 contexts | Threshold 16 waits | Threshold 20 waits | Threshold 24 waits |
|---|---:|---:|---:|
| 5000/2000 (120/300 ratio) | 0 | 0 | 0 |
| 3334/1667 (exact 150/300 ratio) | 2045 | 0 | 0 |
| 2500/1667 (approximately 200/300 MHz) | 5266 | 3564 | 0 |

These are clock-ratio delivery experiments, not physical frequency acceptance.
Twenty suffices for the current 150 MHz candidate; a future 200 MHz design
must reconsider its credit window.

Same-session `baseline-run-v1` reused resident weights/programs without an
upload: 8.063569367 tokens/s, 124.014559 ms host time, 17976575.375 FPGA cycles
/ 119.843836 ms per output, 7.887084 ms aggregate credit wait, 23.529954 ms
exclusive weight-bank wait. Useful physical weight bandwidth was 83.505017%
of MIG peak during matrix work and 65.703769% over host wall time. All 24
complete 151936-entry logits vectors matched outside timing. This reproduces
the earlier 8.066758748 result; it is not a credit20 board measurement.

The candidate passed an exact inverse-edit comparison against accepted150:
canonical core IR, arithmetic, controller, DDR bridge and board wrapper are
unchanged. Full Verilator replay, pinned Yosys checks, native regression and
vendor numerical replay passed. Physical closure and the board result are
recorded in this document.
Evidence: `identity-v1`, `flow-run-v1`, `board-v1`, `replay-v1`, `yosys-v1`,
and `baseline-run-v1/{performance,comparison}.json` under the campaign.
Programming additionally requires `E142_CREDIT20_EXACT_SOURCE_XPM_FLOW256_PASS`.

The baseline exact-2:1 vendor observation completed all five matrix cases and
in-flight reset (`observation-run-v1/exact150.log`). The original observation
driver was deliberately terminated after that pass, during its redundant
rounded-ratio repeat; `rounded150.log` is incomplete and `exact120` was not
run. Do not claim the three-run driver's overall PASS. The independent
256-case delivery sweep covers those ratios and is complete.

The candidate's 1024x1024 full-core vendor replay at 3333/1667 ps has zero
credit waits for 16384 packets and exact numerical output. Its total test
edges are 29908 versus 30526 in the retained accepted150 vendor replay at
the same periods; weight-bank wait rises from 4619 to 6026 edges. This is
evidence that some credit savings move into memory wait, not a prediction
of physical MIG performance. All five candidate matrix cases and the
scalar/fused/reset vendor replay have now passed (`xsim-v1/SIMULATION_COMPLETE`).
The 2048x1024 candidate also has zero credit wait for 32768 packets: total
test edges 54562 versus 56320 in the retained rounded150 baseline, with
weight-bank wait 6919 versus 4627.
The baseline source inventory in the retained replay is exactly
`577628839ef5364491eeeb37157f85ff99b9281ea2956bdd14f95d7b5b91e6ff`.

Complete synthesis and optimization passed for the candidate inventory
`238220ab4cc12852e63a5bdab1157f23b80bde22adaca15d269bf299058fcc3a`.
The optimized checkpoint hash is
`86f370d46255af4c98a784325679c1eea28a05816f9da1f5fdcbed7394bb33ea`;
placement/routing used the original full setup/hold and CDC gates.
LunaFlux compiled source is unchanged against its 5557/5557 native regression
(`flux-unchanged-v1`); this is verified reuse, not a newly repeated test run.
LunaChip completed all 1477 native tests with zero failures; info/fmt/check
also passed. Final compiled source matches `source-v1` (recorded during the
unchanged-source regression, not before it). The complete digital gate is
`digital-receipt-v1/SIMULATION_COMPLETE`; physical timing passed separately
after the local PCIe route repair below.

The 10 tokens/s goal allows 100 ms host time per output. This same-session
baseline still needs about 24.015 ms removed. Even eliminating all 7.887 ms
of credit wait without moving any time into memory waits cannot close that
gap alone. The board comparison must report both the issue-credit and
weight-bank counters, total FPGA cycles, and host time; the next optimization
must be selected from the resulting remaining bottleneck.

`baseline-bound-v1.json` makes that conditional budget explicit: matrix work
97.577658 ms, nonmatrix FPGA work 22.266177 ms, and host gap 4.170723 ms.
With unchanged physical weight bytes, uninterrupted MIG payload alone needs
81.482240 ms. Replacing the entire matrix phase by that ideal floor while
holding the rest fixed would give 107.919141 ms / 9.266197 tokens/s. Thus even
this optimistic scenario needs another 7.919141 ms saved outside the matrix
phase to reach 10 tokens/s. This is not a universal hardware limit: fusion,
new overlap, different lossless representation, and host-path changes can
invalidate its fixed-rest assumptions. `pblaze3-credit-theory.mbtx` derives
the report from the qualified measurement and records its source hash.

The same 24-output baseline already contains detailed state snapshots;
`baseline-detail-v1.json` reconciles their first eleven counters exactly with
the 14.233580 ms `other_core` total. Largest exclusive members are stream
issue 7.925547 ms, store staging 2.790400 ms, ordered-reduction gaps 1.908207 ms,
and scratch writeback 1.047327 ms. The separate opcode view reports multiply
4.207453 ms, store 3.597244 ms, load 2.686230 ms and add 2.073933 ms. These
two views overlap and must not be added. Costs are not removable-latency
estimates: the next compiler/hardware fusion analysis must preserve each
FP32 rounding boundary and memory ownership while targeting these passes.

## Physical closure

The first complete route and post-route optimization left exactly one
violating setup endpoint: PCIe hard-block output to TX RAMB36
`pcie_brams_tx/brams[0].../DIBDI[16]`, slack -0.025 ns on its 500 MHz
`userclk1` path. Hold slack is +0.013 ns with zero failing hold endpoints.
This is the same interface endpoint that required local repair for the
accepted150 baseline, rather than a scheduler/array arithmetic path.
`route-v1` is retained as an unsuccessful attempt and was not programmed.
Its completed `routed-candidate.dcp` has SHA-256
`8514238858341b94cc3262a2632b820823d6fc7f514e7115dd0864f31fc6a964`.

The next attempt (`pcie-repair-v1`) reuses that exact checkpoint and changes
only the selected data sink's routing with `route_design -auto_delay`.
The driver requires the exact checkpoint, sole failing endpoint, RAMB36
destination and PCIe hard-block driver, and retains all full-design timing,
clock/reset/CDC and independent reopened-audit gates. No clock constraint or
arithmetic path is relaxed. Full route and independent audit acceptance were
required before programming.

The local route repair passed full-design setup +0.024 ns and hold +0.013 ns.
No setup/hold endpoints fail, and routing, DRC, pulse width and bus-skew gates
pass. `audit-v1` independently reopens the accepted checkpoint and passes
clock/reset, timed synchronizer and monitor CDC checks. The tool warns that
`-auto_delay` is intended for sparse pre-routing; acceptance here relies on
the complete routed and reopened checks, not its intermediate estimates.
Resources exactly match accepted150: 131201 LUT, 188416 FF, 391 RAMB36 plus
3 RAMB18 (392.5 BRAM36 equivalents), and 132 DSP.

Accepted image: `/work/builds/pblaze3-credit-flow-20261201-a1-pcie-repair-v1`.
Bitstream SHA-256:
`7f4074f363bac9e28ebea1b4f70e497d0f24ce69cc79c1db57a44301e6574c06`.
Accepted checkpoint SHA-256:
`ae40dd21c19a800842fdb845f63735119ff6dca06192bfdd60e56f833c571ff2`.
Host copies match the independent audit's hashes. Programming at 30 MHz
reported DONE=1 and CRC=0; PCIe returned at 5 GT/s x8 with the XDMA devices.
JTAG debug-hub discovery warned as in the previous campaign; this run does
not claim a new ILA waveform qualification. Full logs and `pcie-after-program-v1.txt`
are retained in the campaign. The cold load is outside all generation timing.

The subsequent [four-lane elementwise campaign](PBLAZE3_VECTOR4.md) retains these
credit20 settings and reaches 8.371356 tokens/s with full logits equivalence.
This document's 8.077595 result remains the measured baseline for that comparison.

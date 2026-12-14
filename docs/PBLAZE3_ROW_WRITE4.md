# Four-row retirement and resident transport

## Decision — 2026-12-01

Continue from the accepted four-vector-lane result in `PBLAZE3_VECTOR4.md`:
8.371356 tokens/s, 119.454968 ms host time and 114.732113 ms FPGA time/output.
The user requests further single-agent LunaFlux/LunaChip optimization toward
10 tokens/s, preserving exact BF16 behavior and building only on `.191`.

The measured matrix `row_write` partition is 496000 cycles/output at 150 MHz,
or 3.306667 ms. The existing four-bank scratch memory can accept four independent
matrix result words per edge without another scratch copy. Four-row retirement
would remove at most 372000 cycles / 2.480000 ms, excluding handoff effects.
Ordered FP32 accumulation and weight reads must remain identical. Destination
alignment and group shape govern eligibility. legacy/unaligned writes remain
scalar. The result-selection pipeline must retain its synchronous RAM latency,
and reset or unhealthy memory must cancel every pending bank write.

The host/FPGA gap is 4.722855 ms/output. Actual `dispatch.tsv` and bridge source
show a per-token 4096-byte embedding upload followed by full readback, and a fixed
4 ms sleep between chained completion polls. These are transport overheads,
not FPGA cycles. First remove redundant per-token payload qualification and
reduce completion-detection latency with an explicit bounded PCIe policy.
Keep exact I/O acknowledgments, ownership/sequence, fault, address, completion
and CSR checks. No reference work may be moved inside generation timing.
The payload contract remains ordered write completion before START. Complete
post-run logits validation and transport fixtures cover the change.

Measure the software path on the currently accepted image first. Then enable
four-row writeback as a separate opt-in hardware profile and compare it with
the optimized host path. Also retain the original 8.371356 baseline comparison.
These savings are estimates until observed. No 10 tokens/s result is claimed.

## Validation and evidence

Use canonical scalar-versus-four-row memory comparisons, group/slot boundaries,
unaligned fallback, dependent operations, reset/fault cancellation, and complete
emitted RTL/vendor matrix replay. Keep the ordered array and DDR bridges unchanged
and retain applicable exact-source arithmetic/formal proofs. Require full native
phases, full setup/hold/route checks and independent reopened audit before any new
bitstream is programmed. Run the same complete Qwen3-0.6B Hello/four-output,
six-trial test with 24 full 151936-entry FP32 logits comparisons outside timing.
Record FPGA cycles, individual partitions, transport overhead and both matrix
and whole-output physical-weight bandwidth.

Campaign root: `.191:/work/builds/pblaze3-row-write4-20261201-a1`.
The opt-in image passed physical and full-model acceptance on 2026-12-02 and
is programmed on `.191`. All construction, validation and implementation ran
on `.191` or its existing VM. The Mac was used only for editing and transport.

## Resident transport measurement

On the same accepted four-vector-lane image, the fresh old-policy baseline
measures 8.373065 tokens/s and the candidate policy measures 8.636174 tokens/s
(+3.1423%). Host time drops from 119.430586 to 115.792019 ms/output. The
host-minus-FPGA interval drops from 4.698807 to 1.059672 ms. FPGA time remains
114.731779 versus 114.732347 ms (about 85 cycles variation at 150 MHz).
Matrix useful weight bandwidth stays 10.75555 GB/s / 84.028% of MIG payload
peak. whole-output useful weight bandwidth rises to 9.00729 GB/s / 70.3695%.
All 24 full logits vectors are bit-identical. Timed model upload is zero.

Both runs use the same previously qualified MIG-capable XDMA helper from
`pblaze3-mig-profile-20261119-b1`. The older November 17 helper cannot read
the MIG monitor aperture. Its failed fixture is retained separately.
The new bridge removes redundant 4 KiB embedding readback and the fixed 4 ms
completion-poll sleep. It preserves CSR readback and ordered write completion.
Active polling uses a host CPU thread during each token. This is a deliberate
latency/CPU tradeoff, not a faster FPGA or faster memory controller.
Evidence: `transport-baseline-v1`, `transport-candidate-v1`,
`transport-policy-v1`, and `transport-fixture-v2.log` under the campaign root.

LunaFlux retains preparation-time E142 matrix row-write coverage, including
unaligned fallback, without changing descriptor or weight bytes. This is a
cost estimate tied to the optional four-row profile, not automatic admission
of that hardware capability. No planning or validation scans enter timed steps.

## Digital qualification and synthesis

Canonical full-machine tests pass: 2048 rows retire in 512 writes. An unaligned
128-row destination retains 128 writes. Both reset and memory-health loss at
the first write cancel all banks. A dependent vector ADD reads both scratch
operand copies and checks every result. The complete Verilator replay passes
all previous arithmetic/reduction tests plus exact four-row counts and unaligned
fallback. Pinned Yosys passes core, controller and bridge checks. These are
functional results, not physical timing acceptance.

Five LunaFlux prepared positions retain all 28 program chunks and five constant
payloads byte for byte. The actual Qwen plan has 496000 eligible rows/output,
predicting 124000 four-row writes. Full LunaFlux native phase: 5559/5559 pass.

Accelerator-only Vivado synthesis uses 96436 LUTs, 136042 registers, 367.5 BRAM
tiles and 138 DSPs. The accepted vector4 accelerator used 95511 LUTs and 135261
registers with the same BRAM/DSP totals: +925 LUTs and +781 registers, with no
additional scratch memory. These IP synthesis figures exclude PCIe/MIG/shell
resources and are not the whole-card routed utilization.

The transport-only result leaves 17.761677 ms of nonmatrix FPGA time and
1.059672 ms of host time. Even replacing the entire 96.970670 ms matrix phase
with its optimistic 81.482240 ms continuous-MIG payload floor yields
100.303588 ms/output, or 9.969733 tokens/s, with all other costs held fixed.
This conditional thought experiment omits refresh, arbitration, decoder and
matrix-control overhead. It is not an architectural ceiling. It shows that
the 10 tokens/s target still needs at least some nonmatrix/host work removed,
in addition to closing the matrix bandwidth gap. See `transport-bound-v1.json`.

## Legacy-profile regression repair

The first complete LunaChip phase (`chip-phase-v1`) passed 1471 of 1479 tests.
Eight legacy narrow-row configurations failed during elaboration because the
disabled four-row branch still constructed a constant 4 in a two-bit row index.
The repair elaborates the four-row increment and final-row comparison only
when `row_write4` is enabled. Disabled profiles retain scalar expressions.
Original failed logs and the original source snapshot remain intact.

`legacy-repair-v1` passes all 14 tests in the affected files, freezes repaired
sources in `source-v2`, and verifies every freshly exported target file byte
for byte against `digital-v1`, including canonical IR and all RTL. The ongoing
row4 implementation can therefore be reused. A fresh complete native phase is
still required. A targeted pass alone does not qualify hardware for programming.

The second full phase (`chip-phase-v2`) passed 1459/1479: the constant used
only by the disabled branch had become unreachable, and 20 legacy integrated
RTL-emission tests correctly rejected it. The second repair represents the
optional wide-write signal as `None` when disabled, constructing no unused IR
node. It retains both failed phases and adds the five integrated emission and
execution cases to targeted validation before the next full native run.

`legacy-repair-v2` passes those 19 targeted tests and proves `digital-v3`
byte-identical to every file in `digital-v1`. The complete `chip-phase-v3`
passes **1479/1479** tests, and `chip-source-freeze-v3` verifies all 1709
functional source files against the pre-phase snapshot. The unchanged LunaFlux
phase passes **5559/5559** tests, with its separate source-freeze receipt.

## Physical closure attempts

The first complete route had setup -0.038 ns and hold +0.017 ns. Post-route
optimization removed the ten scheduler address-fanout failures, leaving one
PCIe hard-block data path to TX BRAM `DIPBDIP[1]` at -0.038 ns. Its checkpoint
is retained as `pblaze3-row-write4-20261201-a1-route-v1/routed-candidate.dcp`.

The first single-sink reroute (`route-v2`, automatic delay routing) passed
setup at +0.001 ns but shortened that data route enough to fail hold by
0.016 ns. It is rejected and was not programmed. The timing-driven reroute
from the retained v1 checkpoint (`route-v3`) preserves the remaining routes
and passes setup +0.001 ns and hold +0.017 ns. Complete route, timing coverage,
DRC, bus skew, clock and reset checks passed. No timing exception was relaxed.
An independent reopened audit (`pblaze3-row-write4-20261201-a1-audit-v1`)
also passed both timing checks, reset boundary and MIG-monitor CDC checks.
The setup margin is only 1 ps. This does not establish additional clock headroom.

Whole-card routed usage is 135578 LUTs, 190918 registers, 391 RAMB36 plus three
RAMB18 (392.5 BRAM tiles), and 138 DSPs: +1004 LUTs and +755 registers over the
accepted vector4 image, with unchanged BRAM/DSP counts. Bitstream SHA-256:
`14cadccd98ac59fecf074a6ba40a529c2a9461b99b6bea8a2c96d49fc260e539`.
The image was programmed with 30 MHz JTAG, DONE=1 and CRC_ERROR=0. Inference
uses PCIe Gen2 x8. Programming still reports the existing JTAG debug-hub
discovery warning. No new ILA capture is claimed by this experiment.

## Full-model measured result — 2026-12-02

All runs below use the same complete Qwen3-0.6B workload: six trials of four
outputs from `Hello` (including one-token prefill), 150/300/200 MHz
scheduler/array/MIG, E142 lossless weights, resident model and programs, and
one START/output. All 24 complete 151936-entry FP32 logits vectors are byte
identical to the accepted reference. Reference comparison is outside timing.
Timed weight upload is zero. The cold upload after changing the image is also
outside the reported generation time.

| Metric per output | Original 8.078 baseline | Vector4 + optimized PCIe | Added four-row retirement |
|---|---:|---:|---:|
| Real tokens/s | 8.077595 | 8.636174 | **8.713564** |
| Host time, ms | 123.799228 | 115.792019 | **114.763598** |
| FPGA cycles | 17885368.542 | 17209852.042 | **17073599.917** |
| FPGA time, ms | 119.235790 | 114.732347 | **113.823999** |
| Matrix row write, ms | 3.306667 | 3.306667 | **0.826667** |
| Exclusive weight wait, ms | 30.645014 | 30.645626 | **32.216629** |
| Matrix useful weight GB/s | 10.755612 | 10.755548 | **10.857313** |
| Matrix useful weight / MIG peak | 84.0282% | 84.0277% | **84.8228%** |
| Whole-output useful weight / MIG peak | 65.8181% | 70.3695% | **71.0001%** |

The cumulative improvement over the requested 8.078 baseline is **7.8733%**,
or 9.035630 ms/output. Four-row retirement alone, with the same optimized host
policy, improves tokens/s by **0.8961%** and saves 1.028421 ms of host time.
FPGA row-write savings exactly match LunaFlux's plan: 496000→124000 cycles,
372000 cycles / 2.480000 ms saved. However, exclusive weight wait rises by
1.571003 ms, leaving only **0.908348 ms net FPGA savings**. No weight bytes or
accepted MAC issues were removed or repeated.

This is consistent with shortening writeback exposing in-flight next-bank
prefetch work previously overlapped by writeback. It is not evidence that DDR
became slower. Raw bank-gap/packet counters have overlapping diagnostic scopes
and cannot assign every added wait cycle to a unique cause. Do not equate the
2.48 ms local saving with an end-to-end saving. Nonmatrix stream issue remains
3.422347 ms (versus 7.925547 originally), store staging remains 2.790400 ms,
and ordered-reduction arithmetic and throughput are unchanged.

The 10 tokens/s target remains open: **14.763598 ms/output** must still be
removed. Matrix time is 96.061766 ms versus an optimistic uninterrupted-MIG
payload floor of 81.482240 ms. Holding all other work fixed even at that floor
gives 100.184072 ms/output, or 9.981627 tokens/s. This is a conditional bound,
not a universal architectural limit. Increasing matrix retirement width alone
is not enough. The previously identified 1.3952 ms STORE commit-observer
second pass remains a useful next operator target, alongside reducing exposed
weight-fetch waits. Its end-to-end gain is still unmeasured.

Evidence under the campaign root: `candidate-run-v1/performance.json`,
`candidate-run-v1/inputs.sha256`, `measured-v1.json`,
`original-comparison-v1.json`, `detail-v1.json`, `bound-v1.json`,
`flux-plan-proof-v1.json`, `digital-receipt-v1`, `source-v3` and
`chip-source-freeze-v3`. The original baseline is
`pblaze3-credit-flow-20261201-a1/candidate-run-v1/performance.json`. The
isolated four-row baseline is this campaign's `transport-candidate-v1`.

# PBlaze3 fused inference investigation

2026-11-20. Target: 10 tokens/s, single-agent execution on `.191`.

## Verified board result

The fused SwiGLU path is physically qualified at **6.908143 tokens/s**,
**2.6383%** above the published 6.730568 baseline. **10 tokens/s is not reached.**
The accepted image for this campaign is `fused-pcie-retime-v1`.
The subsequent [DDR ready closure campaign](PBLAZE3_READY_CLOSURE.md) reaches
7.202448 tokens/s and is the image currently retained on `.191`.
The LunaFlux adapter selects the optional capability with
`PBLAZE3_FUSED_SWIGLU=1`; it checks CSR `0x2a4` before installing the program.
The original expanded lowering remains available on this same image.

| Metric per generated token | Published baseline | Same-image expanded control | Fused SWG1 |
|---|---:|---:|---:|
| Real tokens/s | 6.730568 | 6.729289 | **6.908143** |
| Wall time, ms | 148.575864 | 148.604114 | **144.756694** |
| FPGA start-to-DONE cycles | 17,355,170.708 | 17,355,268.167 | **16,828,542.917** |
| FPGA time at 120 MHz, ms | 144.626423 | 144.627235 | **140.237858** |
| Weight-wait time, ms | 27.024289 | 27.024655 | 27.024063 |
| Weight bandwidth during matrix execution, GB/s | 10.872145 | 10.872085 | 10.872136 |
| Matrix payload / 12.8 GB/s MIG peak | 84.9386% | 84.9382% | 84.9386% |
| Whole-token payload / MIG peak | 62.6768% | 62.6649% | **64.3304%** |

The matched-image comparison saves **526,725.25 FPGA cycles / 4.389377 ms**
per token. The simulated seven-to-one replacement predicts 523,712 saved
core cycles; fewer descriptors also reduce program loading, while memory
timing varies slightly between trials. The observed wall-time saving is
3.847421 ms, smaller than the FPGA saving because host overhead differs.
The old path on the new image reproduces the original baseline within
0.001 ms of FPGA time, so the gain is attributable to fusion rather than
a changed memory mapping or clock.

The exclusive `other_core` breakdown is measured over twelve tokens for
each path and reconciles with the aggregate counters:

| Core state time, ms/token | Expanded | Fused |
|---|---:|---:|
| Stream issue | 13.490933 | **9.906933** |
| Ordered reduction gaps | 7.155775 | 7.155775 |
| Store staging | 3.488000 | 3.488000 |
| Scratch writeback | 1.309158 | 1.309158 |
| Stream drain | 0.429125 | 0.422125 |
| Remaining scalar states | 0.313183 | 0.313183 |
| Total `other_core` | **26.186175** | **22.595175** |

SWG1 executes in the unary counter category. Its combined unary/fused time
falls from 2.012950 to 1.287283 ms/token; this and descriptor work explain
why the total saving is larger than the `other_core` reduction alone.
No term is reassociated and every FP32 intermediate retains separate rounding.

Both variants run the complete 28-layer Qwen3-0.6B checkpoint, prompt `Hello`,
four generated positions per trial and six headline trials each: 24 timed
tokens per variant. The first generated position includes the one-token
prefill output, matching the published baseline. Legacy/fused runs alternate.
Weights and programs are resident during timing; each token has one host
start. Upload, program installation, references and full-logit reads are
outside the generation timer. A separate 12-token MIG run per variant is
excluded from headline throughput. **All 72 full vectors of 151,936 FP32
logits match the original physical reference byte for byte**, including the
two diagnostic runs. This is not a benchmark of arbitrary context lengths
or batch sizes.

After configuration, one cold PCIe upload writes 1,192,099,840 weight bytes
in 3.268754 s with zero full-weight readback bytes. All subsequent measured
runs upload and read back zero weight bytes. Separate MIG counters report
90.7656% payload duty while the matrix owns memory, 9.076964 ms/token with
accepted reads pending but no response, 0.397230 ms with no pending response,
and zero blocked response cycles. Fusion shortens non-matrix work; it does
not improve this memory-delivery interval.

The image retains 120 MHz scheduler / 300 MHz MAC / 200 MHz MIG, 64 lanes,
1 KiB requests and the qualified ROW_BANK_COLUMN mapping. Final setup is
+0.001 ns and hold +0.016 ns; DRC, timing coverage, bus skew, pulse width and
independent monitor clock/reset/CDC checks pass. Whole-board allocation is
128,886 LUTs (63.24%), 175,887 FFs (43.15%), 132 DSPs (15.71%) and 392.5
BRAM36 equivalents (88.20%). Programming uses 30 MHz JTAG, DONE=1 and CRC=0;
PCIe returns Gen2 x8, with correct ABI and SWG1. JTAG debug-hub discovery
warned during programming; no new ILA waveform qualification is claimed.
Bitstream SHA-256:
`0f4f734de94f27693d24b648b8d9bf6e7f673e38735948ace1eb5dc923f800f5`.

The remaining wall-time reduction needed for 10 tokens/s is **44.756694 ms**.
Matrix execution alone still takes about 109.635 ms/token, with another
30.603 ms of non-matrix FPGA work and 4.519 ms host overhead. Further progress
requires reducing both matrix time and the remaining serial work; this
fusion by itself cannot deliver the target. Ordered-reduction interleaving,
committed-store argmax folding and lossless BF16 packing below remain
unimplemented estimates, not claimed savings.

The [machine-readable result](evidence/pblaze3-fusion-20261120/fusion-result.json)
binds reports, complete logits, client, source inventory, bitstream and the
original baseline by SHA-256. Raw runs and the checksum inventory are under
`artifacts/pblaze3-fusion-20261120-a1/`; the final report is
`fusion-result-v3.json`. The reusable receipt generator is
`scripts/pblaze3-fusion-result.mbtx` and runs only on `.191`.

## Investigation history

The stage-local pending/failed statuses below describe earlier attempts.
The verified result above is the current qualification status. Failed images
and receipts are retained; their results are not substituted into the final
measurement.

`fused-shared-preserve-v1` passes timing (+0.009 ns setup, +0.025 ns hold),
DRC and independent clock/reset/CDC inspection at 120/300/200 MHz, but is
rejected by the physical inference ABI probe. Its board-bundle generator
replaced the controller instance without retaining the physical PCIe address
translation: the new wrapper subtracted the digital test aperture
`0x40000000`, while the board routes `0x80100000`. PCIe and DDR health remained
normal; accelerator CSR reads returned `0xffffffff`. No model was uploaded,
no inference started and no speedup is claimed from that image.

The accepted `owner120-map109` baseline has been restored and its magic,
ABI and idle-status registers read correctly. The generator now converts
both AW and AR addresses explicitly and checks their constants against the
qualified board. The regression testbench retains the physical `0x80100000`
base and checks the controller magic and ABI as well as SWG1. A new
`BOARD_PCIE_BASE_PASS` receipt is required before programming. The corrected
physical build includes the already validated bounded LOAD predicate; all
earlier failed attempts remain immutable.

The corrected `fused-pcie-board-v1` passes the complete physical-aperture
Verilator replay (94.345 seconds), focused Vivado XPM replay and source-bound
validation receipt. Its 3072-element SWG1 result remains 22,021 versus 3,317
cycles. A negative receipt test rejects the old aperture explicitly. Canonical
core/controller bytes are unchanged from the bounded revision and reuse its
verified Yosys results. The current wrapper SHA-256 is
`5eb392da954fe916772e3fa5480ea9a1b4eba4f56248c9d951515a273e7f763a`.
Fresh synthesis/optimization completes and its checkpoint identity is checked
before `fused-pcie-route-v1`. That route completes but fails setup at -0.414 ns.
The worst path runs from bridge response state through protocol health and
committed-store selection to the argmax registers: 19 logic levels, 1.555 ns
logic delay and 6.581 ns route delay. `fused-pcie-preserve-v1` applies post-route
physical optimization without changing sources, clocks or timing exceptions.
It improves setup to -0.057 ns with +0.016 ns hold. The subsequent
`fused-pcie-retime-v1` reuses that routed checkpoint with
`AlternateFlowWithRetiming`, passes setup at +0.001 ns and hold at +0.016 ns,
and completes bitstream generation with zero critical warnings or errors.
It retains the 120/300/200 MHz clocks, passes final timing coverage, DRC,
bus-skew and pulse-width gates, and uses 128,886 LUTs, 175,887 FFs, 132 DSPs
and 392.5 BRAM36 equivalents. Independent physical clock/reset/monitor
inspection is running; corrected-image board performance remains pending.

The accepted baseline is `owner120-map109`: 120 MHz scheduler, 300 MHz
ordered MAC array, 200 MHz MIG, 64 BF16 lanes and 1 KiB weight requests.
Its measured 6.730568 tokens/s includes 148.575864 ms/token wall time,
17,355,170.708 FPGA cycles/token and 26.186175 ms/token classified as
`other_core`. Full results and source identities are in
[the integration record](PBLAZE3_300MHZ_INTEGRATION.md).

This investigation reads the existing thirteen core-detail counters
around whole trials, outside timing, without changing unary execution or
uploading resident weights. Opcode totals and state totals reconcile
with the exclusive core counters. The first implementation targets repeated
streaming passes with fused operators. Native floating-point multiplication and addition retain
their separate rounding and original per-output reduction order. Complete
151,936-word logits must match the accepted baseline byte for byte.

The first unchanged-image diagnostic (`baseline-detail1`) completed all 28
layers and all logits at four positions, three trials. Detail-state deltas
reconcile exactly with `other_core`. Stream issue is 13.491 ms/token, ordered
reduction gaps 7.156 ms, store staging 3.488 ms, scratch writeback 1.309 ms,
stream drain 0.429 ms and the remaining scalar states 0.313 ms.

The selected first fusion is the seven-descriptor stable SwiGLU chain:
negative-abs, exp, add-one, reciprocal, signed numerator, multiply by
reciprocal, multiply by up. It repeats 28 times over 3072 FP32 elements.
It removes six scratch round trips per element without changing any of the
seven operations. Ordered reductions are a separate dependency bottleneck;
parallelizing their terms by reassociation would violate the numerical contract.
Replacing seven descriptors with one in each of 28 layers also removes
168 descriptors (10,752 program bytes) per token.

The optional hardware capability `SWG1` at CSR `0x2a4` enables opcode 13,
flags 1: `dst[i] = ((gate[i] * factor[i]) * reciprocal(1 + exp(-abs(gate[i])))) * up[i]`,
where factor is the exponential for a negative sign bit and +1 otherwise.
Every arithmetic step rounds to FP32 separately. All three spans have length
`n`; exact in-place operation is allowed, partial overlap is rejected. A
NaN gate faults as in the existing exponential instruction; earlier valid
elements may already have retired, and subsequent elements cannot retire
after the fault. The default generator and flags-0 numerator remain unchanged.
A client must verify `SWG1` before installing a fused program.

No optimized performance result is claimed yet. The 10 tokens/s goal requires
reducing 48.576 ms/token; eliminating `other_core` alone is insufficient.

The exact exported system passes Verilator 5.050 on `.191`, including the
existing matrix/AXI replay, six SWG1 spans (1, 3, 64, 65, 3072, 4096), both
in-place destinations, overlap rejection, NaN fault and reset without late
writes. For 3072 elements, the seven-descriptor path takes 22,021 core cycles
and SWG1 takes 3,317. The 18,704-cycle saving repeated over 28 layers predicts
4.364267 ms/token at 120 MHz. This is a simulation estimate, not a board result.
SWG1 uses state 24, which the existing counters classify as unary. The
expanded chain spans both unary and `other_core`; attribution therefore
compares total cycles and both categories, rather than treating a change in
`other_core` alone as the complete fusion saving.

The complete LunaFlux fused-program ISA simulation also passes all four
`Hello` positions. All 607,744 FP32 logit words are byte-identical to the
original accepted physical run (`candidate-warm1`), independently of the new
fused RTL. The existing equation reference also passes. The proof receipt
binds the client and each complete logit vector by SHA-256. This validates
the software lowering and emulator; optimized physical execution is pending.

Testbench corrections are retained in the investigation archive: the digital
wrapper uses base `0x40000000`, whereas the physical PCIe wrapper must use
`0x80100000`. The first replay incorrectly used the digital base for the board
wrapper; the corrected replay above checks the actual physical aperture.
The core cycle-low CSR is `0x24`, and the host
scratch portal intentionally remains blocked after a fault until reset.
The canary checks therefore wait through the fault, reset, then read memory.

The first ordinary synthesis/optimization completed, but Vivado BASIC rejected
the optional incremental-checkpoint operation. The next route uses the completed
optimized checkpoint with ordinary placement, preserving the same source and
clock targets. At that stage no new image had been programmed or accepted.

The first fully routed candidate (`fused-route-v4`) fails setup by 0.378 ns;
hold passes by 0.036 ns. The worst path runs from the descriptor element count
through the scalar-load line eligibility and memory-protocol health logic to
the controller's committed-store/argmax enable. It contains 30 logic levels,
2.220 ns cell delay and 5.930 ns routing delay. This is an existing shared
control path affected by the changed placement, not an arithmetic-equivalence
failure. Post-route physical optimization reuses this checkpoint without
changing clocks, RTL or timing exceptions.

The completed post-route repair (`fused-repair-v2`) improves worst setup to
-0.218 ns but still fails; hold passes at +0.013 ns. Its worst path now runs
from a bridge response register to the core scratch BRAM data input. The
programming gate rejects this candidate. It has not been loaded on the board.

This unaccepted candidate uses 144,160 LUTs (70.74%), 184,563 FFs (45.28%),
177 DSPs (21.07%) and 392.5 BRAM36 equivalents (88.20%). Relative to the
accepted baseline it adds 16,986 LUTs, 9,740 FFs and 51 DSPs, with no extra
block RAM. These are candidate placement results, not an accepted image.

Validation distinguishes the full Verilator system replay from the focused
Vivado XPM replay. The latter covers spans 1, 3, 64 and 65 plus in-place,
fault and reset cases; it does not claim the long matrix replay. The programming
driver requires source-bound receipts for both scopes and the locked Yosys
process-lowering check before allowing configuration. Yosys image retrieval
was repaired by downloading and hashing each exact OCI blob; the tool
version and image digest are unchanged. Both canonical core and controller pass strict Yosys 0.68 process
lowering, memory collection, `check -assert` and zero-SCC checks. Deferred
elaboration selects each canonical top from the exact exported source file;
the unrelated appended physical MAC/XPM wrappers are covered by Vivado and
the full system replay. No warning waiver or alternate tool was used. This
check does not claim a Yosys technology-mapped implementation of the board.

The next measured decision must account for the whole token: baseline matrix
execution is 109.635104 ms, all non-matrix execution 34.991319 ms and host
overhead 3.949441 ms. These are exclusive totals; the state breakdown above
is inside non-matrix execution. Holding every other duration constant, the
SwiGLU simulation saving would predict about 6.93 tokens/s, not 10. The model
still reads 1,191,968,768 BF16 weight bytes/token. At 10 tokens/s that payload
alone requires 11.919688 GB/s, 93.12% of the 12.8 GB/s MIG interface peak over
the entire token. Further progress therefore needs both less serial
non-matrix work and more continuous weight delivery. This calculation is a
traffic budget, not a claim that the current design reaches that throughput.

The next source revision shares the existing streaming exponential and
reciprocal pipelines with SWG1. Ordinary unary and fused instructions own
the scratch execution path exclusively, so duplicating these two arithmetic
pipelines is unnecessary. SWG1 selects negative-absolute gate values at the
exponential input and its separately rounded denominator at the reciprocal
input. Pipeline latency and each intermediate rounding remain unchanged.
The first candidate and its evidence remain available for comparison; the
shared implementation requires fresh numerical and physical qualification.

The shared implementation now passes LunaWave, full Verilator 5.050 replay,
focused Vivado 2026.1 XPM replay and the strict canonical Yosys checks. The
new mixed sequence runs SWG1, ordinary exponential, ordinary reciprocal,
then SWG1 again without reset; all 64 output words match the expanded
legacy instruction sequence. The 3072-element case still takes 3,317
cycles versus 22,021 legacy cycles. Sharing therefore preserves the measured
simulation saving. Whole-board placement resources are reported below;
routed acceptance and board measurements are still pending.

The shared accelerator's out-of-context synthesis uses 89,012 LUTs,
120,851 FFs, 132 DSPs and 367.5 BRAM36 equivalents. These numbers exclude
the PCIe/MIG/monitor shell and must not be compared with a whole-board
utilization percentage. Whole-board routed utilization is still pending.
The final LunaFlux native suite passes all 5,548 tests, including the final
capability guards and benchmark metadata changes (`flux-final-test-v2.log`).

A separate offline feasibility probe examines lossless BF16 weight packing
while physical implementation runs. It checks the actual matrix spans from
the full-model manifest, verifies their BF16 safetensors identities, and
round-trips the sign, exponent and mantissa fields without changing a bit.
The proposed accounting uses groups of 16 weights: a two-byte header plus
11 bits/weight when the exponent range fits three bits, otherwise a two-byte
header plus raw BF16 words. Each 1 KiB tile can bypass compression; compressed
tiles include a four-byte header and round up to 64-byte DDR beats. A separate
four-byte index is charged per tile. These are storage/traffic estimates;
no decompressor, sustained decoder rate or board speedup is implied.

The first complete probe passes for all 197 matrix spans in checkpoint
`f47f71177f32bcd101b7573ec9171e6a57f4f4d31148d38e382306f42996874b`.
It estimates 980,805,568 aligned data bytes plus 4,656,128 index bytes per
token, totaling 985,461,696 bytes: 17.3249% less than the current 1,191,968,768.
At 10 tokens/s this hypothetical format requires 9.854617 GB/s of payload,
76.9892% of the MIG interface peak. Index accesses must be amortized, and
decoder throughput and placement remain untested. The field round trip is
exact; this is not quantization and does not establish a physical speedup.
The offline accounting report is `bf16-packing-profile-v2.json` in this investigation's
artifact directory. It does not alter the current SWG1 image or benchmark.

Source auditing found that the initial board-bundle generator inherited the
baseline's `job.json.sources` hashes while correctly rebuilding `SHA256SUMS`
from all actual files. The source-bound simulation and physical drivers use
the latter inventory. The generator now refreshes the four RTL hashes and
retains the fused digital job explicitly. Existing bundles remain immutable;
`shared-source-audit-v1.json` records both their stale descriptive fields and
the verified actual hashes. It does not replace or weaken any physical gate.

The baseline program also identifies a bounded follow-on opportunity: 672
independent Q/K-head sum-of-squares reductions of 128 terms per token. Their
four-cycle dependent issue interval accounts for 258,048 avoidable issue-gap
cycles if four independent heads could be interleaved at one term per cycle,
or 2.1504 ms at 120 MHz before control/drain costs. Each head must retain its
original term order and FP32 rounding. This is a candidate scheduling estimate,
not an implemented feature or measured saving, and excludes the 57 separate
1024-term normalizations. It must not be added to an observed speedup as if
already achieved.

The shared placement report again exposes the scalar line-read predicate as
the worst control path: descriptor `n` through `n-i >= 32`, protocol-health
logic and committed-store/argmax enable, 29 levels and -0.997 ns estimated
slack before routing. A follow-up source revision narrows this predicate's
explicit arithmetic to 13 bits. Full-width descriptor checks still reject
`n` outside 1..4096; LOAD starts with `i=0` and returns to request state only
while `i<n`, incrementing by one per committed scratch word. Thus both
operands and their nonnegative difference fit 13 bits in a live LOAD request.
The change adds no cycles and changes no request granularity. It requires a
canonical emitted equivalence check under those bounds and a fresh full
system replay before any new image can be qualified. The ongoing shared-v1
physical run remains bound to its original source.

The bounded-predicate revision passes pinned Yosys SAT for every legal
`n,i` pair, the full Verilator replay, focused Vivado XPM replay, and the
two native aligned/tail/faulted FP32 LOAD tests. The indirect BF16 native
pointer/payload/expansion test also passes. Its 3072-element SWG1 case
retains the 3,317-cycle result. Synthesis and optimization completed; ordinary
placement/routing reuses that verified checkpoint (`fused-bounded-route-v1`).
The initial debug full-suite run was
stopped after 2 h 56 min in the heavy integrated simulator; a complete native
release-mode suite completes with all 1,423 tests passing, with no test
exclusions (`chip-release-final-v1.log`).

The shared-v1 whole-board placement report uses 128,473 LUTs, 175,562 FFs,
132 DSPs and 392.5 BRAM36 equivalents. This is 15,687 fewer LUTs and 45 fewer
DSPs than the first routed prototype. The report is pre-route and does not
qualify either timing or board performance.

The shared-v1 ordinary route subsequently completes but fails final setup
at -0.087 ns; hold passes at +0.025 ns. Its worst detailed path is now inside
MAC row 62 at 300 MHz, with four LUT levels and 88.2% of its data delay in
routing. `fused-shared-repair-v1` applies ordinary post-route physical
optimization to that completed checkpoint. The failed source/checkpoint is
retained; no arithmetic, clock or timing exception changes are made by this
repair. The bounded-predicate revision continues in a separate physical run.

The board comparison will run the expanded and fused programs on the same
accepted image with the same client and prompt. PCIe uploads the model once
after configuration; both warm variants must report zero weight-upload
bytes. Their programs have different residency identities and are installed
before timing. Complete original logits are compared after timing; separate
MIG-diagnostic trials cannot enter the headline wall-time report.

Before configuration, the final fused-capable client also runs its legacy
path on the unchanged accepted baseline. Twelve warm tokens measure
6.761452 tokens/s, 17,355,090.5 cycles/token and 147.897223 ms/token wall
time. All twelve complete logits match the original gold, with zero weight
upload/readback bytes. FPGA duration differs from the published baseline by
less than one microsecond/token; this control establishes no material client
regression. It is not a fused-image performance result. The compact report is
[baseline-client-control.json](evidence/pblaze3-fusion-20261120/baseline-client-control.json).

The 3.488 ms store-staging bucket has a separate concrete cause. The program
stores 209,280 FP32 words/token. `store_burst_path` walks every aligned block
once to fill the write burst and again after the successful DDR B response
so the argmax observer sees only committed words. The two passes account for
418,560 cycles, exactly 3.488 ms at 120 MHz. A future transaction-local argmax
could fold a block during fill and publish its summary only after B success,
removing the second scratch walk. Its raw pass budget is 209,280 cycles or
1.744 ms/token, before added commit/control costs. Such a change must preserve
first-maximum ties, signed-zero ordering, finite-value validation, contiguous
address/count checks and fault/reset cancellation. It is not implemented in
the SWG1 candidate and is not an observed speedup.

The shared repair's physical-optimization checkpoint improves to WNS
-0.032 ns, but a subsequent global `route_design` reports a worse intermediate
result. The new `post-route-preserve` and `post-route-retime` driver modes
validate the completed post-route physical-optimization result directly,
without that additional global reroute. They retain the same full-route,
setup/hold, clock, reset, CDC and DRC acceptance gates. AMD documents that
post-route `phys_opt_design` already reroutes its changed nets and supports
iterating physical optimization directives; see
[UG949, Iterative Flows](https://docs.amd.com/r/2026.1-English/ug949-vivado-design-methodology/Iterative-Flows).
No intermediate slack value qualifies an image for configuration.

That global reroute ultimately recovers from its worse intermediate estimate:
its final result is WNS -0.025 ns, WHS +0.025 ns. The worst remaining path is
the MAC result FIFO's synchronized reset to a distributed-RAM write enable;
the previous worst PCIe path is no longer the global worst. This result is
still rejected. A preserve-mode physical optimization now uses this completed
checkpoint, while the alternate-retiming experiment uses the earlier refined
checkpoint. These are distinct, source-bound attempts, not repeated synthesis.

Alternate retiming of the earlier refined checkpoint removes the MAC setup
violations, leaving two PCIe RX-BRAM data endpoints at -0.032 and -0.001 ns.
The `pcie-critical-route` experiment accepts only one to eight negative paths
ending on those data pins, each within 0.1 ns; it rejects clock nets and other
endpoints. It reroutes only the selected data nets for minimum delay, then
applies all ordinary complete-route, setup/hold and physical acceptance gates.
This use of `route_design -delay -nets` follows
[AMD UG835](https://docs.amd.com/r/2026.1-English/ug835-vivado-tcl-commands/route_design?contentId=RAbdBMPIdYZxhfjOkWNinw).
It does not change clock periods or add timing exceptions.

The targeted PCIe reroute passes setup at +0.005 ns but fails hold at
-0.092 ns and is rejected. The preserve-mode optimization of the other
completed checkpoint passes both setup and hold (+0.009/+0.025 ns), then
passes finalization and generates the shared image. No timing exception was
added and no clock target was relaxed to obtain this result.

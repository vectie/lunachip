# E141 DDR address alignment and timing closure

Status: **PASS**, 2026-11-22. `carry-retime-v1` is physically qualified,
programmed on `.191`, and runs complete resident Qwen3-0.6B at
**7.764794490305267 tokens/s**, up **7.807707%** from the published
7.202448419762424 baseline. All 72 full-logits comparisons pass byte-for-byte.
The independent reopened audit passes setup +0.003 ns and hold +0.030 ns.
The 10 tokens/s target remains unmet. Earlier experiments and exact baselines are recorded in
[PBLAZE3_MATRIX_E14.md](PBLAZE3_MATRIX_E14.md).

## Measured reason for the change

The best completed lookahead implementation misses setup by 0.020 ns. Its
critical DDR width-converter path starts at a seven-bit byte-position counter,
crosses two carry cells, then reaches a 1024-load control network. Local source
register copying, physical pin exchange and routing changes did not close it.
The separate control-replication routing trial also failed setup, as recorded
below; the older placement experiment was stopped.

The bridge already rejects misaligned burst requests and row strides. Scalar
AR addresses are explicitly aligned to the bus width; streamed AR addresses
come from a full-width state register. Their low seven bits are zero whenever
ARVALID is asserted, but that protocol invariant is not a constant connection
at the module interface. Explicitly exposing it may simplify the downstream
generic converter. The size of that simplification and timing improvement
must be measured; neither is assumed.

## Proof before implementation

`scripts/pblaze3-e14-alignment-proof.mbtx` consumes the hash-pinned, unchanged
production lookahead bridge and replaces only the proof harness. All source
flags, addresses, headers, AXI responses, health and stalls are unconstrained.
The harness supplies two initial reset edges and asserts ARVALID implies
ARADDR[6:0] is zero. It has no request-family assumptions.

Pinned Yosys 0.68 / ABC PDR proves the property in 17 seconds, unbounded in
time, in `closure/alignment-positive-v1`. The negative control falsely requires
256-byte alignment; it produces an ARVALID counterexample at step 4 in
`alignment-negative-v1`, with its complete VCD. The pinned gate receipts pass.
These are address-safety results, not liveness, complete functional or physical
qualification claims.

The physical board export adds explicit `wire` qualifiers to ports relative
to the formal export. A second pair, `alignment-board-positive-v1` and
`alignment-board-negative-v1`, runs the same unrestricted property directly
on the hash-pinned physical `bridge.sv`. The positive proof passes unbounded
in 6 seconds; the negative control fails as intended at step 4 in 8 seconds,
with its complete counterexample. Both gate receipts pass.

## Intended implementation and acceptance

Only the opt-in `lossless_e14` bridge profile will explicitly zero the low
bus-address bits of the selected streamed AR address. Address validation and
all internal state transitions remain unchanged; every valid transaction has
the same address. Other profiles retain their existing emitted logic.
FP32 product rounding and ordered accumulation are untouched.

The changed bridge requires fresh emitted RTL, strict native checks and tests,
bridge safety/negative proofs, independent replay, full-system/vendor replay,
pinned synthesis and complete routed setup/hold checks. The existing
lookahead receipts apply only to their immutable original bundle. Before
programming, independently reopen the accepted checkpoint and audit its
source identity, clocks, reset boundary and timing. Then run resident full
Qwen3-0.6B over PCIe, compare complete logits to the original golden data,
and report actual tokens/s, cycles, weight waits and physical/equivalent
bandwidth against the 7.202448419762424 tokens/s baseline.

Implementation is present in `targets/pblaze3_axi/bridge.mbt`. `moon info`,
formatting, strict native checking/building, pinned Yosys and complete-system
Verilator replay pass. The bridge's independent LunaWave/Verilator replay and
its expected-failing step-9 negative control also pass. Vendor XPM replay passes
both the focused SWG1 suite and the E141 matrix/reset suite, including the raw
BF16 fallback. The 40-step positive bridge proof passes in 1222 seconds. Full
strict native regression passes all 1432 tests. Vivado synthesis and optimization pass;
the completed physical trials are recorded below. The exported core is
byte-identical to the earlier lookahead core.

The optimized netlist does **not** yet demonstrate the intended converter
simplification. `aligned-route-v1/alignment-netlist.txt` shows all seven
`current_word_1` flip-flops and both next-word carry cells still present. The
seven AR address bits at the converter are driven by the UI register slice,
after the asynchronous FIFO, rather than constant nets. The source-level
invariant is proved, but its intended physical benefit remains unestablished.
The read-only inspection is inserted before placement by
`scripts/pblaze3-e14-aligned-route.mbtx`; all original route, clock, reset and
setup/hold acceptance gates remain unchanged.

An independent physical trial will reuse the same optimized checkpoint and
apply `CARRY_REMAP=2` only to the converter's two `next_word0` CARRY4 cells.
AMD documents [short-chain remapping](https://docs.amd.com/r/en-US/ug912-vivado-properties/CARRY_REMAP)
and [property-only optimization](https://docs.amd.com/r/2026.1-English/ug835-vivado-tcl-commands/opt_design).
The driver will require exactly those two cells to disappear and the sequential
cell count to remain unchanged before ordinary placement/routing. This does
not change canonical RTL, floating-point arithmetic, clocks or timing
exceptions. Its timing benefit is unmeasured; it needs the same independent
reopened audit as any candidate.

`carry-route-v1` stopped before changing the netlist because its checker treated
an unset `DONT_TOUCH` property as a Tcl Boolean. The corrected v2 explicitly
accepts unset/false values. V2 completes the scoped transformation: the total
CARRY4 count falls from 6199 to 6197, and all 204122 sequential cells remain.
It then completes ordinary placement/routing using the same aligned RTL and
validation receipts, with setup **−0.135 ns** and hold **+0.030 ns**. The worst
path remains DDR `current_word_1[0]` to a data-register enable, now with eight
LUT levels and 4.740 ns data delay, including 4.173 ns routing. This image is
not programmed. `carry-retime-v1` applies the existing guarded post-route
retiming repair to its retained checkpoint.

`carry-retime-v1` reaches setup **+0.003 ns**, hold **+0.030 ns**, TNS zero
after complete physical optimization. Final route/clock/reset gates and
bitstream generation pass at 02:38:50 UTC on 2026-11-22. Bus-skew and pulse-width
reports contain no violations. `carry-retime-audit-v1` independently reopens
the accepted checkpoint, reproduces those setup/hold values, and passes the
reset boundary and registered three-stage monitor CDC checks. The source and
functional receipts are the aligned profile, not the older lookahead one.

The accepted DCP hashes to
`0c8b854ab9c1b06bd74585dc5407fd1d15f7d9a940759e4bdd397fbc32188cc3`;
the bitstream hashes to
`9387a165ff926a49359d843124d22900ad1c9fc8c0532b82e6c61f95bbbe1b4d`.
The final hierarchical report lists 131471 LUTs, 177706 flip-flops, 132 DSPs
and 392.5 BRAM36 equivalents. The 3 ps setup margin is small; report it as
the actual routed result, not extra frequency headroom.

The host safely quiesces BDF `0000:b3:00.0`, then the gated programming driver
loads the bitstream through Digilent `261020153153` at 30 MHz. DONE is asserted
and CRC error is zero. JTAG refresh reports the debug hub absent; this is
retained in `candidate-program-v1.console` and does not establish ILA capture.
PCIe rescan succeeds as `10ee:7024`, subsystem `7a31`, Gen2 x8. The complete
resident E141 model run starts over PCIe after the successful rescan.

A third physical trial will apply this same two-cell remapping to the older
best lookahead checkpoint (setup −0.020 ns, hold +0.015 ns). It will use standard
placement on the partially placed netlist, then preserve existing routes and
finalize/reopen before all acceptance checks. It requests no licensed
incremental checkpoint or Advanced Flow ECO feature. Its source bundle and
validation receipts must remain `lookahead-board-v2`, `lookahead-validation-v1`
and `lookahead-xsim-v1`; the aligned-source receipts cannot qualify that image.
The experiment is a physical mapping alternative, not a new arithmetic change.

`lookahead-carry-placed-v1` stops because Vivado reports `Opt 31-512`: the placed
carry chain has physical constraints that prevent remapping. The strict scope
check correctly rejects the unchanged cells. A fresh v2 logs and releases
only these two physical locations and successfully remaps the two carry cells.
Clock constraints, timing exceptions, other placements and `DONT_TOUCH`
properties remain unchanged. `lookahead-carry-placed-v2` then fails placement's
high-utilization precheck (`Place 30-4`); it produces no accepted image. Its
mapping checkpoint is retained. `remap-probe-v2` identifies eleven unplaced
LUTs (one of the twelve generated cells was removed in post-optimization) and
vacant nearby BELs. The first probe's `IS_PLACED` filter was inconclusive;
v2 uses explicit empty `LOC` and reports actual BELs. `local-remap-route-v1`
places exactly those eleven LUTs and preserves the remaining placement and
routes, then finalizes and reopens the checkpoint before the original gates.
It requests no utilization-check override. Both helpers compile natively on
`.191`; this experiment uses the older lookahead bundle and its exact receipts.
The eleven-LUT placement and inventory checks pass, but finalized/reopened
timing regresses to setup **−1.404 ns**, hold **+0.015 ns**. The experiment is
rejected and not used as a subsequent repair input. No board image is changed.

`aligned-route-v1` completes routing with setup **−0.233 ns** and hold
**+0.039 ns**. Its worst path is now the PCIe request-length to sequence-return
logic, with 4.053 ns data delay (3.259 ns routing). The next reported failing
path is bridge state to a control-register enable. `aligned-retime-v1` applies
the existing guarded `AlternateFlowWithRetiming` repair to this new checkpoint.
The failed aligned image is not programmed. This trial alone does not
establish closure; the qualified result combines carry remapping and retiming.

`aligned-retime-v1` finishes with setup **−0.059 ns**, hold **+0.039 ns**,
TNS −0.384 ns. Eight failing endpoints remain, all at 250 MHz PCIe: seven
request-length/sequence-return paths and one receive-ID/LUTRAM path. Core and
DDR setup pass. The retained checkpoint SHA-256 is
`d5384156a23fce9863dce1d5162bd07dd9300c65eb72a6c99a7a1ca05ea7c31a`.
`pcie-pin-probe-v1` inspects the two slow LUT6 inputs and every alternative
input's setup/hold margin, without editing the checkpoint. A pin reassignment
is considered only after checking those measured margins and logical identity.
The probe finds three critical inputs in the first LUT (−0.006/−0.059/−0.045 ns),
so exchanging its fastest pins alone cannot establish closure. The second LUT
has a potential spare input with +0.115 ns margin. V2 also records nearby free
BELs, but no PCIe relocation or pin swap is implemented: the independent
`carry-retime-v1` candidate reaches nonnegative timing first.

`aligned-board-v1/SHA256SUMS` hashes to
`5aa494835ca982c882bef21ad21d7cffe09b5b70ad48889ce0cac93e21cf5629`;
its bridge hashes to `0f0f08695fe06c1750c7aea9a91cbe2b2786388596379ec96f505ce802e44f89`.
Compilation and all validation remain on `.191` and its existing VM.

## Complete-model result

The collector `scripts/pblaze3-e14-result.mbtx` returns PASS in
`/work/builds/pblaze3-matrix-20261121-a1/e14-result-v1.json` on `.191`.
The fresh paired raw-BF16 baseline reproduces the published result within
0.03%. Both images use a 120 MHz scheduler, 300 MHz 64-lane ordered MAC,
200 MHz MIG and PCIe Gen2 x8. The following comparison uses that fresh pair;
the separate published baseline is 7.202448419762424 tokens/s.

| Metric per output token | Paired raw BF16 baseline | Exact E141 |
|---|---:|---:|
| End-to-end tokens/s | 7.200333486 | **7.764794490** |
| Host elapsed time, ms | 138.882456 | **128.786409** |
| FPGA start-to-done cycles | 16,252,240.375 | **14,822,496.875** |
| FPGA start-to-done time, ms | 135.435336 | **123.520807** |
| Exclusive weight-bank wait, ms | 27.024798 | **15.106717** |
| Physical matrix weight bytes | 1,191,968,768 | **1,042,972,672** |
| Physical matrix bandwidth, GB/s | 10.872106 | 10.673413 |
| Physical matrix bandwidth / 12.8 GB/s peak | 84.938325% | 83.386041% |
| Physical weight bandwidth over wall time, GB/s | 8.582573 | 8.098468 |
| Physical weight bandwidth over wall time / peak | 67.051349% | 63.269285% |
| Logical BF16-equivalent matrix throughput, GB/s | 10.872106 | **12.198187** |

The measured gain is **7.839373%** against the paired run. FPGA cycles fall
8.797209%; weight wait falls **44.100536%**, saving **11.918081 ms/token**.
Physical bus utilization does not increase: compression moves 12.5% fewer
bytes. The gain comes from delivering the same BF16 values with less traffic;
decompressed BF16-equivalent throughput is not physical MIG bandwidth.

Six headline trials per image produce 24 measured outputs: fixed `Hello`
prompt, batch one, four positions per trial (first prefill output plus three
decode outputs). Candidate trial rates range from 7.738485 to 7.788780 tokens/s.
The separate 12-output diagnostic run reads MIG counters and is excluded from
the headline. All timed runs reuse resident weights and programs, issue one
start per token, and upload **zero weight bytes**. Preparation, cold upload,
warmup, full-logits readback, filesystem evidence and reference execution are
outside the timer. Host dispatch, embedding input and token readback remain
inside it. E141 supplies a host-generated 4096-byte FP32 embedding because
the tied embedding/output weights are encoded; the raw baseline uses its
4-byte indirect BF16 embedding pointer. Their input transport differs, and
the candidate's full host cost is included. These are short-context results,
not a long-context or concurrent-serving throughput claim.

Every one of the **72 complete logits buffers** (36 baseline and 36 candidate,
including diagnostics) matches the original golden bytes: **151936 FP32
entries per output**, without a tolerance. The additional framework equation
reference checks are separate from this exact comparison. The 197 actual
model matrices also pass complete encode/decode roundtrip checking. Original
BF16 bits, separately rounded FP32 products and ordered FP32 sums are retained.
LunaFlux strict checking and all 5551 tests pass; LunaChip's strict checking,
1432 tests, bridge formal/negative gates, independent simulator replay,
full-system Verilator and vendor XPM replay pass for the accepted source.

E141 still allocates a 1024-byte slot for 896 payload bytes plus 128 bytes of
padding. It saves matrix-read traffic, **not model allocation or cold-upload
size**. Zero/subnormal/nonfinite or otherwise unrepresentable weights are
rejected for this encoding; raw BF16 remains available.

## Remaining bottlenecks toward 10 tokens/s

The separate MIG diagnostic reports matrix-scope payload duty **89.863926%**
(baseline 90.764707%). Its 90.672913 ms scope contains 81.482240 ms of payload,
8.760487 ms with an accepted read outstanding but no response, and 0.430187 ms
with neither response nor outstanding read. Scoped response backpressure is
zero; maximum observed outstanding MIG reads is eight, ending at zero with
zero protocol errors. Physical byte accounting matches exactly. AR-blocked
time overlaps payload transfer and must not be added as another exclusive
stall. These are AXI UI observations, not direct DDR command-bus counters.

The exclusive matrix issue budget remains **9,312,256 cycles / 77.602133 ms**,
row writes **4.133333 ms**, and `other_core` **17.791975 ms**. Instruction loading
is **1.466892 ms**. Compression primarily removes weight waiting; it does not
remove these costs. End-to-end time still needs to fall **28.786409 ms/token**
to reach 100 ms/token. Eliminating all remaining measured weight-bank waiting
alone would leave about 113.68 ms/token under a fixed-other-cost assumption.
The next measured optimization should therefore combine issue/supply overlap
with matrix issue or inference-path reductions; simply presenting the 81.482240
ms ideal payload floor as a whole-model limit would be incorrect. Further
frequency changes require a new physical design: this image has only 3 ps
reported setup margin.

The board is left running the qualified E141 image with weights/programs
resident. No new ILA waveform is claimed. Small comparison JSON files are
mirrored under local `artifacts/pblaze3-matrix-20261121-a1/`; recovery evidence
is indexed by `docs/evidence/pblaze3-e14-20261122.json`. It retains the model
and software hashes, exact source snapshots, emitted RTL, proof inputs/traces,
timing reports/checkpoints, bitstream and all logits on `.191`'s archive HDD.
Compiler caches and regenerable host executables stay on NVMe outside the
archive; earlier sealed evidence is not modified.

The older `lookahead-netdelay-v2` experiment was deliberately stopped with
SIGTERM, exit 143, during prolonged placement optimization to prioritize
this proved source-level candidate. It has no final timing result and is
not classified as a completed STA failure. Its original optimized input,
partial logs and cancellation record are retained.

`lookahead-control-replication-v1` completed routing and failed setup at
−0.253 ns. The worst path goes from the width converter's `first_word` replica
to a return-pipe register enable: 5.440 ns data delay, of which 4.614 ns is
routing. Its 18 additional cells did not close timing. Reports and the console
are retained on `.191`; this candidate was not programmed.

## Local storage interruption

Mac ENOSPC temporarily prevented documentation writes. Only obsolete compiled
objects/precompiled headers were removed from its old unsealed Verilator cache.
The separate 6.8 GiB historical `pblaze3-bf16-clock-target-20261115-a1` archive
was moved to `.191`'s HDD after its original checksum inventory, outer seal and
complete streamed byte comparison passed. No archival contents were edited.
Recovery mappings are in `docs/evidence/mac-object-cleanup-20261122.json` and
`docs/evidence/mac-archive-relocation-20261122.json`. Builds and all functional
validation continued exclusively on `.191` and its existing VM.

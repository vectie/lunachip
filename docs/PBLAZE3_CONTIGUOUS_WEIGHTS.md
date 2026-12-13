# E143 contiguous weight stripes

2026-12-02, single-agent LunaFlux/LunaChip follow-up. Baseline is the accepted
STORE1 image, 8.818470132 tokens/s and 32.216598611 ms weight wait/output.
The qualified E143 image measures 9.149921248 tokens/s (+3.758601%) on `.191`,
with all 24 complete logits vectors byte-identical. The 10 tokens/s target
remains open. The board is left running this image with weights/programs resident.

## Hypothesis and bounded scope

The current 256-column stripe visits paired-row slots at 2/4/6 KiB pitches.
Reorder slots at cold preparation so the complete stripe is contiguous in
DDR. Keep each slot's exact 896-byte E14 payload and 128-byte zero padding,
two adjacent rows per slot, 16 contexts, 256-column bank ownership, arithmetic
order, 1 KiB logical bursts, and 150/300/200 MHz clocks. A logical stripe has
`group_rows / 2` slots. Its offset is `stripe * group_rows * 512` bytes; pair
`p` is at `offset + p * 1024`. Group bytes remain `group_rows * K * 2`.

This isolates physical address locality from the proposed 64-column scheme,
which would quadruple bank switches. No first-fill payload reduction is
claimed here. The current matrix phase is 96.061819 ms versus an ideal
81.482240 ms continuous-payload floor. This difference is not an achievable
speedup promise. Test one coherent candidate; retain a non-win if measured.

## Versioned interface

Use a new opt-in descriptor flag 5 and layout identity
`e14-context16-k256-contiguous/v1`. Legacy flag 4 and all legacy profiles keep
their byte identities. A contiguous-only core rejects flag 4 matrices, and
an old core rejects flag 5. Residency includes the layout identity so old
DDR contents cannot be reused under the new interpretation.

Add exactly two opt-in transport headers: `0xfa000400` (32 logical 1 KiB
slots) and `0xfe000400` (512 slots). Physical reads remain 896 bytes/slot.
Only aligned read/line/burst/wide requests may use them. Check the complete
logical reserved extent against the 2 GiB aperture, including padding;
unknown headers retain fail-closed behavior. Response counts and ownership
remain the original eight decoded packets per logical slot.

The loader advances smaller requests by 32768 bytes. The eager next-stripe
base advances by `group_rows * 512`, and the following row group by the
original full group stride. No weight is read twice and no compute/bank
release/retirement ordering changes.

## Gates and evidence

All builds, checks, simulation, synthesis and implementation run on `.191`
or its existing VM. Mac is editing and transport only. Require independent
packer inverse and complete model round trip; legacy byte identity; canonical
core/controller/bridge tests with boundary, backpressure, failure and reset;
pinned emitted RTL/vendor replay and synthesis; explicit new request-bound
proof; complete source freeze; physical setup/hold/reset/CDC/DRC acceptance.
Only then program the candidate. Run the same six resident four-output
`Hello` trials, one START/output, zero timed weight uploads, all 24 complete
151936-entry FP32 logits byte-for-byte outside timing. Compare actual tokens/s,
total cycles, weight waits, matrix and whole-output useful weight bandwidth.
Archive unique inputs, results and unsuccessful attempts; exclude compiler
caches. The 10 tokens/s target remains open until measured.

## Qualification progress

Campaign: `.191:/work/builds/pblaze3-contiguous-weights-20261202-a1`.
`export-v3` and `board-v3` are the current candidate. Initial exports v1/v2
correctly failed the canonical emitter's unreachable-node check: an unused
legacy half-row register and unused legacy header expressions were still
constructed. The opt-in generator now omits those nodes. Old-layout core,
controller and bridge RTL **and** canonical IR remain byte-identical to the
accepted STORE1 board; `board-v3/contiguous-source-identity.json` records this.

Completed before physical acceptance:

- `model-proof-v1.json`: independent inverse of all 197 matrices, all
  1,191,968,768 original BF16 bytes exact, unchanged physical payload volume.
- `plan-v1.json`: five complete positions, 28 program chunks, 890 matrix
  descriptors; only descriptor flags change 4 to 5. Constants and STORE
  plans remain exact.
- `replay-v1/PASS`: pinned Verilator complete integration replay, including
  2048-row matrices at K=1024/2048/3072, no repeated slots, exact ordered
  results, reset with outstanding work, row-write counts, vector operations,
  transactional STORE success/error/health loss and II=2 reduction.
- `yosys-v1/PASS`: pinned core/controller/bridge synthesis checks.

`bridge-gates-v1/PASS` also completed: all 68 request-input bits, the 73-bit
extent equivalence check, exact-production-RTL bridge safety through 40
edges, independent response replay, and required negative counterexamples.
`identity-v1` binds that fresh bridge proof and the unchanged arithmetic/STORE
proof leaves. `xsim-v1/SIMULATION_COMPLETE` also passes vendor XPM replay,
including complete matrices, reset and transactional STORE cases. Both native
phase gates pass (LunaChip 1483/1483, LunaFlux 5561/5561), and functional source
inventories match the frozen inputs. `digital-receipt-v1` binds all these gates.
The first physical route passes setup (+0.010 ns) and hold (+0.031 ns), but
its reset provenance gate rejects a new Vivado metadata combination. The
read-only qualification described below resolves this, and independent
physical audit and complete model measurement now pass.

The optimized checkpoint SHA-256 is
`8a3b14f04e43b603e99cd3f572e558edf3f7968e57cdb31af7a336e90757bb20`;
the immutable physical source inventory is
`06ef8568abbf2cac6f0bf3074ad263fd3ab4b9c6757d7a91851a301a8854ec8b`.
Routing reuses that completed optimization at 150/300/200 MHz.
The routed candidate uses 135,243 LUTs, 191,006 FFs, 391 RAMB36 plus three
RAMB18, and 138 DSPs. Relative to the accepted STORE1 image this is +57 LUTs,
-19 FFs and unchanged BRAM/DSP counts; the new address layout does not require
another weight buffer.

`accept-v2` generates the bitstream after complete reset, timing and DRC
acceptance. Bitstream SHA-256:
`8932c5ee6a2a462bfd31ee31cf5192bf4c653b12f40ba08335ff719142cdd96b`;
accepted checkpoint SHA-256:
`1fa893a6bf3e5056a4a194990410124560c9d05a325c5c18e4a8729799911495`.
The host recovery copy is `physical-v1`; its copied `.Xil` directory was
verified empty and removed with `rmdir` (no files removed; recreatable as an
empty directory at `/work/builds/pblaze3-contiguous-weights-20261202-a1/physical-v1/.Xil`).

`audit-v1` independently reopens the accepted checkpoint and passes complete
route/setup/hold, reset replica equivalence, reset boundary and CDC checks.
Programming via cable `261020153153` at 30 MHz reports DONE=1, CRC error=0
and the exact bitstream digest above (`program-v1.console.log`). The `.191`
PCIe device `0000:b3:00.0` returns as `10ee:7024`, Gen2 5 GT/s x8, with
the existing XDMA device permissions. Hardware Manager reported that the
debug hub was not detected during JTAG refresh; this campaign uses PCIe
execution counters and does not claim a new ILA waveform qualification.

### Read-only reset replica qualification

`route-v1/routed-candidate.dcp` SHA-256 is
`beefac24e40acc4c6ed2017a14076de4069e773d21fafab13051082c594fe99c`.
The inherited gate recognized `FANOUT_OPT` and `FANOUT_OPT PLACEMENT_OPT`;
the observed `user_reset_out_reg_replica` carries
`FANOUT_OPT CRITICAL_CELL_OPT`. This is a qualification failure, not a reason
to waive the reset boundary checks. Preserve the unsuccessful route record.

`reset-proof-v1` resumes only that exact checkpoint. It validates the first
replica's input nets and properties, then correctly rejects a later replica
with `CRITICAL_CELL_OPT` provenance. The first error had hidden the remaining
replica inventory; the initial one-replica assumption was premature. Preserve
`accept-v1` as an unsuccessful qualification attempt. `reset-inspect-v1` now
enumerates every related output/internal reset register and every complete
reset-fanout endpoint before generating the final exact-set qualification.
The inspection passes all input-net comparisons: thirteen output-reset
replicas (un-numbered and `_1` through `_12`) and no internal-reset replica.
`reset-proof-v2` binds this complete inventory, each exact replica name and
its observed optimization combination. It verifies parent, origin, FDPE type, initial value,
input-polarity properties and all `C/CE/D/PRE` nets against the original. The
complete reset-fanout and synchronizer checks remain, with independent reopened
audit and an explicit programming gate. No timing exception, netlist change,
clock change, repeated synthesis or repeated routing is introduced.

### Metadata correction without a repeated build

The frozen `board-v3` inherited the old E142 capability label and the old
bridge-identity/proof fields from its source bundle. Its actual RTL exposes
E143, and the new encoding/flag fields were already correct. Old embedded
bridge proof files are **not** evidence for this changed bridge. Fresh
`bridge-gates-v1` and `identity-v1/metadata-notes.json` supersede those inherited
labels; the integrated replay reads capability `0x45313433`.

The preparation script now writes E143 metadata, marks the bridge changed,
and excludes stale embedded bridge certificates. `metadata-delta-v4` verifies
every other input, including RTL, IR, constraints, build scripts and testbench,
byte-for-byte against `board-v3`. It retains the corrected metadata and exact
reconstruction recipe without rewriting any physical/simulation evidence or
claiming a second build. The full `board-metadata-v4` copy is temporary and can
be reconstructed from the retained physical source plus this delta.

The accepted image was also remeasured without a model upload while the new
build ran (`baseline-run-v1/performance.json`): 8.806171031 tokens/s,
113.556731583 ms/output, 16,861,124.458 cycles/output, 32.216904167 ms weight
wait, 84.822457670% matrix useful-payload bandwidth and 71.754654140%
whole-output useful-payload bandwidth. All 24 full logits match. Compared
with the original 8.818470132 run, hardware time differs by only 37.333
cycles/output; the approximately 0.14% host-throughput difference is mostly
outside FPGA execution. Preserve both baselines when reporting the candidate.

### Operator fixture integration fix

The first physical attempt, `candidate-run-v1`, stops before model-weight
upload or timed inference: the runner still selects the old E142 operator
fixture. Its flag-4 matrix is correctly rejected by the E143-only core.
The observed status/error/sequence is `9/1/1`. Preserve this failed attempt;
it is not a throughput result. `legacy-qualification-recovery-v1` records
that attempting a single HALT did not clear this latched failure, so the same
qualified bitstream is reloaded (`program-v2.console.log`).

`qualification-e143-v1.json` permutes the existing 64x1024 matrix slots into
the contiguous layout and changes only its matrix flag 4 to 5. An independent
coordinate inverse checks all 65,536 BF16 coefficients and zero padding;
every scalar descriptor/asset and every expected output remains unchanged
(`qualification-e143-proof-v1.json`). The benchmark runner now requires an
explicit E143 fixture for E143 images and includes its digest in the run
inputs. No RTL or compiled LunaFlux implementation changed. The corrected
full-model attempt is `candidate-run-v2`.

## Measured result

`candidate-run-v2/PASS`, `measured-v1.json` and `detail-v1.json` are the accepted
results. Same short `Hello` prompt, six resident four-output trials, one START
per output, 150/300/200 MHz, PCIe XDMA, and unchanged 1,042,972,672 physical
weight bytes per output. Both timed runs upload zero weight bytes and reuse
resident programs. All 24 complete 151,936-entry FP32 logits vectors match the
retained reference byte-for-byte outside timing.

| Metric per output | STORE1 baseline | Contiguous E143 |
|---|---:|---:|
| Actual tokens/s | 8.818470132 | 9.149921248 |
| Host elapsed ms | 113.398354250 | 109.290558125 |
| FPGA START-to-DONE cycles | 16,861,087.125 | 16,253,827.083 |
| FPGA START-to-DONE ms | 112.407247500 | 108.358847222 |
| Matrix phase ms | 96.061819444 | 92.014481667 |
| Weight wait ms | 32.216598611 | 28.170585833 |
| Weight wait without response ms | 28.548622778 | 24.499841944 |
| Matrix useful physical weight GB/s | 10.857307076 | 11.334875262 |
| Matrix useful bandwidth / MIG peak | 84.822711532% | 88.553712985% |
| Whole-output useful bandwidth / MIG peak | 71.854869975% | 74.555607912% |

The change saves 607,260.042 FPGA cycles (4.048400 ms) per output. Weight wait
falls 4.046013 ms and no-response weight wait falls 4.048781 ms; the measured
gain is almost entirely reduced weight stalls. These counters do not identify
individual DDR row misses or bank conflicts. Payload bandwidth percentages
divide useful weight bytes by 12.8 GB/s; they are not total DDR bus occupancy.
All six new trial rates lie between 9.133779 and 9.157404 tokens/s.

`measured-current-baseline-v1.json` also compares against the contemporaneous
8.806171031 run. Preserve both comparisons; this was not a randomized A/B test.
The separate state and opcode breakdowns in `detail-v1.json` reconcile exactly
but overlap each other and must not be summed. `other_core` remains 8.313380 ms,
including stream issue 3.422347 ms, ordered-reduction gaps 1.908207 ms, STORE
staging 1.395200 ms and scratch writeback 1.047327 ms. Those are measured costs,
not promises of removable latency. Reaching 10 tokens/s still requires saving
9.290558 ms/output; further weight-stream and fusion work remains justified.

Performance report SHA-256:
`1d0bca733316962269c89485ada0bcf00d636a178576c5eece7a33afa4cf853f`.
Future warm runs must use this E143 board bundle and the explicit
`qualification-e143-v1.json` with the existing qualified PCIe bridge/helper;
the runner supplies `PBLAZE3_CONTIGUOUS_WEIGHTS=1`. The legacy layout remains
the public default and must not be used to interpret these resident weights.

## Recovery and retained sources

The campaign root on `.191` is
`/work/builds/pblaze3-contiguous-weights-20261202-a1`. The final
`source-final-v1` supplement verifies every compiled source against the tested
`source-v1` snapshot and retains only subsequent documentation and automation
changes. Restore its recorded source ancestry before applying the supplement.

The HDD recovery destination is
`/mnt/lunachip-archive/pblaze3-contiguous-weights-20261202-a1/campaign`.
Its parent `verification.json` is the completion receipt: the archiver requires
unchanged source inventories, equal complete file inventories, byte-for-byte
file comparisons and an independent SHA-256 check. External model/toolchain
and earlier proof/source dependencies remain at their documented locations.
The temporary full `board-metadata-v4` copy is excluded only after verifying
its complete reconstruction from retained `board-v3` plus `metadata-delta-v4`;
the recovery recipe and original failed attempts are retained. No source or
build files are deleted by archival.

Before archival, the copied empty directory
`/work/builds/pblaze3-contiguous-weights-20261202-a1/audit-v1/.Xil`
was inspected and removed with `rmdir`, like the empty `physical-v1/.Xil`
directory recorded above. Neither contained files or unique inputs. Their
recovery is simply recreating the empty directory; they are not evidence or
compiler caches to retain. All validation and compilation remained on `.191`
or its existing VM; the Mac holds edits and small report copies only.

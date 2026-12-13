# E142 early weight-bank reuse

2026-11-29. Single-agent follow-up to `PBLAZE3_CONTEXT16_K256.md`.
Status: implementation, native/RTL/vendor validation, physical timing and full
Qwen3-0.6B board inference complete. Early reuse saves 1.199730 ms of weight
wait/output; observed throughput is 7.722488 tokens/s. The 10 tokens/s target
is not achieved.
All builds, simulation, synthesis and board runs belong on `.191` or its VM.

The accepted sixteen-context baseline delivers 7.701714369 tokens/s at
120/300/200 MHz. Its exclusive weight wait is 17.012205 ms/output, 1.905488 ms
above E141. The measured increase is primarily data arriving while computation
waits for a complete bank. This categorization does not by itself establish
the reason that transfer and computation overlap less effectively.

Static decoding of all 178 matrix descriptors rules out larger initial bank
loads: E141 needs 726016 initial decoded packets/output and E142 needs 725504.
Both require 9312256 matrix issue edges. The lone 384-row head tail accounts
for the small initial-load reduction; all other shapes have 1024-row-or-larger
groups compatible with the existing long read request.

The expanded plan audit also compares relative physical read addresses and
physical row counts per stripe. They are identical for **177 of 178 commands**;
each such bank still holds 262144 logical weights and needs 4096 issue edges.
The difference is the placement of result writes. For a 1024 × 1024 matrix,
E141 writes 512 rows after stripe 2 and another 512 after stripe 4; E142 writes
all 1024 rows after stripe 4. Across the full plan, **247808 write edges
(2.065067 ms at 120 MHz)** move from earlier group midpoints to later group
ends. The total number of row writes does not increase.

Earlier writes can hide ongoing weight transfer. When writes move later and
the loader waits for compute to begin before reusing a freed bank, some of
that overlap is lost. This explains why traffic volume and matrix issue count
can remain unchanged while exclusive weight wait rises. The 2.065067 ms is
a static relocated-duration quantity, not a claim that all of it becomes a
stall or that the new loader can recover all of it. The short 384-row command
has different grouping and is retained separately in the audit. Evidence:
`/work/builds/pblaze3-context16-prefetch-20261129-a1/wait-plan-v3.json`.

The existing loader starts the following stripe only when the current stripe
begins computation. It therefore retains a read-only weight bank through MAC
drainage and, at group boundaries, all result writes. Once the other bank is
full, DDR cannot use the bank whose last weight read has already completed.
E142 writes 1024 rows at each full-group boundary, versus E141's 512. The
controlled board experiment below recovers about 63% of the 1.91 ms regression
by changing this ownership rule. It does not attribute the entire regression
to that rule or assume the remaining difference is removable in the same way.

The candidate keeps the exact E142 paired weight encoding, AXI bridge, MAC
arithmetic and ordered per-row FP32 accumulation. It separates loader progress
from compute progress with a private row/group/K cursor and one full flag per
bank. The last accepted synchronous weight read releases its bank. The loader
may then fill that bank while MAC results drain or the other bank computes.
A compute stripe still begins only after its complete bank has been committed;
partial-bank consumption is outside this candidate's scope.

Safety requirements: never overwrite unread weights; never repeat/skip a
physical slot; preserve request payload under backpressure; hold ready banks
until their final weight read; flush ownership on reset/fault; never prefetch
past the admitted matrix; preserve all stripe/group/tail addressing and BF16
bits. E142 capability and LunaFlux residency encoding remain unchanged because
the wire contract and weight layout do not change. The candidate has an explicit
export option and does not change the default profile.

The native export mode is
`export-inference-ordered-array-fast-scheduler FRESH_DIR fused-swiglu-reduce2-e142-prefetch`.
Its public generator option is `eager_stripe_prefetch=true`, requiring
`context16=true`; the default is false. The board preparation driver records
`weight_bank_release=last-synchronous-read` in the checked job manifest and
retains the accepted E142 clocks and PCIe/DDR gates. Use the `.191` toolchain
and `scripts/pblaze3-prefetch-prepare.mbtx` to prepare a physical bundle; a raw
digital export is not an accepted board image.

Validation includes deterministic scheduling tests that deliberately hold
MAC retirement, full independent RTL replay with exact outputs/byte counts,
native phase gates, pinned Yosys/formal checks and complete physical timing
acceptance before programming. Board measurement uses resident weights/programs,
one start per output, the same six-trial/four-output workload, full logits outside
timing, and physical weight bytes rather than decoded-equivalent bandwidth.
The 7.701714369 E142 and 7.764794490 E141 results remain immutable baselines.

The exact exclusive weight-wait counter remains `bank - handoff`. With early
reuse, a future bank can receive data on the single state-18 handoff edge;
`bank_first_wait`, `bank_gap_wait` and `bank_packet` therefore describe all bank
state edges, including that overlap. They must not be summed as exclusive
stall categories. The reporting tool retains raw diagnostics, reports bounds
for outside-response-channel wait, and leaves its unavailable exact value
null for the eager profile. The uncertainty is bounded by 2284 handoff edges
per output, or 0.019033 ms at 120 MHz; it does not affect total weight wait.
A targeted accounting test covers both overlap and legacy cases. Replaying
the fresh baseline through the corrected tool preserves its existing counts.

## Fresh baseline and digital evidence

Before changing the board, six trials with four outputs each reproduced the
accepted E142 image: **7.692967014 tokens/s**, 129.988858 ms/output on the host,
15057003.791667 FPGA cycles/output (125.475032 ms at 120 MHz), and 17.012053 ms
exclusive weight wait. Matrix useful physical weight bandwidth was 10.464265
GB/s (81.752072% of the 12.8 GB/s MIG peak); over the complete host interval it
was 8.023554 GB/s (62.684018%). All 24 complete logits vectors matched the
accepted reference exactly. Weights and programs stayed resident, with zero
weight uploads during timing. Evidence:
`/work/builds/pblaze3-context16-prefetch-20261129-a1/baseline-performance-v1.json`.

The default, non-eager E142 export remains byte-for-byte identical to the
accepted export inventory. In the candidate, only the scheduler module changes;
embedded arithmetic, result storage, clock crossings and the AXI read bridge
remain identical. Pinned Verilator 5.050 replay, Yosys 0.68 checks, and fresh
Vivado 2026.1 XPM vendor replay pass. The unchanged bridge's retained BMC-40
and negative-control evidence is revalidated against its exact source hashes.
LunaFlux native phase gates pass all 5554 tests, and LunaChip's complete native
release suite passes all 1476 tests without filtering. `moon info`, `moon fmt`
and native `check`/`test --deny-warn` pass. Final source-freeze receipts verify
1703 LunaChip and 8029 LunaFlux functional files against the pre-regression
snapshot. The duplicate debug suite was cancelled only after release passed;
its partial logs remain retained and are not used as passing evidence.
The additional native ownership test holds MAC retirement to prove that a
released bank can receive the third stripe early while the unread second bank
remains protected. It checks exact weight words and all request addresses.

Identical synthetic RTL replay before/after shows:

| Matrix | Before wait edges | After wait edges | Saved |
|---|---:|---:|---:|
| 2048 × 1024 | 7501 | 6988 | 513 |
| 2048 × 2048 | 11350 | 10835 | 515 |
| 2048 × 3072 | 15196 | 14682 | 514 |

These multi-group cases now issue a weight request during result writeback;
the old scheduler issued none then. Single-group cases are mostly unchanged,
and several have small increases from synthetic response/backpressure phase
shifts (the largest is 41 wait edges for 512 × 3072). The complete 13-case
comparison retains these regressions, too. All matrices preserve exact FP32
results and physical byte counts. Synthetic replay is evidence of the overlap
mechanism, not a measurement of real DDR or a prediction of full-model speed.

## Physical acceptance

Vivado 2026.1 completed synthesis, placement, routing and bitstream generation
on the existing `.191` build VM. The first completed route had -0.087 ns setup
slack on an XDMA BRAM-to-address-adder path in the 250 MHz PCIe clock domain.
The qualified `AlternateFlowWithRetiming` pass closed timing. Independently
reopening `accepted.dcp` confirms **+0.007 ns setup and +0.020 ns hold**, complete
routing, the transport reset boundary and registered scope CDC checks.
Scheduler/array/MIG clocks remain **120/300/200 MHz**.

| Resource | Before E142 | Early bank reuse |
|---|---:|---:|
| LUT | 131790 | 131883 |
| FF | 177630 | 177740 |
| BRAM36 equivalent | 392.5 | 392.5 |
| DSP | 132 | 132 |

Accepted image (VM and `.191` host):
`/work/builds/pblaze3-context16-prefetch-20261129-a1-route-v1`.
Independent audit:
`/work/builds/pblaze3-context16-prefetch-20261129-a1-audit-v1`.

- Bitstream SHA-256: `5d68399ad9f97820e634fd2836f171535c5d99fcb33cc2b54045357a62fa37f9`.
- Accepted checkpoint SHA-256: `b9aa44cedc54c808791be864273c2657e0c9d74aef6953c1e41020319435e021`.

Original route and unsuccessful software attempts remain retained; no
acceptance constraint was relaxed.

## Full-model board comparison

The accepted image was programmed through Digilent `261020153153` at 30 MHz,
with DONE=1 and CRC error=0. `.191` re-enumerated `0000:b3:00.0` at Gen2 x8.
The privileged shell was then closed. `candidate-cold2` uploaded the model
once after reconfiguration. The earlier `candidate-cold1` stopped before
upload because the command supplied a malformed association-label length;
that rejected attempt remains retained. The corrected label is exactly the
same as the baseline manifest, and is not represented as a checkpoint hash.

`candidate-warm1` and `candidate-warm2` each ran three four-output `Hello`
trials. All 24 vectors of **151936 FP32 logits** match the accepted reference
byte-for-byte, and both commands also pass their post-timing equation-reference
checks. The token sequence is unchanged: `[9707,21806,0,358,2776]`, including
the input token. Weights and programs remain resident across commands, with
**zero timed weight uploads**, one start/output, and reference work/full logits
reads outside timing. Timed transport retains the same 4096-byte embedding and
four-byte selected-token exchange.

| Metric per output | Fresh E142 before | Early bank reuse |
|---|---:|---:|
| Actual host tokens/s | 7.692967014 | 7.722487880 |
| Host time, ms | 129.988858 | 129.491948 |
| FPGA start-to-done cycles | 15057003.792 | 14913149.750 |
| FPGA start-to-done time, ms | 125.475032 | 124.276248 |
| Exclusive weight wait, ms | 17.012053 | 15.812323 |
| Matrix physical weight bandwidth, GB/s | 10.464265 | 10.591741 |
| Matrix weight bandwidth / MIG peak | 81.752072% | 82.747977% |
| Whole-host-interval weight bandwidth, GB/s | 8.023554 | 8.054344 |
| Whole-host-interval bandwidth / MIG peak | 62.684018% | 62.924561% |

Physical payload stays **1042972672 bytes/output**, with **9312256 decoded
weight packets/output**. Matrix issue, row-write, descriptor, unary and
other-core work is unchanged. Exclusive weight wait falls by 1.199730 ms
(7.052232%); FPGA time falls by 1.198784 ms (143854.042 cycles). This close
agreement identifies improved overlap as the measured hardware benefit.

Raw `bank_packet` time falls from 14.509738 to 13.458775 ms, and raw
`bank_gap_wait` from 2.439539 to 2.293197 ms. These are bank-state diagnostics
with the handoff uncertainty described above, not an exact additive stall
decomposition for the eager profile. The historical E141 exclusive wait was
15.106717 ms; the candidate still exceeds that by **0.705606 ms**. The experiment
recovers approximately 63% of the earlier 1.91 ms increase. It does not yet
isolate the entire remaining 0.71 ms difference against E141.

The observed host gain is only 0.383738%. Trial ranges overlap: before
7.616196–7.730289 tokens/s, after 7.669699–7.782500. Host time minus FPGA time
increased from 4.513827 to 5.215700 ms/output, masking part of the 1.20 ms
hardware improvement. This difference is observed overhead, not a newly
identified hardware bottleneck; the six short trials do not establish a stable
0.38% host-speed improvement.

Ten tokens/s requires 100 ms/output, leaving **29.491948 ms** to remove from
this measured host interval. Subtracting all 15.812323 ms of weight wait while
holding other work and host overhead fixed would still leave 113.679625 ms,
or 8.796651 tokens/s. This is a conditional budget calculation, not a chip
frequency/throughput limit. Matrix issue remains 77.730764 ms and other-core
work 17.791975 ms; further progress must also change remaining work or its
overlap, rather than extrapolating this prefetch change to 10 tokens/s.

Evidence under `/work/builds/pblaze3-context16-prefetch-20261129-a1`:

- `baseline-performance-v1.json`, `candidate-performance-v1.json`: all complete
  logits hashes, six trial rates and reconciled counters for each side.
- `board-comparison-v1.json`, `result-v1.json`: comparison, cycle accounting,
  resource usage and exact accepted image/audit/evidence hashes.
- `digital-receipt-v1`, `chip-source-freeze-v1`, `flux-source-freeze-v1`:
  qualified source, native, RTL, vendor and retained unchanged-bridge proofs.
- `source-v1` and `source-supplement-v1`: source deltas over their recorded
  recovery chain, plus final documentation/tooling; no copied compiler caches.
- `program-v1.log`, `native-phase-selection.txt`, `candidate-cold1`,
  `candidate-cold2`, `candidate-warm1`, `candidate-warm2`: complete run history.

The verified candidate remains loaded with its model/programs resident. The
host bridge processes and privileged shell are closed. LunaFlux's existing
E142 adapter and weight encoding are unchanged; no LunaFlux functional source
modification is needed for this internal prefetch scheduling change.

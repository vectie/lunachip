# Remaining matrix weight supply work

完整演进与取舍见 [0.018→10.131 tokens/s 总账](PBLAZE3_PERFORMANCE_JOURNEY.md)；
后续工作见 [20 tokens/s 预算与归因](PBLAZE3_TWENTY_TPS.md)。本记录保留本轮原始条件。

2026-12-06, single agent. Builds, simulation, implementation and board runs
belong on `.191` or its existing VM. The Mac is for source editing and transport.

The accepted four-word-fetch image is the comparison point: 9.674498858
tokens/s, 103.364527 ms host time, 15,358,462.292 scheduler cycles at 150 MHz,
and 24.518409 ms exclusive weight wait per output. Physical matrix payload
is 1,042,972,672 bytes, and useful matrix bandwidth is 11.803377 GB/s
(92.213881% of the configured 12.8 GB/s MIG peak). Complete logits remain
byte-exact to the retained BF16/ordered-FP32 reference.

## Attribution before implementation

The 81.482240 ms ideal physical payload service minus the 62.081707 ms
accepted-issue time gives a 19.400533 ms rate-matching bound. It is not a
measured causal stall bucket. Likewise, the 17.711011 ms bank-packet and
6.715088 ms bank-gap counters describe overlapping stream/bank states;
they cannot independently identify the currently needed bank's data.

First collect the existing MIG/narrow/wide handshake and outstanding-read
counters in a separate diagnostic run, with the model resident. Keep these
additional reads outside the headline performance runs. Distinguish blocked
return data, an outstanding read with no return, and no outstanding request.

Compare smaller readiness units/earlier bank release against reducing
physical bytes through an exact codec. Profile actual checkpoint words in
E144's eight-row by 64-column slot order before choosing a codec. A codec
feasibility scan is neither an implemented decoder nor a speed prediction.
In particular the current AXI input is 128 bytes: an 832-byte codec still
needs seven beats unless the transport/layout also changes. No savings may
be claimed from rounded-away bytes.

## Acceptance

Choose the largest supported opportunity and document its contract before
functional edits. Preserve all BF16 bits, original per-row accumulation order,
fault/reset ownership and one read per weight. LunaFlux owns packing and
planning; LunaChip owns the published device semantics, decoder and scheduling.
New layouts need explicit capability/admission/residency identity.

Require targeted canonical and independent RTL tests, applicable formal gates,
both native phase gates, routed timing and independent image audit before
programming. Compare six four-output resident trials with the same reference,
one START/output, full 151,936-entry logits outside timing, physical bytes,
FPGA cycles and host tokens/s. Keep the 10 tokens/s target open until measured.

Campaign: `/work/builds/pblaze3-weight-supply-20261206-a1` on `.191`.
Status: accepted paired E13 hardware plus coalesced LunaFlux programs measures
10.131311682 tokens/s in six resident four-output trials. All 24 full logits
vectors match the original reference byte for byte. Final diagnostic and
recovery evidence are recorded below; this is the documented short-prompt
workload, not a throughput guarantee for other contexts.

## Diagnostic result and selected implementation

Both twelve-output diagnostic runs pass the existing core-counter reconciliation
and MIG credit/framing checks. Per output, the MIG scope contains 81.482240 ms
of accepted payload, 4.692662 ms of pending/no-return time, 0.385521 ms with no
outstanding read, and zero return backpressure. Scope payload duty is about
94.1334%; the larger complete matrix phase remains about 92.2%. Maximum observed
MIG pending reads is eight. These UI observations do not identify internal DDR
commands or prove that every pending gap is removable. The 24.48 ms scheduler
no-response count includes width/rate conversion; it is not 24.48 ms of idle MIG.

The diagnostic driver intentionally fails its final headline-performance step:
that step rejects MIG diagnostic reads. Both warm executions and their full
logit checks have already passed; retain that rejection and use separate
monitor-disabled trials for performance. The older MIG report script needed
only the current MoonBit frontmatter/import spelling to read these new logs.

The complete checkpoint scan finds only seven matrix words with biased exponent
below 96, and none above 127. Fixed E13 can retain sign, all seven mantissa bits,
and the five exponent bits for the admitted interval 96..127. Two adjacent E144
slots become one 2 KiB logical slot: sixteen rows by 64 columns, 1024 codes,
1664 payload bytes (thirteen 128-byte AXI beats) and 384 canonical zero padding
bytes. Matrix bases are explicitly aligned to 2 KiB by LunaFlux; logical group
strides, 256-column stripes, packet order and ordered arithmetic remain unchanged.
Sixteen decoded packets emerge in original order.

Use an explicit preparation-time encoding choice per existing row group
(64..1024 rows). Read and admit actual source words before choosing E13;
groups containing an unrepresentable word explicitly retain E144. Split matrix
descriptors at those existing group boundaries so one instruction has one
encoding. Never silently truncate, change precision, or interpret E14 bytes
as E13. This avoids a variable-length parser, index reads and a model-specific
hardware codebook. It also avoids disqualifying an entire large embedding
matrix because of a few exceptional values. Quantify the extra descriptors,
actual bytes and full packing round trip before physical implementation.

Opt-in paired E13 requires subtile/context16 and exposes a new capability.
Opcode 4 flag 7 selects paired E13; flag 6 keeps E144. Only 2 KiB-aligned
paired addresses are legal. Exact `fb000400`/`ff000400` requests select E13
for the existing short/full logical groups. Preserve logical response counts;
halve physical burst count, advance physical addresses by 2048 bytes and
check RLAST on the thirteenth physical beat. Poison/drain, stalled AR ownership,
reset cancellation and output stability remain mandatory. Legacy profiles
default to the original graph and capability. Encoding choices are part of
LunaFlux's prepared plan and residency identity, outside timed token execution.

## Implemented candidate and current evidence

The full production packer/inverse run checks all 197 matrices and all
1,191,968,768 original bytes. It chooses E13 for 480 row groups and E14 for
seven. Actual physical payload is 970,178,560 bytes/output, 72,794,112 bytes
(6.9795%) below the accepted E144 image. At 12.8 GB/s this removes 5.687040 ms
of ideal payload service. It is not a measured latency reduction.

The existing image was rerun before changes: 9.673492974 tokens/s,
15,358,314.667 cycles/output and 24.517518889 ms weight wait. Six resident
four-output trials checked all 151,936 FP32 logits each, outside timing.
There were zero timed weight-upload bytes. Keep this fresh result alongside
the historical 9.674498858 tokens/s reference.

Targeted canonical tests cover all 8192 E13 codes, continuous throughput,
input/output stalls, RLAST faults and reset. The integrated bridge checks
short/full logical response counts, aperture boundaries, credits, cancellation
and mixed E13/E14 requests. LunaFlux packing and typed instruction planning
tests check mixed admission, exact non-matrix instructions, complete weight
coverage, addresses and per-row computation order. A separate fixture recodes
the accepted matrix operator test and independently restores all 65,536 words.

The first controller regression checked the old LAST stimulus after advancing
the clock; checking each fully driven beat before the edge fixes that test.
The first full RTL replay then exposed an actual missing encoding bit in the
contiguous-prefetch branch of `execute.mbt`. That branch now publishes E13
tags for flag 7. A new canonical issue regression checks those tags while
stalling input, MAC credit and retirement. The original failed replay and
stopped synthesis remain in the campaign; neither was programmed. `board-v2`
is the corrected candidate. Native phase v1 was stopped before completion;
phase v2 uses a fresh frozen source snapshot. No new board speed is claimed
until all qualification and routed gates pass.

`program-plan-v1.json` checks the actual serialized programs for positions
0..3: 7887/9680/11025/12370 descriptors including HALTs, with exactly 480
E13 and seven E14 matrix groups in each position. Every admitted group occurs
once and physical bytes reconcile to 970,178,560. The changes add 309/309/309/310
descriptors versus the baseline, about 0.033 ms of 16-edge descriptor work at
150 MHz before accounting separately for program loading and matrix handoffs.

Corrected `board-v2` passes the full pinned Verilator replay, including
2048x3072 paired matrices and all retained fusion/STORE/fetch tests, and pinned
Yosys structure checks. Accelerator-only synthesis uses 100,183 LUTs and
138,104 registers, versus 96,215/136,258 before (+3968/+1846). BRAM remains
367.5 tiles and DSP remains 138. These exclude the surrounding PCIe/MIG logic
and are not final routed whole-device figures. Full native regression and vendor
replay pass; final physical qualification and whole-device figures appear below.

Fresh production-bridge gates now pass: all-68-input admission equivalence,
all-73-input extent equivalence, independent RTL bridge replay, 40-step E13
credit/framing BMC and the expected depth-9 negative counterexample. The same
new bridge also passes 40-step legacy E14 BMC. An additional fresh proof uses
the exact current E144 `fa000400`/`fe000400` fallback headers; it preserves all
assertions, symbolic address/stall/fault inputs and depth 40, and passes.
These are bounded protocol proofs plus separate exhaustive decoder tests,
not an unbounded proof of the complete Qwen implementation.

The fixed logical slots still occupy their original address span, including
canonical padding. The 72,794,112-byte saving is physical DDR read payload
per token, not a claim that model allocation shrinks by that amount.

Frozen phase v2 passes LunaChip 1494/1494 and LunaFlux 5567/5567 native tests,
with info/fmt/check and final functional-source identity checks. The fresh
identity receipt passes. Its first attempt correctly detected that a historical
manifest named the mutable `subtile_ready_test.mbt` path, which now includes
the new E13 regression. Historical qualification now binds the exact original
test from the sealed E144 source delta (same recorded SHA256); the current test
is independently bound to phase v2 and its fresh issue regression. The original
manifest and current functional source were not rewritten to hide the difference.

Vendor replay passes the complete retained scalar/fusion/STORE/fetch suite and
paired E13 plus legacy E144 2048x1024 matrices. The 2048x3072 case above is from
the separate pinned Verilator replay. The complete digital receipt includes the
fresh paired codec, mixed-format bridge and controller qualification marker.

The first complete route at unchanged 150/300/200 MHz reports setup WNS
-0.027 ns and hold WHS +0.035 ns. The failing MIG-domain path runs from the
width converter's `first_word_reg` to return-pipeline payload clock enables:
4.660 ns data delay, comprising 0.760 ns logic and 3.900 ns routing, with eleven
LUT levels. Its checkpoint is retained; post-route physical optimization then
resolves the violation as recorded below. This initial report is not acceptance.

The retained post-route optimization subsequently passes with setup WNS
+0.005 ns and hold WHS +0.035 ns at the unchanged frequencies. Complete route,
clock, reset, timing-coverage, bus-skew, pulse-width and DRC gates pass, and
`route-v2` generates its bitstream. Final whole-device usage is 140,144 LUTs,
193,310 FFs, 391 RAMB36 plus three RAMB18 (392.5 tiles), and 138 DSPs. Relative
to the accepted fetch4 image, this adds 4,635 LUTs and 1,904 FFs; BRAM and DSP
are unchanged. Independent reopening subsequently passes before programming.

## First complete paired run and instruction continuity follow-up

Independent physical reopening passes, and the bitstream is programmed at
30 MHz JTAG with DONE=1 and CRC=0. PCIe returns at Gen2 x8. The first programming
attempt stopped before hardware access because the copied digital receipt was
under a different VM pathname; restoring its recorded pathname resolves the
check without modifying the receipt or its guards.

The six resident four-output trials measure 9.965630856 tokens/s,
100.344876750 ms host time, 14,908,254.875 scheduler cycles and 99.388365833 ms
FPGA time per output. All 24 complete 151,936-entry logits vectors are byte-exact
to the original reference; timed model uploads are zero. Weight wait is
21.476964167 ms, down 3.040554722 ms from the fresh baseline. Physical matrix
bandwidth is 11.371011266 GB/s (88.836026%); whole-output bandwidth is
9.668441394 GB/s (75.534698%). Lower physical utilization is not hidden:
bytes decreased 6.98%, while end-to-end speed improved only 3.02%.

A separate twelve-output diagnostic also passes complete logits and MIG
framing/credit checks. MIG payload time is 75.795200 ms, pending/no-return
4.605793 ms, empty 0.385253 ms and blocked returns zero. Scoped payload duty
is 93.821911%, with exact physical-byte reconciliation. Scheduler-owned read
time decreases about 5.77 ms, while total FPGA time decreases only 3.00 ms.
The difference motivates examining bank/compute overlap and descriptor seams;
it is not evidence of 2.77 ms additional idle DDR.

The follow-up keeps the accepted hardware and packed weights unchanged. Within
one original matrix instruction, combine exactly two adjacent 1024-row E13
groups into N=2048 when columns and encoding match. N=2048 retains the same
1024-row physical group geometry and is already covered by fresh complete RTL
and vendor replay. Do not combine smaller groups (their low N bits would select
a different layout), cross an encoding or original-instruction boundary, or
extend to unqualified larger shapes. The intent is to retain cross-group
prefetch. Native tests and an actual serialized-program comparison expand each
merged descriptor back into original groups and compare every ordered word,
including non-matrix instructions, before the new board run.

## Accepted complete model comparison

The coalesced actual programs pass the ordered expansion comparison against
the first paired programs, with identical encoding plans and 970,178,560
physical bytes per output. They contain 304 matrix descriptors covering the
same 480 E13 and seven E144 groups exactly once. Total descriptors including
HALTs at positions 0..3 are 7704/9497/10842/12186. LunaFlux's frozen follow-up
passes info/fmt/check and 5567/5567 native tests; LunaChip's functional source
and the programmed bitstream remain unchanged from the qualified candidate.

| Metric per output | Fresh E144 baseline | E13, separate groups | E13, coalesced groups |
|---|---:|---:|---:|
| End-to-end tokens/s | 9.673493 | 9.965631 | **10.131312** |
| Host time (ms) | 103.375275 | 100.344877 | **98.703902** |
| START-to-DONE scheduler cycles | 15,358,314.667 | 14,908,254.875 | **14,659,259.583** |
| START-to-DONE time (ms) | 102.388764 | 99.388366 | **97.728397** |
| Exclusive weight wait (ms) | 24.517519 | 21.476964 | **19.850093** |
| Physical matrix bandwidth (GB/s) | 11.803511 | 11.371011 | **11.592015** |
| Matrix physical bandwidth / MIG peak | 92.214932% | 88.836026% | **90.562614%** |
| Whole-output physical bandwidth / MIG peak | 78.821788% | 75.534698% | **76.790480%** |
| Matrix logical BF16 equivalent bandwidth (GB/s) | 13.489727 | 13.970511 | **14.242037** |

The final six trial rates are 10.143520, 10.128811, 10.102128, 10.143640,
10.139805 and 10.130089 tokens/s. Speed improves 4.7327% over the fresh baseline;
weight wait decreases 4.667426 ms. Coalescing alone removes another 1.626872 ms
of weight wait and 1.659969 ms of FPGA time without changing physical bytes.
Matrix issue remains 62.218831 ms. Physical utilization does not increase over
E144 because the lossless representation moves fewer physical bytes; logical
BF16 equivalent throughput increases. These are distinct quantities.

All headline runs use `.191` PCIe XDMA, 150 MHz scheduler, 300 MHz array,
200 MHz/512-bit MIG, sixteen contexts and 256-column stripes. Each of six trials
emits four outputs from `Hello`, including its first prefill output. There is one
START per output, a timed 4096-byte FP32 embedding write and four-byte selected
token read. Weights/programs reside in DDR; timed model uploads are zero.
Preparation, warm-up, initial program updates, reference execution and complete
logits reads are outside timing. This is a sequential, non-randomized comparison.
Do not present the four-position average as arbitrary-context or decode-only
steady-state throughput.

Both final warm runs check every byte of all 24 logits vectors (151,936 FP32
entries each) against the retained original reference. Actual timed program
hashes match the complete unique-weight/order proof. The first final warm run
was retained unchanged when postprocessing rejected N=2048: the report checker
still restricted E13 to N<=1024. It now explicitly admits the qualified N=2048
case, retaining all counter reconciliation and physical-byte checks; the failed
log and the fresh continuation are preserved. No fast trial was substituted.

Accepted bitstream SHA256:
`9e18f79b6d6858c6d25ada43329081076afc246208e4bcbd7f3be2c5780958a6`.
Accepted routed DCP SHA256:
`c4f7d2050eb1a92ce66d0a17a3e8f3a3e78d8d20b0b5400be2d8b8d91c64fe46`.
The limiting accepted setup path is in the 150 MHz scheduler: 6.466 ns data
delay (1.330 ns logic, 5.136 ns routing), twelve logic levels, +0.005 ns slack.

Primary receipts in the campaign are `baseline-run-v1/performance.json`,
`candidate-run-v1/performance.json`, `candidate-run-v2/performance.json`,
`measured-v2.json`, `program-plan-v2.json`, `audit-v1/monitor-physical.txt`,
`flux-source-freeze-coalesce-v3/receipt.json` and the separate
`candidate-diagnostic-v2` evidence. The final image and model remain resident.

The final twelve-output diagnostic checks another twelve complete logits vectors
byte for byte, with zero protocol errors and exact physical-byte reconciliation.
Its MIG scope is 80.782974 ms/output: 75.795200 ms accepted payload,
4.602775 ms pending/no-return, 0.384998 ms empty and zero blocked returns.
Scoped useful payload duty is 93.825712%. This scope changes only about 0.003 ms
from separate-group E13, while exclusive weight wait improves 1.626872 ms.
Together with unchanged packet/issue counts, the measurements support improved
transfer/compute overlap rather than a faster DDR bus. The remaining 19.850093 ms
weight-wait counter is not all idle memory; the physical payload versus logical
packet-rate lower bound is still 13.713493 ms, not an independently measured stall
bucket. Diagnostic elapsed times never enter headline tokens/s.

Recovery archive: `/mnt/lunachip-archive/pblaze3-weight-supply-20261206-a1` on
`.191`'s archive HDD, with complete SHA256 inventories and byte comparison.
Active native/Verilator caches remain on NVMe outside the archive. Prior failed
attempts and their logs remain retained; no old sealed evidence or VM was deleted.

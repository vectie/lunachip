# Four-word instruction fetch

2026-12-02. Single-agent follow-up to qualified E144 9.451028764 tokens/s.
All builds/checks/simulation/Vivado and board work belong on `.191` or its
existing VM; the Mac is for editing, reading and transport only.

## Measured choice

The baseline uses 150/300/200 MHz, E144 subtile weights, 16 contexts and the
existing ordered BF16/FP32 arithmetic. Exclusive weight wait is 24.484046 ms,
with 92.247686% useful physical matrix-weight bandwidth. Nonmatrix descriptor
fetch/decode still costs 3.376555 ms per output.

The four actual measured positions contain 7,578 / 9,371 / 10,716 / 12,060
descriptors including HALTs. The existing fetch takes 48 edges per descriptor
(16 words, each two read/pipeline edges and one capture edge). Non-HALT decode
and advance add three edges, HALT adds one. This independently predicts every
one of the measured descriptor counter edges over all six trials.

Partition the existing program memory into four 8,192-word banks. Read four
adjacent words per group while retaining the existing read/pipeline timing.
Keep host reads/writes scalar with unchanged external latency and addresses.
Add one explicit final-group settle edge so every pipelined bounds/eligibility
predicate, including indirect-load extent selection, has current fields before
admission. This gives 13 fetch edges instead of 48, predicting 347,593.75 fewer
cycles / 2.317292 ms per output, provided all other work and timing stay equal.
The initial `plan-v1` estimate without this settle edge is retained as a
superseded 36-edge-saving hypothesis; acceptance must use the 35-edge design.

For comparison, streaming single-word reads can at most save about 30 fetch
edges per descriptor under the two-edge data pipeline. Reducing E144's first
ready weight segment from 64 to 16 columns saves at most 1.190280 ms of initial
payload service; this does not bound all possible overlap improvements. Four
program banks are the larger, more directly predictable opportunity here.

## Contract

Opt-in `program_fetch4` requires staged decode and pipelined program reads.
Keep descriptor words, reserved-field rejection, E144 capability/layout,
program_count bounds, program bank capacity, scratch ownership and arithmetic
unchanged. No prefetch across program segments or speculative instruction
execution is introduced. Host writes remain inhibited while busy and during
reset; host reads retain synchronous ReadOld/HoldLast behavior and exact word
selection. Reset or memory-health loss cancels every partially fetched group.
Legacy profiles default to the original graph/behavior.

LunaFlux records the preparation-time fetch cost from actual prepared chunks,
including HALTs after concatenation. This must not scan descriptors or add
diagnostic work during timed token execution, and it is not a hardware-capability
claim. Programs, constants, weight bytes and resident identity remain unchanged.

## Qualification

Require canonical and emitted RTL/vendor comparisons of all four host lanes,
program boundary addresses, consecutive instruction types, malformed fields,
last reserved word, high DDR extent/overflow, indirect reads, reset at each
fetch/settle edge, unhealthy memory, program-count exhaustion and dependent
arithmetic. Check exact fetch-edge saving and legacy RTL/IR identity. Retain
unchanged arithmetic/transport proofs only with exact input identity. Run both
native phase gates and pinned synthesis/RTL replay. Require full routed timing,
DRC/reset/CDC and independent reopen checks before programming. Then run the
same six resident four-output Qwen3-0.6B trials with all 24 complete logits
checked outside timing. Record cycles, host tokens/s and useful bandwidth;
do not claim 10 tokens/s until measured.

Campaign: `.191:/work/builds/pblaze3-program-fetch4-20261202-a1`.

## Qualification results

The four-bank implementation passes the targeted canonical admission/bounds
and cancellation tests, the integrated scalar host-port/dependent-instruction
tests, and the LunaFlux preparation-count test. Three descriptors save exactly
105 edges; four-bank fetch is 13 edges. Both new and legacy profiles export;
the legacy core/controller/bridge RTL and IR match the accepted E144 bundle
byte-for-byte. The new controller/bridge and ordered arithmetic/CDC also match.
The production memory partition has twelve 8,192-word banks, no 32,768-word
bank, sixty-four matrix banks, sixty-four small slots and one weight line.
The first two export attempts were rejected by the old memory-shape guard and
an incorrect residual-large-bank count; both failed logs remain in the campaign.
The guard now accepts that precise partition, without changing older profiles.

`program-proof-v1.json` independently checks all baseline instruction/constant
bytes and reconciles the startup cost plans with actual encoded HALTs. Pinned
Verilator full replay and Yosys checks pass. The vendor scalar replay passes
four-bank host/boundary/bit checks, all thirteen reset/health cancellation
positions, and all inherited vector/fusion/STORE tests. The full vendor matrix
branch also passes (33 min 27 s), including the largest 2,048-by-3,072 cases.
Both native phase gates pass (`moon info`, `moon fmt`, native check/test with
`--deny-warn`): LunaChip 1,489/1,489 and LunaFlux 5,564/5,564. Final source
inventories match the frozen tested snapshots. Physical implementation and
independent reopened-image checks also pass; board qualification follows below.

The first combined digital receipt rejected a missing FETCH4 marker in the
vendor matrix-only branch. That branch deliberately finishes before the
scalar/vector suite. The corrected receipt requires FETCH4 in both the full
Verilator replay and the vendor scalar replay, while retaining all complete
vendor matrix markers and shared testbench/source identity checks. No test,
matrix comparison or physical acceptance check was removed. The failed receipt
log is retained as `digital-work-v1.stderr`.

Before changing the image, the newly built LunaFlux client completed six
resident four-output trials on the existing E144 board. All 24 complete
151,936-entry logits match the retained reference, with zero timed upload.
`baseline-run-v1/performance.json` records 9.440793268 tokens/s,
105.923302375 ms host time and 15,700,936.166667 FPGA cycles per output.
Exclusive weight wait is 24.4832225 ms; useful matrix weight bandwidth is
11.807809584 GB/s (92.248512374% of 12.8 GB/s). This confirms the software
change has not produced the predicted hardware speedup on the old image.
The older 9.451028764 result remains the historical comparison as well.

The accelerator-only synthesis report uses 96,215 LUTs / 136,258 registers,
versus 96,202 / 136,198 before: +13 LUTs and +60 registers. Both use 367.5
BRAM tiles and 138 DSPs. These are synthesized accelerator figures, excluding
the surrounding PCIe/MIG design; they are not final routed whole-device usage.

The first routed candidate meets setup/hold at +0.010/+0.016 ns after the
existing post-route optimization. Its earlier -0.020 ns scheduler path was
the ordered FP32 reduction adder's zero/sign decision (21 logic levels,
73.006% wire delay), not descriptor bounds logic. The worst final setup path
is instead PCIe hard-block data to receive BRAM. Clocks remain 150/300/200 MHz.
The routed checkpoint digest is
`9e1eb58f6564a22d5bfae5dcbb2a91ad0f9936d6067ed2dce61d57d199790b2c`.

The original reset boundary gate then rejected one extra internal-reset copy.
Fresh read-only inspection of that exact checkpoint confirms nine output
copies (one with placement optimization provenance) and one internal copy
with critical-cell optimization provenance. Every C/CE/D/PRE input matches
its original. `reset-proof-v1` binds the complete observed inventory and adds
exact name/provenance, initialization and inversion checks. It changes no
circuit or timing constraint and retains the complete boundary equality
check. Final image generation and independent reopen both reran it successfully.

Accepted checkpoint: `73372d22161860248aa05c985e7409859d1feaff97a3c9b422e05fac77116c47`.
Bitstream: `66a28e34e13de4b8b35f3e47aec0e27df652c6b50b3ee87d105d176935c1bb69`.
`physical-v1/BUILD_COMPLETE` and `audit-v1/monitor-physical.txt` retain complete
timing, clock, reset, route, DRC and CDC acceptance. The independently reopened
setup/hold margins remain +0.010/+0.016 ns.

The whole routed design uses 135,509 LUTs (66.49%), 191,406 registers
(46.96%), 391 RAMB36 plus 3 RAMB18 (392.5/445 tiles, 88.20%), and 138 DSPs
(16.43%). Physical optimization adds replication and placement differences,
so the final whole-design delta is +289 LUTs / +198 registers relative to
the accepted E144 route, with unchanged BRAM and DSP totals.

## Complete Qwen3-0.6B board result

The accepted image was programmed through Digilent `261020153153` at 30 MHz,
with DONE=1 and CRC error=0. Only PCIe function `0000:b3:00.0` was quiesced
before programming and rescanned afterward; the link returned at Gen2 x8.
PCIe handles were checked closed first; no global PCIe rescan was used.
`pcie-v1` and `program-v1.console.log` retain the exact actions and identities.

Both measurements use the same new LunaFlux client, six resident four-output
`Hello` trials, one START/output, 150/300/200 MHz, unchanged weight/program
bytes, and the same reference. All 24 complete 151,936-entry FP32 logits match
byte-for-byte. Timed weight uploads are zero; reference/logit checks and the
single new-image model upload are outside timing. The first output includes
the short prompt's prefill; these are not arbitrary-context decode numbers.

| Metric, mean per output | Fresh E144 baseline | Four-word fetch |
| --- | ---: | ---: |
| Host tokens/s | 9.440793268 | **9.674498858** |
| Host ms | 105.923302375 | **103.364527167** |
| FPGA START-to-DONE cycles | 15,700,936.166667 | **15,358,462.291667** |
| FPGA ms | 104.672907778 | **102.389748611** |
| Descriptor ms | 3.376555000 | **1.059263333** |
| Exclusive weight-wait ms | 24.483222500 | 24.518408611 |
| Matrix useful weight GB/s | 11.807809584 | 11.803376830 |
| Matrix useful weight / MIG peak | 92.248512% | 92.213881% |
| Wall useful weight / MIG peak | 76.925698% | **78.829984%** |

The physical descriptor counters total 12,155,598 before and 3,813,348 after
over 24 outputs: exactly 347,593.75 cycles / 2.317291667 ms saved per output,
matching the actual encoded descriptor/HALT plan. Total FPGA savings are
342,473.875 cycles / 2.283159167 ms. Weight wait grows by 0.035186 ms while
other small memory/drain differences account for the remainder. The matrix
issue count remains 9,312,256 accepted cycles/output; arithmetic throughput,
operand volume and order did not change.

Host tokens/s improves 2.475487%, but the host-minus-FPGA gap also falls from
1.250395 to 0.974779 ms. Do not attribute that extra 0.275616 ms to this RTL
change. This is a sequential same-client comparison, not randomized A/B;
the exact descriptor counter delta is the direct implementation evidence.
Bandwidth percentages count useful physical weight payload, not total DDR
occupancy or logical BF16 equivalent bytes.

`candidate-run-v1/PASS`, `candidate-run-v1/performance.json`, and
`measured-v1.json` contain the qualified measurements and exact prediction
reconciliation. `historical-measured-v1.json` also compares the earlier
9.451028764 E144 result, kept separate from the fresh baseline.
The board remains on this qualified image with the model resident.

The 10 tokens/s target remains open: host time needs another 3.364527 ms/output
removed. The next measured candidates are the remaining 8.313380 ms `other`
core work and matrix supply overhead. The 6.715088 ms bank-gap counter is a
state diagnostic, not an additive exclusive-wait bucket or a guarantee that
all of it can be removed. No second hardware change is claimed in this record.

## Recovery evidence

The NVMe campaign is `/work/builds/pblaze3-program-fetch4-20261202-a1` on
`.191`. Its HDD recovery target is
`/mnt/lunachip-archive/pblaze3-program-fetch4-20261202-a1/campaign`.
The parent `verification.json` records complete path/digest equality,
byte-for-byte comparison and independent checksum verification. Active native,
Verilator and Xsim caches remain outside the archive. `source-v1` retains the
frozen compiled source delta; `source-final-v1` records documentation/tooling
changes and rechecks every compiled source against that frozen inventory.
Earlier sealed campaign dependencies remain at their existing recovery
locations rather than being recursively copied. No earlier builds, archives
or unrelated files were removed by this campaign.

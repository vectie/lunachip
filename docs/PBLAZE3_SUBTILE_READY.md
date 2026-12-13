# E144 partial-stripe readiness

2026-12-02. Single-agent follow-up to measured E143 9.149921248 tokens/s.
E144 is now physically qualified at **9.451028764 tokens/s (+3.290821%)**,
with 24 complete logits vectors byte-identical. Weight wait falls from
28.170586 to 24.484046 ms/output. Builds and all validation ran on `.191`
or its existing VM only. The 10 tokens/s target remains open.

## Counter interpretation and choice

E143 has 28.170586 ms/output exclusive weight wait (`bank - handoff`).
Raw bank-state diagnostics are 20.344693 ms receiving packets, 7.734199 ms
between packets and 0.056673 ms before a first packet. These overlap up to
0.015227 ms of handoff and are not an exact disjoint decomposition of wait.
The separate 24.499842 ms global first/gap response count includes compute
overlap and must not be subtracted from token latency as an extra stall.
At unchanged payload, continuous MIG service needs 81.482240 ms versus the
measured 92.014482 ms matrix phase. The 10.532242 ms difference bounds the
possible matrix improvement at this payload/clock, not a promised saving.

The dominant observed bank-state cost is waiting for a full 256-column bank
while packets are already arriving. A standalone 64-column stripe would
quadruple handoffs and ordered-result retirement. Instead retain the existing
256-column compute/retirement boundary, double-buffer capacity, 16 contexts,
150/300/200 MHz clocks and all arithmetic. Within each stripe, transfer the
first 64 columns of every row before subsequent 64-column subtiles. Each
896-byte E14 payload in a logical 1 KiB slot holds eight rows x 64 columns.
All weights are read once; physical payload remains 1,042,972,672 bytes/output.
First-start payload over 178 matrix descriptors falls from 81,256,448 to
20,314,112 bytes. Their difference is 4.761120 ms at ideal 12.8 GB/s service;
this is an arithmetic scenario, not a token-latency prediction.

## Versioned contract and ownership

Opt-in `subtile_weights` requires contiguous E14/context16/eager prefetch.
Descriptor flag 6, capability E144 (`0x45313434`), and layout
`e14-context16-k256-subtile64/v1` prevent reuse of incompatible resident weights.
E143 and older opt-in profiles must retain their existing RTL/IR and behavior.
Transport headers, slot count/pitch, payload size and address bounds are
unchanged from E143; bridge proof reuse requires exact RTL/IR identity.

For group size G and logical coordinates (row, column), slot number is
`(column / 64) * (G / 8) + row / 8`; position in the slot is
`(row % 8) * 64 + column % 64`. The enclosing row-group base is unchanged.
The core reconstructs row and 64-column segment from the linear returned
packet ordinal. One decoded 128-byte packet contains one row's 64 BF16 values.

Each bank has four readiness bits. Publish a bit only after that segment's
last write has committed to synchronous RAM. Start a stripe when segment zero
is ready, and stall issue at subsequent segment boundaries until ready. Keep
the original increasing-column accumulation order, final-column tags and
256-column retirement. Only the last accepted synchronous read releases bank
ownership and clears all four bits. Decode/reset clear readiness; faults stop
issue and cannot expose stale/partially written data as valid work.

E144 profile counters classify state20 edges stalled on segment readiness as
weight-bank wait rather than matrix issue. Preserve the original state18 to
state20 handoff event; partial resumes must not inflate handoff counts. The
same exclusive partition must reconcile to core plus loader cycles.

## Acceptance

Require independent coordinate inverse and complete-model BF16 round trip;
legacy byte identity; canonical readiness/bank ownership, reset, response-gap
and MAC-credit tests; complete independent RTL/vendor matrix replay including
all supported group sizes, partial final batches and errors; pinned synthesis
and applicable formal gates. Keep ordered arithmetic/CDC unchanged and prove
the changed bank-read readiness discipline independently. Run native phase
gates and source inventory checks on `.191`.

Only a complete physical setup/hold/reset/CDC/DRC pass authorizes programming.
Run the retained six resident four-output `Hello` trials, one START/output,
zero timed uploads and 24 complete 151,936-entry logits comparisons outside
timing. Compare against E143 actual tokens/s, cycles, matrix/weight waiting
and useful physical payload bandwidth. Retain failures and source identities;
archive unique evidence to HDD without compiler caches. The 10 tokens/s
target remains open until measured.

## Initial qualification progress

Campaign: `/work/builds/pblaze3-subtile-ready-20261202-a1` on `.191`.
The candidate `export-v2` and `board-v3` preserve the E143 default core,
controller and bridge RTL/IR byte-for-byte. Candidate bridge RTL/IR and the
ordered arithmetic/CDC module text are also byte-identical to E143. New
bank mapping and readiness remain separately subject to qualification.

The canonical partial-ready test passes independent per-row/per-column data,
delayed segment-final packets, MAC credit gaps, held retirement and reset
after issue has begun but before the bank finishes filling. All supported
group sizes and K widths pass the LunaFlux bit-level inverse test. Complete
model proof checks all 197 matrices and 1,191,968,768 original BF16 bytes;
full prepared plans differ only in flag 5 to 6, preserving STORE and row-write
plans. These are digital checks, not a new physical performance result.

Retained failed attempts: `chip-check-v1.log` exposed a missing test-only
Machine field; `subtile-core-v1.log` exposed a Bits/UInt one-bit comparison;
`export-v1` rejected unused duplicated geometry nodes. These were corrected
without weakening checks. The first board preparation failed at script type
checking (String assigned to Json); `board-work-v3.log` records the correction.
Pinned RTL replay, synthesis, vendor replay and fresh Vivado optimization
were started only after corrected export and exact input identity checks.

Independent full Verilator replay and pinned Yosys synthesis have passed.
The updated host counter/performance tooling also replays the immutable E143
benchmark successfully, retaining its 9.149921248 tokens/s baseline.
E144's separate operator fixture independently checks all 65,536 BF16 matrix
words after repacking, retaining its scalar qualification cases.

Vivado accelerator OOC synthesis passes: 96,202 LUTs, 136,198 registers,
367.5 BRAM tiles and 138 DSPs, versus E143's 96,195 / 136,127 / 367.5 / 138.
This is +7 LUTs and +71 registers in that submodule, not final whole-board
resource or timing acceptance. Full native tests, vendor simulation and
whole-board implementation remain in progress at this checkpoint.

Vendor XPM simulation now passes both the focused scalar/operator suite and
all retained E14 matrix cases, including 1,024 and 2,048 rows, in-flight reset,
unaligned row-write fallback, transactional STORE and error rollback. Its
1,024-row test consumes 26,074 bench edges versus E143's 29,146; this is
synthetic simulation evidence, not a measured model speedup. Results are in
`xsim-v1`; full independent Verilator results remain in `replay-v1`.

Fresh whole-board synthesis/optimization completed. The optimized checkpoint
SHA256 is `a648c4ab703b021a3f3feae7bc736929732f7244ba7e0c838aa860c2ddefadcf`;
the physical source inventory is
`42da25037142fb67998258e62854841240f6169e9886882d66411a29f34f666f`.
`route-v1.tcl` binds that exact checkpoint and retains the prior carry-remap,
placement regions, clock checks and complete physical acceptance gates.
Post-placement estimates are not a route/timing acceptance result.

Full native phase gates passed on `.191`: LunaChip 1,485/1,485 and LunaFlux
5,563/5,563, with both functional-source freeze receipts. The final native
Qwen client was rebuilt from that source after the phase checks. The unified
`digital-receipt-v1/SIMULATION_COMPLETE` now includes
`E144_SUBTILE_READY_EXACT_BITS_ORDERED_BANKS_FULL_REPLAY_PASS`.
Unchanged E143 transport/arithmetic proofs are reused only after exact source
and RTL/IR identity checks; changed partial-readiness behavior has the fresh
canonical and integrated tests above. No unbounded proof of the changed
scheduler is claimed. Physical timing and real-board performance are still
pending at this checkpoint.

## First physical attempt and local repair

`route-v1` completed ordinary placement, full routing and the inherited
post-route physical optimization. Final setup remained -0.062 ns with hold
+0.015 ns; no bitstream was accepted or programmed. The remaining path is
the PCIe hard block's `MIMTXWDATA[17]` to TX buffer 0 `DIPBDIP[1]`, at
`PCIE_X0Y0` / `RAMB36_X4Y31`, in its existing 2 ns `userclk1` domain. The
data path has no fabric logic levels: 0.520 ns hard-block propagation plus
0.921 ns routed wire delay. Earlier core -0.002 ns and other violations were
removed by the post-route optimizer.

The failed routed checkpoint is retained with SHA256
`411e0af17687f41527a687e008c8e9dce440cfc5a2ef2547588cd261e7bec807`.
`pcie-route-v1.tcl`, generated by `pblaze3-subtile-pcie-route.mbtx`, binds this
exact checkpoint and tries unroute/reroute of only that nonclock data sink.
It checks both primitive types/locations, one exact driver and sink,
unchanged primitive inventory and connectivity, then applies all original
clock, complete-route, setup/hold, reset and final build gates. It changes
neither numerical logic nor clock constraints. Digital evidence remains
applicable; this repair is not yet a physical acceptance claim.

The local reroute preserved the primitive inventory and exact single-sink
connection, and passed setup +0.003 ns / hold +0.015 ns. Its checkpoint SHA256
is `9161c06dde2f7e24d356454489d1fedd67c916844efa94d618f0a5aae22b9d43`.
The subsequent reset guard rejected a physical-optimization provenance value
on `user_reset_out_reg_replica_4`. This is still an unaccepted checkpoint:
`reset-inspect-v1` inventories every reset copy and its C/CE/D/PRE nets and
properties before any checkpoint-specific equivalence qualification. No
timing exception or clock change is permitted by that qualification.

The complete read-only inventory passed: ten output copies, no internal-reset
copy. Copy `_4` carries `{FANOUT_OPT CRITICAL_CELL_OPT}`, copy `_9` carries
`CRITICAL_CELL_OPT`, and the other eight carry `FANOUT_OPT`. Every copy has
the original C/CE/D/PRE nets. `reset-proof-v1` retains all structural and
initial/inversion-property checks, adds exact copy/provenance enumeration,
and binds its check to the inventory hash and the checkpoint above. Its
resume path performs no placement, routing or logical mutation. A separate
reopen audit must repeat this check before the programmer can proceed.
Whole-board routed resources are 135,220 LUTs, 191,208 FFs, 391 RAMB36,
3 RAMB18 and 138 DSPs; compared with E143 this is -23 LUTs / +202 FFs, with
unchanged BRAM/DSP counts. This includes physical optimizer differences,
unlike the isolated +7 LUT / +71 FF accelerator synthesis comparison.

The checkpoint-specific reset equivalence and unchanged complete reset
boundary checks passed. `physical-v1` accepted setup +0.003 ns / hold
+0.015 ns at 150/300/200 MHz and began final bitstream generation. Independent
reopen audit and programming remain subsequent gates.

Final bitstream generation completed with zero errors and zero critical
warnings. Bitstream SHA256 is
`a3f002b47e53ceee098bc1816a010628175f830efde13e775641bc38eaadaab0`;
accepted checkpoint SHA256 is
`cb4441cbcb671f53e10fefc8fe6a730a8f7cf883a29fe1a16332120a861fe580`.
The bitstream finalization includes complete timing coverage, bus-skew,
pulse-width, DRC and clock reports. Reopened setup/hold repeat +0.003/+0.015 ns.

`audit-v1` passed independent complete routing/timing, reset equivalence and
registered monitor CDC checks. Programming used Digilent 261020153153 at
30 MHz and verified DONE=1 / CRC_ERROR=0. Hardware Manager reported no debug
hub through that USB JTAG path; this run does not claim a fresh ILA waveform
qualification. The PCIe inference checks remain independent.

The first `candidate-run-v1` stopped at the initial ABI read before any
inference or model upload. After configuration, the enumerated endpoint had
`Mem- BusMaster-`. `pcie-rescan-v1` verified the exact B3 endpoint identity,
no open card users, unbound/removed only that endpoint and rescanned its
observed B2 parent bridge. It restored Gen2 x8, `Mem+ BusMaster+` and the
existing three jiaanguo XDMA node permissions. No host/root-port reset or
global PCIe rescan was used. The new attempt is `candidate-run-v2`; both
attempts and the recovery driver/logs are retained. The recovery driver's
first type check rejected an async predicate in a synchronous collection
callback; a sequential async readiness loop passed before the driver ran.

## Final physical measurement

`candidate-run-v2/PASS` records six resident four-output `Hello` trials,
batch one, all 28 Qwen3-0.6B layers and the complete output head. Each output
uses one START. All 24 complete 151,936-word FP32 logits vectors match the
retained original physical reference byte-for-byte outside timing. Weights
and programs remain resident; timed weight upload is zero. The E144 operator
fixture also passes 87 result words and 16 guards before model installation.
This is short-prompt qualification, not a long-context throughput guarantee.
The E143 baseline is retained evidence, not a same-session randomized A/B run.

| Metric per output | E143 baseline | E144 subtile-ready |
|---|---:|---:|
| Actual host tokens/s | 9.149921248 | 9.451028764 |
| Host time (ms) | 109.290558 | 105.808587 |
| FPGA START-to-DONE cycles | 16,253,827.083 | 15,701,049.458 |
| FPGA START-to-DONE time (ms) | 108.358847 | 104.673663 |
| Exclusive weight wait (ms) | 28.170586 | 24.484046 |
| Matrix phase (ms) | 92.014482 | 88.329847 |
| Matrix useful weight GB/s | 11.334875 | 11.807704 |
| Matrix useful weight / MIG peak | 88.553713% | 92.247686% |
| Whole-output useful weight / MIG peak | 74.555608% | 77.009099% |

The six E144 trial rates range from 9.435872 to 9.466417 tokens/s. FPGA time
improves by 3.685184 ms/output (552,777.625 cycles); host time improves by
3.481971 ms. Host time outside START-to-DONE grows from 0.931711 to
1.134924 ms, and remains included in the headline result.

### What was removed from weight wait

Raw bank-state observations, in ms/output:

| Observation | Before | After | Reduction |
|---|---:|---:|---:|
| Packets arriving while blocked for readiness | 20.344693 | 17.711835 | 2.632858 |
| Gaps while response channel owned | 7.734199 | 6.680806 | 1.053394 |
| Waiting for first packet | 0.056673 | 0.056438 | 0.000235 |
| Outside owned response channel | 0.050247 | 0.050193 | 0.000053 |

These partition **all bank-state edges**, including the unchanged 0.015227 ms
handoff; exclusive wait is their sum minus handoff, not a second additional
stall. In E144 they include issue-state edges paused at a 64-column boundary.
Exclusive wait drops 3.686540 ms (about 13.1%). Packet arrival during issue
rises 40.852575 to 43.477846 ms. Global first/gap response time changes only
24.499842 to 24.443645 ms and overlaps computation. The evidence therefore
supports better overlap, not a large improvement in DDR response latency.

Accepted matrix issue stays at 9,312,256 cycles / 62.081707 ms/output; total
issue including command-credit stalls stays 62.218835 / 62.218838 ms.
Handoff, row-write, descriptor, unary and other-core counts are unchanged.
Physical weight payload stays 1,042,972,672 bytes/output, with exactly the
same decoded packet count and no repeated weight reads. Bandwidth figures
are useful physical weight payload rates, not total DDR bus occupancy.

### Remaining scope toward 10 tokens/s

Another **5.808587 ms/output** must be removed from actual host time. The
unchanged payload's ideal MIG service time is 81.482240 ms, leaving at most
6.847607 ms between that floor and the measured 88.329847 ms matrix phase;
not all of that gap is practically removable. The 19.400533 ms difference
between ideal payload service and accepted matrix issue is a rate-matching
lower-bound calculation, not a counter identifying every remaining stall.
Do not treat all remaining 24.484046 ms weight wait as free optimization
headroom. Subsequent work should distinguish unavoidable supply-rate waits
from segment-boundary/return gaps and compare their benefit with the unchanged
8.313380 ms other-core and 3.376555 ms descriptor work.

The board remains on qualified E144 with its model/programs resident. No
additional programming or workload ran after the accepted comparison.
`candidate-run-v2/performance.json` SHA256:
`9fc6076a4f09f205735316680904a5f7d7e235ce2304211fd99ff550ad75a2ab`.
`measured-comparison-v1.json` SHA256:
`b9c940111e8315bf7a907d6ea5fc26e703b3c6157d939d2a6b74106e045ec541`.

The final source supplement verifies every compiled source still equals the
tested snapshot and captures later documentation/tooling changes. Recovery
location: `.191:/mnt/lunachip-archive/pblaze3-subtile-ready-20261202-a1/campaign`;
its outer `verification.json` and `SHA256SUMS` certify complete file inventory
and byte-for-byte comparison. Compiler/vendor caches are excluded. Unique
optimized/routed proof inputs, failed attempts, simulation, final physical
reports, model proofs, full logits and source identities are retained.

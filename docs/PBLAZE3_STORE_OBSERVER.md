# Transactional single-pass STORE observer

2026-12-02. Single-agent LunaFlux/LunaChip follow-up. Baseline:
`pblaze3-row-write4-20261201-a1/candidate-run-v1`, 8.713564383 tokens/s,
17,073,599.917 scheduler cycles/output, 150/300/200 MHz clocks.
The b1 route-v4 image passes independent physical audit and is programmed on
`.191`. Full Qwen3-0.6B improves to **8.818470132 tokens/s (+1.20394%)**.
All 24 complete logits match the reference byte-for-byte. The 10 tokens/s
target remains open; the measured weight wait is essentially unchanged.

## Measured outcome

The comparison uses the same resident model/programs, 150/300/200 MHz clocks,
PCIe transport policy, one START per output, and six four-output `Hello`
trials (including one-token prefill). Both timed runs upload zero weight
bytes. All 151936 FP32 logits per output are checked outside timing, against
the same retained full-model reference. Cold upload is excluded. These
short-context measurements are not a long-context throughput claim.

| Per-output metric | Row4 baseline | STORE1 candidate |
| --- | ---: | ---: |
| Actual host tokens/s | 8.713564383 | 8.818470132 |
| Host time, ms | 114.763598 | 113.398354 |
| FPGA scheduler cycles | 17073599.917 | 16861087.125 |
| FPGA START-to-DONE time, ms | 113.823999 | 112.407248 |
| STORE staging, ms | 2.790400 | 1.395200 |
| Weight wait, ms | 32.216629 | 32.216599 |
| Matrix phase, ms | 96.061766 | 96.061819 |
| Matrix physical weight GB/s | 10.857313 | 10.857307 |
| Matrix useful weight bandwidth / MIG peak | 84.822758% | 84.822712% |
| Whole-output useful weight bandwidth / MIG peak | 71.000074% | 71.854870% |

The STORE staging counter removes exactly 209280 cycles, matching LunaFlux's
preparation-time replay count. Including the removed priming work, the plan
predicts 212550 cycles; the observed total decreases by 212512.792 cycles
(1.416751944 ms). Other aggregate changes account for the 37.208-cycle
difference. Host time decreases by 1.365243750 ms; the host-to-FPGA gap grows
by 0.051508194 ms. The six candidate trials span 8.812433–8.823758 tokens/s.
No numerical approximation, extra accumulation stage or reordered sum is
used. The normalization timing repair retains the original II=2 and cycle
latency; its role is physical timing closure, not the measured cycle saving.

Weight waiting changes by only -0.000031 ms, and matrix bandwidth is flat.
The 0.854796 percentage-point whole-output bandwidth improvement follows from
shorter nonmatrix execution. These bandwidth percentages use physical useful
weight payload, not every DDR transaction or total bus occupancy. The
1,042,972,672 physical weight bytes per output are unchanged.

At 113.398354 ms/output, reaching 10 tokens/s requires another 13.398354 ms.
The matrix phase is 14.579579 ms above the ideal continuous-payload floor of
81.482240 ms. Holding every nonmatrix and host cost fixed would require
12.617094 GB/s useful matrix weight throughput, 98.571043% of MIG peak, to
reach 10 tokens/s. This is an arithmetic requirement, not an achieved or
guaranteed memory efficiency. The next weight-layout experiment below must
be measured, alongside remaining nonmatrix costs, rather than treating all
32.216599 ms of observed waiting as removable.

Current `other_core` is 8.313380 ms: stream issue 3.422347 ms, ordered-reduction
gap 1.908207 ms, remaining single STORE fill 1.395200 ms, scratch writeback
1.047327 ms, and other states 0.540300 ms. These partition that counter;
opcode durations and load-response counters overlap other views and must not
be added to it. This round accepts STORE1 and leaves the weight microtile
layout as an explicitly unimplemented follow-up.

Evidence on `.191`: `/work/builds/pblaze3-store-observer-20261202-b1`:
`candidate-run-v1/performance.json`, `detail-v1.json`, `measured-v1.json`,
the six raw trial records, complete logits, cycle profiles, source identities
and physical reports. Programming used the exact accepted bitstream through
30 MHz JTAG; inference used PCIe Gen2 x8. `program-v1.log` confirms DONE=1 and
CRC_ERROR=0. The programming refresh also reports that the debug hub/ILA was
not found through that JTAG target; this run does not claim a new ILA capture.
PCIe enumeration, DDR access and complete inference pass independently.

## Selection

The measured 32.216629 ms weight wait is not wholly removable: the physical
MIG payload floor is 81.482240 ms versus a 96.061766 ms matrix phase. Current
weight banks fill by physical row pairs while compute iterates columns across
all row contexts. Starting on one ready row pair cannot sustain that issue
order. The existing eager loader already releases RAM on its last accepted
read and prefetches across result retirement. A larger feed improvement needs
a separately qualified layout/ownership change; no speedup is inferred from
the overlapping bank packet/gap counters.

STORE has a deterministic removable pass: each aligned 64-word burst is
first read into the write buffer and then, after successful B response, read
again for the argmax observer. Preparation counts 209280 replay words/output,
or 1.3952 ms at 150 MHz, before associated priming edges. Prioritize this
known removable work. Keep weight encoding and ordered arithmetic unchanged.

## Contract

An explicit optional `store_observer` profile observes the first fill pass.
The argmax observer checkpoints next address, count, invalid flag, best key
and index at the beginning of each burst. Its changes are provisional until
the core receives a successful complete write response. Failure, protocol
poison or loss of memory health rolls back those changes and flushes pending
observer stages. Reset clears both transaction and observer state. No failed
burst contributes a committed maximum. First-maximum tie handling, signed
zeros, finite checks and ordered address validation remain unchanged.

The core advances directly on successful B response. Scalar/unaligned/tail
stores retain their acknowledged single-word behavior. DONE/next START and
argmax publication wait for pending observation stages and open transactions.
The DDR writer and all weight transactions retain their existing contracts.
LunaFlux retains preparation-time store-pass counts without scanning in timed
execution; alignment does not by itself admit the new hardware capability.

All compilation and verification run on `.191` or its existing VM. Require
native canonical tests for success, failure rollback, nonfinite/order errors,
scalar fallback, boundaries, reset and health loss; independent emitted RTL
and pinned synthesis/formal evidence; complete setup/hold/CDC/DRC checks before
programming; then all 24 complete logits outside timing on the resident model.
Report cycles, actual host tokens/s and physical useful weight bandwidth,
including any regressions. The 10 tokens/s target remains open.

## Qualification evidence

Campaign: `.191:/work/builds/pblaze3-store-observer-20261202-a1`.
`flux-plan-v1.json` compares all 28 chunks and five constant payloads with the
accepted row4 preparation. It counts 3270 bursts, 209280 replay words and 3270
replay-priming edges/output: 212550 removable core edges, or 1.417 ms. These
counts do not predict changed DDR arbitration or host scheduling latency.

`core-v3.log` covers full-core aligned/unaligned and tail stores, payload and
address identity, write failure, reset and memory health. `observer-v3.log`
covers speculative rollback, retries without rearming, nonfinite values,
ordered addresses, signed zeros and ties. `observer-proof-v2` contains the
independent Verilator trace replay and 34-edge symbolic four-word BMC with a
negative control. This is bounded workload evidence, not an unbounded proof
of the complete controller. Version 1's formal checks passed but its replay
build failed on the default ccache directory; version 2 uses the active NVMe
cache and reuses the formal logs only after exact proof-input byte comparison.

`replay-v1` passes the full independent emitted-system replay; `yosys-v1`
passes pinned synthesis of core, controller and bridge. The focused vendor
replay includes 2048-word exact writes, held B responses, write faults and
health loss. `xsim-v1` passes both vendor suites, including the complete
2048-row E142 matrix and all new STORE cases. `flux-phase-v1` passes all 5560 native tests, with the frozen
functional source checked in `flux-source-freeze-v1`. `chip-phase-v1` passes
all 1481 native tests; `chip-source-freeze-v1` verifies the frozen compiled
source. `digital-receipt-v1` passes the combined exact-source, numerical,
formal, independent RTL, pinned synthesis, vendor and native gates.
The a1 physical attempts below failed timing and were not programmed.

The new profile changes core/controller semantics. `identity-v1` therefore
reuses prior transport/array proof evidence only for byte-identical bridge
and ordered-array RTL; it separately binds the new STORE proof and canonical
core test. Programming and benchmark gates require the additional exact
transactional STORE receipt, alongside all inherited physical and numerical
gates. No previous controller proof is treated as proof of this new behavior.

## Weight-side follow-up scenario (not implemented)

`weight-microtile-plan-v1.json` inspects the actual five prepared positions.
Each has 178 matrix descriptors and 9312256 issue edges. A future tile-major
layout with 64-column microtiles could retain 1 KiB logical slots by packing
eight rows per slot, instead of the current two rows by 256 columns. It
would retain 896 physical bytes/slot and one read per weight. Original
per-row column order must remain unchanged for bit-exact accumulation.

| Static quantity per output | Current 256 columns | 64-column scenario |
| --- | ---: | ---: |
| Total physical weight payload | 1042972672 B | 1042972672 B |
| Sum of initial bank payloads | 81256448 B | 20314112 B |
| Bank handoffs | 2284 | 9136 |
| Largest logical double buffer | 1048576 B | 262144 B |

The initial-fill payload difference corresponds to 4.76112 ms at the ideal
12.8 GB/s rate. It is not a predicted or measured token saving: bank handoffs
quadruple, and arbitration, DRAM efficiency and overlap must be measured.
Tile-major contiguous slot addresses could additionally improve locality
relative to current strided row-pair requests; no benefit is assigned to
that hypothesis here. Buffer sizes exclude primitive granularity and other
scratch memories; there is no synthesized LUT/BRAM estimate yet.

This needs coordinated LunaFlux packing and independent inverse/model proof,
a new layout identity and capability check, plus LunaChip write-bank mapping,
subtile readiness, ownership and issue scheduling. Simply releasing the
existing bank after its first row pair is unsafe: each issue needs 64 rows
and the ordered schedule cycles through all active contexts. This round
qualifies the smaller, deterministic STORE change first; the proposed new
weight layout is not included in the candidate image or its speed claim.

## Physical implementation history

The complete synthesis/optimization checkpoint is
`/work/builds/pblaze3-store-observer-20261202-a1-opt-v1/project/pblaze3.runs/impl_1/pblaze3_wrapper_opt.dcp`
inside the `.191` VM, SHA256
`cbd01fa711649b06de485ba7fa7ea09d66bb5a7ff46add947af987bcdd781a6b`.
The exact board inventory hash is
`240b21e7d1cc7761a6acd61f1685811f6680d4381f3c46d2a73fafd87ad69dd2`.
The ordinary route recipe retains the previous clocks, interface placement
constraints and all acceptance gates; it is bound to this new checkpoint.

Before placement, optimized total LUTs are 141040 versus 141170, and FFs
190597 versus 190482 for row4. Both use 391 RAMB36, three RAMB18 and 138 DSP
blocks. These are preplacement figures; final replication and routing can
change the resource counts. They do not establish timing acceptance.

The first complete route remains rejected: setup -0.142 ns, hold +0.015 ns
after post-route physical optimization (initial routed setup was -0.272 ns).
The retained `route-v1/routed-candidate.dcp` hash is
`e516eaa30860e63bd0cf6b71691bc956f0e2b5dea4ed8621d44d760fd0e7e801`.
Its worst path is `core_i/lc_n10784_reg[11]` to
`core_i/lc_n10522_reg[18]`, 15 logical levels and 6.659 ns data delay:
1.246 ns logic, 5.413 ns routing. This is the existing normalization/writeback
cone. Version 2 tries a route-only repair of the observed single-sink
`lc_n10522[30]_i_41/O` to `lc_n10522[30]_i_15/I1` connection, whose reported
route delay was 0.547 ns. It requires the exact failed checkpoint, unchanged
primitive inventory and connectivity, and all original clock/setup/hold/reset
acceptance gates. Neither an attempted repair nor a simulation pass permits
programming a timing-failing image.

Version 2 is also rejected (setup -0.150 ns, hold +0.015 ns). A separate
AggressiveExplore refinement from the original v1 checkpoint improves setup
to -0.102 ns, hold +0.015 ns, but still fails acceptance. These three physical
attempts are retained and none was programmed. A read-only probe records the
normalizer LUT identities, all input nets and timing, 45-load fanout, and nearby
free LUT locations; it does not establish a benefit from cloning or pin swaps.

The follow-up campaign `pblaze3-store-observer-20261202-b1` instead computes
the short ordered-reduction adder's 27-bit leading-zero distance through a
balanced priority tree directly from the unshifted significand. The original
mantissa shift, nine-bit exponent arithmetic, subnormal handling and rounding
remain unchanged; zero retains distance 31. This removes the serial mantissa
shift dependency from exponent selection, adding no register or cycle. Only
the STORE1 candidate opts in; legacy profiles and the external matrix array
remain unchanged. The ordered reduction keeps II=2. Qualification requires
combinational equivalence for all 36 input bits with a negative control,
fresh canonical/system/vendor replay, source identity and physical gates.
This is a timing repair, not an additional arithmetic-throughput change.

The b1 combinational proof passes for all 27 significand bits and nine exponent
bits (`ADDITION_DISTANCE_ALL36_BITS_EQUIVALENT_PASS`), including the nonconstant
negative control. Canonical reduction tests also check unchanged output cycles
and II=2 under stalls, reset and health loss. Independent complete-system
Verilator replay and pinned Yosys synthesis pass. Both fresh vendor XPM suites
also pass, including the 2048-row matrix, complete 2048-word STORE, failed B
response, health loss and subsequent recovery. The fresh LunaChip native phase
passes all 1482 tests, including the unchanged-cycle normalization check.
`chip-source-freeze-v1` matches the tested functional source to the b1 snapshot;
LunaFlux's unchanged functional source matches its completed 5560-test phase.
The combined b1 `digital-receipt-v1` passes. The final physical result follows.

The prior row4 identity manifest refers to two historical source files at live
working paths. The new normalizer changes those paths. The b1 identity instead
verifies the exact original bytes from retained `source-memory-v6` (adder) and
`pblaze3-credit-flow-20261201-a1/source-v1` (ordered reduction), including each
archive's inventory membership and its fixed SHA256. The original identity
manifest is retained unchanged and bound by hash. The explicit old-to-retained
mapping is `b1/identity-v1/historical-source-recovery.json`; this does not qualify
new arithmetic through old source evidence. New arithmetic has its separate
equivalence and integration checks. Neither live source nor old evidence was
overwritten during recovery.

The final documentation/tooling delta is `b1/source-final-v1`; its driver
verifies all compiled files against the tested source snapshot before copying
only changed documentation and automation. The HDD recovery bundle is
`/mnt/lunachip-archive/pblaze3-store-observer-20261202-b1/campaign`, with its
parent `SHA256SUMS` and `verification.json` recording complete inventory and
byte-for-byte copy verification. Earlier source/proof dependencies stay at
their recorded retained locations instead of being recursively duplicated.

The b1 complete synthesis/optimization passes without critical warnings or
errors. Its VM checkpoint is
`/work/builds/pblaze3-store-observer-20261202-b1-opt-v1/project/pblaze3.runs/impl_1/pblaze3_wrapper_opt.dcp`,
SHA256 `3296fa069abd9952cf32d1c82b9d72cb703f84866004eec5ef2e3f497cdad890`.
Board inventory: `38612485e5d1371c2ae23139372466f95295a2bd29fa30b582575c4330f8723a`.
Preplacement resource counts are 141040 LUTs, 190587 FFs, 391 RAMB36, three
RAMB18 and 138 DSPs. The full b1 route and AlternateFlowWithRetiming leave one
setup violation, -0.006 ns, with hold +0.024 ns. That image is rejected and was
not programmed. Its retained `route-v1/routed-candidate.dcp` SHA256 is
`a719aeeff9b083cfb9d7bc46831f310c67bd3b7faf0aa0321137592a90467526`.

The remaining endpoint is the PCIe receive BRAM
`pcie_brams_rx/brams[1].ram/use_sdp.ramb36sdp/genblk3_0.bram36_dp_bl.bram36_tdp_bl/DIBDI[25]`.
It has no LUT logic levels, 0.488 ns primitive delay and 0.892 ns route delay;
it is no longer the ordered adder's normalization path. Route v2 reuses the
qualified single-data-sink reroute method, bound to this exact checkpoint and
endpoint. It requires exactly one setup-failing endpoint within 0.010 ns,
one nonclock net driven by the PCIe hard block and a RAMB36E1 data sink. It
unroutes only that sink and routes with preservation of existing routes,
checking unchanged primitive inventory and logical connectivity before all
original clock, setup/hold, route, reset and finalization gates. This repair
does not change RTL, timing exceptions or arithmetic cycles.

The preservation-based route v2 worsens setup to -0.062 ns with hold still
+0.024 ns and is rejected. Route v3 starts again from the better v1 checkpoint
and uses the existing `route_design -auto_delay -pins` method for the same
single sink, retaining the identical exact-checkpoint, endpoint, connectivity
and complete acceptance checks. No rejected candidate is programmed.

Route v3 improves setup to +0.010 ns but introduces a hold violation at the
same sink (router estimate -0.083 ns; final STA report rounds to -0.082 ns),
so it is also rejected. The original target's fast-corner interconnect was
0.451 ns with +0.120 ns hold slack, while its slow-corner interconnect was
0.892 ns with -0.006 ns setup slack. The short v3 route is 0.249 ns at the
fast corner. Route v4 therefore returns to the original v1 checkpoint and
requests only an interconnect routing budget of 380–850 ps through the
documented `route_design -min_delay/-max_delay` options. These are router
search budgets in picoseconds, not modified XDC exceptions or clock periods.
The original complete setup/hold, clock, connectivity and physical audit
requirements still decide acceptance.

## Accepted physical candidate

The b1 route-v4 run completes bitstream generation with zero errors and zero
critical warnings. Final setup slack is +0.010 ns and hold slack +0.024 ns.
The scheduler, array, MIG and XDMA AXI clocks remain 150/300/200/250 MHz.
Final utilization is 135186 LUTs, 191025 FFs, 391 RAMB36, three RAMB18 and
138 DSPs. The worst setup path is now a scratch-memory address route:
`control_i/lc_n511_reg[9]/C` to
`core_i/layer_memory_0/lc_a0_b73_b74_b6f_b72_b61_b67_b65_reg_0_29/ADDRARDADDR[9]`.
It has no LUT logic levels and 6.107 ns data delay: 0.204 ns logic and
5.903 ns routing. No additional cycle or lower clock was introduced.

Qualified VM image:
`/work/builds/pblaze3-store-observer-20261202-b1-route-v4`.
The host copy is `b1/physical-v1`; these hashes match across VM and host:

| File | SHA256 |
| --- | --- |
| `pblaze3.bit` | `8ab0805bec4cd551da1cf4edb2c75074350283e499ed2accb0460476c9de0661` |
| `accepted.dcp` | `73ed165a0c16142d68ca02f8fbe545ef799603e916738de9af47e8522a3be4d7` |
| `frequency.txt` | `d439c23a065a2a43ae142d47d5838c1da9b6dadaac018ebdc552759dcdc6e1fe` |

Only the empty copied directory
`/work/builds/pblaze3-store-observer-20261202-b1/physical-v1/.Xil`
was removed with `rmdir`; no file was deleted. Its original VM directory
`/work/builds/pblaze3-store-observer-20261202-b1-route-v4/.Xil` remains untouched.
The equally empty copied directory
`/work/builds/pblaze3-store-observer-20261202-b1/audit-v1/.Xil`
was also removed with `rmdir`; its original VM directory
`/work/builds/pblaze3-store-observer-20261202-b1-audit-v1/.Xil` remains untouched.
Regenerable caches are excluded from the evidence archive.

Independent checkpoint reopening passes (`audit-v1/monitor-physical.txt`):
setup +0.010 ns, hold +0.024 ns, complete routing, unchanged clocks, PCIe and
transport reset boundaries, registered monitor CDC, and no legacy memory
enable ECO. The programming gate binds the accepted bitstream and checkpoint
hashes to this audit and to the exact vendor, independent RTL, native and
numerical qualification receipts.

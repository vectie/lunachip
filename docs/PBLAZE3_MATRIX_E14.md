# PBlaze3 matrix supply experiment: exact E14

Status, 2026-11-22: the subsequent aligned `carry-retime-v1` image passes all
digital gates, independent routed setup/hold audit and complete-model testing
on `.191`. Exact E141 achieves **7.764794490305267 tokens/s**, **+7.807707%**
against the published 7.202448419762424 baseline, with 72 byte-exact full-logits
comparisons. Weight wait falls from 27.024798 to 15.106717 ms/token in the fresh
paired runs. The 10 tokens/s target remains unmet. Earlier failed candidates
below remain separately identified and are not retroactively qualified.
Single-agent work; compilation and validation run on `.191`, never on the Mac.

The accepted source, physical repair, complete measurements and limitations are in
[PBLAZE3_E14_ALIGNED_DDR.md](PBLAZE3_E14_ALIGNED_DDR.md). Existing lookahead
bundles and evidence remain immutable and separately identifiable.

## Measured starting point

The accepted 120 MHz scheduler / 300 MHz, 64-lane ordered MAC / 200 MHz MIG
image uses BF16 weights, FP32 activations, separately rounded FP32 products and
FP32 accumulation in original column order. It already has a dedicated matrix
engine. It is a single-token GEMV engine, rather than a general multi-token
tile-MMA engine. The programmable ISA and scratchpad surround this engine;
LunaFlux's language-level tiles do not imply a matching general hardware tile.

In this design, "Tensor Core-like" means an FPGA-built specialized matrix
datapath, not a fixed-function Tensor Core primitive. The lanes use DSP/LUT
logic and explicit FP32 rounding. Parallel output rows preserve each row's
original reduction order. A future multi-token tile engine would also need
LunaFlux scheduling, activation buffering and weight reuse across independent
tokens. That is most useful for prefill or batching; a single decode token
does not supply that reuse by itself. This experiment does not introduce a
general tile-MMA instruction or a reordered reduction tree.

`scripts/pblaze3-matrix-profile.mbtx` partitions the 24 accepted headline tokens:

| Exclusive matrix activity | ms/token |
|---|---:|
| MAC issue | 77.602133 |
| Weight bank wait | 27.025217 |
| Row result writes | 4.133333 |
| MAC drain | 0.706761 |
| Command credit wait | 0.130625 |
| Advance and bank handoff | 0.037967 |
| Total | 109.636037 |

The FPGA total is 135.435870 ms; wall time is 138.841675 ms. Matrix reads
move 1,191,968,768 bytes/token. MIG's separately measured read scope has
90.765283% payload duty. Its time overlaps MAC issue and must not be added to
the exclusive partition. Physical DDR peak at the configured rate is
12.8 GB/s, making the raw payload floor 93.122560 ms. Removing compute alone
cannot remove that transfer time. No claim of 10 tokens/s follows from these
individual budgets.

## Decision and device contract

The exact model scan found matrix biased exponents from 90 to 127. Preserve
all signs and seven mantissa bits; encode exponents 80..143 in six bits:

```
code[6:0]  = BF16[6:0]
code[7]    = BF16[15]
code[13:8] = BF16[14:7] - 80
```

Pack codes little-endian. Each original 1024-byte slot holds 512 codes in
896 bytes followed by 128 zero padding bytes. Original matrix base addresses,
row pitches and aperture extents remain unchanged. Read seven physical
128-byte AXI beats (`ARLEN=6`); decode into eight original logical beats.
The last decoded beat requires no new input. Physical read credits count
physical RLAST handshakes, never decoded packet completion.

The startup encoder must reject every unrepresentable word, including zeros,
subnormals, infinities and NaNs. This restriction applies only to encoded
weights: raw BF16 remains supported. No quantization, approximation, product
rounding change, FMA substitution or reordered sum is permitted. Exact numeric
admission is established from actual bytes, not a model name or histogram.

Opt-in hardware parameter `lossless_e14` defaults to false. E141 capability
is `0x45313431` at control offset `0x2a8`. Opcode 4 flag 2 means E14 row-major
weights; flags 0 (raw rows) and 1 (the existing 16-row layout) retain their
meanings. E14 requires a 1024-byte-aligned base, rows divisible by 64, columns
1024/2048/3072, and disjoint scratch source/destination. It uses the existing
ordered 1 KiB stripe profile. Bit 25 on the exact `f8`/`fc` request tags marks
encoded reads (`fa`/`fe`); unknown tags must not be normalized into valid ones.
Faults poison and drain the transport under its existing coordinated-reset
contract. A held successful response must remain stable on a later fault.

LunaFlux owns admission, packing and opcode selection. LunaChip owns decoding,
transport and arithmetic. Neither product imports the other. Model residency
identity must include the encoding, and capability checking precedes upload or
reuse. The first integration uses existing host FP32 embedding input, since
the tied embedding/output matrix becomes encoded; its full host cost remains
inside the token timer. Raw indirect embedding reads cannot use encoded bytes.

Physical payload becomes 1,042,972,672 bytes/token, 12.5% less, with an ideal
81.482240 ms transfer floor. A previously evaluated variable group codec
would save 17.3249%, including its index, but needs variable parsing and index
reads with unmeasured throughput. E14 is selected first for its fixed-rate
decoder, unchanged addresses and absence of index traffic. These are
feasibility budgets, not measured latency savings.

At the accepted baseline, wall time outside the matrix phase is 29.205638 ms.
Even combining the ideal E14 transfer floor with that unchanged outside time
would require 110.687878 ms/token, before accounting for remaining matrix
inefficiencies. Thus this step alone does not establish 10 tokens/s. Further
reductions or overlap outside the matrix phase remain necessary unless those
costs also change in the measured candidate.

## Qualification requirements

1. Exhaustive code restoration, arbitrary input/output stalls, physical
   framing faults, partial-block reset, credit accounting, aperture boundaries,
   mixed raw/encoded reads and unchanged default-profile behavior.
2. LunaFlux exact packing/admission and residency separation; whole-model
   source/packed round trip; original-order full-logit reference comparison.
3. Pinned independent RTL replay, synthesis/formal gates and complete-system
   replay, then independent reopened routed setup/hold and CDC/reset checks.
4. On `.191`, paired complete Qwen3-0.6B runs, full 151936-word logits outside
   timing, resident weights/programs, one startup per token. Record cycles,
   wall tokens/s, exposed wait and physical DDR bytes. Report physical bandwidth
   separately from logical-equivalent bandwidth; never claim over-peak physical
   utilization from decoded bytes.

Active host evidence: `/work/builds/pblaze3-matrix-20261121-a1`.
The sealed READY evidence remains immutable. The new profile report is
`matrix-profile-v1.json`; early compiler failures are retained with their logs.

## Digital evidence to date

- `full-model-e14-v1.json`: actual production encoder independently round-trips
  every word in all 197 matrices. Model SHA-256 is
  `f47f71177f32bcd101b7573ec9171e6a57f4f4d31148d38e382306f42996874b`.
- `bridge-verilator-v2/receipt.json`: pinned Verilator 5.050 agrees with
  LunaWave for every output and timestamp under stalled and faulted traffic.
- `formal-v2/receipt.json`: physical credit assertions pass 40-edge BMC.
  `negative-v2/receipt.json` records the expected over-credit counterexample
  at edge 9. This is bounded safety evidence, not an unbounded liveness proof.
- `system-replay-v2.log`: complete ordered-matrix replay, including E141
  physical byte counts, K=1024/2048/3072, raw/encoded transitions, reset,
  cancellation, existing SWG1 and reduction behavior, passes.
- `xsim-v1/SIMULATION_COMPLETE`: actual vendor XPM FIFO models pass both the
  focused SWG1 replay and E141 64/384/512-row replay, in-flight reset and raw
  mode transitions at the 120/300 MHz clock ratio.
- `yosys-v1`: all three canonical modules pass pinned Yosys 0.68 lowering,
  memory collection, zero combinational SCCs and strict structural checks.
- `flux-test-v1.log`: 5,551 native tests pass; model-specific external-asset
  tests retain their pre-existing skips. Strict native checking also passes.
- `chip-test-v1.log`: all 1,428 LunaChip native tests pass, including the
  complete integrated-controller regressions. `moon info`, `moon fmt` and
  strict native checking also complete on `.191`.
- `report-regression-v1/performance.json`: updated physical/logical bandwidth
  accounting reproduces the sealed raw baseline exactly: 7.202448419762424
  tokens/s and 84.93791157843205% matrix-phase MIG utilization.

No new bitstream has been programmed at this checkpoint. E141 retains the
original DDR allocation size because its slots include padding; its benefit
is reduced reads during inference, not smaller allocated model storage.

`baseline-mig-v1` uses the new client on the unchanged qualified raw image:
12 complete physical outputs pass post-timing full-logit validation, with
zero uploaded weight bytes and resident programs. Scoped MIG payload duty is
90.764707%, pending-read gaps are 9.078413 ms/output, R-channel backpressure
is zero, and scoped physical bytes reconcile exactly with the scheduler.
This diagnostic ran while the build VM was active; its host wall time is not
a headline performance measurement. Headline comparisons require separate
monitor-disabled runs after build activity finishes.

## First physical attempt

`route-v1` finishes routing but fails setup: worst slack -0.471 ns, from
`core_i/lc_n51_reg[3]` (core state) to the CE of `control_i/lc_n909_reg[2]`.
Following the emitted controller identifies this as the streaming logits
argmax's best ordering-key register, not the E141 expansion datapath. The
path crosses store-commit/transport-health gating before argmax admission
and comparison: 19 logic levels, 8.454 ns total data delay, of which 7.161 ns
is routing. This image must not be programmed. A post-route physical
optimization is evaluated with clocks and acceptance constraints unchanged.

The initial routed design uses 132055 LUTs, 177378 flip-flops, 132 DSPs and
392.5 BRAM36 equivalents. Relative to READY, the complete implementation has
2846 more LUTs and 1681 more flip-flops, with unchanged DSP/BRAM counts. These
are whole-design placement/optimization deltas, not isolated decoder costs;
final accepted utilization must be reported separately.

`postroute-preserve-v1` stopped before opening a checkpoint because its
relative script filename was resolved after changing the working directory.
`postroute-preserve-v2` uses the same driver with an absolute source path;
the unsuccessful first invocation is retained.

`postroute-preserve-v2` reduces TNS to -7.177 ns and preserves +0.015 ns hold
slack, but still fails setup at -0.226 ns. The worst path now runs from the
PCIe `tlp_stg3_hdr_tag_reg[1]` to its tag lookup distributed RAM. The core's
worst path is -0.084 ns. `postroute-retime-v1` evaluates ordinary
`AlternateFlowWithRetiming` on that existing checkpoint; no resynthesis or
timing relaxation is used.

The retimed checkpoint still fails at -0.226 ns (PCIe), TNS -5.808 ns,
hold +0.015 ns; its core group reaches -0.074 ns. Since another local
optimization did not improve the worst path, `timing-route-v1` evaluates
`route_design -directive AggressiveExplore -tns_cleanup` on that checkpoint.
All completion, fixed-clock, setup/hold, reset and CDC gates remain required.

`timing-route-v1` leaves the timing unchanged. `branch-route-v1` then reroutes
four measured PCIe input branches while checking their full logical sink sets.
The router cannot meet the 500/500/500/2400 ps branch-delay budgets: it returns
805/725/787/2674 ps, respectively. Whole-design setup remains -0.226 ns.
These are router budgets, not timing exceptions; none of these images qualifies.

`netdelay-route-v1` reuses the completed synthesis/optimization checkpoint with
`ExtraNetDelay_high` placement and ordinary pre/post-route physical optimization.
The reason for changing placement is the measured worst PCIe path's 86% routing
delay and the unsuccessful individual branch routes. The RTL, arithmetic,
120/300/200 MHz clocks and all acceptance gates are unchanged. It finishes
with setup -0.317 ns, now on the core path from `lc_n8214_reg[23]` to
`lc_n8294_reg/D`. It does not qualify. The live board and its resident weights
remain on the qualified raw image.

The read-only `placement-probe-v1/v2` compares unchanged PCIe primitives
against READY. For example, the tag register / first decode LUT move from
SLICE_X116Y249 / X114Y251 in READY to X129Y295 / X131Y306 in the failed
candidate. The throttle's first two LUTs are four rows apart in READY and
22 rows apart in the candidate. These observations motivate local placement
work instead of more unchanged branch routing.

`pcie-clone-v1` attempts a parallel, identical-input FDRE at X132Y306/DFF.
Vivado rejects that placement because the slice clock resource is already
used by 120 MHz logic, conflicting with the 250 MHz PCIe clock. No checkpoint
or image is qualified by that attempt. The inventory's initial flip-flop-only
control-set check was insufficient: distributed RAM/SRL clocks also matter.
The probe now includes their clock pins and labels its findings as candidates
requiring `place_cell` legality checking. `pcie-clone-v2` instead evaluates
the observed free B5FF in the original register's slice X129Y295. Its driver
retains the identical-initial-state/clock/enable/reset/data proof, exactly one
additional FDRE, the 32/1 sink partition, and all original timing gates.

`pcie-clone-v2` passes the parallel-register equivalence checks before and
after routing, but worsens the first tag branch from 0.805 to 0.942 ns.
Whole-design setup becomes -0.361 ns. It is rejected without programming.
Reducing fanout alone did not shorten this physical route.

`placement-probe-v3` inventories free LUT resources at measured candidate
path locations, including the tag chain, transmit throttle and interrupt
control. `lut-placement-v1` evaluates moving six existing LUTs into those
locations. Its driver checks each original primitive, truth table, location,
all connected net endpoints and total primitive count. It retains the same
clocks and complete setup/hold, reset and CDC acceptance gates. This local
placement attempt fails legality checking at X114Y199/A6LUT: an existing
MIG calibration signal uses its physical output connection. In
`lut-placement-v2`, explicitly unplacing the moved LUTs and releasing the
destination sites' data nets does not resolve that conflict. A route passing
through a site need not have a logical endpoint there.

`lut-placement-v3` tries the observed vacant X113Y199/D6LUT instead, but
Vivado finds its output connection occupied by GROUND. That attempt also
stops before routing or checkpoint acceptance. Logical BEL vacancy is not
enough to select a legal destination. Further placement work must inspect
the physical route resources or use legalizer-assisted placement; it must
not remove existing nets or weaken the full timing gates. All these runs
leave the live image and resident model unchanged. There is no E141 board
measurement, speedup claim or accepted bitstream at this checkpoint.

## November 22 timing-closure continuation

The continuation uses `/work/builds/pblaze3-e14-closure-20261122-a1` for new
physical evidence and retains the existing validated E141 inputs. The Mac
still performs editing and transport only. Fresh baseline warm measurements
are collected while Vivado is idle, with reference evaluation after timing.

The installed Vivado's BEL property inventory identifies `IS_USED`, rather
than the `IS_OCCUPIED` name found in one documentation page. The first
read-only physical probe retains those invalid-property warnings; its full
property dumps nevertheless show the actual physical use. X114Y199/A6LUT
implements a pass-through equation and X113Y199/D6LUT generates zero, both
with `IS_USED=1` despite having no ordinary logical cell. The second probe
uses the observed property and inventories both LUT halves, reservations,
prohibitions and physical equations. No net or cell is changed by the probe.

The local-placement driver now rejects physically used, reserved or
prohibited resources before mutation. The next measured placement plan
targets six PCIe LUTs at physically unused locations, with the original
functions, complete logical connectivity, arithmetic and clocks preserved.
Full routing, setup/hold and independent reopened audit remain required.

The new raw baseline completes 24 outputs with all 151936-word logits
matching the original golden outputs byte for byte: **7.200333486 tokens/s**,
16,252,240.375 start-to-DONE cycles/output, 27.024798 ms exposed weight wait,
10.872106 GB/s matrix payload bandwidth (84.938325% of peak), and zero
timed weight upload. Its report is retained as
`pblaze3-matrix-20261121-a1/baseline-performance-v1.json`; reference evaluation
and logit transfer remain outside timing.

`closure/lut-placement-v1` now passes placement legality and full LUT/net
identity checks, but setup worsens to -0.674 ns. Moving the middle decode
LUTs elongates a neighboring `rclp_mem_addr[5]_i_42` input branch, so this
checkpoint is rejected. `closure/core-clone-v1` independently duplicates
the three-input request-valid LUT for its one critical receiver. Its truth
table, inputs, 5/1 output partition and unchanged sequential inventory pass
before and after routing, but setup worsens to -0.359 ns; it is also rejected.

The next flow reuses the qualified READY PCIe placement for matching
LUT/FDRE/FDSE cells in the unchanged vendor IP. It compares primitive type,
initial value and register control nets before applying BEL/LOC constraints
to existing cells. It imports no reference logic or routing, changes no
clock or timing exception, and reuses the existing E141 optimized checkpoint.
`reference-placement-v1` exposes the vendor requirement to set BEL before
LOC; it stops after 17 anchors. `reference-placement-v2` corrects that
ordering, but stops at a generated FIFO output register: the reference's
B5FF placement conflicts with the candidate's BFFMUX routing resource.
`reference-placement-v3` leaves generated FIFO placements unconstrained and
records any incompatible remaining anchors, clearing both constraints on
those cells. It still requires at least 1000 matching anchors and 90% of the
eligible reference inventory, then the unchanged full placement, routing and
qualification gates. Its actual inventory selects 33,780 of 36,887 cells;
30 names are missing, 3055 signatures differ and 22 placements are incompatible.
The pre-placement checks pass, but placed timing is -3.155 ns. A separate
read-only timing report of `placed.dcp` (SHA-256
`8e66a84900a2620023acda1e3300781e7b1a03c0599d26db854ad0c90479f7a7`)
identifies a new DMA arithmetic detour: fixed LUTs at X122/X121 feed an
unconstrained carry chain at X81, then another at X124/Y174, before returning
to a fixed register at X121/Y210. The first chain crosses about 40 columns
in each direction. This is a placement-estimate result, not routed timing.
The run is deliberately stopped at the start of routing; the checkpoint,
diagnosis and completed-stage logs are retained.

`reference-placement-v4` includes matching CARRY4 placements and explicitly
requires all four carry cells on that measured path to occupy their reference
locations before placement may begin. It is stopped during slow reference
inventory generation, before opening the candidate. `reference-placement-v5` reads INIT only
for the known LUT/FF types, uses an empty initialization field for CARRY4, and
adds inventory progress messages. Its physical constraints and qualification
requirements are the same as v4. It selects 34,336 of 37,486 eligible cells,
but stops at the first explicit carry-position check. All four expected carry
records are present in its applied-anchor file. The next check records actual
LOC/BEL values and accepts both relative and consistent absolute BEL names.

The v5 anchor inventory is pinned by SHA-256
`7b3b97e0c8014c06e0c182e8071c9eee3ae3ab12972730cdd6f75512d6c1a09b`.
Replaying it retains the original 37,486-cell coverage denominator and
rechecks every cached signature against the same optimized checkpoint.
`reference-placement-v6` is stopped in slow text-only dictionary loading.
`reference-placement-v7` uses Tcl associative arrays plus an ordinal array
to retain the exact anchor order; all 34,336 records load successfully before
opening the candidate. It also saves `constrained.dcp` before the explicit
carry-position checks, so any remaining discrepancy can be examined without
repeating reference extraction. All cached entries pass again with zero
missing, different or incompatible entries. The saved checkpoint is
`1a00c660fc70fc4cb8b7ddb1be2692c66f7bdfa6c91593a0890973ed69368112`.

The v7 failure is a checker-format error: the cell's BEL property is
`SLICEM.CARRY4` or `SLICEL.CARRY4`, whereas `get_bels -of_objects` supplies
the actual `SLICE_X.../CARRY4` resource. The physical locations are correct.
`reference-placement-v8` compares the actual physical BEL object and LOC,
then resumes from the pinned v7 constraint checkpoint. It verifies the v7
driver and provenance hashes and retains all original full-design timing,
clock, reset, CDC and bitstream gates. All four carry-location checks pass.
Post-placement setup is -1.014 ns, not a routed qualification result. The
worst path is now the ordered reduction's two-edge FP32 feedback adder,
from `core_i/lc_n8214_reg[3]` to `core_i/lc_n8294_reg`: 35 logic levels,
9.320 ns data delay (3.248 ns logic and 6.072 ns estimated routing). The
consumed placed checkpoint is
`8972f9a9a8d6823b07df22fb559f8cad1285801cfc62ef49d2f0e8d0f456b496`.
The independent read-only report is `closure/placed-timing-v2`. Routing
continues with the original E141 source bundle; no image is qualified yet.

The next source candidate shortens that measured adder path. Its alignment
previously used a variable right shift followed by a variable left shift
and comparison to calculate sticky. The bounded adder now uses the existing
27-bit constant-stage sticky barrel shifter, extended from eleven-bit packing
distances to eight-bit addition distances. Each discarded portion is ORed
into bit zero, including overshifts. The reference combinational adder remains
unchanged. No pipeline edge, issue interval, accumulation order or rounding
point changes. Native tests, bounded equivalence against the original adder,
complete emitted-system validation and fresh physical qualification remain
required for this new source candidate; the old source's proof receipts do
not qualify a changed core.

`compact-adder-formal-v1` passes BMC5 against the unchanged original
combinational adder delayed by two registers. Both raw operands and later
resets are unconstrained after the assumed first-edge reset; this checks
the pipeline prefix, not unbounded whole-core behavior. The result-bit-flip
negative control fails at step two and retains its counterexample. The
independent arithmetic placement probe completes at 120 MHz with internal
setup +0.354 ns and hold +0.082 ns. It is an isolated register-to-register
probe, not whole-board timing acceptance; OOC external ports are excluded.

The new complete source bundle is `closure/compact-board-v1`, inventory
SHA-256 `2459f8a5dd0569acfef1be4e5594aba286d44f872e2a9d3651c10fa6b0789b64`.
Its controller and bridge RTL are byte-identical to `matrix/board-v1`;
the core and its matching wrapper port mapping are regenerated together.
Native info, formatting and strict check pass. Pinned Yosys process lowering,
memory collection, strict connectivity and zero-SCC checks pass on all three
actual modules. Whole-board synthesis reuses the prior vendor IP cache in
`closure/compact-opt-v1`. The complete Verilator replay reuses the one active
cache, preserving its old generated command manifest before rebuilding.
Native package tests and complete-system simulation are still running; no
new image has been programmed and no candidate performance is claimed.

`compact-replay-v1` stops at simulation time zero because the new replay
driver used the build directory instead of the reference-data directory.
The retained failure predates any accelerator transaction. The corrected
driver verifies all three original fixture hashes and executes the same
compiled design from `reference/`. `compact-replay-v2` passes the complete
ordered-system replay, E141 physical-byte/matrix checks, SWG1 aliases/faults/
reset transitions and the two-cycle dependent-reduction monitor (15 pairs).
The independent adder uses 498 slice LUTs versus the old probe's 538, with
136 registers in both and CARRY4 count 25 versus 28. These isolated resource
and timing results do not establish whole-board resource counts or speedup.

The original-source `reference-placement-v8` finally completes routing but
fails setup at **-0.824 ns**; its worst hold report is **+0.014 ns**. The worst
setup path is term register `lc_n8201_reg[2]` to sum-sign `lc_n8294_reg`,
28 logic levels and 9.127 ns data delay (2.929 ns logic, 6.198 ns routing).
This full PCIe placement reuse is rejected and produces no accepted bitstream.
The changed-source compact-adder candidate will use ordinary full placement
from its own optimized checkpoint, keeping all timing and physical gates.

`compact-opt-v1` completes synthesis/optimization with checkpoint SHA-256
`7aab2ab3dd4ca46d384d4e962d27cf9bc768f0f44660108b43362a232a74b19b`.
`compact-route-v1` starts ordinary Explore placement/routing from that input.
The long targeted native package run is explicitly stopped when superseded by
the required full-project native release suite (`compact-chip-test-v1.log`);
no completed pass is claimed for the stopped package run. The result collector
now accepts an explicit candidate validation profile and rechecks the new
arithmetic proof inputs, expected positive/negative outcomes and current
full-suite logs, alongside the original full-logit and physical gates.

`compact-validation-v1/SIMULATION_COMPLETE` binds the changed board bundle,
complete Verilator replay and pinned Yosys reports to the unchanged E141
bridge proofs and complete-model roundtrip. `compact-xsim-v1` also passes
real vendor XPM replay: SWG1 focused cases, E141 rows 64/384/512, in-flight
reset and the subsequent raw BF16 path. All source fixture hashes match the
previously qualified inputs. These digital gates pass while native full-suite
execution and whole-board placement/routing continue.

The compact candidate's read-only placed diagnosis (`compact-placed-timing-v1`)
uses checkpoint `90ef9b3576355f32c0bfbb5a0c169adeca8b837cdaefdea2566afc1b6a5c2554`.
Its worst setup is -1.056 ns from bridge `lc_n719_reg[0]` through
`ddr_response_last` and controller scratch ownership to a scratchpad BRAM
address pin. The 8.818 ns path has 0.985 ns logic and 7.833 ns estimated
routing (88.830%), across 13 logic levels. The source register has fanout two;
the long branches are a nine-load `ddr_response_last` net (1.632 ns) and a
32-load terminal scratch-address net (1.780 ns). This is not evidence for
blindly replicating the source register. The arithmetic path is no longer
the worst placed path. Final routing remains the acceptance criterion.

The compact candidate's full native release suite completes with **1428/1428**
tests passing (`compact-chip-test-v1.log`). This supersedes the explicitly
stopped package-only run. All current digital gates are complete; whole-board
routing and subsequent physical qualification remain pending. No measured
candidate speedup or full-model board-logit result is implied by these tests.

`compact-route-v1` completes routing but fails setup at **-0.487 ns**, with
hold **+0.015 ns**. The final worst path differs from the placed estimate:
controller request-data register `lc_n517_reg[28]` passes through request
shape/extent validation to streaming read-address register `lc_n708_reg[29]`.
It has 25 logic levels and 8.838 ns data delay (2.453 ns logic, 6.385 ns route).
The bounded FP32 adder's normalization/rounding half also has a -0.394 ns
path. The routed input checkpoint is
`9dff315735c40ef799828059ff0bcc24cf6236ab81582b449eb11549555b2808`.
`compact-retime-v1` applies the existing post-route retiming flow to this
checkpoint, preserving the full setup/hold, clock, reset and route gates.
No candidate programming or inference result is available yet.

An additional, **not yet connected** request-check candidate is retained in
`targets/pblaze3_axi/e14_request.mbt`. It evaluates the unchanged raw-header
validator in parallel with the six exact E141 cases, using constant aperture
thresholds for encoded requests. It preserves conservative logical-slot extent
and all scalar/line/burst flag rules. `request-formal-v1` proves equality to
the original normalized-header validator over all 68 input bits without any
assumptions. This is a combinational proof (one symbolic step), not a sequential
bridge qualification. `request-negative-v1` rejects the final legal slot and
fails at step zero as expected. The explicit boundary/flag native regression
passes 1/1 in `request-native-v2.log`; the preceding `request-native-v1.log`
matched zero tests because of an incorrect package filter and is not a pass.
These functions are not used by `compact-board-v1` or its physical repair.

`request-native-v3.log` also passes the two public documentation examples,
3/3 targeted tests in total. Current-source full native regression completes
with **1431/1431** in `request-chip-test-v1.log`; the final collector's profile is
`closure/compact-validation-profile-v2.json`. The older complete compact-core
1428-test result remains retained separately.

`compact-retime-v1` finishes with setup **-0.082 ns**, hold **+0.015 ns** and
TNS -3.060 ns. Its refined checkpoint is
`b2ea81ad8497c7484ea78290c4b5c72e64c71edc4bbe5ec7b9c3a4231d220597`.
The worst path has no intervening logic: `core_i/lc_n120_reg[2]` drives a
261-load address net to `layer_memory_58` ADDRBWRADDR[13], with 8.114 ns routing
delay (97.325% of the data path). Remaining setup violations are all smaller
than 0.1 ns. `compact-endpoints-v1` uses the existing bounded endpoint-pin
repair flow to reroute only failing sink branches, without changing logical
connectivity, pipeline latency or timing constraints. Full final gates remain
required; no candidate has been programmed.

`compact-endpoints-v1` selects 96 failing pins on 50 networks but stops during
unroute: Vivado cannot map 27 intra-Slice register terms to routable physical
pins. No new checkpoint is saved and no acceptance gate is bypassed. The
unchanged retained retimed checkpoint feeds `compact-endpoint-nets-v1`, which
uses the existing whole-terminal-net mode on the same bounded failing set.
This avoids treating an intra-Slice register input as an external sink pin.

`compact-endpoint-nets-v1` completes routing, skipping 27 intra-Slice networks
and routing the other 23. Setup remains **-0.081 ns**, hold **+0.015 ns**;
the worst-32 list no longer contains BRAM address paths. The retained refined
checkpoint is `cf54e84a763946e2d6bfc5c8f651a09430a86b5ca6b325e02f0421974088d335`.
The remaining worst path is the request validator, followed by FP32 rounding.
`compact-preserve-v1`, an independent AggressiveExplore attempt on the older
retimed input, is explicitly interrupted before optimization completes because
this improved routing became available; its logs remain retained and it has
no completed physical result. `compact-preserve-v2` uses the same existing
full-gate flow on the newer checkpoint. There is no additional synthesis run.

`compact-preserve-v2` completes at setup **-0.055 ns**, hold **+0.015 ns**.
The final report has only two failing path families: bounded FP32 rounding
(-0.055 ns) and request extent/address control (-0.045 ns); the PCIe and MIG
paths are nonnegative. Its refined checkpoint is
`e89a5a7916d3f825ac01231424ff22cbdbe0af7b2b19e032d7bc488dbb4ce012`.
`compact-branches-v1` targets four measured common upstream LUT input branches
with 350/350/400/750 ps router budgets. It checks exact checkpoint identity,
fanout, original driver/sink connectivity and primitive count, finalizes and
reopens the checkpoint, then runs the unchanged complete physical gates.
These budgets guide the router; no STA constraint, clock, arithmetic operation
or pipeline latency changes. A passing bitstream is still required before
programming or reporting candidate inference performance.

`compact-branches-v1` preserves connectivity but finishes at the same
**-0.055 ns** setup slack after reopening. Each requested branch exceeds its
router budget (550/556/575/931 ps measured); no timing constraint is relaxed.
`compact-trees-v1` instead unroutes each of those four complete data networks,
routes the critical load first, temporarily preserves its physical route while
reconnecting the other loads, then removes that temporary routing lock. The
same identity/connectivity and complete physical gates apply. Its automation
build v2 rejects ambiguous boolean precedence; parenthesized build v3 passes.

The next source candidate replaces the bounded adder's serial rounding carry
path with `addition_pack_lookahead`: fraction increment, carry detection and
subnormal promotion are parallel, as are the current and incremented exponent.
The carry case has zero low fraction bits, allowing the redundant fraction
selection to be removed. Nine-bit exponent wrap remains explicit. The original
`addition_pack`, unbounded reference adder and feedback adder remain unchanged;
the bounded pipeline still has two edges and reduction feedback II=2.
`lookahead-adder-formal-v1` passes the same arbitrary-operand/reset BMC5, and
`lookahead-adder-negative-v1` fails at step two as expected. New native rounding
edge cases include subnormal promotion, overflow and exponent wrap.

The previously proved parallel request validator is now connected **only**
when `lossless_e14 && prefetch_row_blocks && strided_rows`. Other profiles retain
their parameterized validator. The changed bridge receives new BMC40,
negative-control and complete replay evidence under `lookahead-bridge-v1`;
the earlier bridge receipts do not qualify this changed implementation.
New info/fmt/strict check pass, and the full native suite is running.
`lookahead-board-v1` stopped on a missing relative script path when invoked
outside the source directory; its partial output is retained. The corrected
invocation produces `lookahead-board-v2`, inventory SHA-256
`6d9accff1716786a10f2c0a527ace5c4a75bd71264e044bea924fb63bab5fa6e`.
`lookahead-opt-v1` synthesizes this new source. No candidate programming or
candidate full-model performance result has occurred.

The final `compact-trees-v1` result remains unqualified at **-0.051 ns** setup
and **+0.015 ns** hold, with unchanged connectivity and a fully reopened
checkpoint. No further physical-only retries on that source are started.
The lookahead source passes pinned Yosys and complete Verilator system replay
(`lookahead-yosys-v1`, `lookahead-replay-v1`), including E141 physical-byte
accounting, matrix rows, SWG1 transitions/fault/reset cases and 15 dependent
reduction issue pairs at II=2. The changed bridge also passes independent
LunaWave/Verilator output-and-timestamp comparison in
`lookahead-bridge-v1/bridge-verilator-v2`.
The current executable re-exports the combinational request proof into
`lookahead-request-input-v1`; a complete directory comparison to
`request-formal-input-v1` is byte-identical. The earlier 68-bit proof therefore
covers the exact helper now selected by the complete-profile bridge.

`lookahead-bridge-v1/formal-v2` completes BMC40 in 1163 seconds; its negative
control fails at step nine and retains the complete counterexample.
`lookahead-xsim-v1` passes all vendor replay cases, including encoded rows
64/384/512 and a subsequent raw BF16 matrix. `lookahead-validation-v1` binds
these current-source digital gates. The result collector must use
`lookahead-validation-profile-v1.json`, not the earlier compact-source profile.
`lookahead-opt-v1` passes synthesis/optimization with checkpoint SHA-256
`2ed7f8fdb22920fc91b9677f576ca8b663ca1ff76afeb98cc9a34426412f9d90`;
`lookahead-route-v1` performs ordinary full placement and routing from it.

`lookahead-chip-test-v1.log` completes with **1432/1432 passed, zero failures**
and process exit zero. This includes the new rounding edge cases and all
existing board, DDR, reset, fault and simulator regression packages. Together
with the strict check, arithmetic/request proofs, new bridge proofs, pinned
Yosys/Verilator replay and vendor XPM replay, the current lookahead source's
digital gates are complete. Whole-board physical closure is still required;
intermediate router timing is not a qualified result.

`lookahead-route-v1` completes with setup **-0.135 ns** and hold **+0.015 ns**.
The worst path is PCIe RX control at 250 MHz; the next family is the 200 MHz
DDR width converter at -0.054 ns. A core reset-to-BRAM path is -0.022 ns.
The previous rounding/request paths no longer appear in the worst-32 list.
The fully routed checkpoint SHA-256 is
`49131af180f8419cb591afa430be3ee824298cce64aa91180a3dd862e4773c5c`.
`lookahead-retime-v1` applies the existing guarded post-route
`AlternateFlowWithRetiming` flow to this checkpoint. The arithmetic, source,
clock periods and timing exceptions remain unchanged. The failed route is
retained and is not programmed.

`lookahead-retime-v1` finishes at setup **-0.020 ns**, hold **+0.015 ns**,
TNS -0.509 ns. PCIe no longer fails. The complete failing endpoint selection
identifies three terminal networks: DDR width-converter data-register control,
weight-return pipeline enable and the memory AXI upsizer's command payload.
Its retained routed input for the
next repair has SHA-256
`4a0bbc6d1e0e7bedcee0acb23bc2135eb43ddb8f7fdc3f099a4667105a373734`.
`lookahead-endpoint-nets-v1` reuses the existing bounded terminal-network
rerouting flow, selecting only measured failing nonclock endpoint networks.
It retains the original complete-route, setup/hold and clock/reset gates.

`lookahead-endpoint-nets-v1` regresses to setup **-0.248 ns**, hold **+0.015 ns**
after rerouting those three complete networks; it is not used as the next
input. `lookahead-preserve-v1` applies guarded `AggressiveExplore` to the
better retained `lookahead-retime-v1` checkpoint instead. That input's main
DDR path includes a 2.113 ns five-load upstream control branch feeding a
1024-load terminal network. Rebuilding the large terminal tree is not an
improvement in this trial. No source, clock or arithmetic change is made.

`lookahead-preserve-v1` remains at **-0.020 ns** setup and **+0.015 ns** hold.
`lookahead-ddr-branch-v1` then reroutes only the measured five-load network's
critical branch, preserving its other branches. Connectivity checks pass,
but finalized/reopened timing remains **-0.020 ns**. The guarded generator
is `scripts/pblaze3-e14-ddr-branch.mbtx`; its first source version is retained
as `ddr-branch-source-v1.mbtx`. Formatting and strict native automation builds
v1/v2 pass. The v2 `tree` mode instead rebuilds this small upstream network,
routes the critical load first, temporarily preserves that physical branch
while reconnecting the four other loads, and releases the routing lock.
`lookahead-ddr-tree-v1` is running; its 2000 ps request is a router budget,
not a timing constraint. All original STA and logical-connectivity gates remain.
The initial branch measures 2099 ps, short of that requested budget; this is
not final setup acceptance. The large downstream 1024-load tree is preserved.

The separate read-only `pblaze3-e14-ddr-probe.mbtx` prepares inspection of the
three-load `current_word_1_reg[0]` source, its exact control/data nets and nearby
flip-flop occupancy. It does not change a checkpoint or qualify an image.

`lookahead-ddr-tree-v1` also finishes at reopened setup **-0.020 ns**, hold
**+0.015 ns**: connecting the other four loads removes the isolated branch
gain. Its checkpoint is not consumed by the next trial. The read-only probe
completes and identifies the original FDRE at `SLICE_X96Y148/C5FF`, INIT zero,
with three output loads. Its clock/enable/reset match another occupied
register in the same Slice; `SLICE_X96Y148/CFF` is unused and not prohibited.
The immediately adjacent load Slice contains a 300 MHz MAC register, so a
free flip-flop there is not sufficient evidence of compatible clock controls.

`lookahead-ddr-relocate-v1` instead tries moving the original register from
C5FF to CFF within its existing Slice, using the retained retimed input.
`pblaze3-e14-ddr-relocate.mbtx` checks exact input identity, unchanged logical
register parameters and C/CE/D/R/Q nets, all three output sinks, and unchanged
primitive/sequential counts before and after routing. It finalizes and reopens
the checkpoint before the original complete physical gates. This is a
placement experiment, with no extra register or pipeline stage; no delay gain
is inferred from the physical pin name. Its formatting/native automation build
passes. Final timing and full-model board measurements remain outstanding.

`lookahead-ddr-relocate-v1` is rejected at setup **-0.254 ns**. The measured
source path's logic delay falls from 0.987 to 0.925 ns, but routing grows from
3.782 to 4.077 ns; moving the original three-load register is not an improvement.
Its logical-invariant checks pass, and the better retimed input remains intact.

The next trial creates a parallel FDRE at the observed free CFF while keeping
the original at C5FF. Only the carry input moves to the replica; the original
keeps the other two loads. `pblaze3-e14-ddr-clone.mbtx` adapts the retained,
hash-pinned READY register-copy driver and checks identical INIT, inversion,
C/CE/D/R and physical clock, exact 2/1 output partition, and exactly one extra
primitive/sequential cell before and after routing and after reopening.
This preserves state at every clock edge without adding a pipeline edge.

`lookahead-ddr-clone-v1` stops in the checker before routing because its new
generator used `String::replace` as though it replaced all occurrences.
The actual inventory is correct (372473→372474 primitives and
205248→205249 sequential cells), but a second old placement literal remained
in the checker. The failed generator source is retained as
`ddr-clone-source-v1.mbtx`; no checkpoint or bitstream is accepted. The fix
performs exactly the asserted number of replacements and rejects stale
coordinates/names. Native build and driver generation v2 pass;
`lookahead-ddr-clone-v2` is the corrected physical trial.

`pblaze3-e14-ddr-clone-gates.mbtx` adds independent reopened state/input/clock
and exact-sink verification to `audit-ddr-word-v1.tcl`. The paired
`program-ddr-word-v1.tcl` and updated result collector require
`DDR_WORD_CLONE_REOPENED_EQUIVALENCE_PASS` whenever the image declares
`E141_DDR_WORD_REGISTER_CLONE`. The audit also rejects an undeclared replica.
Both strict native automation builds pass. Derived post-route images must
carry that marker and use these extended gates; the old programming driver
does not qualify this new manual register replica.

`lookahead-ddr-clone-v2` routes and finalizes a checkpoint, then stops during
reopened verification: converting `get_cells`' collection representation to a
pin path retained list braces around the bracketed register name. No final
timing or bitstream is accepted. The retained checkpoint SHA-256 is
`adebc2a3ec221ee3f78e396e83bafd579fa16440da5bd282b086269651e7f4fc`.
The repair keeps scalar names when reopening and normalizes independent audit
cell lookups. `audit-ddr-word-v2.tcl` and `program-ddr-word-v2.tcl` supersede v1.

`pblaze3-e14-ddr-clone-refine.mbtx` reuses the saved checkpoint with the
hash-pinned post-route preservation recipe. It requires the declared clone,
runs the independent exact-state/input/clock/sink checks before and after
physical optimization, finalizes and reopens, then repeats the checks and all
original timing/reset/clock gates. It retains the replica declaration for
subsequent independent audit and programming. Its native build and driver
generation pass; `lookahead-ddr-clone-preserve-v1` is the active trial.
The original 1432-test digital result still covers the unchanged production RTL.

The independent reopened clone checks pass in `lookahead-ddr-clone-preserve-v1`.
Its measured input setup is **-0.250 ns**, hold **+0.015 ns**; AggressiveExplore
and finalized reopening leave those values unchanged. The source-to-LUT wire
grew from 0.279 to 0.571 ns, outweighing the LUT arc improvement. This branch
is rejected and is not used as the next placement input.

`lookahead-ddr-pin-probe-v1` reads the original retimed checkpoint and measures
`next_word0_carry_i_4__0`, LUT4 INIT `16'hFE02`, at `SLICE_X97Y148/B6LUT`:

| Logical input | Physical input | Worst path setup slack (ns) |
|---|---|---:|
| I0 | A3 | -0.020 |
| I1 | A4 | +0.086 |
| I2 | A5 | +0.120 |
| I3 | A6 | +0.107 |

`pblaze3-e14-ddr-pin-swap.mbtx` now evaluates exchanging physical inputs
I0/A3 and I3/A6 on that existing LUT. It starts from the original retimed
checkpoint, adds no cells, and checks unchanged logical INIT, complete logical
input/output connectivity, placement and primitive/sequential inventories
before and after routing and after finalized reopening. Physical pin mappings
are separately checked. All clock/reset/setup/hold gates remain unchanged.
Native compilation and driver generation pass; the active physical trial is
`lookahead-ddr-pin-swap-v1`. A shorter LUT arc alone does not establish a net
timing improvement; the new routes must be measured.

`lookahead-ddr-pin-swap-v1` is rejected at finalized/reopened setup **-0.047 ns**,
hold **+0.015 ns**. The full logical/pin/inventory checks pass. Its LUT-path
logic remains 0.987 ns; routing increases from 3.782 to 3.809 ns. Do not infer
pin delay from the A3/A6 labels or continue enumerating permutations without
new evidence. This checkpoint is not consumed.

Two existing vendor flows now evaluate the unchanged lookahead source:
`lookahead-netdelay-v2` reuses the completed optimized checkpoint with
`ExtraNetDelay_high` placement; `lookahead-control-replication-v1` starts from
the retained retimed checkpoint and applies the supported post-place control
driver replication flow followed by routing. The latter selects actual
failing multiple-load LUT/FDRE drivers and requires a real netlist expansion;
it uses no manual register replica. Both retain the complete original gates.
The new-placement v1 launch failed before opening a checkpoint because its
input path was incorrect; v2 uses the recorded `project/pblaze3.runs/impl_1/`
`pblaze3_wrapper_opt.dcp`, SHA-256 `2ed7f8fdb22920fc91b9677f576ca8b663ca1ff76afeb98cc9a34426412f9d90`.

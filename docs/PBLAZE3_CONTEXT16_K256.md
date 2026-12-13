# PBlaze3 sixteen-context, 256-column experiment

2026-11-29. Single agent; editing and transport on the Mac, all validation,
synthesis, routing and board execution on 192.168.2.191 / its existing VM.
Status: implementation, digital validation, physical acceptance and full-board
Qwen3-0.6B validation complete. At 120/300/200 MHz the sixteen-context image
achieves 7.701714369 tokens/s versus the historical 7.764794490 baseline: a
0.8124% regression, not a speedup. All 24 complete FP32 logit vectors match
bit-for-bit. The profile remains an explicit E142 experiment.

## Contract and layout

E142 (`0x45313432` at capability CSR `0x2a8`) admits external BF16 GEMV
flag 4. E141 flag 2 keeps its old meaning in the old profile; the E142-only
experimental profile rejects other external matrix layouts. A client must
check the exact capability before uploading weights or issuing instructions.
The resident weight identity includes `e14-context16-k256-pair-half/v1`.

The array retains 64 lanes and its exact eighteen-edge FP32 feedback loop.
Sixteen contexts hold up to 1024 independent rows. Each K stripe has 256
columns; each of two buffers retains 512 KiB of decoded BF16 weights. Each
of 64 RAM banks remains 4096 x 32 bits (one MiB total for both buffers).
Slot tags widen from three to four bits; arithmetic is unchanged.

For a descriptor of N rows, choose G = gcd(N, 1024), restricted to powers
of two in 64..1024. N is a multiple of 64, K is 1024/2048/3072, and the
base is 1 KiB aligned. Each group of G logical rows is independently packed.
For logical row r and column c within a group, let H=K/2:

```
physical_row = floor(r/2) + (c >= H ? G/2 : 0)
physical_column = floor((c % H)/256)*512 + (r % 2)*256 + c%256
physical_word = physical_row*K + physical_column
```

Encode every physical 512-weight slot with the existing exact fourteen-bit
code: 896 payload bytes followed by 128 padding bytes. The physical row pitch
remains 2*K bytes. An existing 32-slot or 512-slot request therefore supplies
64 or 1024 logical rows, respectively. The AXI E14 decoder and its physical
request encodings do not change. Core fill splits each eight-packet decoded
slot into two four-packet logical rows. Every physical slot is fetched once
per matrix execution; there is no discard/refetch of the other row or K half.

LunaFlux packs matrices at the same 4096-row descriptor boundaries used by the
head program. Each descriptor remainder uses its own G; a 384-row remainder
consists of three 128-row groups. Concatenated Q/K/V matrices retain compatible
1024-row group boundaries. The original safetensors file remains immutable.

Within every logical row, columns execute strictly from zero through K-1.
Products retain separate FP32 rounding, followed by the original ordered FP32
addition; no FMA, reassociation or partial-sum tree is introduced. Only the
first column clears a row. K-stripe transitions preserve the feedback state.

## Acceptance and measurement

First qualify the new geometry at the accepted 120/300/200 MHz clocks, with
the accepted scalar reduction profile (II2), isolating this change from the
unqualified 240 MHz experiment. This does not predict a speedup: current DDR
bandwidth can already limit the eight-context array.

Required evidence: reversible layout and exact E14 roundtrip; descriptor
rejection; all 16 tags including 7/8 and 15/0 transitions; multiple K stripes
and row groups; short 64/384-row tails; read-address uniqueness and exact byte
counts; reset/fault/backpressure; complete independent RTL replay, pinned
Yosys/formal checks, native phase gates; whole-design resource, setup, hold,
pulse-width, routing and CDC/reset acceptance before programming.

After timing passes, use resident weights/programs over PCIe, one start per
output, and the same Hello/four-position/six-trial workload as the accepted
7.764794490 tokens/s baseline. Full 151936-word FP32 logits comparison and
reference computation remain outside timing. Record host and FPGA ms/token,
cycles, physical bytes, matrix and wall-time bandwidth, stalls, tool/source
identity and numerical evidence. Preserve failed attempts and the accepted
baseline. No success marker may stand in for missing physical measurements.

## Digital evidence and implementation history

All new evidence is under `.191:/work/builds/pblaze3-context16-20261129-a1`.
`full-model-v3.json` proves the production packer reversibly encodes all 197
device matrices: 1,191,968,768 logical bytes and 1,042,972,672 physical payload
bytes. Checkpoint SHA-256 is
`f47f71177f32bcd101b7573ec9171e6a57f4f4d31148d38e382306f42996874b`.
The device schema ties output projection to the embedding tensor; the
redundant physical `lm_head.weight` checkpoint entry is not uploaded.

`admission-v6.log` passes nine cases for E142 geometry, rejection of legacy
external layouts, held requests, reset and premature LAST cancellation.
`identity-v1/identity.json` verifies that the ordered arithmetic lane, array,
packet FIFO and complete DDR bridge match the accepted baseline byte for byte;
the retained bridge BMC40 and negative-control receipts are revalidated.

The initial E142 export retained an old global flags<=2 guard. The native
admission test found it before board programming. `digital-v7` and
`prepared-v2` fix the guard only for E142 external matrices. Initial replay
and XSim runs were stopped, their evidence retained; the first synthesis is
not a qualification candidate. The subsequent complete replay and physical
checks use the corrected source identity. No E142 bitstream had been programmed
at this stage.

`replay-v2` now passes complete emitted-system Verilator 5.050 replay, including
N=64/384/512/1024/2048 and K=1024/2048/3072 cases, exact FP32 outputs, unique
physical read addresses, byte totals, II2 reductions, fused operators and
in-flight reset. `yosys-v2` passes pinned Yosys 0.68 driver and cycle checks.
Whole-model packer proof, native simulation and these RTL checks are distinct
from physical timing and board acceptance.

The corrected Vivado 2026.1 `opt-v2` finishes synthesis and optimization; its
optimized checkpoint SHA-256 is
`2267c0d4396fceba2b0d8f4e19fbeda7a93619981be8df8311a634dd3c2448d8`.
`route-v1` uses the previously qualified two-cell DDR carry remapping recipe,
bound to this checkpoint, with unchanged full clock, reset, routing and timing
gates. `opt-v1` belongs to the rejected initial guard and must not be programmed.

`qualification-v3.json` replaces the old raw-layout small-matrix board fixture
with an E142 64x1024 matrix whose independently known result is 1024+8*r.
Every original non-matrix descriptor and expected output remains intact.
`qualification-check-v3` independently decodes all 65536 BF16 weights, checks
padding, activations, program identity and non-overlapping guarded outputs.
The initial fixture used numeric rather than string UInt64 JSON addresses;
offline schema decoding rejected it before any hardware access. The sixteen
contexts themselves are covered by the larger RTL matrices and must also pass
the subsequent full-Qwen board logits comparison.

The third fixture moves its activation input to `0x7fff1000`, away from the
resident identity at `0x7fff0000..0x7fff003f`; the offline guard checks that
reserved identity bytes are not part of any fixture asset.

At the accepted clocks, eight contexts already have an ideal feedback issue
ceiling of 300 MHz * 8/18 = 133.33 million commands/s, above the scheduler's
120 million commands/s. Sixteen contexts raise that ceiling to 266.67 million,
but the scheduler and DDR limits remain. This experiment therefore does not
promise a twofold end-to-end speedup. The workload still reads 1,042,972,672
physical weight bytes/output; even an ideal 12.8 GB/s MIG payload stream takes
81.48224 ms for those weights alone. Actual gains or regressions must be read
from the board counters and wall timing.

Whole-design preplacement utilization (`route-v1/preplace-utilization.rpt`)
is 137389 LUTs, 177144 FFs, 391 RAMB36 plus 3 RAMB18 (392.5 BRAM36 equivalents),
and 132 DSPs. This fits the device; these are optimized-netlist counts, not
final routed utilization or a timing result.

`xsim-v2` passes the vendor XPM scalar and E142 matrix replays, including
1024-row full-context and 2048-row multi-group matrices. `flux-phase-v2`
passes native info/fmt/check/test, with 5554 tests and zero failures (normal
optional external GPU/model asset skips remain as printed in the log).
The first full LunaFlux regression failed 86 tests because its source-only
working copy lacked fixtures. Restoring 47 missing fixtures from the existing
`.191` publish checkout resolved every failure without changing tests or
implementation. `fixture-transfer-v1.log` and `fixture-identity-v1.json`
record the exact paths and byte-equality checks. The failed first run is kept.

`plan-proof-v2.json` compares all five production-checkpoint positions from
`plan-v1` with the accepted E141 program files. Every descriptor word matches
except external GEMV flag 2 becoming 4. Each position has 178 matrix commands,
disjoint weight address ranges, 1191968768 logical BF16 bytes, 1042972672
physical payload bytes, 9312256 minimum matrix issue edges and 2284 stripe
handoffs. These are independently checked planned counts; physical counters
must still reconcile after programming. This complements per-matrix RTL
read-slot uniqueness with an entire-token no-overlapping-weight-range check.

## First routed result: not qualified

`route-v1` completes routing at 120/300/200 MHz but fails setup by 0.198 ns.
Worst hold slack is +0.016 ns. Final utilization is 132264 LUTs, 177629 FFs,
391 RAMB36 plus 3 RAMB18, and 132 DSPs. Relative to the accepted baseline,
LUT count rises by 793; BRAM and DSP counts are unchanged. Resource fit alone
does not authorize programming.

The worst setup path is in the 200 MHz weight-width AXI downsizer, from
`USE_READ.read_data_inst/first_word_reg` to the clock enable of
`WORD_LANE[0].S_AXI_RDATA_II_reg[200]`. Its 5.044 ns data path has 9 LUT levels:
0.610 ns logic and 4.434 ns routing (87.906%). The final control net drives 512
registers. Other reported failing paths include the shared host-read upsizer
to its clock-conversion FIFO. `retime-v1` continued from this exact routed
checkpoint using the baseline's post-route `AlternateFlowWithRetiming`
recipe. Full timing and independent reopened physical gates remain required.
No E142 image had been programmed and no E142 tokens/s result existed at this
stage.

`retime-v1` reduces setup WNS to -0.152 ns and total negative slack from
-43.784 to -11.186 ns, but still does not qualify. The remaining worst path
is the host-read upsizer's command bit 41 to the host clock-conversion FIFO:
5.107 ns data delay, 0.534 ns logic and 4.573 ns routing. Its shared
`s_axi_rdata[127]_INST_0_i_8` LUT6 select net drives 194 loads. The read-only
`physical-probe-v1` records clock groups, drivers and load locations; a
targeted tool-managed replication (`fanout-v1`) retains every physical
acceptance gate and the same clocks. Its input routed checkpoint is pinned
to SHA-256 `dcb8fa6261be6ef8f8c8622e252674096b2be64260a8d870952daaa5fff5f542`.
Neither failed routed attempt is eligible for board programming.

`fanout-v1` stops without changing the design: Vivado 2026.1 reports that
`-force_replication_on_nets` is unsupported in post-route mode. Its console is
retained. `fanout-v2` therefore uses the supported post-route `Explore` flow
from the same pinned checkpoint, retaining all acceptance checks. The reopened
read-only probe reports +0.016 ns scheduler setup, +0.019 ns array setup and
+0.003 ns PCIe userclk2 setup; the remaining negative group is the 200 MHz MIG
domain. These domain results are diagnostic, not whole-image acceptance.

`fanout-v2` ends at setup -0.140 ns with hold +0.016 ns; it remains rejected.
The current worst path runs from the weight command FIFO to data-register CE
bit 485: 4.984 ns data delay, including 4.460 ns routing. `pin-route-v1`
re-routes four measured input branches in the weight and host width converters,
checks unchanged primitive inventory and logical net/driver identities, and
retains complete physical acceptance. Its input checkpoint SHA-256 is
`c7c1c975cdca189d27aca9d5afe23ea96c55833d9177d89b875300a85ec33970`.
Baseline incremental implementation was considered, but the previously
confirmed BASIC-license exclusion still applies; it is not used or claimed.

## Completed native coverage and digital receipt

`chip-phase-v1` executes all 1475 tests: 1471 pass and four tests in
`validation/phase6_evidence/receipt_test.mbt` fail with filesystem IO errors.
The source-only working copy omitted `original-cover.lcft` and
`validated-witness.json`. Both were restored byte-for-byte from the existing
`.191` publish checkout; no test or implementation was edited. The initial
targeted invocation from outside the project also exposed a Moon 1.0 RC CLI
path-resolution panic (`chip-fixture-retest-v1.log`). The corrected project-root
invocation (`chip-fixture-retest-v2.log`) passes all six tests in that package.

`chip-phase-recovery-v1` checks every one of the 1701 compiled source files
against the pre-test inventory, verifies the four exact missing-fixture
failures, both fixture digests and the six-test successful rerun. Combined
coverage is all 1475 unique tests with zero unresolved failures; this does
not claim that the original full command returned success or that a second
complete suite was run. Original failed evidence remains unchanged.

`digital-receipt-v1/SIMULATION_COMPLETE` aggregates this native coverage,
LunaFlux's successful complete 5554-test phase, exact model roundtrip,
descriptor admission, independent full-system replay, vendor XPM replay and
retained bridge formal input identities. This receipt passes all digital gates;
physical timing and board performance require their separate evidence below.

## Physical repair follow-up

`pin-route-v1` leaves worst setup at -0.140 ns: rerouting those four input
branches does not improve the result. `register-probe-v2` records exact
source-register controls, legal-site candidates and the existing equivalent
host selector LUT replica. `register-clone-v1` stops on an incompatible slice
clock during placement; it does not route or program the board.

`register-clone-v2` adds two parallel FDRE copies with identical initialization,
clock, enable, data and reset inputs, moving one observed sink to each copy.
It independently checks the exact 3/1 and 6/1 sink partitions before and after
routing; no pipeline edge is added. Equivalence passes, but worst setup becomes
-0.250 ns, worse than the unchanged -0.140 ns parent. The new weight-register
copy to data CE bit 485 is critical. This candidate is rejected and is not a
replacement for the better parent checkpoint.

`floorplan-v1` instead restarts ordinary placement from the already completed
`opt-v2` synthesis checkpoint, with the same two-cell carry remapping and all
original physical gates. It groups the complete weight width converter and
the host width-converter/clock-converter pair into separate slice regions.
These interfaces use 1489 LUTs / 1686 FFs and 2595 LUTs / 4462 FFs respectively
in the prior routed report. The driver checks available slice capacity and
unchanged primitive inventory before placement. No clocks, RTL, arithmetic,
or timing exceptions are changed. This is a physical-layout experiment,
not an accepted image or a performance measurement.

`floorplan-v1` stops before placement because Vivado accepts only one pblock
per `report_utilization -pblocks` call. `floorplan-v2` fixes only that reporting
invocation, preserving both regions and all acceptance gates.

`floorplan-v2` completes routing with setup -0.142 ns, hold +0.020 ns and
TNS -2.009 ns. It remains rejected. The worst path is now in the 250 MHz PCIe
tag logic: `tlp_stg4_hdr_tag_reg[1]` to `tag_did_conti_val_reg_0_63_6_6/SP/I`,
with 3.819 ns data delay (0.481 ns logic and 3.338 ns routing, six LUT levels).
The same baseline `AlternateFlowWithRetiming` post-route flow was applied as
`floorplan-retime-v1`, retaining every clock, route and timing gate. It closes
setup at +0.007 ns and hold at +0.009 ns, with zero total negative slack.
Full route, pulse width, bus skew, timing coverage, DRC and independent reopened
clock/reset/monitor-CDC checks pass. Bitstream generation completes with zero
Critical Warnings and zero Errors.

An alternative `enable-clone-v2` driver was generated and checked. Its process
was stopped during checkpoint loading, before any ECO, once the successful
timing result appeared; its console and exit 143 are retained. The prepared
driver targets the previous `fanout-v2` checkpoint's two 512-load weight
enable LUTs and 194-load host select LUT, dividing each original sink set into
four geographic groups. Its nine combinational copies retain identical LUT
truth tables and six input nets, with no sequential or pipeline changes.
The generated reopened audit independently checks the complete original sink
partition and primitive inventory. None of these nine LUT copies is present
in the accepted image.

## Comparison ledger

Accepted image: `/work/builds/pblaze3-context16-20261129-a1-floorplan-retime-v1`
on both `.191` and its build VM. Independent audit:
`/work/builds/pblaze3-context16-20261129-a1-physical-audit-v1`.
The original unsuccessful attempts above remain unchanged.

| Quantity | Accepted E141 baseline | Accepted E142 16-context image |
| --- | ---: | ---: |
| LUT | 131471 | 131790 (64.67% of device) |
| FF | 177706 | 177630 (43.58%) |
| BRAM36 equivalent | 392.5 | 392.5 (88.20%) |
| DSP | 132 | 132 (15.71%) |
| Physical weight bytes/output | 1042972672 measured | 1042972672 measured/reconciled |
| Tokens/s | 7.76479449 | 7.70171437 (-0.8124%) |
| Host ms/output | 128.786409 | 129.841221 |
| FPGA cycles/output at 120 MHz | 14822496.875 mean | 15057023.916667 mean |
| FPGA ms/output | 123.520807 | 125.475199 |
| Weight wait ms/output | 15.106717 | 17.012205 |
| Matrix physical weight GB/s | 10.673413 | 10.464243 |
| Matrix weight payload / MIG peak | 83.386041% | 81.751895% |
| Wall-time weight payload / MIG peak | 63.269285% | 62.755294% |

Baseline values come from
`/work/builds/pblaze3-matrix-20261121-a1/candidate-performance-v1.json` and
the accepted E141 routed utilization. E142 values come from `performance-v1.json`,
`result-v1.json` and the accepted routed utilization. This compares against the
historical 7.765 tokens/s baseline; it is not a newly flashed same-day E141
control. Six E142 trials span 7.658805..7.737125 tokens/s. No claim of reaching
10 tokens/s or demonstrating a speedup is made.

## Board execution and regression breakdown

The accepted bitstream SHA-256 is
`f752fa010c1e69828c5772d06ebfcd0b3294887fbf182571369ea088a1944a47`;
the accepted checkpoint SHA-256 is
`dee30de4df88482e4df61bc67dc0f2a517a50eab41a39c020e5da4384fb931e3`.
All eighteen transferred image/report files pass byte-digest verification
(`image-transfer-v1.sha256`). After the independent audit passes, the idle
`0000:b3:00.0` endpoint is removed, programmed through cable `261020153153` at
30 MHz and rescanned. DONE=1, CRC error=0, device `10ee:7024`, subsystem `7a31`
and Gen2 x8 link status are verified. The temporary privileged SSH shell is
closed. Programming refresh emits a USB debug-hub-not-detected warning; this
run does not claim a new ILA capture.

`resident-v1` passes the scalar, resident and chain qualification fixtures,
uploads 1192099840 model bytes once (including non-matrix tensors), and runs
the complete model. `warm1-v1` and `warm2-v1` each execute three four-output
trials for `Hello`, with one FPGA start per output. Weights and programs remain
resident across processes; timed model upload is zero bytes. Timed I/O retains
the baseline's 4096-byte host-expanded embedding and four-byte selected token.
All ISA/equation reference work and complete logits reads remain outside timing.
All 24 vectors of 151936 FP32 logits exactly match the accepted E141 reference;
both warm commands also pass their post-timing full-logit reference checks.

The hardware packet counts reconcile to 9312256 decoded 128-byte weight packets
and 1042972672 physical E14 payload bytes per output. Together with independent
slot-uniqueness replay and the entire-program disjoint-range proof, this checks
that the paired layout does not discard and refetch the other row/K half.

`cycle-delta-v1.json` validates the disjoint core-cycle partition against both
reports. FPGA time increases by 1.954392 ms/output. Exclusive weight wait rises
by 1.905488 ms, accounting for 97.498% of the increase. Its `bank_packet` subset
(data arriving while execution waits for the whole bank) rises from 12.845193
to 14.509859 ms; `bank_gap_wait` rises from 2.197961 to 2.439574 ms. Matrix issue
time falls by only 0.002011 ms, or 241.333 cycles/output, while drain increases
by 0.049694 ms. Program-loader counts and descriptor, unary, other-core and
row-write counts are unchanged. These counters identify where time regressed;
they do not establish the microarchitectural cause of the altered overlap.

At a 300 MHz array clock, eight independent rows already offer a nominal
`300 * 8 / 18 = 133.333` million feedback-limited issues/s, above the 120 MHz
scheduler's one-issue/edge ceiling. Increasing contexts therefore does not
raise this experiment's nominal issue throughput. Sixteen contexts provide
headroom for a faster scheduler, but the measured 256-column schedule currently
spends more time waiting for complete weight banks. The next investigation is
the prefetch/readiness overlap under this geometry; more contexts alone are
not evidence of more end-to-end throughput.

The subsequent [early bank-reuse experiment](PBLAZE3_CONTEXT16_PREFETCH.md)
retains this E142 layout and clocks. It recovers 1.199730 ms/output of weight
wait, passes 24 complete logits comparisons, and measures 7.722488 tokens/s
against a fresh 7.692967 E142 baseline. The historical results above remain
unchanged; the follow-up records remaining wait and host-timing variability.

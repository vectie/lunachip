# PBlaze3 240 MHz: initial implementation history

Historical evidence, 2026-11-22. See [the current implementation record](PBLAZE3_PIPELINE_240.md) for current status and qualification.

## Implementation and validation history

The latest exported candidate is `digital-v14` / `board-v12`. It adds the
request-specific Boolean factoring below. All 16,384 input combinations and
31 controller tests pass, without adding latency. Its core and bridge RTL are
byte-identical to board-v11. Whole-system Verilator (`system-replay-v14`,
101.185 s), pinned Yosys (`yosys-v12`) and the combined receipt
(`validation-v10`, SHA256
`1bfaf68d6ddf8e26d2b48867011ff724d673af375c4b91c950ed6f9fab5319fa`)
pass. Vendor simulation (`xsim-v12`) also passes, receipt SHA256
`bce92c22cfd54d66c122869d82219f8f5916c11a37e7c27f3d8177de94521e8a`.
Synthesis/optimization is running. The first
replay-v13 invocation supplied the cache instead of the prior board bundle.
Its inventory check rejected it before changing the cache. That failed log
and the corrected replay-v14 are both retained.

The preceding `digital-v13` / `board-v11` adds the
underflow/rounding boundary and parallel carry prediction described below.
Native boundary and continuous-product tests pass, including unchanged RNE
bits, exceptional values and in-flight reset. Pinned Yosys proves the
combinational packer equivalent for **all 39 input bits**, without a sequence
bound or input assumptions. Complete-workload reduction tests retain the
240 MHz versus 120 MHz throughput budget. Complete emitted-system Verilator
(`system-replay-v12`), pinned Yosys (`yosys-v11`) and the combined functional
receipt (`validation-v9`) pass. The controller and DDR bridge RTL compare
byte-for-byte with board-v10. Vendor XPM replay also passes (`xsim-v11`),
with receipt SHA256
`742ab8eef58c1837d4fb677831c7618f7b2ad8c04a0456c964856667256cacb0`.
Whole-design synthesis/optimization passes (`opt-v11`), checkpoint SHA256
`349762e9c16a05bb103e8ed8b60c53719bc0e33901c0d7339f33b7f74384c7a1`.
Full native regression and 240/300/200 MHz physical implementation are running.
There is no new board result. The temporary composition-file size exception
is recorded in [the pipeline ADR](ADR_PBLAZE3_PIPELINE_COMPOSITION.md).

A fresh export of the ordinary `fused-swiglu-reduce2-e14` profile retains the
baseline bridge bytes, but the core/controller canonical node ordering differs
from the accepted bundle. Default behavior is covered by native regression.
byte-identical re-export from current source is not claimed. Recover the exact
accepted 120 MHz image from its retained source and full bundle, never by mixing
new core/controller modules with the old instance port identifiers. This check
is retained as `baseline-reexport-v1`. It is not a new physical baseline.

The preceding `digital-v12` / `board-v10` added captured
memory requests and outgoing field preparation. Its 30 controller tests,
warning-denying check, formatting and info gates pass. Complete-system
Verilator replay (`system-replay-v11`), pinned Yosys (`yosys-v10`) and the
combined functional receipt (`validation-v8`) pass, including unchanged
reduction II=4 and exact E141 results. Vendor XPM replay (`xsim-v10`) also
passes. Whole-design synthesis/optimization (`opt-v10`) passes. The optimized
checkpoint SHA256 is
`24352267f637593a510ce6c0a4e8bac10e33c0cc086f422a6691876308258e7d`.
Its compiled native regression passes all 1450 tests (`native-all-v8-release.log`,
SHA256 `52c6948b676f7a4cb2a9f262f23ecc59910459e9de9d3b39f7e5ebce56fcb622`). Physical placement
and refinement completed. The router was stopped during Phase 1 as superseded
after preserving both checkpoints and all reports. Refined estimates are
setup -2.751 ns and hold -0.379 ns. Routing did not complete. No accepted
240 MHz image or new board result is available yet.

The board-v10 **unplaced** optimized report identifies a 22-level FP32
multiply packing path, `core_i/lc_n18194_reg[24]` to
`core_i/lc_n18341_reg[0]`, with -2.855 ns estimated slack. Data delay is
6.845 ns: 2.094 ns logic and 4.751 ns estimated routing. The emitted canonical
RTL identifies the launch as the normalized 48-bit product register and
the capture as the RNE-packed FP32 result. The chain contains gradual
underflow shifting, mantissa increment, dependent exponent increment and
exception selection. This is not a placed/routed frequency result.

A separate source revision prepares an opt-in lookahead multiply packer.
It computes fraction carry and subnormal promotion independently of the
fraction incrementer, precomputes exponent alternatives and selects between
them. The combinational form preserves latency. Following the placed report,
the 240 MHz profile also registers the underflow-adjusted significand, sign,
exponent and tiny flag before final rounding. Exception flags and the SUM
bypass cross matching edges. This adds one feed-forward multiply edge
(five to six). Multiply II=1 and dependent accumulation II=4 are unchanged.
Reduction retirement gains one edge (nine to ten). Scalar execution, vector
valid/address paths, nonlinear microprogram dependencies and shared-context
cooldown are explicitly realigned. Defaults retain the prior packer. Native
boundary cases, unconstrained 39-input-bit combinational equivalence and
complete-system replay have passed for board-v11. The source identity of
board-v10's already compiled regression remains separate from the new
board-v11 full-source regression.

The board-v10 fully placed report confirms the same packing family as worst:
`lc_n20970_reg[0]` (signed exponent) to `lc_n21116_reg[3]` (FP32 packed result),
21 levels, -3.173 ns slack, 7.290 ns data delay (1.906 logic, 5.384 estimated
routing). Placed checkpoint SHA256:
`c63988733b6f5412e728d8067cfef8795c3546b0649487a8ba0f1847e041daa4`.
The read-only `paths-placed-v10` reports also show control-to-core -3.158 ns,
control-to-bridge -3.162 ns, bridge-to-control -3.161 ns and bridge-internal
-3.137 ns. Controller-internal -2.745 ns starts at the resident-loader cycle
counter through timeout/protocol gating to burst serialization. These are
separate remaining constraints. Fixing only multiplication cannot establish
whole-design 240 MHz. All are placed estimates, not a routed qualification.

The preceding `digital-v11` / `board-v9` adds staged
CSR reads. Its 27 controller tests pass. The subsequent export gate rejected
two unreachable initialization constants, which were removed without changing
the dataflow. The corrected source passes all 27 controller tests, complete
Verilator replay (`system-replay-v10`), pinned Yosys (`yosys-v9`) and the
combined functional receipt (`validation-v7`). Vendor replay (`xsim-v9`)
and synthesis/optimization (`opt-v9`) also pass. Its full native suite was
stopped as superseded, without a completion result. It had no layout attempt.
Core and bridge RTL remain byte-identical through board-v10.

Board-v8 passed 25 controller tests, complete-system Verilator replay,
pinned Yosys and vendor XPM replay. Its full native suite was stopped as
superseded, without a completion result. It is not a final-source suite pass.
Whole-design synthesis/optimization passes (`opt-v8`), without a layout
attempt. Its optimized checkpoint SHA256 is
`d8a7250b1394e98a1264011b9670822691b5b079f72a45dbcbc1b82c16009b73`.

The preceding `digital-v8` / `board-v7` passed its 23 native controller
tests, complete-system Verilator replay (`system-replay-v8`), pinned Yosys
(`yosys-v7`), combined functional receipt (`validation-v5`) and vendor XPM
replay (`xsim-v7`) and whole-design synthesis/optimization (`opt-v7`) pass.
That source's native release suite passes all 1443 tests, with info,
format and warning-denying check gates complete. Its whole-design physical
implementation was stopped after saving placement and pre-route refinement.
It did not complete routing. The preceding board-v6 source passed all
1441 native tests, vendor replay and synthesis/optimization. Board-v4 passed
1440 native tests. Earlier suites are not substituted for the final-source
suite. No new image has been programmed.

Current identities and explicit remaining gates are in
[`pblaze3-pipeline240-20261122.json`](evidence/pblaze3-pipeline240-20261122.json).
The entries below retain the history of successful and unsuccessful attempts.

The opt-in digital profile is `fused-swiglu-e14-pipe240`. Its controller
advertises `AGP1` at CSR `0x2ac` and pending observation work at `0x2b0`.
The ordinary status and resident-chain completion both include drainage.
Host software need not rely on PCIe latency to hide pending argmax work.

On .191, all 18 controller tests pass, including consecutive candidate
updates, immediate host-DONE observation, signed zeros/ties/subnormals,
nonfinite and duplicate-address rejection, reset and configuration flushing.
The two accumulator tests pass with original FP32 bits and a new complete-
workload assertion that four-edge execution at 240 MHz does not exceed the
two-edge/120 MHz time budget. These are simulation results, not measured
240 MHz hardware throughput.

Evidence root: `/work/builds/pblaze3-pipeline240-20261122-a1` on .191 and its
existing VM. `digital-v1` and `board-v1` retain inventories. The board
preparation preserves the exact accepted E141 bridge bytes and physical
aperture. It changes the actual MMCM request and frequency guards together.
The first preparation attempt rejected an incomplete address substitution
before creating any bundle. The corrected driver verifies both AXI addresses
and every clock replacement count. The initial white-box export attempts
also retain their failures. Corrected fixture clock annotations and complete
observable ports pass native execution and RTL export.

`digital-v1` / `board-v1` pass pinned Yosys process/memory lowering, zero-SCC
and strict structural checks. Full-system pinned Verilator replay at the
240/300 MHz clock ratio passes matrices, exact E141 physical byte counts,
ordered reductions (II=4), scalar/vector and fused operations, faults/reset,
and 2048 committed burst-store scores with exact argmax and drained DONE.

The argmax fixture passes eight-step bounded equivalence after drainage and
a negative control that finds an early-completion counterexample. This is
not an unbounded proof. Pinned Verilator matches LunaWave for 991 edges and
6937 observations (`argmax-proof-v4`, referring to identical formal inputs
and completed proofs in `argmax-proof-v2`). The initial 20-step attempt was
terminated without a result. Earlier replay attempts failed on tool timescale
or read-only compiler-cache setup and remain retained as unsuccessful runs.

First whole-design synthesis/optimization passes at 240/300/200 MHz. Its
unplaced estimate exposes a different path: core flags register `lc_n82`
through nested weight geometry, response-LAST validation, MAC flush and
return FIFO control to state register `lc_n51`. It has 21 logic levels and
8.365 ns estimated data delay (6.948 ns estimated routing). These are
unplaced estimates, not measured physical delay or a qualified Fmax.

`digital-v2` / `board-v2` additionally enable `staged_weight_geometry`.
Four nested, descriptor-only choices (long stripe, grouped rows, 1 KiB slot
and prefetched bank) each gain an explicit register. Descriptor flags arrive
at word 10, leaving ten fetch edges before decode. Geometry settles during
that existing reserved tail. Dynamic packet/lane checks and response fault
authorization stay on their original edges. Matrix issue and arithmetic
order do not gain extra wait states. The legacy profile remains selectable.

The second version passes complete-system Verilator replay, pinned Yosys and
a native request-level differential test: first-request timing and payload,
backpressure, raw/packed/E141 shapes, malformed descriptors and early-LAST
fault priority remain identical.

The first version's fully placed report (before routing) has worst setup
slack -4.296 ns: reserved descriptor word 11 (`lc_n83[23]`) reaches state
`lc_n51[0]` through 11 logic levels, with 7.852 ns data delay including
7.092 ns estimated routing. Other reported families include weight-bank
read/rotation to MAC ingress, result selection to scratch RAM, arithmetic
normalization, and reset/control fanout. These are placement results and
cannot qualify either hardware operation or a routed maximum frequency.

`digital-v3` / `board-v3` also register non-HALT descriptor admission and
rejection (`pipeline_decode`). State 3 holds for one extra edge. Delayed
decisions remain qualified by current decode ownership. Reset clears the
decision before any effect can commit. This cuts descriptor validation from
the downstream execution fanout without modifying arithmetic recurrence.
Native rejection/cancellation checks pass, as do both accumulator tests:
all raw results match, four retired descriptors add exactly four cycles,
and total four-edge/240 MHz execution stays within the two-edge/120 MHz
budget. The first updated test retained an obsolete zero-admission-overhead
cycle assertion. Its failure was a four-cycle count difference, not a
numerical mismatch. The corrected assertion counts the four documented
admission edges explicitly and retains the complete-workload throughput gate.

The third version passes full-system Verilator (`system-replay-v4`), pinned
Yosys (`yosys-v3`), and AMD XPM focused fused/E141/reset replay (`xsim-v2`).
Its combined functional receipt is `validation-v1`. Whole-design synthesis
and optimization pass. The `opt-v3` checkpoint hashes to
`4113048b922cc52d9f3eaf0fee50a60f1e7b7f866d2bcf514fc1dececc254f46`.

The superseded first physical job was stopped after retaining its fully
placed checkpoint and reports. It did not reach routing or acceptance.
`route-v3` now implements the corrected third-version netlist at the same
240/300/200 MHz targets. Full native phase checks are also in progress.
No 240 MHz timing acceptance, bitstream qualification or new physical
performance is claimed yet. No new image has been programmed in this task.
The latest qualified physical result remains 7.764794490 tokens/s.

The third version's fully placed report has WNS -5.554 ns. Its leading
path is bridge state `lc_n56[2]` through response-LAST, controller protocol
health, store-commit drainage and host program-read admission to the program
RAM enable: 17 logic levels, 9.465 ns data delay, including 8.511 ns estimated
routing. Other endpoints in the leading family include core state and
program RAM data. The original argmax best-value feedback is no longer the
reported worst endpoint. This is not timing closure: placement and fanout
can move the worst path, and only completed routing can establish the actual
remaining physical delay. See `placed-v3-setup.rpt` in this task's artifacts.

`digital-v5` / `board-v4` add the opt-in `pipeline_commands` boundary to the
controller. Program and host scratch commands capture enable, address and
data together. Local reads keep waiting for the core's response. A registered
launch and matching program count add one edge per segment. Pending launch
holds host configuration and DONE, and the token chain arms segment
completion from the actual delayed launch, so the preceding sticky DONE
cannot skip a segment. Reset cancels queued commands. The DDR transaction
authorization, arithmetic and matrix issue path are unchanged. `core.sv`
compares byte-for-byte with board-v3. This stage must not be described as a
new delay in the dependent FP32 accumulation loop.

All 21 controller tests pass, including the new registered writes, reads,
reset cancellation and two-segment stale-DONE case. Full-system replay,
vendor XPM replay and new whole-design implementation are being rerun for
the changed controller. A first export was correctly rejected for an unused
constant constructed by an eager optional default. Replacing it with an
explicit match passes canonical RTL export. That partial `digital-v4` and
its failure log remain retained. A vendor replay invocation with missing
arguments stopped before simulation. The corrected five-argument invocation
has a separate log and evidence directory.

The initial debug native suite was stopped as superseded, with its exact
processes and retained log recorded in `native-all-v1-stop.md`. The core
regression started for board-v3 was also stopped as superseded. A full
native release-mode suite covers the final command-pipeline source. Release mode
uses the same tests with the native C compiler's optimization enabled. All
compiler caches remain on .191's NVMe.

The superseded board-v3 physical job was stopped after its refined placement
checkpoint was complete and routing had begun. Checkpoint hashes and exact
stopped processes are recorded in `board-v3-superseded.md`. No completed
route or qualified frequency is claimed for that candidate. Resources are
now directed at the functionally validated board-v4 command boundary.

Board-v4 passes complete-system pinned Verilator (`system-replay-v5`),
pinned Yosys (`yosys-v4`) and all 21 final-source controller tests
(`commands-native-v2.log`). Its combined functional receipt is
`validation-v2`, SHA256
`3f79177a236dbeb810977857a2c42ed27d7e553f3a1468d0043e69ba8e3ee815`.
The retained final functional source inventory in `source-v4` hashes to
`e116aaa9ab1192c1b20bd7ad966a13b5fbfd81d3ba2379feae3d14d2ec03b9d8`.
LunaFlux has zero changed files in this source delta.

AMD XPM replay also passes for board-v4 (`xsim-v4`): fused unary transitions,
fault/reset handling, E141 N=64/384/512 matrices with exact physical bytes,
and the raw BF16 fallback. Its receipt hashes to
`4efdab7739af768bee8790b4644a85eb396cd8b89e6c0c36adfa0cb77251b66b`.

Board-v4 whole-design synthesis and optimization pass (`opt-v4`). Its
optimized checkpoint hashes to
`5dca5f127a10bb849fafb2edb834fcdba36ecc17202c2263a8591fcf9e07e309`.
`route-v4` is the active 240/300/200 MHz physical implementation. It uses the
same strict clock, reset, setup/hold, route and independent-audit requirements.

Its unplaced optimized estimate has WNS -3.517 ns, from controller owner
register `lc_n91[1]`, through the DDR request payload/header selection and
bridge checks, to bridge register `lc_n809[29]`. Data delay is 7.526 ns,
including 5.436 ns estimated routing, with 22 logic levels (12 CARRY4).
This estimate motivates examining the DDR request packet boundary. It does
not establish the final routed critical path or qualify a frequency.
`pblaze3-pipeline240-paths.mbtx` prepares a checkpoint-hash-bound, read-only
report for each control/core/bridge/MAC register boundary. This prevents
many bits of one counter from hiding other independent critical families.

Board-v4 placement has WNS -3.835 ns. The leading path now runs from
bridge `lc_n818` through return-data selection and the weight-bank rotation
network to core bank RAM data, with 8.240 ns data delay, 7.759 ns estimated
routing and six logic levels. The fully placed checkpoint SHA256 is
`6049c1439ab927e0c2dac02389ed8824830992b85e69d87b666d34fb187e6ffa`.
Boundary reports also expose independent request-admission, core result
selection, weight-read and fault/control-fanout paths. This is still a
placement result, not routed closure.

`digital-v6` introduces `pipeline_weight_fill` for the ordered 1 KiB layout.
The first register splits the five-stage rotation after two selector stages.
The second captures each bank's write address, data and valid token. Bank
write-data registers have bank-specific enables. The loader delays its full
flag by one edge. The separate compute-begin edge then ensures the final
RAM write precedes the first synchronous ReadOld read. Continuous writes
retain II=1. Reset suppresses the final RAM write and clears both valid
stages. Arithmetic, reduction recurrence and the external DDR bridge remain
unchanged. Legacy profiles keep the original direct bank writes.

The new native test passes 2048 consecutive packets across both banks, all
rotations, first/last row groups and all eight packets per row. Every read
is compared with both the original implementation and independently encoded
expected words. Reset is tested with the packet in either pipeline stage.
Neither queued packet overwrites previously stored data. This is functional
and throughput evidence, not physical timing acceptance.

The resulting `board-v5` inventory hashes to
`4777d32415d7b614123edeb64d22c3d45c67633e7e9a22a590b2192696ba16e8`.
It passes full-system Verilator (`system-replay-v6`, 96.218 s), pinned Yosys
(`yosys-v5`), updated geometry/decode checks, and both ordered-reduction
tests with the new fill pipeline enabled. The combined functional receipt
is `validation-v3`, SHA256
`d2a0ee8e9978aa77300f57715ffe2432c5d1b2c78847203749a393779648f962`.
The source-v5 inventory hashes to
`09442a53c3762a47a2939a6ed9c7c858bcd59e784d38f652461e75017e35e072`.
Its LunaFlux delta still contains zero changed files. Vendor XPM replay also
passes (`xsim-v5`), with receipt SHA256
`fe21c8c9fcb0fc2e82143dda0bc26c9d044822e6e6b9f8933261a1f652f4e52b`.
Whole-design synthesis/optimization is completing for this candidate. Its
checkpoints and tool cache can supply the next version's unchanged IP.

`digital-v7` / `board-v6` also enable `pipeline_matrix_ports`, addressing the
placed core-to-MAC weight-read family (-3.755 ns) and core result-selection
family (-3.817 ns). Weight reads split the five-stage rotation after three
stages. Activation, issue, slot, phase, first and last all gain the matching
edge before MAC ingress. The existing 32-entry command FIFO has a
programmable-full threshold of 16, leaving room for the two source issue
stages and its ingress register. The ordered 300 MHz MAC and its recurrence
remain unchanged.

Result selection splits the 64-to-1 mux after three stages. During writeback
the first half selects the following row, while the synchronous result RAM
reads two rows ahead. State 22 gains one priming edge only for the final K
stripe. State 23 still writes one row per edge, including lane 63 to lane 0
across slots. Intermediate stripes retain their original transition timing.

The three-configuration native bank test (original, fill-only, fill plus
read pipeline) passes exact independently encoded words at the appropriate
latencies, including reset cancellation of in-flight read validity. Both
ordered reduction tests pass with the new options enabled and retain the
complete-workload 240/120 MHz throughput assertion. Full-system replay and
vendor XPM checks cover the integrated result selector and delayed MAC tags.
These checks and physical implementation remain separate acceptance gates.


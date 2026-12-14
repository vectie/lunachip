# PBlaze3 240 MHz pipeline reconstruction

2026-11-22, single agent. All compilation, simulation, formal checking and
Vivado execution run on 192.168.2.191 or its existing build VM. The Mac is
used only for source editing, reading and transport.

## Objective and accepted baseline

Target a 240 MHz scheduler (4.166667 ns period), initially retaining the
300 MHz ordered MAC and 200 MHz MIG. This is a design target, not qualified
frequency or performance. Acceptance requires whole-design setup, hold,
pulse-width, routing and CDC/reset gates before programming the card.

The accepted E141 image runs at 120/300/200 MHz and measures 7.764794490
tokens/s, 128.786409 ms/output, 14,822,496.875 scheduler cycles/output and
123.520807 ms FPGA time. Matrix physical bandwidth is 10.673413 GB/s
(83.386041% of the 12.8 GB/s UI peak). wall-time weight bandwidth is
8.098468 GB/s (63.269285%). See [the baseline](PBLAZE3_E14_ALIGNED_DDR.md).
Keep its sealed evidence and bitstream intact.

| Metric | Accepted 120/300/200 MHz image | 240/300/200 MHz candidate |
|---|---:|---:|
| Measured outputs/s | 7.764794490 | Not measured |
| Host elapsed ms/output | 128.786409 | Not measured |
| START-to-DONE FPGA ms/output | 123.520807 | Not measured |
| START-to-DONE scheduler cycles/output | 14822496.875 | Not measured |
| Matrix physical weight bandwidth, GB/s | 10.673413 | Not measured |
| Matrix / wall-time MIG peak utilization | 83.386041% / 63.269285% | Not measured |

These baseline measurements cover six trials of four output positions, including
the initial prefill output and three decode outputs. New hardware results require
the same complete-model workload and full logits comparison after timing closure.

Current candidate: `board-v19`, derived from `board-v18` / `digital-v21` /
frozen functional `source-v21`. It adds a parallel product-normalization
distance without adding pipeline edges. The all-59-input-bit equivalence
proof and targeted complete multiplier/ordered-reduction tests pass. The
target multiplication lowering has a fresh all-48-input-bit proof bound to
this exact core. Complete RTL replay (`system-replay-v20`), pinned Yosys and
exact ingress induction pass. `validation-v17` binds the arithmetic proofs
and full-system replay to this board. Vendor XPM simulation (`xsim-v19`)
also passes. Synthesis and logic optimization (`opt-v18`) pass. Completed
whole-design placement/routing (`route-v19`) **fails 240 MHz setup** at
WNS **-1.519 ns**, TNS -17134.078 ns and 29937 failing endpoints. The frozen native regression
passes **1469/1469** tests. `source-freeze-v3` confirms all 1690 functional
files match source-v21. Its receipt SHA-256 is
`17740f848fdef4fd834351a3f0bd3d151d2355ed7c4970cb56c8a58d91d0dc43`.
No 240 MHz image was programmed, and no new complete-model throughput or
full-logits hardware comparison was performed. The 10 tokens/s goal remains
unmet. The accepted 7.764794490 tokens/s baseline is unchanged.

Final hold slack is +0.031 ns. Hold and pulse-width total violations are zero.
Routing is complete. Intra-clock setup is -1.519 ns for the 240 MHz scheduler,
+0.000 ns for the 300 MHz array and +0.032 ns for the 200 MHz MIG UI domain.
The strict setup gate rejected the candidate before final CDC/reset acceptance
and bitstream generation. Final checkpoint SHA-256:
`e13311719bfc3ea9e90a7dab1f7993a2ad74703485ac3f228d0ec6c0ae790b9a`.

The final worst path is a registered core operand (`lc_n4822[25]`) to a DSP
input (`lc_n4857/A[23]`): three LUT levels, 3.248 ns external data delay,
including 0.416 ns logic and 2.832 ns routing. The DSP's reported setup check
adds **2.655 ns**. It is not included in the 3.248 ns data-path figure.
Consequently, the 87.192% routing share of external data delay alone does not
explain the entire timing failure. The next path is product-value normalization
at -1.518 ns, 11 levels and 5.573 ns data delay (0.757 ns logic, 4.816 ns routing).
Both arithmetic register placement and control distribution require further work.

Final utilization is 128393 LUTs (63.00%), 182912 registers (44.88%),
47632 occupied Slices (93.49%), 421 BRAM36 equivalents (94.61%) and
133 DSPs (15.83%), with 4137 control sets. All 275473 routable nets are fully
routed, with zero routing errors. `paths-routed-v19` retains all sixteen
module-boundary reports: twelve have constrained paths and all twelve still
fail setup. Three result-FIFO tag bits each drive 2945 loads. These are
physical occupancy/fanout measurements, not measured runtime activity.

The read-only diagnostics completed successfully. Optional automatic QoR
advice remains unavailable under BASIC. Its explicit unavailable status and
original error are retained. This advisory limitation did not reject the
image: the independently reported setup violations did.

Board-v19's placement estimate is WNS -3.031 ns and TNS -29112.189 ns
(28449 failing setup endpoints). Its worst path is DSP product to the
48-bit normalized product register, with 13 logic levels and 7.013 ns data
delay: 0.915 ns logic, 6.098 ns estimated routing. The placed checkpoint is
`9c736c6eeb7df5599b03682c3e51b6ffc24bb97a5c3edce27c8573818b06391e`.
The exponent-distance rewrite has not established a whole-design timing win.
The value normalization path and other control boundaries remain failing.
These placement estimates are superseded by the failed final route above.

Previous candidate: `board-v17`, derived from `board-v16` / `digital-v20` /
frozen functional `source-v19` by the target-only multiplication lowering
described below. Its actual synthesis branch passes complete system replay
(`system-replay-v19`), pinned Yosys (`yosys-v17`) and exact ingress induction
(`ingress-proof-v4`). Synthesis (`opt-v17`) and vendor replay (`xsim-v18`)
also pass. Its completed `route-v18` fails setup at WNS -1.965 ns and
TNS -34564.457 ns (44970 failing endpoints). WHS is +0.016 ns, with zero
THS and pulse-width violations. The worst core-register to state-feedback
path has 16 levels and 5.919 ns data delay (1.550 ns logic, 4.369 ns routing).
The checkpoint is
`16d01dde47661d1a0458d2a44eaa9bc76fc1d5ff3009c8d9c01345f9821a8e00`.
The native-product resource saving did not improve final whole-design timing
over board-v16. Its frozen functional source passes all
1468 native tests (`native-all-v14-release.log`), and `source-freeze-v2`
verifies all 1688 functional inputs against source-v19. No 240 MHz physical timing or new
throughput is qualified. The accepted image remains unchanged.

`paths-routed-v17` generated all primary boundary, timing, utilization,
control-set, fanout and route-status reports. Its final optional
`report_qor_suggestions` command was rejected by the BASIC license, so that
original diagnostic process exited 1. The log is retained. Automatic QoR
advice is unavailable, not a prerequisite for the physical gates. The report
driver now records optional advisory failures separately. All timing and
programming guards remain unchanged.

The preceding board-v16 passes complete system replay (`system-replay-v18`),
vendor replay (`xsim-v17`), pinned Yosys and synthesis (`opt-v16`). Its
independent stream-header initialization and row geometry also pass exact
production-bridge BMC40/replay and targeted tests. Its completed `route-v17`
fails setup: WNS -1.375 ns, TNS -17040.414 ns, 30703 failing endpoints.
WHS +0.039 ns, THS and pulse-width violations zero. The worst path is the
registered DDR response pointer into the indirect BF16 span check: 10 logic
levels and 5.057 ns data delay (1.128 ns logic, 3.929 ns routing). The exact
final checkpoint is
`4240b66e6cc763798d74a703a31cf59789ee267ed541eefce3ee5ced4806c8ff`.
This image was rejected and was not programmed.

Its final boundary report (`paths-routed-v16`) also has failing paths within
the controller/core/bridge and across matrix return/ingress boundaries.
Fixing the pointer check alone cannot close the design. Routed utilization
is 63.83% LUT, 45.01% registers, 94.10% occupied Slices and 94.61% BRAM,
with 3963 control sets. Three result-FIFO tag bits each drive 2945 loads.
These observations identify physical locality and distributed control as
remaining design work, instead of evidence that spare LUTs imply 240 MHz.

Previous candidate `board-v15` / `digital-v18` / `source-v16` passes its
targeted fetch tests, independent complete RTL replay (`system-replay-v17`),
pinned Yosys (`yosys-v15`), exact ingress induction (`ingress-proof-v2`) and
vendor XPM replay (`xsim-v16`). Ordered reduction has II=4. Its completed
`route-v16` fails setup: WNS -2.327 ns, TNS -38295.297 ns, 42263 failing
endpoints. WHS +0.007 ns, THS and pulse-width violations zero. The worst
controller-header to bridge-address path has 24 logic levels and 6.359 ns
data delay (2.014 ns logic, 4.345 ns routing). Its final checkpoint is
`6c83c3f37698df64a260052443422b67217c8c1a8b3ae7590dec4abf76171ef7`.
The full native regression
`native-all-v13-release.log` was stopped before completion and before copying
the next functional source. It has no PASS status. Its stop record is retained.

Previous completed candidate: `board-v14` / `digital-v17` / `source-v15`. Its complete
ordered-system Verilator replay and pinned Yosys lowering pass. The replay
verifies dependent reduction II=4, complete matrix outputs, E141 byte counts,
argmax drainage and fused operators. The new local alignment/counter proofs,
exact ingress induction and pointer checks pass. Vendor XPM simulation also
passes (`xsim-v15`). Full native regression passes **1463/1463**. The
`source-freeze-v1` receipt verifies that all 1685 functional source files match
the pre-regression source-v15 inventory. Final physical implementation failed
setup with WNS -2.393 ns, TNS -44830.660 ns and 46025 failing endpoints.
WHS is +0.019 ns and THS/pulse-width violations are zero. The subsequent source
iteration added program-read and result-FIFO storage boundaries. It did not
inherit this frozen regression receipt. Board-v13's
previous frozen regression passed 1455/1455, but its final routed setup slack
was -2.133 ns. It is not qualified. No new image has been programmed and no
240 MHz Qwen throughput has been measured. The full earlier board-v11 route
is retained for diagnosis.

The existing scheduler path from request geometry through protocol health,
write commit and argmax has 23 logic levels and 7.912 ns data delay, of which
6.099 ns is routing. A separate arithmetic path is 7.839 ns. Splitting the
argmax path alone cannot establish 240 MHz for the whole design.

## First implementation

Add an opt-in committed-store observation pipeline. Capture the successful
write event, address and FP32 value together. Then prepare the address/order
check, finite-value check, sortable key and original index in a second stage.
The last stage performs one-cycle best-value feedback. It accepts one event
per scheduler edge and preserves first-maximum tie handling, signed zero,
subnormal ordering, invalid/nonfinite rejection and ordered-address checks.
Do not delay memory-health checks that authorize actual writes.

```mermaid
flowchart LR
  A[Successful DDR store] --> B[Capture event / address / FP32 value]
  B --> C[Validate order / prepare sortable key and index]
  C --> D[Compare and update best value]
  D --> D
  B -. pending .-> E[Hold DONE and new START until drained]
  C -. pending .-> E
```

These are explicit hardware register boundaries. The final feedback stage
still consumes one candidate on every edge. Extra latency must not turn
into a bubble between successive candidates.

Reset or configuration clears pending valid tokens. Completion and new job
admission must wait for pending observation events to drain. Intermediate
program segments must not wait for an entire vocabulary vector to finish.
Token elapsed time must include final drainage. Existing non-pipelined
profiles remain reproducible.

Use the existing separately rounded, ordered deep FP32 accumulator as the
initial 240 MHz candidate: four cycles per dependent term at 240 MHz retain
the baseline two-cycle/120 MHz rate of 60 million terms/s. Verify complete
row latency and arithmetic bits in addition to this steady-state ratio. Increasing
the dependent issue interval beyond four at 240 MHz is a throughput
regression and is rejected. Preserve the independently clocked matrix MAC,
BF16 reconstruction, multiplication rounding and accumulation order.

LunaFlux keeps the same E141 weight encoding, resident programs and numerical
contract. Its runtime must use the actual qualified scheduler frequency for
cycles-to-time conversion. Add an adapter change only where the device
completion/capability contract requires it. LunaChip must not import LunaFlux.

## Validation and physical iteration

1. Test continuous commits, bubbles, ties, zeros, nonfinite/out-of-order
   streams, clear/reset with work in flight, error responses, and completion
   immediately after the last event. Check accumulation throughput and exact
   FP32 results against the accepted schedule.
2. Export canonical RTL, replay with pinned independent tools, synthesize
   with pinned Yosys and run relevant protocol/formal gates. Run native
   info/fmt/check/test at the phase boundary on .191.
3. Build at 240/300/200 MHz, classify remaining critical paths by function,
   and fix logic, placement or fanout at explicit registered boundaries.
   Do not relax timing exceptions or claim an isolated result as full closure.
4. After independent timing and reset acceptance, program the board and run
   full Qwen3-0.6B over PCIe. Match the baseline prompt, positions and trials.
   Resident weights/programs, one start per output, references and full logits
   readback outside timing. Compare every FP32 logit bit.
5. Record tokens/s, host and FPGA ms/output, actual clock, cycles, weight wait,
   physical bytes, scoped and wall bandwidth, resource use and source hashes.
   Retain failures and identify which gate blocks any physical comparison.

The 10 tokens/s objective requires saving 28.786409 ms/output. Matrix issue
currently consumes 77.602133 ms and ideal compressed-weight transfer takes
81.482240 ms. These scopes overlap. Faster issue must improve overlap, while
scalar work and control time also shrink. Neither the issue time nor the
ideal payload time alone predicts end-to-end throughput.

There is also an unchanged MAC scheduling limit. The ordered clock bridge
only pops a command when its phase matches the 18-edge ring. The scheduler
maps at most eight row groups to eight distinct phases. At 300 MHz this
limits continuous eight-group issue to 300e6 * 8 / 18 = 133.333 million
64-lane packets/s, before bubbles, reset, tails or backpressure. A faster
scheduler does not double that service rate. For the baseline's 9312256
matrix packets this gives a 69.841920 ms ideal issue bound, versus the
77.602133 ms baseline issue time. Smaller row groups have fewer active
phases. The cycle reporter already separates excess ordered-issue state
cycles as `matrix_command_fifo_wait`. Retain that attribution at 240 MHz.
This is a source-derived bound, not measured new hardware performance.

## Detailed implementation records

Earlier attempts and their preserved failures are in [initial implementation history](PBLAZE3_PIPELINE_240_HISTORY.md) and [controller boundary history](PBLAZE3_PIPELINE_240_BOUNDARIES.md). Those records do not supersede the current qualification status above.

## Implemented measured-path iteration (not yet qualified)

The first routed board-v13 result, before the final physical optimization,
is -2.379 ns setup and +0.017 ns hold. Its worst request-header to bridge
address path has 20 logic levels and 6.558 ns delay: 1.916 ns logic and
4.642 ns routed interconnect. Retain this complete attempt before changing
its source. The next iteration is scoped to these measured boundaries:

- Register the complete logits fill triplet (valid, index, word) together
  at the controller output. Accept one word per edge. Preserve the separate
  committed-write observer. Verify that the last buffered word arrives before
  request acceptance, including reset and incomplete groups.
- Register each matrix bank's selected BF16 word before the global rotation.
  Delay rotation selector, issue metadata and activation by the same edge.
  Keep issue interval one. Additional latency must not change ordered sums.
- Remove the configuration-clear gate from the argmax's private best-value
  update only. Clear still cancels captured/prepared valid tokens and resets
  public stream progress. No old index may become observable. Prove and replay
  configuration overlapping the final old candidate before using this change.
- Replace the generic 36-bit extent's serial arithmetic with carry-save
  reduction of `base + (stride << 4) + ~stride + (long ? 512 : 128)`.
  The result must equal `base + 15*stride + (long ? 511 : 127)` modulo
  2^36 for every operand, then preserve the full request legality predicate.
  This changes the bridge and requires fresh exact-bridge proof/replay receipts.
  The old bridge's receipt cannot qualify it.

These changes are implemented in board-v14, without completed physical
qualification. Preserve
the four-edge dependent FP32 accumulation interval and the 300 MHz ordered
array. No new image is authorized by an estimated or intermediate timing result.

The complete board-v13 route and post-route optimization finished with WNS
**-2.133 ns**, TNS -32562.537 ns, 38271 setup-failing endpoints, WHS +0.017 ns,
THS zero and pulse-width slack zero. Routing is complete. The strict setup
gate rejected it before final CDC/reset qualification or bitstream acceptance.
Checkpoint SHA-256 is
`ee7567690f03ba8cd5f57769d915d332a3bb5d17a85e6bae32c195ff48e3b61c`.
The critical request path is 6.315 ns, 21 levels (17 CARRY4, four LUT6).

The retained full board-v11 route later completed with WNS -2.260 ns,
TNS -41066.016 ns and 47738 failing setup endpoints. WHS is +0.037 ns,
THS/pulse-width violations zero. Its routed checkpoint is
`a7fb41529481c913485384d0c1f434945d298c33ec42db3414b115edd805bf76`.
The worst request-header-to-bridge path is 6.465 ns, 20 levels, 70.041%
routing delay. It also fails the setup acceptance gate and produced no
accepted bitstream. Board-v13 improves the final worst slack by 0.127 ns.
Neither result is the newer board-v14 implementation.

The next digital export (`digital-v16`, source-v14) passes 35 controller
tests, continuous bank/read alignment, complete-workload accumulation tests,
the updated bounded argmax proof and its 991-edge independent replay. Its
compact extent passes all 73 arithmetic input bits and all 68 complete request
input bits. The exact optimized bridge replay and negative protocol control
pass. Positive BMC40 has now also passed on the exact optimized bridge RTL.
The combined receipt is `compact-bridge-receipt-v1`. No board bundle or physical
run was created for this intermediate export. board-v14 uses digital-v17.

Final routed boundary reports identify further independent paths before the
next implementation run:

- Ordered FP32 addition, operand `lc_n9043` to aligned significand `lc_n9178`:
  -2.118 ns, 18 levels, 6.252 ns data delay. Speculate both directional exponent
  differences and shifted smaller mantissas, selecting after magnitude compare.
  Preserve the existing four-edge dependent recurrence. Adding a feedback edge
  would violate the throughput requirement. Require all-input equivalence.
- Matrix ingress payload enable: -1.444 ns, one LUT and 5.128 ns routing.
  Inspect unconditional payload sampling with the existing valid token. The
  current ingress is a one-edge pipeline, not a holding queue: valid is replaced
  every edge, with full/busy violations explicitly faulting. Prove that every
  published payload remains the captured packet, including flush/reset/faults.
- Bridge response to loader-cycle counter synchronous clear: -2.121 ns.
  Consider a delayed private clear with an immediately masked visible count,
  preserving every observable cycle value and timeout edge. Require transition
  equivalence and continuous/reset tests, not a changed measurement definition.
- Indirect BF16 pointer validation to core state: -1.944 ns. Separate pointer
  acceptance from checked span validation before issuing any pointed-to read.
  Keep reset, malformed input and immediate fault handling intact.

These further changes are not implemented in digital-v16. Its frozen full
native run `native-all-v11-release.log` was deliberately stopped during tests
before changing functional source, because the final routed reports require
another iteration. Preserve that partial log without a PASS claim. Source-v14
and its completed targeted proofs remain immutable. Run the complete frozen
regression again for the final implementation candidate.

The next source iteration implements all four follow-ups. The FP32 alignment
network prepares both directional shifts in parallel, then selects the smaller
mantissa. Pinned Yosys proves equality for all 64 operand bits, including
nonfinite encodings (`addition-align-proof-v1`). The dependent recurrence
remains four edges. Native ordered-accumulation tests pass. The loader counter
uses a delayed private clear and immediate visible zero mask. Its all-36-bit
transition proof plus equal reset base establishes the observable invariant.
6003 native edges verify continuous clears, stalls and resets
(`loader-counter-proof-v1`). Neither change alters the counters' time definition.

The matrix ingress payload now samples every scheduler edge. Its existing valid
token still owns publication and ring address advancement. The exact emitted-RTL
induction gate passes for every packet bit, tag, ring address, valid and push,
with arbitrary clear/stalls, and rejects a one-bit negative mutation. This cuts
the 1072-flop enable fanout without adding an issue bubble. The indirect BF16
pointer span verdict is registered before dispatch, adding one edge per pointer
response. It must reject misalignment/overflow and cancel pending work on reset
or lost DDR health. It does not change the baseline's FP32 embedding input path.

These local proofs do not establish physical timing. The final board-v13
utilization report also shows why raw LUT headroom is insufficient: LUTs are
64.69% and registers 45.80%, but occupied slices are **94.72%** (48262/50950),
with 4225 distinct control sets. This is measured placement occupancy, not a
claim that the remaining LUTs are unusable. Routing, control sharing and
placement locality must improve alongside logic depth. The new source passes
fresh whole-system and vendor simulation plus the complete 1463-test native
regression. Its complete physical implementation still fails setup.

Board-v14's placed checkpoint (not a routed result) has WNS -3.362 ns. Its
worst path is core state feedback, 15 LUT levels and 7.449 ns estimated data
delay, of which 6.545 ns is estimated routing. The path passes through matrix
flush/retirement control and a net with fanout 2818 before returning to the
state register. A change to state encoding alone would not remove that entire
path. Registered store fill has removed the direct core-to-bridge register
path in the boundary report. Controller program-address selection and bridge
response control remain separate failing boundaries. Detailed reports are in
`paths-placed-v14`. They do not establish Fmax.

Placed utilization is 131015 LUTs (64.29%), 187642 registers (46.04%), 48423
occupied slices (95.04%), 4244 control sets, 392.5 BRAM tiles (88.20%) and
132 DSPs (15.71%). Pipeline changes must address physical locality and shared
control, in addition to logic depth. The retained `route-v15` used the existing
board-v14 optimized checkpoint. `route-v14` was only a failed launcher with
an incorrect checkpoint path. It did not open a design or repeat synthesis.

The first complete board-v14 route, before post-route optimization, has WNS
-2.393 ns and WHS +0.019 ns. The worst path has moved to program BRAM output
`layer_memory_0/...reg_0_14/DOBDO[0]` at `RAMB36_X2Y9`, through a fanout-27
net, to DSP input `lc_n4210__0/B[14]` at `DSP48_X1Y126`. It has **zero LUT
levels**, 1.800 ns primitive delay and 4.067 ns routed interconnect delay
(5.867 ns total). This is a physical storage-to-DSP path, not the previously
placed 15-level state-feedback path. Its checkpoint digest is
`74b6c62d2cdca78838fb9afe28aca044d14925bd561d96373325c9558bd7c5cd`.
Post-route optimization finished at the same -2.393 ns worst slack, with
TNS -44830.660 ns and 46025 failing endpoints. WHS is +0.019 ns. THS and
pulse-width violations are zero. The strict gate rejected the design before
final CDC/reset acceptance and bitstream generation. The final checkpoint is
`9fbedc3dc5bec595d301ead2a8f23ba149210e5e4b1cac04eea8861b449779e6`.
All sixteen module-boundary reports are retained in `paths-routed-v14`.

An isolated resource probe (`result-fifo-probe-v1`, Vivado 2026.1) extracts the
exact emitted 2051-bit, 32-entry result FIFO. Only `FIFO_MEMORY_TYPE` changes:

| Optimized isolated wrapper | LUTs | Registers | BRAM36 equivalent | Control sets |
| --- | ---: | ---: | ---: | ---: |
| Existing distributed storage | 1436 | 4195 | 0 | 9 |
| Block storage experiment | 68 | 93 | 28.5 | 6 |

The measured local saving is 1368 LUTs and 4102 registers. Adding 28.5 BRAM
to the placed whole-design 392.5 would give 421/445 (94.61%), before changes
in whole-design optimization. This is resource feasibility, not a validated
new design: at this probe stage no whole-design placement, read-latency/reset
replay, CDC acceptance or inference measurement used the block-storage variant.
The later integrated validation is recorded below. It is not included
in board-v14 or its frozen native regression. Its unconstrained-I/O OOC timing
reports must not be interpreted as Fmax or whole-system timing closure.

## Storage-boundary implementation

After the frozen board-v14 regression, board-v15 implements block storage
for the matrix result FIFO and an extra program-read register.
The former uses the measured resource trade above. The latter keeps public
host program reads on their existing raw memory port, but adds one wait edge
per internally fetched descriptor word before capturing its fields. It must
preserve opcode/reserved-field alignment and discard partial fetches on reset.
At 16 words per descriptor this adds 16 scheduler edges per descriptor.
It adds no edge to the dependent accumulation or matrix issue loop. Existing
profiles keep the old default. Require exact data, malformed-descriptor and
reset-during-fetch tests, fresh full-system and vendor FIFO replay, followed by
whole-design implementation. Do not infer BRAM/DSP physical register placement
from the extra logical boundary alone. Inspect the new routed result.

This candidate is not part of source-v15, board-v14, or the 1463-test receipt.
Its three new native fetch tests verify 48 extra edges across three fetched
descriptors, preserve every transferred FP32 bit and cancel partial fetches
on either waiting edge. The initial test-only failure queried a nonexistent
`cycles` output. The corrected test reads public `cycles_low/high`. Both logs
are retained. The independent system replay checks matrix outputs, reduction
II=4, E141 byte counts, fused operators and argmax drainage. Vendor XPM
simulation passes N=64/384/512 compressed cases, N=64 raw weights, and reset
with matrix work in flight. This validates the changed FIFO's behavior for
those tests. It does not establish physical timing or full-model logits.

The HDD task directory is only an unsealed staging copy while this work
remains active. The board-v14 physical run is complete and retained.

## Stream-header and row-geometry implementation

The next source edit was prepared while board-v15's remote functional source
remained frozen. Its incomplete native run was then stopped before copying
this edit for targeted validation. It is not part of digital-v18 or source-v16
and must receive its own fresh evidence before use.

The completed board-v14 boundary report identifies a separate 25-level
controller-header to stream-address path (-2.257 ns). Capture the private
stream address, stride and shape concurrently with request validation. Only
the original legal `start` may set pending or authorize AXI traffic. The
opt-in capture additionally requires healthy, idle stream ownership, no held
AR and no outstanding reads. The same event initializes private decoder and
delivery bookkeeping. It does not set `pending` or enter active state 6.
A rejected header must not change an older
stalled transaction, even after its fault replies were consumed. Add a
directed baseline/candidate test for precisely that case and require fresh
exact-bridge replay and formal receipts. No transaction edge is added.

The core also has a flags-to-row-count-to-row-end path. Register the
descriptor-only last-row index and group size during the reserved fetch tail
under the existing staged-geometry option. Their registered values must have
settled before use. Preserve every issue, retirement and final-row edge. The
new source expands geometry cases across 16/32/64/96/128/256/384/512 rows.
The complete ordered-system replay remains necessary, since a first-request
test alone does not verify final row retirement. Neither change
modifies FP32 addition, rounding or the four-edge accumulation recurrence.

The first header-only draft (`source-v17`, `digital-v19`) passes its two
focused tests and expanded geometry test. It was not built for the board.
Board-v15's placed report then identifies the checked-start to delivered-count
clear as the worst path: -2.806 ns, 17 levels, 6.315 ns data delay including
4.872 ns estimated routing. `source-v18` extends the same guarded empty-stream
capture to private initialization. Its two focused header tests pass again
(`stream-header-native-v2.log`), including baseline/candidate held-AR checks.
Fresh full-system, exact-bridge and physical gates remain required.

The exact production bridge subsequently passes BMC40 (`header-v1-formal`),
its expected step-9 negative, and independent replay. The matching core passes
`ingress-proof-v3`. Board-v16 uses `compact-bridge-receipt-v2`. It cannot reuse
the prior bridge's receipt. Before assembly, source inspection found three
updated automation scripts in an erroneous nested transport directory. They
were recopied to their canonical paths and rebuilt (`automation-build-v20`).
All misplaced copies were retained intact under `sync-path-recovery-v1-*`.
See `sync-path-correction.md` in the task evidence. Source-v19 includes the
corrected automation and has identical functional hardware to digital-v20.
source-v18 alone does not identify those corrected scripts. The programming
driver now also requires `PIPE240_STREAM_HEADER_AND_ROW_GEOMETRY_PASS`.

## Physical measurement preparation

### Implemented target-only multiplication normalization

The placed controller-to-DSP-reset path prompted an isolated 24x24 split-product
mapping probe. The existing zero-dominance mux maps operand tests onto DSP reset
pins. Moving the zero predicate after the product register preserves the intended
edge count but increases the isolated resource cost from 12 LUT/48 FF/2 DSP to
94 LUT/98 FF/2 DSP. Its worst internal data path grows from 2.445 to 3.298 ns.
That variant is rejected. These OOC results have no top-level clock/I/O placement
and must not be called whole-board Fmax.

Keeping the zero guard for four-state simulation while omitting it from
two-state synthesis instead uses 0 LUT/0 ordinary FF/2 DSP in this probe.
The operands no longer drive DSP reset. Xsim passes 1028 directed steps with
zero, nonzero, X/Z operands and X/Z synchronous reset, both for the original
translation directive and the explicit synthesis macro used in board-v17.
These isolated mapping results are not whole-design timing qualification.

`scripts/pblaze3-native-multiply-board.mbtx` applies an opt-in target lowering
to exactly 60 unsigned 24-bit, full 48-bit products in the first core module.
Canonical IR, normal simulation, all registers, FP32 rounding, sum order and
the separately appended 300 MHz MAC remain unchanged. `ifndef SYNTHESIS`
retains the original zero guard in ordinary simulation. The all-48-input-bit
binary equivalence proof passes without assumptions, and a bit-flip negative
control fails as expected (`native-multiply-proof-v1`). An independent inverse
transformation reconstructs the entire old core file byte for byte.

Board-v17's complete Verilator replay explicitly defines `SYNTHESIS`, and
Yosys uses the same branch. Both pass, including reduction II=4 and complete
ordered matrix results. The combined receipt and programming gate now require
`PIPE240_NATIVE_MULTIPLY_ALL48_REPLAY_PASS`. Ordinary simulation alone cannot
qualify this lowering. The functional source on .191 remained frozen at
source-v19 through its completed regression and identity receipt. The new
automation is separately retained with board-v17 and its proof inventory.
`source-v20` captures the new automation (2184 current LunaChip files, 102
delta files, zero LunaFlux source changes). Its current inventory hash is
`ac1c83a8be0525cf4063503faae757624d4d4f6aec598409f830eb6b5307179a`.
The completed native regression remains bound to the functional
source-v19 inventory. A later source snapshot does not replace that receipt.

### Independent state mapping diagnostic

The board-v17 synthesis log infers FSMs in the vendor FIFO, but not the core's
five-bit `lc_n51` state register. `pblaze3-state-mapping-probe.mbtx` prepares an
independent OOC comparison of the exact core and a version with only
`fsm_encoding="one_hot"` on that declaration. Removing the hint reconstructs
the input byte for byte. The hint is supported by [AMD UG901](https://docs.amd.com/r/en-US/ug901-vivado-synthesis/FSM_ENCODING).
Successful extraction or a timing benefit is not assumed. The experiment is
outside board-v17, changes no functional source, and cannot qualify a board or
replace complete-model testing.

The experiment completed without FSM extraction: both variants retain five
`lc_n51_reg` flip-flops, 37070 LUTs, 25250 ordinary registers, 265 control sets
and 69 DSPs in this core-only OOC scope. The hint is not adopted.

### Implemented parallel product-distance calculation

Board-v17's placed estimate exposes DSP product to normalization exponent as
the worst path: -2.824 ns slack, 12 levels, 6.812 ns data delay (1.213 ns logic,
5.599 ns estimated routing). This is not the final routed result and does not
show a timing win from the native-product lowering.

Its placed resource report has 129453 LUTs (63.52%), 182859 registers
(44.86%), 47909 occupied Slices (94.03%), 4303 unique control sets, 421
BRAM36 equivalents (94.61%) and 133 DSPs (15.83%). These are placement
figures, not final routed utilization. Low LUT percentage does not imply
ample physical placement space. Boundary diagnostics now retain control-set
and high-fanout reports alongside all sixteen register-boundary path classes.

After source-v19's frozen regression and identity receipt completed, the next
working draft adds a balanced priority tree for the 48-bit product's shift
distance. The full normalized product still follows the original expression.
Only the exponent distance stops depending on the serial shift/mux chain.
Zero retains the original distance 63. The staged-rounding profile selects
this implementation. No register edge, multiplication latency, rounding step,
ordered sum or dependent accumulation interval changes. The all-59-input-bit
proof passes without assumptions, including a negative control
(`product-distance-proof-v1`). Native comparison passes 4200 cases, and the
actual multiplier passes five profiles of 10003 CPU-reference cases
(`product-distance-multiplier-v1.log`). Both ordered-reduction tests pass
(`round-accum-native-v4.log`), preserving II=4 and original FP32 order.
Complete ordered-system replay subsequently passes as `system-replay-v20`.
This digital result does not establish physical timing.
This change is in board-v19, not board-v17, and does not inherit source-v19's
native receipt. Its own full native regression passes 1469/1469 tests against
the frozen source-v21 identity.

The source-v21 current inventory SHA-256 is
`eaa1733e36dab3f8e0fa1fa67b686e5d317db6176321cc3180d867b385a3978e`.
The exact board-v19 inventory is
`6cceda8d11b8e388b9fd18c8e997223e888b649926e7391d6529f26631c228e5`.
Source-v21 contains 2188 LunaChip inputs and 107 delta files. LunaFlux has
no source changes in this iteration. Host protocol compatibility is retained.

The existing LunaFlux `routed_core_clock` and PCIe handshake accept the exact
MMCM frequency plus its consistent reported period, including 240000000 Hz
and 4.167 ns. The cycle, MIG and warm-performance reporters already use that
actual clock. Do not reuse `pblaze3-e14-result.mbtx` unchanged: its historical
campaign compares raw BF16 with E141 at a fixed 120 MHz and a 7.202 baseline.

Use the retained E141 client
`/work/builds/pblaze3-matrix-20261121-a1/lunachip_qwen-e14-v1`, the PCIe bridge
and helper under `/work/builds/pblaze3-mig-profile-20261119-b1`
(`inference-profile.tcl`, `pblaze3_xdma`), and the existing LunaFlux
`pblaze3-pcie-qwen.mbtx` runner. Keep `PBLAZE3_FUSED_SWIGLU=1`,
`PBLAZE3_LOSSLESS_E14=1` and **`PBLAZE3_BF16_INPUT=0`**. The last setting
matches the accepted E141 baseline's 4096-byte host embedding input.
Changing it would alter the inference path being compared.

After qualification and programming, install once with `generate-resident`,
then run two `benchmark-warm` calls: six trials of four positions, Hello,
batch one. Check all 151936 FP32 logits at every measured position against
`/work/builds/pblaze3-pcie-command-ram-20261118-c1/candidate-warm1/benchmark`.
The reference execution and full logits readback stay outside token timing.
Run a separate third warm call with `PBLAZE3_MIG_PROFILE=1` for bus attribution.
Its additional diagnostic reads must not enter the headline throughput.
Use the accepted E141 `candidate-performance-v1.json` under the matrix
campaign as the published 7.764794490 baseline, not that campaign's older
`baseline-performance-v1.json`.

Report start-to-DONE cycles **and milliseconds** at each design's actual
frequency. For E141, bandwidth uses 1042972672 physical weight bytes per
output. 1191968768 is logical BF16-equivalent traffic. Report matrix-scoped
and wall-time utilization separately against the unchanged 12.8 GB/s MIG
UI peak. The 81.482240 ms ideal payload floor does not include return gaps,
other traffic, scalar execution or host dispatch, and is not a predicted
token latency.

For the present E141 byte count and baseline dispatch path, 10 outputs/s
allows 100 ms end to end. Measured host-minus-FPGA time is 5.265602 ms,
leaving 94.734398 ms FPGA time. Subtracting the ideal 81.482240 ms payload
floor leaves 13.252158 ms for all work not overlapped with those transfers.
The baseline matrix scope is 97.716883 ms and the remaining FPGA scope is
25.803924 ms. Even the optimistic assumption of perfect MIG payload delivery
and halving every non-matrix FPGA duration yields 99.649804 ms including
unchanged dispatch. This is a budget exercise, not a throughput prediction
or a universal hardware limit. It assumes this exact byte format and path.
Qualification must measure both matrix bandwidth and remaining time.

## Remaining architectural work

The completed failed routes and the current placed boundary reports show
multiple independent violations. Further work must address the actual
register boundaries. Another clock constraint or another argmax stage alone
does not repair them. These are follow-up experiments, not implemented or
qualified changes in board-v19:

- Revisit DSP operand registration and separate product-value normalization
  into additional feed-forward stages
  if its final routed path remains critical. Delay exponent, sign, valid and
  exception metadata with the value. Keep the multiplier initiation interval
  and the four-edge dependent FP32 addition recurrence unchanged. Validate
  complete dependent rows as well as individual products.
- Replace widely shared state/control distribution with local control for
  memory-bank groups and result consumers. The source currently constructs
  next-state updates as ordered priority muxes (`Machine::put`). A plain
  `fsm_encoding` hint did not extract an FSM. Any explicit state encoding or
  local decode rewrite must preserve that priority, same-edge acceptance,
  reset/fault behavior and all observable transitions.
- Localize result-FIFO metadata decoding and storage enables together with
  their payload/valid ownership. The board-v16 routed report identifies three
  tag bits with 2945 loads each. Additional registers must retain continuous
  packet acceptance, backpressure and reset semantics without allocating
  another large BRAM buffer into an already highly occupied device.

Use independent boundary reports and control-set/fanout/resource measurements
to judge each change. Any improved isolated path still requires complete
240/300/200 MHz route and reset/CDC qualification before a new Qwen run.

## Retained source and evidence

`source-v21` and `source-freeze-v3` identify the functional source validated
by the 1469-test regression. `source-v22` captures the final diagnostic tooling
and documentation. It does not replace that functional regression identity.
LunaFlux has no source changes in this experiment. Its existing clock-aware
adapter remains compatible with the experimental device contract.

Primary evidence is on .191 at
`/work/builds/pblaze3-pipeline240-20261122-a1`. Recovery evidence belongs on its
archive HDD at
`/mnt/lunachip-archive/lunachip-evidence/pblaze3-pipeline240-20261122-a1`.
`SHA256SUMS` and `SEAL.sha256` provide the final integrity inventories.
The accepted E141 archive is referenced, not duplicated. Final snapshots retain
source changes, RTL, proof inputs/models, logs, traces and unique checkpoints.
Active compiler caches and full Vivado projects remain outside the archive.
No old source, checkpoint or user file was removed in this campaign.

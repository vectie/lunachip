# PBlaze3 ordered reduction feedback

**2026-11-21 qualification completed:** the DDR/PCIe timing repair and
independent reopened audit pass; physical Qwen3-0.6B reaches 7.202448 tokens/s.
The scalar saving is exactly 576384 cycles/output, with 72 complete original
logit vectors matching byte for byte. See [the completed campaign](PBLAZE3_READY_CLOSURE.md)
for the fresh paired baseline, source identities and measured bandwidth.
The 10 tokens/s target remains open; pending statements below describe the
retained development history.

2026-11-20 continuation, single agent, builds and physical execution on `.191`.
The accepted starting point is `fused-pcie-retime-v1`, 120 MHz scheduler,
300 MHz MAC, 200 MHz MIG, 1 KiB weight requests and 6.908143 tokens/s.
Its 72 complete reference-logit comparisons pass. The board and resident model
stay intact while the next candidate is evaluated offline.

## Hypothesis and first decision

The remaining `other_core` is 22.595175 ms/token. Stream issue contributes
9.906933 ms, ordered-reduction dependency gaps 7.155775 ms, store staging
3.488 ms and scratch writeback 1.309158 ms. The current scalar reduction
uses a three-register-stage FP32 adder plus the accumulator register and
issues dependent terms every four scheduler cycles. The independent matrix
array's 300 MHz clock does not require the scalar feedback to retain this
same pipeline depth at 120 MHz.

First measure two existing arithmetic implementations in isolated placement
and routing at 120 MHz: the close/far combinational feedback accumulator
(one-cycle recurrence) and the bounded raw-sum pipeline with final result
register (two-cycle recurrence). Keep the registered term input, reset and
clock constraints explicit. This probe estimates feasibility only; whole-board
timing and physical inference remain mandatory.

If feasible, shrinking recurrence from four to two cycles could remove about
two thirds of the 7.155775 ms gap bucket, roughly 4.77 ms/token. A one-cycle
recurrence could remove almost all of it. These are budget estimates, not
measured gains. Interleaving four independent Q/K reductions instead offers
about 2.15 ms, and committed-store argmax folding about 1.74 ms before added
control costs. Scalar feedback is therefore evaluated first.

Preserve original term order, separate FP32 multiplication/addition rounding,
signed-zero/subnormal/NaN semantics, reset flushing and fault cancellation.
Reuse the existing LunaFlux program and BF16 weights; there is no new model
format or reassociated reduction. Select one physically feasible feedback
depth, validate the whole exported system and compare against the accepted
fused baseline using full original logits outside timing. Retain every failed
probe. No speedup or higher clock is claimed before measurement.

Evidence root: `artifacts/pblaze3-reduction-20261120-a1` locally and
`/work/builds/pblaze3-reduction-20261120-a1` on the host and existing build VM.
Reuse the existing source checkout and native/Verilator caches; create no new
VM or local build cache.

## Selected candidate

The one-cycle probe fails setup by 2.612 ns at 120 MHz. The two-cycle
bounded adder passes the isolated register-to-register audit: setup +0.269 ns,
hold +0.171 ns, 136 registers. Its first report incorrectly included OOC
input ports in the clock-based path selection; the retained read-only audit
uses explicit register endpoints and does not change constraints or routing.
This is feasibility evidence only, not whole-board timing acceptance.

Select the two-cycle scalar feedback as an opt-in profile. Keep the five-edge
term pipeline and all vector/unary pipelines unchanged. Reduction retirement
changes from nine to seven edges; dependent issue spacing changes from four
to two. Original term order and separately rounded products/sums remain exact.
The CLI selector is `fused-swiglu-reduce2`. Full-system simulation, whole-board
timing and full reference logits are required before accepting this candidate;
the validation status below distinguishes completed checks from pending work.

LunaFlux and LunaChip remain a joint optimization surface: SWG1 already
changes both compiler lowering and hardware. This candidate changes the
hardware schedule without requiring a different instruction stream. Future
fusion, layout and lossless weight-packing changes must update both sides of
the published device contract; mathematical reassociation remains excluded.

## Validation and pre-configuration measurements (2026-11-21)

- Strict native check and generated interface review pass. The two new native
  tests pass: original FP32 reference bits, sizes 3/4/9/17, two distinct dot
  rows, chained descriptors, NaN, signed zero, gradual underflow, overflow,
  reset/health cancellation and rejection of incompatible profiles. Four
  streamed result rows save exactly `8*n` cycles; the size-three fallback is
  unchanged. Earlier fixture mistakes (HALT retirement counting and the dot
  row-stride operand) were caught against the unchanged baseline and corrected;
  these were test errors, not production arithmetic fixes.
- The complete native release suite passes: **1425 tests, 1425 passed, zero
  failures**. It uses the existing shared working cache on `.191`; the Mac
  performs no compilation or simulation.
- Pinned Verilator 5.050 full actual-aperture system replay passes, including
  both packed and ordinary matrix paths, burst stores, scalar operations,
  nonlinear pipelines and SWG1. The new monitor sees 15 consecutive dependent
  issue pairs, each exactly two cycles apart.
- Pinned Yosys 0.68 lowering, memory collection, zero SCCs and strict checks
  pass for the actual candidate core and controller. Vendor XPM focused replay
  also passes at the rounded 120/300 MHz simulation periods. Its compiled cache
  is reused outside the evidence root; overwritten cache metadata is copied
  and byte-compared into `xsim-v1/prior-cache-metadata` first.
- BMC5 of the unchanged bounded two-edge adder passes against the original
  combinational adder delayed two registers. Inputs and later resets are
  arbitrary after a first-edge reset. The deliberate result-bit flip fails at
  step two and retains a counterexample. This is not an unbounded core proof.
- Turning the option off reproduces the accepted SWG1 core RTL and canonical
  IR byte for byte. RTL SHA-256 remains
  `39cc8856849e0f9d716b17c2b49339bd2618b949509aa8bb7c4a5067547a9077`.

Before reconfiguration, two new warm baseline runs produce **6.946522 tokens/s**
over 24 tokens, **16,828,494.458 cycles/token**, **140.237454 ms FPGA time** and
**143.956927 ms wall time**. All full logits match the original reference;
weights/programs stay resident and timed weight upload is zero. The slight
wall-rate change from the earlier 6.908143 result is host overhead: FPGA time
remains effectively unchanged. Use this fresh paired reference as well as the
published 6.730568 baseline when reporting the candidate.

The unchanged real LunaFlux program shapes predict **576,384 saved core
cycles/token (4.803200 ms at 120 MHz)**: 286,720 from scratch dots, 288,768 from
sum squares and 896 from length-four sums. This includes 572,462 dependency-gap
cycles and 3,922 drain cycles. The result collector requires measured scalar
savings to reconcile with these program-derived counts. It is a prediction,
not yet a board measurement. The completed physical attempts below still
fail whole-board timing; the card runs the accepted SWG1 image.

This step alone does not budget to 10 tokens/s: the paired baseline spends
109.635073 ms/token in the matrix interval before the remaining scalar and
host work. Subtracting only the predicted 4.803200 ms from the baseline wall
time gives about 7.1863 tokens/s, assuming everything else stays unchanged.
This arithmetic estimate is not a measured candidate result. Reaching 10
requires further matrix/traffic and inference-path improvements together.

The first complete whole-board route, `reduce2-route-v1`, is fully connected
but fails setup by 0.515 ns. Its worst path runs from the ordered accumulator
to the registered sum sign, with 8.771 ns data delay: 2.766 ns logic and
6.005 ns routing. Other failing paths include the same adder's significand
and exponent registers and weight-bank addresses. Retain the routed
checkpoint and reports; attempt post-route `AggressiveExplore` in the fresh
`reduce2-preserve-v1` directory without changing sources, clocks or exceptions.
The failed route is not programmed onto the board.

`reduce2-preserve-v1` improves setup to -0.340 ns with hold +0.034 ns and a
complete route, but still fails the strict setup gate. Continue from its
checkpoint with `AlternateFlowWithRetiming` in `reduce2-retime-v1`. This
preserves the fixed 120/300/200 MHz clock requirements and the validated
source bundle; no new synthesis is needed for this physical repair.

The improved checkpoint's worst path is now a direct address register to
BRAM address input: `lc_n106_reg[2]` drives 275 loads, with zero logic levels
and 8.384 ns of wire delay (97.625% of its total data delay). Prepare the
`core-address-replication` route-driver mode using the installed Vivado 2026.1
`phys_opt_design` manual's `-force_replication_on_nets` operation. It selects
only measured negative-slack core FDRE-to-BRAM address paths on the 120 MHz
clock, requires a direct shared data net and at least 64 loads, and caps the
selection at 64 unique nets. Original complete-routing, clock/reset and
setup/hold gates remain mandatory. `reduce2-address-v1` evaluates this from
the completed `reduce2-preserve-v1` checkpoint independently of the ongoing
retiming attempt; it does not rerun synthesis or change arithmetic latency.

The retiming attempt finishes with setup -0.325 ns, hold +0.034 ns and a
complete route, so it remains unqualified. Address target selection succeeds
on 16 registered nets, but the first replication attempt fails with Vivado
`4-265`: forced replication is unsupported in post-route mode. Preserve this
failed attempt. The corrected driver selects targets from the routed timing
report, unroutes while retaining the existing netlist/placement, performs
forced replication in post-place mode, then runs routing again. This tool
restriction requires new routing, not a new synthesis or arithmetic design.

`reduce2-address-v2` applies that correction to the retimed checkpoint.
Replication succeeds on 16 nets, creates 149 registers, and reduces the
maximum redistributed fanout to 58. Summing the physical report's original
and redistributed load counts gives 4242 on each side. These are connectivity
and placement results; the forced-replication report's zero WNS placeholders
are not timing acceptance. Complete routing and its setup/hold checks remain
mandatory. The completed route has setup -0.253 ns and hold +0.015 ns: it
improves the best prior setup but is still unqualified. The worst remaining
path is the ordered accumulator to sum-sign register; the next family drives
controller register enables. Continue local physical optimization from this
checkpoint in `reduce2-address-preserve-v1`, with the original timing gates.

That post-route pass finishes at setup -0.043 ns and hold +0.015 ns, still
unqualified. The worst path has moved to bridge control `lc_n697_reg` through
the scratch write-data mux into `layer_memory_64` BRAM: 8.071 ns data delay,
including 7.496 ns routing (92.875%). One intermediate control net has 1042
loads. Preserve this checkpoint and evaluate `AlternateFlowWithRetiming`
from it in `reduce2-address-retime-v1`; the earlier retiming attempt preceded
the successful weight-address replication and did not see this placement.

Prepare the separate `endpoint-route` driver as a bounded fallback if that
retiming still fails. It selects terminal nets from actual negative setup
paths, requires each violation to be smaller than 0.1 ns, rejects clock
nets/pins, and caps the unique selection at 128 nets. Only those nets are
unrouted and rerouted for minimum interconnect delay. Full routing, fixed
clocks, reset-boundary, setup and hold acceptance remain unchanged. Driver
compilation is not evidence that this physical repair has run or passed.

`reduce2-address-retime-v1` finishes at setup -0.014 ns and hold +0.015 ns.
Its worst path is the 200 MHz width-converter command queue to the weight
return pipeline's ready register: 4.984 ns data delay, including 4.031 ns
routing (80.881%). Start the bounded terminal-net repair from this checkpoint
in `reduce2-endpoint-v1`. The board still runs the accepted SWG1 image.

That terminal-net attempt reroutes five nets, but worsens setup to -0.221 ns
while hold stays +0.015 ns. The new worst endpoint is a different sink of the
same width-converter control net. Preserve this failure and return to the
-0.014 ns retimed checkpoint. The `endpoint-pin-route` variant instead uses
Vivado's documented `route_design -pins`: on a multi-fanout net it changes
only the selected sink's route branch. It retains the same measured-path
selection, nonclock checks and complete final acceptance gates.

`reduce2-endpoint-pin-v1` processes 52 sinks on those five nets, completes
routing, and retains setup -0.014 ns and hold +0.015 ns. The worst path is
unchanged. Terminal-branch repair alone does not close the design. Evaluate
`timing-route` from the best retimed checkpoint: a global
`route_design -directive AggressiveExplore -tns_cleanup` pass with unchanged
netlist/placement inputs and all original final timing gates. This addresses
whole-path timing budgets rather than repeating the same terminal reroute.

The global pass also finishes at **setup -0.014 ns, hold +0.015 ns**, with
complete routing. It reduces total negative slack slightly but does not
resolve the same 200 MHz ready path. This candidate is **not physically
qualified**: no accepted bitstream is generated, no candidate is programmed,
and no candidate tokens/s or full-model board result is claimed. The 1425
native tests, differential/vendor simulation and bounded arithmetic checks
remain passing evidence for the candidate's functional design only.

Further work should address the width-converter/return-pipeline handshake
structure or its physical fanout distribution. Repeating these same sink
and global routing attempts has not closed the design. Preserve the accepted
SWG1 image and resident model, all failed checkpoints on the build VM, and
the reports/checkpoint hashes in the local evidence root. The standalone
`qualification-summary-v1.json` records this phase as `TIMING_FAILED`; the
10 tokens/s objective and candidate board comparison remain unfinished.

Source correlation corrects the earlier informal "scratch address" label:
these are the 64 weight banks constructed in `designs/qwen_layer/banked_weights.mbt`.
The emitted shared read address `lc_n1244` concatenates `o_active`,
`ordered_slot` and `p_index[8:1]`, matching that constructor. The targeted
register families correspond to `p_index`, `p_lane`, `packet_in_row`,
`o_bank`, `o_active` and `ordered_slot`. This repair distributes the global
weight-buffer address drivers; it does not change activation scratch layout.

## Joint compiler/hardware follow-up

The existing co-design boundary is the LunaFlux Qwen device adapter's program
lowering and the LunaChip reference accelerator. A general tile-language
compiler that automatically searches hardware mappings is not implemented by
this change. The accepted SWG1 optimization already spans both repositories;
this reduction optimization intentionally reuses that same program.

Concretely, `lunaflux/integration/lunachip_qwen/decoder_layer.mbt` replaces
seven explicit operations with one SWG1 instruction, encoded by
`lunaflux/device/lunachip/fused.mbt`. The matching implementation is
`designs/qwen_layer/fused_swiglu.mbt` in LunaChip. The runtime requires the
SWG1 capability before installing the fused program. This is compiler and
FPGA microarchitecture co-design; the Qwen architecture, weights and original
rounding sequence remain unchanged. It does not claim a new trained model,
automatic general tile-to-hardware lowering, or fabricated ASIC silicon.

Co-optimization here preserves the model's mathematical behavior. LunaFlux
owns fusion selection, tensor layout, tiling, scratch allocation and program
scheduling; LunaChip owns the matching instruction semantics, memory ports,
arithmetic pipelines and hardware counters. Their interface is the published
versioned device contract, not a LunaChip dependency on LunaFlux. Evaluate
changes using full inference latency and original logit bits, rather than
accepting an isolated operator speedup as an end-to-end improvement.

Source inspection identifies future joint work, with no performance claim yet:
the paired hardware profile attributes 2.592417 ms/token to elementwise ADD
and 5.259317 ms/token to MUL (288,569 and 607,577 elements respectively).
These measured operator totals make vector fusion and bank-aware vector
execution concrete next candidates; they do not imply a linear speedup from
adding lanes. Keep broadcast, strided accesses, tail elements, scratch
collisions and each original rounding point explicit in any new contract.

The current 64 weight banks each hold 4096 32-bit words, totaling 1 MiB of
logical on-chip weight buffering. Evaluate buffer capacity together with
matrix blocking, row interleaving and prefetch scheduling rather than treating
it as a fixed cost. A smaller buffer could ease physical placement and free
BRAM, but may also introduce refill stalls or violate accumulator recurrence
spacing. That tradeoff requires simulation and full-model measurement; this
candidate does not change the buffering or matrix tile schedule.

LunaFlux repeats the 128-word RoPE tables into two 3072-word scratch regions at
24576 and 27648, keeps a zero vector at 30720, and stages up to 64 historical
keys in the 8192-word region starting at 16384. These persistent and temporary
lifetimes constrain changes to scratch capacity and banking. Coordinate table
addressing, lifetime allocation and history tiling with a banked activation
memory and wider elementwise datapath; verify aliases, bank conflicts and
partial tiles rather than assuming throughput scales with lane count.
Lossless BF16 packing is another joint format/decoder candidate: the previous
full-checkpoint scan estimated 17.325% less weight traffic including alignment
and index bytes, but no hardware decoder or physical gain is qualified.

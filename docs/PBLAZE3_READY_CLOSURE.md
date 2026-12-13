# PBlaze3 DDR ready closure and joint inference optimization

2026-11-21, single agent; all compilation, tests and Vivado execution on
192.168.2.191 or its existing build VM. The Mac edits and transports files.

## Qualified result

**The timing violation is fixed and full physical Qwen3-0.6B inference passes
at 7.202448 tokens/s. The 10 tokens/s target is not yet reached.** The card
retains the new image and its resident weights/programs after qualification.

| Metric per output | Published baseline | Fresh paired SWG1 baseline | Two-cycle reduction |
|---|---:|---:|---:|
| Real tokens/s | 6.730568 | 6.922703 | **7.202448** |
| FPGA start-to-DONE cycles | 17,355,170.708 | 16,828,535.917 | **16,252,304.458** |
| FPGA time, ms | 144.626423 | 140.237799 | **135.435870** |
| Wall time, ms | 148.575864 | 144.452246 | **138.841675** |
| Matrix weight bandwidth, GB/s | 10.872145 | 10.872122 | 10.872053 |
| Matrix weight bandwidth / 12.8 GB/s peak | 84.9386% | 84.9385% | 84.9379% |
| Wall-time weight bandwidth / peak | 62.677% | 64.466% | **67.071%** |

The candidate is 4.040985% faster than its fresh paired baseline and
7.011000% faster than the published baseline. Two warm runs per variant
contain six four-position trials, 24 headline outputs; each has a separate
12-output MIG diagnostic run. Scope is prompt `Hello`, batch one, four
positions including the first prefill output, not arbitrary-context throughput.
The 72 complete 151936-word FP32 logit vectors match the original reference
byte for byte. All validation and full-logit transfers are outside timing.
Timed weight upload is zero; both weights and programs are reused.

LunaFlux's existing SWG1 lowering and aligned BF16 layout are unchanged.
LunaChip's ordered scalar feedback issues every two cycles instead of four,
with original FP32 term order and separate multiply/add rounding. Measured
`other_core` falls from 22.595175 to **17.791975 ms/output**: exactly
**576384 cycles (4.803200 ms)**, matching the counts derived from the actual
LunaFlux instruction shapes. Total FPGA time falls by 4.801929 ms; small
DDR/loader variation explains the difference. Host overhead also varies,
so the entire 5.610571 ms wall-time change is not attributed to hardware.

Matrix bandwidth is effectively unchanged. The separately scoped MIG
payload utilization is 90.765283%, with zero scoped R-channel backpressure.
The wall-time utilization improves because scalar work finishes sooner.
Another **38.841675 ms/output** must be removed to reach 10 tokens/s on this
workload. Matrix time alone remains about 109.636 ms, so further joint work
must reduce matrix traffic/execution as well as scalar and inference overhead;
this result does not establish a permanent hardware limit.

Whole-board clocks remain 120 MHz scheduler, 300 MHz MAC, 200 MHz MIG, with
64 lanes and 1 KiB requests. The accepted checkpoint passes complete routing,
setup **0.000 ns** and hold **+0.015 ns** after independent reopening. It
also passes clock/reset/CDC checks and the parallel-FDRE equivalence witness.
No timing exception or clock requirement was relaxed. Allocation is 129209
LUTs, 175697 FFs, 132 DSPs and 392.5 BRAM36 equivalents.

Programming uses 30 MHz JTAG, DONE=1, CRC error=0; PCIe returns Gen2 ×8.
Debug-hub discovery warned during programming, as with the preceding image;
no new ILA waveform qualification is claimed. Reconfiguration requires one
cold PCIe installation: 1192099840 weight bytes, zero weight readback,
3.164624 seconds recorded upload time. Subsequent measured runs upload zero.
Bitstream SHA-256 is
`75d9a5591c6434ec60851ea2315156c1d9e2330a627e129b4e806905a762e5cd`.

Evidence: [machine summary](../artifacts/pblaze3-ready-20261121-a1/summary-v1.json),
[reopened audit](../artifacts/pblaze3-ready-20261121-a1/physical-v1/monitor-physical.txt),
and [record](evidence/pblaze3-ready-20261121.json). The validated RTL bundle
and its 1425 native tests, pinned Verilator/Yosys checks, vendor simulation and
bounded arithmetic proof are reused unchanged, with source digests checked.
The collector initially rejected SBY's `PASS 0 9` / `FAIL 0 3` status format;
its corrected parser validates numeric metadata and matching completed-log
status, preserving both positive proof and deliberate-negative checks.

## Starting point and retained experiments

The two-cycle ordered reduction candidate in
[PBLAZE3_REDUCTION_FEEDBACK.md](PBLAZE3_REDUCTION_FEEDBACK.md) passes its
functional gates but remains unqualified at setup -0.014 ns, hold +0.015 ns.
Keep the complete validated RTL/source bundle and the best retimed checkpoint.
Do not repeat the unsuccessful terminal-net, terminal-pin or global routing
experiments without changing the physical problem.

The worst path runs from the 200 MHz width-converter command queue through
its ready logic into the return pipeline's ready register. Of 4.984 ns data
delay, 4.031 ns is routing. The final ready LUT is near SLICE_X105Y127 while
one receiving register is near SLICE_X109Y64. Its common driver also supplies
other copies. The other small violations share a handful of control nets.

First test whether selective unrouting permits Vivado's forced driver
replication while retaining the rest of the completed route. Select only
measured failing nonclock terminal nets, inspect each actual driver and load
count, and require LUT/FDRE drivers. Forced replication is known to reject a
fully routed design; support for this partially routed case is an experiment,
not an assumption. If rejected, retain the error and change the physical or
pipeline structure instead of weakening acceptance. If supported, complete
routing with preserved existing routes and require all original clock,
reset, setup, hold and implementation gates before generating a bitstream.

The accepted comparison image remains SWG1 at 120 MHz scheduler, 300 MHz
MAC, 200 MHz MIG and 1 KiB weight bursts. The fresh preceding baseline was
6.946522 tokens/s and 16,828,494.458 cycles/token; its small wall-time change
from 6.908143 was not new hardware performance. Retain the published
6.730568 reference as well. Check the resident model before any reconfiguration.
After a qualified image is programmed, install once through PCIe, reuse
weights and programs across warm runs, and compare complete original FP32
logits outside timing. Collect performance and detailed MIG diagnostics in
separate runs. The two-cycle reduction predicts 576,384 saved core cycles
per token; this remains a prediction until reconciled on the physical board.

LunaFlux and LunaChip co-optimization retains the versioned device boundary.
First isolate this hardware repair using the unchanged SWG1 program. Then
use full-inference profiles to select fusion/layout/tiling changes together
with matching memory ports and execution pipelines. Preserve original term
order and separate FP32 rounding of the BF16-weight path. The target is
10 tokens/s; no candidate speedup or target achievement is claimed here.

New evidence root: `artifacts/pblaze3-ready-20261121-a1` locally and
`/work/builds/pblaze3-ready-20261121-a1` on the host/build VM. Earlier evidence
and failed checkpoints remain unchanged. Reuse existing native/tool caches.

The first inspection finds three multiply-loaded control nets: return payload
enable (LUT2, 515 loads), ready feedback (LUT4, 10 loads), and width-converter
data reset/control (LUT6, 1024 loads). Two PCIe terminal nets each have one
sink. The initial driver rejects these single-load targets before making
changes; the corrected selector replicates only multiple-load drivers while
including the single-load nets in the bounded route repair. All final
acceptance gates remain unchanged.

The board-result collector accepts an explicit existing validation root for
unchanged RTL. It binds that root's source-inventory digest to the accepted
image receipt, retains all original native/simulation/formal requirements,
and hashes the referenced evidence instead of copying entire previous
regression archives. New baseline and candidate measurements remain in this
campaign's own directory.

The partial-route experiment is unsupported in practice: Vivado 4-1385/4-1850
skips physical optimization on the partially routed design while returning
success. Thus its `replicated.dcp` contains no successful replication and
must not be treated as a qualified repair. Vivado also rejects combining
`-directive Explore` with `-preserve` in this run. Retain both tool messages.
The full mode instead unroutes all nets, retains the optimized placement and
netlist, forces replication of the three selected control drivers in
post-place mode, and routes with Explore/TNS cleanup. Require a real increase
in primitive cell count and a nonempty replication report before continuing;
all original final timing and physical acceptance gates still apply.

The supported full-mode replication succeeds: primitive count increases from
366546 to 366566. The ready driver's ten loads split into 4/4/2, with its
remaining driver moving from SLICE_X105Y127 to SLICE_X109Y77. The 515-load
payload-enable net now has a maximum branch of 262 loads; the 1024-load
width-control net has a maximum branch of 394. The report's redistributed
loads sum to the same 515, 1024 and 10. These are connectivity/placement
results; the report's placeholder WNS values are not timing acceptance.
Full routing and all final gates remain required.

Full replication followed by global routing ends at setup -0.373 ns and hold
+0.020 ns, worse than the retained input. The worst path now ends at the
return-payload clock enable; routing contributes 4.209 of its 5.179 ns data
delay. Keep this unsuccessful attempt. A post-route optimization of this
new netlist is separate from the old unsuccessful reroutes.
That post-route optimization ends at -0.338 ns and is also rejected.

Read-only inspection of the original -0.014 ns checkpoint identifies a
smaller physical alternative. In the width converter's command queue,
`s_axi_rvalid_INST_0_i_7` is a LUT6 at SLICE_X101Y147/C6LUT with logical
INIT `64'hF888888888888888`. Its critical I5 input uses physical A5
(reported LUT delay 0.123 ns); I2 uses A6 but has 1.515 ns setup margin.
Test exchanging only these physical input assignments. Record and check
the unchanged logical INIT, each input's net, primitive count and exact
placement. Preserve other logical pin mappings and completed routing.
This changes physical LUT mapping, not numerical semantics. Require all
original setup/hold, routing, clock/reset and bitstream qualification gates;
the expected local improvement is not a timing-pass claim.

The pin exchange is rejected at setup -0.153 ns, hold +0.015 ns. Its critical
LUT arc remains 0.123 ns, while the incoming wire increases from 0.249 to
0.389 ns. Do not claim a faster LUT arc from the physical pin name alone.

The next bounded ECO duplicates only the final ready LUT for the two remote
ready registers at SLICE_X109Y64. The other eight ready registers cluster at
SLICE_X108Y112/116. Copy the exact logical LUT function and its input nets,
move only those two sinks to the duplicate, and check both connectivity
partitions and unchanged sequential-cell count. Place the duplicate in a
free nearby LUT, route its new input branches without disturbing the rest
of each existing net, then restore complete routing. Unlike the failed
global replication, this leaves the payload-enable and width-reset drivers
and the global route intact. It remains an experiment until final timing
and physical-board qualification pass.

The first local-clone driver stops before placement because Vivado's installed
`place_cell` help describes `IS_OCCUPIED`, but that property is absent from
this version's BEL objects. The corrected driver checks actual cells on both
LUT halves. It places one LUT at SLICE_X109Y77/A6LUT and verifies identical
INIT `16'hBFBB`, four input nets, and the 8/2 sink partition before and after
routing. The final complete-route check still fails; this is not an accepted
image and is not used for a performance claim.

The retained report also has a -0.014 ns PCIe tag-RAM path, not only a DDR
ready violation. Three DDR endpoint classes share the upstream FIFO output
through `next_word0_carry_i_4__0/I2`; its incoming wire is 0.550 ns.
The two PCIe failures share `rclp_mem_addr[5]_i_1/I0`, whose incoming wire
is 0.543 ns. A separate routing-only experiment targets these two common
upstream branches one at a time, instead of the previously tested terminal
nets. Request a 500 ps interconnect route budget using the router's `-pins
-max_delay` option. This is a routing search budget, not an STA constraint
or timing exception; every original acceptance check remains unchanged.

This upstream branch experiment improves the PCIe path from -0.014 to
+0.030 ns (data delay 3.499 to 3.455 ns), removing both PCIe violations.
The DDR path is unchanged at -0.014 ns. Keep this checkpoint as a genuine
partial improvement. The next DDR-only variant rebuilds its twenty-load
input tree, routing the critical load first and temporarily fixing that
physical branch while adding the remaining nineteen loads. Release the
physical route lock afterward. It retains the repaired PCIe route and all
original STA constraints.

Rebuilding the DDR input tree does not improve its -0.014 ns setup margin.
Next duplicate its source FDRE for the single critical carry-input load,
using the checkpoint with the successful PCIe repair. Give the duplicate
exactly the original INIT/inversion parameters and C/CE/D/R nets. Equal
initial state and equal next-state inputs imply equal state at every clock
edge; this is parallel register replication, not an extra pipeline stage.
Check this structural witness, the original/clone 19/1 sink partition and
the one-register inventory increase both before and after routing. Disconnect
the selected load only after unrouting its original branch, so the ECO does
not retain a dangling antenna. Place only in a free nearby flip-flop and
require all original complete-route/setup/hold/clock/reset gates.

The first register-clone attempt exposes an error in the new checker: its
sequential-count assertion expected no increase instead of one. The second
diagnostic run confirms primitives 366546→366547, sequential cells
202716→202717, original FDRE unchanged at SLICE_X103Y149, and the clone
at the legal SLICE_X102Y151/CFF. No extra constant cell is present. Stop the
slow diagnostic full-name scan with SIGINT, retain the interrupted log,
correct the assertion to +1 and remove that unnecessary scan. The exact
INIT/input/clock/partition witness and all final gates remain required.

Version 3 passes the corrected count check but rejects raw parameter-string
differences. The installed Vivado 2026.1 `unisims/FDRE.v` defines all three
inversion defaults as zero; existing cells expose these unset values as
empty strings. Version 4 verifies those vendor defaults, records that model's
digest, sets explicit binary parameters on the replica, and compares binary
values rather than spelling (`0`, `1'b0`, or an unset inversion default).
INIT must remain explicit. Raw original/clone values are recorded, and
unrecognized or nonbinary parameters are rejected.

Version 4 then rejects hierarchical net-name canonicalization introduced by
`connect_net -hierarchical`. Version 5 verifies the current original/clone
net identity and its unchanged original driver, rather than requiring the
old spelling. Its exact FDRE equivalence witness passes before and after
routing; all routes are complete. The DDR worst path improves from -0.014
to -0.003 ns and hold remains +0.015 ns. PCIe again reports -0.014 ns after
this route pass, so the whole design still fails acceptance. No image from
these experiments has been programmed.

The new worst DDR path starts at `first_word_reg` (FDSE), through the
seven-load net entering `next_word0_carry_i_8__0/I1`; its wire delay is
0.462 ns. The previously cloned FDRE path is no longer among the worst 32.
The next routing-only experiment targets this newly measured common branch
with a 400 ps router budget and reapplies the successful 500 ps PCIe branch
repair. Finalize the route, save and reopen the checkpoint, then run every
original timing and physical gate on the reopened design. This explicitly
checks persistence; the reason PCIe regressed during later routing has not
yet been established.

`first-word-route-v1` completes but fails the reopened setup gate: PCIe
returns to -0.014 ns and DDR remains -0.003 ns. Its +0.030 ns PCIe result
exists only in the interactive-routing timing query, not in the reopened
finalized checkpoint. The earlier description of this as a genuine PCIe
improvement is therefore superseded: it is not persistent acceptance
evidence. Preserve both reports. The DDR register-replication improvement
does survive reopening. Evaluate `AggressiveExplore` from this new replicated
checkpoint in `register-preserve-v1`, with every original gate retained and
an independent reopened physical audit required before programming.

`register-preserve-v1` reaches nonnegative whole-device setup (reported
0.000 ns), hold +0.015 ns and zero negative setup/hold slack during physical
optimization. Its acceptance remains provisional until bitstream generation
and the independent reopened audit finish. The new `pblaze3-ready-audit.mbtx`
extends the existing clock/reset/CDC/source audit with full-route and global
setup/hold checks after opening `accepted.dcp`; the result collector requires
that receipt for this new campaign. No STA exceptions or clock periods are
relaxed.

The bitstream completes with zero errors and zero critical warnings. The
independent `physical-v1` audit reopens `accepted.dcp` and confirms setup
0.000 ns, hold +0.015 ns, complete routing, fixed 120/300/200/250 MHz clocks,
the parallel FDRE's identical state/input semantics, and the original
reset/CDC gates. This supersedes the provisional status above. Physical
optimization changed two nets, added/removed no cells, and left 129209 LUTs,
175697 flip-flops, 132 DSPs and 392.5 BRAM36 equivalents. The margin is small;
acceptance is at the existing fixed-clock timing constraints, not a higher
frequency claim. Full physical Qwen/logit qualification follows separately.

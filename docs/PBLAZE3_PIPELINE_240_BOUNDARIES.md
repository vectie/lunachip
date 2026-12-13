# PBlaze3 240 MHz: controller boundary history

Historical evidence, 2026-11-22. See [the current implementation record](PBLAZE3_PIPELINE_240.md) for current status and qualification.

## Host configuration admission

The board-v6 placed report exposes a remaining configuration path: core
state `lc_n51[4]` to argmax seen-count `lc_n936[16]` reset, WNS -3.987 ns,
21 logic levels, 7.850 ns data delay (6.688 ns estimated routing). This is
a fully placed estimate, not completed routing. It motivates the next
opt-in `pipeline_host_admission` boundary in `digital-v8` / `board-v7`:
capture write permission before
executing the stable AXI-Lite command on the following edge. Both rejected
and accepted writes retire once; response stalls cannot replay commands,
and reset cancels pending admission. This adds one host-configuration edge
and leaves matrix issue, arithmetic recurrence and DDR request/response
ordering unchanged. Its core and DDR-bridge RTL compare byte-for-byte with
board-v6. All 23 native controller tests pass, including split AW/W payload
ownership, B-channel stalls, exactly-once execution, busy rejection retained
after the core becomes idle, invalid configuration and reset cancellation.
The first targeted compile found a test harness constructor missing its new
latency field; the corrected constructor and separate successful log are
retained. Full-system replay passes exact matrix outputs, reduction II=4,
E141 byte counts, SWG1, reset/fault handling and complete argmax drainage.
The physical acceptance remains outstanding.

Board-v7's fully placed diagnostic reports -3.610 ns setup slack from the
bridge response counter through LAST/protocol validation and core health to
a core RAM enable. Data delay is 7.293 ns: 0.975 ns logic and 6.318 ns estimated
routing (86.631%). Its placed checkpoint SHA256 is
`af376630926bd955aa0d8c8b7323ef639e7db4cf01051a5627bc059b6bf67a7f`.
The 16 module-boundary reports also expose loader-control, core-internal and
matrix FIFO paths; this diagnosis is not a routed acceptance or Fmax.

Board-v8 adds an opt-in registered **core return boundary**.
All DDR response lanes, VALID, LAST, fault and the matching memory-health
decision cross the same register edge. The core has no return backpressure,
so this adds one edge of latency while retaining one returned beat per edge.
In particular, registering health alone would pair a malformed packet with
the preceding healthy decision; registering the entire return bundle avoids
that error. Request admission and controller protocol rejection remain
immediate. Program-loader response serialization is unchanged. Reset clears
both health and valid, and errors still block controller-side new DDR
requests and successful completion. Arithmetic and accumulation scheduling
are unchanged. This change is under validation and has no board result yet.

The board-v7 controller-to-controller path (-3.187 ns) and core-to-controller
path (-3.485 ns) terminate at AXI read data, not the resident-loader index.
The emitted RTL maps `lc_n34` to `s_axi_rdata` and `lc_n38` to the captured
AR address. The next revision therefore separates CSR address decode, groups
of eight selected values, and the final AXI response register. Decode is
one-hot with unique-address assertions and balanced OR trees. All dynamic
CSR values sample on one common edge. R-channel stalls hold the existing
AXI response, each address is admitted once, unknown/misaligned addresses
retain SLVERR, and reset cancels both pending stages. CSR reads gain two
edges; local program/scratch RAM reads and compute issue remain unchanged.

Board-v8's unplaced module-boundary diagnostic (not a physical acceptance)
shows an 18-level core descriptor -> malformed-request check -> READY ->
core-state path with 7.104 ns estimated data delay. Its controller-to-bridge
path has 22 levels and 7.356 ns, through owner selection, request geometry
and address arithmetic. The next source revision adds a one-entry captured
core request, validating its stable fields before assigning the DDR owner.
READY means queue admission; it does not authorize a DDR transaction. The
queue is admitted only with no current DDR owner, preserving the existing
single-outstanding contract. Queued work holds DONE and new-job admission.
Invalid requests poison the controller before external VALID can assert.

Outgoing address/data/write/line/burst/wide fields then cross one further
register edge before request VALID is exposed. The original immediate health
and protocol gates remain on external VALID, including while the bridge
stalls. Fields remain stable until acceptance. Reset cancels queued and
prepared requests. The bridge and core arithmetic RTL remain unchanged;
this adds two setup edges to a core request. The resident loader skips core
capture and gains only the outgoing preparation edge. Accumulation and
returned-beat issue intervals are unchanged. Targeted and whole-system tests must cover request
backpressure, malformed descriptors, unsolicited replies and reset before
this revision may enter physical qualification.

## Segment statistics boundary

Board-v11's fully placed worst path is -3.286 ns from the core reset source
through bridge fault/protocol validation and segment-end detection to the
64-bit aggregate core-cycle counter. Data delay is 6.771 ns: 0.567 ns logic
and 6.204 ns estimated routing (91.626%). This is a placed estimate, not a
routed acceptance. The checkpoint hashes to
`c71f7489c971f40a17e51c9737ec28437b77907e2c5efc2078ea367c6400cc96`;
the setup report hashes to
`b7e2ddcbad51503f6e32044a98d7e86b029bfc2d294ba14616a25695e4a365e2`.

The next opt-in candidate captures clear/end-segment
events and all corresponding cycle/instruction/product/DDR/loader deltas on
the same edge, then accumulate them on the following edge. Preserve one
event per edge. Pending statistics hold final DONE and new host admission;
the start-to-DONE counter must include this drain edge. Intermediate segment
loading can proceed concurrently. Reset cancels pending updates.

The 64-bit aggregate uses parallel lower/upper carry selection, preserving
modulo-2^64 addition while avoiding a serial 64-bit carry chain. The arithmetic
MAC and ordered FP32 accumulator are unchanged. Native checks cover counter
overflow, continuous events, clear/reset, immediate DONE and the full two-segment
chain with exact accumulated counters. The elapsed counter includes the final
statistics drain edge, while intermediate segment loading overlaps it.

Pinned Verilator 5.050 independently replays 2003 edges and 8012 observations
from the native fixture against UInt64/UInt32 reference arithmetic. Its receipt
is `b09278ae21388131e7ed2cdc15e451c26b661a15421ac7c34e4f62aa82961c83`
(`stats-replay-v1/inputs.sha256`). The 64-bit carry-select helper matches
ordinary addition for all 128 input bits under pinned Yosys SAT, with a
nonconstant negative control; receipt
`06cd13d32e828405c23c5547af00a6bd911811bf30a54a1685c68cfc3be0d8e5`.
These gates do not establish whole-design timing. The new programming gate
requires both proofs and the complete controller regression.

## Request authorization factoring

Board-v13 completed placement with worst setup slack **-2.411 ns**, compared
with board-v11's -3.286 ns at the same stage. It contains both request
authorization factoring and segment-statistics capture; the 0.875 ns change
is not an isolated attribution to either edit. The new worst path is prepared
request header `control_i/lc_n861_reg[23]` through extent validation into
`bridge_i/lc_n809_reg[29]`: 26 logic levels, including 17 CARRY4, and 6.589 ns
data delay (2.311 ns logic, 4.278 ns estimated routing). This remains a
placement estimate and fails the 240 MHz target at that stage.

Placed checkpoint SHA-256:
`36171668c607baee98ef75600ef5e82735264ce713bb3e8a11d05573d28be360`;
setup report:
`108423d0fa67f525ae7579a4cb673dffc583b5e5b4ad55e52178b0f86e4b2e42`.
Full routing and frozen-source regression continue. No physical Qwen result
is implied. The generic request extent still serializes stride multiplication,
base addition and inclusive-tail addition; any subsequent rewrite must preserve
all request legality checks and prove the complete input predicate equivalent.

The read-only 16-boundary diagnosis (`paths-placed-v13/boundaries.tsv`) also
shows independent constraints. Core BRAM bank 1 to bridge payload register
`lc_n403[2]` has **zero LUT levels**, yet 6.190 ns data delay (1.800 ns
primitive/logic delay and 4.390 ns estimated routing). Core BRAM bank 27 to
read-rotation register `lc_n3525[1]` has two LUT levels and 5.964 ns delay.
Controller-to-core pointer validation is -2.263 ns with 14 levels. Internal
matrix timing is -0.060 ns at this placed stage. These observations require
checking storage output registration and physical locality alongside arithmetic
depth; they do not establish routed limits. No additional BRAM-latency or
clock-domain change is included in board-v13.

The placed board-v10 bridge-to-bridge path leaves the bridge: its response
LAST computation passes through controller protocol rejection and returns
to bridge request acceptance. Before an unissued request can be authorized,
any returned beat is already unsolicited, regardless of LAST. Under the
existing `!vacant && !issued && healthy` request predicate, the bad-response
term therefore reduces to `wire_valid`, and a loader response fault cannot
participate because it requires `issued`.

Board-v12 factors this request-specific predicate without registering or delaying fault
rejection. Preserve poison, malformed descriptors, chain failure, loader
timeout/state and immediate health rejection. The helper matches the original
expression for all 16,384 Boolean combinations, including inconsistent owner
states and simultaneous faults. All 31 controller tests pass. This is a
combinational change with no additional request or arithmetic latency. It is
not part of board-v11; whole-design route-v11 remains active as a separate
physical comparison. The board-v12 programming gate requires the new
`PIPE240_REQUEST_AUTHORIZATION_ALL14_PASS` receipt.

The full suite started for board-v11 (`native-all-v9-release.log`) overlaps
the later controller rebuild. Retain its result as overlapping regression
evidence, not an independently frozen final-source validation receipt. The
new controller is checked separately with its exhaustive test; final-source
phase validation remains required.

That overlapping run completed with 1451/1451 passing; log SHA-256
`0f0d51206cf71d2637825001eec313b2c435416651b86f735be4359e6d4932e5`.
The final-source `native-all-v10-release.log` started after it completed,
with functional source frozen at board-v13.

That frozen run completed with 1455/1455 passing, SHA-256
`5aabf739a2a912757e5f669668a187b715e5063690e9e03721b48cbfeb4d31b4`.
Only after its completion was the next iteration copied into the active
source tree. The compiler cache and test executables were not rebuilt during
this final-source regression.


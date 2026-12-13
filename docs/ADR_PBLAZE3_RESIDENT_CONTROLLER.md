# ADR: PBlaze3 resident loader and controller composition

The 40 MHz PBlaze3 controller generator in `targets/pblaze3_layer/controller.mbt`
exceeds 800 lines. It binds one shared DDR owner, the AXI-Lite CSR map,
program staging, error handling, chain scheduling and counter snapshots. Retain
the established construction order during this board comparison: signal order
is part of the emitted design identity, and historical opt-in profiles must be
reproducible. This exception is limited to the composition function.

Keep the lane serializer and its counters in `program_burst.mbt`, the staging
state machine in `resident.mbt` and segment sequencing in `chain.mbt`. No
second instruction store is required for the burst mode. A future double-buffer
experiment needs a separate core memory design and an explicit arbitration
policy. It must not overwrite the bank supplying the active instruction.

The 2026-11-19 100 MHz MIG profiling change follows the same exception.
The observer and its counters live in `mig_monitor.mbt`. The controller only
publishes the existing ownership predicate through one source-domain register.
Append that register after the existing graph construction. The physical repair
checks that all 1,976 previous nodes remain identical and only the observation
output changes driver. This keeps the measured datapath's identity reviewable
without extending the composition function with a second profiling subsystem.

The 2026-11-22 opt-in 240 MHz reconstruction retains this composition-only
exception. Committed-store capture lives in `commit_pipeline.mbt` and the
candidate preparation/feedback stages in `argmax.mbt`. The controller binds
their pending state to admission/DONE and registers core command packets;
`chain.mbt` follows the actual delayed START. Keep these changes opt-in so the
accepted 120 MHz profile remains available. Timing and functional evidence
for the experimental profile are recorded in `PBLAZE3_PIPELINE_240.md`.

The subsequent host-configuration boundary lives in `host_admission.mbt`.
It captures write permission while the existing AXI-Lite adapter owns the
AW/W payload, then executes and responds on the next edge. The composition
function only binds that pending state, permission and completion signal.

The core-return boundary is a local output-binding helper in the composition
function. It registers data, VALID/LAST/fault and health on one matching edge;
it neither owns a second response protocol nor changes the program serializer.

CSR decode and grouped read-data sampling live in `csr_pipeline.mbt`. The
controller only chooses that opt-in reply or the original combinational map;
`axi.mbt` retains bus ownership, backpressure and response registers.

The one-entry core request capture lives in `request_pipeline.mbt`. The
controller keeps its existing single DDR owner and immediate external fault
gate, binding queue admission and outgoing field preparation locally.

Segment-statistics capture and carry selection live in `chain_statistics.mbt`.
The controller allocates its pending bit before admission and includes it in
the existing drain predicate. `chain.mbt` captures deltas and includes the
drain edge in elapsed time. Counter arithmetic does not belong in the
controller composition function.

2026-12-02: the optional single-pass STORE composition binds first-fill,
successful-response and abort events to `store_observer.mbt`. That helper owns
the transaction/checkpoint boundary; `argmax.mbt` retains ordered comparison
and rollback of observer data. The controller adds the pending transaction to
its existing admission/DONE predicate. No new DDR writer lives here.

2026-12-10: the optional DUV1 composition adds a second instance of the same
ordered argmax helper and binds both observers to STORE begin/commit/abort.
Its three configuration/result CSRs and pending-drain predicate remain in the
composition function; comparison arithmetic and rollback remain in the helper.
This continues the existing large-file exception rather than introducing a
second DDR writer or model-serving policy. The two-context issue schedule,
scratch selection and host greedy-publication frontier belong to their own
LunaChip hardware and LunaFlux adapter modules. Qualification and limitations
are recorded in `PBLAZE3_SPECULATIVE_INTEGRATION.md`.

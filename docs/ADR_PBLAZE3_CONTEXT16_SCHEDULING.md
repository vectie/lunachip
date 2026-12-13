# ADR: preserve the coupled overlap state transition during E142 qualification

Date: 2026-11-29. Status: accepted for the experimental E142 implementation.

The existing `designs/qwen_layer/overlap.mbt` combines loader ownership,
double-buffer switching, ordered issue and writeback into one hardware
transition function. E142 changes physical row counting, logical row counting
and K-stripe size together. Reordering or splitting its signal construction
during qualification would add an unrelated change to the canonical emitted
graph and make comparison with the accepted E141 design harder.

Retain that function in its existing file, with an explicit exception to the
800-line limit for this experiment. Layout encoding and clock-bridge metadata
transformation live in separate focused files. New verification automation
and tests are also separate. The exception does not permit additional
unrelated functionality in the overlap scheduler.

After E142 qualification, a separate refactor may extract descriptor geometry
and loader transition helpers. It must preserve emitted behavior and pass the
same deterministic simulation, full RTL replay and physical gates. No
numerical, resource or performance benefit is inferred from this exception.

2026-11-29 follow-up: the early bank-reuse experiment retains the coupled
transition sites in `overlap.mbt` and puts its private fetch cursor and bank
ownership in `stripe_prefetch.mbt`. The existing file remains above 800 lines
under this exception. The opt-in branch does not change the legacy transition
order; separate native ownership and full emitted-system replay must validate
the new branch before any physical acceptance.

The pre-existing `cmd/pblaze3/main.mbt` also exceeds 800 lines. This experiment
permits only the new export-option plumbing and its job metadata in that file,
so that the disabled option retains the exact accepted export inventory.
Splitting the existing profile parser/exporter is a separate refactor with
the same default-export identity requirement; this exception does not cover
unrelated CLI additions.

2026-12-01 follow-up: optional four-row retirement keeps its write cursor,
last-row decision and group transition at their existing sites in
`overlap.mbt`. The selector and bank-write ownership are separated into
`row_write.mbt`. This narrow extension retains the same context ordering,
accumulation and loader ownership; canonical and emitted tests cover aligned
groups, unaligned scalar fallback, reset and health-loss cancellation. The
legacy narrow-row fix must not elaborate a four-row constant when disabled.
See `PBLAZE3_ROW_WRITE4.md` for source identities and qualification results.

2026-12-02 E144 follow-up: retain the existing start/issue/release transition
sites while adding optional 64-column readiness inside a 256-column bank.
The packet-coordinate decoder, readiness selection and write-commit
publication live in `subtile_ready.mbt`; this exception covers only their
coupled transition call sites in `overlap.mbt`. It does not authorize changing
arithmetic, retirement order or bank release. The disabled branch must keep
E143 canonical IR and RTL byte-identical. Separate canonical ownership/reset
tests, independent emitted/vendor replay and full physical gates qualify the
new branch. See `PBLAZE3_SUBTILE_READY.md`.

2026-12-09 DPF1 follow-up: the bounded adjacent-descriptor prefetch experiment
retains the coupled loader/fill/decode transition sites. New hint admission,
tag ownership and adoption logic live in `descriptor_prefetch.mbt`; the large
overlap/export files only receive opt-in call sites and option plumbing.
No arithmetic pipeline is changed. The disabled canonical graph must remain
exactly the accepted metadata-prefetch design. See
`PBLAZE3_DESCRIPTOR_PREFETCH.md` for the strict adjacent-target contract and
required validation; this extension does not waive any physical gate.

2026-12-11 DUV1 follow-up: retain the coupled issue, retirement and final-write
transition sites while pairing two scratch contexts with one weight stream.
The context/address helper and mixed single/paired fast-clock issuer live in
`dual_vector_context.mbt` and `paired_vector_issue.mbt`. The large overlap
function contains only their issue/row-boundary integration and the measured
timing fixes: registered command credit and precomputed final write index.
These registers must not change FP32 column order, the 18-edge accumulator
feedback schedule, or maximum issue throughput. Separate sustained-credit
tests, real XPM replay, full native regression and complete physical gates
qualify this extension; a routed failure is not permission to program the
board. See `PBLAZE3_SPECULATIVE_INTEGRATION.md`.

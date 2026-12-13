# LunaFlux / PBlaze3 integration

The 2026-12-06 paired E13 hardware and coalesced LunaFlux programs are qualified
on `.191` at 150/300/200 MHz: **10.131311682 tokens/s** in six resident four-output
`Hello` trials, with 24 complete logits vectors byte-identical. The fresh E144
baseline is 9.673492974 tokens/s. Its explicit capability, layout, physical timing
and precise measurement scope are recorded in
[the weight-supply record](PBLAZE3_WEIGHT_SUPPLY.md).

2026-12-02 campaign status: the opt-in E144 four-word-fetch profile is qualified
for complete short-prompt Qwen3-0.6B PCIe execution at 9.674498858 tokens/s,
with 24 full logits vectors byte-identical. See
[the measured record](PBLAZE3_PROGRAM_FETCH4.md). The fresh same-client E144
baseline is 9.440793268 tokens/s; its earlier historical result is 9.451028764.
The original 2026-10-29 interface and later versioned extensions follow.
The board's 2 GiB DDR aperture passed the
complete two-pattern physical test in `PBLAZE3_MEMTEST.md`.

LunaChip publishes a serialized device contract and the existing 16-word
Qwen layer ISA. LunaFlux owns the adapter, model tensor binding, memory/KV
placement, token scheduling, tokenizer and sampling. Neither project imports
the other's packages. The integration fixture crosses the boundary as JSON
and little-endian words. Simulator evidence does not promote a device backend
to production or establish full-model numerical agreement.

The first deployment target is Qwen3-0.6B, 28 layers, batch one, at most 2048
total prompt plus generated tokens. Matrix weights remain row-major BF16;
activations and KV are FP32. Small normalization weights may have FP32 copies.
The tied embedding/output matrix has one BF16 allocation. This is a separate
numerical profile from LunaFlux's BF16-activation/BF16-KV CUDA plan. Matrix
products and ordered sums round separately; reciprocal, rsqrt and exp use the
reference core's explicitly approximate algorithms. No FMA or BF16 round-back
equivalence is implied.

The exported contract identifies control ABI 1.1, 2 GiB DDR, 32768 FP32 scratch
words, 2048 descriptors per launch and the numerical profile. Each descriptor
contains 16 little-endian UInt32 words:

`opcode dst a b n k bs br ddr immediate flags reserved11..15`

Existing opcode meanings and decoder limits remain authoritative in
`designs/qwen_layer/decode.mbt` and `cmd/prx100_layer/program.mbt`. Opcode 0 is
HALT; 1 copy; 2 add; 3 multiply; 4 external BF16 GEMV; 5 scratch GEMV;
6 sum; 7 sum of squares; 8 maximum; 9 reciprocal; 10 rsqrt; 11 exp;
12 negative absolute value; 13 stable SiLU selection/product; 14 FP32 DDR load;
15 FP32 DDR store. Reserved words are zero. Maximum vector and reduction
dimensions are 4096. External GEMV K is a multiple of 64 and base alignment
is 128 bytes. Byte range arithmetic must not wrap at 2 GiB.

The optional `SWG1` extension (physically qualified on `fused-pcie-retime-v1`
on 2026-11-20) publishes `0x53574731` at CSR `0x2a4`. Only after verifying it may an
adapter submit opcode 13 / flags 1 for the separately rounded stable SwiGLU
pipeline; flags 0 retains the original numerator operation. The exact
[operation and alias contract](PBLAZE3_FUSED_INFERENCE.md) is versioned with
the generator. Absence of the capability requires the existing seven-instruction
lowering. BF16 model weights and FP32 activation semantics are unchanged.
The LunaFlux adapter enables this lowering with `PBLAZE3_FUSED_SWIGLU=1`;
capability validation precedes program installation. The recorded Qwen3-0.6B
campaign checks 72 complete logit vectors byte for byte against the original
physical reference, including legacy controls and separate MIG diagnostics.
It measures 6.908143 tokens/s for the fused path at 120/300/200 MHz; this is
the documented four-position workload, not a claim for arbitrary contexts.

The [2026-11-21 ordered-feedback qualification](PBLAZE3_READY_CLOSURE.md)
reuses that same LunaFlux program and ABI with the two-cycle hardware scalar
feedback profile. It measures 7.202448 tokens/s and 16252304.458 FPGA cycles
per output, versus a fresh paired 6.922703 / 16828535.917 baseline. All 72
complete original-logit comparisons pass, with zero timed weight upload.
BF16 tensor bytes, FP32 rounding/order and capability checks are unchanged.

Each submitted program ends in HALT, leaving at most 2047 non-HALT operations.
Scratch survives consecutive launches. Host ownership excludes concurrent
scratch/program writes and DDR writes to live operands. A launch is complete
only for the expected accepted-START sequence, matching program length, healthy
DONE and no error; stale DONE cannot satisfy a new launch. Timeout or uncertain
submission poisons the owner until coordinated reset, rather than retrying START.

Implementation milestones:

1. Publish and strictly consume the contract; reject incompatible numerical
   profiles. Place all 310 source tensors and per-layer FP32 KV without aliasing.
2. Lower a deliberately bounded LunaTile FP32 subset to actual descriptors,
   preserving copy and operation order. Run its exported fixture through the
   existing LunaWave core/controller/AXI bench, including high DDR addresses.
3. Prepare full Qwen operation lowering: embedding BF16 expansion, per-head
   Q/K normalization, RoPE, streaming long-context attention, 28-layer recurrence,
   tiled output head and sampling. The current 4-token layer fixture cannot be
   enlarged by just increasing its context constant: its KV lives in scratch.
4. Validate full logits/tokens against an independent reference, then real
   board execution. PCIe, sustained throughput and serving remain separate gates.

The memory plan and bounded tile adapter are preparation milestones, not a
claim that item 3 or 4 is complete. All numerical, transport and hardware
limitations must remain visible in the LunaFlux adapter documentation.

## Software preparation result

The LunaFlux-owned packages are `device/lunachip`, `compiler/lunachip_tile`,
`model/qwen3_lunachip` and `integration/lunachip_qwen`. `cmd/pblaze3 contract`
publishes the device contract. UInt64 quantities in JSON use decimal strings;
UInt32 instruction words use JSON numbers. This distinction is exercised by
the cross-repository fixture rather than assumed by two independent unit tests.

The actual LunaFlux compiler output passed the existing LunaWave digital
composition on 2026-10-29: six descriptors; 1050 edges; eight AXI read beats;
four AXI write beats; four bit-exact FP32 values and two intact neighboring
words. DDR operands include the last 16 bytes of the 2 GiB aperture and an
output offset within an AXI beat. This is copy/add/multiply integration, not
Qwen inference. Full-model operation lowering and physical accelerator execution
remain open. The board currently contains the completed DDR BIST image; this
software work does not reprogram it.

The exact exported RTL/stimulus also passes strict lint and replay under
pinned Verilator 5.050; all 1050 clock-edge output rows match LunaWave byte for
byte. Canonical IR, emitted RTL, input/output traces and tool receipts are
retained. There is no RTL semantic change or new formal-property claim.

Evidence: `artifacts/lunaflux-pblaze3-adapter-20261029-a1`. The memory placement
uses the existing Qwen config and reserves 64 MiB each for workspace and spare
capacity, leaving 334.875 MiB beyond weights, normalization copies and FP32 KV.
LunaFlux's `docs/LUNACHIP_BACKEND.md` contains entry points and the remaining gates.

## Explicit BF16 GEMV integration

The 2026-10-29 follow-up adds a LunaFlux-owned `OrderedBf16Gemv` compiler
operation and Qwen row-tile preparation using the existing layout. It consumes
LunaTile views but does not reinterpret generic MMA: this target uses BF16
weights, FP32 activations, separate RNE products and increasing-K FP32 sums
from +0. The hardware remains the existing opcode-4 row-major path. There is
no native BF16 arithmetic core or new RTL semantics in this change.

The external adapter fixture now admits opcode 4 and a bounded longer wait for
matrix completion. Its two cases exercise the parallel 16×128 and scalar 3×64
paths with BF16 subnormals, infinities/NaNs, ordered cancellation and values
that distinguish FMA or BF16 activation rounding from the declared arithmetic.
Inputs reach the end of the 2 GiB DDR aperture; output begins within an AXI beat.
This software campaign does not reprogram the board or qualify PCIe inference.
Follow-up evidence: `artifacts/lunaflux-pblaze3-bf16-20261029-a1`.

This follow-up passed LunaWave and pinned Verilator 5.050: seven descriptors,
6779 edges, 472 AXI reads, 19 writes, all 19 FP32 results exact, and four intact
neighboring words. Every RTL output row matches LunaWave byte-for-byte.
The targeted cross-repository tests total 59. LunaFlux's focused implementation
review also fixed a generic CUDA `Maximum` reduction identity from `-FLT_MAX`
to `-INFINITY`, with a failing-before/passing-after source regression. That
CUDA correction has no new physical GPU qualification.

## Resident program chains on the 64-lane image

The `export-inference-64-chain` target adds token-level dispatch to the 40 MHz
inference image. Probe BAR offset `0x9c` for `0x43484e31` before selecting it.
Offsets below use the same AXI-Lite control base as the resident loader.

1. Place HALT-terminated segments consecutively in DDR. A descriptor occupies
   64 bytes. Each non-final segment contains 2,048 descriptors including HALT.
   The final segment contains 1–2,048. Keep each segment's scratch and KV
   operands valid through its successor.
2. Write the nonzero, 64-byte-aligned DDR address to `0x3c` and the total
   descriptor count (1–65,535, including every HALT) to `0x98`. The entire
   span must end at or below the exclusive 2 GiB boundary.
3. Write **2 once** to START at `0x10`. This advances the host sequence at
   `0x38` once. The scheduler stages, launches, and waits for each segment.
   It advances the DDR base by 131,072 bytes after each non-final HALT.
   Configuration remains locked until completion or fault.
4. Read the 16-word block at `0x200` with non-modifiable AXI attributes.
   The words are sequence, status, error, total descriptors, last PC, last
   state, last opcode, core cycles low/high, retired instructions, products,
   logical DDR words, loader cycles, sequence, completed segments, and
   START-to-DONE cycles. The sum of core and loader cycles plus one boundary
   edge per segment equals START-to-DONE for this workload. All counters
   except core cycles are 32-bit. Read results under exclusive ownership and
   check the surrounding sequence, healthy DONE, count and completed segments.
   A transport timeout or fault invalidates the launch owner.

START value 1 and the 14-word segment snapshot retain their existing semantics.

### Burst instruction staging (PBR1)

On the opt-in `export-inference-64-program-bursts` image, controller offset
0x240 reads 0x50425231. At idle, write 0 (default) to 0x244 for burst staging,
or 1 for the earlier scalar loader; other values or busy writes fail. CHN1
token launches and the program layout are unchanged. Check both capabilities
before benchmarking. Read/write these device registers with non-modifiable
AXI attributes. The loader does not accept a new segment before the active core
returns to idle.

Offsets 0x248, 0x24c and 0x250 count accepted scalar, 128-byte single-beat and
8-KiB grouped requests. Each group is sixteen 512-byte AXI INCRs of four beats
on the 1024-bit compute side. Offsets 0x254 and 0x258 count committed 32-bit
program words and accepted response packets, respectively. All five are
cumulative modulo 2^32; sample deltas outside the timer. Read the group and
beat counts separately: a held 128-byte beat writes 32 program words before
it is released. The response-state cycle counter includes this serialization.
Scalar edge reads can fetch a whole aligned bus beat but only stage the
requested word into RAM. Program layout and output precision are unchanged.

### Streaming unary operations and DDR residency (SFU1)

The `export-inference-64-stream-unary` target advertises `0x53465531` at offset `0x260`. The idle mode register at `0x264` selects streaming (0, reset default) or four-context execution (1). Opcodes 9 and 11 stream at lengths of at least 64 elements when the source and destination are identical or disjoint. Each element uses the existing ordered FP32 microprogram. A domain fault commits only the valid prefix. Partial overlaps follow scalar descriptor order. The host can select either schedule on the same image. PBR1 and CHN1 remain active.

Read 13 cumulative 32-bit counters at offsets `0x268` through `0x298` with non-modifiable AXI attributes. The first eleven count core states 4, 16, 5, 6, 7, 8, 17, 29, 30, 31 and 19 in that order. Their sum recovers the PFR1 `other` bucket for a completed inference. The last two count opcode 14 in the DDR request and response states. Subtract these from total scalar request and response counts to obtain the corresponding store cycles. Take deltas modulo 2³² around the trial.

Offset `0x29c` is an idle read/write residency latch. Configuration, core-controller reset and loss of DDR health clear it. The LunaFlux adapter reserves 64 bytes at DDR address `0x7fff0000` in the free tail of its diagnostic layout. The first 32 bytes hold a SHA-256 identity for the checkpoint payload, transfer layout and expanded-norm representation. The next 32 bytes identify the program layout and bytes. A new process checks the latch and both digests before reuse. A weight miss clears the latch and both records before uploading. A program-only miss invalidates the program digest before any writes to its range. The client publishes the digests after the corresponding transfers finish and checks the latch again. An external DDR writer must clear the latch before touching a protected region. Exclusive access is required across preparation and inference.


### Resident BF16 embedding lookup

The optional `export-inference-64-bf16-load` image exposes the read-only signature `0x42463136` at offset `0x2a0`. Read it with non-modifiable AXI attributes before selecting LOAD opcode 14 with descriptor word 10 set to 1. Descriptor word 8 then points to a four-byte aligned slot holding a little-endian DDR byte address. The element count must be a positive multiple of 64 within the destination scratch range. The device fetches the slot, checks 128-byte alignment and checks the entire `2 × count` span against the 2 GiB aperture before issuing a tensor read. Each 128-byte response contains 64 BF16 elements in ascending address order. Each scratch word is the raw BF16 payload shifted left by 16 bits. LOAD with flag zero retains its existing FP32 behavior.

LunaFlux selects this descriptor for the first layer with `PBLAZE3_BF16_INPUT=1`. For each input token it writes the tied embedding table address plus `2048 × token_id` to the slot. The checked JTAG command `E` verifies that four-byte write and the chain configuration before START. The original weight layout and checkpoint identity apply to both programs. Changing the descriptor changes the resident program digest.

With `PBLAZE3_TOKEN_QUEUE=1`, `PBLAZE3_BF16_INPUT=1` and `PBLAZE3_GREEDY_QUEUE=1`, the matching JTAG bridge accepts `G` with the same arguments as `E`. It returns the 64-byte chain completion and a four-byte little-endian greedy token. The bridge reads the device argmax and a trailing generation guard with the snapshot, checks successful completion for the expected generation, and rejects stale or out-of-vocabulary token values. The client validates the returned token before scheduling its next position. Each timed token uses one bridge command and one FPGA START. [Physical transcript](../artifacts/pblaze3-bf16-clock-target-20261115-a1/embed60-greedy/transport/transport.tsv) · [Full-logit validation](../artifacts/pblaze3-bf16-clock-target-20261115-a1/embed60-greedy/logits.sha256)

## Experimental exact E141 matrix storage

The optional `lossless_e14` profile is specified in
[PBLAZE3_MATRIX_E14.md](PBLAZE3_MATRIX_E14.md). It preserves the existing
BF16/ordered FP32 arithmetic while changing matrix storage and physical AXI
payload. LunaFlux must check capability `E141` at `0x2a8`, admit every source
word, include the encoding in model residency identity, and select opcode 4
flag 2. It must not combine this profile with raw indirect embedding reads.
This profile is experimental until its board qualification is recorded; it
does not change the default raw-BF16 device contract.

## Experimental pipelined completion (AGP1)

The experimental 240 MHz profile may register the complete core DDR return
bundle: all payload lanes, VALID/LAST/fault and the corresponding health
decision arrive together one core edge later, with a one-beat-per-edge issue
interval. Controller request admission and error rejection remain immediate;
the return latency is included in the reported FPGA cycles. This introduces
no LunaFlux numerical or weight-format change.

The experimental staged CSR reader adds two edges between address ownership
and RVALID. Dynamic values sample on a common edge, and RDATA/RRESP stay
stable until RREADY. Address aliases, SLVERR and sequence-bracket semantics
are unchanged; local program/scratch reads still await the actual RAM reply.

The experimental memory-request boundary captures one core descriptor and
prepares outgoing bridge fields on a separate edge. It preserves one
outstanding DDR owner, blocks external requests on protocol/transport faults,
and includes pending admission in completion. Its two added request setup
edges are included in measured cycles; it does not change the numerical
contract or permit extra outstanding core requests.

The `fused-swiglu-e14-pipe240` export additionally advertises read-only
`0x41475031` at `0x2ac`. Bit 0 at read-only `0x2b0` reports pending completion
observations: committed stores and, when enabled, segment statistics. The store
observer accepts one candidate per edge,
with two additional edges before its argmax update becomes visible. It
preserves original FP32 ordering, first-maximum ties and invalid-input checks.
Ordinary DONE, resident-chain advancement and new-job admission include
drainage. Existing host completion/generation checks remain required; hosts
must not infer completion merely from the core's internal sticky DONE.

The descriptor format, E141 model/program residency identities and numerical
profile remain unchanged. Registered descriptor validation adds one edge
per non-HALT instruction; descriptor-only weight geometry is prepared during
the existing fetch tail. The ordered scalar accumulator uses four edges per
dependent term, targeting the same term rate at 240 MHz as two edges at
120 MHz. Full workload throughput and exact numerical checks are mandatory.

The current experimental export separates FP32 multiply underflow adjustment
from lookahead RNE packing with one register edge. Product latency is six
edges, still accepting one independent operand pair per edge. Ordered
reduction retirement is ten edges, with the same four-edge dependent issue
interval. Sign, exceptions, SUM bypass, vector destinations and nonlinear
dependencies are delayed together. Shared nonlinear contexts use seven-edge
spacing. Arithmetic order, separate product rounding and gradual underflow
remain unchanged; no host instruction or model-format change is required.

This experimental export also registers core program/scratch commands and
START with their matching addresses, data and program count. Local reads
wait for the actual core response; a queued launch holds DONE and new-job
admission. Resident-chain completion arms on the delayed launch, preserving
the generation contract across a preceding sticky DONE. This adds one
edge per segment and does not change dependent accumulation or matrix issue
intervals. It requires no change to the LunaFlux completion protocol.

The current experimental matrix read path captures the selected BF16 value
beside each bank before rotation, then registers the partially rotated values.
Issue tags and activation travel with the same three-edge read path, two
edges beyond the original synchronous read. Issue interval remains one;
the ingress FIFO's reserved capacity includes all in-flight packets. The
logits fill valid/index/word triplet also gains one edge as a complete packet,
with interval one and no change to committed-store observation. Request
queue setup must leave the final fill word settled before bridge acceptance.

The opt-in compact DDR extent uses carry-save arithmetic with identical
36-bit modular results and identical full request legality. It introduces
no protocol edge or format change. The emitted bridge requires its own
formal and independent replay evidence before qualification. Argmax clear
still cancels pending candidates and public progress; a private best/index
write on that edge cannot publish a result and is overwritten by the next
stream's first candidate.

The optional segment-statistics boundary captures clear/end events and all
associated deltas together, then updates aggregate counters on the next edge.
It accepts one event per edge; clear has priority and reset cancels pending
updates. Final DONE and new job admission wait for the statistics update.
Start-to-DONE counter `0x23c` includes this last drain edge, while intermediate
segment loading can overlap it. Existing counter addresses, widths and modulo
overflow remain unchanged. Hosts read final counters after ordinary DONE.

The experimental profile also registers host write admission. AXI-Lite
keeps the complete AW/W payload until the response; accepted and rejected
writes gain one edge before execution/response. Permission is sampled once,
response backpressure cannot replay side effects, and reset cancels pending
writes. Pending admission holds completion and local configuration access.
LunaFlux must wait for the ordinary bus response, as the PCIe adapter already
does. This is outside the matrix and dependent-accumulation issue loops.

AGP1 is a functional capability, not a frequency or physical qualification
claim. LunaFlux's clock parser already accepts `CORE_MMCM_HZ 240000000` with
its corresponding routed period, and `PCIE 240000000 4.167`, after consistency
checking. Cycle-to-time conversion must use the actual accepted image's
clock evidence. See [the 240 MHz implementation record](PBLAZE3_PIPELINE_240.md)
for current gates; no physical result for this profile is implied here.

The subsequent experimental ingress samples payload on every edge while its
valid token exclusively controls publication. Packet latency and issue interval
do not change. Speculative FP32 operand alignment likewise preserves latency,
rounding and the four-edge dependent accumulation interval. The loader's private
counter clear is delayed but its public value is masked immediately; every
observable count, including timeout behavior, must remain identical.
Indirect BF16 LOAD pointer validation gains one edge before the pointed read;
invalid pointers, reset and lost DDR health must prevent that read. This option
changes neither BF16 reconstruction nor model/program representation.

The next experimental profile advertises `pipeline_program_read=true` and
`program_fetch_extra_edges_per_descriptor=16`: an additional internal fetch
register costs one scheduler edge per descriptor word, including HALT. Public
host program read latency and all descriptor encodings remain unchanged.
Reset cancels the partial fetch; opcode and reserved-word checks must consume
the same descriptor. Dependent arithmetic and matrix issue intervals are
unchanged. `matrix_result_fifo_storage=block` moves only the wide result FIFO
to vendor BRAM, retaining its width, depth, FWFT protocol, busy and flush
ownership. Vendor replay and whole-design physical qualification are required
before either feature is a usable hardware capability.

`capture_stream_header=true` captures private address/shape and initializes
stream bookkeeping while the independent original validator decides whether
to authorize the request. It adds no transaction edge and cannot overwrite a
held AR or outstanding read, including after fault replies have drained.
`staged_matrix_row_geometry=true` registers descriptor-only last-row and group
counts during fetch. Neither option changes matrix issue/retirement intervals,
the four-edge dependent accumulation interval, E141 encoding or FP32 order.
These are experimental implementation metadata, not additional runtime commands
or qualified clock claims.

`native_multiply_synthesis=true` identifies the target-only lowering of exactly
60 unsigned 24-bit/full-48-bit products in this experimental core. It removes
zero-dominance guards only in binary synthesis, with an all-input equivalence
proof; ordinary simulation retains the original four-state expression. No
register, rounding step, sum order, descriptor or runtime command changes.
Qualification must replay the explicit `SYNTHESIS` branch and bind its RTL
identity to the physical image. The canonical IR and separately appended MAC
are unchanged. This metadata does not establish a qualified 240 MHz clock.

`parallel_product_normalization=true` and
`product_normalization_extra_edges=0` identify the experimental balanced
product-distance calculation. Without `product_sum_coarse_normalization`, the normalized full product expression,
FP32 rounding, six-edge multiplier and four-edge dependent accumulation
interval remain unchanged. Qualification requires an all-59-input-bit
product/exponent equivalence proof and complete pipeline/system replay.
These flags introduce no runtime command or new numerical mode.

The retimed profile additionally declares `prepared_multiply_significands=true`
and `product_sum_coarse_normalization=true`: the existing input edge captures
prepared DSP significands and aligned exception metadata; the existing product
merge edge captures coarse normalization before the fine shifts. The total
multiplier remains six edges, with II one; ordered dependent accumulation
remains II four. Its merge/normalization equivalence gate covers all 83 input
bits and does not substitute for full multiplier/system replay.

`retimed_multiply_exponent=true` with `multiply_exponent_sideband_edges=3`
distributes exponent selection, summation and bias subtraction across those
existing three sideband edges. Two valid bits retain the exact zero-filled
reset tail. Qualification includes induction for arbitrary exponent inputs
and reset sequences, plus the complete multiplier and system replays. It
does not change the six-edge multiplier or the ordered accumulation interval.

`matrix_result_capture_extra_edges=1` and
`matrix_result_capture_issue_interval=1` identify the matched result-word,
slot and valid capture before result RAM writes. Completion follows the
actual final write; reset and current fault/health checks cancel pending
results. Runtime code continues to use actual START-to-DONE counters and the
qualified clock; no new host command or numerical mode is introduced.

`parallel_request_bounds=true` with `request_bounds_extra_edges=0` selects
the full compact strided/prefetch profile's parallel extent comparisons.
Alignment rejection and aperture limits remain identical for every raw
request bit, including malformed headers. It changes no request handshake
or authorization latency. Qualification requires the new all-68-bit request
equivalence and exact emitted bridge proof/replay; an older bridge's receipt
cannot qualify changed RTL.

`prefetched_descriptor_route=true` with `descriptor_route_extra_edges=0`
registers descriptor-only matrix, unary, vector and reduction eligibility
during the reserved tail of serial fetch. It preserves the existing
descriptor admission latency, live cancellation, execution selection and
accumulation initiation interval. This is an internal hardware boundary;
LunaFlux emits the same program and consumes the same counters and logits.

`prefetched_descriptor_bounds=true` with
`descriptor_bounds_extra_admission_edges=0` uses the reserved-word fetch tail
to register memory-size selection, end-address arithmetic and individual
validity predicates. The final reserved-word rejection stays live. Paired
legacy/candidate admission tests cover exact aperture limits, overflow and
alignment; complete system replay remains required. It introduces no new
program format or accumulation edge.

## Qualified four-word instruction fetch (2026-12-02 campaign)

The opt-in `program_fetch4` hardware profile partitions the existing 32,768
program words into four 8,192-word banks. It retains the scalar host aperture
and latency, the core's one-edge synchronous program-read port, ReadOld
collision behavior, instruction bytes,
program-count admission and E144 data layout/capability. Internally, each
descriptor uses four three-edge fetch groups and one final settle edge before
decode: 13 fetch edges instead of 48. No cross-segment prefetch is introduced.

LunaFlux may record both schedules from actual prepared descriptors and chunk
HALTs through `PreparedProgram::descriptor_fetch_plan()`. This is startup-only
cost accounting, not runtime capability admission. The flag defaults off.
The qualified image keeps 150/300/200 MHz and passes independent reopened
setup/hold at +0.010/+0.016 ns. Six resident four-output trials measure
9.674498858 tokens/s and 15,358,462.291667 cycles/output, with zero timed
weight uploads and 24 complete logits vectors byte-identical. Descriptor
counters save exactly 347,593.75 cycles/output; total FPGA time saves
2.283159 ms against the fresh baseline. Useful matrix weight bandwidth is
92.213881% of 12.8 GB/s; wall-time useful weight bandwidth is 78.829984%.
[The fetch4 record](PBLAZE3_PROGRAM_FETCH4.md) binds the exact image and gates.
These are short-context measurements, not arbitrary-context or serving claims.

## Experimental E144 partial-stripe readiness (2026-12-02)

`subtile_weights=true` requires the contiguous E14/context16 profile and
selects descriptor flag 6, capability `0x45313434` (E144), and resident layout
`e14-context16-k256-subtile64/v1`. It is qualified at 150/300/200 MHz,
setup +0.003 ns / hold +0.015 ns, with independent reopening and reset checks.
Each logical 1 KiB slot carries 896 E14 bytes for eight rows by 64 columns.
Within a row group G, slot `(column/64)*(G/8)+row/8` contains word
`(row%8)*64+column%64`. The enclosing row-group placement is unchanged.

Four readiness bits per bank authorize issue after each 64-column segment
commits to synchronous RAM. Increasing-column arithmetic, 256-column result
retirement, 16 contexts, the last-read ownership transfer and physical bytes
are unchanged. E144 profile bank-wait counters include issue-state edges
blocked on segment readiness; these edges are excluded from matrix issue.
The handoff count remains the original state18-to-state20 event.

LunaFlux must use an E144 operator qualification fixture and a distinct
resident identity. E143 packed weights cannot be reused on this profile.
Transport RTL/IR and ordered arithmetic/CDC match E143 exactly; qualification
of changed mapping/readiness is separate. See [design and evidence](PBLAZE3_SUBTILE_READY.md).

Six resident four-output trials measure 9.451028764 tokens/s versus E143's
9.149921248, with 24 complete original-reference logits vectors byte-identical
and zero timed weight uploads. FPGA cycles fall 16,253,827.083 to
15,701,049.458; exclusive weight wait falls 28.170586 to 24.484046 ms/output.
Useful physical weight bandwidth reaches 92.247686% of MIG peak during the
matrix phase and 77.009099% over host wall time. Payload and ordered arithmetic
are unchanged. The 10 tokens/s target still requires 5.808587 ms/output;
neither these percentages nor the bank-wait counters imply total bus occupancy
or that all remaining wait can be eliminated.

## Experimental adaptive lossless transport (2026-12-06)

This candidate is **not yet physically or board qualified**. The accepted E13
baseline remains unchanged. Capability `0x45313231` at CSR `0x2a8` explicitly
admits external GEMV flag 8 in addition to the unchanged flag 6/7 fallbacks.
Resident identity is `adaptive-12-13-14-context16-k256-subtile64/v1`; a model
prepared for E13 cannot be reused under this identity.

Each 16-row ×64-column logical 2 KiB slot has a 12-, 13- or 14-bit code per
BF16 weight. Low seven bits retain the mantissa, bit seven retains the sign,
and remaining bits hold the biased exponent minus the slot base. There is
no rounding. Valid bases are 80..128, 80..112 and exactly 80, respectively;
unsupported values are rejected. Read 12/13/14 physical 128-byte beats and
leave the rest of the logical slot as canonical zero padding.

DDR `[0x7ff00000,0x80000000)` holds a metadata plane. Logical slot address `a`
uses byte `0x7ff00000+(a>>11)`: high two bits are width minus 12, low six are
base minus 80. The remaining encodings, including `0xff`, are invalid. All
weight/workspace/KV allocations must end before this plane. The existing
64-byte host residency record at `0x7fff0000` may overlap only unused map
entries; LunaFlux checks this before warm reuse and cold upload.

Transport headers `f9000400`/`fd000400` retain the existing logical response
order. The bridge caches the required 1–3 aligned metadata blocks with
single-beat reads, then issues same-ID payload bursts using the selected
lengths. Metadata reads, payload reads, outstanding ownership, cancellation
and physical final-beat completion must be qualified independently. Count
aligned and repeated metadata reads in physical bandwidth accounting.

LunaFlux prepares the map and encoding outside the timed path, includes the
map in residency identity and uploads it with the model. Adjacent groups may
merge into the already-qualified N=2048 geometry, preserving original
instruction and per-row FP32 order. Runtime traffic shrinks; logical DDR
allocation and cold weight upload do not. Detailed proofs, failures, costs
and future measured results belong in [the experiment](PBLAZE3_TWENTY_TPS.md).

## Experimental paired E13 transport (2026-12-06)

The opt-in `paired_e13=true` variant requires E144 subtile/context16 and
advertises `0x45313331` at CSR `0x2a8`. It accepts external GEMV flags 6 and 7:
flag 6 retains the E144 encoding, while flag 7 selects exact paired E13 and
requires a 2 KiB-aligned base. LunaFlux admits each existing row group from
its actual BF16 words, selects a single encoding per descriptor, and preserves
all other typed instructions and the original ordered arithmetic.

E13 stores sixteen rows by 64 columns per 2 KiB logical slot: thirteen
128-byte physical beats followed by 384 canonical zero padding bytes. Codes
retain sign, all seven mantissa bits, and five exponent bits for the admitted
biased exponent interval 96..127. `fb000400`/`ff000400` select short/full E13
transport requests; they retain 256/4096 logical responses and use 16/256
physical bursts with 2 KiB stride and ARLEN 12. Explicit E144 fallback uses
the original headers and slot structure. No silent encoding conversion is
permitted. The complete reserved logical extent must fit the DDR aperture.

The distinct resident identity is `e13-e14-context16-k256-subtile64/v1` and
includes the deterministic encoding plan. Existing resident E144 bytes must
not be reused as paired data. Qualification requires the fresh mixed-format
bridge/controller/decoder evidence and complete model/logits checks described
in [PBLAZE3_WEIGHT_SUPPLY.md](PBLAZE3_WEIGHT_SUPPLY.md).

The accepted LunaFlux lowering may combine two adjacent 1024-row E13 groups
inside one original matrix instruction into N=2048. This preserves the 1024-row
packing geometry and per-row arithmetic order; smaller groups and encoding
boundaries remain separate. Complete RTL/vendor replay covers this shape, and
the actual program proof expands merged instructions to check exact ordered
operations and one read per admitted weight group. Program residency identity
changes independently of the unchanged weight identity.

## Experimental DPF1 adjacent-descriptor prefetch (2026-12-09)

Read-only capability `0x44504631` at CSR `0x2c8` admits the bounded DPF1
instruction-tail extension. LunaFlux adds it only after final program chunking;
LunaChip prefetches at most the immediately following matrix's first stripe
into an existing weight bank. Weight layout and all arithmetic remain unchanged.
Unknown tails and mismatched targets fault; reset/abort/new START invalidate tags.
The exact five-word format, shape/address restrictions and qualification state
are in [PBLAZE3_DESCRIPTOR_PREFETCH.md](PBLAZE3_DESCRIPTOR_PREFETCH.md).
This capability has no performance guarantee; physical timing and full-logits
qualification remain mandatory before an image is accepted.

The 2026-12-10 qualified image runs at 150/300/200 MHz with setup/hold
+0.007/+0.022 ns. Same-image hints OFF/ON measured 10.657740/10.825801
tokens/s; each mode passed 24 headline and 12 diagnostic full-logits checks.
Weight bytes and arithmetic remain unchanged; the gain is overlap, not a
reduction in model traffic. Defaults remain opt-in.

## Experimental E143 contiguous stripes (2026-12-02)

The opt-in `contiguous_weights=true` variant uses descriptor flag 5 and
capability `0x45313433` at CSR `0x2a8`. It requires context16 and eager stripe
prefetch. The resident layout identity is `e14-context16-k256-contiguous/v1`;
flag 4/old resident weights are incompatible. Each group of G rows stores
256-column stripes in ascending order. Within a stripe, paired-row slot p
starts at `group_base + stripe * G * 512 + p * 1024`. Each slot retains the
same exact 896-byte E14 payload and 128 padding bytes. Physical transport
headers `0xfa000400`/`0xfe000400` request 32/512 slots with a 1024-byte pitch.
Their complete logical reserved extent must fit the 2 GiB aperture.

This changes addresses and cold packing only; arithmetic order, bank
ownership, packet count and weight payload size remain unchanged. Legacy
profiles remain opt-in independent defaults. Qualification and measured
results belong in [the experiment record](PBLAZE3_CONTIGUOUS_WEIGHTS.md).

The 2026-12-02 implementation is qualified on `.191` at 150/300/200 MHz:
9.149921248 tokens/s versus STORE1's 8.818470132, with 24 complete logits
vectors byte-identical and zero timed weight uploads. Matrix useful physical
weight bandwidth is 88.553713% of 12.8 GB/s; whole-output useful bandwidth is
74.555608%. This is a measured short-prompt result, not a general guarantee.
E143 also requires an E143 operator qualification fixture: the legacy E142
flag-4 self-test must not be launched on an E143-only core.

## Experimental E142 context16 profile (2026-11-29)

Capability `0x45313432` at CSR `0x2a8` identifies the paired-row E142 layout.
External BF16 GEMV uses flag 4, sixteen contexts and 256-column stripes. The
E142 profile rejects external flags 0/1/2; E141 keeps its existing meaning in
its original profile. Other operators retain their original flag validation.
LunaFlux must check the capability before upload/launch and use resident
identity `e14-context16-k256-pair-half/v1`; E141 resident bytes cannot be reused.

Both decoded weight buffers together remain 64 banks of 4096 x 32 bits.
Each physical 1 KiB slot carries two rows x 256 BF16 values, with 896 bytes
of exact E14 payload and unchanged 2*K row pitch. The complete mapping,
4096-row descriptor boundaries and qualification requirements are specified
in [PBLAZE3_CONTEXT16_K256.md](PBLAZE3_CONTEXT16_K256.md). Each physical slot
is consumed once per matrix, including both paired rows and both K halves.
Per-row multiplication, FP32 rounding and ordered accumulation are unchanged.

The experimental capability alone does not establish timing or performance.
Each implementation must pass physical timing and complete model logits gates
before its result can be accepted.

The opt-in `eager_stripe_prefetch=true` hardware variant retains E142's flags,
capability, weight encoding and ordered arithmetic. It releases each weight
bank after its final accepted synchronous read; it does not change LunaFlux's
program or residency wire format. The default generator option remains false.
Its 2026-11-29 accepted implementation passes physical timing and 24 complete
Qwen3-0.6B logits comparisons; see
[PBLAZE3_CONTEXT16_PREFETCH.md](PBLAZE3_CONTEXT16_PREFETCH.md) for the measured
7.722488 tokens/s and precise scope. Reprogramming still requires a fresh model
upload under the current validated residency policy. These measured results do
not promote the experimental profile into a general throughput guarantee.

## Experimental DUV1 shared-weight, two-context profile

The 2026-12-10 opt-in profile publishes `0x2cc = 0x44555631` and requires the
`adaptive-12-13-14-dual-vector-row512-k256-subtile64/v1` weight layout. Ordinary
instructions select scratch context 0/1 through descriptor word 15. Opcode 4,
flag 9 consumes one shared adaptive weight stream for both contexts, with word
15 equal to zero, a maximum 512-row group and separate ordered FP32 results.
It preserves the original BF16 weights, product rounding and K-order sums.
DPF1 must be disabled because its descriptor tail conflicts with this encoding.
The LunaFlux adapter checks the capability/layout before transfer or execution
and requires a matching DUV1 residency identity; old row1024 identities cannot
authorize reuse.

Second-observer length/base/index CSRs are `0x2d0/0x2d4/0x2d8`; the first stays
at `0x44/0x48/0x4c`. Both observers participate in STORE commit/abort and DONE
draining. The two scratch contexts do not imply two independent DDR writers.

LunaFlux owns causal two-position program composition, workspace/resident
identity, draft-model policy and the committed KV frontier. A rejected second
position remains unpublished and must be overwritten before reuse. Errors or
device identity loss require external recovery before another window. The
diagnostic `speculate` entry point counts real CPU draft/cache repair and PCIe
execution in generation wall time; complete target logits are checked through
a separate exact-proposal replay. Native/digital tests do not establish routed
timing, physical inference or 20 tokens/s. Current qualification and measured
outcomes belong in
[PBLAZE3_SPECULATIVE_INTEGRATION.md](PBLAZE3_SPECULATIVE_INTEGRATION.md).

## Experimental SLD1 shared FP32 LOAD

The opt-in `dual-vector-stream512-load-share` export adds read-only capability
`0x2e0 = 0x534c4431`. It requires DUV1 and S512 (`0x2dc = 0x53353132`),
banked vector scratch and scalar line loads. LOAD opcode 14 with word 10 equal
to 3 and word 15 equal to 0 reads one FP32 DDR span and commits every word to
the same logical scratch range in both contexts on the same edge. All existing
range, response, reset and health admission rules still apply. Default profiles
reject this flag; ordinary LOADs retain their prior context selection.

The two existing 128 KiB contexts are split into independent RAM leaves;
capacity and the external DDR protocol remain unchanged. Idle host writes
remain context-zero writes. This feature is neither a cross-request cache nor
a change to the numerical precision or ordered accumulation contract.

LunaFlux must check SLD1 before publishing such a program, include the option
and exact program contents in residency identity, and establish identical
address, length, destination and DDR data version for each shared LOAD.
The current adapter checks intervening STORE overlaps and preserves each
context's instruction order. Indirect embedding and unequal RoPE addresses
are not merged. The model weight identity and speculative KV frontier protocol
remain unchanged. Qualification status, resource costs and measured results
are recorded in [PBLAZE3_SCRATCH_THROUGHPUT.md](PBLAZE3_SCRATCH_THROUGHPUT.md);
the capability definition alone does not establish timing or physical speed.

## G2R1 scratch FP32 两行扩展（2026-12-12，已验证实验）

`dual-vector-stream512-load-share-gemv2` 在已有 SLD1 上显式启用。
CSR `0x2e4=0x47325231` 为只读能力；旧 profile 不发布此能力并拒绝
opcode5/flags4。16-word 描述符其他字段不变，reserved15 仍是上下文。
至少两行、至少四列，且 `[dst,dst+n)` 与 `[a,a+k)` 和完整矩阵地址
覆盖区间都不交叠。硬件独立验证，违规在首个乘积/写回前报 error1。
LunaFlux 在已验证的启动程序中选择安全指令；不适用者保留 flags0。
每行原序 FP32 乘法、加法舍入不变；两行交错发射，奇数尾行按两拍
反馈处理。结果按行号写回，不增权重读取，不改变 BF16/KV 格式。
程序驻留身份包含选项及实际指令，上传前核对能力；检查和统计不进入
token 计时路径。显式实验 profile 已通过数字门禁、整机物理资格和
14 组完整 Qwen 实板校验；默认 SLD1 profile 保持原样。测量范围和
得失见 [G2R1 实验](PBLAZE3_GEMV_TWO_ROWS.md)，能力定义不是通用性能承诺。

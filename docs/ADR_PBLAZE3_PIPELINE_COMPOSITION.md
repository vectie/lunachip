# ADR: retain versioned pipeline composition during physical qualification

2026-11-22. The 240 MHz experiment takes `cmd/pblaze3/main.mbt` above 800
lines and `designs/qwen_layer/machine.mbt` to 824 lines. The compact-extent
and stream-header options take `targets/pblaze3_axi/bridge.mbt` to 812 lines. This is a narrow
exception to the 800-line guide for these existing composition files.

The CLI selects and describes historical export profiles. The machine builder
binds explicitly ordered hardware generators and their latency options.
Construction order determines canonical node identities and emitted RTL.
Mixing a mechanical extraction into this timing experiment would obscure the
relationship between source, preserved physical checkpoints and new results.
Keep the accepted 120 MHz profile recoverable from its retained source and
complete bundle. The current default export has changed node ordinals. It is
not a byte-identical replacement for that retained artifact.

Arithmetic remains in focused files, including `multiply_round.mbt` and
`parallel_multiply.mbt`. Descriptor, memory, vector, ordered reduction and
shared unary scheduling retain their owning helpers. New behavior must not be
implemented in these composition files merely to use this exception.
The bridge only threads the new opt-in arithmetic selector through its
existing validator. The carry-save network lives in `request_extent.mbt`.
It also supplies the optional private payload capture event to `stream_read.mbt`.
The stream owns its pending/outstanding guard and checked request authorization.
The pointer-check option is likewise only threaded here. Its checked dispatch
belongs to `indirect_bf16.mbt`. Counter visibility is in `loader_counter.mbt`.
The program-read wait and data boundary belong to `program_fetch.mbt`.
The composition only threads the opt-in flag and consumes its returned word.

After the physical comparison, an independent extraction may separate CLI
metadata and machine binding helpers. Require byte-identical canonical IR,
RTL and profile metadata for every retained export before adopting it. The
controller's separate exception remains in
[its ADR](ADR_PBLAZE3_RESIDENT_CONTROLLER.md).

The structured progress record
`docs/evidence/pblaze3-pipeline240-20261122.json` is also permitted above
800 lines. It contains evidence identities and explicitly scoped historical
results, not executable logic. Keep one parseable record during this campaign
so each rejected checkpoint remains associated with its source and validation
receipts. Do not drop unsuccessful attempts to shorten the file. A later
archival split must preserve those associations and add explicit references.

The 2026-11-23 retiming experiment also takes
`scripts/pblaze3-e14-validation-receipt.mbtx` above 800 lines. Its existing
versioned argument layouts and cumulative programming gates remain together
while the new all-83-bit normalization proof and result-capture evidence are
added. This exception covers evidence composition, not hardware behavior.
Any later extraction must preserve every historical layout and rejection gate.

2026-12-01: the E142 clock experiment adds one opt-in composition profile in
`cmd/pblaze3/main.mbt`: existing descriptor/memory/controller cuts combined
with the existing two-edge scalar reduction. The exception also covers that
flag plumbing and its explicit job metadata. Hardware algorithms remain in
their owning packages. Historical `pipe240` and unpipelined E142 selections
keep their original combinations. This avoids treating memory interface
latency as a requirement to lengthen arithmetic recurrence. See
[the clock experiment](PBLAZE3_MATRIX_ISSUE_CLOCK.md) for exact qualification.

The same exception covers the optional four-vector and four-row profile
plumbing in the CLI and machine builder. Banked scratch storage remains in
`scratch_banks.mbt`. The four-row result selector and disjoint matrix/vector
write ownership live in `row_write.mbt`. No arithmetic is added to composition
files. The legacy-profile repair changes only disabled-row4 elaboration.
`PBLAZE3_ROW_WRITE4.md` records the complete target byte-identity check that
allows the already running physical implementation to remain applicable.

2026-12-02: the same composition exception covers the opt-in `store_observer`
flag and metadata. STORE control remains in `store_burst.mbt`. Transactional
checkpoint/rollback helpers live in `targets/pblaze3_layer/store_observer.mbt`.
The controller only binds the existing write-response/health events and pending
status to those helpers. Preserve legacy export defaults and qualify the new
controller separately. Byte identity of the bridge does not qualify argmax.

The E144 `subtile_weights` experiment extends the same narrow exception to
option plumbing, eight readiness-register declarations and capability/layout
metadata in the existing machine/CLI composition files. Readiness logic and
its tests are separate focused files. The new option defaults off. Exact E143
RTL/IR identity is checked before reusing transport and arithmetic evidence.
No unrelated profile parser or generator restructuring is included.

The four-word program-fetch experiment keeps only opt-in parameter plumbing
and metadata in the same composition files. Program memory construction and
fetch scheduling now live in `program_memory.mbt`, including the exact original
scalar graph when disabled. The new four-bank graph retains a final admission
settle edge and does not change arithmetic or instruction encoding. See
[the qualification plan](PBLAZE3_PROGRAM_FETCH4.md). Prior E144 numerical and
physical receipts do not qualify the changed instruction memory.

The 2026-12-06 adaptive lossless-weight experiment allows `stream_read.mbt`
to exceed 800 formatted lines during qualification. It composes metadata and
payload AXI ownership with the existing fault, drain, and decoder ownership
states. The metadata reader, decoder and admission oracle remain in separate
focused files. Preserving elaboration order keeps the disabled option exactly
byte-identical to accepted E13 RTL/IR. Unrelated decomposition would invalidate
that control. The exception does not qualify the new circuit: fresh exact RTL
replay, bounded formal, full native phases and physical gates remain required.
After this experiment, split composition helpers only with the same legacy
identity check and new active-path qualification.

The accumulator writeback experiment adds only an explicit opt-in CLI suffix
for the existing `direct_reduction_writeback` parameter. The ordered reduction
helper owns its implementation. Preserve the disabled adaptive profile exactly.
Qualify final scratch commit edges and II=2 independently before board use.

2026-12-11: the S512 experiment extends this existing composition exception
to the `dual-vector-stream512` profile and explicit request/capability metadata
in `cmd/pblaze3/main.mbt`. The pre-existing file is 1,309 lines after the change.
This does not authorize new arithmetic or state-machine logic in the CLI.
Request extent, metadata prefetch and AXI packet ownership stay in the focused
`targets/pblaze3_axi` helpers, with dedicated long-stream tests. Preserve the
old DUV1 profile byte-for-byte before qualification. Do not combine a profile
parser extraction with the measured long-stream change. Such an extraction
requires its own exact export-identity check. See `PBLAZE3_STREAM512.md` for
the native, formal, vendor simulation, physical and full-model evidence.
# SLD1 补充（2026-12-11）

沿用本 ADR 对 `cmd/pblaze3/main.mbt` 的既有组合入口长度例外。
新增 profile 仅传递 `shared_load`、发布 SLD1 能力与导出元数据，scratch
物理分组和共享提交放在独立的 `designs/qwen_layer/shared_load.mbt`，
不在 CLI 内定义存储语义。`memory_style.mbt` 只扩展精确几何准入：
149 个数组，其中 20×8192、64×2048、64×16、1×32 个 32-bit word。
这保持原 scratch 总容量，并继续用 canonical memory leaf 实现。

## G2R1 补充（2026-12-12）

同一例外覆盖 `gemv_rows2` 的组合参数、能力 CSR 与 profile 元数据。
两行发射及写回控制位于 `gemv_two_rows.mbt`，现有 FP32 乘法/加法
流水线和按行累加选择留在 `ordered_reduction.mbt`。CLI 和 controller
不加入数值算法。禁用 G2R1 时须保持 SLD1 五份导出 RTL 逐字节一致，
启用后的新核心、时序和实板表现必须独立验证。

## TV31 补充（2026-12-12）

延续同一组合边界。machine、overlap、controller、cmd/pblaze3/main 的
既有大型入口只增加显式构造参数、写回轮转、观察器及导出选择。上下文
寻址独立在 triple_context.mbt。第三个激活从镜像中直接同步读取，广播
与写回复用已验证的存储策略。157 个 32 位数组中 28×8192 用于程序与
scratch，64×2048 用于权重，65×32 用于结果和缓存。保留 128 KiB 每位置
以隔离存储压缩风险。旧双向量导出必须逐字节相同。TV31 与旧驻留程序
分开标识。后续拆分入口时须保留导出身份、原序舍入及两套回归。

## TV31 局部传输边界（2026-12-12）

大型导出入口 cmd/pblaze3/main 继续只选择配置。新增的命令暂存、
两个 XPM 存储选项与复位寄存在 targets/pblaze3_system/local_matrix_transport.mbt
中生成。阵列端每八路共用一份复位寄存器。命令、结果和八组寄存器
均从同一同步级并行采样，避免逐级解除。代价为额外的首条命令等待、
分布式 RAM 和控制扇出。允许连续替换一个完整命令，禁止在反压时覆盖。
不改变 TV31 的程序、数学运算、槽编号或 LunaFlux 侧 ABI。保留默认 TV31
与 G2R1 的原始导出，独立验证变体的复位、反压、异步 FIFO 和物理时序。

## TV31 写回流水线（2026-12-13）

保留既有大型组合入口的构造职责。可选写回逻辑在独立文件中生成，入口仅传递配置、连接端口和选择仲裁。复用既有同步 scratch 读口和成组写数据寄存器，不复制完整存储。独立 AW/W/B 状态机与权重读状态机分开。旧配置保持原有 IR 和端口。

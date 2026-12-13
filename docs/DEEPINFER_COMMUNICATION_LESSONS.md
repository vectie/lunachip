# DeepInfer 高速通信设计与 LunaFlux / LunaChip 的应用评估

2026-12-06，单代理、只读源码研究。本文记录设计依据和后续候选，
不表示已经移植、已经通过物理时序或已经取得实板加速。
后续状态更新（2026-12-11）：MFP1 请求内预取、DPF1 跨相邻描述符首
stripe 预取及 DUV1 双向量均已有实板验证，但 DUV1 当前不兼容 DPF1；
通用完成队列与跨请求元数据缓存仍未实现。见[六路线重评](PBLAZE3_DUAL_VECTOR_NEXT.md)。
当前优化进度与实测口径见 [20 tokens/s 工作记录](PBLAZE3_TWENTY_TPS.md)。
后续实现与三种方向的具体取舍见 [局部通信控制优化](PBLAZE3_COMM_PIPELINE.md)。
归约写回修复、实际 6,248 次 metadata 请求及上一行复用评估见
[当前候选记录](PBLAZE3_REDUCTION_WRITEBACK.md)。

后续已完成局部写回路径修复并将自适应格式上板：10.528702 tokens/s，
36 份完整 logits 一致。MIG 载荷服务省 5.4672 ms，但 pending-gap 与
empty-gap 合计增加 1.7335 ms。这个结果支持继续区分元数据准备和 payload
请求衔接；它没有把软件研究中的预取/cache 草案变成已实现功能。

## 研究对象与版本

用户所说的 deepseekinfer 对应找到的官方项目 **deepseek-ai/DeepInfer**。
没有把同名近似项目、转述文章或旧 DeepEP 的宣传当作当前实现。

| 项目 | 固定源码版本 | 关系 |
|---|---|---|
| DeepInfer | `68f0edbe7f273b2465303b014a5b763b0d3643df` | 本次读取的主仓库版本 |
| DeepEP | `091d508330867de3e77c00c2c1afda14bb6e1219` | 上述 DeepInfer 的 `vendor/DeepEP` gitlink |
| DeepGEMM | `09e7d8e7edfb12b84042526bff814844b2c1dbbf` | 上述 DeepInfer 的 `vendor/DeepGEMM` gitlink |

[DeepInfer README](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/README.md)
说明其公开版本提供离线推理核心，支持 NVIDIA SM100 / Ascend 950；完整
KV 存储管理、服务拆分和负载均衡并未全部包含。因此不能把部署文章里的
集群服务当作可直接运行在 XC7K325T 上的开源组件。

本次读取的是上述固定版本的通信、缓冲、MoE、Engram、图执行和底层内核。
未安装或运行 DeepInfer，也未测量其 GPU/NPU 性能。这里只迁移设计思想，
没有把 Python/CUDA 代码加入 LunaChip，产品依赖边界不变。

## 最值得迁移的机制

### 1. 提交与等待分离，按实际依赖等待

DeepInfer 的 `mlp.py` 为 DeepEP dispatch/combine 使用异步通信流和延后
epilogue。combine 在 shared expert 计算之前捕获输入事件，随后把该事件
交给通信；这样通信不必等 shared expert 全部完成才开始。结果在实际使用点
等待。普通 dispatch 路径仍会立即等待，并非所有调用天然都与计算重叠。
见 [MoE 调用点](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/deepinfer/model_executor/models/v4_modules/mlp.py#L463)。

Engram 更接近我们的权重预取问题：`fetch` 提交多层读取，返回每层独立的
wait hook；该层执行时才取对应结果。它依赖事先知道读取索引，并不消除
真正的数据依赖。见 [Engram fetch 接口](https://github.com/deepseek-ai/DeepEP/blob/091d508330867de3e77c00c2c1afda14bb6e1219/deep_ep/buffers/engram.py#L161)
和 [DeepInfer 使用点](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/deepinfer/model_executor/models/v4_modules/engram.py#L143)。

对我们的推论：LunaFlux 已知只读权重地址，可以提前生成下一块的描述符及
元数据读取；LunaChip 应独立推进这些请求，到矩阵需要对应块时检查完成。
下一 token 的激活、attention 和 KV 地址依赖则不能凭空提前。

### 2. 数据先可见，再发布完成；缓冲区消费完才归还

DeepEP hybrid dispatch 会分批发布已完成的 tail，接收端据此逐块转发；
发送侧 release 与接收侧 acquire 配合，并在尾部显式发布最后不足整批的进度。
见 [hybrid dispatch](https://github.com/deepseek-ai/DeepEP/blob/091d508330867de3e77c00c2c1afda14bb6e1219/deep_ep/include/deep_ep/impls/ep/hybrid_dispatch.cuh#L337)。

DeepGEMM 的 BF16 Mega MoE 内核把搬运、MMA、epilogue 分配给不同 warp 角色，
用 ring 的 full/empty 计数协调生产和消费。调度器还有分块依赖位图，允许
后续线性层在所需 K 块完成后开始。这里的 Linear1/Linear2 不是 CPU 的
L1/L2 cache。见 [BF16 内核](https://github.com/deepseek-ai/DeepGEMM/blob/09e7d8e7edfb12b84042526bff814844b2c1dbbf/deep_gemm/include/deep_gemm/impls/sm100_bf16_mega_moe_inference.cuh#L299)
和 [分块依赖调度](https://github.com/deepseek-ai/DeepGEMM/blob/09e7d8e7edfb12b84042526bff814844b2c1dbbf/deep_gemm/include/deep_gemm/scheduler/mega_moe/inference.cuh#L148)。

对我们的推论：高速数据路径应配局部、寄存的完成信息和有限容量令牌，
避免把一条组合 ready/enable 连接到整条解码及写入数据路径。FPGA 中需要
显式 RAM 写提交、同步读延迟、CDC 和取消排空语义，不能照搬 CUDA fence。
分块融合必须保持每行 FP32 累加顺序与所有原舍入点；GPU BF16 内核的存在
本身不证明它与我们的参考逐位一致。

### 3. 合并小消息和门铃，保留大块直接传输

DeepInfer `copy_streams.cpp` 把多个小 CPU tensor 合成一次 pinned staging
DMA，采用 256 B 对齐，当前阈值为 64 KiB；大 tensor 避免额外 CPU staging
复制。这里仍然发生 H2D 传输，代码中的 zero-copy 不是“零字节传输”。
它还记录源/目标存储的流生命周期，再用完成事件约束消费者。
见 [批量 H2D 实现](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/csrc/copy_streams.cpp)。

DeepEP Engram 把多个请求聚合后敲门铃，最后一批必须敲门铃并发出 flush；
等待端检查各活动 context 的完成请求。见 [请求聚合](https://github.com/deepseek-ai/DeepEP/blob/091d508330867de3e77c00c2c1afda14bb6e1219/deep_ep/include/deep_ep/impls/engram/engram_fetch.cuh#L109)
和 [完成等待](https://github.com/deepseek-ai/DeepEP/blob/091d508330867de3e77c00c2c1afda14bb6e1219/deep_ep/include/deep_ep/impls/engram/engram_fetch_wait.cuh)。

对我们的推论：将来可合并 PCIe 输入、短参数、描述符和完成通知，减少
syscall/MMIO/doorbell；按 XDMA 对齐和页边界选择自己的粒度，不直接套 64 KiB。
最后不足批的命令、空批、取消、复位都必须完成或明确报错，不能永远等满批。
AXI AR 握手仅表示接受请求，绝不能当成数据已写入目标缓冲区的完成。

### 4. 通信也占资源，需要与计算共同分配

本次固定版本的 DeepEP V2 明确说明 EP dispatch/combine 需要 GPU SM，
不支持 zero-SM RDMA EP。DeepInfer `userbuffer.py` 会给通信分配 SM 预算，
在 shared expert 重叠时限制计算使用的 SM；通信缓冲按模型生命周期复用。
见 [DeepEP 版本说明](https://github.com/deepseek-ai/DeepEP/blob/091d508330867de3e77c00c2c1afda14bb6e1219/README.md#notes)
及 [缓冲与资源管理](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/deepinfer/model_executor/parallel_utils/userbuffer.py)。

这与旧 V3/R1 profile 对低延迟 RDMA 重叠的描述属于不同版本/路径。
我们的 FPGA 同样需要为 DMA、解码、队列、CDC、仲裁和控制网络付出 LUT、FF、
BRAM、布线与时序成本。“多加几个队列”不免费，资源总比例也不能代表局部
布线是否有空间。当前新编码构建正遇到 bridge 集中及控制高扇出，尤其适用。

### 5. 图常驻、异步主机准备；保留设备端真实依赖

DeepInfer 图执行复用预分配输入/输出和 graph pool；异步调度把 CPU 准备、
后处理与设备执行重叠。见 [图执行器](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/deepinfer/worker/cuda_graph_runner.py)
和 [官方部署说明](https://github.com/deepseek-ai/DeepInfer/blob/68f0edbe7f273b2465303b014a5b763b0d3643df/doc/inference_deployment_qa.md#asynchronous-scheduling-zero-overhead-batch-scheduler)。

我们已经做到权重/程序常驻和每输出一次 START。进一步可把 token 选择、
embedding 获取及下一轮入口串在设备内，主机异步消费输出。但目前主机总时间
减 FPGA 时间仅约 0.976 ms/输出，单独消除这部分不可能把 10.13 变成 20。
后续长时间运行还须处理取消、EOS、输出 ring 满和旧会话事件隔离。

## 与当前 LunaChip 的差距：避免重复实现

| 机制 | 当前已有 | 值得继续评估的差距 |
|---|---|---|
| 搬运 / 计算重叠 | 双 bank 提前读取，最后一次已接受 RAM 读释放 bank | 下一描述符、编码元数据能否更早准备；控制衔接是否限制时序 |
| 分块完成 | 64 列 subtile 在写流水线提交后发布 ready | 跨算子依赖粒度、多个消费者、generation；不是再加同一个 ready 位 |
| 多请求在途 | bridge 有 credit 约束；基线 MIG 观察到最大 pending=8 | 分开测未发出、AR 阻塞、已发出无返回、下游反压，不能只扩大深度 |
| 连续供数 | 批量权重、程序突发、压缩逐包解码 | 共享 E13/adaptive 解码及局部控制，降低额外资源和拥塞 |
| 常驻执行 | 模型、程序、驻留身份、一次 START | 小消息聚合、设备连续生成；收益与矩阵供数分开记 |
| 融合 | 已有逐元素/STORE 等优化 | 显式多引擎依赖与有序提交、减少真实中间数据遍历 |

本地依据：[stripe 预取](../designs/qwen_layer/stripe_prefetch.mbt)、
[subtile 发布](../designs/qwen_layer/subtile_ready.mbt)、
[adaptive 元数据](../targets/pblaze3_axi/adaptive_metadata.mbt)、
[请求仲裁](../targets/pblaze3_layer/controller.mbt)。
元数据模块当前每个请求重新读取 1–3 个 128 B 映射块，全部准备好才授权数据
读取；没有把跨请求元数据预取当作已实现功能。

## 针对我们提出的接口草案（未实现）

LunaFlux 编译阶段生成依赖、静态地址与缓冲生命周期；LunaChip 设备契约
定义提交、有限容量、完成和故障。硬件自行处理 DDR 可变延迟。可评估：

```text
只读权重/元数据预取队列 ─→ DDR 发射/返回 ─→ 解码及 RAM 写提交
           ↑ credit                           │ tile_ready(tag, generation)
LunaFlux 依赖计划 ─→ 矩阵队列 ─→ 向量/写回队列 ←┘
                          │ 最后消费者完成
                          └──── buffer_release(tag, generation)
```

先做小范围依赖驱动，不直接加入 CPU 式全乱序执行。
候选描述符包含地址/长度/格式、目标 bank/subtile、依赖与 generation；
所有权必须覆盖未返回 AXI、RAM 写流水线和消费者读流水线。
有限 tag 重用前必须排空或证明旧 generation 不可能回来，不能靠计数器
“够大”掩盖复位后旧响应误用。新增跨时钟通道走明确 CDC。

容量按带宽延迟积估计，而非复制网络 QP 数：

`在途字节 ≥ 目标物理带宽 × 请求至数据可用的延迟`。

例如假设延迟 0.5/1/2 μs、目标 12.8 GB/s，对应约 6.4/12.8/25.6 KB；
在每请求实际传输 1 KiB 的假设下，分别至少约 7/13/25 个在途请求。
这些延迟只是示例，不是我们 MIG 的实测；不同压缩突发长度需按实际字节算。
返回缓冲还必须覆盖消费者暂停、通知间隔、仲裁及 CDC，不能仅由此公式定容。

BRAM 基线已用 392.5/445 等效块，新候选布局前 BRAM 未增加。
应优先复用已有 bank、添加小型描述符/完成队列，并评估 BRAM 端口和位置；
不能假定剩余容量都能用于任意宽度的多端口缓冲。

## 优先级与验收

1. **先完成当前候选的物理收敛。** 保留两版构建及失败证据，数字通过不等于
   布线通过。当前研究不改正在验证的 RTL、不把思想研究计为性能提升。
2. **数据减少与通信局部化一起做。** 无损编码减少实际 DDR 字节；根据候选
   实测确定元数据等待、解码输出和 bank 交接的最大项。若时序/资源不合格，
   优先评估共享解码及寄存局部控制，而不是盲目加 buffer。
3. **有证据后扩展异步依赖。** 对确实可提前知道的下一权重/元数据发请求，
   测 FIFO 空/满周期、完成到首次消费延迟、重复读取与尾部排空。
4. **持续生成和消息聚合为次级项。** 改善交互/吞吐和主机负担，但在当前
   单路基线中只有约 1 ms 的直接主机时间差，不能当成翻倍主方案。

新的队列/流水线需要验证：容量和所有权、乱延迟和背压、尾批、4 KiB 边界、
不同格式长度、generation 重用、复位/取消/错误排空、无丢包无重复、
逐行累加顺序及完整 logits。全部构建和验证仍只在 `.191`。
正式性能记录同时报告主机时间、FPGA 周期及频率、实际物理 DDR 字节、
矩阵窗口带宽、整 token 带宽和独立 MIG 窗口，避免把重叠计数重复相加。

## 对 20 tokens/s 的实质影响

当前矩阵窗口已达 12.8 GB/s 峰值的约 90.6%，独立 MIG 窗口约 93.8%；
这两者的分母不同。剩余 19.85 ms 权重等待不能全部归为通信空转。
新自适应格式实际计划为 900,198,400 B/输出，纯载荷预算仍为 70.328 ms；
即使等待和门铃优化成功，固定这些条件也装不进 50 ms。

因此 DeepInfer 最重要的启发是：**提前请求、细粒度完成、减少实际搬运、
通信与计算共同分配资源**。要兑现单路 20 tokens/s，还需同时降低每个
有效输出的权重流量、提高矩阵发射吞吐并压缩矩阵外路径。
跨请求 batching 的总吞吐不能替代单路 tokens/s；有损 FP8/FP4 不满足
当前 BF16 逐位要求；未来 PCIe 升级也不会自动增加当前板载 DDR 的带宽。

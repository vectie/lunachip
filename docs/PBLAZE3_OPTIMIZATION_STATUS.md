# PBlaze3 与 LunaFlux 优化总账

2026-12-13。当前六组短提示单路 Qwen3-0.6B 最好汇总结果为 **13.580 tokens/s**。
目标模型使用 BF16 权重、FP32 激活和 KV，每行按原列序逐次舍入。
Q8_0 仅用于 10 线程 CPU 草稿。XC7K325T 的调度器、阵列、MIG 分别为
120、274.286、200 MHz。模型与程序常驻，主机经 PCIe XDMA 访问。
最新对照包含草稿、拒绝修正、全部硬件启动和提交。预填充、上传和完整
logits 参考重放单列。六条固定提示词，每条生成 12 个 token，各重复三次，
每种草稿有 216 个计时输出、72 个独立生成位置。长上下文需另测。

**最新实板**　[双缓冲 logits 与独立写回](PBLAZE3_LOGITS_OVERLAP.md)已跑通完整 Qwen3-0.6B。LunaFlux 交替使用两个 4096 字暂存区，LunaChip 让后台写回与异区投影并行。吞吐 13.467 → **13.580 tokens/s**。每个输出的非矩阵耗时 29.692 → 27.850 ms，阵列为收敛时序降频，矩阵耗时 37.992 → 39.021 ms。权重流量不变，矩阵期间的权重带宽利用率从 64.29% 降到 62.59%，端到端从 32.89% 升到 33.17%。仍需节约 23.637 ms/输出才能达到 20 tokens/s。同频单缓冲为 13.266 tokens/s，解码等待从 1.923 降到 0.103 ms。每组重放 47,404,032 个 logits，三版逐字节一致。[三版核对](evidence/pblaze3-logits-overlap-20261213/closeout.json) · [实板计时](evidence/pblaze3-logits-overlap-20261213/result-v1.json) · [周期分解](evidence/pblaze3-logits-overlap-20261213/costs-v1.json)

**上轮基线**　[三向量局部传输版](PBLAZE3_TRIPLE_LOCAL.md)重构快时钟复位、命令弹性缓冲与异步 FIFO。省出 45 块 BRAM。133.333 MHz 调度器未通过，真实分频改为 120 MHz 后只重布一条 PCIe 数据线。最终建立 +0.008 ns，保持 +0.032 ns。六组共 216 个提交，每条提示解码 12 个位置。实测 12.757 → **13.467 tokens/s**，五组提升，一组回退。权重读取 475.218 → 312.644 MB/输出，矩阵 44.297 → 37.992 ms，独占等权重 3.210 → 1.704 ms。包含拒绝和预填充的投机重放核对 47,404,032 个 logits。下一步优先路线 2。[对照与校验](evidence/pblaze3-triple-local-20261212/closeout.json)

**前一轮**　[三向量 × 24 个部分和](PBLAZE3_TRIPLE24.md)已经实现
LunaWire 发射与反馈、LunaFlux 三位置提交及 CPU 草稿提前请求。64 路独立
阵列以真实权重逐字验证。寄存边界固定布线在 300 MHz 下 setup 余量
为 +0.031 ns，320 MHz 失败。108 份单位置程序离线重排后，每路 scratch
由 128 降到 96 KiB。[三向量整机](PBLAZE3_TRIPLE_SYSTEM.md)首版保留
128 KiB，已接入三份 scratch、跨时钟命令、写回、三路 argmax 和 LunaFlux
驻留与回滚。六条提示词的软件对照核验 9,571,968 个生成阶段 logits。
修复了三向量误走短流的问题。整机 Verilator 中 512 行请求从 32 次回到 4 次。
两仓全量原生测试、XSim、Yosys 和控制逻辑 SAT 通过。整机使用 422/445 个 BRAM。
两轮物理优化后 WNS −0.207 ns，保持余量 +0.021 ns，未上板。已核对
[全部 574 个失败端点](PBLAZE3_TRIPLE_SYSTEM.md#下一轮按影响范围改动)。该版停在时序验收，后续工作使用上述独立配置。

## 实验索引

按测量口径分组。旧记录中的“下一步”指当时的计划。每个链接保留原始
假设、时钟、实板数据、失败尝试及验证范围。

| 阶段 | 结果与取舍 |
|---|---|
| [移植](PBLAZE3_PORT.md) · [软件准备](PBLAZE3_SOFTWARE_PREPARATION.md) · [功能模型](PBLAZE3_FUNCTIONAL_MODEL.md) | 先以文件输运和指令解释器跑通完整层的 4 个位置、123,200 个 FP32 字。该层级验证数据和算术，不估算实际时钟。 |
| [上电](PBLAZE3_BRINGUP.md) · [ILA](PBLAZE3_ILA.md) · [JTAG](PBLAZE3_JTAG.md) · [DDR](PBLAZE3_JTAG_DDR.md) · [容量](PBLAZE3_MEMTEST.md) · [PCIe](PBLAZE3_WORKSTATION_191.md) | 8×256 MiB 配置验证了至少 2 GiB 地址空间。PCIe Gen2 ×8。JTAG 用于管理，PCIe 用于运行期传输。权重驻留规避反复冷启动。 |
| [周期归因](PBLAZE3_QWEN_CYCLE_PROFILE.md) | 早期的 40.6% 分母是 25 MHz 计算端 800 MB/s。加向量通路后 0.220 → 0.257。后期用 MIG 物理字节和 12.8 GB/s 峰值，分矩阵与墙钟两种口径。 |
| [早期串行到流式访存](PBLAZE3_PERFORMANCE_JOURNEY.md#第一阶段从串行访存和主机分段调度中解脱) | 0.018 → 0.221。扩到 64 路初期与 32 路几乎持平，随后长突发、合并 LOAD 和 logits 写回达到 0.704。 |
| [主机与程序](PBLAZE3_FULL_QWEN.md) | 串段一次启动到 1.186，程序突发到 1.434。流式非线性、轮询合批、驻留和计数器让主机与设备开销可区分。 |
| [权重读取](PBLAZE3_WEIGHT_CLOCK.md) · [独立时钟](PBLAZE3_300MHZ_INTEGRATION.md) · [MIG 返回间隙](PBLAZE3_MIG_PROFILE.md) | 100 MHz 下 1 KiB 突发与 LunaFlux 对齐把 JTAG 路径从 4.626 提至 4.889。预取和 PCIe 达 6.166。提频到 6.231，DDR bank 交织后到 6.731。 |
| [融合](PBLAZE3_FUSED_INFERENCE.md) · [归约](PBLAZE3_REDUCTION_FEEDBACK.md) · [DDR ready](PBLAZE3_READY_CLOSURE.md) · [E14](PBLAZE3_MATRIX_E14.md) · [对齐与时序](PBLAZE3_E14_ALIGNED_DDR.md) | SwiGLU、原序归约、无损编码依次达到 6.908、7.202、7.765。 |
| [写提交与 argmax](PBLAZE3_PIPELINE_240.md) · [边界](PBLAZE3_PIPELINE_240_BOUNDARIES.md) · [重定时](PBLAZE3_PIPELINE_240_RETIME.md) | 首轮拆开长路径后，DSP 输入、归一化和结果标记扇出成为新限制。必须同时看全设计时序、反馈间隔与实测吞吐。 |
| [240 MHz 试验](PBLAZE3_PIPELINE_240_HISTORY.md) · [16 上下文](PBLAZE3_CONTEXT16_K256.md) · [早释放](PBLAZE3_CONTEXT16_PREFETCH.md) | 反馈流水线与扇出限制整机提频。16×256 首版多等 1.91 ms，提前复用 bank 收回 1.20 ms，达到 7.722。 |
| [发射提频](PBLAZE3_MATRIX_ISSUE_CLOCK.md) · [命令信用](PBLAZE3_COMMAND_CREDIT.md) · [向量四路](PBLAZE3_VECTOR4.md) · [四行写回](PBLAZE3_ROW_WRITE4.md) · [STORE](PBLAZE3_STORE_OBSERVER.md) | 8.067 → 8.078 → 8.371 → 主机轮询 8.636 → 8.714 → 8.818。更深 FIFO 将大部分命令等待转移为等权重。 |
| [连续排布](PBLAZE3_CONTIGUOUS_WEIGHTS.md) · [分块就绪](PBLAZE3_SUBTILE_READY.md) · [四字取指](PBLAZE3_PROGRAM_FETCH4.md) · [E13](PBLAZE3_WEIGHT_SUPPLY.md) | 9.150 → 9.451 → 9.674 → 9.966。合并相邻描述符到 10.131，避免重复建立预取窗口。 |
| [自适应无损格式](PBLAZE3_REDUCTION_WRITEBACK.md) · [请求内预取](PBLAZE3_METADATA_PREFETCH.md) · [跨描述符](PBLAZE3_DESCRIPTOR_PREFETCH.md) | 10.529 → 10.658 → 10.826。该组是单向量 Hello/4，包含首输出。 |
| [进一步无损压缩 T11](PBLAZE3_LOSSLESS_NEXT.md) · [通信设计](DEEPINFER_COMMUNICATION_LESSONS.md) | T11 独立实现消耗 22,560 LUT，接口时序失败。保留原型。通信重点转向连续供数、所有权和权重复用。 |
| [通信控制实现与失败记录](PBLAZE3_COMM_PIPELINE.md) · [双向量原型](PBLAZE3_DUAL_VECTOR.md) · [路线重评](PBLAZE3_DUAL_VECTOR_NEXT.md) | 早期 150 MHz 自适应实现有 768 处布线冲突，修复后仍差 0.460 ns。后续改进局部控制并验证双向量，用更少的权重遍历换取更多目标位置的计算。 |

完整早期逐项记录见[性能复盘](PBLAZE3_PERFORMANCE_JOURNEY.md)和
[20 tokens/s 历史实验](PBLAZE3_TWENTY_TPS.md)。

### 双向量与三向量六提示词实板历史

| 版本 | Q4 tokens/s | Q8 tokens/s | 得失 |
|---|---:|---:|---|
| [双向量与贪心验证](PBLAZE3_SPECULATIVE_INTEGRATION.md) | 9.021 | 9.197 | 共用一遍权重，短流增加等待，双份非矩阵工作 |
| [S512](PBLAZE3_STREAM512.md) | 10.101 | 10.012 | Q8 等权重从 15.69 降到 3.20 ms，阵列降至 282.353 MHz 闭合时序 |
| [SLD1](PBLAZE3_SCRATCH_THROUGHPUT.md) | 10.848 | 10.722 | 对地址、长度、版本相同的 LOAD 广播，Q8 省 5.89 ms |
| [G2R1](PBLAZE3_GEMV_TWO_ROWS.md) | 11.423 | 11.551 | 交错两行 FP32 GEMV，Q8 省 4.35 ms，独占等权重增加 0.034 ms |
| [重叠 CPU 草稿](PBLAZE3_MATRIX_WINDOW.md) | **11.950** | **12.757** | Q8 提前请求命中 84/90。Q4 故事续写退步。912 行已提交 logits 与基线逐字一致，拒绝分支另验 |
| [局部 FIFO 与三向量实板](PBLAZE3_TRIPLE_LOCAL.md) | 未测 | **13.467** | 75 个窗口，96 次硬件启动。141/147 份草稿被接受，提前请求复用 51/57，全部提交、预填充和被拒分支校验通过 |
| [WB11 双缓冲 logits 与独立写回](PBLAZE3_LOGITS_OVERLAP.md) | 未测 | **13.580** | 496,939/525,696 个完整块写响应与矩阵态重合。非矩阵省 1.842 ms，矩阵多用 1.029 ms。BRAM 和 DSP 不变 |

## 六条路线与优先级

1. **多向量权重复用。** 双向量与三向量均已上板。三向量 × 八组行使用 24 个独立部分和、第三路 scratch、结果标签与因果 KV。Q8
   真实草稿轨迹中，双、三、四向量分别遍历 114、75、60 次，计算
   222、222、228 个目标位置。三向量实测 312.64 MB/输出，与预算一致。四向量仍是估算，需更多 scratch 和结果槽。[估算输入](evidence/pblaze3-matrix-window-20261212/budget.json)
2. **矩阵、向量、DMA 和写回并行。** [三位置指令依赖分析](PBLAZE3_TRIPLE_SYSTEM.md)
   显示有序双队列只有 7.31% 的非矩阵指令可越过相邻矩阵，scratch GEMV
   全部受阻。离线交替使用两块 logits 暂存区后，可重叠的 STORE 字数占比
   从 4.33% 提升至 76.75%。[独立写回已上板](PBLAZE3_LOGITS_OVERLAP.md)，
   完整 logits 块的写响应中有 94.53% 落在矩阵态。后者的分母不含其他 STORE。
   下一步应评估按头释放 Q/K、独立向量执行和跨段取指。通用乱序执行尚未实现。
3. **跨描述符预取和完成队列。** DPF1 已在单向量版验证。双、三向量当前配置与 DPF1 互斥，当前开启 S512 和请求内元数据预取。跨描述符扩展需要
   请求归属、取消和排空协议。通用完成队列仍待实现。
4. **跨请求元数据缓存。** S512 每遍读取 7,928 条 128 B 映射行，4,548
   条唯一。按 971 个描述符的实际地址计算，描述符内相邻重复 2,709 次。
   先评估单行缓存命中能隐藏的延迟，以及模型换代、复位、失败失效规则。
   上述为地址分析，硬件缓存命中率待测。
5. **LunaTile 后端。** [编译子集](../../lunaflux/compiler/lunachip_tile/lower.mbt)
   已含 FP32 拷贝、加、乘，并有[显式有序 BF16 GEMV](../../lunaflux/compiler/lunachip_tile/bf16_gemv.mbt)。
   将路线 2 的存储生命周期与完成事件映射到 [异构 Tile](LUNATILE_HETEROGENEOUS_TILES.md)，
   再扩展通用矩阵、归约和流水线指令。
6. **跨段预取和设备连续生成。** 常驻、突发和链式启动已上板。双向量 Q8 为 114 个窗口、114 次启动，三向量 Q8 为 75 个窗口、96 次启动。跨段双缓冲和 FPGA 自主推进下一 token
   仍需协调主机草稿、EOS、拒绝修正及 KV 可见边界。

## 离 20 tokens/s 还有多少

WB11 双缓冲 Q8 实测 **73.637 ms/输出**，FPGA 66.872 ms，其中矩阵 39.021 ms、非矩阵 27.850 ms。按实测窗口求和，矩阵理想下界 35.029 ms。即使完全隐藏链外时间，仍需至少消除或重叠 12.879 ms 非矩阵工作。后台写回引起的解码等待只剩 0.103 ms，继续优化写回已不足以改变整体预算。[最新预算](evidence/pblaze3-logits-overlap-20261213/costs-v1.json)

上轮三向量 Q8 实测 **74.254 ms/输出**，链 67.684 ms，矩阵 37.992 ms，非矩阵 29.692 ms。按每个实际窗口宽度计算，矩阵理论下界 34.059 ms。即便链外时间为零，也要再重叠或消除至少 13.751 ms 的非矩阵工作。这轮据此选择双缓冲 STORE。相对双向量，同步草稿增加 1.828 ms，另测拒绝修正的降本空间。[实测预算](evidence/pblaze3-triple-local-20261212/costs-v1.json)

双向量 Q8 基线每个已提交 token 为 **78.388 ms**，其中 FPGA 链 73.536 ms，
矩阵 44.297 ms，非矩阵约 29.239 ms。非矩阵内 LOAD 7.064、scratch
GEMV 6.121、STORE 2.470、加载程序 2.795、描述符 2.505 ms。
独占等权重 3.210 ms 包含在矩阵中。整机目标 50 ms，完全隐藏主机时间后
设备仍需省 23.536 ms。三向量节省的字节只影响其中一部分，需同时评估
非矩阵重叠。实板基线的[计时与计数](evidence/pblaze3-matrix-window-20261212/result-v1.json)
和[归档收据](evidence/pblaze3-matrix-window-20261212/RECOVERY.json)固定保留。

此前 150/300 MHz 在已有整机检查点上做两轮物理优化后，最终 WNS −0.714 ns，
最差路径 96.5% 为布线。三向量按 24 拍反馈在当前阵列频率的理想发射
跨度为 34.423 ms。即使完全隐藏主机开销，若非矩阵工作仍串行，至少
还要省 **13.662 ms/输出**。优先推进路线 1 与 2。所有构建、仿真、物理实现
仅在 .191 及其现有 VM 运行。每个新版本均需时序通过后再上板并重跑同一组对照。

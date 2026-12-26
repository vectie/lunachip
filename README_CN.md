<img align="right" src="assets/lunachip.svg" width="88" height="88" alt="LunaChip" />

# LunaChip

[English](README.md)

LunaChip 是 MoonBit 原生的硬件构建及仿真工具链，由两个版本锁定的核心组件组成：

- **LunaWire** 负责硬件描述，运行 MoonBit 展开程序即可生成经过校验的规范 RTL 图。
- **LunaWave** 负责参考仿真，在同一规范图上执行确定性求值与源码级调试。

首个参考设计是 **FluxTile-0**（主机驱动的张量加速器），用来验证从硬件描述、参考仿真、标准 RTL 输出、综合映射到 FPGA 实板运行的完整路径。

> 当前状态：Phase 0 至 Phase 5 已在本地通过全部门禁。Phase 6 并发设备、独立 RTL/形式化完整门禁及 Phase 7 尚未全部关闭，仓库内未宣称流片或硅片指标。详见 [docs/STATUS.md](docs/STATUS.md)。

## 系统定位

~~~mermaid
flowchart LR
    N["LunaNexa<br/>fleet and deployment"] --> F["LunaFlux<br/>serving and execution plans"]
    F --> A["External LunaChip device adapter"]
    A --> C["FluxTile accelerator"]
    W["LunaWire"] --> I["Canonical Luna IR"]
    I --> S["LunaWave"]
    I --> V["SystemVerilog / CIRCT"]
    V --> E["Verilator / Yosys / FPGA / ASIC"]
~~~

LunaWire 与 LunaWave 放在同一仓库并共享一份规范 IR。每当语言语义有变动，参考仿真、结构校验、序列化格式及标准 RTL 输出都必须同步演进，避免工具之间语义漂移。

边界划分很明确：LunaChip 只管硬件生成器 API、规范 IR 序列化、静态结构校验、参考仿真波形、SystemVerilog-2017 / CIRCT 输出、形式化属性导出，以及 FluxTile 参考设计的设备契约。模型加载、分词、批处理、KV-Cache 调度属于上层推理引擎。集群编排属于 LunaNexa 及 LunaFlux。通用 SystemVerilog 解析、外部 EDA 工具本体、PDK 及晶圆流片也不在仓库范围内。

LunaChip 从不导入 LunaFlux 或 LunaNexa。外部适配器由 LunaFlux 侧维护，只消费 LunaChip 发布的命令布局、寄存器映射及能力清单。

## 证据分级

[产品契约](docs/PRODUCT_CONTRACT.md) 将工程证据严格拆分为十个递进等级：构建通过、LunaWave 仿真、独立仿真器差分比对、命名形式化检查、综合映射、FPGA 实板运行、GDS 生成、签核检查、晶圆流片、硅片实测。低级别通过只能宣称对应结论，不能跨级外推。比如仿真通过仅证明参考模型行为，FPGA 实测依然停留在 FPGA 阶段，通用综合也不涵盖物理 RAM 映射或时序签核。

## 核心能力与进展

### Phase 0–5：语言、仿真、RTL 与形式化底座

底层已经稳定并锁定门禁。诊断系统输出带源码区间和语义路径的固定错误码，位宽检查拒绝任何隐式截断、扩展或符号转换。规范 IR 支持 schema v1 到 v4，向后兼容旧版字节级输出，覆盖同步存储、复位转换、参数化元数据以及 CDC 原语。

LunaWave 采用统一的 `0/1/X` 数字值语义，支持上升沿单时钟域和确定性多时钟有理数仿真，具备同步高有效复位、同时提交、周期断言、覆盖点、最小变更轨迹、确定性 VCD 输出以及带摘要校验的回放包。后端生成保守风格的 SystemVerilog-2017 及全节点名称清单，遇到未支持特性即报错退出。

独立工具验证全部以镜像摘要锁定：Verilator 5.050 门禁在组合、时序和同步存储用例上与 LunaWave 逐周期一致超过二十万周期。Yosys 0.68 矩阵覆盖九种存储和 FIFO 形态，SymbiYosys 形式化流程记录了有界安全检查、覆盖目击轨迹以及独立 k-induction 证明。Phase 5 聚合门禁已在单一未改快照上通过全部 832 项原生测试和 9 个子工具门禁。

### Phase 6：FluxTile-0 并发设备（推进中）

参考设计包含可配置 1 至 8 行/列的有符号 INT8 脉动阵列、INT32 累加器、同步 A/B 存储体以及持久化 INT32 结果 SRAM。主机侧围绕双槽位存储拆分出三路并发引擎，通过三客户端共享仲裁总线执行 `LoadA`、`LoadB`、`MatMul`、`StoreC`、`Fence`，使数据搬运和计算捕获能够真正重叠。

目前已经发布逻辑 [Device ABI 1.0](docs/PHASE6_DEVICE_ABI.md) 和 [能力定义](device/capabilities/README.mbt.md)，沿用 draft-0.2 32 字节描述符编码，支持按序退休和显式故障隔离。多组锁定 Verilator 差分回放（涵盖 8x8 随机矩阵、并发握手、DMA 异常恢复和描述符拒收）、Yosys 通用综合以及局部生成/计算桥接 k-induction 证明均已通过。完整设备级形式化门禁仍在收尾。

### FPGA 实板验证与目标板移植

在 **PRX100** 开发板上，INT8 目标已通过 Vivado 2025.2 的 50 MHz 布局布线时序及 BRAM 映射，跑通 UART/BRAM 冒烟、8x8 矩阵以及 W8A8 Qwen 投影块。经过片上缓存、字宽读核、行级预取、结果批量写回和流式描述符多轮优化，完整 K1024 投影块中位耗时从 2.369 ms 降至 0.41775 ms，全部输出与 CPU 参考逐字一致。

同一块板卡上还跑通了 MoonBit 构建的 BF16/FP32 完整 Qwen3-0.6B 单层（涵盖归一化、RoPE、注意力/Softmax、SiLU 及缓存解码）。四通道 FP32 流水线让四 token 核心耗时从 15.36 s 降至 3.46 s，全部 656,960 个回读字与标量参考逐比特一致。

面向 **PBlaze3** 2 GiB PCIe/XDMA 目标卡，仓库已备齐 [移植设计](docs/PBLAZE3_PORT.md)、[到卡调试手册](docs/PBLAZE3_BRINGUP.md)、[前置软件检查](docs/PBLAZE3_SOFTWARE_PREPARATION.md) 以及 [LunaFlux / PBlaze3 契约](docs/LUNAFLUX_PBLAZE3_CONTRACT.md)。完整 Qwen3-0.6B 2 GiB 显存排布已校验，LunaFlux 生成的 LunaTile 程序也在 LunaWave 中跑通，物理板卡实测待硬件到货后补齐。

## 仓库目录

~~~text
ir/                 规范公共硬件 IR
ir/codec/           版本化确定性规范序列化
diagnostics/        稳定错误码、源码区间、路径及修复建议
semantics/          共享数字值及运算语义
wire/               LunaWire 构建 API 及展开阶段校验
wave/               LunaWave 仿真、属性、轨迹、快照及回放
emit/systemverilog/ 标准 SystemVerilog-2017 后端
emit/circt/         可选 CIRCT 文本后端
formal/             属性导出及形式化证据结构
device/             纯描述符编解码及能力契约
designs/flux_tile/  FluxTile-0 宿主驱动张量加速器
cmd/lunachip/       硬件检查及仿真演示 CLI
cmd/lunawave/       回放包校验及运行 CLI
boards/ & targets/  板级约束及目标板构建集成
scripts/            门禁脚本及外部工具锁文件
docs/               产品契约、语义、架构、计划及实证报告
~~~

目录按垂直阶段按需新建，不保留空目录充当已落地模块。

## 快速开始与验证

运行原生检查及测试：

~~~sh
moon info
moon fmt
moon check --target native --deny-warn --warn-list +73
moon test --target native --deny-warn
moon run --target native cmd/lunachip
~~~

常用仿真演示与回放命令：

~~~sh
# 分体存储有符号矩阵演示（输出模型周期数，非物理吞吐）
moon run --target native cmd/lunachip -- matmul-demo

# 完整串行 LoadA/LoadB/MatMul/StoreC/Fence 搬运演示
moon run --target native cmd/lunachip -- portable-demo

# 主机描述符环共享总线演示
moon run --target native cmd/lunachip -- ring-demo

# 执行已保存的回放包并核对停止条件和轨迹摘要（输出目录须为新路径）
moon run --target native cmd/lunawave -- replay INPUT_REPLAY NEW_OUTPUT
~~~

Phase 3（Verilator）和 Phase 4/5（Yosys / SymbiYosys）工具链均通过 OCI 容器按平台和镜像摘要锁定运行，不要求宿主机预先安装全局 EDA 环境：

~~~sh
# Phase 4 完整复现入口
scripts/phase4-gate.sh

# Phase 5 聚合门禁（需传入全新的绝对路径空目录）
moon run --deny-warn scripts/phase5-gate.mbtx -- /absolute/empty-run-root
~~~

## 延伸阅读

| 文档 | 说明 |
|---|---|
| [docs/PRODUCT_CONTRACT.md](docs/PRODUCT_CONTRACT.md) | 产品定义、仓库边界、证据分级及兼容性原则 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 总体架构及模块划分 |
| [docs/SEMANTICS.md](docs/SEMANTICS.md) | 数字值、时钟域、复位及同步存储语义规范 |
| [docs/PLAN.md](docs/PLAN.md) | 分阶段演进计划及验收门槛 |
| [docs/STATUS.md](docs/STATUS.md) | 带实证链接的阶段账本 |
| [docs/DECISIONS.md](docs/DECISIONS.md) | 关键架构及工程决策记录 |
| [docs/RESEARCH.md](docs/RESEARCH.md) | 硬件构建语言及验证方案调研基础 |
| [docs/PHASE6_DEVICE_ABI.md](docs/PHASE6_DEVICE_ABI.md) | FluxTile-0 并发设备逻辑 ABI 1.0 规范 |
| [docs/PBLAZE3_PORT.md](docs/PBLAZE3_PORT.md) | PBlaze3 2 GiB PCIe/XDMA 目标移植方案 |
| [docs/LUNAFLUX_PBLAZE3_CONTRACT.md](docs/LUNAFLUX_PBLAZE3_CONTRACT.md) | LunaFlux 及 PBlaze3 设备适配契约 |

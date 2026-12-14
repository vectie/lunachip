# LunaChip Documentation Index

Start with the top-level overviews in [README.md](../README.md) and [README_CN.md](../README_CN.md).

## Core Specifications

| Document | Scope |
|---|---|
| [PRODUCT_CONTRACT.md](PRODUCT_CONTRACT.md) | Product boundary, ownership limits, ten evidence levels, and compatibility rules |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Core RTL IR center, package layout, allowed dependencies, and backend separation |
| [SEMANTICS.md](SEMANTICS.md) | Digital `0/1/X` values, clock domains, synchronous reset, and memory rules |
| [PLAN.md](PLAN.md) | Phased delivery roadmap and acceptance gates |
| [STATUS.md](STATUS.md) | Evidence-backed phase ledger with dated verification links |
| [DECISIONS.md](DECISIONS.md) | Recorded architecture and engineering decisions |
| [RESEARCH.md](RESEARCH.md) | Hardware construction language and verification background |
| [PERFORMANCE.md](PERFORMANCE.md) | Simulation and hardware performance notes |
| [VCD_VALIDATION.md](VCD_VALIDATION.md) | Deterministic waveform output checks |
| [project/HANDOFF.md](project/HANDOFF.md) | Engineering handoff, build-host split, verification commands, and operational notes |

## Phase Contracts and FluxTile-0

- [PHASE3_CONTRACT.md](PHASE3_CONTRACT.md) and [PHASE3_VALIDATION.md](PHASE3_VALIDATION.md) cover conservative SystemVerilog emission and Verilator differential replay.
- [PHASE4_CONTRACT.md](PHASE4_CONTRACT.md), [PHASE4_SYNTHESIS.md](PHASE4_SYNTHESIS.md), and [PHASE4_TOOLCHAIN.md](PHASE4_TOOLCHAIN.md) specify pinned Yosys synthesis and SymbiYosys formal gates.
- [PHASE5_CONTRACT.md](PHASE5_CONTRACT.md) and [PHASE5_CDC_PRIMITIVES.md](PHASE5_CDC_PRIMITIVES.md) define multi-clock domains, synchronizers, toggle handshakes, and async FIFOs.
- [PHASE6_DEVICE_ABI.md](PHASE6_DEVICE_ABI.md), [PHASE6_IMPLEMENTATION.md](PHASE6_IMPLEMENTATION.md), and [PHASE6_FORMAL.md](PHASE6_FORMAL.md) specify the FluxTile-0 concurrent device ABI, build slices, and formal obligations.
- [PHASE7_FPGA_TARGET.md](PHASE7_FPGA_TARGET.md) tracks physical FPGA target gates.

## Board Targets and Integration

- **PRX100**: [PRX100_BOARD_CONTRACT.md](PRX100_BOARD_CONTRACT.md), [PRX100_DDR_CORE_CONTRACT.md](PRX100_DDR_CORE_CONTRACT.md), and [PRX100_QWEN_LAYER.md](PRX100_QWEN_LAYER.md).
- **PBlaze3**: [PBLAZE3_PORT.md](PBLAZE3_PORT.md), [PBLAZE3_BRINGUP.md](PBLAZE3_BRINGUP.md), [PBLAZE3_OPTIMIZATION_STATUS.md](PBLAZE3_OPTIMIZATION_STATUS.md), and [PBLAZE3_WORKSTATION_191.md](PBLAZE3_WORKSTATION_191.md).
- **LunaFlux adapter boundary**: [LUNAFLUX_PBLAZE3_CONTRACT.md](LUNAFLUX_PBLAZE3_CONTRACT.md) and [LUNATILE_HETEROGENEOUS_TILES.md](LUNATILE_HETEROGENEOUS_TILES.md).

## ADRs and Sealed Evidence

Target-specific Architecture Decision Records live alongside the top-level docs under `ADR_PRX100_*.md` and `ADR_PBLAZE3_*.md`. Dated campaign logs, tool digests, and immutable proof reports live in `docs/evidence/`.

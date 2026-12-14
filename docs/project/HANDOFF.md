# LunaChip Engineering Handoff

## Entry Points

Read these files before changing code or claims:

1. [README.mbt.md](../../README.mbt.md) (symlinked as [README.md](../../README.md)) and [README_CN.md](../../README_CN.md) for current milestone status and quick commands.
2. [AGENTS.md](../../AGENTS.md) for repository rules, coding limits, and artifact retention policies.
3. [PRODUCT_CONTRACT.md](../PRODUCT_CONTRACT.md) for ownership boundaries and the ten cumulative evidence levels.
4. [ARCHITECTURE.md](../ARCHITECTURE.md) and [SEMANTICS.md](../SEMANTICS.md) for package dependencies, canonical IR, and simulation rules.
5. [STATUS.md](../STATUS.md) and [PLAN.md](../PLAN.md) for the active phase ledger and open Phase 6/7 gates.

Key CLI entry packages live under `cmd/lunachip/` (inspection and simulation demos), `cmd/lunawave/` (saved replay verification), `cmd/prx100*/` (PRX100 target builders), and `cmd/pblaze3*/` (PBlaze3 target builders and host tools).

## Build Host and Workspace Split

Per [AGENTS.md](../../AGENTS.md), the Mac workspace is for reading, editing, and file transport only. Execute builds, type checks, tests, simulations, container gates, and Vivado jobs on `192.168.2.191` or its existing build VM. Keep active compiler and Verilator caches on that host's NVMe, and place verified recovery archives on its archive HDD. Do not recreate a local compiler cache or validation VM on the Mac.

Workstation setup and board access notes are recorded in [PBLAZE3_WORKSTATION_191.md](../PBLAZE3_WORKSTATION_191.md) and [PBLAZE3_BRINGUP.md](../PBLAZE3_BRINGUP.md).

## Verification Commands

Run these checks on the build host at phase boundaries or before merging:

```sh
moon info
moon fmt
moon check --target native --deny-warn --warn-list +73
moon test --target native --deny-warn
```

Common simulation and replay checks:

```sh
moon run --target native cmd/lunachip
moon run --target native cmd/lunachip -- matmul-demo
moon run --target native cmd/lunachip -- portable-demo
moon run --target native cmd/lunachip -- ring-demo
moon run --target native cmd/lunawave -- replay INPUT_REPLAY NEW_OUTPUT
```

`cmd/lunawave -- replay` refuses to reuse an existing output directory. Always pass a fresh path for `NEW_OUTPUT`.

Pinned external EDA gates run inside OCI containers referenced by digest in `scripts/`:

```sh
scripts/phase4-gate.sh
moon run --deny-warn scripts/phase5-gate.mbtx -- /absolute/empty-run-root
```

## Operational and Design Pitfalls

- **Boundary isolation**: LunaChip must never import LunaFlux, LunaNexa, MoonGate, or other MoonSuite repositories. External adapters consume published device ABI and capability contracts from `device/`.
- **Canonical IR independence**: Keep `ir/` free of dependencies on `wire/` or `wave/`. SystemVerilog and CIRCT emitters are backends, never the semantic source of truth.
- **Strict hardware semantics**: Reject zero/negative widths, implicit truncation or sign casts, multiple drivers, combinational cycles, and unguarded cross-domain transfers instead of guessing.
- **Evidence wording**: Never extrapolate across evidence levels. Simulation results do not prove FPGA behavior, generic Yosys synthesis does not establish physical RAM mapping or timing closure, and FPGA execution does not support ASIC or silicon claims.
- **Sealed archives**: Treat archived runs in `docs/evidence/` as immutable, including failed attempts. Consult `docs/evidence/storage-cleanup-20261008.json` when locating moved historical artifacts.
- **File size limit**: Keep MoonBit source files below 500 lines. Any file exceeding 800 lines needs an ADR.

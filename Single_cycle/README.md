# RV32I Single-Cycle Core (Single_cycle)

This repository contains a compact RV32I single-cycle CPU core (Verilog) with automated verification artifacts and simple simulation scripts. It is intended as a starting point for upgrades such as pipelining, caches, and interrupts.

Quick layout
- `hdl/` — Verilog RTL for the processor (top-level `top_wrapper.v`, `single_core.v`, datapath and controllers).
- `tb/` — testbench sources used for simulation.
- `sim/` — simulation scripts and work directory file lists.
- `sw/` — helper software and golden-output generator scripts.

Prerequisites
- Questa/ModelSim or any other Verilog simulator (e.g. Verilator for a C++-based flow).
- Python 3 (used by `sw/riscv_input_golden_output_gen.py`).

Common tasks
- Run the default simulator flow (uses `work/qrun_bash.sh` by default):

```bash
make sim
```

- Run Questa directly (if you have it installed):

```bash
make sim_questa
```

- Build/run a Verilator-based flow (requires a C++ testbench):

```bash
make sim_verilator
```

- Generate golden inputs/outputs used by the testbench (software helper):

```bash
python3 sw/riscv_input_golden_output_gen.py --test full
```

Makefile targets
- `all` / `sim`: Default target, runs the vendor script `work/qrun_bash.sh` (recommended for local dev if you use Questa).
- `sim_questa`: Explicit Questa flow (`vlib`, `vlog`, `vsim`).
- `sim_verilator`: Placeholder target to show how to run Verilator-based builds (requires an appropriate C++ testbench).
- `gen_golden`: Runs the Python golden-trace generator.
- `clean`: Removes simulation artifacts.

Recommended next steps
- Replace direct hierarchical signal checks in `tb/tb_top.v` with a scoreboard-based interface so the TB remains resilient to RTL refactors (important before pipelining).
- Change `hdl/d_mem.v` combinational read to a registered output to model memory latency (required for cache modeling later).
- Add SystemVerilog Assertions (`sim/asserts.sv`) to capture ISA invariants.

If you want, I can scaffold the SVA file and a scoreboard TB next.

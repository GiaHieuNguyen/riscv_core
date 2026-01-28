SHELL := /bin/bash

# Simulation tools and filelists
FILELIST := sim/work/filelist_rtl.f
QRUN := ../work/qrun_bash.sh

.PHONY: all sim sim_questa sim_verilator gen_golden clean help

all: sim

# Default: use existing vendor script (recommended if you use Questa locally)
sim:
	@if [ -x "$(QRUN)" ]; then \
		bash $(QRUN); \
	else \
		echo "Vendor run script '$(QRUN)' not found or not executable; try 'make sim_questa' or 'make sim_verilator'"; exit 1; \
	fi

# Explicit Questa flow (requires Questa/ModelSim installed)
sim_questa:
	@echo "Running Questa flow (from sim/work)..."
	@cd sim/work && vlib work || true
	@cd sim/work && vlog -f filelist_rtl.f
	@cd sim/work && vsim -c -do "run -all; quit"

# Verilator flow (placeholder: requires a C++ testbench and Verilator installed)
sim_verilator:
	@echo "Verilator build placeholder: adjust this target to point at your C++ TB and top module"
	@verilator --version >/dev/null 2>&1 || { echo "Verilator not found"; exit 1; }
	@echo "Configure Verilator target in Makefile before using this target."

# Regenerate golden inputs/outputs used by the TB
gen_golden:
	@python3 sw/riscv_input_golden_output_gen.py --test full

clean:
	@rm -rf work transcript vsim.wlf sim/work/*.log obj_dir

help:
	@echo "Available targets:"; \
	echo "  make sim           # run vendor script (work/qrun_bash.sh)"; \
	echo "  make sim_questa    # compile & run using Questa/ModelSim"; \
	echo "  make sim_verilator # build with Verilator (needs C++ TB)"; \
	echo "  make gen_golden    # regenerate golden inputs/outputs (python)"; \
	echo "  make clean         # clean sim artifacts"

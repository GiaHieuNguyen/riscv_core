# CORE.md

## 1. Project Overview

This project implements a 5-stage pipelined RV32I-like core in:

- `hdl/core.v`

The integration top is:

- `hdl/top_wrapper.v`

`top_wrapper` instantiates:

- `core` (pipeline CPU)
- `instr_mem` (instruction memory, initialized from `sim/tb/riscv_test.hex`)
- `d_mem` (data memory with byte/halfword/word write strobes)


## 2. Core Architecture

The core is organized as a classic 5-stage pipeline:

1. IF (fetch + predictor lookup)
2. ID (decode + register read + branch compare/resolution)
3. EX (ALU execute / address generation)
4. MEM (data memory access)
5. WB (register writeback)

Pipeline registers:

- IF/ID: `pc_out_if`, `instr_out_if`, prediction metadata (`pred_taken_out_if`, `pred_target_out_if`)
- ID/EX: decoded control buses + operands (`ex_bus_id`, `m_bus_id`, `wb_bus_id`, `rs1_data_id`, `rs2_data_id`, `imm_ext_id`)
- EX/MEM: ALU result, store data, memory/writeback control (`alu_result_ex`, `wr_data_ex`, `m_bus_ex`, `wb_bus_ex`)
- MEM/WB: load/ALU/link values + wb control (`load_data_wb`, `alu_result_wb`, `pc_plus4_wb`, `wb_bus_wb`)

Writeback selection:

- `result = pc_plus4_wb` for jump-link writes
- `result = load_data_wb` for loads
- `result = alu_result_wb` otherwise


## 3. Hazard Handling

### 3.1 Data Hazards

Implemented mechanisms:

- EX/WB to ID forwarding for branch/jalr source operands:
  - `rs1_data_if_fw`, `rs2_data_if_fw`
- EX/WB to EX forwarding for ALU operands:
  - `forwardA_sel`, `forwardB_sel`
- Load-use stall:
  - `load_use_hazard` detects when IF/ID uses a register being loaded in ID/EX
- ID-stage control dependency stall (branch/jalr):
  - `control_dep_hazard` detects IF/ID branch/jalr dependency on current ID/EX writer
- Unified stall:
  - `stall = load_use_hazard | control_dep_hazard`

Bubble behavior:

- On `stall`, IF/ID is held and ID/EX is forced to a NOP bubble.

Important fix applied:

- ID/EX now captures forwarded ID operands (`rs1_data_if_fw`, `rs2_data_if_fw`) instead of raw register file outputs.  
  This fixes same-edge RAW timing issues that caused wrong ALU results (for example `sub x4, x2, x1` observed as `10` instead of `5`).

### 3.2 Control Hazards

Implemented mechanisms:

- Branch compare moved to ID stage (`branch` module uses forwarded ID operands)
- `jal`/`jalr` target resolution in ID stage
- IF-stage prediction with direct-mapped BTB + 2-bit saturating counters:
  - `BTB_ENTRIES = 16`
- Mispredict detection using predicted-vs-actual taken/target
- Redirect and flush:
  - `redirect_id` updates PC to actual target
  - `flush_ifid` inserts NOP into IF/ID on mispredict

PC update priority:

1. Redirect target on mispredict
2. Predicted next PC
3. Hold on stall


## 4. Testbench (sim/tb/tb_top.v)

### 4.1 Inputs to Verification Flow

- Program image: `sim/tb/riscv_test.hex` (loaded by `instr_mem`)
- Golden reference: `sim/tb/golden_trace.csv`
- Clock/reset generated in TB

### 4.2 DUT Outputs Observed by TB

From `top_wrapper`:

- `MemRead`, `MemWrite`
- `instr`
- `data_out` (read data from dmem)
- `WD` (store write data)

Internal monitored signals (hierarchical):

- WB commit signals (`RegWrite_wb`, `write_reg_out_wb`, `result`)
- Store event signals (`alu_result`, `wr_strb`)
- Pipeline control health (`stall`, `flush_ifid`, `redirect_id`, BTB hit)

### 4.3 Checking Strategy

The TB uses a commit/store scoreboard (event-sequence based):

- Parse `golden_trace.csv`
- Build expected WB event sequence:
  - expected `(rd, wb_data)` entries for every architectural register write
- Build expected store event sequence:
  - expected `(address, wr_strb)` entries for each store
- During simulation:
  - compare each observed WB event in order
  - compare each observed store event in order

Additional assertions:

- `x0` must always remain zero
- stall-hold checks for PC and IF/ID instruction

Pass condition:

- End when expected WB and store events are all seen
- Fail on any mismatch or timeout


## 5. Testcases Covered (sim/tb/program.S)

The current assembly test includes:

- Integer ALU ops (R-type): `add/sub/and/or/xor/sll/srl/sra/slt/sltu`
- I-type ALU immediates: `addi/slti/sltiu/xori/ori/andi/slli/srli/srai`
- Stores: `sw/sb/sh`
- Loads with sign/zero extension: `lw/lb/lh/lbu/lhu`
- Branches: taken and not-taken (`beq`, `bne`)
- Jumps: `jal`, `jalr`
- U-type: `lui`, `auipc`
- NOP padding (`addi x0,x0,0`)


## 6. Main Errors We Hit and Fixes

### Error A: Compile-time register declaration conflict

Symptom:

- `Undefined variable: m_bus_ex / wb_bus_ex`
- then redeclaration conflict in same scope

Root cause:

- Declaration/use ordering and duplicate declarations during refactor.

Fix:

- Keep a single declaration site for `m_bus_ex` and `wb_bus_ex` before use.

### Error B: Wrong early writeback values (functional mismatch)

Symptom:

- Early WB mismatches such as expected `0x00000005` but got `0x0000000a`.

Root cause:

- ID/EX latched raw register-file outputs on same edge as WB update, creating a same-cycle RAW timing hole.

Fix:

- Latch forwarded ID operands into ID/EX:
  - `rs1_data_id <= rs1_data_if_fw`
  - `rs2_data_id <= rs2_data_if_fw`

### Error C: Control dependency issue for ID-resolved branch/jalr

Symptom:

- Wrong redirect behavior when branch/jalr depended on result still in ID/EX.

Root cause:

- Branch/jalr resolved in ID without stalling when source register came from the immediately previous not-yet-forwardable stage.

Fix:

- Add `control_dep_hazard` and include it in `stall`.

### Error D: TB “early check”/false failures in looping region

Symptom:

- Stall-hold assertion failures and many “unexpected WB/STORE” events after golden sequence.

Root cause:

- Stall-hold sampled with same-cycle stall instead of previous-cycle context.
- Program has loop behavior; TB kept treating post-golden events as errors.

Fix:

- Use `prev_stall` for aligned stall-hold checking.
- Bound WB/store checks to expected event counts and finish once all expected events are consumed.


## 7. How to Run

From `sim/work`:

```bash
bash qrun_bash.sh vlg
bash qrun_bash.sh vsm
```

Expected successful end message:

- `PASS: commit/store scoreboard matched golden_trace events`

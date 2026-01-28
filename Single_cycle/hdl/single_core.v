module single_core (
    input           clk,
    input           rst_n,
    input   [31:0]  instr,      // From instr mem
    input   [31:0]  RD,         // Data memory read data
    output  [31:0]  WD,
    output  [31:0]  pc,   
    output  [31:0]  alu_result,
    output          MemWrite,
    output  [3:0]   wr_strb,
    output          MemRead
);
    wire    [2:0]   imm_src;
    wire    [1:0]   ALUOp;
    wire    [3:0]   ALU_Ctrl;
    wire            ALUSrc;
    wire            MemtoReg;
    wire            RegWrite;
    wire            Jump;

    controller u_controller (
        .opcode     (instr[6:0]),
        .funct3     (instr[14:12]),
        .funct7     (instr[31:25]),
        .ALUSrc     (ALUSrc),
        .imm_src    (imm_src),
        .MemtoReg   (MemtoReg),
        .RegWrite   (RegWrite),
        .MemRead    (MemRead),
        .MemWrite   (MemWrite),
        .Jump       (Jump),
        .ALUOp      (ALUOp),
        .ALU_Ctrl   (ALU_Ctrl)
    );

    data_path u_data_path (
        .clk        (clk),
        .rst_n      (rst_n),
        .imm_src    (imm_src),
        .ALUSrc     (ALUSrc),
        .MemtoReg   (MemtoReg),
        .RegWrite   (RegWrite),
        .Jump       (Jump),
        .ALU_Ctrl   (ALU_Ctrl),
        .instr      (instr),
        .pc         (pc),
        .alu_result (alu_result),
        .wr_data    (WD),
        .wr_strb    (wr_strb),
        .rd_data    (RD)
    );
endmodule
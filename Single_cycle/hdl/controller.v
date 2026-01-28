module controller (
    input       [6:0]   opcode,
    input       [2:0]   funct3,
    input       [6:0]   funct7,
    output              ALUSrc,
    output      [2:0]   imm_src,
    output              MemtoReg,
    output              RegWrite,
    output              MemRead,
    output              MemWrite,
    output              Jump,
    output      [1:0]   ALUOp,
    output      [3:0]   ALU_Ctrl
);
    wire funct7_5;
    assign funct7_5 = funct7[5];

    main_decoder u_main_decoder (
        .opcode(opcode),
        .ALUSrc(ALUSrc),
        .imm_src(imm_src),
        .MemtoReg(MemtoReg),
        .RegWrite(RegWrite),
        .MemRead(MemRead),
        .MemWrite(MemWrite),
        .Jump(Jump),
        .ALUOp(ALUOp)
    );

    ALU_decoder u_ALU_decoder (
        .ALUOp(ALUOp),
        .funct3(funct3),
        .funct7_5(funct7_5),
        .ALU_Ctrl(ALU_Ctrl)
    );
endmodule 
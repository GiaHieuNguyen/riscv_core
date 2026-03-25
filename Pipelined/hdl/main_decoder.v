module main_decoder (
    input   [6:0]  opcode,
    output         ALUSrc,      // control multiplexer into rs2 of ALU
    output  [2:0]  imm_src,
    output         MemtoReg,
    output         RegWrite,
    output         MemRead,
    output         MemWrite,
    output         Jump,
    output  [1:0]  ALUOp        // Into ALU_decoder
);
    reg [10:0] control_signals;
    assign {ALUSrc, imm_src, MemtoReg, RegWrite, MemRead, MemWrite, Jump, ALUOp} = control_signals;
    always @(opcode) begin
        case (opcode)
            7'b0110011: control_signals = 11'b0_000_0_1_0_0_0_10; // R-type
            7'b0000011: control_signals = 11'b1_000_1_1_1_0_0_00; // Load
            7'b0100011: control_signals = 11'b1_001_0_0_0_1_0_00; // Store
            7'b1100011: control_signals = 11'b0_010_0_0_0_0_0_01; // Branch
            7'b0010011: control_signals = 11'b1_000_0_1_0_0_0_11; // I-type ALU
            7'b1101111: control_signals = 11'b0_011_0_1_0_0_1_00; // JAL
            7'b1100111: control_signals = 11'b1_000_0_1_0_0_1_00; // JALR
            7'b0110111: control_signals = 11'b1_100_0_1_0_0_0_00; // LUI
            7'b0010111: control_signals = 11'b1_100_0_1_0_0_0_00; // AUIPC
            default:    control_signals = 11'b0_000_0_0_0_0_0_00; // Default NOP
        endcase
    end

endmodule 
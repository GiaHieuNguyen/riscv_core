module ALU (
    input       [3:0]   ALU_Ctrl,
    input       [31:0]  rs1,
    input       [31:0]  rs2,
    output reg  [31:0]  ALU_result,
    output              zero
);
    always @(*) begin
        case (ALU_Ctrl)
            4'b0010: ALU_result = rs1 + rs2;                                        // ADD
            4'b0110: ALU_result = rs1 - rs2;                                        // SUB
            4'b0000: ALU_result = rs1 & rs2;                                        // AND
            4'b0001: ALU_result = rs1 | rs2;                                        // OR
            4'b0011: ALU_result = rs1 ^ rs2;                                        // XOR
            4'b0100: ALU_result = rs1 << rs2[4:0];                                  // SLL
            4'b0101: ALU_result = rs1 >> rs2[4:0];                                  // SRL
            4'b0111: ALU_result = ($signed(rs1) < $signed(rs2)) ? 32'b1 : 32'b0;    // SLT
            4'b1001: ALU_result = (rs1 < rs2) ? 32'b1 : 32'b0;                      // SLTU
            4'b1101: ALU_result = $signed(rs1) >>> rs2[4:0];                        // SRA
            default: ALU_result = 32'b0;                                            // Default case
        endcase
    end
    assign zero = (ALU_result == 32'b0) ? 1'b1 : 1'b0;
endmodule
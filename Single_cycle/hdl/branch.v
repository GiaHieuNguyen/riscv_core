module branch (
    input   [31:0]  rs1,
    input   [31:0]  rs2,
    input           branch,
    input   [2:0]   funct3,
    output  reg     branch_taken
);
    always @(*) begin
        if (branch) begin
            case (funct3)
                3'b000: branch_taken = (rs1 == rs2) ? 1'b1 : 1'b0; // BEQ
                3'b001: branch_taken = (rs1 != rs2) ? 1'b1 : 1'b0; // BNE
                3'b100: branch_taken = ($signed(rs1) < $signed(rs2)) ? 1'b1 : 1'b0; // BLT
                3'b101: branch_taken = ($signed(rs1) >= $signed(rs2)) ? 1'b1 : 1'b0; // BGE
                3'b110: branch_taken = (rs1 < rs2) ? 1'b1 : 1'b0; // BLTU
                3'b111: branch_taken = (rs1 >= rs2) ? 1'b1 : 1'b0; // BGEU
                default: branch_taken = 1'b0; // Default case
            endcase
        end else begin
            branch_taken = 1'b0;
        end
    end
endmodule
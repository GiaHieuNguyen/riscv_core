module ALU_decoder (
    input       [1:0]   ALUOp,       
    input       [2:0]   funct3,      
    input               funct7_5,    
    output reg  [3:0]   ALU_Ctrl     
);
// localparam ADD = 4'b0000;
// localparam SUB = 4'b1000;
// localparam AND = 4'b0111;
// localparam OR  = 4'b0110;
// localparam XOR = 4'b0100;
// localparam SLL = 4'b0001;
// localparam SRL = 4'b0101;
begin
    always @(*) begin
        case (ALUOp)
            2'b00: ALU_Ctrl = 4'b0010; // Load/Store: ADD
            2'b01: ALU_Ctrl = 4'b0110; // Branch: SUB
            2'b10: begin // R-type instructions
                case ({funct7_5, funct3})
                    4'b0000: ALU_Ctrl = 4'b0010; // ADD
                    4'b1000: ALU_Ctrl = 4'b0110; // SUB
                    4'b0111: ALU_Ctrl = 4'b0000; // AND
                    4'b0110: ALU_Ctrl = 4'b0001; // OR
                    4'b0100: ALU_Ctrl = 4'b0011; // XOR
                    4'b0001: ALU_Ctrl = 4'b0100; // SLL
                    4'b0101: ALU_Ctrl = 4'b0101; // SRL
                    4'b0010: ALU_Ctrl = 4'b0111; // SLT
                    4'b0011: ALU_Ctrl = 4'b1001; // SLTU
                    4'b1101: ALU_Ctrl = 4'b1101; // SRA (funct7_5 = 1; funct3 = 101)
                    default: ALU_Ctrl = 4'b1111; 
                endcase
            end
            2'b11: begin // I-type ALU instructions
                case (funct3)
                    3'b000: ALU_Ctrl = 4'b0010; // ADDI
                    3'b010: ALU_Ctrl = 4'b0111; // SLTI
                    3'b011: ALU_Ctrl = 4'b1001; // SLTIU
                    3'b100: ALU_Ctrl = 4'b0011; // XORI
                    3'b110: ALU_Ctrl = 4'b0001; // ORI
                    3'b111: ALU_Ctrl = 4'b0000; // ANDI
                    3'b001: ALU_Ctrl = 4'b0100; // SLLI
                    3'b101: ALU_Ctrl = (funct7_5 ? 4'b1101 : 4'b0101); // SRAI/SRLI
                    default: ALU_Ctrl = 4'b1111;
                endcase
            end
            default: ALU_Ctrl = 4'b1111; 
        endcase
    end
end
endmodule
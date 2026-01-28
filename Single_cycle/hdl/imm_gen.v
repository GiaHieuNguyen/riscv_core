module imm_gen (
    input      [31:7] instr  ,
    input      [2:0]  immsrc ,
    output reg [31:0] immext
);

always @(immsrc, instr) begin
    case(immsrc)
        3'b000:   immext = {{20{instr[31]}}, instr[31:20]}                                ; //I_type
        3'b001:   immext = {{20{instr[31]}}, instr[31:25], instr[11:7]}                   ; //S_type 
        3'b010:   immext = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0}   ; //B_type 
        3'b011:   immext = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0} ; //J_type 
        3'b100:   immext = {instr[31:12], 12'b0}                                          ; //U_type
        default:  immext = 0                                                              ;
    endcase
end

endmodule
module data_path (
    input               clk,
    input               rst_n,
    input       [2:0]   imm_src,
    input               ALUSrc,
    input               MemtoReg,
    input               RegWrite,
    input               Jump,
    input       [3:0]   ALU_Ctrl,
    input       [31:0]  instr,
    output reg  [31:0]  pc,
    output      [31:0]  alu_result,
    output      [31:0]  wr_data,
    output reg  [3:0]   wr_strb,
    input       [31:0]  rd_data
);
    wire [7:0]  load_byte = (alu_result[1:0] == 2'b00) ? rd_data[7:0]  :
                            (alu_result[1:0] == 2'b01) ? rd_data[15:8] :
                            (alu_result[1:0] == 2'b10) ? rd_data[23:16]:
                                                     rd_data[31:24];

    wire [15:0] load_half = (alu_result[1] == 1'b0) ? rd_data[15:0] : rd_data[31:16];

    wire [31:0] load_ext =  (instr[14:12] == 3'b000) ? {{24{load_byte[7]}}, load_byte} : // LB
                            (instr[14:12] == 3'b001) ? {{16{load_half[15]}}, load_half} : // LH
                            (instr[14:12] == 3'b100) ? {24'b0, load_byte} :               // LBU
                            (instr[14:12] == 3'b101) ? {16'b0, load_half} :               // LHU
                                                       rd_data;                          // LW

    wire [31:0] imm_ext;
    wire [31:0] rs1_data;
    wire [31:0] rs2_data;
    wire        zero_flag;
    wire        branch_taken;
    wire [31:0] result;

    // Program Counter
    wire [31:0] pc_next;
    wire [31:0] pc_target;
    wire [31:0] pc_plus4;
    wire JALR_target = Jump & (imm_src == 3'b0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            pc <= 32'b0;
        else
            pc <= pc_next; 
    end
    assign pc_plus4 = pc + 4; 
    assign pc_target = JALR_target ? ((rs1_data + imm_ext) & ~1) : (pc + imm_ext); 
    assign pc_next = (branch_taken | Jump) ? pc_target : pc_plus4;

    // Immediate Generator
    imm_gen u_imm_gen (
        .instr(instr[31:7]),
        .immsrc(imm_src),
        .immext(imm_ext)
    );

    // Register File 
    reg_file u_reg_file (
        .clk    (clk),
        .rst_n  (rst_n),
        .A1     (instr[19:15]), // rs1
        .A2     (instr[24:20]), // rs2
        .A3     (instr[11:7]),  // rd
        .WD3    (result),
        .WE3    (RegWrite),
        .RD1    (rs1_data),
        .RD2    (rs2_data)
    );

    // ALU 
    ALU u_alu (
        .rs1(rs1_data),
        .rs2(ALUSrc ? imm_ext : rs2_data),
        .ALU_Ctrl(ALU_Ctrl),
        .ALU_result(alu_result),
        .zero(zero_flag)
    );

    branch u_branch (
        .rs1(rs1_data),
        .rs2(rs2_data),
        .branch((instr[6:0] == 7'b1100011) ? 1'b1 : 1'b0),
        .funct3(instr[14:12]),
        .branch_taken(branch_taken) 
    );

    assign result = MemtoReg ? load_ext : (Jump ? pc_plus4 : alu_result);
    assign wr_data = rs2_data;
    always @(*) begin
        case(instr[14:12])
            3'b000: begin
                case (alu_result[1:0])          // SB
                    2'b00: wr_strb = 4'b0001; 
                    2'b01: wr_strb = 4'b0010; 
                    2'b10: wr_strb = 4'b0100;
                    2'b11: wr_strb = 4'b1000;
                    default: wr_strb = 4'b0000;
            endcase
            end
            3'b001: begin
                case (alu_result[1])            // SH
                    1'b0: wr_strb = 4'b0011; 
                    1'b1: wr_strb = 4'b1100;
                    default: wr_strb = 4'b0000;
                endcase
            end
            3'b010: wr_strb = 4'b1111;          // SW
            default: wr_strb = 4'b0000;
        endcase
    end
endmodule
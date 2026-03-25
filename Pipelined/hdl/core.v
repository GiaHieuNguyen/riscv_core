module core (
    input               clk,
    input               rst_n,
    input       [31:0]  instr,
    output reg  [31:0]  pc,
    output reg  [31:0]  alu_result_ex,
    output reg  [31:0]  wr_data_ex,
    output reg  [3:0]   wr_strb,
    output              MemRead_out,
    output              MemWrite_out,
    input       [31:0]  rd_data
);
    localparam ex_width    = 9;
    localparam m_width     = 2;
    localparam wb_width    = 3;
    localparam BTB_ENTRIES = 16;
    localparam BTB_IDX_W   = 4;
    localparam BTB_TAG_W   = 32 - BTB_IDX_W - 2;

    reg  [1:0]  forwardA_sel;
    reg  [1:0]  forwardB_sel;
    reg         load_use_hazard;
    reg         control_dep_hazard;
    reg         use_rs1_if;
    reg         use_rs2_if;

    wire        ALUSrc;
    wire        MemRead;
    wire        MemWrite;
    wire        MemtoReg;
    wire        RegWrite;
    wire        Jump;
    wire [1:0]  ALUOp;
    wire [2:0]  imm_src;
    wire [3:0]  ALU_Ctrl;
    wire [31:0] imm_ext;
    wire [31:0] rs1_data;
    wire [31:0] rs2_data;
    wire [31:0] alu_result;
    wire        zero_flag;
    wire        branch_taken;
    wire [31:0] result;

    // Pipeline registers and wires
    wire                    stall;
    wire    [31:0]          pc_in_if, instr_in_if;
    wire    [ex_width-1:0]  ex_bus = {ALUSrc, ALU_Ctrl, Jump, imm_src};
    wire    [m_width-1:0]   m_bus = {MemRead, MemWrite};
    wire    [wb_width-1:0]  wb_bus = {RegWrite, MemtoReg, Jump};

    reg     [4:0]           write_reg_out_id;
    reg     [31:0]          pc_out_if, pc_out_id, instr_out_if,
                            rs1_data_id, rs2_data_id, imm_ext_id,
                            instr_out_id;
    reg     [ex_width-1:0]  ex_bus_id;
    reg     [m_width-1:0]   m_bus_id;
    reg     [wb_width-1:0]  wb_bus_id;

    // IF/ID prediction metadata
    reg                     pred_taken_out_if;
    reg     [31:0]          pred_target_out_if;

    // BTB + 2-bit predictor tables
    reg                     btb_valid   [0:BTB_ENTRIES-1];
    reg     [BTB_TAG_W-1:0] btb_tag     [0:BTB_ENTRIES-1];
    reg     [31:0]          btb_target  [0:BTB_ENTRIES-1];
    reg     [1:0]           btb_ctr     [0:BTB_ENTRIES-1];

    wire [4:0] rs1_idx_if = instr_out_if[19:15];
    wire [4:0] rs2_idx_if = instr_out_if[24:20];
    wire [4:0] rs1_idx_id = instr_out_id[19:15];
    wire [4:0] rs2_idx_id = instr_out_id[24:20];

    wire [6:0] opcode_if = instr_out_if[6:0];
    wire is_branch_if = (opcode_if == 7'b1100011);
    wire is_jal_if    = (opcode_if == 7'b1101111);
    wire is_jalr_if   = (opcode_if == 7'b1100111);
    wire is_control_if = is_branch_if | is_jal_if | is_jalr_if;

    // Unpack registered control buses for use in ID/EX and later stages
    wire        ALUSrc_id;
    wire [3:0]  ALU_Ctrl_id;
    wire        Jump_id;
    wire [2:0]  imm_src_id;
    assign {ALUSrc_id, ALU_Ctrl_id, Jump_id, imm_src_id} = ex_bus_id;

    wire        MemRead_id;
    wire        MemWrite_id;
    assign {MemRead_id, MemWrite_id} = m_bus_id;

    wire        RegWrite_id;
    wire        MemtoReg_id;
    wire        Jump_wbsel_id;
    assign {RegWrite_id, MemtoReg_id, Jump_wbsel_id} = wb_bus_id;

    reg [2:0]           funct3_ex;
    reg [m_width-1:0]   m_bus_ex;
    reg [wb_width-1:0]  wb_bus_ex;
    reg [4:0]           write_reg_out_ex;
    reg [31:0]          pc_plus4_ex;

    wire MemRead_ex, MemWrite_ex;
    wire RegWrite_ex, MemtoReg_ex, Jump_wbsel_ex;
    assign {MemRead_ex, MemWrite_ex} = m_bus_ex;
    assign {RegWrite_ex, MemtoReg_ex, Jump_wbsel_ex} = wb_bus_ex;

    reg [31:0] load_data_wb, alu_result_wb;
    reg [31:0] pc_plus4_wb;
    reg [4:0]  write_reg_out_wb;
    wire RegWrite_wb, MemtoReg_wb, Jump_wbsel_wb;
    reg [wb_width-1:0] wb_bus_wb;
    assign {RegWrite_wb, MemtoReg_wb, Jump_wbsel_wb} = wb_bus_wb;

    wire [31:0] load_byte_word = rd_data;
    wire [7:0]  load_byte = (alu_result_ex[1:0] == 2'b00) ? load_byte_word[7:0]  :
                            (alu_result_ex[1:0] == 2'b01) ? load_byte_word[15:8] :
                            (alu_result_ex[1:0] == 2'b10) ? load_byte_word[23:16]:
                                                             load_byte_word[31:24];

    wire [15:0] load_half = (alu_result_ex[1] == 1'b0) ? load_byte_word[15:0] : load_byte_word[31:16];

    wire [31:0] load_data_mem = (funct3_ex == 3'b000) ? {{24{load_byte[7]}}, load_byte} : // LB
                                (funct3_ex == 3'b001) ? {{16{load_half[15]}}, load_half} : // LH
                                (funct3_ex == 3'b100) ? {24'b0, load_byte} :                // LBU
                                (funct3_ex == 3'b101) ? {16'b0, load_half} :                // LHU
                                                        load_byte_word;                       // LW

    wire [31:0] ex_stage_wb_value = MemtoReg_ex  ? load_data_mem :
                                    Jump_wbsel_ex ? pc_plus4_ex   :
                                                    alu_result_ex;

    wire [31:0] rs1_data_if_fw = ((RegWrite_ex && (write_reg_out_ex != 5'b0) && (write_reg_out_ex == rs1_idx_if)) ? ex_stage_wb_value :
                                  (RegWrite_wb && (write_reg_out_wb != 5'b0) && (write_reg_out_wb == rs1_idx_if)) ? result           :
                                                                                                                        rs1_data);

    wire [31:0] rs2_data_if_fw = ((RegWrite_ex && (write_reg_out_ex != 5'b0) && (write_reg_out_ex == rs2_idx_if)) ? ex_stage_wb_value :
                                  (RegWrite_wb && (write_reg_out_wb != 5'b0) && (write_reg_out_wb == rs2_idx_if)) ? result           :
                                                                                                                        rs2_data);

    wire [31:0] ex_fwd_value = Jump_wbsel_ex ? pc_plus4_ex : alu_result_ex;

    wire [31:0] rs1_data_id_fw = (forwardA_sel == 2'b01) ? ex_fwd_value :
                                 (forwardA_sel == 2'b10) ? result       :
                                                          rs1_data_id;

    wire [31:0] rs2_data_id_fw = (forwardB_sel == 2'b01) ? ex_fwd_value :
                                 (forwardB_sel == 2'b10) ? result       :
                                                          rs2_data_id;

    wire control_taken_if = is_jal_if | is_jalr_if | (is_branch_if & branch_taken);
    wire [31:0] control_target_if = is_jalr_if ? ((rs1_data_if_fw + imm_ext) & 32'hffff_fffe) :
                                                 (pc_out_if + imm_ext);
    wire [31:0] actual_next_if = control_taken_if ? control_target_if : (pc_out_if + 32'd4);

    wire mispredict_if = (pred_taken_out_if != control_taken_if) ||
                         (pred_taken_out_if && control_taken_if && (pred_target_out_if != control_target_if));

    wire redirect_id = !stall && mispredict_if;
    wire [31:0] redirect_target_id = actual_next_if;
    wire flush_ifid = redirect_id;

    // IF stage prediction lookup
    wire [BTB_IDX_W-1:0] btb_idx_if = pc[BTB_IDX_W+1:2];
    wire [BTB_TAG_W-1:0] btb_tag_if = pc[31:BTB_IDX_W+2];
    wire btb_hit_if = btb_valid[btb_idx_if] && (btb_tag[btb_idx_if] == btb_tag_if);
    wire pred_taken_if = btb_hit_if && btb_ctr[btb_idx_if][1];
    wire [31:0] pred_target_if = btb_target[btb_idx_if];

    wire [31:0] pc_plus4_if = pc + 32'd4;
    wire [31:0] pc_pred_if = pred_taken_if ? pred_target_if : pc_plus4_if;

    // ID-stage metadata for BTB update
    wire [BTB_IDX_W-1:0] btb_idx_id = pc_out_if[BTB_IDX_W+1:2];
    wire [BTB_TAG_W-1:0] btb_tag_id = pc_out_if[31:BTB_IDX_W+2];
    wire btb_hit_id = btb_valid[btb_idx_id] && (btb_tag[btb_idx_id] == btb_tag_id);

    assign stall = load_use_hazard | control_dep_hazard;

    assign pc_in_if = pc;
    assign instr_in_if = instr;

    // IF/ID Pipeline Register
    always @(posedge clk) begin
        if (!rst_n || flush_ifid) begin
            pc_out_if <= 32'b0;
            instr_out_if <= 32'h00000013;
            pred_taken_out_if <= 1'b0;
            pred_target_out_if <= 32'b0;
        end
        else if (!stall) begin
            pc_out_if <= pc_in_if;
            instr_out_if <= instr_in_if;
            pred_taken_out_if <= pred_taken_if;
            pred_target_out_if <= pred_target_if;
        end
    end

    // Hazard Detection + EX Forward Select
    always @(*) begin
        forwardA_sel = 2'b00;
        forwardB_sel = 2'b00;
        load_use_hazard = 1'b0;
        control_dep_hazard = 1'b0;
        use_rs1_if = 1'b0;
        use_rs2_if = 1'b0;

        case (opcode_if)
            7'b0110011: begin use_rs1_if = 1'b1; use_rs2_if = 1'b1; end // R-type
            7'b0010011: begin use_rs1_if = 1'b1; use_rs2_if = 1'b0; end // I-type ALU
            7'b0000011: begin use_rs1_if = 1'b1; use_rs2_if = 1'b0; end // Load
            7'b0100011: begin use_rs1_if = 1'b1; use_rs2_if = 1'b1; end // Store
            7'b1100011: begin use_rs1_if = 1'b1; use_rs2_if = 1'b1; end // Branch
            7'b1100111: begin use_rs1_if = 1'b1; use_rs2_if = 1'b0; end // JALR
            default:    begin use_rs1_if = 1'b0; use_rs2_if = 1'b0; end
        endcase

        if (MemRead_id && (write_reg_out_id != 5'b0) &&
            ((use_rs1_if && (write_reg_out_id == rs1_idx_if)) ||
             (use_rs2_if && (write_reg_out_id == rs2_idx_if)))) begin
            load_use_hazard = 1'b1;
        end

        // Branch/JALR are resolved in ID; if source comes from current ID/EX producer,
        // ID compare/target uses stale RF data. Stall one cycle to wait for forwardable stage.
        if ((is_branch_if || is_jalr_if) &&
            RegWrite_id && (write_reg_out_id != 5'b0) &&
            ((use_rs1_if && (write_reg_out_id == rs1_idx_if)) ||
             (use_rs2_if && (write_reg_out_id == rs2_idx_if)))) begin
            control_dep_hazard = 1'b1;
        end

        if (RegWrite_ex && !MemtoReg_ex && (write_reg_out_ex != 5'b0) && (write_reg_out_ex == rs1_idx_id)) begin
            forwardA_sel = 2'b01;
        end
        else if (RegWrite_wb && (write_reg_out_wb != 5'b0) && (write_reg_out_wb == rs1_idx_id)) begin
            forwardA_sel = 2'b10;
        end

        if (RegWrite_ex && !MemtoReg_ex && (write_reg_out_ex != 5'b0) && (write_reg_out_ex == rs2_idx_id)) begin
            forwardB_sel = 2'b01;
        end
        else if (RegWrite_wb && (write_reg_out_wb != 5'b0) && (write_reg_out_wb == rs2_idx_id)) begin
            forwardB_sel = 2'b10;
        end
    end

    // ID/EX Pipeline Register
    always @(posedge clk) begin
        if (!rst_n) begin
            instr_out_id <= 32'h00000013;
            pc_out_id <= 32'b0;
            write_reg_out_id <= 5'b0;
            rs1_data_id <= 32'b0;
            rs2_data_id <= 32'b0;
            imm_ext_id <= 32'b0;
            ex_bus_id <= {ex_width{1'b0}};
            m_bus_id <= {m_width{1'b0}};
            wb_bus_id <= {wb_width{1'b0}};
        end
        else if (stall) begin
            // Insert one-cycle bubble on load-use hazard.
            instr_out_id <= 32'h00000013;
            pc_out_id <= 32'b0;
            write_reg_out_id <= 5'b0;
            rs1_data_id <= 32'b0;
            rs2_data_id <= 32'b0;
            imm_ext_id <= 32'b0;
            ex_bus_id <= {ex_width{1'b0}};
            m_bus_id <= {m_width{1'b0}};
            wb_bus_id <= {wb_width{1'b0}};
        end
        else begin
            instr_out_id <= instr_out_if;
            pc_out_id <= pc_out_if;
            write_reg_out_id <= instr_out_if[11:7];
            rs1_data_id <= rs1_data_if_fw;
            rs2_data_id <= rs2_data_if_fw;
            imm_ext_id <= imm_ext;
            ex_bus_id <= ex_bus;
            m_bus_id <= m_bus;
            wb_bus_id <= wb_bus;
        end
    end

    assign MemRead_out = MemRead_ex;
    assign MemWrite_out = MemWrite_ex;

    // EX/MEM Pipeline Register
    always @(posedge clk) begin
        if (!rst_n) begin
            funct3_ex <= 3'b0;
            alu_result_ex <= 32'b0;
            wr_data_ex <= 32'b0;
            m_bus_ex <= {m_width{1'b0}};
            wb_bus_ex <= {wb_width{1'b0}};
            write_reg_out_ex <= 5'b0;
            pc_plus4_ex <= 32'b0;
        end
        else begin
            funct3_ex <= instr_out_id[14:12];
            alu_result_ex <= alu_result;
            wr_data_ex <= rs2_data_id_fw;
            m_bus_ex <= m_bus_id;
            wb_bus_ex <= wb_bus_id;
            write_reg_out_ex <= write_reg_out_id;
            pc_plus4_ex <= pc_out_id + 32'd4;
        end
    end

    // MEM/WB Pipeline Register
    always @(posedge clk) begin
        if (!rst_n) begin
            load_data_wb <= 32'b0;
            alu_result_wb <= 32'b0;
            pc_plus4_wb <= 32'b0;
            wb_bus_wb <= {wb_width{1'b0}};
            write_reg_out_wb <= 5'b0;
        end
        else begin
            load_data_wb <= load_data_mem;
            alu_result_wb <= alu_result_ex;
            pc_plus4_wb <= pc_plus4_ex;
            wb_bus_wb <= wb_bus_ex;
            write_reg_out_wb <= write_reg_out_ex;
        end
    end

    assign result = Jump_wbsel_wb ? pc_plus4_wb :
                    (MemtoReg_wb ? load_data_wb : alu_result_wb);

    // BTB + 2-bit predictor update at ID resolution.
    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < BTB_ENTRIES; i = i + 1) begin
                btb_valid[i] <= 1'b0;
                btb_tag[i] <= {BTB_TAG_W{1'b0}};
                btb_target[i] <= 32'b0;
                btb_ctr[i] <= 2'b01;
            end
        end
        else if (!stall && is_control_if) begin
            btb_valid[btb_idx_id] <= 1'b1;
            btb_tag[btb_idx_id] <= btb_tag_id;
            btb_target[btb_idx_id] <= control_target_if;

            if (is_jal_if || is_jalr_if) begin
                btb_ctr[btb_idx_id] <= 2'b11;
            end
            else if (!btb_hit_id) begin
                btb_ctr[btb_idx_id] <= control_taken_if ? 2'b10 : 2'b01;
            end
            else if (control_taken_if) begin
                if (btb_ctr[btb_idx_id] != 2'b11) begin
                    btb_ctr[btb_idx_id] <= btb_ctr[btb_idx_id] + 2'b01;
                end
            end
            else begin
                if (btb_ctr[btb_idx_id] != 2'b00) begin
                    btb_ctr[btb_idx_id] <= btb_ctr[btb_idx_id] - 2'b01;
                end
            end
        end
    end

    // Program Counter
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 32'b0;
        end
        else if (redirect_id) begin
            pc <= redirect_target_id;
        end
        else if (!stall) begin
            pc <= pc_pred_if;
        end
    end

    // Immediate Generator
    imm_gen u_imm_gen (
        .instr(instr_out_if[31:7]),
        .immsrc(imm_src),
        .immext(imm_ext)
    );

    // Register File
    reg_file u_reg_file (
        .clk    (clk),
        .rst_n  (rst_n),
        .A1     (instr_out_if[19:15]),
        .A2     (instr_out_if[24:20]),
        .A3     (write_reg_out_wb),
        .WD3    (result),
        .WE3    (RegWrite_wb),
        .RD1    (rs1_data),
        .RD2    (rs2_data)
    );

    controller u_controller (
        .opcode     (instr_out_if[6:0]),
        .funct3     (instr_out_if[14:12]),
        .funct7     (instr_out_if[31:25]),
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

    // ALU (EX stage)
    ALU u_alu (
        .rs1(rs1_data_id_fw),
        .rs2(ALUSrc_id ? imm_ext_id : rs2_data_id_fw),
        .ALU_Ctrl(ALU_Ctrl_id),
        .ALU_result(alu_result),
        .zero(zero_flag)
    );

    // Branch compare moved to ID stage with forwarded operands.
    branch u_branch (
        .rs1(rs1_data_if_fw),
        .rs2(rs2_data_if_fw),
        .branch(is_branch_if),
        .funct3(instr_out_if[14:12]),
        .branch_taken(branch_taken)
    );

    always @(*) begin
        if (!MemWrite_ex) begin
            wr_strb = 4'b0000;
        end else begin
            case (funct3_ex)
                3'b000: begin
                    case (alu_result_ex[1:0])
                        2'b00: wr_strb = 4'b0001;
                        2'b01: wr_strb = 4'b0010;
                        2'b10: wr_strb = 4'b0100;
                        2'b11: wr_strb = 4'b1000;
                        default: wr_strb = 4'b0000;
                    endcase
                end
                3'b001: begin
                    case (alu_result_ex[1])
                        1'b0: wr_strb = 4'b0011;
                        1'b1: wr_strb = 4'b1100;
                        default: wr_strb = 4'b0000;
                    endcase
                end
                3'b010: wr_strb = 4'b1111;
                default: wr_strb = 4'b0000;
            endcase
        end
    end
endmodule

module tb_top();
    reg     clk;
    reg     rst_n;
    wire    MemRead;
    wire    MemWrite;
    wire    [31:0] instr;
    wire    [31:0] data_out;
    wire    [31:0] WD;

    top_wrapper u_top_wrapper (
        .clk        (clk),
        .rst_n      (rst_n),
        .MemRead    (MemRead),
        .MemWrite   (MemWrite),
        .instr      (instr),
        .data_out   (data_out),
        .WD         (WD)
    );

    // clock
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    integer fd;
    integer line_num;
    integer cycle_exp;
    integer RegWrite_exp, MemRead_exp, MemWrite_exp, MemtoReg_exp, Jump_exp;
    reg [31:0] pc_exp, instr_exp, imm_ext_exp, alu_result_exp, rd_data_exp, wb_data_exp, pc_next_exp;
    reg [3:0] ALU_Ctrl_exp, wr_strb_exp;
    reg [8*512-1:0] line;
    integer r;
    integer error_count;

    task report_mismatch;
        input [8*32-1:0] name;
        input [31:0] exp_val;
        input [31:0] got_val;
        begin
            error_count = error_count + 1;
            $display("ERROR cycle=%0d signal=%s expected=0x%08x got=0x%08x", cycle_exp, name, exp_val, got_val);
        end
    endtask

    task report_mismatch_4;
        input [8*32-1:0] name;
        input [3:0] exp_val;
        input [3:0] got_val;
        begin
            error_count = error_count + 1;
            $display("ERROR cycle=%0d signal=%s expected=0x%01x got=0x%01x", cycle_exp, name, exp_val, got_val);
        end
    endtask

    task report_mismatch_1;
        input [8*32-1:0] name;
        input integer exp_val;
        input integer got_val;
        begin
            error_count = error_count + 1;
            $display("ERROR cycle=%0d signal=%s expected=%0d got=%0d", cycle_exp, name, exp_val, got_val);
        end
    endtask

    initial begin
        rst_n = 0;
        error_count = 0;
        line_num = 0;
        #10;
        rst_n = 1;
    end

    // golden trace compare (minimal list)
    initial begin
        fd = $fopen("../tb/golden_trace.csv", "r");
        if (fd == 0) begin
            $display("ERROR: cannot open golden_trace.csv");
            $finish;
        end

        // skip header
        r = $fgets(line, fd);

        // discard first data line to align with post-reset first posedge
        r = $fgets(line, fd);
        line_num = line_num + 1;

        // wait for reset release and first negedge to sample stable cycle
        @(posedge rst_n);
        @(negedge clk);

        while (!$feof(fd)) begin
            r = $fgets(line, fd);
            if (r == 0) begin
                break;
            end
            line_num = line_num + 1;

            r = $sscanf(line,
                        "%d,%h,%h,%h,%h,%d,%d,%d,%d,%d,%h,%h,%h,%h,%h",
                        cycle_exp, pc_exp, instr_exp, imm_ext_exp, ALU_Ctrl_exp,
                        RegWrite_exp, MemRead_exp, MemWrite_exp, MemtoReg_exp, Jump_exp,
                        alu_result_exp, wr_strb_exp, rd_data_exp, wb_data_exp, pc_next_exp);

            if (r < 15) begin
                $display("ERROR parsing line %0d: %s", line_num, line);
                error_count = error_count + 1;
                @(negedge clk);
                continue;
            end

            // compare signals (hierarchical)
            if (pc_exp !== u_top_wrapper.pc) report_mismatch("pc", pc_exp, u_top_wrapper.pc);
            if (instr_exp !== instr) report_mismatch("instr", instr_exp, instr);
            if (imm_ext_exp !== u_top_wrapper.u_single_core.u_data_path.imm_ext)
                report_mismatch("imm_ext", imm_ext_exp, u_top_wrapper.u_single_core.u_data_path.imm_ext);
            if (ALU_Ctrl_exp !== u_top_wrapper.u_single_core.ALU_Ctrl)
                report_mismatch_4("ALU_Ctrl", ALU_Ctrl_exp, u_top_wrapper.u_single_core.ALU_Ctrl);
            if (RegWrite_exp !== u_top_wrapper.u_single_core.RegWrite)
                report_mismatch_1("RegWrite", RegWrite_exp, u_top_wrapper.u_single_core.RegWrite);
            if (MemRead_exp !== MemRead)
                report_mismatch_1("MemRead", MemRead_exp, MemRead);
            if (MemWrite_exp !== MemWrite)
                report_mismatch_1("MemWrite", MemWrite_exp, MemWrite);
            if (MemtoReg_exp !== u_top_wrapper.u_single_core.MemtoReg)
                report_mismatch_1("MemtoReg", MemtoReg_exp, u_top_wrapper.u_single_core.MemtoReg);
            if (Jump_exp !== u_top_wrapper.u_single_core.Jump)
                report_mismatch_1("Jump", Jump_exp, u_top_wrapper.u_single_core.Jump);
            // alu_result and wr_strb are not checked
            if (MemRead_exp) begin
                if (rd_data_exp !== data_out)
                    report_mismatch("rd_data", rd_data_exp, data_out);
            end
            if (wb_data_exp !== u_top_wrapper.u_single_core.u_data_path.result)
                report_mismatch("wb_data", wb_data_exp, u_top_wrapper.u_single_core.u_data_path.result);
            if (pc_next_exp !== u_top_wrapper.u_single_core.u_data_path.pc_next)
                report_mismatch("pc_next", pc_next_exp, u_top_wrapper.u_single_core.u_data_path.pc_next);

            @(negedge clk);
        end

        if (error_count == 0) begin
            $display("PASS: no mismatches against golden_trace.csv");
        end else begin
            $display("FAIL: %0d mismatches found", error_count);
        end
        $finish;
    end
endmodule

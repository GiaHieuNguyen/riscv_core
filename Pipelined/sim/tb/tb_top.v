module tb_top();
    reg     clk;
    reg     rst_n;
    wire    MemRead;
    wire    MemWrite;
    wire    [31:0] instr;
    wire    [31:0] data_out;
    wire    [31:0] WD;

    localparam MAX_EVENTS = 4096;
    localparam MAX_CYCLES = 20000;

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

    reg [31:0] expected_wb_data [0:MAX_EVENTS-1];
    reg [4:0]  expected_wb_rd   [0:MAX_EVENTS-1];
    reg [31:0] expected_store_addr [0:MAX_EVENTS-1];
    reg [3:0]  expected_store_strb [0:MAX_EVENTS-1];

    integer exp_wb_count;
    integer exp_store_count;
    integer wb_seen;
    integer store_seen;

    integer cycle_count;
    integer last_cycle_exp;

    integer stall_count;
    integer flush_count;
    integer mispredict_count;
    integer branch_count;
    integer control_count;
    integer btb_hit_count;

    reg [31:0] prev_pc;
    reg [31:0] prev_ifid_instr;
    reg        prev_stall;

    task report_mismatch;
        input [8*32-1:0] name;
        input [31:0] exp_val;
        input [31:0] got_val;
        begin
            error_count = error_count + 1;
            $display("ERROR cycle=%0d signal=%s expected=0x%08x got=0x%08x", cycle_count, name, exp_val, got_val);
        end
    endtask

    task report_mismatch_4;
        input [8*32-1:0] name;
        input [3:0] exp_val;
        input [3:0] got_val;
        begin
            error_count = error_count + 1;
            $display("ERROR cycle=%0d signal=%s expected=0x%01x got=0x%01x", cycle_count, name, exp_val, got_val);
        end
    endtask

    task report_mismatch_1;
        input [8*32-1:0] name;
        input integer exp_val;
        input integer got_val;
        begin
            error_count = error_count + 1;
            $display("ERROR cycle=%0d signal=%s expected=%0d got=%0d", cycle_count, name, exp_val, got_val);
        end
    endtask

    task load_expected_events;
        reg [4:0] rd_from_instr;
        begin
            exp_wb_count = 0;
            exp_store_count = 0;
            line_num = 0;
            last_cycle_exp = 0;

            fd = $fopen("../tb/golden_trace.csv", "r");
            if (fd == 0) begin
                $display("ERROR: cannot open golden_trace.csv");
                $finish;
            end

            r = $fgets(line, fd); // header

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
                end else begin
                    last_cycle_exp = cycle_exp;
                    rd_from_instr = instr_exp[11:7];

                    if (RegWrite_exp && (rd_from_instr != 5'b0)) begin
                        if (exp_wb_count < MAX_EVENTS) begin
                            expected_wb_data[exp_wb_count] = wb_data_exp;
                            expected_wb_rd[exp_wb_count] = rd_from_instr;
                            exp_wb_count = exp_wb_count + 1;
                        end else begin
                            $display("ERROR: expected WB table overflow");
                            error_count = error_count + 1;
                        end
                    end

                    if (MemWrite_exp) begin
                        if (exp_store_count < MAX_EVENTS) begin
                            expected_store_addr[exp_store_count] = alu_result_exp;
                            expected_store_strb[exp_store_count] = wr_strb_exp;
                            exp_store_count = exp_store_count + 1;
                        end else begin
                            $display("ERROR: expected store table overflow");
                            error_count = error_count + 1;
                        end
                    end
                end
            end
            $fclose(fd);
        end
    endtask

    initial begin
        rst_n = 0;
        error_count = 0;
        wb_seen = 0;
        store_seen = 0;
        cycle_count = 0;

        stall_count = 0;
        flush_count = 0;
        mispredict_count = 0;
        branch_count = 0;
        control_count = 0;
        btb_hit_count = 0;

        prev_pc = 32'b0;
        prev_ifid_instr = 32'h00000013;
        prev_stall = 1'b0;

        load_expected_events();

        #10;
        rst_n = 1;
    end

    initial begin : monitor_and_check
        integer done;
        done = 0;

        @(posedge rst_n);
        @(negedge clk);
        prev_pc = u_top_wrapper.pc;
        prev_ifid_instr = u_top_wrapper.u_core.instr_out_if;
        prev_stall = u_top_wrapper.u_core.stall;

        while (!done && (cycle_count < MAX_CYCLES)) begin
            cycle_count = cycle_count + 1;

            if (u_top_wrapper.u_core.stall) stall_count = stall_count + 1;
            if (u_top_wrapper.u_core.flush_ifid) flush_count = flush_count + 1;
            if (u_top_wrapper.u_core.redirect_id) mispredict_count = mispredict_count + 1;
            if (u_top_wrapper.u_core.is_branch_if) branch_count = branch_count + 1;
            if (u_top_wrapper.u_core.is_control_if) begin
                control_count = control_count + 1;
                if (u_top_wrapper.u_core.btb_hit_if) btb_hit_count = btb_hit_count + 1;
            end

            // Basic assertions
            if (u_top_wrapper.u_core.u_reg_file.rf[0] !== 32'b0) begin
                report_mismatch("x0_const", 32'b0, u_top_wrapper.u_core.u_reg_file.rf[0]);
            end
            if (prev_stall) begin
                if (u_top_wrapper.pc !== prev_pc) begin
                    report_mismatch("stall_pc_hold", prev_pc, u_top_wrapper.pc);
                end
                if (u_top_wrapper.u_core.instr_out_if !== prev_ifid_instr) begin
                    report_mismatch("stall_ifid_hold", prev_ifid_instr, u_top_wrapper.u_core.instr_out_if);
                end
            end
            // Commit-based WB checking (timing-independent)
            if (u_top_wrapper.u_core.RegWrite_wb &&
                (u_top_wrapper.u_core.write_reg_out_wb != 5'b0) &&
                (wb_seen < exp_wb_count)) begin
                if (u_top_wrapper.u_core.write_reg_out_wb !== expected_wb_rd[wb_seen]) begin
                    report_mismatch_1("wb_rd", expected_wb_rd[wb_seen], u_top_wrapper.u_core.write_reg_out_wb);
                end
                if (u_top_wrapper.u_core.result !== expected_wb_data[wb_seen]) begin
                    report_mismatch("wb_data", expected_wb_data[wb_seen], u_top_wrapper.u_core.result);
                end
                wb_seen = wb_seen + 1;
            end
            // Store-event sequence checking (addr + strobe)
            if (MemWrite && (store_seen < exp_store_count)) begin
                if (u_top_wrapper.alu_result !== expected_store_addr[store_seen]) begin
                    report_mismatch("store_addr", expected_store_addr[store_seen], u_top_wrapper.alu_result);
                end
                if (u_top_wrapper.u_core.wr_strb !== expected_store_strb[store_seen]) begin
                    report_mismatch_4("store_strb", expected_store_strb[store_seen], u_top_wrapper.u_core.wr_strb);
                end
                store_seen = store_seen + 1;
            end
            prev_pc = u_top_wrapper.pc;
            prev_ifid_instr = u_top_wrapper.u_core.instr_out_if;
            prev_stall = u_top_wrapper.u_core.stall;
            if ((wb_seen >= exp_wb_count) &&
                (store_seen >= exp_store_count)) begin
                done = 1;
            end

            @(negedge clk);
        end

        if (!done) begin
            $display("ERROR: simulation timeout at cycle=%0d", cycle_count);
            error_count = error_count + 1;
        end

        if (wb_seen != exp_wb_count) begin
            $display("ERROR: WB event count mismatch expected=%0d got=%0d", exp_wb_count, wb_seen);
            error_count = error_count + 1;
        end

        if (store_seen != exp_store_count) begin
            $display("ERROR: STORE event count mismatch expected=%0d got=%0d", exp_store_count, store_seen);
            error_count = error_count + 1;
        end

        $display("INFO: cycles=%0d stall=%0d flush=%0d mispredict=%0d branch=%0d control=%0d btb_hit=%0d",
                 cycle_count, stall_count, flush_count, mispredict_count, branch_count, control_count, btb_hit_count);

        if (error_count == 0) begin
            $display("PASS: commit/store scoreboard matched golden_trace events");
        end else begin
            $display("FAIL: %0d verification errors found", error_count);
        end
        $finish;
    end
endmodule

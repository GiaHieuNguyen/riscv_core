module top_wrapper (
    input               clk,
    input               rst_n,
    output              MemRead,
    output              MemWrite,
    output     [31:0]   instr,
    output     [31:0]   data_out,
    output     [31:0]   WD
);
    wire [31:0] pc;
    wire [3:0]  wr_strb;
    wire [31:0] alu_result;

    core u_core (
        .clk          (clk),
        .rst_n        (rst_n),
        .instr        (instr),
        .pc           (pc),
        .alu_result_ex(alu_result),
        .wr_data_ex   (WD),
        .wr_strb      (wr_strb),
        .MemRead_out  (MemRead),
        .MemWrite_out (MemWrite),
        .rd_data      (data_out)
    );

    instr_mem u_instr_mem (
        .addr       (pc),
        .RD         (instr)
    );

    d_mem u_d_mem (
        .clk        (clk),
        .rst_n      (rst_n),
        .addr       (alu_result),
        .WD         (WD),
        .WE         (MemWrite),
        .RE         (MemRead),
        .wr_strb    (wr_strb),
        .data_out   (data_out)
    );
endmodule

module top_wrapper (
    input               clk,
    input               rst_n,
    output              MemRead,
    output              MemWrite,
    output     [31:0]   instr,
    output     [31:0]   data_out,
    output     [31:0]   WD
);
    // wire        MemWrite;
    // wire        MemRead;
    wire [31:0] pc;
    //wire [31:0] instr;

    wire [3:0]  wr_strb;
    //wire [31:0] WD;
    wire [31:0] alu_result;
    //wire [31:0] data_out;


    single_core u_single_core (
        .clk        (clk),
        .rst_n      (rst_n),
        .instr      (instr),
        .RD         (data_out),
        .WD         (WD),
        .pc         (pc),
        .alu_result (alu_result),
        .MemWrite   (MemWrite),
        .wr_strb    (wr_strb),
        .MemRead    (MemRead )
    );

    instr_mem u_instr_mem (
        .addr       (pc),
        .RD         (instr)
    );

    d_mem u_d_mem (
        .clk        (clk),
        .rst_n      (rst_n),
        .addr       (alu_result),
        .WD         (WD),           // Data input from reg file
        .WE         (MemWrite),
        .RE         (MemRead),      
        .wr_strb    (wr_strb),
        .data_out   (data_out)
    );
endmodule
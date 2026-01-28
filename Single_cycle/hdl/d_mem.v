module d_mem #(
    parameter MEM_SIZE = 1024,
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    input                           clk,
    input                           rst_n,
    input       [ADDR_WIDTH-1:0]    addr,           // Address input
    input       [DATA_WIDTH-1:0]    WD,             // Data input
    input                           WE,             // Write enable
    input                           RE,             // Read enable
    input       [3:0]               wr_strb,        // Write strobe
    output  reg [DATA_WIDTH-1:0]    data_out        // Data output
);
    reg [DATA_WIDTH-1:0] dmem [0:MEM_SIZE-1];   // Data memory array
    localparam integer WORD_ADDR_WIDTH = $clog2(MEM_SIZE);
    wire [WORD_ADDR_WIDTH-1:0] word_addr = addr[WORD_ADDR_WIDTH+1:2];

    integer i;

    always @(posedge clk) begin
        if (!rst_n) begin
            for (i = 0; i < MEM_SIZE; i = i + 1) begin
                dmem[i] <= 0;
            end
        end else if (WE) begin
            if (wr_strb[0]) dmem[word_addr][7:0]   <= WD[7:0];
            if (wr_strb[1]) dmem[word_addr][15:8]  <= WD[15:8];
            if (wr_strb[2]) dmem[word_addr][23:16] <= WD[23:16];
            if (wr_strb[3]) dmem[word_addr][31:24] <= WD[31:24];
        end
    end

    // assign data_out = dmem[word_addr];

    always @(posedge clk) begin
        if (RE) begin
            data_out <= dmem[word_addr];
        end
    end
endmodule

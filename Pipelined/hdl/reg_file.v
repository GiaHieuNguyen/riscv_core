module reg_file #(
    parameter NUM_REG = 32,
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 5
)
(
    input                       clk,
    input                       rst_n,
    input  [ADDR_WIDTH-1:0]     A1,     // Read register 1 address
    input  [ADDR_WIDTH-1:0]     A2,     // Read register 2 address
    input  [ADDR_WIDTH-1:0]     A3,     // Write register address
    input  [DATA_WIDTH-1:0]     WD3,    // Write data
    input                       WE3,    // Write enable
    output [DATA_WIDTH-1:0]     RD1,    // Read data 1
    output [DATA_WIDTH-1:0]     RD2     // Read data 2
);
    reg [DATA_WIDTH-1:0] rf [0:NUM_REG-1]; // Register file array

    always @(posedge clk) begin
        if(!rst_n) begin
            rf[0] <= 0; rf[1] <= 0; rf[2] <= 0; rf[3] <= 0; rf[4] <= 0; rf[5] <= 0; rf[6] <= 0; rf[7] <= 0;
            rf[8] <= 0; rf[9] <= 0; rf[10] <= 0; rf[11] <= 0; rf[12] <= 0; rf[13] <= 0; rf[14] <= 0; rf[15] <= 0;    
            rf[16] <= 0; rf[17] <= 0; rf[18] <= 0; rf[19] <= 0; rf[20] <= 0; rf[21] <= 0; rf[22] <= 0; rf[23] <= 0;
            rf[24] <= 0; rf[25] <= 0; rf[26] <= 0; rf[27] <= 0; rf[28] <= 0; rf[29] <= 0; rf[30] <= 0; rf[31] <= 0;
        end
        else if(WE3 && (A3 != 0)) begin
            rf[A3] <= WD3;
        end
    end
    assign RD1 = (A1 != 0) ? rf[A1] : 0;
    assign RD2 = (A2 != 0) ? rf[A2] : 0;
endmodule
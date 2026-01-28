module instr_mem #(
    parameter MEM_SIZE = 1024,
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32,
    parameter MEM_INIT_FILE = "/home/hieu/RISCV_Core/Single_cycle/sim/tb/riscv_test.hex"
)(
    input   [ADDR_WIDTH-1:0] addr,      // Address input
    output  [DATA_WIDTH-1:0] RD   // Data output
);
    reg [DATA_WIDTH-1:0] imem [0:MEM_SIZE-1]; // Instruction memory array
    localparam integer WORD_ADDR_WIDTH = $clog2(MEM_SIZE);
    wire [WORD_ADDR_WIDTH-1:0] word_addr = addr[WORD_ADDR_WIDTH+1:2];

    initial begin
        // Initialize instruction memory with some instructions (example)
        // imem[0] = 32'h00000013; // NOP
        // imem[1] = 32'h00000013; // NOP
        // imem[2] = 32'h00000013; // NOP
        if (MEM_INIT_FILE != "") begin
            $readmemh(MEM_INIT_FILE, imem); // Load instructions from a hex file
        end
    end

    assign RD = imem[word_addr]; // Word aligned address
endmodule

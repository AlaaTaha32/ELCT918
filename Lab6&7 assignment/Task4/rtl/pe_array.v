`timescale 1ns/1ps
//==============================================================================
// pe_array.v  --  Lab 7 Task 4.2: N_PE copies of the Lab 5 Carat PE
//------------------------------------------------------------------------------
// The N_PE rows are grouped G rows per carat_column (G = 8 is the Carat paper's
// group: 8 rows share one counter C and one accumulator A). The last column
// holds the remainder, so any N_PE works (1, 2, 4, ... , 300, ...).
//
//   * Inputs : every column has its own 32-bit LFSR (unique seed), so every
//              PE sees different data and synthesis cannot merge PEs.
//   * Outputs: all products + flags are XOR-folded to 16 bits per column
//              (registered), then XOR-folded again into LED[15:0] (registered).
//              Every output bit reaches a pin, so no PE can be removed.
//   * SCRATCH = 1 (Task 4.2.5): every PE also gets a private 1 Ki x 16 BRAM
//              scratchpad; it stores its product and the read data is folded
//              into the LEDs, so the scratchpad cannot be removed either.
//   * DSP variant: synthesize with -verilog_define FORCE_DSP (see carat_column).
//==============================================================================
`include "carat_column.sv"

module pe_array #(
    parameter integer N_PE    = 8,   // number of PEs (rows)
    parameter integer G       = 8,   // rows per column (shared C and A)
    parameter integer SCRATCH = 0    // 1 = private 1Ki x 16 BRAM per PE
)(
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
    output reg  [15:0] LED
);
    localparam integer NCOL = (N_PE + G - 1) / G;

    wire clk = CLK100MHZ;

    // ------------------------------------------------------------ reset sync
    reg [1:0] rst_sync = 2'b00;
    always @(posedge clk) rst_sync <= {rst_sync[0], CPU_RESETN};
    wire rst_n_g = rst_sync[1];

    wire [16*NCOL-1:0] col_fold;

    genvar j, r;
    generate
        for (j = 0; j < NCOL; j = j + 1) begin : g_col
            localparam integer R = ((N_PE - j*G) >= G) ? G : (N_PE - j*G);
            localparam [31:0]  SEED = (32'hACE1_2468 ^ (j * 32'h9E37_79B9)) | 32'h1;

            // local reset register per column (keeps reset fan-out short)
            reg rst_n = 1'b0;
            always @(posedge clk) rst_n <= rst_n_g;

            // 32-bit Fibonacci LFSR, taps 32,22,2,1
            reg [31:0] lfsr = SEED;
            always @(posedge clk)
                if (!rst_n) lfsr <= SEED;
                else        lfsr <= {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};

            // x for row r = an 8-bit window of the LFSR, w = top byte
            wire [R*8-1:0] x_flat;
            for (r = 0; r < R; r = r + 1) begin : g_x
                assign x_flat[8*r +: 8] = lfsr[(3*r) % 24 +: 8] ^ (r % 256);
            end

            wire [R*32-1:0] prod_flat;
            wire [R-1:0]    nan_flat, zero_flat;
            wire            ready, done;

            carat_column #(.N_PE(R)) u_col (
                .clk(clk), .rst_n(rst_n),
                .start(1'b1),                       // start a new batch whenever ready
                .x_flat(x_flat), .w(lfsr[31:24]),
                .ready(ready), .done(done),
                .prod_flat(prod_flat), .nan_flat(nan_flat), .zero_flat(zero_flat)
            );

            // ---- optional private scratchpad per PE (Task 4.2.5) ----
            wire [R*16-1:0] spad_q;
            if (SCRATCH != 0) begin : g_spad
                reg [9:0] sp_addr = 10'd0;
                always @(posedge clk) sp_addr <= sp_addr + 1'b1;
                for (r = 0; r < R; r = r + 1) begin : g_mem
                    (* ram_style = "block" *) reg [15:0] mem [0:1023];
                    reg [15:0] q;
                    wire [15:0] wdat = prod_flat[32*r +: 16] ^ prod_flat[32*r+16 +: 16];
                    always @(posedge clk) begin
                        mem[sp_addr] <= wdat;
                        q            <= mem[sp_addr];    // read-first
                    end
                    assign spad_q[16*r +: 16] = q;
                end
            end else begin : g_nospad
                assign spad_q = {R*16{1'b0}};
            end

            // ---- XOR-fold everything this column produces into 16 bits ----
            wire [R*32+2*R+R*16-1:0] all_out = {spad_q, nan_flat, zero_flat, prod_flat};
            reg  [15:0] f;
            integer b;
            always @(*) begin
                f = {15'd0, done};
                for (b = 0; b < R*32+2*R+R*16; b = b + 1)
                    f[b % 16] = f[b % 16] ^ all_out[b];
            end
            reg [15:0] f_q = 16'd0;
            always @(posedge clk) f_q <= f;
            assign col_fold[16*j +: 16] = f_q;
        end
    endgenerate

    // ------------------------------------------------------------ final fold
    reg [15:0] g;
    integer m;
    always @(*) begin
        g = 16'd0;
        for (m = 0; m < NCOL; m = m + 1)
            g = g ^ col_fold[16*m +: 16];
    end
    always @(posedge clk) LED <= g;
endmodule

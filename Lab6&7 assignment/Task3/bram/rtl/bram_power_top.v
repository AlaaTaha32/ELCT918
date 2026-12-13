`timescale 1ns / 1ps
// -----------------------------------------------------------------------------
// bram_power_top -- Lab 7, Task 3 (Power vs Data), BRAM half
//
// Traffic generator for one single-port block RAM (rtl/bram.v), used to study
// how Vivado's estimated power depends on the operation and the data pattern.
//
//   SW[3]   : operation  0 = write-only, 1 = read-only
//   SW[2:0] : pattern    0 zeros            1 ones
//                        2 alt 0/FFFFFFFF   3 5555/AAAA alternating
//                        4 32-bit LFSR      5 toggle 25% (8 of 32 bits flip/word)
//                        6 toggle 50%       7 toggle 75%
//   The switches are latched while CPU_RESETN is held (press reset after
//   changing them).
//
//   One word per clock, sweeping every address forever.
//   Read-only mode first does ONE fill pass writing the pattern, then reads
//   forever and checks every read word against the regenerated pattern
//   (err_seen -> LED[3]).
//
//   LED[0] = out of reset, LED[1] = fill pass running, LED[2] = fill done,
//   LED[3] = read-back error seen.
//
// Ported from the draft BRAM_Test_Top.sv (module bram_power_top). Changes:
//   * plain Verilog-2001 file; instantiates the Task 2 `bram` (rtl/bram.v)
//     instead of the old BRAM_top model (en tied to 1, INIT_FILE = "" so no
//     init.mem is needed - the draft pointed at a non-existent init.mem);
//   * DEPTH = 16384 x 32 bit (512 Kb = 16 RAMB36, same as Task 2) instead of
//     131072 (128 RAMB36);
//   * the address/data/we registers feeding the BRAM, the write-bus hold during
//     reads and the 2-clock read-check pipeline are unchanged from the draft.
// -----------------------------------------------------------------------------
module bram_power_top #(
    parameter DATA_W    = 32,
    parameter DEPTH     = 16384        // 2^14 x 32 b = 512 Kb = 16 RAMB36
)(
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
    input  wire [3:0]  SW,
    output reg  [15:0] LED
);

    localparam integer ADDR_W   = $clog2(DEPTH);
    localparam [ADDR_W-1:0] LAST_IDX = DEPTH - 1;

    localparam [2:0] P_ZEROS = 3'd0,
                     P_ONES  = 3'd1,
                     P_ALT   = 3'd2,
                     P_5A    = 3'd3,
                     P_LFSR  = 3'd4,
                     P_T25   = 3'd5,
                     P_T50   = 3'd6,
                     P_T75   = 3'd7;

    wire clk = CLK100MHZ;

    // ------------------------------------------------------------------ reset / switches
    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk) rst_sync <= {rst_sync[0], ~CPU_RESETN};
    wire rst = rst_sync[1];

    reg [3:0] sw_s0 = 4'd0, sw_s1 = 4'd0;
    always @(posedge clk) begin
        sw_s0 <= SW;
        sw_s1 <= sw_s0;
    end

    // ------------------------------------------------------------------ data generator
    function [DATA_W-1:0] init_data(input [2:0] p);
        case (p)
            P_ONES:  init_data = {DATA_W{1'b1}};
            P_5A:    init_data = {(DATA_W/2){2'b01}};   // 0x5555...
            P_LFSR:  init_data = 32'hDEADBEEF;          // any non-zero seed
            default: init_data = {DATA_W{1'b0}};
        endcase
    endfunction

    function [DATA_W-1:0] next_data(input [DATA_W-1:0] d, input [2:0] p);
        case (p)
            P_ZEROS, P_ONES: next_data = d;
            P_ALT,   P_5A:   next_data = ~d;
            P_LFSR:          next_data = {d[DATA_W-2:0], d[31]^d[21]^d[1]^d[0]};  // x^32+x^22+x^2+x+1
            P_T25:           next_data = d ^ 32'h0000_00FF;                       //  8 bits flip
            P_T50:           next_data = d ^ 32'h0000_FFFF;                       // 16 bits flip
            default:         next_data = d ^ 32'h00FF_FFFF;                       // 24 bits flip
        endcase
    endfunction

    // ------------------------------------------------------------------ FSM
    localparam S_WR = 1'b0, S_RD = 1'b1;

    reg                state;
    reg [ADDR_W-1:0]   idx;
    reg [DATA_W-1:0]   gen;
    reg [2:0]          pat;
    reg                op_rd, fill_done, err_seen;

    // BRAM-side registers (one pipeline stage after idx/gen)
    reg                we_r;
    reg [ADDR_W-1:0]   addr_r;
    reg [DATA_W-1:0]   din_r;
    wire [DATA_W-1:0]  dout;

    // read-check pipeline: dout is valid 2 clocks after idx
    reg [DATA_W-1:0]   gen_d1, gen_d2;
    reg                rd_v1, rd_v2;

    bram #(
        .DATA_W   (DATA_W),
        .DEPTH    (DEPTH),
        .INIT_FILE("")                   // no preload: contents come from the fill pass
    ) u_mem (
        .clk  (clk),
        .en   (1'b1),                    // port always enabled: one access per clock
        .we   (we_r),
        .addr (addr_r),
        .din  (din_r),
        .dout (dout)
    );

    always @(posedge clk) begin
        if (rst) begin
            state     <= S_WR;
            idx       <= 0;
            pat       <= sw_s1[2:0];              // latched while in reset
            op_rd     <= sw_s1[3];
            gen       <= init_data(sw_s1[2:0]);
            fill_done <= 1'b0;
            err_seen  <= 1'b0;
            we_r      <= 1'b0;
            addr_r    <= 0;
            din_r     <= 0;
            gen_d1    <= 0;
            gen_d2    <= 0;
            rd_v1     <= 1'b0;
            rd_v2     <= 1'b0;
        end else begin
            // stage 1: what the BRAM sees next cycle
            addr_r <= idx;
            we_r   <= (state == S_WR);
            if (state == S_WR) din_r <= gen;       // write bus is held still while reading

            // read-check pipeline
            gen_d1 <= gen;
            gen_d2 <= gen_d1;
            rd_v1  <= (state == S_RD);
            rd_v2  <= rd_v1;
            if (rd_v2 && (dout != gen_d2)) err_seen <= 1'b1;

            // one word per clock
            if (idx == LAST_IDX) begin
                idx <= 0;
                gen <= init_data(pat);
                if (state == S_WR) begin
                    fill_done <= 1'b1;
                    if (op_rd) state <= S_RD;
                end
            end else begin
                idx <= idx + 1'b1;
                gen <= next_data(gen, pat);
            end
        end
    end

    // ------------------------------------------------------------------ LEDs (change only at pass boundaries)
    always @(posedge clk)
        LED <= {12'd0, err_seen, fill_done, (~fill_done & ~rst), ~rst};

endmodule

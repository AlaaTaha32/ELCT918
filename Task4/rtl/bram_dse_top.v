`timescale 1ns/1ps
//==============================================================================
// bram_dse_top.v  --  Lab 7 Task 4.1 wrapper around BRAM_top (from Task 2)
//------------------------------------------------------------------------------
// DATA_W, DEPTH and the init-file path come from bram_cfg.vh, which the sweep
// script rewrites before every run (an absolute path avoids any $readmemh
// search-path problems). All ports are registered, so every path is a timed
// reg-to-reg path and WNS at 100 MHz is meaningful in out-of-context mode.
//==============================================================================
`include "bram_cfg.vh"   // defines CFG_DATA_W, CFG_DEPTH, CFG_INIT

module bram_dse_top #(
    parameter DATA_W = `CFG_DATA_W,
    parameter DEPTH  = `CFG_DEPTH,
    parameter ADDR_W = $clog2(DEPTH)
)(
    input  wire              clk,
    input  wire              w_en,
    input  wire [ADDR_W-1:0] addr,
    input  wire [DATA_W-1:0] data_in,
    output reg  [DATA_W-1:0] data_out
);
    reg              w_en_q;
    reg [ADDR_W-1:0] addr_q;
    reg [DATA_W-1:0] din_q;
    wire [DATA_W-1:0] q;

    always @(posedge clk) begin
        w_en_q   <= w_en;
        addr_q   <= addr;
        din_q    <= data_in;
        data_out <= q;
    end

    BRAM_top #(
        .DATA_W(DATA_W), .DEPTH(DEPTH), .INIT_FILE(`CFG_INIT)
    ) u_bram (
        .clk(clk), .w_en(w_en_q), .addr(addr_q), .data_in(din_q), .data_out(q)
    );
endmodule

`timescale 1ns/1ps
//==============================================================================
// carat_row.v  --  One row of the Carat column = TC + PE + PO  [unchanged from Lab 5]
//==============================================================================
module carat_row (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               load,
    input  wire        [7:0]  x_in,
    input  wire        [2:0]  c,
    input  wire signed [11:0] a,
    input  wire               active,
    input  wire               po_en,
    output wire signed [31:0] result,
    output reg                nan_flag,
    output reg                zero_flag
);
    wire               spike;
    wire               sign_q, zero_q, nan_q;
    wire signed [4:0]  ed_q;
    wire signed [11:0] sel_unused;
    wire signed [11:0] prod;

    carat_tc u_tc (
        .clk(clk), .rst_n(rst_n),
        .load(load), .x_in(x_in),
        .c(c), .active(active), .spike(spike),
        .sign_q(sign_q), .ed_q(ed_q), .zero_q(zero_q), .nan_q(nan_q)
    );

    carat_pe #(.W(12)) u_pe (
        .clk(clk), .rst_n(rst_n),
        .clear(load),
        .spike_in(spike), .a_in(a),
        .sel_out(sel_unused), .prod_q(prod)
    );

    carat_po u_po (
        .clk(clk), .rst_n(rst_n), .en(po_en),
        .prod_in(prod), .sign_in(sign_q), .ed_in(ed_q), .zero_in(zero_q | nan_q),
        .result_q(result)
    );

    always @(posedge clk) begin
        if (!rst_n) begin
            nan_flag  <= 1'b0;
            zero_flag <= 1'b0;
        end else if (po_en) begin
            nan_flag  <= nan_q;
            zero_flag <= zero_q;
        end
    end
endmodule

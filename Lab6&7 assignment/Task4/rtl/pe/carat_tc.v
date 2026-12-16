`timescale 1ns/1ps
//==============================================================================
// carat_tc.v  --  Temporal Converter (TC) for ONE row  [unchanged from Lab 5]
//   FP8 E4M3 pre-processing (zero / subnormal / NaN), registers S, ED, MD,
//   spike = active && (MD == C)
//==============================================================================
module carat_tc (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              load,
    input  wire        [7:0] x_in,
    input  wire        [2:0] c,
    input  wire              active,
    output wire              spike,
    output reg               sign_q,
    output reg  signed [4:0] ed_q,
    output reg               zero_q,
    output reg               nan_q
);
    wire       s_in   = x_in[7];
    wire [3:0] e_in   = x_in[6:3];
    wire [2:0] m_in   = x_in[2:0];
    wire       nan_in = (e_in == 4'hF) && (m_in == 3'h7);

    reg               zero_in;
    reg  signed [4:0] ed_in;
    reg         [2:0] md_in;

    always @(*) begin
        zero_in = 1'b0;
        if (e_in != 4'd0) begin
            ed_in = {1'b0, e_in};
            md_in = m_in;
        end else if (m_in[2]) begin
            ed_in = 5'sd0;
            md_in = {m_in[1:0], 1'b0};
        end else if (m_in[1]) begin
            ed_in = -5'sd1;
            md_in = {m_in[0], 2'b00};
        end else if (m_in[0]) begin
            ed_in = -5'sd2;
            md_in = 3'b000;
        end else begin
            ed_in   = 5'sd0;
            md_in   = 3'b000;
            zero_in = 1'b1;
        end
    end

    reg [2:0] md_q;

    always @(posedge clk) begin
        if (!rst_n) begin
            sign_q <= 1'b0;
            ed_q   <= 5'sd0;
            md_q   <= 3'd0;
            zero_q <= 1'b0;
            nan_q  <= 1'b0;
        end else if (load) begin
            sign_q <= s_in;
            ed_q   <= ed_in;
            md_q   <= md_in;
            zero_q <= zero_in;
            nan_q  <= nan_in;
        end
    end

    assign spike = active && (md_q == c);
endmodule

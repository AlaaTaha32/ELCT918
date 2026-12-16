`timescale 1ns/1ps
//==============================================================================
// carat_po.v  --  Post-Processing (PO) for ONE row  [unchanged from Lab 5]
//   out = (-1)^S * prod * 2^(ED+2)  in Q20.12, masked to 0 if zero/NaN
//==============================================================================
module carat_po (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               en,
    input  wire signed [11:0] prod_in,
    input  wire               sign_in,
    input  wire signed [4:0]  ed_in,
    input  wire               zero_in,
    output reg  signed [31:0] result_q
);
    wire [4:0] shamt = ed_in + 5'sd2;

    wire signed [31:0] shifted    = $signed({{20{prod_in[11]}}, prod_in}) <<< shamt;
    wire signed [31:0] signed_val = sign_in ? -shifted : shifted;
    wire signed [31:0] final_val  = zero_in ? 32'sd0 : signed_val;

    always @(posedge clk) begin
        if (!rst_n)
            result_q <= 32'sd0;
        else if (en)
            result_q <= final_val;
    end
endmodule

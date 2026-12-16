`timescale 1ns/1ps
//==============================================================================
// carat_pe.v  --  Carat Processing Element (one per row)  [unchanged from Lab 5]
//   spike = 1 -> select A = (8+MD)*w ; spike = 0 -> 0
//   mt_q / a_q pipeline regs, AND select, prod_q holds the product
//==============================================================================
module carat_pe #(
    parameter W = 12
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 clear,
    input  wire                 spike_in,
    input  wire signed [W-1:0]  a_in,
    output wire signed [W-1:0]  sel_out,
    output reg  signed [W-1:0]  prod_q
);
    reg                 mt_q;
    reg  signed [W-1:0] a_q;

    always @(posedge clk) begin
        if (!rst_n) begin
            mt_q <= 1'b0;
            a_q  <= {W{1'b0}};
        end else begin
            mt_q <= spike_in;
            a_q  <= a_in;
        end
    end

    assign sel_out = a_q & {W{mt_q}};

    always @(posedge clk) begin
        if (!rst_n)
            prod_q <= {W{1'b0}};
        else if (clear)
            prod_q <= {W{1'b0}};
        else
            prod_q <= prod_q | sel_out;
    end
endmodule

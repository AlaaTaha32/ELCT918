`timescale 1ns/1ps
//==============================================================================
// carat_column.sv  --  Carat PE column: N_PE rows, 1 shared counter, 1 shared ACC
//   (Lab 5 design. Only change for Lab 7 Task 4: the FORCE_DSP define below,
//    which maps the shared accumulator A into a DSP48 for the DSP variant.)
//==============================================================================
`include "carat_tc.v"
`include "carat_pe.v"
`include "carat_po.v"
`include "carat_row.v"

module carat_column #(parameter N_PE = 1)(
    input  wire                clk,
    input  wire                rst_n,
    input  wire                start,
    input  wire [N_PE*8-1:0]   x_flat,
    input  wire signed [7:0]   w,
    output wire                ready,
    output reg                 done,
    output wire [N_PE*32-1:0]  prod_flat,
    output wire [N_PE-1:0]     nan_flat,
    output wire [N_PE-1:0]     zero_flat
);
    reg        busy;
    reg  [2:0] c;
    reg        fin1, fin2;

    wire fire = start & ready;
    assign ready = ~busy & ~fin1 & ~fin2;

    function [2:0] md_of(input [7:0] x);
    reg [2:0] m;
    begin
        m = x[2:0];
        if (x[6:3] != 4'd0) md_of = m;
        else if (m[2])      md_of = {m[1:0], 1'b0};
        else if (m[1])      md_of = {m[0], 2'b00};
        else                md_of = 3'd0;
    end
    endfunction

    reg [2:0] max_md, tmp;
    integer k;
    always @(*) begin
        tmp = 3'd0;
        for (k = 0; k < N_PE; k = k + 1)
            if (md_of(x_flat[8*k +: 8]) > tmp) tmp = md_of(x_flat[8*k +: 8]);
    end
    always @(posedge clk) if (fire) max_md <= tmp;
    wire last = busy & (c == max_md);

    always @(posedge clk) begin
        if (!rst_n) begin
            busy <= 1'b0;
            c    <= 3'd0;
            fin1 <= 1'b0;
            fin2 <= 1'b0;
            done <= 1'b0;
        end else begin
            if (fire)      busy <= 1'b1;
            else if (last) busy <= 1'b0;

            if (fire)      c <= 3'd0;
            else if (busy) c <= c + 3'd1;

            fin1 <= last;
            fin2 <= fin1;
            done <= fin2;
        end
    end

    // Shared accumulator A. Task 4.2 variant switch:
    //   default          -> adder in LUTs (== use_dsp "no")
    //   +define FORCE_DSP -> adder forced into a DSP48E1
    reg signed [7:0]  w_q;
`ifdef FORCE_DSP
    (* use_dsp = "yes" *) reg signed [11:0] a;
`else
    (* use_dsp = "no" *)  reg signed [11:0] a;
`endif

    always @(posedge clk) begin
        if (!rst_n) begin
            w_q <= 8'sd0;
            a   <= 12'sd0;
        end else if (fire) begin
            w_q <= w;
            a   <= {w[7], w, 3'b000};
        end else if (busy) begin
            a   <= a + w_q;
        end
    end

    genvar i;
    generate
        for (i = 0; i < N_PE; i = i + 1) begin : g_row
            carat_row u_row (
                .clk(clk), .rst_n(rst_n),
                .load(fire),
                .x_in(x_flat[8*i +: 8]),
                .c(c), .a(a), .active(busy),
                .po_en(fin2),
                .result(prod_flat[32*i +: 32]),
                .nan_flag(nan_flat[i]),
                .zero_flag(zero_flat[i])
            );
        end
    endgenerate
endmodule

`timescale 1ns/1ps
module tb_pe_array;
  reg clk=0, rstn=0; always #5 clk=~clk;
  wire [15:0] l1, l2, l3;
  pe_array #(.N_PE(1))              d1(.CLK100MHZ(clk),.CPU_RESETN(rstn),.LED(l1));
  pe_array #(.N_PE(19))             d2(.CLK100MHZ(clk),.CPU_RESETN(rstn),.LED(l2));
  pe_array #(.N_PE(12),.SCRATCH(1)) d3(.CLK100MHZ(clk),.CPU_RESETN(rstn),.LED(l3));
  integer i, ch1=0, ch2=0, ch3=0; reg [15:0] p1,p2,p3;
  initial begin
    #50 rstn=1;
    for (i=0;i<3000;i=i+1) begin
      p1=l1; p2=l2; p3=l3; @(posedge clk); #1;
      if (l1!==p1) ch1=ch1+1; if (l2!==p2) ch2=ch2+1; if (l3!==p3) ch3=ch3+1;
    end
    $display("LED changes: N1=%0d N19=%0d N12+spad=%0d  last=%h %h %h", ch1,ch2,ch3,l1,l2,l3);
    if (ch1>0 && ch2>0 && ch3>0 && ^{l1,l2,l3}!==1'bx) $display("PASS"); else $display("FAIL");
    $finish;
  end
endmodule

`timescale 1ns / 1ps
// -----------------------------------------------------------------------------
// bram.v -- parameterized single-port block RAM
//
//   * DATA_W x DEPTH words, forced into block RAM with (* ram_style = "block" *)
//   * preloaded from INIT_FILE with $readmemh (one hex word per line)
//   * registered (1-cycle) read, READ_FIRST: during a write, dout shows the
//     OLD contents of the addressed word, the new value is readable next access
//   * en gates the whole port (maps to the BRAM ENA pin), we selects a write
//
// No reset on dout on purpose: a plain registered read lets Vivado use the
// BRAM's own output latch and keeps the template a clean single-port RAM.
// -----------------------------------------------------------------------------
module bram #(
    parameter integer DATA_W    = 32,
    parameter integer DEPTH     = 4096,
    parameter         INIT_FILE = "init.mem",
    parameter integer ADDR_W    = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
    input  wire              clk,
    input  wire              en,
    input  wire              we,
    input  wire [ADDR_W-1:0] addr,
    input  wire [DATA_W-1:0] din,
    output reg  [DATA_W-1:0] dout
);

    (* ram_style = "block" *) reg [DATA_W-1:0] mem [0:DEPTH-1];

    initial begin
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, mem);
    end

    always @(posedge clk) begin
        if (en) begin
            if (we)
                mem[addr] <= din;
            dout <= mem[addr];          // read-first: old value
        end
    end

endmodule

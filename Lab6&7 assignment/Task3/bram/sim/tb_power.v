`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// tb_power: wrapper for the simulation of bram_power_top (behavioural RTL or the
//           post-implementation functional netlist).
//
// The switch setting comes from a plusarg so ONE elaborated snapshot serves all
// 16 cases:
//     xsim tb_power_funcsim -testplusarg SW=1011      (op=read, pattern=3)
//   ("+SW1011" i.e. -testplusarg SW1011 is accepted too, for shells that split
//    arguments at '=').
// The Tcl sweep records a SAIF file of /tb_power/dut/* once the fill pass is over.
// The instance must be called "dut" (the SAIF is loaded with -strip_path tb_power/dut).
//
// Define BEHAV (xvlog -d BEHAV) for the RTL run: adds a scoreboard that peeks
// into the DUT (not possible on the flattened netlist).
//////////////////////////////////////////////////////////////////////////////////
module tb_power;

    reg         clk  = 1'b0;
    reg         rstn = 1'b0;
    reg  [3:0]  SW   = 4'b0000;
    wire [15:0] LED;

    always #5 clk = ~clk;                      // 100 MHz

    bram_power_top dut (
        .CLK100MHZ  (clk),
        .CPU_RESETN (rstn),
        .SW         (SW),
        .LED        (LED)
    );

    reg [3:0] sw_arg;
    initial begin
        if ($value$plusargs("SW=%b", sw_arg) || $value$plusargs("SW%b", sw_arg))
            SW = sw_arg;
        else
            $display("WARNING: no +SW=<4 bits> plusarg, using SW=%b", SW);
        $display("tb_power: SW=%b (op=%s, pattern=%0d)", SW, SW[3] ? "read" : "write", SW[2:0]);
    end

    initial begin
        rstn = 1'b0;
        repeat (20) @(posedge clk);
        #1 rstn = 1'b1;
    end

    // correctness check: the read-back compare must never fire
    reg warned = 1'b0;
    always @(posedge clk)
        if (LED[3] === 1'b1 && !warned) begin
            warned <= 1'b1;
            $display("[%0d ns] FAIL: read-back mismatch (LED[3] set), SW=%b", $time, SW);
        end

`ifdef BEHAV
    // ---------------------------------------------------------------- RTL-only scoreboard
    integer n_wr = 0, n_rd = 0, n_bad = 0, n_show = 0, n_flip = 0;
    reg [31:0] prev_din = 32'd0;
    function integer popcount(input [31:0] v);
        integer k;
        begin
            popcount = 0;
            for (k = 0; k < 32; k = k + 1) popcount = popcount + v[k];
        end
    endfunction
    always @(posedge clk) begin
        if (dut.rd_v2) begin
            n_rd = n_rd + 1;
            if (dut.dout !== dut.gen_d2) begin
                n_bad = n_bad + 1;
                if (n_bad <= 5)
                    $display("[%0d ns] BAD read: dout=%h expected=%h", $time, dut.dout, dut.gen_d2);
            end
        end
        if (dut.we_r) begin
            n_wr = n_wr + 1;
            n_flip = n_flip + popcount(dut.din_r ^ prev_din);
            prev_din = dut.din_r;
        end
        // show the first few words that hit the BRAM after reset (and after the fill pass)
        if (!dut.rst && n_show < 6 && (dut.we_r || dut.rd_v2)) begin
            n_show = n_show + 1;
            $display("[%0d ns] addr_r=%0d we=%b din_r=%h dout=%h gen_d2=%h",
                     $time, dut.addr_r, dut.we_r, dut.din_r, dut.dout, dut.gen_d2);
        end
        if (dut.fill_done && dut.rd_v2 && n_rd == 1) n_show = 0;   // re-arm for the read pass
    end
    task report_scoreboard;
        $display("SCOREBOARD SW=%b: writes=%0d reads_checked=%0d mismatches=%0d avg_din_bit_flips_per_write=%0d/100 LED=%h",
                 SW, n_wr, n_rd, n_bad, (n_wr > 0) ? (n_flip * 100) / n_wr : 0, LED);
    endtask
    // RTL run: stop after the fill pass plus ~1.4 read/write passes
    initial begin
        #400000;
        report_scoreboard;
        $finish;
    end
`endif

endmodule

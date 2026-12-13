`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// ddr_power_top: Task 3 power test design for the DDR2.
//
// One netlist, every case. Set the switches, then press CPU_RESETN (the switches
// are sampled once, when calibration is done, and ignored afterwards so they do not
// add switching activity of their own).
//
//   SW[3]   operation : 0 = write only, 1 = read only
//   SW[2:0] pattern   : 0 all zeros            (0x0000 every word)
//                       1 all ones             (0xFFFF every word)
//                       2 alt zeros/ones       (0x0000, 0xFFFF, 0x0000, ...)  100 % toggle
//                       3 0x5555 / 0xAAAA      (alternating)                  100 % toggle
//                       4 pseudo-random        (16-bit LFSR, ~50 % toggle)
//                       5 toggle  25 %         (4  of 16 bits flip per word)
//                       6 toggle  50 %         (8  of 16 bits flip per word)
//                       7 toggle  75 %         (12 of 16 bits flip per word)
//
// Behaviour:
//   write only : writes the pattern over ALL 2^26 words, then starts again, forever.
//   read only  : first ONE fill pass writes the pattern (LED[1] on), then reads all
//                2^26 words forever (LED[2] on). The fill is needed so that the
//                data coming back from the DDR2 is the pattern under test and not
//                whatever was left in the chip.
//
//   LEDs: [0] calibrated   [1] fill pass running   [2] measuring (steady state)
//         [3] mismatch seen (read mode, sticky)    [4] timeout
//////////////////////////////////////////////////////////////////////////////////
module ddr_power_top (
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
    input  wire [3:0]  SW,
    output reg  [15:0] LED,

    // DDR2 pins -- constrained by the MIG IP, not by your XDC
    output wire [12:0] ddr2_addr,
    output wire [2:0]  ddr2_ba,
    output wire        ddr2_ras_n,
    output wire        ddr2_cas_n,
    output wire        ddr2_we_n,
    output wire [0:0]  ddr2_ck_p,
    output wire [0:0]  ddr2_ck_n,
    output wire [0:0]  ddr2_cke,
    output wire [0:0]  ddr2_cs_n,
    output wire [1:0]  ddr2_dm,
    output wire [0:0]  ddr2_odt,
    inout  wire [15:0] ddr2_dq,
    inout  wire [1:0]  ddr2_dqs_p,
    inout  wire [1:0]  ddr2_dqs_n
);

    // ------------------------------------------------------------------ params
    localparam [25:0] LAST_IDX = 26'h3FF_FFFF;   // 2^26 words = 128 MiB
    localparam [15:0] TIMEOUT  = 16'hFFFF;       // watchdog only, not a wait

    localparam [2:0] P_ZEROS = 3'd0,
                     P_ONES  = 3'd1,
                     P_ALT   = 3'd2,
                     P_5A    = 3'd3,
                     P_LFSR  = 3'd4,
                     P_T25   = 3'd5,
                     P_T50   = 3'd6,
                     P_T75   = 3'd7;

    // ------------------------------------------------------------------ clocks / reset
    wire clk200, clk100, locked;

    clk_wiz_0 u_clk (
        .clk_in1  (CLK100MHZ),
        .reset    (1'b0),
        .clk_out1 (clk200),
        .clk_out2 (clk100),
        .locked   (locked)
    );

    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk100 or negedge locked)
        if (!locked)          rst_sync <= 2'b11;
        else if (!CPU_RESETN) rst_sync <= 2'b11;
        else                  rst_sync <= {rst_sync[0], 1'b0};
    wire rst = rst_sync[1];

    // ------------------------------------------------------------------ ram2ddr
    reg  [26:0] ram_a;
    reg  [15:0] ram_dq_i;
    wire [15:0] ram_dq_o;
    reg         ram_cen, ram_oen, ram_wen;
    wire calib, ram_ack;

    ram2ddr u_ram (
        .clk_200MHz_i  (clk200),
        .rst_i         (~locked),
        .device_temp_i (12'd0),

        .ram_a         (ram_a),
        .ram_dq_i      (ram_dq_i),
        .ram_dq_o      (ram_dq_o),
        .ram_cen       (ram_cen),
        .ram_oen       (ram_oen),
        .ram_wen       (ram_wen),
        .ram_ub        (1'b0),
        .ram_lb        (1'b0),

        .calib_o       (calib),
        .ram_ack_o     (ram_ack),

        .ddr2_addr     (ddr2_addr),
        .ddr2_ba       (ddr2_ba),
        .ddr2_ras_n    (ddr2_ras_n),
        .ddr2_cas_n    (ddr2_cas_n),
        .ddr2_we_n     (ddr2_we_n),
        .ddr2_ck_p     (ddr2_ck_p),
        .ddr2_ck_n     (ddr2_ck_n),
        .ddr2_cke      (ddr2_cke),
        .ddr2_cs_n     (ddr2_cs_n),
        .ddr2_dm       (ddr2_dm),
        .ddr2_odt      (ddr2_odt),
        .ddr2_dq       (ddr2_dq),
        .ddr2_dqs_p    (ddr2_dqs_p),
        .ddr2_dqs_n    (ddr2_dqs_n)
    );

    // two-FF synchronizers into the clk100 domain
    reg [1:0] ack_sync = 2'b00, calib_sync = 2'b00;
    reg [3:0] sw_s0 = 4'd0, sw_s1 = 4'd0;
    always @(posedge clk100) begin
        ack_sync   <= {ack_sync[0],   ram_ack};
        calib_sync <= {calib_sync[0], calib};
        sw_s0      <= SW;
        sw_s1      <= sw_s0;
    end
    wire ack   = ack_sync[1];
    wire cal_s = calib_sync[1];

    // ------------------------------------------------------------------ data generator
    // The word sequence of a pass is fully determined by (pattern, word number), so
    // the read pass can regenerate exactly what the write pass stored and check it.
    function [15:0] init_data(input [2:0] p);
        case (p)
            P_ONES:  init_data = 16'hFFFF;
            P_5A:    init_data = 16'h5555;
            P_LFSR:  init_data = 16'hACE1;      // any non-zero seed
            default: init_data = 16'h0000;
        endcase
    endfunction

    function [15:0] next_data(input [15:0] d, input [2:0] p);
        case (p)
            P_ZEROS, P_ONES: next_data = d;                                  // never changes
            P_ALT,   P_5A:   next_data = ~d;                                 // every bit flips
            P_LFSR:          next_data = {d[14:0], d[15]^d[14]^d[12]^d[3]};  // x^16+x^15+x^13+x^4+1
            P_T25:           next_data = d ^ 16'h000F;                       //  4 bits flip
            P_T50:           next_data = d ^ 16'h00FF;                       //  8 bits flip
            default:         next_data = d ^ 16'h0FFF;                       // 12 bits flip
        endcase
    endfunction

    // ------------------------------------------------------------------ FSM
    localparam S_CALIB    = 3'd0,
               S_W_SETUP  = 3'd1,
               S_W_ACCESS = 3'd2,
               S_R_SETUP  = 3'd3,
               S_R_ACCESS = 3'd4,
               S_TIMEOUT  = 3'd5;

    reg [2:0]  state;
    reg [25:0] idx;
    reg [15:0] gen;          // data word of the current address
    reg [2:0]  pat;          // latched pattern
    reg        op_rd;        // latched operation
    reg        fill_done;    // first write pass finished
    reg        err_seen;
    reg [15:0] cnt;          // watchdog

    wire [26:0] addr = {idx, 1'b0};                    // byte address

    always @(posedge clk100) begin
        if (rst) begin
            state     <= S_CALIB;
            idx       <= 0;
            gen       <= 0;
            pat       <= 0;
            op_rd     <= 1'b0;
            fill_done <= 1'b0;
            err_seen  <= 1'b0;
            cnt       <= 0;
            ram_a     <= 0;
            ram_dq_i  <= 0;
            ram_cen   <= 1'b1;
            ram_oen   <= 1'b1;
            ram_wen   <= 1'b1;
        end else begin
            case (state)

            // switches are sampled here, once
            S_CALIB: begin
                if (cal_s) begin
                    pat   <= sw_s1[2:0];
                    op_rd <= sw_s1[3];
                    gen   <= init_data(sw_s1[2:0]);
                    idx   <= 0;
                    cnt   <= 0;
                    state <= S_W_SETUP;
                end
            end

            // ---------------- write pass (fill pass in read-only mode)
            S_W_SETUP: begin
                ram_a    <= addr;
                ram_dq_i <= gen;
                if (ram_a == addr && ram_dq_i == gen && !ack) begin
                    cnt     <= 0;
                    ram_cen <= 1'b0;
                    ram_wen <= 1'b0;
                    state   <= S_W_ACCESS;
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end

            S_W_ACCESS: begin
                if (ack) begin
                    cnt     <= 0;
                    ram_cen <= 1'b1;
                    ram_wen <= 1'b1;
                    if (idx == LAST_IDX) begin              // pass complete
                        idx       <= 0;
                        gen       <= init_data(pat);        // restart the sequence
                        fill_done <= 1'b1;
                        state     <= op_rd ? S_R_SETUP : S_W_SETUP;
                    end else begin
                        idx   <= idx + 1'b1;
                        gen   <= next_data(gen, pat);
                        state <= S_W_SETUP;
                    end
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end

            // ---------------- read pass (loops forever)
            // ram_dq_i is deliberately left untouched here, so the user write bus is quiet.
            S_R_SETUP: begin
                ram_a <= addr;
                if (ram_a == addr && !ack) begin
                    cnt     <= 0;
                    ram_cen <= 1'b0;
                    ram_oen <= 1'b0;
                    state   <= S_R_ACCESS;
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end

            S_R_ACCESS: begin
                if (ack) begin                              // ram_dq_o valid
                    cnt     <= 0;
                    ram_cen <= 1'b1;
                    ram_oen <= 1'b1;
                    if (ram_dq_o != gen) err_seen <= 1'b1;
                    if (idx == LAST_IDX) begin
                        idx <= 0;
                        gen <= init_data(pat);
                    end else begin
                        idx <= idx + 1'b1;
                        gen <= next_data(gen, pat);
                    end
                    state <= S_R_SETUP;
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end

            S_TIMEOUT: begin
                ram_cen <= 1'b1;
                ram_oen <= 1'b1;
                ram_wen <= 1'b1;
            end

            default: state <= S_CALIB;
            endcase
        end
    end

    // ------------------------------------------------------------------ LEDs (change only at pass boundaries)
    wire in_write = (state == S_W_SETUP) || (state == S_W_ACCESS);
    always @(posedge clk100) begin
        LED <= {11'd0,
                (state == S_TIMEOUT),          // [4]
                err_seen,                      // [3]
                fill_done,                     // [2] measuring
                in_write && !fill_done,        // [1] filling
                cal_s};                        // [0]
    end

endmodule
module ddr_test_top (
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,
    input  wire [1:0]  SW,
    output reg  [15:0] LED,
    output wire [6:0]  SEG,        // {CG..CA}, active low
    output wire        DP,
    output wire [7:0]  AN,         // active low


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
    localparam [15:0] TIMEOUT  = 16'hFFFF;       // watchdog only (~655 us), not a wait


    // ------------------------------------------------------------------ clocks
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
    (* mark_debug = "true" *) reg  [26:0] ram_a;
                              reg  [15:0] ram_dq_i;
    (* mark_debug = "true" *) wire [15:0] ram_dq_o;
    (* mark_debug = "true" *) reg         ram_cen, ram_oen, ram_wen;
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


    reg [1:0] ack_sync   = 2'b00;
    reg [1:0] calib_sync = 2'b00;
    always @(posedge clk100) begin
        ack_sync   <= {ack_sync[0],   ram_ack};
        calib_sync <= {calib_sync[0], calib};
    end
    (* mark_debug = "true" *) wire ack   = ack_sync[1];
    (* mark_debug = "true" *) wire cal_s = calib_sync[1];


    // ------------------------------------------------------------------ test pattern
    // Upper index bits are folded in so a fault on a high address line shows up.
    function [15:0] pattern(input [25:0] w);
        pattern = {w[7:0], ~w[7:0]} ^ {w[15:8], w[15:8]} ^ w[25:10] ^ 16'h5A3C;
    endfunction


    // ------------------------------------------------------------------ FSM (same states as before)
    localparam S_CALIB    = 3'd0,
               S_W_SETUP  = 3'd1,
               S_W_ACCESS = 3'd2,
               S_R_SETUP  = 3'd3,
               S_R_ACCESS = 3'd4,
               S_DONE     = 3'd5,
               S_TIMEOUT  = 3'd6;


    (* mark_debug = "true" *) reg [2:0]  state;
    (* mark_debug = "true" *) reg [25:0] idx;
    (* mark_debug = "true" *) reg [31:0] errors;
                              reg [15:0] cnt;          // watchdog
                              reg [31:0] wr_cycles, rd_cycles;


    wire [26:0] addr = {idx, 1'b0};                    // byte address
    wire [15:0] pat  = pattern(idx);


    always @(posedge clk100) begin
        if (rst) begin
            state     <= S_CALIB;
            idx       <= 0;
            errors    <= 0;
            cnt       <= 0;
            wr_cycles <= 0;
            rd_cycles <= 0;
            ram_a     <= 0;
            ram_dq_i  <= 0;
            ram_cen   <= 1'b1;
            ram_oen   <= 1'b1;
            ram_wen   <= 1'b1;
        end else begin


            // cycle counters: one count per clk while a pass is running
            if (state == S_W_SETUP || state == S_W_ACCESS) wr_cycles <= wr_cycles + 1'b1;
            if (state == S_R_SETUP || state == S_R_ACCESS) rd_cycles <= rd_cycles + 1'b1;


            case (state)


            S_CALIB: begin
                if (cal_s) begin
                    idx   <= 0;
                    cnt   <= 0;
                    state <= S_W_SETUP;
                end
            end


            // ---------------- write
            // SETUP: register address+data, then go as soon as they are in place
            // AND the wrapper is idle (ack low). No fixed delay.
            S_W_SETUP: begin
                ram_a    <= addr;
                ram_dq_i <= pat;
                if (ram_a == addr && ram_dq_i == pat && !ack) begin
                    cnt     <= 0;
                    ram_cen <= 1'b0;
                    ram_wen <= 1'b0;
                    state   <= S_W_ACCESS;
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end


            S_W_ACCESS: begin                   // hold until ack
                if (ack) begin
                    cnt     <= 0;
                    ram_cen <= 1'b1;
                    ram_wen <= 1'b1;
                    if (idx == LAST_IDX) begin
                        idx   <= 0;
                        state <= S_R_SETUP;
                    end else begin
                        idx   <= idx + 1'b1;
                        state <= S_W_SETUP;
                    end
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end


            // ---------------- read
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
                if (ack) begin                  // ram_dq_o is valid now
                    cnt     <= 0;
                    ram_cen <= 1'b1;
                    ram_oen <= 1'b1;
                    if (ram_dq_o != pat)
                        errors <= errors + 1'b1;
                    if (idx == LAST_IDX)
                        state <= S_DONE;
                    else begin
                        idx   <= idx + 1'b1;
                        state <= S_R_SETUP;
                    end
                end else if (cnt != TIMEOUT)
                    cnt <= cnt + 1'b1;
                else
                    state <= S_TIMEOUT;
            end


            S_DONE:    ;                        // stay until CPU_RESET
            S_TIMEOUT: begin
                ram_cen <= 1'b1;
                ram_oen <= 1'b1;
                ram_wen <= 1'b1;
            end


            default: state <= S_CALIB;
            endcase
        end
    end


    // ------------------------------------------------------------------ LEDs
    always @(posedge clk100) begin
        case (state)
            S_CALIB:                 LED <= 16'h0001;
            S_W_SETUP, S_W_ACCESS:   LED <= 16'h0002;
            S_R_SETUP, S_R_ACCESS:   LED <= 16'h0004;
            S_DONE:                  LED <= (errors == 0) ? 16'hFFFF
                                                          : {2'b10, errors[13:0]};
            S_TIMEOUT:               LED <= 16'hF00F;
            default:                 LED <= 16'h0000;
        endcase
    end


    // ------------------------------------------------------------------ 7-segment display
    reg [31:0] disp_val;
    always @(*) begin
        case (SW)
            2'b00:   disp_val = errors;
            2'b01:   disp_val = wr_cycles;
            2'b10:   disp_val = rd_cycles;
            default: disp_val = {6'd0, idx};
        endcase
    end


    reg [16:0] refresh = 17'd0;
    always @(posedge clk100) refresh <= refresh + 1'b1;


    wire [2:0] dsel = refresh[16:14];
    wire [3:0] nib  = disp_val[dsel*4 +: 4];


    reg [6:0] seg_r;
    always @(*) begin
        case (nib)                               // {g,f,e,d,c,b,a}
            4'h0: seg_r = 7'b1000000;
            4'h1: seg_r = 7'b1111001;
            4'h2: seg_r = 7'b0100100;
            4'h3: seg_r = 7'b0110000;
            4'h4: seg_r = 7'b0011001;
            4'h5: seg_r = 7'b0010010;
            4'h6: seg_r = 7'b0000010;
            4'h7: seg_r = 7'b1111000;
            4'h8: seg_r = 7'b0000000;
            4'h9: seg_r = 7'b0010000;
            4'hA: seg_r = 7'b0001000;
            4'hB: seg_r = 7'b0000011;
            4'hC: seg_r = 7'b1000110;
            4'hD: seg_r = 7'b0100001;
            4'hE: seg_r = 7'b0000110;
            default: seg_r = 7'b0001110;
        endcase
    end


    assign SEG = seg_r;
    assign DP  = 1'b1;
    assign AN  = ~(8'b0000_0001 << dsel);


endmodule

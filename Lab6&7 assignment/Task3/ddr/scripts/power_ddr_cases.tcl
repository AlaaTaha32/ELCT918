# =============================================================================
# power_ddr_cases.tcl -- Lab 7 Task 3 (DDR2 half): power per operation x pattern
#
# Opens the ONE routed checkpoint and, for each of the 16 cases, resets all
# switching activity, applies the case's activity (derived in
# reports/activity_derivation.md) and runs report_power.
#
# Run from build/ (after build_ddr.tcl):
#   vivado -mode batch -source ../scripts/power_ddr_cases.tcl -log power_cases.log -nojournal
# =============================================================================
set rpt [file normalize ../reports]
# SET_CTRL 1 (default): also set the DQ output-enable (G) and read-idle (H) nets.
# ONLY_DEFS 1: only define the procs (used by sens_ddr_ctrl.tcl).
if {![info exists ::SET_CTRL]}  { set ::SET_CTRL 1 }
if {![info exists ::ONLY_DEFS]} { set ::ONLY_DEFS 0 }
open_checkpoint ddr_power_routed.dcp

# ----------------------------------------------------------------- timing facts
# Measured on the board in Task 1 (same handshake controller), in clk100 cycles/word
set CYC_W 12.0       ;# 805,306,365 cycles / 2^26 words (300 MHz MIG, board run)
set CYC_R 28.4616    ;# 1,910,021,519 cycles / 2^26 words
set T_CLK100 10.0     ;# clk100 (clk_out2_clk_wiz_0)            -> ram_dq_i
set T_UI      6.6667  ;# MIG ui_clk (clk_pll_i), 2:1 of 300 MHz = 150 MHz -> wrapper regs, app_rd_data
set T_MEM     3.3333  ;# DDR2 memory clock (oserdes_clk), 300 MHz -> ddr2_dq ports, DQ T nets
set TW_W [expr {$CYC_W * $T_CLK100}]   ;# ns per word, write pass  (120 ns)
set TW_R [expr {$CYC_R * $T_CLK100}]   ;# ns per word, read pass   (284.6 ns)
set BURST_TCK 4.0     ;# BL8 on a DDR bus = 4 memory clocks
set WR_DRIVE_TCK 5.0  ;# write burst + preamble/postamble, memory clocks the FPGA drives DQ

# ----------------------------------------------------------------- patterns
# Every pattern except the LFSR has period 2: w0 (even words), w1 (odd words).
array set W0 {zeros 0x0000 ones 0xFFFF alt 0x0000 5a 0x5555 t25 0x0000 t50 0x0000 t75 0x0000}
array set W1 {zeros 0x0000 ones 0xFFFF alt 0xFFFF 5a 0xAAAA t25 0x000F t50 0x00FF t75 0x0FFF}
set PATS {zeros ones alt 5a lfsr t25 t50 t75}
array set SWCODE {zeros 0 ones 1 alt 2 5a 3 lfsr 4 t25 5 t50 6 t75 7}

# transitions per word of bit b (consecutive words) and its static probability
proc bit_tw {pat b} {
    if {$pat eq "lfsr"} { return 0.5 }
    return [expr {((($::W0($pat) ^ $::W1($pat)) >> $b) & 1)}]
}
proc bit_sp {pat b} {
    if {$pat eq "lfsr"} { return 0.5 }
    return [expr {((($::W0($pat) >> $b) & 1) + (($::W1($pat) >> $b) & 1)) / 2.0}]
}
# value of bit b in the word held after the fill pass (last word index is odd -> w1)
proc bit_hold {pat b} {
    if {$pat eq "lfsr"} { return 0.5 }
    return [expr {double(($::W1($pat) >> $b) & 1)}]
}
proc pct {trans_per_word tclk tword} { return [expr {100.0 * $trans_per_word * $tclk / $tword}] }

# ----------------------------------------------------------------- net groups
proc q_net {cell} { return [get_nets -of_objects [get_pins $cell/Q]] }
set MIGP u_ram/Inst_DDR/u_ddr_mig/u_memc_ui_top_std/mem_intfc0
set N(read_idle) [get_nets -of_objects [get_pins $MIGP/mc0/mc_read_idle_r_reg/Q]]
proc dq_t_net {b} {
    return [get_nets "$::MIGP/ddr_phy_top0/u_ddr_mc_phy_wrapper/gen_dq_iobuf_HR.gen_dq_iobuf\[$b\].u_iobuf_dq/T"]
}
# sanity: every group has 16 bits
foreach b {0 15} {
    foreach obj [list [q_net "ram_dq_i_reg\[$b\]"] [q_net "u_ram/in_s1_reg\[[expr {$b+5}]\]"] \
                      [q_net "u_ram/in_s2_reg\[[expr {$b+5}]\]"] [q_net "u_ram/d_r_reg\[$b\]"] \
                      [q_net "u_ram/ram_dq_o_reg\[$b\]"] [dq_t_net $b] \
                      [get_nets "u_ram/Inst_DDR/app_rd_data\[[expr {$b+48}]\]"] [get_ports "ddr2_dq\[$b\]"]] {
        if {[llength $obj] != 1} { error "net lookup failed for bit $b" }
    }
}

proc sa {obj sp tr} {
    set_switching_activity -static_probability [format %.4f $sp] -toggle_rate [format %.4f $tr] $obj
}

# ----------------------------------------------------------------- one case
proc apply_case {op pat} {
    reset_switching_activity -all
    # quasi-static board inputs
    set_switching_activity -static_probability 1 -toggle_rate 0 [get_ports CPU_RESETN]
    set code [expr {$::SWCODE($pat) + ($op eq "read" ? 8 : 0)}]
    for {set i 0} {$i < 4} {incr i} {
        set_switching_activity -static_probability [expr {($code >> $i) & 1}] -toggle_rate 0 [get_ports "SW\[$i\]"]
    }
    for {set b 0} {$b < 16} {incr b} {
        set tw [bit_tw $pat $b]
        set sp [bit_sp $pat $b]
        set hold [bit_hold $pat $b]
        set wrnets [list [q_net "ram_dq_i_reg\[$b\]"] [q_net "u_ram/in_s1_reg\[[expr {$b+5}]\]"] \
                         [q_net "u_ram/in_s2_reg\[[expr {$b+5}]\]"] [q_net "u_ram/d_r_reg\[$b\]"]]
        set rdo [q_net "u_ram/ram_dq_o_reg\[$b\]"]
        if {$op eq "write"} {
            # user/wrapper write path: one new word every TW_W ns. ram_dq_i is timed on clk100,
            # the wrapper registers (in_s1, in_s2, d_r) on ui_clk.
            sa [lindex $wrnets 0] $sp [pct $tw $::T_CLK100 $::TW_W]
            foreach n [lrange $wrnets 1 end] { sa $n $sp [pct $tw $::T_UI $::TW_W] }
            # read path idle: ram_dq_o keeps its reset value 0
            sa $rdo 0 0
            # app_rd_data idle, holds calibration leftovers (unknown -> 0.5)
            for {set j 0} {$j < 4} {incr j} { sa [get_nets "u_ram/Inst_DDR/app_rd_data\[[expr {16*$j+$b}]\]"] 0.5 0 }
            # DQ pins: all 8 beats of a burst carry the same word -> tw transitions per word
            sa [get_ports "ddr2_dq\[$b\]"] $sp [pct $tw $::T_MEM $::TW_W]
            # DQ output enable (T=1 tristate): driven WR_DRIVE_TCK of every word, 2 edges per word
            if {$::SET_CTRL} { sa [dq_t_net $b] [expr {1.0 - $::WR_DRIVE_TCK * $::T_MEM / $::TW_W}] [pct 2 $::T_MEM $::TW_W] }
        } else {
            # write path idle: holds the last fill word
            foreach n $wrnets { sa $n $hold 0 }
            # ram_dq_o: one new word every CYC_R ui_clk cycles
            sa $rdo $sp [pct $tw $::T_UI $::TW_R]
            # app_rd_data: 2 beats/word; beat = 4 consecutive words. Period-2 patterns give
            # identical beats -> constant; LFSR -> 2 x 0.5 = 1 transition per word.
            for {set j 0} {$j < 4} {incr j} {
                set n [get_nets "u_ram/Inst_DDR/app_rd_data\[[expr {16*$j+$b}]\]"]
                if {$pat eq "lfsr"} {
                    sa $n 0.5 [pct 1 $::T_UI $::TW_R]
                } else {
                    set w [expr {($j % 2) ? $::W1($pat) : $::W0($pat)}]
                    sa $n [expr {($w >> $b) & 1}] 0
                }
            }
            # DQ pins: every word = one full BL8 burst of 8 consecutive pattern words
            sa [get_ports "ddr2_dq\[$b\]"] $sp [pct [expr {8.0 * $tw}] $::T_MEM $::TW_R]
            # FPGA never drives DQ in read-only steady state
            if {$::SET_CTRL} { sa [dq_t_net $b] 1 0 }
        }
    }
    # input buffer / termination disable (MIG mc_read_idle): 1 while no read is in flight
    if {!$::SET_CTRL} {
        # leave the read-idle net vectorless
    } elseif {$op eq "write"} {
        sa $::N(read_idle) 1 0
    } else {
        # read in flight ~ (CYC_R - CYC_W) of every CYC_R cycles (extra read latency vs write)
        sa $::N(read_idle) [expr {$::CYC_W / $::CYC_R}] [pct 2 $::T_UI $::TW_R]
    }
}

# ----------------------------------------------------------------- run the 16 cases
if {$::ONLY_DEFS} { return }
foreach op {write read} {
    foreach pat $PATS {
        apply_case $op $pat
        report_power -file [file join $rpt power_ddr_${op}_${pat}.rpt]
        # same estimate with full precision (the .rpt rounds to 1 mW)
        file mkdir [file join $rpt xpe]
        report_power -xpe [file join $rpt xpe power_ddr_${op}_${pat}.xpe]
        puts "SUMMARY: case $op $pat done"
        if {($op eq "write" && $pat eq "alt") || ($op eq "read" && $pat eq "t25")} {
            # proof that the settings took effect
            set f [file join $rpt switching_check_${op}_${pat}.txt]
            report_switching_activity -file $f [get_ports {ddr2_dq[0] ddr2_dq[4] ddr2_dq[15]}]
            report_switching_activity -append -file $f \
                [get_nets [list [q_net {ram_dq_i_reg[0]}] [q_net {ram_dq_i_reg[15]}] \
                               [q_net {u_ram/in_s2_reg[5]}] [q_net {u_ram/d_r_reg[0]}] \
                               [q_net {u_ram/ram_dq_o_reg[0]}] [q_net {u_ram/ram_dq_o_reg[15]}] \
                               {u_ram/Inst_DDR/app_rd_data[0]} {u_ram/Inst_DDR/app_rd_data[16]} \
                               [dq_t_net 0] $N(read_idle)]]
        }
    }
}
puts "SUMMARY: all cases done"

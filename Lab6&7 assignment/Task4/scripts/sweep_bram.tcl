# -----------------------------------------------------------------------------
# sweep_bram.tcl  --  Task 4.1: largest initialised BRAM per DATA_W
#
#   vivado -mode batch -source scripts/sweep_bram.tcl                 (all widths)
#   vivado -mode batch -source scripts/sweep_bram.tcl -tclargs 8 16   (some widths)
#
# Run from the Lab7_task4 folder. For each width: DEPTH doubles from 16 Ki,
# then bisects between the last pass and the first failure (resolution
# max(1 Ki, last_ok/16)). Stops at implementation failure or 100 % BRAM.
# Outputs:
#   init/init_W<w>_D<d>.mem        generated init files
#   reports/bram/*.rpt             raw utilization / timing reports per run
#   results/bram_summary.csv       one line per run (incl. efficiency eta)
#   results/bram_errors.log        the Vivado message whenever a run fails (4.1.4)
# -----------------------------------------------------------------------------
set ROOT [file normalize [pwd]]
source $ROOT/scripts/common.tcl
source $ROOT/scripts/gen_init.tcl
file mkdir $ROOT/reports/bram $ROOT/results $ROOT/init

set widths {8 16 18 32 36}
if {[llength $argv] > 0} { set widths $argv }

proc run_bram {W D} {
    global ROOT PART AVAIL
    set tag  W${W}_D${D}
    puts "\n=================== BRAM $tag ==================="
    set init [gen_init $W $D $ROOT/init/init_$tag.mem]

    # configuration header read by bram_dse_top.v
    set fh [open $ROOT/rtl/bram_cfg.vh w]
    puts $fh "`define CFG_DATA_W $W"
    puts $fh "`define CFG_DEPTH  $D"
    puts $fh "`define CFG_INIT   \"$init\""
    close $fh

    catch {close_design}
    set status ok
    set err ""
    if {[catch {
        read_verilog [list $ROOT/rtl/BRAM_top.v $ROOT/rtl/bram_dse_top.v]
        read_xdc -mode out_of_context $ROOT/constraints/bram_dse.xdc
        synth_design -top bram_dse_top -part $PART -mode out_of_context \
                     -include_dirs $ROOT/rtl
        opt_design
        place_design
        route_design
    } err]} {
        set status fail
    }

    if {$status eq "fail"} {
        set fh [open $ROOT/results/bram_errors.log a]
        puts $fh "---- $tag ----\n$err\n"
        close $fh
        csv_append $ROOT/results/bram_summary.csv \
            {DATA_W DEPTH status RAMB36 RAMB18 tiles LUT FF WNS_ns eta} \
            [list $W $D fail - - - - - - -]
        return fail
    }

    report_utilization    -file $ROOT/reports/bram/util_$tag.rpt
    report_timing_summary -file $ROOT/reports/bram/timing_$tag.rpt
    array set m [collect_metrics]

    # did Vivado keep it in block RAM? (4.1.4: it may fall back to LUT RAM)
    set lutram [llength [get_cells -hier -quiet -filter {REF_NAME =~ RAM* && REF_NAME !~ RAMB*}]]
    if {$m(BRAM) > 0} {
        set eta [format %.3f [expr {double($W) * $D / ($m(BRAM) * 36864.0)}]]
    } else { set eta 0 }
    if {$lutram > 0} { set status "ok_lutram$lutram" }

    csv_append $ROOT/results/bram_summary.csv \
        {DATA_W DEPTH status RAMB36 RAMB18 tiles LUT FF WNS_ns eta} \
        [list $W $D $status $m(RAMB36) $m(RAMB18) $m(BRAM) $m(LUT) $m(FF) $m(WNS) $eta]

    if {$m(BRAM) >= $AVAIL(BRAM)} { return full }
    return ok
}

foreach W $widths {
    # powers of two while they fit the device (135 x 36 Kb), then ONE depth just
    # 5 % over the raw capacity (forces the failure without a huge, slow design)
    set cap_bits [expr {135 * 36864}]
    set coarse {}
    for {set d 16384} {$W * $d <= $cap_bits} {set d [expr {$d * 2}]} { lappend coarse $d }
    lappend coarse [expr {int(ceil($cap_bits * 1.05 / $W / 1024.0)) * 1024}]
    # bisection resolution: 1 Ki words, or 1/16 of the size reached, whichever is larger
    set max [dse_search [list run_bram $W] $coarse 1024 0.0625]
    puts "\n>>> DATA_W=$W : largest implemented DEPTH = $max\n"
    csv_append $ROOT/results/bram_max.csv {DATA_W max_DEPTH} [list $W $max]
}

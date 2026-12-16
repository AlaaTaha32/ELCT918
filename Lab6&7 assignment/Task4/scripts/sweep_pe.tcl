# -----------------------------------------------------------------------------
# sweep_pe.tcl  --  Task 4.2: maximum number of PEs
#
#   vivado -mode batch -source scripts/sweep_pe.tcl -tclargs lut    (4.2.2)
#   vivado -mode batch -source scripts/sweep_pe.tcl -tclargs dsp    (4.2.3)
#   vivado -mode batch -source scripts/sweep_pe.tcl -tclargs spad   (4.2.5)
#   optional 2nd arg = G (rows per shared accumulator, default 8)
#
# Run from the Lab7_task4 folder. N_PE doubles 1,2,4,...,2048, then bisects
# (resolution 8 PEs) between the last pass and the first failure.
# A run FAILS if implementation errors out or WNS < 0 at 100 MHz.
# Outputs:
#   reports/pe_<variant>/{util,timing,power}_N<n>.rpt   raw reports
#   results/pe_summary.csv                              one line per run
#   results/pe_errors.log                               failure messages
# -----------------------------------------------------------------------------
set ROOT [file normalize [pwd]]
source $ROOT/scripts/common.tcl

set VARIANT [expr {[llength $argv] > 0 ? [lindex $argv 0] : "lut"}]
set G       [expr {[llength $argv] > 1 ? [lindex $argv 1] : 8}]
set RDIR    $ROOT/reports/pe_${VARIANT}_G$G
file mkdir $RDIR $ROOT/results

proc run_pe {n} {
    global ROOT PART AVAIL VARIANT G RDIR
    puts "\n=================== PE $VARIANT G=$G N_PE=$n ==================="
    set defs {}
    set scratch 0
    if {$VARIANT eq "dsp"}  { set defs {-verilog_define FORCE_DSP} }
    if {$VARIANT eq "spad"} { set scratch 1 }

    catch {close_design}
    set status ok
    if {[catch {
        read_verilog -sv $ROOT/rtl/pe_array.v
        read_xdc $ROOT/constraints/pe_array.xdc
        synth_design -top pe_array -part $PART -include_dirs [list $ROOT/rtl $ROOT/rtl/pe] \
                     -generic N_PE=$n -generic G=$G -generic SCRATCH=$scratch {*}$defs
        opt_design
        place_design
        route_design
    } err]} {
        set status fail
        set fh [open $ROOT/results/pe_errors.log a]
        puts $fh "---- $VARIANT G=$G N_PE=$n ----\n$err\n"
        close $fh
        csv_append $ROOT/results/pe_summary.csv \
            {variant G N_PE status LUT FF DSP BRAM LUT_pct FF_pct DSP_pct BRAM_pct WNS_ns P_total_W P_dyn_W} \
            [list $VARIANT $G $n fail - - - - - - - - - - -]
        return fail
    }

    report_utilization    -file $RDIR/util_N$n.rpt
    report_timing_summary -file $RDIR/timing_N$n.rpt
    report_power          -file $RDIR/power_N$n.rpt
    array set m [collect_metrics]

    if {$m(WNS) ne "inf" && $m(WNS) < 0} { set status fail_timing }
    set pct {}
    foreach r {LUT FF DSP BRAM} {
        lappend pct [format %.2f [expr {100.0 * $m($r) / $AVAIL($r)}]]
    }
    csv_append $ROOT/results/pe_summary.csv \
        {variant G N_PE status LUT FF DSP BRAM LUT_pct FF_pct DSP_pct BRAM_pct WNS_ns P_total_W P_dyn_W} \
        [concat [list $VARIANT $G $n $status $m(LUT) $m(FF) $m(DSP) $m(BRAM)] $pct \
                [list $m(WNS) $m(PTOT) $m(PDYN)]]

    if {$status ne "ok"} { return fail }
    return ok
}

set coarse {1 2 4 8 16 32 64 128 256 512 1024 2048}
set max [dse_search run_pe $coarse 8]
puts "\n>>> variant=$VARIANT G=$G : maximum N_PE = $max\n"
csv_append $ROOT/results/pe_max.csv {variant G max_N_PE} [list $VARIANT $G $max]

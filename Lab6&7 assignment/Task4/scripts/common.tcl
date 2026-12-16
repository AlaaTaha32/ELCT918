# -----------------------------------------------------------------------------
# common.tcl  --  helpers shared by sweep_bram.tcl and sweep_pe.tcl
# -----------------------------------------------------------------------------
set PART xc7a100tcsg324-1
# device totals (xc7a100t)
array set AVAIL {LUT 63400 FF 126800 DSP 240 BRAM 135}

# first number after "| <name> |" in a report_utilization table
proc util_val {rpt name} {
    set re "\\|\\s*[string map {* \\* / \\/ ( \\( ) \\)} $name]\\s*\\|\\s*(\[0-9.\]+)"
    if {[regexp $re $rpt -> v]} { return $v }
    return 0
}

# collect the numbers we need from the routed design
proc collect_metrics {} {
    set u [report_utilization -return_string]
    set m(LUT)    [util_val $u "Slice LUTs"]
    if {$m(LUT) == 0} { set m(LUT) [util_val $u "CLB LUTs"] }
    set m(FF)     [util_val $u "Slice Registers"]
    if {$m(FF) == 0}  { set m(FF)  [util_val $u "CLB Registers"] }
    set m(BRAM)   [util_val $u "Block RAM Tile"]
    set m(RAMB36) [util_val $u "RAMB36/FIFO*"]
    set m(RAMB18) [util_val $u "RAMB18"]
    set m(DSP)    [util_val $u "DSPs"]
    set wns [get_property SLACK [lindex [get_timing_paths -max_paths 1 -setup] 0]]
    if {$wns eq ""} { set wns "inf" }
    set m(WNS) $wns
    set p [report_power -return_string]
    set m(PTOT) 0; set m(PDYN) 0
    regexp {Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)} $p -> m(PTOT)
    regexp {Dynamic \(W\)\s*\|\s*([0-9.]+)}             $p -> m(PDYN)
    return [array get m]
}

# append one line to a CSV (writes the header the first time)
proc csv_append {file header values} {
    set new [expr {![file exists $file]}]
    set fh [open $file a]
    if {$new} { puts $fh [join $header ,] }
    puts $fh [join $values ,]
    close $fh
}

# Doubling + bisection search.
#   run_cmd  : command prefix; called as {*}$run_cmd $n, returns "ok", "full" or "fail"
#              ("full" = fits but device resource is at 100 %, stop and keep it)
#   coarse   : increasing list of sizes to try first
#   step     : stop refining when (first_fail - last_ok) <= max(step, last_ok*rel)
#   rel      : relative resolution (0 = absolute step only)
# Returns the largest size that passed.
proc dse_search {run_cmd coarse step {rel 0}} {
    set last_ok 0; set first_bad 0
    foreach n $coarse {
        set s [{*}$run_cmd $n]
        if {$s eq "ok"}   { set last_ok $n; continue }
        if {$s eq "full"} { return $n }
        set first_bad $n; break
    }
    if {$first_bad == 0} { return $last_ok }
    set tol [expr {max($step, int($last_ok * $rel))}]
    set step [expr {(($tol + $step - 1) / $step) * $step}]
    while {$first_bad - $last_ok > $step} {
        set mid [expr {(($last_ok + $first_bad) / 2 / $step) * $step}]
        if {$mid <= $last_ok} { set mid [expr {$last_ok + $step}] }
        if {$mid >= $first_bad} break
        set s [{*}$run_cmd $mid]
        if {$s eq "ok"} {
            set last_ok $mid
        } elseif {$s eq "full"} {
            return $mid
        } else {
            set first_bad $mid
        }
    }
    return $last_ok
}

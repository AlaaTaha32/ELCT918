# sens_ddr_ctrl.tcl -- sensitivity check: same data activity as power_ddr_cases.tcl but the
# DQ output-enable (T) and mc read-idle nets left vectorless (groups G and H not set).
# Run from build/:
#   vivado -mode batch -source ../scripts/sens_ddr_ctrl.tcl -log sens_ctrl.log -nojournal
set ::SET_CTRL 0
set ::ONLY_DEFS 1
source ../scripts/power_ddr_cases.tcl
foreach op {write read} {
    foreach pat {zeros alt} {
        apply_case $op $pat
        report_power -file [file join $rpt sens_nodir_ddr_${op}_${pat}.rpt]
        puts "SUMMARY: sens $op $pat done"
    }
}

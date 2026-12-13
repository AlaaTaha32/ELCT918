# =============================================================================
# build_ddr.tcl  --  Lab 7 Task 3 (DDR2 half): non-project build of ddr_power_top
#
# Run from the build/ directory:
#   cd build
#   vivado -mode batch -source ../scripts/build_ddr.tcl -log build_ddr.log -nojournal
#
# Produces build/ddr_power_routed.dcp and reports/{util,timing,power_vectorless}
# =============================================================================
set part   xc7a100tcsg324-1
set root   [file normalize ..]
set rpt    [file join $root reports]
set ipdir  [file join [pwd] ip_gen]

file mkdir $rpt
create_project -in_memory -part $part
set_property target_language Verilog [current_project]
set_property default_lib xil_defaultlib [current_project]
# the MIG xci was created in a board project (Nexys 4 board file, same xc7a100t);
# its customization GUI needs a current board, otherwise read_ip fails
set_property board_part_repo_paths [list [file join $::env(APPDATA) Xilinx Vivado 2023.2 xhub board_store xilinx_board_store]] [current_project]
set_property board_part digilentinc.com:nexys4:part0:1.1 [current_project]

# ---- IP: copy the xci (and the MIG .prj files) into a scratch dir so the
#      generated outputs never land next to the sources
file mkdir $ipdir
foreach ip {ddr clk_wiz_0} {
    file mkdir [file join $ipdir $ip]
    foreach f [glob -directory [file join $root ip $ip] *] {
        file copy -force $f [file join $ipdir $ip]
    }
    read_ip [list [file join $ipdir $ip $ip.xci]]
}
set ips [get_ips]
puts "INFO: IPs = $ips  (ddr XML_INPUT_FILE = [get_property CONFIG.XML_INPUT_FILE [get_ips ddr]])"
foreach ip $ips {
    if {[get_property IS_LOCKED $ip]} { upgrade_ip $ip }
}
generate_target all $ips
foreach ip $ips { synth_ip $ip }

# ---- user sources
read_vhdl    [list [file join $root rtl ram2ddr_fixed.vhd]]
read_verilog [list [file join $root rtl ddr_power_top.v]]
read_xdc     [list [file join $root constraints nexys4ddr_ddr_power.xdc]]

# ---- implementation
synth_design -top ddr_power_top -part $part
opt_design
place_design
route_design

write_checkpoint -force ddr_power_routed.dcp
report_utilization                 -file [file join $rpt util_ddr.rpt]
report_utilization -hierarchical -hierarchical_depth 4 -file [file join $rpt util_ddr_hier.rpt]
report_timing_summary -max_paths 10 -file [file join $rpt timing_ddr.rpt]
report_clocks                      -file [file join $rpt clocks_ddr.rpt]
report_power                       -file [file join $rpt power_ddr_vectorless.rpt]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "SUMMARY: build done  WNS=$wns  WHS=$whs"

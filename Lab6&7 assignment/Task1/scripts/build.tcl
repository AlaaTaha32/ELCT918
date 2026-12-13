# =============================================================================
# build.tcl -- Lab 7 Task 1: non-project build of ddr_test_top with the MIG
# regenerated at the tutorial setting (memory clock 3333 ps = 300 MHz,
# input clock 5000 ps = 200 MHz from clk_wiz_0).
#
# Run from the Task1 folder:
#   vivado -mode batch -nojournal -log build/build.log -source scripts/build.tcl
# =============================================================================
set part  xc7a100tcsg324-1
set root  [file normalize .]
set bld   [file join $root build]
set rpt   [file join $root reports]
set ipgen [file join $bld ip_gen]
file mkdir $bld $rpt $ipgen

create_project -in_memory -part $part
set_property target_language Verilog [current_project]
set_property board_part_repo_paths [list [file join $::env(APPDATA) Xilinx Vivado 2023.2 xhub board_store xilinx_board_store]] [current_project]
set_property board_part digilentinc.com:nexys4:part0:1.1 [current_project]

# ---- IP (copied to build/ip_gen so generated files never mix with sources)
foreach ip {ddr clk_wiz_0} {
    file mkdir [file join $ipgen $ip]
    foreach f [glob -directory [file join $root ip $ip] *] { file copy -force $f [file join $ipgen $ip] }
    read_ip [list [file join $ipgen $ip $ip.xci]]
}
puts "INFO: ddr XML_INPUT_FILE = [get_property CONFIG.XML_INPUT_FILE [get_ips ddr]]"
foreach ip [get_ips] { if {[get_property IS_LOCKED $ip]} { upgrade_ip $ip } }
generate_target all [get_ips]
foreach ip [get_ips] { synth_ip $ip }

# MIG alone: the IP's own out-of-context synthesis utilization + its summary
set ddr_dir [file dirname [get_files -of_objects [get_ips ddr] -filter {FILE_TYPE == XCI}]]
if {[catch {get_files -of_objects [get_ips ddr] *.dcp} dcps] == 0 && [llength $dcps]} {
    open_checkpoint [lindex $dcps 0]
    report_utilization -file [file join $rpt utilization_mig_alone_synth.rpt]
    close_design
}
foreach f [glob -nocomplain -directory $ddr_dir -types f */datasheet.txt */*/datasheet.txt datasheet.txt] {
    file copy -force $f [file join $rpt mig_datasheet.txt]
}
foreach f [glob -nocomplain [file join $ddr_dir ddr user_design rtl ddr.v] [file join $ddr_dir ddr user_design rtl ddr_mig.v]] {
    puts "INFO: generated $f"
}

# ---- user sources (unchanged from the student's design)
read_vhdl    [list [file join $root rtl ram2ddr_fixed.vhd]]
read_verilog [list [file join $root rtl ddr_test_top.v]]
read_xdc     [list [file join $root constraints nexys4ddr_ddr_test.xdc]]

synth_design -top ddr_test_top -part $part
opt_design
place_design
phys_opt_design
route_design

write_checkpoint -force [file join $bld ddr_test_top_routed.dcp]
report_utilization                                    -file [file join $rpt utilization_impl.rpt]
report_utilization -hierarchical -hierarchical_depth 3 -file [file join $rpt utilization_impl_hier.rpt]
report_timing_summary -max_paths 10                   -file [file join $rpt timing_impl.rpt]
report_clocks                                         -file [file join $rpt clocks_impl.rpt]
report_drc                                            -file [file join $rpt drc_impl.rpt]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
write_bitstream -force [file join $bld ddr_test_top.bit]
file copy -force [file join $bld ddr_test_top.bit] [file join [file dirname $root] Bitstreams 1_ddr_test_top_300MHz.bit]
puts "SUMMARY: WNS=$wns WHS=$whs"

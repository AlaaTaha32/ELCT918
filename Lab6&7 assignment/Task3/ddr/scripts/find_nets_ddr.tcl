# find_nets_ddr.tcl -- list the data nets of the routed design and the clocks Vivado
# associates with them.  Run from build/:
#   vivado -mode batch -source ../scripts/find_nets_ddr.tcl -log find_nets.log -nojournal
open_checkpoint ddr_power_routed.dcp
set rpt [file normalize ../reports/nets_ddr.txt]
set fh [open $rpt w]

proc show {fh title objs} {
    puts $fh "=== $title : [llength $objs] objects"
    foreach o [lsort -dictionary $objs] { puts $fh "    $o" }
}

show $fh "ports ddr2_dq"  [get_ports ddr2_dq*]
show $fh "nets ram_dq_i (top)" [get_nets -quiet {ram_dq_i[*]}]
show $fh "nets ram_dq_o (top)" [get_nets -quiet {ram_dq_o[*]}]
show $fh "u_ram nets *in_s1*"  [get_nets -quiet -hier -filter {NAME =~ u_ram/in_s1*}]
show $fh "u_ram nets *in_s2*"  [get_nets -quiet -hier -filter {NAME =~ u_ram/in_s2*}]
show $fh "u_ram nets *d_r*"    [get_nets -quiet -hier -filter {NAME =~ u_ram/d_r*}]
show $fh "u_ram nets *ram_dq_o*" [get_nets -quiet -hier -filter {NAME =~ u_ram/ram_dq_o*}]
show $fh "u_ram nets *mem_wdf_data*" [get_nets -quiet -hier -filter {NAME =~ u_ram/mem_wdf_data*}]
show $fh "u_ram nets *mem_rd_data*"  [get_nets -quiet -hier -filter {NAME =~ u_ram/mem_rd_data*}]
show $fh "MIG nets app_wdf_data" [get_nets -quiet -hier -filter {NAME =~ u_ram/Inst_DDR/app_wdf_data*}]
show $fh "MIG nets app_rd_data"  [get_nets -quiet -hier -filter {NAME =~ u_ram/Inst_DDR/app_rd_data*}]
show $fh "cells u_ram regs (not MIG)" [get_cells -quiet -hier -filter {NAME =~ u_ram/* && NAME !~ u_ram/Inst_DDR/* && IS_PRIMITIVE && REF_NAME =~ FD*}]

# pins on the dq IOBUFs
set dqc [get_cells -quiet -of [get_nets -quiet -of [get_ports {ddr2_dq[0]}]]]
puts $fh "=== cells on ddr2_dq\[0\]: $dqc  ref=[get_property REF_NAME $dqc]"
foreach c $dqc {
    foreach p [get_pins -of $c] {
        puts $fh "    pin $p  dir=[get_property DIRECTION $p] net=[get_nets -quiet -of $p]"
    }
}

# clocks
puts $fh "=== clocks"
foreach c [get_clocks] { puts $fh "    $c  period=[get_property PERIOD $c]" }

close $fh

# what does Vivado think the clock/activity of these objects is (vectorless)?
# (signal rate [Mtr/s] / toggle rate [%] x 100 = frequency of the clock Vivado uses)
# note: after synthesis the top-level ram_dq_i nets are named in_bus[5..20]; use the register Q pins
report_switching_activity -file ../reports/switching_probe_vectorless.txt [get_ports {ddr2_dq[0] ddr2_dq[1]}]
report_switching_activity -append -file ../reports/switching_probe_vectorless.txt \
    [get_nets [list [get_nets -of [get_pins {ram_dq_i_reg[0]/Q}]] [get_nets -of [get_pins {u_ram/d_r_reg[0]/Q}]] \
                    [get_nets -of [get_pins {u_ram/ram_dq_o_reg[0]/Q}]] {u_ram/Inst_DDR/app_rd_data[0]}]]
puts "SUMMARY: find_nets done"

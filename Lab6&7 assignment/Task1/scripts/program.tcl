# -----------------------------------------------------------------------------
# program.tcl -- download Bitstreams/1_ddr_test_top_300MHz.bit to the Nexys 4 DDR over USB-JTAG
#
#   vivado -mode batch -nojournal -source scripts/program.tcl   (from the Task1 folder)
# -----------------------------------------------------------------------------
set root [file normalize [file dirname [info script]]/..]
set bit  [file normalize $root/../Bitstreams/1_ddr_test_top_300MHz.bit]

open_hw_manager
connect_hw_server -allow_non_jtag
set targets [get_hw_targets -quiet]
if {[llength $targets] == 0} {
    puts "PROGRAM: ERROR no board found - check the USB cable and the POWER switch"
    exit 1
}
open_hw_target [lindex $targets 0]
set dev [lindex [get_hw_devices -quiet xc7a100t*] 0]
if {$dev eq ""} {
    puts "PROGRAM: ERROR no xc7a100t on the JTAG chain: [get_hw_devices]"
    exit 1
}
current_hw_device $dev
set_property PROGRAM.FILE $bit $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "PROGRAM: DONE=[get_property REGISTER.IR.BIT5_DONE $dev]  device $dev programmed with $bit"
close_hw_target
disconnect_hw_server
close_hw_manager

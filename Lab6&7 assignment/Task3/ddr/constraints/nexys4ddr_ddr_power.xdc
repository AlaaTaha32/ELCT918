## =============================================================================
## nexys4ddr_ddr_power.xdc
## Constraints for ddr_power_top.v + ram2ddr_fixed.vhd   (Lab 7, Task 3, DDR2)
## Board: Digilent Nexys 4 DDR / Nexys A7-100T  (xc7a100tcsg324-1)
##
## NOTE: The DDR2 pins (ddr2_*) are NOT constrained here. The MIG IP ("ddr")
##       carries its own pin/IO-standard constraints. Do not add them again.
## Changes w.r.t. nexys4ddr_ddr_test.xdc:
##   - SW reduced to SW[3:0]   (SW[4] no longer exists as a port)
##   - 7-segment pins (SEG, DP, AN) removed: ddr_power_top has no display
##   - the unused BTNC comment and the ILA note are dropped
## =============================================================================

## -----------------------------------------------------------------------------
## Clock: 100 MHz board oscillator
## -----------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN E3 IOSTANDARD LVCMOS33} [get_ports CLK100MHZ]
create_clock -period 10.000 -name sys_clk_pin -waveform {0.000 5.000} -add [get_ports CLK100MHZ]

## -----------------------------------------------------------------------------
## Reset: CPU_RESET push-button (active low)
## -----------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN C12 IOSTANDARD LVCMOS33} [get_ports CPU_RESETN]

## -----------------------------------------------------------------------------
## Switches
##   SW[3]   operation : 0 write only, 1 read only
##   SW[2:0] pattern   : 0 zeros, 1 ones, 2 alt 0/1, 3 5555/AAAA, 4 LFSR,
##                       5 toggle 25 %, 6 toggle 50 %, 7 toggle 75 %
## -----------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN J15 IOSTANDARD LVCMOS33} [get_ports {SW[0]}]
set_property -dict {PACKAGE_PIN L16 IOSTANDARD LVCMOS33} [get_ports {SW[1]}]
set_property -dict {PACKAGE_PIN M13 IOSTANDARD LVCMOS33} [get_ports {SW[2]}]
set_property -dict {PACKAGE_PIN R15 IOSTANDARD LVCMOS33} [get_ports {SW[3]}]

## -----------------------------------------------------------------------------
## LEDs  ([0] calibrated, [1] filling, [2] measuring, [3] mismatch, [4] timeout;
##        [15:5] are tied low but must still be constrained)
## -----------------------------------------------------------------------------
set_property -dict {PACKAGE_PIN H17 IOSTANDARD LVCMOS33} [get_ports {LED[0]}]
set_property -dict {PACKAGE_PIN K15 IOSTANDARD LVCMOS33} [get_ports {LED[1]}]
set_property -dict {PACKAGE_PIN J13 IOSTANDARD LVCMOS33} [get_ports {LED[2]}]
set_property -dict {PACKAGE_PIN N14 IOSTANDARD LVCMOS33} [get_ports {LED[3]}]
set_property -dict {PACKAGE_PIN R18 IOSTANDARD LVCMOS33} [get_ports {LED[4]}]
set_property -dict {PACKAGE_PIN V17 IOSTANDARD LVCMOS33} [get_ports {LED[5]}]
set_property -dict {PACKAGE_PIN U17 IOSTANDARD LVCMOS33} [get_ports {LED[6]}]
set_property -dict {PACKAGE_PIN U16 IOSTANDARD LVCMOS33} [get_ports {LED[7]}]
set_property -dict {PACKAGE_PIN V16 IOSTANDARD LVCMOS33} [get_ports {LED[8]}]
set_property -dict {PACKAGE_PIN T15 IOSTANDARD LVCMOS33} [get_ports {LED[9]}]
set_property -dict {PACKAGE_PIN U14 IOSTANDARD LVCMOS33} [get_ports {LED[10]}]
set_property -dict {PACKAGE_PIN T16 IOSTANDARD LVCMOS33} [get_ports {LED[11]}]
set_property -dict {PACKAGE_PIN V15 IOSTANDARD LVCMOS33} [get_ports {LED[12]}]
set_property -dict {PACKAGE_PIN V14 IOSTANDARD LVCMOS33} [get_ports {LED[13]}]
set_property -dict {PACKAGE_PIN V12 IOSTANDARD LVCMOS33} [get_ports {LED[14]}]
set_property -dict {PACKAGE_PIN V11 IOSTANDARD LVCMOS33} [get_ports {LED[15]}]

## -----------------------------------------------------------------------------
## Clock-domain crossings between the test logic (100 MHz, clk_out2) and the
## ram2ddr wrapper / MIG (ui_clk). All of these are synchronized or held
## stable by the handshake, so they must not be timed as single-cycle paths.
## -----------------------------------------------------------------------------
# user inputs -> wrapper's first synchronizer stage
set_false_path -to [get_cells {u_ram/in_s1_reg[*]}]
set_false_path -to [get_cells u_ram/rst_s1_reg]
# wrapper read data -> test logic (stable before ack is raised)
set_false_path -from [get_cells {u_ram/ram_dq_o_reg[*]}]
# wrapper ack -> test logic's 2-flop synchronizer
set_false_path -from [get_cells u_ram/ack_r_reg]
# MIG calibration flag -> test logic's 2-flop synchronizer
set_false_path -to [get_cells {calib_sync_reg[0]}]

## Slide switches are asynchronous, quasi-static inputs (first stage of sw_s0/sw_s1)
set_false_path -from [get_ports {SW[*]}]

## -----------------------------------------------------------------------------
## Configuration / bitstream
## -----------------------------------------------------------------------------
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]


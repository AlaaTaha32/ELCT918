# impl_bram_power.tcl -- Step 2: non-project synth/impl of bram_power_top
# Run from the bram/ folder:
#   vivado -mode batch -nojournal -log build/impl.log -source scripts/impl_bram_power.tcl
# (paths are relative to bram/ and wrapped in [list] because the full path has spaces)

set part xc7a100tcsg324-1
set top  bram_power_top
file mkdir build reports

read_verilog [list rtl/bram.v rtl/bram_power_top.v]
read_xdc     [list constraints/nexys4ddr_bram_power.xdc]

synth_design -top $top -part $part
write_checkpoint -force [list build/bram_power_synth.dcp]

opt_design
place_design
phys_opt_design
route_design

write_checkpoint -force [list build/bram_power_routed.dcp]
report_utilization          -file [list reports/utilization_bram.rpt]
report_utilization -hierarchical -file [list reports/utilization_bram_hier.rpt]
report_timing_summary -max_paths 10 -file [list reports/timing_bram.rpt]
report_drc                  -file [list reports/drc_bram.rpt]
# vectorless estimate, for reference only (NOT the result of Task 3)
report_power                -file [list reports/power_bram_vectorless.rpt]

write_verilog -mode funcsim -force [list build/bram_power_funcsim.v]
write_bitstream -force [list build/bram_power_top.bit]

# ---- summary
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
set lut  [llength [get_cells -hier -filter {PRIMITIVE_GROUP == LUT}]]
set ff   [llength [get_cells -hier -filter {PRIMITIVE_GROUP == FLOP_LATCH}]]
set b36  [llength [get_cells -hier -filter {REF_NAME == RAMB36E1}]]
set b18  [llength [get_cells -hier -filter {REF_NAME == RAMB18E1}]]
puts "SUMMARY: WNS=$wns WHS=$whs LUT_cells(netlist, incl. LUTs absorbed into other sites; see reports/utilization_bram.rpt for Slice LUTs)=$lut FF=$ff RAMB36=$b36 RAMB18=$b18"

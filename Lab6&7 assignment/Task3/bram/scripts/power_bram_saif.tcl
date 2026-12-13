# power_bram_saif.tcl -- Step 4: SAIF-annotated report_power for every case
# Run from the bram/ folder:
#   vivado -mode batch -nojournal -log build/power.log -source scripts/power_bram_saif.tcl

open_checkpoint [list build/bram_power_routed.dcp]
file mkdir reports/xpe

set fh [open scripts/cases.txt r]
set cases [split [read $fh] "\n"]
close $fh

foreach line $cases {
    if {[llength $line] < 3} continue
    lassign $line op pat sw
    set name bram_${op}_${pat}
    puts "CASE_BEGIN $name"
    reset_switching_activity -all
    read_saif [list saif/$name.saif] -strip_path tb_power/dut -out_file [list reports/read_saif_${op}_${pat}.txt]
    report_power -file [list reports/power_bram_${op}_${pat}.rpt]
    # same estimate exported with 6 decimals (the .rpt rounds to 1 mW)
    report_power -xpe [list reports/xpe/power_bram_${op}_${pat}.xpe]
    puts "CASE_END $name"
}
puts "SUMMARY: power sweep done"

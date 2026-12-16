#!/bin/bash
# run_task4.sh -- runs every Task 4 sweep in parallel (Linux / Git-Bash).
# Each sweep is an independent Vivado batch process with its own log.
# Uses 4 Vivado processes at once; drop the '&' to run them one after another.
cd "$(dirname "$0")"
mkdir -p logs

vivado -mode batch -nojournal -log logs/bram.log -source scripts/sweep_bram.tcl          &
vivado -mode batch -nojournal -log logs/pe_lut.log  -source scripts/sweep_pe.tcl -tclargs lut  &
vivado -mode batch -nojournal -log logs/pe_dsp.log  -source scripts/sweep_pe.tcl -tclargs dsp  &
vivado -mode batch -nojournal -log logs/pe_spad.log -source scripts/sweep_pe.tcl -tclargs spad &
wait

python3 scripts/plot_results.py

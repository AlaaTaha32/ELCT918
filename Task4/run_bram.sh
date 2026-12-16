#!/bin/bash
# run_bram.sh -- Task 4.1 only: one Vivado process per width, one after another,
# so a crash in one width cannot stop the others. Logs in logs/bram_W<w>.log.
cd "$(dirname "$0")"
mkdir -p logs
rm -f results/bram_summary.csv results/bram_max.csv results/bram_errors.log
for W in 8 16 18 32 36; do
    echo "=== DATA_W = $W ==="
    vivado -mode batch -nojournal -log logs/bram_W$W.log \
           -source scripts/sweep_bram.tcl -tclargs $W
    tail -n 3 logs/bram_W$W.log
done
cat results/bram_max.csv

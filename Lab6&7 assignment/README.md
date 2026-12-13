# Lab 7: Memories, Power and the Limits of the FPGA

**ELCT918 Selected Topics in AI Accelerators Hardware Design, GUC MSc**
Board: Digilent **Nexys 4 DDR** (Artix-7 `xc7a100tcsg324-1`) · Tool: **Vivado 2023.2**

An accelerator is only as fast as the memory that feeds it. In this lab we bring up
both memories of the Nexys 4 DDR board and measure how they compare:

- the **off-chip DDR2** (128 MiB, 16-bit, Micron MT47H64M16HR-25E), driven through the Xilinx MIG
- the **on-chip block RAM** (BRAM)

We then find out what reads and writes cost in **power** for different data, and how far the
FPGA can be pushed: how much BRAM fits and how many processing elements (PEs) fit on one chip.

| Task | What it does | Folder | Status |
|---|---|---|---|
| 1 – DDR2 setup | Write and read back all 128 MiB of DDR2 on the board, count errors, measure bandwidth | [`Task1/`](Task1) | ✅ uploaded |
| 2 – Block RAM setup | Parameterized, preloaded BRAM; self-checking testbench; board sweep and bandwidth | [`Task2/`](Task2) | ⏳ partner |
| 3 – Power vs data | Power of BRAM and DDR2 for read/write × 8 data patterns, energy per bit | [`Task3/`](Task3) | ✅ uploaded |
| 4 – Design space exploration | Largest BRAM that fits; largest PE array (with and without DSPs) | [`Task4/`](Task4) | ⏳ partner |

---

## Repository layout

```
Lab7 assignment/
├── README.md
├── .gitignore
├── Bitstreams/                 ready-to-program .bit files (written by the build scripts)
├── Task1/                      DDR2 bring-up
│   ├── rtl/                    ddr_test_top.v (controller + LEDs + 7-seg), ram2ddr_fixed.vhd (wrapper)
│   ├── ip/                     ddr/ (MIG: ddr.xci + mig_c.prj), clk_wiz_0/ (Clocking Wizard)
│   ├── constraints/            nexys4ddr_ddr_test.xdc
│   ├── scripts/                build.tcl (synth → bitstream), program.tcl (download to the board)
│   └── reports/                utilization (whole design and MIG alone), timing, clocks, DRC
├── Task2/                      Block RAM (uploaded by partner)
├── Task3/                      Power vs data
│   ├── bram/                   BRAM test design, SAIF flow, 16 power reports
│   │   ├── rtl/ sim/ constraints/ scripts/
│   │   ├── saif/               one SAIF file per case (post-implementation simulation)
│   │   └── reports/            power_bram_<op>_<pattern>.rpt, utilization, timing, results CSV
│   ├── ddr/                    DDR2 test design, set_switching_activity flow, 16 power reports
│   │   ├── rtl/ ip/ constraints/ scripts/
│   │   └── reports/            power_ddr_<op>_<pattern>.rpt, activity_derivation.md, results CSV
│   ├── micron/                 bonus: DDR2 chip power with Micron TN-47-04
│   ├── scripts/analyze.py      merges both sweeps, energy per bit, plots
│   └── results/                power_all_mw.csv, energy_per_bit.csv, plots
└── Task4/                      Design space exploration (uploaded by partner)
```

Every task folder uses the same sub-folders: `rtl/`, `sim/`, `ip/`, `constraints/`, `scripts/`,
`reports/`. Generated files (`build/`, `.Xil/`, `*.gen/`, logs, checkpoints) are kept out of git by
[`.gitignore`](.gitignore). They are recreated by the scripts.

---

## Before you run anything

1. **Vivado 2023.2** with the Artix-7 device and the **Digilent board files** (the Task 1 build uses
   board part `digilentinc.com:nexys4:part0:1.1` for the MIG pin-out).
2. **Vivado path.** Each script expects Vivado in `E:\Vivado\2023.2`. If yours is elsewhere, change the
   `$VIV` / `$vivado` line at the top of each `.ps1` script, or put Vivado's `bin` folder on your PATH
   and call `vivado` directly.
3. **Python 3 with matplotlib**, only for the Task 3 analysis and plots (`pip install matplotlib`).
4. All flows are **non-project batch mode**: no `.xpr` file is needed. Run every command from the
   folder named in that step. On Windows, `vivado` means `vivado.bat`.

---

## Task 1: DDR2 memory setup

**What it does.** The design writes a 16-bit test pattern to **every one of the 2^26 words** (128 MiB),
reads them all back and counts mismatches.

- **Interface:** it talks to the MIG through the `ram2ddr` wrapper, using the four-phase handshake on
  `ram_ack_o` (no fixed wait times).
- **Clocks:** the MIG runs at the tutorial setting:
  - memory clock 3333 ps (**300 MHz**)
  - input clock 200 MHz from the Clocking Wizard
  - user-interface clock 150 MHz
- **Counters:** the controller runs on 100 MHz and counts the clock cycles of the write pass and of the
  read pass.

**Build and program**

```powershell
cd Task1
vivado -mode batch -nojournal -log build/build.log -source scripts/build.tcl
vivado -mode batch -nojournal -source scripts/program.tcl
```

`build.tcl` generates the two IPs, then synthesizes, implements and writes the reports. It also writes
`build/ddr_test_top.bit` and a copy at `Bitstreams/1_ddr_test_top_300MHz.bit`. The last line of the
log prints `SUMMARY: WNS= WHS=`.

**On the board**

| Control / output | Meaning |
|---|---|
| `CPU_RESET` button | restart the test |
| LED 0 / 1 / 2 | calibrating / writing / reading |
| all 16 LEDs on | **PASS** (0 errors) |
| `10` + error count on the LEDs | FAIL |
| `F00F` on the LEDs | handshake timeout |
| `SW[1:0] = 00` | 7-segment shows the **error count** |
| `SW[1:0] = 01` | 7-segment shows the **write-pass cycles** |
| `SW[1:0] = 10` | 7-segment shows the **read-pass cycles** |

**Result.** PASS (0 errors).

| Pass | Cycles | Cycles per word | Bandwidth |
|---|---|---|---|
| write | 0x2FFF_FFFD | 12.0 | 16.67 MB/s |
| read | 0x71D8_9D8F | 28.46 | 7.03 MB/s |

The theoretical DDR2 bandwidth is 300 MHz × 2 × 2 B = 1200 MB/s. We get far less because the
controller moves one word per handshake: each word pays for a full BL8 burst plus the handshake round trip.

---

## Task 2: Block RAM setup *(partner to complete)*

**What it does.** A parameterized BRAM (`DATA_W`, `DEPTH`, registered read, `ram_style = "block"`,
preloaded with `$readmemh`) with a self-checking testbench. The testbench checks:

- the preloaded contents
- write-then-read at several addresses
- read-first behaviour during a write
- that the neighbours of a written address stay unchanged

The Task 1 controller then sweeps a 32-bit BRAM on the board, and we compare its bandwidth with the DDR2.

```powershell
cd Task2
# TODO (partner): simulation command, build command, program command
```

---

## Task 3: Power vs data

**What it does.** There is one test design per memory. Each loops forever over every address. Four
switches pick the case, so all 16 cases share **one implemented netlist**:

| `SW[3]` | `SW[2:0]` (pattern) |
|---|---|
| 0 = write, 1 = read | `000` all zeros · `001` all ones · `010` 0/1 alternating · `011` 0x5…/0xA… · `100` LFSR · `101` 25 % · `110` 50 % · `111` 75 % of the bits toggling |

Vivado's `report_power` is run on the implemented design with activity that matches each pattern. The
two memories need different methods:

- **BRAM: real activity from simulation.** For each case, a post-implementation functional simulation
  writes a SAIF file. `read_saif` loads it, then `report_power` runs.
- **DDR2: activity set by hand.** The MIG cannot be simulated through calibration in reasonable time.
  Instead, `set_switching_activity` sets the activity of the data nets and the `ddr2_dq` pins. The
  values are calculated from the word rates measured in Task 1. The derivation is in
  [`Task3/ddr/reports/activity_derivation.md`](Task3/ddr/reports/activity_derivation.md).

**Run the BRAM flow** (RTL check → build → 16 SAIF simulations → 16 power reports → CSV):

```powershell
cd Task3/bram
powershell -ExecutionPolicy Bypass -File scripts/run_all.ps1
```

**Run the DDR2 flow** (build → find the data nets → 16 power reports → sensitivity check → CSV):

```powershell
cd Task3/ddr
powershell -ExecutionPolicy Bypass -File scripts/run_all_ddr.ps1
```

Add `-SkipBuild` to reuse an existing routed checkpoint.

**Merge, energy per bit and plots**

```powershell
cd Task3
python scripts/analyze.py
python micron/micron_estimate.py
```

`analyze.py` writes its tables and plots to `results/`. `micron_estimate.py` is the bonus: the DDR2
chip's own power with Micron's TN-47-04 method.

**Main results**

| | BRAM | DDR2 (FPGA side) |
|---|---|---|
| Dynamic power | 35 – 49 mW | 1.04 – 1.10 W |
| Effect of the data (0 → 100 % toggling) | +9.9 mW write, +6.3 mW read | +3.2 mW write, +12.2 mW read |
| Component that changes with the data | BRAM + logic/signals | I/O only |
| Energy per bit (LFSR) | 13.9 pJ write, 11.9 pJ read | 7.8 nJ write, 19.5 nJ read |

Writing all zeros costs the same as writing all ones. Power depends on how many bits **change**, not
on their value.

---

## Task 4: Design space exploration *(partner to complete)*

**What it does.**

- **4.1:** sweep `DEPTH` of the BRAM for `DATA_W` = 8, 16, 18, 32 and 36 to find the largest memory
  that can be initialized and implemented. Includes the storage efficiency of each width.
- **4.2:** sweep `N_PE` copies of the Lab 5 PE in a `pe_array`, with DSP48 multipliers and with
  multipliers in LUTs, until the design no longer fits or meets timing at 100 MHz.

```powershell
cd Task4
vivado -mode batch -source scripts/sweep.tcl
# TODO (partner): init-file generator command, any other scripts
```

---

## Notes

- **Raw reports.** The `.rpt` files of every power, utilization and timing run are committed, as the
  assignment requires.
- **Bitstreams.** The files in `Bitstreams/` are build outputs, kept so the board can be programmed
  without rebuilding:
  - `1_ddr_test_top_300MHz.bit`: Task 1
  - `2_ddr_power_top.bit`: Task 3 DDR2
  - `3_bram_test_top.bit`: Task 2
  - `4_bram_power_top.bit`: Task 3 BRAM
- **Course files.** The instructor's starter files, slides and the assignment PDF are not included.

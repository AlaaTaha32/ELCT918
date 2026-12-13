# Task 3 (DDR2) - how the switching activity was derived

The MIG cannot be simulated through calibration in reasonable time, so instead of a SAIF file
the activity of the data nets is set by hand with `set_switching_activity`
(static probability + toggle rate) on ONE routed netlist (`build/ddr_power_routed.dcp`).
Only the activity changes between the 16 cases. Everything not listed below is left to
Vivado's vectorless estimate. Script: `scripts/power_ddr_cases.tcl`.

The MIG is the Task 1 IP with the tutorial setting (`ip/ddr/mig_c.prj`): memory clock 3333 ps
(300 MHz), input clock 5000 ps (200 MHz), 2:1 PHY, CL 5. The previous 200 MHz IP is kept in
`ip/_old_ddr_200MHz` for reference only.

## 1. Clocks and timing used

| Item | Value | Source |
|---|---|---|
| clk100 (controller, `ram_dq_i`) | 100 MHz, 10 ns | clk_wiz_0 clk_out2 |
| MIG `ui_clk` (`clk_pll_i`: wrapper regs, `app_rd_data`) | 150 MHz, 6.667 ns | 2:1 of the memory clock |
| DDR2 memory clock (`oserdes_clk`: DQ pins, DQ T nets) | 300 MHz, 3.333 ns | generated MIG: `tCK = 3333` |
| Write pass | 12.0 clk100 cycles / word = 120 ns = 36 memory clocks | Task 1 board run (805,306,365 cycles) |
| Read pass | 28.46 clk100 cycles / word = 284.6 ns = 85.4 memory clocks | Task 1 board run (1,910,021,519 cycles) |

**Vivado toggle rate** = transitions per period of the clock Vivado associates with the net, in %.
`toggle_rate[%] = 100 x (transitions per word) x T_clk / T_word`.
`report_switching_activity` confirms the clocks: `ddr2_dq[0]` 2.778 % = 8.333 Mtr/s (300 MHz),
`u_ram/in_s2_reg_n_0_[5]` 5.556 % = 8.333 Mtr/s (150 MHz).

## 2. Patterns (per bit)

All patterns except the LFSR repeat with period 2 (w0 on even words, w1 on odd words):
zeros 0000/0000, ones FFFF/FFFF, alt 0000/FFFF, 5a 5555/AAAA, t25 0000/000F, t50 0000/00FF,
t75 0000/0FFF. A bit that changes every word: 1 transition/word, SP 0.5; a constant bit: TR 0,
SP = its value; LFSR: 0.5 transitions/word, SP 0.5.

## 3. How a 16-bit word travels (ram2ddr_fixed.vhd + MIG)

- Write: `ram_dq_i` (clk100) -> `in_s1` -> `in_s2` -> `d_r` (ui_clk) -> `app_wdf_data` (4 copies).
  One BL8 burst per word; all 8 beats carry the same word (byte mask selects it), so a DQ pin
  changes at most once per word.
- Read: each word is a BL8 read of its aligned 8-word block, so the DQ pins carry 8 consecutive
  pattern words (up to 8 transitions per word). `app_rd_data` delivers them as 2 beats.
- A BL8 burst uses 4 memory clocks: 4 of 36 (11 %) when writing, 4 of 85.4 (5 %) when reading.

## 4. Activity per net group (bit that changes every word; LFSR bits get half)

| Net group | clock | write only | read only |
|---|---|---|---|
| A. `ram_dq_i[15:0]` | 100 MHz | 10/120 = **8.333 %** | held (last fill word): 0 |
| B/C. `u_ram/in_s1`, `in_s2`, `d_r` (= `app_wdf_data`) | 150 MHz | 6.667/120 = **5.556 %** | held: 0 |
| D. `u_ram/ram_dq_o[15:0]` | 150 MHz | idle: SP 0, TR 0 | 6.667/284.6 = **2.342 %** |
| E. `app_rd_data[63:0]` | 150 MHz | idle: SP 0.5, TR 0 | period-2 patterns: constant (SP = bit value); LFSR **2.342 %** |
| F. `ddr2_dq[15:0]` pins | 300 MHz | 3.333/120 = **2.778 %** | 8 x 3.333/284.6 = **9.369 %** |
| G. DQ OBUFT `T` (1 = tristate) | 300 MHz | driven ~5 of 36 memory clocks: SP 0.861, 2 edges/word = 5.556 % | SP 1, TR 0 |
| H. MIG `mc_read_idle_r` (DQ IBUF / termination disable) | 150 MHz | SP 1, TR 0 | SP = 12/28.46 = 0.422, 2 edges/word = 4.685 % |
| `SW[3:0]`, `CPU_RESETN` | - | static (case code, 1) | static |

Groups G and H are not data nets; they set how much of the time the FPGA drives the bus or has
its input termination on. They are identical for all 8 patterns of one operation, so they only
affect the write-vs-read comparison.

## 5. Assumptions

1. The word rates are the Task 1 board measurements of `ddr_test_top`, assumed to hold for
   `ddr_power_top` (same handshake controller, same IP).
2. Refresh, ZQ/maintenance, the start-up fill pass and the MIG's internal PHY data nets are not
   set (vectorless / propagated).
3. The output-enable window (G) and the read-in-flight fraction (H) are estimates.

## 6. Results (reports/results_ddr.csv)

- Constant in every case: static 0.108 W, MMCM 0.215 W (2 MMCMs), PLL 0.111 W, PHASER 0.106 W
  (not in the CSV), clocks 0.025 W, logic + signals 0.015 - 0.016 W.
- Only I/O changes with the data: write 0.569 -> 0.572 W, read 0.618 -> 0.629 W (zeros -> alt).
- Sensitivity with G and H left vectorless (`sens_nodir_ddr_*.rpt`): totals 1.111 / 1.115 W
  (write zeros / alt) and 1.110 / 1.123 W (read zeros / alt). The pattern trend is unchanged, but
  most of the read-vs-write difference in the main results comes from G and H.
- Build: 2,994 LUTs, 2,925 FFs, 68 IOB, 2 MMCM, 1 PLL; WNS +0.574 ns, WHS +0.011 ns.

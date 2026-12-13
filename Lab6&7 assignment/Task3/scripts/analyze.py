"""
analyze.py -- Lab 7 Task 3: merge the BRAM and DDR2 power sweeps, compute energy
per bit, draw the plots.

Inputs : bram/reports/xpe/power_bram_<op>_<pat>.xpe   (SAIF-annotated)
         ddr/reports/xpe/power_ddr_<op>_<pat>.xpe     (set_switching_activity)
Outputs: results/power_all_mw.csv, results/energy_per_bit.csv,
         results/fig_dyn_vs_pattern.png, results/fig_dyn_vs_toggle.png
The .xpe export holds the same estimate as the .rpt files, without the 1 mW rounding.
"""
import csv, os, xml.etree.ElementTree as ET

T3  = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(T3, 'results')
os.makedirs(OUT, exist_ok=True)

PATS   = ['zeros', 'ones', 'alt', '5a', 'lfsr', 't25', 't50', 't75']
LABEL  = {'zeros': 'all 0', 'ones': 'all 1', 'alt': '0/1 alt', '5a': '5/A alt',
          'lfsr': 'LFSR', 't25': '25 %', 't50': '50 %', 't75': '75 %'}
TOGGLE = {'zeros': 0, 'ones': 0, 'alt': 100, '5a': 100, 'lfsr': 50, 't25': 25, 't50': 50, 't75': 75}
COMPS  = ['CLOCK', 'LOGIC', 'BRAM', 'IO', 'MMCM', 'PLL', 'PHASER']

def parse_xpe(path):
    root = ET.parse(path).getroot()
    r = {'dynamic': 0.0, 'static': 0.0}
    for s in root.iter('SOURCE'):
        v = float(s.get('voltage', 0))
        r['dynamic'] += float(s.get('icc', 0)) * v
        r['static']  += float(s.get('iccq', 0)) * v
    for tag in COMPS:
        r[tag] = sum(float(e.get('power', 0)) for e in root.iter(tag) if e.get('power') is not None)
    r['total'] = r['dynamic'] + r['static']
    return {k: v * 1e3 for k, v in r.items()}          # mW

# The .xpe has no single power figure per I/O / MMCM / PLL / PHASER block, so for the
# DDR2 design those come from the .rpt (CSV, 1 mW resolution; constant over all cases)
# and I/O is the residual: precise dynamic minus every other component.
DDR_PHASER_MW = 106.0                       # PHASER row of every DDR2 report (not in the CSV)
ddr_rpt = {}
with open(os.path.join(T3, 'ddr', 'reports', 'results_ddr.csv')) as f:
    for r in csv.DictReader(f):
        ddr_rpt[(r['op'], r['pattern'])] = r

rows = []
for mem in ('bram', 'ddr'):
    for op in ('write', 'read'):
        for pat in PATS:
            p = os.path.join(T3, mem, 'reports', 'xpe', f'power_{mem}_{op}_{pat}.xpe')
            r = parse_xpe(p)
            if mem == 'ddr':
                c = ddr_rpt[(op, pat)]
                r['CLOCK'] = float(c['clocks_w']) * 1e3
                r['LOGIC'] = (float(c['signals_w']) + float(c['logic_w'])) * 1e3
                r['BRAM'] = 0.0
                r['MMCM'] = float(c['mmcm_w']) * 1e3
                r['PLL'] = float(c['pll_w']) * 1e3
                r['PHASER'] = DDR_PHASER_MW
                r['IO'] = r['dynamic'] - sum(r[k] for k in ('CLOCK', 'LOGIC', 'BRAM', 'MMCM', 'PLL', 'PHASER'))
            else:
                # BRAM design: I/O is < 1 mW in every .rpt (static LEDs); the .xpe LOGIC figure
                # excludes net (signal) power, so logic + signals = the residual.
                r['IO'] = 0.0
                r['LOGIC'] = r['dynamic'] - r['CLOCK'] - r['BRAM']
            r.update(memory=mem, op=op, pattern=pat, toggle_pct=TOGGLE[pat])
            rows.append(r)

cols = ['memory', 'op', 'pattern', 'toggle_pct', 'total', 'dynamic', 'static'] + COMPS
with open(os.path.join(OUT, 'power_all_mw.csv'), 'w', newline='') as f:
    w = csv.writer(f)
    w.writerow([c if c in ('memory', 'op', 'pattern', 'toggle_pct') else c.lower() + '_mw' for c in cols])
    for r in rows:
        w.writerow([r[c] if isinstance(r[c], str) or c == 'toggle_pct' else f'{r[c]:.3f}' for c in cols])

def get(mem, op, pat):
    return next(r for r in rows if r['memory'] == mem and r['op'] == op and r['pattern'] == pat)

# ------------------------------------------------------------------ energy per bit
# Bandwidth of each test design (measured / by construction):
BW = {('bram', 'write'): 100e6 * 32, ('bram', 'read'): 100e6 * 32,        # 1 x 32-bit word per 100 MHz clock
      ('ddr', 'write'): 8 * 2 / 120e-9, ('ddr', 'read'): 8 * 2 / 284.616e-9}  # 16 bits per 12.0 / 28.46 clk100 cycles (300 MHz MIG)
# DRAM chip power from the Micron TN-47-04 estimate (bonus section), die rev H
DRAM_CHIP_MW = {'write': 65.8, 'read': 54.9}

erows = []
for mem in ('bram', 'ddr'):
    for op in ('write', 'read'):
        lf = get(mem, op, 'lfsr')
        z, a = get(mem, op, 'zeros'), get(mem, op, 'alt')
        bw = BW[(mem, op)]
        e = lf['dynamic'] * 1e-3 / bw * 1e12                         # pJ/bit, LFSR = random data
        e_data = (a['dynamic'] - z['dynamic']) * 1e-3 / bw * 1e12    # data-dependent part only
        e_chip = (DRAM_CHIP_MW[op] * 1e-3 / bw * 1e12) if mem == 'ddr' else 0.0
        erows.append(dict(memory=mem, op=op, bw_Mbps=bw / 1e6, pdyn_lfsr_mw=lf['dynamic'],
                          e_bit_pJ=e, e_bit_data_pJ=e_data, e_bit_dram_chip_pJ=e_chip))
with open(os.path.join(OUT, 'energy_per_bit.csv'), 'w', newline='') as f:
    w = csv.DictWriter(f, fieldnames=list(erows[0].keys()))
    w.writeheader()
    for r in erows:
        w.writerow({k: (f'{v:.3f}' if isinstance(v, float) else v) for k, v in r.items()})

# ------------------------------------------------------------------ console summary
print(f"{'mem':5}{'op':6}{'pattern':8}{'total':>9}{'dyn':>9}{'clk':>8}{'logic':>8}{'bram':>8}{'io':>9}{'mmcm':>8}{'pll':>7}{'phaser':>8}")
for r in rows:
    print(f"{r['memory']:5}{r['op']:6}{r['pattern']:8}{r['total']:9.2f}{r['dynamic']:9.2f}{r['CLOCK']:8.2f}"
          f"{r['LOGIC']:8.2f}{r['BRAM']:8.2f}{r['IO']:9.2f}{r['MMCM']:8.2f}{r['PLL']:7.2f}{r['PHASER']:8.2f}")
for r in erows:
    print(r)

# ------------------------------------------------------------------ plots
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
INK, INK2, GRID = '#191919', '#666666', '#e6e6e6'
C_W, C_R = '#257de0', '#f47230'                       # write = slot 1, read = slot 2
plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 9.5, 'axes.edgecolor': INK2,
                     'axes.labelcolor': INK2, 'xtick.color': INK2, 'ytick.color': INK2})

def style(ax):
    for s in ('top', 'right'):
        ax.spines[s].set_visible(False)
    ax.yaxis.grid(True, color=GRID)
    ax.set_axisbelow(True)

TITLES = {'bram': 'BRAM (16K x 32, SAIF activity)', 'ddr': 'DDR2 (MIG, set_switching_activity)'}

# 1) dynamic power vs data pattern (one panel per memory: different scales)
fig, axes = plt.subplots(1, 2, figsize=(9.2, 3.6), dpi=200)
for ax, mem in zip(axes, ('bram', 'ddr')):
    x = range(len(PATS))
    for op, col, mk in (('write', C_W, 'o'), ('read', C_R, 's')):
        y = [get(mem, op, p)['dynamic'] for p in PATS]
        ax.plot(x, y, color=col, lw=0, marker=mk, ms=7, label=f'{op} only')
        ax.annotate(f'{y[-1]:.1f}', (len(PATS) - 1, y[-1]), xytext=(6, 0), textcoords='offset points',
                    va='center', fontsize=8.5, color=INK)
    ax.set_xticks(list(x), [LABEL[p] for p in PATS], rotation=30)
    ax.set_title(TITLES[mem], color=INK, fontsize=10, loc='left')
    ax.set_ylabel('Dynamic power (mW)')
    style(ax)
fig.suptitle('Dynamic on-chip power per data pattern (note the different y scales)', color=INK, fontsize=10.5, x=0.01, ha='left')
h, l = axes[0].get_legend_handles_labels()
fig.legend(h, l, ncol=2, loc='lower center', frameon=False, fontsize=8.5)
fig.tight_layout(rect=(0, 0.07, 1, 1))
fig.savefig(os.path.join(OUT, 'fig_dyn_vs_pattern.png'))
plt.close(fig)

# 2) dynamic power vs toggle rate 0/25/50/75/100 %
TP = [('zeros', 0), ('t25', 25), ('t50', 50), ('t75', 75), ('alt', 100)]
fig, axes = plt.subplots(1, 2, figsize=(9.2, 4.0), dpi=200)
for ax, mem in zip(axes, ('bram', 'ddr')):
    for op, col, mk in (('write', C_W, 'o'), ('read', C_R, 's')):
        xs = [t for _, t in TP]
        ys = [get(mem, op, p)['dynamic'] for p, _ in TP]
        slope = (ys[-1] - ys[0]) / 100.0
        ax.plot(xs, ys, color=col, lw=2, marker=mk, ms=6, label=f'{op} only (+{slope * 100:.1f} mW from 0 to 100 %)')
    ax.set_xticks([0, 25, 50, 75, 100], ['0 %', '25 %', '50 %', '75 %', '100 %'])
    ax.set_xlabel('Fraction of data bits that toggle per word')
    ax.set_ylabel('Dynamic power (mW)')
    ax.set_title(TITLES[mem], color=INK, fontsize=10, loc='left')
    ax.legend(frameon=False, loc='upper center', bbox_to_anchor=(0.5, -0.24), fontsize=8)
    style(ax)
fig.suptitle('Dynamic on-chip power vs data toggle rate (note the different y scales)', color=INK, fontsize=10.5, x=0.01, ha='left')
fig.tight_layout()
fig.savefig(os.path.join(OUT, 'fig_dyn_vs_toggle.png'))
plt.close(fig)
print('plots written to', OUT)

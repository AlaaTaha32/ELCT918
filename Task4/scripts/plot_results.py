#!/usr/bin/env python3
"""plot_results.py -- Task 4 plots and tables from results/*.csv
   python3 scripts/plot_results.py      (run from the Lab7_task4 folder)
"""
import csv, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

os.makedirs("plots", exist_ok=True)

def rows(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f))

# ---------------------------------------------------------------- 4.2 PE sweep
pe = [r for r in rows("results/pe_summary.csv") if r["status"] in ("ok", "fail_timing")]
for (variant, g) in sorted({(r["variant"], r["G"]) for r in pe}):
    d = sorted((r for r in pe if r["variant"] == variant and r["G"] == g),
               key=lambda r: int(r["N_PE"]))
    n = [int(r["N_PE"]) for r in d]
    fig, ax = plt.subplots(figsize=(7, 4.2))
    for key, lab in (("LUT_pct", "LUT"), ("FF_pct", "FF"), ("DSP_pct", "DSP"), ("BRAM_pct", "BRAM")):
        ax.plot(n, [float(r[key]) for r in d], marker="o", label=lab)
    ax.axhline(100, color="grey", lw=0.8, ls="--")
    ax.set_xscale("log", base=2)
    ax.set_xlabel("N_PE")
    ax.set_ylabel("Utilization (%)")
    ax.set_title(f"pe_array utilization vs N_PE  (variant: {variant}, G={g})")
    ax.grid(alpha=0.3)
    ax.legend()
    fig.tight_layout()
    fig.savefig(f"plots/pe_util_{variant}_G{g}.png", dpi=150)
    plt.close(fig)

    best = max((r for r in d if r["status"] == "ok"), key=lambda r: int(r["N_PE"]), default=None)
    if best:
        util = {k: float(best[k + "_pct"]) for k in ("LUT", "FF", "DSP", "BRAM")}
        lim = max(util, key=util.get)
        print(f"[{variant} G={g}] max N_PE={best['N_PE']}  WNS={best['WNS_ns']} ns  "
              f"P_total={best['P_total_W']} W  P_dyn={best['P_dyn_W']} W  "
              f"highest utilization: {lim} {util[lim]:.1f}%")

# ---------------------------------------------------------------- 4.1 BRAM sweep
br = [r for r in rows("results/bram_summary.csv") if r["status"].startswith("ok")]
if br:
    best = {}
    for r in br:
        w = int(r["DATA_W"])
        if w not in best or int(r["DEPTH"]) > int(best[w]["DEPTH"]):
            best[w] = r
    ws = sorted(best)
    print("\nDATA_W  max DEPTH  RAMB36 RAMB18 tiles  LUT   WNS(ns)  eta")
    for w in ws:
        r = best[w]
        print(f"{w:6d} {int(r['DEPTH']):10d} {r['RAMB36']:>6} {r['RAMB18']:>6} {r['tiles']:>5} "
              f"{r['LUT']:>5} {r['WNS_ns']:>8} {r['eta']:>6}")
    fig, ax = plt.subplots(figsize=(6, 3.8))
    ax.bar([str(w) for w in ws], [float(best[w]["eta"]) for w in ws])
    ax.set_ylim(0, 1.05)
    ax.set_xlabel("DATA_W (bits)")
    ax.set_ylabel("Storage efficiency  η")
    ax.set_title("BRAM storage efficiency at the largest depth")
    for i, w in enumerate(ws):
        ax.text(i, float(best[w]["eta"]) + 0.02, best[w]["eta"], ha="center")
    fig.tight_layout()
    fig.savefig("plots/bram_eta.png", dpi=150)
    plt.close(fig)

print("\nplots written to ./plots")

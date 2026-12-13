"""Parse reports/power_ddr_<op>_<pat>.rpt into reports/results_ddr.csv (stdlib only).

Usage (from the ddr/ folder):  py scripts/parse_power_ddr.py
"""
import csv
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RPT = os.path.join(ROOT, "reports")

OPS = ["write", "read"]
PATS = ["zeros", "ones", "alt", "5a", "lfsr", "t25", "t50", "t75"]
TOGGLE = {"zeros": 0, "ones": 0, "alt": 100, "5a": 100, "lfsr": 50, "t25": 25, "t50": 50, "t75": 75}

# On-Chip Components rows -> csv column (top-level rows only)
ROWMAP = {
    "Clocks": "clocks_w",
    "Slice Logic": "logic_w",
    "Signals": "signals_w",
    "Block RAM": "bram_w",
    "I/O": "io_w",
    "MMCM": "mmcm_w",
    "PLL": "pll_w",
}
HEADER = ["memory", "op", "pattern", "toggle_pct", "total_w", "dynamic_w", "static_w",
          "clocks_w", "signals_w", "logic_w", "bram_w", "io_w", "mmcm_w", "pll_w", "confidence"]


def parse(path):
    txt = open(path, encoding="utf-8", errors="replace").read()
    out = {k: 0.0 for k in HEADER[4:-1]}
    extra = {}

    def summ(label):
        m = re.search(r"^\|\s*" + re.escape(label) + r"\s*\|\s*([0-9.]+)", txt, re.M)
        return float(m.group(1)) if m else 0.0

    out["total_w"] = summ("Total On-Chip Power (W)")
    out["dynamic_w"] = summ("Dynamic (W)")
    out["static_w"] = summ("Device Static (W)")
    m = re.search(r"^\|\s*Confidence Level\s*\|\s*(\w+)", txt, re.M)
    conf = m.group(1) if m else ""

    # On-Chip Components table
    # the section body (not the table of contents): heading followed by a dashed underline
    sec = re.search(r"1\.1 On-Chip Components\n-+\n(.*?)1\.2 Power Supply Summary", txt, re.S)
    if sec:
        for line in sec.group(1).splitlines():
            m = re.match(r"^\| (\S[^|]*?)\s*\|\s*([0-9.<]+)\s*\|", line)
            if not m:
                continue
            name, val = m.group(1), m.group(2)
            val = 0.0 if val.startswith("<") else float(val)
            if name in ROWMAP:
                out[ROWMAP[name]] = val
            elif name not in ("On-Chip", "Static Power", "Total"):
                extra[name] = val
    return out, conf, extra


def main():
    rows, extras = [], {}
    for op in OPS:
        for pat in PATS:
            path = os.path.join(RPT, f"power_ddr_{op}_{pat}.rpt")
            if not os.path.exists(path):
                print("missing", path, file=sys.stderr)
                continue
            v, conf, extra = parse(path)
            rows.append(["ddr", op, pat, TOGGLE[pat]] + [f"{v[k]:.3f}" for k in HEADER[4:-1]] + [conf])
            for k, x in extra.items():
                extras.setdefault(k, set()).add(x)
    with open(os.path.join(RPT, "results_ddr.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(HEADER)
        w.writerows(rows)
    print(f"wrote {len(rows)} rows")
    for k, s in extras.items():
        print(f"extra component row not in CSV: {k}: {sorted(s)} W")


if __name__ == "__main__":
    main()

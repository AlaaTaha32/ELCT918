"""parse_power.py -- Step 6: collect reports/power_bram_<op>_<pat>.rpt into reports/results_bram.csv

Usage (from anywhere):  py -I scripts/parse_power.py
"""
import csv
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REP = ROOT / "reports"
CASES = [line.split() for line in (ROOT / "scripts" / "cases.txt").read_text().splitlines() if line.strip()]
TOGGLE = {"zeros": 0, "ones": 0, "alt": 100, "5a": 100, "lfsr": 50, "t25": 25, "t50": 50, "t75": 75}
HEADER = ["memory", "op", "pattern", "toggle_pct", "total_w", "dynamic_w", "static_w", "clocks_w",
          "signals_w", "logic_w", "bram_w", "io_w", "mmcm_w", "pll_w", "confidence"]

ROW = re.compile(r"^\|\s*(?P<name>[^|]+?)\s*\|\s*(?P<val>[^|]+?)\s*\|")


def parse(path):
    """Return {label: first value column} for every table row of a report_power file."""
    rows, section = {}, ""
    for line in path.read_text().splitlines():
        m = re.match(r"^\d+(\.\d+)*\.?\s+([A-Za-z].*)$", line.strip())
        if m:
            section = m.group(2).strip()
        mm = ROW.match(line)
        if mm and (section, mm.group("name")) not in rows:
            rows[(section, mm.group("name"))] = mm.group("val")
    return rows


def num(v):
    if v is None:
        return 0.0
    v = v.strip()
    if v.startswith("<"):        # "<0.001" = below the report's 1 mW resolution -> 0
        return 0.0               # (see results_bram_precise_mw.csv for the exact value)
    try:
        return float(v)
    except ValueError:
        return 0.0


def get(rows, section, label):
    for (sec, name), val in rows.items():
        if sec.startswith(section) and name == label:
            return val
    return None


def parse_xpe(path):
    """Full-precision numbers from report_power -xpe (the .rpt rounds to 1 mW)."""
    import xml.etree.ElementTree as ET
    root = ET.parse(path).getroot()
    dyn = stat = 0.0
    for s in root.iter("SOURCE"):
        v = float(s.get("voltage", 0))
        dyn += float(s.get("icc", 0)) * v
        stat += float(s.get("iccq", 0)) * v
    tot = lambda tag: sum(float(e.get("power", 0)) for e in root.iter(tag))
    return dyn, stat, tot("CLOCK"), tot("LOGIC"), tot("BRAM")


def main_precise():
    out = REP / "results_bram_precise_mw.csv"
    with out.open("w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["memory", "op", "pattern", "toggle_pct", "total_mw", "dynamic_mw", "static_mw",
                    "clocks_mw", "logic_plus_signals_mw", "bram_mw", "nets_matched"])
        for op, pat, _sw in CASES:
            x = REP / "xpe" / f"power_bram_{op}_{pat}.xpe"
            if not x.exists():
                continue
            dyn, stat, clk, logic, bram = parse_xpe(x)
            matched = get(parse(REP / f"power_bram_{op}_{pat}.rpt"), "Summary", "Design Nets Matched") or ""
            w.writerow(["bram", op, pat, TOGGLE[pat], f"{(dyn + stat) * 1e3:.3f}", f"{dyn * 1e3:.3f}",
                        f"{stat * 1e3:.3f}", f"{clk * 1e3:.3f}", f"{logic * 1e3:.3f}", f"{bram * 1e3:.3f}",
                        " ".join(matched.split())])
    print(out.read_text())


def main():
    out = REP / "results_bram.csv"
    with out.open("w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(HEADER)
        for op, pat, _sw in CASES:
            rpt = REP / f"power_bram_{op}_{pat}.rpt"
            r = parse(rpt)
            comp = lambda lbl: num(get(r, "On-Chip Components", lbl))
            w.writerow([
                "bram", op, pat, TOGGLE[pat],
                num(get(r, "Summary", "Total On-Chip Power (W)")),
                num(get(r, "Summary", "Dynamic (W)")),
                num(get(r, "Summary", "Device Static (W)")),
                comp("Clocks"), comp("Signals"), comp("Slice Logic"), comp("Block RAM"),
                comp("I/O"), comp("MMCM"), comp("PLL"),
                (get(r, "Summary", "Confidence Level") or "").strip(),
            ])
    print(out.read_text())


if __name__ == "__main__":
    main()
    main_precise()

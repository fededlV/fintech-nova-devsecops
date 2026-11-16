#!/usr/bin/env python3
"""Before/after table for task 5.1 from two scan-baseline.sh IMAGES_ONLY runs.

Usage: scripts/compare-scans.py <before_dir> <after_dir>

Counts unique vulnerabilities (ID + package + installed version) per severity in
each trivy-image-<service>.json. "C+H fixed" is what the scan-images gate would
evaluate before .trivyignore.yaml: CRITICAL + HIGH with a fixed version.
"""
import json
import sys
from pathlib import Path

SERVICES = ["web", "db", "api-clientes", "api-pagos", "api-facturas",
            "api-transacciones", "api-tarjetas"]
SEVERITIES = ["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"]


def summarize(path: Path) -> dict:
    report = json.loads(path.read_text())
    meta = report.get("Metadata", {}).get("OS", {})
    seen = {}
    for result in report.get("Results", []) or []:
        for v in result.get("Vulnerabilities", []) or []:
            key = (v["VulnerabilityID"], v["PkgName"], v.get("InstalledVersion", ""))
            seen[key] = v
    counts = {s: 0 for s in SEVERITIES}
    fixed_ch = 0
    for v in seen.values():
        sev = v.get("Severity", "UNKNOWN")
        counts[sev] = counts.get(sev, 0) + 1
        if sev in ("CRITICAL", "HIGH") and v.get("FixedVersion"):
            fixed_ch += 1
    return {
        "os": f"{meta.get('Family', '?')} {meta.get('Name', '?')}",
        "counts": counts,
        "total": len(seen),
        "fixed_ch": fixed_ch,
    }


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    before, after = Path(sys.argv[1]), Path(sys.argv[2])
    print("| Servicio | SO base (antes → después) | CRITICAL | HIGH | MEDIUM | LOW "
          "| Total | C+H con parche |")
    print("|---|---|---:|---:|---:|---:|---:|---:|")
    totals = {"b": {s: 0 for s in SEVERITIES}, "a": {s: 0 for s in SEVERITIES},
              "bt": 0, "at": 0, "bf": 0, "af": 0}
    for svc in SERVICES:
        b = summarize(before / f"trivy-image-{svc}.json")
        a = summarize(after / f"trivy-image-{svc}.json")
        cells = [f"{b['counts'][s]} → {a['counts'][s]}" for s in SEVERITIES[:4]]
        print(f"| `{svc}` | {b['os']} → {a['os']} | " + " | ".join(cells)
              + f" | {b['total']} → {a['total']} | **{b['fixed_ch']} → {a['fixed_ch']}** |")
        for s in SEVERITIES:
            totals["b"][s] += b["counts"][s]
            totals["a"][s] += a["counts"][s]
        totals["bt"] += b["total"]
        totals["at"] += a["total"]
        totals["bf"] += b["fixed_ch"]
        totals["af"] += a["fixed_ch"]
    cells = [f"{totals['b'][s]} → {totals['a'][s]}" for s in SEVERITIES[:4]]
    print("| **Total** | | " + " | ".join(cells)
          + f" | {totals['bt']} → {totals['at']} | **{totals['bf']} → {totals['af']}** |")
    return 0


if __name__ == "__main__":
    sys.exit(main())

from pathlib import Path
import json
import re

run = Path.cwd()
projects = {
    "accounting": {"VARStaking", "VARToken", "VLPVault", "VestingVault"},
    "trading": {"VariationalPro", "PositionMath", "MarginEngine", "LimitOrderBook", "PointsDistributor"},
}
rows = []
for campaign, names in projects.items():
    trace = run / campaign / "round2-corpus" / "coverage" / "lcov.info"
    coverage = {}
    active = None
    for line in trace.read_text(encoding="utf-8").splitlines():
        if line.startswith("SF:"):
            source = Path(line[3:].replace("\\", "/"))
            active = source.stem if source.stem in names else None
        elif active and line.startswith("DA:"):
            number, count = line[3:].split(",")[:2]
            coverage.setdefault(active, {})[int(number)] = int(count)
    for name, lines in sorted(coverage.items()):
        rows.append({"campaign": campaign, "contract": name, "hit": sum(x > 0 for x in lines.values()), "total": len(lines)})
print(json.dumps(rows))
revert_report = json.loads((run / "accounting" / "round2-corpus" / "coverage" / "revert_report.json").read_text(encoding="utf-8"))
metrics = revert_report["contractRevertMetrics"]["OpenGrantAccounting"]["functionRevertMetrics"]
for name, value in metrics.items():
    if "fundGrant" in name or "claimGrant" in name:
        print(name, {k: v for k, v in value.items() if isinstance(v, (int, float, str))})
foundry_log = (run / "foundry-suites" / "forge-coverage-report.log").read_text(encoding="utf-8", errors="replace")
for line in foundry_log.splitlines():
    if line.startswith("| Total") or re.search(r"\|\s+src/(?:vesting/VestingVault|vaults/VLPVault)\.sol\s+\|", line):
        print(line)
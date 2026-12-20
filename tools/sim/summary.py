"""Put the results of all jobs into one table: python3 tools/sim/summary.py <results folder>"""
import json
import sys
from pathlib import Path

from specs import SPECS

folder = Path(sys.argv[1])
lines, missing, behind = ["| Spec | Phase | Faction | Found | WoWSims preset | |", "|---|---|---|---|---|---|"], [], []
for key, spec in SPECS.items():
    for phase in ("pre", "raid"):
        for faction in ("Horde", "Alliance"):
            path = folder / f"{key}_{phase}_{faction}.json"
            if not path.exists():
                missing.append(path.stem)
                continue
            data = json.loads(path.read_text())
            best = max(data[config]["dps"] for config in spec["weapons"])
            preset = data["preset"].get(phase)
            share = f"{100 * (best / preset - 1):+.1f} %" if preset else ""
            if preset and best < preset * .995:
                behind.append(path.stem)
            lines.append(f"| {spec['class'].title()} {spec['tree']} | {phase} | {faction} | {best:.0f} | {f'{preset:.0f}' if preset else '-'} | {share} |")
print("\n".join(lines))
print(f"\n{len(lines) - 2} lists, missing: {', '.join(missing) or 'none'}; behind the preset: {', '.join(behind) or 'none'}")
sys.exit(1 if missing or behind else 0)

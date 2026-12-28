"""Put the results of all jobs into one table: python3 tools/sim/summary.py <results folder>"""
import json
import sys
from pathlib import Path

from specs import SPECS

folder = Path(sys.argv[1])
lines, missing, behind = ["| Spec | Phase | Faction | PvP items | Found | WoWSims preset | |", "|---|---|---|---|---|---|---|"], [], []
# a run may be for one kind of list only
kinds = [suffix for suffix in ("", "_pvp") if any(p.stem.endswith("_pvp") == bool(suffix) for p in folder.glob("*_*_*.json"))] or [""]
for key, spec in SPECS.items():
    for phase in ("pre", "raid"):
        for faction in ("Horde", "Alliance"):
            values = {}
            for suffix in kinds:
                path = folder / f"{key}_{phase}_{faction}{suffix}.json"
                if not path.exists():
                    if not spec.get("slow"):  # those are calculated by hand
                        missing.append(path.stem)
                    continue
                data = json.loads(path.read_text())
                best = values[suffix] = max(data[config]["dps"] for config in spec["weapons"])
                preset = data["preset"].get(phase)
                share = f"{100 * (best / preset - 1):+.1f} %" if preset else ""
                # more items to choose from never make an outfit worse
                if preset and best < preset * .995 or suffix and best < values.get("", 0) * .998:
                    behind.append(path.stem)
                lines.append(f"| {spec['class'].title()} {spec['tree']} | {phase} | {faction} | {'with' if suffix else 'without'} | {best:.0f} "
                             f"| {f'{preset:.0f}' if preset else '-'} | {share} |")
print("\n".join(lines))
print(f"\n{len(lines) - 2} lists, missing: {', '.join(missing) or 'none'}; behind the preset: {', '.join(behind) or 'none'}")
sys.exit(1 if missing or behind else 0)

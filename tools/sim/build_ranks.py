"""Turn the results of the gear simulation into GearPilotPro/Data/SimRanks.lua.

    python3 tools/sim/build_ranks.py <results folder> [<prepared data folder>] [--partial]

The results artifact of the workflow brings gates.json and version.txt itself.

Without --partial every list must be there and must not be behind WoWSims' own preset. Every list exists without and
with (_pvp) the items that only PvP brings. Lists a job on GitHub is too short for are calculated by hand and kept in
tools/sim/by_hand; a results folder that has them comes first.
"""
import argparse
import datetime
import json
import re
import sys
from pathlib import Path

import specs
from pvp import pvp_items
from specs import SPECS

ROOT = Path(__file__).resolve().parents[2]
PLACES = {"head": 1, "neck": 2, "shoulder": 3, "chest": 5, "waist": 6, "legs": 7, "feet": 8, "wrist": 9, "hands": 10, "back": 15, "ranged": 18}
KEEP = 5      # for everybody; profession items come on top
CLOSE = 12.0  # percent of the outfit: worse than that is no recommendation
BEHIND = .995
BY_HAND = Path(__file__).with_name("by_hand")
KINDS = {"": "", "_pvp": "Pvp"}  # end of the file name -> of the phase in SimRanks.lua


ENCHANT_SLOTS = {"head": 1, "shoulder": 3, "back": 15, "chest": 5, "wrist": 9, "hands": 10, "legs": 7, "feet": 8, "main": 16, "off": 17, "ranged": 18}
CONSUMABLES = {"flaskId": "flask", "foodId": "food", "elixirIds": "elixirs", "extraIds": "extras", "mhImbueId": "mainHand", "mhWeaponImbueId": "mainHandImbue",
               "ohImbueId": "offHand", "ohWeaponImbueId": "offHandImbue", "offensivePotId": "potion", "resourcePotId": "resourcePotion",
               "defensivePotId": "defensivePotion", "explosiveId": "explosive", "conjuredId": "conjured"}


def tree_key(spec):
    """CLASS:Tree, and :goal for the trees with two lists (tanks: survival, threat; healers: long, short)"""
    return f"{spec['class']}:{spec['tree']}" + (f":{spec['goal']}" if spec.get("goal") else "")


def result(folder, stem):
    """one list, or None: from the results folder, else from the ones calculated by hand"""
    path = next((p / f"{stem}.json" for p in (folder, BY_HAND) if (p / f"{stem}.json").exists()), None)
    return json.loads(path.read_text()) if path else None


def percent(rows, total):
    return [(item, round(100 * loss / total, 2)) for item, loss in rows if item]


def outfit(data, weapons):
    """slot -> [(item, loss of the whole outfit in percent)], and what each weapon style is behind the best one"""
    configs = {name: data[name] for name in weapons}
    best = max(configs.values(), key=lambda c: c["dps"])
    total = best["dps"]
    slots = {number: percent(best["table"][place], total) for place, number in PLACES.items() if place in best["table"]}
    for number, pair in ((11, ("ring1", "ring2")), (13, ("trinket1", "trinket2"))):
        worn = [best["table"][place][0][0] for place in pair]
        losses = {}
        for place in pair:
            for item, loss in percent(best["table"][place][1:], total):
                if item not in worn:
                    losses[item] = max(loss, losses.get(item, -100))
        slots[number] = [(item, 0) for item in worn] + sorted(losses.items(), key=lambda row: -row[1])
    main, off, style = [], [], {}
    for name, config in configs.items():
        offset = round(100 * (config["dps"] / total - 1), 2)
        style[name] = offset
        main += [(item, round(loss + offset, 2)) for item, loss in percent(config["table"].get("main", []), config["dps"])]
        off += [(item, round(loss + offset, 2)) for item, loss in percent(config["table"].get("off", []), config["dps"])]
    slots[16], slots[17] = unique(main), unique(off)
    return {number: rows for number, rows in slots.items() if rows}, style


def unique(rows):
    best = {}
    for item, loss in rows:
        best[item] = max(loss, best.get(item, -100))
    return list(best.items())


def shortlist(rows, gates, styles=1):
    rows = sorted(rows, key=lambda row: -row[1])
    free = [row for row in rows if row[0] not in gates and row[1] > -CLOSE][:KEEP * styles]
    if not free:
        return []
    floor = free[min(2, len(free) - 1)][1]
    return sorted(free + [row for row in rows if row[0] in gates and row[1] >= floor], key=lambda row: -row[1])


def list_lines(data, spec, gates, used):
    """the Lua lines of one list, behind "pre = {" and the like"""
    slots, style = outfit(data, spec["weapons"])
    lines = [f" style = {{ {', '.join(f'{k} = {v:g}' for k, v in style.items())} }},"]
    for number in sorted(slots):
        rows = shortlist(slots[number], gates, len(spec["weapons"]) if number in (16, 17) else 1)
        used.update(item for item, _ in rows)
        if rows:
            lines.append(f"                    [{number}] = {{ {', '.join(f'{item},{loss:g}' for item, loss in rows)} }},")
    # enchants per slot (the keys of Data/Enchants.lua) and consumables per kind, change in percent
    if data.get("enchants"):
        lines.append("                    enchants = {")
        for place, rows in data["enchants"].items():
            if rows and place in ENCHANT_SLOTS:
                lines.append(f"                        [{ENCHANT_SLOTS[place]}] = {{ {', '.join(f'{key},{loss:g}' for key, loss in rows)} }},")
        lines.append("                    },")
    if data.get("consumables"):
        lines.append("                    consumables = {")
        for field, rows in data["consumables"].items():
            if rows:
                lines.append(f"                        {CONSUMABLES[field]} = {{ {', '.join(f'{item},{change:g}' for item, change in rows)} }},")
        lines.append("                    },")
    return lines + ["                },"]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("results", type=Path)
    parser.add_argument("data", type=Path, nargs="?")
    parser.add_argument("--partial", action="store_true")
    parser.add_argument("--newer", action="store_true", help="stop when the lists in the addon are from the same day or later")
    parser.add_argument("--out", type=Path, default=ROOT / "GearPilotPro/Data/SimRanks.lua")
    args = parser.parse_args()
    args.data = args.data or args.results
    specs.DATA = args.data
    made = args.results / "date.txt"
    date = made.read_text().strip() if made.exists() else datetime.date.today()
    if args.newer and args.out.exists():
        present = re.search(r'date = "([\d-]+)"', args.out.read_text(encoding="utf-8"))
        if present and str(date) <= present.group(1):
            sys.exit(f"Not published: the lists of {present.group(1)} are not older than those of {date}")
    gates = {int(k): v for k, v in json.loads((args.data / "gates.json").read_text()).items()}
    version = (args.data / "version.txt").read_text().strip()
    used, body, problems, count = set(), [], [], 0
    for key, spec in SPECS.items():
        found = {}
        for faction in ("Alliance", "Horde"):
            for phase in ("pre", "raid"):
                for kind, ending in KINDS.items():
                    stem = f"{key}_{phase}_{faction}{kind}"
                    data = result(args.results, stem)
                    if not data:
                        problems.append(f"{stem} is missing")
                        continue
                    best = max(data[name]["dps"] for name in spec["weapons"])
                    preset = data["preset"].get(phase, 0)
                    if best < preset * BEHIND:
                        problems.append(f"{stem} is behind the preset: {best:.0f} against {preset:.0f}")
                    found.setdefault(faction, {})[phase + ending] = data
        if not found or args.partial and any("pre" not in phases or "raid" not in phases for phases in found.values()):
            continue
        body.append(f'        ["{tree_key(spec)}"] = {{')
        talents = specs.talents(key, args.results)
        if talents:
            body.append(f'            talents = "{talents}",')
        for faction, phases in found.items():
            body.append(f"            {faction} = {{")
            lines = {phase: list_lines(data, spec, gates, used) for phase, data in phases.items()}
            for phase, own in lines.items():
                count += 1
                # PvP items change nothing here: the addon takes the list without them
                if phase.endswith("Pvp") and own == lines.get(phase[:-3]):
                    continue
                body += [f"                {phase} = {{{own[0]}", *own[1:]]
            body.append("            },")
        body.append("        },")
    if problems and not args.partial:
        sys.exit("Not published:\n" + "\n".join(problems))
    pvp = pvp_items(json.loads((args.data / "db.json").read_text(encoding="utf-8"))["items"]) & used
    out = ["-- Generated by tools/sim/build_ranks.py from simulated fights with WoWSims Forever (MIT). Do not edit.",
           "local _, GP = ...", "GP.SimRanks = {", f'    version = "{version}", date = "{date}",',
           "    -- per slot: item, change of the whole outfit in percent, and so on; style: what a way to fight is behind the best one;",
           "    -- enchants: per slot the keys of Data/Enchants.lua; consumables: per kind item and change, for elixirs and extras",
           "    -- the gain over none of them, each counted on its own; talents: the build the tree was simulated with, Wowhead's format",
           "    -- prePvp, raidPvp: the same with the items that only PvP brings, where they change something",
           "    trees = {", *body, "    },",
           "    -- the items in the lists that only PvP brings", "    pvp = {",
           *(f"        [{item}] = true," for item in sorted(pvp)), "    },",
           "    -- profession items: worn with this skill line and rank, or bound to the one who makes them", "    gates = {"]
    out += [f'        [{item}] = {{ "{gates[item][0]}", {gates[item][1]}, {gates[item][2]} }},' for item in sorted(gates)]
    out += ["    },", "}", ""]
    args.out.write_text("\n".join(out), encoding="utf-8", newline="\n")
    print(f"{count} lists, {len(used)} items, {len(pvp)} of them only from PvP, WoWSims {version}")
    for problem in problems:
        print("note:", problem)


if __name__ == "__main__":
    main()

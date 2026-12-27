"""Write the simulated gear lists as readable pages: docs/bis/README.md and one page per talent tree.

    python3 tools/sim/build_lists.py <results folder> [<prepared data folder>]
"""
import argparse
import datetime
import json
from pathlib import Path

from build_ranks import outfit, result, shortlist
from specs import SPECS

ROOT = Path(__file__).resolve().parents[2]
SLOTS = {1: "Head", 2: "Neck", 3: "Shoulders", 15: "Back", 5: "Chest", 9: "Wrist", 10: "Hands", 6: "Waist", 7: "Legs", 8: "Feet",
         11: "Rings", 13: "Trinkets", 16: "Main hand", 17: "Off hand", 18: "Ranged"}
RELICS = {"SHAMAN": "Totem", "PALADIN": "Libram", "DRUID": "Idol"}
PHASES = {"pre": "Before raids", "raid": "With raids"}
STYLES = {"two": "two-hand weapon", "one": "one hand with shield or held item", "dual": "two one-hand weapons"}
PROFESSIONS = {1: "Alchemy", 2: "Blacksmithing", 3: "Enchanting", 4: "Engineering", 5: "Herbalism", 6: "Inscription",
               7: "Jewelcrafting", 8: "Leatherworking", 9: "Mining", 10: "Skinning", 11: "Tailoring"}
GOALS = {"survival": "survival", "threat": "threat", "long": "long raid fights", "short": "short fights"}
STANDING = {4: "Neutral", 5: "Friendly", 6: "Honored", 7: "Revered", 8: "Exalted"}


class Names:
    def __init__(self, database):
        self.items = {i["id"]: i for i in database["items"]}
        self.enchants = {e["effectId"] * 100 + e["type"]: e for e in database.get("enchants", [])}
        self.consumables = {c["id"]: c["name"] for c in database.get("consumables", [])}
        self.zones, self.npcs, self.factions = ({x["id"]: x["name"] for x in database[key]} for key in ("zones", "npcs", "factions"))

    def source(self, item, side, record=None):
        """the first way to get an item (or an enchant: record) that is open to the faction"""
        for source in (record or self.items[item]).get("sources", []):
            for kind, d in source.items():
                if d.get("faction", d.get("factionId", 0)) not in (0, side):
                    continue
                zone = self.zones.get(d.get("zoneId"), "")
                if kind == "drop":
                    who = self.npcs.get(d.get("npcId")) or d.get("otherName") or ""
                    return ": ".join(x for x in (zone, who) if x) or "Drop"
                if kind == "quest":
                    return f"Quest: {d.get('name', '')}" + (f" ({zone})" if zone else "")
                if kind == "soldBy":
                    return f"Vendor: {d.get('npcName', '')}" + (f" ({zone})" if zone else "")
                if kind == "rep":
                    return f"{self.factions.get(d['repFactionId'], 'Reputation')}, {STANDING.get(d.get('repLevel'), '')}".rstrip(", ")
                if kind == "crafted":
                    return PROFESSIONS[d["profession"]]
                if kind == "pvp":
                    return "PvP reward"
        return "not known yet"


def table(data, spec, names, gates, side):
    slots, style = outfit(data, spec["weapons"])
    lines = []
    if len(style) > 1:
        parts = [STYLES[name] + (" is best" if loss == 0 else f" {loss:g} %") for name, loss in sorted(style.items(), key=lambda s: -s[1])]
        lines += ["Weapons: " + ", ".join(parts) + ".", ""]
    lines += ["| Slot | Best | Where | Next best |", "|---|---|---|---|"]
    for number, label in SLOTS.items():
        rows = shortlist(slots.get(number, []), gates, len(spec["weapons"]) if number in (16, 17) else 1)
        if not rows:
            continue
        if number == 18:
            label = RELICS.get(spec["class"], "Wand" if spec["class"] in ("MAGE", "PRIEST", "WARLOCK") else label)
        if number == 17 and style.get("two") == 0:
            label = "Off hand, without a two-hander"
        free = [row for row in rows if row[0] not in gates]
        best = free[:2] if number in (11, 13) else free[:1]
        others = [row for row in rows if row not in best][:4]
        star = lambda item: names.items[item]["name"] + (" \\*" if item in gates else "")
        lines.append(f"| {label} | {'<br>'.join('**' + star(i) + '**' for i, _ in best)} | {'<br>'.join(names.source(i, side) for i, _ in best)} | "
                     + ", ".join(f"{star(i)} ({'same' if abs(loss) < .05 else format(loss, '+.1f') + ' %'})" for i, loss in others) + " |")
    lines += extras(data, names, gates, side)
    return lines


PLACE_NAMES = {"head": "Head", "shoulder": "Shoulders", "back": "Back", "chest": "Chest", "wrist": "Wrist", "hands": "Hands", "legs": "Legs",
               "feet": "Feet", "main": "Main hand", "off": "Off hand", "ranged": "Ranged"}
KIND_NAMES = {"flaskId": "Flask", "elixirIds": "Elixirs", "foodId": "Food", "extraIds": "More buffs", "mhImbueId": "Main hand: stone or oil",
              "mhWeaponImbueId": "Main hand: poison or stone", "ohImbueId": "Off hand: stone or oil", "ohWeaponImbueId": "Off hand: poison or stone",
              "offensivePotId": "Potion in the fight", "resourcePotId": "Mana or rage potion", "defensivePotId": "Defensive potion",
              "explosiveId": "Explosive", "conjuredId": "Rune or healthstone"}


def extras(data, names, gates, side):
    """enchants and consumables measured in the outfit, when the calculation brought them"""
    lines = []
    percent = lambda v: "same" if abs(v) < .05 else f"{v:+.1f} %"
    if data.get("enchants"):
        lines += ["", "Enchants:", "", "| Slot | Best | Where | Next best |", "|---|---|---|---|"]
        for place, label in PLACE_NAMES.items():
            rows = data["enchants"].get(place)
            if rows:
                best = names.enchants[rows[0][0]]
                where = names.source(0, side, best) if best.get("sources") else "Enchanting trainer"
                lines.append(f"| {label} | **{best['name']}** | {where} | " + ", ".join(f"{names.enchants[k]['name']} ({percent(v)})" for k, v in rows[1:4]) + " |")
    if data.get("consumables"):
        needs = lambda item: names.consumables[item] + (" \\*" if item in gates else "")
        lines += ["", "Consumables (elixirs and more buffs: what each adds on its own):", "", "| Kind | Best | Others |", "|---|---|---|"]
        for field, label in KIND_NAMES.items():
            rows = data["consumables"].get(field)
            if rows:
                stack = field in ("elixirIds", "extraIds")
                first = rows[:2] if stack else rows[:1]
                lines.append(f"| {label} | " + "<br>".join(f"**{needs(i)}**" + (f" (+{v:.1f} %)" if stack else "") for i, v in first)
                             + " | " + ", ".join(f"{needs(i)} ({f'+{v:.1f} %' if stack else percent(v)})" for i, v in rows[len(first):5]) + " |")
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("results", type=Path)
    parser.add_argument("data", type=Path, nargs="?")
    parser.add_argument("--out", type=Path, default=ROOT / "docs/bis")
    args = parser.parse_args()
    folder = args.data or args.results
    names = Names(json.loads((folder / "db.json").read_text(encoding="utf-8")))
    gates = {int(k): v for k, v in json.loads((folder / "gates.json").read_text()).items()}
    version = (folder / "version.txt").read_text().strip()
    made = args.results / "date.txt"
    date = made.read_text().strip() if made.exists() else datetime.date.today()
    args.out.mkdir(parents=True, exist_ok=True)
    index = []
    for key, spec in SPECS.items():
        lists = {(phase, side): result(args.results, f"{key}_{phase}_{side}") for phase in PHASES for side in ("Horde", "Alliance")}
        with_pvp = {place: result(args.results, f"{key}_{'_'.join(place)}_pvp") for place in lists}
        sides = [side for side in ("Horde", "Alliance") if all(lists[phase, side] for phase in PHASES)]
        if not sides:
            continue
        title = f"{spec['class'].title()} – {spec['tree']}" + (f" ({GOALS[spec['goal']]})" if spec.get("goal") else "")
        unit = {"tmi": "survival (100 / TMI, the damage spikes the healers cannot catch)", "threat": "threat"}.get(spec.get("metric")) or (
            "healing" if spec.get("heal") else "damage")
        page = [f"# {title}", "", f"Best gear at level 60 from simulated fights with WoWSims Forever {version}, {date}. "
                f"The percentage is what the whole outfit loses in {unit} with that item. \\* needs a profession. "
                "[All lists and how they are made](README.md)", ""]
        values = []
        for phase, label in PHASES.items():
            both = {side: lists[phase, side] for side in sides}
            tables = {side: table(both[side], spec, names, gates, 2 if side == "Horde" else 1) for side in both}
            values.append(" / ".join(f"{max(both[side][w]['dps'] for w in spec['weapons']):.0f}" if side in both else "later"
                                     for side in ("Horde", "Alliance")))
            page += [f"## {label}", ""]
            for side in ("Horde", "Alliance"):
                page += [f"### {side}", "", *(tables[side] if side in tables else ["Still being calculated, it follows with the next update."]), ""]
                if side in tables and with_pvp[phase, side]:
                    own = table(with_pvp[phase, side], spec, names, gates, 2 if side == "Horde" else 1)
                    page += ["PvP items change nothing here.", ""] if own == tables[side] else [
                        "<details><summary>With PvP items</summary>", "", *own, "", "</details>", ""]
        name = key.replace("_", "-") + ".md"
        (args.out / name).write_text("\n".join(page), encoding="utf-8", newline="\n")
        index.append(f"| [{title}]({name}) | {values[0]} | {values[1]} |")
    text = ["# Best gear at level 60", "",
            f"{len(index)} talent trees, calculated {date} with [WoWSims Forever](https://github.com/wowsims/forever) {version}. GearPilot shows the same lists in the game. "
            "The [list website](https://necrite82.github.io/GearPilot/) shows them with Wowhead tooltips, in English and German.", "",
            "| Talent tree | Before raids, Horde / Alliance | With raids, Horde / Alliance |", "|---|---|---|", *index, "",
            "The numbers are damage per second in the simulator, healing per second for healers, threat per second or 100 / TMI for tanks, with the raid buffs of the WoWSims presets. "
            "They compare outfits of one tree, not classes with each other.", "",
            "## How the lists are made", "",
            "- **Whole outfits fight**, not single items. Hit caps, set bonuses and item effects count as far as the simulator knows them.",
            "- **Every list is checked:** it must not be behind the outfit the WoWSims authors use themselves.",
            "- **Professions:** items only a profession can wear or make are marked with \\* and never part of the best outfit.",
            "- **PvP:** every list exists with and without the items that only PvP brings: rank gear, battleground vendors and quests.",
            "- **Left out:** rare epic world drops and bonuses for certain places or enemies.",
            "- **Tanks** have a list for survival (the fewest damage spikes on WoWSims' raid boss with its healing model, crits and crushing blows included) and one for threat. **Healers** have one for long raid fights, where mana runs short, and one for short fights.",
            "- Holy Paladin and the priest healers use WoWSims' test builds. **Restoration Druid** has no simulation in WoWSims yet and keeps the ranks by stat weights.",
            "- Raid loot is a preview as long as not every boss and drop is known.", "",
            "The scripts are in [tools/sim](../../tools/sim/README.md). The pages are generated with every new calculation, please do not edit them by hand.", ""]
    (args.out / "README.md").write_text("\n".join(text), encoding="utf-8", newline="\n")
    print(f"{len(index)} pages")


if __name__ == "__main__":
    main()

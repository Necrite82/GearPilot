"""Write docs/site/data.json, the data of the list website (docs/site/index.html, published with GitHub Pages).

    python3 tools/sim/build_site.py <results folder> [<prepared data folder>]

Same lists as docs/bis. German names of items and of the places they come from are taken from
tools/sim/names_de.json, English where it has none; Wowhead renames those items and shows the tooltips.
"""
import argparse
import datetime
import json
from pathlib import Path

from build_ranks import outfit, shortlist
from specs import SPECS

ROOT = Path(__file__).resolve().parents[2]
PHASES = ("pre", "raid")
SIDES = {"Horde": 2, "Alliance": 1}
PROFESSIONS = {1: ("Alchemy", "Alchimie"), 2: ("Blacksmithing", "Schmiedekunst"), 3: ("Enchanting", "Verzauberkunst"),
               4: ("Engineering", "Ingenieurskunst"), 5: ("Herbalism", "Kräuterkunde"), 6: ("Inscription", "Inschriftenkunde"),
               7: ("Jewelcrafting", "Juwelierskunst"), 8: ("Leatherworking", "Lederverarbeitung"), 9: ("Mining", "Bergbau"),
               10: ("Skinning", "Kürschnerei"), 11: ("Tailoring", "Schneiderei")}
STANDING = {4: ("Neutral", "neutral"), 5: ("Friendly", "freundlich"), 6: ("Honored", "wohlwollend"), 7: ("Revered", "respektvoll"),
            8: ("Exalted", "ehrfürchtig")}


class Sources:
    def __init__(self, database, german):
        self.items = {i["id"]: i for i in database["items"]}
        self.en = {key: {x["id"]: x["name"] for x in database[key]} for key in ("zones", "npcs", "factions")}
        self.de = {key: {int(k): v for k, v in german.get(key, {}).items()} for key in ("zones", "npcs", "factions", "quests", "items")}

    def name(self, kind, key, english, de):
        return self.de[kind].get(key, english) if de else english

    def text(self, item, side, de):
        """the first way to get an item that is open to the faction, in English or German"""
        for source in self.items[item].get("sources", []):
            for kind, d in source.items():
                if d.get("faction", d.get("factionId", 0)) not in (0, side):
                    continue
                zone_id = d.get("zoneId")
                zone = self.name("zones", zone_id, self.en["zones"].get(zone_id, ""), de) if zone_id else ""
                if kind == "drop":
                    who = self.name("npcs", d.get("npcId"), self.en["npcs"].get(d.get("npcId")) or "", de) or d.get("otherName") or ""
                    if who == "World Drop":
                        who = "Weltbeute" if de else who
                    return ": ".join(x for x in (zone, who) if x) or ("Beute" if de else "Drop")
                if kind == "quest":
                    return ("Quest: " + self.name("quests", d.get("id"), d.get("name", ""), de)) + (f" ({zone})" if zone else "")
                if kind == "soldBy":
                    return ("Händler: " if de else "Vendor: ") + self.name("npcs", d.get("npcId"), d.get("npcName", ""), de) + (f" ({zone})" if zone else "")
                if kind == "rep":
                    faction = self.name("factions", d["repFactionId"], self.en["factions"].get(d["repFactionId"], ""), de)
                    standing = STANDING.get(d.get("repLevel"), ("", ""))[1 if de else 0]
                    return ("Ruf: " if de else "Reputation: ") + ", ".join(x for x in (faction, standing) if x)
                if kind == "crafted":
                    return ("Hergestellt: " if de else "Crafted: ") + PROFESSIONS[d["profession"]][1 if de else 0]
                if kind == "pvp":
                    return "PvP-Belohnung" if de else "PvP reward"
        return "Fundort noch nicht bekannt" if de else "Source not known yet"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("results", type=Path)
    parser.add_argument("data", type=Path, nargs="?")
    parser.add_argument("--out", type=Path, default=ROOT / "docs/site/data.json")
    args = parser.parse_args()
    folder = args.data or args.results
    names = Path(__file__).with_name("names_de.json")
    sources = Sources(json.loads((folder / "db.json").read_text(encoding="utf-8")),
                      json.loads(names.read_text(encoding="utf-8")) if names.exists() else {})
    gates = {int(k): v for k, v in json.loads((folder / "gates.json").read_text()).items()}
    made = args.results / "date.txt"
    out = {"date": made.read_text().strip() if made.exists() else str(datetime.date.today()),
           "version": (folder / "version.txt").read_text().strip(), "trees": [], "items": {}}
    for key, spec in SPECS.items():
        tree = {"key": key.replace("_", "-"), "class": spec["class"], "tree": spec["tree"], "goal": spec.get("goal"), "metric": spec.get("metric") or
                ("hps" if spec.get("heal") else "dps"), "lists": {}}
        for side, number in SIDES.items():
            for phase in PHASES:
                path = args.results / f"{key}_{phase}_{side}.json"
                if not path.exists():
                    continue
                data = json.loads(path.read_text())
                slots, style = outfit(data, spec["weapons"])
                rows = {}
                for slot, found in slots.items():
                    found = shortlist(found, gates, len(spec["weapons"]) if slot in (16, 17) else 1)
                    if not found:
                        continue
                    free = [row for row in found if row[0] not in gates]
                    best = free[:2] if slot in (11, 13) else free[:1]
                    rows[slot] = [[item, loss] for item, loss in best + [row for row in found if row not in best][:4]]
                    for item, _ in rows[slot]:
                        entry = out["items"].setdefault(item, {"name": sources.items[item]["name"], "quality": sources.items[item].get("quality", 3)})
                        if item in sources.de["items"]:
                            entry["de"] = sources.de["items"][item]
                        entry.setdefault("from", {})[side] = [sources.text(item, number, False), sources.text(item, number, True)]
                        if item in gates:
                            entry["gate"] = gates[item]
                tree["lists"][f"{phase}-{side}"] = {"style": style, "best": round(max(data[w]["dps"] for w in spec["weapons"])), "slots": rows}
        out["trees"].append(tree)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")
    print(f"{sum(len(t['lists']) for t in out['trees'])} lists, {len(out['items'])} items")


if __name__ == "__main__":
    main()

"""Write docs/site/data.json, the data of the list website (docs/site/index.html, published with GitHub Pages).

    python3 tools/sim/build_site.py <results folder> [<prepared data folder>]

Same lists as docs/bis. German names of items and of the places they come from are taken from
tools/sim/names_de.json, English where it has none; Wowhead renames those items and shows the tooltips.
"""
import argparse
import datetime
import json
from pathlib import Path

from build_ranks import CONSUMABLES, KINDS, outfit, result, shortlist
import specs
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
        self.enchants = {e["effectId"] * 100 + e["type"]: e for e in database.get("enchants", [])}
        self.consumables = {c["id"]: c for c in database.get("consumables", [])}
        self.en = {key: {x["id"]: x["name"] for x in database[key]} for key in ("zones", "npcs", "factions")}
        self.de = {key: {int(k): v for k, v in german.get(key, {}).items()} for key in ("zones", "npcs", "factions", "quests", "items")}

    def name(self, kind, key, english, de):
        return self.de[kind].get(key, english) if de else english

    def totals(self, outfit, enchants):
        """the stats of the items and of the best enchant per place, by the numbers of the simulator's Stat enum"""
        total = {}
        for item in outfit:
            for index, value in self.items.get(item, {}).get("scalingOptions", {}).get("0", {}).get("stats", {}).items():
                total[int(index)] = total.get(int(index), 0) + value
        for found in enchants.values():
            if found:
                for index, value in enumerate(self.enchants[found[0][0]].get("unitStats", {}).get("stats", [])):
                    if value:
                        total[index] = total.get(index, 0) + value
        return {str(k): round(v, 1) for k, v in sorted(total.items()) if v}

    def enchant_de(self, enchant):
        """the formula's German name without "Formel: ", the item's for kits and scopes"""
        for item in [enchant.get("itemId"), *enchant.get("recipeItemIds", [])]:
            name = item and self.de["items"].get(item)
            if name:
                return name.split(": ", 1)[1] if enchant["name"].startswith("Enchant ") and ": " in name else name
        return None

    def text(self, item, side, de, record=None):
        """the first way to get an item (or an enchant: record) that is open to the faction, in English or German"""
        for source in (record or self.items[item]).get("sources", []):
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
        if record and record["name"].startswith("Enchant "):
            return "Lehrer für Verzauberkunst" if de else "Enchanting trainer"
        return "Fundort noch nicht bekannt" if de else "Source not known yet"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("results", type=Path)
    parser.add_argument("data", type=Path, nargs="?")
    parser.add_argument("--out", type=Path, default=ROOT / "docs/site/data.json")
    args = parser.parse_args()
    folder = args.data or args.results
    specs.DATA = folder
    names = Path(__file__).with_name("names_de.json")
    sources = Sources(json.loads((folder / "db.json").read_text(encoding="utf-8")),
                      json.loads(names.read_text(encoding="utf-8")) if names.exists() else {})
    gates = {int(k): v for k, v in json.loads((folder / "gates.json").read_text()).items()}
    made = args.results / "date.txt"
    out = {"date": made.read_text().strip() if made.exists() else str(datetime.date.today()),
           "version": (folder / "version.txt").read_text().strip(), "count": 0, "trees": [], "items": {}, "enchants": {}, "consumables": {}}
    for key, spec in SPECS.items():
        tree = {"key": key.replace("_", "-"), "class": spec["class"], "tree": spec["tree"], "goal": spec.get("goal"), "metric": spec.get("metric") or
                ("hps" if spec.get("heal") else "dps"), "seconds": spec.get("seconds", 300 if spec.get("heal") else 180),
                "talents": specs.talents(key, args.results), "lists": {}}
        for side, number in SIDES.items():
            for phase, kind in ((phase, kind) for phase in PHASES for kind in KINDS):
                data = result(args.results, f"{key}_{phase}_{side}{kind}")
                if not data:
                    continue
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
                entry = {"style": style, "best": round(max(data[w]["dps"] for w in spec["weapons"])), "slots": rows}
                # the found outfit as a character sheet, with what its items and their best enchants add up to
                worn = max((data[w] for w in spec["weapons"] if w in data), key=lambda c: c["dps"])["outfit"]
                entry["outfit"] = worn
                for item in worn:
                    if item:
                        info = out["items"].setdefault(item, {"name": sources.items[item]["name"], "quality": sources.items[item].get("quality", 3)})
                        if item in sources.de["items"]:
                            info["de"] = sources.de["items"][item]
                        info["icon"] = sources.items[item].get("icon")
                entry["stats"] = sources.totals(worn, data.get("enchants", {}))
                if data.get("fight"):
                    entry["fight"] = data["fight"]
                if data.get("weights"):
                    entry["weights"] = {k: v for k, v in data["weights"].items() if v > 0}
                # enchants by place and consumables by kind, as measured in the found outfit
                if data.get("enchants"):
                    entry["enchants"] = {place: found for place, found in data["enchants"].items() if found}
                    for found in entry["enchants"].values():
                        for enchant_key, _ in found:
                            enchant = sources.enchants[enchant_key]
                            info = out["enchants"].setdefault(enchant_key, {"name": enchant["name"], "de": sources.enchant_de(enchant),
                                                                    "spell": enchant.get("spellId"), "item": enchant.get("itemId")})
                            info.setdefault("from", {})[side] = [sources.text(0, number, False, enchant), sources.text(0, number, True, enchant)]
                if data.get("consumables"):
                    entry["consumables"] = {CONSUMABLES[field]: found for field, found in data["consumables"].items() if found}
                    for found in entry["consumables"].values():
                        for item, _ in found:
                            consumable = sources.consumables[item]
                            info = out["consumables"].setdefault(item, {"name": consumable["name"], "de": sources.de["items"].get(item)})
                            if item in gates:
                                info["gate"] = gates[item]
                out["count"] += 1
                # PvP items change nothing here: the page takes the list without them
                if kind and entry == tree["lists"].get(f"{phase}-{side}"):
                    continue
                tree["lists"][f"{phase}-{side}" + ("-pvp" if kind else "")] = entry
        out["trees"].append(tree)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")
    print(f"{out['count']} lists, {len(out['items'])} items")


if __name__ == "__main__":
    main()

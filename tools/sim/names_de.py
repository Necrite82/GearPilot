"""Write tools/sim/names_de.json: German names of the gear and of the zones, people, factions and quests it comes from.

    python3 tools/sim/names_de.py <ForeverDB_Locales folder> <WoWSims db.json>

ForeverDB_Locales ships the game's own German texts. The list pages use them where they exist and English elsewhere.
"""
import json
import re
import sys
from pathlib import Path

KINDS = {"area": "zones", "map": "zones", "npc": "npcs", "faction": "factions", "quest": "quests", "item": "items", "spell": "spells"}
SECTION = re.compile(r'local t = D\.loc\["deDE"\]\["([a-z]+)"\]')
ENTRY = re.compile(r'^t\[(\d+)\]="((?:[^"\\]|\\.)*)"$')


def main():
    folder, database = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    wanted = {kind: set() for kind in ("zones", "npcs", "factions", "quests", "items", "spells")}
    for item in database["items"]:
        wanted["items"].add(item["id"])
    # consumables and enchants: their items and the enchanting spells
    wanted["items"].update(c["id"] for c in database.get("consumables", []))
    for enchant in database.get("enchants", []):
        wanted["items"].update([enchant.get("itemId", 0), *enchant.get("recipeItemIds", [])])
        wanted["spells"].add(enchant.get("spellId"))
    for item in [*database["items"], *database.get("consumables", []), *database.get("enchants", [])]:
        for source in item.get("sources", []):
            for kind, d in source.items():
                wanted["zones"].add(d.get("zoneId"))
                wanted["npcs"].add(d.get("npcId"))
                wanted["factions"].add(d.get("repFactionId"))
                if kind == "quest":
                    wanted["quests"].add(d.get("id"))
    names = {kind: {} for kind in wanted}
    for path in sorted(folder.glob("ForeverDB_Locales*.lua")):
        section = None
        for line in path.read_text(encoding="utf-8").splitlines():
            found = SECTION.search(line)
            if found:
                section = KINDS.get(found.group(1))
                continue
            entry = section and ENTRY.match(line)
            if entry and int(entry.group(1)) in wanted[section]:
                names[section].setdefault(entry.group(1), entry.group(2).replace('\\"', '"'))
    out = Path(__file__).with_name("names_de.json")
    out.write_text(json.dumps({k: dict(sorted(v.items(), key=lambda x: int(x[0]))) for k, v in names.items()}, ensure_ascii=False, indent=0) + "\n",
                   encoding="utf-8", newline="\n")
    print(out.name, {k: len(v) for k, v in names.items()})


if __name__ == "__main__":
    main()

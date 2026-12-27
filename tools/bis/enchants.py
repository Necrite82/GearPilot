"""Enchants for GearPilot's best-enchant advice, with where each one comes from.

Covers everything that goes onto an item: enchanting formulas, armor kits,
arcanums and librams, shoulder enchants, scopes, shield spikes and
counterweights. Only phase 1 is used, like the gear ranking.
"""
import math

# db "type" of an enchant -> GearPilot slot names
SLOT_TYPES = {1: "HEAD", 2: "NECK", 3: "SHOULDER", 4: "BACK", 5: "CHEST", 6: "WRIST", 7: "HANDS",
              9: "LEGS", 10: "FEET", 14: "RANGED"}
# weapon enchants by enchantType: none = any weapon, 1 = two-handers only, 2 = shields, 5 = held in off hand
WEAPON_TYPES = {None: "WEAPON", 1: "2HWEAPON", 2: "SHIELD", 5: "OFFHAND"}
# same names and rates as update.STATS
STATS = {
    0: ("STR", 1), 1: ("AGI", 1), 2: ("STA", 1), 3: ("INT", 1), 4: ("HEAL", 1),
    5: ("SPELL_DAMAGE", 1), 6: ("SCHOOL_ARCANE", 1), 7: ("SCHOOL_FIRE", 1), 8: ("SCHOOL_FROST", 1),
    9: ("SCHOOL_HOLY", 1), 10: ("SCHOOL_NATURE", 1), 11: ("SCHOOL_SHADOW", 1), 13: ("SPI", 1),
    14: ("AP", 1), 15: ("RAP", 1), 16: ("FERAL_AP", 1), 17: ("HIT", 10), 18: ("CRIT", 14),
    22: ("DEF", 1), 23: ("BLOCK", 5), 24: ("BLOCKVAL", 1), 25: ("DODGE", 12), 26: ("PARRY", 15),
    27: ("ARMOR", 1), 28: ("ARMOR", 1), 31: ("MP5", 1), 38: ("ARMOR", 1),
}
# percentages that only the pseudo stats carry; the highest of a group counts once
PSEUDO = {"HIT": (12, 24), "SHIT": (13,), "CRIT": (14, 25), "SCRIT": (15,), "HASTE": (20, 21, 22),
          "DODGE": (4,), "PARRY": (5,), "BLOCK": (16,)}


def stats_of(enchant):
    stats = {}
    # WoWSims moved the numbers into "unitStats" in December 2026
    numbers = enchant.get("unitStats", enchant)
    for index, value in enumerate(numbers.get("stats", [])):
        if value and index in STATS:
            name, rate = STATS[index]
            stats[name] = stats.get(name, 0) + value / rate
    if stats.get("HEAL") and stats.get("SPELL_DAMAGE") == stats["HEAL"]:
        stats["SP"] = stats.pop("SPELL_DAMAGE")
        del stats["HEAL"]
    pseudo = numbers.get("pseudoStats", [])
    for name, indexes in PSEUDO.items():
        best = max((pseudo[i] for i in indexes if i < len(pseudo)), default=0)
        if best:
            stats[name] = stats.get(name, 0) + best
    # procs such as Crusader: the stat times the share of time it is up
    for effect in enchant.get("enchantEffects", []):
        ppm = effect.get("proc", {}).get("ppm")
        seconds = effect.get("effectDurationMs", 0) / 1000
        if not ppm or not seconds:
            continue
        uptime = 1 - math.exp(-ppm * seconds / 60)
        for index, value in effect.get("scalingOptions", {}).get("0", {}).get("stats", {}).items():
            if int(index) in STATS:
                name, rate = STATS[int(index)]
                stats[name] = stats.get(name, 0) + value / rate * uptime
    return stats


def slots_of(enchant):
    if enchant["type"] == 13:
        # a few two-hander formulas lack the enchant type in the data
        if "2H Weapon" in enchant["name"]:
            return ["2HWEAPON"]
        return [WEAPON_TYPES.get(enchant.get("enchantType"))]
    slots = [SLOT_TYPES.get(kind) for kind in [enchant["type"], *enchant.get("extraTypes", [])]]
    return [slot for slot in slots if slot]


def item_of(enchant):
    """The item that applies the enchant, or the formula that teaches it."""
    return enchant.get("itemId") or next(iter(enchant.get("recipeItemIds", [])), 0)


def sources_of(enchant, npcs):
    rows = []
    name = enchant["name"]
    formula = name.startswith("Enchant ")
    for source in enchant.get("sources", []):
        kind, data = next(iter(source.items()))
        if kind == "soldBy":
            rows.append(("vendor", data.get("npcName", ""), data.get("zoneId", 0), data.get("faction", 0)))
        elif kind == "drop":
            npc = data.get("npcId", 0)
            rows.append(("drop", npcs.get(npc, data.get("otherName", "")), data.get("zoneId", 0),
                         1 if data.get("difficulty") == 2 else 0))
        elif kind == "quest":
            rows.append(("quest", data.get("name", ""), data.get("zoneId", 0), data.get("id", 0)))
        elif kind == "rep":
            rows.append(("rep", data.get("repFactionId", 0), data.get("repLevel", 0), 0))
        elif kind == "crafted":
            rows.append(("craft", data.get("profession", 0), 0, 0))
    if formula and not rows:
        rows.append(("trainer", 3, 0, 0))
    return formula, rows


# One effect id can serve several slots (+3 agility on cloak and boots), and Forever even
# shares spell ids between them, so an entry is the effect and its slot type together.
def key_of(enchant):
    return enchant["effectId"] * 100 + enchant["type"]


def lua_string(text):
    return '"' + str(text).replace("\\", "\\\\").replace('"', '\\"') + '"'


def lua_value(value):
    if isinstance(value, float):
        text = f"{value:.4f}".rstrip("0").rstrip(".")
        return text or "0"
    return str(value)


def build(database, revision):
    """All phase 1 enchants with their slots, stats and sources. GearPilot ranks them in the
    game with the weights of the active profile, so every class and both scorings get a pick."""
    npcs = {npc["id"]: npc["name"] for npc in database.get("npcs", [])}
    zones = {zone["id"]: zone["name"] for zone in database.get("zones", [])}
    entries = {}
    for enchant in database["enchants"]:
        if enchant.get("phase") != 1 or enchant.get("classAllowlist"):
            continue
        slots = slots_of(enchant)
        stats = stats_of(enchant)
        damage = enchant.get("weaponDamage")
        if isinstance(damage, list):
            damage = sum(damage) / len(damage)
        # effects without plain stats (Fiery Weapon, Lifestealing) are ranked by the simulator only
        if not slots or not (stats or damage or enchant.get("enchantEffects")):
            continue
        # one effect for any weapon and for two-handers: the entry that fits every weapon stands for both
        if key_of(enchant) in entries and slots == ["2HWEAPON"]:
            continue
        entries[key_of(enchant)] = (enchant, slots, stats, damage or 0)

    lines = ["-- Generated by tools/bis/update.py (enchants.py) from WoWSims Forever. Method: docs/BIS_DATA.md.",
             "local _, GP = ...", "GP.Enchants = {", f'    revision = "{revision}",', "    list = {"]
    for key in sorted(entries):
        enchant, slots, stats, damage = entries[key]
        formula, rows = sources_of(enchant, npcs)
        sources = ", ".join("{" + ", ".join([lua_string(row[0]),
                                             lua_string(row[1]) if isinstance(row[1], str) else str(row[1]),
                                             str(row[2]), str(row[3])])
                            + (", " + lua_string(zones.get(row[2], "")) if row[0] in ("vendor", "drop", "quest") else "")
                            + "}" for row in rows)
        stat_text = ", ".join(f"{name} = {lua_value(value)}" for name, value in sorted(stats.items()))
        lines.append(f'        [{key}] = {{ name = {lua_string(enchant["name"])}, effect = {enchant["effectId"]}, '
                     f'spell = {enchant["spellId"]}, item = {item_of(enchant)}, '
                     f'formula = {"true" if formula else "false"}, '
                     f'slots = {{ {", ".join(lua_string(slot) for slot in slots)} }}, stats = {{ {stat_text} }}, '
                     f'damage = {lua_value(damage)}, sources = {{ {sources} }} }},')
    lines.append("    },")
    lines.append("}")
    return ("\n".join(lines) + "\n").encode("utf-8"), len(entries)

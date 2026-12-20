"""Read the stat weights (EP) of the WoWSims Forever spec presets and map them to GearPilot's stat keys."""
import re
import sys

# GearPilot talent tree -> (WoWSims spec folder, preset label, older labels). Trees without a measured preset keep
# GearPilot's own weights; the addon says so next to the comparison.
PRESETS = {
    ("DRUID", "Balance"): ("druid/balance", "Pre-Raid BiS", "Pre-BiS"),
    ("DRUID", "Feral Combat"): ("druid/feralcat", "Cat"),
    ("DRUID", "Guardian"): ("druid/feralbear", "Bear"),
    ("HUNTER", "Beast Mastery"): ("hunter/dps", "Weave"),
    ("HUNTER", "Marksmanship"): ("hunter/dps", "Turret"),
    ("HUNTER", "Survival"): ("hunter/dps", "Melee"),
    ("PALADIN", "Retribution"): ("paladin/retribution", "Unsealed Wrath"),
    ("PRIEST", "Discipline"): ("priest/healer", "Disc Raid Healing"),
    ("PRIEST", "Holy"): ("priest/healer", "Holy Raid Healing"),
    ("PRIEST", "Shadow"): ("priest/dps", "Shadow"),
    ("ROGUE", "Assassination"): ("rogue/dps", "Assassination"),
    ("ROGUE", "Combat"): ("rogue/dps", "Combat Sinister"),
    ("ROGUE", "Subtlety"): ("rogue/dps", "Subtlety"),
    ("SHAMAN", "Elemental"): ("shaman/elemental", "Default"),
    ("SHAMAN", "Enhancement"): ("shaman/enhancement", "Pre-Raid BiS", "Pre-BiS"),
    ("WARRIOR", "Arms"): ("warrior/dps", "Pre-BiS - Arms"),
    ("WARRIOR", "Fury"): ("warrior/dps", "Pre-BiS - Fury"),
    ("WARRIOR", "Protection"): ("warrior/protection", "Pre-BiS - Balanced"),
}

# WoWSims stat -> [(GearPilot key, factor)]. GearPilot counts hit, crit, dodge, parry and block per 1 % at level 60,
# so a rating weight is multiplied by the rating per percent (Stats.ratingPerPercent). Spell damage and healing
# power both count for GearPilot's shared "SP" key.
STATS = {
    "StatStrength": [("STR", 1)], "StatAgility": [("AGI", 1)], "StatStamina": [("STA", 1)],
    "StatIntellect": [("INT", 1)], "StatSpirit": [("SPI", 1)], "StatMP5": [("MP5", 1)],
    "StatHealingPower": [("HEAL", 1), ("SP", 1)], "StatSpellDamage": [("SPELL_DAMAGE", 1), ("SP", 1)],
    "StatArcaneDamage": [("SCHOOL_ARCANE", 1)], "StatFireDamage": [("SCHOOL_FIRE", 1)],
    "StatFrostDamage": [("SCHOOL_FROST", 1)], "StatHolyDamage": [("SCHOOL_HOLY", 1)],
    "StatNatureDamage": [("SCHOOL_NATURE", 1)], "StatShadowDamage": [("SCHOOL_SHADOW", 1)],
    "StatAttackPower": [("AP", 1)], "StatRangedAttackPower": [("RAP", 1)],
    "StatHitRating": [("HIT", 10), ("SHIT", 8)], "StatCritRating": [("CRIT", 14), ("SCRIT", 14)],
    "StatHasteRating": [("HASTE", 1)], "StatDefenseRating": [("DEF", 1)], "StatBlockRating": [("BLOCK", 5)],
    "StatBlockValue": [("BLOCKVAL", 1)], "StatDodgeRating": [("DODGE", 12)], "StatParryRating": [("PARRY", 15)],
    "StatArmor": [("ARMOR", 1)],
    "PseudoStatMainHandDps": [("DPS", 1)], "PseudoStatRangedDps": [("RDPS", 1)],
}
# More presets missing than this means WoWSims changed its format, not a name.
MAX_KEPT = 4
MAIN = ("STR", "AGI", "INT", "SP", "HEAL", "STA")


def closing(text, start):
    """Index after the bracket that closes the one at start."""
    depth = 0
    for i in range(start, len(text)):
        if text[i] in "({[":
            depth += 1
        elif text[i] in ")}]":
            depth -= 1
            if depth == 0:
                return i + 1
    raise ValueError("unbalanced brackets")


def stats_maps(text):
    """Every Stats.fromMap(...) assigned to a constant, and constants that alias another one."""
    found = {}
    for match in re.finditer(r"const (\w+)\s*=\s*Stats\.fromMap\(", text):
        start = match.end() - 1
        found[match.group(1)] = text[start:closing(text, start)]
    for match in re.finditer(r"const (\w+)\s*=\s*(\w+);", text):
        if match.group(2) in found:
            found[match.group(1)] = found[match.group(2)]
    return found


def presets(text, imported=lambda path: ""):
    """Preset label -> the text of its Stats.fromMap(...) arguments. Constants may come from imported files."""
    constants = {}
    for path in re.findall(r"import \{[^}]*\} from '(\.[^']+)'", text):
        constants.update(stats_maps(imported(path)))
    constants.update(stats_maps(text))
    for match in re.finditer(r"const (\w+)\s*=\s*(\w+);", text):
        if match.group(2) in constants:
            constants[match.group(1)] = constants[match.group(2)]
    out = {}
    for match in re.finditer(r"makePresetEpWeights\(\s*'([^']+)',\s*", text):
        rest = text[match.end():]
        if rest.startswith("Stats.fromMap("):
            start = match.end() + len("Stats.fromMap")
            out[match.group(1)] = text[start:closing(text, start)]
        else:
            name = re.match(r"\w+", rest).group(0)
            # Combined weights (scale/add) are left out; no GearPilot tree uses them.
            if name in constants:
                out[match.group(1)] = constants[name]
    return out


def gearpilot_weights(stats_text):
    raw = {}
    for name, value in re.findall(r"\[(?:Pseudo)?Stat\.(\w+)\]\s*:\s*(-?[\d.]+)", stats_text):
        raw[name] = raw.get(name, 0) + float(value)
    weights = {}
    for name, value in raw.items():
        for key, factor in STATS.get(name, []):
            weights[key] = weights.get(key, 0) + value * factor
    # Spell hit and crit lines only matter to builds that value spell power or healing.
    if weights.get("SP", 0) <= 0 and weights.get("HEAL", 0) <= 0:
        weights.pop("SHIT", None)
        weights.pop("SCRIT", None)
    top = max([weights.get(key, 0) for key in MAIN] + [0])
    if top <= 0:
        raise ValueError("No main stat weight")
    return {key: round(value / top, 6) for key, value in weights.items() if abs(value) > 1e-9}


def read_table(text):
    """The rows of a SimWeights.lua: (class, tree) -> (preset, weights)."""
    rows = {}
    for cls, spec, preset, values in re.findall(r'\["(\w+):([^"]+)"\] = \{ preset = "([^"]*)", (.*) \},', text):
        rows[(cls, spec)] = (preset, {key: float(value) for key, value in re.findall(r"(\w+) = (-?[\d.e-]+)", values)})
    return rows


def lua_table(revision, rows):
    lines = ["-- Generated by tools/bis/update.py from the WoWSims Forever spec presets. Method: docs/BIS_DATA.md.",
             "local _, GP = ...", "GP.SimWeights = {", f'    revision = "{revision}",']
    for (cls, spec), (preset, weights) in sorted(rows.items()):
        values = ", ".join(f"{key} = {weights[key]:.6g}" for key in sorted(weights))
        lines.append(f'    ["{cls}:{spec}"] = {{ preset = "{preset}", {values} }},')
    lines.append("}")
    return "\n".join(lines) + "\n"


def build(revision, fetch, previous=""):
    """fetch(path) returns a text file of wowsims/forever at the revision. A preset WoWSims renamed or dropped
    keeps its weights from the previous SimWeights.lua, with a warning in the workflow."""
    cache, rows, kept, old = {}, {}, [], read_table(previous)
    for (cls, spec), (folder, *labels) in PRESETS.items():
        if folder not in cache:
            def imported(path, folder=folder):
                parts = f"ui/specs/{folder}".split("/")
                for piece in path.split("/"):
                    if piece == "..":
                        parts.pop()
                    elif piece != ".":
                        parts.append(piece)
                return fetch("/".join(parts) + ".ts")
            cache[folder] = presets(fetch(f"ui/specs/{folder}/presets.ts"), imported)
        label = next((name for name in labels if name in cache[folder]), None)
        if label:
            rows[(cls, spec)] = (label, gearpilot_weights(cache[folder][label]))
            continue
        found = ", ".join(cache[folder]) or "none"
        if (cls, spec) not in old:
            raise ValueError(f"No preset {labels} for {cls} {spec}; WoWSims has: {found}")
        rows[(cls, spec)] = old[(cls, spec)]
        kept.append(spec)
        print(f"::warning title=WoWSims preset missing::{cls} {spec} keeps its old weights. "
              f"Looked for {labels}, WoWSims has: {found}", file=sys.stderr)
    if len(kept) > MAX_KEPT:
        raise ValueError(f"{len(kept)} presets are missing. Check the WoWSims preset files.")
    return lua_table(revision, rows)

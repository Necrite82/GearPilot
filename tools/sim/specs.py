"""The simulator setups per talent tree: WoWSims Forever's own presets (talents, rotation, buffs, gear)."""
import json
import re
import subprocess

DATA = None  # the folder prepare.py filled, set by gear_sim.py
CONSUMABLES = {}


def binary():
    return next(path for path in (DATA / "wowsimcli.exe", DATA / "wowsimcli") if path.exists())


def source(path):
    return DATA / "ui" / "specs" / path

# armor 1 cloth to 4 plate; weapon subclasses of the game
CLASS_RULES = {
    "WARRIOR": {"armor": 4, "weapons": {0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18}, "shield": True},
    "PALADIN": {"armor": 4, "weapons": {0, 1, 4, 5, 6, 7, 8}, "shield": True, "relic": 7},
    "HUNTER": {"armor": 3, "weapons": {0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 18}},
    "ROGUE": {"armor": 2, "weapons": {0, 2, 3, 4, 7, 13, 15, 16, 18}},
    "PRIEST": {"armor": 1, "weapons": {4, 10, 15, 19}},
    "SHAMAN": {"armor": 3, "weapons": {0, 1, 4, 5, 10, 13, 15}, "shield": True, "relic": 9},
    "MAGE": {"armor": 1, "weapons": {7, 10, 15, 19}},
    "WARLOCK": {"armor": 1, "weapons": {7, 10, 15, 19}},
    "DRUID": {"armor": 2, "weapons": {4, 5, 6, 10, 13, 15}, "relic": 8},
}
CASTER, MELEE2 = ["two", "one"], ["two"]
SPECS = {
    "shaman_elemental": {"class": "SHAMAN", "tree": "Elemental", "weapons": CASTER, "from": "siml", "base": "shaman/elemental/defaults.siml",
                         "gear": {"pre": "shaman/elemental/gear_sets/pre_raid.gear.siml"}},
    "shaman_enhancement": {"class": "SHAMAN", "tree": "Enhancement", "weapons": ["two", "one"], "melee": True, "from": "siml",
                           "base": "shaman/enhancement/defaults.siml", "gear": {"pre": "shaman/enhancement/gear_sets/pre_raid.gear.siml"}},
    "shaman_restoration": {"class": "SHAMAN", "tree": "Restoration", "weapons": CASTER, "heal": True, "from": "json"},
    "hunter_bm": {"class": "HUNTER", "tree": "Beast Mastery", "weapons": ["two", "dual"], "from": "siml", "base": "hunter/dps/defaults.siml",
                  "build": "hunter/dps/builds/bm.siml", "gear": {"pre": "hunter/dps/gear_sets/prebis_turret.gear.siml", "raid": "hunter/dps/gear_sets/bis_turret.gear.siml"}},
    "hunter_mm": {"class": "HUNTER", "tree": "Marksmanship", "weapons": ["two", "dual"], "from": "siml", "base": "hunter/dps/defaults.siml",
                  "build": "hunter/dps/builds/mm.siml", "gear": {"pre": "hunter/dps/gear_sets/prebis_turret.gear.siml", "raid": "hunter/dps/gear_sets/bis_turret.gear.siml"}},
    "hunter_sv": {"class": "HUNTER", "tree": "Survival", "weapons": ["two", "dual"], "melee": True, "from": "siml", "base": "hunter/dps/defaults.siml",
                  "build": "hunter/dps/builds/sv_melee.siml", "gear": {"pre": "hunter/dps/gear_sets/prebis_melee.gear.siml", "raid": "hunter/dps/gear_sets/bis_melee.gear.siml"}},
    "paladin_ret": {"class": "PALADIN", "tree": "Retribution", "weapons": ["two"], "melee": True, "from": "siml", "base": "paladin/retribution/defaults.siml",
                    "build": "paladin/retribution/builds/unsealed_wrath.siml", "apl": "paladin/retribution/apls/uw_sor_sof.apl.siml",
                    "gear": {"pre": "paladin/retribution/gear_sets/default.gear.siml", "raid": "paladin/retribution/gear_sets/p1_unsealed_wrath.gear.siml"}},
    "priest_shadow": {"class": "PRIEST", "tree": "Shadow", "weapons": CASTER, "from": "siml", "base": "priest/dps/defaults.siml",
                      "gear": {"pre": "priest/dps/gear_sets/pre_raid.gear.siml"}},
    "druid_balance": {"class": "DRUID", "tree": "Balance", "weapons": CASTER, "from": "siml", "base": "druid/balance/defaults.siml",
                      "gear": {"pre": "druid/balance/gear_sets/pre_raid.gear.siml"}},
    "druid_cat": {"class": "DRUID", "tree": "Feral Combat", "weapons": ["two"], "melee": True, "from": "ts"},
    "mage_arcane": {"class": "MAGE", "tree": "Arcane", "weapons": CASTER, "from": "ts"},
    "mage_fire": {"class": "MAGE", "tree": "Fire", "weapons": CASTER, "from": "ts"},
    "mage_frost": {"class": "MAGE", "tree": "Frost", "weapons": CASTER, "from": "ts"},
    "rogue_assassination": {"class": "ROGUE", "tree": "Assassination", "weapons": ["dual"], "melee": True, "from": "ts"},
    "rogue_combat": {"class": "ROGUE", "tree": "Combat", "weapons": ["dual"], "melee": True, "from": "ts"},
    "rogue_subtlety": {"class": "ROGUE", "tree": "Subtlety", "weapons": ["dual"], "melee": True, "from": "ts"},
    "warrior_arms": {"class": "WARRIOR", "tree": "Arms", "weapons": ["two"], "melee": True, "from": "ts"},
    "warrior_fury": {"class": "WARRIOR", "tree": "Fury", "weapons": ["dual"], "melee": True, "from": "ts"},
    "warlock_affliction": {"class": "WARLOCK", "tree": "Affliction", "weapons": CASTER, "from": "build", "build": "sm_ruin"},
    "warlock_demonology": {"class": "WARLOCK", "tree": "Demonology", "weapons": CASTER, "from": "build", "build": "demo_fire_brand"},
    "warlock_destruction": {"class": "WARLOCK", "tree": "Destruction", "weapons": CASTER, "from": "build", "build": "destro"},
}
PALLY = {"greaterBlessingOfKings": True, "greaterBlessingOfWisdom": 1}
MIGHT = {"greaterBlessingOfKings": True, "greaterBlessingOfMight": 1}
CASTER_BUFFS = {"arcaneIntellect": True, "markOfTheWild": True, "powerWordFortitude": True, "prayerOfSpirit": True, "moonkinAura": True}


def siml(path):
    done = subprocess.run([str(binary()), "siml", "parse", "-json", str(source(path))], capture_output=True)
    if done.returncode:
        raise SystemExit(f"{path}: {done.stderr.decode()[:300]}")
    return json.loads(done.stdout)


def read(path):
    return json.loads(source(path).read_text(encoding="utf-8"))


def ids(**named):
    out = {}
    for key, value in named.items():
        out[key] = [CONSUMABLES[v] for v in value] if isinstance(value, list) else CONSUMABLES[value]
    return out


def items_of(data):
    return (data.get("player", {}).get("equipment") or data.get("equipment") or data).get("items", [])


def encounter(minutes=180):
    base = siml("shaman/elemental/defaults.siml")["encounter"]
    base["duration"] = minutes
    return base


def from_ts(key):
    """mage, rogue, warrior and cat keep their setups in presets.ts: written out here"""
    common = {"reactionTimeMs": 150, "reactionTimeMaxMs": 350}
    if key.startswith("mage"):
        tree = key[5:]
        talents = {"arcane": "050205223101311531-5500003-003", "fire": "0502052001001-55500001230133031-003", "frost": "203205-5-053500011121331251"}[tree]
        apl = {"arcane": "arcane", "fire": "deepFire", "frost": "frost"}[tree]
        gear = {"arcane": ("preraid", "raidArcane"), "fire": ("preraidFire", "raidFire"), "frost": ("preraidFrost", "raidFrost")}[tree]
        imbue = {"arcane": "ScrollOfImbuePrecision", "fire": "ScrollOfImbueGreaterFlame", "frost": "ScrollOfImbueGreaterFrost"}[tree]
        player = {"class": "ClassMage", "mage": {"options": {"classOptions": {"defaultMageArmor": "MageArmorMageArmor"}}}, "talentsString": talents,
                  "rotation": read(f"mage/dps/apls/{apl}.apl.json"), "buffs": PALLY, "distanceFromTarget": 28 if tree == "frost" else 20,
                  "channelClipDelayMs": 100, "channelClipDelayMaxMs": 250, "profession1": "Engineering", "profession2": "Tailoring",
                  "consumables": ids(flaskId="FlaskOfSupremePower", foodId="LobsterStew", mhImbueId="WizardOil", mhWeaponImbueId=imbue, resourcePotId="MajorManaPotion",
                                     elixirIds=["GreaterArcaneElixir", "ElixirOfTheWhale", "GreaterMagebloodElixir", "ElixirOfThePhalanx"])}
        return {"player": player | common, "raidBuffs": CASTER_BUFFS, "partyBuffs": {"manaSpringTotem": 2, "manaTideTotems": 1, "darkInspiration": 5},
                "debuffs": {"curseOfElements": True, "judgementOfWisdom": True}, "encounter": encounter(),
                "gear": {"pre": items_of(read(f"mage/dps/gear_sets/{gear[0]}.gear.json")), "raid": items_of(read(f"mage/dps/gear_sets/{gear[1]}.gear.json"))}}
    if key.startswith("rogue"):
        tree = key[6:]
        text = source("rogue/dps/presets.ts").read_text(encoding="utf-8")
        name = {"assassination": "TALENTS_MUTILATE_ASN", "combat": "TALENTS_COMBAT_SS", "subtlety": "TALENTS_SUB_NO_SLICE"}[tree]
        talents = re.search(name + r" = \{.*?talentsString: '([\d-]+)'", text, re.S).group(1)
        folder = {"assassination": ("muti/muti_preraid", "muti/muti"), "combat": ("sinister/sinister_preraid", "sinister/sinister_ar"),
                  "subtlety": ("hemo/hemo_preraid", "hemo/hemo")}[tree]
        poison = ("InstantPoisonVI", "DeadlyPoisonIV") if tree == "assassination" else ("DeadlyPoisonIV", "InstantPoisonVI")
        player = {"class": "ClassRogue", "rogue": {"options": {"classOptions": {}}}, "talentsString": talents, "rotation": read("rogue/dps/apls/default.apl.json"),
                  "buffs": MIGHT, "distanceFromTarget": 5,
                  "consumables": ids(flaskId="FlaskOfNaturalPrecision", elixirIds=["ElixirOfTheMongoose", "ElixirOfGreaterFortitude", "ElixirOfMinorForce"],
                                     extraIds=["JujuMight", "JujuPower", "GroundScorpokAssay", "DragonbreathChili"], foodId="SwiftstrikeSteak",
                                     offensivePotId="MajorFrenzyPotion", conjuredId="ThistleTea", mhImbueId="ElementalSharpeningStone",
                                     ohImbueId="ElementalSharpeningStone", mhWeaponImbueId=poison[0], ohWeaponImbueId=poison[1])}
        return {"player": player | common, "raidBuffs": {"markOfTheWild": True, "strengthOfEarthTotem": 1, "windfuryTotem": True, "battleShout": 1,
                                                          "leaderOfThePack": True, "graceOfAirTotem": 1},
                "debuffs": {"curseOfRecklessness": True, "giftOfArthas": True, "sunderArmor": True, "curseOfElements": True}, "encounter": encounter(),
                "gear": {"pre": items_of(read(f"rogue/dps/gear_sets/{folder[0]}.gear.json")), "raid": items_of(read(f"rogue/dps/gear_sets/{folder[1]}.gear.json"))}}
    if key.startswith("warrior"):
        tree = key[8:]
        talents = {"arms": "30303213132215201-05050005012-1", "fury": "30303213102-050530035122100231"}[tree]
        food = ids(flaskId="FlaskOfNaturalAggression", foodId="SmokedDesertDumplings", explosiveId="SAFTCleverDynamite", mhImbueId="ElementalSharpeningStone",
                   extraIds=["GoblinSapperCharge", "JujuPower", "JujuMight", "BoglingRoot", "ROIDS", "DragonbreathChili"], elixirIds=["ElixirOfTheMongoose"],
                   resourcePotId="MightyRagePotion")
        if tree == "fury":
            food["ohImbueId"] = CONSUMABLES["ElementalSharpeningStone"]
        player = {"class": "ClassWarrior", "dpsWarrior": {"options": {"classOptions": {"queueDelay": 250, "startingRage": 50, "useBattleShout": True,
                                                                                         "defaultStance": "WarriorStanceBerserker", "stanceSnapshot": True}}},
                  "talentsString": talents, "rotation": read(f"warrior/dps/apls/{tree}.apl.json"), "buffs": MIGHT, "distanceFromTarget": 25,
                  "profession1": "Engineering", "profession2": "Blacksmithing", "consumables": food}
        return {"player": player | common, "raidBuffs": {"powerWordFortitude": True, "markOfTheWild": True, "strengthOfEarthTotem": 1, "windfuryTotem": True,
                                                          "graceOfAirTotem": 1, "leaderOfThePack": True},
                "debuffs": {"giftOfArthas": True, "exposeArmor": True, "faerieFire": True, "sunderArmor": True, "curseOfRecklessness": True}, "encounter": encounter(),
                "gear": {"pre": items_of(read(f"warrior/dps/gear_sets/prebis_{tree}.gear.json")), "raid": items_of(read(f"warrior/dps/gear_sets/bis_{tree}.gear.json"))}}
    if key == "druid_cat":
        rotation = siml("druid/feralcat/apls/adaptive.apl.siml")
        player = {"class": "ClassDruid", "feralCatDruid": {"options": {"assumeBleedActive": True}}, "talentsString": "050021-53200032123012125001-055",
                  "rotation": rotation, "buffs": MIGHT, "distanceFromTarget": 25, "profession1": "Engineering", "profession2": "Enchanting",
                  "consumables": ids(flaskId="FlaskOfNaturalAggression", foodId="SwiftstrikeSteak", conjuredId="DemonicRune", mhImbueId="DenseWeightstone",
                                     extraIds=["JujuMight", "GroundScorpokAssay", "JujuPower", "DragonbreathChili"],
                                     elixirIds=["ElixirOfTheMongoose", "ElixirOfThePhalanx", "GreaterMagebloodElixir", "GiftOfArthas"], resourcePotId="MajorManaPotion")}
        return {"player": player | common, "raidBuffs": {"markOfTheWild": True, "strengthOfEarthTotem": 1, "battleShout": 1, "graceOfAirTotem": 1, "windfuryTotem": True,
                                                          "arcaneIntellect": True}, "partyBuffs": {"manaSpringTotem": 1},
                "debuffs": {"giftOfArthas": True, "exposeArmor": True, "sunderArmor": True, "curseOfRecklessness": True}, "encounter": encounter(),
                "gear": {"raid": items_of(siml("druid/feralcat/gear_sets/cat.gear.siml"))}}
    raise KeyError(key)


def restoration_shaman():
    """WoWSims keeps only talents, consumables and a rotation for the healing shaman"""
    data = siml("shaman/elemental/defaults.siml")
    player = data["player"]
    for name in ("elementalShaman", "cooldowns"):
        player.pop(name, None)
    player |= {"restorationShaman": {"options": {"classOptions": {}}}, "talentsString": "--5533523315513151", "buffs": PALLY,
               "rotation": read("shaman/restoration/rotations/chain_heal.apl.json"),
               "consumables": ids(flaskId="FlaskOfDistilledWisdom", foodId="SagesTea", mhImbueId="LesserManaOil", resourcePotId="MajorManaPotion",
                                  conjuredId="DemonicRune", elixirIds=["GreaterClericsElixir", "ElixirOfTheOwl", "GreaterMagebloodElixir", "ElixirOfThePhalanx"])}
    data |= {"raidBuffs": {k: v for k, v in CASTER_BUFFS.items() if k != "moonkinAura"}, "partyBuffs": {"manaSpringTotem": 1}, "debuffs": {}}
    data["gear"] = {"pre": items_of(siml("shaman/elemental/gear_sets/pre_raid.gear.siml"))}
    return data


def load(key):
    spec = SPECS[key]
    if not CONSUMABLES:
        for line in (DATA / "consumables.ts").read_text(encoding="utf-8").splitlines():
            found = re.match(r"export const (\w+) = \{ id: (\d+)", line)
            if found:
                CONSUMABLES[found.group(1)] = int(found.group(2))
    if spec["from"] == "siml":
        data = siml(spec["base"])
        if spec.get("build"):
            data["player"] = data.get("player", {}) | siml(spec["build"])["player"]
        if spec.get("apl"):
            data["player"]["rotation"] = siml(spec["apl"])
        gear = {phase: items_of(siml(path)) for phase, path in spec["gear"].items()}
        gear.setdefault("raid", items_of(data))
        data["gear"] = gear
    elif spec["from"] == "ts":
        data = from_ts(key)
    elif spec["from"] == "build":
        data = read(f"warlock/dps/builds/{spec['build']}.build.json")
        data["encounter"] = encounter()
        data["gear"] = {"raid": items_of(data)}
    else:
        data = restoration_shaman()
    if spec.get("heal"):
        data["encounter"] = encounter(300)
    data["encounter"].pop("areaTypes", None)
    for target in data["encounter"]["targets"]:
        target.pop("mobType", None)
    player = data["player"]
    player.pop("itemSwap", None)
    player["name"] = "Player"
    player["race"] = "RaceTauren"  # no weapon bonus, so it does not decide between weapons
    data["gear"] = {k: v for k, v in data["gear"].items() if v}
    return data

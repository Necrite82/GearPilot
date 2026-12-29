"""Rebuild GearPilot's level-60 Top 3 from a pinned WoWSims Forever item snapshot."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from urllib.request import Request, urlopen

from weights import build as build_weights
from enchants import build as build_enchants


ROOT = Path(__file__).resolve().parents[2]
REPO = "wowsims/forever"
OUTPUT = ROOT / "GearPilotPro/Data/BiSRanks.lua"
WEIGHTS = ROOT / "GearPilotPro/Data/SimWeights.lua"
ENCHANTS = ROOT / "GearPilotPro/Data/Enchants.lua"
RAIDS = {"onyxia's lair", "barrow deeps", "hyjal summit"}
# These rewards spend a raid drop or require it to finish a quest in a capital.
ONYXIA_REWARDS = {15138, 18403, 18404, 18406}
ITEM_TYPES = {
    1: "HEAD", 2: "NECK", 3: "SHOULDER", 4: "CLOAK", 5: "CHEST", 6: "WRIST",
    7: "HAND", 8: "WAIST", 9: "LEGS", 10: "FEET", 11: "FINGER", 12: "TRINKET",
}
WEAPONS = {1: (0, 1), 2: (15, 15), 3: (13, 13), 4: (4, 5), 6: (6, 6), 8: (10, 10), 9: (7, 8)}
HANDS = {1: "WEAPONMAINHAND", 2: "WEAPON", 3: "WEAPONOFFHAND", 4: "2HWEAPON"}
RANGED = {1: 2, 2: 18, 3: 3, 4: 16, 5: 19}
CLASSES = {1: "WARRIOR", 2: "PALADIN", 3: "HUNTER", 4: "ROGUE", 5: "PRIEST",
           7: "SHAMAN", 8: "MAGE", 9: "WARLOCK", 11: "DRUID"}
# Names follow the existing GearPilot stat schema. Rating to percent at the level-60 cap.
STATS = {
    0: ("STR", 1), 1: ("AGI", 1), 2: ("STA", 1), 3: ("INT", 1), 4: ("HEAL", 1),
    5: ("SPELL_DAMAGE", 1), 6: ("SCHOOL_ARCANE", 1), 7: ("SCHOOL_FIRE", 1), 8: ("SCHOOL_FROST", 1),
    9: ("SCHOOL_HOLY", 1), 10: ("SCHOOL_NATURE", 1), 11: ("SCHOOL_SHADOW", 1), 13: ("SPI", 1),
    14: ("AP", 1), 15: ("RAP", 1), 16: ("FERAL_AP", 1), 17: ("HIT", 10), 18: ("CRIT", 14),
    22: ("DEF", 1), 23: ("BLOCK", 5), 24: ("BLOCKVAL", 1), 25: ("DODGE", 12), 26: ("PARRY", 15),
    27: ("ARMOR", 1), 28: ("ARMOR", 1), 31: ("MP5", 1), 38: ("ARMOR", 1),
}


def read_json(url):
    headers = {"User-Agent": "GearPilot bis snapshot generator"}
    # without a token the shared runners hit GitHub's hourly API limit
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if token and url.startswith("https://api.github.com/"):
        headers["Authorization"] = f"Bearer {token}"
    with urlopen(Request(url, headers=headers), timeout=30) as response:
        return json.load(response)


def read_text(url):
    with urlopen(Request(url, headers={"User-Agent": "GearPilot bis snapshot generator"}), timeout=30) as response:
        return response.read().decode("utf-8")


def pre_or_raid(item, faction, zones, raid_zones):
    if item.get("phase") != 1 or item.get("factionRestriction", 0) not in (0, faction):
        return 0
    pre_raid, raid, raid_drop = False, False, False
    for source in item.get("sources", []):
        for kind, details in source.items():
            if details.get("faction", details.get("factionId", 0)) not in (0, faction):
                continue
            zone = details.get("zoneId", 0)
            if zone in raid_zones or details.get("difficulty") == 2:
                raid = raid or zones.get(zone) in RAIDS
                raid_drop = raid_drop or (kind == "drop" and zones.get(zone) in RAIDS)
            elif kind == "drop":
                pre_raid |= zone in zones or details.get("otherName", "").lower() == "world drop"
            elif kind in ("quest", "soldBy", "crafted", "rep", "pvp"):
                pre_raid = True
    if item["id"] in ONYXIA_REWARDS and pre_raid:
        pre_raid, raid = False, True
    return 1 if pre_raid else 3 if raid_drop else 2 if raid else 0


def equipment_type(item):
    kind = item.get("type")
    if kind in ITEM_TYPES:
        armor = 0 if kind in (2, 4, 11, 12) else item.get("armorType", 0)
        return ITEM_TYPES[kind], 4, armor
    if kind == 13:
        weapon, hand = item.get("weaponType"), item.get("handType")
        if weapon == 5:
            return "HOLDABLE", 4, 0
        if weapon == 7:
            return "SHIELD", 4, 6
        if weapon in WEAPONS and hand in HANDS:
            return HANDS[hand], 2, WEAPONS[weapon][int(hand == 4)]
    if kind == 14:
        ranged = item.get("rangedWeaponType")
        if ranged in RANGED:
            return "RANGED", 2, RANGED[ranged]
        if ranged in (6, 7, 8):
            return "RELIC", 4, {6: 8, 7: 7, 8: 9}[ranged]
    return None


def stats_for(item):
    base = item.get("scalingOptions", {}).get("0", {})
    stats = {}
    for index, value in base.get("stats", {}).items():
        if int(index) in STATS:
            stat, rate = STATS[int(index)]
            stats[stat] = stats.get(stat, 0) + value / rate
    # The database lists attack power for melee and ranged. The game names it once, and so do GearPilot's weights.
    if stats.get("AP") and stats.get("RAP"):
        stats["RAP"] -= stats["AP"]
        if stats["RAP"] <= 0:
            del stats["RAP"]
    if stats.get("HEAL") and stats.get("SPELL_DAMAGE") == stats["HEAL"]:
        stats["SP"] = stats.pop("SPELL_DAMAGE")
        del stats["HEAL"]
    dps = base.get("unroundedDps", 0)
    if dps:
        kind = "DPS" if item["type"] == 13 else "WAND" if item.get("rangedWeaponType") == 5 else "RDPS"
        stats[kind] = dps
    return stats


def write_candidates(path, database):
    zones = {zone["id"]: zone["name"].lower().removeprefix("the ") for zone in database["zones"]}  # "The Barrow Deeps"
    raid_zones = {zone for zone, name in zones.items() if name in RAIDS}
    raid_zones.update(source["drop"].get("zoneId", 0) for item in database["items"]
                      for source in item.get("sources", []) if source.get("drop", {}).get("difficulty") == 2)
    raid_zones.discard(0)
    counts = [0, 0, 0]
    with path.open("w", encoding="utf-8") as file:
        file.write("return {\n")
        for item in sorted(database["items"], key=lambda row: row["id"]):
            equip = equipment_type(item)
            if not equip or item.get("reqLvl", 0) > 60 or item.get("randomSuffixOptions"):
                continue
            pools = [pre_or_raid(item, faction, zones, raid_zones) for faction in (1, 2)]
            if not any(pools):
                continue
            stats = stats_for(item)
            if not stats:
                continue
            allowlist = ",".join(f"{CLASSES[c]}=true" for c in item.get("classAllowlist", []) if c in CLASSES)
            if item.get("classAllowlist") and not allowlist:
                continue
            counts[0] += 1 in pools
            counts[1] += any(pool >= 2 for pool in pools)
            counts[2] += 3 in pools
            values = ",".join(f"{key}={value:.8f}" for key, value in sorted(stats.items()))
            slot, class_id, subclass_id = equip
            file.write(f'{{id={item["id"]},equip="INVTYPE_{slot}",classID={class_id},subclassID={subclass_id},'
                       f'allowed={{{allowlist}}},pools={{{pools[0]},{pools[1]}}},stats={{{values}}}}},\n')
        file.write("}\n")
    if counts[0] < 1000:
        raise ValueError(f"Unexpectedly small Pre-Raid pool ({counts[0]}). Check the upstream schema.")
    return counts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision", help="full commit SHA in wowsims/forever")
    parser.add_argument("--lua", default="lua5.1", help="Lua 5.1 executable")
    parser.add_argument("--check", action="store_true", help="verify the committed snapshot")
    args = parser.parse_args()
    if not re.fullmatch(r"[a-f0-9]{40}", args.revision):
        parser.error("Use a full, lowercase Git commit SHA.")
    commit = read_json(f"https://api.github.com/repos/{REPO}/commits/{args.revision}")
    date = commit["commit"]["committer"]["date"][:10]
    database = read_json(f"https://raw.githubusercontent.com/{REPO}/{args.revision}/assets/database/db.json")
    weights = build_weights(args.revision, lambda path: read_text(
        f"https://raw.githubusercontent.com/{REPO}/{args.revision}/{path}"),
        WEIGHTS.read_text(encoding="utf-8") if WEIGHTS.exists() else "").encode("utf-8")
    with TemporaryDirectory() as temporary:
        candidates = Path(temporary) / "items.lua"
        pre, raid, drops = write_candidates(candidates, database)
        sim_weights = Path(temporary) / "SimWeights.lua"
        sim_weights.write_bytes(weights)
        ranked = subprocess.check_output(
            [args.lua, "tools/bis/rank.lua", str(candidates), args.revision, date, str(pre), str(raid), str(drops),
             str(sim_weights)], cwd=ROOT
        ).replace(b"\r\n", b"\n")
    enchants, enchant_count = build_enchants(database, args.revision)
    if args.check:
        if ENCHANTS.read_bytes().replace(b"\r\n", b"\n") != enchants:
            raise SystemExit("Enchant ranking differs. Rebuild and review the changes.")
        if WEIGHTS.read_bytes().replace(b"\r\n", b"\n") != weights:
            raise SystemExit("WoWSims weights differ. Rebuild and review the changes.")
        if OUTPUT.read_bytes().replace(b"\r\n", b"\n") != ranked:
            raise SystemExit("Rank index differs. Rebuild and review the changes.")
    else:
        WEIGHTS.write_bytes(weights)
        OUTPUT.write_bytes(ranked)
        ENCHANTS.write_bytes(enchants)
    print(f"PASS: {date} ({args.revision[:8]}), {pre} Pre-Raid and {raid} Raid candidates ({drops} direct drops), "
          f"{enchant_count} enchants")


if __name__ == "__main__":
    main()

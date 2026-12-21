"""Find the best whole outfit for a talent tree by letting outfits fight in the WoWSims Forever simulator.

    python3 tools/sim/prepare.py <folder>                       simulator, presets and item data
    python3 tools/sim/gear_sim.py <spec key> <pre|raid> --data <folder> --out <folder> [--faction Horde] [--workers 4]

Starts from the simulator's own preset and from a guess by stat weights it measures itself, then swaps one place at a
time until nothing gets better, and finally measures what every place loses with the next best items. Items that need a
profession (to wear, or bound to their maker) never enter the outfit, they are only measured beside it.
"""
import argparse
import copy
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import specs
from specs import SPECS, CLASS_RULES, load

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bis"))
import update  # noqa: E402

SLOTS = ["head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
         "ring1", "ring2", "trinket1", "trinket2", "main", "off", "ranged"]
EQUIP = {"HEAD": "head", "NECK": "neck", "SHOULDER": "shoulder", "CLOAK": "back", "CHEST": "chest", "WRIST": "wrist",
         "HAND": "hands", "WAIST": "waist", "LEGS": "legs", "FEET": "feet", "FINGER": "ring", "TRINKET": "trinket",
         "WEAPONMAINHAND": "main", "WEAPON": "one", "WEAPONOFFHAND": "offweapon", "2HWEAPON": "two", "SHIELD": "shield",
         "HOLDABLE": "holdable", "RELIC": "ranged", "RANGED": "ranged"}
RANKED = re.compile(r"High Warlord|Grand Marshal|Warlord's|Marshal's|General's|Legionnaire|Blood Guard|Champion's|Centurion|Stone Guard|"
                    r"Knight-|Lieutenant|Commander's|Field Marshal|Premier ")
STATS = {"STR": (0, 40), "AGI": (1, 40), "INT": (3, 40), "HEAL": (4, 60), "SPD": (5, 40), "ARC": (6, 40), "FIRE": (7, 40), "FROST": (8, 40),
         "HOLY": (9, 40), "NAT": (10, 40), "SHAD": (11, 40), "PIERCE": (12, 30), "SPI": (13, 40), "AP": (14, 80), "RAP": (15, 80), "FAP": (16, 80),
         "HIT": (17, -40), "CRIT": (18, 42), "HASTE": (19, 40), "ARP": (20, 200), "EXP": (21, 30), "MP5": (31, 15), "PHYS": (37, 5)}

parser = argparse.ArgumentParser()
parser.add_argument("spec")
parser.add_argument("phase")
parser.add_argument("--faction", default="Horde")
parser.add_argument("--data", type=Path, required=True)
parser.add_argument("--out", type=Path, required=True)
parser.add_argument("--workers", type=int, default=os.cpu_count())
parser.add_argument("--check", action="store_true", help="only let the presets fight once")
parser.add_argument("--presets", action="store_true", help="only measure the presets again for a finished result in --out")
parser.add_argument("--start", help="a result file to start from")
args = parser.parse_args()
HERE = specs.DATA = args.data.resolve()
SPEC, PHASE, FACTION = args.spec, args.phase, args.faction
spec = SPECS[SPEC]
RULES = CLASS_RULES[spec["class"]]
SIDE = 1 if FACTION == "Alliance" else 2
CLASS_ID = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 3, "ROGUE": 4, "PRIEST": 5, "SHAMAN": 7, "MAGE": 8, "WARLOCK": 9, "DRUID": 11}[spec["class"]]

db = json.load(open(HERE / "db.json", encoding="utf-8"))
items = {i["id"]: i for i in db["items"]}
GATES = {int(k): v for k, v in json.load(open(HERE / "gates.json")).items()}
# "The Barrow Deeps" in the data, "barrow deeps" in GearPilot's list
zones = {z["id"]: re.sub(r"^the ", "", z["name"].lower()) for z in db["zones"]}
raid_zones = {z for z, n in zones.items() if n in update.RAIDS}
raid_zones.update(s["drop"].get("zoneId", 0) for i in db["items"] for s in i.get("sources", []) if s.get("drop", {}).get("difficulty") == 2)
raid_zones.discard(0)

settings = load(SPEC)
presets = {k: [(e or {}).get("id", 0) for e in v] + [0] * (17 - len(v)) for k, v in settings["gear"].items()}
enchants = {}
for outfit in settings["gear"].values():
    for index, entry in enumerate(outfit):
        if entry and entry.get("enchant"):
            group = SLOTS[index]
            if index in (14, 15):
                kind = items.get(entry["id"], {}).get("handType") == 4 and "two" or items.get(entry["id"], {}).get("weaponType") == 7 and "shield" or "one"
                group = kind
            enchants.setdefault(group, entry["enchant"])
enchants.setdefault("one", 1900 if spec.get("melee") else 8217)
enchants.setdefault("two", 1900 if spec.get("melee") else 7662)
METRIC = spec.get("metric") or ("hps" if spec.get("heal") else "dps")
if spec.get("tank"):
    STATS = STATS | {"STA": (2, 40), "DEF": (22, 30), "BV": (24, 30), "DODGE": (25, 30), "PARRY": (26, 30), "ARMOR": (27, 400)}

cache = {}
tmp = Path(tempfile.mkdtemp(prefix="sim_", dir=HERE))
env = dict(os.environ, GOMAXPROCS="1")


def sim(outfit, iterations, bonus=None):
    key = (tuple(outfit), iterations, bonus)
    if key in cache:
        return cache[key]
    player = copy.copy(settings["player"])
    gear = []
    for index, item in enumerate(outfit):
        entry = {"id": item} if item else {}
        if item:
            group = SLOTS[index]
            if index in (14, 15):
                group = "two" if items[item].get("handType") == 4 else "shield" if items[item].get("weaponType") == 7 else "one" if items[item].get("weaponType") != 5 else ""
            if enchants.get(group):
                entry["enchant"] = enchants[group]
        gear.append(entry)
    player["equipment"] = {"items": gear}
    if bonus:
        stats = [0] * 40
        stats[bonus[0]] = bonus[1]
        player["bonusStats"] = {"stats": stats}
    request = {"raid": {"parties": [{"players": [player], "buffs": settings.get("partyBuffs", {})}] + [{}] * 4,
                        "buffs": settings.get("raidBuffs", {}), "debuffs": settings.get("debuffs", {}), "targetDummies": 9 if spec.get("heal") else 0},
               "encounter": settings["encounter"], "simOptions": {"iterations": iterations, "randomSeed": "4711"}, "type": "SimTypeIndividual"}
    if spec.get("tank"):
        request["raid"]["tanks"] = [{"type": "Player", "index": 0}]
    if settings.get("healingSettings"):
        request["raid"]["healingSettings"] = settings["healingSettings"]
    name = tmp / f"{abs(hash(key))}.json"
    name.write_text(json.dumps(request))
    done = subprocess.run([str(specs.binary()), "sim", "--infile", str(name)], capture_output=True, env=env,
                          creationflags=getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0))
    name.unlink(missing_ok=True)
    try:
        data = json.loads(done.stdout)
        value = score(data) if not data.get("error") else -1
        if data.get("error"):
            print("SIM ERROR", str(data["error"])[:300], flush=True)
    except (ValueError, KeyError):
        print("ERR", done.stdout[:200], done.stderr[:300], flush=True)
        value = -1
    cache[key] = value
    return value


def score(data):
    """bigger is better: damage, healing or threat per second; for TMI, where less is better, 100 / TMI"""
    if METRIC not in ("tmi", "threat"):
        return data["raidMetrics"][METRIC]["avg"]
    value = data["raidMetrics"]["parties"][0]["players"][0][METRIC]["avg"]
    return 100 / max(value, .01) if METRIC == "tmi" else value


def points(item, weights, hit=1.0):
    base = item.get("scalingOptions", {}).get("0", {})
    kind = item.get("type")
    total = base.get("unroundedDps", 0) * (weights["dps"] if kind == 13 else weights["rdps"] if kind == 14 else 0)
    for index, value in base.get("stats", {}).items():
        index = int(index)
        weight = weights.get(index, 0)
        total += value * (weight * hit if index in (17, 21) else weight)
    return total


def candidates(weights):
    groups = {}
    known = {i for outfit in presets.values() for i in outfit}
    for item in db["items"]:
        equip = update.equipment_type(item)
        if not equip or item.get("reqLvl", 0) > 60 or item.get("randomSuffixOptions") or item.get("requiredProfession"):
            continue
        if item.get("classAllowlist") and CLASS_ID not in item["classAllowlist"] or RANKED.search(item["name"]):
            continue
        pool = update.pre_or_raid(item, SIDE, zones, raid_zones)
        if not pool and not item.get("sources") and item["id"] in known:
            pool = 2  # WoWSims puts it into its raid sets, only the boss is missing in the data
        if not pool or PHASE == "pre" and (pool != 1 or item["name"].startswith("Onyxia Scale")):
            continue
        sides = [d.get("faction", d.get("factionId", 0)) for s in item.get("sources", []) for k, d in s.items() if k != "pvp"]
        if sides and all(side not in (0, SIDE) for side in sides):
            continue
        if item.get("quality", 0) >= 4 and item.get("sources") and all("drop" in s and s["drop"].get("otherName") == "World Drop" for s in item.get("sources", [])):
            continue
        slot, kind, sub = equip
        if slot not in EQUIP:
            continue
        if slot == "SHIELD":
            if not RULES.get("shield"):
                continue
        elif slot == "RELIC":
            if sub != RULES.get("relic"):
                continue
        elif kind == 4 and slot != "HOLDABLE" and sub > RULES["armor"]:
            continue
        elif kind == 2 and sub not in RULES["weapons"]:
            continue
        if SPEC.startswith("hunter") and slot == "RANGED" and sub not in (2, 3, 18):
            continue
        groups.setdefault(EQUIP[slot], {})
        old = groups[EQUIP[slot]].get(item["name"])
        if not old or item["scalingOptions"]["0"].get("ilvl", 0) > old["scalingOptions"]["0"].get("ilvl", 0):
            groups[EQUIP[slot]][item["name"]] = item
    picked = {}
    for group, named in groups.items():
        list_, keep = list(named.values()), set()
        for hit in (1, .1):
            keep.update(i["id"] for i in sorted(list_, key=lambda i: -points(i, weights, hit))[:9])
        top = max(points(i, weights, .5) for i in list_) or 1
        for i in list_:
            ilvl = i.get("scalingOptions", {}).get("0", {}).get("ilvl", 0)
            special = i.get("itemEffects") or i.get("effectStats")
            share = points(i, weights, .5) / top
            if special and ilvl >= 55 and (group in ("trinket",) or group == "ranged" and RULES.get("relic") or share > .6):
                keep.add(i["id"])
            if i.get("setName") and ilvl >= 60 and share > .5:
                keep.add(i["id"])
        for outfit in presets.values():
            keep.update(i for i in outfit if any(i == j["id"] for j in list_))
        picked[group] = sorted(keep)
    return picked


def options(pick, index, config):
    name = SLOTS[index]
    if name in ("ring1", "ring2"):
        return pick.get("ring", [])
    if name in ("trinket1", "trinket2"):
        return pick.get("trinket", [])
    if name == "main":
        return pick.get("two", []) if config == "two" else pick.get("one", []) + pick.get("main", [])
    if name == "off":
        if config == "two":
            return []
        if config == "dual":
            return pick.get("one", []) + pick.get("offweapon", [])
        return pick.get("shield", []) + pick.get("holdable", [])
    return pick.get(name, [])


def legal(outfit):
    for a, b in ((10, 11), (12, 13)):
        if outfit[a] and outfit[a] == outfit[b]:
            return False
    if outfit[14] and outfit[14] == outfit[15] and items[outfit[14]].get("unique"):
        return False
    limits = {}
    for item in outfit:
        if item and items[item].get("limitCategory"):
            key = items[item]["limitCategory"]
            limits[key] = limits.get(key, 0) + 1
            if limits[key] > items[item].get("limitQuantity", 1):
                return False
    return True


def fits(outfit, config):
    two = outfit[14] and items.get(outfit[14], {}).get("handType") == 4
    if config == "two":
        return bool(two)
    if two or not outfit[14]:
        return False
    shield = outfit[15] and items.get(outfit[15], {}).get("weaponType") in (5, 7)
    return bool(outfit[15]) and (bool(shield) == (config == "one"))


def climb(pool, pick, start, config, rounds=4):
    outfit, narrowed = list(start), {}
    best = sim(outfit, 1000)
    for turn in range(rounds):
        changed = False
        for index in range(17):
            choice = narrowed.get(index) or options(pick, index, config)
            tries = []
            for item in choice:
                new = outfit[:index] + [item] + outfit[index + 1:]
                if item != outfit[index] and legal(new):
                    tries.append(new)
            if not tries:
                continue
            ranked = sorted(zip(pool.map(lambda o: sim(o, 1000), tries), tries), reverse=True)
            if turn == 0:
                narrowed[index] = [o[index] for _, o in ranked[:6]] + [outfit[index]]
            close = [o for s, o in ranked[:3] if s > best * .998]
            if close:
                exact = list(pool.map(lambda o: sim(o, 6000), close + [outfit]))
                top = max(range(len(close)), key=lambda i: exact[i])
                if exact[top] > exact[-1] * 1.0004:
                    outfit, changed = close[top], True
                    best = sim(outfit, 1000)
        if not changed:
            break
    return outfit, sim(outfit, 20000)


def with_sets(pool, pick, outfit, total, config):
    """Try set bonuses a single swap never reaches: two to six pieces at once, the ones that cost least."""
    pieces = {}
    for index in range(17):
        for item in options(pick, index, config):
            if items[item].get("setId") and index < 14:
                pieces.setdefault(items[item]["setId"], {}).setdefault(index, item)
    for _ in range(4):
        swaps = {(index, item) for group in pieces.values() for index, item in group.items() if outfit[index] != item}
        swaps = [(index, item) for index, item in swaps if legal(outfit[:index] + [item] + outfit[index + 1:])]
        costs = dict(zip(swaps, pool.map(lambda s: sim(outfit[:s[0]] + [s[1]] + outfit[s[0] + 1:], 1000), swaps)))
        tries = []
        for group in pieces.values():
            worn = sum(outfit[index] == item for index, item in group.items())
            order = sorted((s for s in costs if group.get(s[0]) == s[1]), key=lambda s: -costs[s])
            new = list(outfit)
            for count, (index, item) in enumerate(order[:8], 1):
                new = new[:index] + [item] + new[index + 1:]
                if worn + count >= 2 and count > 1 and legal(new):
                    tries.append(new)
        ranked = sorted(zip(pool.map(lambda o: sim(o, 2000), tries), range(len(tries))), reverse=True)
        runs = [climb(pool, pick, tries[n], config, 2) for value, n in ranked[:4] if value > total * .975]
        best = max(runs, key=lambda r: r[1], default=(outfit, 0))
        if best[1] <= total * 1.0004:
            break
        outfit, total = best
        print(f"  with {sorted({items[i]['setName'] for i in outfit if i and items[i].get('setName')})}: {total:.1f}", flush=True)
    return outfit, total


def measure(pool, pick, outfit, total, config):
    """what the outfit loses in every place with the next best items"""
    table = {}
    for index in range(17):
        swaps = []
        for item in options(pick, index, config):
            new = outfit[:index] + [item] + outfit[index + 1:]
            if item != outfit[index] and legal(new):
                swaps.append(new)
        if not swaps and not outfit[index]:
            continue
        quick = sorted(zip(pool.map(lambda o: sim(o, 1000), swaps), swaps), reverse=True)
        open_ = [q for q in quick if q[1][index] not in GATES][:5]
        floor = open_[min(2, len(open_) - 1)][0] - total * .001 if open_ else 0
        quick = open_ + [q for q in quick if q[1][index] in GATES and q[0] > floor][:3]
        exact = sorted(zip(pool.map(lambda o: sim(o, 15000), [o for _, o in quick]), [o[index] for _, o in quick]), reverse=True)
        table[SLOTS[index]] = [[outfit[index], 0]] + [[i, round(s - total, 1)] for s, i in exact]
    return table


def compare(result):
    """The simulator's own outfits. PvP rank items are left out of our lists, so the found outfit's item takes their place."""
    own = max((result[config] for config in spec["weapons"]), key=lambda found: found["dps"])["outfit"]
    return {name: sim([own[n] if i and RANKED.search(items[i]["name"]) else i for n, i in enumerate(outfit)], 15000) for name, outfit in presets.items()}


def main():
    started = time.time()
    if args.presets:
        path = args.out / f"{SPEC}_{PHASE}_{FACTION}.json"
        result = json.loads(path.read_text())
        before, result["preset"] = result["preset"], compare(result)
        path.write_text(json.dumps(result))
        print(path.stem, {k: (round(before[k], 1), round(v, 1)) for k, v in result["preset"].items()})
        return 0
    if args.check:
        values = {name: round(sim(outfit, 500), 1) for name, outfit in presets.items()}
        print(SPEC, values)
        # 100 / TMI is small, damage, healing and threat are not
        return 0 if values and min(values.values()) > (1 if METRIC == "tmi" else 100) else 1
    with ThreadPoolExecutor(args.workers) as pool:
        base = next(iter([o for k, o in presets.items() if k == PHASE] or presets.values()))
        zero = sim(base, 8000)
        if zero <= 0:
            sys.exit(f"{SPEC}: the preset does not run")
        gains = pool.map(lambda s: sim(base, 8000, s), STATS.values())
        weights = {index: max(0, (value - zero) / amount) for (index, amount), value in zip(STATS.values(), gains)}
        ap = weights[14] or weights[16]
        weights["dps"], weights["rdps"] = 13 * ap if spec.get("melee") else 0, 14 * weights[15] if SPEC.startswith("hunter") else 0
        named = {n: round(weights[i], 2) for n, (i, _) in STATS.items() if weights[i] > .02}
        print(SPEC, PHASE, FACTION, "preset", round(zero, 1), named, flush=True)
        pick = candidates(weights)
        print({k: len(v) for k, v in pick.items()}, flush=True)
        free = {group: [i for i in ids if i not in GATES] for group, ids in pick.items()}

        def greedy(config):
            outfit = [0] * 17
            for index in range(17):
                for item in sorted(options(free, index, config), key=lambda i: -points(items[i], weights, .4)):
                    new = outfit[:index] + [item] + outfit[index + 1:]
                    if legal(new):
                        outfit = new
                        break
            return outfit

        result = {}
        for config in spec["weapons"]:
            starts = [greedy(config)]
            allowed = {i for ids in free.values() for i in ids}
            known = list(presets.values())
            if args.start:
                old = json.load(open(args.start))
                known += [old[config]["outfit"]] if config in old else []
            for outfit in known:
                own = starts[0]
                mixed = [i if i in allowed or not i else own[n] for n, i in enumerate(outfit)]
                if not fits(mixed, config):
                    mixed[14:16] = own[14:16]
                if legal(mixed):
                    starts.append(mixed)
            # the two best starts are worth the climb
            starts = [o for _, o in sorted(((sim(o, 4000), o) for o in starts), reverse=True)][:2]
            runs = [climb(pool, free, start, config) for start in starts]
            outfit, total = max(runs, key=lambda r: r[1])
            print(config, [round(r[1], 1) for r in runs], f"{time.time() - started:.0f} s", flush=True)
            outfit, total = with_sets(pool, free, outfit, total, config)
            # A swap that only pays off in the finished outfit, a set bonus for example: take it and go on from there.
            for _ in range(3):
                table = measure(pool, pick, outfit, total, config)
                better = [(rows[1][1], index, rows[1][0]) for index, rows in
                          ((SLOTS.index(slot), [r for r in rows if r[0] not in GATES or r is rows[0]]) for slot, rows in table.items()) if len(rows) > 1]
                gain, index, item = max(better)
                if gain <= total * .0008:
                    break
                outfit, total = climb(pool, free, outfit[:index] + [item] + outfit[index + 1:], config, 2)
                print(f"  {items[item]['name']} adds {gain}, now {total:.1f}", flush=True)
            else:
                table = measure(pool, pick, outfit, total, config)
            result[config] = {"dps": total, "outfit": outfit, "table": table}
    result["preset"] = compare(result)
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / f"{SPEC}_{PHASE}_{FACTION}.json").write_text(json.dumps(result))
    for config in spec["weapons"]:
        data = result[config]
        print("==", config, round(data["dps"], 1))
        for slot, rows in data["table"].items():
            print(f"  {slot:9}", " | ".join(f"{items[i]['name']}{'*' if i in GATES else ''} ({d:+})" if i else "-" for i, d in rows))
    best = max(result[config]["dps"] for config in spec["weapons"])
    # the simulator's own outfit for this phase must not beat the search: then something is missing in the pool
    if result["preset"].get(PHASE, 0) > best * 1.005:
        print(f"::warning::{SPEC} {PHASE} {FACTION}: the preset is ahead, {result['preset'][PHASE]:.0f} against {best:.0f}")
    print("presets", {k: round(v, 1) for k, v in result["preset"].items()})
    print(f"done in {time.time() - started:.0f} s, {len(cache)} sims", flush=True)


try:
    code = main()
finally:
    shutil.rmtree(tmp, ignore_errors=True)
sys.exit(code)

"""Build GearPilotPro/Data/ItemSets.lua: the level-60 gear sets of WoW Forever and their set bonuses.

Sources:
  wago.tools   ItemSet and ItemSetSpell of the newest Forever client build, with Blizzard's server hotfixes of
               that build laid over the client rows (newest push of a row wins; status 2 removes it).
               The client tables also carry Season of Discovery sets; only these are kept:
               "0"    sets whose pieces mostly drop in Scholomance, Stratholme or Blackrock Spire (Dungeon Set 1)
               "raid" the Forever raid sets (RAID_SETS), bought with the "Corrupted ..." tokens of the raids
  AllTheThings the Forever files (fetch_att.py) give the Dungeon Set 2 rewards per class (the Forever pieces are
               spec versions that are not in ItemSet) and the raid tokens with their raid. Bonus texts are not stored: the addon reads the spell description in
the game, so hotfixed bonuses show as they are on the realm.

Usage: python tools/sets/build_sets.py <att folder> [--out GearPilotPro/Data/ItemSets.lua] [--build 1.60.1.x]
"""
import argparse
import csv
import html
import io
import json
import re
import sys
import time
import urllib.request
from pathlib import Path

UA = 'GearPilot-sets/1.0 (+https://github.com/Necrite82/GearPilot)'
BUILDS = 'https://wago.tools/api/builds'
DB2 = 'https://wago.tools/db2/{table}/csv?build={build}'
HOTFIXES = 'https://wago.tools/hotfixes?product=wowf&search={table}&page={page}'
ROOT = Path(__file__).resolve().parents[2]

DUNGEON_SET_1 = ('scholomance.lua', 'stratholme.lua', 'blackrock spire.lua')
DUNGEON_SET_2 = ('0.5 - dungeon sets.lua',)
FOREVER_RAIDS = {"1.0 - onyxia's lair.lua": "Onyxia's Lair", '1.0 - barrow deeps.lua': 'Barrow Deeps',
                 '1.0 - hyjal summit.lua': 'Hyjal Summit'}
# Forever's raid tier (Manaflare Regalia ... Grovekeeper Ferocity), 6 pieces each, spread over the three raids.
RAID_SETS = range(2098, 2116)
CLASSES = ('DRUID', 'HUNTER', 'MAGE', 'PALADIN', 'PRIEST', 'ROGUE', 'SHAMAN', 'WARLOCK', 'WARRIOR')
TOKEN = re.compile(r'\bi\((\d+)[^\n]*--\s*Corrupted (\w+) of the (Harbinger|Sentinel|Warden)')


def get(url, tries=4):
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': UA}), timeout=120) as r:
                return r.read()
        except Exception as err:
            if attempt == tries - 1:
                raise
            print(f'  retry {attempt + 1} for {url}: {err}', file=sys.stderr)
            time.sleep(5 * (attempt + 1))


def newest_build():
    builds = json.loads(get(BUILDS))
    return builds['wowf'][0]['version']


def flatten(values):
    out = []
    for value in values:
        out.extend(flatten(value) if isinstance(value, list) else [value])
    return out


def hotfixes(table, build):
    """Newest hotfix of every row of the table for this build, from wago.tools' hotfix list (newest first)."""
    target = int(build.rsplit('.', 1)[1])
    latest, older, page = {}, 0, 1
    while older < 3:
        text = get(HOTFIXES.format(table=table, page=page)).decode('utf-8')
        match = re.search(r'data-page="([^"]*)"', text)
        if not match:
            raise SystemExit(f'wago.tools sent no hotfix list for {table}, page {page}')
        listing = json.loads(html.unescape(match.group(1)))['props']['hotfixes']
        rows = [r for r in listing['data'] if r['table_name'] == table]
        older = older + 1 if rows and all(r['build'] < target for r in rows) else 0
        for r in rows:
            known = latest.get(r['record_id'])
            if r['build'] == target and (not known or r['push_id'] > known['push']):
                latest[r['record_id']] = {'push': r['push_id'], 'status': r['status'], 'data': r['data']}
        if page >= listing['last_page']:
            break
        page += 1
        time.sleep(0.3)
    return latest


def table(name, build):
    rows = list(csv.DictReader(io.StringIO(get(DB2.format(table=name, build=build)).decode('utf-8'))))
    if not rows:
        raise SystemExit(f'wago.tools has no rows for {name} in {build}')
    columns = list(rows[0].keys())
    index = {r['ID']: i for i, r in enumerate(rows)}
    removed, applied = set(), 0
    for record, fix in hotfixes(name, build).items():
        key = str(record)
        if fix['status'] == 2:
            removed.add(key)
        elif fix['status'] == 1 and fix['data'] is not None:
            values = flatten(fix['data'])
            row = {c: '' if v is None else str(v) for c, v in zip(columns, values)}
            if len(values) != len(columns) or row['ID'] != key:
                raise SystemExit(f'{name} hotfix {key} does not fit the table columns')
            if key in index:
                rows[index[key]] = row
            else:
                index[key] = len(rows)
                rows.append(row)
            applied += 1
    print(f'  {name}: {len(rows)} rows, {applied} hotfixed, {len(removed)} removed')
    return [r for r in rows if r['ID'] not in removed]


def att_items(folder, files):
    items = set()
    for name in files:
        path = folder / 'dungeons & raids' / name
        if not path.exists():
            raise SystemExit(f'AllTheThings file missing: {path}')
        items.update(int(i) for i in re.findall(r'\bi\((\d+)', path.read_text(encoding='utf-8')))
    return items


def dungeon_set_2(folder):
    """Dungeon Set 2 rewards per class: the cl(CLASS, ...) blocks of ATT's 0.5 file."""
    text = (folder / 'dungeons & raids' / DUNGEON_SET_2[0]).read_text(encoding='utf-8')
    marks = sorted((m.start(), m.group(1)) for m in re.finditer(r'\bcl\((%s)\b' % '|'.join(CLASSES), text))
    if len(marks) != len(CLASSES):
        raise SystemExit(f'Dungeon Set 2 file changed: {len(marks)} class blocks')
    out = {}
    for n, (start, cls) in enumerate(marks):
        end = marks[n + 1][0] if n + 1 < len(marks) else len(text)
        out[cls] = sorted(set(int(i) for i in re.findall(r'\bi\((\d+)', text[start:end])))
    return out


def raid_tokens(folder):
    tokens = []
    for name, raid in FOREVER_RAIDS.items():
        for item, slot, group in TOKEN.findall((folder / 'dungeons & raids' / name).read_text(encoding='utf-8')):
            tokens.append((int(item), raid, slot.lower(), group.lower()))
    return sorted(set(tokens))


def lua_string(text):
    return '"' + text.replace('\\', '\\\\').replace('"', '\\"') + '"'


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('att', type=Path, help='folder written by tools/dungeons/fetch_att.py')
    ap.add_argument('--out', type=Path, default=ROOT / 'GearPilotPro/Data/ItemSets.lua')
    ap.add_argument('--build', help='client build (default: newest WoW Forever build on wago.tools)')
    args = ap.parse_args()
    build = args.build or newest_build()
    print(f'WoW Forever {build}')
    tiers = {'0': att_items(args.att, DUNGEON_SET_1)}
    set2 = dungeon_set_2(args.att)
    tokens = raid_tokens(args.att)
    sets = table('ItemSet', build)
    spells = table('ItemSetSpell', build)
    bonuses = {}
    for s in spells:
        bonuses.setdefault(int(s['ItemSetID']), []).append((int(s['Threshold']), int(s['SpellID']), int(s['ChrSpecID'])))
    kept = []
    for s in sets:
        items = [int(s[f'ItemID_{i}']) for i in range(17) if int(s.get(f'ItemID_{i}') or 0) > 0]
        if not items:
            continue
        tier = None
        if int(s['ID']) in RAID_SETS:
            tier = 'raid'
        elif sum(1 for i in items if i in tiers['0']) * 2 >= len(items):
            tier = '0'
        if tier:
            kept.append((int(s['ID']), s['Name_lang'], tier, items, sorted(bonuses.get(int(s['ID']), []))))
    kept.sort()
    lines = [
        '-- GearPilot gear sets: level-60 sets of WoW Forever with their bonuses. GENERATED by tools/sets/build_sets.py',
        '-- from the client tables ItemSet and ItemSetSpell on wago.tools (with the server hotfixes of the build) and',
        "-- AllTheThings' Forever files (MIT) for the tier. Bonus texts come from the game. Do not edit.",
        'local _, GP = ...',
        'GP.ItemSetData = {',
        f'  build = "{build}",',
        '  sets = {',
    ]
    for set_id, name, tier, items, spell_rows in kept:
        bonus = ', '.join('{ %d, %d%s }' % (t, sp, f', {spec}' if spec else '') for t, sp, spec in spell_rows)
        lines.append('    [%d] = { name = %s, tier = "%s", items = { %s }, bonuses = { %s } },' % (
            set_id, lua_string(name), tier, ', '.join(map(str, items)), bonus))
    lines.append('  },')
    lines.append('  -- Dungeon Set 2 (Tier 0.5) rewards per class, all spec versions.')
    lines.append('  dungeonSet2 = {')
    for cls in CLASSES:
        lines.append('    %s = { %s },' % (cls, ', '.join(map(str, set2[cls]))))
    lines.append('  },')
    lines.append('  -- Raid tokens: item = { raid, slot, group }. The classes of a group come from the token tooltip.')
    lines.append('  tokens = {')
    for item, raid, slot, group in tokens:
        lines.append('    [%d] = { %s, "%s", "%s" },' % (item, lua_string(raid), slot, group))
    lines += ['  },', '}', '']
    args.out.write_text('\n'.join(lines), encoding='utf-8', newline='\n')
    counts = {t: sum(1 for k in kept if k[2] == t) for t in ('0', 'raid')}
    if counts['raid'] != len(RAID_SETS):
        raise SystemExit(f'expected {len(RAID_SETS)} raid sets, found {counts["raid"]}')
    print(f'ItemSets.lua: {len(kept)} sets (Tier 0: {counts["0"]}, raids: {counts["raid"]}), '
          f'Tier 0.5: {sum(len(v) for v in set2.values())} items, {len(tokens)} raid tokens')


if __name__ == '__main__':
    main()

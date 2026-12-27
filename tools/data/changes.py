"""Compare GearPilot's generated data with the last commit, and prepare a data release.

  python tools/data/changes.py summary          what changed (Markdown on stdout); exit 3 when nothing did
  python tools/data/changes.py plausible        exit 0 when the change may be merged without a review
  python tools/data/changes.py release          bump the patch version when the current one is published,
                                                write docs/RELEASE_<version>.md from the summary

Only real data counts as a change: a new source revision or build line with the same contents is none.
"""
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'GearPilotPro/Data'
TOC = ROOT / 'GearPilotPro/GearPilotPro.toc'
# file: (label, lines that only name the source and are no change by themselves)
FILES = {
    'Dungeons.lua': ('Dungeons and raids (AllTheThings)', 'source = '),
    'ItemSets.lua': ('Gear sets and bonuses (client tables)', 'build = '),
    'BiSRanks.lua': ('BiS ranks (WoWSims Forever)', 'revision = '),
    'SimRanks.lua': ('Simulated outfits (WoWSims Forever)', 'version = '),
    'SimWeights.lua': ('Stat weights (WoWSims Forever)', 'revision = '),
    'Enchants.lua': ('Enchants and armor kits (WoWSims Forever)', 'revision = '),
    'QuestVendors.lua': ('Quest item vendors (ForeverDB)', 'source = '),
    'MapOverlays.lua': ('Map pieces (client tables)', 'source = '),
}
# A data release may lose at most this share of items, bosses or sets; more waits for a review.
MAX_LOSS = 0.10


def git(*args):
    return subprocess.run(['git', *args], cwd=ROOT, capture_output=True, text=True, encoding='utf-8').stdout


def old_text(name):
    return git('show', f'HEAD:GearPilotPro/Data/{name}')


def changed(name):
    label, ignore = FILES[name]
    diff = git('diff', '-U0', '--', f'GearPilotPro/Data/{name}')
    lines = [l for l in diff.splitlines() if l[:1] in '+-' and not l.startswith(('+++', '---')) and ignore not in l]
    return bool(lines)


def instances(text):
    return set(re.findall(r'^    \{ id = \d+, name = "([^"]+)"', text, re.M))


def counts(name, text):
    if name == 'Dungeons.lua':
        raids = re.findall(r'name = "([^"]+)", level = \d+, raid = true', text)
        return {'instances': len(re.findall(r'^    \{ id = ', text, re.M)),
                'bosses': len(re.findall(r'\{ name = ', text)) - len(re.findall(r'^    \{ id = ', text, re.M)),
                'items': sum(len(m.split(',')) for m in re.findall(r'items = \{ ([^}]*) \}', text)),
                'raids': ', '.join(raids)}

    if name == 'ItemSets.lua':
        return {'sets': len(re.findall(r'^    \[\d+\] = \{ name', text, re.M)),
                'tokens': len(re.findall(r'^    \[\d+\] = \{ "', text, re.M))}
    if name == 'Enchants.lua':
        return {'enchants': len(re.findall(r'^        \[\d+\] = \{ name', text, re.M)),
                'with item': len(re.findall(r', item = [1-9]', text))}
    if name == 'SimRanks.lua':
        return {'trees': len(re.findall(r'^        \["', text, re.M)), 'lists': text.count('style = {'),
                'ranks': len(re.findall(r'\d+,-?[\d.]+', text))}
    if name == 'SimWeights.lua':
        return {'presets': len(re.findall(r'^    \["', text, re.M)), 'weights': len(re.findall(r'= -?(?!0(?:\.0+)?\b)[\d.]+', text))}
    if name == 'BiSRanks.lua':
        m = re.search(r'preRaidItems = (\d+), raidDrops = (\d+)', text)
        return {'items': int(m.group(1)) + int(m.group(2))} if m else {}
    return {'lines': text.count('\n')}


def summary():
    rows = []
    for name, (label, _) in FILES.items():
        path = DATA / name
        if not path.exists() or not changed(name):
            continue
        before, after = counts(name, old_text(name)), counts(name, path.read_text(encoding='utf-8'))
        parts = []
        for key, value in after.items():
            old = before.get(key)
            if isinstance(value, int):
                parts.append(f'{key} {old} → {value}' if old not in (None, value) else f'{key} {value}')
            elif value and value != old:
                parts.append(f'{key}: {value}')
        rows.append((name, label, before, after, '; '.join(parts)))
    return rows


def plausible(rows):
    problems = []
    for name, label, before, after, _ in rows:
        for key in before:
            if key not in after:
                problems.append(f'{label}: {key} can no longer be read')
        for key, value in after.items():
            old = before.get(key)
            if isinstance(value, int) and isinstance(old, int) and old > 0 and value < old * (1 - MAX_LOSS):
                problems.append(f'{label}: {key} {old} → {value}')
        if name == 'Dungeons.lua':
            lost = instances(old_text(name)) - instances((DATA / name).read_text(encoding='utf-8'))
            if lost:
                problems.append(f'{label}: missing now: {", ".join(sorted(lost))}')
    return problems


def released(version):
    headers = {'User-Agent': 'GearPilot-data'}
    token = os.environ.get('GITHUB_TOKEN') or os.environ.get('GH_TOKEN')
    if token:
        headers['Authorization'] = f'Bearer {token}'
    request = urllib.request.Request(f'https://api.github.com/repos/Necrite82/GearPilot/releases/tags/v{version}',
                                     headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=60):
            return True
    except urllib.error.HTTPError as error:
        # only a missing tag means "not released"; a rate limit must not reuse a version
        if error.code == 404:
            return False
        raise


def release(rows):
    text = TOC.read_text(encoding='utf-8')
    version = re.search(r'^## Version: *(\S+)', text, re.M).group(1)
    if released(version):
        major, minor, patch = (int(x) for x in version.split('.'))
        version = f'{major}.{minor}.{patch + 1}'
        TOC.write_text(re.sub(r'^## Version: *\S+', f'## Version: {version}', text, count=1, flags=re.M),
                       encoding='utf-8', newline='')
    path = ROOT / f'docs/RELEASE_{version}.md'
    intro = 'Data update, built automatically from the newest sources:'
    notes = [f'## GearPilot {version}', '']
    # notes written by hand for a version that is not out yet stay on top, an older data section is replaced
    if path.exists():
        kept = path.read_text(encoding='utf-8').split(intro)[0].rstrip().splitlines()
        notes = kept + [''] if kept else notes
    notes += [intro, '']
    notes += [f'- **{label}:** {detail}' if detail else f'- **{label}**' for _, label, _, _, detail in rows]
    path.write_text('\n'.join(notes) + '\n', encoding='utf-8')
    print(version)


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    command = sys.argv[1] if len(sys.argv) > 1 else 'summary'
    rows = summary()
    if command == 'summary':
        if not rows:
            sys.exit(3)
        for _, label, _, _, detail in rows:
            print(f'- {label}: {detail}' if detail else f'- {label}')
    elif command == 'plausible':
        problems = plausible(rows)
        for p in problems:
            print('needs a review: ' + p)
        sys.exit(1 if problems else 0)
    elif command == 'release':
        release(rows)
    else:
        raise SystemExit(__doc__)


if __name__ == '__main__':
    main()

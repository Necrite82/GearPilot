"""Fetch what the gear simulation needs: the WoWSims Forever simulator, its presets and item data, and the game's item table.

    python3 tools/sim/prepare.py <folder> [--version v1.0.106] [--build 1.60.1.71542]

Without --version the newest WoWSims release. The simulator's checksum is verified.
"""
import argparse
import csv
import hashlib
import io
import json
import os
import platform
import sys
import zipfile
from pathlib import Path
from urllib.request import Request, urlopen

REPO = "wowsims/forever"
# WoWSims profession -> skill line of the game
SKILLS = {1: 171, 2: 164, 3: 333, 4: 202, 5: 182, 6: 773, 7: 755, 8: 165, 9: 186, 10: 393, 11: 197}
FISHING = 356


def get(url):
    headers = {"User-Agent": "GearPilot gear simulation"}
    if url.startswith("https://api.github.com/") and os.environ.get("GITHUB_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GITHUB_TOKEN"]
    with urlopen(Request(url, headers=headers), timeout=120) as response:
        return response.read()


def simulator(folder, version):
    windows = platform.system() == "Windows"
    name = f"wowsimcli_{'windows' if windows else 'linux'}_amd64.zip"
    base = f"https://github.com/{REPO}/releases/download/{version}/"
    archive = get(base + name)
    wanted = {parts[1]: parts[0] for parts in (line.split() for line in get(base + "checksums.txt").decode().splitlines()) if len(parts) == 2}
    if hashlib.sha256(archive).hexdigest() != wanted.get(name):
        sys.exit(f"{name}: checksum does not match")
    with zipfile.ZipFile(io.BytesIO(archive)) as zipped:
        member = next(n for n in zipped.namelist() if Path(n).name.startswith("wowsimcli"))
        target = folder / ("wowsimcli.exe" if windows else "wowsimcli")
        target.write_bytes(zipped.read(member))
        target.chmod(0o755)


def presets(folder, version):
    raw = f"https://raw.githubusercontent.com/{REPO}/{version}/"
    (folder / "db.json").write_bytes(get(raw + "assets/database/db.json"))
    (folder / "consumables.ts").write_bytes(get(raw + "ui/features/settings/model/consumables_auto_gen.ts"))
    tree = json.loads(get(f"https://api.github.com/repos/{REPO}/git/trees/{version}?recursive=1"))["tree"]
    for entry in tree:
        path = entry["path"]
        if entry["type"] == "blob" and path.startswith("ui/specs/") and path.endswith((".siml", ".json", "presets.ts")):
            target = folder / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(get(raw + path))


def gates(folder, build):
    """Items for a profession only: needed to wear them, or bound to the one who makes them."""
    database = json.loads((folder / "db.json").read_text(encoding="utf-8"))
    items = database["items"]
    table = get(f"https://wago.tools/db2/ItemSparse/csv?build={build}").decode("utf-8")
    game = {int(row["ID"]): row for row in csv.DictReader(io.StringIO(table))}
    out = {}
    for item in items:
        row, sources = game.get(item["id"]), item.get("sources", [])
        skill = int(row["RequiredSkill"]) if row else 0
        bound = int(row["Bonding"]) if row else item.get("bindType", 0)
        crafted = bool(sources) and all("crafted" in source for source in sources)
        if skill and skill != FISHING:
            out[item["id"]] = ["wear", skill, int(row["RequiredSkillRank"])]
        elif crafted and bound == 1:
            out[item["id"]] = ["craft", SKILLS[sources[0]["crafted"]["profession"]], 0]
        elif crafted and not row and sources[0]["crafted"]["profession"] == 4:
            out[item["id"]] = ["wear", SKILLS[4], 0]  # engineering, and the table does not know the item: better not for everybody
    # dynamite, sapper charges and the like: only for those who have the skill
    for item in database.get("consumables", []):
        if SKILLS.get(item.get("requiredProfession")):
            out[item["id"]] = ["wear", SKILLS[item["requiredProfession"]], item.get("reqProfRank", 0)]
    if len(out) < 100:
        sys.exit(f"only {len(out)} profession items, the item table looks wrong")
    (folder / "gates.json").write_text(json.dumps(out))


def newest_build():
    builds = json.loads(get("https://wago.tools/api/builds"))["wowf"]
    return builds[0]["version"]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--version")
    parser.add_argument("--build")
    args = parser.parse_args()
    folder = args.folder.resolve()
    folder.mkdir(parents=True, exist_ok=True)
    version = args.version or json.loads(get(f"https://api.github.com/repos/{REPO}/releases/latest"))["tag_name"]
    build = args.build or newest_build()
    simulator(folder, version)
    presets(folder, version)
    gates(folder, build)
    (folder / "version.txt").write_text(version + "\n")
    print(f"WoWSims {version}, item table {build}")


if __name__ == "__main__":
    main()

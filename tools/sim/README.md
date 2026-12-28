# Gear simulation

Stat weights alone rank items badly: hit counts beyond its cap, set bonuses and item effects count nothing. `gear_sim.py` lets whole outfits fight in the [WoWSims Forever](https://github.com/wowsims/forever) simulator (MIT) instead.

- `prepare.py` downloads the simulator (checksum verified), its presets and item data, and the game's item table for the items only a profession can wear or make.
- `specs.py` describes the talent trees: talents, rotation, buffs and consumables of WoWSims' own presets. Tanks, Holy Paladin, Holy and Discipline Priest and Restoration Druid are missing, the simulator has no preset for them that measures the right thing.
- `gear_sim.py` measures the stat weights of a tree, picks the candidates per slot, swaps one slot at a time until nothing gets better and then measures what each slot loses with the next best items. Profession items are only measured beside the outfit. Rare epic world drops and bonuses for certain places or enemies are left out, and so are the items that only PvP brings (`pvp.py`) unless it runs with `--pvp`: every list exists both ways.
- `summary.py` compares every list with the preset. A preset that is ahead means that something is missing in the item pool.

- `build_ranks.py` turns the results into `GearPilotPro/Data/SimRanks.lua`. It refuses when a list is missing or behind the preset.
- `build_site.py` writes `docs/site/data.json` for the list website, published from `docs/site` by `pages.yml`. `names_de.py` refreshes the German names in `names_de.json` from ForeverDB_Locales.
- `gear_sim.py --presets` measures the WoWSims outfits again for a finished list. Items the list leaves out are swapped for ours.
- `by_hand/` holds the lists a job on GitHub is too short for (`"slow"` in `specs.py`), calculated on a PC. The build scripts take them when the results have none.
- `build_lists.py` writes the same lists as pages to [docs/bis](../../docs/bis/README.md).

The workflow **Gear simulation** runs one job per list, every Monday when WoWSims has a new release, or by hand. It only succeeds when all lists pass. The daily data update then takes the lists of the newest successful run on main and releases them with the other data.

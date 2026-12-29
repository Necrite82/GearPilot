# BiS ranks in item tooltips

GearPilot estimates the top three items per slot for level 60, separately for Alliance and Horde. It uses its own base weights for all nine Forever classes and 28 talent profiles, including Feral damage and tank. The main BiS page and the equipped-gear comparison use the selected character profile. The tooltip rank uses the active talent tree with the reference weights.

## Simulated outfits

Twenty damage trees and Restoration Shaman use ranks from simulated fights instead of stat weights. Whole outfits fight in the [WoWSims Forever](https://github.com/wowsims/forever) simulator, so hit caps, set bonuses and item effects count. The [generated lists](../GearPilotPro/Data/SimRanks.lua) hold up to five items per slot for both factions, before raids and with raids, each with what the whole outfit loses in percent. The BiS page for level 60, the tooltip ranks and `GearPilotAPI` use them whatever the scoring is set to.

- Holy Paladin, Holy and Discipline Priest, Restoration Druid and the tanks have no fitting simulation. They keep the estimate by stat weights described below, and the item details say so.
- Profession items appear only for a character who can use them: gear that needs a skill to be worn (most of Engineering) with enough skill, gear bound to its maker with the profession. Other crafted gear can be bought and counts for everybody.
- Every list exists with and without the items that only PvP brings (rank gear, battleground vendors and quests); the BiS page has the switch. Rare epic world drops and bonuses for certain places or enemies are left out.
- How the search works and how the lists are refreshed: [tools/sim](../tools/sim/README.md).

## Scoring

The **Scoring** setting picks the weights for every score: the automatic profile, item tooltips, upgrades, the BiS page and the tooltip ranks.

- **GearPilot** uses its own role weights and adds the bonuses of the talents you learned.
- **WoWSims** uses the stat weights (EP) that [WoWSims Forever](https://github.com/wowsims/forever) measured for each talent tree's preset build. The [weights file](../GearPilotPro/Data/SimWeights.lua) names the preset per tree. Rating weights are converted to GearPilot's per-percent values at level 60 (hit 10, crit 14, dodge 12, parry 15, block 5, spell hit 8). Spell damage and healing power both count for shared spell power. The weights are scaled so that the strongest main stat counts 1. Learned talents do not change them, because the preset build already includes its talents.
- Attack power on items counts for melee and ranged attacks alike. WoWSims measures the two apart, so for hunters GearPilot adds both weights.
- WoWSims has no measured preset for the three Mage and three Warlock trees, Holy and Protection Paladin, Restoration Shaman and Restoration Druid. These ten trees keep GearPilot's weights, and the item details say so.

Below level 60 the automatic profile and the built-in ones grow with the character ([Leveling.lua](../GearPilotPro/Leveling.lua)):

- One percent crit or hit is one percent of your damage, and that damage is small at first. Values in percent are scaled by the damage at a level as a share of the damage at 60 (swings: weapons of that level plus attack power, 31 % at level 20; spells: the damage of the main nukes, 15 %). WoWSims weights, measured with all raid buffs, are halved on top.
- A point of weapon damage per second counts 14 attack power at level 20, like plain swings do, and moves to the measured value at 60.
- Stamina, spirit and, for casters, intellect count a little more until level 50, because you rest less.
- Hit only counts up to 5 % for swings and 3 % for spells, the point where enemies of your level are never missed. At 60 the limits are 8 % and 16 %. With two weapons hit always counts.

WoWSims only simulates level 60, so the leveling part is derived from the game's formulas and not simulated. Your own weights are never changed.

The rank index holds one set of ranks for each scoring.

## Data

The generated [rank index](../GearPilotPro/Data/BiSRanks.lua) contains item IDs, profile and slot keys, ordinal ranks for both scorings and the upstream revision. It uses the item stats and acquisition metadata from [WoWSims Forever](https://github.com/wowsims/forever), with the original [MIT notice](../GearPilotPro/Data/LICENSE-WoWSims.txt). The current snapshot uses [0bc8bf06, 10 December 2026](https://github.com/wowsims/forever/commit/0bc8bf060bb770897c1c3d798e8fada6540f08ec). The source revision identifies the item data because the database does not carry a single client build number. The packaged index contains GearPilot's calculated ranks.

- Pre-Raid uses phase-one items with a documented acquisition route such as a quest, dungeon, vendor, profession, reputation or PvP. Class and faction restrictions come from the source and GearPilot's equipment rules.
- Raid ranks include the Pre-Raid pool and available items from Onyxia's Lair, The Barrow Deeps and Hyjal Summit. Known Onyxia quest rewards and the scale cloak require raid materials even though they are turned in or crafted elsewhere. Raid ranks are marked as a preview and appear when the source has direct boss loot and that loot changes the top three in a slot. [Onyxia loot and quest rewards](https://timesaver.gg/blog/wow-forever-onyxia-raid-guide)
- Rankings compare the base version of an individual item. Random suffixes, effects, full sets, hit caps and individual builds need a separate comparison or simulation. Rings and trinkets share one category each. Two-hand weapons have their own category, separate from main hand and off hand.
- Enchants: the same build writes [Enchants.lua](../GearPilotPro/Data/Enchants.lua) with every phase-one enchant the source knows: enchanting formulas, armor kits, arcanums and librams, Argent Dawn shoulder enchants, scopes, shield spikes and counterweights, each with its stats and where it comes from (vendor, drop, quest, reputation, trainer or crafted). GearPilot ranks them in the game with the weights of the active profile, so every talent tree and both scorings get a best enchant per worn item. Procs such as Crusader count with their uptime (1 − e^(−ppm × duration / 60)), "+x weapon damage" divided by the weapon speed. One enchant effect can serve several slots, so an entry is the effect and its slot together.
- The weapon filter keeps the hunter's ranged slot compatible with Auto Shot. At level 60, healer off-hand recommendations require healing power, shared spell power or mana per five seconds. Legal healing shields stay eligible.

## For other addons

`GearPilotAPI.GetRanks("SHAMAN", "Horde", "Enhancement")` returns `{ [slot] = { pre = { itemIDs }, raid = { itemIDs } } }`, the date of the data and the scoring in use. Slots follow the game's numbers; 11 stands for both rings, 13 for both trinkets and 19 for two-hand weapons. An empty raid list means that raid loot changes nothing in that slot. Class and tree names are those of the rank index.

The scoring is "simulated" for a simulated tree. `GearPilotAPI.GetOutfit("SHAMAN", "Horde", "Enhancement", "raid")` returns such a list with the percentages, `{ [slot] = { { itemID, loss }, ... }, style = { two = 0, one = 3.6 } }`, where `style` is what a way to fight is behind the best one. It returns nil for the other trees. Both leave out profession items the character cannot use, and simulated two-hand weapons are in slot 16.

## Refresh

The **BiS data (WoWSims Forever)** GitHub workflow checks weekly and can also be started manually. When rankings change, it rebuilds and validates the data and proposes a review PR. It leaves the archives in `dist` untouched: a published version keeps its package, and the next release packs the new ranks.

To reproduce the current snapshot locally with Python 3 and Lua 5.1:

```sh
python3 tools/bis/update.py 0bc8bf060bb770897c1c3d798e8fada6540f08ec --check
```

For an update, pass the new full commit SHA without `--check`, run `lua5.1 tests/run.lua` and build the archive of the next version with `python3 tools/build_release.py`. Check the changed loot and the phase definitions in the upstream schema before approving a refresh. The weekly workflow uses the same GitHub Actions pull request permission as the dungeon data workflow.

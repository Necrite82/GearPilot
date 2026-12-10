# BiS ranks in item tooltips

GearPilot estimates the top three items per slot for level 60, separately for Alliance and Horde. It uses its own base weights for all nine Forever classes and 28 talent profiles, including Feral damage and tank. The main BiS page and the equipped-gear comparison use the selected character profile. The tooltip rank uses the active talent tree with the reference weights.

## Data

The generated [rank index](../GearPilotPro/Data/BiSRanks.lua) contains item IDs, profile and slot keys, ordinal ranks and the upstream revision. It uses the item stats and acquisition metadata from [WoWSims Forever](https://github.com/wowsims/forever), with the original [MIT notice](../GearPilotPro/Data/LICENSE-WoWSims.txt). The initial snapshot uses [4cd0478b, 7 December 2026](https://github.com/wowsims/forever/commit/4cd0478bf9bc02784181fc757957ce82217c28ca). The source revision identifies the item data because the database does not carry a single client build number. The packaged index contains GearPilot's calculated ranks.

- Pre-Raid uses phase-one items with a documented acquisition route such as a quest, dungeon, vendor, profession, reputation or PvP. Class and faction restrictions come from the source and GearPilot's equipment rules.
- Raid ranks include the Pre-Raid pool and available items from Onyxia's Lair, Barrow Deeps and Hyjal Summit. Known Onyxia quest rewards and the scale cloak require raid materials even though they are turned in or crafted elsewhere. Raid ranks are marked as a preview and appear when the source has direct boss loot and that loot changes the top three in a slot. The initial snapshot has no direct boss drops from these three raids. [Onyxia loot and quest rewards](https://timesaver.gg/blog/wow-forever-onyxia-raid-guide)
- Rankings compare the base version of an individual item. Random suffixes, effects, full sets, hit caps and individual builds need a separate comparison or simulation. Rings and trinkets share one category each. Two-hand weapons have their own category, separate from main hand and off hand.
- The weapon filter keeps the hunter's ranged slot compatible with Auto Shot. At level 60, healer off-hand recommendations require healing power, shared spell power or mana per five seconds. Legal healing shields stay eligible.

## Refresh

The **BiS data (WoWSims Forever)** GitHub workflow checks weekly and can also be started manually. When rankings change, it rebuilds and validates the data and proposes a review PR. The release workflow is separate.

To reproduce the initial snapshot locally with Python 3 and Lua 5.1:

```sh
python3 tools/bis/update.py 4cd0478bf9bc02784181fc757957ce82217c28ca --check
```

For an update, pass the new full commit SHA without `--check`, run `lua5.1 tests/run.lua` and rebuild the archive with `python3 tools/build_release.py`. Check the changed loot and the phase definitions in the upstream schema before approving a refresh. The weekly workflow uses the same GitHub Actions pull request permission as the dungeon data workflow.

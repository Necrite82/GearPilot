# GearPilot

GearPilot finds equipment upgrades for **World of Warcraft: Forever**: items in your bags, quest rewards and dungeon drops in your level range. The main upgrade list shows what you already carry first and ranks each source group by score. The window uses the same layout as CraftPilot: navigation on the left, list and details on the right. English, German and Spanish.

## Install (development build)

Download `dist/GearPilot-<version>.zip` from the repository, unpack it and copy the `GearPilotPro` folder into `World of Warcraft/_forever_/Interface/AddOns/` and open the window with `/gpp` or `/gearpilotpro`. If an older `GearPilot` folder from a previous development build is there, delete it.

Quest rewards and dungeon drops need the **ForeverDB** addon ([CurseForge](https://www.curseforge.com/wow/addons/forever-db), [GitHub](https://github.com/foreverfraddons/forever-db)). The CurseForge app installs it together with GearPilot; for a manual install copy its `ForeverDB` folder next to `GearPilotPro`. Bag upgrades work without it.

The internal name is `GearPilotPro` (folder, saved settings, window names) so it never collides with the unrelated MoP Classic addon called GearPilot. The name shown in game stays GearPilot.

## Window (3.0)

Upgrades, Questing, Instances and Equipment are tabs at the bottom of the window; the pages below are buttons in the header of their area. Equipment > Equipped is a character sheet (green arrow: an upgrade waits; a click shows the best one and the other options, and the best enchant for the item with where it comes from). Equipment > Enchants lists every slot: what is on it, the best enchant or armor kit for your talent tree (at level 60 measured in the simulated outfit), and whether it is missing. Equipment > Consumables shows the best flask, elixirs, food, weapon stone or oil and potions for your tree at level 60, with a button that opens each one in CraftPilot. From level 48 (Alliance) or 55 (Horde) an **Endgame** tab shows the way from Tier 0 over Tier 0.5 to the raid sets (`GearPilotPro/Data/ItemSets.lua`, pieces and bonuses read in the game), the access quests and the legendary staff; from level 58 the window opens there. Settings > Window layout switches back to the sidebar of GearPilot 2.

## Pages

- **Slot filter** (menu in the filter bar): only one slot, e.g. weapons, chest or rings, on every upgrade list.
- **Best upgrades:** bags, quests and dungeons together, sorted by score gain; vendors, auction house and crafting can be added in the settings. Quest rewards show chain progress, remaining steps and known quest giver areas. Use the button at the top of the chain to see every step, then open the map or set a waypoint to a known quest giver.
- **Quests:** items or **zones** (where questing pays most, with waypoints to every quest giver). Sort by score, distance or zone; dungeon quests are marked and can be hidden or shown alone. The details show the whole quest chain with waypoints (TomTom: an arrow per step; otherwise the game's map waypoint moves on by itself).
- **Dungeons:** items with boss and drop chance, **per dungeon** (every dungeon; the ones in your dungeon range first, the others dimmed) with the expected gain of one run (score gain × drop chance; an unknown chance counts with the boss's loot table share from AllTheThings, marked "estimated", otherwise 10 %), or **to go**, your own list of dungeons. Dungeons have their own level range (settings, shown in the header): a dungeon counts when its level range overlaps it. The dungeon details show every quest of the dungeon with status, chain and your best reward, a waypoint to the entrance, "collect quests" for all open pre-quests, and the loot of every boss (your upgrades bright, wishlist items marked). The to go list keeps your order, prepares all quests in one go (nearest first) and counts your runs.
- **Raids:** weekly targets show bosses with upgrades and wishlist drops, mark reported kills, and compare individual fire-resistance swaps for Onyxia. Craftable upgrades can be saved as CraftPilot projects.
- **Buy & craft:** vendor gear (ForeverDB vendors of your faction, price estimated from the vendor sell price), the auction house (Auctionator prices) and recipes from CraftPilot's catalog; sort by score, price or score per gold, with a maximum price.
- **Auction house:** upgrades from your last Auctionator scan (required level from 10 below your level), with the age of each price, a maximum price (presets or your own gold amount), sorting by score, price or score per gold, and a search button while the auction house is open.
- **Wishlist.** Add items from their detail view or with Ctrl+Alt-click. Known sources have navigation and your wishlist can be shared as text. GearPilot can alert you when your target or dungeon drops a wishlist item, when you receive it, or when your auction scan shows it at a suitable price.
- **BiS plans.** Switch between your two talent groups and compare up to five ranked items per slot for your level range, level 60 pre-raid or level 60 with raids. Expand the slots you want, filter several slots at once, and sort by upgrade or an individual slot's source. Pick a ranked item or enter an item link or ID to set your own target. GearPilot remembers each group's targets and last equipped gear. At level 60 the damage trees, the tanks (survival or threat) and most healers (long or short fights) are ranked by simulated fights with whole outfits (WoWSims Forever), the others by talent weights. **[All lists with item tooltips](https://necrite82.github.io/GearPilot/)** or [as pages](docs/bis/README.md).
- **Bags:** upgrades, or gear that **can go** (not usable for your class or worse than what you wear); items CraftPilot reserves are never listed.
- **Equipped gear:** every slot with its score and the values that count for your profile. **Weapon setup** compares your best two-hand weapon with your best main hand + off hand (a second weapon for dual wielders, shield or held item otherwise), from what you wear and carry or from every source; an off-hand weapon's DPS counts half.
- **Settings:** level range, stat profile (automatic from your talents, six built-in profiles or your own, Pawn / WoWSims import), scoring with GearPilot or WoWSims Forever weights, sources, minimum drop chance and the helpers below.

## Quest route

Select **Track chain** at a quest upgrade, a wishlist or BiS source, a class quest or a dungeon chain to keep it in a small window of its own. It shows the item you are after, your progress, the current step with its objectives and the quests that follow with their status. Click a quest for its waypoint. Drag the window to move it and its corner to resize it (more height shows more quests, the mouse wheel over the corner changes the text size); the small symbols fold it up, lock it, open the map or close it. Shift-click the minimap button or type `/gpp chain` to show or hide it.

The page "Quest route" plans the quests worth most at your level: every quest you can take now (level, pre-quests, faction, race, class; not grey, not done) and those in your log, valued by their experience plus the upgrade value of their best reward (focus: experience, balanced or gear). It recommends the zone whose quests are worth most for the way there (with the nearest flight point of your faction when it is far). Use **Choose zone** to pick a different area. Your choice stays active until you change it or select **Use recommendation**. The planner then builds its route for that area and orders the tasks nearest first: accept, objectives (creatures, objects and the creatures that drop quest items, where ForeverDB knows them), turn in; quests with unknown objectives are turned in last. "Go" sets the waypoint to the next task and keeps the current step while it still applies, and moves on when your quest log confirms progress. Arrival at an objective's location is displayed separately; "Map" shows the whole route. The plan is worked out again after a level up, quest changes and zone changes (`GearPilotPro/QuestRoute.lua`, world coordinates from ForeverDB's spawns).

## Quest experience

Quest details, chain steps and dungeon quests show their experience; chains and dungeons show what is still open (pre-quests included). GearPilot asks the server for the quests it shows (`C_QuestLog.RequestLoadQuestByID`, then the quest's reward experience and money) and keeps the answers in `GearPilotProCache`; without an answer it takes ForeverDB's value and applies the Classic reduction for quests far below your level. `/gpp ep <questID>` tests one quest.

## Map

A map window in GearPilot's look opens with "Map": quest givers of a chain (numbered), all quest givers of a zone, the quests to collect before a dungeon with its entrance, or everything on your to go list. Zoom with the mouse wheel or + and −, drag to move, hover a point for quest and giver, click it for a waypoint. Points in several zones get one tab per zone; a button opens the zone on the game's world map. The map art comes from the game client (C_Map art layers). "Whole map" adds every detail piece of the zone (towns, roads, forests) from `GearPilotPro/Data/MapOverlays.lua`, which `tools/maps/build_overlays.py` builds from the Forever client tables on wago.tools (daily in the workflow `.github/workflows/data.yml`); "Explored only" shows what you have explored, as the world map does.

## Helpers outside the window

- **Item tooltip:** compares the slot score for the active profile and optionally the other talent trees of your class. Each row has a colored arrow and up to two stat differences. A saved secondary build uses its own supported talents. Other builds are marked as estimates. The comparison uses the gear you are currently wearing.
- **Item links:** hover over an item for its tooltip, click it to inspect it, and Shift-click to insert its link into the chat input. This also works for quest rewards, quest objective items and dungeon loot.
- **Quest rewards:** the best reward is marked in the quest window; without an upgrade, the one with the highest vendor price.
- **Need and greed:** a chat line per roll saying whether the item is an upgrade for you.
- **Weapon skills:** a note when a weapon type is not learned yet or its skill is low.
- **Minimap button** (drag it around the minimap; right click opens the settings) and an entry in the game's addon compartment.

The window can be resized with the grip in the bottom right corner; size and position are saved. Quests limited to one race (e.g. humans only) are only shown to that race. Spell school damage (fire, frost, ...) is scored per school, so a Pawn fire scale does not count frost damage. Quest chains: skipped steps (breadcrumbs, optional quests) count as done, grey quests are marked, a filter shows only chains you have started, and quests whose alternative (exclusiveTo) you have done are hidden. A Classic quest and its Forever replacement count as done in either version. Quest chains show every step with the game's quest icons: done, in your quest log, next.

## Scoring

The details show the value differences as bars, as in CraftPilot: their length is the effect on the score.

Each item gets a score from its values and the weights of the chosen profile (melee strength, melee agility, ranged, caster, healer, tank). The game's item stats miss most caster, healer and hunter values on Forever (spell damage and healing, mana per 5 sec., crit and hit chance are "Equip:" lines), so GearPilot also reads the tooltip in English and German. Weapon DPS counts; ranged weapons and wands are scored separately. Proficiencies are strict: mail for hunters and shamans and plate for warriors and paladins only from level 40, judged at the level you can actually wear the item. Two-hand weapons are compared against main and off hand together, quest choice rewards only list the best item of a quest, and class proficiencies (armor, shields, weapons, dual wield) are respected.

Automatic scoring uses presets for every Forever class and talent tree, including a separate Feral tank comparison. It reads committed talent ranks and models unconditional stat multipliers and direct conversions it recognizes, such as Careful Aim. The weights and percentages are estimates of slot value. Ability-specific rotations, temporary effects and set bonuses are outside the calculation. Manual presets and imported weights are still available.

## Data

Item tooltips show **level-60 BiS ranks 1–3** for the active specialization, other builds and other classes on the character's faction. The last group and all tooltip ranks can be switched off separately. The [rank snapshot and refresh workflow](docs/BIS_DATA.md) come from simulated fights with whole outfits in WoWSims Forever. Tanks and most healers are estimated with GearPilot's reference weights or, if you choose, the WoWSims Forever stat weights.

Quest rewards (`rew`, `qrw`), quest details (`quest`, `qx`, `qg`) and drops (`drop`, `npc`, `spw`, `ind`, `dng`) come from ForeverDB, which merges QuestieDB (Forever), VMaNGOS, cMaNGOS, pfQuest, AllTheThings and in-game recordings and is published under GPL-3.0. GearPilot loads it on demand the first time the window opens. Item values come from the game client.

Dungeon bosses and their loot for the new Forever dungeons (The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace, City of Dalaran and others) come from [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (MIT) and are shipped in `GearPilotPro/Data/Dungeons.lua`. They tell GearPilot which boss stands in which dungeon when ForeverDB has no spawn data yet, add boss loot without recorded drops and give dungeon entrances. `tools/dungeons/fetch_att.py` downloads ATT's Forever dungeon files, `tools/dungeons/build.lua` builds the data file; the daily workflow `.github/workflows/data.yml` does both (see "Data updates" below).

## Data updates

`.github/workflows/data.yml` runs every day: it fetches AllTheThings, the client tables on wago.tools (with the server hotfixes of the build), WoWSims Forever and ForeverDB, rebuilds every data file and compares them with `tools/data/changes.py`. A real change becomes the pull request `data/auto`; when the tests pass and no large part went missing (more than 10 % of items, bosses or sets), the workflow merges it and starts the release of the next patch version. A doubtful change stays open for a review. The release workflow refuses to publish data older than AllTheThings.

Gear sets come from `tools/sets/build_sets.py`: Tier 0 by where the pieces drop, the Forever raid sets by their set IDs, the Dungeon Set 2 rewards per class and the raid tokens from AllTheThings.

## Checks

`lua5.1 tests/run.lua` runs the tooltip parser, planner and source checks. `python3 tools/build_release.py` rebuilds the install archive in `dist/`; GitHub Actions checks the Lua syntax, runs the tests and fails when the archive does not match the source.

## Release

1. Set `## Version: x.y.z` in `GearPilotPro/GearPilotPro.toc`, run `python3 tools/build_release.py` and add `docs/RELEASE_x.y.z.md` (changelog).
2. Merge into `main`, then start **Actions → Release → Run workflow**. It runs the checks, creates the tag and GitHub release and uploads the ZIP to CurseForge with ForeverDB as required dependency (`tools/upload_curseforge.py`; needs `## X-Curse-Project-ID` in the TOC and the secret `CF_API_TOKEN`).

The CurseForge project description is `docs/CURSEFORGE_DESCRIPTION.md`.

## License

GPL-3.0. `Data/Dungeons.lua` contains data from AllTheThings, MIT License (`Data/LICENSE-AllTheThings.txt`). The ranks use item data from WoWSims Forever under the MIT License (`Data/LICENSE-WoWSims.txt`).

## GearPilot 3.3.0

### Best gear at level 60

- **New BiS lists for level 60.** The ranks of all damage trees and Restoration Shaman now come from simulated fights: whole outfits fight in WoWSims Forever, so hit caps, set bonuses and item effects count. Before, the lists added up stat weights and recommended far more hit than you need.
- The BiS page shows what your damage or healing loses with the second to fifth choice, in percent. Item tooltips use the same ranks.
- Holy Paladin, Holy and Discipline Priest, Restoration Druid and the tanks are still estimated by stat weights. The item details say which kind of list you see.
- **Professions count.** Gear that only an engineer can wear, or that is bound to its maker, appears only when your character has the profession and enough skill. Crafted gear you can buy stays on the list for everybody.
- Fixed: loot from The Barrow Deeps was missing in the lists with raids.
- Fixed: rogues can use one-handed axes in Forever and druids polearms. GearPilot called them "not usable" and left them out everywhere.
- The lists are recalculated automatically when WoWSims Forever has new data.
- All lists are on GitHub too: [docs/bis](https://github.com/Necrite82/GearPilot/blob/main/docs/bis/README.md).
- For other addons: `GearPilotAPI.GetOutfit` returns the simulated lists with their percentages.

### While leveling

- **Scores follow your level.** The value of a stat now depends on your level. Crit and hit in percent count less on low levels, where one percent of your damage is little, and grow until 60.
- **Weapons count what they are worth.** One point of weapon damage per second equals 14 attack power. It was rated much too low, so a new weapon moves up in your upgrades now.
- **No wasted hit:** hit only counts until you no longer miss, against enemies of your level while leveling and against raid bosses at 60. With two weapons it always counts.
- Stamina, spirit and, for casters, intellect count a little more while leveling.
- **WoWSims scoring** was made for raids at 60 and rated hit far too high while leveling. It follows your level now too.
- Your own weights stay as they are.

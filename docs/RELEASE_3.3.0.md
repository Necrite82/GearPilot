## GearPilot 3.3.0

**Fixed: your talent tree.** GearPilot took the first tree of your class whatever you had learned, an Enhancement shaman was rated as Elemental. The game reports only one specialization per class in Forever. GearPilot now counts your points in each tree, for both talent groups, and tells bears from cats.

### Best gear at level 60

- **New BiS lists for level 60.** The ranks of all damage trees and Restoration Shaman now come from simulated fights: whole outfits fight in WoWSims Forever, so hit caps, set bonuses and item effects count. Before, the lists added up stat weights and recommended far more hit than you need.
- The BiS page shows what your damage or healing loses with the second to fifth choice, in percent. Item tooltips use the same ranks.
- Holy Paladin, Holy and Discipline Priest, Restoration Druid and the tanks are still estimated by stat weights. The item details say which kind of list you see.
- Destruction Warlocks of the Alliance get their simulated list with the next update. Until then they keep the ranks by stat weights.
- **Professions count.** Gear that only an engineer can wear, or that is bound to its maker, appears only when your character has the profession and enough skill. Crafted gear you can buy stays on the list for everybody.
- Fixed: loot from The Barrow Deeps was missing in the lists with raids.
- Fixed: rogues can use one-handed axes in Forever and druids polearms. GearPilot called them "not usable" and left them out everywhere.
- The lists are recalculated automatically when WoWSims Forever has new data.
- All lists are on GitHub too: [docs/bis](https://github.com/Necrite82/GearPilot/blob/main/docs/bis/README.md).
- For other addons: `GearPilotAPI.GetOutfit` returns the simulated lists with their percentages.

### While leveling

- **Scores follow your level.** The value of a stat now depends on your level. Crit and hit in percent count less on low levels, where one percent of your damage is little, and grow until 60.
- **Weapons count what they are worth.** One point of weapon damage per second equals 14 attack power. It was rated much too low, so a new weapon moves up in your upgrades now.
- **No wasted hit:** hit only counts until you no longer miss, against enemies of your level while leveling and against raid bosses at 60. With two weapons in melee it always counts; casters have their own cap, filled by every kind of hit.
- Stamina, spirit and, for casters, intellect count a little more while leveling.
- **WoWSims scoring** was made for raids at 60 and rated hit far too high while leveling. It follows your level now too.
- Your own weights stay as they are.

### Fixed after a full review

- Dungeons from level 57: loot of bosses above level 60, such as Baron Rivendare or General Drakkisath, was missing from the upgrades.
- Shields: the block value was read as block chance and counted far too much.
- Barrow Deeps showed up a second time as a dungeon for everybody.
- Steps of a quest chain with the same title ("Crown of the Earth", "Arugal's Folly") are no longer mixed up, so their rewards and the next step stay visible.
- The BiS page leaves out rewards of quests you have already handed in.
- Vendor prices are right now. They were shown about 20 % too low.
- "Into my route" works for class quests and dungeon quests, and the button takes them out again.
- An active slot or price filter always stays visible, also on the raid page. Go, tracker and map are on the route page without opening the filters.
- Menus close when you change the page, item tooltips stay open while the window refreshes, and the wish price no longer loses what you type.
- Spanish item texts are read: spell damage, healing, hit, crit, attack power and mana regeneration.
- Damage when you block, procs and conditional effects ("against Undead", "your pet's") no longer count as permanent stats. Druids get the attack power of their forms.
- The BiS page knows quest rewards without a required level, which are most of them.
- Gear bound to a profession you do not have is left out everywhere, not only in the simulated lists. Recipes nobody can learn are gone, too.
- Rewards of raids that are not in Forever (Thunderfury, Atiesh, Nefarian's head) are no longer offered. Onyxia's loot is, and the Gordok Tribute has its source.
- The quest route leaves out event quests, letters to quests you have done, and quests for a reputation or profession you do not have.
- "Earlier" and "Later" always move a quest, taking a chain out of your route takes all of it out, and adding a long chain no longer stutters.
- No button of the details is cut off any more.
- Imported Pawn scales with rating values weigh crit and hit correctly.
- A reload or a way back from the graveyard no longer counts as another dungeon run.

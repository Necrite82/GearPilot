# Best gear at level 60

33 talent trees, calculated 2026-12-27 with [WoWSims Forever](https://github.com/wowsims/forever) v1.0.143. GearPilot shows the same lists in the game. The [list website](https://necrite82.github.io/GearPilot/) shows them with Wowhead tooltips, in English and German.

| Talent tree | Before raids, Horde / Alliance | With raids, Horde / Alliance |
|---|---|---|
| [Shaman – Elemental](shaman-elemental.md) | 856 / 856 | 1004 / 1004 |
| [Shaman – Enhancement](shaman-enhancement.md) | 991 / 994 | 1129 / 1129 |
| [Shaman – Restoration](shaman-restoration.md) | 1074 / 1074 | 1292 / 1292 |
| [Hunter – Beast Mastery](hunter-bm.md) | 956 / 964 | 1070 / 1070 |
| [Hunter – Marksmanship](hunter-mm.md) | 935 / 940 | 1045 / 1045 |
| [Hunter – Survival](hunter-sv.md) | 1045 / 1046 | 1081 / 1082 |
| [Paladin – Retribution](paladin-ret.md) | 739 / 741 | 809 / 809 |
| [Priest – Shadow](priest-shadow.md) | 864 / 862 | 981 / 981 |
| [Druid – Balance](druid-balance.md) | 854 / 854 | 1012 / 1012 |
| [Druid – Feral Combat](druid-cat.md) | 954 / 954 | 1092 / 1092 |
| [Mage – Arcane](mage-arcane.md) | 813 / 813 | 925 / 925 |
| [Mage – Fire](mage-fire.md) | 883 / 883 | 1000 / 1000 |
| [Mage – Frost](mage-frost.md) | 807 / 806 | 895 / 895 |
| [Rogue – Assassination](rogue-assassination.md) | 922 / 922 | 1033 / 1033 |
| [Rogue – Combat](rogue-combat.md) | 822 / 822 | 939 / 939 |
| [Rogue – Subtlety](rogue-subtlety.md) | 1009 / 1009 | 1127 / 1127 |
| [Warrior – Arms](warrior-arms.md) | 1067 / 1067 | 1173 / 1173 |
| [Warrior – Fury](warrior-fury.md) | 1047 / 1047 | 1189 / 1189 |
| [Warlock – Affliction](warlock-affliction.md) | 893 / 893 | 1020 / 1020 |
| [Warlock – Demonology](warlock-demonology.md) | 871 / 871 | 1014 / 1014 |
| [Warlock – Destruction](warlock-destruction.md) | 827 / 827 | 959 / 959 |
| [Warrior – Protection (survival)](warrior-prot-survival.md) | 56 / 56 | 101 / 101 |
| [Warrior – Protection (threat)](warrior-prot-threat.md) | 2152 / 2152 | 2439 / 2439 |
| [Paladin – Protection (survival)](paladin-prot-survival.md) | 23 / 23 | 53 / 53 |
| [Paladin – Protection (threat)](paladin-prot-threat.md) | 1741 / 1743 | 1913 / 1913 |
| [Druid – Guardian (survival)](druid-bear-survival.md) | 71 / 71 | 96 / 96 |
| [Druid – Guardian (threat)](druid-bear-threat.md) | 2048 / 2048 | 2615 / 2615 |
| [Priest – Holy (long raid fights)](priest-holy-long.md) | 542 / 542 | 619 / 619 |
| [Priest – Holy (short fights)](priest-holy-short.md) | 904 / 904 | 1055 / 1055 |
| [Priest – Discipline (long raid fights)](priest-disc-long.md) | 413 / 413 | 431 / 431 |
| [Priest – Discipline (short fights)](priest-disc-short.md) | 626 / 626 | 689 / 689 |
| [Paladin – Holy (long raid fights)](paladin-holy-long.md) | 395 / 395 | 482 / 482 |
| [Paladin – Holy (short fights)](paladin-holy-short.md) | 638 / 638 | 769 / 769 |

The numbers are damage per second in the simulator, healing per second for healers, threat per second or 100 / TMI for tanks, with the raid buffs of the WoWSims presets. They compare outfits of one tree, not classes with each other.

## How the lists are made

- **Whole outfits fight**, not single items. Hit caps, set bonuses and item effects count as far as the simulator knows them.
- **Every list is checked:** it must not be behind the outfit the WoWSims authors use themselves.
- **Professions:** items only a profession can wear or make are marked with \* and never part of the best outfit.
- **PvP:** every list exists with and without the items that only PvP brings: rank gear, battleground vendors and quests.
- **Left out:** rare epic world drops and bonuses for certain places or enemies.
- **Tanks** have a list for survival (the fewest damage spikes on WoWSims' raid boss with its healing model, crits and crushing blows included) and one for threat. **Healers** have one for long raid fights, where mana runs short, and one for short fights.
- Holy Paladin and the priest healers use WoWSims' test builds. **Restoration Druid** has no simulation in WoWSims yet and keeps the ranks by stat weights.
- Raid loot is a preview as long as not every boss and drop is known.

The scripts are in [tools/sim](../../tools/sim/README.md). The pages are generated with every new calculation, please do not edit them by hand.

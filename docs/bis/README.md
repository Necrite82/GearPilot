# Best gear at level 60

33 talent trees, calculated 2026-12-21 with [WoWSims Forever](https://github.com/wowsims/forever) v1.0.106. GearPilot shows the same lists in the game. The [list website](https://necrite82.github.io/GearPilot/) shows them with Wowhead tooltips, in English and German.

| Talent tree | Before raids, Horde / Alliance | With raids, Horde / Alliance |
|---|---|---|
| [Shaman – Elemental](shaman-elemental.md) | 860 / 860 | 999 / 999 |
| [Shaman – Enhancement](shaman-enhancement.md) | 1043 / 1045 | 1157 / 1157 |
| [Shaman – Restoration](shaman-restoration.md) | 1084 / 1084 | 1282 / 1282 |
| [Hunter – Beast Mastery](hunter-bm.md) | 968 / 975 | 1070 / 1070 |
| [Hunter – Marksmanship](hunter-mm.md) | 950 / 958 | 1049 / 1049 |
| [Hunter – Survival](hunter-sv.md) | 1062 / 1060 | 1079 / 1079 |
| [Paladin – Retribution](paladin-ret.md) | 789 / 791 | 851 / 851 |
| [Priest – Shadow](priest-shadow.md) | 888 / 886 | 990 / 990 |
| [Druid – Balance](druid-balance.md) | 891 / 891 | 1013 / 1013 |
| [Druid – Feral Combat](druid-cat.md) | 969 / 969 | 1088 / 1088 |
| [Mage – Arcane](mage-arcane.md) | 771 / 771 | 864 / 864 |
| [Mage – Fire](mage-fire.md) | 865 / 865 | 964 / 964 |
| [Mage – Frost](mage-frost.md) | 814 / 814 | 898 / 898 |
| [Rogue – Assassination](rogue-assassination.md) | 938 / 938 | 1033 / 1033 |
| [Rogue – Combat](rogue-combat.md) | 830 / 830 | 938 / 938 |
| [Rogue – Subtlety](rogue-subtlety.md) | 1016 / 1016 | 1126 / 1126 |
| [Warrior – Arms](warrior-arms.md) | 1080 / 1080 | 1159 / 1159 |
| [Warrior – Fury](warrior-fury.md) | 1064 / 1064 | 1177 / 1177 |
| [Warlock – Affliction](warlock-affliction.md) | 766 / 766 | 862 / 862 |
| [Warlock – Demonology](warlock-demonology.md) | 898 / 898 | 1011 / 1011 |
| [Warlock – Destruction](warlock-destruction.md) | 853 / later | 962 / later |
| [Warrior – Protection (survival)](warrior-prot-survival.md) | 57 / 57 | 101 / 101 |
| [Warrior – Protection (threat)](warrior-prot-threat.md) | 2226 / 2226 | 2472 / 2472 |
| [Paladin – Protection (survival)](paladin-prot-survival.md) | 24 / 24 | 52 / 52 |
| [Paladin – Protection (threat)](paladin-prot-threat.md) | 1738 / 1739 | 1903 / 1903 |
| [Druid – Guardian (survival)](druid-bear-survival.md) | 73 / 73 | 96 / 96 |
| [Druid – Guardian (threat)](druid-bear-threat.md) | 2129 / 2129 | 2568 / 2568 |
| [Priest – Holy (long raid fights)](priest-holy-long.md) | 538 / 538 | 598 / 598 |
| [Priest – Holy (short fights)](priest-holy-short.md) | 903 / 903 | 1027 / 1027 |
| [Priest – Discipline (long raid fights)](priest-disc-long.md) | 202 / 202 | 215 / 215 |
| [Priest – Discipline (short fights)](priest-disc-short.md) | 470 / 470 | 514 / 514 |
| [Paladin – Holy (long raid fights)](paladin-holy-long.md) | 395 / 395 | 469 / 469 |
| [Paladin – Holy (short fights)](paladin-holy-short.md) | 638 / 638 | 749 / 749 |

The numbers are damage per second in the simulator, healing per second for healers, threat per second or 100 / TMI for tanks, with the raid buffs of the WoWSims presets. They compare outfits of one tree, not classes with each other.

## How the lists are made

- **Whole outfits fight**, not single items. Hit caps, set bonuses and item effects count as far as the simulator knows them.
- **Every list is checked:** it must not be behind the outfit the WoWSims authors use themselves.
- **Professions:** items only a profession can wear or make are marked with \* and never part of the best outfit.
- **Left out:** PvP rank items, rare epic world drops and bonuses for certain places or enemies.
- **Tanks** have a list for survival (the fewest damage spikes on WoWSims' raid boss with its healing model, crits and crushing blows included) and one for threat. **Healers** have one for long raid fights, where mana runs short, and one for short fights.
- Holy Paladin and the priest healers use WoWSims' test builds. **Restoration Druid** has no simulation in WoWSims yet and keeps the ranks by stat weights.
- Raid loot is a preview as long as not every boss and drop is known.

The scripts are in [tools/sim](../../tools/sim/README.md). The pages are generated with every new calculation, please do not edit them by hand.

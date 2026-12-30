-- Quests of other classes that ForeverDB does not mark, and chains with many steps.
local GP = { L = function(s) return s end, Planner = { inventoryTypes = { [1] = true } } }
assert(loadfile("GearPilotPro/Sources.lua"))("GearPilotPro", GP)
local S = GP.Sources
local HUNTER, SHAMAN, DRUID = 4, 64, 1024

local db = {
    npc = { [1] = { "Sagorne", "Shaman Trainer" }, [2] = { "Eldrun", "Shaman Trainer" }, [3] = { "Tervosh", "Mage Trainer" }, [4] = { "Mokvar" } },
    item = { [900] = { "Skyfury Helm", 4, 0, 62, 4, 3, 1, 1, -1 }, [901] = { "Pendant", 3, 0, 50, 4, 0, 1, 1, -1 } },
    rew = { [900] = { 10, 11, 13 }, [901] = { 20 } },
    quest = { [10] = { "Menace", 60, 60 }, [11] = { "Menace", 60, 58 }, [12] = { "Assistance", 60, 58 }, [13] = { "Fitting Reward", 60, 55 },
        [20] = { "Shadowshard", 42, 39 }, [30] = { "Proposition", 60, 58 }, [31] = { "Proposition", 60, 58 },
        [90030] = { "Proposition", 60, 58 }, [90031] = { "Proposition", 60, 58 }, [90040] = { "Device", 60, 58 } },
    qg = { [10] = { "c1" }, [11] = { "c2" }, [12] = { "c2" }, [13] = { "c1" }, [20] = { "c3" }, [90030] = { "c4" }, [90031] = { "c4" } },
    qx = { [10] = { [2] = SHAMAN, [5] = { 11 } }, [11] = { [2] = 0, [3] = { 12 }, [5] = { 10 } }, [12] = { [2] = 0 }, [20] = { [2] = 0 },
        [30] = { [2] = DRUID, [10] = { 700, 800 } }, [31] = { [2] = HUNTER, [10] = { 701, 800 } },
        [90030] = { [2] = 0, [10] = { 800, 700 } }, [90031] = { [2] = 0, [10] = { 701, 800 } },
        [90040] = { [3] = { 90030, 90031 } } },
}
assert(S.QuestClasses(db, 11) == SHAMAN, "replaces a shaman quest at a shaman trainer")
assert(S.QuestClasses(db, 12) == SHAMAN, "leads to a shaman quest")
assert(S.QuestClasses(db, 13) == SHAMAN, "nothing known but the trainer")
assert(S.QuestClasses(db, 20) == nil, "a trainer also gives quests for everybody")
assert(S.QuestClasses(db, 90031) == HUNTER and S.QuestClasses(db, 90030) == DRUID, "same quest, same items")
assert(S.QuestClasses(db, 90040) == nil)
db.quest[40], db.qx[40] = { "Bulwark", 10, 10 }, { [2] = 0, [11] = -81 }
db.quest[41], db.qx[41] = { "Seasonal", 10, 10 }, { [2] = 0, [11] = -22 }
assert(S.QuestClasses(db, 40) == 1 and S.QuestClasses(db, 41) == nil, "filed under Warrior, filed under Seasonal")

local function rewards(class)
    local out = {}
    for _, row in ipairs(S.Build(db, { class = class, faction = "Horde" })) do out[row.sourceID] = row.itemID end
    return out
end
local mine, theirs = rewards("HUNTER"), rewards("SHAMAN")
assert(not mine[10] and not mine[11] and not mine[13] and mine[20] == 901, "no shaman rewards for a hunter")
assert(theirs[13] == 900 and theirs[20] == 901)
assert(#S.ItemSources(db, 900, { class = "HUNTER", faction = "Horde" }) == 0)

-- every class walks its own steps
assert(table.concat(S.Chain(db, 90040, "Horde", nil, nil, "HUNTER"), ",") == "90031,90040")
assert(table.concat(S.Chain(db, 90040, "Horde", nil, nil, "DRUID"), ",") == "90030,90040")

-- Dungeon Set 2 is longer than 21 quests: the first ones, done long ago, have to count
local long = { quest = {}, qx = {} }
for id = 1, 29 do long.quest[id] = { "Step " .. id, 60, 58 }; long.qx[id] = id > 1 and { [3] = { id - 1 } } or {} end
local steps = S.Chain(long, 29, "Horde")
assert(#steps == 29 and steps[1] == 1, "all steps, got " .. #steps)
print("PASS quest classes and long chains")

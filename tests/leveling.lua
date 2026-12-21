-- Weights that grow with the level: percent values, weapons, pauses and the hit cap.
local GP = { settings = {} }
GP.L = function(s) return s end
for _, file in ipairs({ "Stats", "Planner", "Profiles", "Leveling" }) do
    assert(loadfile("GearPilotPro/" .. file .. ".lua"))("GearPilotPro", GP)
end
local P, F = GP.Planner, GP.Profiles
local base = P.Profile("melee-str")
local at20, at40 = F.ForLevel(base, 20), F.ForLevel(base, 40)
assert(F.ForLevel(base, 60) == base and base.DPS == 7, "Level 60 keeps the profile")
assert(math.abs(at20.CRIT - 3.1) < 1e-9 and at20.CRIT < at40.CRIT and at40.CRIT < base.CRIT, "Percent values grow with the level")
assert(at20.STR == 1 and at20.AP == .5 and at20.at60 == base and at20.level == 20)
assert(F.ForLevel(at20, 30) == at20, "Never scaled twice")
local last = 0
for level = 1, 60 do
    local now = F.ForLevel(base, level).HIT
    assert(now > last, "No step back at level " .. level)
    last = now
end
local rogue = P.Profile("melee-agi")
assert(F.ForLevel(rogue, 20).DPS == 7 and F.ForLevel(rogue, 40).DPS == 6, "A weapon counts 14 attack power per point early on")
local mage = F.ForLevel(P.Profile("caster"), 20)
assert(math.abs(mage.SHIT - 1.2) < 1e-9 and mage.WAND == 2.5 and mage.SPI > .3)
for _, row in ipairs(F.Reference()) do
    local low = F.ForLevel(row.profile, 25)
    for key, value in pairs(low) do assert(type(value) ~= "number" or value == value and value >= 0, row.class .. " " .. key) end
    if row.profile.bisSpec == "Feral Combat" then assert(low.DPS == row.profile.DPS, "Cats do not swing their weapon") end
end
local custom = P.SetCustom({ STR = 1, CRIT = 20 })
assert(F.ForLevel(custom, 20) == custom, "Your own weights stay as they are")

-- hit beyond the cap is worth nothing
local function item(id, stats, equip, classID, subclassID)
    return { id = id, link = "item:" .. id, stats = stats, equip = equip, classID = classID or 4, subclassID = subclassID or 1, minLevel = 20 }
end
local worn = { [1] = item(1, { STR = 10 }, "INVTYPE_HEAD"), [2] = item(2, { HIT = 4 }, "INVTYPE_NECK", 4, 0) }
local helmet = item(3, { STR = 10, HIT = 3 }, "INVTYPE_HEAD")
local result = P.Compare(helmet, worn, base, "WARRIOR", 30)
assert(math.abs(result.gain - 10) < 1e-9, "One of three percent still helps against enemies of your level, got " .. result.gain)
assert(math.abs(P.Compare(helmet, worn, base, "WARRIOR", 60).gain - 30) < 1e-9, "All three help against a raid boss")
worn[16], worn[17] = item(4, { DPS = 10 }, "INVTYPE_WEAPON", 2, 7), item(5, { DPS = 10 }, "INVTYPE_WEAPON", 2, 7)
assert(math.abs(P.Compare(helmet, worn, base, "WARRIOR", 30).gain - 30) < 1e-9, "Two weapons always need hit")
worn[16], worn[17], worn[2] = nil, nil, item(2, { HIT = 8 }, "INVTYPE_NECK", 4, 0)
assert(P.Compare(helmet, worn, base, "WARRIOR", 30).gain == 0, "Nothing beyond the cap")
local found = P.Recommend({ { key = "x", source = "Bags", item = helmet } }, worn, { level = 30, below = 5, above = 5, profile = base, class = "WARRIOR" })
assert(#found == 0, "The upgrade list knows the cap too")
print("PASS: weights by level and hit cap")

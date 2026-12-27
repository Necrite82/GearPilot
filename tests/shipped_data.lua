-- The generated data that ships with the addon. The other tests use the frozen copies in tests/fixtures/data, so a
-- data update can only fail here: every file loads, has its shape and is not close to empty.
local GP = {}
for _, name in ipairs({ "Dungeons", "ItemSets", "BiSRanks", "SimWeights", "Enchants", "QuestVendors", "MapOverlays" }) do
    assert(shippedfile("GearPilotPro/Data/" .. name .. ".lua"))("GearPilotPro", GP)
end

local ids = {}
for _, inst in ipairs(GP.DungeonData.instances) do
    ids[inst.id] = inst
    for _, boss in ipairs(inst.bosses) do assert(#boss.npcs > 0, inst.name) end
end
for _, id in ipairs({ 2970, 2994, 2998, 2999, 3039, 3065 }) do assert(ids[id] and #ids[id].bosses > 0, "dungeon " .. id) end

local presets = 0
for key, row in pairs(GP.SimWeights) do
    if type(row) == "table" then
        presets = presets + 1
        assert(type(row.preset) == "string" and row.preset ~= "", key)
        assert(math.max(row.STR or 0, row.AGI or 0, row.INT or 0, row.SP or 0, row.HEAL or 0, row.STA or 0) == 1, key .. " is scaled to its main stat")
    end
end
assert(presets >= 18, "WoWSims weights for " .. presets .. " trees")

-- Each enchant group has something to pick from, with stats or weapon damage behind it.
local groups, total = {}, 0
for key, entry in pairs(GP.Enchants.list) do
    total = total + 1
    assert(entry.name ~= "" and entry.effect > 0 and #entry.slots > 0, "enchant " .. key)
    -- weapon procs have no plain stats: only the simulator can rank them
    assert(next(entry.stats) or entry.damage > 0 or entry.slots[1] == "WEAPON" or entry.slots[1] == "2HWEAPON", entry.name .. " does something")
    for _, slot in ipairs(entry.slots) do groups[slot] = (groups[slot] or 0) + 1 end
end
assert(total >= 100, "only " .. total .. " enchants")
for _, slot in ipairs({ "HEAD", "NECK", "BACK", "CHEST", "WRIST", "HANDS", "LEGS", "FEET", "WEAPON", "2HWEAPON", "SHIELD", "RANGED" }) do
    assert((groups[slot] or 0) >= 2, "enchants for " .. slot .. ": " .. (groups[slot] or 0))
end
print("PASS: shipped data loads, " .. #GP.DungeonData.instances .. " instances, " .. presets .. " weight presets, " .. total .. " enchants")

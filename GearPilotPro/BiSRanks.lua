local _, GP = ...
local BiS = {}
GP.BiS = BiS

local classNames = {
    DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", PALADIN = "Paladin", PRIEST = "Priest",
    ROGUE = "Rogue", SHAMAN = "Shaman", WARLOCK = "Warlock", WARRIOR = "Warrior",
}
local specialSlots = { [11] = "Ring", [13] = "Trinket", [19] = "Two-handed weapon" }

-- Only read the hovered item's rows. Active spec comes from the game even with custom score weights.
function BiS.Find(id, player, activeSpec)
    local data = GP.BiSData
    -- The ranks follow the chosen scoring. Data without a WoWSims index falls back to GearPilot's.
    local index = data and (GP.Profiles.Scoring() == "wowsims" and data.sims or data)
    local faction = index and index[player.faction]
    local matches = faction and faction[id]
    if not matches then return nil end
    local own, alternate, others = {}, {}, {}
    for _, row in ipairs(matches) do
        local profile = data.profiles[row[1]]
        local class, spec = profile[1], profile[2]
        local target = class ~= player.class and others or spec == activeSpec and own or alternate
        local last = target[#target]
        local label = GP.L(spec)
        if last and last.class == class and last.slot == row[2] and last.pre == row[3] and last.raid == row[4] then
            last.spec = last.spec .. ", " .. label
        else
            target[#target + 1] = {class = class, spec = label, slot = row[2], pre = row[3], raid = row[4]}
        end
    end
    return {own = own, alternate = alternate, others = others}
end

function BiS.Label(row, includeClass)
    local L = GP.L
    local slot = L(specialSlots[row.slot] or GP.Planner.slotNames[row.slot])
    local label = row.spec
    if includeClass then
        local localized = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[row.class]
        label = (localized or L(classNames[row.class])) .. " · " .. label
    end
    return label, slot
end

-- For other addons: GearPilotAPI.GetRanks("SHAMAN", "Horde", "Enhancement") returns the level-60 top three per
-- slot, { [slot] = { pre = { itemIDs }, raid = { itemIDs } } }, then the date of the data and the scoring in use.
-- Slots as in the tooltips: 11 rings, 13 trinkets, 19 two-hand weapons. An empty raid list means that raid loot
-- changes nothing in that slot. The tables belong to the caller.
GearPilotAPI = { version = 1 }

function GearPilotAPI.GetRanks(class, faction, spec)
    local data = GP.BiSData
    if not data then return nil end
    local profile
    for i, row in ipairs(data.profiles) do
        if row[1] == class and row[2] == spec then profile = i end
    end
    local scoring = GP.Profiles.Scoring()
    if scoring == "wowsims" and not data.sims then scoring = "gearpilot" end
    local items = (scoring == "wowsims" and data.sims or data)[faction]
    if not profile or not items then return nil end
    local slots = {}
    for id, rows in pairs(items) do
        for _, row in ipairs(rows) do
            if row[1] == profile then
                local slot = slots[row[2]] or { pre = {}, raid = {} }
                slots[row[2]] = slot
                if row[3] > 0 then slot.pre[row[3]] = id end
                if row[4] > 0 then slot.raid[row[4]] = id end
            end
        end
    end
    return slots, data.date, scoring
end

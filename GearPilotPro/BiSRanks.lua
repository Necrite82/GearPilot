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
    -- Trees with simulated fights use those ranks, the others keep the ranks by stat weights.
    local matches = {}
    for _, row in ipairs(faction and faction[id] or {}) do
        local profile = data.profiles[row[1]]
        if not GP.Sim.Has(profile[1], profile[2], player.faction)
            and (profile[1] ~= player.class or GP.Sim.Allowed(id)) then matches[#matches + 1] = row end
    end
    for _, row in ipairs(data and GP.Sim.Index(player.faction, player)[id] or {}) do matches[#matches + 1] = row end
    if #matches == 0 then return nil end
    table.sort(matches, function(a, b) return a[1] < b[1] or a[1] == b[1] and a[2] < b[2] end)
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

-- For other addons.
GearPilotAPI = { version = 2 }
local FACTIONS = { Alliance = true, Horde = true }
local PHASES = { pre = true, raid = true }

-- Simulated outfits: { [slot] = { {id, loss in percent}, ... }, style = { two = 0, one = 3.6 } } for phase "pre" or
-- "raid", best first, without profession items the character cannot use. Then the date and "simulated". Nil for a
-- tree without a simulation; GetRanks has an estimate by stat weights for it.
function GearPilotAPI.GetOutfit(class, faction, spec, phase)
    if not FACTIONS[faction] or not PHASES[phase] or not GP.Sim.Has(class, spec, faction) then return nil end
    local professions, slots = GP.Sim.Professions(), {}
    for slot = 1, 18 do
        local rows, style = GP.Sim.Slot(class, spec, faction, phase, slot, professions)
        if rows then
            slots[slot] = {}
            for i, row in ipairs(rows) do slots[slot][i] = { row.id, row.loss } end
            slots.style = {}
            for name, value in pairs(style or {}) do slots.style[name] = -value end
        end
    end
    return slots, GP.SimRanks.date, "simulated"
end

-- GearPilotAPI.GetRanks("SHAMAN", "Horde", "Enhancement") returns the level-60 top three per
-- slot, { [slot] = { pre = { itemIDs }, raid = { itemIDs } } }, then the date of the data and the scoring in use
-- ("simulated", "gearpilot" or "wowsims").
-- Slots as in the tooltips: 11 rings, 13 trinkets, 19 two-hand weapons. An empty raid list means that raid loot
-- changes nothing in that slot. The tables belong to the caller.
function GearPilotAPI.GetRanks(class, faction, spec)
    local data = GP.BiSData
    if not data or type(faction) ~= "string" or not FACTIONS[faction] then return nil end
    local profile
    for i, row in ipairs(data.profiles) do
        if row[1] == class and row[2] == spec then profile = i end
    end
    if GP.Sim.Has(class, spec, faction) then
        local slots, professions = {}, GP.Sim.Professions()
        for slot = 1, 18 do
            for _, phase in ipairs({ "pre", "raid" }) do
                local list = GP.Sim.Slot(class, spec, faction, phase, slot, professions) or {}
                if slot == 17 and list[1] and list[1].loss > GP.Sim.CLOSE then list = {} end
                for i, row in ipairs(list) do
                    if i > 3 then break end
                    slots[slot] = slots[slot] or { pre = {}, raid = {} }
                    slots[slot][phase][i] = row.id
                end
            end
        end
        return slots, GP.SimRanks.date, "simulated"
    end
    local scoring = GP.Profiles.Scoring()
    if scoring == "wowsims" and not data.sims then scoring = "gearpilot" end
    local items = (scoring == "wowsims" and data.sims or data)[faction]
    if not profile or not items then return nil end
    local slots, professions = {}, GP.Sim.Professions()
    for id, rows in pairs(items) do
        for _, row in ipairs(rows) do
            if row[1] == profile and GP.Sim.Allowed(id, professions) then
                local slot = slots[row[2]] or { pre = {}, raid = {} }
                slots[row[2]] = slot
                if row[3] > 0 then slot.pre[row[3]] = id end
                if row[4] > 0 then slot.raid[row[4]] = id end
            end
        end
    end
    -- no holes where a profession item was left out
    for _, slot in pairs(slots) do
        for phase, list in pairs(slot) do
            local kept = {}
            for i = 1, 5 do if list[i] then kept[#kept + 1] = list[i] end end
            slot[phase] = kept
        end
    end
    return slots, data.date, scoring
end

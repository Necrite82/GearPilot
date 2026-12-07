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
    local faction = data and data[player.faction]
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
    local parts = {label, slot}
    if row.pre > 0 then parts[#parts + 1] = L("Pre-Raid #%d"):format(row.pre) end
    if row.raid > 0 then parts[#parts + 1] = L("Raid preview #%d"):format(row.raid) end
    return table.concat(parts, " · ")
end

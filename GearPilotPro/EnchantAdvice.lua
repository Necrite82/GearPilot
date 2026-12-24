local _, GP = ...
local L = GP.L

-- The best enchant for each worn item and where to get it. The enchants come from
-- WoWSims Forever (Data\Enchants.lua) and are ranked here with the weights of the
-- active profile, so the advice follows the same scoring as the gear itself.
local A = {}
GP.EnchantAdvice = A

local SLOTS = { HEAD = 1, NECK = 2, SHOULDER = 3, CHEST = 5, LEGS = 7, FEET = 8, WRIST = 9, HANDS = 10,
    BACK = 15, RANGED = 18 }
A.SLOTS = { 1, 2, 3, 15, 5, 9, 10, 7, 8, 16, 17, 18 }

local REP_LEVELS = { [4] = "FACTION_STANDING_LABEL4", [5] = "FACTION_STANDING_LABEL5",
    [6] = "FACTION_STANDING_LABEL6", [7] = "FACTION_STANDING_LABEL7", [8] = "FACTION_STANDING_LABEL8" }
local PROFESSIONS = { [2] = "Blacksmithing", [3] = "Enchanting", [4] = "Engineering", [8] = "Leatherworking",
    [11] = "Tailoring" }
local shotWeapons = { [2] = true, [3] = true, [18] = true }

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(fn, ...)
    if ok then return a, b, c, d, e end
end

-- Which enchant groups fit the item in this slot.
function A.Kinds(slot, item)
    local equip = item and item.equip
    if slot == 16 then
        if equip == "INVTYPE_2HWEAPON" then return { "2HWEAPON", "WEAPON" } end
        return { "WEAPON" }
    elseif slot == 17 then
        if equip == "INVTYPE_SHIELD" then return { "SHIELD" } end
        if equip == "INVTYPE_HOLDABLE" then return { "OFFHAND" } end
        return { "WEAPON" }
    elseif slot == 18 then
        if item and item.classID == 2 and shotWeapons[item.subclassID] then return { "RANGED" } end
        return {}
    end
    for name, id in pairs(SLOTS) do
        if id == slot then return { name } end
    end
    return {}
end

local function weaponSpeed(item)
    local speed = item and item.stats and item.stats.SPEED
    if type(speed) == "number" and speed > 0 then return speed end
    return item and item.equip == "INVTYPE_2HWEAPON" and 3.4 or 2.6
end

function A.Score(entry, profile, slot, item)
    local score = GP.Planner.Score({ stats = entry.stats }, profile) or 0
    local damage = entry.damage or 0
    if damage > 0 and profile then
        local key = slot == 18 and "RDPS" or "DPS"
        local weight = profile[key] or 0
        if slot == 17 then weight = weight * GP.Planner.OFFHAND_DPS end
        score = score + weight * damage / weaponSpeed(item)
    end
    return score
end

-- At level 60 with a simulated list for the tree: the enchants measured in its outfit, before raids or with raids
-- as the BiS plan of the active build says. Nil otherwise.
function A.Simulated(slot, profile)
    local player = GP.Player and GP.Player()
    if not (GP.Sim and profile and profile.bisSpec and player and (player.level or 0) >= 60) then return nil end
    local phase = "pre"
    local Bis = GP.BisPlans
    local ok, plan = pcall(function() return Bis.Plan(Bis.Group()) end)
    if ok and plan and plan.phase == "raid" then phase = "raid" end
    local source = slot == 12 and 11 or slot == 14 and 13 or slot
    return GP.Sim.Enchants(player.class, profile.bisSpec, player.faction, phase, source)
end

-- Those of them that go onto this item: the outfit may hold a two-hander where you wear a one-hander.
function A.Fitting(slot, item, profile)
    local wanted, list, seen = {}, {}, {}
    for _, kind in ipairs(A.Kinds(slot, item)) do wanted[kind] = true end
    for _, row in ipairs(A.Simulated(slot, profile) or {}) do
        local entry = GP.Enchants and GP.Enchants.list[row.key]
        local fits = false
        for _, kind in ipairs(entry and entry.slots or {}) do fits = fits or wanted[kind] == true end
        if fits and not seen[entry.effect] then
            seen[entry.effect] = true
            list[#list + 1] = { key = row.key, entry = entry, loss = row.loss, simulated = true }
        end
    end
    local first = list[1] and list[1].loss or 0
    for _, row in ipairs(list) do
        row.loss = row.loss - first
        row.score = 100 - row.loss
    end
    return list
end

-- Best first, one line per enchant name, at most "limit".
function A.Ranked(slot, item, profile, limit)
    local data = GP.Enchants and GP.Enchants.list
    if not data or not item then return {} end
    local wanted = {}
    for _, kind in ipairs(A.Kinds(slot, item)) do wanted[kind] = true end
    local simulated = A.Fitting(slot, item, profile)
    if simulated[1] then
        while #simulated > (limit or 3) do table.remove(simulated) end
        return simulated
    end
    local list = {}
    for key, entry in pairs(data) do
        local fits = false
        for _, kind in ipairs(entry.slots) do fits = fits or wanted[kind] == true end
        if fits then
            local score = A.Score(entry, profile, slot, item)
            if score > 0 then list[#list + 1] = { key = key, entry = entry, score = score } end
        end
    end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    local result, seen = {}, {}
    for _, row in ipairs(list) do
        if not seen[row.entry.name] then
            seen[row.entry.name] = true
            result[#result + 1] = row
            if #result >= (limit or 3) then break end
        end
    end
    return result
end

-- The enchant effect on the worn item (0 when there is none).
function A.CurrentEffect(slot)
    local link = call(GetInventoryItemLink, "player", slot)
    local effect = type(link) == "string" and link:match("item:%-?%d+:(%-?%d*)")
    return tonumber(effect) or 0
end

-- The worn enchant as one of ours, when we know it.
function A.Known(slot, item, effect)
    if effect == 0 or not GP.Enchants then return nil end
    local wanted = {}
    for _, kind in ipairs(A.Kinds(slot, item)) do wanted[kind] = true end
    for key, entry in pairs(GP.Enchants.list) do
        if entry.effect == effect then
            for _, kind in ipairs(entry.slots) do
                if wanted[kind] then return { key = key, entry = entry } end
            end
        end
    end
end

-- State of a slot: "best", "better" (a stronger one exists), "missing" or "none" (nothing fits).
function A.Slot(slot, item, profile)
    local ranked = A.Ranked(slot, item, profile, 3)
    local effect = A.CurrentEffect(slot)
    local known = A.Known(slot, item, effect)
    local best = ranked[1]
    local state = "none"
    if best then
        if effect == 0 then state = "missing"
        elseif best.entry.effect == effect then state = "best"
        else
            local current = known and A.Score(known.entry, profile, slot, item) or 0
            if best.simulated then
                -- the worn one counts as fitting when it is in the list and close to the best
                current = -1
                for _, row in ipairs(A.Fitting(slot, item, profile)) do
                    if row.entry.effect == effect then current = row.score end
                end
                state = current >= best.score - GP.Sim.CLOSE and "best" or "better"
            else
                state = current >= best.score - 0.01 and "best" or "better"
            end
        end
    end
    return { slot = slot, item = item, ranked = ranked, best = best, effect = effect, known = known, state = state }
end

-- Display name: the item in the player's language where there is one ("Formula: " dropped).
function A.Name(entry)
    -- GP.ItemData asks the server for items it has not seen yet and redraws when they arrive
    local item = entry.item and entry.item > 0 and GP.ItemData and GP.ItemData(entry.item)
    local name = item and item.name
    if type(name) == "string" and name ~= "" then
        if entry.formula then name = name:gsub("^[^:]+:%s*", "") end
        return name
    end
    return entry.name
end

local function zoneName(id, fallback)
    local name = id and id > 0 and call(C_Map and C_Map.GetAreaInfo, id)
    if type(name) == "string" and name ~= "" then return name end
    return fallback ~= "" and L(fallback) or nil
end

local function factionName(id)
    local name = call(GetFactionInfoByID, id)
    if type(name) ~= "string" or name == "" then
        local info = call(C_Reputation and C_Reputation.GetFactionDataByID, id)
        name = type(info) == "table" and info.name or nil
    end
    return name
end

-- One readable line per way to get the enchant, for this faction. The first line says
-- who applies it: an enchanter, a leatherworker, or you yourself.
function A.Sources(entry, faction)
    local lines = {}
    local side = faction == "Alliance" and 1 or faction == "Horde" and 2 or 0
    if entry.formula then
        lines[#lines + 1] = L("Enchanting: an enchanter applies it, or learn the formula:")
    end
    for _, source in ipairs(entry.sources or {}) do
        local kind, a, b, c, zone = source[1], source[2], source[3], source[4], source[5]
        if kind == "vendor" then
            if c == 0 or c == side then
                local where = zoneName(b, zone)
                lines[#lines + 1] = (L("Vendor: %s"):format(a)) .. (where and (" · " .. where) or "")
            end
        elseif kind == "drop" then
            local where = zoneName(b, zone)
            local text = a ~= "" and (L("Drop: %s"):format(a)) or L("Drop")
            if c == 1 then text = text .. " · " .. L("raid") end
            lines[#lines + 1] = text .. (where and (" · " .. where) or "")
        elseif kind == "quest" then
            local where = zoneName(b, zone)
            local title = c and c > 0 and call(C_QuestLog and C_QuestLog.GetTitleForQuestID, c)
            if type(title) ~= "string" or title == "" then
                if c and c > 0 and C_QuestLog and C_QuestLog.RequestLoadQuestByID then call(C_QuestLog.RequestLoadQuestByID, c) end
                title = a
            end
            lines[#lines + 1] = (L("Quest: %s"):format(title)) .. (where and (" · " .. where) or "")
        elseif kind == "rep" then
            local level = REP_LEVELS[b] and _G[REP_LEVELS[b]]
            lines[#lines + 1] = L("Reputation: %s"):format((factionName(a) or ("#" .. a)) .. (level and (" · " .. level) or ""))
        elseif kind == "craft" then
            lines[#lines + 1] = L("Crafted: %s"):format(L(PROFESSIONS[a] or "Profession"))
        elseif kind == "trainer" then
            lines[#lines + 1] = L("Formula from the enchanting trainer")
        end
    end
    if #lines == 0 then lines[1] = L("Source unknown") end
    return lines
end

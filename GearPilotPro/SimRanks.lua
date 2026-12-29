-- Level-60 ranks from simulated fights (Data/SimRanks.lua). Whole outfits fought in WoWSims Forever, so hit caps, set
-- bonuses and item effects count. Talent trees without a simulation keep the ranks by stat weights.
local _, GP = ...
local Sim = {}
GP.Sim = Sim

local PHASES = { preraid = "pre", pre = "pre", raid = "raid" }
local WITH_PVP = { pre = "prePvp", raid = "raidPvp" }

-- Tanks and healers have two lists each: the one picked on the BiS page counts, else the first.
local GOALS = { tank = { "survival", "threat" }, heal = { "long", "short" } }

function Sim.Goals(class, spec)
    local trees = GP.SimRanks and GP.SimRanks.trees
    if not (trees and type(class) == "string" and type(spec) == "string") then return nil end
    for kind, goals in pairs(GOALS) do
        local base = class .. ":" .. spec .. ":"
        if trees[base .. goals[1]] or trees[base .. goals[2]] then return goals, kind end
    end
end

function Sim.Goal(class, spec)
    local goals, kind = Sim.Goals(class, spec)
    if not goals then return nil end
    local chosen = GP.settings and GP.settings[kind .. "Goal"]
    return chosen == goals[2] and goals[2] or goals[1]
end

local function tree(class, spec)
    local trees = GP.SimRanks and GP.SimRanks.trees
    if not (trees and type(class) == "string" and type(spec) == "string") then return nil end
    local goal = Sim.Goal(class, spec)
    return trees[class .. ":" .. spec .. (goal and ":" .. goal or "")]
end

function Sim.Has(class, spec, faction)
    local found = tree(class, spec)
    return found ~= nil and (faction == nil or found[faction] ~= nil)
end

-- Every list exists with the items that only PvP brings and without them; with them until switched off on the BiS page.
function Sim.Pvp()
    return not (GP.settings and GP.settings.pvpItems == "without")
end

function Sim.HasPvp()
    return GP.SimRanks ~= nil and GP.SimRanks.pvp ~= nil and next(GP.SimRanks.pvp) ~= nil
end

function Sim.PvpItem(id)
    return GP.SimRanks ~= nil and GP.SimRanks.pvp ~= nil and GP.SimRanks.pvp[id] == true
end

local function lists(class, spec, faction, phase)
    local found = tree(class, spec)
    local own = found and found[faction]
    phase = PHASES[phase] or phase
    -- no list of its own: PvP items change nothing there
    return own and (Sim.Pvp() and own[WITH_PVP[phase]] or own[phase])
end

-- Skill lines of the character with their rank.
function Sim.Professions()
    local known = {}
    if not (GetProfessions and GetProfessionInfo) then return known end
    for _, index in pairs({ GetProfessions() }) do -- pairs: the list has gaps
        local ok, _, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, index)
        if ok and type(skillLine) == "number" then known[skillLine] = type(rank) == "number" and rank or 0 end
    end
    return known
end

function Sim.ProfessionKey(professions)
    local key = {}
    for line, rank in pairs(professions or Sim.Professions()) do key[#key + 1] = line .. "=" .. rank end
    table.sort(key)
    return table.concat(key, ",")
end

-- Engineering gear needs the skill to be worn, even when it can be bought. Gear bound to its maker needs the
-- profession. Other crafted gear is for everybody.
function Sim.Allowed(id, professions)
    local gate = GP.SimRanks and GP.SimRanks.gates[id]
    if not gate then return true end
    local rank = (professions or Sim.Professions())[gate[2]]
    return rank ~= nil and (gate[1] ~= "wear" or rank >= gate[3])
end

-- What only a profession can put on, whoever made it. Then the skill line and rank it takes.
function Sim.Wearable(id, professions)
    local gate = GP.SimRanks and GP.SimRanks.gates[id]
    if not gate or gate[1] ~= "wear" then return true end
    return Sim.Allowed(id, professions), gate[2], gate[3]
end
local SKILL_NAMES = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting" }
function Sim.NeedText(id)
    local allowed, line, rank = Sim.Wearable(id)
    if allowed then return nil end
    local name
    if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName then
        local ok, text = pcall(C_TradeSkillUI.GetTradeSkillDisplayName, line)
        name = ok and type(text) == "string" and text ~= "" and text or nil
    end
    return GP.L("needs %s"):format((name or GP.L(SKILL_NAMES[line] or "Profession")) .. ((rank or 0) > 0 and " " .. rank or ""))
end

-- { {id, loss}, ... } best first for one slot, without what the character cannot use. Phase "preraid" or "raid".
function Sim.Slot(class, spec, faction, phase, slot, professions)
    local data = lists(class, spec, faction, phase)
    local flat = data and data[slot]
    if not flat then return nil end
    professions = professions or Sim.Professions()
    local list = {}
    for i = 1, #flat, 2 do
        if Sim.Allowed(flat[i], professions) then list[#list + 1] = { id = flat[i], loss = -flat[i + 1] } end
    end
    -- with a profession item in front the others fall back by what it adds
    local first = list[1] and list[1].loss or 0
    for _, row in ipairs(list) do row.loss = math.max(0, row.loss - math.min(0, first)) end
    return list, data.style
end

-- Which of two items does more in the simulated fights: 1 the new one, 0 about the same, -1 the worn one, nil unknown.
-- The lists hold the best few of a slot, so an item that is not in them is behind the ones that are.
Sim.EQUAL = .05
function Sim.Judge(class, spec, faction, slot, new, worn)
    if new.id == worn.id then return 0 end
    if not Sim.Pvp() and (Sim.PvpItem(new.id) or Sim.PvpItem(worn.id)) then return nil end
    local professions, found = Sim.Professions(), {}
    for _, phase in ipairs({ "raid", "pre" }) do
        local ours, theirs
        for _, row in ipairs(Sim.Slot(class, spec, faction, phase, slot, professions) or {}) do
            if row.id == new.id then ours = row.loss elseif row.id == worn.id then theirs = row.loss end
        end
        if ours and theirs then
            local ahead = theirs - ours
            return ahead > Sim.EQUAL and 1 or ahead < -Sim.EQUAL and -1 or 0
        end
        found[phase] = ours and 1 or theirs and -1 or nil
    end
    if found.raid then return found.raid end
    -- raid loot is not part of the list before raids
    local other = found.pre == 1 and worn or new
    return (other.quality or 0) < 4 and found.pre or nil
end

-- Enchants measured in the simulated outfit: { { key = key of Data/Enchants.lua, loss = percent }, ... }, best first.
function Sim.Enchants(class, spec, faction, phase, slot)
    local data = lists(class, spec, faction, phase)
    local flat = data and data.enchants and data.enchants[slot]
    if not flat then return nil end
    local list = {}
    for i = 1, #flat, 2 do list[#list + 1] = { key = flat[i], loss = -flat[i + 1] } end
    return list
end

-- Consumables per kind (flask, food, elixirs, extras, mainHand, potion, ...): { { id, change in percent }, ... }.
-- Elixirs and extras stack, their change is what each adds on its own; the other kinds hold one and lose against the best.
Sim.CONSUMABLE_KINDS = { "flask", "elixirs", "food", "extras", "mainHand", "mainHandImbue", "offHand", "offHandImbue", "potion",
    "resourcePotion", "defensivePotion", "explosive", "conjured" }
function Sim.Consumables(class, spec, faction, phase)
    local data = lists(class, spec, faction, phase)
    if not (data and data.consumables) then return nil end
    local out, professions = {}, Sim.Professions()
    for kind, flat in pairs(data.consumables) do
        local rows = {}
        for i = 1, #flat, 2 do
            -- dynamite and the like only for those who can throw it
            if Sim.Wearable(flat[i], professions) then rows[#rows + 1] = { id = flat[i], change = flat[i + 1] } end
        end
        if rows[1] and kind ~= "elixirs" and kind ~= "extras" then
            local best = rows[1].change
            for _, row in ipairs(rows) do row.change = row.change - best end
        end
        if rows[1] then out[kind] = rows end
    end
    return out
end

Sim.CLOSE = .5 -- percent of the whole outfit that still counts as equally good
-- Item -> rank rows as in Data/BiSRanks.lua: { profile, slot, rank before raids, rank with raids }.
local index, indexKey
function Sim.Index(faction, player)
    if not GP.SimRanks then return {} end
    local professions = Sim.Professions()
    local goals = GP.settings and (GP.settings.tankGoal or "") .. (GP.settings.healGoal or "") or ""
    local key = faction .. ":" .. (player and player.class or "") .. ":" .. Sim.ProfessionKey(professions) .. ":" .. goals .. tostring(Sim.Pvp())
    if index and indexKey == key then return index end
    index, indexKey = {}, key
    for number, profile in ipairs(GP.BiSData.profiles) do
        local class, spec = profile[1], profile[2]
        if Sim.Has(class, spec, faction) then
            local own = player and class == player.class
            for slot = 1, 18 do
                for place, phase in ipairs({ "pre", "raid" }) do
                    local shown = 0
                    local list = Sim.Slot(class, spec, faction, phase, slot, own and professions or {}) or {}
                    -- The best outfit holds a two-hander and the way with an off hand is clearly behind: no "BiS" for it.
                    if slot == 17 and list[1] and list[1].loss > Sim.CLOSE then list = {} end
                    for _, row in ipairs(list) do
                        shown = shown + 1
                        if shown > 3 then break end
                        index[row.id] = index[row.id] or {}
                        local rank
                        for _, old in ipairs(index[row.id]) do
                            if old[1] == number and old[2] == slot then rank = old end
                        end
                        if not rank then
                            rank = { number, slot, 0, 0 }
                            table.insert(index[row.id], rank)
                        end
                        rank[2 + place] = shown
                    end
                end
            end
        end
    end
    return index
end

-- The slots of the BiS page in the shape of Planner.RankBiSSlots. known: item ID -> row with its source.
function Sim.BisRanks(profile, player, phase, known)
    local spec = profile and profile.bisSpec
    if not Sim.Has(player.class, spec, player.faction) then return nil end
    local professions, ranks, loading = Sim.Professions(), {}, false
    local function pick(slot, row, rank)
        local item = GP.ItemData(row.id)
        if not (item and item.name) then
            loading = loading or item and item.loading or false
            return nil
        end
        local source = known and known[row.id]
        return { slot = slot, item = item, entry = source and source.entry, score = item.stats and GP.Planner.SlotScore(item, profile, slot) or 0,
            value = -row.loss, loss = row.loss, rank = rank, simulated = true }
    end
    for _, place in ipairs(GP.Planner.slots) do
        local slot = place[1]
        local source = slot == 12 and 11 or slot == 14 and 13 or slot
        local rows = Sim.Slot(player.class, spec, player.faction, phase, source, professions)
        if rows then
            -- the second ring and trinket slot starts with the second item of the outfit
            local order = {}
            for i, row in ipairs(rows) do order[i] = row end
            if source ~= slot and order[2] then order[1], order[2] = order[2], order[1] end
            local list = {}
            for _, row in ipairs(order) do
                local candidate = pick(slot, row, #list + 1)
                if candidate then list[#list + 1] = candidate end
            end
            ranks[slot] = list
        end
    end
    return ranks, loading
end

-- The talents a tree was simulated with, as Wowhead's talent calculator writes them: the ranks of each tree in
-- order, the three trees parted by "-".
function Sim.Talents(class, spec)
    local found = tree(class, spec)
    return found and type(found.talents) == "string" and found.talents or nil
end

function Sim.TalentPoints(talents)
    if type(talents) ~= "string" or not talents:find("^[%d%-]+$") then return nil end
    local points, part = { 0, 0, 0 }, 1
    for char in talents:gmatch(".") do
        if char == "-" then
            part = part + 1
        elseif points[part] then
            points[part] = points[part] + tonumber(char)
        end
    end
    return points
end

-- Wowhead's talent calculator for Forever takes the string behind "vohgvt"; the page language follows the client.
local LINK_LANGUAGES = { deDE = "de/", esES = "es/", esMX = "es/", frFR = "fr/", itIT = "it/", ptBR = "pt/", ruRU = "ru/",
    koKR = "ko/", zhCN = "cn/", zhTW = "tw/" }
function Sim.TalentLink(class, talents, locale)
    if type(class) ~= "string" or not Sim.TalentPoints(talents) then return nil end
    locale = locale or GetLocale and GetLocale()
    return "https://www.wowhead.com/forever/" .. (LINK_LANGUAGES[locale] or "") .. "talent-calc/" .. class:lower() .. "/vohgvt" .. talents
end

-- Your own points per tree, read the way the talent tree is told apart (Profiles.Tree).
function Sim.OwnPoints(class)
    local config
    local info = C_SpecializationInfo
    if info and info.GetCombatConfigIDForSpecGroup and GP.Profiles.ActiveGroup then
        local ok, id = pcall(info.GetCombatConfigIDForSpecGroup, GP.Profiles.ActiveGroup())
        config = ok and id or nil
    end
    if not config and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
        config = ok and id or nil
    end
    local _, _, points = GP.Profiles.Tree(config, class)
    return points
end

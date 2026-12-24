-- Endgame (3.0): the way from pre-raid gear over Tier 0 and Tier 0.5 to the raid sets of WoW Forever, the access
-- quests and what is known of the legendary staff. Set pieces and bonuses come from Data/ItemSets.lua; owned
-- pieces, class lines and bonus texts are read in the game, so Blizzard's hotfixes count.
local _, GP = ...
local L = GP.L
local E = {}
GP.Endgame = E

-- The tab shows once the first access chain opens: the Onyxia chain starts at 48 for the Alliance ("Dragonkin
-- Menace") and at 55 for the Horde ("Warlord's Command"), per ForeverDB. From 58 (Tier 0.5) it is the start page.
E.SHOW_FROM = { Alliance = 48, Horde = 55 }
E.START_FROM = 58
function E.Visible(player)
    player = player or GP.Player()
    return (player.level or 0) >= (E.SHOW_FROM[player.faction] or 55)
end
function E.StartPage(player)
    player = player or GP.Player()
    return (player.level or 0) >= E.START_FROM
end

-- Last quest of the Dungeon Set 2 chain ("Saving the Best for Last") per class and faction, from AllTheThings.
E.SET2_FINAL = {
    DRUID = { Alliance = 84195, Horde = 84203 }, HUNTER = { Alliance = 84196, Horde = 84204 },
    MAGE = { Alliance = 84197, Horde = 84205 }, PALADIN = { Alliance = 84198, Horde = 97414 },
    PRIEST = { Alliance = 84199, Horde = 84206 }, ROGUE = { Alliance = 84200, Horde = 84207 },
    SHAMAN = { Alliance = 97450, Horde = 84208 }, WARLOCK = { Alliance = 84201, Horde = 84209 },
    WARRIOR = { Alliance = 84202, Horde = 84210 },
}

-- Class of a set when the game has not answered yet (the class line of the pieces wins once it has).
local setClass = {
    ["Wildheart Raiment"] = "DRUID", ["Beaststalker Armor"] = "HUNTER", ["Magister's Regalia"] = "MAGE",
    ["Lightforge Armor"] = "PALADIN", ["Vestments of the Devout"] = "PRIEST", ["Shadowcraft Armor"] = "ROGUE",
    ["The Elements"] = "SHAMAN", ["Dreadmist Raiment"] = "WARLOCK", ["Battlegear of Valor"] = "WARRIOR",
    ["Manaflare Regalia"] = "MAGE", ["Demonheart Raiment"] = "WARLOCK", ["Wildstalker Armor"] = "HUNTER",
    ["Battlegear of Glory"] = "WARRIOR", ["Battleplate of Glory"] = "WARRIOR",
    ["Vestments of Conviction"] = "PRIEST", ["Raiments of Conviction"] = "PRIEST",
    ["Justice Battlegear"] = "PALADIN", ["Justice Armor"] = "PALADIN", ["Justice Battleplate"] = "PALADIN",
    ["The Spiritcaller"] = "SHAMAN", ["The Spiritcaller's Rage"] = "SHAMAN", ["The Spiritcaller's Storm"] = "SHAMAN",
    ["Grovekeeper Raiment"] = "DRUID", ["Grovekeeper Rage"] = "DRUID", ["Grovekeeper Eclipse"] = "DRUID",
    ["Grovekeeper Ferocity"] = "DRUID",
}

local function count(id)
    local get = C_Item and C_Item.GetItemCount or GetItemCount
    if type(get) ~= "function" then return 0 end
    local ok, n = pcall(get, id, true)
    return ok and tonumber(n) or 0
end
E.Count = count

-- true or false when the game names the classes of a piece, else the class the set is known for
local function forClass(set, class)
    for _, id in ipairs(set.items) do
        local item = GP.ItemData and GP.ItemData(id)
        if item and item.classes then
            return GP.Stats.ClassListed(item.classes, class) == true
        end
    end
    return setClass[set.name] == class
end

-- Name of a set in the game's language when the client knows it.
function E.SetName(set)
    local get = C_Item and C_Item.GetItemSetInfo or GetItemSetInfo
    if type(get) == "function" then
        local ok, name = pcall(get, set.id)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return L(set.name)
end

-- Sets of one tier ("0" or "raid") for a class: { id, name, tier, items, bonuses, owned }.
function E.Sets(tier, class)
    local out = {}
    local data = GP.ItemSetData
    for id, set in pairs(data and data.sets or {}) do
        if set.tier == tier and forClass(set, class) then
            local owned = 0
            for _, item in ipairs(set.items) do if count(item) > 0 then owned = owned + 1 end end
            out[#out + 1] = { id = id, name = set.name, tier = tier, items = set.items, bonuses = set.bonuses, owned = owned }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Dungeon Set 2 rewards of the class and how many you hold.
function E.Set2Items(class)
    local items = GP.ItemSetData and GP.ItemSetData.dungeonSet2 and GP.ItemSetData.dungeonSet2[class] or {}
    local owned = 0
    for _, id in ipairs(items) do if count(id) > 0 then owned = owned + 1 end end
    return items, owned
end

-- The Dungeon Set 2 chain of your class and faction: { id, chain, done, total, next, complete } or nil.
function E.Set2Chain(player)
    player = player or GP.Player()
    local id = E.SET2_FINAL[player.class] and E.SET2_FINAL[player.class][player.faction]
    if not (id and ForeverDB and ForeverDB.quest and ForeverDB.quest[id]) then return nil end
    local chain = GP.Route.Chain(id)
    local nextIndex, done = GP.Route.NextNeeded(chain)
    return { id = id, chain = chain, done = done, total = #chain, complete = GP.Sources.QuestDone(id),
        next = nextIndex and chain[nextIndex] or nil }
end

-- Minimum level of a quest (ForeverDB keeps it as the third value of a quest).
function E.MinLevel(id)
    local row = ForeverDB and ForeverDB.quest and ForeverDB.quest[id]
    local level = row and row[3]
    return type(level) == "number" and level > 0 and level or nil
end

-- Every access chain of your faction (raids and dungeon keys), with the level its first quest needs.
function E.Access(player)
    player = player or GP.Player()
    local out = {}
    for _, entry in ipairs(GP.Attunements or {}) do
        for _, a in ipairs(GP.Access.For(entry.dungeon)) do
            if a.entry == entry then
                local first = a.chain[1]
                a.minLevel = first and E.MinLevel(first.id) or E.MinLevel(a.id)
                out[#out + 1] = a
            end
        end
    end
    table.sort(out, function(a, b) return (a.minLevel or 99) < (b.minLevel or 99) end)
    return out
end

-- Dungeon and boss of a Tier 0 piece, from the dungeon data.
local dropIndex
function E.DropOf(itemID)
    if not dropIndex then
        dropIndex = {}
        for _, inst in ipairs(GP.DungeonData and GP.DungeonData.instances or {}) do
            for _, boss in ipairs(inst.bosses or {}) do
                for _, id in ipairs(boss.items or {}) do
                    dropIndex[id] = dropIndex[id] or { instance = inst.name, boss = boss.name }
                end
            end
        end
    end
    return dropIndex[itemID]
end

-- Raid tokens of a raid: { id, slot, group }.
function E.Tokens(raid)
    local out = {}
    for id, t in pairs(GP.ItemSetData and GP.ItemSetData.tokens or {}) do
        if not raid or t[1] == raid then out[#out + 1] = { id = id, raid = t[1], slot = t[2], group = t[3] } end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Text of a set bonus as the game has it; nil while the spell is loading.
local waiting = {}
function E.BonusText(spellID)
    local text
    if C_Spell and C_Spell.GetSpellDescription then text = C_Spell.GetSpellDescription(spellID)
    elseif GetSpellDescription then text = GetSpellDescription(spellID) end
    if (not text or text == "") and C_Spell and C_Spell.RequestLoadSpellData then
        waiting[spellID] = true
        pcall(C_Spell.RequestLoadSpellData, spellID)
    end
    return text ~= "" and text or nil
end
local spells = CreateFrame("Frame")
spells:RegisterEvent("SPELL_DATA_LOAD_RESULT")
spells:SetScript("OnEvent", function(_, _, spellID, success)
    if not waiting[spellID] then return end
    waiting[spellID] = nil
    if success and GP.ScheduleRefresh then GP.ScheduleRefresh(1) end
end)

-- Taldramir, the Whispering Wood: announced healer legendary. Only what Blizzard said is shown; the quest line
-- comes in an update once it is in the game.
E.LEGENDARY = {
    name = "Taldramir, the Whispering Wood",
    lines = {
        "The first legendary of WoW Forever: a staff for healers.",
        "Blizzard announced it for a coordinated effort of a guild or raid group.",
        "Classes, stats and the quest line are not confirmed yet. Datamined hints point to priests, druids and shamans and to a branch of Nordrassil charged in Hyjal Summit.",
        "GearPilot shows the steps as soon as the quest line is in the game.",
    },
}

local addonName, GP = ...
local P = GP.Planner
local pending, missing = {}, {}
-- 3.7.7: what was read once stays. The client forgets items again while a long list is loading, and the raid page
-- jumped between two results. It also reports items that are not in Forever as loaded, so ask only a few times.
local known, asked = {}, {}
local MAX_REQUESTS = 3
GP.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")) or ""

local function itemData(ref)
    if ref == nil or ref == "" then return { loading = true } end
    if known[ref] then return known[ref] end
    local name, link, quality, _, minLevel, _, _, _, equip, icon, sellPrice, classID, subclassID = C_Item.GetItemInfo(ref)
    if not name or not link then
        local id = type(ref) == "number" and ref or tonumber(tostring(ref):match("item:(%d+)"))
        if id and not pending[id] and not missing[id] then
            asked[id] = (asked[id] or 0) + 1
            if asked[id] > MAX_REQUESTS then
                missing[id] = true
            else
                pending[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
        end
        return { id = id, link = type(ref) == "string" and ref or nil, loading = id and not missing[id] }
    end
    local item = {
        name = name, link = link, id = tonumber(link:match("item:(%d+)")), quality = quality, minLevel = minLevel,
        equip = equip, icon = icon, classID = classID, subclassID = subclassID, sellPrice = sellPrice,
    }
    item.stats = GP.Stats.Read(link, item)
    if equip == "INVTYPE_FINGER" or equip == "INVTYPE_TRINKET" or equip == "INVTYPE_WEAPON" then
        item.unique, item.limitCategory, item.limitMax = GP.Stats.ItemLimits(link)
    end
    if item.id then asked[item.id] = nil end
    if type(ref) == "number" and item.stats then known[ref] = item end
    return item
end
GP.ItemData = itemData

-- An amount of money with the game's coin icons.
function GP.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    if coins then
        local ok, text = pcall(coins, copper)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    return (g > 0 and (g .. "g ") or "") .. (s > 0 and (s .. "s ") or "") .. c .. "c"
end

-- What a vendor charges: ForeverDB knows the price of most items, otherwise five times what he pays for it.
function GP.VendorPrice(item)
    if not item then return nil end
    local known = type(ForeverDB) == "table" and ForeverDB.iprice and ForeverDB.iprice[item.id]
    if known and type(known[1]) == "number" and known[1] > 0 then return known[1] end
    return item.sellPrice and item.sellPrice > 0 and item.sellPrice * 5 or nil
end

-- 1.6.3: your gear is read once and kept until it changes (every tooltip, page and route plan asked again).
local gearCache
function GP.ReadGear()
    if gearCache then return gearCache end
    local equipment, loading = {}, false
    for _, slot in ipairs(P.slots) do
        local link = GetInventoryItemLink("player", slot[1])
        if link then
            equipment[slot[1]] = itemData(link)
            loading = loading or equipment[slot[1]].loading or false
        end
    end
    if not loading then gearCache = equipment end
    return equipment
end
function GP.GearChanged()
    gearCache = nil
    if GP.TooltipChanged then GP.TooltipChanged() end
end
-- Profiles, tooltip lines and BiS ranks all depend on the scoring.
function GP.ScoringChanged()
    GP.Profiles.Clear()
    GP.GearChanged()
    if GP.BisPlans then GP.BisPlans.ClearCache() end
end

function GP.Player()
    local _, class, classID = UnitClass("player")
    local _, _, raceID = UnitRace("player")
    return { class = class, classID = classID, level = UnitLevel("player") or 1, faction = UnitFactionGroup("player"),
        raceBit = GP.Sources.RaceBit(raceID) }
end

-- Dungeon catalog for the player's rows (Sources.Catalog), cached with the rows.
function GP.Catalog()
    local player = GP.Player()
    local rows = GP.Sources.Rows(player.class, player.faction, GP.settings.minChance, player.raceBit)
    if not rows then return {}, {} end
    if GP.catalogRows ~= rows then
        GP.catalogList, GP.catalogByName = GP.Sources.Catalog(ForeverDB, GP.DungeonData, rows)
        for name in pairs(GP.FOREVER_RAIDS) do
            local entry = GP.catalogByName[name]
            if not entry then
                entry = { name = name, bosses = {}, quests = {}, low = 60, high = 60 }
                GP.catalogList[#GP.catalogList+1], GP.catalogByName[name] = entry, entry
            end
            entry.raid, entry.forever = true, true
        end
        GP.catalogRows = rows
    end
    return GP.catalogList, GP.catalogByName
end
-- Raids in WoW Forever (Blizzard's raid overview, Oct 20, 2026: Barrow Deeps, Hyjal Summit, Onyxia's Lair). The
-- Classic raids in the data (Molten Core, Blackwing Lair, ...) are not announced for Forever.
-- Blizzard's global opening on 9 December at 23:00 UTC.
GP.FOREVER_RAIDS = {
    ["Onyxia's Lair"] = { opens = 1796857200 },
    ["Barrow Deeps"] = { opens = 1796857200 },
    ["Hyjal Summit"] = { opens = 1796857200 },
}
function GP.ForeverRaid(name) return name ~= nil and GP.FOREVER_RAIDS[name] ~= nil end
-- Opening day of a confirmed raid that is not open yet ("09.12.2026"), nil when open (or unknown).
function GP.RaidOpens(name)
    local info = name and GP.FOREVER_RAIDS[name]
    if not (info and info.opens) then return nil end
    local now = GetServerTime and GetServerTime() or time and time() or 0
    if now >= info.opens then return nil end
    return date and date("%d.%m.%Y %H:%M", info.opens) or "09.12.2026 23:00 UTC"
end
-- Range of your dungeons: from dungeonBelow levels below to dungeonAbove levels above your level.
function GP.DungeonRange()
    local s = GP.settings
    return P.Range(GP.Player().level, s.dungeonBelow, s.dungeonAbove)
end
-- A dungeon is in your range when its level range overlaps it.
function GP.DungeonInRange(d, low, high)
    if not d then return false end
    if not low then low, high = GP.DungeonRange() end
    -- Onyxia is level 63, and still for characters of level 60.
    return math.min(60, d.low or 1) <= high and (d.high or d.low or 1) >= low
end

-- Candidates of one source ("Bags", "Quests", "Dungeons") inside the level window.
-- Dungeons: low/high is the dungeon range; a drop counts when its dungeon overlaps the range (options.all: every
-- dungeon) and you can wear it by the top of the range. Returns entries, loading, state; state "missing" when
-- ForeverDB is not installed.
function GP.ReadCandidates(source, low, high, options)
    local entries, loading = {}, false
    local player = GP.Player()
    local professions = source ~= "Bags" and GP.Sim.Professions() or nil
    local function add(entry, ref)
        -- bound to its maker or only worn by a profession you do not have
        if professions and type(ref) == "number" and not GP.Sim.Allowed(ref, professions) then return end
        local item = itemData(ref)
        loading = loading or item.loading
        if item.name then
            entry.item = item
            entries[#entries + 1] = entry
        end
    end
    if source == "Bags" then
        local visited = {}
        for bag = 0, NUM_BAG_SLOTS or 4 do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local link = C_Container.GetContainerItemLink(bag, slot)
                if link and not visited[link] then
                    visited[link] = true
                    add({ source = source, key = link, bag = bag, bagSlot = slot }, link)
                end
            end
        end
        return entries, loading, "ready"
    end
    local rows = GP.Sources.Rows(player.class, player.faction, GP.settings.minChance, player.raceBit)
    if not rows then return entries, false, "missing" end
    local db = ForeverDB
    if source == "Crafted" then
        local cp = GP.CraftPilot()
        if not cp then return entries, false, "nocraftpilot" end
        GP.craftedRows = GP.craftedRows or GP.Sources.Crafted(cp.CatalogData, db, player.class)
        rows = GP.craftedRows
    elseif source == "Auction" then
        local price = GP.AuctionPrice
        if not GP.HasAuctionPrices() then return entries, false, "noauction" end
        GP.equipIndex = GP.equipIndex or GP.Sources.EquipIndex(db, player.class)
        for level = low, high do
            for _, itemID in ipairs(GP.equipIndex[level] or {}) do
                local value = price(itemID)
                if value and value > 0 then
                    add({ source = source, sourceID = "a" .. itemID, level = level, price = value,
                        row = { itemID = itemID, source = source, level = level, price = value },
                        key = "Auction:" .. itemID }, itemID)
                end
            end
        end
        return entries, loading, "ready"
    end
    -- The choice belongs to the quest page, the only one that shows it.
    local dungeonQuests = GP.settings.page == "quests" and GP.settings.dungeonQuests or "show"
    -- The catalog once, not per row (1.6.3: was asked thousands of times per page).
    local byName = source == "Dungeons" and select(2, GP.Catalog()) or nil
    for _, row in ipairs(rows) do
        local isDungeonQuest = row.dungeonQuest ~= nil
        local wanted = row.source ~= "Quests" or dungeonQuests == "show"
            or (dungeonQuests == "hide" and not isDungeonQuest) or (dungeonQuests == "only" and isDungeonQuest)
        local info = db.item[row.itemID]
        local required = info and info[3] or 0
        if wanted and row.exclusive and GP.Sources.Excluded(row) then wanted = false end
        if row.gone then wanted = false end
        local inWindow = (row.level or 0) >= low and (row.level or 0) <= high
        if source == "Dungeons" and row.source == source then
            inWindow = (options and options.all) or GP.DungeonInRange(byName[row.name], low, high)
        end
        if wanted and row.source == source and inWindow and required <= high
            and (source ~= "Quests" or not GP.Sources.QuestDone(row.sourceID)) then
            add({
                source = source, sourceID = row.sourceID, name = row.name, level = row.level, row = row,
                checked = source == "Dungeons" or nil,
                choiceGroup = row.choiceGroup, key = ("%s:%s:%d"):format(source, tostring(row.sourceID), row.itemID),
            }, row.itemID)
        end
    end
    return entries, loading, "ready"
end

local function bounded(value, fallback, lower, upper)
    value = tonumber(value)
    if not value or value ~= value then return fallback end
    return math.max(lower, math.min(upper, math.floor(value)))
end
local chances = { [0.01] = true, [0.02] = true, [0.05] = true, [0.1] = true }
local pages = { upgrades = true, route = true, quests = true, dungeons = true, raids = true, shop = true, auction = true, wishlist = true, bis = true, bags = true, gear = true, endgame = true, settings = true, help = true }
local function initialize()
    local player = GP.Player()
    local saved = type(GearPilotProSettings) == "table" and GearPilotProSettings or {}
    saved.below = bounded(saved.below, 2, 0, 10)
    saved.above = bounded(saved.above, 3, 0, 10)
    if type(saved.custom) == "table" then P.SetCustom(saved.custom) end
    saved.profile = P.Profile(saved.profile or P.defaultProfile[player.class]).key
    saved.minChance = chances[saved.minChance] and saved.minChance or 0.02
    saved.page = pages[saved.page] and saved.page or "upgrades"
    -- 3.8: the cockpit is the window now. Whoever knows the old one is told once how to get it back; the classic one stays.
    if saved.cockpitHint == nil then
        saved.cockpitHint = saved.layout == "wow"
        if saved.layout ~= "classic" then saved.layout = "cockpit" end
    end
    if saved.layout ~= "classic" and saved.layout ~= "wow" then saved.layout = "cockpit" end
    if saved.tooltip == nil then saved.tooltip = true end
    if saved.tooltipSpecs == nil then saved.tooltipSpecs = true end
    if saved.tooltipReasons == nil then saved.tooltipReasons = true end
    if saved.tooltipBiS == nil then saved.tooltipBiS = true end
    if saved.tooltipBiSOtherClasses == nil then saved.tooltipBiSOtherClasses = true end
    if saved.autoProfile == nil then saved.autoProfile = true end
    if saved.rewardHelp == nil then saved.rewardHelp = true end
    if saved.rollHelp == nil then saved.rollHelp = true end
    if saved.bisAlert == nil then saved.bisAlert = true end
    if type(saved.routeDetour) ~= "number" or saved.routeDetour < 0 or saved.routeDetour > 1 then saved.routeDetour = 0.3 end
    saved.include = type(saved.include) == "table" and saved.include or {}
    for _, source in ipairs(P.upgradeSources) do
        -- raids have their own pages, so they start switched off
        if saved.include[source[1]] == nil then saved.include[source[1]] = source[1] ~= "Raids" end
    end
    saved.views = type(saved.views) == "table" and saved.views or {}
    if saved.views.wishlist=="bis" then
        if saved.page=="wishlist" then saved.page="bis" end
        saved.views.wishlist=nil
    end
    saved.shopSource = saved.shopSource or "all"
    saved.weaponPool = saved.weaponPool == "all" and "all" or "own"
    saved.shopSort = (saved.shopSort == "price" or saved.shopSort == "value") and saved.shopSort or "gain"
    saved.shopMax = tonumber(saved.shopMax) or 0
    saved.slotFilter = type(saved.slotFilter) == "string" and saved.slotFilter or "all"
    saved.ahSort = (saved.ahSort == "price" or saved.ahSort == "value") and saved.ahSort or "gain"
    saved.ahMax = tonumber(saved.ahMax) or 0
    saved.ahAge = (saved.ahAge == "today" or saved.ahAge == "week") and saved.ahAge or "all"
    saved.chains = saved.chains == "started" and "started" or "all"
    saved.wishlist = type(saved.wishlist) == "table" and saved.wishlist or {}
    if saved.wishAlerts == nil then saved.wishAlerts = true end
    saved.bisTarget = (saved.bisTarget == "preraid" or saved.bisTarget == "raid") and saved.bisTarget or "now"
    if saved.bisGroup~=1 and saved.bisGroup~=2 then saved.bisGroup=nil end
    -- 2.0.1 offered WoWSims only on the BiS page. 2.1 applies the choice to every score.
    if saved.scoring == nil and saved.bisSource == "wowsims" then saved.scoring = "wowsims" end
    saved.bisSource = nil
    saved.scoring = saved.scoring == "wowsims" and "wowsims" or "gearpilot"
    if saved.minimap == nil then saved.minimap = true end
    if type(saved.custom) == "table" then P.SetCustom(saved.custom) end
    saved.questSort = (saved.questSort == "distance" or saved.questSort == "zone") and saved.questSort or "gain"
    saved.dungeonQuests = (saved.dungeonQuests == "hide" or saved.dungeonQuests == "only") and saved.dungeonQuests or "show"
    -- 1.0.2: own dungeon range, quests until grey, dungeons to go.
    saved.dungeonBelow = bounded(saved.dungeonBelow, 5, 0, 15)
    saved.dungeonAbove = bounded(saved.dungeonAbove, 3, 0, 15)
    saved.dungeonShow = saved.dungeonShow == "range" and "range" or "all"
    if saved.questsGrey == nil then saved.questsGrey = false end
    saved.togo = type(saved.togo) == "table" and saved.togo or {}
    if saved.togoAutoRemove == nil then saved.togoAutoRemove = false end
    if saved.mapReveal == nil then saved.mapReveal = true end
    -- 1.3.0 quest route
    saved.routeFocus = (saved.routeFocus == "xp" or saved.routeFocus == "gear") and saved.routeFocus or "balanced"
    saved.routeDungeon = saved.routeDungeon == true
    GearPilotProSettings = saved
    GP.settings = saved
end

-- Other addons ------------------------------------------------------------------------------------------------
-- Opens a recipe in CraftPilot: its profession, the recipe selected (as CraftPilot's own item database does).
-- Falls back to CraftPilot's item database for the product.
function GP.OpenRecipe(profession, recipeID, itemID)
    local cp = GP.CraftPilot()
    if not cp then return end
    if cp.OpenRecipe and pcall(cp.OpenRecipe, cp, profession, recipeID) then return end
    local ok = cp.ChangeView and cp.OpenTab and cp.db and cp.db.ui and pcall(function()
        cp:ChangeView(profession, false)
        cp.db.ui.selectedRecipes = cp.db.ui.selectedRecipes or {}
        cp.db.ui.selectedRecipes[profession] = recipeID
        cp:OpenTab("now")
    end)
    if not ok and cp.OpenItemInDB and itemID then pcall(cp.OpenItemInDB, cp, itemID) end
end

function GP.PlanCraftedUpgrade(profession, recipeID, itemID)
    local cp = GP.CraftPilot()
    if not (cp and cp.PlanExternalProduct) then return false end
    local ok, planned = pcall(cp.PlanExternalProduct, cp, "GearPilot", itemID, 1, profession, recipeID)
    return ok and planned == true
end

function GP.CraftPilot()
    local cp = rawget(_G, "CraftPilotPro")
    if type(cp) == "table" and type(cp.CatalogData) == "table" then return cp end
    return nil
end
-- Items CraftPilot keeps for plans, recipes and the raid stock.
function GP.Reserved()
    local cp = rawget(_G, "CraftPilotPro")
    if type(cp) ~= "table" or type(cp.ReservedItems) ~= "function" then return nil end
    local ok, items = pcall(cp.ReservedItems, cp)
    return ok and type(items) == "table" and items or nil
end
function GP.HasAuctionPrices()
    return type(Auctionator) == "table" and type(Auctionator.API) == "table" and type(Auctionator.API.v1) == "table"
        and type(Auctionator.API.v1.GetAuctionPriceByItemID) == "function"
end
function GP.AuctionPrice(itemID)
    if not GP.HasAuctionPrices() then return nil end
    local ok, value = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "GearPilot", itemID)
    return ok and type(value) == "number" and value or nil
end
-- Days since Auctionator last saw the price (newer Auctionator versions only).
function GP.AuctionAge(itemID)
    local api = GP.HasAuctionPrices() and Auctionator.API.v1
    if not (api and api.GetAuctionAgeByItemID) then return nil end
    local ok, value = pcall(api.GetAuctionAgeByItemID, "GearPilot", itemID)
    return ok and type(value) == "number" and value or nil
end
-- Search the open auction house for item names (Auctionator does the search).
function GP.SearchAuction(names)
    local api = GP.HasAuctionPrices() and Auctionator.API.v1
    if not (api and api.MultiSearchExact) then return false end
    return pcall(api.MultiSearchExact, "GearPilot", names)
end
function GP.AuctionHouseOpen()
    local frame = rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
    return frame and frame.IsShown and frame:IsShown() or false
end
-- Auction house page: every equippable item with an Auctionator price, required level from fromLevel to toLevel.
-- Returns entries, loading, state ("noauction" without Auctionator, "noprices" without any price).
function GP.AuctionCandidates(fromLevel, toLevel)
    local entries, loading = {}, false
    if not GP.HasAuctionPrices() then return entries, false, "noauction" end
    local db = GP.Sources.Database()
    if not db then return entries, false, "missing" end
    local player = GP.Player()
    GP.equipIndex = GP.equipIndex or GP.Sources.EquipIndex(db, player.class)
    local priced, professions = false, GP.Sim.Professions()
    for level = math.max(1, fromLevel), toLevel do
        for _, itemID in ipairs(GP.equipIndex[level] or {}) do
            local price = GP.AuctionPrice(itemID)
            if price and price > 0 then
                priced = true
                local allowed = GP.Sim.Allowed(itemID, professions)
                local item = allowed and itemData(itemID) or {}
                loading = loading or item.loading
                if item.name then
                    local age = GP.AuctionAge(itemID)
                    entries[#entries + 1] = { source = "Auction", sourceID = "a" .. itemID, level = level, price = price, age = age,
                        row = { itemID = itemID, source = "Auction", level = level, price = price, age = age },
                        key = "AH:" .. itemID, item = item }
                end
            end
        end
    end
    return entries, loading, priced and "ready" or "noprices"
end

-- Professions the character has, by CraftPilot key (blacksmithing, tailoring, ...).
local professionKeys = {
    [164] = "blacksmithing", [165] = "leatherworking", [197] = "tailoring", [202] = "engineering",
    [171] = "alchemy", [333] = "enchanting",
}
function GP.Professions()
    local known = {}
    if not (GetProfessions and GetProfessionInfo) then return known end
    for _, index in pairs({ GetProfessions() }) do -- pairs: the list has gaps
        if index then
            local ok, name, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, index)
            if ok and skillLine and professionKeys[skillLine] then known[professionKeys[skillLine]] = { name = name, rank = rank } end
        end
    end
    return known
end

-- Specialization from the game: retail-style specializations, otherwise the talent tree with most points.
-- Specialization index, role ("TANK", "HEALER", "DAMAGER") and primary stat (1 strength, 2 agility, 4 intellect).
-- Forever has these in C_SpecializationInfo; the old globals are only a fallback.
function GP.Specialization()
    local info = C_SpecializationInfo
    -- Forever: the column of the talent tree with the most points
    local _, class, classID = UnitClass("player")
    local config
    if info and info.GetCombatConfigIDForSpecGroup then
        local ok, id = pcall(info.GetCombatConfigIDForSpecGroup, GP.Profiles.ActiveGroup())
        config = ok and id or nil
    end
    if not config and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
        config = ok and id or nil
    end
    local tree, role = GP.Profiles.Tree(config, class)
    if tree then return tree, role end
    if not GP.Profiles.RealSpecializations(classID) then return nil end
    local get = info and info.GetSpecialization or GetSpecialization
    if get then
        local ok, spec = pcall(get)
        if ok and type(spec) == "number" and spec > 0 then
            local details = info and info.GetSpecializationInfo or GetSpecializationInfo
            if details then
                local found, _, _, _, _, role, primaryStat = pcall(details, spec)
                if found then return spec, role, primaryStat end
            end
            return spec
        end
    end
    if GetNumTalentTabs and GetTalentTabInfo then
        local best, most = nil, 0
        for tab = 1, GetNumTalentTabs() do
            local values = { pcall(GetTalentTabInfo, tab) }
            local points = type(values[4]) == "number" and values[4] or type(values[6]) == "number" and values[6] or 0
            if points > most then best, most = tab, points end
        end
        return best
    end
    return nil
end
function GP.ActiveProfile()
    local s = GP.settings
    if s.autoProfile then
        local player = GP.Player()
        local active = GP.Profiles.Active(player)
        if active then return active end
        return GP.Profiles.ForLevel(P.Profile(P.SpecProfile(player.class, GP.Specialization())), player.level)
    end
    return GP.Profiles.ForLevel(P.Profile(s.profile), GP.Player().level)
end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED",
    "BAG_UPDATE_DELAYED", "QUEST_TURNED_IN", "ITEM_DATA_LOAD_RESULT", "SKILL_LINES_CHANGED",
    "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "UPDATE_INSTANCE_INFO",
}) do
    events:RegisterEvent(event)
end
local talentEvents={ ACTIVE_TALENT_GROUP_CHANGED=true, PLAYER_SPECIALIZATION_CHANGED=true,
    TRAIT_CONFIG_UPDATED=true, TRAIT_CONFIG_LIST_UPDATED=true, PLAYER_TALENT_UPDATE=true }
for event in pairs(talentEvents) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg, success)
    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" or talentEvents[event]
        or event == "SKILL_LINES_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        GP.GearChanged()
    end
    if event=="PLAYER_LEVEL_UP" or event=="PLAYER_ENTERING_WORLD" or talentEvents[event] then
        GP.Profiles.Clear()
    end
    if event == "BAG_UPDATE_DELAYED" then GP.TooltipChanged() end
    if event == "QUEST_TURNED_IN" then GP.BisPlans.ClearCache() end
    if event == "ADDON_LOADED" then
        if arg ~= addonName then return end
        initialize()
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if not pending[arg] then return end
        pending[arg] = nil
        if not success then missing[arg] = true end
        -- Items arrive in bursts of hundreds: one redraw a second instead of one every few items (1.7.1).
        if GP.ScheduleRefresh then GP.ScheduleRefresh(1) end
        return
    elseif event == "UPDATE_INSTANCE_INFO" then
        GP.RaidPrep.Ready()
    end
    if event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_EQUIPMENT_CHANGED" or event=="ACTIVE_TALENT_GROUP_CHANGED"
        or event=="PLAYER_SPECIALIZATION_CHANGED" then GP.BisPlans.Capture() end
    -- The BiS page follows the build you switch to. Picking the other build only holds until the next switch.
    if event=="ACTIVE_TALENT_GROUP_CHANGED" and GP.settings then GP.settings.bisGroup=nil end
    if GP.ScheduleRefresh then GP.ScheduleRefresh() end
end)

SLASH_GEARPILOTPRO1 = "/gpp"
SLASH_GEARPILOTPRO2 = "/gearpilotpro"
SlashCmdList.GEARPILOTPRO = function(text)
    local command, rest = (text or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = (command or ""):lower()
    if (command == "ep" or command == "xp") and tonumber(rest) then
        GP.QuestXP.Test(tonumber(rest))
        return
    end
    if command == "speicher" or command == "memory" or command == "mem" then
        GP.Diagnostics.StartMemoryWatch(tonumber(rest) or 60)
        return
    end
    if command == "tracker" or command == "route" then
        GP.Tracker.Toggle()
        return
    end
    if command == "chain" or command == "quest" then
        GP.ChainTracker.Toggle()
        return
    end
    if GP.Toggle then GP.Toggle() end
end

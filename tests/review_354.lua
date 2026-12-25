-- 3.5.4: every mistake found in the review of 3.5.3 stays fixed. The whole addon runs against a small fake world.
local function noop() end
local frames, methods = {}, {}
local api = { __index = function(_, key) return methods[key] or (key:match("^[A-Z]") and noop or nil) end }
function CreateFrame(_, name, parent)
    local frame = setmetatable({ text = "", parent = parent, scripts = {}, events = {} }, api)
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end
methods.CreateTexture = methods.CreateFontString
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:GetWidth() return 300 end
function methods:GetHeight() return 360 end
function methods:GetFrameLevel() return 1 end
function methods:GetStringHeight() return 15 end
function methods:GetStringWidth() return 60 end
function methods:SetText(value) self.text = value end
function methods:GetText() return self.text end
function methods:SetShown(on) self.hidden = not on end
function methods:Show() self.hidden = false end
function methods:Hide() self.hidden = true end
function methods:IsShown() return not self.hidden end
function methods:SetFontString(font) self.font = font end
function methods:GetFontString() return self.font end
function methods:SetWidth() end
function methods:GetVerticalScroll() return 0 end
UIParent, Minimap = CreateFrame("Frame"), CreateFrame("Frame")
GameTooltip = CreateFrame("Frame")
UISpecialFrames, SlashCmdList = {}, {}
CreateFont = function() return setmetatable({}, api) end
tinsert, unpack = table.insert, unpack or table.unpack

local level, class, locale = 60, "ROGUE", "enUS"
GetLocale = function() return locale end
UnitLevel = function() return level end
UnitClass = function() return class, class end
UnitRace = function() return "Human", "Human", 1 end
UnitFactionGroup = function() return "Alliance" end
UnitPosition = function() return 0, 0, 0, 0 end
InCombatLockdown = function() return false end
GetTime = os.clock
C_Timer = { After = noop }
TomTom, GetNumSkillLines, GetSkillLineInfo, GetCoinTextureString = nil, nil, nil, nil
local done, inLog, complete, objectives = {}, {}, {}, {}
C_QuestLog = { IsOnQuest = function(id) return inLog[id] == true end, IsComplete = function(id) return complete[id] == true end,
    IsQuestFlaggedCompleted = function(id) return done[id] == true end, GetQuestObjectives = function(id) return objectives[id] or {} end }
CreateVector2D = function(x, y) return { x = x, y = y } end
UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end }
local way
C_Map = {
    GetMapPosFromWorldPos = function(continent, pos) if continent < 2 then return 1000 + continent, { x = pos.x / 10000, y = pos.y / 10000 } end end,
    GetWorldPosFromMapPos = function(map, pos) return map - 1000, { x = pos.x * 10000, y = pos.y * 10000 } end,
    CanSetUserWaypointOnMap = function() return true end, SetUserWaypoint = function(point) way = point end,
    ClearUserWaypoint = function() way = nil end, GetMapInfo = function(map) return { name = "Map " .. map } end,
}
GearPilotProSettings, GearPilotProCache = nil, nil

local GP, shipped = {}, shippedfile or loadfile
for line in io.lines("GearPilotPro/GearPilotPro.toc") do
    local file = line:match("^([^#]+%.lua)%s*$")
    if file then assert(shipped("GearPilotPro/" .. file:gsub("\\", "/")))("GearPilotPro", GP) end
end
for _, frame in ipairs(frames) do
    if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", "GearPilotPro") end
end
local P, S, QR = GP.Planner, GP.Sources, GP.QuestRoute

-- Enchants: every simulated one has its entry, and only those for the weapon in hand are shown -------------------
for name, tree in pairs(GP.SimRanks.trees) do
    for _, faction in ipairs({ "Alliance", "Horde" }) do
        for phase, list in pairs(tree[faction] or {}) do
            for slot, flat in pairs(list.enchants or {}) do
                for i = 1, #flat, 2 do assert(GP.Enchants.list[flat[i]], name .. " " .. phase .. " slot " .. slot .. ": enchant " .. flat[i]) end
            end
        end
    end
end
assert(GP.Enchants.list[256313].slots[1] == "WEAPON", "+15 strength goes onto every weapon")
GP.Enchants.list[1] = { name = "Two-hander", effect = 11, slots = { "2HWEAPON" }, stats = { STR = 9 }, damage = 0 }
GP.Enchants.list[2] = { name = "Any weapon", effect = 12, slots = { "WEAPON" }, stats = { STR = 5 }, damage = 0 }
local A, simulated = GP.EnchantAdvice, GP.EnchantAdvice.Simulated
A.Simulated = function() return { { key = 1, loss = 0 }, { key = 2, loss = 3 } } end
local oneHand = { id = 5, equip = "INVTYPE_WEAPON", classID = 2, subclassID = 7, stats = { STR = 1 }, link = "item:5:12:0" }
local ranked = A.Ranked(16, oneHand, { STR = 1 })
assert(#ranked == 1 and ranked[1].key == 2 and ranked[1].loss == 0, "no two-hand enchant for a one-hander, the next one counts as best")
A.Simulated = simulated

-- Professions: goggles and dynamite -------------------------------------------------------------------------------
local skills = {}
GetProfessions = function() return nil, skills[1] and 2 or nil end
GetProfessionInfo = function() return "Skill", nil, skills[2], 300, 0, 0, skills[1] end
local goggles
for id, gate in pairs(GP.SimRanks.gates) do if gate[1] == "wear" and gate[2] == 202 and gate[3] > 100 then goggles = id break end end
local item = { id = goggles, equip = "INVTYPE_HEAD", classID = 4, subclassID = 1, stats = { AGI = 5 } }
assert(P.Compare(item, {}, { AGI = 1 }, "ROGUE", 60).usable == false, "engineering goggles in the bags need engineering")
assert(GP.Sim.NeedText(goggles):find("Engineering", 1, true))
skills = { 202, 300 }
assert(P.Compare(item, {}, { AGI = 1 }, "ROGUE", 60).usable and not GP.Sim.NeedText(goggles))
assert(GP.Professions().engineering, "a profession behind an empty place counts")
local function explosives()
    local rows = GP.Sim.Consumables("HUNTER", "Beast Mastery", "Horde", "pre").explosive or {}
    for _, row in ipairs(rows) do if row.id == 18641 then return rows, true end end
    return rows, false
end
assert(select(2, explosives()), "engineers get the dynamite")
skills = {}
local rows, dynamite = explosives()
assert(not dynamite and (not rows[1] or rows[1].change == 0), "nobody else does, and the next best leads")

-- Numbers, attack power of forms, goals of tanks, swapped rings -----------------------------------------------------
assert(P.Weight({ bisSpec = "Guardian", AP = .3 }, "FORM_AP") == .3 and P.Weight({ bisSpec = "Restoration", AP = .3 }, "FORM_AP") ~= .3)
local ringA, ringB = { item = { id = 1 } }, { item = { id = 2 } }
assert(GP.BisPlans.Status(ringB, { id = 2 }, { [11] = { ringA }, [12] = { ringB } }, 11) == "BIS equipped", "the second ring in the first slot is as good")

-- The public lists answer nonsense with nil --------------------------------------------------------------------------
assert(GearPilotAPI.GetRanks() == nil and GearPilotAPI.GetRanks("SHAMAN", "Foo", "Enhancement") == nil)
assert(GearPilotAPI.GetRanks(true, {}, 5) == nil and GearPilotAPI.GetRanks("SHAMAN", "Horde", "Enhancement"))
assert(GearPilotAPI.GetOutfit("SHAMAN", "Horde", "Enhancement") == nil and GearPilotAPI.GetOutfit("SHAMAN", nil, "Enhancement", "pre") == nil)
for phase, slots in pairs({ all = GearPilotAPI.GetRanks("DRUID", "Horde", "Restoration") }) do
    for slot, lists in pairs(slots) do
        for _, list in pairs(lists) do
            for _, id in ipairs(list) do assert(GP.Sim.Allowed(id, {}), phase .. " " .. slot .. ": profession item " .. id) end
        end
    end
end

-- A set for several classes belongs to each of them
local setID = next(GP.ItemSetData.sets)
GP.ItemSetData.sets = { [setID] = { name = "Shared", tier = "0", items = { 7 }, bonuses = {} } }
local realItem, listed = GP.ItemData, GP.Stats.ClassListed
GP.ItemData = function() return { id = 7, classes = "Mage, Warlock" } end
GP.Stats.ClassListed = function(_, who) return who == "MAGE" or who == "WARLOCK" end
assert(#GP.Endgame.Sets("0", "MAGE") == 1 and #GP.Endgame.Sets("0", "WARLOCK") == 1 and #GP.Endgame.Sets("0", "ROGUE") == 0)
GP.ItemData, GP.Stats.ClassListed = realItem, listed

-- Money and weapon skills with the functions the game has now --------------------------------------------------------
C_CurrencyInfo = { GetCoinTextureString = function(copper) return copper .. " coins" end }
assert(GP.Money(12345) == "12345 coins")
C_CurrencyInfo = nil
assert(GP.Money(12345) == "1g 23s 45c")
C_SkillInfo = { GetSkillLineInfoByID = function(line) if line == 173 then return { skillID = 173, name = "Dagas", rank = 5, maxRank = 300 } end end }
assert(GP.Skills.Note({ classID = 2, subclassID = 15, equip = "INVTYPE_WEAPON" }):find("Dagas", 1, true), "skills are found in every language")
C_SkillInfo = nil

-- One goal per slot, also while the new item is loading ----------------------------------------------------------------
local itemData = GP.ItemData
GP.ItemData = function(id) return id == 21 and { id = 21, name = "Helm", equip = "INVTYPE_HEAD", stats = {} } or { id = id, loading = true } end
C_Item = { GetItemInfoInstant = function(id) return id, "Armor", "Cloth", "INVTYPE_HEAD" end }
GP.settings.wishlist = { [21] = { goal = true }, [22] = {} }
GP.Wish.SetGoal(22, true)
assert(GP.settings.wishlist[22].goal and not GP.settings.wishlist[21].goal)
GP.ItemData, C_Item = itemData, nil

-- Quests -------------------------------------------------------------------------------------------------------------
level = 30
local db = { item = {}, rew = {}, drop = {}, vend = {}, quest = {}, qx = {}, qg = {}, qe = {}, qrw = {}, npc = {}, obj = {}, spw = {}, spm = {},
    qflag = {}, area = { [1] = { "Zone" } }, dng = { [2] = { "Deep Mine", 1, { 1001, 500, 600 } } } }
ForeverDB = db
GP.ReadGear = function() return {} end
local function quest(id, x, fields)
    fields = fields or {}
    db.quest[id] = { "Quest " .. id, 30, 25 }
    db.qx[id] = { [2] = fields.class, [3] = fields.one, [4] = fields.all, [5] = fields.exclusive, [8] = fields.npc, [9] = fields.object, [11] = fields.zone or 1 }
    db.qg[id], db.qe[id] = { "c" .. id }, { "c" .. (id + 500) }
    db.npc[id], db.npc[id + 500] = { "Giver " .. id }, { "Ender " .. id }
    if x then db.spw["c" .. id], db.spw["c" .. (id + 500)] = { { 0, x, x } }, { { 0, x + 5, x + 5 } } end
    db.qrw[id] = { 0, 1000 }
end
local function plan() QR.Invalidate(); return QR.Current() end
local function inPlan(id) for _, q in ipairs(plan().quests) do if q.id == id then return true end end return false end

-- a warrior's and a rogue's way into the same quest; the one in the log goes first
quest(10, 100, { class = 1 }); quest(11, 200, { class = 8 }); quest(12, 300, { class = 8 }); quest(13, 400, { one = { 10, 11, 12 } })
local chain = GP.Route.Chain(13)
assert(#chain == 2 and chain[1].id == 11, "the prerequisite of your class")
inLog[12] = true
chain = GP.Route.Chain(13)
assert(chain[1].id == 12, "the one you have taken already")
assert(chain[GP.Route.NextNeeded(chain)].id == 12 and GP.Route.NextGiver(chain) == nil, "finish it before you go to the next giver")
assert(#GP.Togo.NextSteps({ { id = 13 } }) == 0)
complete[12] = true
GP.Route.ToGiver(12)
assert(math.abs(way.x - .0305) < 1e-9, "a finished quest leads to its turn-in")
local points
GP.Map.Show = function(_, list) points = list end
GP.Map.Chain(13)
assert(math.abs(points[1].x - .0305) < 1e-9 and points[1].kind == "active", "so does the map of the chain")
inLog[12], complete[12] = nil, nil

-- givers known only as a point on a zone map, and repeatable turn-ins
quest(20); db.spm.c20, db.spm.c520 = { [1000] = { 50, 60 } }, { [1000] = { 50, 60 } }
quest(21, 100); db.qflag[21] = "p"
assert(inPlan(20) and not inPlan(21))

-- objectives in another language: by their kind and order
quest(30, 100, { object = { 71, 72 } })
db.obj = { [71] = { "Old Crate" }, [72] = { "Rusty Barrel" } }
inLog[30] = true
objectives[30] = { { text = "Alte Kiste: 1/1", type = "object", finished = true }, { text = "Rostiges Fass: 0/1", type = "object", finished = false } }
local task = { quest = { id = 30 }, ref = "o71", label = "Old Crate" }
assert(QR.ObjectiveState(task) == true)
task.ref, task.label = "o72", "Rusty Barrel"
assert(QR.ObjectiveState(task) == false)
inLog[30] = nil

-- a step inside a dungeon leads to its entrance, and the route takes over from an older chain
db.quest, db.qx = {}, {}
quest(40, 100, { zone = 2, npc = { 41 } })
db.npc[41], db.spw.c41 = { "Foreman" }, { { 36, -60, -800 } }
inLog[40] = true
objectives[40] = { { text = "Foreman slain: 0/1", type = "monster", finished = false } }
GP.Route.queue = { { id = 99 } }
QR.Invalidate(); QR.Follow(true, true)
assert(way.map == 1001 and way.x == .5 and way.y == .6 and GP.Route.queue == nil)
QR.Follow(false)
inLog[40] = nil

-- quests you cannot get any more
db.quest, db.qx = {}, {}
quest(50, 100); quest(51, 100, { exclusive = { 52 } }); quest(52, 100)
db.qflag[50], done[52] = "u", true
local open = GP.Togo.Quests({ name = "Deep Mine", quests = { 50, 51, 52 } })
assert(#open == 1 and open[1].id == 52, "neither the one that is not in the game nor the other choice")
db.rew[900], db.item[900] = { 50 }, { "Ring" }
assert(#S.ItemSources(db, 900, { faction = "Alliance", raceBit = 1, class = "ROGUE" }) == 0)
assert(GP.Route.QuestAccess(50) == "Not in the game at the moment")

-- experience a level 60 character was told says nothing about a level 30 one
quest(60, 100)
GearPilotProCache = { quests = { [60] = { xp = 0, money = 500, level = 60 } } }
assert(GP.QuestXP.Get(60, 30).xp == 1000)
-- using the game's world map from an addon taints it: no file of ours may touch it
do
    local files = 0
    for entry in io.lines("GearPilotPro/GearPilotPro.toc") do
        local file = entry:match("^([^#%s].-%.lua)%s*$")
        if file then
            file = "GearPilotPro/" .. file:gsub("\\", "/")
            files = files + 1
            for line in io.lines(file) do
                local code = line:gsub("%-%-.*", "")
                assert(not (code:find("WorldMapFrame", 1, true) or code:find("ToggleWorldMap", 1, true)
                    or code:find("OpenWorldMap", 1, true)), file .. " uses the world map: " .. line)
            end
        end
    end
    assert(files > 5, "files read from the TOC")
end
print("PASS: 3.5.4 review: enchants per weapon, professions, public lists, one goal per slot, quest chains, route and map")

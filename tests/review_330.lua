-- 3.3.0: hit caps of casters, shooters and weapons, block value, Spanish tooltips, quest chains that share a title,
-- one name per dungeon and the route with class quests.
local GP = { settings = {}, selected = {} }
GP.L = function(s) return s end
local savedFrame, savedItem, savedTip = CreateFrame, C_Item, C_TooltipInfo
for _, file in ipairs({ "Stats", "Planner", "Profiles", "Leveling", "Sources", "QuestRoute" }) do
    assert(loadfile("GearPilotPro/" .. file .. ".lua"))("GearPilotPro", GP)
end
local P, S, T = GP.Planner, GP.Sources, GP.Stats
local function near(a, b, text) assert(math.abs(a - b) < 1e-6, (text or "") .. " got " .. a) end
local function item(id, stats, equip, classID, subclassID)
    return { id = id, link = "item:" .. id, stats = stats, equip = equip, classID = classID or 4, subclassID = subclassID or 1, minLevel = 20 }
end

-- A two-hander against a worn one: both lose the hit beyond the cap.
local melee = P.Profile("melee-str")
local worn = { [1] = item(1, { HIT = 8 }, "INVTYPE_HEAD"), [16] = item(2, { DPS = 60, HIT = 1 }, "INVTYPE_2HWEAPON", 2, 8) }
local sword = item(3, { DPS = 61, HIT = 1 }, "INVTYPE_2HWEAPON", 2, 8)
near(P.Compare(sword, worn, melee, "WARRIOR", 60).gain, 7, "One more point of weapon damage is an upgrade,")

-- Casters: "hit with spells and attacks" counts towards 16 %, together with spell hit.
local mage = { archetype = "caster", SP = 1, HIT = 8, SHIT = 8 }
local robe = item(4, { HIT = 1 }, "INVTYPE_CHEST")
near(P.WastedHit(robe, { [1] = item(5, { HIT = 8 }, "INVTYPE_HEAD") }, mage, "MAGE", 60, 5), 0, "Eight percent is not the cap for spells,")
near(P.WastedHit(robe, { [1] = item(5, { HIT = 8 }, "INVTYPE_HEAD"), [2] = item(6, { SHIT = 8 }, "INVTYPE_NECK", 4, 0) }, mage, "MAGE", 60, 5), 8, "Sixteen is,")
near(P.WastedHit(robe, { [1] = item(5, { HIT = 3 }, "INVTYPE_HEAD") }, mage, "MAGE", 40, 5), 8, "Three while leveling,")
-- Two swords do not make a hunter miss with the bow.
local hands = { [1] = item(5, { HIT = 8 }, "INVTYPE_HEAD"), [16] = item(7, {}, "INVTYPE_WEAPON", 2, 7), [17] = item(8, {}, "INVTYPE_WEAPON", 2, 7) }
near(P.WastedHit(robe, hands, P.Profile("ranged"), "HUNTER", 60, 5), 10)
near(P.WastedHit(robe, hands, P.Profile("melee-agi"), "ROGUE", 60, 5), 0)

-- The boss at the end stands above the range of his dungeon.
local drop = item(9, { STR = 50 }, "INVTYPE_LEGS"); drop.minLevel = 57
local options = { level = 60, below = 2, above = 3, profile = melee, class = "WARRIOR" }
assert(#P.Recommend({ { key = "a", source = "Dungeons", level = 62, checked = true, item = drop } }, {}, options) == 1, "Baron Rivendare has loot")
assert(#P.Recommend({ { key = "a", source = "Quests", level = 62, item = drop } }, {}, options) == 0)

-- The same weapon in both hands, unless it exists once.
local function pick(slot, weapon, source) return { slot = slot, item = weapon, entry = { source = source } } end
local blade = item(10, {}, "INVTYPE_WEAPON", 2, 7); blade.unique = false
assert(P.BisCompatible(pick(16, blade, "Dungeons"), pick(17, blade, "Dungeons")))
assert(not P.BisCompatible(pick(16, blade, "Quests"), pick(17, blade, "Quests")), "A reward comes once")
blade.unique = true
assert(not P.BisCompatible(pick(16, blade), pick(17, blade)))

-- Tooltip lines
local function line(text, key, value)
    local k, v = T.ParseLine(text)
    assert(k == key and (value == nil or v == value), text .. ": " .. tostring(k) .. " " .. tostring(v))
end
line("42 Block", "BLOCKVAL", 42); line("42 Blocken", "BLOCKVAL", 42); line("42 Bloqueo", "BLOCKVAL", 42)
line("Equip: Increases your chance to block attacks with a shield by 2%.", "BLOCK", 2)
line("Anlegen: Erhöht Eure Chance, Angriffe mit einem Schild zu blocken, um 2%.", "BLOCK", 2)
line("Equip: Increases the block value of your shield by 10.", "BLOCKVAL", 10)
line("Equipar: Aumenta el daño y la sanación de los hechizos y los efectos mágicos hasta en 12 p.", "SP", 12)
line("Equipar: Aumenta la sanación de los hechizos y los efectos hasta en 22 p.", "HEAL", 22)
line("Equipar: Aumenta el daño que infligen los hechizos y efectos de Fuego hasta en 14 p.", "SCHOOL_FIRE", 14)
line("Equipar: Restaura 4 p. de maná cada 5 s.", "MP5", 4)
line("Equipar: +20 p. de poder de ataque.", "AP", 20)
line("Equipar: +24 p. de poder de ataque a distancia.", "RAP", 24)
line("Equipar: Mejora tu probabilidad de conseguir un golpe crítico en un 1%.", "CRIT", 1)
line("Equipar: Mejora tu probabilidad de conseguir un golpe crítico con hechizos en un 1%.", "SCRIT", 1)
line("Equipar: Mejora tu probabilidad de golpear en un 1%.", "HIT", 1)
line("Equipar: Aumenta tu probabilidad de esquivar un ataque en un 1%.", "DODGE", 1)
line("Uso: Restaura 500 p. de maná.", nil)
line("Equipar: Cuando recibes daño, restaura 10 p. de maná.", nil)

-- The class line counts every time, not only when the item is read first.
C_Item = { GetItemStats = function() return {} end }
C_TooltipInfo = { GetHyperlink = function() return { lines = { { leftText = "Belt" }, { leftText = "Classes: Priest, Warlock" } } } end }
for _ = 1, 2 do
    local belt = item(11, nil, "INVTYPE_WAIST")
    belt.stats = T.Read("item:11", belt)
    assert(belt.classes and belt.classes.Priest and not P.CanUse(belt, "MAGE", 60), "Not for mages")
end

-- Steps of one chain share a title and are still different quests.
local twins = S.Twins({ quest = { [932] = { "Twisted Hatred" }, [98403] = { "Twisted Hatred" }, [286] = { "Return" }, [98189] = { "Return" } },
    qx = { [98403] = { nil, nil, { 500 } }, [500] = { nil, nil, nil, { 932 } } } })
assert(not twins[932] and not twins[98403] and twins[286][1] == 98189)

-- One dungeon, one name
local att = S.AttIndex({ instances = { { id = 2000, name = "Barrow Deeps", raid = true }, { id = 5, name = "The Deadmines" } } })
assert(S.PlaceName("The Barrow Deeps", att) == "Barrow Deeps" and S.PlaceName("The Deadmines", att) == "The Deadmines"
    and S.PlaceName("The Stockade", att) == "The Stockade")

-- Class quests join your own route, and only yours.
local QR = GP.QuestRoute
local db = { quest = { [1] = { "Call", 20, 18 }, [2] = { "Errand", 20, 18 } }, qx = { [1] = {}, [2] = {} },
    qg = {}, qe = {} }
db.qx[1][11], db.qx[2][11] = -82, 17
local ctx = { class = "SHAMAN", faction = "Horde", level = 20, grey = 13, done = function() return false end, active = function() return false end }
assert(not QR.Available(db, 1, ctx) and QR.Available(db, 2, ctx))
ctx.picked = { [1] = true }
assert(QR.Available(db, 1, ctx) and QR.Outside(db, 1, ctx) and not QR.Outside(db, 2, ctx))

-- Second review ------------------------------------------------------------------------------------------------------
-- Damage on a block is no chance to block; procs and conditions are no permanent values, what stands before them is.
line("Equip: Deals 25 damage every time you block.", nil)
line("Equip: Chance on landing a damaging spell to deal 100 Shadow damage.", nil)
line("Equip: Increases damage done to Undead by magical spells and effects by up to 46.", nil)
line("Equip: Increases your pet's critical strike chance by 2%.", nil)
line("Equip: +30 Attack Power, doubled against Mechanical units.", "AP", 30)
line("Equip: Increases spell damage and healing by up to 18. Grants an additional 18 against Demons.", "SP", 18)
line("Anlegen: Erhöht Eure Heilungsmacht um 90, solange Ihr Euch in Hyjal befindet.", nil)
line("Anlegen: Erhöht Eure Chance, einem Angriff auszuweichen, um 1%.", "DODGE", 1)
line("Equip: +140 Attack Power in Cat, Bear, and Dire Bear forms only.", "FORM_AP", 140)
assert(P.Weight({ AP = .5, bisSpec = "Feral Combat" }, "FORM_AP") == .5 and not P.Weight({ AP = .5 }, "FORM_AP"))

-- Pawn scales: percent in the Classic ones, points of rating in those of WoWSims
near(P.ParsePawn('( Pawn: v1: "x": Strength=1, CritRating=0.72 )').CRIT, .72 * 14)
near(P.ParsePawn('( Pawn: v1: "x": Strength=2, CritRating=20 )').CRIT, 10)

-- Quests of raids that are not there, and what builds on them
local raidDb = { quest = {}, qx = { [10] = {}, [11] = { nil, nil, { 10 } }, [12] = {}, [13] = {}, [14] = {} }, qflag = { [13] = "u" },
    drop = { [500] = { 99, 100 }, [501] = { 98, 100 } }, spw = { c99 = { { 531, 1, 1 } }, c98 = { { 429, 1, 1 } } }, npc = {} }
raidDb.qx[10][18], raidDb.qx[12][10], raidDb.qx[14][19] = 500, { 501 }, { 910, 0 }
assert(S.QuestGone(raidDb, 10) and S.QuestGone(raidDb, 11) and not S.QuestGone(raidDb, 12) and S.QuestGone(raidDb, 13) and S.QuestGone(raidDb, 14))

-- What the route leaves out: events, letters to finished quests, missing reputation and professions
local function try(detail, flag, extra)
    local one = { quest = { [1] = { "x", 20, 18 }, [2] = { "y", 20, 18 } }, qx = { [1] = detail }, qflag = { [1] = flag } }
    detail[11] = 17
    local c = { class = "SHAMAN", faction = "Horde", level = 20, grey = 13, done = function(id) return id == 2 end, active = function() return false end }
    for key, value in pairs(extra or {}) do c[key] = value end
    return QR.Available(one, 1, c)
end
assert(try({}) and not try({}, "eH"))
assert(not try({ [6] = 2 }) and try({ [6] = 3 }))
assert(not try({ [19] = { 529, 21000 } }, nil, { standing = function() return 3000 end }) and try({ [19] = { 529, 3000 } }, nil, { standing = function() return 3000 end }))
assert(not try({ [14] = { 165, 10 } }, nil, { skill = function() return 0 end }) and try({ [14] = { 165, 10 } }, nil, { skill = function() return 10 end }))

CreateFrame, C_Item, C_TooltipInfo = savedFrame, savedItem, savedTip
print("PASS: 3.3.0 hit caps, block value, Spanish lines, quest chains, dungeon names and class quests in the route")

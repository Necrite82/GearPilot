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

CreateFrame, C_Item, C_TooltipInfo = savedFrame, savedItem, savedTip
print("PASS: 3.3.0 hit caps, block value, Spanish lines, quest chains, dungeon names and class quests in the route")

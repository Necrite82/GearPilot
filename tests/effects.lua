-- Trinkets with an effect: read from the tooltip, judged by the simulated fights.
local GP = {}
for _, file in ipairs({ "Locale", "Stats", "Planner", "SimRanks" }) do
    assert(loadfile("GearPilotPro/" .. file .. ".lua"))("GearPilotPro", GP)
end
local Stats, Sim = GP.Stats, GP.Sim
GP.settings = {}
assert(Stats.HasEffect({ "+13 Feuerwiderstand", "Anlegen: Bei Nahkampf- und Distanzangriffen besteht eine Chance, 114 bis 172 Feuerschaden zu verursachen." }))
assert(Stats.HasEffect({ "Equip: Improves your chance to get a critical strike by 1%.", "Use: Marks your target and increases your critical strike chance by 5% for 20 sec." }))
assert(Stats.HasEffect({ "Uso: Restaura 500 p. de salud." }))
assert(not Stats.HasEffect({ "+12 Beweglichkeit", "Anlegen: +24 Angriffskraft.", "Anlegen: Verbessert Eure Trefferchance um 1,0%.", "Benötigt Stufe 60" }))
assert(not Stats.HasEffect({}) and not Stats.HasEffect(nil))

-- the trinkets of a hunter as they stood on 2026-12-27
local bm = { pre = { [13] = { 16022, .41, 13965, 0, 22321, 0, 10455, -.27, 280065, -.32, 19120, -.33 } },
    raid = { [13] = { 16022, .27, 13965, 0, 22321, 0, 10455, -.37, 280065, -.4, 278975, -.45 } } }
local survival = { pre = { [13] = { 22321, 0, 19289, 0, 13965, -.19 } }, raid = { [13] = { 22321, 0, 19289, 0, 13965, -.38 } } }
GP.SimRanks = { gates = { [16022] = { "wear", 202, 260 } }, trees = {
    ["HUNTER:Beast Mastery"] = { Horde = bm }, ["HUNTER:Survival"] = { Horde = survival } } }
local heart, breadth = { id = 22321, quality = 3 }, { id = 13965, quality = 3 }
local rune, tooth = { id = 19120, quality = 2 }, { id = 19992, quality = 3 }
local raid = { id = 1, quality = 4 }
for _, item in ipairs({ heart, breadth }) do
    for _, worn in ipairs({ rune, tooth }) do
        for _, spec in ipairs({ "Beast Mastery", "Survival" }) do
            assert(Sim.Judge("HUNTER", spec, "Horde", 13, item, worn) == 1, item.id .. " beats " .. worn.id .. " for " .. spec)
            assert(Sim.Judge("HUNTER", spec, "Horde", 13, worn, item) == -1)
        end
    end
end
assert(Sim.Judge("HUNTER", "Beast Mastery", "Horde", 13, heart, breadth) == 0)
assert(Sim.Judge("HUNTER", "Beast Mastery", "Horde", 13, { id = 2, quality = 2 }, tooth) == nil, "nothing is known about two items outside the lists")
assert(Sim.Judge("HUNTER", "Beast Mastery", "Horde", 13, rune, tooth) == 1, "the rune is the last one in the list")
assert(Sim.Judge("HUNTER", "Beast Mastery", "Horde", 13, heart, heart) == 0)

-- a list before raids says nothing about raid loot, and nothing about PvP items that are switched off
GP.SimRanks = { gates = {}, pvp = { [70] = true }, trees = { ["MAGE:Fire"] = { Horde = {
    pre = { [13] = { 50, 0, 51, -1 } }, raid = { [13] = { 60, 0 } } } } } }
local function ask(new, worn) return Sim.Judge("MAGE", "Fire", "Horde", 13, new, worn) end
assert(ask({ id = 50, quality = 3 }, { id = 51, quality = 3 }) == 1)
assert(ask({ id = 50, quality = 3 }, { id = 52, quality = 3 }) == 1)
assert(ask({ id = 50, quality = 3 }, raid) == nil and ask(raid, { id = 50, quality = 3 }) == nil)
assert(ask({ id = 60, quality = 4 }, raid) == 1)
assert(ask({ id = 60, quality = 4 }, { id = 70, quality = 3 }) == 1)
GP.settings.pvpItems = "without"
assert(ask({ id = 60, quality = 4 }, { id = 70, quality = 3 }) == nil)
print("PASS: trinkets with an effect are judged by the simulated fights")

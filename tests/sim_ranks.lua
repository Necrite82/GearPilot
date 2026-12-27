-- Ranks from simulated fights: professions, loss in percent, tooltip index, public list and the BiS page.
local GP, shipped = {}, shippedfile
GP.L = function(s) return s end
for _, file in ipairs({ "Stats", "Planner", "Profiles", "Data/SimRanks", "SimRanks" }) do
    assert(loadfile("GearPilotPro/" .. file .. ".lua"))("GearPilotPro", GP)
end
GP.BiSData = { date = "x", profiles = { { "SHAMAN", "Enhancement" }, { "SHAMAN", "Restoration" } },
    Horde = { [902] = { { 1, 1, 3, 0 }, { 2, 1, 1, 0 } } } }
assert(loadfile("GearPilotPro/BiSRanks.lua"))("GearPilotPro", GP)
local Sim, api = GP.Sim, GearPilotAPI
local known = {}
GetProfessions = function() return known[1] and 1, nil, nil, nil, known[2] and 2 end
GetProfessionInfo = function(i) return "Profession", nil, known[i][2], 300, 0, 0, known[i][1] end
local player = { class = "SHAMAN", faction = "Horde", level = 60 }

assert(Sim.Has("SHAMAN", "Enhancement", "Horde") and not Sim.Has("SHAMAN", "Enhancement", "Alliance"))
local rows = Sim.Slot("SHAMAN", "Enhancement", "Horde", "preraid", 1)
assert(rows[1].id == 902 and rows[1].loss == 0 and rows[2].loss == 1 and #rows == 4, "Goggles are out without Engineering")
known = { { 202, 200 } }
assert(Sim.Slot("SHAMAN", "Enhancement", "Horde", "pre", 1)[1].id == 902, "The skill must be high enough to wear them")
known = { { 202, 225 } }
rows = Sim.Slot("SHAMAN", "Enhancement", "Horde", "pre", 1)
assert(rows[1].id == 901 and rows[1].loss == 0 and math.abs(rows[2].loss - .6) < 1e-9, "The others fall behind the goggles")
assert(Sim.Slot("SHAMAN", "Enhancement", "Horde", "raid", 1)[1].id == 902, "Bound crafts need their own profession")
known = { { 164, 300 }, { 165, 1 } }
assert(Sim.Slot("SHAMAN", "Enhancement", "Horde", "raid", 1)[1].id == 906, "A second profession behind a gap counts")

known = {}
local found = GP.BiS.Find(902, player, "Enhancement")
assert(found.own[1].pre == 1 and found.own[1].raid == 1 and #found.own == 1, "Simulated ranks replace the weight ranks")
assert(found.alternate[1].spec == "Restoration" and found.alternate[1].pre == 1, "Trees without a simulation keep theirs")
assert(GP.BiS.Find(904, player, "Enhancement").own[1].pre == 3 and not GP.BiS.Find(905, player, "Enhancement"))
assert(not GP.BiS.Find(901, player, "Enhancement"))
known = { { 202, 300 } }
assert(GP.BiS.Find(901, player, "Enhancement").own[1].pre == 1, "A learned profession refreshes the index")
assert(not GP.BiS.Find(901, { class = "MAGE", faction = "Horde" }, "Frost"), "Your profession says nothing about others")

known = {}
local slots, date, used = api.GetRanks("SHAMAN", "Horde", "Enhancement")
assert(used == "simulated" and date == "2026-12-20" and slots[1].pre[1] == 902 and #slots[1].pre == 3 and slots[1].raid[1] == 902)
local _, _, estimated = api.GetRanks("SHAMAN", "Horde", "Restoration")
assert(estimated == "gearpilot")
local outfit = api.GetOutfit("SHAMAN", "Horde", "Enhancement", "pre")
assert(outfit[16][2][1] == 922 and outfit[16][2][2] == 2.5 and outfit.style.one == 2.5)
assert(api.GetOutfit("SHAMAN", "Horde", "Restoration", "pre") == nil)

local waiting
GP.ItemData = function(id)
    if id == waiting then return { id = id, loading = true } end
    return { id = id, name = "Item " .. id, stats = { AGI = id }, equip = id < 910 and "INVTYPE_HEAD" or id < 920 and "INVTYPE_FINGER" or "INVTYPE_2HWEAPON" }
end
local profile = { bisSpec = "Enhancement", AGI = 1 }
local ranks, loading = Sim.BisRanks(profile, player, "preraid", { [902] = { entry = { source = "Quests" } } })
assert(not loading and ranks[1][1].item.id == 902 and ranks[1][1].entry.source == "Quests" and ranks[1][2].loss == 1 and ranks[1][2].rank == 2)
assert(ranks[11][1].item.id == 911 and ranks[12][1].item.id == 912 and ranks[12][1].rank == 1, "Both rings of the outfit")
waiting = 903
ranks, loading = Sim.BisRanks(profile, player, "preraid", {})
assert(loading and ranks[1][2].item.id == 904)
assert(Sim.BisRanks({ bisSpec = "Restoration" }, player, "raid", {}) == nil)

-- the real file: complete lists for every simulated tree, in order
local GP2 = {}
assert(shipped("GearPilotPro/Data/SimRanks.lua"))("GearPilotPro", GP2)
local data, trees = GP2.SimRanks, 0
assert(data.version:find("^v%d") and data.date:find("^%d%d%d%d%-%d%d%-%d%d$"))
for tree, factions in pairs(data.trees) do
    trees = trees + 1
    local points = Sim.TalentPoints(factions.talents)
    assert(points and points[1] + points[2] + points[3] == 51, tree .. " has the 51 talent points of level 60")
    for faction, phases in pairs(factions) do
      if faction ~= "talents" then
        assert(phases.pre and phases.raid, tree .. " " .. faction)
        for phase, lists in pairs(phases) do
            assert(next(lists.style))
            for _, slot in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 13, 15, 16 }) do
                local flat, last, free = lists[slot], math.huge, 0
                assert(flat and #flat > 0 and #flat % 2 == 0, tree .. " " .. faction .. " " .. phase .. " " .. slot)
                for i = 1, #flat, 2 do
                    assert(flat[i] > 0 and flat[i + 1] <= last, tree .. " slot " .. slot .. " is sorted")
                    last = flat[i + 1]
                    if not data.gates[flat[i]] then free = free + 1 end
                end
                assert(free >= 1, tree .. " slot " .. slot .. " has something for everybody")
            end
        end
      end
    end
end
assert(trees >= 18, trees .. " simulated trees")
GetProfessions, GetProfessionInfo, GearPilotAPI = nil, nil, nil

-- Tanks and healers have two lists; the BiS page picks one, the first counts until then
local real = GP.SimRanks
GP.SimRanks = { date = "x", version = "v", gates = {}, trees = {
    ["WARRIOR:Protection:survival"] = { Horde = { pre = { [1] = { 701, 0 } } } },
    ["WARRIOR:Protection:threat"] = { Horde = { pre = { [1] = { 702, 0 } } } },
    ["PRIEST:Holy:long"] = { Horde = { pre = { [1] = { 703, 0 } } } },
    ["PRIEST:Holy:short"] = { Alliance = { pre = { [1] = { 704, 0 } } } },
} }
GP.settings = {}
local goals, kind = Sim.Goals("WARRIOR", "Protection")
assert(kind == "tank" and goals[2] == "threat" and Sim.Goal("WARRIOR", "Protection") == "survival")
assert(Sim.Slot("WARRIOR", "Protection", "Horde", "pre", 1, {})[1].id == 701, "survival first")
GP.settings.tankGoal = "threat"
assert(Sim.Slot("WARRIOR", "Protection", "Horde", "pre", 1, {})[1].id == 702, "the threat list once picked")
assert(select(2, Sim.Goals("PRIEST", "Holy")) == "heal" and Sim.Goal("PRIEST", "Holy") == "long")
GP.settings.healGoal = "short"
assert(Sim.Has("PRIEST", "Holy", "Alliance") and not Sim.Has("PRIEST", "Holy", "Horde"), "a list missing for one faction")
assert(not Sim.Goals("SHAMAN", "Enhancement") and not Sim.Goal("SHAMAN", "Enhancement"), "one list for damage dealers")

-- With what only PvP brings until switched off; a list PvP items change nothing in exists once
GP.SimRanks = { date = "x", version = "v", gates = {}, pvp = { [712] = true }, trees = { ["SHAMAN:Enhancement"] = { Horde = {
    pre = { style = { two = 0 }, [1] = { 711, 0 }, enchants = { [1] = { 1101, 0 } } },
    prePvp = { style = { two = -1 }, [1] = { 712, 0, 711, -2 }, enchants = { [1] = { 1201, 0 } } },
    raid = { [1] = { 713, 0 } },
} } } }
local wide = { class = "SHAMAN", faction = "Horde" }
GP.settings = {}
local with, style = Sim.Slot("SHAMAN", "Enhancement", "Horde", "preraid", 1, {})
assert(Sim.HasPvp() and Sim.Pvp() and with[1].id == 712 and with[2].loss == 2 and style.two == -1, "PvP items count by default")
assert(Sim.Slot("SHAMAN", "Enhancement", "Horde", "raid", 1, {})[1].id == 713, "one list for both")
assert(Sim.Enchants("SHAMAN", "Enhancement", "Horde", "preraid", 1)[1].key == 1201 and Sim.Index("Horde", wide)[712])
GP.settings.pvpItems = "without"
with, style = Sim.Slot("SHAMAN", "Enhancement", "Horde", "preraid", 1, {})
assert(not Sim.Pvp() and with[1].id == 711 and #with == 1 and style.two == 0, "switched off")
assert(Sim.Enchants("SHAMAN", "Enhancement", "Horde", "preraid", 1)[1].key == 1101, "the enchants follow")
assert(not Sim.Index("Horde", wide)[712] and Sim.Index("Horde", wide)[711], "and so do the tooltips")
assert(Sim.PvpItem(712) and not Sim.PvpItem(711))
GP.SimRanks.pvp = nil
assert(not Sim.HasPvp() and not Sim.PvpItem(712), "data without PvP lists")
GP.SimRanks, GP.settings = real, nil

-- The talents behind a list, and the link to Wowhead's talent calculator
GP.SimRanks = { date = "x", version = "v", gates = {}, trees = {
    ["MAGE:Frost"] = { talents = "203205-5-053500011121331251", Horde = { pre = { [1] = { 701, 0 } } } } } }
assert(Sim.Talents("MAGE", "Frost") == "203205-5-053500011121331251" and not Sim.Talents("MAGE", "Fire"))
local points = Sim.TalentPoints(Sim.Talents("MAGE", "Frost"))
assert(points[1] == 12 and points[2] == 5 and points[3] == 34)
points = Sim.TalentPoints("-50230332123110125511-055")
assert(points[1] == 0 and points[2] == 41 and points[3] == 10, "an empty first tree")
assert(not Sim.TalentPoints("12a") and not Sim.TalentPoints(nil))
assert(Sim.TalentLink("MAGE", "203205-5-053500011121331251", "enUS") ==
    "https://www.wowhead.com/forever/talent-calc/mage/vohgvt203205-5-053500011121331251")
assert(Sim.TalentLink("DRUID", "-5-5", "deDE") == "https://www.wowhead.com/forever/de/talent-calc/druid/vohgvt-5-5")
assert(Sim.TalentLink("MAGE", nil, "enUS") == nil)
assert(Sim.Has("MAGE", "Frost", "Horde"), "the talents next to the factions change nothing")
GP.SimRanks = real

-- Forever lets rogues use axes and druids polearms
local function weapon(subclass, equip) return { classID = 2, subclassID = subclass, equip = equip } end
assert(GP.Planner.CanUse(weapon(0, "INVTYPE_WEAPON"), "ROGUE", 60) and not GP.Planner.CanUse(weapon(1, "INVTYPE_2HWEAPON"), "ROGUE", 60))
assert(GP.Planner.CanUse(weapon(6, "INVTYPE_2HWEAPON"), "DRUID", 60) and not GP.Planner.CanUse(weapon(6, "INVTYPE_2HWEAPON"), "SHAMAN", 60))
print("PASS: simulated ranks for " .. trees .. " trees")

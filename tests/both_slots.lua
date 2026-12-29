-- Rings, trinkets and weapons in the tooltip: one line for each item the new one could replace.
local GP = {}
for _, file in ipairs({ "Locale", "Stats", "Planner", "Skills" }) do
    assert(loadfile("GearPilotPro/" .. file .. ".lua"))("GearPilotPro", GP)
end
local P = GP.Planner
local function gear(id, name, equip, stats, extra)
    local item = { id = id, name = name, link = "item:" .. id, equip = equip, minLevel = 50, stats = stats,
        classID = (equip:find("WEAPON") and 2) or 4, subclassID = equip == "INVTYPE_2HWEAPON" and 8 or equip:find("WEAPON") and 7
            or equip == "INVTYPE_SHIELD" and 6 or 0 }
    for key, value in pairs(extra or {}) do item[key] = value end
    return item
end
local profile = { key = "melee-str", name = "Arms", STR = 1, DPS = 1 }
local function compare(item, worn, bags, class) return P.CompareSlots(item, worn, profile, class or "WARRIOR", 60, bags) end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- two rings: better than one, worse than the other
local weak, strong = gear(1, "Weak Ring", "INVTYPE_FINGER", { STR = 10 }), gear(2, "Strong Ring", "INVTYPE_FINGER", { STR = 20 })
local ring = gear(3, "New Ring", "INVTYPE_FINGER", { STR = 16 })
local worn = { [11] = weak, [12] = strong }
local best, rows = compare(ring, worn)
assert(#rows == 2 and near(rows[1].result.percent, 60) and near(rows[2].result.percent, -20), "both rings are compared")
assert(best.slot == 11 and near(best.gain, 6), "the verdict on top stays the better swap")
assert(not select(2, compare(weak, worn)), "a worn ring needs no lines")
rows = select(2, compare(ring, { [11] = weak }))
assert(#rows == 2 and rows[2].current == nil and near(rows[2].result.gain, 16), "a free slot counts as well")
-- a second copy of a unique ring only fits where the first one sits
local twin = gear(2, "Strong Ring", "INVTYPE_FINGER", { STR = 25 }, { link = "item:2:enchanted", unique = true })
rows = select(2, compare(twin, worn))
assert(#rows == 1 and rows[1].slot == 12, "a unique ring cannot sit beside itself")

-- a trinket with an effect only is not "100 % worse"
local effect, stats = gear(4, "Burst", "INVTYPE_TRINKET", {}), gear(5, "Badge", "INVTYPE_TRINKET", { STR = 10 })
local trinket = gear(6, "New Trinket", "INVTYPE_TRINKET", { STR = 9 })
best, rows = compare(trinket, { [13] = effect, [14] = stats })
assert(rows[1].effect == effect and near(rows[2].result.percent, -10) and near(best.gain, -1) and best.open)
best, rows = compare(gear(7, "Other Burst", "INVTYPE_TRINKET", {}), { [13] = effect, [14] = stats })
assert(best.unrated and not best.gain and #rows == 2)

-- an effect beside a stat that counts for nothing: no "100 % worse", the simulated fights decide
local heart = gear(8, "Heart", "INVTYPE_TRINKET", { FIRE_RESIST = 13 }, { effect = true })
best, rows = compare(heart, { [13] = trinket, [14] = stats })
assert(best.unrated and rows[1].effect == heart and rows[2].effect == heart)
local function judged(answers)
    return function(_, current, slot) assert(slot == 13); return answers[current.id] end
end
local function fought(item, equipped, answers) return P.CompareSlots(item, equipped, profile, "WARRIOR", 60, nil, judged(answers)) end
best, rows = fought(heart, { [13] = trinket, [14] = stats }, { [6] = 1, [5] = -1 })
assert(best.sim == 1 and best.slot == 13 and not best.gain and rows[1].sim == 1 and rows[2].sim == -1)
best = fought(heart, { [13] = trinket, [14] = stats }, { [6] = -1, [5] = 0 })
assert(best.sim == 0 and best.slot == 14, "the better of the two swaps")
-- without an answer the stats are compared, and the row says so; plain items never ask
local breadth = gear(9, "Breadth", "INVTYPE_TRINKET", { STR = 12 }, { effect = true })
best, rows = fought(breadth, { [13] = trinket, [14] = stats }, { [6] = -1 })
assert(rows[1].sim == -1 and rows[2].stats and near(rows[2].result.gain, 2) and near(best.gain, 2) and not best.sim)
best, rows = fought(trinket, { [13] = stats, [14] = stats }, { [5] = 1 })
assert(not best.sim and not rows[1].stats)

-- one-hand weapons: main and off hand, where weapon damage counts half
local sword, dagger = gear(10, "Sword", "INVTYPE_WEAPON", { STR = 4, DPS = 40 }), gear(11, "Dagger", "INVTYPE_WEAPON", { STR = 10, DPS = 30 })
local axe = gear(12, "Axe", "INVTYPE_WEAPON", { STR = 6, DPS = 42 })
best, rows = compare(axe, { [16] = sword, [17] = dagger })
assert(#rows == 2 and rows[1].slot == 16 and near(rows[1].result.gain, 4) and rows[2].slot == 17 and near(rows[2].result.gain, 2))
assert(not select(2, compare(axe, { [16] = sword }, nil, "PALADIN")), "no off-hand line without dual wield")

-- a two-hand weapon against both weapons together
local great = gear(13, "Greatsword", "INVTYPE_2HWEAPON", { STR = 20, DPS = 60 })
best, rows = compare(great, { [16] = sword, [17] = dagger })
assert(#rows == 1 and rows[1].kind == "both" and near(best.base, 69) and near(best.gain, 11))

-- and the other way round: with the best partner from the bags
local bags = { { item = dagger, count = 1 }, { item = axe, count = 1 }, { item = gear(14, "Later", "INVTYPE_WEAPON", { STR = 90 }, { minLevel = 61 }), count = 1 } }
best, rows = compare(sword, { [16] = great }, bags)
assert(#rows == 1 and rows[1].kind == "set" and best.partner == axe, "the best partner you can wear")
local both = P.SlotScore(sword, profile, 16) + P.SlotScore(axe, profile, 17)
local other = P.SlotScore(axe, profile, 16) + P.SlotScore(sword, profile, 17)
assert(near(best.score, math.max(both, other)) and near(best.gain, best.score - 80))
local sum = 0
for _, reason in ipairs(P.ComparisonReasons(sword, best, profile)) do sum = sum + reason.impact end
assert(near(sum, best.gain), "the reasons add up with the partner")
best, rows = compare(axe, { [16] = great }, { { item = axe, count = 1 } })
assert(rows[1].kind == "alone" and near(best.gain, 48 - 80), "one weapon is no pair")
best, rows = compare(axe, { [16] = great }, { { item = axe, count = 2 } })
assert(rows[1].kind == "set" and best.partner == axe, "two of them are")
-- a shield finds its weapon in the bags; without one it has nothing to say, as before
local shield = gear(15, "Shield", "INVTYPE_SHIELD", { STR = 9 })
best, rows = compare(shield, { [16] = great }, { { item = sword, count = 1 } }, "PALADIN")
assert(rows[1].kind == "set" and best.slot == 17 and best.partnerSlot == 16 and near(best.score, 53))
assert(not compare(shield, { [16] = great }, {}, "PALADIN"))
-- the hit both weapons bring is only counted up to the cap
local hitProfile = { key = "melee-str", STR = 1, DPS = 1, HIT = 10 }
local hitSword = gear(16, "Hit Sword", "INVTYPE_WEAPONMAINHAND", { DPS = 40, HIT = 5 })
local hitShield = gear(17, "Hit Shield", "INVTYPE_SHIELD", { HIT = 5 })
best = P.CompareSlots(hitSword, { [16] = great }, hitProfile, "PALADIN", 60, { { item = hitShield, count = 1 } })
assert(near(best.score, 40 + 80), "8 % hit is the cap")
-- everything else stays a plain comparison
local head = gear(18, "Hood", "INVTYPE_HEAD", { STR = 5 })
best, rows = compare(head, { [1] = gear(19, "Cap", "INVTYPE_HEAD", { STR = 4 }) })
assert(near(best.gain, 1) and not rows)

-- the lines in the tooltip, in English and German
local function drawn(locale, item, equipped, inBags)
    local saved = GetLocale
    GetLocale = function() return locale end
    local G = {}
    for _, file in ipairs({ "Locale", "Stats", "Planner", "Skills", "Locales/deDE" }) do
        assert(loadfile("GearPilotPro/" .. file .. ".lua"))("GearPilotPro", G)
    end
    G.settings, G.BiS, G.Wish = { tooltipSpecs = false, tooltipReasons = false }, nil, nil
    G.Player = function() return { class = "WARRIOR", level = 60 } end
    G.ActiveProfile = function() return profile end
    G.Profiles = { Scoring = function() return "gearpilot" end }
    G.ReadGear = function() return equipped end
    G.ItemData = function() return item end
    G.Skills.Note = function() return nil end
    G.ReadCandidates = function()
        local list = {}
        for i, piece in ipairs(inBags or {}) do list[i] = { item = piece } end
        return list, false
    end
    C_Container = {}
    local annotate
    Enum = { TooltipDataType = { Item = 1 } }
    TooltipDataProcessor = { AddTooltipPostCall = function(_, callback) annotate = callback end }
    local text = {}
    GameTooltip = { HookScript = function() end, Show = function() end,
        AddLine = function(_, left) text[#text + 1] = left:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end,
        AddDoubleLine = function(_, left, right) text[#text + 1] = left .. " = " .. right end }
    assert(loadfile("GearPilotPro/Tooltip.lua"))("GearPilotPro", G)
    annotate(GameTooltip, { hyperlink = item.link })
    Enum, TooltipDataProcessor, GameTooltip, C_Container, GetLocale = nil, nil, nil, nil, saved
    return table.concat(text, "\n")
end
local function says(text, ...)
    for i = 1, select("#", ...) do
        local wanted = select(i, ...)
        assert(text:find(wanted, 1, true), wanted .. " is missing in:\n" .. text)
    end
end
says(drawn("enUS", ring, worn), "60 % better than Ring 1 (Weak Ring)", "20 % worse than Ring 2 (Strong Ring)")
says(drawn("deDE", ring, worn), "60 % besser als Ring 1 (Weak Ring)", "20 % schlechter als Ring 2 (Strong Ring)")
says(drawn("deDE", ring, { [11] = weak }), "Ring 2 ist frei: +16 Punkte")
says(drawn("deDE", trinket, { [13] = effect, [14] = stats }), "Schmuck 1: Effekt von Burst nicht bewertbar", "10 % schlechter als Schmuck 2 (Badge)")
says(drawn("deDE", axe, { [16] = sword, [17] = dagger }), "9,1 % besser als Waffenhand (Sword)", "8,0 % besser als Schildhand (Dagger)")
says(drawn("deDE", great, { [16] = sword, [17] = dagger }), "16 % besser als beide Waffen zusammen")
says(drawn("deDE", sword, { [16] = great }, { axe }), "Mit Axe aus der Tasche: ", "deine Zweihandwaffe (Greatsword)")
says(drawn("deDE", sword, { [16] = great }), "Ohne Schildhand: 45 % schlechter als deine Zweihandwaffe (Greatsword)")
print(drawn("deDE", ring, worn))
print("PASS: both rings, trinkets and weapons, two-hand weapon against a pair")

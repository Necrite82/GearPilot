-- Scoring and upgrade search. Pure Lua: no game API, so tests can run it outside the game.
local _, GP = ...
local Planner = {}
GP.Planner = Planner

-- Provisional weights per point (crit, hit, dodge, parry and block per 1 %, weapon DPS per 1 DPS).
Planner.profiles = {
    { key = "melee-str", name = "Melee (strength)",
      STR = 1, AGI = 0.7, STA = 0.3, AP = 0.5, CRIT = 10, HIT = 10, DPS = 7, RDPS = 0.3, ARMOR = 0.01, DEF = 0.2 },
    { key = "melee-agi", name = "Melee (agility)",
      AGI = 1, STR = 0.6, STA = 0.3, AP = 0.5, CRIT = 10, HIT = 10, DPS = 5, RDPS = 0.4, ARMOR = 0.01 },
    -- attack power on items counts for ranged attacks as well, so it is never worth less than ranged attack power
    { key = "ranged", name = "Ranged",
      AGI = 1, RAP = 0.5, AP = 0.5, INT = 0.3, STA = 0.3, SPI = 0.1, CRIT = 10, HIT = 10, RDPS = 5, DPS = 0.8, MP5 = 0.5 },
    { key = "caster", name = "Caster",
      SP = 1, SCHOOL = 0.6, INT = 0.4, SPI = 0.15, STA = 0.25, CRIT = 6, SCRIT = 8, HIT = 4, SHIT = 8, MP5 = 0.5, WAND = 1.5 },
    { key = "healer", name = "Healer",
      HEAL = 1, SP = 0.9, INT = 0.5, SPI = 0.4, MP5 = 1.5, STA = 0.2, CRIT = 4, SCRIT = 5, WAND = 0.3 },
    { key = "tank", name = "Tank",
      STA = 1, ARMOR = 0.05, DEF = 1.2, DODGE = 12, PARRY = 10, BLOCK = 6, BLOCKVAL = 0.3, STR = 0.6, AGI = 0.6,
      HIT = 5, DPS = 2 },
}
Planner.defaultProfile = {
    WARRIOR = "melee-str", PALADIN = "melee-str", SHAMAN = "melee-str", ROGUE = "melee-agi", DRUID = "melee-agi",
    HUNTER = "ranged", MAGE = "caster", WARLOCK = "caster", PRIEST = "caster",
}
-- The player's own profile (weights edited in game or imported from Pawn / WoWSims).
Planner.custom = nil
function Planner.SetCustom(weights)
    local profile = { key = "custom", name = "Own profile" }
    for key, value in pairs(weights or {}) do
        if type(value) == "number" and value ~= 0 then profile[key] = value end
    end
    Planner.custom = profile
    return profile
end
function Planner.All()
    local list = {}
    for _, profile in ipairs(Planner.profiles) do list[#list + 1] = profile end
    if Planner.custom then list[#list + 1] = Planner.custom end
    return list
end
function Planner.Profile(key)
    if key == "custom" and Planner.custom then return Planner.custom end
    for _, profile in ipairs(Planner.profiles) do
        if profile.key == key then return profile end
    end
    return Planner.profiles[1]
end

-- Specialization -> profile (Forever has three per class; a fourth for druids is the healer).
Planner.specProfiles = {
    WARRIOR = { "melee-str", "melee-str", "tank" }, PALADIN = { "healer", "tank", "melee-str" },
    HUNTER = { "ranged", "ranged", "melee-agi" }, ROGUE = { "melee-agi", "melee-agi", "melee-agi" },
    PRIEST = { "healer", "healer", "caster" }, SHAMAN = { "caster", "melee-str", "healer" },
    MAGE = { "caster", "caster", "caster" }, WARLOCK = { "caster", "caster", "caster" },
    DRUID = { "caster", "melee-agi", "healer", "healer" },
}
-- Role and primary stat decide when the game gives them; the spec order table is the fallback. Hunters:
-- Survival (third specialization) fights in melee.
function Planner.SpecProfile(class, spec, role, primaryStat)
    if role == "TANK" then return "tank" end
    if role == "HEALER" then return "healer" end
    if role == "DAMAGER" then
        if class == "HUNTER" then return spec == 3 and "melee-agi" or "ranged" end
        if primaryStat == 1 then return "melee-str" end
        if primaryStat == 2 then return "melee-agi" end
        if primaryStat == 4 then return "caster" end
    end
    local list = Planner.specProfiles[class]
    return list and spec and list[spec] or Planner.defaultProfile[class]
end

-- Pawn scale strings, also WoWSims' Pawn export: ( Pawn: v1: "Name": Strength=1.00, Agility=0.80, ... )
Planner.pawnKeys = {
    strength = "STR", agility = "AGI", stamina = "STA", intellect = "INT", spirit = "SPI", armor = "ARMOR",
    dps = "DPS", meleedps = "DPS", rangeddps = "RDPS", wanddps = "WAND", ap = "AP", rap = "RAP",
    spelldamage = "SP", spellpower = "SP", healing = "HEAL", mp5 = "MP5", hp5 = "HP5",
    critrating = "CRIT", crit = "CRIT", hitrating = "HIT", hit = "HIT", spellcritrating = "SCRIT", spellcrit = "SCRIT",
    spellhitrating = "SHIT", spellhit = "SHIT", defenserating = "DEF", defense = "DEF", dodgerating = "DODGE",
    dodge = "DODGE", parryrating = "PARRY", parry = "PARRY", blockrating = "BLOCK", block = "BLOCK",
    blockvalue = "BLOCKVAL", hasterating = "HASTE", haste = "HASTE",
    firespelldamage = "SCHOOL_FIRE", frostspelldamage = "SCHOOL_FROST", shadowspelldamage = "SCHOOL_SHADOW",
    arcanespelldamage = "SCHOOL_ARCANE", naturespelldamage = "SCHOOL_NATURE", holyspelldamage = "SCHOOL_HOLY",
}
function Planner.ParsePawn(text)
    if type(text) ~= "string" then return nil end
    local weights, rated, found = {}, {}, 0
    for name, value in text:gmatch("([%a]+)%s*=%s*(%-?[%d%.]+)") do
        local key = Planner.pawnKeys[name:lower()]
        local number = tonumber(value)
        if key and number then
            weights[key] = number
            rated[key] = name:lower():find("rating", 1, true) ~= nil
            found = found + 1
        end
    end
    if found == 0 then return nil end
    -- Pawn scales often weight Strength at 1 and the rest relative to it: normalize so the largest weight
    -- of a main stat is 1 and the scores stay comparable with the built-in profiles.
    local top = 0
    for _, key in ipairs({ "STR", "AGI", "INT", "SP", "HEAL", "STA" }) do top = math.max(top, weights[key] or 0) end
    if top > 0 then
        for key, value in pairs(weights) do weights[key] = value / top end
        -- "CritRating" means one percent in Classic scales and one point of rating in those of WoWSims. A percent is
        -- always worth several points of the main stat, a point of rating never more than two.
        for key, perPercent in pairs(GP.Stats and GP.Stats.ratingPerPercent or {}) do
            if rated[key] and weights[key] < 2.5 then weights[key] = weights[key] * perPercent end
        end
    end
    return weights
end

Planner.slots = {
    {1, "Head"}, {2, "Neck"}, {3, "Shoulders"}, {15, "Back"}, {5, "Chest"}, {9, "Wrists"}, {10, "Hands"},
    {6, "Waist"}, {7, "Legs"}, {8, "Feet"}, {11, "Ring 1"}, {12, "Ring 2"}, {13, "Trinket 1"}, {14, "Trinket 2"},
    {16, "Main hand"}, {17, "Off hand"}, {18, "Ranged slot"},
}
Planner.slotNames = {}
for _, slot in ipairs(Planner.slots) do Planner.slotNames[slot[1]] = slot[2] end

local targetSlots = {
    INVTYPE_HEAD = {1}, INVTYPE_NECK = {2}, INVTYPE_SHOULDER = {3}, INVTYPE_CHEST = {5}, INVTYPE_ROBE = {5},
    INVTYPE_WAIST = {6}, INVTYPE_LEGS = {7}, INVTYPE_FEET = {8}, INVTYPE_WRIST = {9}, INVTYPE_HAND = {10},
    INVTYPE_FINGER = {11, 12}, INVTYPE_TRINKET = {13, 14}, INVTYPE_CLOAK = {15},
    INVTYPE_WEAPON = {16}, INVTYPE_WEAPONMAINHAND = {16}, INVTYPE_2HWEAPON = {16},
    INVTYPE_WEAPONOFFHAND = {17}, INVTYPE_SHIELD = {17}, INVTYPE_HOLDABLE = {17},
    INVTYPE_RANGED = {18}, INVTYPE_RANGEDRIGHT = {18}, INVTYPE_THROWN = {18}, INVTYPE_RELIC = {18},
}
Planner.targetSlots = targetSlots
-- ForeverDB stores the inventory type as a number.
Planner.inventoryTypes = {
    [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST",
    [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND",
    [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET", [13] = "INVTYPE_WEAPON", [14] = "INVTYPE_SHIELD",
    [15] = "INVTYPE_RANGED", [16] = "INVTYPE_CLOAK", [17] = "INVTYPE_2HWEAPON", [20] = "INVTYPE_ROBE",
    [21] = "INVTYPE_WEAPONMAINHAND", [22] = "INVTYPE_WEAPONOFFHAND", [23] = "INVTYPE_HOLDABLE",
    [25] = "INVTYPE_THROWN", [26] = "INVTYPE_RANGEDRIGHT", [28] = "INVTYPE_RELIC",
}

-- Classic proficiencies, and what Forever adds: one-handed axes for rogues, polearms for druids. Armor: 1 cloth, 2 leather, 3 mail, 4 plate.
-- Hunters and shamans wear mail, warriors and paladins plate only from level 40 (learned at the class trainer).
local classArmor = { WARRIOR = 3, PALADIN = 3, SHAMAN = 2, HUNTER = 2, ROGUE = 2, DRUID = 2, MAGE = 1, PRIEST = 1, WARLOCK = 1 }
local shields = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local relics = { PALADIN = 7, DRUID = 8, SHAMAN = 9 }
local function set(...)
    local t = {}
    for i = 1, select("#", ...) do t[select(i, ...)] = true end
    return t
end
-- Weapon subclasses: 0/1 axe, 2 bow, 3 gun, 4/5 mace, 6 polearm, 7/8 sword, 10 staff, 13 fist, 15 dagger,
-- 16 thrown, 18 crossbow, 19 wand.
local weapons = {
    WARRIOR = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
    PALADIN = set(0, 1, 4, 5, 6, 7, 8),
    HUNTER = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
    ROGUE = set(0, 2, 3, 4, 7, 13, 15, 16, 18),
    PRIEST = set(4, 10, 15, 19),
    SHAMAN = set(0, 1, 4, 5, 10, 13, 15),
    MAGE = set(7, 10, 15, 19),
    WARLOCK = set(7, 10, 15, 19),
    DRUID = set(4, 5, 6, 10, 13, 15),
}
local function dualWield(class, level)
    return (class == "ROGUE" and level >= 10) or ((class == "WARRIOR" or class == "HUNTER") and level >= 20)
end
Planner.CanDualWield = dualWield

Planner.HEAVY_ARMOR_LEVEL = 40
function Planner.HeavyArmor(item, class)
    local base = classArmor[class]
    return item.classID == 4 and base and base < 4 and item.subclassID == base + 1
        and (class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN" or class == "HUNTER") or false
end

function Planner.CanUse(item, class, level)
    -- goggles and the like: only with the profession, also when they lie in your bags already
    if item.id and GP.Sim and GP.Sim.Wearable and not GP.Sim.Wearable(item.id) then return false end
    if item.classes and GP.Stats and GP.Stats.ClassListed and not GP.Stats.ClassListed(item.classes, class) then return false end
    if item.classID == 4 then
        local sub = item.subclassID
        if item.equip == "INVTYPE_SHIELD" or sub == 6 then return shields[class] == true end
        if sub == 0 or sub == nil then return true end
        if sub >= 7 and sub <= 9 then return relics[class] == sub end
        local armor = classArmor[class]
        if level >= 40 and (class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN" or class == "HUNTER") then
            armor = armor + 1
        end
        return armor ~= nil and sub >= 1 and sub <= armor
    elseif item.classID == 2 then
        local allowed = weapons[class]
        if not allowed or not allowed[item.subclassID] then return false end
        if item.equip == "INVTYPE_WEAPONOFFHAND" then return dualWield(class, level) end
        return true
    end
    return false
end

local shotWeapons = set(2, 3, 18)
local rangedSlots = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local offOther = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local function breaksAutoShot(item, class)
    return class == "HUNTER" and rangedSlots[item.equip]
        and (item.equip == "INVTYPE_THROWN" or not shotWeapons[item.subclassID])
end

-- A character may equip an item without it being a good automatic recommendation for this job.
function Planner.FitIssue(item, profile, class, level)
    if breaksAutoShot(item, class) then return "Auto Shot needs a bow, gun or crossbow." end
    local healer = profile and (profile.archetype == "healer" or profile.key == "healer")
    if healer and level >= 60 and offOther[item.equip] and item.stats then
        local stats = item.stats
        if (stats.HEAL or 0) <= 0 and (stats.SP or 0) <= 0 and (stats.MP5 or 0) <= 0 then
            return "Endgame healing off-hands need healing power or mana regeneration."
        end
    end
end

-- Weight of a value: school damage (SCHOOL_FIRE, ...) uses its own weight, otherwise the general SCHOOL weight.
function Planner.Weight(profile, key)
    local weight = profile and profile[key]
    if weight == nil and profile and key:sub(1, 7) == "SCHOOL_" then weight = profile.SCHOOL end
    if weight == nil and profile and key == "SPELL_DAMAGE" and not profile.HEAL then weight = profile.SP end
    -- attack power of animal forms: for cats and bears only
    if weight == nil and profile and key == "FORM_AP" and (profile.bisSpec == "Feral Combat" or profile.bisSpec == "Guardian") then weight = profile.AP end
    return type(weight) == "number" and weight or nil
end

function Planner.Score(item, profile)
    if not item then return 0 end
    if not item.stats then return nil end
    local score = 0
    for key, value in pairs(item.stats) do
        local weight = Planner.Weight(profile, key)
        if weight then score = score + weight * value end
    end
    return score
end

function Planner.Range(level, below, above)
    return math.max(1, level - below), math.min(60, level + above)
end

-- What the new item would replace in a slot and the score of that. A two-hand weapon replaces main and off hand;
-- with a two-hand weapon worn, a one-hand weapon competes against it alone and leaves the off hand empty.
-- Score in a slot: an off-hand weapon deals half damage, so its weapon DPS counts half.
Planner.OFFHAND_DPS = 0.5
function Planner.SlotScore(item, profile, slot)
    local score = Planner.Score(item, profile)
    if score and slot == 17 and item and item.classID == 2 and item.stats and item.stats.DPS then
        score = score - (1 - Planner.OFFHAND_DPS) * item.stats.DPS * (profile.DPS or 0)
    end
    return score
end

local function baseline(slot, item, equipped, profile, class, level)
    local current = equipped[slot]
    if item.equip == "INVTYPE_2HWEAPON" then
        local main, off = Planner.SlotScore(equipped[16], profile, 16), Planner.SlotScore(equipped[17], profile, 17)
        if not main or not off then return nil end
        -- What both weapons carry beyond the cap is lost as well, just like on the new one.
        local hit, spell = 0, 0
        for hand = 16, 17 do
            local stats = equipped[hand] and equipped[hand].stats
            if stats then hit, spell = hit + (stats.HIT or 0), spell + (stats.SHIT or 0) end
        end
        local both = { equip = "INVTYPE_2HWEAPON", stats = { HIT = hit, SHIT = spell } }
        return main + off - Planner.WastedHit(both, equipped, profile, class, level, 16, true), equipped[16], equipped[17]
    end
    if slot == 17 and equipped[16] and equipped[16].equip == "INVTYPE_2HWEAPON" then return nil end
    if slot == 18 and current and breaksAutoShot(current, class) then return 0, current, nil, true end
    local base = Planner.SlotScore(current, profile, slot)
    if base and current then base = base - Planner.WastedHit(current, equipped, profile, class, level, slot) end
    return base, current
end

-- Hit beyond the point where nothing misses is wasted: 5 % for swings and 3 % for spells against enemies of your
-- level, 8 % and 16 % against raid bosses. Two weapons miss so often that hit always helps, except for shots. For
-- casters "hit with spells and attacks" fills the same cap as spell hit. Returns what is lost of an item in a slot
-- next to the rest of the gear; worn: the item is the pair of weapons you hold now.
local function isCaster(profile)
    local kind = profile.archetype or profile.key
    if kind == "caster" or kind == "healer" then return true end
    return kind == "custom" and (profile.SP or profile.SHIT or 0) > 0 and (profile.DPS or 0) <= 0
end
function Planner.WastedHit(item, equipped, profile, class, level, slot, worn)
    local hit = item and item.stats and item.stats.HIT or 0
    local spell = item and item.stats and item.stats.SHIT or 0
    if hit <= 0 and spell <= 0 then return 0 end
    local off = equipped[17]
    if dualWield(class, level) and off and off.classID == 2 and (worn or item.equip ~= "INVTYPE_2HWEAPON")
        and (profile.DPS or 0) >= (profile.RDPS or 0) then return 0 end
    local wornHit, wornSpell = 0, 0
    for other, piece in pairs(equipped) do
        if type(other) == "number" and other ~= slot and piece.stats
            and not (item.equip == "INVTYPE_2HWEAPON" and (other == 16 or other == 17)) then
            wornHit, wornSpell = wornHit + (piece.stats.HIT or 0), wornSpell + (piece.stats.SHIT or 0)
        end
    end
    local boss = level >= 60
    local function lost(value, worn, cap, weight)
        return math.max(0, value - math.max(0, cap - worn)) * math.max(0, weight or 0)
    end
    if isCaster(profile) then
        local share = (hit * math.max(0, profile.HIT or 0) + spell * math.max(0, profile.SHIT or 0)) / (hit + spell)
        return lost(hit + spell, wornHit + wornSpell, boss and 16 or 3, share)
    end
    return lost(hit, wornHit, boss and 8 or 5, profile.HIT) + lost(spell, wornSpell, boss and 16 or 3, profile.SHIT)
end

local function pairedSlot(slot)
    if slot == 11 or slot == 13 then return slot + 1 end
    if slot == 12 or slot == 14 then return slot - 1 end
end
local function fitsPair(item, other)
    if not other then return true end
    if item.id and item.id == other.id and (item.unique or other.unique) then return false end
    if item.limitCategory and item.limitCategory == other.limitCategory then
        return math.min(item.limitMax or 1, other.limitMax or 1) >= 2
    end
    return true
end

function Planner.CanTargetSlot(item, slot, class, level)
    local slots=item and targetSlots[item.equip]
    if not slots or not Planner.CanUse(item,class,math.max(level,item.minLevel or 0)) then return false end
    if slot==17 and (item.equip=="INVTYPE_WEAPON" or item.equip=="INVTYPE_WEAPONOFFHAND") then
        return dualWield(class,math.max(level,item.minLevel or 0))
    end
    return slots[1]==slot or slots[2]==slot
end

-- Check planned items together. A reward with an alternate source has no exclusive choice group.
function Planner.BisCompatible(left,right)
    if not right or left.slot==right.slot then return true end
    local a,b=left.item,right.item
    if left.entry and right.entry and left.entry.choiceGroup and left.entry.choiceGroup==right.entry.choiceGroup then return false end
    if pairedSlot(left.slot)==right.slot then return fitsPair(a,b) end
    if (left.slot==16 and right.slot==17) or (left.slot==17 and right.slot==16) then
        if a.equip=="INVTYPE_2HWEAPON" or b.equip=="INVTYPE_2HWEAPON" then return false end
        -- The same weapon twice is fine unless it is unique or a quest reward, which you get once.
        local quest=left.entry and left.entry.source=="Quests" or right.entry and right.entry.source=="Quests"
        return a.id~=b.id or a.unique==false and not quest and fitsPair(a,b)
    end
    return true
end

-- candidates: { key, source, level?, choiceGroup?, item = {id, link, equip, minLevel, classID, subclassID, stats} }
-- options: { level, below, above, profile, class }
-- options: { level, below, above, profile, class, slotAllowed (optional: slot -> boolean),
--   windows (optional: source -> { low, high }, e.g. dungeons with their own range) }
function Planner.Recommend(candidates, equipped, options)
    local low, high = Planner.Range(options.level, options.below, options.above)
    local results, groups = {}, {}
    for _, entry in ipairs(candidates) do
        local item = entry.item
        local slots = targetSlots[item.equip]
        local bag = entry.source == "Bags"
        local sourceLevel = entry.level or item.minLevel
        local window = options.windows and options.windows[entry.source]
        local lo, hi = low, high
        if window then lo, hi = window[1], window[2] end
        -- checked: a drop whose dungeon overlaps your range. Its last boss may well stand above the range.
        local inRange = bag or entry.checked or (sourceLevel and sourceLevel >= lo and sourceLevel <= hi)
        local targetLevel = bag and options.level or hi
        -- Proficiencies (mail and plate from level 40, dual wield) count from the level you can really wear the
        -- item: your level now, or its required level if that is higher. Never the top of the level range.
        local wearLevel = math.max(options.level, item.minLevel or options.level)
        if item.equip == "INVTYPE_WEAPON" and dualWield(options.class, wearLevel) then slots = {16, 17} end
        if slots and inRange and item.minLevel and item.minLevel <= targetLevel
            and Planner.CanUse(item, options.class, wearLevel) and not Planner.FitIssue(item, options.profile, options.class, targetLevel) then
            local score = Planner.Score(item, options.profile)
            local best
            if score then
                for _, slot in ipairs(slots) do
                    -- The slot filter applies before the best slot and the best reward of a quest are chosen.
                    local allowed = (not options.slotAllowed or options.slotAllowed(slot))
                        and fitsPair(item, equipped[pairedSlot(slot)])
                    local base, current, second = baseline(slot, item, equipped, options.profile, options.class, options.level)
                    local worn = current and current.link and current.link == item.link
                    local inSlot = Planner.SlotScore(item, options.profile, slot)
                        - Planner.WastedHit(item, equipped, options.profile, options.class, options.level, slot)
                    if allowed and base and not worn and inSlot > base and (not best or inSlot - base > best.gain) then
                        best = { entry = entry, item = item, slot = slot, current = current, second = second,
                            gain = inSlot - base, score = inSlot }
                    end
                end
            end
            if best then
                -- Quest choice rewards: only the best item of one quest, you can take just one.
                local group = entry.choiceGroup
                if group then
                    local previous = groups[group]
                    if not previous or best.gain > previous.gain then
                        if previous then previous.dropped = true end
                        groups[group] = best
                        results[#results + 1] = best
                    end
                else
                    results[#results + 1] = best
                end
            end
        end
    end
    local kept = {}
    for _, result in ipairs(results) do
        if not result.dropped then kept[#kept + 1] = result end
    end
    table.sort(kept, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.entry.key < b.entry.key
    end)
    return kept
end

-- One item against what is worn, for the item tooltip. Returns nil for items GearPilot does not score,
-- { usable = false } for items the class cannot use, otherwise the best slot with gain and percent.
function Planner.Compare(item, equipped, profile, class, level, targetSlot)
    local slots = item and targetSlots[item.equip]
    if not slots or not item.stats then return nil end
    if not Planner.CanUse(item, class, math.max(level, item.minLevel or 0)) then return { usable = false } end
    local issue = Planner.FitIssue(item, profile, class, math.max(level, item.minLevel or 0))
    if issue then
        -- What you already wear stays "worn", even when it is not a good recommendation.
        for _, slot in ipairs(slots) do
            local current = equipped[slot]
            if (not targetSlot or slot == targetSlot) and current and current.link and current.link == item.link then
                return { usable = true, worn = true, slot = slot, score = Planner.SlotScore(item, profile, slot) }
            end
        end
        return { usable = true, slot = targetSlot or slots[1], fitIssue = issue }
    end
    if item.equip == "INVTYPE_WEAPON" and dualWield(class, level) then slots = {16, 17} end
    local best, worn
    for _, slot in ipairs(slots) do
        local score = Planner.SlotScore(item, profile, slot) - Planner.WastedHit(item, equipped, profile, class, level, slot)
        local base, current, other, ignored = baseline(slot, item, equipped, profile, class, level)
        if (not targetSlot or slot == targetSlot) and current and current.link and current.link == item.link then
            worn = { usable = true, worn = true, slot = slot, score = score }
        elseif (not targetSlot or slot == targetSlot) and base and fitsPair(item, equipped[pairedSlot(slot)]) and (not best or score - base > best.gain) then
            best = { usable = true, slot = slot, gain = score - base, base = base, score = score,
                current = current, other = other, ignoredCurrent = ignored }
        end
    end
    -- A matching link in the first ring slot does not rule out a useful second copy in the other slot.
    if worn and (not best or best.gain <= 0) then return worn end
    if best and best.base > 0 then best.percent = best.gain / best.base * 100 end
    return best
end

local pairSlots = { INVTYPE_FINGER = {11, 12}, INVTYPE_TRINKET = {13, 14} }
local function twoHanded(item) return item ~= nil and item.equip == "INVTYPE_2HWEAPON" end
-- Many trinkets live from an effect that no stat stands for.
local function hasEffect(item)
    return item ~= nil and not item.loading and (item.effect == true or not (item.stats and next(item.stats)))
end
-- Nothing on it counts for this profile, a fire resistance for example.
local function worthless(item, profile) return (Planner.Score(item, profile) or 0) == 0 end

-- A one-hand weapon, shield or held item while a two-hand weapon is worn: together with the best partner from the
-- bags against the two-hand weapon. bags: list of { item = item, count = number }. Returns nil without a partner.
local function besideTwoHand(item, equipped, profile, class, level, bags)
    local wearLevel = math.max(level, item.minLevel or 0)
    local dual = dualWield(class, wearLevel)
    local asMain = item.equip == "INVTYPE_WEAPON" or item.equip == "INVTYPE_WEAPONMAINHAND"
    local function goesOff(piece)
        return offOther[piece.equip] or dual and (piece.equip == "INVTYPE_WEAPON" or piece.equip == "INVTYPE_WEAPONOFFHAND")
    end
    local base = baseline(16, item, equipped, profile, class, level)
    if not base then return nil end
    local best
    local function try(main, off, partner)
        local with, stats = {}, { HIT = 0, SHIT = 0 }
        for slot, piece in pairs(equipped) do with[slot] = piece end
        with[16], with[17] = main, off
        for _, piece in ipairs({ main, off }) do
            stats.HIT, stats.SHIT = stats.HIT + (piece.stats.HIT or 0), stats.SHIT + (piece.stats.SHIT or 0)
        end
        local score = Planner.SlotScore(main, profile, 16) + Planner.SlotScore(off, profile, 17)
            - Planner.WastedHit({ equip = "INVTYPE_2HWEAPON", stats = stats }, with, profile, class, level, 16, true)
        if not best or score - base > best.gain then
            best = { usable = true, slot = item == main and 16 or 17, gain = score - base, base = base, score = score,
                current = equipped[16], partner = partner, partnerSlot = item == main and 17 or 16 }
        end
    end
    for _, entry in ipairs(bags or {}) do
        local partner = entry.item
        if partner.stats and (partner.minLevel or 0) <= level and Planner.CanUse(partner, class, level)
            and not Planner.FitIssue(partner, profile, class, level)
            and (partner.link ~= item.link or (entry.count or 1) > 1) and fitsPair(item, partner) then
            if asMain and goesOff(partner) then try(item, partner, partner) end
            if goesOff(item) and (partner.equip == "INVTYPE_WEAPON" or partner.equip == "INVTYPE_WEAPONMAINHAND") then
                try(partner, item, partner)
            end
        end
    end
    if best and best.base > 0 then best.percent = best.gain / best.base * 100 end
    return best
end

-- Compare for the tooltip, with one row per item the new one could replace: both rings, both trinkets, both weapons,
-- or a two-hand weapon against main and off hand. Returns the best result and the rows
-- { slot, kind = "slot" | "both" | "set" | "alone", current, result } or { slot, kind, current, effect = item }
-- where one of the two items has nothing to add up; no rows when only one slot is in question.
-- judge (optional): function(item, worn, slot) -> 1 better, 0 equal, -1 worse or nil. It decides about items with an
-- effect, its rows carry the answer in "sim". stats = true: an effect was left out of the numbers.
function Planner.CompareSlots(item, equipped, profile, class, level, bags, judge)
    local best = Planner.Compare(item, equipped, profile, class, level)
    if best and (best.usable == false or best.worn or best.fitIssue) then return best end
    local twoHand = twoHanded(equipped[16])
    local slots = item and item.stats and pairSlots[item.equip]
    if not slots and item and item.equip == "INVTYPE_WEAPON" and not twoHand and dualWield(class, level)
        and (equipped[16] or equipped[17]) then slots = {16, 17} end
    if slots then
        local rows, rated, open, judged = {}, nil, nil, nil
        for _, slot in ipairs(slots) do
            local current = equipped[slot]
            local paired = pairSlots[item.equip]
            local newEffect, oldEffect = paired and hasEffect(item), paired and hasEffect(current)
            local sim = (newEffect or oldEffect) and current and judge and judge(item, current, slots[1])
            local effect = newEffect and worthless(item, profile) and item or oldEffect and worthless(current, profile) and current
            if sim then
                if fitsPair(item, equipped[pairedSlot(slot)]) then
                    rows[#rows + 1] = { slot = slot, kind = "slot", current = current, sim = sim }
                    if not judged or sim > judged.sim then judged = { usable = true, slot = slot, current = current, sim = sim } end
                end
            elseif effect then
                if fitsPair(item, equipped[pairedSlot(slot)]) then
                    rows[#rows + 1] = { slot = slot, kind = "slot", current = current, effect = effect }
                    open = true
                end
            else
                local result = Planner.Compare(item, equipped, profile, class, level, slot)
                if result and result.gain then
                    rows[#rows + 1] = { slot = slot, kind = "slot", current = current, result = result,
                        stats = newEffect or oldEffect or nil }
                    if not rated or result.gain > rated.gain then rated = result end
                end
            end
        end
        -- A swap that wins in the simulation comes first, then one that wins by its stats.
        if judged and (judged.sim > 0 or not rated or rated.gain <= 0) then rated = judged end
        if open and not rated then rated = { usable = true, slot = slots[1], unrated = true } end
        if rated then best = rated end
        if best then best.open = open end
        return best, rows
    end
    if not item or not item.stats then return best end
    if twoHanded(item) then
        if best and best.gain and equipped[16] and equipped[17] then
            return best, { { slot = 16, kind = "both", current = equipped[16], other = equipped[17], result = best } }
        end
    elseif twoHand and (targetSlots[item.equip] or {})[1] and (targetSlots[item.equip][1] == 16 or targetSlots[item.equip][1] == 17) then
        local pair = besideTwoHand(item, equipped, profile, class, level, bags)
        if pair and (not best or pair.gain >= best.gain) then
            return pair, { { slot = 16, kind = "set", current = equipped[16], result = pair } }
        elseif best and best.gain then
            return best, { { slot = 16, kind = "alone", current = equipped[16], result = best } }
        end
    end
    return best
end

function Planner.ComparisonReasons(item, result, profile)
    if not result.gain then return {} end
    local stats, contributions, reasons = {}, {}, {}
    local function add(piece, slot, sign)
        if not (piece and piece.stats) then return end
        for key, value in pairs(piece.stats) do
            local weight = Planner.Weight(profile,key)
            if weight and weight~=0 then
                stats[key]=(stats[key] or 0)+sign*value
                local factor=key=="DPS" and slot==17 and piece.classID==2 and Planner.OFFHAND_DPS or 1
                contributions[key]=(contributions[key] or 0)+sign*value*weight*factor
            end
        end
    end
    add(item,result.slot,1)
    if not result.ignoredCurrent then add(result.current,result.partner and 16 or result.slot,-1) end
    add(result.other,17,-1)
    add(result.partner,result.partnerSlot,1)
    for key, impact in pairs(contributions) do
        if math.abs(impact)>1e-6 then reasons[#reasons+1]={key=key,delta=stats[key],impact=impact} end
    end
    table.sort(reasons,function(a,b)
        if math.abs(a.impact)==math.abs(b.impact) then return a.key<b.key end
        return math.abs(a.impact)>math.abs(b.impact)
    end)
    return reasons
end

-- Weapon setups: the best two-hand weapon against the best main hand + off hand (second weapon for dual
-- wielders, shield or held item otherwise) from a pool of { item, entry } (worn, bags and sources).
-- Returns { current = set, twoHand = set or nil, pair = set or nil }; a set is { main, off, mainEntry, offEntry, score }.
local mainTypes = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local offWeapons = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }
function Planner.WeaponSets(pool, equipped, profile, class, level, maxLevel)
    local function usable(item)
        return item and item.stats and Planner.CanUse(item, class, math.max(level, item.minLevel or 0))
            and (item.minLevel or 0) <= (maxLevel or level)
            and not Planner.FitIssue(item, profile, class, maxLevel or level)
            and Planner.Score(item,profile)>0
    end
    local currentScore = (Planner.SlotScore(equipped[16], profile, 16) or 0) + (Planner.SlotScore(equipped[17], profile, 17) or 0)
    local result = { current = { main = equipped[16], off = equipped[17], score = currentScore } }
    local mains, offs = {}, {}
    local dual = dualWield(class, level)
    for _, candidate in ipairs(pool) do
        local item = candidate.item
        if usable(item) then
            if item.equip == "INVTYPE_2HWEAPON" then
                local score = Planner.SlotScore(item, profile, 16)
                if not result.twoHand or score > result.twoHand.score then
                    result.twoHand = { main = item, mainEntry = candidate.entry, score = score }
                end
            end
            if mainTypes[item.equip] then mains[#mains + 1] = candidate end
            if offOther[item.equip] or (dual and offWeapons[item.equip]) then offs[#offs + 1] = candidate end
        end
    end
    for _, m in ipairs(mains) do
        local mainScore = Planner.SlotScore(m.item, profile, 16)
        -- Without an off hand the main hand alone still counts.
        if not result.pair or mainScore > result.pair.score then
            result.pair = { main = m.item, mainEntry = m.entry, score = mainScore }
        end
        for _, o in ipairs(offs) do
            -- Two choice rewards of one quest cannot both be taken.
            local mg, og = m.entry and m.entry.choiceGroup, o.entry and o.entry.choiceGroup
            local same = o.item == m.item or (o.key and o.key == m.key) or (mg and mg == og)
            if not same then
                local score = mainScore + Planner.SlotScore(o.item, profile, 17)
                if score > result.pair.score then
                    result.pair = { main = m.item, off = o.item, mainEntry = m.entry, offEntry = o.entry, score = score }
                end
            end
        end
    end
    return result
end

-- Best in slot, computed by GearPilot from a pool of { item, entry, key } with the weights of a profile:
-- per slot the highest score; rings and trinkets the two best different items; weapons the better of the best
-- two-hand weapon and the best main + off hand (WeaponSets). Two choice rewards of one quest are never both
-- picked: the slot that loses least takes its next best item. Returns a list in slot order:
-- { slot, item, entry, score }, slots without a usable item are left out.
local function groupOf(candidate) return candidate and candidate.entry and candidate.entry.choiceGroup end
-- Slot groups for choice conflicts: both rings count as one, both trinkets, main and off hand.
local function slotGroup(slot)
    if slot == 12 then return 11 elseif slot == 14 then return 13 elseif slot == 17 then return 16 end
    return slot
end
local function selectBest(pool, profile, class, level, maxLevel, excluded)
    local best, pairs2 = {}, { [11] = {}, [13] = {} }
    local function usable(item)
        return item and item.stats and (item.minLevel or 0) <= (maxLevel or level)
            and Planner.CanUse(item, class, math.max(level, item.minLevel or 0))
            and not Planner.FitIssue(item, profile, class, maxLevel or level)
    end
    local function allowed(candidate, slot)
        local group = groupOf(candidate)
        return not (group and excluded[slot] and excluded[slot][group])
    end
    local weapons = {}
    for _, candidate in ipairs(pool) do
        local item = candidate.item
        local slots = usable(item) and targetSlots[item.equip]
        if slots then
            local slot = slots[1]
            if slot == 16 or slot == 17 then
                if allowed(candidate, 16) then weapons[#weapons + 1] = candidate end
            elseif slot == 11 or slot == 13 then
                local score=Planner.SlotScore(item,profile,slot)
                if score>0 and allowed(candidate, slot) then
                    table.insert(pairs2[slot], { item = item, entry = candidate.entry, score = score })
                end
            elseif allowed(candidate, slot) then
                local score = Planner.SlotScore(item, profile, slot)
                if score>0 and (not best[slot] or score > best[slot].score) then
                    best[slot] = { slot = slot, item = item, entry = candidate.entry, score = score }
                end
            end
        end
    end
    for first, list in pairs(pairs2) do
        table.sort(list, function(a, b) return a.score > b.score end)
        local taken, takenGroup = {}, {}
        for _, choice in ipairs(list) do
            local id, group = choice.item.id, groupOf(choice)
                if not (id and taken[id]) and not (group and takenGroup[group]) and fitsPair(choice.item,best[first] and best[first].item) then
                local slot = best[first] and first + 1 or first
                best[slot] = { slot = slot, item = choice.item, entry = choice.entry, score = choice.score }
                if id then taken[id] = true end
                if group then takenGroup[group] = true end
                if slot == first + 1 then break end
            end
        end
    end
    local sets = Planner.WeaponSets(weapons, {}, profile, class, level, maxLevel)
    local pick = sets.pair
    if sets.twoHand and (not pick or sets.twoHand.score >= pick.score) then pick = sets.twoHand end
    if pick then
        best[16] = { slot = 16, item = pick.main, entry = pick.mainEntry, score = Planner.SlotScore(pick.main, profile, 16) }
        if pick.off then
            best[17] = { slot = 17, item = pick.off, entry = pick.offEntry, score = Planner.SlotScore(pick.off, profile, 17) }
        end
    end
    return best
end
local function total(best)
    local sum = 0
    for _, pick in pairs(best) do sum = sum + (pick.score or 0) end
    return sum
end
-- First choice group used by two slot groups, with those slot groups; nil without a conflict.
local function conflict(best)
    local seen = {}
    for slot, pick in pairs(best) do
        local group = pick.entry and pick.entry.choiceGroup
        if group then
            local slots = seen[group] or {}
            seen[group] = slots
            local key = slotGroup(slot)
            local known = false
            for _, other in ipairs(slots) do if other == key then known = true end end
            if not known then slots[#slots + 1] = key end
            if #slots > 1 then return group, slots end
        end
    end
    return nil
end
function Planner.BestInSlot(pool, profile, class, level, maxLevel)
    local excluded = {}
    local best = selectBest(pool, profile, class, level, maxLevel, excluded)
    for _ = 1, 30 do
        local group, slots = conflict(best)
        if not group then break end
        -- Leave the group out of the slot where that costs least.
        local chosen, chosenBest, chosenTotal
        for _, slot in ipairs(slots) do
            excluded[slot] = excluded[slot] or {}
            excluded[slot][group] = true
            local trial = selectBest(pool, profile, class, level, maxLevel, excluded)
            local sum = total(trial)
            if not chosenTotal or sum > chosenTotal then chosen, chosenBest, chosenTotal = slot, trial, sum end
            excluded[slot][group] = nil
        end
        excluded[chosen][group] = true
        best = chosenBest
    end
    local list = {}
    for _, slot in ipairs(Planner.slots) do
        if best[slot[1]] then list[#list + 1] = best[slot[1]] end
    end
    return list
end

-- Alternatives use the same slot scoring and source constraints as the automatic set. Weapon ranks
-- compare the whole weapon setup, so a one-hand weapon can benefit from an eligible off hand.
function Planner.RankBiSSlots(pool, profile, class, level, maxLevel)
    maxLevel=maxLevel or level
    local best={}
    for _,pick in ipairs(Planner.BestInSlot(pool,profile,class,level,maxLevel)) do best[pick.slot]=pick end
    local slots={}
    local function order(a,b)
        if a.score~=b.score then return a.score>b.score end
        return a.item.id<b.item.id
    end
    for _,candidate in ipairs(pool) do
        local item=candidate.item
        local wearLevel=math.max(level,item.minLevel or 0)
        if item.stats and item.id and (item.minLevel or 0)<=maxLevel and Planner.CanUse(item,class,wearLevel)
            and not Planner.FitIssue(item,profile,class,maxLevel) then
            local ins=targetSlots[item.equip] or {}
            if item.equip=="INVTYPE_WEAPON" and dualWield(class,wearLevel) then ins={16,17} end
            for _,slot in ipairs(ins) do
                local score=Planner.SlotScore(item,profile,slot)
                if score>0 and Planner.CanTargetSlot(item,slot,class,level) then
                    slots[slot]=slots[slot] or {}
                    slots[slot][#slots[slot]+1]={slot=slot,item=item,entry=candidate.entry,score=score}
                end
            end
        end
    end
    for _,rows in pairs(slots) do table.sort(rows,order) end
    local function legal(row,weapons)
        for slot,pick in pairs(best) do
            if slot~=row.slot and (not weapons or slot<16 or slot>17) then
                if not Planner.BisCompatible(row,pick) or (pairedSlot(row.slot)==slot and row.item.id==pick.item.id) then return false end
            end
        end
        return true
    end
    local ranked={}
    for slot,rows in pairs(slots) do
        local hand=slot==16 or slot==17
        local list,options={},{}
        for _,row in ipairs(rows) do
            row.value=row.score
            if hand and row.item.equip~="INVTYPE_2HWEAPON" then
                for _,other in ipairs(slots[slot==16 and 17 or 16] or {}) do
                    if Planner.BisCompatible(row,other) and legal(other,true) then
                        row.value=row.score+other.score;row.partner=other;break
                    end
                end
            end
            if slot~=17 or row.partner then
                options[#options+1]=row
                if legal(row,hand) then list[#list+1]=row end
            end
        end
        local function byValue(a,b)
            if a.value~=b.value then return a.value>b.value end
            return order(a,b)
        end
        local pick=best[slot]
        table.sort(list,function(a,b)
            if pick and (a.item.id==pick.item.id)~=(b.item.id==pick.item.id) then return a.item.id==pick.item.id end
            return byValue(a,b)
        end)
        if #options>#list then table.sort(options,byValue);list.options=options end
        for index,row in ipairs(list) do row.rank=index end
        ranked[slot]=list
    end
    return ranked,best
end

-- Profile weights as text, for caches that depend on them.
function Planner.Signature(profile)
    local keys = {}
    for key, value in pairs(profile or {}) do
        if type(value) == "number" then keys[#keys + 1] = key .. "=" .. value end
    end
    table.sort(keys)
    return (profile and profile.key or "") .. ":" .. table.concat(keys, ",")
end

-- Wishlist text for sharing: "GP1:" then item IDs separated by commas, "!" after the ID marks a goal.
function Planner.ExportWishlist(items)
    local ids = {}
    for id in pairs(items) do ids[#ids + 1] = id end
    table.sort(ids)
    local parts = {}
    for _, id in ipairs(ids) do parts[#parts + 1] = id .. (items[id].goal and "!" or "") end
    return "GP1:" .. table.concat(parts, ",")
end
function Planner.ImportWishlist(text)
    if type(text) ~= "string" then return nil end
    local body = text:match("GP1:([%d!,%s]+)")
    if not body then return nil end
    local items, count = {}, 0
    for id, goal in body:gmatch("(%d+)(!?)") do
        items[tonumber(id)] = { goal = goal == "!" }
        count = count + 1
    end
    return count > 0 and items or nil
end

-- Grey quests: Classic's rule for the highest quest level that gives (almost) no experience.
function Planner.GreyLevel(level)
    if level <= 5 then return 0 end
    if level <= 39 then return level - 5 - math.floor(level / 10) end
    if level <= 59 then return level - 1 - math.floor(level / 5) end
    return level - 9
end
function Planner.IsGrey(questLevel, playerLevel)
    return type(questLevel) == "number" and questLevel > 0 and questLevel <= Planner.GreyLevel(playerLevel)
end

-- Chain status: a step that is not done counts as skipped (breadcrumbs, optional quests) when a done or
-- accepted step builds on it. With step.pre (the prerequisites of each step, from Sources.Chain) only the
-- real predecessors of your progress count, so an independent required quest stays open; without it every
-- step before the last progress counts. Marks step.skipped; returns done count (skipped included), next index
-- and whether the chain is begun.
function Planner.ChainStatus(steps)
    local lastProgress, byID, graph = 0, {}, true
    for i, step in ipairs(steps) do
        if step.done or step.active then lastProgress = i end
        if step.id then byID[step.id] = step end
        if type(step.pre) ~= "table" then graph = false end
    end
    local behind = {}
    if graph then
        local function mark(step, depth)
            if depth > 30 then return end
            for _, id in ipairs(step.pre) do
                if not behind[id] then
                    behind[id] = true
                    if byID[id] then mark(byID[id], depth + 1) end
                end
            end
        end
        for _, step in ipairs(steps) do
            if step.done or step.active then mark(step, 0) end
        end
    end
    local done, nextIndex = 0, nil
    for i, step in ipairs(steps) do
        local before = graph and behind[step.id] or (not graph and i < lastProgress)
        step.skipped = not step.done and not step.active and before or nil
        if step.done or step.skipped then done = done + 1
        elseif not step.active and not nextIndex then nextIndex = i end
    end
    return done, nextIndex, lastProgress > 0
end

-- Quest upgrades by zone: one entry per zone with the summed gain, best first.
function Planner.ByZone(results)
    local zones, list = {}, {}
    for _, result in ipairs(results) do
        local row = result.entry.row
        local zone = row and row.zone or "?"
        local entry = zones[zone]
        if not entry then
            entry = { key = "zone:" .. zone, zone = zone, results = {}, gain = 0 }
            zones[zone] = entry
            list[#list + 1] = entry
        end
        entry.results[#entry.results + 1] = result
        entry.gain = entry.gain + result.gain
    end
    table.sort(list, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.zone < b.zone
    end)
    return list
end

-- Sources of the page with all upgrades, each with its own switch: { key, label }.
Planner.upgradeSources = { { "Bags", "Bags" }, { "Quests", "Quests" }, { "Dungeons", "Dungeons" }, { "Raids", "Raids" },
    { "Vendors", "Vendors" }, { "Auction", "Auction house" }, { "Crafted", "Crafting" } }
local function raidDrop(entry)
    local row = entry.source == "Dungeons" and entry.row
    return row and (row.raid or GP.ForeverRaid and GP.ForeverRaid(row.name)) and true or false
end
-- A quest you have to go into a dungeon or raid for needs that switch as well.
function Planner.SourceWanted(entry, include)
    if raidDrop(entry) then return include.Raids == true end
    if not include[entry.source] then return false end
    local row = entry.source == "Quests" and entry.row
    if row and row.raidQuest then return include.Raids == true end
    return not (row and row.dungeonQuest) or include.Dungeons == true
end

-- Keep the original score order inside each source group.
function Planner.UpgradeGroups(results)
    local groups = { {}, {}, {}, {}, {} }
    local groupFor = { Bags = 1, Quests = 2, Dungeons = 3 }
    for _, result in ipairs(results) do
        local group = groups[raidDrop(result.entry) and 4 or groupFor[result.entry.source] or 5]
        group[#group + 1] = result
    end
    return groups
end

-- Dungeon upgrades: per dungeon the expected gain of one run (gain x drop chance; an unknown chance counts
-- with its loot table estimate or UNKNOWN_CHANCE and is marked), its bosses and the dungeon quests with an upgrade.
Planner.UNKNOWN_CHANCE = 0.1
function Planner.ByDungeon(dropResults, questResults)
    local dungeons, list = {}, {}
    for _, result in ipairs(dropResults) do
        local row = result.entry.row
        local entry = dungeons[row.name]
        if not entry then
            entry = { key = "dungeon:" .. row.name, name = row.name, row = row, results = {}, quests = {}, expected = 0, dropExpected = 0,
                unknown = 0, low = row.level, high = row.level }
            dungeons[row.name] = entry
            list[#list + 1] = entry
        end
        entry.results[#entry.results + 1] = result
        local gain = result.gain * (row.chance or row.estimate or Planner.UNKNOWN_CHANCE)
        entry.dropExpected = entry.dropExpected + gain
        entry.expected = entry.expected + gain
        if not row.chance and not row.estimate then entry.unknown = entry.unknown + 1 end
        if not row.chance and row.estimate then entry.estimated = (entry.estimated or 0) + 1 end
        entry.low = math.min(entry.low, row.level)
        entry.high = math.max(entry.high, row.level)
    end
    for _, result in ipairs(questResults or {}) do
        local row = result.entry.row
        local name = row.dungeonQuest
        if name then
            local entry = dungeons[name]
            if not entry then
                -- A dungeon with only a quest upgrade is still worth the trip.
                entry = { key = "dungeon:" .. name, name = name, row = { name = name, level = row.level }, results = {},
                    quests = {}, expected = 0, dropExpected = 0, unknown = 0, low = row.level, high = row.level }
                dungeons[name] = entry
                list[#list + 1] = entry
            end
            entry.quests[#entry.quests + 1] = result
            entry.expected = entry.expected + result.gain
        end
    end
    table.sort(list, function(a, b)
        if a.expected ~= b.expected then return a.expected > b.expected end
        return a.name < b.name
    end)
    return list
end

-- Bag items worth getting rid of: gear the class cannot use, or that loses against what you wear in every
-- slot it fits. Items another addon reserves (CraftPilot plans) are kept.
function Planner.Clutter(bagItems, equipped, profile, class, level, reserved)
    local list = {}
    for _, entry in ipairs(bagItems) do
        local item = entry.item
        local tool = GP.Stats and GP.Stats.IsTool and GP.Stats.IsTool(item)
        if not (reserved and item.id and reserved[item.id]) and not tool then
            local result = Planner.Compare(item, equipped, profile, class, level)
            if result and not result.worn then
                local reason
                if result.usable == false then
                    reason = "unusable"
                elseif result.gain and result.gain < 0 and (item.minLevel or 0) <= level then
                    reason = "worse"
                end
                if reason then
                    list[#list + 1] = { key = entry.key, entry = entry, item = item, reason = reason,
                        gain = result.gain, percent = result.percent, slot = result.slot }
                end
            end
        end
    end
    table.sort(list, function(a, b) return (a.item.sellPrice or 0) > (b.item.sellPrice or 0) end)
    return list
end

-- Differences between two value tables, for the detail panel.
function Planner.Diff(new, old)
    local out = {}
    local a, b = new and new.stats or {}, old and old.stats or {}
    for _, key in ipairs(GP.Stats and GP.Stats.order or {}) do
        local delta = (a[key] or 0) - (b[key] or 0)
        if math.abs(delta) > 0.001 then out[#out + 1] = { key = key, delta = delta } end
    end
    return out
end

-- What a point is worth changes on the way to 60. One percent crit or hit is one percent of your damage: little at
-- level 20, a lot at 60, while a point of strength is worth about the same all the way. A weapon counts 14 attack
-- power per point of damage per second as long as plain swings do most of the work; at 60 talents and abilities
-- shift that to what WoWSims Forever measures. Level 60 keeps the weights of the profile.
local _, GP = ...
local Profiles = GP.Profiles

-- Damage at a level as a share of the damage at 60: weapons of that level plus attack power for swings, the damage
-- of the ranks of the main nukes for spells. {level, share}
local SWING = { { 1, .06 }, { 10, .15 }, { 20, .31 }, { 30, .46 }, { 40, .63 }, { 50, .80 }, { 60, 1 } }
local SPELL = { { 1, .02 }, { 10, .05 }, { 20, .15 }, { 30, .23 }, { 40, .41 }, { 50, .65 }, { 60, 1 } }
-- everything that comes in percent of your damage or of the hits you take
local PERCENT = { "CRIT", "SCRIT", "HIT", "SHIT", "HASTE", "DODGE", "PARRY", "BLOCK", "DEF" }
-- less sitting and drinking while leveling: worth a bit more until 50, then it fades out
local PAUSE = {
    swing = { STA = .2, SPI = .15 }, spell = { STA = .15, SPI = .2, INT = .1 }, tank = { SPI = .1 },
}
local AP_PER_DPS, WAND_LOW = 14, 2.5

local function share(curve, level)
    for i = 2, #curve do
        local low, high = curve[i - 1], curve[i]
        if level <= high[1] then
            return low[2] + (high[2] - low[2]) * (math.max(level, low[1]) - low[1]) / (high[1] - low[1])
        end
    end
    return 1
end
Profiles.PercentShare = function(kind, level) return share(kind == "spell" and SPELL or SWING, level) end

local kinds = { caster = "spell", healer = "spell", tank = "tank" }

-- A copy of a profile for a level below 60; profile.at60 is the one it came from.
function Profiles.ForLevel(profile, level)
    if not profile or profile.key == "custom" or type(level) ~= "number" or level >= 60 or profile.at60 then return profile end
    local kind = kinds[profile.archetype or profile.key] or "swing"
    local result = {}
    for key, value in pairs(profile) do result[key] = value end
    local percent = share(kind == "spell" and SPELL or SWING, level)
    -- WoWSims measures with all raid buffs, which about double what a percent is worth next to a plain point
    if profile.scoring == "wowsims" then percent = percent * (1 - .5 * math.min(1, (60 - level) / 10)) end
    for _, key in ipairs(PERCENT) do
        if result[key] then result[key] = result[key] * percent end
    end
    -- from plain swings at 20 to the measured value at 60; druids in their forms do not swing the weapon
    local early = math.max(0, math.min(1, (60 - level) / 40))
    for power, weapon in pairs({ AP = "DPS", RAP = "RDPS" }) do
        local points, worth = profile[power], profile[weapon]
        if kind == "swing" and points and worth and worth > points * 8 then
            result[weapon] = worth + (points * AP_PER_DPS - worth) * early
        end
    end
    if kind == "spell" and profile.WAND and profile.WAND >= 1 then
        result.WAND = profile.WAND + (WAND_LOW - profile.WAND) * early
    end
    local pause = math.min(1, (60 - level) / 10)
    for key, extra in pairs(PAUSE[kind]) do result[key] = (result[key] or 0) + extra * pause end
    result.at60, result.level = profile, level
    return result
end

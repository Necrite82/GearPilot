-- Item values for scoring. The game's item stats miss most caster, healer and hunter values on Forever
-- (spell power, healing, mana per 5, crit and hit chance are "Equip:" lines), so the tooltip is read too.
local _, GP = ...
local Stats = {}
GP.Stats = Stats

-- Game stat keys -> GearPilot keys. Several client keys can mean the same value.
Stats.keys = {
    ITEM_MOD_STRENGTH_SHORT = "STR", ITEM_MOD_AGILITY_SHORT = "AGI", ITEM_MOD_STAMINA_SHORT = "STA",
    ITEM_MOD_INTELLECT_SHORT = "INT", ITEM_MOD_SPIRIT_SHORT = "SPI",
    ITEM_MOD_ATTACK_POWER_SHORT = "AP", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP",
    ITEM_MOD_SPELL_POWER_SHORT = "SP", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SPELL_DAMAGE",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HEAL",
    ITEM_MOD_MANA_REGENERATION_SHORT = "MP5", ITEM_MOD_POWER_REGEN0_SHORT = "MP5",
    ITEM_MOD_CRIT_RATING_SHORT = "CRIT", ITEM_MOD_CRIT_MELEE_RATING_SHORT = "CRIT",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = "CRIT", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "SCRIT",
    ITEM_MOD_HIT_RATING_SHORT = "HIT", ITEM_MOD_HIT_MELEE_RATING_SHORT = "HIT",
    ITEM_MOD_HIT_RANGED_RATING_SHORT = "HIT", ITEM_MOD_HIT_SPELL_RATING_SHORT = "SHIT",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "DEF", ITEM_MOD_DODGE_RATING_SHORT = "DODGE",
    ITEM_MOD_PARRY_RATING_SHORT = "PARRY", ITEM_MOD_BLOCK_RATING_SHORT = "BLOCK",
    ITEM_MOD_BLOCK_VALUE_SHORT = "BLOCKVAL", ITEM_MOD_HASTE_RATING_SHORT = "HASTE",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS", RESISTANCE0_NAME = "ARMOR",
    ITEM_MOD_FIRE_RESISTANCE_SHORT = "FIRE_RESIST", RESISTANCE2_NAME = "FIRE_RESIST",
}

-- Rating points per 1 % at level 60 (the rate the client uses for ratings on Classic items).
Stats.ratingPerPercent = { CRIT = 14, SCRIT = 14, HIT = 10, SHIT = 8, DODGE = 12, PARRY = 15, BLOCK = 5 }

-- Lines that are not permanent item values.
local skip = {
    "use:", "benutzen:", "chance on hit", "trefferchance:", "bei treffer", "set:", "set bonus", "setbonus", "cooldown", "abklingzeit",
    "chance on ", "every time", "jedes mal", "jedesmal", "harmful spell", "schädlichen zauber", "your pet", "eures begleiters", "eurem begleiter",
    "tu mascota", " to undead", " to demons", " to beasts", " undead ", " untote", " dämonen", " no-muertos", " no muertos", " demonios",
    " doubled ", " verdoppelt ", " additional ", " zusätzlich",
    " when ", " whenever ", " while ", " if you ", " each time ", " have a chance ", " has a chance ", "chance to trigger", "chance to grant",
    "uso:", "probabilidad al acertar", "probabilidad al golpear:", "al acertar:", "conjunto:", "reutilización",
    " cuando ", " mientras ", " si tu ", " cada vez que ", " tiene una probabilidad ", " contra ", " reduce ", " disminuye ",
    " wenn ", " nachdem ", " solange ", " während ", " mit einer chance ", " eine chance, ",
    " against ", " gegen untote", " gegen dämonen", " gegen ziele", " gegen wildtiere", " gegen mechanische", " gegen elementare", " gegen humanoide", " gegen drachkin",
    " gegen riesen",
    "reduces ", "decreases ", "verringert ", "senkt ",
    -- "Chance, beim Wirken eines Schadenszaubers ..."
    " anlegen: chance", " equip: chance", " equipar: probabilidad", " das wirken von ",
    " wichtel ", " your imp",
    " less than ", " weniger als ", " menos de ", " menos del ", " received ", " erlitten", " recibid",
}
-- Spell school words -> GearPilot key; each school keeps its own key so a fire scale does not count frost.
local schools = {
    { "fire", "SCHOOL_FIRE" }, { "feuer", "SCHOOL_FIRE" }, { "frost", "SCHOOL_FROST" },
    { "shadow", "SCHOOL_SHADOW" }, { "schatten", "SCHOOL_SHADOW" }, { "arcane", "SCHOOL_ARCANE" }, { "arkan", "SCHOOL_ARCANE" },
    { "nature", "SCHOOL_NATURE" }, { "natur", "SCHOOL_NATURE" }, { "holy", "SCHOOL_HOLY" }, { "heilig", "SCHOOL_HOLY" },
    { "fuego", "SCHOOL_FIRE" }, { "escarcha", "SCHOOL_FROST" }, { "sombra", "SCHOOL_SHADOW" }, { "arcano", "SCHOOL_ARCANE" },
    { "naturaleza", "SCHOOL_NATURE" }, { "sagrad", "SCHOOL_HOLY" },
}
Stats.schoolKeys = { "SCHOOL_FIRE", "SCHOOL_FROST", "SCHOOL_SHADOW", "SCHOOL_ARCANE", "SCHOOL_NATURE", "SCHOOL_HOLY" }

local function has(text, ...)
    for i = 1, select("#", ...) do
        if text:find(select(i, ...), 1, true) then return true end
    end
    return false
end

local function percentOrRating(key, number, text)
    -- "Deals 25 damage ... block", "Chance, Euer Ziel mit einem Blitz zu treffen, der 204 Schaden verursacht": a number
    -- that is neither a percent nor a rating is something else
    if not text:find("%%") and not has(text, "rating", "wertung", "índice") then return nil end
    if not text:find("%%") and has(text, "rating", "wertung", "índice") then
        number = number / Stats.ratingPerPercent[key]
    end
    -- no item gives this much for good, so the line speaks of something else
    if number > 10 then return nil end
    return key, number
end

-- One tooltip line -> key, value. English, German and Spanish client texts; unknown lines give nil.
function Stats.Lower(text)
    return text:gsub("[A-Z]",string.lower):gsub("Ä","ä"):gsub("Ö","ö"):gsub("Ü","ü"):gsub("Í","í")
end

function Stats.ParseLine(line, nested)
    if type(line) ~= "string" then return nil end
    local text = " " .. Stats.Lower(line):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. " "
    -- "Attack Power in Cat, Bear, and Dire Bear forms only"
    if has(text, "attack power", "angriffskraft", "poder de ataque") and has(text, "cat,", "katzen", "felin")
        and has(text, "form", "gestalt") then
        local amount = tonumber(text:match("([0-9]+)"))
        if amount then return "FORM_AP", amount end
    end
    local cut
    for _, word in ipairs(skip) do
        local at = text:find(word, 1, true)
        if at and (not cut or at < cut) then cut = at end
    end
    if cut then
        -- The condition belongs to the second half: "+30 Attack Power, doubled against Mechanical units." Before it
        -- may stand a whole statement that always holds.
        if nested then return nil end
        local head = text:sub(1, cut)
        local stop
        -- a comma only ends the statement before "doubled against ..."; "by 90, while you are in Hyjal" is one condition
        local ends = has(text:sub(cut, cut + 12), " doubled ", " verdoppelt ") and "()[%.,] " or "()%. "
        for at in head:gmatch(ends) do stop = at end
        if not stop then return nil end
        return Stats.ParseLine(head:sub(1, stop - 1), true)
    end
    -- "critical strike chance of your Holy Shock spell", "Heilung von 'Heiliges Licht'": one spell, not all of them
    if text:match("chance of your ") and not text:match("chance of your %a+ spells ") or text:match(" '[^']+'[ ,%.]") then return nil end
    if text:match(" for %d+ sec") or text:match(" für %d+ sek") or text:match(" durante %d+ s") or text:match("^%s*%(%d+%)")
        or text:match("%s%-%d") then return nil end
    -- "Zauber und Angriffe verursachen 2 Schattenschaden": added damage, not spell power
    if text:match("zauber und angriffe .-verursachen ") or text:match("spells and attacks .-deal ") then return nil end
    -- "Stellt in Wäldern und Grünland alle 5 Sek. 4 Mana wieder her": only there
    if text:match("stellt in .- alle 5 sek") or text:match("^[^%.]* per 5 sec in .- areas") then return nil end
    -- "per 5 sec." / "alle 5 Sek.": the 5 is not the value, nor is a range or a percent earlier in the line.
    local number = text:match("alle 5 sek%.? ([0-9]+)") or text:match("([0-9]+) %a+ per 5 sec") or text:match("([0-9]+) %a+ every 5 sec")
        or text:gsub("5 se[ck]", ""):gsub("cada 5 s", ""):match("([0-9]+[%.,]?[0-9]*)") -- not %d: in some locales it takes half of an "ó" for a digit
    if not number then return nil end
    local value = tonumber((number:gsub(",", ".")))
    if not value or value <= 0 then return nil end
    if has(text, "fire resistance", "feuerwiderstand", "resistencia al fuego", "resistencia a fuego") then return "FIRE_RESIST", value end
    if has(text, "mana", "maná") and has(text, "5 sec", "5 sek", "cada 5 s") then return "MP5", value end
    -- the rest of the values are points, only chances come in percent
    local percent = text:find(number .. "%s*%%")
    if has(text, "health", "gesundheit", "leben", "salud") and has(text, "5 sec", "5 sek", "cada 5 s") then return "HP5", value end
    local healing = has(text, "healing done", "healing power", "damage and healing", "healing and damage",
        "heilungsmacht", "verursachte heilung", "zugefügte heilung", "hervorgerufene heilung", "schaden und heilung", "heilung und schaden",
        "eure heilung um", "sanación", "poder de curación") or text:match("%+%d+ healing%.?%s*$") or text:match("%+%d+ heilung%.?%s*$")
    local damage = has(text, "damage", "schaden", "daño")
    -- "Schaden und Heilung" of weapon lines aside, a Spanish line of this kind always speaks of spells ("hechizos").
    local spells = has(text, "spell", "zauber", "magic", "magisch", "hechizo", "mágic")
    local shared = spells and has(text,"and attacks","and abilities","und angreifen","und angriffen",
        "und angriffe","und fähigkeiten","melee and ranged","nahkampf- und distanzangriff","y ataques","y facultades","y los ataques","cuerpo a cuerpo y a distancia")
    if percent and (healing or damage) then return nil end
    if healing and damage then
        local healAt=text:find("healing",1,true) or text:find("heilung",1,true) or text:find("sanación",1,true) or text:find("curación",1,true)
        local damageAt=text:find("damage",1,true) or text:find("schaden",1,true) or text:find("daño",1,true)
        local first,last=math.min(healAt,damageAt),math.max(healAt,damageAt)
        local firstValue=tonumber(text:sub(first,last-1):match("([0-9]+)"))
        local lastValue=tonumber(text:sub(last):match("([0-9]+)"))
        if firstValue and lastValue then
            if healAt<damageAt then return "HEAL",firstValue,"SPELL_DAMAGE",lastValue end
            return "HEAL",lastValue,"SPELL_DAMAGE",firstValue
        end
        return "SP", value
    end
    if healing then return "HEAL", value end
    if spells and damage then
        for _, school in ipairs(schools) do
            if text:find(school[1], 1, true) then return school[2], value end
        end
        return "SPELL_DAMAGE", value
    end
    if has(text, "ranged attack power", "distanzangriffskraft", "fernkampfangriffskraft", "poder de ataque a distancia") then return "RAP", value end
    if has(text, "attack power", "angriffskraft", "poder de ataque") then return "AP", value end
    if has(text, "critical", "kritisch", "crítico") then return percentOrRating(spells and not shared and "SCRIT" or "CRIT",value,text) end
    if has(text, "chance to hit", "trefferchance", "zu treffen", "hit chance", "hit rating", "trefferwertung",
        "probabilidad de golpear", "índice de golpe", "probabilidad de acertar") then
        return percentOrRating(spells and not shared and "SHIT" or "HIT",value,text)
    end
    if has(text, "defense", "verteidigung", "defensa") then return "DEF", value end
    if has(text, "dodge", "ausweichen", "auszuweichen", "ausweichwertung", "esquivar", "esquive") then return percentOrRating("DODGE",value,text) end
    if has(text, "parry", "parieren", "parierwertung", " parar ", "parada") then return percentOrRating("PARRY",value,text) end
    if has(text, "block value", "blockwert", "valor de bloqueo") then return "BLOCKVAL", value end
    -- "42 Block" on a shield is how much it stops; a chance names its percent or a rating.
    if text:match("^%s*%+?%d+ block%s*$") or text:match("^%s*%+?%d+ blocken%s*$") or text:match("^%s*%+?%d+ bloqueo%s*$")
        or text:match("^%s*%+?%d+ p%. de bloqueo%s*$") then return "BLOCKVAL", value end
    if has(text, "block", "blocken", "bloque") then return percentOrRating("BLOCK",value,text) end
    return nil
end

-- A use, a proc or anything else on the item that no stat stands for.
local triggers = { "use:", "benutzen:", "uso:", "equip:", "anlegen:", "equipar:", "chance on hit:", "trefferchance:",
    "probabilidad al golpear:", "probabilidad al acertar:" }
function Stats.HasEffect(lines)
    for _, line in ipairs(lines or {}) do
        local text = Stats.Lower(line):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", "")
        for _, trigger in ipairs(triggers) do
            if text:sub(1, #trigger) == trigger and not Stats.ParseLine(line) then return true end
        end
    end
    return false
end

-- Game stats plus tooltip lines -> one table of GearPilot keys. Tooltip values only fill keys the game stats
-- do not already have, so nothing is counted twice. Weapon DPS is split: ranged weapons and wands get their
-- own keys because they matter very differently to hunters, casters and melee.
function Stats.Combine(raw, lines, item)
    local out = {}
    for key, value in pairs(raw or {}) do
        local mapped = Stats.keys[key]
        if mapped and type(value) == "number" then
            if mapped == "FIRE_RESIST" or mapped == "CRIT" or mapped == "HIT" then
                out[mapped] = math.max(out[mapped] or value, value)
            else
                out[mapped] = (out[mapped] or 0) + value
            end
        end
    end
    local fromTip = {}
    for _, line in ipairs(lines or {}) do
        local key, value, second, secondValue = Stats.ParseLine(line)
        if key then fromTip[key] = (fromTip[key] or 0) + value end
        if second then fromTip[second] = (fromTip[second] or 0) + secondValue end
    end
    if fromTip.SP and out.SPELL_DAMAGE==fromTip.SP and not fromTip.SPELL_DAMAGE then out.SPELL_DAMAGE=nil end
    if fromTip.SPELL_DAMAGE and out.SP==fromTip.SPELL_DAMAGE and not fromTip.SP then out.SP=nil end
    for key, value in pairs(fromTip) do
        if not out[key] or out[key] == 0 then out[key] = value end
    end
    if fromTip.HIT and not fromTip.SHIT then out.SHIT=nil end
    if fromTip.CRIT and not fromTip.SCRIT then out.SCRIT=nil end
    -- Crit, hit, dodge, parry and block count per 1 %. The Forever client's item stats give these as ratings
    -- (an item with "+1 % crit" says 14), the tooltip says the percent: the tooltip wins; a rating alone is
    -- converted at the level 60 rate.
    for key, rate in pairs(Stats.ratingPerPercent) do
        if fromTip[key] then
            out[key] = fromTip[key]
        elseif out[key] and out[key] > 3 then
            out[key] = out[key] / rate
        end
    end
    if out.DPS and item then
        local equip = item.equip
        if equip == "INVTYPE_RANGEDRIGHT" and item.subclassID == 19 then
            out.WAND, out.DPS = out.DPS, nil
        elseif equip == "INVTYPE_RANGED" or equip == "INVTYPE_RANGEDRIGHT" or equip == "INVTYPE_THROWN" then
            out.RDPS, out.DPS = out.DPS, nil
        end
    end
    return out
end

local function tooltipLines(link)
    local lines = {}
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return lines end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return lines end
    for i = 2, #data.lines do
        local text = data.lines[i].leftText
        if type(text) == "string" then lines[#lines + 1] = text end
    end
    return lines
end

-- Rings and trinkets may be worn twice unless the item itself (or its equip category) limits them.
-- GetItemUniqueness returns category/max; GetItemUniquenessByID also reports ownership-unique items.
function Stats.ItemLimits(ref)
    local unique, category, maximum
    if C_Item and type(C_Item.GetItemUniquenessByID) == "function" then
        local ok, isUnique, _, count, id = pcall(C_Item.GetItemUniquenessByID, ref)
        if ok then
            if type(isUnique) == "boolean" then unique = isUnique end
            if type(id) == "number" and id > 0 then category, maximum = id, count end
        end
    end
    if C_Item and type(C_Item.GetItemUniqueness) == "function" then
        local ok, id, count = pcall(C_Item.GetItemUniqueness, ref)
        if ok and type(id) == "number" and id > 0 then category, maximum = id, count end
    end
    -- Older clients can lack both APIs. The localized tooltip still states the item's restriction.
    if unique == nil and not category then
        for _, line in ipairs(tooltipLines(ref)) do
            local text = line:lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if text:match("^unique") or text:match("^einzigartig") then
                unique = (tonumber(text:match("%((%d+)%)")) or 1) == 1
                break
            end
        end
    end
    return unique == true, category, type(maximum) == "number" and maximum or nil
end

-- Profession tools and profession gear: never "can go", even when your class cannot wield them.
-- Known tools by ID, tool names (EN/DE), and tooltip lines naming a profession ("Requires Engineering",
-- "Fishing +5", "Angeln um 5 erhöht").
Stats.toolIDs = {
    [2901] = true, [7005] = true, [5956] = true, [6219] = true, [10498] = true, [9149] = true, [778] = true,
    [756] = true, [1959] = true, [20723] = true, [6256] = true, [6365] = true, [6366] = true, [6367] = true,
    [12225] = true, [19022] = true, [19970] = true, [12709] = true, [19901] = true,
}
local toolNames = { "fishing pole", "mining pick", "skinning knife", "blacksmith hammer", "arclight spanner",
    "angelrute", "spitzhacke", "kürschnermesser", "schmiedehammer", "bogenlicht" }
Stats.professions = { "fishing", "mining", "herbalism", "skinning", "blacksmithing", "engineering", "enchanting",
    "leatherworking", "tailoring", "alchemy", "cooking", "first aid", "angeln", "bergbau", "kräuterkunde",
    "kürschnerei", "schmiedekunst", "ingenieurskunst", "verzauberkunst", "lederverarbeitung", "schneiderei",
    "alchemie", "kochkunst", "erste hilfe" }
function Stats.IsToolText(name, lines)
    local lower = (name or ""):lower()
    for _, pattern in ipairs(toolNames) do
        if lower:find(pattern, 1, true) then return true end
    end
    for _, line in ipairs(lines or {}) do
        local text = line:lower()
        for _, profession in ipairs(Stats.professions) do
            if text:find(profession, 1, true) and (text:find("requires", 1, true) or text:find("benötigt", 1, true)
                or text:find("%d") ) then
                return true
            end
        end
    end
    return false
end
local tools = {}
function Stats.IsTool(item)
    if not item then return false end
    if item.id and Stats.toolIDs[item.id] then return true end
    if item.classID == 2 and item.subclassID == 20 then return true end -- fishing poles
    local key = item.link or item.id
    if key == nil then return false end
    if tools[key] == nil then tools[key] = Stats.IsToolText(item.name, item.link and tooltipLines(item.link) or {}) end
    return tools[key]
end

-- Classes line of the tooltip ("Classes: Priest, Warlock"), read in the game so Blizzard's hotfixes count
-- (Magician's Cord became usable by priests and warlocks on Dec 1, 2026). nil: no class restriction.
function Stats.TooltipClasses(lines)
    local label = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED:match("^(.-)%%s") or "Classes: "
    for _, line in ipairs(lines or {}) do
        if line:sub(1, #label) == label then
            local classes = {}
            for name in line:sub(#label + 1):gmatch("[^,]+") do classes[name:match("^%s*(.-)%s*$")] = true end
            return classes
        end
    end
    return nil
end
function Stats.ClassListed(classes, class)
    if not classes then return true end
    local names = { class }
    for _, list in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
        if list[class] then names[#names + 1] = list[class] end
    end
    for _, name in ipairs(names) do
        if classes[name] then return true end
    end
    return false
end

local cache, classes, effects = {}, {}, {}
function Stats.ClearCache() cache, classes, effects = {}, {}, {} end
function Stats.Read(link, item)
    if not link then return nil end
    if cache[link] then
        if item then item.classes, item.effect = classes[link], effects[link] end
        return cache[link]
    end
    local raw = C_Item.GetItemStats and C_Item.GetItemStats(link)
    if not raw then return nil end
    local lines = tooltipLines(link)
    local values = Stats.Combine(raw, lines, item)
    classes[link] = Stats.TooltipClasses(lines)
    effects[link] = Stats.HasEffect(lines)
    if item then item.classes, item.effect = classes[link], effects[link] end
    Stats.misses = (Stats.misses or 0) + 1
    cache[link] = values
    return values
end

-- Display order and names for the comparison in the detail panel.
Stats.order = {
    "STR", "AGI", "STA", "INT", "SPI", "AP", "FORM_AP", "RAP", "SP", "SPELL_DAMAGE", "HEAL", "SCHOOL", "SCHOOL_FIRE", "SCHOOL_FROST",
    "SCHOOL_SHADOW", "SCHOOL_ARCANE", "SCHOOL_NATURE", "SCHOOL_HOLY", "MP5", "CRIT", "SCRIT",
    "HIT", "SHIT", "DEF", "DODGE", "PARRY", "BLOCK", "BLOCKVAL", "ARMOR", "DPS", "RDPS", "WAND", "HASTE", "HP5",
}
Stats.names = {
    FORM_AP = "Attack power in animal forms", STR = "Strength", AGI = "Agility", STA = "Stamina", INT = "Intellect", SPI = "Spirit",
    AP = "Attack power", RAP = "Ranged attack power", SP = "Spell damage and healing", SPELL_DAMAGE = "Spell damage only", HEAL = "Healing",
    SCHOOL = "School spell damage", SCHOOL_FIRE = "Fire spell damage", SCHOOL_FROST = "Frost spell damage",
    SCHOOL_SHADOW = "Shadow spell damage", SCHOOL_ARCANE = "Arcane spell damage", SCHOOL_NATURE = "Nature spell damage",
    SCHOOL_HOLY = "Holy spell damage", MP5 = "Mana per 5 sec.", CRIT = "Critical strike %", SCRIT = "Spell critical strike %",
    HIT = "Hit %", SHIT = "Spell hit %", DEF = "Defense", DODGE = "Dodge %", PARRY = "Parry %", BLOCK = "Block %",
    BLOCKVAL = "Block value", ARMOR = "Armor", DPS = "Weapon DPS", RDPS = "Ranged weapon DPS", WAND = "Wand DPS",
    HASTE = "Haste", HP5 = "Health per 5 sec.",
}

-- Language files: each one only applies for its client, esES.lua serves esES and esMX, and the Spanish table
-- has every German key with the same format codes.
local files = {}
for line in io.lines("GearPilotPro/GearPilotPro.toc") do
    local file = line:match("^(Locale[^#]*%.lua)%s*$")
    if file then files[#files + 1] = "GearPilotPro/" .. file:gsub("\\", "/") end
end
assert(files[1] == "GearPilotPro/Locale.lua" and #files == 3, "Locale.lua first, then the language files")

local saved = GetLocale
local function load(locale)
    GetLocale = function() return locale end
    local GP = {}
    for _, file in ipairs(files) do assert(loadfile(file))("GearPilotPro", GP) end
    return GP
end
-- GP.L asks for the client language on every call, so each check runs right after its load
local english = load("enUS")
assert(next(english.locales) == nil and english.L("Bags") == "Bags")
local mexico = load("esMX")
assert(mexico.L("Bags") == "Bolsas" and mexico.locales.esMX and not mexico.locales.esES)
local german = load("deDE")
assert(german.L("Bags") == "Taschen" and german.L("no such key") == "no such key" and not german.locales.esES)
local spain = load("esES")
assert(spain.L("Bags") == "Bolsas" and spain.L("no such key") == "no such key" and not spain.locales.deDE)

local function codes(text)
    local list = {}
    for code in text:gsub("%%%%", ""):gmatch("%%[-+ #0]*%d*%.?%d*%a") do list[#list + 1] = code end
    for code in text:gmatch("|c%x%x%x%x%x%x%x%x") do list[#list + 1] = code end
    return table.concat(list, " ") .. " " .. select(2, text:gsub("%%%%", "")) .. " " .. select(2, text:gsub("\n", ""))
end
local de, es = german.locales.deDE, spain.locales.esES
for key, text in pairs(de) do
    assert(es[key], "Spanish misses: " .. key)
    assert(codes(es[key]) == codes(key) and codes(text) == codes(key), "format codes differ: " .. key)
end
for key in pairs(es) do assert(de[key], "German misses: " .. key) end
GetLocale = saved

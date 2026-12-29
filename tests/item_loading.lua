-- Items the client forgets again, and items that are not in Forever.
local handlers, requests, inCache = {}, {}, { [10] = true }
local env = setmetatable({}, { __index = _G })
env.CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, name, fn) handlers[name] = fn end }
end
env.C_Item = {
    GetItemInfo = function(ref)
        local id = type(ref) == "number" and ref or tonumber(ref:match("item:(%d+)"))
        if not inCache[id] then return nil end
        return "Item " .. id, "item:" .. id, 4, 60, 60, "Armor", "Leather", 1, "INVTYPE_HEAD", 1, 10, 4, 2
    end,
    RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end,
}
env.SlashCmdList = {}
local GP = { Planner = { slots = {} }, settings = {}, Sources = {}, Profiles = {},
    Stats = { Read = function() return { AGI = 10 } end, ItemLimits = function() end } }
local refreshes = 0
GP.ScheduleRefresh = function() refreshes = refreshes + 1 end
local chunk = assert(loadfile("GearPilotPro/Client.lua"))
if setfenv then setfenv(chunk, env) else
    local file = assert(io.open("GearPilotPro/Client.lua", "rb"))
    chunk = assert(load(file:read("*a"), "Client", "t", env))
    file:close()
end
chunk("GearPilotPro", GP)
local function loaded(id, success) handlers.OnEvent(nil, "ITEM_DATA_LOAD_RESULT", id, success) end

-- read once, then dropped by the client: still the same item, nothing asked again
local first = GP.ItemData(10)
assert(first.name == "Item 10" and first.stats.AGI == 10)
inCache[10] = nil
assert(GP.ItemData(10) == first and not requests[10], "a known item is kept")

-- an item that arrives late is picked up
assert(GP.ItemData(11).loading)
inCache[11] = true
loaded(11, true)
assert(GP.ItemData(11).name == "Item 11" and requests[11] == 1)

-- not in Forever: reported as loaded every time, but never there
for _ = 1, 20 do
    GP.ItemData(12)
    loaded(12, true)
end
assert(requests[12] == 3, "asked " .. tostring(requests[12]) .. " times")
assert(not GP.ItemData(12).loading, "no longer waiting for it")
assert(refreshes == 4, "redraws " .. refreshes)

-- refused at once: asked a single time
GP.ItemData(13)
loaded(13, false)
GP.ItemData(13)
assert(requests[13] == 1)

-- the same item with an enchant is read on its own
inCache[11] = nil
assert(GP.ItemData("item:11:664").loading, "links are not kept")

-- ForeverDB knows the drop of a new raid boss, only the loot table knows its name
local S = { Planner = { inventoryTypes = { [17] = true } }, L = function(s) return s end }
assert(loadfile("GearPilotPro/Sources.lua"))("GearPilotPro", S)
local found
local ok, rows = pcall(S.Sources.Build, {
    item = { [500] = { "Chopper", 4, 60, 70, 2, 1, 17 } }, drop = { [500] = { 900, 2857 } }, npc = {}, quest = {},
}, { class = "HUNTER", faction = "Horde", minChance = .02, att = {
    instances = { { id = 2900, name = "Barrow Deeps", raid = true, forever = true, level = 60, bosses = { { name = "Elder Tangleclaw", npcs = { 900 }, items = { 500 } } } } } } })
assert(ok, rows)
for _, row in ipairs(rows) do if row.itemID == 500 then found = row end end
assert(found and found.boss == "Elder Tangleclaw" and found.chance == .2857, "the boss has a name")
print("PASS item loading")

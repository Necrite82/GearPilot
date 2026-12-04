local _, GP = ...
local R = {}
GP.RaidPrep = R

local lastRequest, ready
local function safe(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

function R.Request()
    if not RequestRaidInfo then return end
    local now = GetTime and GetTime() or 0
    if lastRequest and now - lastRequest < 20 then return end
    lastRequest = now
    RequestRaidInfo()
end

function R.Ready()
    ready = true
end

function R.Status(dungeon)
    if not (ready and GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
    local localized = GP.Sources.DungeonName(dungeon)
    for index = 1, GetNumSavedInstances() do
        local name, _, reset, _, locked, extended, _, raid, _, _, encounters, completed = GetSavedInstanceInfo(index)
        name, locked, extended, raid = safe(name), safe(locked), safe(extended), safe(raid)
        if raid and (locked or extended) and (name == dungeon.name or name == localized) then
            local status = { total = safe(encounters), completed = safe(completed), reset = safe(reset), bosses = {} }
            if GetSavedInstanceEncounterInfo then
                for i = 1, status.total or 0 do
                    local boss, _, killed = GetSavedInstanceEncounterInfo(index, i)
                    boss, killed = safe(boss), safe(killed)
                    if boss and type(killed) == "boolean" then status.bosses[boss] = killed end
                end
            end
            return status
        end
    end
    return { completed = 0, bosses = {}, fresh = true }
end

function R.BossState(status, boss)
    if not status then return nil end
    local killed = status.bosses[boss.name]
    if killed ~= nil then return killed end
    for _, npc in ipairs(boss.npcs or {}) do
        local name = GP.Names and GP.Names.Get(npc)
        if name and status.bosses[name] ~= nil then return status.bosses[name] end
    end
    if status.fresh then return false end
end

function R.Opportunities(dungeon, results, wishes, status)
    if not dungeon.bosses or #dungeon.bosses == 0 then
        local names, count = {}, 0
        for _, result in ipairs(results) do
            local row = result.entry.row
            if result.gain > 0 and row.boss and not names[row.boss] and R.BossState(status, { name = row.boss }) ~= true then
                names[row.boss] = true
                count = count + 1
            end
        end
        return count
    end
    local items, count = {}, 0
    for _, result in ipairs(results) do
        if result.gain > 0 then items[result.item.id] = true end
    end
    for item, wish in pairs(wishes) do if not wish.got then items[item] = true end end
    for _, boss in ipairs(dungeon.bosses or {}) do
        if R.BossState(status, boss) ~= true then
            for _, item in ipairs(boss.items) do
                if items[item] then count = count + 1; break end
            end
        end
    end
    return count
end

function R.FireSwaps(entries, equipment, profile, player)
    local P, results = GP.Planner, {}
    for _, entry in ipairs(entries) do
        local item = entry.item
        if item.stats and (item.stats.FIRE_RESIST or 0) > 0 and (item.minLevel or 0) <= player.level then
            local fire = P.Compare(item, equipment, { FIRE_RESIST = 1 }, player.class, player.level)
            if fire and fire.gain and fire.gain > 0 then
                local score = P.Compare(item, equipment, profile, player.class, player.level, fire.slot)
                if score and score.gain then
                    results[#results+1] = { item = item, fire = fire.gain, score = score.gain, slot = fire.slot, current = score.current }
                end
            end
        end
    end
    table.sort(results, function(a, b)
        if a.fire ~= b.fire then return a.fire > b.fire end
        if a.score ~= b.score then return a.score > b.score end
        return a.item.id < b.item.id
    end)
    return results
end

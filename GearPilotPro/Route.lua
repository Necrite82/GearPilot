-- Waypoints to quest givers. With TomTom every step of a quest chain gets its own arrow; without it the game's
-- map waypoint points at the next open step and moves on by itself when a quest is accepted or turned in.
local _, GP = ...
local Route = {}
GP.Route = Route
local L = GP.L
local S = GP.Sources

local function say(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffe0b050GearPilot|r " .. text) end
end

local function onQuest(id)
    return C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) or false
end

-- One step of a chain: quest, giver name, giver spot.
function Route.Step(questID, turnIn)
    local db = ForeverDB
    if not db then return nil end
    local quest = db.quest and db.quest[questID]
    local givers = db.qg
    if turnIn then givers = db.qe end
    local ref = givers and givers[questID] and givers[questID][1]
    local spot = S.Spot(db, ref)
    local uiMap, x, y = S.MapPoint(spot)
    return {
        id = questID, title = S.QuestTitle(questID, quest and quest[1] or ("#" .. questID)),
        level = quest and quest[2], minLevel = quest and quest[3], giver = S.GiverName(db, ref), spot = spot, uiMap = uiMap, x = x, y = y,
        zone = S.MapName(uiMap), done = S.QuestDone(questID), active = onQuest(questID),
    }
end

function Route.Chain(questID)
    local steps = {}
    if not ForeverDB then return steps end
    local player = GP.Player()
    local ids, parents = S.Chain(ForeverDB, questID, player.faction, player.raceBit, S.QuestDone, player.class, onQuest)
    for _, id in ipairs(ids) do
        local step = Route.Step(id)
        step.pre = parents and parents[id] or {}
        steps[#steps + 1] = step
    end
    return steps
end

local function complete(id)
    return C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
end

function Route.NextNeeded(chain)
    local done, nextIndex = GP.Planner.ChainStatus(chain)
    if done == #chain then return nil, done end
    local active
    for i, step in ipairs(chain) do
        if step.active and not step.done then
            if complete(step.id) then return i, done end
            active = active or i
        end
    end
    return active or nextIndex, done
end

-- The next quest of a chain you can pick up: not done, not in your log, and nothing before it still open.
function Route.NextGiver(chain)
    GP.Planner.ChainStatus(chain)
    local open = {}
    for _, step in ipairs(chain) do if not step.done and not step.skipped then open[step.id] = true end end
    for _, step in ipairs(chain) do
        if open[step.id] and not step.active then
            local free = true
            for _, pre in ipairs(step.pre or {}) do if open[pre] then free = false end end
            if free then return step end
        end
    end
    return nil
end

-- Use the turn-in NPC for complete quests and a known open objective for active quests.
function Route.QuestDestination(step)
    if not step.active or step.done then
        return step.spot, "Accept", step.giver, step.zone
    end
    if complete(step.id) then
        local target = Route.Step(step.id, true)
        if not target then return nil, "Turn in" end
        return target.spot, "Turn in", target.giver, target.zone
    end
    local qr = GP.QuestRoute
    local position = qr.Position()
    local closest, distance
    for _, objective in ipairs(qr.Objectives(ForeverDB, step.id, position)) do
        local task = { kind = "objective", quest = step, p = objective.p, label = objective.label,
            item = objective.item, npc = objective.npc, ref = objective.ref, buy = objective.buy }
        if qr.ObjectiveState(task) == false and not qr.TaskDone(task) then
            local map, x, y = qr.MapPoint(task)
            local d = position and qr.Distance(position, objective.p) or 0
            if map and x and y and (not closest or d < distance) then
                closest, distance = { world = false, map = map, x = x, y = y }, d
            end
        end
    end
    return closest, "Complete objectives", nil, closest and S.MapName(closest.map)
end

-- Availability from the quest log and known requirements, independent of route filters.
function Route.QuestAccess(questID)
    local chain = Route.Chain(questID)
    local _, index = GP.Planner.ChainStatus(chain)
    local quest = chain[#chain]
    if not quest or quest.id ~= questID then return L("Quest status unknown"), nil, chain end
    if quest.done then return L("Quest completed"), nil, chain end
    if quest.active then return L("In quest log"), nil, chain end
    local nextStep = index and chain[index]
    local db, player = ForeverDB, GP.Player()
    local detail = db.qx and db.qx[questID]
    local log = C_QuestLog
    if not (log and log.IsQuestFlaggedCompleted and log.IsOnQuest) then
        return L("Quest status unknown"), quest.giver and quest or nil, chain
    end
    if GP.Sources.QuestGone(db, questID, GP.Sources.AttIndex(GP.DungeonData)) then
        return L("Not in the game at the moment"), nil, chain
    end
    if detail and GP.Sources.Excluded({ exclusive = type(detail[5]) == "table" and detail[5] or nil }) then
        return L("Alternative quest completed"), nil, chain
    end
    for _, step in ipairs(chain) do
        if step.active then return L("Prerequisite in quest log") .. " · " .. step.title, nil, chain end
    end
    if nextStep and nextStep.id ~= questID then
        if (nextStep.minLevel or 0) > player.level then
            return (L("Next step from level %d.")):format(nextStep.minLevel), nil, chain
        end
        return L("Prerequisite open") .. " · " .. nextStep.title, nextStep, chain
    end
    if (quest.minLevel or 0) > player.level then
        return (L("from level %d")):format(quest.minLevel), nil, chain
    end
    if not detail or not quest.giver then
        return L("Quest status unknown"), quest.giver and quest or nil, chain
    end
    return L("Available by known requirements"), quest, chain
end

local function tomtom()
    return type(TomTom) == "table" and type(TomTom.AddWaypoint) == "function"
end

local function place(step)
    if not (step and step.uiMap and step.x) then return false end
    local title = step.title .. (step.giver and (" · " .. step.giver) or "")
    if tomtom() then
        pcall(TomTom.AddWaypoint, TomTom, step.uiMap, step.x, step.y,
            { title = title, from = "GearPilot", persistent = false, minimap = true, world = true })
        return true
    end
    if not (C_Map and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(step.uiMap)) then return false end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(step.uiMap, step.x, step.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    return true
end

local function describe(step)
    return ("%s · %s%s"):format(step.title, step.giver or "?", step.zone and (", " .. step.zone) or "")
end

-- Waypoint to the giver of one quest. A quest in your log leads on to its objective or its turn-in instead.
function Route.ToGiver(questID)
    Route.queue = nil
    local step = Route.Step(questID)
    if step and step.active and not step.done then
        local spot, _, giver, zone = Route.QuestDestination(step)
        step.uiMap, step.x, step.y = S.MapPoint(spot)
        step.giver, step.zone = giver or L("Complete objectives"), zone
    end
    if place(step) then
        say(L("Waypoint: ") .. describe(step))
    else
        say(L("No position known for this quest giver."))
    end
end

-- Whole chain: every open step (not done, not in the quest log).
function Route.ToChain(questID)
    local open = {}
    local steps = Route.Chain(questID)
    GP.Planner.ChainStatus(steps)
    for _, step in ipairs(steps) do
        if not step.done and not step.active and not step.skipped then open[#open + 1] = step end
    end
    if #open == 0 then
        say(L("Every quest of this chain is done or already in your quest log."))
        return
    end
    if tomtom() then
        local placed = 0
        for _, step in ipairs(open) do
            if place(step) then placed = placed + 1 end
        end
        say((L("%d waypoints set (TomTom)."):format(placed)))
        return
    end
    for i, step in ipairs(open) do step.index, step.total = i, #open end
    Route.queue = open
    Route.Next(true)
end

-- Several quests (a zone, a dungeon): every open quest giver, nearest first.
function Route.ToMany(questIDs)
    local open, seen = {}, {}
    for _, id in ipairs(questIDs) do
        if not seen[id] then
            seen[id] = true
            local step = Route.Step(id)
            if step and not step.done and not step.active then
                step.distance = S.Distance(step.spot) or math.huge
                open[#open + 1] = step
            end
        end
    end
    table.sort(open, function(a, b) return a.distance < b.distance end)
    if #open == 0 then
        say(L("Every quest of this chain is done or already in your quest log."))
        return
    end
    if tomtom() then
        local placed = 0
        for _, step in ipairs(open) do
            if place(step) then placed = placed + 1 end
        end
        say((L("%d waypoints set (TomTom)."):format(placed)))
        return
    end
    for i, step in ipairs(open) do step.index, step.total = i, #open end
    Route.queue = open
    Route.Next(true)
end

-- Waypoint to an NPC (a vendor).
function Route.ToNPC(ref, title)
    Route.queue = nil
    local spot = ForeverDB and S.Spot(ForeverDB, ref)
    local uiMap, x, y = S.MapPoint(spot)
    local step = { title = title, giver = S.GiverName(ForeverDB or {}, ref), uiMap = uiMap, x = x, y = y, zone = S.MapName(uiMap) }
    if place(step) then
        say(L("Waypoint: ") .. describe(step))
    else
        say(L("No position known for this quest giver."))
    end
end

-- Waypoint to any spot (a dungeon entrance).
function Route.ToSpot(spot, title, where)
    Route.queue = nil
    local uiMap, x, y = S.MapPoint(spot)
    local step = { title = title, giver = where, uiMap = uiMap, x = x, y = y, zone = S.MapName(uiMap) }
    if place(step) then
        say(L("Waypoint: ") .. describe(step))
    else
        say(L("No position known for this quest giver."))
    end
end

-- Game waypoint: next open step of the queue.
function Route.Next(announce)
    local queue = Route.queue
    if not queue then return end
    while queue[1] and (S.QuestDone(queue[1].id) or onQuest(queue[1].id)) do table.remove(queue, 1) end
    local step = queue[1]
    if not step then
        Route.queue = nil
        say(L("Quest chain finished."))
        return
    end
    if place(step) then
        say((L("Step %d of %d: "):format(step.index, step.total)) .. describe(step))
    elseif announce then
        say(L("No position known for this quest giver.") .. " " .. describe(step))
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_ACCEPTED")
events:RegisterEvent("QUEST_TURNED_IN")
events:SetScript("OnEvent", function()
    if Route.queue then C_Timer.After(0.5, function() Route.Next(false) end) end
end)

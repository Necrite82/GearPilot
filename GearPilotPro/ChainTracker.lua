-- One pinned dungeon quest chain, independent of the quest route and the main window.
local _, GP = ...
local S, L, P = GP.Style, GP.L, GP.Planner
local C = S.palette
local T = {}
GP.ChainTracker = T

local function settings()
    if not GP.settings then return nil end
    local saved = GP.settings.chainTracker
    if type(saved) ~= "table" then saved = {}; GP.settings.chainTracker = saved end
    return saved
end

function T.Selection()
    local saved = settings()
    if saved and type(saved.questID) == "number" and saved.questID > 0 then return saved end
end

local function complete(id)
    return C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
end

local function objectivePoint(step)
    local QR = GP.QuestRoute
    local position = QR.Position()
    local closest, distance
    for _, o in ipairs(QR.Objectives(ForeverDB, step.id, position)) do
        local task = {kind = "objective", quest = step, p = o.p, label = o.label, item = o.item, npc = o.npc, buy = o.buy}
        if QR.ObjectiveState(task) == false and not QR.TaskDone(task) then
            local map, x, y = QR.MapPoint(task)
            local d = position and QR.Distance(position, o.p) or 0
            if map and x and y and (not closest or d < distance) then
                closest, distance = {world = false, map = map, x = x, y = y}, d
            end
        end
    end
    return closest
end

function T.Current()
    local selected = T.Selection()
    local db = selected and GP.Sources.Database()
    if not (db and db.quest and db.quest[selected.questID]) then return nil end
    local steps = GP.Route.Chain(selected.questID)
    if #steps == 0 then return nil end
    local done, nextIndex = P.ChainStatus(steps)
    local state = {total = #steps, done = done, title = steps[#steps].title}
    if done == #steps then return state end

    local active, ready
    for i, step in ipairs(steps) do
        if step.active and not step.done then
            active = active or i
            if not ready and complete(step.id) then ready = i end
        end
    end
    local index = ready or active or nextIndex
    local step = steps[index]
    state.step, state.index = step, index
    if ready then
        local destination = GP.Route.Step(step.id, true)
        state.action = L("Turn in")
        state.place = destination.uiMap and destination.x and destination.y and destination.spot
        state.giver, state.zone = destination.giver, destination.zone
    elseif active then
        state.action = L("Complete objectives")
        state.objectives = GP.QuestInfo.Objectives(step.id)
        state.place = objectivePoint(step)
    elseif (step.minLevel or 0) > GP.Player().level then
        state.action, state.locked = L("Next step from level %d."):format(step.minLevel), true
    else
        state.action = L("Accept")
        state.place = step.uiMap and step.x and step.y and step.spot
        state.giver, state.zone = step.giver, step.zone
    end
    return state
end

local WIDTH = 286
local frame = S.Surface(UIParent, "window")
frame:SetSize(WIDTH, 112)
frame:SetPoint("RIGHT", UIParent, "RIGHT", -45, -78)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()
_G.GearPilotProChainTracker = frame

frame:SetScript("OnDragStart", function() frame:StartMoving() end)
frame:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local saved = settings()
    local point, _, relative, x, y = frame:GetPoint(1)
    saved.point, saved.relative, saved.x, saved.y = point, relative, x, y
end)

local close = S.Button(frame, 20, 18, "x", function() T.Hide() end)
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -7, -7)

local dungeon = S.Text(frame, "GameFontNormalSmall", 12, 10, WIDTH - 48)
dungeon:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
local chain = S.Text(frame, "GameFontHighlightSmall", 12, 28, WIDTH - 24)
local progress = S.Text(frame, "GameFontDisableSmall", 12, 45, WIDTH - 24)
local action = S.Text(frame, "GameFontNormalSmall", 12, 62, WIDTH - 24)
local title = S.Text(frame, "GameFontHighlight", 12, 79, WIDTH - 24)
local link = GP.QuestInfo.Hotspot(frame, title)
frame:SetScript("OnHide", function() GP.QuestInfo.Hide(link) end)
local objectives = S.Text(frame, "GameFontDisableSmall", 12, 97, WIDTH - 24)

local bar = frame:CreateTexture(nil, "ARTWORK")
bar:SetHeight(3)
bar:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
local fill = frame:CreateTexture(nil, "OVERLAY")
fill:SetHeight(3)
fill:SetPoint("LEFT", bar, "LEFT")
fill:SetColorTexture(C.action[1], C.action[2], C.action[3], 1)

local state
local waypoint = S.Button(frame, 81, 21, L("Waypoint"), function()
    if state and state.place then GP.Route.ToSpot(state.place, state.step.title, state.giver) end
end)
local map = S.Button(frame, 56, 21, L("Map"), function()
    local selected = T.Selection()
    if selected then GP.Map.Chain(selected.questID) end
end)
local function scale(amount)
    local saved = settings()
    local value = tonumber(saved.scale) or 100
    if value ~= value then value = 100 end
    saved.scale = math.min(150, math.max(70, math.floor(value + amount)))
    frame:SetScale(saved.scale / 100)
    T.Refresh()
end
local smaller = S.Button(frame, 20, 21, "-", function() scale(-10) end)
local larger = S.Button(frame, 20, 21, "+", function() scale(10) end)
local scaleLabel = S.Text(frame, "GameFontDisableSmall", 0, 0, 40, "", "CENTER")
scaleLabel:ClearAllPoints()
scaleLabel:SetPoint("RIGHT", larger, "LEFT", -3, 0)
smaller:SetPoint("RIGHT", scaleLabel, "LEFT", -3, 0)

local function objectiveText(list)
    local shown, open = {}, 0
    for _, o in ipairs(list or {}) do
        if not o.finished then
            open = open + 1
            if #shown < 2 then shown[#shown + 1] = o.text end
        end
    end
    if open > #shown then shown[#shown + 1] = L("+%d more objectives"):format(open - #shown) end
    return table.concat(shown, "\n")
end

function T.Refresh()
    local selected = T.Selection()
    if not frame:IsShown() or not selected then return end
    state = T.Current()
    local y = 10
    local function put(label, value, color)
        label:SetShown(value and value ~= "" or false)
        if not value or value == "" then return end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -y)
        label:SetText(value)
        if color then label:SetTextColor(color[1], color[2], color[3]) end
        y = y + math.max(13, label:GetStringHeight() or 13) + 3
    end
    put(dungeon, selected.dungeon or L("Dungeon quest tracker"))
    put(chain, state and state.title or selected.title)
    put(progress, state and L("%d of %d done"):format(state.done, state.total))
    bar:SetShown(state ~= nil)
    fill:SetShown(state and state.done > 0 or false)
    if state then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -y)
        bar:SetWidth(WIDTH - 24)
        fill:SetWidth(math.max(1, (WIDTH - 24) * state.done / state.total))
        y = y + 9
    end
    local current = state and state.step
    local where = state and state.giver
    if state and state.zone then where = where and (where .. " · " .. state.zone) or state.zone end
    local status = not state and L("Quest data unavailable.")
        or current and state.action .. (where and (" · " .. where) or "")
        or L("Quest chain finished.")
    put(action, status, state and not current and C.green or C.gold)
    put(title, current and current.title)
    GP.QuestInfo.Set(link, current and current.id, current and current.title)
    local details = objectiveText(state and state.objectives)
    if current and not state.place and not state.locked then
        local unavailable = L("No waypoint for this step.")
        details = details ~= "" and details .. "\n" .. unavailable or unavailable
    end
    put(objectives, details)

    waypoint:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -y)
    waypoint:SetEnabled(current and state.place ~= nil or false)
    map:SetPoint("LEFT", waypoint, "RIGHT", 5, 0)
    map:SetEnabled(state ~= nil)
    larger:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -y)
    scaleLabel:SetText(("%d %%"):format(selected.scale))
    smaller:SetEnabled(selected.scale > 70)
    larger:SetEnabled(selected.scale < 150)
    frame:SetHeight(y + 31)
end

function T.IsShown() return frame:IsShown() end
function T.Show()
    local selected = T.Selection()
    if not selected then return end
    selected.shown = true
    scale(0)
    if selected.point and not frame.placed then
        frame:ClearAllPoints()
        frame:SetPoint(selected.point, UIParent, selected.relative or selected.point, selected.x or 0, selected.y or 0)
    end
    frame.placed = true
    frame:Show()
    T.Refresh()
    if GP.ScheduleRefresh then GP.ScheduleRefresh() end
end
function T.Hide()
    local saved = settings()
    if saved then saved.shown = false end
    frame:Hide()
    if GP.ScheduleRefresh then GP.ScheduleRefresh() end
end
function T.Toggle()
    if T.IsShown() then T.Hide() else T.Show() end
end
function T.Follow(questID, name, questTitle)
    local saved = settings()
    if saved.questID == questID and T.IsShown() then
        T.Hide()
    else
        saved.questID, saved.dungeon, saved.title = questID, name, questTitle
        T.Show()
    end
end

local events, pending = CreateFrame("Frame"), false
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED",
    "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, _questID, success)
    if event == "QUEST_DATA_LOAD_RESULT" and not success then return end
    local selected = T.Selection()
    if event == "PLAYER_ENTERING_WORLD" and selected and selected.shown and not T.IsShown() then T.Show() end
    if not T.IsShown() or pending then return end
    pending = true
    C_Timer.After(.55, function()
        pending = false
        T.Refresh()
    end)
end)

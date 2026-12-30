-- One pinned quest chain in a small window of its own: the item it is for, the current step with its objectives
-- and the quests still to come. Independent of the quest route and the main window.
local _, GP = ...
local S, L, I = GP.Style, GP.L, GP.ItemLinks
local C = S.palette
local T = {}
GP.ChainTracker = T

local WIDTH, MINWIDTH, MAXWIDTH = 280, 190, 520
local MAXHEIGHT = 700
local ROW, FOLLOWING = 16, 5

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
    return C_QuestLog and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) or false
end

-- What you can do with a quest that is not the current step.
local function stepStatus(step, index, nextIndex, level)
    if step.active then
        if complete(step.id) then return L("Ready to turn in"), C.green end
        return L("in quest log"), C.gold
    end
    if (step.minLevel or 0) > level then return L("from level %d"):format(step.minLevel), C.red end
    if index == nextIndex then return L("next"), C.gold end
    return L("open"), C.muted
end

function T.Current()
    local selected = T.Selection()
    local db = selected and GP.Sources.Database()
    if not (db and db.quest and db.quest[selected.questID]) then return nil end
    local steps = GP.Route.Chain(selected.questID)
    if #steps == 0 then return nil end
    local index, done = GP.Route.NextNeeded(steps)
    local state = { total = #steps, done = done, title = steps[#steps].title, later = {} }
    if not index then return state end
    local level = GP.Player().level
    local step = steps[index]
    state.step, state.index = step, index
    if not step.active and (step.minLevel or 0) > level then
        state.action, state.locked = L("Next step from level %d."):format(step.minLevel), true
    else
        local place, action, giver, zone = GP.Route.QuestDestination(step)
        local map, x, y = GP.Sources.MapPoint(place)
        state.place, state.action = map and x and y and place, L(action)
        state.giver, state.zone = giver, zone
        if action == "Complete objectives" then state.objectives = GP.QuestInfo.Objectives(step.id) end
    end
    local _, nextIndex = GP.Planner.ChainStatus(steps)
    for i, other in ipairs(steps) do
        if i ~= index and not other.done and not other.skipped then
            local status, color = stepStatus(other, i, nextIndex, level)
            state.later[#state.later + 1] = { step = other, index = i, status = status, color = color }
        end
    end
    return state
end

local frame = S.Surface(UIParent, "window")
frame:SetSize(WIDTH, 112)
frame:SetPoint("RIGHT", UIParent, "RIGHT", -45, -78)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:SetResizable(true)
frame:Hide()
_G.GearPilotProChainTracker = frame

-- Held by its top left corner, so folding and new steps move the lower edge only.
local function remember()
    local saved = settings()
    local left, top = frame:GetLeft(), frame:GetTop()
    local height = UIParent:GetHeight()
    if left and top and height then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, top - height / (frame:GetScale() or 1))
    end
    local point, _, relative, x, y = frame:GetPoint(1)
    saved.point, saved.relative, saved.x, saved.y = point, relative, x, y
end

local function movable(region)
    region:RegisterForDrag("LeftButton")
    region:SetScript("OnDragStart", function()
        if not settings().locked then frame.moving = true; frame:StartMoving() end
    end)
    region:SetScript("OnDragStop", function()
        if not frame.moving then return end
        frame.moving = nil
        frame:StopMovingOrSizing()
        frame:SetUserPlaced(false)
        remember()
    end)
    return region
end
movable(frame)

-- Small symbols instead of buttons; the tooltip says what they do.
local function symbol(texture, callback)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(14, 14)
    b:SetFrameLevel(frame:GetFrameLevel() + 5)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    if texture then b.icon:SetTexture(texture) end
    b:SetAlpha(.65)
    b:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L(self.label), 1, 1, 1)
        if self.note then GameTooltip:AddLine(L(self.note), .62, .67, .72, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self:SetAlpha(.65); I.Hide(self) end)
    if callback then
        b:SetScript("OnClick", function(self) I.Hide(self); callback() end)
    end
    return b
end

local state, draw
local close = symbol("Interface\\Buttons\\UI-StopButton", function() T.Hide() end)
close.label = "Close"
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -7, -8)
local fold = symbol(nil, function()
    local saved = settings()
    saved.collapsed = not saved.collapsed
    draw()
end)
fold:SetPoint("RIGHT", close, "LEFT", -4, 0)
local lock = symbol(nil, function()
    local saved = settings()
    saved.locked = not saved.locked
    draw()
end)
lock:SetPoint("RIGHT", fold, "LEFT", -4, 0)
-- the lock art has a wide empty border
lock.icon:ClearAllPoints()
lock.icon:SetPoint("CENTER", lock, "CENTER")
lock.icon:SetSize(24, 24)

local map = symbol("Interface\\Icons\\INV_Misc_Map_01", function()
    local selected = T.Selection()
    if selected then GP.Map.Chain(selected.questID, selected.item and GP.ItemData(selected.item)) end
end)
map.label = "Map"
map.icon:SetTexCoord(.08, .92, .08, .92)
local waypoint = symbol(nil, function()
    if state and state.place then GP.Route.ToSpot(state.place, state.step.title, state.giver) end
end)
waypoint.label = "Waypoint"
waypoint.icon:SetAtlas("Waypoint-MapPin-Tracked")

local headIcon = frame:CreateTexture(nil, "ARTWORK")
headIcon:SetSize(16, 16)
headIcon:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -7)
local head = S.Text(frame, "GameFontNormalSmall", 10, 9, 100)
head:SetWordWrap(false)
local headItem = movable(I.Hotspot(frame, head))
local chain = S.Text(frame, "GameFontDisableSmall", 10, 27, 100)
chain:SetWordWrap(false)
local progress = S.Text(frame, "GameFontHighlightSmall", 0, 27, 70, "", "RIGHT")
local bar = frame:CreateTexture(nil, "ARTWORK")
bar:SetHeight(3)
bar:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
local fill = frame:CreateTexture(nil, "OVERLAY")
fill:SetHeight(3)
fill:SetPoint("LEFT", bar, "LEFT")
fill:SetColorTexture(C.action[1], C.action[2], C.action[3], 1)
local action = S.Text(frame, "GameFontNormalSmall", 10, 0, 100)
local objectives = S.Text(frame, "GameFontDisableSmall", 10, 0, 100)
local more = S.Text(frame, "GameFontDisableSmall", 10, 0, 100)
more:SetWordWrap(false)

-- One quest per line. Hover shows its text, a click sets the waypoint, Shift-click links, right-click shares.
local ICON_ACTIVE, ICON_OPEN = "Interface\\GossipFrame\\ActiveQuestIcon", "Interface\\GossipFrame\\AvailableQuestIcon"
local rows = {}
local function row(i)
    local r = rows[i]
    if r then return r end
    r = movable(CreateFrame("Button", nil, frame))
    r:SetHeight(ROW)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(13, 13)
    r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.name = S.Text(r, "GameFontHighlightSmall", 18, 2, 100)
    r.name:SetWordWrap(false)
    r.status = S.Text(r, "GameFontDisableSmall", 0, 2, 0, "", "RIGHT")
    r.status:ClearAllPoints()
    r.status:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -2)
    r.status:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        local step = self.step
        if not step then return end
        local where = (step.giver or L("Quest giver unknown")) .. (step.zone and (", " .. step.zone) or "")
        GP.QuestInfo.Show(self, step.id, step.title, { lines = { where }, hint = L("Click: waypoint") })
    end)
    r:SetScript("OnLeave", function(self) GP.QuestInfo.Hide(self) end)
    r:SetScript("OnHide", function(self) GP.QuestInfo.Hide(self) end)
    r:SetScript("OnClick", function(self, button)
        local step = self.step
        if not step or GP.QuestInfo.Click(step.id, step.title, button) then return end
        if state and state.step == step then
            if state.place then GP.Route.ToSpot(state.place, step.title, state.giver) end
        else
            GP.Route.ToGiver(step.id)
        end
    end)
    rows[i] = r
    return r
end

local function objectiveText(list)
    local shown, open = {}, 0
    for _, o in ipairs(list or {}) do
        if not o.finished then
            open = open + 1
            if #shown < 3 then shown[#shown + 1] = o.text end
        end
    end
    if open > #shown then shown[#shown + 1] = L("+%d more objectives"):format(open - #shown) end
    return table.concat(shown, "\n")
end

local grip = CreateFrame("Button", nil, frame)
grip:SetSize(14, 14)
grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
grip:SetFrameLevel(frame:GetFrameLevel() + 6)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")

-- Draws the last state again. While the corner is dragged the window keeps the size under the mouse.
function draw()
    local selected = T.Selection()
    if not frame:IsShown() or not selected then return end
    local sizing, folded, locked = frame.sizing, selected.collapsed == true, selected.locked == true
    local width = sizing and frame:GetWidth() or math.min(MAXWIDTH, math.max(MINWIDTH, tonumber(selected.width) or WIDTH))
    local limit = sizing and frame:GetHeight() or tonumber(selected.height)
    local inner = width - 20
    local foot = locked and 6 or 13 -- room for the corner to drag
    if not sizing then frame:SetWidth(width) end

    frame:EnableMouse(not locked)
    grip:SetShown(not locked)
    lock.icon:SetTexture("Interface\\Buttons\\LockButton-" .. (locked and "Locked" or "Unlocked") .. "-Up")
    lock.label = locked and "Unlock window" or "Lock window"
    lock.note = not locked and "A locked window can no longer be moved or resized." or nil
    fold.icon:SetTexture("Interface\\Buttons\\UI-" .. (folded and "Plus" or "Minus") .. "Button-Up")
    fold.label = folded and "Unfold" or "Fold up"

    local item = selected.item and GP.ItemData(selected.item)
    local named = item and item.name
    T.waiting = selected.item ~= nil and not named
    local title = state and state.title or selected.title
    local heading = named and (S.QualityColor(item.quality) .. item.name .. "|r") or selected.dungeon or title or L("Quest tracker")
    headIcon:SetShown(named and item.icon ~= nil or false)
    if named and item.icon then headIcon:SetTexture(item.icon) end
    local indent = headIcon:IsShown() and 20 or 0
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + indent, -9)
    head:SetWidth(math.max(40, inner - indent - 58))
    head:SetText(heading)
    head:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    I.Set(headItem, named and item or nil)

    local y = 27
    chain:SetWidth(math.max(40, inner - 62))
    chain:SetText(heading ~= title and not (state and state.total == 1) and title or "")
    progress:ClearAllPoints()
    progress:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -y)
    progress:SetText(state and ("%d/%d"):format(state.done, state.total) or "")
    y = y + 16
    bar:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
    fill:SetColorTexture(C.action[1], C.action[2], C.action[3], 1)
    bar:SetShown(state ~= nil)
    fill:SetShown(state and state.done > 0 or false)
    if state then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -y)
        bar:SetWidth(inner)
        fill:SetWidth(math.max(1, inner * state.done / state.total))
        y = y + 8
    end

    local used = 0
    local function quest(step, index, status, color, reserved)
        used = used + 1
        local r = row(used)
        r.step = step
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -y)
        r:SetWidth(inner - (reserved or 0))
        r.icon:SetTexture(step.active and ICON_ACTIVE or ICON_OPEN)
        local current = state.step == step
        r.icon:SetDesaturated(not current and not step.active)
        r.status:SetText(status or "")
        if color then r.status:SetTextColor(color[1], color[2], color[3]) end
        local taken = status and (r.status:GetStringWidth() or 0) + 6 or 0
        r.name:SetWidth(math.max(40, inner - (reserved or 0) - 18 - taken))
        r.name:SetText(("%d. %s"):format(index, step.title))
        local c = current and C.text or C.muted
        r.name:SetTextColor(c[1], c[2], c[3])
        r:Show()
        y = y + ROW
    end
    local function put(label, value, left, color)
        label:SetShown(value ~= nil and value ~= "")
        if not label:IsShown() then return end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + left, -y)
        label:SetWidth(inner - left)
        label:SetText(value)
        if color then label:SetTextColor(color[1], color[2], color[3]) end
        y = y + math.max(12, label:GetStringHeight() or 12) + 3
    end

    local current = state and state.step
    map:SetShown(state ~= nil)
    waypoint:SetShown(current and state.place ~= nil or false)
    if current then
        map:ClearAllPoints()
        map:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -(y + 1))
        waypoint:ClearAllPoints()
        waypoint:SetPoint("RIGHT", map, "LEFT", -4, 0)
        quest(current, state.index, nil, nil, 36)
    else
        map:SetShown(false)
    end
    local where = state and state.giver
    if state and state.zone then where = where and (where .. " · " .. state.zone) or state.zone end
    put(action, not state and L("Quest data unavailable.")
        or current and state.action .. (where and (" · " .. where) or "") or L("Quest chain finished."),
        current and 18 or 0, state and not current and C.green or C.gold)
    local details = ""
    if not folded then
        details = objectiveText(state and state.objectives)
        if current and not state.place and not state.locked then
            local unavailable = L("No waypoint for this step.")
            details = details ~= "" and details .. "\n" .. unavailable or unavailable
        end
    end
    put(objectives, details, 18)

    -- The quests that follow, as many as the window has room for.
    local later = not folded and state and state.later or {}
    if frame.SetResizeBounds then
        local least = y + foot + (#later > 0 and ROW + 3 or 0)
        frame:SetResizeBounds(MINWIDTH, least, MAXWIDTH, folded and least or math.max(least, MAXHEIGHT))
    end
    local room = #later
    if limit then room = math.floor((limit - y - foot - 3 + .5) / ROW) elseif #later > FOLLOWING then room = FOLLOWING + 1 end
    local count = #later <= room and #later or math.max(0, room - 1)
    if #later > 0 then y = y + 3 end
    for i = 1, count do
        local entry = later[i]
        quest(entry.step, entry.index, entry.status, entry.color)
    end
    for i = used + 1, #rows do rows[i].step = nil; rows[i]:Hide() end
    local below = y
    put(more, #later > count and L("+%d more quests"):format(#later - count) or nil, 18)
    if #later > count then y = below + ROW end
    if not sizing then frame:SetHeight(y + foot) end
end

function T.Refresh()
    if not frame:IsShown() or not T.Selection() then return end
    state = T.Current()
    draw()
end

local function scale(amount)
    local saved = settings()
    local value = tonumber(saved.scale) or 100
    if value ~= value then value = 100 end
    saved.scale = math.min(150, math.max(70, math.floor(value + amount)))
    -- Offsets count in the frame's own scale: convert them so the window stays where it is on screen.
    local old, new = S.Zoom(value / 100), S.Zoom(saved.scale / 100)
    local point, _, relative, x, y = frame:GetPoint(1)
    frame:SetScale(new)
    if frame.placed and point and old ~= new then
        x, y = (x or 0) * old / new, (y or 0) * old / new
        frame:ClearAllPoints()
        frame:SetPoint(point, UIParent, relative or point, x, y)
        if saved.point then saved.x, saved.y = x, y end
    end
end

grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" or settings().locked then return end
    I.Hide(grip)
    frame.sizing, frame.before = true, frame:GetHeight()
    frame:StartSizing("BOTTOMRIGHT")
end)
grip:SetScript("OnMouseUp", function()
    if not frame.sizing then return end
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false)
    local saved = settings()
    saved.width = math.floor(frame:GetWidth() + .5)
    -- Only wider or narrower: the number of quests still follows the chain.
    local height = frame:GetHeight()
    if not saved.collapsed and math.abs(height - (frame.before or height)) > 6 then saved.height = math.floor(height + .5) end
    frame.sizing = nil
    remember()
    draw()
end)
frame:SetScript("OnSizeChanged", function() if frame.sizing then draw() end end)
grip:EnableMouseWheel(true)
grip:SetScript("OnMouseWheel", function(_, delta) scale(delta > 0 and 5 or -5) end)
grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L("Drag: window size"), 1, 1, 1)
    GameTooltip:AddLine(L("Mouse wheel: text size"), 1, 1, 1)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", I.Hide)
T.symbols = { close = close, fold = fold, lock = lock, map = map, waypoint = waypoint, grip = grip }

function T.IsShown() return frame:IsShown() end
function T.Show()
    local selected = T.Selection()
    if not selected then return end
    selected.shown = true
    scale(0)
    local first = not frame.placed
    if selected.point and first then
        frame:ClearAllPoints()
        frame:SetPoint(selected.point, UIParent, selected.relative or selected.point, selected.x or 0, selected.y or 0)
    end
    frame.placed = true
    frame:Show()
    T.Refresh()
    if first then remember() end
    if GP.ScheduleRefresh then GP.ScheduleRefresh() end
end
function T.Hide()
    local saved = settings()
    if saved then saved.shown = false end
    if frame.sizing or frame.moving then frame:StopMovingOrSizing() end
    frame.sizing, frame.moving = nil, nil
    frame:Hide()
    if GP.ScheduleRefresh then GP.ScheduleRefresh() end
end
function T.Toggle()
    if T.IsShown() then T.Hide() else T.Show() end
end
function T.Follows(questID)
    local selected = T.Selection()
    return selected ~= nil and selected.questID == questID and T.IsShown()
end
-- Follows a chain up to this quest, or stops when it is the one on screen. item: the reward you want from it.
function T.Follow(questID, name, questTitle, item)
    if T.Follows(questID) then T.Hide(); return end
    local saved = settings()
    saved.questID, saved.dungeon, saved.title, saved.item = questID, name, questTitle, I.Reference(item)
    T.Show()
end

local events, pending = CreateFrame("Frame"), false
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED",
    "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA", "ITEM_DATA_LOAD_RESULT" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, _questID, success)
    if event == "QUEST_DATA_LOAD_RESULT" and not success then return end
    if event == "ITEM_DATA_LOAD_RESULT" and not T.waiting then return end
    local selected = T.Selection()
    if event == "PLAYER_ENTERING_WORLD" and selected and selected.shown and not T.IsShown() then T.Show() end
    if not T.IsShown() or pending then return end
    pending = true
    C_Timer.After(.55, function()
        pending = false
        T.Refresh()
    end)
end)

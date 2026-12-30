-- Quest info on hover (1.3.6): the quest's text where the game has it, Shift-click links it in chat, right-click
-- shares it with your group. The long story text only exists for quests in your quest log; for the others the
-- game's quest link shows title and objectives.
local _, GP = ...
local L = GP.L
local QI = {}
GP.QuestInfo = QI

local function readable(value)
    if value == nil then return false end
    if issecretvalue and issecretvalue(value) then return false end
    if canaccessvalue and not canaccessvalue(value) then return false end
    return true
end
local function say(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffe0b050GearPilot|r " .. text) end
end

function QI.Level(questID)
    local row = type(ForeverDB) == "table" and ForeverDB.quest and ForeverDB.quest[questID]
    local level = row and row[2]
    if type(level) ~= "number" or level <= 0 then level = row and row[3] end
    return type(level) == "number" and level > 0 and level or nil
end
function QI.Title(questID, fallback)
    return GP.Sources.QuestTitle(questID, fallback) or fallback or ("#" .. questID)
end
function QI.LogIndex(questID)
    if not (C_QuestLog and C_QuestLog.GetLogIndexForQuestID) then return nil end
    local ok, index = pcall(C_QuestLog.GetLogIndexForQuestID, questID)
    return ok and type(index) == "number" and index > 0 and index or nil
end

-- Selects a quest in the quest log for the old (index) and the new (questID) interface; returns a function
-- that restores the previous selection.
local function select(questID, index)
    if SelectQuestLogEntry and GetQuestLogSelection then
        local old = GetQuestLogSelection()
        SelectQuestLogEntry(index)
        return function() if old and old > 0 then SelectQuestLogEntry(old) end end
    end
    if C_QuestLog and C_QuestLog.SetSelectedQuest then
        local old = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
        C_QuestLog.SetSelectedQuest(questID)
        return function() if old and old ~= 0 then C_QuestLog.SetSelectedQuest(old) end end
    end
end

-- Story and objective text of a quest in your quest log.
function QI.LogText(questID)
    local index = QI.LogIndex(questID)
    if not index or not GetQuestLogQuestText then return nil end
    local restore = select(questID, index)
    if not restore then return nil end
    local ok, story, objectives = pcall(GetQuestLogQuestText, index)
    restore()
    if not ok then return nil end
    return readable(story) and story ~= "" and story or nil, readable(objectives) and objectives ~= "" and objectives or nil
end

-- Objectives are asked many times a second (route, tracker); the answer is kept for half a second.
local objectiveCache, objectiveTime = {}, 0
function QI.Objectives(questID)
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return {} end
    local now = GetTime and GetTime() or 0
    if now - objectiveTime > .5 then objectiveCache, objectiveTime = {}, now end
    local cached = objectiveCache[questID]
    if cached then return cached end
    local result = QI.ReadObjectives(questID)
    objectiveCache[questID] = result
    return result
end
function QI.ReadObjectives(questID)
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, questID)
    if not ok or type(list) ~= "table" then return {} end
    local result = {}
    for _, o in ipairs(list) do
        if type(o) == "table" and readable(o.text) and o.text ~= "" then result[#result + 1] = o end
    end
    return result
end

function QI.Link(questID, fallback)
    return ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(questID, QI.Level(questID) or 0, QI.Title(questID, fallback))
end

-- What a quest asks for, by ForeverDB (when the game's quest link stays empty): items, creatures, objects.
function QI.Targets(questID, splitItems)
    local db = type(ForeverDB) == "table" and ForeverDB or nil
    local detail = db and db.qx and db.qx[questID]
    local out, items = {}, {}
    if type(detail) ~= "table" then return out, items end
    for _, itemID in ipairs(type(detail[10]) == "table" and detail[10] or {}) do
        local item = GP.ItemData and GP.ItemData(itemID)
        local name = item and item.name or (db.item and db.item[itemID] and db.item[itemID][1])
        if splitItems then
            items[#items + 1] = item and item.name and item or { id = itemID, name = name, loading = true }
        elseif name then
            out[#out + 1] = name
        end
    end
    for _, npcID in ipairs(type(detail[8]) == "table" and detail[8] or {}) do
        local name = (GP.Names and GP.Names.Get(npcID)) or (db.npc and db.npc[npcID] and db.npc[npcID][1])
        if name then out[#out + 1] = name end
    end
    for _, objectID in ipairs(type(detail[9]) == "table" and detail[9] or {}) do
        local name = db.obj and db.obj[objectID] and db.obj[objectID][1]
        if name then out[#out + 1] = name end
    end
    return out, items
end

-- Long story texts are cut after a few sentences, the tooltip should not cover the screen.
local function shorten(text, limit)
    text = text:gsub("\r", ""):gsub("\n\n+", "\n")
    if #text <= limit then return text end
    local cut = text:sub(1, limit)
    local stop = cut:match("^.*()[%.!%?]")
    return (stop and stop > limit / 2 and cut:sub(1, stop) or cut) .. " …"
end

function QI.CanShare(questID)
    if not QI.LogIndex(questID) then return false, L("Only quests in your quest log can be shared.") end
    if not (IsInGroup and IsInGroup()) then return false, L("You are not in a group.") end
    if C_QuestLog and C_QuestLog.IsPushableQuest then
        local ok, pushable = pcall(C_QuestLog.IsPushableQuest, questID)
        if ok and pushable == false then return false, L("This quest cannot be shared.") end
    end
    return true
end
function QI.Share(questID, fallback)
    local ok, why = QI.CanShare(questID)
    if not ok then say(why); return false end
    local restore = select(questID, QI.LogIndex(questID))
    if QuestLogPushQuest then QuestLogPushQuest() end
    if restore then restore() end
    say((L("Shared: %s")):format(QI.Title(questID, fallback)))
    return true
end

-- Puts the quest link into the chat line (opens it when closed).
function QI.Insert(questID, fallback)
    local link = QI.Link(questID, fallback)
    if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return true end
    if ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
    return true
end

-- Shift-click and right-click; returns true when it handled the click.
function QI.Click(questID, fallback, button)
    if not questID then return false end
    if button == "RightButton" then QI.Share(questID, fallback); return true end
    local chatLink = (IsModifiedClick and IsModifiedClick("CHATLINK")) or (IsShiftKeyDown and IsShiftKeyDown())
    if chatLink then return QI.Insert(questID, fallback) end
    return false
end

-- Objectives of a quest that is not in your log: the game's quest link knows them.
local function linkText(questID, level)
    local found, probe = {}, GP.QuestInfoProbe
    if not probe and CreateFrame then
        probe = CreateFrame("GameTooltip", "GearPilotProQuestProbe", UIParent, "GameTooltipTemplate")
        GP.QuestInfoProbe = probe
    end
    if not (probe and probe.SetHyperlink) then return found end
    probe:SetOwner(UIParent, "ANCHOR_NONE")
    probe:ClearLines()
    local ok = pcall(probe.SetHyperlink, probe, ("quest:%d:%d"):format(questID, level or 0))
    for i = 2, ok and probe:NumLines() or 0 do
        local left = _G["GearPilotProQuestProbeTextLeft" .. i]
        local text = left and left:GetText()
        if readable(text) and text:find("%S") then found[#found + 1] = text end
    end
    probe:Hide()
    return found
end

-- Where the quest stands: { text, tone (a colour of the palette) }.
function QI.State(questID)
    if QI.LogIndex(questID) then
        if C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) then return { text = L("Ready to turn in"), tone = "green" } end
        return { text = L("In quest log"), tone = "gold" }
    end
    if GP.Sources.QuestDone(questID) then return { text = L("Quest completed"), tone = "green" } end
    local text, nextStep = GP.Route.QuestAccess(questID)
    if nextStep and nextStep.id == questID then return { text = L("You can take it now"), tone = "action" } end
    return { text = text, tone = nextStep and "red" or "muted" }
end

-- Gear a quest gives your class: { item, name, icon, quality, gain }, and whether you choose one of them.
local rewardsOf, rewardDB
function QI.Rewards(questID)
    local db = type(ForeverDB) == "table" and ForeverDB
    if not (db and db.rew and db.item) then return {}, false end
    if rewardDB ~= db then
        rewardDB, rewardsOf = db, {}
        for item, quests in pairs(db.rew) do
            for _, quest in ipairs(quests) do
                rewardsOf[quest] = rewardsOf[quest] or {}
                table.insert(rewardsOf[quest], item)
            end
        end
    end
    local player, out, choices = GP.Player(), {}, 0
    local fixed = {}
    for _, item in ipairs(db.qrw and db.qrw[questID] and type(db.qrw[questID][4]) == "table" and db.qrw[questID][4] or {}) do fixed[item] = true end
    local profile, equipped = GP.ActiveProfile(), GP.ReadGear()
    for _, id in ipairs(rewardsOf[questID] or {}) do
        local info = db.item[id]
        if info and GP.Sources.ClassAllowed(info[9], player.class) then
            local item = GP.ItemData(id)
            local judged = item.name and GP.Planner.Compare(item, equipped, profile, player.class, player.level)
            local gain = judged and judged.usable and not judged.worn and judged.gain or nil
            if not fixed[id] then choices = choices + 1 end
            out[#out + 1] = { item = id, name = item.name or info[1], icon = item.icon, quality = item.quality or info[2],
                gain = gain and gain >= .5 and gain or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.gain or 0) ~= (b.gain or 0) then return (a.gain or 0) > (b.gain or 0) end
        return a.item < b.item
    end)
    for i = #out, 7, -1 do out[i] = nil end
    return out, choices > 1
end

local function stop(questID, turnIn)
    local step = GP.Route.Step(questID, turnIn)
    if not (step and step.giver) then return nil end
    return step.giver .. (step.zone and ("\n" .. step.zone .. (step.x and ("  %.0f, %.0f"):format(step.x * 100, step.y * 100) or "")) or "")
end

-- Everything the card shows. opts: prefix (before the title), lines (extra lines), hint and right (what a click does),
-- step and steps (place in the chain on display).
function QI.Facts(questID, fallback, opts)
    opts = opts or {}
    local inLog, level = QI.LogIndex(questID) ~= nil, QI.Level(questID)
    local story, objectiveText = QI.LogText(questID)
    local known = type(ForeverDB) == "table" and ForeverDB.quest and ForeverDB.quest[questID]
    fallback = fallback or known and known[1]
    local q = { title = (opts.prefix or "") .. QI.Title(questID, fallback), level = level, state = QI.State(questID),
        step = opts.step, steps = opts.steps, lines = opts.lines, objectives = {}, hints = {} }
    for _, o in ipairs(QI.Objectives(questID)) do q.objectives[#q.objectives + 1] = { text = o.text, done = o.finished } end
    if #q.objectives == 0 then
        local plain = objectiveText and { shorten(objectiveText, 300) } or not inLog and linkText(questID, level) or {}
        if #plain == 0 and not inLog then
            local targets = QI.Targets(questID)
            if #targets > 0 then plain = { table.concat(targets, ", ") } end
        end
        for _, text in ipairs(plain) do q.objectives[#q.objectives + 1] = { text = text } end
    end
    q.story = story and shorten(story, 420) or nil
    if type(ForeverDB) == "table" then
        q.from, q.to = stop(questID), stop(questID, true)
        q.rewards, q.choice = QI.Rewards(questID)
        local after = ForeverDB.qx and ForeverDB.qx[questID] and ForeverDB.qx[questID][7]
        local quest = type(after) == "number" and ForeverDB.quest and ForeverDB.quest[after]
        if quest then q.after = QI.Title(after, quest[1]) end
    end
    q.rewards = q.rewards or {}
    local xp = GP.QuestXP and GP.QuestXP.Get(questID, level)
    if xp and xp.xp and xp.xp > 0 then q.xp = L("Experience") .. ": " .. GP.QuestXP.Text(xp.xp) end
    if opts.hint then q.hints[1] = opts.hint end
    q.hints[#q.hints + 1] = L("Shift-click: link in chat")
    q.hints[#q.hints + 1] = opts.right or inLog and L("Right-click: share with your group") or nil
    return q
end

function QI.Show(owner, questID, fallback, opts, reloaded)
    QI.owner, QI.shown = owner, { questID, fallback, opts, reloaded = reloaded }
    -- 1.3.7: the game can answer a load request at once (inside this call); the busy flag and the single reload
    -- keep that answer from showing the card again and again (C stack overflow).
    QI.busy = true
    local facts = QI.Facts(questID, fallback, opts)
    if GP.QuestCard then
        GP.QuestCard.Show(owner, facts)
    else
        -- until the game was started again after the update the card is missing
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:AddLine(facts.title, 1, .82, 0, true)
        for _, o in ipairs(facts.objectives) do GameTooltip:AddLine("- " .. o.text, 1, 1, 1, true) end
        GameTooltip:Show()
    end
    if not reloaded and C_QuestLog and C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, questID) end
    QI.busy = false
end
function QI.Hide(owner)
    -- never the card of something else
    if owner and QI.owner ~= owner then return end
    QI.owner, QI.shown = nil, nil
    if GP.QuestCard then GP.QuestCard.Hide() else GameTooltip:Hide() end
end

-- The game answers a quest request later: show the tooltip again with the loaded text.
if CreateFrame then
    local events = CreateFrame("Frame")
    events:RegisterEvent("QUEST_DATA_LOAD_RESULT")
    events:SetScript("OnEvent", function(_, _, questID, ok)
        local shown = QI.shown
        if QI.busy or not ok or not shown or shown.reloaded then return end
        if shown[1] == questID and QI.owner and QI.owner:IsVisible() then
            QI.Show(QI.owner, shown[1], shown[2], shown[3], true)
        end
    end)
end

-- Invisible button over a quest icon; QI.Set gives it a quest (nil hides it).
function QI.Hotspot(parent, icon, margin)
    local b = CreateFrame("Button", nil, parent)
    margin = margin or 3
    b:SetPoint("TOPLEFT", icon, "TOPLEFT", -margin, margin)
    b:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", margin, -margin)
    b:SetFrameLevel(parent:GetFrameLevel() + 3)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", function(self) if self.questID then QI.Show(self, self.questID, self.questTitle, self.questOpts) end end)
    b:SetScript("OnLeave", function(self) QI.Hide(self) end)
    b:SetScript("OnHide", function(self) QI.Hide(self) end)
    b:SetScript("OnClick", function(self, button)
        if self.questID and not QI.Click(self.questID, self.questTitle, button) and self.fallthrough then
            self.fallthrough(button)
        end
    end)
    b:Hide()
    return b
end
function QI.Set(hotspot, questID, title, opts)
    if not hotspot then return end
    hotspot.questID, hotspot.questTitle, hotspot.questOpts = questID, title, opts
    hotspot:SetShown(questID ~= nil)
end

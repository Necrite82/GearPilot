-- Exercise the native UI callbacks through the addon load order. WoW rendering is outside this test.
local function noop() end
local frames, methods = {}, {}
local frameAPI = { __index = function(_, key)
    return methods[key] or (key:match("^[A-Z]") and noop or nil)
end }
function CreateFrame(_, name, parent)
    local frame = setmetatable({ text = "", width = 300, height = 360, parent = parent, scripts = {}, events = {} }, frameAPI)
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end
methods.CreateTexture = methods.CreateFontString
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetFrameLevel() return 1 end
function methods:GetStringHeight() return 15 end
function methods:GetStringWidth()
    local text = self.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return #text * 6
end
function methods:SetText(value) self.text = value end
function methods:GetText() return self.text end
function methods:SetPoint(...) self.anchor = { ... } end
function methods:GetPoint() return (table.unpack or unpack)(self.anchor or {}) end
function methods:SetScale(value) self.scale = value end
function methods:SetFontString(font) self.font = font end
function methods:GetFontString() return self.font end
function methods:SetShown(on) self.hidden = not on end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:IsShown() return not self.hidden end
function methods:IsEnabled() return self.enabled ~= false end
function methods:SetEnabled(on) self.enabled = on end
function methods:GetVerticalScroll() return self.offset or 0 end
function methods:SetVerticalScroll(offset) self.offset = offset end
function methods:Click(button) self.scripts.OnClick(self, button or "LeftButton") end
function CreateFont() return setmetatable({}, frameAPI) end

local tipLink, tipOwner, itemRef, chatLink, openedChat, chatOpen, shift, tipLines
GameTooltip = {
    SetOwner = function(_, owner) tipOwner = owner;tipLines={} end,
    IsOwned = function(_, owner) return tipOwner == owner end,
    Show = noop,
    Hide = function() tipOwner = nil end,
    SetHyperlink = function(_, link) tipLink = link end,
    AddLine = function(_, line) tipLines[#tipLines+1]=line end,
}
SetItemRef = function(payload, link) itemRef = { payload, link } end
IsShiftKeyDown = function() return shift end
ChatFrameUtil = {
    InsertLink = function(link) if chatOpen then chatLink = link; return true end end,
    OpenChat = function(link) openedChat = link end,
}
UIParent = CreateFrame("Frame")
Minimap = CreateFrame("Frame")
UISpecialFrames, SlashCmdList = {}, {}
tinsert = table.insert
unpack = unpack or table.unpack
function GetLocale() return "enUS" end
function UnitLevel() return 30 end
function UnitClass() return "Rogue", "ROGUE" end
function UnitRace() return "Human", "Human", 1 end
function UnitFactionGroup() return "Alliance" end
C_Timer = { After = noop }
C_QuestLog = { IsOnQuest = function() return true end, IsComplete = function() return true end }
GearPilotProSettings = { page = "route", layout = "classic", views = { route = "zones" } }

local GP = {}
for line in io.lines("GearPilotPro/GearPilotPro.toc") do
    local file = line:match("^([^#]+%.lua)%s*$")
    if file then assert(loadfile("GearPilotPro/" .. file:gsub("\\", "/")))("GearPilotPro", GP) end
end
for _, frame in ipairs(frames) do
    if frame.events.ADDON_LOADED and frame.scripts.OnEvent then
        frame.scripts.OnEvent(frame, "ADDON_LOADED", "GearPilotPro")
    end
end

local function visible(frame)
    return frame:IsShown() and (not frame.parent or visible(frame.parent))
end
local function button(label)
    for _, frame in ipairs(frames) do
        if frame.text == label and frame.scripts.OnClick and visible(frame) then return frame end
    end
end
local function hasText(label)
    for _, frame in ipairs(frames) do
        if frame.text == label and visible(frame) then return true end
    end
    return false
end
local function click(label)
    local target = assert(button(label), "Missing button: " .. label)
    assert(target:IsEnabled(), "Disabled button: " .. label)
    target:Click()
end

local quest = { id = 11, title = "A route task", level = 30, xp = 1000 }
local first = { zone = 1, name = "Recommended area", quests = { quest }, xp = 1000 }
local second = { zone = 2, name = "My destination", quests = {}, xp = 0 }
ForeverDB = { quest = {}, qx = {}, area = {} }
GP.Sources.state = "ready"
local QR = GP.QuestRoute
local taskKind, objectiveID = "turnin", nil
QR.Current = function()
    local chosen = GP.settings.routeZone
    local zone = chosen == second.zone and second or first
    local tasks = zone == first and { { kind = taskKind, item = objectiveID, label = "Quest supplies", quest = quest } } or {}
    return { zone = zone, zones = { first, second }, chosenZone = chosen, recommended = first,
        quests = zone.quests, xp = zone.xp, tasks = tasks }
end
local point
QR.MapPoint = function() return 7, .35, .45 end
GP.Route.ToSpot = function(spot) point = spot end
local refreshTracker = GP.Tracker.Refresh
GP.Tracker.Refresh = noop
local bagItem
GP.ReadGear = function() return {} end
GP.ReadCandidates = function(source)
    local rows = {}
    if source == "Bags" and bagItem then
        rows[1] = { key = "bag:42", source = source, item = bagItem }
    end
    return rows, false, "ready"
end
GP.Open("route")
assert(GP.settings.views.route == "route", "obsolete zone view must reopen as the route")
assert(hasText("Recommended area") and hasText("Tasks in this zone"))
click("Set waypoint")
assert(point.map == 7 and point.x == .35 and point.y == .45, "waypoint must use the selected task's coordinates")
assert(not button("Automatic"), "route settings start collapsed")
click("Route options")
assert(button("Automatic"), "route settings are still accessible")
click("Route options")

click("Choose zone")
click("Recommended area")
click("My destination  ·  0")
assert(not GP.settings.routeZone, "pending selection must leave the route alone")
click("Quest in this zone")
assert(GP.settings.routeZone == 2 and hasText("My destination") and hasText("Your choice"))
GP.Render()
assert(hasText("My destination"), "re-rendering must preserve a manual destination")
click("Use recommendation")
assert(not GP.settings.routeZone and hasText("Recommended area"))
click("Choose zone")
GP.Open("upgrades")
assert(not button("Quest in this zone"), "picker closes when leaving the route")

local item = { id = 42, name = "Bag upgrade", link = "|cff1eff00|Hitem:42:17|h[Bag upgrade]|h|r", quality = 2, minLevel = 20,
    equip = "INVTYPE_CHEST", classID = 4, subclass = 2, stats = { AGI = 7 } }
GP.ReadGear = function()
    return { [5] = { id = 12, name = "Old vest", equip = "INVTYPE_CHEST", stats = { AGI = 4 } } }
end
bagItem = item
GP.ItemData = function() return item end
GP.Render()
assert(hasText("Replaces") and hasText("Old vest"), "the new detail shows the replaced item")
local hovered, linkTarget = 0, nil
for _, frame in ipairs(frames) do
    if visible(frame) and frame.scripts.OnEnter then
        tipLink = nil
        frame.scripts.OnEnter(frame)
        if tipLink == item.link then
            hovered = hovered + 1
            if frame.gpItem == item and frame.scripts.OnClick then linkTarget = frame end
        end
    end
end
assert(hovered == 5 and linkTarget, "item row, list name/icon and detail name/icon use the original item link")
linkTarget:Click()
assert(itemRef[1] == "item:42:17" and itemRef[2] == item.link, "normal click opens the native item window")
itemRef, shift, chatOpen = nil, true, true
linkTarget:Click()
assert(chatLink == item.link and not openedChat and not itemRef, "Shift-click inserts the original link into the chat")
chatOpen = false
linkTarget:Click()
assert(openedChat == item.link and not itemRef, "Shift-click opens a draft when the chat line is closed")
shift, openedChat = false, nil

local function targetsFor(id)
    local out = {}
    for _, frame in ipairs(frames) do
        if visible(frame) and GP.ItemLinks.Reference(frame.gpItem) == "item:" .. id then
            out[#out + 1] = frame
        end
    end
    return out
end

do
    local supplies = { id = 71, name = "Quest supplies", link = "item:71" }
    local reward = { id = 72, name = "Route reward", link = "item:72" }
    GP.ItemData = function(ref)
        if ref == 71 or ref == supplies.link then return supplies end
        if ref == 72 or ref == reward.link then return reward end
        return item
    end
    quest.reward, quest.gain = reward, 5
    GP.Open("route")
    local rewardTargets = targetsFor(72)
    assert(#rewardTargets == 2, "quest reward has both a list link and a detail link")
    for _, target in ipairs(rewardTargets) do
        target:Click()
        assert(itemRef[1] == "item:72")
    end
    taskKind, objectiveID = "objective", 71
    C_QuestLog.IsComplete = function() return false end
    GP.Render()
    assert(#targetsFor(72) == 1, "the recycled route row clears its old reward link")
    local objectiveTargets = targetsFor(71)
    assert(#objectiveTargets == 3, "the quest objective is clickable in the list, detail heading and item row")
    shift = true
    for _, target in ipairs(objectiveTargets) do
        openedChat = nil
        target:Click()
        assert(openedChat and openedChat:find("|Hitem:71|h[Quest supplies]|h", 1, true))
    end
    shift = false
    GP.Tracker.Refresh = refreshTracker
    GP.Tracker.Show()
    local trackerTargets = targetsFor(71)
    assert(#trackerTargets == 4, "the route tracker also links the objective item")
    local trackerItem
    for _, target in ipairs(trackerTargets) do
        if target.parent.parent == GearPilotProTracker then trackerItem = target end
    end
    itemRef = nil
    assert(trackerItem):Click()
    assert(itemRef and itemRef[1] == "item:71")
    GP.Tracker.Hide()
    GP.Tracker.Refresh = noop
    point = nil
    click("Set waypoint")
    assert(point and point.map == 7, "the item link does not replace the quest waypoint")
    taskKind, objectiveID, quest.reward, quest.gain = "turnin", nil, nil, nil
    C_QuestLog.IsComplete = function() return true end
    GP.Open("upgrades")
    assert(#targetsFor(71) == 0 and #targetsFor(72) == 0, "quest item controls do not leak into upgrades")
    GP.Map.Show(supplies.name, {}, supplies)
    local mapItem = targetsFor(71)
    assert(#mapItem == 1, "an item shown as a source map title is linked")
    itemRef = nil
    mapItem[1]:Click()
    assert(itemRef and itemRef[1] == "item:71")
    GP.Map.Show("Quest map", {})
    assert(#targetsFor(71) == 0, "the map clears its item link when reused for a quest")
    GearPilotProMap:Hide()
    ForeverDB.qx[11] = { [10] = { 71, 72 } }
    local titles = GP.QuestInfo.Targets(11)
    local targets, items = GP.QuestInfo.Targets(11, true)
    assert(#titles == 2 and titles[1] == supplies.name, "plain quest tooltips still list objective names")
    assert(#targets == 0 and items[1].id == 71 and items[2].id == 72, "quest details receive separate item references")
end

do
    ForeverDB.qg,ForeverDB.spm,ForeverDB.qrw={},{},{}
    local zones={"First zone","Second zone","Third zone","Fourth zone"}
    for i=1,13 do
        local id=100+i
        local ref="c"..id
        local zone=math.ceil(i/4)
        ForeverDB.quest[id]={"Chain quest "..i,30,26}
        ForeverDB.qx[id]=i>1 and {[4]={id-1}} or {}
        ForeverDB.qg[id]={ref}
        ForeverDB.qrw[id]={0,100}
        if i~=8 then ForeverDB.spm[ref]={[zone]={350,450}} end
    end
    C_QuestLog.IsQuestFlaggedCompleted=function(id) return id==101 or id==102 end
    C_QuestLog.IsOnQuest=function(id) return id==103 end
    C_Map={GetMapInfo=function(id) return {name=zones[id]} end}
    GP.Sources.twins=nil
    local savedCandidates=GP.ReadCandidates
    GP.ReadCandidates=function(source)
        if source~="Quests" then return savedCandidates(source) end
        return { {key="quest:113",source=source,level=30,item=item,
            row={sourceID=113,name="Chain quest 13",level=30,minLevel=26}} }, false, "ready"
    end
    GP.selected.upgradesupgrade="quest:113"
    GP.Render()
    local expand=assert(button("Show all 13 steps"))
    local detailScroll=expand.parent.parent
    assert(hasText("11 steps remaining"))
    assert(hasText("Quest giver areas · First zone › Second zone › Third zone (+1 more areas)"))
    assert(hasText("3. Chain quest 3") and not hasText("8. Chain quest 8"))
    local mapPoints, originalShow= nil, GP.Map.Show
    GP.Map.Show=function(_,points) mapPoints=points end
    click("Map")
    assert(#mapPoints==12 and mapPoints[1].questID==101 and mapPoints[12].questID==113)
    GP.Map.Show=originalShow
    click("Show all 13 steps")
    assert(button("Show fewer steps") and expand.anchor[5]==button("Show fewer steps").anchor[5])
    assert(hasText("1. Chain quest 1") and hasText("8. Chain quest 8") and hasText("13. Chain quest 13"))
    local function stepWaypoint(title)
        for _, label in ipairs(frames) do
            if label.text==title and visible(label) then
                for _, action in ipairs(frames) do
                    if action.parent==label.parent and action.text=="Waypoint" and visible(action) then return action end
                end
            end
        end
    end
    assert(not stepWaypoint("1. Chain quest 1") and not stepWaypoint("8. Chain quest 8"))
    local marked={}
    TomTom={AddWaypoint=function(_,map,x,y,options) marked[#marked+1]={map=map,x=x,y=y,title=options.title} end}
    assert(stepWaypoint("9. Chain quest 9")):Click()
    assert(#marked==1 and marked[1].map==3 and marked[1].x==.35 and marked[1].title:find("Chain quest 9",1,true))
    click("Waypoints for open steps")
    assert(#marked==10,"The route skips completed, accepted, and unmapped steps")

    detailScroll:SetVerticalScroll(180)
    GP.selected.upgradesupgrade="bag:42"
    GP.Render()
    assert(detailScroll:GetVerticalScroll()==0 and not button("Show fewer steps"))
    GP.selected.upgradesupgrade="quest:113"
    GP.Render()
    click("Show fewer steps")
    assert(button("Show all 13 steps") and not hasText("13. Chain quest 13"))
    -- The upgrade itself can be followed: its chain and the item go into the small window.
    click("Track chain")
    local followed=GP.ChainTracker.Selection()
    assert(followed.questID==113 and followed.item==GP.ItemLinks.Reference(item) and GP.ChainTracker.IsShown())
    GP.Render()
    click("Hide tracker")
    assert(not GP.ChainTracker.IsShown())
    GP.settings.chainTracker=nil
end
do
    local dungeon = { name = "Fixture dungeon", low = 26, high = 32, quests = {113}, bosses = {
        { name = "Relevant boss", items = { 42, 43, 44 } },
        { name = "Unwanted boss", items = { 45 } },
    } }
    local drop = { id = 42, name = "Dungeon upgrade", link = "item:42", quality = 2, minLevel = 20,
        equip = "INVTYPE_CHEST", classID = 4, subclass = 2, stats = { AGI = 7 } }
    local byID = {
        [42] = drop,
        [43] = { id = 43, name = "Open wish", link = "item:43" },
        [44] = { id = 44, name = "Received wish", link = "item:44" },
        [45] = { id = 45, name = "No upgrade", link = "item:45" },
    }
    local wishes = { [43] = { got = false }, [44] = { got = true } }
    local drops = { { key = "drop:42", source = "Dungeons", item = drop, level = 30,
        row = { name = dungeon.name, level = 30, chance = .5 } } }
    GP.Catalog = function() return { dungeon }, { [dungeon.name] = dungeon } end
    GP.Wish.List = function() return wishes end
    GP.ItemData = function(ref) return byID[ref] end
    GP.ReadCandidates = function(source) return source == "Dungeons" and drops or {}, false, "ready" end
    GP.Open("dungeons")
    assert(not button("For me"), "The item view already lists only upgrades")
    click("Per dungeon")
    assert(hasText("Relevant boss") and hasText("Unwanted boss") and #targetsFor(45) > 0)
    click("For me")
    assert(GP.settings.dungeonLoot == "relevant" and hasText("Relevant boss") and not hasText("Unwanted boss"))
    assert(#targetsFor(42) > 0 and #targetsFor(43) == 1 and #targetsFor(44) == 0 and #targetsFor(45) == 0)
    targetsFor(43)[1]:Click()
    assert(itemRef[1] == "item:43", "Filtered wishlist loot keeps the native item link")
    drops, wishes = {}, {}
    GP.Render()
    assert(hasText("No known upgrades or open wishlist items in this dungeon."))
    click("All")
    assert(hasText("Unwanted boss") and #targetsFor(45) > 0)

    -- Same 13-step chain that is available from the upgrade and the dungeon.
    ForeverDB.item = {}
    ForeverDB.qe = { [103] = {"c900"} }
    ForeverDB.spm.c900 = { [4] = {200, 700} }
    ForeverDB.npc = { [900] = {"Different turn-in NPC"} }
    local finished, ready, accepted = 2, false, nil
    C_QuestLog.IsQuestFlaggedCompleted = function(id) return id >= 101 and id <= 100 + finished end
    C_QuestLog.IsOnQuest = function(id) return id == accepted end
    C_QuestLog.IsComplete = function(id) return id == accepted and ready end
    GP.Render()
    click("Chain (13)")
    click("Track chain")
    local tracker, T = GearPilotProChainTracker, GP.ChainTracker
    assert(tracker:IsShown() and T.Selection().questID == 113)
    GearPilotProWindow:Hide()
    local tool = T.symbols
    local function track(name)
        assert(visible(tool[name]) and tool[name]:IsEnabled(), "Tracker symbol hidden: " .. name)
        tool[name]:Click()
    end
    assert(tracker:IsShown() and hasText("2/13") and hasText("3. Chain quest 3"))
    track("waypoint")
    assert(point.map == 1 and point.x == .35)
    assert(hasText("4. Chain quest 4") and hasText("8. Chain quest 8") and not hasText("9. Chain quest 9")
        and hasText("+5 more quests"), "Five quests follow, the rest is counted")

    local events
    for _, f in ipairs(frames) do
        if f.events.QUEST_REMOVED and f.events.QUEST_DATA_LOAD_RESULT then events = f; break end
    end
    assert(events, "Tracker registers objective and quest changes")
    local callback, oldTimer = nil, C_Timer.After
    C_Timer.After = function(_, fn) assert(not callback); callback = fn end
    local function update(event)
        events.scripts.OnEvent(events, event)
        local work = assert(callback)
        callback = nil
        work()
    end
    local goal = { text = "Collect the key 0/1", finished = false }
    C_QuestLog.GetQuestObjectives = function() return {goal} end
    accepted = 103
    update("QUEST_ACCEPTED")
    assert(hasText("Complete objectives") and hasText("Collect the key 0/1\nNo waypoint for this step."))
    assert(not visible(tool.waypoint))
    ForeverDB.qx[103][8] = {1500}
    ForeverDB.spw = { c1500 = {{0, 110, 220}} }
    ForeverDB.npc[1500] = {"Crypt keeper"}
    goal.text = "Crypt keeper slain 0/1"
    update("QUEST_LOG_UPDATE")
    track("waypoint")
    assert(point.map == 7 and point.x == .35 and hasText(goal.text))
    ready = true
    update("QUEST_LOG_UPDATE")
    assert(T.Current().action == "Turn in" and T.Current().giver == "Different turn-in NPC")
    track("waypoint")
    assert(point.map == 4 and point.x == .2 and point.y == .7)
    finished, accepted = 3, nil
    ForeverDB.quest[104][3] = 40
    update("QUEST_TURNED_IN")
    assert(hasText("3/13") and hasText("4. Chain quest 4") and hasText("Next step from level 40."))
    assert(not visible(tool.waypoint))
    ForeverDB.quest[104][3] = 26

    -- Dragging the corner: more room shows more quests, and the size stays.
    local function resize(w, h)
        tool.grip.scripts.OnMouseDown(tool.grip, "LeftButton")
        assert(tracker.sizing)
        tracker.width, tracker.height = w, h
        tracker.scripts.OnSizeChanged(tracker)
        assert(tracker.width == w and tracker.height == h, "The window keeps the size under the mouse")
        tool.grip.scripts.OnMouseUp(tool.grip, "LeftButton")
    end
    resize(400, 600)
    assert(T.Selection().width == 400 and T.Selection().height == 600 and tracker.width == 400 and tracker.height < 600)
    assert(hasText("13. Chain quest 13") and not hasText("+4 more quests"), "Room for the whole chain")
    resize(300, 150)
    assert(tracker.height <= 150 and hasText("5. Chain quest 5") and not hasText("13. Chain quest 13"))
    local small = tracker.height
    resize(260, small)
    assert(T.Selection().width == 260 and T.Selection().height == 150, "Only the width was changed")
    track("fold")
    assert(T.Selection().collapsed and hasText("4. Chain quest 4") and not hasText("5. Chain quest 5") and tracker.height < small)
    track("fold")
    assert(hasText("5. Chain quest 5"))
    track("lock")
    tool.grip.scripts.OnMouseDown(tool.grip, "LeftButton")
    tracker.scripts.OnDragStart(tracker)
    assert(T.Selection().locked and not tracker.sizing and not tracker.moving and not visible(tool.grip), "A locked window stays put")
    track("lock")
    assert(visible(tool.grip))
    T.Selection().height, T.Selection().width = nil, nil

    tool.grip.scripts.OnMouseWheel(tool.grip, 1)
    tool.grip.scripts.OnMouseWheel(tool.grip, 1)
    assert(tracker.scale == 1.1 and T.Selection().scale == 110)
    tracker.scripts.OnDragStart(tracker)
    tracker:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 25, -60)
    tracker.scripts.OnDragStop(tracker)
    assert(T.Selection().point == "TOPLEFT" and T.Selection().x == 25)
    track("close")
    assert(not tracker:IsShown() and T.Selection().questID == 113 and not T.Selection().shown)
    GP.UpdateMinimapButton()
    shift = true
    GearPilotProMinimapButton:Click()
    shift = false
    assert(tracker:IsShown() and not GearPilotProWindow:IsShown() and hasText("4. Chain quest 4"))
    tracker:Hide()
    tracker.placed = nil
    update("PLAYER_ENTERING_WORLD")
    assert(tracker:IsShown() and tracker.scale == 1.1 and tracker.anchor[4] == 25)

    finished = 13
    update("QUEST_TURNED_IN")
    assert(hasText("Quest chain finished.") and hasText("13/13") and not visible(tool.waypoint))
    finished = 3
    T.Follow(110, "Fixture dungeon", "Chain quest 10")
    assert(T.Selection().questID == 110 and hasText("3/10"))
    -- A chain for an item: the reward stands in the title and can be hovered; the same button hides it again.
    byID[42].name = "Chain reward"
    byID["item:42"] = byID[42]
    T.Follow(113, nil, "Chain quest 13", byID[42])
    assert(T.Selection().item == "item:42" and T.Selection().dungeon == nil and T.Follows(113))
    local title
    for _, f in ipairs(frames) do if visible(f) and f.text:find("Chain reward", 1, true) then title = f end end
    assert(title and hasText("Chain quest 13") and hasText("3/13"))
    -- a click on a quest further down leads to its giver
    local giver, sent = GP.Route.ToGiver, nil
    GP.Route.ToGiver = function(id) sent = id end
    for _, f in ipairs(frames) do
        if visible(f) and f.scripts.OnClick and rawget(f, "step") and f.step.id == 105 then f:Click(); break end
    end
    GP.Route.ToGiver = giver
    assert(sent == 105)
    T.Follow(113)
    assert(not tracker:IsShown() and not T.Follows(113))
    -- A single quest works as well.
    T.Follow(101, nil, "Chain quest 1")
    finished = 0
    T.Refresh()
    assert(hasText("0/1") and hasText("1. Chain quest 1"))
    T.Hide()
    finished = 3
    C_Timer.After = oldTimer
end
do
    local B,P=GP.BisPlans,GP.Planner
    local active=1
    GP.Profiles.ActiveGroup=function() return active end
    GP.Profiles.Groups=function() return {
        {name="Fixture agility",AGI=1},
        {name="Fixture stamina",STA=1},
    } end
    local byID,rows={},{}
    ForeverDB.item={}
    for i=1,7 do
        local id=700+i
        local helmet={id=id,name="Helm "..i,link="item:"..id,equip="INVTYPE_HEAD",classID=4,subclassID=2,minLevel=25,
            stats={AGI=i,STA=8-i},quality=2}
        byID[id]=helmet
        if i<=6 then
            ForeverDB.item[id]={[3]=25,[5]=4,[6]=2,[7]=1}
            rows[#rows+1]={itemID=id,source="Vendors",name="Merchant "..(7-i)}
        end
    end
    GP.ItemData=function(ref)
        local id=type(ref)=="number" and ref or tonumber(ref:match("item:(%d+)"))
        return byID[id] or {id=id,loading=false}
    end
    GP.Sources.Rows=function() return rows end
    ForeverDB.rew={[704]={113}}
    ForeverDB.drop={[706]={17001,225,17002,180}}
    ForeverDB.vend={[707]={17003}}
    ForeverDB.npc[17001]={"Keep boss one"}
    ForeverDB.npc[17002]={"Keep boss two"}
    ForeverDB.npc[17003]={"Recipe merchant"}
    ForeverDB.ind={c17001={9009},c17002={9009}}
    ForeverDB.dng={[9009]={"Fixture Keep",nil,{9,270,480}}}
    ForeverDB.spm.c17003={[9]={310,530}}
    ForeverDB.qe[103]={"c900"}
    C_QuestLog.IsQuestFlaggedCompleted=function(id) return id==101 or id==102 end
    C_QuestLog.IsOnQuest=function(id) return id==103 end
    C_QuestLog.IsComplete=function(id) return id==103 end
    C_Map.GetBestMapForUnit=function() return 1 end
    C_Map.GetMapArtLayers=function() return {{layerWidth=256,layerHeight=256,tileWidth=256,tileHeight=256}} end
    C_Map.GetMapArtLayerTextures=function() return {12345} end
    GP.ReadGear=function() return {[1]=byID[706]} end
    GetInventoryItemLink=function(_,slot) if slot==1 then return active==1 and "item:706" or "item:701" end end
    local function row(name)
        for _,f in ipairs(frames) do
            if f.scripts.OnClick and (f.key=="slot:1" or f.key=="rank:1:"..name) and visible(f) then
                if f.key==name or f.key=="rank:1:"..name then return f end
            end
        end
    end
    B.Capture()
    local nav
    for _,f in ipairs(frames) do if f.key=="bis" and f.scripts.OnClick then nav=f;break end end
    assert(nav):Click()
    assert(GP.settings.page=="bis" and hasText("Fixture agility · Worn now · GearPilot weights"))
    assert(hasText("BIS equipped") and not row("706"),"Satisfied slots start collapsed")
    assert(row("slot:1")):Click()
    assert(row("706") and not row("701"),"Only five ranked options appear")
    local bossRow=assert(row("706"))
    bossRow.scripts.OnEnter(bossRow)
    local tooltip=table.concat(tipLines,"\n")
    assert(tipLink=="item:706" and tooltip:find("Keep boss one · Fixture Keep",1,true)
        and tooltip:find("Keep boss two · Fixture Keep",1,true),"Hover retains the native tooltip and lists distinct bosses")
    bossRow:Click()
    assert(hasText("Fixture Keep") and button("Entrance") and button("Map"))
    local function sourceMap(title)
        for _,label in ipairs(frames) do
            if label.text==title and visible(label) then
                for _,b in ipairs(frames) do
                    if b.parent==label.parent and b.text=="Map" and b.scripts.OnClick and visible(b) then
                        b:Click();return
                    end
                end
            end
        end
        error("Missing source map: "..title)
    end
    sourceMap("Fixture Keep")
    local function mapPin(match)
        for _,f in ipairs(frames) do
            if f.point and f.scripts.OnClick and visible(f) and match(f.point) then return f end
        end
    end
    local entrancePin=assert(mapPin(function(p) return p.kind=="entrance" and p.uiMap==9 end))
    entrancePin:Click()
    assert(point.map==9 and point.x==.27 and point.y==.48)
    GearPilotProMap:Hide()
    assert(row("704")):Click()
    local questRow=assert(row("704"))
    questRow.scripts.OnEnter(questRow)
    assert(tipLink=="item:704" and table.concat(tipLines," "):find("13 steps · Chain quest 13",1,true))
    assert(button("Show quest chain") and not hasText("8. Chain quest 8"))
    click("Show quest chain")
    assert(hasText("8. Chain quest 8") and button("Set as target") and button("Own item …"))
    sourceMap("Chain quest 13")
    local ready=assert(mapPin(function(p) return p.questID==103 end))
    ready:Click()
    assert(point.map==4 and point.x==.2 and point.y==.7,"Quest map opens on the turn-in NPC for a ready quest")
    GearPilotProMap:Hide()
    click("Set as target")
    assert(B.Plan(1).goals[1]=="item:704" and not GP.Wish.Has(704))
    click("Build 2")
    assert(hasText("Fixture stamina · Outfit not recorded · GearPilot weights") and not hasText("BIS equipped"))
    assert(row("slot:1")):Click()
    assert(row("701") and not row("706"),"The second build reverses the order")
    click("Own item …")
    local edit
    for _,f in ipairs(frames) do if f.scripts.OnEnterPressed and f.parent and f.parent.data and visible(f) then edit=f;break end end
    assert(edit)
    edit:SetText("bad")
    edit.scripts.OnEnterPressed()
    assert(hasText("Enter an item link or item ID.") and not B.Plan(2).goals[1])
    edit:SetText("|cff1eff00|Hitem:707|h[Helm 7]|h|r")
    edit.scripts.OnEnterPressed()
    assert(B.Plan(2).goals[1]=="item:707" and B.Plan(1).goals[1]=="item:704")
    local ownRow=assert(row("slot:1"))
    ownRow.scripts.OnEnter(ownRow)
    assert(tipLink=="item:707" and table.concat(tipLines," "):find("Recipe merchant",1,true))
    assert(ownRow.bisSlot);ownRow:Click()
    assert(hasText("Recipe merchant") and button("Map"),"An item entered by hand has the same source buttons")
    C_Map.GetMapArtLayers=nil
    sourceMap("Recipe merchant")
    click("Waypoint · Recipe merchant")
    assert(point.map==9 and point.x==.31 and point.y==.53,"The mini map offers the vendor waypoint when art is unavailable")
    GearPilotProMap:Hide()
    assert(not B.SetTarget(2,2,707,GP.Player()),"Manual items are validated against the slot and class")
    click("All slots")
    click("Head")
    click("Neck")
    assert(GP.SlotAllowed(1) and GP.SlotAllowed(2) and not GP.SlotAllowed(3))
    click("2 slots")
    click("Collapse all")
    assert(not row("701"))
    click("Expand all")
    assert(row("701"))
    click("Build 1")
    assert(GP.SlotAllowed(3) and B.Plan(1).goals[1]=="item:704")
    active=2;B.Capture()
    local outfit,status=B.Outfit(1,GP.ReadGear())
    assert(status=="saved" and outfit[1].id==706)

    local function weapon(id,equip,agi)
        return {key=id,item={id=id,link="item:"..id,name="Weapon "..id,equip=equip,minLevel=20,
            classID=2,subclassID=7,stats={AGI=agi}}}
    end
    local two,main,off=weapon(720,"INVTYPE_2HWEAPON",100),weapon(721,"INVTYPE_WEAPONMAINHAND",40),weapon(722,"INVTYPE_WEAPONOFFHAND",20)
    local ranks=P.RankBiSSlots({two,main,off},{AGI=1},"WARRIOR",60,60)
    assert(ranks[16][1].item.id==720 and ranks[17][1].item.id==722)
    assert(ranks[16][2].value==60,"A one-hand alternative includes its best compatible off hand")
    for _,w in ipairs({two,main,off}) do byID[w.item.id]=w.item end
    local player={class="WARRIOR",level=60}
    assert(B.SetTarget(1,17,722,player))
    local targets=B.Targets(1,ranks,{}, {AGI=1})
    assert(targets[16].item.id==721 and targets[17].item.id==722,"An off-hand target changes the automatic main-hand choice")
    assert(not B.SetTarget(1,16,720,player),"Conflicting manual weapons cannot form a set")
    assert(B.SetTarget(1,17,nil,player) and B.Targets(1,ranks,{},{AGI=1})[16].item.id==720)

    local rings={}
    for i=1,3 do
        local id=730+i
        local ring={id=id,name="Ring "..i,link="item:"..id,equip="INVTYPE_FINGER",classID=4,subclassID=0,stats={AGI=4-i},unique=true}
        byID[id]=ring
        rings[i]={key=id,item=ring}
    end
    ranks=P.RankBiSSlots(rings,{AGI=1},"WARRIOR",60,60)
    assert(ranks[11][1].item.id==731 and ranks[12][1].item.id==732)
    assert(B.SetTarget(1,11,732,player))
    assert(B.Targets(1,ranks,{},{AGI=1})[12].item.id==731,"Pinning the second ring in slot one frees the strongest ring for slot two")
    assert(not B.SetTarget(1,12,732,player),"A unique ring cannot be planned twice")

    -- The scoring switch on the BiS page applies to every score and rebuilds what depends on it.
    local cleared=0
    local clearProfiles=GP.Profiles.Clear
    GP.Profiles.Clear=function() cleared=cleared+1 end
    click("WoWSims")
    assert(GP.settings.scoring=="wowsims" and cleared==1)
    assert(hasText("Fixture agility · Last outfit in this build · GearPilot weights · no WoWSims preset"))
    click("GearPilot")
    assert(GP.settings.scoring=="gearpilot" and cleared==2)
    GP.Profiles.Clear=clearProfiles
end
-- 3.0 window: four areas as tabs, their pages as buttons in the header, the character sheet and Endgame.
do
    GP.settings.layout = "wow"
    GP.Open("upgrades")
    assert(GP.Style.wow, "the new window wears Blizzard's look")
    local titleBar
    for _, f in ipairs(frames) do
        if f.scripts.OnDragStart and f.parent and f.parent.parent == GearPilotProWindow and f.anchor and f.anchor[5] == 22 then titleBar = f end
    end
    assert(titleBar, "the title bar above the window moves it")
    for _, tab in ipairs({ "Upgrades", "Questing", "Instances", "Equipment" }) do assert(button(tab), "tab " .. tab) end
    assert(not button("Endgame"), "Endgame waits for the first access quest")
    assert(button("All") and button("Auction house"), "pages of the open area")
    -- The sources of the list with all upgrades are switched above it.
    do
        local savedRead, savedBag = GP.ReadCandidates, bagItem
        local asked
        local function piece(id, name) return { id = id, name = name, link = "item:" .. id, quality = 2, minLevel = 20,
            equip = "INVTYPE_CHEST", classID = 4, subclass = 2, stats = { AGI = 20 + id % 10 } } end
        GP.ReadCandidates = function(source)
            asked[source] = true
            if source == "Quests" then
                return { { key = "q1", source = source, level = 30, item = piece(91701, "Field reward"), row = { sourceID = 91701, name = "Field", level = 30 } },
                    { key = "q2", source = source, level = 30, item = piece(91702, "Cellar reward"),
                        row = { sourceID = 91702, name = "Cellar", level = 30, dungeonQuest = "Cellar" } } }, false, "ready"
            elseif source == "Dungeons" then
                return { { key = "d1", source = source, level = 30, item = piece(91703, "Cellar drop"), row = { name = "Cellar", itemID = 91703, level = 30 } },
                    { key = "d2", source = source, level = 30, item = piece(91704, "Raid drop"),
                        row = { name = "Hyjal Summit", itemID = 91704, level = 30, raid = true } } }, false, "ready"
            end
            return {}, false, "ready"
        end
        local function toggle(key)
            for _, f in ipairs(frames) do
                if f.field == "include." .. key and visible(f) then f:Click(); return f end
            end
            error("no switch for " .. key)
        end
        local function shows()
            local out = ""
            for _, name in ipairs({ "Field reward", "Cellar reward", "Cellar drop", "Raid drop" }) do
                local found = false
                for _, f in ipairs(frames) do found = found or type(f.text) == "string" and f.text:find(name, 1, true) and visible(f) end
                out = out .. (found and "x" or "-")
            end
            return out
        end
        assert(GP.settings.include.Raids == false and GP.settings.include.Dungeons == true, "only the raids start switched off")
        asked = {}; GP.Render()
        assert(shows() == "xxx-", shows())
        local switch = toggle("Raids")
        assert(GP.settings.include.Raids == true and shows() == "xxxx", shows())
        assert(switch.parent:GetWidth() <= 704, "the switches fit into the smallest window")
        toggle("Raids"); asked = {}; toggle("Dungeons")
        assert(shows() == "x---" and not asked.Dungeons, "only quests outside, and dungeons are not even read")
        toggle("Quests")
        assert(shows() == "----" and hasText("No upgrades from the sources you chose. Switch on more sources above the list or try a wider level range in the settings."))
        toggle("Quests"); toggle("Dungeons")
        GP.ReadCandidates, bagItem = savedRead, savedBag
        GP.Render()
    end
    click("Questing")
    assert(GP.settings.page == "route" and GP.settings.area == "questing")
    click("Quest log")
    assert(GP.settings.page == "route" and GP.settings.views.route == "log")
    click("Equipment")
    assert(GP.settings.page == "gear" and GP.view == "paper", "Equipped opens as the character sheet")
    click("Weapon setup")
    assert(GP.settings.views.gear == "weapons" and GP.view == "weapons")
    click("Enchants")
    assert(GP.settings.views.gear == "enchants" and GP.view == "enchants", "Enchants is a page of Equipment")
    assert(button("Enchants") and button("Equipped"), "the Equipment tab keeps its pages on the enchant page")
    click("Consumables")
    assert(GP.settings.views.gear == "consumables" and GP.view == "consumables", "Consumables is a page of Equipment")
    assert(hasText("Consumables are measured for level 60.") or hasText("No simulated list for this talent tree yet."), "explained when empty")
    click("Equipped")
    assert(GP.view == "paper")
    click("Questing")
    assert(GP.settings.views.route == "log", "an area reopens on its last page")
    click("Instances")
    click("Raids")
    assert(GP.settings.page == "raids" and GP.settings.area == "instances")
    -- Two filters stay visible, the others wait behind the filter button.
    click("Upgrades")
    click("Buy & craft")
    assert(button("Filter (2 more)"), "shop filters fold away")
    click("Filter (2 more)")
    assert(button("Fewer filters"))
    click("Fewer filters")

    -- Endgame from level 48 (Alliance): progress, access quests, Dungeon Set 2 and the legendary.
    local level = UnitLevel
    UnitLevel = function() return 58 end
    GP.Render()
    click("Endgame")
    assert(GP.settings.page == "endgame" and GP.view == "endgame")
    assert(hasText("Tier 0 · Dungeon Set 1") and hasText("Raid sets") and hasText("Access quests"))
    click("Tier 0.5")
    assert(GP.settings.views.endgame == "set2")
    click("Legendary")
    assert(hasText("Taldramir, the Whispering Wood"))
    click("Access quests")
    assert(GP.settings.views.endgame == "access")

    -- The cockpit: the pages on a screen, keys for the areas, your gear beside it, a way back to the old window.
    do
        local S = GP.Style
        local gold = S.palette.gold[2]
        GP.settings.layout, GP.settings.cockpitHint, GP.settings.slotFilter = "cockpit", true, "all"
        GP.Open("upgrades")
        assert(S.cockpit and not S.wow and GP.NewDesign(), "the cockpit has its own look and the pages of the new window")
        assert(S.palette.gold[2] ~= gold, "the colours change with it")
        local side = GP.Cockpit.side
        for slot = 1, 18 do assert(slot == 4 or side.places[slot], "a place for slot " .. slot) end
        side.pick(7)
        assert(GP.settings.slotFilter == "7" and GP.settings.page == "upgrades", "a click on your gear picks the slot")
        side.pick(7)
        assert(GP.settings.slotFilter == "all", "the second click shows all slots again")
        GP.Cockpit.frame.hint.back()
        assert(GP.settings.layout == "wow" and S.wow and not S.cockpit, "the hint leads back to the old window")
        assert(S.palette.gold[2] == gold and GP.settings.cockpitHint == false, "with its colours, and it asks only once")
    end
    -- The card of a quest: every fact the window knows, without an error for a quest nobody knows.
    do
        local owner = CreateFrame("Button", nil, UIParent)
        GP.QuestInfo.Show(owner, 999999, "Unknown quest", { step = 2, steps = 5, hint = "Click: waypoint" })
        assert(GP.QuestInfo.owner == owner and hasText("Unknown quest"), "the card shows the quest")
        GP.QuestInfo.Hide({})
        assert(GP.QuestInfo.owner == owner, "another button does not close it")
        GP.QuestInfo.Hide(owner)
        assert(not GP.QuestInfo.owner)
        local facts = GP.QuestInfo.Facts(999999, "Unknown quest", { step = 2, steps = 5 })
        assert(facts.step == 2 and #facts.rewards == 0 and facts.state.text, "an unknown quest has no rewards")
    end

    -- Back to the classic window: sidebar and gold buttons again.
    GP.settings.layout = "classic"
    GP.Open("upgrades")
    assert(not GP.Style.wow and not button("Questing"), "the classic layout has no tabs")
    UnitLevel = level
end

-- At 60 with a simulated list: enchants in the order the simulation measured, consumables per kind.
do
    local A, real, player = GP.EnchantAdvice, GP.SimRanks, GP.Player
    local back = {}
    for key, entry in pairs(GP.Enchants.list) do
        if entry.slots[1] == "BACK" and #back < 2 then back[#back + 1] = key end
    end
    table.sort(back)
    GP.SimRanks = { date = "x", version = "v", gates = {}, trees = { ["WARRIOR:Arms"] = { Horde = { pre = {
        enchants = { [15] = { back[2], 0, back[1], -1.5 } },
        consumables = { flask = { 13510, 0, 9088, -2 }, elixirs = { 13452, 2.5, 9187, 1 } } } } } } }
    GP.Player = function() return { class = "WARRIOR", faction = "Horde", level = 60 } end
    local rows = A.Ranked(15, { equip = "INVTYPE_CLOAK" }, { bisSpec = "Arms" }, 3)
    assert(rows[1].key == back[2] and rows[1].simulated and rows[2].key == back[1] and rows[2].loss == 1.5, "simulated order")
    assert(A.Ranked(15, { equip = "INVTYPE_CLOAK" }, { bisSpec = "Fury", AGI = 1 }, 3)[1].simulated == nil, "weights without a list")
    local all = GP.Sim.Consumables("WARRIOR", "Arms", "Horde", "pre")
    assert(all.flask[1].id == 13510 and all.flask[2].change == -2 and all.elixirs[2].change == 1)
    GP.Player = function() return { class = "WARRIOR", faction = "Horde", level = 40 } end
    assert(not A.Ranked(15, { equip = "INVTYPE_CLOAK" }, { bisSpec = "Arms", AGI = 1 }, 3)[1].simulated, "below 60 by weights")
    GP.SimRanks, GP.Player = real, player
end

-- The switch for PvP items: on the BiS page at level 60, for a tree with simulated lists.
do
    local real, player, page = GP.SimRanks, GP.Player, GP.settings.page
    GP.SimRanks = { date = "x", version = "v", gates = {}, pvp = { [712] = true }, trees = { ["WARRIOR:Arms"] = { Horde = {
        pre = { [1] = { 711, 0 } }, prePvp = { [1] = { 712, 0 } } } } } }
    local groups = GP.Profiles.Groups
    GP.Player = function() return { class = "WARRIOR", faction = "Horde", level = 60 } end
    GP.Profiles.Groups = function() return { { bisSpec = "Arms" }, { bisSpec = "Fury" } } end
    local pill
    for _, frame in ipairs(frames) do
        if frame.field == "pvpItems" then pill = frame.parent end
    end
    local B = GP.BisPlans
    local plan = B.Plan(B.Group())
    local phase = plan.phase
    plan.phase = "now"
    assert(pill and pill.pages.bis and not pill.when(), "nothing to switch in your own range")
    plan.phase = "preraid"
    assert(pill.when() == (B.Group() == 1), "only for a tree with a list")
    local tooltips, called = GP.TooltipChanged
    GP.TooltipChanged = function() called = true end
    local render = GP.Render
    GP.Render = function() end
    pill.buttons[2]:Click()
    assert(GP.settings.pvpItems == "without" and called and not GP.Sim.Pvp(), "switched off, and the tooltips with it")
    pill.buttons[1]:Click()
    assert(GP.Sim.Pvp())
    GP.settings.pvpItems, plan.phase, GP.settings.page = nil, phase, page
    GP.SimRanks, GP.Player, GP.Profiles.Groups, GP.TooltipChanged, GP.Render = real, player, groups, tooltips, render
end

-- Best enchants: ranked with the profile's weights, the right group per slot, sources for the faction.
do
    local A = GP.EnchantAdvice
    assert(A and GP.Enchants and next(GP.Enchants.list), "enchant data ships with the addon")
    assert(A.Kinds(17, { equip = "INVTYPE_SHIELD" })[1] == "SHIELD", "a shield takes shield enchants")
    assert(A.Kinds(16, { equip = "INVTYPE_2HWEAPON" })[1] == "2HWEAPON", "two-handers take two-hand enchants")
    assert(#A.Kinds(18, { classID = 2, subclassID = 19 }) == 0, "no scope on a wand")
    local agility = A.Ranked(15, { equip = "INVTYPE_CLOAK" }, { AGI = 1 }, 3)
    assert(#agility == 3 and agility[1].score >= agility[3].score, "best first")
    assert(agility[1].entry.stats.AGI and agility[1].entry.slots[1] == "BACK", "cloak agility for an agility profile")
    local names = {}
    for _, row in ipairs(agility) do
        assert(not names[row.entry.name], "one line per enchant name")
        names[row.entry.name] = true
    end
    local healer = A.Ranked(1, { equip = "INVTYPE_HEAD" }, { HEAL = 1, SP = 0.5, MP5 = 1 }, 1)[1]
    assert(healer and healer.entry.name:find("Arcanum"), "healers get an arcanum on the head")
    local crusader = A.Ranked(16, { equip = "INVTYPE_WEAPON", classID = 2 }, { STR = 1, DPS = 0 }, 1)[1]
    assert(crusader and crusader.entry.name:find("Crusader"), "Crusader counts by its uptime")
    local lines = A.Sources(agility[1].entry, "Horde")
    assert(lines[1] == GP.L("Enchanting: an enchanter applies it, or learn the formula:"), "formulas say who applies them")
    for _, line in ipairs(lines) do assert(not line:find("Dalria", 1, true), "no Alliance vendor for the Horde") end
    local saved = GetInventoryItemLink
    GetInventoryItemLink = function(_, slot) if slot == 15 then return "item:4000:" .. agility[1].entry.effect .. ":0" end end
    local slot = A.Slot(15, { equip = "INVTYPE_CLOAK" }, { AGI = 1 })
    assert(slot.state == "best" and slot.known, "the worn enchant is recognised")
    GetInventoryItemLink = function() return "item:4000:0:0" end
    assert(A.Slot(15, { equip = "INVTYPE_CLOAK" }, { AGI = 1 }).state == "missing", "no enchant yet")
    GetInventoryItemLink = saved
end

-- BiS drop warning: raid warning for a top-three item of the active tree that beats the worn one.
do
    local savedLine, savedNotice, savedFrame = GP.TooltipLine, RaidNotice_AddMessage, RaidWarningFrame
    local shown
    RaidWarningFrame, RaidNotice_AddMessage = {}, function(_, text) shown = text end
    local gain = 5
    GP.TooltipLine = function() return { rows = { { gain = gain } }, ranks = { own = { { pre = 2, raid = 0 } } } } end
    GP.CheckBisDrop("item:777")
    assert(shown and shown:find("item:777", 1, true), "a BiS drop warns in the middle of the screen")
    shown = nil
    GP.CheckBisDrop("item:777")
    assert(not shown, "the same item warns once in two minutes")
    gain = -1
    GP.CheckBisDrop("item:778")
    assert(not shown, "no warning when the worn item is better")
    gain = 5
    GP.settings.bisAlert = false
    GP.CheckBisDrop("item:779")
    assert(not shown, "the warning can be switched off")
    GP.settings.bisAlert = true
    GP.TooltipLine, RaidNotice_AddMessage, RaidWarningFrame = savedLine, savedNotice, savedFrame
end

print("PASS: TOC, route picker, dungeon loot filter, quest chains, chain tracker, native item links and dual-spec BiS")

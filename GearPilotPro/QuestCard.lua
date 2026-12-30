-- The card of a quest, shown while the mouse is over it: where it stands, what it asks for, who gives it, what you get
-- and what comes next. QuestInfo.lua collects the facts, this file only draws them.
local _, GP = ...
local L, S = GP.L, GP.Style
local C = S.palette
local Card = {}
GP.QuestCard = Card

local WIDTH, PAD = 340, 14
local INNER = WIDTH - 2 * PAD
local DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"

local frame = S.Surface(UIParent, "panel")
frame:SetSize(WIDTH, 100)
frame:SetFrameStrata("TOOLTIP")
frame:SetClampedToScreen(true)
frame:EnableMouse(false)
frame:Hide()
Card.frame = frame
local edge = {}
for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local line = frame:CreateTexture(nil, "BORDER")
    local lying = i <= 2
    line:SetPoint(side[1], frame, side[1], lying and 5 or 0, lying and 0 or -5)
    line:SetPoint(side[2], frame, side[2], lying and -5 or 0, lying and 0 or 5)
    if lying then line:SetHeight(1) else line:SetWidth(1) end
    edge[i] = line
end

local texts, pictures, used, shown, y = {}, {}, 0, 0, 0
local function write(font, value, color, indent, width, align)
    used = used + 1
    local t = texts[used]
    if not t then
        t = frame:CreateFontString(nil, "OVERLAY")
        texts[used] = t
    end
    t:SetFontObject(S.Font(font))
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + (indent or 0), -y)
    t:SetWidth(width or INNER - (indent or 0))
    t:SetJustifyH(align or "LEFT")
    t:SetText(value)
    t:SetTextColor(color[1], color[2], color[3])
    t:Show()
    return math.max(12, t:GetStringHeight() or 12)
end
local function picture(file, size, x, top)
    shown = shown + 1
    local p = pictures[shown]
    if not p then
        p = frame:CreateTexture(nil, "ARTWORK")
        pictures[shown] = p
    end
    p:SetTexture(file)
    p:SetVertexColor(1, 1, 1, 1)
    p:SetTexCoord(0, 1, 0, 1)
    p:SetSize(size, size)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + x, -(y + top))
    p:Show()
    return p
end
local function section(title)
    y = y + 8
    y = y + write("GameFontNormalSmall", title, C.gold) + 4
end

local progress = { track = frame:CreateTexture(nil, "ARTWORK"), fill = frame:CreateTexture(nil, "OVERLAY") }
progress.track:SetSize(INNER, 3)
progress.fill:SetHeight(3)
progress.fill:SetPoint("LEFT", progress.track, "LEFT")

-- Beside the window when it has the room, so the card never covers the list you are reading.
local function place(owner)
    local window = GearPilotProWindow
    local parent = owner
    while parent and parent ~= window do parent = parent.GetParent and parent:GetParent() end
    frame:ClearAllPoints()
    local right, screen, top = parent and window:GetRight(), UIParent:GetWidth(), owner:GetTop()
    local bottom = parent and window:GetTop()
    if type(right) == "number" and type(screen) == "number" and type(top) == "number" and type(bottom) == "number" then
        local left = window:GetLeft()
        if right + WIDTH + 12 <= screen then
            frame:SetPoint("TOPLEFT", window, "TOPRIGHT", 8, math.min(0, top - bottom + 20))
            return
        elseif type(left) == "number" and left >= WIDTH + 12 then
            frame:SetPoint("TOPRIGHT", window, "TOPLEFT", -8, math.min(0, top - bottom + 20))
            return
        end
    end
    frame:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 4, 0)
end

-- q: title, level, state { text, tone }, step, steps, lines, objectives { text, done }, story, from, to, choice,
--    rewards { item, name, icon, quality, gain }, xp, after, hints
function Card.Show(owner, q)
    for _, t in ipairs(texts) do t:Hide() end
    for _, p in ipairs(pictures) do p:Hide() end
    progress.track:Hide()
    progress.fill:Hide()
    used, shown, y = 0, 0, 12
    local surface = C.panel
    frame:SetBackdropColor(surface[1], surface[2], surface[3], 1)
    local rim = S.cockpit and S.glass.cyan or C.gold
    for _, line in ipairs(edge) do line:SetColorTexture(rim[1], rim[2], rim[3], .55) end

    y = y + write("GameFontNormalLarge", q.title, C.text) + 5
    local lamp = picture(DOT, 8, 0, 3)
    local tone = C[q.state.tone] or C.muted
    lamp:SetVertexColor(tone[1], tone[2], tone[3], 1)
    if q.level then write("GameFontDisableSmall", (L("Level %d")):format(q.level), C.muted, INNER - 80, 80, "RIGHT") end
    y = y + write("GameFontHighlightSmall", q.state.text, tone, 14, INNER - 14 - (q.level and 84 or 0)) + 3
    if q.step and q.steps and q.steps > 1 then
        y = y + write("GameFontDisableSmall", (L("Step %d of %d in the quest chain")):format(q.step, q.steps), C.muted) + 4
        progress.track:ClearAllPoints()
        progress.track:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -y)
        progress.track:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
        progress.fill:SetColorTexture(C.action[1], C.action[2], C.action[3], 1)
        progress.fill:SetWidth(math.max(1, INNER * q.step / q.steps))
        progress.track:Show()
        progress.fill:Show()
        y = y + 5
    end
    for _, line in ipairs(q.lines or {}) do y = y + write("GameFontHighlightSmall", line, C.text) + 2 end

    if #q.objectives > 0 then
        section(L("What to do"))
        for _, o in ipairs(q.objectives) do
            local mark = picture(o.done and READY or DOT, o.done and 12 or 5, o.done and 0 or 3, o.done and 0 or 4)
            if not o.done then mark:SetVertexColor(C.muted[1], C.muted[2], C.muted[3], 1) end
            y = y + write("GameFontHighlightSmall", o.text, o.done and C.green or C.text, 18) + 3
        end
    end
    if q.story then
        y = y + 6
        y = y + write("GameFontDisableSmall", q.story, C.muted) + 2
    end
    if q.from or q.to then
        section(L("Where"))
        for _, stop in ipairs({ { "Accept", q.from }, { "Turn in", q.to } }) do
            if stop[2] then
                write("GameFontDisableSmall", L(stop[1]), C.muted, 0, 76)
                y = y + write("GameFontHighlightSmall", stop[2], C.text, 80) + 3
            end
        end
    end
    if #q.rewards > 0 or q.xp then
        section(q.choice and L("Reward: choose one") or L("What you get"))
        for _, r in ipairs(q.rewards) do
            local icon = picture(r.icon or "Interface\\Icons\\INV_Misc_QuestionMark", 22, 0, 0)
            icon:SetTexCoord(.08, .92, .08, .92)
            y = y + 4
            if r.gain then write("GameFontHighlightSmall", ("+%.0f"):format(r.gain), C.green, INNER - 60, 60, "RIGHT") end
            write("GameFontHighlightSmall", S.QualityColor(r.quality) .. (r.name or "?") .. "|r", C.text, 30, INNER - 30 - (r.gain and 60 or 0))
            y = y + 22
        end
        if q.xp then y = y + write("GameFontHighlightSmall", q.xp, C.gold) + 2 end
    end
    if q.after then
        section(L("What comes next"))
        y = y + write("GameFontHighlightSmall", q.after, C.text) + 2
    end
    y = y + 8
    for _, hint in ipairs(q.hints or {}) do y = y + write("GameFontDisableSmall", hint, C.muted) + 1 end
    frame:SetHeight(y + 10)
    place(owner)
    frame:Show()
end
function Card.Hide() frame:Hide() end

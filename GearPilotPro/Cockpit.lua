-- The window as an instrument: a case with a screen, a key for every area below the glass and your gear beside it.
-- Same make as the cockpits of HunterPilot and DPS-Pilot. Window.lua switches it on and draws the pages on the screen.
local _, GP = ...
local L, S, P = GP.L, GP.Style, GP.Planner

local MEDIA = "Interface\\AddOns\\GearPilotPro\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local EMPTY = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local C = {
    case = { .098, .106, .122 }, edge = { .215, .232, .258 }, pit = { .018, .02, .025 }, key = { .165, .178, .2 },
    keyTop = { .235, .252, .28 }, mark = { .66, .7, .74 },
    glass = { .012, .024, .036 }, line = { .11, .22, .27 }, text = { .91, .95, .97 }, soft = { .58, .66, .71 },
    cyan = { .32, .84, 1 }, green = { .38, .94, .52 }, amber = { 1, .73, .22 }, red = { 1, .38, .32 },
}
-- Distances from the edge of the window to the screen; the gear stands on the right.
local Cockpit = { C = C, LEFT = 20, TOP = 54, RIGHT = 150, BOTTOM = 70, WIDTH = 1010, HEIGHT = 700 }
GP.Cockpit = Cockpit
local case, side

-- The game reads a font file when a text first asks for it, and a text written in that moment stays empty. So both
-- files are asked for early, in every size in use, by a line nobody sees.
do
    local warm = CreateFrame("Frame", nil, UIParent)
    warm:SetSize(1, 1)
    warm:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", -200, 0)
    local lines = {}
    local function ask()
        for _, file in ipairs({ S.HEAD, S.BODY }) do
            for _, size in ipairs({ 11, 12, 13, 14, 15, 17, 22, 30 }) do
                local name = file .. size
                lines[name] = lines[name] or warm:CreateFontString(nil, "OVERLAY")
                if lines[name]:SetFont(file, S.Pixel(size), "") then
                    lines[name]:SetPoint("CENTER")
                    lines[name]:SetText("GearPilot")
                end
            end
        end
    end
    ask()
    -- the scale of the interface, and with it the sizes, is only settled at login
    warm:RegisterEvent("PLAYER_LOGIN")
    warm:SetScript("OnEvent", ask)
end

-- Lua only knows the upper case of plain letters
local function upper(text)
    text = tostring(text):gsub("[a-z]+", string.upper)
    for small, big in pairs({ ["ä"] = "Ä", ["ö"] = "Ö", ["ü"] = "Ü", ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ" }) do
        text = text:gsub(small, big)
    end
    return text
end

local function paint(texture, color, alpha) texture:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
local function rect(parent, layer, color, alpha)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(WHITE)
    paint(texture, color, alpha)
    return texture
end
local function image(parent, layer, file, color)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(MEDIA .. file)
    if color then paint(texture, color) end
    return texture
end
local function text(parent, size, color, words)
    local label = parent:CreateFontString(nil, "OVERLAY")
    size = S.Pixel(size)
    local locale = GetLocale and GetLocale() or ""
    local foreign = locale == "ruRU" or locale == "koKR" or locale == "zhCN" or locale == "zhTW"
    -- a font the game cannot load would leave the text invisible
    if foreign or label:SetFont(S.HEAD, size, "") == false then label:SetFont(STANDARD_TEXT_FONT, size, "") end
    label:SetTextColor(color[1], color[2], color[3])
    label:SetText(words and upper(words) or "")
    return label
end

-- A filled box with round corners: four quarter circles and three bars between them.
local function plate(parent, layer, level, radius, color, left, top, right, bottom)
    local parts = {}
    local function part(file)
        local texture = parent:CreateTexture(nil, layer, nil, level)
        texture:SetTexture(file)
        paint(texture, color)
        parts[#parts + 1] = texture
        return texture
    end
    for _, corner in ipairs({ { "TOPLEFT", 0, 0, left, top }, { "TOPRIGHT", .5, 0, right, top },
        { "BOTTOMLEFT", 0, .5, left, bottom }, { "BOTTOMRIGHT", .5, .5, right, bottom } }) do
        local texture = part(MEDIA .. "dot")
        texture:SetSize(radius, radius)
        texture:SetPoint(corner[1], parent, corner[1], corner[4], corner[5])
        texture:SetTexCoord(corner[2], corner[2] + .5, corner[3], corner[3] + .5)
    end
    local middle, west, east = part(WHITE), part(WHITE), part(WHITE)
    middle:SetPoint("TOPLEFT", parent, "TOPLEFT", left + radius, top)
    middle:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", right - radius, bottom)
    west:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top - radius)
    west:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", left + radius, bottom + radius)
    east:SetPoint("TOPRIGHT", parent, "TOPRIGHT", right, top - radius)
    east:SetPoint("BOTTOMLEFT", parent, "BOTTOMRIGHT", right - radius, bottom + radius)
    function parts:Tint(tone, alpha)
        for _, texture in ipairs(self) do paint(texture, tone, alpha) end
    end
    return parts
end

local function tip(owner, title, lines)
    owner:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(title) == "function" and title() or title)
        for _, line in ipairs(type(lines) == "function" and lines() or lines or {}) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A key on the case, with a strip of light along its top.
local function key(parent, words, width, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, 30)
    plate(btn, "BACKGROUND", -2, 6, C.pit, -2, 2, 2, -3)
    plate(btn, "BACKGROUND", 0, 5, C.key, 0, 0, 0, 0)
    local top = rect(btn, "BORDER", C.keyTop, .55)
    top:SetPoint("TOPLEFT", btn, "TOPLEFT", 4, -2)
    top:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -4, -2)
    top:SetHeight(11)
    btn.words = text(btn, 14, C.mark, words)
    btn.words:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.light = rect(btn, "OVERLAY", C.green)
    btn.light:SetPoint("TOPLEFT", btn, "TOPLEFT", 10, -3)
    btn.light:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -10, -3)
    btn.light:SetHeight(2)
    btn:SetScript("OnMouseDown", function() btn.words:SetPoint("CENTER", btn, "CENTER", 0, -1) end)
    btn:SetScript("OnMouseUp", function() btn.words:SetPoint("CENTER", btn, "CENTER", 0, 0) end)
    local function rest()
        local tone = btn.lit and C.text or C.mark
        btn.words:SetTextColor(tone[1], tone[2], tone[3])
    end
    btn:SetScript("OnEnter", function() btn.words:SetTextColor(C.cyan[1], C.cyan[2], C.cyan[3]) end)
    btn:SetScript("OnLeave", rest)
    btn:SetScript("OnClick", onClick)
    function btn:Lit(on)
        self.lit = on
        self.light:SetShown(on)
        rest()
    end
    btn:Lit(false)
    return btn
end

-- A round push button at the top of the case.
local function knob(parent, right, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(28, 28)
    btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", right, -13)
    local pit = image(btn, "BACKGROUND", "dot", C.pit)
    pit:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
    pit:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    image(btn, "BORDER", "dot", C.key):SetAllPoints()
    btn:SetScript("OnClick", onClick)
    return btn
end

local function groove(y)
    for i, color in ipairs({ C.pit, C.edge }) do
        local line = rect(side, "ARTWORK", color)
        line:SetPoint("TOPLEFT", side, "TOPLEFT", 8, y - i + 1)
        line:SetPoint("TOPRIGHT", side, "TOPRIGHT", -8, y - i + 1)
        line:SetHeight(1)
    end
end
local function caption(words, y)
    local label = text(side, 12, C.mark, words)
    label:SetPoint("TOP", side, "TOP", 0, y)
    return label
end

-- One place of your gear: what you wear, framed amber when something better is within reach.
local function place(slot, x, y)
    local b = CreateFrame("Button", nil, side)
    b:SetSize(28, 28)
    b:SetPoint("TOPLEFT", side, "TOPLEFT", x, y)
    b.rim = rect(b, "BACKGROUND", C.edge)
    b.rim:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    b.rim:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    rect(b, "BORDER", C.pit):SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(.08, .92, .08, .92)
    b.light = b:CreateTexture(nil, "HIGHLIGHT")
    b.light:SetAllPoints()
    b.light:SetTexture(WHITE)
    paint(b.light, C.cyan, .25)
    b:SetScript("OnClick", function() side.pick(slot) end)
    tip(b, function() return L(P.slotNames[slot]) end, function()
        local state = b.state or {}
        local lines = { state.name or L("Empty slot") }
        if state.up then
            lines[#lines + 1] = "|cffffc24a" .. L("Better:") .. "|r " .. state.up
        elseif not state.loading then
            lines[#lines + 1] = L("Nothing better in the sources you chose.")
        end
        lines[#lines + 1] = "|cff52d6ff" .. (state.chosen and L("Click: all slots again") or L("Click: upgrades for this slot")) .. "|r"
        return lines
    end)
    side.places[slot] = b
end

local LEFT, RIGHT = { 1, 2, 3, 15, 5, 9, 10 }, { 6, 7, 8, 11, 12, 13, 14 }
local function gauges(actions)
    side = CreateFrame("Frame", nil, case)
    side:SetPoint("TOPRIGHT", case, "TOPRIGHT", -12, -58)
    side:SetSize(Cockpit.RIGHT - 22, 560)
    side.pick, side.places = actions.pick, {}
    Cockpit.side = side
    caption(L("Weights"), 0)
    groove(-52)
    caption(L("Your gear"), -62)
    for i, slot in ipairs(LEFT) do place(slot, 18, -82 - (i - 1) * 34) end
    for i, slot in ipairs(RIGHT) do place(slot, 82, -82 - (i - 1) * 34) end
    for i, slot in ipairs({ 16, 17, 18 }) do place(slot, 12 + (i - 1) * 38, -324) end
    groove(-364)
    caption(L("Slots to improve"), -374)
    side.count = text(side, 30, C.text, "")
    side.count:SetPoint("TOP", side, "TOP", 0, -388)
    groove(-430)
    caption(L("Quest tracker"), -440)
    side.steps = text(side, 17, C.text, "")
    side.steps:SetPoint("RIGHT", side, "TOP", -4, -478)
    local lever = CreateFrame("Button", nil, side)
    lever:SetSize(44, 44)
    lever:SetPoint("LEFT", side, "TOP", 4, -478)
    lever.art = image(lever, "ARTWORK", "lever")
    lever.art:SetAllPoints()
    lever:SetScript("OnClick", actions.tracker)
    tip(lever, L("Quest tracker"), function()
        return { side.follows and side.follows or L("Press Track at a quest chain first.") }
    end)
    side.lever = lever
end

-- areas: the keys below the glass. actions: open(area), settings(), help(), pick(slot), tracker()
function Cockpit.Build(frame, areas, actions)
    if case then return case end
    case = CreateFrame("Frame", nil, frame)
    case:SetAllPoints()
    case:SetFrameLevel(math.max(0, frame:GetFrameLevel() or 1))
    Cockpit.frame = case
    plate(case, "BACKGROUND", -8, 20, C.pit, -2, 2, 2, -2)
    plate(case, "BACKGROUND", -7, 19, C.edge, 0, 0, 0, 0)
    plate(case, "BACKGROUND", -6, 18, C.case, 1, -2, -1, 1)
    for _, corner in ipairs({ { "TOPLEFT", 9, -9 }, { "TOPRIGHT", -9, -9 }, { "BOTTOMLEFT", 9, 9 } }) do
        local screw = image(case, "BORDER", "screw")
        screw:SetSize(11, 11)
        screw:SetPoint(corner[1], case, corner[1], corner[2], corner[3])
    end
    local logo = case:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(MEDIA .. "GearPilot")
    logo:SetSize(30, 30)
    logo:SetPoint("TOPLEFT", case, "TOPLEFT", 28, -12)
    text(case, 22, C.text, "GearPilot"):SetPoint("TOPLEFT", case, "TOPLEFT", 66, -9)
    text(case, 11, C.mark, L("Gear computer")):SetPoint("TOPLEFT", case, "TOPLEFT", 67, -33)

    local off = knob(case, -26, function() frame:Hide() end)
    local sign = image(off, "ARTWORK", "power", C.mark)
    sign:SetPoint("TOPLEFT", off, "TOPLEFT", 6, -6)
    sign:SetPoint("BOTTOMRIGHT", off, "BOTTOMRIGHT", -6, 6)
    off:SetScript("OnEnter", function() paint(sign, C.red) end)
    off:SetScript("OnLeave", function() paint(sign, C.mark) end)
    local help = knob(case, -64, actions.help)
    help.sign = text(help, 17, C.mark, "?")
    help.sign:SetPoint("CENTER", help, "CENTER", 0, 0)
    tip(help, L("Help"))
    case.help = help

    -- the screen; the streak of light stays behind the lettering
    local right, bottom = -Cockpit.RIGHT, Cockpit.BOTTOM
    plate(case, "BACKGROUND", -5, 9, C.pit, 16, -50, right + 4, bottom - 4)
    plate(case, "BACKGROUND", -4, 6, C.glass, 20, -54, right, bottom)
    local shine = image(case, "BORDER", "glass")
    shine:SetPoint("TOPLEFT", case, "TOPLEFT", 20, -54)
    shine:SetPoint("BOTTOMRIGHT", case, "BOTTOMRIGHT", right, bottom)

    case.keys = {}
    for index, area in ipairs(areas) do
        local btn = key(case, L(area.label), 100, function() actions.open(area.key) end)
        btn.area = area.key
        case.keys[index] = btn
    end
    case.settings = key(case, L("Settings"), Cockpit.RIGHT - 28, actions.settings)
    case.settings:SetPoint("BOTTOMRIGHT", case, "BOTTOMRIGHT", -16, 25)
    gauges(actions)
    return case
end

function Cockpit.Show(on)
    if case then case:SetShown(on) end
end

-- The window itself starts on a whole pixel as well.
function Cockpit.Settle(frame)
    local left, top = frame:GetLeft(), frame:GetTop()
    if type(left) ~= "number" or type(top) ~= "number" then return end
    local x, y = S.Pixel(left), S.Pixel(top)
    if math.abs(x - left) < .01 and math.abs(y - top) < .01 then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

-- state: width, area, page, visible(area), slots (slot -> { icon, name, up, chosen, loading }), count, follows, done, total, tracker
function Cockpit.Update(state)
    if not case then return end
    local shown = {}
    for _, btn in ipairs(case.keys) do
        local on = state.visible(btn.area)
        btn:SetShown(on)
        if on then shown[#shown + 1] = btn end
    end
    local width = (state.width - Cockpit.LEFT - Cockpit.RIGHT + 8) / math.max(1, #shown)
    for i, btn in ipairs(shown) do
        btn:ClearAllPoints()
        btn:SetPoint("BOTTOMLEFT", case, "BOTTOMLEFT", S.Pixel(20 + (i - 1) * width), 25)
        btn:SetWidth(S.Pixel(width - 8))
        btn:Lit(btn.area == state.area and state.page ~= "settings" and state.page ~= "help")
    end
    case.settings:Lit(state.page == "settings")
    local tone = state.page == "help" and C.cyan or C.mark
    case.help.sign:SetTextColor(tone[1], tone[2], tone[3])
    for slot, b in pairs(side.places) do
        local s = state.slots[slot] or {}
        b.state = s
        b.icon:SetTexture(s.icon or EMPTY)
        b.icon:SetAlpha(s.icon and 1 or .35)
        paint(b.rim, s.chosen and C.cyan or s.up and C.amber or C.edge)
    end
    side.count:SetText(state.count and tostring(state.count) or "–")
    local c = (state.count or 0) > 0 and C.amber or state.count and C.green or C.soft
    side.count:SetTextColor(c[1], c[2], c[3])
    side.follows = state.follows
    side.steps:SetText(state.total and ("%d/%d"):format(state.done, state.total) or "–")
    if state.tracker then side.lever.art:SetTexCoord(0, 1, 0, 1) else side.lever.art:SetTexCoord(0, 1, 1, 0) end
    side.lever:SetAlpha(state.follows and 1 or .45)
end

-- Once, over the screen: the window looks new, and this is the way back.
function Cockpit.Hint(on, back, stay)
    if not case or not on then
        if case and case.hint then case.hint:Hide() end
        return
    end
    if not case.hint then
        local note = CreateFrame("Frame", nil, case)
        note:SetSize(440, 170)
        note:SetPoint("CENTER", case, "CENTER", -65, 20)
        note:SetFrameLevel((case:GetFrameLevel() or 1) + 60)
        note:EnableMouse(true)
        plate(note, "BACKGROUND", -3, 12, C.cyan, -1, 1, 1, -1)
        plate(note, "BACKGROUND", -1, 12, C.case, 0, 0, 0, 0)
        text(note, 22, C.text, L("The new cockpit")):SetPoint("TOP", note, "TOP", 0, -16)
        local words = S.Text(note, "GameFontHighlight", 24, 50, 392,
            L("Everything is still there, only the look is new. You find the old window under Settings, Window layout."), "CENTER")
        words:SetSpacing(4)
        key(note, L("Old window"), 170, function() note.back() end):SetPoint("BOTTOMLEFT", note, "BOTTOMLEFT", 34, 20)
        local fine = key(note, L("Keep the cockpit"), 170, function() note.stay() end)
        fine:SetPoint("BOTTOMRIGHT", note, "BOTTOMRIGHT", -34, 20)
        fine:Lit(true)
        case.hint = note
    end
    case.hint.back, case.hint.stay = back, stay
    case.hint:Show()
end

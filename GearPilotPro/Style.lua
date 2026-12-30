-- Shared look, taken over from CraftPilot: dark surfaces with round corners, gold for the selection and for
-- primary actions. Media/Round.tga is a backdrop edge whose corners are filled quarter circles; fill and edge
-- share one color, so a surface gets round corners without a visible outline.
local _, GP = ...
local Style = {}
GP.Style = Style

Style.palette = {
    window = {.082, .094, .114}, sidebar = {.071, .082, .102}, panel = {.102, .122, .153}, raised = {.137, .165, .200},
    border = {.188, .216, .255}, gold = {.937, .816, .541}, action = {.902, .741, .412},
    text = {.922, .910, .882}, muted = {.663, .678, .714}, green = {.553, .847, .667},
    red = {.92, .47, .42}, dark = {.11, .08, .02},
}
local ROUND = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\AddOns\\GearPilotPro\\Media\\Round",
    edgeSize = 6, insets = { left = 6, right = 6, top = 6, bottom = 6 } }

-- 3.0: the new window wears Blizzard's frame. Cool blue-grey surfaces then take the matching warm tone (red and
-- blue swap places) and buttons become the red panel buttons.
Style.wow = false
-- 3.8: the cockpit. Black glass, cyan for what can be clicked, amber for what needs a look (Cockpit.lua builds the case).
Style.cockpit = false
Style.glass = { text = { .91, .95, .97 }, soft = { .69, .77, .82 }, cyan = { .32, .84, 1 }, line = { .11, .22, .27 },
    ink = { .01, .05, .07 } }
Style.frames, Style.buttons = {}, {}
local FLAT = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
function Style.Warm(r, g, b)
    if Style.wow and b > r then return b, g, r end
    return r, g, b
end

function Style.Round(f, hover)
    if not f or type(f.SetBackdrop) ~= "function" then return f end
    f:SetBackdrop(ROUND)
    if not rawget(f, "gpRound") then
        f.gpRound = true
        Style.frames[#Style.frames + 1] = f
        local setColor, setBorder = f.SetBackdropColor, f.SetBackdropBorderColor
        f.SetBackdropColor = function(self, r, g, b, a)
            self.gpBase = { r, g, b, a or 1 }
            if rawget(self, "gpWow") or rawget(self, "gpHollow") then setColor(self, 0, 0, 0, 0); setBorder(self, 0, 0, 0, 0); return end
            if rawget(self, "gpFace") then Style.PaintFace(self); return end
            if Style.cockpit then
                r, g, b = r * .22, g * .55, b * .68
                if self.gpHover then r, g, b = r + .02, g + .06, b + .08 end
                setColor(self, r, g, b, a or 1)
                setBorder(self, r, g, b, a or 1)
                return
            end
            r, g, b = Style.Warm(r, g, b)
            if self.gpHover then r, g, b = math.min(1, r + .06), math.min(1, g + .06), math.min(1, b + .07) end
            setColor(self, r, g, b, a or 1)
            setBorder(self, r, g, b, a or 1)
        end
        f.SetBackdropBorderColor = function() end
        f.gpSetColor, f.gpSetBorder = setColor, setBorder
        if hover then
            f:HookScript("OnEnter", function(self)
                self.gpHover = true
                local c = self.gpBase
                if c then self:SetBackdropColor(c[1], c[2], c[3], c[4]) end
            end)
            f:HookScript("OnLeave", function(self)
                self.gpHover = nil
                local c = self.gpBase
                if c then self:SetBackdropColor(c[1], c[2], c[3], c[4]) end
            end)
        end
    end
    return f
end

function Style.Surface(parent, shade)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Style.Round(f)
    local c = Style.palette[shade or "panel"]
    f:SetBackdropColor(c[1], c[2], c[3], 1)
    return f
end

function Style.Text(parent, font, x, y, width, value, align)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFontObject(Style.Font(font or "GameFontHighlightSmall"))
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    if width then t:SetWidth(width) end
    t:SetJustifyH(align or "LEFT")
    t:SetText(value or "")
    return t
end

-- Fonts without the drop shadow: on filled buttons and chips the shadow makes the text look blurred.
local fonts = {}
local fontList = {}
-- One bold, narrow face for everything: at these sizes the strokes of a regular one are thinner than two pixels and
-- the game draws them as grey haze.
local HEAD = "Interface\\AddOns\\GearPilotPro\\Media\\Fonts\\Head.ttf"
-- Barlow has no Cyrillic, Chinese or Korean letters
local plainFont = ({ ruRU = 1, koKR = 1, zhCN = 1, zhTW = 1 })[GetLocale and GetLocale() or ""] ~= nil
Style.HEAD = HEAD
-- Text is only sharp on whole pixels of the monitor, and a unit of the interface is rarely one pixel.
function Style.Pixel(value, down)
    local height = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    local unit = type(height) == "number" and type(scale) == "number" and height > 0 and scale > 0 and height * scale / 768 or 1
    return math.floor(value * unit + (down and .01 or .5)) / unit
end
-- A window with its own scale: the nearest one that keeps the small text on whole pixels.
function Style.Zoom(scale)
    if not Style.cockpit then return scale end
    local height = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    local base = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
    if type(height) ~= "number" or type(base) ~= "number" then return scale end
    local pixels = math.floor(Style.Pixel(13) * height * base / 768 + .5)
    return pixels > 0 and math.floor(pixels * scale + .5) / pixels or scale
end
-- Every text of the addon hangs on one of these font objects, so the lettering changes everywhere at once.
local function dress(entry)
    local font, base = entry.font, _G[entry.base] or GameFontHighlightSmall
    font:CopyFontObject(base)
    font:SetShadowOffset(0, 0)
    font:SetShadowColor(0, 0, 0, 0)
    if Style.cockpit then
        local size = base and select(2, base:GetFont())
        local head = entry.base:find("Normal") ~= nil
        if not plainFont and type(size) == "number" and size > 0 then
            font:SetFont(HEAD, Style.Pixel(math.max(13, size + 2)), "")
        end
        local C = Style.palette
        local c = head and C.gold or entry.base:find("Disable") and C.muted or C.text
        font:SetTextColor(c[1], c[2], c[3])
    end
    if entry.r then font:SetTextColor(entry.r, entry.g, entry.b) end
end
function Style.Font(base, r, g, b)
    local key = base .. (r and (":" .. r .. g .. b) or "")
    if fonts[key] then return fonts[key] end
    local font = CreateFont("GearPilotProFont" .. (#fonts + 1) .. base)
    fonts[#fonts + 1] = font
    local entry = { font = font, base = base, r = r, g = g, b = b }
    fontList[#fontList + 1] = entry
    dress(entry)
    fonts[key] = font
    return font
end

function Style.Button(parent, width, height, caption, callback)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Style.Round(b, true)
    b:SetBackdropColor(.114, .133, .165, 1)
    local label = b:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(Style.Font("GameFontNormalSmall"))
    label:SetAllPoints(b)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    b:SetFontString(label)
    b:SetNormalFontObject(Style.Font("GameFontNormalSmall"))
    b:SetHighlightFontObject(Style.Font("GameFontHighlightSmall"))
    b:SetDisabledFontObject(Style.Font("GameFontDisableSmall"))
    b:SetSize(width, height)
    b:SetText(caption or "")
    if callback then b:SetScript("OnClick", callback) end
    Style.buttons[#Style.buttons + 1] = b
    if Style.wow then Style.WowButton(b, true) end
    if Style.cockpit then Style.Face(b, "plain") end
    return b
end

-- Buttons on the screen of the cockpit: "plain" outlined, "quiet" only its word, "on" chosen, "open" the main one.
local FACES = {
    plain = { fill = .07, line = "line", label = "cyan" }, quiet = { fill = 0, label = "soft" },
    on = { fill = .2, line = "cyan", label = "text" }, open = { fill = 1, line = "cyan", label = "ink" },
}
function Style.PaintFace(b)
    local face, G = FACES[b.gpFace], Style.glass
    local enabled = not b.IsEnabled or b:IsEnabled() ~= false
    local fill = enabled and face.fill or math.min(face.fill, .04)
    if enabled and rawget(b, "gpHover") and fill < 1 then fill = fill + .1 end
    b:gpSetColor(G.cyan[1], G.cyan[2], G.cyan[3], fill)
    local line = face.line and G[enabled and face.line or "line"] or G.line
    b:gpSetBorder(line[1], line[2], line[3], face.line and 1 or 0)
end
function Style.Face(b, name)
    if not rawget(b, "gpFace") then b:SetBackdrop(FLAT) end
    b.gpFace = name
    local c, G = Style.glass[FACES[name].label], Style.glass
    b:SetNormalFontObject(Style.Font("GameFontNormalSmall", c[1], c[2], c[3]))
    local h = name == "open" and G.ink or G.text
    b:SetHighlightFontObject(Style.Font("GameFontNormalSmall", h[1], h[2], h[3]))
    b:SetDisabledFontObject(Style.Font("GameFontDisableSmall"))
    local label = b:GetFontString()
    if label then
        if b.IsEnabled and not b:IsEnabled() then c = G.soft end
        label:SetTextColor(c[1], c[2], c[3])
    end
    Style.PaintFace(b)
    return b
end
-- Colours of the palette that carry text or lines; the surfaces are toned in SetBackdropColor.
local GLASS_TONES = { gold = { 1, .76, .32 }, action = { .32, .84, 1 }, text = { .91, .95, .97 }, muted = { .69, .77, .82 },
    green = { .38, .94, .52 }, red = { 1, .45, .38 }, border = { .11, .22, .27 } }
local plainTones = {}
for name in pairs(GLASS_TONES) do
    local c = Style.palette[name]
    plainTones[name] = { c[1], c[2], c[3] }
end
function Style.SetCockpit(on)
    on = on and true or false
    if Style.cockpit == on then return end
    if on then Style.SetWow(false) end
    Style.cockpit = on
    for name, glass in pairs(GLASS_TONES) do
        local c, tone = Style.palette[name], on and glass or plainTones[name]
        c[1], c[2], c[3] = tone[1], tone[2], tone[3]
    end
    for i = 1, #fontList do dress(fontList[i]) end
    for _, b in ipairs(Style.buttons) do
        if on then
            Style.Face(b, "plain")
        elseif rawget(b, "gpFace") then
            b.gpFace = nil
            b:SetBackdrop(ROUND)
            b:SetNormalFontObject(Style.Font("GameFontNormalSmall"))
            b:SetHighlightFontObject(Style.Font("GameFontHighlightSmall"))
            b:SetDisabledFontObject(Style.Font("GameFontDisableSmall"))
            local label, gold = b:GetFontString(), plainTones.gold
            if label then label:SetTextColor(gold[1], gold[2], gold[3]) end
            b:SetBackdropColor(.114, .133, .165, 1)
        end
    end
    for _, f in ipairs(Style.frames) do
        local c = rawget(f, "gpBase")
        if c then f:SetBackdropColor(c[1], c[2], c[3], c[4]) end
    end
end

-- Blizzard's red panel button, drawn in three parts so it stretches to any width.
local RED = "Interface\\Buttons\\UI-Panel-Button-"
local RED_PARTS = { { 0, .09375 }, { .09375, .53125 }, { .53125, .625 } }
function Style.WowButton(b, on, pressed)
    if on and not rawget(b, "gpParts") then
        local parts = {}
        for i = 1, 3 do parts[i] = b:CreateTexture(nil, "BACKGROUND", nil, 1) end
        parts[1]:SetPoint("TOPLEFT", b, "TOPLEFT"); parts[1]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT"); parts[1]:SetWidth(12)
        parts[3]:SetPoint("TOPRIGHT", b, "TOPRIGHT"); parts[3]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT"); parts[3]:SetWidth(12)
        parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT"); parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
        b.gpParts = parts
        local glow = b:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints(b)
        glow:SetTexture(RED .. "Highlight")
        glow:SetTexCoord(0, .625, 0, .6875)
        if glow.SetBlendMode then glow:SetBlendMode("ADD") end
        b.gpGlow = glow
    end
    local parts = rawget(b, "gpParts")
    if not parts then return end
    b.gpWow = on or nil
    b.gpPressed = pressed or nil
    local enabled = not b.IsEnabled or b:IsEnabled() ~= false
    local file = RED .. (not enabled and "Disabled" or pressed and "Down" or "Up")
    for i, t in ipairs(parts) do
        t:SetTexture(file)
        t:SetTexCoord(RED_PARTS[i][1], RED_PARTS[i][2], 0, .6875)
        t:SetShown(on and true or false)
    end
    b.gpGlow:SetShown(on and true or false)
    local c = rawget(b, "gpBase")
    if on then b:SetBackdropColor(0, 0, 0, 0) elseif c then b:SetBackdropColor(c[1], c[2], c[3], c[4]) end
end
local function wowLabel(b, r, g, bl)
    local label = b:GetFontString()
    if label then label:SetTextColor(r, g, bl) end
end
-- Switches the whole look; surfaces painted before take the new tone at once.
function Style.SetWow(on)
    if Style.wow == on then return end
    Style.wow = on
    for _, f in ipairs(Style.frames) do
        local c = rawget(f, "gpBase")
        if c and not rawget(f, "gpWow") then f:SetBackdropColor(c[1], c[2], c[3], c[4]) end
    end
    for _, b in ipairs(Style.buttons) do
        if on or rawget(b, "gpWow") then
            if not on then b.gpWow = nil end
            Style.WowButton(b, on, rawget(b, "gpPressed"))
            if not on then b:SetBackdropColor(.114, .133, .165, 1) end
        end
    end
end

local primaryFont
function Style.Primary(b)
    if rawget(b, "gpFace") then return Style.Face(b, "open") end
    if rawget(b, "gpWow") then
        -- Red main action with a white label, as on Blizzard's own panels.
        Style.WowButton(b, true, false)
        b:SetNormalFontObject(Style.Font("GameFontHighlightSmall", 1, 1, 1))
        b:SetHighlightFontObject(Style.Font("GameFontHighlightSmall", 1, 1, 1))
        wowLabel(b, 1, 1, 1)
        return b
    end
    local fill = Style.palette.action
    b:SetBackdropColor(fill[1], fill[2], fill[3], 1)
    -- Larger and darker than the normal button text: dark text on gold needs the weight to stay readable.
    primaryFont = primaryFont or Style.Font("GameFontHighlight", .06, .04, 0)
    b:SetNormalFontObject(primaryFont)
    b:SetHighlightFontObject(primaryFont)
    b:SetDisabledFontObject(primaryFont)
    local label = b:GetFontString()
    if label then
        label:SetTextColor(.06, .04, 0)
        label:SetShadowOffset(0, 0)
    end
    if b.IsEnabled and not b:IsEnabled() then b:SetBackdropColor(.40, .33, .18, 1) end
    return b
end

-- A main button that is an ordinary one again: the dark label has to go with the gold.
function Style.Plain(b)
    if rawget(b, "gpFace") then return Style.Face(b, "plain") end
    Style.Segment(b, false)
    if not rawget(b, "gpWow") then b:SetBackdropColor(.114, .133, .165, 1) end
    return b
end

-- One option of a segmented control: gold when selected, otherwise a quiet label on the group surface.
function Style.Segment(b, on)
    if rawget(b, "gpFace") then return Style.Face(b, on and "on" or "quiet") end
    if rawget(b, "gpWow") then
        -- Chosen option: pressed red button with a white label; the others gold on red.
        Style.WowButton(b, true, on)
        local font = on and Style.Font("GameFontHighlightSmall", 1, 1, 1) or Style.Font("GameFontNormalSmall")
        b:SetNormalFontObject(font)
        b:SetHighlightFontObject(Style.Font("GameFontHighlightSmall", 1, 1, 1))
        if on then wowLabel(b, 1, 1, 1) else wowLabel(b, 1, .82, 0) end
        return b
    end
    if on then return Style.Primary(b) end
    b:SetBackdropColor(0, 0, 0, 0)
    local quiet = Style.Font("GameFontHighlight", .84, .83, .79)
    b:SetNormalFontObject(quiet)
    b:SetHighlightFontObject(Style.Font("GameFontHighlight"))
    local label = b:GetFontString()
    if label then label:SetTextColor(.84, .83, .79) end
    return b
end

-- Three figures side by side (label above, value below), like CraftPilot's metric strip.
function Style.Metrics(parent, values, x, y, width)
    parent.gpMetrics = rawget(parent, "gpMetrics") or {}
    local w = (width - 16) / 3
    for i = 1, 3 do
        local p = parent.gpMetrics[i]
        if not p then
            p = Style.Surface(parent, "raised")
            p.label = Style.Text(p, "GameFontDisableSmall", 10, 7, w - 20)
            p.label:SetWordWrap(false)
            p.note = Style.Text(p, "GameFontHighlightSmall", 10, 7, w - 20, "", "RIGHT")
            p.note:SetWordWrap(false)
            p.value = Style.Text(p, "GameFontNormal", 10, 24, w - 20)
            p.value:SetWordWrap(false)
            parent.gpMetrics[i] = p
        end
        local v = values[i]
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", parent, "TOPLEFT", x + (i - 1) * (w + 8), -y)
        p:SetSize(w, 48)
        p.label:SetWidth(w - 20)
        p.note:SetWidth(w - 20)
        p.value:SetWidth(w - 20)
        p.note:ClearAllPoints()
        p.note:SetPoint("TOPLEFT", p, "TOPLEFT", 10, Style.cockpit and -26 or -7)
        p.note:SetText(v.note or "")
        p.note:SetTextColor(.52, .84, .63)
        p.label:SetText(v.label)
        p.value:SetText(v.value)
        p.value:SetFontObject(Style.Font(v.emphasis and "GameFontNormalLarge" or "GameFontNormal"))
        local c = v.color or {1, .84, .46}
        p.value:SetTextColor(c[1], c[2], c[3])
        p:Show()
    end
end
function Style.HideMetrics(parent)
    for _, p in ipairs(rawget(parent, "gpMetrics") or {}) do p:Hide() end
end

-- The game's blue and purple are too dark for lettering on black glass.
local GLASS_QUALITY = { [2] = "|cff4bf03a", [3] = "|cff55a8ff", [4] = "|cffc77dff" }
-- A link for the chat has to keep the game's own colour.
function Style.QualityColor(quality, link)
    if Style.cockpit and not link and GLASS_QUALITY[quality] then return GLASS_QUALITY[quality] end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    if c and c.hex then return c.hex end
    return "|cffffffff"
end

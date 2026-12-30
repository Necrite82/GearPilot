local _, GP = ...
local I = {}
GP.ItemLinks = I

local function payload(link)
    if issecretvalue and issecretvalue(link) then return nil end
    if type(link) ~= "string" then return nil end
    return link:match("|H(item:%d+[^|]*)|h") or link:match("^(item:%d+[:%-%d]*)$")
end

function I.Reference(item)
    local ref = type(item) == "table" and item.link or item
    if payload(ref) then return ref end
    local id = type(item) == "table" and item.id or item
    if type(id) == "number" and id > 0 then return "item:" .. id end
end

local function linkFor(item)
    local ref = I.Reference(item)
    if not ref then return nil end
    if ref:find("|H", 1, true) then return ref end
    if type(item) ~= "table" or not item.name or item.loading then
        item = GP.ItemData(ref)
        local full = item and item.link
        if payload(full) and full:find("|H", 1, true) then return full end
    end
    if item and item.name and not item.loading then
        return ("%s|H%s|h[%s]|h|r"):format(GP.Style.QualityColor(item.quality, true), payload(ref), item.name)
    end
end

function I.Hide(owner)
    if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(owner)) then GameTooltip:Hide() end
end

-- The same item, also when its data was read anew for a redraw: the tooltip you are reading stays.
function I.Same(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.id ~= nil and a.id == b.id and a.link == b.link and a.loading == b.loading
end

function I.Show(owner, item)
    local ref = I.Reference(item)
    if not (ref and GameTooltip and GameTooltip.SetHyperlink) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(ref)
    if GameTooltip.AddLine then
        local notes = owner.gpItemNotes and owner.gpItemNotes(item)
        if notes and #notes > 0 then
            GameTooltip:AddLine(GP.L("Where to get it"), .88, .69, .31)
            for _, line in ipairs(notes) do GameTooltip:AddLine(line, .83, .85, .89, true) end
        end
        GameTooltip:AddLine(GP.L("Click to inspect · Shift-click to link"), .62, .67, .72)
    end
    GameTooltip:Show()
end

function I.Click(owner, item, button, onOpen)
    local ref = I.Reference(item)
    if not ref or (button and button ~= "LeftButton") then return false end
    local link = linkFor(item)
    local modified = IsModifiedClick and IsModifiedClick()
    local wish = IsAltKeyDown and IsAltKeyDown() and IsControlKeyDown and IsControlKeyDown()
    if wish and HandleModifiedItemClick and link then
        HandleModifiedItemClick(link)
        return true
    end
    if (IsModifiedClick and IsModifiedClick("CHATLINK")) or (IsShiftKeyDown and IsShiftKeyDown()) then
        if not link then return true end
        local insert = ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink
        if insert and insert(link) then return true end
        local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
        if open then open(link) end
        return true
    end
    if modified and HandleModifiedItemClick and link and HandleModifiedItemClick(link) then return true end
    if onOpen then onOpen() end
    if SetItemRef and link then
        SetItemRef(payload(link), link, "LeftButton", owner)
    elseif ItemRefTooltip then
        if ShowUIPanel then ShowUIPanel(ItemRefTooltip) end
        ItemRefTooltip:SetOwner(UIParent, "ANCHOR_PRESERVE")
        local set = ItemRefTooltip.ItemRefSetHyperlink or ItemRefTooltip.SetHyperlink
        if set then set(ItemRefTooltip, payload(ref)); ItemRefTooltip:Show() end
    else
        I.Show(owner, item)
    end
    return true
end

function I.Bind(button, onOpen)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnEnter", function(self) I.Show(self, self.gpItem) end)
    button:SetScript("OnLeave", I.Hide)
    button:SetScript("OnHide", I.Hide)
    button:SetScript("OnClick", function(self, mouse) I.Click(self, self.gpItem, mouse, onOpen) end)
    return button
end

function I.Hotspot(parent, target, onOpen)
    local button = I.Bind(CreateFrame("Button", nil, parent), onOpen)
    button:SetFrameLevel(parent:GetFrameLevel() + 1)
    if target then button:SetAllPoints(target) end
    button:Hide()
    return button
end

function I.Set(button, item, notes)
    if not I.Same(button.gpItem, item) or button.gpItemNotes ~= notes then I.Hide(button) end
    button.gpItem = item
    button.gpItemNotes = notes
    button:SetShown(I.Reference(item) ~= nil)
end

-- A subtitle can refer to several different items without turning its whole row into an item button.
-- Draw the same text as before and size a click target for the visible part of each item name.
function I.Text(parent, region, parts)
    local all = rawget(parent, "gpItemText")
    local state = all and all[region]
    local prefix, used = "", 0
    for _, part in ipairs(parts) do
        local item = type(part) == "table" and part.item
        local label = type(part) == "table" and (part.text or "") or part
        if item and I.Reference(item) then
            if not all then all = {}; parent.gpItemText = all end
            if not state then
                local measure = parent:CreateFontString()
                measure:Hide()
                state = { measure = measure, buttons = {} }
                all[region] = state
            end
            local measure, width = state.measure, region:GetWidth() or 0
            local font = region:GetFontObject()
            if font then measure:SetFontObject(font) end
            measure:SetText(prefix)
            local left = measure:GetStringWidth() or 0
            measure:SetText(prefix .. label)
            local right = math.min(width, measure:GetStringWidth() or 0)
            if right > left + 1 then
                used = used + 1
                local button = state.buttons[used] or I.Hotspot(parent)
                state.buttons[used] = button
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", region, "TOPLEFT", left, 0)
                button:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", left, 0)
                button:SetWidth(right - left)
                I.Set(button, item, part.notes)
            end
        end
        prefix = prefix .. label
    end
    region:SetText(prefix)
    if state then
        for i = used + 1, #state.buttons do I.Set(state.buttons[i], nil) end
    end
end

function I.ClearText(parent)
    for _, state in pairs(rawget(parent, "gpItemText") or {}) do
        for _, button in ipairs(state.buttons) do I.Set(button, nil) end
    end
end

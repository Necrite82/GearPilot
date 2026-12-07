-- Compare the item against the same equipped gear under each available profile.
local _, GP = ...
local P, L = GP.Planner, GP.L
local UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:2:0:0:0:0:0:0:102:224:153|t"
local DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-2:0:0:0:0:0:0:255:111:100|t"
local neutral, better, worse = {.66,.69,.74}, {.52,.84,.63}, {.95,.43,.39}
local title, accent = {.88,.69,.31}, {.53,.83,.80}

local function decimal(text)
    if GetLocale and GetLocale()=="deDE" then return (text:gsub("%.",",")) end
    return text
end

local function format(result)
    if result.worn then return L("worn"), neutral end
    local gain=result.gain
    if math.abs(gain)<.00001 then return L("about equal"), neutral end
    local arrow,color=gain>0 and UP or DOWN,gain>0 and better or worse
    if result.percent then
        local value=math.abs(result.percent)>=.05 and ("%+.1f %%"):format(result.percent)
            or L(gain>0 and "< +0.1 %" or "> -0.1 %")
        return arrow.." "..decimal(value),color
    end
    if not result.current and not result.other then
        return arrow.." "..decimal(L("%+.1f points"):format(gain)),color,L("free slot")
    end
    return arrow.." "..decimal(L("%+.1f points"):format(gain)),color
end

local function explain(item,result,profile)
    if result.worn then return nil end
    local parts={}
    local names=profile.talentNames or {}
    local values=P.ComparisonReasons(item,result,profile)
    local function append(value)
        local label=L(GP.Stats.names[value.key] or value.key)
        local delta=math.abs(value.delta)>=.05 and (("%+.1f"):format(value.delta):gsub("%.0$",""))
        local part=delta and (decimal(delta).." "..label) or label
        if names[value.key] then part=part.." ("..names[value.key]..")" end
        parts[#parts+1]=part
    end
    local strongest
    for _, value in ipairs(values) do
        if result.gain*value.impact>0 then strongest=value;break end
    end
    if strongest then append(strongest) end
    for _, value in ipairs(values) do
        if value~=strongest then
            append(value)
            if #parts==2 then break end
        end
    end
    return #parts>0 and table.concat(parts," · ") or nil
end

-- 1.6.3: the line of an item is worked out once and kept until your gear, level, talents or profile change
-- (a tooltip is drawn again and again while you hover over an item).
local lines = {}
function GP.TooltipChanged() lines = {} end
function GP.TooltipLine(link)
    local cached = lines[link]
    if cached then return cached end
    local item = GP.ItemData(link)
    if not item or not item.name then return nil end
    local player = GP.Player()
    local profile = GP.ActiveProfile()
    local equipped=GP.ReadGear()
    local result = P.Compare(item, equipped, profile, player.class, player.level)
    local ranks
    if GP.BiS and GP.settings.tooltipBiS~=false then
        local specialization = GP.Profiles.Active(player)
        ranks = GP.BiS.Find(item.id, player, specialization and specialization.bisSpec)
    end
    if not result and not ranks then return nil end
    local entry
    if not result then
        entry = {}
    elseif result.usable == false then
        entry = { left = "GearPilot", text = L("not usable for your class"), r = .62, g = .64, b = .68 }
    else
        local candidates={{profile=profile,result=result,primary=true}}
        if GP.settings.tooltipSpecs~=false then
            for _, row in ipairs(GP.Profiles.ForPlayer(player)) do
                if row.profile.key~=profile.key then candidates[#candidates+1]=row end
            end
        end
        local rows={}
        for _, row in ipairs(candidates) do
            local evaluation=row.result or P.Compare(item,equipped,row.profile,player.class,player.level)
            if evaluation and evaluation.usable then
                local suffix
                if row.primary then suffix=L("Active profile")
                elseif row.secondary then suffix=L("Secondary build")
                elseif row.saved then suffix=L("Saved talents")
                else suffix=L("Base estimate") end
                if row.primary and row.profile.talentsKnown==false then suffix=suffix.." · "..L("Base estimate") end
                local text,color,detail=format(evaluation)
                rows[#rows+1]={label=L(row.profile.name),status=detail and suffix.." · "..detail or suffix,
                    text=text,color=color,primary=row.primary,
                    reason=GP.settings.tooltipReasons~=false and explain(item,evaluation,row.profile) or nil}
            end
        end
        local first=rows[1]
        entry = { left = L("GearPilot · Slot score"), rows=rows,
            text=first.text,r=first.color[1],g=first.color[2],b=first.color[3],
            note = not result.worn and GP.Skills.Note(item) or nil }
    end
    entry.id = item.id
    entry.ranks = ranks
    lines[link] = entry
    return entry
end

local panels = {}
local panelWidth, columnWidth, columnGap = 360, 112, 12

local function beginLayout(tooltip)
    local minimum = tooltip.GetMinimumWidth and tooltip:GetMinimumWidth()
    if not (GameTooltip_InsertFrame and CreateFrame and tooltip.HookScript and tooltip.GetLeftLine
        and tooltip.GetCustomLineSpacing and tooltip.NumLines and tooltip:NumLines() > 0
        and not (issecretvalue and issecretvalue(minimum)) and minimum) then
        return {
            gap = function() tooltip:AddLine(" ") end,
            line = function(text, color) tooltip:AddLine(text, color[1], color[2], color[3], true) end,
            row = function(label, text, status, color, valueColor)
                tooltip:AddDoubleLine(label, text, color[1], color[2], color[3], valueColor[1], valueColor[2], valueColor[3])
                if status then tooltip:AddLine(status, neutral[1], neutral[2], neutral[3], true) end
            end,
            finish = function() tooltip:Show() end,
        }
    end

    -- Reserve native tooltip space for our own font strings instead of changing Blizzard's line widths.
    local panel = panels[tooltip]
    if not panel then
        panel = CreateFrame("Frame", nil, tooltip)
        panel.labels = {}
        panel:SetWidth(panelWidth)
        panel:Hide()
        panels[tooltip] = panel
        tooltip:HookScript("OnTooltipCleared", function()
            panel.active = false
            panel:Hide()
        end)
    end
    if panel.active then return end
    local used, y = 0, 0
    local function cell(text, color, x, width, align)
        used = used + 1
        local label = panel.labels[used]
        if not label then
            label = panel:CreateFontString(nil, "OVERLAY", "GameTooltipText")
            panel.labels[used] = label
            label:SetWordWrap(true)
            if label.SetNonSpaceWrap then label:SetNonSpaceWrap(true) end
        end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
        label:SetWidth(width)
        label:SetJustifyH(align)
        label:SetTextColor(color[1], color[2], color[3])
        label:SetText(text)
        label:Show()
        return math.max(14, label:GetStringHeight())
    end
    return {
        gap = function() y = y + 6 end,
        line = function(text, color)
            y = y + cell(text, color, 0, panelWidth, "LEFT") + 2
        end,
        row = function(label, text, status, color, valueColor)
            local left = cell(label, color, 0, columnWidth, "LEFT")
            local middle = cell(text, valueColor, columnWidth + columnGap, columnWidth, "CENTER")
            local right = status and cell(status, neutral, 2 * (columnWidth + columnGap), columnWidth, "LEFT") or 0
            y = y + math.max(left, middle, right) + 2
        end,
        finish = function()
            if used == 0 then return end
            for i = used + 1, #panel.labels do panel.labels[i]:Hide() end
            panel:SetHeight(y)
            if tooltip:NumLines() == 1 then tooltip:AddLine(" ") end
            panel.active = true
            GameTooltip_InsertFrame(tooltip, panel)
            tooltip:Show()
        end,
    }
end

local function showRanks(layout, rows, header, includeClass, color)
    if #rows == 0 then return end
    layout.gap()
    layout.line(L(header), color)
    for _, row in ipairs(rows) do
        local label, slot = GP.BiS.Label(row, includeClass)
        local function rank(place, phase)
            if place > 0 then
                layout.row(label, L("Rank %d"):format(place), L(phase).." · "..slot, neutral, place == 1 and title or accent)
            end
        end
        rank(row.pre, "Pre-Raid")
        rank(row.raid, "Raid preview")
    end
end

local function annotate(tooltip, link)
    if not (GP.settings and GP.settings.tooltip ~= false and link) then return end
    local entry = GP.TooltipLine(link)
    if not entry or entry.none then return end
    local layout = beginLayout(tooltip)
    if not layout then return end
    local ranks = entry.ranks
    if ranks and #ranks.own > 0 then
        local best = false
        for _, row in ipairs(ranks.own) do best = best or row.pre == 1 or row.raid == 1 end
        showRanks(layout, ranks.own, best and "My BiS · Level 60" or "BiS for my spec · Level 60", false, title)
    end
    if entry.rows then
        layout.gap()
        layout.line(entry.left, title)
        for _, row in ipairs(entry.rows) do
            layout.row(row.label, row.text, row.status, row.primary and title or neutral, row.color)
            if row.reason then layout.line(row.reason, neutral) end
        end
    elseif entry.left then
        layout.gap()
        layout.line(entry.left .. " · " .. entry.text, neutral)
    end
    if entry.note then layout.line(entry.note, title) end
    if GP.Wish and GP.Wish.Has(link) then
        local wish = GP.Wish.List()[entry.id]
        layout.line(L("On your wishlist") .. (wish and wish.goal and (" · " .. L("goal")) or ""), title)
    end
    if ranks then
        showRanks(layout, ranks.alternate, "BiS for other specs · Level 60", false, accent)
        if GP.settings.tooltipBiSOtherClasses~=false then
            showRanks(layout, ranks.others, "BiS for other classes · Level 60", true, accent)
        end
    end
    layout.finish()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
        local link = data and data.hyperlink
        if not link and tooltip.GetItem then link = select(2, tooltip:GetItem()) end
        annotate(tooltip, link)
    end)
elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", function(tooltip) annotate(tooltip, select(2, tooltip:GetItem())) end)
end

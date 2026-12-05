-- Compare the item against the same equipped gear under each available profile.
local _, GP = ...
local P, L = GP.Planner, GP.L
local UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:2:0:0:0:0:0:0:102:224:153|t"
local DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-2:0:0:0:0:0:0:255:111:100|t"
local neutral, better, worse = {.66,.69,.74}, {.52,.84,.63}, {.95,.43,.39}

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
        return arrow.." "..L("free slot").." · "..decimal(L("%+.1f points"):format(gain)),color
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
    if not result then return nil end
    local entry
    if result.usable == false then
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
                local text,color=format(evaluation)
                rows[#rows+1]={label=L(row.profile.name).." · "..suffix,text=text,color=color,primary=row.primary,
                    reason=GP.settings.tooltipReasons~=false and explain(item,evaluation,row.profile) or nil}
            end
        end
        local first=rows[1]
        entry = { left = L("GearPilot · Slot score"), rows=rows,
            text=first.text,r=first.color[1],g=first.color[2],b=first.color[3],
            note = not result.worn and GP.Skills.Note(item) or nil }
    end
    entry.id = item.id
    lines[link] = entry
    return entry
end
local function annotate(tooltip, link)
    if not (GP.settings and GP.settings.tooltip ~= false and link) then return end
    local entry = GP.TooltipLine(link)
    if not entry or entry.none then return end
    if entry.rows then
        tooltip:AddLine(" ")
        tooltip:AddLine(entry.left, .88, .69, .31)
        for _, row in ipairs(entry.rows) do
            local shade=row.primary and 1 or .79
            local color=row.color
            tooltip:AddDoubleLine("  "..row.label,row.text,shade,shade,shade,color[1],color[2],color[3])
            if row.reason then tooltip:AddLine("     "..row.reason,.66,.70,.76,true) end
        end
    else
        tooltip:AddDoubleLine(entry.left, entry.text, .88, .69, .31, entry.r, entry.g, entry.b)
    end
    if entry.note then tooltip:AddLine(entry.note, .92, .66, .35, true) end
    if GP.Wish and GP.Wish.Has(link) then
        local wish = GP.Wish.List()[entry.id]
        tooltip:AddLine(L("On your wishlist") .. (wish and wish.goal and (" · " .. L("goal")) or ""), .88, .69, .31)
    end
    tooltip:Show()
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

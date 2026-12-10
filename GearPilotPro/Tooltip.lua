-- Compare the item against the same equipped gear under each available profile.
local _, GP = ...
local P, L = GP.Planner, GP.L
local neutral, better, worse = {.66,.71,.77}, {.40,.90,.63}, {1,.48,.43}
local title, accent, textColor = {1,.79,.43}, {.49,.85,.82}, {.93,.94,.96}

local function decimal(text)
    if GetLocale and GetLocale()=="deDE" then return (text:gsub("%.",",")) end
    return text
end

local function format(result)
    if result.worn then return L("worn"), neutral end
    if result.fitIssue then return L("Not recommended"), neutral end
    local gain=result.gain
    if math.abs(gain)<.00001 then return L("about equal"), neutral end
    local color=gain>0 and better or worse
    if result.percent then
        local value=math.abs(result.percent)>=.05 and ("%+.1f %%"):format(result.percent)
            or L(gain>0 and "< +0.1 %" or "> -0.1 %")
        return decimal(value),color
    end
    if not result.current and not result.other then
        return decimal(L("%+.1f points"):format(gain)),color,L("free slot")
    end
    return decimal(L("%+.1f points"):format(gain)),color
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
                local sims=row.profile.scoring=="wowsims"
                if row.primary then suffix=L("Active profile")
                elseif row.secondary then suffix=L("Secondary build")
                elseif sims then suffix="WoWSims"
                elseif row.saved then suffix=L("Saved talents")
                else suffix=L("Base estimate") end
                if row.primary and sims then suffix=suffix.." · WoWSims"
                elseif row.primary and row.profile.talentsKnown==false then suffix=suffix.." · "..L("Base estimate") end
                -- With WoWSims scoring a tree without a preset says that it keeps GearPilot's weights.
                if not sims and GP.Profiles.Scoring()=="wowsims" then suffix=suffix.." · GearPilot" end
                local text,color,detail=format(evaluation)
                rows[#rows+1]={label=L(row.profile.bisSpec or row.profile.name),status=detail and suffix.." · "..detail or suffix,
                    text=text,color=color,primary=row.primary,
                    reason=evaluation.fitIssue and L(evaluation.fitIssue)
                        or GP.settings.tooltipReasons~=false and explain(item,evaluation,row.profile) or nil}
            end
        end
        local first=rows[1]
        entry = { left = "GearPilot", rows=rows,
            text=first.text,r=first.color[1],g=first.color[2],b=first.color[3],
            requiredLevel = item.minLevel and item.minLevel > player.level and item.minLevel or nil,
            note = not result.worn and GP.Skills.Note(item) or nil }
    end
    entry.id = item.id
    entry.ranks = ranks
    lines[link] = entry
    return entry
end

local function line(tooltip, text, color)
    tooltip:AddLine(text, color[1], color[2], color[3], true)
end

local function pair(tooltip, left, right, color, valueColor)
    -- Let the native tooltip align the columns with the item and vendor lines above.
    tooltip:AddDoubleLine(left, right, color[1], color[2], color[3], valueColor[1], valueColor[2], valueColor[3])
end

local function secondary(text)
    return "  |cffa8b2bf· " .. text .. "|r"
end

local function showRanks(tooltip, rows, header, includeClass, color)
    if #rows == 0 then return end
    tooltip:AddLine(" ")
    pair(tooltip, L(header), L("Level %d"):format(60), color, neutral)
    for _, row in ipairs(rows) do
        local label, slot = GP.BiS.Label(row, includeClass)
        local left = label .. secondary(slot)
        local function rank(place, phase)
            if place > 0 then
                local right = "|cffa8b2bf" .. L(phase) .. "|r  " .. L("Rank %d"):format(place)
                pair(tooltip, left, right, textColor, place == 1 and title or accent)
            end
        end
        rank(row.pre, "Pre-Raid")
        rank(row.raid, "Raid preview")
    end
end

local lastLink = {}
local function clearAnnotation(tooltip) lastLink[tooltip] = nil end

local function annotate(tooltip, link)
    if not (GP.settings and GP.settings.tooltip ~= false and link) or lastLink[tooltip] == link then return end
    local entry = GP.TooltipLine(link)
    if not entry or entry.none then return end
    local ranks = entry.ranks
    if entry.rows then
        tooltip:AddLine(" ")
        if entry.requiredLevel then
            pair(tooltip, entry.left .. " · " .. L("Equipment comparison"), L("From level %d"):format(entry.requiredLevel), title, title)
        else
            pair(tooltip, entry.left, L("Equipment comparison"), title, neutral)
        end
        for _, row in ipairs(entry.rows) do
            pair(tooltip, row.label .. secondary(row.status), row.text, row.primary and title or textColor, row.color)
            if row.reason then line(tooltip, "  " .. row.reason, neutral) end
        end
    elseif entry.left then
        tooltip:AddLine(" ")
        pair(tooltip, entry.left, entry.text, title, neutral)
    end
    if entry.note then line(tooltip, entry.note, neutral) end
    if GP.Wish and GP.Wish.Has(link) then
        local wish = GP.Wish.List()[entry.id]
        line(tooltip, L("On your wishlist") .. (wish and wish.goal and (" · " .. L("goal")) or ""), title)
    end
    if ranks then
        local best = false
        for _, row in ipairs(ranks.own) do best = best or row.pre == 1 or row.raid == 1 end
        showRanks(tooltip, ranks.own, best and "My BiS" or "BiS for my spec", false, title)
        showRanks(tooltip, ranks.alternate, "BiS for other specs", false, accent)
        if GP.settings.tooltipBiSOtherClasses~=false then
            showRanks(tooltip, ranks.others, "BiS for other classes", true, accent)
        end
    end
    lastLink[tooltip] = link
    tooltip:Show()
end

if GameTooltip and GameTooltip.HookScript then GameTooltip:HookScript("OnTooltipCleared", clearAnnotation) end
if ItemRefTooltip and ItemRefTooltip.HookScript then ItemRefTooltip:HookScript("OnTooltipCleared", clearAnnotation) end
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

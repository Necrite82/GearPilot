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
    if result.unrated then return L("no score"), neutral end
    if result.fitIssue then return L("Not recommended"), neutral end
    local gain=result.gain
    if math.abs(gain)<.00001 then return "±0", neutral end
    local color=gain>0 and better or worse
    -- rounded so the column stays calm: whole numbers from 10 on, one decimal below, ±0 for next to nothing
    local function rounded(value, pattern)
        if math.abs(value)<.05 then return "±0" end
        if math.abs(value)>=10 then return pattern:gsub("%%%+%.1f","%%+d"):format(value>0 and math.floor(value+.5) or math.ceil(value-.5)) end
        return decimal(pattern:format(value))
    end
    if result.percent then
        local text=rounded(result.percent,"%+.1f %%")
        return text, text=="±0" and neutral or color
    end
    if not result.current and not result.other then
        return rounded(gain,L("%+.1f points")),color,L("free slot")
    end
    return rounded(gain,L("%+.1f points")),color
end

-- "Ring 1 (Seal of the Dawn)"
local muted = "|cffa8b5c4"
local function withName(label, item)
    return item and item.name and (label .. " " .. muted .. "(" .. item.name .. ")|r") or label
end

-- "12 % better than Ring 1 (Seal of the Dawn)" for one row of Planner.CompareSlots
local function sentence(row)
    local label = L(P.slotNames[row.slot])
    if row.effect then return L("%s: the effect of %s cannot be scored"):format(label, row.effect.name or "?"), neutral end
    local result = row.result
    if row.kind == "slot" and not row.current then
        local text, color = format(result)
        return L("%s is free: %s"):format(label, text), color
    end
    local target
    if row.kind == "slot" then target = withName(label, row.current)
    elseif row.kind == "both" then
        target = row.other.classID == 2 and L("both weapons together") or L("main and off hand together")
    else target = withName(L("your two-hand weapon"), row.current) end
    local value = math.abs(result.percent or result.gain)
    local text, color
    if value < .05 then text, color = L("about as good as %s"):format(target), neutral
    else
        local amount = value >= 10 and ("%d"):format(math.floor(value + .5)) or decimal(("%.1f"):format(value))
        amount = result.percent and amount .. " %" or L("%s points"):format(amount)
        text = (result.gain > 0 and L("%s better than %s") or L("%s worse than %s")):format(amount, target)
        color = result.gain > 0 and better or worse
    end
    if row.kind == "set" then text = L("With %s from your bags: %s"):format(result.partner.name or "?", text)
    elseif row.kind == "alone" then text = L("Without an off hand: %s"):format(text) end
    return text, color
end

local function explain(item,result,profile)
    if result.worn or result.unrated then return nil end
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
local lines, bagWeapons = {}, nil
function GP.TooltipChanged() lines, bagWeapons = {}, nil end

-- weapons, shields and held items in the bags: partners for a one-hand weapon while you wear a two-hand weapon
local function partners(item, equipped)
    local slot = P.targetSlots[item.equip or ""]
    if not slot or slot[1] ~= 16 and slot[1] ~= 17 or item.equip == "INVTYPE_2HWEAPON" then return nil end
    if not (equipped[16] and equipped[16].equip == "INVTYPE_2HWEAPON" and C_Container) then return nil end
    if not bagWeapons then
        local list, loading = GP.ReadCandidates("Bags")
        local found = { loading = loading }
        for _, entry in ipairs(list) do
            local place = P.targetSlots[entry.item.equip or ""]
            if place and (place[1] == 16 or place[1] == 17) then
                local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(entry.item.link) or 1
                found[#found + 1] = { item = entry.item, count = count }
            end
        end
        if loading then return found end
        bagWeapons = found
    end
    return bagWeapons
end

function GP.TooltipLine(link)
    local cached = lines[link]
    if cached then return cached end
    local item = GP.ItemData(link)
    if not item or not item.name then return nil end
    local player = GP.Player()
    local profile = GP.ActiveProfile()
    local equipped=GP.ReadGear()
    local bags = partners(item, equipped)
    local result, slots = P.CompareSlots(item, equipped, profile, player.class, player.level, bags)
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
        entry = { left = "GearPilot", text = GP.Sim.NeedText(item.id) or L("not usable for your class"), r = .62, g = .64, b = .68 }
    else
        local candidates={{profile=profile,result=result,primary=true}}
        if GP.settings.tooltipSpecs~=false then
            for _, row in ipairs(GP.Profiles.ForPlayer(player)) do
                if row.profile.key~=profile.key then candidates[#candidates+1]=row end
            end
        end
        local rows={}
        for _, row in ipairs(candidates) do
            local evaluation=row.result or P.CompareSlots(item,equipped,row.profile,player.class,player.level,bags)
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
                    text=text,color=color,primary=row.primary,gain=evaluation.gain,worn=evaluation.worn,open=evaluation.open,
                    reason=evaluation.fitIssue and L(evaluation.fitIssue)
                        or GP.settings.tooltipReasons~=false and explain(item,evaluation,row.profile) or nil}
            end
        end
        local first=rows[1]
        local compared
        for _, row in ipairs(slots or {}) do
            local text, color = sentence(row)
            compared = compared or {}
            compared[#compared + 1] = { text = text, color = color }
        end
        entry = { left = "GearPilot", rows=rows, slots=compared,
            text=first.text,r=first.color[1],g=first.color[2],b=first.color[3],
            requiredLevel = item.minLevel and item.minLevel > player.level and item.minLevel or nil,
            note = not result.worn and GP.Skills.Note(item) or nil }
    end
    entry.id = item.id
    entry.ranks = ranks
    -- worn gear the game has not answered for yet would leave a wrong comparison behind
    for _, worn in pairs(equipped) do
        if worn.loading then return entry end
    end
    if bags and bags.loading then return entry end
    lines[link] = entry
    return entry
end

local bisColor = {1, .5, 0}

local function hex(color)
    local function byte(value) return math.floor(value * 255 + .5) end
    return ("|cff%02x%02x%02x"):format(byte(color[1]), byte(color[2]), byte(color[3]))
end

local function line(tooltip, text, color)
    tooltip:AddLine(text, color[1], color[2], color[3], true)
end

local function pair(tooltip, left, right, color, valueColor)
    -- Let the native tooltip align the columns with the item and vendor lines above.
    tooltip:AddDoubleLine(left, right, color[1], color[2], color[3], valueColor[1], valueColor[2], valueColor[3])
end

-- The BiS line is set in a larger font; tooltips reuse their font strings, so the old
-- font goes back when the tooltip is cleared.
local enlarged = {}
local function bigLine(tooltip, text, color)
    tooltip:AddLine(text, color[1], color[2], color[3])
    local name = tooltip.GetName and tooltip:GetName()
    local count = tooltip.NumLines and tooltip:NumLines()
    local label = name and count and _G[name .. "TextLeft" .. count]
    if label and label.GetFontObject and GameFontNormalLarge then
        enlarged[#enlarged + 1] = { tooltip = tooltip, label = label, font = label:GetFontObject() }
        label:SetFontObject(GameFontNormalLarge)
    end
end

local function restoreFonts(tooltip)
    for i = #enlarged, 1, -1 do
        local row = enlarged[i]
        if row.tooltip == tooltip then
            if row.font then row.label:SetFontObject(row.font) end
            table.remove(enlarged, i)
        end
    end
end

-- "Pre-Raid 1 · Raid 2" for one rank row
local function rankText(row)
    local parts = {}
    if row.pre > 0 then parts[#parts + 1] = L("Pre-Raid") .. " " .. row.pre end
    if row.raid > 0 then parts[#parts + 1] = L("Raid") .. " " .. row.raid end
    return table.concat(parts, " · ")
end

local function bestRank(rows)
    local best
    for _, row in ipairs(rows or {}) do
        for _, place in ipairs({ row.pre, row.raid }) do
            if place > 0 and (not best or place < best) then best = place end
        end
    end
    return best
end

-- several rows in one line, the first "limit" named and the rest counted
local function joined(rows, text, limit)
    local parts = {}
    for i, row in ipairs(rows) do
        if i > limit then
            parts[#parts + 1] = L("+%d more"):format(#rows - limit)
            break
        end
        parts[#parts + 1] = text(row)
    end
    return table.concat(parts, " · ")
end

-- Shape of the block: a large BiS line when the item is BiS for your tree, the
-- comparison for your active profile (rings, trinkets and weapons against each item you wear) with its reason, then one line each for the
-- other trees, your other BiS ranks and the other classes.
local lastLink = {}
local function clearAnnotation(tooltip)
    lastLink[tooltip] = nil
    restoreFonts(tooltip)
end

local function annotate(tooltip, link)
    if not (GP.settings and GP.settings.tooltip ~= false and link) or lastLink[tooltip] == link then return end
    local entry = GP.TooltipLine(link)
    if not entry or entry.none then return end
    local ranks = entry.ranks
    local ownBest = ranks and bestRank(ranks.own)
    tooltip:AddLine(" ")
    if ownBest == 1 then
        local row = ranks.own[1]
        bigLine(tooltip, "|TInterface\\Common\\FavoritesIcon:16:16:0:0|t " .. L("BiS for %s"):format(row.spec)
            .. "  " .. rankText(row), bisColor)
    end
    local muted = hex(neutral)
    if entry.rows then
        -- verdict for the active profile on top, then one line per talent tree, the reason below
        local first = entry.rows[1]
        local left = "GearPilot"
        if entry.requiredLevel then left = left .. "  " .. hex(title) .. L("From level %d"):format(entry.requiredLevel) .. "|r" end
        local arrow = (first.gain or 0) > 0 and not first.worn and "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:2|t "
            or (first.gain or 0) < 0 and not first.worn and "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-2|t " or ""
        pair(tooltip, left, arrow .. first.text, title, first.color)
        for _, row in ipairs(entry.slots or {}) do line(tooltip, "  " .. row.text, row.color) end
        local trees, seen = {}, {}
        for _, row in ipairs(entry.rows) do
            if not seen[row.label] then
                seen[row.label] = true
                trees[#trees + 1] = row
            end
        end
        if #trees > 1 and not (first.open and not first.gain) then
            for _, row in ipairs(trees) do
                local label = "  " .. row.label .. (row.primary and ("  " .. muted .. L("active") .. "|r") or "")
                pair(tooltip, label, row.text, row.primary and title or textColor, row.color)
            end
        end
        if first.reason then line(tooltip, "  " .. first.reason, neutral) end
    elseif entry.left then
        pair(tooltip, entry.left, entry.text, title, neutral)
    end
    if ranks then
        if ownBest and ownBest > 1 then
            line(tooltip, muted .. L("BiS rank") .. ":|r " .. joined(ranks.own, function(row)
                return row.spec .. " " .. hex(accent) .. rankText(row) .. "|r" end, 2), textColor)
        end
        if #ranks.alternate > 0 then
            line(tooltip, muted .. L("BiS in other trees") .. ":|r " .. joined(ranks.alternate, function(row)
                return row.spec .. " " .. hex(accent) .. rankText(row) .. "|r" end, 3), textColor)
        end
        if GP.settings.tooltipBiSOtherClasses ~= false and #ranks.others > 0 then
            line(tooltip, muted .. L("Also BiS for") .. ":|r " .. joined(ranks.others, function(row)
                local label = GP.BiS.Label(row, true)
                return label .. " " .. hex(accent) .. rankText(row) .. "|r" end, 3), textColor)
        end
    end
    if entry.note then line(tooltip, entry.note, neutral) end
    if GP.Wish and GP.Wish.Has(link) then
        local wish = GP.Wish.List()[entry.id]
        line(tooltip, L("On your wishlist") .. (wish and wish.goal and (" · " .. L("goal")) or ""), title)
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

local _, GP = ...
local P, L = GP.Planner, GP.L
local Bis = {}
GP.BisPlans = Bis

local views, cache = {}, {}

function Bis.Group()
    return GP.settings.bisGroup or GP.Profiles.ActiveGroup()
end

function Bis.Plan(group)
    local s=GP.settings
    s.bisPlans=type(s.bisPlans)=="table" and s.bisPlans or {}
    local plan=s.bisPlans[group]
    if type(plan)~="table" then
        plan={phase=s.bisTarget or "now"}
        s.bisPlans[group]=plan
    end
    if plan.phase~="raid" and plan.phase~="preraid" then plan.phase="now" end
    plan.goals=type(plan.goals)=="table" and plan.goals or {}
    return plan
end

function Bis.View(group)
    views[group]=views[group] or {open={},sourceOrder={}}
    return views[group]
end

function Bis.SetAll(group,open)
    local slots=Bis.View(group).open
    for _,spec in ipairs(P.slots) do slots[spec[1]]=open or nil end
end

-- Save the actual outfit for the active group, including an empty slot. The other group
-- is compared with its last outfit even when the player is currently wearing different gear.
function Bis.Capture()
    if not (GP.settings and GetInventoryItemLink) then return end
    local group=GP.Profiles.ActiveGroup()
    local plan=Bis.Plan(group)
    local gear={}
    for _,spec in ipairs(P.slots) do
        local ref=GP.ItemLinks.Reference(GetInventoryItemLink("player",spec[1]))
        if not ref and GetInventoryItemID then ref=GP.ItemLinks.Reference(GetInventoryItemID("player",spec[1])) end
        if ref then gear[spec[1]]=ref end
    end
    plan.gear=gear
end

function Bis.Outfit(group, equipped)
    if group==GP.Profiles.ActiveGroup() then return equipped,"active" end
    local plan=Bis.Plan(group)
    if type(plan.gear)~="table" then return {},"unseen" end
    local gear={}
    for slot,ref in pairs(plan.gear) do gear[slot]=GP.ItemData(ref) end
    return gear,"saved"
end

function Bis.ClearCache() cache={} end

function Bis.Rankings(group,profile,player,high)
    if not profile then return {},{},false end
    local db=GP.Sources.Database()
    if not db then return {},{},false end
    local target=Bis.Plan(group).phase or "now"
    if target~="now" then profile=profile.at60 or profile end -- the plan for level 60 counts as at 60
    local maxLevel=target=="now" and high or 60
    local minLevel=target=="now" and math.max(1,player.level-10) or 45
    local rows=GP.Sources.Rows(player.class,player.faction,GP.settings.minChance,player.raceBit)
    local cp=GP.CraftPilot()
    local catalog=cp and cp.CatalogData
    local key=table.concat({target,P.Signature(profile),player.level,maxLevel,GP.Sim and GP.Sim.ProfessionKey() or "",
        GP.Sim and GP.Sim.Goal(player.class,profile.bisSpec) or "",GP.Sim and tostring(GP.Sim.Pvp()) or ""},":")
    local found=cache[group]
    if found and not found.loading and found.key==key and found.rows==rows and found.catalog==catalog then
        return found.ranks,found.items,false
    end
    local pool,byID,loading={},{},false
    local professions=GP.Sim and GP.Sim.Professions()
    local function add(row)
        local id=row.itemID
        local info=db.item and db.item[id]
        if not info or (target~="raid" and (row.raid or row.raidQuest))
            or (row.raid and not GP.ForeverRaid(row.name)) or (row.raidQuest and not GP.ForeverRaid(row.dungeonQuest)) then return end
        if row.gone or GP.Sim and not GP.Sim.Allowed(id,professions) then return end
        -- Most quest rewards name no required level, some just 1: then the quest or the item level tells how far up
        -- the item belongs.
        local required=info[3] or 0
        local belongs=math.max(required,row.source=="Quests" and row.level or math.min(60,(info[4] or 0)-5))
        if belongs<minLevel or required>maxLevel then return end
        -- A reward you can no longer get is no target, unless you have it already.
        if row.source=="Quests" and (GP.Sources.QuestDone(row.sourceID) or GP.Sources.Excluded(row))
            and not (GP.Wish and GP.Wish.Owned(id)) then return end
        local previous=byID[id]
        if previous then
            if previous.entry.choiceGroup~=row.choiceGroup then previous.entry.choiceGroup=nil end
            return
        end
        local light={classID=info[5],subclassID=info[6],equip=P.inventoryTypes[info[7]]}
        if not light.equip or not P.CanUse(light,player.class,math.max(player.level,required)) then return end
        local item=GP.ItemData(id)
        if item.name and item.stats then
            local candidate={item=item,key=id,entry={source=row.source,row=row,choiceGroup=row.choiceGroup}}
            byID[id]=candidate;pool[#pool+1]=candidate
        elseif item.loading then loading=true end
    end
    for _,row in ipairs(rows or {}) do add(row) end
    if catalog then
        if GP.bisCraftCatalog~=catalog or GP.bisCraftDB~=db then
            GP.bisCraftCatalog,GP.bisCraftDB=catalog,db
            GP.craftedRows=GP.Sources.Crafted(catalog,db,player.class)
        end
        for _,row in ipairs(GP.craftedRows or {}) do add(row) end
    end
    -- level 60 with simulated fights for this tree: those ranks, with the sources found above
    local ranks,waiting
    if target~="now" and GP.Sim then ranks,waiting=GP.Sim.BisRanks(profile,player,target,byID) end
    if ranks then loading=loading or waiting
    else ranks=P.RankBiSSlots(pool,profile,player.class,player.level,maxLevel) end
    cache[group]={key=key,rows=rows,catalog=catalog,ranks=ranks,items=byID,loading=loading}
    return ranks,byID,loading
end

local function manualPick(slot,ref,known,profile)
    local item=GP.ItemData(ref)
    local entry=known[item.id]
    return {slot=slot,item=item,entry=entry and entry.entry,score=profile and P.SlotScore(item,profile,slot),manual=true}
end

function Bis.SetTarget(group,slot,ref,player,known)
    if not P.slotNames[slot] then return false,"This item does not fit the slot for your class." end
    local goals=Bis.Plan(group).goals
    if ref==nil then goals[slot]=nil;return true end
    if type(ref)=="string" then
        ref=ref:match("^%s*(.-)%s*$")
        ref=tonumber(ref:match("^(%d+)$")) or GP.ItemLinks.Reference(ref)
    end
    if not ref or (type(ref)=="number" and (ref<=0 or ref>2147483647 or ref%1~=0)) then
        return false,"Enter an item link or item ID."
    end
    known=known or {}
    local choice=manualPick(slot,ref,known)
    if not choice.item.name then
        return false,choice.item.loading and "Loading item data …" or "Item not found."
    end
    if not P.CanTargetSlot(choice.item,slot,player.class,player.level) then
        return false,"This item does not fit the slot for your class."
    end
    for otherSlot,otherRef in pairs(goals) do
        if slot~=otherSlot then
            local other=manualPick(otherSlot,otherRef,known)
            if not P.BisCompatible(choice,other) then
                return false,"Conflicts with the target for %s.",L(P.slotNames[otherSlot])
            end
        end
    end
    goals[slot]=GP.ItemLinks.Reference(choice.item) or choice.item.id
    return true
end

-- worn: your gear, so that a ring or trinket you already have keeps the slot it sits in.
function Bis.Targets(group,ranks,known,profile,worn)
    local targets={}
    for slot,ref in pairs(Bis.Plan(group).goals) do
        if P.slotNames[slot] then targets[slot]=manualPick(slot,ref,known,profile) end
    end
    local function fits(candidate,slot)
        for otherSlot,other in pairs(targets) do
            if not P.BisCompatible(candidate,other) or ((slot==11 or slot==12 or slot==13 or slot==14)
                and math.floor((slot-11)/2)==math.floor((otherSlot-11)/2) and candidate.item.id==other.item.id) then return false end
        end
        return true
    end
    local adjacent={[11]=12,[12]=11,[13]=14,[14]=13,[16]=17,[17]=16}
    for _,spec in ipairs(P.slots) do
        local slot=spec[1]
        if not targets[slot] then
            local ranked=ranks[slot] or {}
            local neighbor=targets[adjacent[slot]]
            local first=ranked[1]
            local changed=(neighbor and neighbor.manual) or (first and not fits(first,slot))
            for _,candidate in ipairs(changed and ranked.options or ranked) do
                if fits(candidate,slot) then targets[slot]=candidate;break end
            end
        end
    end
    for _,left in ipairs({11,13}) do
        local right=left+1
        local a,b=targets[left],targets[right]
        if worn and a and b and not a.manual and not b.manual then
            local first,second=worn[left] and worn[left].id,worn[right] and worn[right].id
            local kept=(a.item.id==first and 1 or 0)+(b.item.id==second and 1 or 0)
            local swapped=(b.item.id==first and 1 or 0)+(a.item.id==second and 1 or 0)
            if swapped>kept then targets[left],targets[right]=b,a end
        end
    end
    return targets
end

function Bis.Status(target,worn,ranks,slot)
    if target and worn and worn.id and target.item.id==worn.id then
        -- the two best rings and trinkets count in either slot
        local pair=(slot==11 or slot==13) and slot+1 or (slot==12 or slot==14) and slot-1 or slot
        for _,place in ipairs({slot,pair}) do
            local best=ranks[place] and ranks[place][1]
            if best and best.item.id==worn.id then return "BIS equipped" end
        end
        return "Target equipped"
    end
    if target and target.manual then return "Own target" end
end

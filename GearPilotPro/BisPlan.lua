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

-- "gearpilot": ForeverDB sources scored with the build's own weights, for any level range.
-- "wowsims": the packaged level-60 ranks from WoWSims Forever (reference weights per talent tree).
function Bis.Source()
    return GP.settings.bisSource=="wowsims" and "wowsims" or "gearpilot"
end

-- The index keeps rings, trinkets and two-hand weapons in one category each.
local indexSlots={[11]={11,12},[13]={13,14},[19]={16}}

local function sourceEntries(player)
    local rows=GP.Sources.Database() and GP.Sources.Rows(player.class,player.faction,GP.settings.minChance,player.raceBit)
    local found=cache.entries
    if found and found.rows==rows then return found.byID end
    local byID={}
    for _,row in ipairs(rows or {}) do
        local id=row.itemID
        if id and not byID[id] then byID[id]={source=row.source,row=row,choiceGroup=row.choiceGroup} end
    end
    cache.entries={rows=rows,byID=byID}
    return byID
end

local function wowsimsRanks(group,profile,player)
    local data=GP.BiSData
    local faction=data and data[player.faction]
    local index
    for i,row in ipairs(data and data.profiles or {}) do
        if row[1]==player.class and row[2]==profile.bisSpec then index=i;break end
    end
    if not (faction and index) then return {},{},false end
    local raid=Bis.Plan(group).phase=="raid"
    local key=table.concat({"wowsims",data.revision,index,tostring(raid),P.Signature(profile)},":")
    local found=cache[group]
    if found and not found.loading and found.key==key then return found.ranks,found.items,false end
    local entries=sourceEntries(player)
    local pre,withRaid,byID,loading={},{},{},false
    for id,rows in pairs(faction) do
        for _,row in ipairs(rows) do
            if row[1]==index then
                local item=GP.ItemData(id)
                if item.name and item.stats then
                    byID[id]=byID[id] or {item=item,key=id,entry=entries[id]}
                    for column,into in pairs({[3]=pre,[4]=withRaid}) do
                        local place=row[column]
                        if place>0 then
                            for _,slot in ipairs(indexSlots[row[2]] or {row[2]}) do
                                local score=P.SlotScore(item,profile,slot) or 0
                                into[slot]=into[slot] or {}
                                table.insert(into[slot],{slot=slot,item=item,entry=byID[id].entry,score=score,value=score,place=place})
                            end
                        end
                    end
                elseif item.loading then loading=true end
            end
        end
    end
    -- Raid ranks only exist where raid loot changes the top three: other slots keep their Pre-Raid ranks.
    local ranks={}
    for _,spec in ipairs(P.slots) do
        local slot=spec[1]
        local list=raid and withRaid[slot] or pre[slot]
        if list then
            table.sort(list,function(a,b)
                if a.place~=b.place then return a.place<b.place end
                if a.score~=b.score then return a.score>b.score end
                return a.item.id<b.item.id
            end)
            for n,row in ipairs(list) do row.rank=n end
            ranks[slot]=list
        end
    end
    cache[group]={key=key,ranks=ranks,items=byID,loading=loading}
    return ranks,byID,loading
end

function Bis.Rankings(group,profile,player,high)
    if not profile then return {},{},false end
    if Bis.Source()=="wowsims" then return wowsimsRanks(group,profile,player) end
    local db=GP.Sources.Database()
    if not db then return {},{},false end
    local target=Bis.Plan(group).phase or "now"
    local maxLevel=target=="now" and high or 60
    local minLevel=target=="now" and math.max(1,player.level-10) or 45
    local rows=GP.Sources.Rows(player.class,player.faction,GP.settings.minChance,player.raceBit)
    local cp=GP.CraftPilot()
    local catalog=cp and cp.CatalogData
    local key=table.concat({target,P.Signature(profile),player.level,maxLevel},":")
    local found=cache[group]
    if found and not found.loading and found.key==key and found.rows==rows and found.catalog==catalog then
        return found.ranks,found.items,false
    end
    local pool,byID,loading={},{},false
    local function add(row)
        local id=row.itemID
        local info=db.item and db.item[id]
        if not info or (target~="raid" and (row.raid or row.raidQuest))
            or (row.raid and not GP.ForeverRaid(row.name)) or (row.raidQuest and not GP.ForeverRaid(row.dungeonQuest)) then return end
        local required=info[3] or 0
        if required<minLevel or required>maxLevel then return end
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
    local ranks=P.RankBiSSlots(pool,profile,player.class,player.level,maxLevel)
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

function Bis.Targets(group,ranks,known,profile)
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
    return targets
end

function Bis.Status(target,worn,ranks,slot)
    local best=ranks[slot] and ranks[slot][1]
    if target and worn and worn.id and target.item.id==worn.id then
        if best and best.item.id==worn.id then return "BIS equipped" end
        return "Target equipped"
    end
    if target and target.manual then return "Own target" end
end

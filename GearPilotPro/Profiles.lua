local _, GP = ...
local P = GP.Planner
local Profiles = {}
GP.Profiles = Profiles

-- Role-based starting points per talent tree. Overrides are relative score weights.
-- Saved builds use committed talents from their own config. Other trees use these defaults.
local trees = {
    WARRIOR = { {"Arms","melee-str",{DPS=8}}, {"Fury","melee-str",{HIT=12,DPS=6.3}}, {"Protection","tank"} },
    PALADIN = { {"Holy","healer",{INT=.65}}, {"Protection","tank",{SP=.65,BLOCKVAL=.6}}, {"Retribution","melee-str",{SP=.45,INT=.25}} },
    HUNTER = { {"Beast Mastery","ranged",{AP=.55,RAP=.55,RDPS=4.5}}, {"Marksmanship","ranged",{RDPS=5,CRIT=11}},
        {"Survival","melee-agi",{AGI=1.15,DPS=6.5,RAP=.4,RDPS=2,INT=.3,MP5=.35}} },
    ROGUE = { {"Assassination","melee-agi",{HIT=12,DPS=4.5}}, {"Combat","melee-agi",{DPS=5.5,HIT=11}},
        {"Subtlety","melee-agi",{AGI=1.15,CRIT=11}} },
    PRIEST = { {"Discipline","healer",{INT=.65,MP5=1.6}}, {"Holy","healer",{HEAL=1.15,SPI=.5}},
        {"Shadow","caster",{SCHOOL=0,SCHOOL_SHADOW=1}} },
    SHAMAN = { {"Elemental","caster",{SCHOOL=0,SCHOOL_NATURE=1}}, {"Enhancement","melee-str",{SP=.55,INT=.5,HIT=11}},
        {"Restoration","healer",{MP5=1.8}} },
    MAGE = { {"Arcane","caster",{SCHOOL=0,SCHOOL_ARCANE=1,INT=.55}}, {"Fire","caster",{SCHOOL=0,SCHOOL_FIRE=1,CRIT=9}},
        {"Frost","caster",{SCHOOL=0,SCHOOL_FROST=1}} },
    WARLOCK = { {"Affliction","caster",{SCHOOL=0,SCHOOL_SHADOW=1,CRIT=5}}, {"Demonology","caster",{STA=.4}},
        {"Destruction","caster",{SCHOOL=0,SCHOOL_FIRE=.9,SCHOOL_SHADOW=.9,CRIT=9}} },
    DRUID = { {"Balance","caster",{SCHOOL=0,SCHOOL_ARCANE=.9,SCHOOL_NATURE=.9}}, {"Feral Combat","melee-agi",{DPS=1}},
        {"Restoration","healer",{SPI=.55}} },
}
-- Bears turn attack power into threat. Feral attack power on druid weapons counts as attack power.
local guardian = {"Guardian","tank",{DPS=0,STA=1.2,AP=.3}}
local statWords = {
    ["strength"]="STR", ["stärke"]="STR", ["agility"]="AGI", ["beweglichkeit"]="AGI",
    ["stamina"]="STA", ["ausdauer"]="STA", ["intellect"]="INT", ["intelligenz"]="INT",
    ["spirit"]="SPI", ["willenskraft"]="SPI", ["armor"]="ARMOR", ["rüstung"]="ARMOR",
    ["attack power"]="AP", ["angriffskraft"]="AP", ["ranged attack power"]="RAP", ["distanzangriffskraft"]="RAP",
    ["spell power"]="SP", ["zaubermacht"]="SP", ["healing power"]="HEAL", ["heilungsmacht"]="HEAL",
}

local function safe(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g = pcall(fn, ...)
    if ok then return safe(a), safe(b), safe(c), safe(d), safe(e), safe(f), safe(g) end
end

-- Only recognize unconditional attribute changes and explicit conversions.
-- Conditional procs, single-ability bonuses, flat stats and buffs remain outside this model.
function Profiles.TalentEffect(description)
    if type(description) ~= "string" then return end
    local text=GP.Stats.Lower(description):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):match("^%s*(.-)%s*$")
    local stat, value, from=text:match("^increases your (.-) by ([%d.,]+)%% of your (.-)%.?$")
    if not stat then stat,value,from=text:match("^erhöht eure[nsm]? (.-) um ([%d.,]+)%% eurer (.-)%.?$") end
    if not stat then stat,value=text:match("^increases your (.-) by ([%d.,]+)%%%.?$") end
    if not stat then stat,value=text:match("^erhöht eure[nsm]? (.-) um ([%d.,]+)%%%.?$") end
    if not stat then return end
    local key=statWords[stat:gsub("^total ",""):gsub("^gesamte[nms]? ","")]
    local amount=tonumber((value:gsub(",",".")))
    local source=from and statWords[from:gsub("^total ",""):gsub("^gesamte[nms]? ","")]
    if key and amount and amount>0 and (not from or (source and source~=key)) then
        return key,amount/100,source
    end
end

-- Forever gives every class one single "specialization", so the game's own answer is always 1. The three trees are
-- the columns of one talent tree, left to right in the familiar order: two wide gaps part them. The tree with the
-- most points is yours. Druids in the feral tree count as tank when they took the bear talents.
local BEAR={[16929]=true,[16947]=true,[417051]=true} -- Thick Hide, Feral Instinct, Natural Reaction
local CAT={[16966]=true,[16958]=true,[16998]=true} -- Shredding Attacks, Blood Frenzy, Savage Fury
function Profiles.Tree(configID, class)
    local api=C_Traits
    if not (api and type(configID)=="number") then return nil end
    local config=call(api.GetConfigInfo,configID)
    local nodes, columns, seen={},{},{}
    for _, treeID in ipairs(config and config.treeIDs or {}) do
        for _, nodeID in ipairs(call(api.GetTreeNodes,treeID) or {}) do
            local node=call(api.GetNodeInfo,configID,nodeID)
            local x=node and safe(node.posX)
            if type(x)=="number" and safe(node.isVisible)~=false then
                nodes[#nodes+1]={x=x,node=node}
                if not seen[x] then seen[x]=true;columns[#columns+1]=x end
            end
        end
    end
    if #columns<3 then return nil end
    table.sort(columns)
    local gaps={}
    for i=2,#columns do gaps[#gaps+1]={wide=columns[i]-columns[i-1],at=(columns[i]+columns[i-1])/2} end
    table.sort(gaps,function(a,b) if a.wide~=b.wide then return a.wide>b.wide end return a.at<b.at end)
    local first, second=math.min(gaps[1].at,gaps[2].at),math.max(gaps[1].at,gaps[2].at)
    local points, bear, cat={0,0,0},0,0
    for _, entry in ipairs(nodes) do
        local rank=safe(entry.node.ranksPurchased) or safe(entry.node.activeRank)
        if type(rank)=="number" and rank>0 then
            local tree=entry.x<first and 1 or entry.x<second and 2 or 3
            points[tree]=points[tree]+rank
            if class=="DRUID" and tree==2 then
                local committed=entry.node.entryIDsWithCommittedRanks
                local entryID=safe(committed and committed[1] or entry.node.activeEntry and entry.node.activeEntry.entryID)
                local info=entryID and call(api.GetEntryInfo,configID,entryID)
                local definition=info and call(api.GetDefinitionInfo,info.definitionID)
                local spell=definition and safe(definition.spellID)
                if BEAR[spell] then bear=bear+rank elseif CAT[spell] then cat=cat+rank end
            end
        end
    end
    local best, most=nil,0
    for tree=1,3 do if points[tree]>most then best,most=tree,points[tree] end end
    return best,best==2 and bear>cat and bear>=3 and "TANK" or nil,points
end
-- Clients with real specializations have three or four of them per class.
function Profiles.RealSpecializations(classID)
    local api=C_SpecializationInfo
    local count=api and type(classID)=="number" and call(api.GetNumSpecializationsForClassID,classID)
    return type(count)~="number" or count>=3
end

local function readTalents(configID)
    local api=C_Traits
    if not (api and type(configID)=="number") then return nil end
    local config=call(api.GetConfigInfo,configID)
    if not (config and config.treeIDs and #config.treeIDs>0) then return nil end
    local learned, seen={},{}
    for _, treeID in ipairs(config.treeIDs) do
        local nodes=call(api.GetTreeNodes,treeID)
        if not nodes then return nil end
        for _, nodeID in ipairs(nodes) do
            local node=call(api.GetNodeInfo,configID,nodeID)
            local rank=node and safe(node.activeRank)
            local committed=node and node.entryIDsWithCommittedRanks
            local entryID=safe(committed and committed[1] or node and node.activeEntry and node.activeEntry.entryID)
            if entryID and type(rank)=="number" and rank>0 and not seen[entryID] then
                seen[entryID]=true
                local entry=call(api.GetEntryInfo,configID,entryID)
                local definition=entry and call(api.GetDefinitionInfo,entry.definitionID)
                local spell=definition and safe(definition.spellID)
                local description=call(api.GetTraitDescription,entryID,rank)
                local key, amount, source=Profiles.TalentEffect(description)
                -- Careful Aim applies to melee and ranged AP whether the trait text is available or not.
                if spell==1223984 and not key then key,amount,source="AP",math.min(rank,5)*.2,"INT" end
                if key then
                    local title=definition and safe(definition.overrideName)
                    if not title or title=="" then title=call(C_Spell and C_Spell.GetSpellName,spell) end
                    learned[#learned+1]={key=key,amount=amount,source=source,name=title}
                end
            end
        end
    end
    return learned
end

-- "gearpilot": GearPilot's role weights plus the bonuses of learned talents. "wowsims": the weights WoWSims Forever
-- measured for the tree's preset build. A tree without a WoWSims preset keeps GearPilot's weights.
function Profiles.Scoring()
    return GP.settings and GP.settings.scoring=="wowsims" and "wowsims" or "gearpilot"
end

function Profiles.SimWeights(class, spec)
    local row=GP.SimWeights and class and spec and GP.SimWeights[class..":"..spec]
    return type(row)=="table" and row or nil
end

-- Where a profile's weights come from, for the page headers and item details.
function Profiles.ScoringLabel(profile)
    local label=GP.L("GearPilot weights")
    if profile and profile.scoring=="wowsims" then label=GP.L("WoWSims weights · %s"):format(profile.preset or "")
    elseif Profiles.Scoring()=="wowsims" then label=GP.L("GearPilot weights · no WoWSims preset") end
    if profile and profile.level then label=label.." · "..GP.L("Level %d"):format(profile.level) end
    return label
end

function Profiles.Build(definition, key, name, learned, sim)
    local profile={ key=key, name=name, bisSpec=definition[1], archetype=definition[2], talentsKnown=learned~=nil }
    -- The WoWSims weights already include the talents of the preset build.
    if sim then
        for stat,weight in pairs(sim) do
            if type(weight)=="number" then profile[stat]=weight end
        end
        -- WoWSims measures melee and ranged attack power apart, attack power on items brings both.
        if sim.RAP then profile.AP=(sim.AP or 0)+sim.RAP end
        profile.scoring,profile.preset,profile.talentNames="wowsims",sim.preset,{}
        return profile
    end
    for stat,weight in pairs(P.Profile(definition[2])) do
        if type(weight)=="number" then profile[stat]=weight end
    end
    if definition[2]=="caster" then profile.HIT,profile.CRIT=8,8 end
    for stat,weight in pairs(definition[3] or {}) do profile[stat]=weight end
    local multipliers, talents = {}, {}
    for _, talent in ipairs(learned or {}) do
        if not talent.source and profile[talent.key] then
            multipliers[talent.key]=(multipliers[talent.key] or 1)*(1+talent.amount)
            talents[talent.key]=talent.name
        end
    end
    local conversion={}
    for _, talent in ipairs(learned or {}) do
        local weight=profile[talent.key]
        if talent.source and weight and weight~=0 then
            conversion[talent.source]=(conversion[talent.source] or 0)
                + talent.amount*weight*(multipliers[talent.key] or 1)
            talents[talent.source]=talent.name
        end
    end
    for stat,multiplier in pairs(multipliers) do profile[stat]=(profile[stat]+(conversion[stat] or 0))*multiplier end
    for stat,value in pairs(conversion) do
        if not multipliers[stat] then profile[stat]=(profile[stat] or 0)+value end
    end
    profile.talentNames=talents
    return profile
end

local cache
function Profiles.Clear() cache=nil end

function Profiles.ActiveGroup()
    return call(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) == 2 and 2 or 1
end

function Profiles.ForPlayer(player)
    local list=trees[player.class]
    if not list then return {} end
    local activeGroup=Profiles.ActiveGroup()
    local scoring=Profiles.Scoring()
    if cache and cache.class==player.class and cache.activeGroup==activeGroup and cache.scoring==scoring
        and cache.level==player.level then
        return cache.rows,cache.active
    end
    local api=C_SpecializationInfo or {}
    local fourDruidTrees=player.class=="DRUID" and player.classID
        and call(api.GetNumSpecializationsForClassID,player.classID)==4
    local real=Profiles.RealSpecializations(player.classID)
    local currentSpec, currentRole=GP.Specialization()
    local function specialization(group, index, role)
        if index and index>0 then return index,role end
        local most=0
        local count=fourDruidTrees and 4 or #list
        for i=1,count do
            local _, _, _, _, treeRole, _, points=call(api.GetSpecializationInfo,i,false,false,nil,nil,group)
            if type(points)=="number" and points>most then index,role,most=i,treeRole,points end
        end
        return index,role
    end
    currentSpec,currentRole=specialization(activeGroup,currentSpec,currentRole)
    local function getBuild(group, spec, role)
        if not spec or spec<1 then return nil end
        local configID=call(api.GetCombatConfigIDForSpecGroup,group)
        return { spec=spec, role=role, learned=readTalents(configID), configID=configID }
    end
    local current=getBuild(activeGroup,currentSpec,currentRole)
    local otherGroup=activeGroup==1 and 2 or 1
    local other
    if call(api.GetCombatConfigIDForSpecGroup,otherGroup) then
        local spec,role=Profiles.Tree(call(api.GetCombatConfigIDForSpecGroup,otherGroup),player.class)
        if not spec and real then spec=call(api.GetSpecialization,false,false,otherGroup) end
        if real and not role and spec and spec>0 then local _, _, _, _, value=call(api.GetSpecializationInfo,spec,false,false,nil,nil,otherGroup);role=value end
        spec,role=specialization(otherGroup,spec,role)
        other=getBuild(otherGroup,spec,role)
    end

    local function row(index, definition, build, active, keySuffix, label)
        local name
        if real then name=select(2,call(api.GetSpecializationInfo,index)) end
        if name=="" then name=nil end
        local display=label or name or definition[1]
        local sim=scoring=="wowsims" and Profiles.SimWeights(player.class,definition[1]) or nil
        local profile=Profiles.ForLevel(Profiles.Build(definition,player.class..":"..index..(keySuffix or ""),display,build and build.learned,sim),player.level)
        return { profile=profile, active=active, saved=build and build.learned~=nil }
    end
    local rows, activeRow={},nil
    local sameTree=current and other and other.learned and current.configID~=other.configID
        and current.spec==other.spec and current.role==other.role
    for i, definition in ipairs(list) do
        local isFeral=i==2 and player.class=="DRUID"
        local index=fourDruidTrees and i==3 and 4 or i
        local guardianIndex=fourDruidTrees and 3 or index
        local currentTank=isFeral and current and current.spec==guardianIndex and (fourDruidTrees or current.role=="TANK")
        local otherTank=isFeral and other and other.spec==guardianIndex and (fourDruidTrees or other.role=="TANK")
        local currentHere=current and current.spec==index
        local otherHere=other and other.spec==index
        local build=(currentHere and not currentTank and current) or (otherHere and not otherTank and other) or nil
        local regular=row(index,definition,build,currentHere and not currentTank)
        rows[#rows+1]=regular
        if regular.active then
            activeRow=regular
            if sameTree then
                local secondary=row(index,definition,other,false,":secondary")
                secondary.secondary=true
                rows[#rows+1]=secondary
            end
        end
        if isFeral then
            local tank=row(guardianIndex,guardian,(currentTank and current) or (otherTank and other) or nil,
                currentTank,":bear",not fourDruidTrees and "Feral Tank" or nil)
            rows[#rows+1]=tank
            if tank.active then
                activeRow=tank
                if sameTree then
                    local secondary=row(guardianIndex,guardian,other,false,":bear-secondary",tank.profile.name)
                    secondary.secondary=true
                    rows[#rows+1]=secondary
                end
            end
        end
    end
    -- Plans are keyed by talent group. Two builds of the same tree can have different weights.
    local groups={}
    local function planProfile(group, build)
        if not build then return end
        local index=build.spec
        local bear=player.class=="DRUID" and ((fourDruidTrees and index==3) or (index==2 and build.role=="TANK"))
        local definition=bear and guardian or list[fourDruidTrees and index==4 and 3 or index]
        if definition then
            groups[group]=row(index,definition,build,group==activeGroup,":group"..group,
                bear and not fourDruidTrees and "Feral Tank" or nil).profile
        end
    end
    planProfile(activeGroup,current)
    planProfile(otherGroup,other)
    cache={class=player.class,rows=rows,active=activeRow,groups=groups,activeGroup=activeGroup,scoring=scoring,level=player.level}
    return rows, activeRow
end

function Profiles.Groups(player)
    Profiles.ForPlayer(player)
    return cache and cache.class==player.class and cache.groups or {}
end

function Profiles.Active(player)
    local _, active = Profiles.ForPlayer(player)
    return active and active.profile
end

function Profiles.Reference(scoring)
    local classes = {}
    for class in pairs(trees) do classes[#classes + 1] = class end
    table.sort(classes)
    local rows = {}
    for _, class in ipairs(classes) do
        local function add(definition)
            local name = definition[1]
            local sim = scoring == "wowsims" and Profiles.SimWeights(class, name) or nil
            rows[#rows + 1] = { class = class, profile = Profiles.Build(definition, nil, name, nil, sim) }
        end
        for _, definition in ipairs(trees[class]) do add(definition) end
        if class == "DRUID" then add(guardian) end
    end
    return rows
end

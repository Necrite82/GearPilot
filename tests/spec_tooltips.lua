local GP=...
do
    assert(loadfile("GearPilotPro/Profiles.lua"))("GearPilotPro", GP)
    assert(loadfile("GearPilotPro/Leveling.lua"))("GearPilotPro", GP)
    local P, profiles = GP.Planner, GP.Profiles
    local key, amount, source = profiles.TalentEffect("Erhöht Eure Angriffskraft um 60% Eurer Intelligenz.")
    assert(key=="AP" and amount==.6 and source=="INT")
    key,amount=profiles.TalentEffect("Increases your total Agility by 15%.")
    assert(key=="AGI" and amount==.15)
    assert(not profiles.TalentEffect("Increases your total Agility by 15% while in Cat Form."))
    assert(not profiles.TalentEffect("Increases your chance to hit by 2%."))

    -- Forever: one "specialization" per class; the columns of the one talent tree tell the trees apart
    do
        local ranks, spells, visible={},{},true
        local xs={1020,1620,2220,2820, 5020,5620,6220,6820, 9080,9680,10280,10880}
        C_SpecializationInfo={GetNumSpecializationsForClassID=function() return 1 end,GetSpecialization=function() return 1 end,
            GetActiveSpecGroup=function() return 1 end,GetCombatConfigIDForSpecGroup=function(index) return index==1 and 7 or nil end}
        C_Traits={GetConfigInfo=function(id) return id==7 and {treeIDs={1}} or nil end,
            GetTreeNodes=function() local t={};for i=1,12 do t[i]=i end;return t end,
            GetNodeInfo=function(_,i) return {posX=xs[i],isVisible=visible,ranksPurchased=ranks[i] or 0,entryIDsWithCommittedRanks={i}} end,
            GetEntryInfo=function(_,i) return {definitionID=i} end,GetDefinitionInfo=function(i) return {spellID=spells[i]} end}
        ranks={[2]=5,[6]=8,[7]=3}
        local tree,role,points=profiles.Tree(7,"SHAMAN")
        assert(tree==2 and role==nil and points[1]==5 and points[2]==11,"Enhancement with points in Elemental is Enhancement")
        local shaman={class="SHAMAN",classID=7,level=25,faction="Horde"}
        GP.Specialization=function() return profiles.Tree(7,"SHAMAN") end
        profiles.Clear()
        assert(profiles.Active(shaman).bisSpec=="Enhancement" and profiles.Groups(shaman)[1].bisSpec=="Enhancement")
        ranks={[10]=1};profiles.Clear();assert(profiles.Active(shaman).bisSpec=="Restoration","The first point decides")
        ranks={};profiles.Clear();assert(profiles.Tree(7,"SHAMAN")==nil and profiles.Active(shaman)==nil,"No points, no tree")
        ranks,spells={[5]=5,[6]=5,[7]=2},{[5]=16929,[6]=16947,[7]=16966}
        assert(select(2,profiles.Tree(7,"DRUID"))=="TANK","Bear talents make a tank")
        spells={[5]=16958,[6]=16947,[7]=16966};assert(select(2,profiles.Tree(7,"DRUID"))==nil,"Cat talents do not")
        assert(not profiles.RealSpecializations(7))
        assert(profiles.Tree(nil,"SHAMAN")==nil and profiles.Tree(8,"SHAMAN")==nil)
        profiles.Clear()
    end

    local group, secondTree=1,3
    local names={"Beast Mastery","Marksmanship","Survival"}
    C_SpecializationInfo={
        GetActiveSpecGroup=function() return group end,
        GetSpecialization=function(_,_,index) return index==2 and secondTree or 1 end,
        GetSpecializationInfo=function(index) return index,names[index],nil,nil,"DAMAGER",2 end,
        GetCombatConfigIDForSpecGroup=function(index) return 100+index end,
    }
    GP.Specialization=function() return group==2 and 3 or 1,"DAMAGER",2 end
    C_Spell={ GetSpellName=function(id) return id==1223984 and "Careful Aim" or "Lightning Reflexes" end }
    C_Traits={
        GetConfigInfo=function(id) return {treeIDs={id}} end,
        GetTreeNodes=function(id) return {id} end,
        GetNodeInfo=function(_,nodeID)
            return {activeRank=nodeID==101 and 3 or 5,currentRank=5,
                activeEntry={entryID=999,rank=5},entryIDsWithCommittedRanks={nodeID}}
        end,
        GetEntryInfo=function(_,entryID) return {definitionID=entryID} end,
        GetDefinitionInfo=function(def) return {spellID=def==101 and 1223984 or 19159} end,
        GetTraitDescription=function(entry,rank)
            assert((entry==101 and rank==3) or (entry==102 and rank==5))
            return entry==101 and "Increases your Attack Power by 60% of your Intellect."
                or "Increases your total Agility by 15%."
        end,
    }
    local player={class="HUNTER",classID=3,level=60,faction="Alliance"}
    local rows,current=profiles.ForPlayer(player)
    assert(#rows==3 and current==rows[1])
    assert(math.abs(current.profile.INT-.63)<1e-8 and current.profile.talentNames.INT=="Careful Aim")
    assert(not rows[2].saved and rows[3].saved and rows[3].profile.AGI>1.3)
    local builds=profiles.Groups(player)
    assert(builds[1].name=="Beast Mastery" and builds[2].name=="Survival" and builds[1].INT~=builds[2].INT)
    assert(profiles.Active(player)==current.profile,"The cached profiles must keep the active profile")
    group=2; profiles.Clear()
    assert(profiles.Active(player).name=="Survival")
    group,secondTree=1,1; profiles.Clear()
    local sameTree=profiles.ForPlayer(player)
    assert(#sameTree==4 and sameTree[2].secondary and sameTree[2].profile.name=="Beast Mastery")
    builds=profiles.Groups(player)
    assert(builds[1].name==builds[2].name and builds[1].INT~=builds[2].INT,"Same-tree talent groups keep their own weights")
    secondTree=3; profiles.Clear()
    names[1]="Hunter"

    local equipment={ [1]={id=1,link="item:1",equip="INVTYPE_HEAD",stats={INT=20,RAP=4}} }
    local item={id=2,name="New hood",link="item:2",equip="INVTYPE_HEAD",classID=4,subclassID=1,minLevel=56,stats={AGI=10}}
    GP.Player=function() return player end
    GP.ActiveProfile=function() return profiles.Active(player) end
    GP.ReadGear=function() return equipment end
    GP.ItemData=function() return item end
    GP.L=function(s) return s end
    GP.Skills.Note=function() return nil end
    GP.settings={tooltip=true,tooltipReasons=true,tooltipSpecs=true}
    GP.BiSData = {
        profiles={{"HUNTER","Beast Mastery"},{"HUNTER","Survival"},{"DRUID","Feral Combat"}},
        Alliance={[2]={{1,1,3,0},{2,1,1,0},{3,1,0,2}}},
        Horde={[2]={{3,1,2,0}}},
    }
    assert(loadfile("GearPilotPro/SimRanks.lua"))("GearPilotPro", GP)
    assert(loadfile("GearPilotPro/BiSRanks.lua"))("GearPilotPro", GP)
    local annotate
    Enum={TooltipDataType={Item=1}}
    TooltipDataProcessor={AddTooltipPostCall=function(_, callback) annotate=callback end}
    local function tooltip()
        return {
            rendered={},
            AddLine=function(self,text,_,_,_,wrap) self.rendered[#self.rendered+1]={left=text,wrap=wrap} end,
            AddDoubleLine=function(self,left,right,_,_,_,r,g,b)
                self.rendered[#self.rendered+1]={left=left,right=right,color={r,g,b}}
            end,
            HookScript=function(self,script,fn) if script=="OnTooltipCleared" then self.clear=fn end end,
            Show=function() end,
        }
    end
    GameTooltip,ItemRefTooltip=tooltip(),tooltip()
    assert(loadfile("GearPilotPro/Tooltip.lua"))("GearPilotPro", GP)
    local entry=GP.TooltipLine(item.link)
    assert(#entry.rows==3 and entry.rows[1].label=="Beast Mastery" and entry.rows[1].status=="Active profile")
    assert(entry.rows[1].text:find("^%-") and entry.rows[1].reason:find("Careful Aim",1,true))
    assert(entry.rows[2].label=="Marksmanship" and entry.rows[2].status=="Base estimate")
    assert(entry.rows[3].text:find("^%+") and entry.rows[3].status=="Saved talents")
    assert(entry.ranks.own[1].pre==3 and entry.ranks.alternate[1].pre==1 and entry.ranks.others[1].raid==2)
    GameTooltip:AddLine("Original item name")
    annotate(GameTooltip,{hyperlink=item.link})
    local drawn=GameTooltip.rendered
    assert(drawn[1].left=="Original item name", "Original item lines are preserved")
    -- table: verdict on top, one line per tree, the reason below, then the ranks in the same columns
    assert(drawn[3].left=="GearPilot" and drawn[3].right:find(entry.rows[1].text,1,true), "Verdict of the active profile first")
    assert(drawn[3].right:find("Arrow-Down",1,true) and drawn[3].color[1]>drawn[3].color[2], "A loss reads red with a down arrow")
    assert(drawn[4].left:find("Beast Mastery",1,true) and drawn[4].left:find("active",1,true) and drawn[4].right==entry.rows[1].text)
    assert(drawn[5].left:find("Marksmanship",1,true) and drawn[5].right==entry.rows[2].text)
    assert(drawn[6].left:find("Survival",1,true) and drawn[6].right==entry.rows[3].text and drawn[6].color[1]<drawn[6].color[2])
    assert(drawn[7].wrap and drawn[7].left:find("Careful Aim",1,true), "The reason comes below the trees")
    local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")) end
    assert(drawn[8].left=="BiS rank" and drawn[8].right=="Pre-Raid · Raid")
    assert(drawn[9].left:find("Beast Mastery",1,true) and plain(drawn[9].right)=="3 · –")
    assert(drawn[10].left:find("Survival",1,true) and plain(drawn[10].right)=="1 · –" and drawn[10].right:find("ff8000",1,true),
        "A first place stands out")
    assert(drawn[11].left:find("Druid · Feral Combat",1,true) and plain(drawn[11].right)=="– · 2")
    assert(#drawn==11, "Eleven lines in all")
    local count=#drawn
    annotate(GameTooltip,{hyperlink=item.link})
    assert(#drawn==count, "A repeated callback does not append duplicate rows")
    annotate(ItemRefTooltip,{hyperlink=item.link})
    assert(ItemRefTooltip.rendered[2].right:find(entry.rows[1].text,1,true), "Chat item links use the same presentation")
    GameTooltip:clear()
    -- BiS for the active tree: the same table, no line of its own
    GP.BiSData.Alliance[2][1][3]=1
    GP.TooltipChanged()
    GameTooltip.rendered={}
    local bisTip=GameTooltip
    annotate(bisTip,{hyperlink=item.link})
    assert(bisTip.rendered[2].left=="GearPilot" and bisTip.rendered[8].left:find("Beast Mastery",1,true)
        and plain(bisTip.rendered[8].right)=="1 · –" and bisTip.rendered[8].right:find("ff8000",1,true))
    GameTooltip:clear()
    GP.BiSData.Alliance[2][1][3]=3
    GP.TooltipChanged()
    local horde = GP.BiS.Find(2, {class="DRUID",faction="Horde"}, "Feral Combat")
    assert(#horde.own==1 and horde.own[1].pre==2 and #horde.others==0)
    assert(not GP.BiS.Find(50000, player, "Beast Mastery"))
    item.classID,item.subclassID=4,4
    GP.TooltipChanged()
    local unusable=GP.TooltipLine(item.link)
    assert(unusable.text=="not usable for your class" and #unusable.ranks.others==1)
    item.subclassID=1
    GP.settings.tooltipBiSOtherClasses=false
    player.level=52
    GP.TooltipChanged()
    GameTooltip.rendered={}
    annotate(GameTooltip,{hyperlink=item.link})
    assert(GameTooltip.rendered[2].left:find("From level 56",1,true))
    for _, row in ipairs(GameTooltip.rendered) do assert(not row.left:find("Druid",1,true)) end
    GameTooltip:clear()
    player.level=60
    GP.settings.tooltipSpecs, GP.settings.tooltipReasons=false,false
    GP.settings.tooltipBiS=false
    equipment[1].stats={HP5=4}
    GP.TooltipChanged()
    local zero=GP.TooltipLine(item.link)
    assert(#zero.rows==1 and not zero.rows[1].reason)
    assert(not zero.ranks, "BiS ranks can be switched off independently of slot scores")
    assert(zero.text:find("points",1,true) and not zero.rows[1].status:find("free slot",1,true))
    equipment[1]=nil
    GP.TooltipChanged()
    assert(GP.TooltipLine(item.link).rows[1].status:find("free slot",1,true))
    local oldEquip,oldClass,oldSubclass,oldStats=item.equip,item.classID,item.subclassID,item.stats
    item.equip,item.classID,item.subclassID,item.stats="INVTYPE_THROWN",2,16,{RDPS=300}
    GP.TooltipChanged()
    local throwable=GP.TooltipLine(item.link).rows[1]
    assert(throwable.text=="Not recommended" and throwable.reason=="Auto Shot needs a bow, gun or crossbow.")
    item.equip,item.classID,item.subclassID,item.stats=oldEquip,oldClass,oldSubclass,oldStats

    local st=GP.Stats.Combine({ITEM_MOD_HIT_RATING_SHORT=10,ITEM_MOD_HIT_SPELL_RATING_SHORT=8},
        {"Equip: Improves your chance to hit with spells and attacks by 1%."})
    assert(st.HIT==1 and not st.SHIT)
    local split = GP.Stats.Combine({ITEM_MOD_SPELL_POWER_SHORT=5}, {
        "Equip: Increases healing done by up to 14 and damage done by up to 5 for all magical spells and effects.",
    })
    assert(split.HEAL==14 and split.SPELL_DAMAGE==5 and not split.SP)
    assert(P.Score({stats=split},P.Profile("caster"))==5 and P.Score({stats=split},P.Profile("healer"))==14)
    local localized = GP.Stats.Combine({}, {
        "Anlegen: Erhöht durch Zauber und Effekte verursachte Heilung um bis zu 94 und Schaden um bis zu 31.",
    })
    assert(localized.HEAL==94 and localized.SPELL_DAMAGE==31)
    local dualWield={ [16]={stats={STR=4,DPS=8}}, [17]={classID=2,stats={AGI=2,DPS=10}} }
    local twoHand={id=3,equip="INVTYPE_2HWEAPON",classID=2,subclassID=8,stats={STR=8,DPS=18}}
    local profile=P.Profile("melee-str")
    local comparison=P.Compare(twoHand,dualWield,profile,"WARRIOR",60)
    local total=0
    for _, value in ipairs(P.ComparisonReasons(twoHand,comparison,profile)) do total=total+value.impact end
    assert(math.abs(total-comparison.gain)<1e-8,"Reasons account for both weapons and off-hand damage")

    C_SpecializationInfo, C_Spell, C_Traits=nil,nil,nil
    Enum,TooltipDataProcessor,GameTooltip,ItemRefTooltip=nil,nil,nil,nil
    for _, class in ipairs({"WARRIOR","PALADIN","HUNTER","ROGUE","PRIEST","SHAMAN","MAGE","WARLOCK","DRUID"}) do
        GP.Specialization=function() return 1 end
        local variants,active=profiles.ForPlayer({class=class})
        assert(#variants==(class=="DRUID" and 4 or 3) and active==variants[1])
        for _, row in ipairs(variants) do assert(row.profile.key:find("^"..class..":")) end
    end
    print("PASS: talent profiles, native tooltip columns, wrapped reasons, BiS and level requirements")
end

do
    local P, St = GP.Planner, GP.Stats
    local function gear(id, slot, kind, subclass, stats, level)
        return {id=id,link="item:"..id,equip=slot,classID=kind,subclassID=subclass,minLevel=level or 25,stats=stats}
    end
    local thrown=gear(8100,"INVTYPE_THROWN",2,16,{RDPS=300,AGI=1})
    local oddlyTyped=gear(8101,"INVTYPE_RANGEDRIGHT",2,16,{RDPS=400})
    local bow=gear(8102,"INVTYPE_RANGED",2,2,{RDPS=20,AGI=8})
    local gun=gear(8103,"INVTYPE_RANGEDRIGHT",2,3,{RDPS=22})
    local crossbow=gear(8104,"INVTYPE_RANGEDRIGHT",2,18,{RDPS=24})
    local falseHealing=St.Combine({ITEM_MOD_INTELLECT_SHORT=300},{
        "Equip: When you cast a healing spell, increases your healing power by 800 for 15 sec.",
    })
    local defensive=gear(8105,"INVTYPE_SHIELD",4,6,falseHealing)
    local disguised=gear(8106,"INVTYPE_SHIELD",4,0,{MP5=4})
    local healingShield=gear(8107,"INVTYPE_SHIELD",4,6,{HEAL=22})
    local healingBook=gear(8108,"INVTYPE_HOLDABLE",4,0,{MP5=5})
    local weapon=gear(8109,"INVTYPE_WEAPONMAINHAND",2,4,{HEAL=25})
    local reservoir=gear(8110,"INVTYPE_HOLDABLE",4,0,{INT=50})
    local damageOnly=gear(8111,"INVTYPE_HOLDABLE",4,0,{SPELL_DAMAGE=40})
    local shared=gear(8112,"INVTYPE_HOLDABLE",4,0,{SP=19})
    local carried={}
    for _,piece in ipairs({thrown,oddlyTyped,bow,gun,crossbow,defensive,disguised,healingShield,healingBook,weapon,reservoir,damageOnly,shared}) do
        carried[#carried+1]={key=piece.link,item=piece,source="Bags"}
    end
    assert(not falseHealing.HEAL and falseHealing.INT==300)
    local hunters, healers, profiles=0,0,0
    for _,row in ipairs(GP.Profiles.Reference()) do
        local profile,class=row.profile,row.class
        local ranks,best=P.RankBiSSlots(carried,profile,class,60,60)
        profiles=profiles+1
        local shieldAllowed=class=="PALADIN" or class=="SHAMAN" or class=="WARRIOR"
        assert(P.CanUse(disguised,class,60)==shieldAllowed,"Shield restrictions apply even with a generic subclass")
        if class=="HUNTER" then
            hunters=hunters+1
            assert(#ranks[18]==3 and best[18].item.subclassID~=16)
            for _,candidate in ipairs(ranks[18]) do assert(candidate.item.subclassID~=16) end
            assert(P.CanTargetSlot(thrown,18,class,60),"Utility thrown weapons can still be selected manually")
            local worn={[18]=thrown}
            local result=P.Compare(bow,worn,profile,class,60)
            assert(result.gain>0 and result.ignoredCurrent and P.Compare(oddlyTyped,worn,profile,class,60).fitIssue)
            assert(P.Compare(thrown,worn,profile,class,60).worn,"The worn thrown weapon stays worn, not unsuitable")
            local sum=0
            for _,reason in ipairs(P.ComparisonReasons(bow,result,profile)) do sum=sum+reason.impact end
            assert(math.abs(sum-result.gain)<1e-8,"Tooltip reasons agree with the compatible ranged comparison")
            for _,upgrade in ipairs(P.Recommend(carried,worn,{level=60,below=3,above=0,class=class,profile=profile})) do
                assert(upgrade.item.subclassID~=16 or upgrade.item.classID~=2)
            end
        elseif class=="ROGUE" or class=="WARRIOR" then
            assert(P.CanUse(thrown,class,60) and not P.FitIssue(thrown,profile,class,60))
        end
        if profile.archetype=="healer" then
            healers=healers+1
            assert(P.FitIssue(defensive,profile,class,60) and P.FitIssue(reservoir,profile,class,60))
            assert(P.FitIssue(damageOnly,profile,class,60) and not P.FitIssue(reservoir,profile,class,30))
            assert(not P.FitIssue(healingShield,profile,class,60) and not P.FitIssue(healingBook,profile,class,60)
                and not P.FitIssue(shared,profile,class,60))
            for _,candidate in ipairs(ranks[17] or {}) do
                assert(candidate.item~=defensive and candidate.item~=reservoir and candidate.item~=damageOnly)
            end
            local sets=P.WeaponSets(carried,{},profile,class,60,60)
            assert(sets.pair and sets.pair.off and sets.pair.off~=reservoir and sets.pair.off~=defensive)
        end
    end
    assert(profiles==28 and hunters==3 and healers==5)
    print("PASS: class weapon suitability across 28 talent profiles, Auto Shot and level-60 healer off-hands")
end

do
    -- Scoring: WoWSims weights replace GearPilot's for every tree with a preset, in profiles and BiS ranks.
    assert(loadfile("GearPilotPro/Data/SimWeights.lua"))("GearPilotPro", GP)
    local profiles, savedSettings, savedData = GP.Profiles, GP.settings, GP.BiSData
    GP.settings = {scoring="wowsims"}
    local count = 0
    for _, row in ipairs(profiles.Reference("wowsims")) do
        local weights = profiles.SimWeights(row.class, row.profile.bisSpec)
        if weights then
            count = count + 1
            assert(row.profile.scoring == "wowsims" and row.profile.preset == weights.preset and not row.profile.SCHOOL)
            for key, value in pairs(weights) do
                if type(value) == "number" and not (key == "AP" and weights.RAP) then assert(row.profile[key] == value) end
            end
            -- items with attack power bring ranged attack power as well
            assert(row.profile.AP == (weights.RAP and (weights.AP or 0) + weights.RAP or weights.AP))
            assert(profiles.ScoringLabel(row.profile):find(weights.preset, 1, true))
            assert((row.profile.STR or 0) <= 1 and (row.profile.AGI or 0) <= 1, "Weights are scaled to the strongest main stat")
        else
            assert(row.profile.scoring == nil and profiles.ScoringLabel(row.profile) == "GearPilot weights · no WoWSims preset")
        end
    end
    assert(count == 18, "WoWSims Forever has presets for 18 of the 28 trees")
    assert(not profiles.SimWeights("WARRIOR", "Arms").SHIT, "Melee builds ignore spell hit lines")
    GP.BiSData = {profiles={{"WARRIOR", "Arms"}}, Alliance={[1]={{1, 1, 1, 0}}}, sims={Alliance={[2]={{1, 1, 1, 0}}}}}
    local player = {class="WARRIOR", faction="Alliance"}
    assert(GP.BiS.Find(2, player, "Arms") and not GP.BiS.Find(1, player, "Arms"), "Tooltip ranks follow WoWSims scoring")
    GP.settings.scoring = "gearpilot"
    assert(GP.BiS.Find(1, player, "Arms") and not GP.BiS.Find(2, player, "Arms"))
    assert(profiles.ScoringLabel(profiles.Reference()[1].profile) == "GearPilot weights")
    GP.settings, GP.BiSData = savedSettings, savedData
    print("PASS: WoWSims scoring for 18 talent trees, GearPilot fallback and matching BiS ranks")
end

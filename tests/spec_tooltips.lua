local GP=...
do
    assert(loadfile("GearPilotPro/Profiles.lua"))("GearPilotPro", GP)
    local P, profiles = GP.Planner, GP.Profiles
    local key, amount, source = profiles.TalentEffect("Erhöht Eure Angriffskraft um 60% Eurer Intelligenz.")
    assert(key=="AP" and amount==.6 and source=="INT")
    key,amount=profiles.TalentEffect("Increases your total Agility by 15%.")
    assert(key=="AGI" and amount==.15)
    assert(not profiles.TalentEffect("Increases your total Agility by 15% while in Cat Form."))
    assert(not profiles.TalentEffect("Increases your chance to hit by 2%."))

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
    local player={class="HUNTER",classID=3,level=60}
    local rows,current=profiles.ForPlayer(player)
    assert(#rows==3 and current==rows[1])
    assert(math.abs(current.profile.INT-.54)<1e-8 and current.profile.talentNames.INT=="Careful Aim")
    assert(not rows[2].saved and rows[3].saved and rows[3].profile.AGI>1.3)
    assert(profiles.Active(player)==current.profile,"The cached profiles must keep the active profile")
    group=2; profiles.Clear()
    assert(profiles.Active(player).name=="Survival")
    group,secondTree=1,1; profiles.Clear()
    local sameTree=profiles.ForPlayer(player)
    assert(#sameTree==4 and sameTree[2].secondary and sameTree[2].profile.name=="Beast Mastery")
    secondTree=3; profiles.Clear()

    local equipment={ [1]={id=1,link="item:1",equip="INVTYPE_HEAD",stats={INT=20,RAP=4}} }
    local item={id=2,name="New hood",link="item:2",equip="INVTYPE_HEAD",classID=4,subclassID=1,stats={AGI=10}}
    GP.Player=function() return player end
    GP.ActiveProfile=function() return profiles.Active(player) end
    GP.ReadGear=function() return equipment end
    GP.ItemData=function() return item end
    GP.L=function(s) return s end
    GP.Skills.Note=function() return nil end
    GP.settings={tooltip=true,tooltipReasons=true,tooltipSpecs=true}
    local annotate
    Enum={TooltipDataType={Item=1}}
    TooltipDataProcessor={AddTooltipPostCall=function(_, callback) annotate=callback end}
    local drawn={}
    GameTooltip={
        AddLine=function(_,line) drawn[#drawn+1]=line end,
        AddDoubleLine=function(_,label,value) drawn[#drawn+1]=label.." "..value end,
        Show=function() end,
    }
    assert(loadfile("GearPilotPro/Tooltip.lua"))("GearPilotPro", GP)
    local entry=GP.TooltipLine(item.link)
    assert(#entry.rows==3 and entry.rows[1].label=="Beast Mastery · Active profile")
    assert(entry.rows[1].text:find("Arrow%-Down") and entry.rows[1].reason:find("Careful Aim",1,true))
    assert(entry.rows[2].label=="Marksmanship · Base estimate")
    assert(entry.rows[3].text:find("Arrow%-Up") and entry.rows[3].label=="Survival · Saved talents")
    annotate(GameTooltip,{hyperlink=item.link})
    assert(drawn[2]=="GearPilot · Slot score" and drawn[3]:find("^  Beast Mastery"))
    assert(drawn[4]:find("^     "))
    GP.settings.tooltipSpecs, GP.settings.tooltipReasons=false,false
    equipment[1].stats={HP5=4}
    GP.TooltipChanged()
    local zero=GP.TooltipLine(item.link)
    assert(#zero.rows==1 and not zero.rows[1].reason)
    assert(zero.text:find("points",1,true) and not zero.text:find("free slot",1,true))
    equipment[1]=nil
    GP.TooltipChanged()
    assert(GP.TooltipLine(item.link).text:find("free slot",1,true))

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
    Enum,TooltipDataProcessor,GameTooltip=nil,nil,nil
    for _, class in ipairs({"WARRIOR","PALADIN","HUNTER","ROGUE","PRIEST","SHAMAN","MAGE","WARLOCK","DRUID"}) do
        GP.Specialization=function() return 1 end
        local variants,active=profiles.ForPlayer({class=class})
        assert(#variants==(class=="DRUID" and 4 or 3) and active==variants[1])
        for _, row in ipairs(variants) do assert(row.profile.key:find("^"..class..":")) end
    end
    print("PASS: talent ranks, saved and estimated profiles across every class, tooltip rows and explanations")
end

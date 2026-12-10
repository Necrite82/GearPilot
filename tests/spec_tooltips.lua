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
    local player={class="HUNTER",classID=3,level=60,faction="Alliance"}
    local rows,current=profiles.ForPlayer(player)
    assert(#rows==3 and current==rows[1])
    assert(math.abs(current.profile.INT-.54)<1e-8 and current.profile.talentNames.INT=="Careful Aim")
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
    assert(drawn[3].left=="GearPilot" and drawn[3].right=="Equipment comparison")
    assert(drawn[4].left:find("^Beast Mastery") and drawn[4].left:find("Active profile",1,true))
    assert(drawn[4].right==entry.rows[1].text and drawn[4].color[1]>drawn[4].color[2])
    assert(drawn[5].wrap and drawn[5].left:find("Careful Aim",1,true))
    assert(drawn[8].right==entry.rows[3].text and drawn[8].color[1]<drawn[8].color[2])
    assert(drawn[#drawn-7].left=="BiS for my spec")
    assert(drawn[#drawn-6].right:find("Rank 3",1,true))
    assert(drawn[#drawn-1].left=="BiS for other classes")
    assert(drawn[#drawn].left:find("^Druid · Feral Combat") and drawn[#drawn].left:find("Head",1,true))
    assert(drawn[#drawn].right:find("Raid preview",1,true) and drawn[#drawn].right:find("Rank 2",1,true))
    local count=#drawn
    annotate(GameTooltip,{hyperlink=item.link})
    assert(#drawn==count, "A repeated callback does not append duplicate rows")
    annotate(ItemRefTooltip,{hyperlink=item.link})
    assert(ItemRefTooltip.rendered[3].right==entry.rows[1].text, "Chat item links use the same presentation")
    GameTooltip:clear()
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
    assert(GameTooltip.rendered[2].right=="From level 56")
    for _, row in ipairs(GameTooltip.rendered) do assert(row.left~="BiS for other classes") end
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

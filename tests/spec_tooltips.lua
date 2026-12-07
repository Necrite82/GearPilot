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
    GP.BiSData = {
        profiles={{"HUNTER","Beast Mastery"},{"HUNTER","Survival"},{"DRUID","Feral Combat"}},
        Alliance={[2]={{1,1,3,0},{2,1,1,0},{3,1,0,2}}},
        Horde={[2]={{3,1,2,0}}},
    }
    assert(loadfile("GearPilotPro/BiSRanks.lua"))("GearPilotPro", GP)
    local annotate, clear
    Enum={TooltipDataType={Item=1}}
    TooltipDataProcessor={AddTooltipPostCall=function(_, callback) annotate=callback end}
    local native, panel, insertions={},nil,0
    local previousCreateFrame=CreateFrame
    CreateFrame=function(_,_,owner)
        assert(owner==GameTooltip or owner==ItemRefTooltip)
        return {
            CreateFontString=function()
                return {
                    SetWordWrap=function() end, ClearAllPoints=function() end, SetTextColor=function() end,
                    SetPoint=function(self,_,_,_,x,y) self.x,self.y=x,y end,
                    SetWidth=function(self,width) self.width=width end,
                    SetText=function(self,text) self.text=text end,
                    SetJustifyH=function(self,value) self.align=value end,
                    Show=function(self) self.shown=true end,
                    Hide=function(self) self.shown=false end,
                    GetStringHeight=function(self) return 14*math.max(1,math.ceil(#self.text*6/self.width)) end,
                }
            end,
            SetWidth=function(self,width) self.width=width end,
            SetHeight=function(self,height) self.height=height end,
            Hide=function(self) self.shown=false end,
        }
    end
    GameTooltip_InsertFrame=function(_,frame)
        insertions=insertions+1
        panel=frame
        frame.shown=true
    end
    GameTooltip={
        AddLine=function(_,line) native[#native+1]=line end,
        AddDoubleLine=function(_,left,right) native[#native+1]={left,right} end,
        NumLines=function() return #native end,
        GetMinimumWidth=function() return 0 end,
        GetLeftLine=function() end,
        GetCustomLineSpacing=function() end,
        HookScript=function(_, script, fn) if script=="OnTooltipCleared" then clear=fn end end,
        Show=function() end,
    }
    assert(loadfile("GearPilotPro/Tooltip.lua"))("GearPilotPro", GP)
    local entry=GP.TooltipLine(item.link)
    assert(#entry.rows==3 and entry.rows[1].label=="Beast Mastery" and entry.rows[1].status=="Active profile")
    assert(entry.rows[1].text:find("Arrow%-Down") and entry.rows[1].reason:find("Careful Aim",1,true))
    assert(entry.rows[2].label=="Marksmanship" and entry.rows[2].status=="Base estimate")
    assert(entry.rows[3].text:find("Arrow%-Up") and entry.rows[3].status=="Saved talents")
    assert(entry.ranks.own[1].pre==3 and entry.ranks.alternate[1].pre==1 and entry.ranks.others[1].raid==2)
    GameTooltip:AddLine("Original item name")
    annotate(GameTooltip,{hyperlink=item.link})
    local cells=panel.labels
    assert(native[1]=="Original item name" and #native==2, "Native tooltip lines are untouched")
    assert(cells[1].text=="BiS for my spec · Level 60" and cells[2].text=="Beast Mastery")
    assert(cells[3].text=="Rank 3" and cells[4].text=="Pre-Raid · Head")
    assert(cells[5].text=="GearPilot · Slot score" and cells[6].text=="Beast Mastery")
    assert(cells[7].text:find("Arrow%-Down") and cells[9].text:find("Careful Aim",1,true))
    assert(cells[3].align=="CENTER" and cells[7].align=="CENTER")
    assert(cells[3].x+cells[3].width/2==panel.width/2 and cells[3].x==cells[7].x)
    assert(cells[9].align=="LEFT" and cells[9].x==0)
    assert(cells[#cells-3].text=="BiS for other classes · Level 60")
    assert(cells[#cells-2].text=="Druid · Feral Combat" and cells[#cells-1].text=="Rank 2")
    assert(cells[#cells].text=="Raid preview · Head")
    local previous
    for _, cell in ipairs(cells) do
        if previous and previous.y==cell.y then assert(previous.x+previous.width < cell.x) end
        assert(-cell.y+cell:GetStringHeight() <= panel.height)
        previous=cell
    end
    assert(cells[9].y <= cells[7].y-cells[7]:GetStringHeight(), "Reasons start after the wrapped comparison row")
    annotate(GameTooltip,{hyperlink=item.link})
    assert(insertions==1, "A repeated callback does not append another panel")
    clear(GameTooltip)
    assert(not panel.shown)
    local horde = GP.BiS.Find(2, {class="DRUID",faction="Horde"}, "Feral Combat")
    assert(#horde.own==1 and horde.own[1].pre==2 and #horde.others==0)
    assert(not GP.BiS.Find(50000, player, "Beast Mastery"))
    item.classID,item.subclassID=4,4
    GP.TooltipChanged()
    local unusable=GP.TooltipLine(item.link)
    assert(unusable.text=="not usable for your class" and #unusable.ranks.others==1)
    item.subclassID=1
    GP.settings.tooltipBiSOtherClasses=false
    GP.TooltipChanged()
    native={"Another item"}
    annotate(GameTooltip,{hyperlink=item.link})
    for _, cell in ipairs(panel.labels) do assert(not cell.shown or cell.text~="BiS for other classes · Level 60") end
    clear(GameTooltip)
    local insert=GameTooltip_InsertFrame
    GameTooltip_InsertFrame=nil
    native={"Fallback item"}
    annotate(GameTooltip,{hyperlink=item.link})
    assert(native[4][1]=="Beast Mastery" and native[4][2]=="Rank 3")
    GameTooltip_InsertFrame=insert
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
    Enum,TooltipDataProcessor,GameTooltip,GameTooltip_InsertFrame=nil,nil,nil,nil
    CreateFrame=previousCreateFrame
    for _, class in ipairs({"WARRIOR","PALADIN","HUNTER","ROGUE","PRIEST","SHAMAN","MAGE","WARLOCK","DRUID"}) do
        GP.Specialization=function() return 1 end
        local variants,active=profiles.ForPlayer({class=class})
        assert(#variants==(class=="DRUID" and 4 or 3) and active==variants[1])
        for _, row in ipairs(variants) do assert(row.profile.key:find("^"..class..":")) end
    end
    print("PASS: talent profiles, aligned tooltip columns, wrapped reasons and native fallback")
end

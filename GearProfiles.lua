-- Per-character configuration and event-driven specialization detection.
local G={}
ForeverQOLScoring=G
local trees={
    PALADIN={"Holy","Protection","Retribution","Farming Tank","Shockadin"}, WARRIOR={"Arms","Fury","Protection"},
    DRUID={"Balance","Feral Combat","Restoration","Feral Bear"}, HUNTER={"Beast Mastery","Marksmanship","Survival"},
    SHAMAN={"Elemental","Enhancement","Restoration"}, ROGUE={"Assassination","Combat","Subtlety"},
    PRIEST={"Discipline","Holy","Shadow"}, MAGE={"Arcane","Fire","Frost"}, WARLOCK={"Affliction","Demonology","Destruction"},
}
local roles={
    PALADIN={"Healer","Tank","Melee","Tank","Hybrid"},WARRIOR={"Melee","Melee","Tank"},DRUID={"Caster","Melee","Healer","Tank"},
    HUNTER={"Ranged","Ranged","Ranged"},SHAMAN={"Caster","Melee","Healer"},ROGUE={"Melee","Melee","Melee"},
    PRIEST={"Healer","Healer","Caster"},MAGE={"Caster","Caster","Caster"},WARLOCK={"Caster","Caster","Caster"},
}
-- PvE estimates, per point / percentage point. Intellect includes 3/5 Champion.
local base={
    Hybrid={damage=1,holyDamage=1,strength=1.5,ap=.65,intellect=1.2,agility=.6,
        genericCrit=22,spellCrit=14,crit=12,genericHit=25,spellHit=15,hit=15,
        genericHaste=12,spellHaste=5,haste=8,expertise=10,mp5=1.5,stamina=.15,spirit=.05,
        mana=.03,healing=0,dps=7,swingRate=12,swingDamage=.04,procDps=7},
    Healer={healing=1,intellect=.85,spellCrit=6,mp5=3,spirit=.22,spellHaste=3,stamina=.12,mana=.05},
    -- Forever gives 15 health per Stamina (health is .12 a point), measured in combat logs.
    Tank={stamina=1.8,ap=.2,expertise=4,armor=.045,defense=1.5,dodge=12,parry=12,block=8,blockValue=.7,health=.12,strength=.45,agility=.45,hit=4,crit=2,dps=2},
    Melee={strength=1,agility=.6,ap=.5,stamina=.2,dps=7,hit=8,crit=7,haste=5,expertise=6},
    Ranged={agility=1.3,ap=.45,rangedAP=.45,rangedDps=7,hit=8,crit=8,haste=5,intellect=.3,mp5=.8,stamina=.18},
    Caster={damage=1,intellect=.65,spellCrit=8,spellHit=10,spellHaste=6,mp5=1.6,spirit=.18,stamina=.15,mana=.04},
}
local tune={
    PALADIN={{spirit=.10,spellCrit=8},{damage=.6,intellect=.4,mp5=1.5},{damage=.35,intellect=.25,mp5=1},
        {damage=1,intellect=.65,mp5=2,hp5=1,block=10,blockValue=.9,armor=.04,
         dodge=8,parry=8,defense=1.25,dps=1,agility=.5,strength=.4,drainPerHit=3,reflectPerHit=1},{}},
    WARRIOR={{dps=8},{ap=.6},{dps=2.5}}, ROGUE={{agility=1.2,crit=9},{agility=1.1,dps=8},{agility=1.35}},
    PRIEST={{intellect=1,mp5=3.5},{spirit=.6},{mp5=2}},
    DRUID={{spellCrit=9},{agility=1.4,dps=6},{spirit=.65},{armor=.07,agility=1,dps=2,block=0,blockValue=0,parry=0}},
    SHAMAN={{spellCrit=10},{damage=.25,intellect=.4},{mp5=3.5}},
    HUNTER={{ap=.5},{rangedDps=8},{agility=1.5,dps=2}},
    MAGE={{intellect=.95},{spellCrit=10},{spellCrit=7}},
    WARLOCK={{spellHit=12},{stamina=.4},{spellCrit=10}},
}
local class,settings,index,role,mode,illumination
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if not fn then return end
    local ok,v=pcall(fn,...)
    if ok and public(v) then return v end
end
local function character()
    local guid=read(UnitGUID,"player")
    if not guid or not ForeverQOLDB then return end
    local db=ForeverQOLDB
    db.scoringCharacters=db.scoringCharacters or {}
    if not db.scoringCharacters[guid] then
        local legacy=class=="PALADIN" and ({holy=1,prot=2,ret=3})[db.gearProfile]
        db.scoringCharacters[guid]={override=legacy,weights={}}
    end
    return db.scoringCharacters[guid]
end
-- Keep build signatures stable across localized or temporarily missing spell names.
local paladinNames={
    [1311606]="Holy Shock",[1311084]="Champion of the Light",[1311087]="Sacred Arbiter",
    [1311074]="Sanctified Judgement",[1310904]="Divine Precision",[20189]="Precision",
    [20117]="Conviction",[20111]="Two-Handed Weapon Specialization",[20049]="Vengeance",
    [20375]="Seal of Command",[20210]="Illumination",[20224]="Improved Seals",
    [20216]="Divine Favor",[1310905]="Consecrated Ground",[1237268]="Holy Conduit",
}
local learned,activeGroup={},nil
local function distribution()
    local totals={0,0,0}
    local incomplete=false
    local config=read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    local traits=C_Traits
    local info=config and traits and read(traits.GetConfigInfo,config)
    local ranks={}
    if info and info.treeIDs then
        for _,tree in ipairs(info.treeIDs) do
            local nodes=read(traits.GetTreeNodes,tree)
            if not nodes then incomplete=true end
            for _,node in ipairs(nodes or {}) do
                local n=read(traits.GetNodeInfo,config,node)
                if not n then incomplete=true end
                local rank=n and (n.currentRank or n.activeRank or n.ranksPurchased)
                if type(rank)=="number" and rank>0 then
                    local entry=type(n.activeEntry)=="table" and n.activeEntry.entryID or n.activeEntry or n.entryIDs and n.entryIDs[1]
                    local e=read(traits.GetEntryInfo,config,entry)
                    local d=e and read(traits.GetDefinitionInfo,e.definitionID)
                    local id=d and (d.spellID or d.overriddenSpellID)
                    local name=d and d.overrideName
                    if not name or name=="" then name=id and read(C_Spell and C_Spell.GetSpellName,id) end
                    if class=="PALADIN" then name=paladinNames[id] or name end
                    if not d or (not id and (not name or name=="")) then incomplete=true end
                    local map=ForeverQOLGearTrees[class]
                    local tab=map[id] or map[name]
                    if tab then
                        local key=name and name~="" and name or tostring(id)
                        local previous=ranks[key] or 0
                        if rank>previous then totals[tab]=totals[tab]+rank-previous; ranks[key]=rank end
                    end
                end
            end
        end
    end
    if totals[1]+totals[2]+totals[3]==0 and GetTalentTabInfo then
        for i=1,3 do
            local ok,a,b,c,d,e=pcall(GetTalentTabInfo,i)
            local points=type(a)=="string" and type(c)=="number" and c or e
            if ok and public(points) and type(points)=="number" then totals[i]=points end
            for j=1,read(GetNumTalents,i) or 0 do
                local valid,name,_,_,_,rank=pcall(GetTalentInfo,i,j)
                if valid and public(name) and name and public(rank) and type(rank)=="number" and rank>0 then
                    ranks[name]=math.max(ranks[name] or 0,rank)
                end
            end
        end
    end
    return {points=totals,ranks=ranks,incomplete=incomplete,config=config,
        group=read(GetActiveTalentGroup) or read(GetActiveSpecGroup)
            or read(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)}
end
local function shockBuild(pts)
    if pts[1]<21 or pts[3]<16 or pts[2]>=pts[3] then return false end
    -- Tab-only clients cannot disambiguate a hybrid without named ranks.
    if not next(learned) then return pts[3]>=21 and pts[1]<31 end
    if not learned["Holy Shock"] then return false end
    if learned.Vengeance or learned["Champion of the Light"] then return true end
    return (learned["Sacred Arbiter"] or learned["Two-Handed Weapon Specialization"])
        and (learned.Conviction or learned["Sanctified Judgement"] or learned["Seal of Command"])
end
local detected,points,playing
function G.shockadin() return role=="Hybrid" end
function G.talent(name)
    if G.shockadin() and (detected~="Shockadin" or not next(learned)) then
        local saved=settings and settings.shockadinRanks
        return saved and saved[name] or 0
    end
    return learned[name] or 0
end
-- Ranks from the tank talents, also while another spec is active.
function G.anticipation()
    if detected~="Protection" and settings and settings.anticipation then return settings.anticipation end
    return learned.Anticipation or 0
end
function G.activeGroup() return activeGroup end
function G.learnedTalents() return learned end
function G.detectedFinderRole()
    if not points or not trees[class] then return end
    if detected=="Shockadin" then return "dps" end
    local best=math.max(unpack(points))
    local winner
    for i,n in ipairs(points) do
        if n==best then
            if winner then return end
            winner=i
        end
    end
    if not winner or best==0 or (class=="DRUID" and winner==2) then return end
    local detectedRole=roles[class][winner]
    return detectedRole=="Healer" and "healer" or detectedRole=="Tank" and "tank" or "dps"
end
function G.exportDetection() return detected,points end
-- The same Holy build can heal both formats. Context is informational only.
function G.detectedPlaystyle()
    if class~="PALADIN" then return end
    if detected=="Holy" then
        local _,kind
        if IsInInstance then _,kind=IsInInstance() end
        if kind=="raid" then return "Holy Raid Healer" end
        if kind=="party" or (settings and (settings.holyPreset or "dungeon")=="dungeon") then
            return "Holy Dungeon Healer"
        end
        return "Holy Healer"
    end
    return ({Shockadin="Shockadin DPS",Retribution="Retribution DPS",Protection="Protection Tank"})[detected]
end
-- Per-character Holy presets. The original numeric edit slot remains Dungeon.
local presets={{"dungeon","Dungeon Healing"},{"burst","Maximum Throughput"},{"sustain","Sustained Healing"}}
local holy,weightKey
local committed
local function resolveHoly()
    holy=nil
    weightKey=index
    if class~="PALADIN" or index~=1 then return end
    local level=read(UnitLevel,"player") or 0
    local key=settings and settings.holyPreset
    local pick=presets[key=="burst" and 2 or key=="sustain" and 3 or 1]
    if pick[1]~="dungeon" then weightKey=pick[1] end
    -- Provisional values in healing points. The full-rank target includes Illumination.
    local int=level>=60 and 1.9 or level>=50 and 1.6 or .85
    local crit=level>=60 and 15 or level>=50 and 11 or 10
    local ranks=math.min(5,illumination)
    holy={key=pick[1],label=pick[2],ranks=ranks,level=level,
        intellect=int,spellCrit=crit-.4*(5-ranks)}
    if pick[1]=="burst" then
        holy.intellect=.35
        holy.spellCrit=crit*.6
        holy.mp5,holy.mana,holy.spirit,holy.spellHaste=0,0,0,6
    elseif pick[1]=="sustain" then
        holy.mp5,holy.mana,holy.spirit=4,.10,.25
        holy.spellCrit=holy.spellCrit+.4*ranks
    end
end
function G.holyChoices() return presets end
function G.holyProfile()
    if holy then return holy.key,holy.label,holy.ranks,holy.level end
end
function G.selectHoly(key)
    if not settings or not holy then return end
    for _,entry in ipairs(presets) do
        if entry[1]==key then settings.holyPreset=key; G.refresh(committed); return end
    end
end
local firstProfile=true
function G.shopCharacter() return settings end
function G.refresh(sample)
    class=select(2,UnitClass("player"))
    if not trees[class] then index=nil; holy=nil; return end
    settings=character()
    if firstProfile and settings then
        if settings.remember==false then settings.override=nil end
        firstProfile=false
    end
    committed=sample or distribution()
    local pts=committed.points
    learned,activeGroup=committed.ranks,committed.group
    illumination=learned.Illumination or 0
    local best=math.max(unpack(pts))
    mode="Automatic"
    index=nil
    local tied=0
    local groupRole=read(UnitGroupRolesAssigned,"player")
    local preferred=({TANK="Tank",HEALER="Healer",DAMAGER="Melee"})[groupRole]
    for i=1,3 do
        if pts[i]==best then
            tied=tied+1
            if not index or (preferred and roles[class][i]==preferred and roles[class][index]~=preferred) then index=i end
        end
    end
    if best==0 then mode="Fallback: no talent points read"
    elseif tied>1 then mode="Automatic: tied trees" end
    if class=="DRUID" and index==2 and groupRole=="TANK" then index=4 end
    if class=="PALADIN" and shockBuild(pts) then
        index=5; mode="Automatic"
        -- Manual shopping on the healer uses the last observed DPS loadout.
        if settings and next(learned) and not committed.incomplete then
            local saved={}
            for _,key in ipairs({"Champion of the Light","Two-Handed Weapon Specialization","Divine Precision","Precision"}) do
                saved[key]=learned[key] or 0
            end
            settings.shockadinRanks=saved
        end
    end
    detected=best>0 and trees[class][index] or nil
    points=best>0 and pts or nil
    -- Talents that change a score, for when that spec is not the one in use.
    if settings and not committed.incomplete and next(learned) then
        if detected=="Holy" then settings.illumination=illumination end
        if detected=="Protection" then settings.anticipation=learned.Anticipation or 0 end
    end
    if detected~="Holy" and settings and settings.illumination then illumination=settings.illumination end
    playing=index
    if settings and trees[class][settings.override] then index=settings.override; mode="Manual" end
    role=roles[class][index]
    resolveHoly()
    if G.gearChanged then G.gearChanged() end
end
local guideAliases={["Farming Tank"]="Protection",["Feral Combat"]="Feral DPS",["Feral Bear"]="Feral Tank"}
local guideFor, ranks
-- Item ID to its place on the pre-raid list, read through OneForAll's public API.
function G.preRaidList()
    local api=OneForAll_API
    if not index or type(api)~="table" or type(api.GetBisList)~="function" then return end
    local spec=trees[class][index]
    spec=guideAliases[spec] or spec
    if guideFor~=class..spec then
        guideFor,ranks=class..spec,nil
        local ok,slots=pcall(api.GetBisList,class,spec,"preraid")
        if ok and type(slots)=="table" then
            ranks={}
            for _,items in pairs(slots) do
                for i,id in ipairs(items) do ranks[id]=math.min(ranks[id] or i,i) end
            end
        end
    end
    return ranks,spec
end
function G.preRaidRank(link)
    local list,spec=G.preRaidList()
    if list then return list[tonumber(link:match("item:(%d+)"))],spec end
end
function G.title()
    if not index then return end
    return trees[class][index].." "..class:sub(1,1)..class:sub(2):lower(),mode,role
end
function G.choices()
    local list={{0,"Automatic"}}
    for i,n in ipairs(trees[class] or {}) do list[#list+1]={i,n} end
    -- Keep saved Farming Tank index 4, but present DPS before farming.
    if class=="PALADIN" then list[5],list[6]=list[6],list[5] end
    return list
end
function G.shoppingFilters()
    if not settings or not index then return end
    settings.shopping=settings.shopping or {}
    settings.shopping[index]=settings.shopping[index] or {gold=20,percent=2}
    local f=settings.shopping[index]
    if G.shockadin() then
        f.preset="pve_dps"
        f.target=f.target or "dungeon"
        f.seal=f.seal or "righteousness"
        f.caps=f.caps or {}
    end
    return f
end
-- Keep explicit pre-upgrade preferences. Automatic uses the existing Smart Value formula.
G.rankModes={{"smart","Automatic"},{"gain","Biggest Upgrade"},{"value","Upgrade per Gold"}}
function G.rankMode(f)
    local mode=f.ranking or (f.value==true and "value" or f.value==false and "gain" or "smart")
    for _,v in ipairs(G.rankModes) do if v[1]==mode then return mode,v[2] end end
    return "smart","Automatic"
end
function G.activePreset()
    if G.shockadin() then return "pve_dps","Shockadin DPS" end
    if holy then return holy.key,holy.label end
    return index and trees[class][index]
end
-- Level 60 / trained weapon. Dungeon (+2) melee misses are not confirmed.
local targets={world={5,4},dungeon={nil,6},raid={8,17}}
function G.hitTargets()
    local f=G.shoppingFilters()
    local defaults=read(UnitLevel,"player")==60 and targets[f.target] or {}
    local custom=f.caps[f.target] or {}
    return custom.melee or defaults[1],custom.spell or defaults[2]
end
-- Assumed interval between successful Holy Light casts during sustained combat.
function G.holyLightInterval()
    if class~="PALADIN" or not index then return end
    local filters=G.shoppingFilters()
    return filters and filters.holyLightSeconds or (role=="Healer" and 20 or 0)
end
function G.selection() return settings and settings.override or 0 end
function G.select(i)
    if settings and (i==0 or trees[class][i]) then settings.override=i~=0 and i or nil; G.refresh(committed) end
end
-- ------------------------------------------------------ gear to compare with
-- A spec you are not playing has gear of its own. Its equipment set is that gear, or
-- else what you wore in your last fight with those talents.
local gear={revision=0,sets={},made={}}
local setWords={Holy={"holy"},Protection={"prot"},Retribution={"ret"},["Farming Tank"]={"farm","aoe"},Shockadin={"shock"}}
local roleWords={Healer={"heal"},Tank={"tank"},Melee={"dps","melee"},Ranged={"dps","ranged"},Caster={"dps","caster"},Hybrid={"shock"}}
local function fits(name,i)
    name=name:lower()
    for _,word in ipairs(setWords[trees[class][i]] or {trees[class][i]:lower()}) do if name:find(word,1,true) then return 3 end end
    for _,word in ipairs(roleWords[roles[class][i]] or {}) do if name:find(word,1,true) then return 1 end end
    return 0
end
local function itemOf(link) return type(link)=="string" and tonumber(link:match("item:(%d+)")) or nil end
local function wornLink(slot)
    local link=read(GetInventoryItemLink,"player",slot)
    return type(link)=="string" and link or nil
end
-- Real links of everything you carry or have in the bank, by item ID.
local function belongings()
    if gear.links then return gear.links end
    local out={}
    local function add(link) local id=itemOf(link); if id and not out[id] then out[id]=link end end
    for slot=1,18 do add(wornLink(slot)) end
    local api=C_Container
    if api and api.GetContainerNumSlots then
        for bag=0,NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
            for slot=1,read(api.GetContainerNumSlots,bag) or 0 do add(read(api.GetContainerItemLink,bag,slot)) end
        end
    end
    local bank=ForeverQOLDB and ForeverQOLDB.bankGear
    local guid=read(UnitGUID,"player")
    for _,seen in ipairs({type(bank)=="table" and guid and bank[guid] or false,type(bank)=="table" and bank.account or false}) do
        for _,link in ipairs(type(seen)=="table" and type(seen.items)=="table" and seen.items or {}) do add(link) end
    end
    gear.links=out
    return out
end
local function equipmentSets()
    if gear.list then return gear.list end
    local api,out=C_EquipmentSet,{}
    for _,id in ipairs(api and read(api.GetEquipmentSetIDs) or {}) do
        local ok,name,_,_,on=pcall(api.GetEquipmentSetInfo,id)
        if ok and public(name) and type(name)=="string" then out[#out+1]={id=id,name=name,on=public(on) and on==true} end
    end
    gear.list=out
    return out
end
local function readSet(set)
    local links,gone={},0
    local ids,skipped=read(C_EquipmentSet.GetItemIDs,set.id) or {},read(C_EquipmentSet.GetIgnoredSlots,set.id) or {}
    local have=belongings()
    local count=C_Item and C_Item.GetItemCount or GetItemCount
    for slot=1,18 do
        local id=ids[slot]
        if skipped[slot] then links[slot]=wornLink(slot)
        elseif type(id)=="number" and id>1 then
            local link=have[id]
            if not link then
                -- In a bank that was not opened yet, or sold.
                local ok,n=pcall(count,id,true,false,true,true)
                if not ok or not public(n) or type(n)~="number" or n>0 then link="item:"..id else gone=gone+1 end
            end
            links[slot]=link
        end
    end
    return links,gone
end
-- The set that belongs to a spec: the one picked by hand, or the best name.
local function matchingSet(i)
    local best,points
    for _,set in ipairs(equipmentSets()) do
        local n=fits(set.name,i)
        if n>0 and (not points or n>points) then
            -- A set named after another spec is not a set for this one.
            local other=0
            for k in ipairs(trees[class]) do if k~=i then other=math.max(other,fits(set.name,k)) end end
            if n==3 or other<3 then best,points=set,n end
        end
    end
    return best
end
local function compareChoice(i) return settings and type(settings.compare)=="table" and settings.compare[i] or "auto" end
-- What a spec is compared with. Nothing means the gear you are wearing.
local function baseline(i)
    if gear.worn or not i or not settings then return end
    local made=gear.made[i]
    if made~=nil then return made or nil end
    local pick,set,fought=compareChoice(i),nil,settings.fought and settings.fought[i]
    if pick:sub(1,4)=="set:" then
        for _,s in ipairs(equipmentSets()) do if s.name==pick:sub(5) then set=s end end
        if not set then pick="auto" end
    end
    if pick=="auto" then
        local own=matchingSet(i)
        local mine=i==playing or i==4 and class=="PALADIN" and playing==2
        if mine then
            -- You play this spec, so what you wear counts, unless that is another set.
            local other
            for _,s in ipairs(equipmentSets()) do if s.on and s~=own then other=true end end
            if own and not own.on and other then set=own end
        elseif own then set=own
        elseif fought then pick="fought" end
    end
    local out=false
    if set and not set.on then
        local links,gone=readSet(set)
        out={links=links,label=set.name.." set",gone=gone,set=set.name}
    elseif set then out={label=set.name.." set",set=set.name,gone=0}
    elseif pick=="fought" and fought then out={links=fought,label="last "..trees[class][i].." gear",gone=0} end
    gear.made[i]=out
    return out or nil
end
function G.worn(slot)
    local b=baseline(index)
    if b and b.links then return b.links[slot] end
    return GetInventoryItemLink("player",slot)
end
-- Its name, when that is not simply what you are wearing. The second value counts
-- pieces of the set that you no longer have.
function G.comparison(i)
    local b=baseline(i or index)
    if b then return b.links and b.label or nil,b.gone,b.label end
end
function G.gearTag() return (index or 0)..(gear.worn and "w" or "")..":"..gear.revision..":" end
local function gearChanged()
    gear.revision=gear.revision+1
    gear.links,gear.list,gear.made=nil,nil,{}
end
G.gearChanged=gearChanged
local function finish(restore,ok,...)
    restore()
    if ok then return ... end
    -- Report a problem once. An error for every tooltip would not help anyone.
    if not gear.failed then gear.failed=true; geterrorhandler()(...) end
end
-- Runs one calculation as another spec. fn must not yield.
function G.asProfile(i,fn,...)
    if not index or i==index or not trees[class] or not trees[class][i] then return fn(...) end
    local a,b,c,d,e=index,role,holy,weightKey,mode
    index,role=i,roles[class][i]
    resolveHoly()
    return finish(function() index,role,holy,weightKey,mode=a,b,c,d,e end,pcall(fn,...))
end
-- The same for the gear you are wearing, whatever the profile compares with.
function G.asWorn(fn,...)
    gear.worn=true
    return finish(function() gear.worn=nil end,pcall(fn,...))
end
-- Your other specs that have gear of their own.
function G.otherProfiles()
    local out={}
    for i,name in ipairs(trees[class] or {}) do
        if index and i~=index then
            local b=baseline(i)
            local farm=name=="Farming Tank"
            -- The farming profile has no gear of its own unless a set is named after it.
            if (b or i==playing) and not (farm and not (b and b.set and fits(b.set,i)==3)) then out[#out+1]={i,name} end
        end
    end
    return out
end
function G.compareChoices()
    local list={{"auto","Automatic"},{"worn","What I am wearing"}}
    for _,set in ipairs(equipmentSets()) do list[#list+1]={"set:"..set.name,"Set: "..set.name} end
    if settings and settings.fought and settings.fought[index] then list[#list+1]={"fought","Worn in my last fight as "..trees[class][index]} end
    return list
end
function G.compareSelection()
    local pick=compareChoice(index)
    local _,_,label=G.comparison()
    return pick,"Compare: "..(label or "worn gear")..(pick=="auto" and " (auto)" or "")
end
function G.compareWith(pick)
    if not settings or not index then return end
    settings.compare=type(settings.compare)=="table" and settings.compare or {}
    settings.compare[index]=pick~="auto" and pick or nil
    gearChanged()
    G.refresh(committed)
end
-- One menu for the profile and the gear it is compared with.
function G.profileMenu(owner,changed)
    ForeverQOLMenu(owner,function(_,root)
        root:CreateTitle("Show upgrades for")
        for _,c in ipairs(G.choices()) do
            root:CreateButton(c[2]..(c[1]==G.selection() and "  |cff66ddff(selected)|r" or ""),function() G.select(c[1]); changed() end)
        end
        root:CreateDivider()
        root:CreateTitle("Compare "..(trees[class] and trees[class][index] or "it").." with")
        local pick=G.compareSelection()
        for _,c in ipairs(G.compareChoices()) do
            root:CreateButton(c[2]..(c[1]==pick and "  |cff66ddff(selected)|r" or ""),function() G.compareWith(c[1]); changed() end)
        end
    end)
end
-- What you fight in is the gear of the spec you play.
local lastFight=0
local function rememberFight()
    if not settings or not playing or not detected or committed and committed.incomplete then return end
    if GetTime()-lastFight<20 then return end
    lastFight=GetTime()
    local links,n={},0
    for slot=1,18 do links[slot]=wornLink(slot); if links[slot] then n=n+1 end end
    if n<8 then return end
    settings.fought=type(settings.fought)=="table" and settings.fought or {}
    settings.fought[playing]=links
    gear.made[playing]=nil
end
local gearEvents=CreateFrame("Frame")
gearEvents:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_REGEN_DISABLED" then rememberFight(); return end
    gearChanged()
    if event=="EQUIPMENT_SETS_CHANGED" and G.invalidateItems then G.invalidateItems() end
end)
for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_LOGIN","PLAYER_EQUIPMENT_CHANGED","EQUIPMENT_SETS_CHANGED","EQUIPMENT_SWAP_FINISHED","BAG_UPDATE_DELAYED","PLAYERBANKSLOTS_CHANGED","BANKFRAME_CLOSED"}) do
    pcall(gearEvents.RegisterEvent,gearEvents,event)
end
local generic={genericCrit={"crit","spellCrit"},genericHit={"hit","spellHit"},genericHaste={"haste","spellHaste"}}
function G.weight(stat)
    if not index then return 0 end
    local edits=settings and settings.weights[weightKey]
    if edits and edits[stat]~=nil then return edits[stat] end
    if G.shockadin() then
        if stat=="intellect" and (detected=="Shockadin" and next(learned) or settings and settings.shockadinRanks) then
            return base.Hybrid.intellect+.12*(math.min(5,G.talent("Champion of the Light"))-3)
        end
        return base.Hybrid[stat] or 0
    end
    if generic[stat] then return math.max(G.weight(generic[stat][1]),G.weight(generic[stat][2])) end
    if stat=="rangedCrit" or stat=="rangedHit" then
        return role=="Ranged" and G.weight(stat=="rangedCrit" and "crit" or "hit") or 0
    end
    if stat=="holyDamage" then return class=="PALADIN" and G.weight("damage") or 0 end
    local value=tune[class][index][stat] or base[role][stat] or 0
    if holy and holy[stat]~=nil then return holy[stat] end
    return value
end
-- Below this skill every Defense point also takes .04% off the chance to be
-- critically hit, worth about as much as .04% dodge. An edited weight is final.
function G.defenseGoal()
    if role~="Tank" then return end
    local edits=settings and settings.weights[weightKey]
    if edits and edits.defense~=nil then return end
    return (read(UnitLevel,"player") or 60)*5+140,.5
end
function G.weightDetails()
    local edits=settings and settings.weights[weightKey]
    return edits and next(edits)~=nil or false, holy and holy.ranks or nil
end
function G.setWeight(stat,value)
    if not settings or not index or not value or value~=value or math.abs(value)>10000 then return end
    local edits=settings.weights[weightKey] or {}
    settings.weights[weightKey]=edits
    edits[stat]=value
end
function G.reset() if settings and index then settings.weights[weightKey]=nil end end
local events=CreateFrame("Frame")
-- During a loadout swap the client may briefly expose the previous or a partial tree.
local generation=0
local function signature(s)
    local list={table.concat(s.points,"/"),tostring(s.config),tostring(s.group)}
    for key,n in pairs(s.ranks) do list[#list+1]=key.."="..n end
    table.sort(list)
    return table.concat(list,"|")
end
events:SetScript("OnEvent",function(_,event)
    generation=generation+1
    local ticket=generation
    class=select(2,UnitClass("player"))
    local previous
    local function poll(attempt)
        if ticket~=generation or not trees[class] then return end
        if class~="PALADIN" then G.refresh(); return end
        local s=distribution()
        local key=signature(s)
        local swapping=event=="ACTIVE_TALENT_GROUP_CHANGED" or event=="PLAYER_SPECIALIZATION_CHANGED"
            or event=="ACTIVE_PLAYER_SPECIALIZATION_CHANGED"
        local stale=swapping and committed and signature(committed)==key
        if not stale and not s.incomplete and math.max(unpack(s.points))>0 and key==previous then
            G.refresh(s)
            return
        end
        if attempt<10 then
            previous=key
            C_Timer.After(.2,function() poll(attempt+1) end)
        elseif not s.incomplete and key==previous and math.max(unpack(s.points))==0 and not stale then
            G.refresh(s)
        elseif not committed then
            -- Make manual selection available without recording partial totals.
            G.refresh({points={0,0,0},ranks={},incomplete=true})
        end
    end
    C_Timer.After(.1,function() poll(1) end)
end)
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_LEVEL_UP","PLAYER_ENTERING_WORLD","PLAYER_TALENT_UPDATE","CHARACTER_POINTS_CHANGED",
    "TRAIT_CONFIG_UPDATED","TRAIT_CONFIG_LIST_UPDATED","PLAYER_SPECIALIZATION_CHANGED","ACTIVE_PLAYER_SPECIALIZATION_CHANGED","ACTIVE_TALENT_GROUP_CHANGED","PLAYER_ROLES_ASSIGNED"}) do pcall(events.RegisterEvent,events,event) end

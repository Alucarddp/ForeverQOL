-- One hardware scroll per blessing. Secure bindings are removed in combat.
local families={
    fortitude={1243,1244,1245,2791,10937,10938,21562,21564},
    spirit={14752,14818,14819,27841,27681},
    shadow={976,10957,10958,27683},
    wisdom={19742,19850,19852,19853,19854,25290,25894,25918},
    might={19740,19834,19835,19836,19837,19838,25291,25782,25916},
    kings={20217,25898},
    fury={25780},
}
local names={}
local button=CreateFrame("Button","ForeverQOLPartyBlessing",UIParent,
    "SecureActionButtonTemplate,SecureHandlerStateTemplate")
button:SetSize(1,1); button:SetPoint("BOTTOMLEFT")
button:RegisterForClicks("AnyUp","AnyDown")
button:SetAttribute("useOnKeyDown",true)
button:SetAttribute("type","macro")
local binding=[[
    self:ClearBindings()
    if self:GetAttribute("state-combat") == "out" and self:GetAttribute("ready") then
        self:SetBindingClick(false,"MOUSEWHEELUP",self:GetName(),"LeftButton")
    end
]]
button:SetAttribute("_onstate-combat",binding)
local display=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
ForeverQOLStylePanel(display)
display:SetSize(1,1); display:SetPoint("TOP",UIParent,"TOP",0,-190)
display:SetMovable(true)
display:SetClampedToScreen(true)
display:EnableMouse(true)
display:RegisterForDrag("LeftButton")
local moving=false
local docked
local function geometry(object,name)
    local ok,value=pcall(object[name],object)
    if ok and (not issecretvalue or not issecretvalue(value)) and type(value)=="number" then return value end
end
-- How far the FQ bar reaches down from the top of the screen, 0 without the bar.
local function barDepth()
    local bar=ForeverQOLStatusBar
    if not bar or not bar:IsShown() then return 0 end
    return bar.depth or geometry(bar,"GetHeight") or 0
end
-- On the bar, or so close below it that the two get in each other's way.
local function touchesBar()
    local depth=barDepth()
    if depth==0 then return false end
    local bar=ForeverQOLStatusBar
    local top,left,right=geometry(display,"GetTop"),geometry(display,"GetLeft"),geometry(display,"GetRight")
    local barTop,barLeft,barRight=geometry(bar,"GetTop"),geometry(bar,"GetLeft"),geometry(bar,"GetRight")
    if not (top and left and right and barTop and barLeft and barRight) then return false end
    return top>barTop-depth-24 and right>barLeft and left<barRight
end
-- Dropped on or right below the bar the reminder hangs under it, centred, and
-- follows when rows are added to the bar. Anywhere else it stays where it is.
local function place()
    if moving or not ForeverQOLDB then return end
    local saved=ForeverQOLDB.blessingReminderPosition
    if not (saved and saved.dock) then
        docked=nil
        if not touchesBar() then return end
        saved={point="TOP",relativePoint="TOP",x=0,y=-32,dock=true}
        ForeverQOLDB.blessingReminderPosition=saved
    end
    local offset=barDepth()+8
    if docked==offset then return end
    docked=offset
    display:ClearAllPoints(); display:SetPoint("TOP",UIParent,"TOP",0,-offset)
end
local function stopMoving()
    if not moving then return end
    display:StopMovingOrSizing(); moving=false
    if ForeverQOLDB then
        local point,_,relativePoint,x,y=display:GetPoint()
        ForeverQOLDB.blessingReminderPosition={point=point,relativePoint=relativePoint,x=x,y=y}
        docked=nil
        place()
    end
end
display:SetScript("OnDragStart",function()
    if IsShiftKeyDown() then moving=true; display:StartMoving() end
end)
display:SetScript("OnDragStop",stopMoving)
display:SetScript("OnHide",stopMoving)
local label=display:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontBody")
local spells=display:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontBody")
label:SetPoint("TOPLEFT",6,-4)
spells:SetPoint("TOPLEFT",label,"TOPRIGHT",14,0)
spells:SetJustifyH("LEFT"); spells:SetJustifyV("TOP"); spells:SetTextColor(1,.84,.51)
spells:SetWordWrap(false); label:SetWordWrap(false)
label:SetJustifyH("LEFT"); label:SetJustifyV("TOP"); label:SetTextColor(.94,.95,1)
display:Hide()
local frame=CreateFrame("Frame")
local initialized,dirty,lastMacro=false,true,nil
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(func,...)
    if type(func)~="function" then return end
    local ok,value=pcall(func,...)
    if ok and public(value) then return value end
end
local nameCache,availableCache,rankCache={},{},{}
local freeCache,freeAt
local function invalidateSpells() nameCache,availableCache,rankCache,freeCache={},{},{},nil end
local function spellName(id)
    if nameCache[id]~=nil then return nameCache[id] or nil end
    local value=read(C_Spell and C_Spell.GetSpellInfo or GetSpellInfo,id)
    local name=type(value)=="table" and value.name or type(value)=="string" and value or nil
    if not public(name) or type(name)~="string" then return end
    nameCache[id]=name
    return name
end
local manaClasses={PALADIN=true,PRIEST=true,MAGE=true,WARLOCK=true,DRUID=true,SHAMAN=true,HUNTER=true}
local function manaCapacity(unit)
    -- Class recognition comes first: Forever can report a readable zero mana pool
    -- for another player. Shamans and the other mana classes still need Wisdom.
    local ok,_,class=pcall(UnitClass,unit)
    if ok and public(class) and type(class)=="string" then
        if manaClasses[class] then return 1 end
        if class=="WARRIOR" or class=="ROGUE" then return 0 end
    end
    local mana=read(UnitPowerMax,unit,0)
    if type(mana)=="number" then return mana end
end
local function queryAvailable(family)
    -- Normal name-based casting uses the highest learned rank. Greater Blessings
    -- cost a reagent and are chosen in greater(), only when they are free.
    local id=families[family][1]
    local name=spellName(id)
    if not name or not public(name) then return end
    for _,spell in ipairs(families[family]) do
        if spell~=25894 and spell~=25918 and spell~=25782 and spell~=25916 and spell~=25898 then
            for _,getter in ipairs({IsSpellKnown or false,IsPlayerSpell or false,
                IsSpellKnownOrOverridesKnown or false,C_SpellBook and C_SpellBook.IsSpellKnown or false}) do
                local known=read(getter,spell)
                if known==true or known==1 then return name end
            end
            if C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank then
                local known=read(C_SpellBook.IsSpellInSpellBook,spell,Enum.SpellBookSpellBank.Player,true)
                if known==true or known==1 then return name end
            end
        end
    end
    if C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
        local slot=read(C_SpellBook.FindSpellBookSlotForSpell,name)
        if type(slot)=="number" and slot>0 then return name end
    end
end
-- Only static spellbook information is cached, never aura state or ownership.
local function available(family)
    if availableCache[family]==nil then availableCache[family]=queryAvailable(family) or false end
    return availableCache[family] or nil
end
-- Normal blessings only. Classic buff ranks permit recipients up to ten levels
-- below the rank's training level; verify this rule if Forever changes spell data.
local rankData={
    fortitude={{1243,1},{1244,12},{1245,24},{2791,36},{10937,48},{10938,60}},
    spirit={{14752,30},{14818,40},{14819,50},{27841,60}},
    shadow={{976,30},{10957,42},{10958,56}},
    might={{19740,4},{19834,12},{19835,22},{19836,32},{19837,42},{19838,52},{25291,60}},
    wisdom={{19742,14},{19850,24},{19852,34},{19853,44},{19854,54},{25290,60}},
    kings={{20217,20}},
}
local function learnedRank(id)
    for _,getter in ipairs({IsSpellKnown or false,IsPlayerSpell or false,
        IsSpellKnownOrOverridesKnown or false,C_SpellBook and C_SpellBook.IsSpellKnown or false}) do
        local known=read(getter,id)
        if known==true or known==1 then return true end
    end
    if C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank then
        local known=read(C_SpellBook.IsSpellInSpellBook,id,Enum.SpellBookSpellBank.Player,true)
        if known==true or known==1 then return true end
    end
    if C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
        local slot=read(C_SpellBook.FindSpellBookSlotForSpell,id,false,false,false,false)
        if type(slot)=="number" and slot>0 then return true end
    end
    return false
end
local function queryRankedBlessing(family,level)
    local ranks=rankData[family]
    for index=#ranks,1,-1 do
        local id,trainingLevel=ranks[index][1],ranks[index][2]
        local clientLevel=read(C_Spell and C_Spell.GetSpellLevelLearned or GetSpellLevelLearned,id)
        if type(clientLevel)=="number" and clientLevel>0 then trainingLevel=clientLevel end
        if level>=math.max(1,trainingLevel-10) and learnedRank(id) then
            local name=spellName(id)
            if public(name) and type(name)=="string" and name~="" then
                if family=="kings" then return name,id end
                local rank=read(C_Spell and C_Spell.GetSpellSubtext or GetSpellSubtext,id)
                if type(rank)~="string" or rank=="" then
                    local locale=GetLocale and GetLocale()
                    if locale=="enUS" or locale=="enGB" then rank="Rank "..index else return end
                end
                return name.."("..rank..")",id
            end
        end
    end
end
local function rankedBlessing(family,level)
    local cache=rankCache[family]
    if not cache then cache={}; rankCache[family]=cache end
    local saved=cache[level]
    if not saved then
        local spell,id=queryRankedBlessing(family,level)
        saved={spell,id}; cache[level]=saved
    end
    return saved[1],saved[2]
end
function ForeverQOLKnowsBlessing(family) return rankedBlessing(family,100)~=nil end
local hasBlessing,needsBlessing
-- Someone outside the group who already has the chosen blessing from another Paladin:
-- offer the next useful one they miss. Never swaps a blessing of our own.
local casters={PRIEST=true,MAGE=true,WARLOCK=true}
local function stranger(unit)
    if unit=="player" or type(unit)~="string" or unit:match("^party%d$") then return false end
    for _,fn in ipairs({UnitInParty or false,UnitInRaid or false}) do
        local ok,value=pcall(fn,unit)
        if not ok or not public(value) or value then return false end
    end
    return read(UnitIsUnit,unit,"player")==false
end
local function complement(unit,level,casterClass)
    local missing={}
    for _,family in ipairs({"wisdom","kings","might"}) do
        local present,mine=hasBlessing(unit,family)
        if present==nil or present and mine==nil then return end
        if present and mine then
            local spell,id=rankedBlessing(family,level)
            if spell and needsBlessing(unit,family,id,casterClass)==true then return spell,family,id end
            return
        end
        missing[family]=not present
    end
    local ok,_,class=pcall(UnitClass,unit)
    if not ok or not public(class) then return end
    local order=casters[class] and {"wisdom","kings"} or (class=="WARRIOR" or class=="ROGUE") and {"might","kings"} or {"wisdom","kings","might"}
    for _,family in ipairs(order) do
        if missing[family] then
            local spell,id=rankedBlessing(family,level)
            if spell then return spell,family,id end
        end
    end
end
-- Greater Blessings last longer and reach everyone of that class in the group, but
-- need a Symbol of Kings. The Legacy perk Reagent Economy makes them free.
local REAGENT_ECONOMY,SYMBOL=1225503,21177
-- id, trained at level, normal rank of the same strength
local greaterData={
    might={{25916,60,7},{25782,52,6}},
    wisdom={{25918,60,6},{25894,54,5}},
    kings={{25898,60,1}},
}
local function greaterFree()
    local now=GetTime()
    if freeCache~=nil and now-freeAt<5 then return freeCache end
    freeAt,freeCache=now,learnedRank(REAGENT_ECONOMY)
    if not freeCache then
        -- Castable without a single Symbol in the bags: also free.
        local count=read(C_Item and C_Item.GetItemCount or GetItemCount,SYMBOL)
        local usable=C_Spell and C_Spell.IsSpellUsable or IsUsableSpell
        if count==0 and learnedRank(25898) then freeCache=read(usable,25898)==true end
    end
    return freeCache
end
local function sameUnit(a,b) return a==b or read(UnitIsUnit,a,b)==true end
-- Everyone in the party or raid, yourself first and only once. The second value is
-- your own raid unit. Kept for one frame, because a raid asks for it often.
local group={}
local function groupUnits()
    local now=GetTime()
    if group.at==now then return group.units,group.own end
    local out,own={"player"},nil
    if read(IsInRaid)==true then
        for i=1,math.min(40,read(GetNumGroupMembers) or 40) do
            local unit="raid"..i
            if read(UnitExists,unit) then
                if read(UnitIsUnit,unit,"player")==true then own=unit else out[#out+1]=unit end
            end
        end
    else for i=1,4 do if read(UnitExists,"party"..i) then out[#out+1]="party"..i end end end
    group={at=now,units=out,own=own}
    return out,own
end
ForeverQOLGroupUnits=groupUnits
-- Who of the group has this class. Nil when a class cannot be read.
local function sameClass(class)
    local units=groupUnits()
    if not group.classes then
        group.classes={}
        for _,unit in ipairs(units) do
            local ok,_,c=pcall(UnitClass,unit)
            if not ok or not public(c) or type(c)~="string" then group.classes=false; break end
            group.classes[c]=group.classes[c] or {}
            table.insert(group.classes[c],unit)
        end
    end
    return group.classes and (group.classes[class] or {})
end
-- Buffs of someone far away are not known, which would look like missing ones.
ForeverQOLCanCheckBuffs=function(unit)
    return read(UnitExists,unit) and read(UnitIsConnected,unit)~=false
        and not read(UnitIsDeadOrGhost,unit) and read(UnitIsVisible,unit)~=false and true or false
end
-- The Greater version of this blessing for someone in the group, or nil.
local function greater(unit,family,id)
    local ranks=greaterData[family]
    if not ranks or not ForeverQOLDB or ForeverQOLDB.greaterBlessings==false or not greaterFree() then return end
    -- It cannot be cast on anyone outside the group.
    if not (sameUnit(unit,"player") or read(UnitInParty,unit) or read(UnitInRaid,unit)) then return end
    local ok,_,class=pcall(UnitClass,unit)
    local level=read(UnitLevel,unit)
    if not ok or not public(class) or type(class)~="string" or type(level)~="number" then return end
    -- It replaces our blessing on everyone of this class, so all must want the same one.
    local get=ForeverQOLGetBuffAssignment
    local mode=get and get(unit) or "auto"
    local others=sameClass(class)
    if not others then return end
    for _,other in ipairs(others) do
        if not sameUnit(other,unit) then
            if (get and get(other) or "auto")~=mode then return end
            -- Without an assignment, do not take away what they have from us now.
            for kind in pairs(mode=="auto" and greaterData or {}) do
                if kind~=family then
                    local present,mine=hasBlessing(other,kind)
                    if present==nil or present and mine~=false then return end
                end
            end
        end
    end
    local normal
    for rank,data in ipairs(rankData[family]) do if data[1]==id then normal=rank end end
    for _,data in ipairs(ranks) do
        local spell,trained,strength=data[1],data[2],data[3]
        local learned=read(C_Spell and C_Spell.GetSpellLevelLearned or GetSpellLevelLearned,spell)
        if type(learned)=="number" and learned>0 then trained=learned end
        if normal and strength>=normal and level>=math.max(1,trained-10) and learnedRank(spell) then
            local name=spellName(spell)
            if name and name~="" then return name,spell end
        end
    end
end
local function pickForUnit(unit)
    if InCombatLockdown() then return end
    local level=read(UnitLevel,unit)
    if type(level)~="number" or level<1 then return end
    local _,casterClass=UnitClass("player")
    local assignment=ForeverQOLGetBuffAssignment and ForeverQOLGetBuffAssignment(unit) or "auto"
    if assignment~="auto" and ForeverQOLAssignedBuffFamilies then
        local assigned=ForeverQOLAssignedBuffFamilies(assignment)
        if assigned then
            for _,family in ipairs(assigned) do
                local spell,id=rankedBlessing(family,level)
                if spell then
                    local needed=needsBlessing(unit,family,id,casterClass)
                    if needed==true then return spell,family,id end
                    if needed==nil then return end
                    if public(casterClass) and casterClass=="PALADIN" and stranger(unit) then return complement(unit,level,casterClass) end
                end
            end
            return
        end
    end
    if public(casterClass) and casterClass=="PRIEST" then
        local order={"fortitude"}
        local mana=manaCapacity(unit)
        if type(mana)=="number" and mana>0 then order[#order+1]="spirit" end
        order[#order+1]="shadow"
        for _,family in ipairs(order) do
            local spell,id=rankedBlessing(family,level)
            if spell then
                local needed=needsBlessing(unit,family,id,casterClass)
                if needed==true then return spell,family,id end
                if needed==nil then return end
            end
        end
        return
    end
    -- Prefer Might on Rogues; complement another paladin's Might with Kings.
    -- Preserve our own blessing so repeated scrolls cannot alternate the two.
    local ok,_,class=pcall(UnitClass,unit)
    if ok and public(class) and class=="ROGUE" then
        local might,mightMine=hasBlessing(unit,"might")
        local kings,kingsMine=hasBlessing(unit,"kings")
        local family="might"
        if might==true then
            if mightMine==true then family="might"
            elseif kingsMine==true then family="kings"
            elseif mightMine==false and kings==false then family="kings"
            else return end
        elseif might~=false then return end
        local spell,id=rankedBlessing(family,level)
        if spell then return spell,family,id end
        return
    end
    local mana=manaCapacity(unit)
    if type(mana)~="number" then return end
    local wisdom,wisdomMine=hasBlessing(unit,"wisdom")
    local kings,kingsMine=hasBlessing(unit,"kings")
    -- One paladin cannot keep both blessings on a recipient. Never endlessly
    -- alternate our own blessing, or replace a blessing with unreadable ownership.
    if wisdomMine==true or kingsMine==true then
        local family=wisdomMine==true and "wisdom" or "kings"
        local spell,id=rankedBlessing(family,level)
        if spell then return spell,family,id end
        return
    end
    if wisdom==true and kings==true then return end
    if wisdom==true then
        if wisdomMine~=false or kings~=false then return end
        local spell,id=rankedBlessing("kings",level)
        if spell then return spell,"kings",id end
        return
    elseif kings==true then
        if kingsMine~=false or wisdom~=false or mana<=0 then return end
        local spell,id=rankedBlessing("wisdom",level)
        if spell then return spell,"wisdom",id end
        return
    end
    if wisdom==nil or kings==nil then return end
    local order=mana>0 and {"wisdom","kings","might"} or {"kings","might","wisdom"}
    for _,family in ipairs(order) do
        local spell,id=rankedBlessing(family,level)
        if spell then return spell,family,id end
    end
end
local function chooseForUnit(unit)
    local spell,family,id=pickForUnit(unit)
    if spell then
        local long,longID=greater(unit,family,id)
        if long then return long,family,longID end
    end
    return spell,family,id
end
local function ownedByPlayer(source,fromPlayer)
    -- The flag means "from a player", also another one. Only its "no" is certain.
    -- Never infer ownership from a missing caster or from restricted fields.
    if public(fromPlayer) and fromPlayer==false then return false end
    if not public(source) or type(source)~="string" then return nil end
    if source=="player" then return true end
    local same=read(UnitIsUnit,source,"player")
    if same==true or same==1 then return true end
    if same==false or same==0 then return false end
end
hasBlessing=function(unit,family)
    if InCombatLockdown() then return nil end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and read(C_Secrets.ShouldAurasBeSecret)~=false then return nil end
    -- A direct name lookup avoids unrelated restricted auras breaking a scan.
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local checked={}
        local complete=true
        for _,id in ipairs(families[family]) do
            local name=spellName(id)
            if public(name) and type(name)=="string" and not checked[name] then
                checked[name]=true
                -- This filter returns our own casts only.
                local asked,own=pcall(C_UnitAuras.GetAuraDataBySpellName,unit,name,"HELPFUL|PLAYER")
                if asked and public(own) and type(own)=="table" and public(own.name) and own.name==name then return true,true,own end
                local others=asked and public(own) and own==nil
                local ok,aura=pcall(C_UnitAuras.GetAuraDataBySpellName,unit,name,"HELPFUL")
                if not ok or not public(aura) then complete=false
                elseif aura then
                    -- Do not mistake another paladin's Kings for Wisdom if this
                    -- client's name lookup returns an overridden aura.
                    if type(aura)=="table" and public(aura.name) and type(aura.name)=="string" then
                        if aura.name==name then
                            if others then return true,false,aura end
                            return true,ownedByPlayer(aura.sourceUnit,aura.isFromPlayerOrPlayerPet),aura
                        end
                    else return true,nil end
                end
            end
        end
        if complete and next(checked) then return false end
    end
    local wanted={}
    local restricted=false
    for _,id in ipairs(families[family]) do wanted[id]=true end
    for i=1,80 do
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok,aura=pcall(C_UnitAuras.GetAuraDataByIndex,unit,i,"HELPFUL")
            if not ok or not public(aura) then return nil end
            if not aura then
                if restricted then return nil end
                return false
            end
            local readableID,readableName=public(aura.spellId),public(aura.name)
            if (readableID and wanted[aura.spellId]) or (readableName and aura.name==names[family]) then return true,ownedByPlayer(aura.sourceUnit,aura.isFromPlayerOrPlayerPet),aura end
            if not readableID or not readableName then restricted=true end
        elseif UnitBuff then
            local ok,name,icon,count,dispel,duration,expiration,source,stealable,nameplate,spellId=pcall(UnitBuff,unit,i)
            if not ok then return nil end
            local readableName,readableID=public(name),public(spellId)
            if readableName and not name then
                if restricted then return nil end
                return false
            end
            if (readableID and wanted[spellId]) or (readableName and name==names[family]) then return true,ownedByPlayer(source),{spellId=spellId,duration=duration,expirationTime=expiration} end
            if not readableID or not readableName then restricted=true end
        else return nil end
    end
    return nil
end
local buffRanks={}
for family,ranks in pairs(rankData) do
    buffRanks[family]={}
    for rank,data in ipairs(ranks) do buffRanks[family][data[1]]=rank end
end
-- Prayer versions grant the same rank as these normal single-target buffs.
buffRanks.fortitude[21562]=5; buffRanks.fortitude[21564]=6
buffRanks.spirit[27681]=4; buffRanks.shadow[27683]=3
for family,ranks in pairs(greaterData) do
    for _,data in ipairs(ranks) do buffRanks[family][data[1]]=data[3] end
end
local refreshWindow=15*60
needsBlessing=function(unit,family,id,class)
    local present,mine,aura=hasBlessing(unit,family)
    if present~=true then return present==false and true or nil end
    if class~="PRIEST" and (class~="PALADIN" or mine~=true) then return false end
    -- Unknown rank/time is never permission to replace an existing buff.
    if type(aura)~="table" then return false end
    local currentID=public(aura.spellId) and aura.spellId
    if type(currentID)~="number" then return false end
    local ranks=buffRanks[family]
    local current,wanted=ranks[currentID],ranks[id]
    if not current or not wanted then return false end
    if current>wanted then return false end
    if current<wanted then return true end
    local expires,duration=aura.expirationTime,aura.duration
    if not public(expires) or not public(duration) or type(expires)~="number" or expires<=0 then return false end
    if type(duration)~="number" or duration<=0 then return false end
    -- A shorter buff must not become immediately eligible after every cast.
    local threshold=duration<=refreshWindow and duration/2 or refreshWindow
    return expires-GetTime()<=threshold
end
ForeverQOLPartyBuffNeeded=function(unit,family,id)
    if InCombatLockdown() then return nil end
    local _,class=UnitClass("player")
    if not public(class) then return nil end
    return needsBlessing(unit,family,id,class)
end
-- Shared read-only helpers for the combat hover module.
ForeverQOLSelfWisdomSpell=function()
    local _,class=UnitClass("player")
    if not public(class) or class~="PALADIN" then return end
    local level=read(UnitLevel,"player")
    if type(level)=="number" then
        local spell,id=rankedBlessing("wisdom",level)
        local long=spell and not InCombatLockdown() and greater("player","wisdom",id)
        return long or spell
    end
end
ForeverQOLBlessingForUnit=function(unit)
    local _,class=UnitClass("player")
    if not public(class) or (class~="PALADIN" and class~="PRIEST") then return end
    names.wisdom,names.might,names.kings=available("wisdom"),available("might"),available("kings")
    return chooseForUnit(unit)
end
ForeverQOLHasPartyBlessing=hasBlessing
-- A tank without Righteous Fury loses threat. Return the spell when it is
-- missing or about to run out. Unknown aura data is never taken for missing.
local furySoon=10*60
ForeverQOLRighteousFury=function()
    if InCombatLockdown() or not ForeverQOLDB or ForeverQOLDB.furyReminder==false then return end
    local _,class=UnitClass("player")
    if not public(class) or class~="PALADIN" then return end
    local scoring=ForeverQOLScoring
    if not scoring or not scoring.detectedFinderRole or scoring.detectedFinderRole()~="tank" then return end
    if read(UnitIsDeadOrGhost,"player")~=false then return end
    local id=families.fury[1]
    local name=spellName(id)
    if not name or not learnedRank(id) then return end
    names.fury=name
    local present,_,aura=hasBlessing("player","fury")
    if present==nil then return end
    if present then
        local expires=type(aura)=="table" and aura.expirationTime
        if not public(expires) or type(expires)~="number" or expires<=0 then return end
        if expires-GetTime()>furySoon then return end
    end
    return name,id
end
local function nextBlessing()
    local chosenUnit,chosenSpell,missing,buffs=nil,nil,{},{}
    local _,class=UnitClass("player")
    if not public(class) or (class~="PALADIN" and class~="PRIEST") then return end
    names.wisdom,names.might,names.kings=available("wisdom"),available("might"),available("kings")
    if class=="PALADIN" and not names.wisdom and not names.might and not names.kings then
        return nil,nil,{"Blessings: learned spells unavailable - /fqol blessingstatus"}
    end
    for _,unit in ipairs((groupUnits())) do
        if ForeverQOLCanCheckBuffs(unit) then
            local spell,family,spellID=chooseForUnit(unit)
            if spell then
                local needed=spell and needsBlessing(unit,family,spellID,class)
                if spell and needed==nil then
                    missing[#missing+1]=read(UnitName,unit) or unit
                    buffs[#buffs+1]="Buff check unavailable"
                elseif spell and needed==true then
                    missing[#missing+1]=read(UnitName,unit) or unit
                    buffs[#buffs+1]=family:sub(1,1):upper()..family:sub(2)
                    local range=unit=="player" and true or read(C_Spell and C_Spell.IsSpellInRange,spellID,unit)
                    if range==nil then range=read(IsSpellInRange,spell,unit) end
                    if not chosenUnit and (range==true or range==1) then
                        chosenUnit,chosenSpell=unit,spell
                    end
                end
            end
        end
    end
    -- A raid would make a very long list.
    local most=8
    if #missing>most then
        local more=#missing-most
        for i=#missing,most+1,-1 do missing[i],buffs[i]=nil,nil end
        missing[most+1]="and "..more.." more"
    end
    return chosenUnit,chosenSpell,missing,buffs
end
local function refresh()
    if not initialized then return end
    local _,class=UnitClass("player")
    if not public(class) or (class~="PALADIN" and class~="PRIEST") then display:Hide(); return end
    if InCombatLockdown() then
        -- No insecure aura reads or secure attribute changes while in combat.
        display:Hide()
        return
    end
    local unit,spell,missing,buffs
    if ForeverQOLDB.partyBlessings~=false then unit,spell,missing,buffs=nextBlessing() end
    local macro=unit and ("/cast [nocombat,@"..unit..",help,nodead] "..spell) or ""
    if macro~=lastMacro then
        lastMacro=macro
        button:SetAttribute("macrotext",macro)
        button:SetAttribute("ready",unit~=nil)
        button:Execute(binding)
    end
    if missing and #missing>0 then
        label:SetText(table.concat(missing,"\n"))
        spells:SetText(buffs and table.concat(buffs,"\n") or "")
        local extra=buffs and (14+spells:GetStringWidth()) or 0
        display:SetSize(math.ceil(label:GetStringWidth()+extra)+12,math.ceil(label:GetStringHeight())+8)
        display:Show()
        place()
    else display:Hide() end
end
ForeverQOLTogglePartyBlessings=function()
    ForeverQOLDB.partyBlessings=ForeverQOLDB.partyBlessings==false
    dirty=true
    DEFAULT_CHAT_FRAME:AddMessage("FQOL party blessings: "..(ForeverQOLDB.partyBlessings and "on" or "off"))
end
ForeverQOLBlessingStatus=function()
    if InCombatLockdown() then
        DEFAULT_CHAT_FRAME:AddMessage("FQOL: run /fqol blessingstatus out of combat."); return
    end
    DEFAULT_CHAT_FRAME:AddMessage("FQOL blessing reminder: "..(ForeverQOLDB.partyBlessings~=false and "on" or "off"))
    if ForeverQOLBuffClass()=="PALADIN" then
        DEFAULT_CHAT_FRAME:AddMessage("Greater Blessings: "..(ForeverQOLDB.greaterBlessings==false and "turned off in settings"
            or greaterFree() and "free, used for you and your group" or "need a Symbol of Kings, so not used"))
    end
    local check={"target","mouseover"}
    for i,unit in ipairs((groupUnits())) do if i<=10 then table.insert(check,i,unit) end end
    for _,unit in ipairs(check) do
        if read(UnitExists,unit) then
            local spell,family=ForeverQOLBlessingForUnit(unit)
            local summaries={}
            local _,class=UnitClass("player")
            for _,kind in ipairs(class=="PRIEST" and {"fortitude","spirit","shadow"} or {"might","wisdom","kings"}) do
                local found,mine=hasBlessing(unit,kind)
                summaries[#summaries+1]=kind.."="..(found==false and "missing" or found~=true and "unreadable"
                    or mine==true and "yours" or mine==false and "other paladin" or "caster unknown")
            end
            DEFAULT_CHAT_FRAME:AddMessage(unit..": "..table.concat(summaries,", "))
            local present
            if spell then present=hasBlessing(unit,family) end
            DEFAULT_CHAT_FRAME:AddMessage((read(UnitName,unit) or unit)..": "..(spell or "no eligible blessing to prepare")
                .."; "..(present==true and "present" or present==false and "missing" or "check unavailable"))
        end
    end
end
button:HookScript("PostClick",function() dirty=true end)
frame:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" and addon~="ForeverQOL" then return end
    if not initialized and ForeverQOLDB and not InCombatLockdown() then
        if ForeverQOLDB.partyBlessings==nil then ForeverQOLDB.partyBlessings=true end
        local position=ForeverQOLDB.blessingReminderPosition
        if position then
            display:ClearAllPoints()
            display:SetPoint(position.point,UIParent,position.relativePoint,position.x,position.y)
        end
        RegisterStateDriver(button,"combat","[combat] combat; out")
        initialized=true
    end
    if event=="SPELL_DATA_LOAD_RESULT" or event=="SPELLS_CHANGED" or event=="PLAYER_TALENT_UPDATE" or event=="PLAYER_ENTERING_WORLD" or event=="ADDON_LOADED" then invalidateSpells() end
    dirty=true
end)
if not ForeverQOLBuffClass() then return end
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED",
    "GROUP_ROSTER_UPDATE","UNIT_AURA","SPELLS_CHANGED","PLAYER_TALENT_UPDATE","UNIT_POWER_UPDATE"}) do frame:RegisterEvent(event) end
-- Spell metadata can arrive after login without a learned-spell change.
pcall(frame.RegisterEvent,frame,"SPELL_DATA_LOAD_RESULT")
local elapsed=0
frame:SetScript("OnUpdate",function(_,delta)
    elapsed=elapsed+delta
    if elapsed<.5 then return end
    elapsed=0
    refresh(); dirty=false
end)

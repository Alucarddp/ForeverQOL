-- Character-owned party assignments. No casts or secure writes here.
local identity,caster
-- The buff modules stay asleep on every other class.
function ForeverQOLBuffClass()
    local _,class=UnitClass("player")
    if issecretvalue and issecretvalue(class) then return end
    if class=="PALADIN" or class=="PRIEST" then return class end
end
local choices={
    PALADIN={{"auto","Auto"},{"might","Might"},{"wisdom","Wisdom"},{"kings","Kings"},{"off","Off"}},
    PRIEST={{"auto","Auto"},{"fortitude","Fortitude"},{"spirit","Divine Spirit"},{"shadow","Shadow Protection"},
        {"fortspirit","Fortitude + Spirit"},{"fortshadow","Fortitude + Shadow Protection"},
        {"spiritshadow","Spirit + Shadow Protection"},{"all","All three buffs"},{"off","Off"}},
}
local families={might={"might"},wisdom={"wisdom"},kings={"kings"},fortitude={"fortitude"},spirit={"spirit"},
    shadow={"shadow"},fortspirit={"fortitude","spirit"},fortshadow={"fortitude","shadow"},
    spiritshadow={"spirit","shadow"},all={"fortitude","spirit","shadow"},off={}}
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function key(unit)
    local name,realm=read(UnitFullName,unit)
    if type(name)~="string" or name=="" then name,realm=read(UnitName,unit) end
    if type(name)~="string" or name=="" then return end
    if type(realm)~="string" or realm=="" then realm=read(GetRealmName) or "" end
    if type(realm)~="string" then return end
    return name.."-"..realm
end
local function profile()
    if not ForeverQOLDB then return end
    if not identity then
        if combat() then return end
        local _,class=read(UnitClass,"player")
        local name=key("player")
        if not choices[class] or not name then return end
        caster=class; identity=class..":"..name
    end
    local profiles=ForeverQOLDB.buffAssignments
    if type(profiles)~="table" then
        if combat() then return end
        profiles={}; ForeverQOLDB.buffAssignments=profiles
    end
    if type(profiles[identity])~="table" then
        if combat() then return end
        profiles[identity]={default="auto",players={}}
    end
    return profiles[identity]
end
local function valid(mode)
    for _,choice in ipairs(choices[caster] or {}) do if choice[1]==mode then return true end end
end
function ForeverQOLBuffChoices()
    profile(); return choices[caster] or {{"auto","Auto"}},caster
end
function ForeverQOLBuffAssignmentLabel(mode)
    for _,choice in ipairs(choices[caster] or {}) do if choice[1]==mode then return choice[2] end end
    return mode=="inherit" and "Party default" or "Auto"
end
-- Priests, Druids and Shamans who do not heal can have their own blessing, and so
-- can a Paladin who does. The client has no specs, so they are known by Shadowform,
-- Moonkin Form or the Shaman's shield, by the group role, or (feral Druids) by
-- fighting in cat or bear form. A form is remembered for a while.
local forms={PRIEST=15473,DRUID=24858,SHAMAN=324}
local WATER=408510 -- Water Shield: the healing Shaman's
local others={PRIEST="kings",DRUID="kings",SHAMAN="kings",PALADIN="wisdom"}
local KEEP=15*60
local seen,feral,names={},{},{}
local function hasForm(unit,id)
    if combat() then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and read(C_Secrets.ShouldAurasBeSecret)~=false then return end
    local info=read(C_Spell and C_Spell.GetSpellInfo or GetSpellInfo,id)
    local name=type(info)=="table" and info.name or info
    if not public(name) or type(name)~="string" or not C_UnitAuras then return end
    local aura=read(C_UnitAuras.GetAuraDataBySpellName,unit,name,"HELPFUL")
    return type(aura)=="table" and public(aura.name) and aura.name==name
end
local function healingPaladin(unit)
    if unit=="player" or read(UnitIsUnit,unit,"player")==true then
        local scoring=ForeverQOLScoring
        local own=scoring and scoring.detectedFinderRole and scoring.detectedFinderRole()
        if own then return own=="healer" end
    end
    return read(UnitGroupRolesAssigned,unit)=="HEALER"
end
local function exception(unit,class)
    if class=="PALADIN" then return healingPaladin(unit) end
    if not forms[class] then return false end
    local name=key(unit)
    if not name then return false end
    names[unit]=name
    local role=read(UnitGroupRolesAssigned,unit)
    -- A shield says less than a form: there the group role comes first.
    if class=="SHAMAN" and role~="TANK" and role~="DAMAGER" and (role=="HEALER" or hasForm(unit,WATER)) then
        seen[name]=nil; return false
    end
    if hasForm(unit,forms[class]) then seen[name]=GetTime(); return true end
    if role=="HEALER" then seen[name]=nil; return false end
    if role=="TANK" or role=="DAMAGER" then return true end
    if seen[name] and GetTime()-seen[name]<KEEP then return true end
    local f=feral[name]
    return f~=nil and f.all>=10 and f.form/f.all>.5
end
-- Healing Druids run around in cat form too, so only time in combat counts.
if ForeverQOLBuffClass()=="PALADIN" then
    local elapsed=0
    CreateFrame("Frame"):SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<1.5 then return end
        elapsed=0
        if not combat() or not ForeverQOLGroupUnits then return end
        for _,unit in ipairs((ForeverQOLGroupUnits())) do
            local _,class=read(UnitClass,unit)
            if class=="DRUID" and read(UnitIsDeadOrGhost,unit)==false and read(UnitAffectingCombat,unit)==true then
                local name,power=key(unit) or names[unit],read(UnitPowerType,unit)
                if name and type(power)=="number" then
                    local f=feral[name] or {form=0,all=0}
                    feral[name]=f
                    -- Older fights count less and less.
                    if f.all>=60 then f.form,f.all=f.form/2,f.all/2 end
                    f.all=f.all+1
                    if power==1 or power==3 then f.form=f.form+1 end
                end
            end
        end
    end)
end
-- What these get; "inherit" is the same as the rest of their class.
function ForeverQOLGetOtherBuffSelection(class)
    local p=profile()
    if not p or caster~="PALADIN" or not others[class] then return "inherit" end
    local mode=type(p.others)=="table" and p.others[class]
    if mode=="inherit" or valid(mode) then return mode end
    -- Someone who skips the whole class means everyone.
    if type(p.classes)=="table" and p.classes[class]=="off" then return "inherit" end
    return others[class]
end
function ForeverQOLToggleOtherBuff(class,mode)
    if combat() or not others[class] then return false end
    local p=profile(); if not p or not valid(mode) then return false end
    local value=ForeverQOLGetOtherBuffSelection(class)==mode and "inherit" or mode
    if type(p.others)~="table" then p.others={} end
    p.others[class]=value
    return true
end
local function savedAssignment(unit)
    -- Party defaults do not change buff choices for strangers in the world.
    local member=unit=="player" or (type(unit)=="string" and unit:match("^party[1-4]$"))
        or read(UnitInParty,unit)==true or read(UnitInRaid,unit)~=nil or read(UnitIsUnit,unit,"player")==true
    local p=profile(); if not p then return "auto" end
    -- One person's own pick comes first.
    local name=key(unit)
    local own=name and type(p.players)=="table" and p.players[name]
    if valid(own) then return own end
    local _,targetClass=read(UnitClass,unit)
    local other=ForeverQOLGetOtherBuffSelection(targetClass)
    if other~="inherit" and exception(unit,targetClass) then return other end
    local classMode=type(p.classes)=="table" and p.classes[targetClass]
    if valid(classMode) then return classMode end
    if not member or not name then return "auto" end
    return valid(p.default) and p.default or "auto"
end
function ForeverQOLGetBuffAssignment(unit)
    local mode=savedAssignment(unit)
    if caster=="PALADIN" and ForeverQOLCoordinatedBlessing and
        (unit=="player" or read(UnitInParty,unit) or read(UnitInRaid,unit)) then
        local _,class=read(UnitClass,unit)
        return ForeverQOLCoordinatedBlessing(class,mode)
    end
    return mode
end
function ForeverQOLGetBuffAssignmentSelection(unit)
    local p=profile(); if not p then return "inherit" end
    if not unit then return valid(p.default) and p.default or "auto" end
    local name=key(unit)
    local mode=name and type(p.players)=="table" and p.players[name]
    return valid(mode) and mode or "inherit"
end
function ForeverQOLSetBuffAssignment(unit,mode)
    if combat() then return false end
    local p=profile(); if not p or (mode~="inherit" and not valid(mode)) then return false end
    if not unit then
        if mode=="inherit" then return false end
        p.default=mode
    else
        local name=key(unit); if not name then return false end
        if type(p.players)~="table" then p.players={} end
        p.players[name]=mode~="inherit" and mode or nil
    end
    return true
end
-- Next choice for this one person: automatic, then every buff, then none.
function ForeverQOLCycleBuffPick(unit)
    if combat() or type(unit)~="string" or read(UnitIsPlayer,unit)==false then return end
    local list={"inherit"}
    for _,mode in ipairs(ForeverQOLBuffChoices()) do if mode[1]~="auto" then list[#list+1]=mode[1] end end
    if caster=="PALADIN" then list={"inherit","wisdom","kings","might","off"} end
    local current,at=ForeverQOLGetBuffAssignmentSelection(unit),1
    for i,mode in ipairs(list) do if mode==current then at=i end end
    local mode=list[at%#list+1]
    if not ForeverQOLSetBuffAssignment(unit,mode) then return end
    local label=ForeverQOLBuffAssignmentLabel(mode=="inherit" and ForeverQOLGetBuffAssignment(unit) or mode)
    if label=="Off" then label="no buff" end
    if mode=="inherit" then label=label=="Auto" and "automatic" or "automatic ("..label..")" end
    DEFAULT_CHAT_FRAME:AddMessage("FQOL: "..(read(UnitName,unit) or unit).." - "..label)
    return mode
end
function ForeverQOLResetBuffAssignments()
    if combat() then return end
    local p=profile(); if p then p.default="auto"; p.players={}; p.classes={}; p.others=nil end
end
function ForeverQOLAssignedBuffFamilies(mode)
    profile(); if not valid(mode) then return end
    return families[mode]
end

ForeverQOLBuffRecipientKey=key

-- Who is in the group now, yourself included: {WARRIOR=true,...}, and "PALADIN+" when
-- one of them may want the blessing of the other kind. The second value is true while
-- somebody cannot be read yet.
function ForeverQOLGroupClasses()
    local out,unknown={},nil
    for _,unit in ipairs(ForeverQOLGroupUnits and (ForeverQOLGroupUnits()) or {"player"}) do
        local _,class=read(UnitClass,unit)
        if type(class)~="string" then unknown=true
        else
            out[class]=true
            if others[class] then
                local role=read(UnitGroupRolesAssigned,unit)
                local other
                if class~="PALADIN" then other=role~="HEALER"
                else
                    local scoring=unit=="player" and ForeverQOLScoring
                    local own=scoring and scoring.detectedFinderRole and scoring.detectedFinderRole()
                    other=healingPaladin(unit) or not own and role~="TANK" and role~="DAMAGER"
                end
                if other then out[class.."+"]=true end
            end
        end
    end
    return out,unknown
end

local targetClasses={WARRIOR=true,PALADIN=true,HUNTER=true,ROGUE=true,PRIEST=true,SHAMAN=true,MAGE=true,WARLOCK=true,DRUID=true}
function ForeverQOLGetClassBuffSelection(class)
    local p=profile(); local mode=p and type(p.classes)=="table" and p.classes[class]
    return valid(mode) and mode or "inherit"
end
function ForeverQOLSetClassBuffAssignment(class,mode)
    if combat() or not targetClasses[class] then return false end
    local p=profile(); if not p or (mode~="inherit" and not valid(mode)) then return false end
    if type(p.classes)~="table" then p.classes={} end
    p.classes[class]=mode~="inherit" and mode or nil
    return true
end

-- Convert independent Priest buttons to stable saved modes understood by all selectors.
function ForeverQOLToggleClassBuff(class,family)
    if combat() then return false end
    profile()
    if caster=="PALADIN" then
        if family~="might" and family~="wisdom" and family~="kings" then return false end
        return ForeverQOLSetClassBuffAssignment(class,ForeverQOLGetClassBuffSelection(class)==family and "auto" or family)
    end
    if caster~="PRIEST" or (family~="fortitude" and family~="spirit" and family~="shadow") then return false end
    local selected={}
    for _,value in ipairs(families[ForeverQOLGetClassBuffSelection(class)] or {}) do selected[value]=true end
    selected[family]=not selected[family]
    local mask=(selected.fortitude and 1 or 0)+(selected.spirit and 2 or 0)+(selected.shadow and 4 or 0)
    local modes={[0]="auto","fortitude","spirit","fortspirit","shadow","fortshadow","spiritshadow","all"}
    return ForeverQOLSetClassBuffAssignment(class,modes[mask])
end

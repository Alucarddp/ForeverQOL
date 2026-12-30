-- Fixed secure click casting. No aura queries or combat-time binding changes.
local watcher=CreateFrame("Frame")
local db,pending
local owned={}
local modes={shift={"shift-type1","shift-spell1","Shift + left-click"},
    middle={"type3","spell3","middle-click"},left={"type1","spell1","left-click"}}
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local function combat() return InCombatLockdown() end
local function say(msg) DEFAULT_CHAT_FRAME:AddMessage("FQOL Purify: "..msg) end
local function learned(id)
    for _,getter in ipairs({IsSpellKnown or false,IsPlayerSpell or false,IsSpellKnownOrOverridesKnown or false,
        C_SpellBook and C_SpellBook.IsSpellKnown or false}) do
        local known=read(getter,id)
        if known==true or known==1 then return true end
    end
    if C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank then
        return read(C_SpellBook.IsSpellInSpellBook,id,Enum.SpellBookSpellBank.Player,true)==true
    end
    return false
end
local function dispelSpell()
    local _,class=read(UnitClass,"player")
    if class=="PALADIN" and learned(4987) then return 4987 end -- Cleanse also removes Magic.
    if class=="PALADIN" and learned(1152) then return 1152 end
    if class=="DRUID" then
        if learned(2893) then return 2893 end -- Abolish Poison
        if learned(8946) then return 8946 end -- Cure Poison
    end
    if class=="PRIEST" then
        if learned(988) then return 988 end
        if learned(527) then return 527 end
    end
end
local function supported(unit)
    return unit=="player" or (type(unit)=="string" and unit:match("^party[1-4]$"))
end
local function unitFor(frame)
    if not frame or type(frame.GetAttribute)~="function" then return end
    return read(frame.GetAttribute,frame,"unit") or (public(frame.unit) and frame.unit)
end
local function restore(frame,entry)
    local action=read(frame.GetAttribute,frame,entry.typeKey)
    local spell=read(frame.GetAttribute,frame,entry.spellKey)
    -- Leave changes made by another click-casting addon alone.
    if action=="spell" and spell==entry.spellID then
        frame:SetAttribute(entry.typeKey,entry.oldType)
        frame:SetAttribute(entry.spellKey,entry.oldSpell)
    end
    if entry.targetKey and read(frame.GetAttribute,frame,entry.targetKey)=="target" then
        frame:SetAttribute(entry.targetKey,entry.oldTarget)
    end
    if ForeverQOLPreparePurifyIndicator then ForeverQOLPreparePurifyIndicator(frame,unitFor(frame),false) end
    owned[frame]=nil
end
local function attach(frame,mode,spellID)
    if not frame or owned[frame] or not supported(unitFor(frame)) then return end
    if read(frame.IsProtected,frame)~=true then return end
    local oldType=read(frame.GetAttribute,frame,mode[1])
    local oldSpell=read(frame.GetAttribute,frame,mode[2])
    -- Preserve explicit spell/macro bindings configured elsewhere.
    if oldType and oldType~="target" then return end
    if oldSpell then return end
    local oldTarget
    if mode==modes.left then
        oldTarget=read(frame.GetAttribute,frame,"shift-type1")
        if oldTarget and oldTarget~="target" then return end
    end
    owned[frame]={spellID=spellID,typeKey=mode[1],spellKey=mode[2],oldType=oldType,oldSpell=oldSpell,
        targetKey=mode==modes.left and "shift-type1" or nil,oldTarget=oldTarget}
    if mode==modes.left then frame:SetAttribute("shift-type1","target") end
    frame:SetAttribute(mode[2],spellID)
    frame:SetAttribute(mode[1],"spell")
end
local function refresh()
    if not db then return end
    if combat() then pending=true; return end
    pending=false
    local spellID=db.enabled and dispelSpell()
    local mode=spellID and modes[db.mode]
    for frame,entry in pairs(owned) do
        if not mode or spellID~=entry.spellID or mode[1]~=entry.typeKey or not supported(unitFor(frame)) then restore(frame,entry) end
    end
    if not mode then return end
    attach(PlayerFrame,mode,spellID)
    for i=1,5 do
        attach(_G["PartyMemberFrame"..i],mode,spellID)
        attach(_G["CompactPartyFrameMember"..i],mode,spellID)
        attach(_G["CompactRaidFrame"..i],mode,spellID)
        if PartyFrame then attach(PartyFrame["MemberFrame"..i],mode,spellID) end
    end
    if PartyFrame and PartyFrame.PartyMemberFramePool then
        for frame in PartyFrame.PartyMemberFramePool:EnumerateActive() do attach(frame,mode,spellID) end
    end
    if ForeverQOLPreparePurifyIndicator then
        for frame in pairs(owned) do ForeverQOLPreparePurifyIndicator(frame,unitFor(frame),true,spellID) end
    end
end
ForeverQOLPurifyCommand=function(command)
    if not db then return end
    if command=="off" then db.enabled=false
    elseif command=="on" then db.enabled=true
    elseif modes[command] then db.mode=command; db.enabled=true
    elseif command~="" and command~="status" then
        say("/fqol purify shift | middle | left | on | off"); return
    end
    refresh()
    local count=0; for _ in pairs(owned) do count=count+1 end
    say((db.enabled and modes[db.mode][3] or "off")..(db.enabled and db.mode=="left" and "; Shift + left-click targets" or "").."; "..count.." frames prepared"
        ..(pending and " (change waits until combat ends)" or "")..".")
    if ForeverQOLPurifyIndicatorStatus then say(ForeverQOLPurifyIndicatorStatus()) end
end
watcher:SetScript("OnEvent",function(_,event,arg)
    if event=="ADDON_LOADED" and arg~="ForeverQOL" and arg~="Blizzard_UnitFrame" and arg~="Blizzard_CompactRaidFrames" and arg~="Blizzard_AuraContainer" then return end
    if not ForeverQOLDB then return end
    if not db then
        ForeverQOLDB.clickPurify=ForeverQOLDB.clickPurify or {}
        db=ForeverQOLDB.clickPurify
        if db.enabled==nil then db.enabled=true end
        -- Migrate the earlier unconditional left-click default once. Normal
        -- left-click must remain the native target interaction.
        if not db.targetClickRestored then
            if db.mode=="left" then db.mode="shift" end
            db.targetClickRestored=true
        end
        if not modes[db.mode] then db.mode="shift" end
    end
    refresh()
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED",
    "GROUP_ROSTER_UPDATE","SPELLS_CHANGED","PLAYER_SPECIALIZATION_CHANGED","UNIT_PET"}) do watcher:RegisterEvent(event) end

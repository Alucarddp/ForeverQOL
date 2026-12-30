-- Hardware scroll casts on the hovered frame's secure unit. Spells are prepared
-- out of combat; no combat target selection based on restricted aura data.
local header=CreateFrame("Frame","ForeverQOLBlessingHoverHeader",UIParent,"SecureHandlerBaseTemplate")
local cast=CreateFrame("Button","ForeverQOLBlessingHoverCast",UIParent,"SecureActionButtonTemplate")
cast:SetSize(1,1); cast:SetPoint("BOTTOMLEFT")
cast:RegisterForClicks("AnyDown","AnyUp")
cast:SetAttribute("useOnKeyDown",true)
cast:SetAttribute("type","spell")
header:SetFrameRef("cast",cast)
local wisdom=CreateFrame("Button","ForeverQOLSelfWisdomCast",UIParent,"SecureActionButtonTemplate")
wisdom:RegisterForClicks("AnyDown","AnyUp")
wisdom:SetAttribute("useOnKeyDown",true)
wisdom:SetAttribute("type","spell")
wisdom:SetAttribute("unit","player")
header:SetFrameRef("wisdom",wisdom)
local enter=[[
    control:ClearBindings()
    control:SetAttribute("hovered",self:GetName())
    local unit=self:GetAttribute("unit") or self:GetAttribute("fqol-unit")
    if control:GetAttribute("enabled") and unit then
        if not PlayerInCombat() then
            control:SetAttribute("hoverunit",unit)
            control:SetBindingClick(true,"CTRL-MOUSEWHEELUP","ForeverQOLBuffPick","LeftButton")
        end
        if (unit=="player" or unit==control:GetAttribute("selfunit")) and control:GetFrameRef("wisdom"):GetAttribute("spell") then
            control:SetBindingClick(true,"SHIFT-MOUSEWHEELUP",control:GetFrameRef("wisdom"):GetName(),"LeftButton")
        end
        local spell=control:GetAttribute("spell-"..unit)
        if spell then
            local cast=control:GetFrameRef("cast")
            cast:SetAttribute("unit",unit)
            cast:SetAttribute("spell",spell)
            control:SetBindingClick(true,"MOUSEWHEELUP",cast:GetName(),"LeftButton")
        end
    end
]]
local leave=[[
    if control:GetAttribute("hovered") == self:GetName() then
        control:ClearBindings()
        control:SetAttribute("hovered",nil)
    end
]]
local entries,seen={},{}
local function public(value) return not issecretvalue or not issecretvalue(value) end
local blessingIDs={
    fortitude={[1243]=true,[1244]=true,[1245]=true,[2791]=true,[10937]=true,[10938]=true,[21562]=true,[21564]=true},
    spirit={[14752]=true,[14818]=true,[14819]=true,[27841]=true,[27681]=true},
    shadow={[976]=true,[10957]=true,[10958]=true,[27683]=true},
    wisdom={[19742]=true,[19850]=true,[19852]=true,[19853]=true,[19854]=true,[25290]=true,[25894]=true,[25918]=true},
    might={[19740]=true,[19834]=true,[19835]=true,[19836]=true,[19837]=true,[19838]=true,[25291]=true,[25782]=true,[25916]=true},
    kings={[20217]=true,[25898]=true},
    fury={[25780]=true},
}
-- Only inspect public widget metadata. Private anchors and secret aura IDs are
-- not readable buff lists. A missing visible icon never proves a missing buff.
local function frameBlessing(frame,family)
    local ok,present,readable=pcall(function()
        local buffs=frame.buffFrames
        if not public(buffs) or type(buffs)~="table" then return false,0 end
        local count=0
        for i=1,40 do
            local buff=buffs[i]
            if public(buff) and type(buff)=="table" and buff.IsShown and buff:IsShown() then
                local id=buff.spellID
                if not public(id) or type(id)~="number" then id=buff.spellId end
                if public(id) and type(id)=="number" then
                    count=count+1
                    if blessingIDs[family] and blessingIDs[family][id] then return true,count end
                end
            end
        end
        return false,count
    end)
    if ok and public(present) and public(readable) then return present,readable end
    return false,0
end
local function unitFor(frame)
    local unit=frame:GetAttribute("unit") or frame.unit or frame.displayedUnit
    if public(unit) and type(unit)=="string" then return unit end
    -- Some personal-frame layouts expose the unit only on a child widget.
    if frame==PlayerFrame then return "player" end
end
-- The glow is drawn as four corners and four edges. One stretched picture
-- would be thick on one side and thin on the other.
local UNIT=.28                -- screen units per pixel of the art
local CORNER,INSET=32*UNIT,10.5*UNIT -- corner size, and where the line runs in it
local PIECES={ -- first point, part of the art, second point, offsets of both in corners
    {"TOPLEFT",0,.125,0,.25},{"TOPRIGHT",.875,1,0,.25},{"BOTTOMLEFT",0,.125,.75,1},{"BOTTOMRIGHT",.875,1,.75,1},
    {"TOPLEFT",.125,.875,0,.25,"TOPRIGHT",1,0,-1,0},{"BOTTOMLEFT",.125,.875,.75,1,"BOTTOMRIGHT",1,0,-1,0},
    {"TOPLEFT",0,.125,.25,.75,"BOTTOMLEFT",0,-1,0,1},{"TOPRIGHT",.875,1,.25,.75,"BOTTOMRIGHT",0,-1,0,1},
}
local function ring(glow,level)
    local out={}
    for i,p in ipairs(PIECES) do
        local t=glow:CreateTexture(nil,"OVERLAY",nil,level)
        t:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\BlessingGlow.tga")
        t:SetTexCoord(p[2],p[3],p[4],p[5])
        t:SetSize(CORNER,CORNER)
        if p[6] then
            t:SetPoint(p[1],p[7]*CORNER,p[8]*CORNER)
            t:SetPoint(p[6],p[9]*CORNER,p[10]*CORNER)
        else t:SetPoint(p[1]) end
        out[i]=t
    end
    return out
end
local function attach(frame)
    if not frame or seen[frame] or not frame.GetAttribute then return end
    local unit=unitFor(frame)
    if unit~="player" and not (unit and (unit:match("^party[1-4]$") or unit:match("^raid%d+$"))) then return end
    if frame.IsProtected and not frame:IsProtected() then return end
    seen[frame]=true
    frame:SetAttribute("fqol-unit",unit)
    SecureHandlerWrapScript(frame,"OnEnter",header,enter)
    SecureHandlerWrapScript(frame,"OnLeave",header,leave)
    SecureHandlerWrapScript(frame,"OnHide",header,leave)
    local glow=CreateFrame("Frame",nil,frame)
    local anchor=frame.healthBar or frame.healthbar or (frame==PlayerFrame and PlayerFrameHealthBar) or frame
    -- On the personal frame the line lies on the border around name, health and
    -- mana. Elsewhere it stays close around the health bar.
    local side,top,bottom=2.5,2.5,2.5
    if frame==PlayerFrame and anchor~=frame then side,top,bottom=1.8,12.8,8.8 end
    -- Raid frames touch each other, so there the line runs inside the frame.
    if (frame:GetName() or ""):match("^CompactRaid") then anchor=frame; side,top,bottom=-1.5,-1.5,-1.5 end
    glow:SetPoint("TOPLEFT",anchor,"TOPLEFT",-side-INSET,top+INSET)
    glow:SetPoint("BOTTOMRIGHT",anchor,"BOTTOMRIGHT",side+INSET,-bottom-INSET)
    glow:SetFrameLevel(frame:GetFrameLevel()+6)
    glow:EnableMouse(false)
    local art=ring(glow,0)
    -- The purple art without its blue is orange. A second layer brightens it.
    local shine=ring(glow,1)
    for _,piece in ipairs(shine) do
        piece:SetBlendMode("ADD"); piece:SetVertexColor(1,1,0); piece:SetAlpha(.6); piece:Hide()
    end
    glow:Hide()
    entries[#entries+1]={frame=frame,glow=glow,art=art,shine=shine}
end
-- Purple for a blessing, orange for Righteous Fury: the colour of the glow
-- tells what the next scroll casts.
local function paint(entry,fury)
    if entry.fury==fury then return end
    entry.fury=fury
    for _,piece in ipairs(entry.art) do piece:SetVertexColor(1,1,fury and 0 or 1) end
    for _,piece in ipairs(entry.shine) do piece:SetShown(fury) end
end
local function inRaid()
    local ok,value=pcall(IsInRaid)
    return ok and public(value) and value and true or false
end
local function discover()
    if InCombatLockdown() then return end
    attach(PlayerFrame)
    if inRaid() then
        -- One long list, or a block for each group.
        for i=6,60 do attach(_G["CompactRaidFrame"..i]) end
        for g=1,8 do for i=1,5 do attach(_G["CompactRaidGroup"..g.."Member"..i]) end end
    end
    for i=1,5 do
        attach(_G["CompactPartyFrameMember"..i])
        attach(_G["CompactRaidFrame"..i])
        attach(_G["PartyMemberFrame"..i])
        if PartyFrame then
            attach(PartyFrame["MemberFrame"..i])
        end
    end
    if PartyFrame and PartyFrame.PartyMemberFramePool then
        for member in PartyFrame.PartyMemberFramePool:EnumerateActive() do attach(member) end
    end
end
local given={}
local function refresh(fighting)
    if not ForeverQOLDB or not ForeverQOLBuffClass() then return end
    if InCombatLockdown() then
        -- A cached missing state is advisory, not a confirmed combat dispel.
        for _,entry in ipairs(entries) do
            local sameUnit=unitFor(entry.frame)==entry.unit
            local present=sameUnit and entry.family and frameBlessing(entry.frame,entry.family)
            if present then entry.missing=false end
            if sameUnit and ForeverQOLDB.partyBlessingHover~=false and entry.missing then
                entry.glow:SetAlpha(.65); entry.glow:Show()
            else entry.glow:Hide() end
        end
        return
    end
    discover()
    header:Execute("self:ClearBindings()")
    -- Rebuild current ownership too: a missed leave must not block world hover
    -- indefinitely after a frame is hidden, moved, or stops being hovered.
    header:SetAttribute("hovered",nil)
    local enabled=ForeverQOLDB.partyBlessingHover~=false
    header:SetAttribute("enabled",enabled)
    local selfWisdom=enabled and ForeverQOLSelfWisdomSpell() or nil
    wisdom:SetAttribute("spell",selfWisdom)
    local prepared={}
    local units,own=ForeverQOLGroupUnits()
    header:SetAttribute("selfunit",own)
    for _,unit in ipairs(units) do
        local spell,family,id
        if enabled and UnitExists(unit) then spell,family,id=ForeverQOLBlessingForUnit(unit) end
        if enabled and unit=="player" and ForeverQOLRighteousFury then
            local fury,furyID=ForeverQOLRighteousFury()
            if fury then spell,family,id=fury,"fury",furyID end
        end
        prepared[unit]={spell,family,id}
    end
    if own then prepared[own]=prepared.player end
    for unit in pairs(given) do
        if not prepared[unit] then header:SetAttribute("spell-"..unit,nil); given[unit]=nil end
    end
    for unit,p in pairs(prepared) do
        if given[unit]~=(p[1] or false) then
            header:SetAttribute("spell-"..unit,p[1]); given[unit]=p[1] or false
        end
    end
    for _,entry in ipairs(entries) do
        local unit=unitFor(entry.frame)
        entry.frame:SetAttribute("fqol-unit",unit)
        local spell,family
        if prepared[unit] then spell,family=prepared[unit][1],prepared[unit][2] end
        entry.unit=unit; entry.family=family
        local name=unit and UnitName(unit)
        entry.unitName=public(name) and name or nil
        entry.missing=spell and ForeverQOLCanCheckBuffs(unit)
            and (family=="fury" or ForeverQOLPartyBuffNeeded(unit,family,prepared[unit][3])==true) or false
        if entry.confirmedUntil and GetTime()<entry.confirmedUntil and entry.confirmed==family then entry.missing=false end
        paint(entry,family=="fury")
        entry.glow:SetAlpha(1)
        if entry.missing then entry.glow:Show() else entry.glow:Hide() end
        -- Keep the binding active if the cursor hasn't left during this refresh.
        local canCastWisdom=(unit=="player" or unit~=nil and unit==own) and selfWisdom
        if enabled and prepared[unit] and entry.frame:IsShown() and ((MouseIsOver and MouseIsOver(entry.frame)) or entry.frame:IsMouseOver()) then
            header:SetAttribute("hovered",entry.frame:GetName())
            -- Ctrl+scroll belongs to other addons again once the fight starts.
            if not fighting then
                header:SetAttribute("hoverunit",unit)
                header:Execute("self:SetBindingClick(true,'CTRL-MOUSEWHEELUP','ForeverQOLBuffPick','LeftButton')")
            end
            if spell then
                header:Execute("local cast=self:GetFrameRef('cast'); cast:SetAttribute('unit',"..string.format("%q",unit)
                    .."); cast:SetAttribute('spell',"..string.format("%q",spell)
                    .."); self:SetBindingClick(true,'MOUSEWHEELUP',cast:GetName(),'LeftButton')")
            end
            if canCastWisdom then
                header:Execute("self:SetBindingClick(true,'SHIFT-MOUSEWHEELUP',self:GetFrameRef('wisdom'):GetName(),'LeftButton')")
            end
        end
    end
end
-- Ctrl+scroll up over a party or raid frame changes that one person's buff.
local pick=CreateFrame("Button","ForeverQOLBuffPick",UIParent)
pick:SetSize(1,1); pick:SetPoint("BOTTOMLEFT")
pick:RegisterForClicks("AnyUp")
pick:SetScript("OnClick",function()
    if InCombatLockdown() then return end
    if ForeverQOLCycleBuffPick(header:GetAttribute("hoverunit")) then refresh() end
end)
ForeverQOLBlessingFrameStatus=function()
    DEFAULT_CHAT_FRAME:AddMessage("FQOL blessing frame check ("..(InCombatLockdown() and "combat" or "out of combat").."):")
    for _,entry in ipairs(entries) do
        local present,count=frameBlessing(entry.frame,entry.family)
        local unit=unitFor(entry.frame) or "unknown"
        DEFAULT_CHAT_FRAME:AddMessage(unit..": "..(present and "blessing visible" or "no readable matching blessing")
            .."; public buff IDs: "..count)
    end
    DEFAULT_CHAT_FRAME:AddMessage("No matching visible icon does not confirm a missing blessing. Hover + scroll still casts on that person.")
end
ForeverQOLToggleBlessingHover=function()
    ForeverQOLDB.partyBlessingHover=ForeverQOLDB.partyBlessingHover==false
    refresh()
    DEFAULT_CHAT_FRAME:AddMessage("FQOL party-frame scroll blessings: "..(ForeverQOLDB.partyBlessingHover and "on" or "off")
        ..(InCombatLockdown() and " (binding change applies after combat)" or ""))
end
local watcher=CreateFrame("Frame")
local pending,refreshPending
watcher:SetScript("OnEvent",function(_,event,addon,target,guid,spellID)
    if event=="UNIT_AURA" then
        if public(addon) and type(addon)=="string" and (addon=="player" or addon:match("^party[1-4]$") or addon:match("^raid%d+$")) then refreshPending=true end
        return
    end
    if event=="ADDON_LOADED" and addon~="ForeverQOL" and addon~="Blizzard_UnitFrame" and addon~="Blizzard_CompactRaidFrames" then return end
    if event=="UNIT_SPELLCAST_SENT" then
        pending=nil
        -- A spell on yourself may come without a target name.
        if public(addon) and addon=="player" and public(guid) and type(guid)=="string"
            and public(spellID) and type(spellID)=="number" and blessingIDs.fury[spellID] then
            pending={guid=guid,unit="player",family="fury",spellID=spellID}
            return
        end
        if not public(addon) or addon~="player" or not public(target) or type(target)~="string"
            or not public(guid) or type(guid)~="string" or not public(spellID) or type(spellID)~="number" then return end
        for _,entry in ipairs(entries) do
            if entry.unitName==target and entry.family and blessingIDs[entry.family][spellID] then
                pending={guid=guid,unit=entry.unit,family=entry.family,spellID=spellID}
                break
            end
        end
        return
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        -- Modern event arguments: unit, castGUID, spellID. Clear only a matched
        -- successful cast, never on wheel input or a failed attempt.
        if pending and public(addon) and addon=="player" and public(target) and target==pending.guid
            and public(guid) and guid==pending.spellID then
            for _,entry in ipairs(entries) do
                if entry.unit==pending.unit and entry.family==pending.family then
                    entry.missing=false; entry.confirmedUntil=GetTime()+3; entry.confirmed=entry.family; entry.glow:Hide()
                end
            end
            pending=nil
        end
        return
    end
    if event=="ADDON_LOADED" and addon=="ForeverQOL" and ForeverQOLDB.partyBlessingHover==nil then
        ForeverQOLDB.partyBlessingHover=true
    end
    refresh(event=="PLAYER_REGEN_DISABLED")
end)
if not ForeverQOLBuffClass() then return end
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","UNIT_AURA","UNIT_SPELLCAST_SENT","UNIT_SPELLCAST_SUCCEEDED"}) do watcher:RegisterEvent(event) end
local elapsed=0
watcher:SetScript("OnUpdate",function(_,delta)
    elapsed=elapsed+delta
    -- Buffs change all the time in a raid.
    if elapsed<(refreshPending and (inRaid() and .5 or .1) or 1) then return end
    elapsed=0; refreshPending=false; refresh()
end)

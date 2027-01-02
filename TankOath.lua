-- One Oath per caster. Follow its actual recipient even in groups without role assignments.
local spellID=1328548
local remainingThreshold=15*60
local driver=CreateFrame("Frame")
local badge=CreateFrame("Frame",nil,UIParent)
badge:SetFrameStrata("HIGH")
badge:SetSize(65,18)
badge:EnableMouse(false)
local icon=badge:CreateTexture(nil,"ARTWORK")
icon:SetSize(17,17)
icon:SetPoint("LEFT")
local label=badge:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
label:SetPoint("LEFT",icon,"RIGHT",2,0)
badge:Hide()

local function public(value)
    return not issecretvalue or not issecretvalue(value)
end
local function safe(fn,...)
    if not fn then return end
    local ok,v=pcall(fn,...)
    if ok and public(v) then return v end
end
local function auraExpiry(unit,name)
    local api=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not api or safe(UnitIsVisible,unit)~=true then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and safe(C_Secrets.ShouldAurasBeSecret)==true then return end
    local ok,aura=pcall(api,unit,name,"HELPFUL|PLAYER")
    if not ok or not public(aura) then return end
    if not aura then return false end
    local expiry=aura.expirationTime
    if public(expiry) and type(expiry)=="number" and expiry>0 then return expiry end
end
local function matches(frame,unit)
    if not frame or not frame:IsVisible() then return end
    local shown=safe(frame.GetAttribute,frame,"unit") or safe(function() return frame.unit end)
    return shown and (shown==unit or safe(UnitIsUnit,shown,unit))
end
local function groupFrame(unit,raid)
    local pool=PartyFrame and PartyFrame.PartyMemberFramePool
    if not raid and pool then
        for frame in pool:EnumerateActive() do if matches(frame,unit) then return frame end end
    end
    for i=1,(raid and 40 or 5) do
        local frame=_G["CompactRaidFrame"..i]
        if matches(frame,unit) then return frame end
        if raid then
            frame=_G["CompactRaidGroup"..math.ceil(i/5).."Member"..((i-1)%5+1)]
            if matches(frame,unit) then return frame end
        else
            for _,prefix in ipairs({"CompactPartyFrameMember","PartyMemberFrame"}) do
                frame=_G[prefix..i]
                if matches(frame,unit) then return frame end
            end
            frame=PartyFrame and PartyFrame["MemberFrame"..i]
            if matches(frame,unit) then return frame end
        end
    end
    if safe(UnitIsUnit,unit,"player") then return PlayerFrame end
end
local holder,expires,anchor
local function update()
    if not IsInGroup() or ForeverQOLDB and ForeverQOLDB.oathTimer==false then holder=nil; badge:Hide(); return end
    if select(2,UnitClass("player"))~="PALADIN" then badge:Hide(); return end
    local name=safe(C_Spell and C_Spell.GetSpellName,spellID) or "Oath of Light"
    local raid=IsInRaid()
    local recipient
    for i=raid and 1 or 0,(raid and GetNumGroupMembers() or GetNumSubgroupMembers()) do
        local unit=raid and ("raid"..i) or i==0 and "player" or ("party"..i)
        local guid=safe(UnitGUID,unit)
        local expiry=auraExpiry(unit,name)
        if expiry then
            holder,expires,recipient=guid,expiry,unit
            break
        elseif guid and guid==holder then
            if expiry==false then holder=nil else recipient=unit end
        end
    end
    local seconds=recipient and math.ceil(expires-GetTime())
    if not seconds or seconds<=0 or seconds>remainingThreshold then badge:Hide(); return end
    local frame=groupFrame(recipient,raid)
    if not frame then badge:Hide(); return end
    if anchor~=frame then
        badge:ClearAllPoints()
        badge:SetPoint("LEFT",frame,"RIGHT",3,0)
        anchor=frame
    end
    icon:SetTexture(safe(C_Spell and C_Spell.GetSpellTexture,spellID) or "Interface\\Icons\\Spell_Holy_HolyBolt")
    label:SetFormattedText("%d:%02d",math.floor(seconds/60),seconds%60)
    badge:Show()
end
if ForeverQOLBuffClass()~="PALADIN" then return end
local elapsed=0
driver:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed>=1 then elapsed=0; update() end
end)

-- Paladin aura choices occupy the stance bar. Read the selected stance even
-- when another Paladin's buff is the one displayed on the player.
local _,class=UnitClass("player")
if class~="PALADIN" then return end
local events=CreateFrame("Frame")
local label,pending,holder
local function public(v) return not issecretvalue or not issecretvalue(v) end

local function sameAura(unit,name)
    local aura=C_UnitAuras.GetAuraDataBySpellName(unit,name,"HELPFUL")
    if not public(aura) or type(aura)~="table" then return false end
    local source=aura.sourceUnit
    if not public(source) or not source then return false end
    if unit=="player" then
        if UnitIsUnit(source,"player") then return false end
        return UnitInParty(source) or UnitInRaid(source)
    end
    return UnitIsUnit(source,unit)
end

local function warning()
    if not ForeverQOLDB or ForeverQOLDB.auraWarning==false or UnitIsDeadOrGhost("player") then return end
    local count=GetNumShapeshiftForms()
    local index=GetShapeshiftForm()
    if not public(count) or not public(index) or type(count)~="number" or count<1 or type(index)~="number" then return end
    if index==0 then return "NO AURA",1,.24,.12 end
    if not IsInGroup() or not C_UnitAuras or not C_UnitAuras.GetAuraDataBySpellName then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return end
    local _,_,_,spell=GetShapeshiftFormInfo(index)
    if not public(spell) or not spell then return end
    local name=C_Spell.GetSpellName(spell)
    if not public(name) or not name then return end
    if sameAura("player",name) then return "AURA OVERLAP",1,.72,.12 end
    -- A self-cast copy on another Paladin is positive evidence even when the
    -- client shows only our own copy on us. Only check our aura-sharing party.
    local raid=IsInRaid()
    local subgroup
    if raid then
        local indexInRaid=UnitInRaid("player")
        if not indexInRaid then return end
        subgroup=select(3,GetRaidRosterInfo(indexInRaid))
        if not subgroup then return end
    end
    for i=1,(raid and GetNumGroupMembers() or GetNumSubgroupMembers()) do
        local unit=(raid and "raid" or "party")..i
        if (not raid or select(3,GetRaidRosterInfo(i))==subgroup) and not UnitIsUnit(unit,"player")
            and select(2,UnitClass(unit))=="PALADIN" and sameAura(unit,name) then
            return "AURA OVERLAP",1,.72,.12
        end
    end
end

-- Above the stance buttons, or wherever he dragged it. In a frame of our own, since the
-- buttons belong to the game.
local function place(anchor)
    local at=ForeverQOLDB.auraWarningAt
    holder:ClearAllPoints()
    if type(at)=="table" and type(at.x)=="number" and type(at.y)=="number" then
        holder:SetPoint("CENTER",UIParent,"BOTTOMLEFT",at.x*UIParent:GetWidth(),at.y*UIParent:GetHeight())
    else holder:SetPoint("BOTTOMLEFT",anchor,"TOPLEFT",-4,0) end
end
local function build(anchor)
    holder=CreateFrame("Frame","ForeverQOLAuraWarning",UIParent)
    holder:SetFrameStrata("MEDIUM"); holder:SetFrameLevel(20)
    holder:SetMovable(true); holder:SetClampedToScreen(true); holder:EnableMouse(true)
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart",function(self) GameTooltip:Hide(); self.moving=true; self:StartMoving() end)
    holder:SetScript("OnDragStop",function(self)
        if not self.moving then return end
        self.moving=nil; self:StopMovingOrSizing()
        local x,y=self:GetCenter()
        local w,h=UIParent:GetWidth(),UIParent:GetHeight()
        if x and y and w>0 and h>0 then ForeverQOLDB.auraWarningAt={x=x/w,y=y/h} end
        place(anchor)
    end)
    holder:SetScript("OnMouseUp",function(_,key)
        if key=="RightButton" then ForeverQOLDB.auraWarningAt=nil; place(anchor) end
    end)
    holder:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP"); GameTooltip:SetText("Aura warning",1,.82,.25)
        GameTooltip:AddLine("Drag to move it. Right-click puts it back above the stance buttons.",1,1,1,true); GameTooltip:Show()
    end)
    holder:SetScript("OnLeave",function() GameTooltip:Hide() end)
    label=holder:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    label:SetPoint("CENTER"); label:SetShadowOffset(1,-1)
    place(anchor)
end
local function update()
    pending=nil
    local anchor=StanceButton1 or StanceBarFrame or StanceBar
    if not anchor then return end
    -- The read can fail when the client changes restricted state mid-update.
    local ok,message,r,g,b=pcall(warning)
    -- Without a place of its own it goes with the buttons, also when those are hidden.
    if not ok or not message or not ForeverQOLDB.auraWarningAt and not anchor:IsVisible() then
        if holder and not holder.moving then holder:Hide() end
        return
    end
    if not holder then build(anchor) end
    label:SetText(message)
    label:SetTextColor(r,g,b)
    holder:SetSize(math.max(30,label:GetStringWidth()+8),math.max(12,label:GetStringHeight()+4))
    holder:Show()
end
local function queue()
    if not pending then pending=true; C_Timer.After(.3,update) end
end
function ForeverQOLSetAuraWarning(value)
    ForeverQOLDB.auraWarning=not not value
    queue()
end
events:SetScript("OnEvent",function(_,event,unit)
    if event=="UNIT_AURA" and unit~="player" then
        if not (unit and (unit:match("^party%d+$") or unit:match("^raid%d+$"))) then return end
        if select(2,UnitClass(unit))~="PALADIN" then return end
    end
    queue()
end)
for _,event in ipairs({"PLAYER_ENTERING_WORLD","UPDATE_SHAPESHIFT_FORM","UPDATE_SHAPESHIFT_FORMS",
    "GROUP_ROSTER_UPDATE","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST","UNIT_AURA"}) do
    events:RegisterEvent(event)
end

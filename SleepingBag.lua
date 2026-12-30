-- Sleeping bag stack timer. Own frames only; never hook the aura UI or item use.
-- Hidden tracking aura 429960 ticks Well-Rested 429959 once per minute.
-- If hidden auras are not exposed, a newly received stack anchors an estimate.
local watcher=CreateFrame("Frame")
local panel,label,clock,bar,state,previous,initialized,queued,wasTracking
local sleepItem=211527
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function number(v) return public(v) and type(v)=="number" and v==v and v or nil end
local function combat() return InCombatLockdown and InCombatLockdown() end
local example,outline
local function reset()
    state=nil
    -- The example stays up: walking around must not close it.
    if example then if panel then panel:SetScript("OnUpdate",nil) end;return end
    if panel then panel:Hide(); panel:SetScript("OnUpdate",nil) end
end
local function readAuras()
    -- No aura queries at all in combat, including when a permission API is absent.
    if combat() then return end
    local ok,well,tracking=pcall(function()
        if C_Secrets and C_Secrets.ShouldAurasBeSecret then
            local restricted=C_Secrets.ShouldAurasBeSecret()
            if not public(restricted) or restricted~=false then return end
        end
        local get=C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
        if not get then return end
        local a,b=get(429959),get(429960)
        if not public(a) or not public(b) then return end
        local stacks,expires=0,0
        if a~=nil then
            if type(a)~="table" then return end
            stacks=number(a.applications); expires=number(a.expirationTime)
            if not stacks or not expires then return end
            stacks=math.max(1,math.min(3,stacks))
        end
        if b~=nil and type(b)~="table" then return end
        return {stacks=stacks,expires=expires},b~=nil
    end)
    if ok then return well,tracking end
end
local function formatTime(t)
    t=math.max(0,math.ceil(t))
    return string.format("%d:%02d",math.floor(t/60),t%60)
end
local function draw()
    if not state then return end
    local now=GetTime()
    if state.done then
        if now>=state.done then reset(); return end
        label:SetText("Well-Rested 3/3"); clock:SetText("Ready"); bar:SetValue(1)
    else
        local remaining=state.finish-now
        label:SetText("Well-Rested "..state.stacks.."/3")
        -- At the deadline wait for the real aura; never manufacture a stack.
        clock:SetText(remaining>0 and ("~"..formatTime(remaining)) or "Checking")
        bar:SetValue(math.max(0,math.min(1,(now-state.start)/state.total)))
        if remaining < -15 then reset(); return end
    end
end
local function create()
    if panel then return end
    panel=CreateFrame("Frame","ForeverQOLSleepingBagTimer",UIParent,"BackdropTemplate")
    panel:Hide(); panel:SetPoint("TOP",UIParent,"TOP",0,-178)
    label=panel:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    clock=panel:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    bar=CreateFrame("StatusBar",nil,panel)
    bar:SetMinMaxValues(0,1)
    panel:SetMovable(true); panel:SetClampedToScreen(true); panel:EnableMouse(true); panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart",function()
        if ForeverQOLTravelDrag then ForeverQOLTravelDrag(panel,true) end
        panel:StartMoving()
    end)
    panel:SetScript("OnDragStop",function()
        panel:StopMovingOrSizing()
        local p,_,r,x,y=panel:GetPoint()
        ForeverQOLDB.sleepingBagPosition={p,r,x,y}
        if ForeverQOLTravelDrag then ForeverQOLTravelDrag(panel,false) end
    end)
    panel:SetScript("OnEnter",function()
        GameTooltip:SetOwner(panel,"ANCHOR_BOTTOM")
        GameTooltip:SetText("Sleeping bag")
        GameTooltip:AddLine("Estimated time until 3 Well-Rested stacks. Updates on each real stack.",.9,.9,.9,true)
        GameTooltip:AddLine("Move or enter combat to cancel. Drag to move.",.5,.8,1,true)
        GameTooltip:Show()
    end)
    panel:SetScript("OnLeave",function() GameTooltip:Hide() end)
    if ForeverQOLRegisterTravelFrame then ForeverQOLRegisterTravelFrame(panel,"rest") end
    local pos=ForeverQOLDB.sleepingBagPosition
    if type(pos)=="table" then
        panel:ClearAllPoints(); panel:SetPoint(pos[1],UIParent,pos[2],pos[3],pos[4])
        if ForeverQOLTravelSetManual then ForeverQOLTravelSetManual(panel) end
    end
end
local function style()
    create()
    local getIcon=C_Item and C_Item.GetItemIconByID or GetItemIcon
    local icon=getIcon and getIcon(sleepItem)
    if not public(icon) or not icon or icon==0 then icon="Interface\\Icons\\Spell_Nature_Sleep" end
    ForeverQOLStyleFlightBar(panel,label,clock,bar,icon,true)
end
function ForeverQOLRestyleSleepingBag() if panel then style() end end
-- Shows the timer without resting, to choose its place. The real one takes over.
function ForeverQOLSleepingBagExample(on)
    if on==nil then return example==true end
    if on and state or not on and not example then return end
    example=on and true or nil
    if on then
        style()
        outline=outline or ForeverQOLExampleOutline(panel,-4,4,4,-4,12,"Sleeping bag timer")
        label:SetText("Well-Rested 1/3"); clock:SetText("~1:24"); bar:SetValue(.3)
        outline:Mark(); panel:SetFrameStrata("FULLSCREEN"); panel:Show()
    else outline:Hide(); panel:SetFrameStrata("MEDIUM"); panel:Hide() end
end
local function show(stacks,now)
    ForeverQOLSleepingBagExample(false)
    style()
    if stacks>=3 then state={done=now+8}
    else
        local seconds=(3-stacks)*60
        state={stacks=stacks,start=now,total=seconds,finish=now+seconds}
    end
    local elapsed=0
    panel:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<.2 then return end
        elapsed=0; draw()
    end)
    draw(); panel:Show()
end
local function refresh()
    if not ForeverQOLDB or ForeverQOLDB.sleepingBagTimer==false then
        reset(); previous,initialized,wasTracking=nil,false,nil; return
    end
    local well,tracking=readAuras()
    if not well then reset(); previous=nil; initialized=false; wasTracking=nil; return end
    local now=GetTime()
    local speed=GetUnitSpeed and number(GetUnitSpeed("player"))
    if speed and speed>0 then reset(); previous=well; initialized=true; return end
    local gained=initialized and previous and (well.stacks>previous.stacks or
        (well.stacks>0 and well.expires>previous.expires+2))
    -- A new login/reload alone does not imply the player is sleeping.
    if gained then show(well.stacks,now)
    elseif wasTracking and not tracking then reset()
    elseif tracking and not wasTracking and not state and well.stacks<3 then show(well.stacks,now)
    elseif state and not state.done and well.stacks==0 and state.stacks>0 then reset() end
    previous=well; initialized=true; wasTracking=tracking
end
local function queue()
    if queued then return end
    queued=true
    C_Timer.After(0,function() queued=false; refresh() end)
end
function ForeverQOLSetSleepingBagTimer(enabled)
    ForeverQOLDB.sleepingBagTimer=not not enabled
    reset(); previous,initialized,wasTracking=nil,false,nil; queue()
end
function ForeverQOLResetSleepingBagPosition()
    ForeverQOLDB.sleepingBagPosition=nil
    if panel then
        panel:ClearAllPoints(); panel:SetPoint("TOP",UIParent,"TOP",0,-178)
        if ForeverQOLTravelResetPosition then ForeverQOLTravelResetPosition(panel) end
    end
end
watcher:SetScript("OnEvent",function(_,event,unit)
    if event=="UNIT_AURA" and (not public(unit) or unit~="player") then return end
    if event=="ADDON_LOADED" and unit~="ForeverQOL" then return end
    if event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_STARTED_MOVING" or event=="PLAYER_DEAD" then reset(); return end
    if event=="PLAYER_ENTERING_WORLD" then reset(); previous,initialized,wasTracking=nil,false,nil end
    queue()
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_STARTED_MOVING",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_DEAD","PLAYER_ALIVE"}) do watcher:RegisterEvent(event) end
watcher:RegisterUnitEvent("UNIT_AURA","player")

-- City mouseover blessings: prepare out of combat, cast on hardware scroll.
local button=CreateFrame("Button","ForeverQOLMouseoverBlessing",UIParent,
    "SecureActionButtonTemplate,SecureHandlerStateTemplate")
button:SetSize(1,1); button:SetPoint("BOTTOMLEFT")
button:RegisterForClicks("AnyDown","AnyUp")
button:SetAttribute("useOnKeyDown",true)
button:SetAttribute("type","macro")
button:SetAttribute("_onstate-combat",[[
    if newstate == "combat" then self:ClearBindings() end
]])
local initialized,lastSpell,lastUnit,bound=false,nil,nil,false
local function read(fn,...)
    if not fn then return nil end
    local ok,value=pcall(fn,...)
    if ok and (not issecretvalue or not issecretvalue(value)) then return value end
end
local function refresh()
    if not initialized or InCombatLockdown() then return end
    local spell,spellID
    -- A selected player's portrait is not guaranteed to supply a mouseover unit.
    local unit="mouseover"
    local selfHover=PlayerFrame and read(MouseIsOver,PlayerFrame)
    if selfHover then unit="player"
    elseif TargetFrame and read(MouseIsOver,TargetFrame) then unit="target" end
    local hovering=ForeverQOLBlessingHoverHeader and read(ForeverQOLBlessingHoverHeader.GetAttribute,
        ForeverQOLBlessingHoverHeader,"hovered")
    local enabled=selfHover and ForeverQOLDB.partyBlessingHover~=false
        or (not selfHover and ForeverQOLDB.mouseoverBlessings~=false)
    if enabled and (selfHover or not hovering)
        and read(UnitExists,unit) and read(UnitIsPlayer,unit)
        and read(UnitCanAssist,"player",unit) and not read(UnitIsDeadOrGhost,unit) then
        local family
        if selfHover and ForeverQOLRighteousFury then spell,spellID=ForeverQOLRighteousFury() end
        if not spell then spell,family,spellID=ForeverQOLBlessingForUnit(unit) end
        if spell then
            local range=unit=="player" and true or read(C_Spell and C_Spell.IsSpellInRange,spellID,unit)
            if range==nil then range=read(IsSpellInRange,spell,unit) end
            if range~=true and range~=1 then spell=nil end
        end
    end
    if spell~=lastSpell or unit~=lastUnit then
        button:SetAttribute("macrotext",spell and ("/cast [nocombat,@"..unit..",help,nodead] "..spell) or "")
        lastSpell,lastUnit=spell,unit
    end
    if spell and not bound then
        button:Execute("self:SetBindingClick(true,'MOUSEWHEELUP',self:GetName(),'LeftButton')")
        bound=true
    elseif not spell and bound then
        button:Execute("self:ClearBindings()")
        bound=false
    end
end
ForeverQOLToggleMouseoverBlessings=function()
    ForeverQOLDB.mouseoverBlessings=ForeverQOLDB.mouseoverBlessings==false
    refresh()
    DEFAULT_CHAT_FRAME:AddMessage("FQOL city mouseover blessings: "
        ..(ForeverQOLDB.mouseoverBlessings and "on" or "off").." (out of combat)")
end
local watcher=CreateFrame("Frame")
watcher:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" and addon~="ForeverQOL" then return end
    if not initialized and ForeverQOLDB and not InCombatLockdown() then
        if ForeverQOLDB.mouseoverBlessings==nil then ForeverQOLDB.mouseoverBlessings=true end
        RegisterStateDriver(button,"combat","[combat] combat; out")
        initialized=true
    end
    if event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_REGEN_ENABLED" then bound=false end
    if event=="UPDATE_MOUSEOVER_UNIT" or event=="PLAYER_TARGET_CHANGED" then
        -- Reassert a new hover's hardware binding even if its blessing name is
        -- identical to the previous person's. Do not trust a cached bound flag.
        if not InCombatLockdown() then button:Execute("self:ClearBindings()") end
        bound=false
    end
    refresh()
end)
if not ForeverQOLBuffClass() then return end
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","UPDATE_MOUSEOVER_UNIT",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","SPELLS_CHANGED","PLAYER_TARGET_CHANGED"}) do watcher:RegisterEvent(event) end
local elapsed=0
watcher:SetScript("OnUpdate",function(_,delta)
    elapsed=elapsed+delta
    if elapsed<.15 then return end
    elapsed=0; refresh()
end)

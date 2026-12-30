-- Paladin-only self Wisdom reminder, independent of blessing selection/caster.
-- Unknown/restricted aura data is never interpreted as a missing buff.
local ids={19742,19850,19852,19853,19854,25290,25894,25918}
local watcher=CreateFrame("Frame")
local badge,queued
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,...)
    if ok and public(v) then return v end
end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function hasWisdom()
    local guard=C_Secrets and C_Secrets.ShouldAurasBeSecret
    if guard and read(guard)~=false then return nil end
    -- In combat require an explicit public-aura permission and player-only API.
    if inCombat() and not guard then return nil end
    local get=C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if get then
        local complete=true
        for _,id in ipairs(ids) do
            local ok,aura=pcall(get,id)
            if not ok or not public(aura) then complete=false
            elseif aura~=nil then
                if type(aura)=="table" then return true end
                complete=false
            end
        end
        if complete then return false end
        return nil
    end
    if not inCombat() and ForeverQOLHasPartyBlessing then return ForeverQOLHasPartyBlessing("player","wisdom") end
end
local function createBadge()
    if badge or not PlayerFrame or inCombat() then return end
    badge=CreateFrame("Frame","ForeverQOLMissingWisdom",PlayerFrame,"BackdropTemplate")
    badge:SetSize(140,20)
    -- Below the personal frame; keep clear of health/mana text and Purify tags.
    badge:SetPoint("TOPRIGHT",PlayerFrame,"BOTTOMRIGHT",-5,-2)
    badge:SetFrameLevel(PlayerFrame:GetFrameLevel()+15); badge:EnableMouse(false)
    badge:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=8})
    badge:SetBackdropColor(.16,.035,.01,.94); badge:SetBackdropBorderColor(1,.55,.1,1)
    local icon=badge:CreateTexture(nil,"ARTWORK")
    icon:SetSize(16,16); icon:SetPoint("LEFT",badge,"LEFT",3,0)
    icon:SetTexture(read(C_Spell and C_Spell.GetSpellTexture,19742) or "Interface\\Icons\\Spell_Holy_SealOfWisdom")
    local label=badge:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    label:SetPoint("LEFT",icon,"RIGHT",4,0); label:SetPoint("RIGHT",badge,"RIGHT",-4,0)
    label:SetTextColor(1,.8,.3); label:SetJustifyH("LEFT")
    label:SetWordWrap(false); label:SetMaxLines(1); label:SetText("Missing Wisdom")
    badge:Hide()
end
-- Only a healer needs the mana. Judged by the talents, not the group role.
local loaded=GetTime and GetTime() or 0
local function otherSpec()
    if ForeverQOLDB.wisdomTank then return false end
    local G=ForeverQOLScoring
    if not G or not G.exportDetection then return false end
    local spec=G.exportDetection()
    -- The talents are read a moment after logging in. Without any there is no spec.
    if not spec then return GetTime()-loaded<8 end
    return spec~="Holy"
end
local function refresh()
    if not ForeverQOLDB then return end
    local ok,_,class
    if type(UnitClass)=="function" then ok,_,class=pcall(UnitClass,"player") end
    if not ok or not public(class) or class~="PALADIN" then
        if badge then badge:Hide() end
        return
    end
    createBadge(); if not badge then return end
    if ForeverQOLDB.wisdomReminder==false or read(UnitIsDeadOrGhost,"player")~=false then badge:Hide(); return end
    if otherSpec() then badge:Hide(); return end
    local present=hasWisdom()
    if present==false then badge:Show() else badge:Hide() end
end
local function queue()
    if queued then return end
    queued=true
    if C_Timer and C_Timer.After then C_Timer.After(0,function() queued=false; refresh() end)
    else queued=false; refresh() end
end
function ForeverQOLSetWisdomTank(show)
    if not ForeverQOLDB then return end
    ForeverQOLDB.wisdomTank=show and true or nil; queue()
end
function ForeverQOLSetWisdomReminder(enabled)
    if not ForeverQOLDB then return end
    ForeverQOLDB.wisdomReminder=not not enabled; queue()
end
watcher:SetScript("OnEvent",function(_,event,unit)
    if event=="UNIT_AURA" and (not public(unit) or unit~="player") then return end
    if event=="ADDON_LOADED" and unit~="ForeverQOL" and unit~="Blizzard_UnitFrame" then return end
    queue()
    -- Talents are settled about two seconds after a change.
    if event~="UNIT_AURA" and event~="ADDON_LOADED" and C_Timer then C_Timer.After(2.6,queue);C_Timer.After(8.5,queue) end
end)
for _,event in ipairs({"PLAYER_TALENT_UPDATE","CHARACTER_POINTS_CHANGED","TRAIT_CONFIG_UPDATED","ACTIVE_TALENT_GROUP_CHANGED"}) do
    if ForeverQOLBuffClass()=="PALADIN" then pcall(watcher.RegisterEvent,watcher,event) end
end
if ForeverQOLBuffClass()~="PALADIN" then return end
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","UNIT_AURA","PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED","PLAYER_ALIVE","PLAYER_DEAD","PLAYER_UNGHOST"}) do watcher:RegisterEvent(event) end

-- Enable Blizzard's combined inventory; the licensed reagent module adds bag 5.
local _,ns=...
local watcher=CreateFrame("Frame")
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function combined()
    local getter=C_CVar and C_CVar.GetCVar or GetCVar
    local value=getter and getter("combinedBags")
    return public(value) and value=="1"
end
ForeverQOLCombinedReagentsEnabled=function()
    return ns.GetOption and ns:GetOption("merge") and combined() or false
end
ForeverQOLReagentSlotsMerged=function()
    return ns.Reagents and ns.Reagents.moved>0 or false
end
local function setCombined(enabled)
    local setter=C_CVar and C_CVar.SetCVar or SetCVar
    if not setter then return false end
    setter("combinedBags",enabled and "1" or "0")
    return true
end
local function enableFirstTime()
    if not ForeverQOLDB or ForeverQOLDB.oneBagConfigured then return end
    if InCombatLockdown() then return end
    if setCombined(true) then ForeverQOLDB.oneBagConfigured=true end
end
ForeverQOLOneBagCommand=function(command)
    if InCombatLockdown() then
        DEFAULT_CHAT_FRAME:AddMessage("FQOL: change bag layout after combat."); return
    end
    if command=="on" or command=="off" then
        local enabled=command=="on"
        if not enabled then ns:SetOption("merge",false) end
        if not setCombined(enabled) then
            DEFAULT_CHAT_FRAME:AddMessage("FQOL: this client has no combined-bag setting."); return
        end
        ForeverQOLDB.oneBagConfigured=true
        if enabled then ns:SetOption("merge",true) end
        if ns.Reagents then ns.SafeCall(ns.Reagents.ApplyKeys,ns.Reagents) end
        DEFAULT_CHAT_FRAME:AddMessage("FQOL one bag: "..(enabled and "on" or "off")..".")
    else
        DEFAULT_CHAT_FRAME:AddMessage("FQOL one bag: "..(combined() and "on" or "off")
            .."; "..(ns.Reagents and ns.Reagents.state or "reagent layout not ready")
            ..". /fqol onebag on | off")
    end
end
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent",enableFirstTime)

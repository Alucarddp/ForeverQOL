-- Read OneForAll's options through its public API. Leave changes to its own UI.
local overlaps = {
    {key="flightTimerEnabled", other="flightTimes", label="Flight timer",
        setting="Flight times", default=true, disable=function()
            ForeverQOLDB.flightTimerEnabled = false
            ForeverQOLApplyFlightSettings()
        end},
    {key="autoFlightDialogue", other="flightMapNow", label="Automatic flight map",
        setting="Open the flight map at once", default=true},
    {key="gearAdvice", other="gearValue", label="Gear comparison tooltips",
        setting="Gear Value", default=true},
}
local shown = {}
local scheduled, active
local scan
local function schedule()
    if scheduled then return end
    scheduled = true
    C_Timer.After(0, function()
        scheduled = false
        scan()
    end)
end
local function loaded(name)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(name)
end
local function otherEnabled(entry)
    if not loaded("OneForAll") then return false end
    -- Version 1 API: returns the effective value, including OneForAll's defaults.
    local api = OneForAll_API
    if type(api) == "table" and type(api.GetOption) == "function" then
        local ok, value = pcall(api.GetOption, entry.other)
        if ok and value ~= nil then return value == true end
    end
    -- Older releases have no API: use the saved choice, then the known default.
    if type(OneForAllDB) ~= "table" then return false end
    local settings = OneForAllDB.qol
    if type(settings) == "table" and settings[entry.other] ~= nil then
        return settings[entry.other] == true
    end
    return entry.default == true
end
if not StaticPopupDialogs or not StaticPopup_Show then return end

local function closed()
    active = nil
    schedule()
end
StaticPopupDialogs.FOREVERQOL_FEATURE_CONFLICT = {
    text = "%s is enabled in ForeverQOL and OneForAll. If you keep ForeverQOL, turn off %s in OneForAll's Quality of Life settings.",
    button1 = "Keep ForeverQOL",
    button2 = "Later",
    button3 = "Use OneForAll",
    timeout = 0,
    hideOnEscape = true,
    whileDead = true,
    OnAccept = function(_, entry)
        ForeverQOLDB.conflictAcknowledged[entry.key] = true
    end,
    OnAlt = function(_, entry)
        if ForeverQOLDB[entry.key] == false then return end
        if entry.disable then entry.disable()
        else ForeverQOLDB[entry.key] = false end
    end,
    OnHide = closed,
}
StaticPopupDialogs.FOREVERQOL_ATLAS_CONFLICT = {
    text = "AtlasLootClassic and the Blizzard damage meter are both loaded. If you see a damage meter error, check /fqol errors for the recorded error and stack.",
    button1 = "Got it",
    timeout = 0,
    hideOnEscape = true,
    whileDead = true,
    OnAccept = function() ForeverQOLDB.conflictAcknowledged.atlasDamageMeter = true end,
    OnHide = closed,
}
-- Automatic selling already stands by for these addons; this only explains it.
StaticPopupDialogs.FOREVERQOL_JUNK_SELLERS = {
    text = "%s",
    button1 = "Got it",
    timeout = 0,
    hideOnEscape = true,
    whileDead = true,
    OnAccept = function(_, names) ForeverQOLDB.conflictAcknowledged.junkSellers = names end,
    OnHide = closed,
}
local function junkSellers()
    if not ForeverQOLOtherJunkSellers then return end
    local names, count = ForeverQOLOtherJunkSellers()
    if not names then return end
    if count > 1 then
        return names, names .. (count > 2 and " all" or " both") .. " sell grey items, and each only protects the ones it needs itself. Leave it on in just one of them."
            .. (ForeverQOLDB.autoSellJunk ~= false and " ForeverQOL leaves selling to them." or "")
    end
    if ForeverQOLDB.autoSellJunk == false then return end
    return names, names .. " already sells grey items, so ForeverQOL leaves it to that. To let ForeverQOL sell them, turn it off in " .. names .. "."
end
local function show(key, dialog, text, setting, entry)
    if StaticPopup_Show(dialog, text, setting, entry) then
        shown[key] = true
        active = true
    end
end
scan = function()
    if active or not ForeverQOLDB or (InCombatLockdown and InCombatLockdown()) then return end
    -- One thing at a time: the welcome window comes first.
    if ForeverQOLOpenSetup and ForeverQOLDB.setup~="welcomed" then return end
    ForeverQOLDB.conflictAcknowledged = ForeverQOLDB.conflictAcknowledged or {}
    local acknowledged = ForeverQOLDB.conflictAcknowledged
    if not shown.atlasDamageMeter and not acknowledged.atlasDamageMeter
        and loaded("AtlasLootClassic") and loaded("Blizzard_DamageMeter") then
        show("atlasDamageMeter", "FOREVERQOL_ATLAS_CONFLICT")
        return
    end
    -- Asked again when another addon starts selling too.
    local names, text = junkSellers()
    if names and not shown.junkSellers and acknowledged.junkSellers ~= names then
        show("junkSellers", "FOREVERQOL_JUNK_SELLERS", text, nil, names)
        return
    end
    for _, entry in ipairs(overlaps) do
        if not shown[entry.key] and not acknowledged[entry.key]
            and ForeverQOLDB[entry.key] ~= false and otherEnabled(entry) then
            show(entry.key, "FOREVERQOL_FEATURE_CONFLICT", entry.label, entry.setting, entry)
            return
        end
    end
end
function ForeverQOLCheckAddonConflicts()
    if not ForeverQOLDB or active then return end
    ForeverQOLDB.conflictAcknowledged = {}
    shown = {}
    schedule()
end
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:RegisterEvent("ADDON_LOADED")
watcher:SetScript("OnEvent", function(_, event, name)
    if event ~= "ADDON_LOADED" or name == "OneForAll" or name == "Polestar" or name == "Mastercraft"
        or name == "AtlasLootClassic" or name == "Blizzard_DamageMeter" then
        schedule()
    end
end)

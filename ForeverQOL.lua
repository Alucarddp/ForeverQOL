-- Classic taxi-map API; confirm the client's interface number before installation.
local frame = CreateFrame("Frame")
local db, routes, origin, pending, flight
local updateFlight
local hooked = false
local gossipSelected = false
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForever QOL:|r " .. text) end
local function duration(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end
local function key(a, b) return a .. "\031" .. b end
local function estimate(a, b)
    if routes[key(a, b)] then return routes[key(a, b)].seconds, false, "measured" end
    if routes[key(b, a)] then return routes[key(b, a)].seconds, true, "return estimate" end
    if ForeverQOLFlightEstimate then return ForeverQOLFlightEstimate(a,b) end
end
local timer = CreateFrame("Frame", "ForeverQOLFlightTimer", UIParent, "BackdropTemplate")
timer:SetSize(220, 32)
ForeverQOLStylePanel(timer)
local bar = CreateFrame("StatusBar", nil, timer)
bar:SetPoint("BOTTOMLEFT", timer, "BOTTOMLEFT", 5, 4)
bar:SetPoint("BOTTOMRIGHT", timer, "BOTTOMRIGHT", -5, 4)
bar:SetHeight(2)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetStatusBarColor(.30,.65,.92)
bar:SetMinMaxValues(0,1)
bar:SetValue(0)
local background=bar:CreateTexture(nil,"BACKGROUND")
background:SetAllPoints(); background:SetColorTexture(.1,.15,.2,.9)
local dragging=false
timer:SetPoint("TOP", UIParent, "TOP", 0, -130)
timer:SetMovable(true)
timer:SetClampedToScreen(true)
timer:EnableMouse(true)
timer:RegisterForDrag("LeftButton")
local function stopMoving()
    timer:StopMovingOrSizing()
    if not dragging or not db then return end
    dragging=false
    local point, _, relativePoint, x, y = timer:GetPoint()
    db.timerPosition = {point = point, relativePoint = relativePoint, x = x, y = y}
end
timer:SetScript("OnDragStart", function()
    if ForeverQOLTravelDrag then ForeverQOLTravelDrag(timer,true) end
    dragging=true; timer:StartMoving()
end)
timer:SetScript("OnDragStop", function()
    stopMoving()
    if ForeverQOLTravelDrag then ForeverQOLTravelDrag(timer,false) end
end)
timer:SetScript("OnHide", function() stopMoving(); if ForeverQOLTravelDrag then ForeverQOLTravelDrag(timer,false) end end)
-- Independent one-line labels keep the clock visible even on long routes.
local text = timer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
local clockText = timer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
timer.Destination, timer.Countdown = text, clockText
function ForeverQOLStyleFlightBar(panel,destination,countdown,progress,icon,resting)
    local size=tonumber(ForeverQOLDB and ForeverQOLDB.flightFontSize) or 14
    if size~=size then size=14 end
    size=math.max(11,math.min(18,math.floor(size)))
    panel:SetSize(280+(size-14)*10,size+30)
    if not panel.flightIcon then
        panel.flightIcon=panel:CreateTexture(nil,"ARTWORK")
        panel.flightIcon:SetTexCoord(.08,.92,.08,.92)
        panel.flightIcon:SetPoint("LEFT",panel,"LEFT",8,2)
    end
    local alliance=UnitFactionGroup and UnitFactionGroup("player")=="Alliance"
    panel.flightIcon:SetTexture(icon or (alliance and "Interface\\AddOns\\ForeverQOL\\Textures\\FlightGryphon" or "Interface\\Icons\\Ability_Mount_Wyvern_01"))
    panel.flightIcon:SetSize(size+12,size+12)
    if resting then progress:SetStatusBarColor(.35,.85,.55)
    else progress:SetStatusBarColor(.30,.65,.92) end
    local font="Fonts\\ARIALN.TTF"
    destination:SetFont(font,size,""); countdown:SetFont(font,size+2,"OUTLINE")
    destination:SetTextColor(.94,.95,1); countdown:SetTextColor(1,.84,.46)
    countdown:ClearAllPoints(); countdown:SetPoint("RIGHT",panel,"RIGHT",-12,2)
    countdown:SetSize(size*4+12,size+6); countdown:SetJustifyH("RIGHT")
    countdown:SetWordWrap(false); countdown:SetMaxLines(1)
    destination:ClearAllPoints(); destination:SetPoint("LEFT",panel.flightIcon,"RIGHT",8,0)
    destination:SetPoint("RIGHT",countdown,"LEFT",-12,0)
    destination:SetHeight(size+6); destination:SetJustifyH("LEFT")
    destination:SetWordWrap(false); destination:SetMaxLines(1)
    progress:ClearAllPoints()
    progress:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",6,4)
    progress:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-6,4); progress:SetHeight(3)
end
function ForeverQOLApplyFlightSettings()
    ForeverQOLStyleFlightBar(timer,text,clockText,bar)
    if not flight or (db and db.flightTimerEnabled==false) then timer:Hide()
    else
        local other=_G.PolestarFlightTimer
        if other and other:IsVisible() then timer:Hide() else timer:Show() end
    end
end
function ForeverQOLResetFlightPosition()
    if not db then return end
    db.timerPosition=nil
    timer:ClearAllPoints(); timer:SetPoint("TOP",UIParent,"TOP",0,-130)
    if ForeverQOLTravelResetPosition then ForeverQOLTravelResetPosition(timer) end
end
ForeverQOLStyleFlightBar(timer,text,clockText,bar)
timer:SetScript("OnEnter",function()
    if not flight then return end
    GameTooltip:SetOwner(timer,"ANCHOR_BOTTOM")
    GameTooltip:SetText(flight.to)
    if flight.seconds then
        GameTooltip:AddLine("Estimated flight: "..duration(flight.seconds),.8,.8,.8)
        GameTooltip:AddLine("Remaining: "..duration(math.max(0,flight.seconds-(GetTime()-flight.started))),.8,.8,.8)
    else GameTooltip:AddLine("Duration unavailable; +time shows elapsed flight time.",.8,.8,.8) end
    GameTooltip:AddLine("Drag to move",.4,.85,1)
    GameTooltip:Show()
end)
timer:SetScript("OnLeave",function() GameTooltip:Hide() end)

timer:Hide()

local function tooltip(button)
    if not routes or not origin or not button then return end
    local index = button:GetID()
    if TaxiNodeGetType(index) ~= "REACHABLE" then return end
    local seconds, reverse, source = estimate(origin, TaxiNodeName(index))
    if seconds then
        GameTooltip:AddLine("Flight time: " .. duration(seconds) .. (" (" .. (source or "estimate") .. ")"), 0.4, 0.85, 1)
    else
        GameTooltip:AddLine("Flight time unavailable for this route", 0.4, 0.85, 1)
    end
    GameTooltip:Show()
end
local function mapOpened()
    origin = nil
    if ForeverQOLResetFlightEstimates then ForeverQOLResetFlightEstimates() end
    for i = 1, NumTaxiNodes() do
        if TaxiNodeGetType(i) == "CURRENT" then origin = TaxiNodeName(i) end
    end
    if not hooked and TaxiNodeOnButtonEnter then
        hooksecurefunc("TaxiNodeOnButtonEnter", tooltip)
        hooked = true
    end
end
-- Quest entries are separate from the service options on the gossip page.
local function questListClear(listGetter, countGetter, legacyCountGetter)
    local checked = false
    for _, getter in ipairs({listGetter or false, countGetter or false, legacyCountGetter or false}) do
        if getter then
            local ok, value = pcall(getter)
            if not ok or (issecretvalue and issecretvalue(value)) then return false end
            if type(value) == "table" then
                if next(value) ~= nil then return false end
            elseif type(value) ~= "number" or value ~= 0 then
                return false
            end
            checked = true
        end
    end
    return checked
end
local function questDialogueClear()
    local api = C_GossipInfo or {}
    return questListClear(api.GetAvailableQuests, api.GetNumAvailableQuests, GetNumGossipAvailableQuests)
        and questListClear(api.GetActiveQuests, api.GetNumActiveQuests, GetNumGossipActiveQuests)
end
local gossipGeneration = 0
local function gossip()
    if not db or not db.autoServices or IsShiftKeyDown() or gossipSelected then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if not questDialogueClear() then return end
    if C_GossipInfo and C_GossipInfo.GetOptions and C_GossipInfo.SelectOption then
        local options = C_GossipInfo.GetOptions()
        if (issecretvalue and issecretvalue(options)) or type(options) ~= "table" then return end
        if #options == 0 then return "waiting" end
        local selected
        for _, option in ipairs(options) do
            if issecretvalue and issecretvalue(option) then return end
            for _,field in ipairs({"name","type","gossipOptionID","icon","overrideIconID","cost","money","boxMoney","isBoxed","boxText","isAvailable","isLocked","isDisabled"}) do
                if issecretvalue and issecretvalue(option[field]) then return end
            end
            if (option.cost and option.cost~=0) or (option.money and option.money~=0)
                or (option.boxMoney and option.boxMoney~=0) or option.isBoxed
                or (option.boxText and option.boxText~="") or option.isAvailable==false
                or option.isLocked or option.isDisabled then return end
            local name = type(option.name)=="string" and string.lower(option.name) or ""
            name = string.gsub(name, "[%s%.%!%?]+$", "")
            if name:match("^%s*<") then return end
            local kind = option.type
            local icon=option.overrideIconID or option.icon
            local vendorIcon=GetFileIDFromPath and GetFileIDFromPath("Interface\\GossipFrame\\VendorGossipIcon")
            if #options == 1 and (kind == "banker" or kind == "vendor"
                or (vendorIcon and icon==vendorIcon)
                or icon=="Interface\\GossipFrame\\VendorGossipIcon"
                or name == "i want to browse your goods"
                or name == "i would like to check my deposit box") then
                if selected then return end
                if type(option.gossipOptionID)=="number" then selected = option.gossipOptionID end
            end
        end
        if selected then gossipSelected = true; C_GossipInfo.SelectOption(selected) end
    elseif GetGossipOptions then
        local options = {GetGossipOptions()}
        if #options == 0 then return "waiting" end
        local selected
        for i = 1, #options, 2 do
            if #options == 2 and type(options[i])=="string" and not options[i]:match("^%s*<") and (options[i + 1] == "banker" or options[i + 1] == "vendor") then
                if selected then return end
                selected = (i + 1) / 2
            end
        end
        if selected then gossipSelected = true; SelectGossipOption(selected) end
    end
end
frame:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" and addon == "ForeverQOL" then
        ForeverQOLDB = ForeverQOLDB or {version = 1, autoServices = true, routes = {}}
        db = ForeverQOLDB
        ForeverQOLApplyFlightSettings()
        if db.timerPosition then
            local position = db.timerPosition
            timer:ClearAllPoints()
            timer:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
        end
        db.routes = db.routes or {}
        local scope = (GetRealmName() or "Unknown") .. ":" .. (UnitFactionGroup("player") or "Unknown") .. ":" .. GetLocale()
        db.routes[scope] = db.routes[scope] or {}
        routes = db.routes[scope]
        if ForeverQOLRegisterTravelFrame then ForeverQOLRegisterTravelFrame(timer,"flight") end
        if db.timerPosition and ForeverQOLTravelSetManual then ForeverQOLTravelSetManual(timer) end
        hooksecurefunc("TakeTaxiNode", function(index)
            if not origin or TaxiNodeGetType(index) ~= "REACHABLE" or UnitOnTaxi("player") then return end
            local destination = TaxiNodeName(index)
            local seconds, reverse = estimate(origin, destination)
            pending = {from = origin, to = destination, requested = GetTime(), seconds = seconds, reverse = reverse}
            frame:SetScript("OnUpdate",updateFlight)
        end)
    elseif event == "TAXIMAP_OPENED" then mapOpened()
    elseif event == "GOSSIP_SHOW" then
        gossipGeneration = gossipGeneration + 1
        local token = gossipGeneration
        if not db or not db.autoServices or IsShiftKeyDown() or gossipSelected then return end
        local function attempt(last)
            if token ~= gossipGeneration or (MerchantFrame and MerchantFrame:IsShown()) then return end
            if gossip() == "waiting" and not last then
                C_Timer.After(.2, function() attempt(true) end)
            end
        end
        -- Let other GOSSIP_SHOW handlers finish building the NPC page first.
        C_Timer.After(0, function() attempt(false) end)
    elseif event == "GOSSIP_CLOSED" or event == "MERCHANT_SHOW" or event == "BANKFRAME_OPENED" then
        gossipGeneration = gossipGeneration + 1
        gossipSelected = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        gossipGeneration = gossipGeneration + 1
        gossipSelected = false
        -- Do not record a partial trip after a reload, disconnect or loading screen.
        pending, flight = nil, nil
        timer:Hide()
    elseif event == "PLAYER_DEAD" then
        pending, flight = nil, nil
        timer:Hide()
    end
end)
local elapsed = 0
updateFlight = function(self, delta)
    elapsed = elapsed + delta
    if elapsed < 0.2 then return end
    elapsed = 0
    if pending then
        if UnitOnTaxi("player") then
            flight, pending = pending, nil
            flight.started = GetTime()
        elseif GetTime() - pending.requested > 10 then pending = nil end
    end
    if not flight then
        timer:Hide()
        if not pending then self:SetScript("OnUpdate",nil) end
        return
    end
    local seconds = GetTime() - flight.started
    if UnitOnTaxi("player") then
        local status
        if flight.seconds and flight.seconds > 0 then
            local left=math.max(0,flight.seconds-seconds)
            status=left > 0 and ("~" .. duration(left)) or "Landing"
            bar:SetValue(math.min(1, seconds/flight.seconds))
            bar:SetStatusBarColor(.30,.65,.92)
        else
            status="+" .. duration(seconds)
            bar:SetValue(0)
        end
        if status ~= flight.lastStatus then
            clockText:SetText(status)
            flight.lastStatus=status
        end
        if flight.lastDestination~=flight.to then
            text:SetText((flight.to:gsub(",.*$","")))
            flight.lastDestination=flight.to
        end
        local other=_G.PolestarFlightTimer
        if db.flightTimerEnabled==false or (other and other:IsVisible()) then timer:Hide() else timer:Show() end
    else
        if seconds >= 2 and seconds < 7200 then
            routes[key(flight.from, flight.to)] = {seconds = seconds, measuredAt = time()}
        end
        flight = nil
        timer:Hide()
        self:SetScript("OnUpdate",nil)
    end
end
-- Only pending/active flights need a driver; no idle per-frame flight polling.
frame:HookScript("OnEvent",function(self,event)
    if pending then self:SetScript("OnUpdate",updateFlight)
    elseif not flight then self:SetScript("OnUpdate",nil) end
end)

for _, event in ipairs({"ADDON_LOADED", "TAXIMAP_OPENED", "GOSSIP_SHOW", "GOSSIP_CLOSED", "MERCHANT_SHOW", "BANKFRAME_OPENED", "PLAYER_ENTERING_WORLD", "PLAYER_DEAD"}) do frame:RegisterEvent(event) end
SLASH_FOREVERQOL1 = "/fqol"
SlashCmdList.FOREVERQOL = function(command)
    if not db then return end
    local navCommand,navText=string.match(command,"^(%a+)%s*(.*)$")
    if navCommand=="go" or navCommand=="route" then
        if ForeverQOLNavigationCommand then ForeverQOLNavigationCommand(navCommand,navText) end
    elseif navCommand == "setup" then
        if ForeverQOLOpenSetup then ForeverQOLOpenSetup() end
    elseif navCommand == "timers" then
        say("Flights: compact destination + countdown bar, Polestar estimates and silent calibration. Drag to move.")
        say("Polestar integration: its visible flight timer takes priority; its boat alerts stay enabled. Our travel panels stack beneath Polestar alerts.")
    elseif command=="" or command=="settings" or command=="options" then
        if ForeverQOLOpenSettings then ForeverQOLOpenSettings() end
    elseif command=="cooldowns" then
        if ForeverQOLCooldownSettings then ForeverQOLCooldownSettings() end
    elseif command == "bags" or string.match(command, "^bags%s") then
        if ForeverQOLBagCommand then ForeverQOLBagCommand(string.match(command, "^bags%s+(%w+)") or "") end
    elseif navCommand == "onebag" then
        if ForeverQOLOneBagCommand then ForeverQOLOneBagCommand(navText) end
    elseif navCommand == "purify" then
        if ForeverQOLPurifyCommand then ForeverQOLPurifyCommand(navText) end
    elseif command == "mouseoverblessings" then
        if ForeverQOLToggleMouseoverBlessings then ForeverQOLToggleMouseoverBlessings() end
    elseif command == "grats" then
        if ForeverQOLToggleLevelGrats then ForeverQOLToggleLevelGrats() end
    elseif command == "blessingframes" then
        if ForeverQOLBlessingFrameStatus then ForeverQOLBlessingFrameStatus() end
    elseif command == "navstatus" then
        if ForeverQOLNavigationStatus then ForeverQOLNavigationStatus() end
    elseif command == "renewstatus" then
        if ForeverQOLRenewStatus then ForeverQOLRenewStatus() end
    elseif command == "bug" or command == "reportbug" then
        if ForeverQOLOpenBugReport then ForeverQOLOpenBugReport() end
    elseif command == "perf" then
        if ForeverQOLPerformanceReport then ForeverQOLPerformanceReport() end
    elseif command == "lfgperf" then
        if ForeverQOLLFGPerformance then ForeverQOLLFGPerformance() end
    elseif command == "blessingstatus" then
        if ForeverQOLBlessingStatus then ForeverQOLBlessingStatus() end
    elseif command == "hoverblessings" then
        if ForeverQOLToggleBlessingHover then ForeverQOLToggleBlessingHover() end
    elseif command == "blessings" then
        if ForeverQOLTogglePartyBlessings then ForeverQOLTogglePartyBlessings() end
    elseif command == "marker" then
        if ForeverQOLTogglePlayerMarker then ForeverQOLTogglePlayerMarker() end
    elseif command == "cooldownstatus" then
        if ForeverQOLCooldownStatus then ForeverQOLCooldownStatus() end
    elseif command == "errors" or command == "testerror" or command == "testerrors" or command == "exporterrors" then
        if ForeverQOLErrors then ForeverQOLErrors(command) end
    elseif command == "maps" then
        if ForeverQOLToggleZoneLinks then ForeverQOLToggleZoneLinks() end
    elseif command == "junk" then
        if ForeverQOLToggleAutoSell then ForeverQOLToggleAutoSell() end
    elseif command == "docks" then
        if ForeverQOLToggleDocks then ForeverQOLToggleDocks() end
    elseif string.match(command, "^gear") then
        if ForeverQOLGearProfile then ForeverQOLGearProfile(string.match(command, "^gear%s+(%w+)") or "") end
    elseif command == "mapisolate on" or command == "mapisolate off" then
        db.mapOverlayIsolation = command == "mapisolate on"
        say("Map overlay isolation set to " .. (db.mapOverlayIsolation and "on" or "off") .. ". Type /reload to apply.")
    elseif command == "blesspreview" then
        ForeverQOLToggleBlessingPreview()
    elseif command == "mapstatus" then
        say("Map overlay isolation: " .. (ForeverQOLMapOverlaysAllowed() and "off" or "on"))
        if ForeverQOLZoneLinkStatus then ForeverQOLZoneLinkStatus() end
    elseif command == "auto" then
        db.autoServices = not db.autoServices
        say("Automatic banker / vendor dialogue: " .. (db.autoServices and "on" or "off"))
    else
        local version, build, _, interface = GetBuildInfo()
        local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
        local addonVersion = metadata and metadata("ForeverQOL", "Version") or "unknown"
        say("v" .. addonVersion .. " | Client " .. version .. " (" .. build .. ") | Interface " .. interface)
        say("/fqol settings: addon options. /fqol bags: movable bag help.")
        say("Hover a flight destination for its time. Hold Shift to keep NPC dialogue. /fqol auto toggles quick services.")
    end
end




























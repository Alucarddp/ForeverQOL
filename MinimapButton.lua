local watcher=CreateFrame("Frame")
local button,library,registered,dragged
local icon="Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp"
local function prefs()
    if not ForeverQOLDB then return end
    if type(ForeverQOLDB.minimap)~="table" then ForeverQOLDB.minimap={minimapPos=225,hide=false} end
    return ForeverQOLDB.minimap
end
local function tooltip(tip)
    tip:AddLine("Forever QOL",1,.8,.3)
    tip:AddLine("Left-click: settings",1,1,1)
    tip:AddLine("Right-click: quick menu",.75,.8,.9)
    tip:AddLine("Drag: move around the minimap",.75,.8,.9)
end
function ForeverQOLLauncherClick(self,mouse,fromMinimap)
    if mouse=="RightButton" then
        ForeverQOLMenu(self,function(_,root)
            root:CreateTitle("Forever QOL")
            root:CreateButton("Settings",function() ForeverQOLOpenSettings() end)
            if ForeverQOLOpenSetup then root:CreateButton("Setup and features",function() ForeverQOLOpenSetup() end) end
            root:CreateButton("Auction upgrades",function() ForeverQOLOpenUpgrades() end)
            root:CreateButton("Dungeon upgrades",function() ForeverQOLOpenDungeonUpgrades() end)
            root:CreateButton("Open Loot Rolls",function() ForeverQOLOpenLootRolls() end)
            root:CreateCheckbox("Open on new loot rolls",ForeverQOLLootRollAutoOpen,function()
                ForeverQOLSetLootRollAutoOpen(not ForeverQOLLootRollAutoOpen())
            end)
            root:CreateButton("Class buff assignments",function() ForeverQOLOpenMiniAssignments() end)
            root:CreateButton("Open group blessings",ForeverQOLOpenBlessingPanel)
            root:CreateButton("Toggle blessing panel preview",ForeverQOLToggleBlessingPreview)
            root:CreateButton("Lua error report",function() if ForeverQOLErrors then ForeverQOLErrors("") end end)
            if fromMinimap then
                root:CreateDivider()
                root:CreateButton("Hide minimap button",function() ForeverQOLSetMinimap(false) end)
            end
        end)
    else ForeverQOLOpenSettings() end
end
local function click(self,mouse)
    if not dragged then ForeverQOLLauncherClick(self,mouse,true) end
end
local function position()
    if not button or not Minimap then return end
    local p=prefs(); if not p then return end
    local angle=math.rad(tonumber(p.minimapPos) or 225)
    local radius=(Minimap:GetWidth() or 140)/2+5
    button:ClearAllPoints()
    button:SetPoint("CENTER",Minimap,"CENTER",math.cos(angle)*radius,math.sin(angle)*radius)
end
local function createFallback()
    if button or not Minimap then return end
    button=CreateFrame("Button","ForeverQOLMinimapButton",Minimap)
    button:SetSize(32,32); button:SetFrameStrata("MEDIUM"); button:SetFrameLevel(Minimap:GetFrameLevel()+8)
    button:RegisterForClicks("LeftButtonUp","RightButtonUp"); button:RegisterForDrag("LeftButton")
    local image=button:CreateTexture(nil,"BACKGROUND")
    image:SetTexture(icon); image:SetSize(21,21); image:SetPoint("CENTER",0,0)
    local border=button:CreateTexture(nil,"OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); border:SetSize(54,54); border:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:SetScript("OnClick",click)
    button:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_LEFT"); tooltip(GameTooltip); GameTooltip:Show() end)
    button:SetScript("OnLeave",function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart",function()
        if InCombatLockdown and InCombatLockdown() then return end
        dragged=true
        button:SetScript("OnUpdate",function()
            local x,y=GetCursorPosition(); local scale=Minimap:GetEffectiveScale(); local cx,cy=Minimap:GetCenter()
            if cx and cy and scale and scale>0 then
                prefs().minimapPos=math.deg(math.atan2(y/scale-cy,x/scale-cx)); position()
            end
        end)
    end)
    button:SetScript("OnDragStop",function()
        button:SetScript("OnUpdate",nil); position()
        if C_Timer then C_Timer.After(0,function() dragged=false end) else dragged=false end
    end)
end
function ForeverQOLApplyMinimap()
    local p=prefs(); if not p then return end
    if not registered and LibStub then
        local ok,lib=pcall(function() return LibStub("LibDBIcon-1.0",true) end)
        if ok and lib then
            local object={type="launcher",icon=icon,OnClick=click,OnTooltipShow=tooltip}
            local added=pcall(lib.Register,lib,"ForeverQOL",object,p)
            if added then library=lib; registered=true; if button then button:Hide() end end
        end
    end
    if registered then
        if p.hide then library:Hide("ForeverQOL") else library:Show("ForeverQOL") end
    else
        createFallback(); if button then position(); button:SetShown(not p.hide) end
    end
end
function ForeverQOLSetMinimap(show)
    local p=prefs(); if not p then return end
    p.hide=not show; ForeverQOLApplyMinimap()
end
function ForeverQOLResetMinimap()
    local p=prefs(); if not p then return end
    p.minimapPos=225; p.hide=false
    if registered and library.Refresh then library:Refresh("ForeverQOL",p) end
    ForeverQOLApplyMinimap()
end
watcher:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" and addon~="ForeverQOL" and not button and not registered then return end
    ForeverQOLApplyMinimap()
end)
watcher:RegisterEvent("ADDON_LOADED"); watcher:RegisterEvent("PLAYER_ENTERING_WORLD")

-- Static destination labels; these do not track boat position or arrival time.
local docks = {
    [1453] = {{.22,.56,"Stormwind Harbor", "Auberdine, Darkshore", "Darkshore"}},
    [1439] = {{.31,.41,"Auberdine - Stormwind dock", "Stormwind Harbor", "Stormwind", "RIGHT", "LEFT", -4, 0},
        {.33,.40,"Auberdine - Teldrassil dock", "Rut'theran Village, Teldrassil", "Teldrassil", "BOTTOMLEFT", "TOPRIGHT", 3, 4},
        {.32,.44,"Auberdine - Eastern Kingdoms dock", "Menethil Harbor, then Southshore (loop)", "Wetlands", "TOPLEFT", "BOTTOMRIGHT", 3, -4}},
    [1438] = {{.55,.97,"Rut'theran Village", "Auberdine, Darkshore", "Darkshore"}},
    [1437] = {{.05,.64,"Menethil Harbor - Theramore dock", "Theramore Isle, Dustwallow Marsh", "Theramore"},
        {.05,.57,"Menethil Harbor - northern route", "Southshore, then Auberdine (loop)", "Darkshore"}},
    [1424] = {{.51,.70,"Southshore docks", "Auberdine, then Menethil Harbor (loop)", "Darkshore"}},
    [2548] = {{.8145,.5271,"Powderfuse Port", "Steamwheedle Port, Tanaris", "Steamwheedle Port"}},
    [1446] = {{.696,.2315,"Steamwheedle Port", "Powderfuse Port, Riverglades", "Powderfuse Port"}},
    [1445] = {{.72,.56,"Theramore Isle", "Menethil Harbor, Wetlands", "Wetlands"}},
    [1413] = {{.64,.39,"Ratchet", "Booty Bay, Stranglethorn Vale", "Booty Bay"}},
    [1434] = {{.26,.73,"Booty Bay", "Ratchet, The Barrens", "Ratchet"}},
    [1444] = {{.43,.43,"The Forgotten Coast", "Feathermoon Stronghold", "Feathermoon"},
        {.31,.40,"Feathermoon Stronghold", "The Forgotten Coast, Feralas", "Feralas"}},
}
local pins, attached = {}, false
local function refresh()
    if not attached then return end
    for _, pin in ipairs(pins) do pin:Hide() end
    if not WorldMapFrame:IsShown() then return end
    if ForeverQOLDB and ForeverQOLDB.boatDocks == false then return end
    local canvas = WorldMapFrame:GetCanvas()
    local scale = 1 / math.max(.01, WorldMapFrame:GetCanvasScale())
    for i, dock in ipairs(docks[WorldMapFrame:GetMapID()] or {}) do
        local pin = pins[i]
        if not pin then
            pin = CreateFrame("Button", nil, canvas)
            pin:SetSize(24,24)
            pin:SetFrameStrata("HIGH")
            pin:SetFrameLevel(math.max(121,canvas:GetFrameLevel()+31))
            pin:EnableMouse(true)
            local icon = pin:CreateTexture(nil,"ARTWORK")
            icon:SetAllPoints()
            icon:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\HarbourAnchor")
            local label = pin:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
            label:SetFont("Fonts\\ARIALN.TTF", 13, "OUTLINE")
            label:SetShadowColor(0,0,0,1)
            label:SetShadowOffset(1,-1)
            pin.label = label
            label:SetTextColor(1,.78,.25)
            pin:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(self.dockName)
                GameTooltip:AddLine("Boat to: " .. self.route,1,1,1,true)
                GameTooltip:Show()
            end)
            pin:SetScript("OnLeave",function() GameTooltip:Hide() end)
            pins[i]=pin
        end
        pin.dockName,pin.route=dock[3],dock[4]
        local size = WorldMapFrame:GetMapID() == 1439 and 20 or 24
        pin:SetSize(size,size)
        pin.label:SetText(dock[5])
        pin.label:ClearAllPoints()
        pin.label:SetPoint(dock[6] or "LEFT", pin, dock[7] or "RIGHT", dock[8] or 4, dock[9] or 0)
        pin:SetScale(scale)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER",canvas,"TOPLEFT",canvas:GetWidth()*dock[1]/scale,-canvas:GetHeight()*dock[2]/scale)
        pin:Show()
    end
end
local function attach()
    if not ForeverQOLMapOverlaysAllowed() then return end
    if attached or not WorldMapFrame or not WorldMapFrame.GetCanvas then return end
    attached=true
    ForeverQOLRegisterMapOverlay("boat-docks",refresh)
    refresh()
end
local loader=CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent",attach)
attach()
ForeverQOLToggleDocks=function()
    if not ForeverQOLDB then return end
    ForeverQOLDB.boatDocks = ForeverQOLDB.boatDocks == false
    refresh()
    if ForeverQOLRefreshShippingRoutes then ForeverQOLRefreshShippingRoutes() end
    DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: dock markers " .. (ForeverQOLDB.boatDocks and "on" or "off"))
end

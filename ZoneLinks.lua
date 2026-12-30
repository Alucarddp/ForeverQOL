-- Independently authored map links. Coordinates mark approximate road approaches.
-- Uses Blizzard's arrow atlas; no Leatrix code, art or data is bundled.
-- Exit availability cross-checked against Forever's zone catalogue; see ZoneLinks-coverage.md.
local exits={}
local function road(a,ax,ay,ad,b,bx,by,bd,note)
    exits[a]=exits[a] or {}; exits[b]=exits[b] or {}
    table.insert(exits[a],{b,ax,ay,ad,note})
    table.insert(exits[b],{a,bx,by,bd,note})
end
road(1453,0.74,0.88,"S",1429,0.18,0.15,"NW")
road(1429,0.12,0.8,"W",1436,0.61,0.1,"NE")
road(1429,0.94,0.72,"E",1433,0.1,0.72,"W")
road(1429,0.45,0.95,"S",1431,0.46,0.05,"N","River crossing")
road(1436,0.98,0.5,"E",1431,0.05,0.48,"W")
road(1431,0.91,0.1,"NE",1433,0.12,0.94,"S")
road(1431,0.96,0.41,"E",1430,0.07,0.35,"W")
road(1430,0.95,0.34,"E",1435,0.05,0.4,"W")
road(1435,0.35,0.91,"S",1419,0.5,0.05,"N")
road(1431,0.44,0.96,"S",1434,0.38,0.05,"N")
road(1433,0.48,0.05,"N",1428,0.82,0.92,"SE")
road(1428,0.33,0.07,"N",1427,0.35,0.91,"S","Blackrock Mountain passage")
road(1427,0.98,0.75,"E",1418,0.03,0.64,"W")
road(1432,0.78,0.95,"S",1418,0.51,0.04,"N")
road(1426,0.97,0.51,"E",1432,0.08,0.51,"W")
road(1426,0.84,0.31,"NE",1432,0.18,0.15,"NW","Northern tunnel")
road(1426,0.53,0.36,"N",1455,0.15,0.86,"SW")
road(1432,0.25,0.05,"N",1437,0.53,0.93,"S","Dun Algaz")
road(1437,0.52,0.06,"N",1417,0.44,0.95,"S","Thandol Span")
road(1417,0.2,0.3,"W",1424,0.82,0.57,"E","Thoradin's Wall road")
road(1424,0.14,0.46,"W",1421,0.66,0.8,"SE")
road(1421,0.67,0.05,"N",1420,0.54,0.75,"S")
road(1420,0.62,0.68,"S",1458,0.66,0.2,"N","Lordaeron entrance / lifts")
road(1420,0.84,0.7,"E",1422,0.29,0.57,"W","The Bulwark")
road(1422,0.7,0.5,"E",1423,0.06,0.56,"W")
road(1422,0.69,0.17,"E",1423,0.08,0.27,"W","Northern crossing")
road(1425,0.25,0.46,"N",1422,0.65,0.89,"SE")
road(1424,0.85,0.31,"NE",1425,0.1,0.56,"SW")
road(1424,0.55,0.17,"N",1416,0.51,0.66,"S")
road(1416,0.81,0.36,"NE",1422,0.44,0.86,"S")
road(1417,0.78,0.04,"N",1425,0.68,0.94,"S","Mountain road; approximate approach")
road(1424,0.64,0.09,"N",1422,0.48,0.91,"S","Via Alterac Mountains")
road(1433,0.43,0.15,"NE",2548,0.16,0.7,"SW","Riverglades road; approximate approach")
road(1418,0.52,0.97,"S",2548,0.3,0.36,"N","Riverglades road; approximate approach")
road(1435,0.96,0.03,"NE",2548,0.54,0.9,"SW","Riverglades road; approximate approach")
local kalimdorExits = {
    [1439] = {{1440, .43, .96, "S"}}, -- Darkshore
    [1440] = {{1439, .19, .17, "NW"}, {1413, .69, .86, "S"}, -- Ashenvale
        {1442, .43, .71, "SW"}, {1448, .56, .31, "N"}, {1447, .94, .48, "E"}, {1454, .92, .66, "SE"}},
    [1413] = {{1440, .48, .06, "N"}, {1411, .63, .19, "E"}, -- The Barrens
        {1412, .45, .59, "W"}, {1442, .36, .28, "NW"}, {1445, .50, .79, "E"},
        {1441, .44, .91, "S"}},
    [1411] = {{1413, .35, .42, "W"}, {1454, .46, .12, "N"}}, -- Durotar
    [1412] = {{1413, .68, .60, "E"}, {1456, .52, .31, "NW"}, {1456, .37, .34, "NE"}}, -- Mulgore
    [1442] = {{1440, .78, .42, "NE"}, {1413, .79, .91, "SE"}, -- Stonetalon
        {1443, .29, .76, "SW"}},
    [1443] = {{1442, .55, .06, "N"}, {1444, .41, .90, "S"}}, -- Desolace
    [1444] = {{1443, .46, .03, "N"}, {1441, .89, .41, "E"}}, -- Feralas
    [1445] = {{1413, .30, .48, "W"}}, -- Dustwallow Marsh
    [1441] = {{1413, .32, .24, "NW"}, {1444, .09, .12, "W"}, -- Thousand Needles
        {1446, .78, .94, "S"}},
    [1446] = {{1441, .51, .25, "N"}, {1449, .27, .57, "W"}}, -- Tanaris
    [1449] = {{1446, .71, .77, "E"}, {1451, .30, .18, "NW"}}, -- Un'Goro
    [1451] = {{1449, .82, .14, "E"}}, -- Silithus
    [1447] = {{1440, .11, .75, "W"}}, -- Azshara
    -- Timbermaw Hold branches share an entrance; separate their map buttons.
    [1448] = {{1440, .56, .87, "S"}, {1450, .64, .08, "N"},
        {1452, .68, .08, "E"}}, -- Felwood
    [1450] = {{1448, .34, .73, "SW"}, {1452, .38, .73, "SE"}}, -- Moonglade
    [1452] = {{1448, .26, .35, "W"}, {1450, .30, .35, "NW"}}, -- Winterspring
    [1454] = {{1411, .49, .94, "S"}, {1440, .03, .32, "W"}}, -- Orgrimmar
    [1456] = {{1412, .55, .27, "SE"}, {1412, .37, .58, "SW"}}, -- Thunder Bluff lift
    [1438] = {{1457, .39, .54, "W"}}, -- Teldrassil
    [1457] = {{1438, .87, .42, "E"}}, -- Darnassus
}
for mapID,links in pairs(kalimdorExits) do exits[mapID]=links end
-- Audited exceptions: do not invent entrance positions just to fill a map.
local pending={
    [2548]="Riverglades: three approaches marked; the Burning Steppes connection still needs an entrance position.",
    [2482]="Mount Hyjal: Winterspring connection known; entrance coordinates still need verification.",
    [2652]="Shen'dralas: Desolace connection known; entrance coordinates still need verification.",
    [2521]="Zephras Isle is a separate starting island; departure uses transport/quests, not an adjoining road.",
}
local rotation = {N = 0, NE = -math.pi/4, E = -math.pi/2, S = math.pi, W = math.pi/2, NW = math.pi/4, SW = math.pi*3/4, SE = -math.pi*3/4}
local pins, attached = {}, false
local function enabled() return not ForeverQOLDB or ForeverQOLDB.zoneLinks ~= false end
local function refresh()
    if not WorldMapFrame or not attached then return end
    for _, pin in ipairs(pins) do pin:Hide() end
    if not WorldMapFrame:IsShown() or not enabled() then return end
    local canvas = WorldMapFrame:GetCanvas()
    local scale = 1 / math.max(.01, WorldMapFrame:GetCanvasScale())
    for i, exit in ipairs(exits[WorldMapFrame:GetMapID()] or {}) do
        local info = C_Map.GetMapInfo(exit[1])
        if info then
            local pin = pins[i]
            if not pin then
                pin = CreateFrame("Button", nil, canvas)
                pin:SetFrameStrata("HIGH")
                pin:SetFrameLevel(math.max(120, canvas:GetFrameLevel() + 30))
                pin:EnableMouse(true)
                pin:RegisterForClicks("LeftButtonUp")
                pin:SetSize(28, 32)
                local arrow = pin:CreateTexture(nil, "ARTWORK")
                arrow:SetAllPoints()
                arrow:SetAtlas("Garr_LevelUpgradeArrow")
                arrow:SetVertexColor(.25, 1, .25)
                pin.arrow = arrow
                pin:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(self.destinationName)
                    if self.note then GameTooltip:AddLine(self.note,1,.85,.3,true) end
                    GameTooltip:Show()
                end)
                pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
                pin:SetScript("OnClick", function(self, button)
                    if button ~= "LeftButton" then return end
                    GameTooltip:Hide()
                    local destination = self.destination
                    local ok, failure = pcall(function()
                        if OpenWorldMap then OpenWorldMap(destination)
                        else WorldMapFrame:SetMapID(destination) end
                    end)
                    if not ok then
                        DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: map switching failed: " .. tostring(failure))
                    end
                end)
                pins[i] = pin
            end
            pin.destination, pin.destinationName, pin.note = exit[1], info.name, exit[5]
            pin:SetScale(scale)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", canvas:GetWidth() * exit[2] / scale, -canvas:GetHeight() * exit[3] / scale)
            pin.arrow:SetRotation(rotation[exit[4]] or 0)
            pin:Show()
        end
    end
end
ForeverQOLZoneLinkStatus = function()
    local id = WorldMapFrame and WorldMapFrame:GetMapID()
    if pending[id] then DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: "..pending[id]) end
    DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: zone arrows " .. (enabled() and "on" or "off") .. "; map " .. tostring(id) .. "; exits " .. tostring(id and exits[id] and #exits[id] or 0))
end
local function attach()
    if not ForeverQOLMapOverlaysAllowed() then return end
    if attached or not WorldMapFrame or not WorldMapFrame.GetCanvas then return end
    attached = true
    ForeverQOLRegisterMapOverlay("zone-links",refresh)
    refresh()
end
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", attach)
attach()
ForeverQOLToggleZoneLinks = function()
    if not ForeverQOLDB then return end
    ForeverQOLDB.zoneLinks = not enabled()
    refresh()
    DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: zone arrows " .. (enabled() and "on" or "off"))
end

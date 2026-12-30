-- Decorative charts, not the exact path or current position of a ship.
local ports = {
    rut={.145,.165,"Rut'theran"}, aub={.205,.265,"Auberdine"},
    men={.745,.47,"Menethil Harbor"}, south={.76,.43,"Southshore"},
    sw={.705,.69,"Stormwind"}, ther={.30,.62,"Theramore"},
    rat={.30,.53,"Ratchet"}, booty={.70,.81,"Booty Bay"},
    steam={.33,.82,"Steamwheedle Port"}, powder={.82,.60,"Powderfuse Port"},
    fera={.14,.70,"Feathermoon"}, coast={.175,.70,"Forgotten Coast"},
}
-- Cubic control points keep the ocean crossings away from the Maelstrom.
local routes = {
    {"rut","aub",.12,.22,.16,.27},
    {"aub","sw",.30,.40,.58,.72},
    {"south","aub",.65,.28,.34,.20,"Southshore to Auberdine"},
    {"men","south",.71,.47,.71,.43,"Menethil Harbor to Southshore"},
    {"aub","men",.33,.31,.62,.36,"Auberdine to Menethil Harbor"},
    {"men","ther",.64,.54,.43,.69},
    {"rat","booty",.39,.77,.57,.87},
    {"steam","powder",.48,.98,.87,.94},
    {"fera","coast",.15,.73,.17,.73},
}
local layer, attached
local function hover(frame, title, detail)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(detail,1,.88,.65,true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local function refresh()
    if not attached then return end
    if layer then layer:Hide() end
    if not WorldMapFrame:IsShown() then return end
    local info=C_Map.GetMapInfo(WorldMapFrame:GetMapID())
    if not info then return end
    if info.mapID~=947 and info.name~="Azeroth" then return end
    if ForeverQOLDB and ForeverQOLDB.boatDocks==false then return end
    local canvas=WorldMapFrame:GetCanvas()
    if not layer then
        layer=CreateFrame("Frame",nil,canvas)
        layer:SetAllPoints(canvas)
        layer:SetFrameLevel(canvas:GetFrameLevel()+8)
        layer:EnableMouse(false)
        layer.lines,layer.hits,layer.ports={},{},{}
    end
    local w,h=canvas:GetWidth(),canvas:GetHeight()
    local scale=1/math.max(.01,WorldMapFrame:GetCanvasScale())
    local n=0
    for _,route in ipairs(routes) do
        local a,b=ports[route[1]],ports[route[2]]
        local function point(t)
            local u=1-t
            return (u*u*u*a[1]+3*u*u*t*route[3]+3*u*t*t*route[5]+t*t*t*b[1])*w,
                -(u*u*u*a[2]+3*u*u*t*route[4]+3*u*t*t*route[6]+t*t*t*b[2])*h
        end
        for step=0,47,2 do
            n=n+1
            local line=layer.lines[n]
            if not line then
                line=layer:CreateLine(nil,"ARTWORK")
                line:SetColorTexture(.35,.55,.8,.85)
                layer.lines[n]=line
                local hit=CreateFrame("Frame",nil,layer)
                hover(hit,route[7] or (a[3] .. " / " .. b[3]),"Shipping route - approximate chart")
                layer.hits[n]=hit
            end
            local x,y=point(step/48)
            local ex,ey=point((step+1)/48)
            line:SetThickness(1.5*scale)
            line:SetStartPoint("TOPLEFT",layer,x,y)
            line:SetEndPoint("TOPLEFT",layer,ex,ey)
            local hit=layer.hits[n]
            hit:SetSize(10*scale,10*scale)
            hit:ClearAllPoints()
            hit:SetPoint("CENTER",layer,"TOPLEFT",(x+ex)/2,(y+ey)/2)
        end
    end
    for key,port in pairs(ports) do
        local pin=layer.ports[key]
        if not pin then
            pin=CreateFrame("Frame",nil,layer)
            local glyph=pin:CreateTexture(nil,"OVERLAY")
            glyph:SetAllPoints()
            glyph:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\HarbourAnchor")
            hover(pin,port[3],"Boat harbour")
            layer.ports[key]=pin
        end
        pin:SetSize(16*scale,16*scale)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER",layer,"TOPLEFT",port[1]*w,-port[2]*h)
    end
    layer:Show()
end
local function attach()
    if not ForeverQOLMapOverlaysAllowed() then return end
    if attached or not WorldMapFrame or not WorldMapFrame.GetCanvas then return end
    attached=true
    ForeverQOLRegisterMapOverlay("shipping-routes",refresh)
    ForeverQOLRefreshShippingRoutes=refresh
    refresh()
end
local loader=CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent",attach)
attach()

-- Sample from an independent frame so overlay callbacks never run synchronously
-- inside Blizzard's map show/hide sequence.
local callbacks={}
local owner
local isolated
function ForeverQOLMapOverlaysAllowed()
    if not ForeverQOLDB then return false end
    if isolated==nil then isolated=ForeverQOLDB.mapOverlayIsolation==true end
    return not isolated
end
local function invoke(entry)
    local ok,err=pcall(entry.callback)
    if not ok then geterrorhandler()(err) end
end
local function dispatch(changed,hidden)
    for _,entry in pairs(callbacks) do
        if changed or hidden or entry.live then invoke(entry) end
    end
end
local grip, moving
local function updateGrip(map,opened)
    if InCombatLockdown() then return end
    if moving and not IsMouseButtonDown("LeftButton") then
        map:StopMovingOrSizing()
        moving=false
    end
    if map.IsMaximized and map:IsMaximized() then
        if grip then grip:Hide() end
        return
    end
    if not grip then
        grip=CreateFrame("Button",nil,map)
        grip:SetSize(72,18)
        grip:SetPoint("TOPLEFT",map,"TOPLEFT",72,-4)
        grip:SetFrameLevel(map:GetFrameLevel()+30)
        grip:SetNormalFontObject("GameFontNormalSmall")
        grip:SetHighlightFontObject("GameFontHighlightSmall")
        grip:SetText("Move map")
        grip:RegisterForDrag("LeftButton")
        grip:SetScript("OnDragStart",function()
            if InCombatLockdown() or (map.IsMaximized and map:IsMaximized()) then return end
            map:SetMovable(true)
            map:SetClampedToScreen(true)
            map:StartMoving()
            moving=true
        end)
        local function finish()
            if not moving or InCombatLockdown() then return end
            map:StopMovingOrSizing()
            moving=false
            local x,y=map:GetCenter()
            if x and y then ForeverQOLDB.worldMapCenter={x=x,y=y} end
        end
        grip:SetScript("OnDragStop",finish)
        grip:SetScript("OnHide",finish)
        opened=true
    end
    if opened or not grip:IsShown() then
        local pos=ForeverQOLDB.worldMapCenter
        if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number" then
            map:SetClampedToScreen(true)
            map:ClearAllPoints()
            map:SetPoint("CENTER",UIParent,"BOTTOMLEFT",pos.x,pos.y)
        end
        grip:Show()
    end
end
local function attach()
    if owner or not ForeverQOLMapOverlaysAllowed() then return end
    owner=CreateFrame("Frame","ForeverQOLMapOverlayDriver",UIParent)
    local elapsed=0
    local lastID,lastScale,lastWidth,lastHeight
    local visible=false
    owner:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt; if elapsed<.2 then return end; elapsed=0
        local map=WorldMapFrame
        if not map or not map.GetCanvas or not map:IsShown() then
            if visible then visible=false; dispatch(false,true) end
            return
        end
        local canvas=map:GetCanvas()
        if not canvas then return end
        local id,scale,w,h=map:GetMapID(),map:GetCanvasScale(),canvas:GetWidth(),canvas:GetHeight()
        if issecretvalue and (issecretvalue(id) or issecretvalue(scale) or issecretvalue(w) or issecretvalue(h)) then return end
        updateGrip(map,not visible)
        local changed=not visible or id~=lastID or scale~=lastScale or w~=lastWidth or h~=lastHeight
        visible=true
        lastID,lastScale,lastWidth,lastHeight=id,scale,w,h
        dispatch(changed)
    end)
end
function ForeverQOLRegisterMapOverlay(key,callback,live)
    if not ForeverQOLMapOverlaysAllowed() then return end
    callbacks[key]={callback=callback,live=live}
    attach()
    -- Only our widgets are refreshed; no call into native refresh/lifecycle code.
    if owner and WorldMapFrame:IsShown() then invoke(callbacks[key]) end
end
local loader=CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED"); loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent",function() attach(); if owner then loader:UnregisterAllEvents() end end)

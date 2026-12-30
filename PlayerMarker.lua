-- An independent visual overlay. Do not alter native unit pin sizes, inspect
-- data providers, or hook Blizzard's pin Refresh: quest pins share that lifecycle.
local marker,attached
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function number(v) return public(v) and type(v)=="number" and v==v and v>-math.huge and v<math.huge end
local function hide() if marker then marker:Hide() end end
local function update()
    if not marker or not ForeverQOLDB or ForeverQOLDB.highResolutionPlayerMarker==false
        or not WorldMapFrame:IsShown() then hide(); return end
    local ok,pos=pcall(C_Map.GetPlayerMapPosition,WorldMapFrame:GetMapID(),"player")
    if not ok or not public(pos) or not pos then hide(); return end
    local good,x,y=pcall(function()
        if number(pos.x) and number(pos.y) then return pos.x,pos.y end
        if type(pos.GetXY)=="function" then return pos:GetXY() end
    end)
    if not good or not number(x) or not number(y) or x<0 or x>1 or y<0 or y>1 then hide(); return end
    local canvas=WorldMapFrame:GetCanvas()
    local zoom,w,h=WorldMapFrame:GetCanvasScale(),canvas:GetWidth(),canvas:GetHeight()
    if not number(zoom) or zoom<=0 or not number(w) or not number(h) then hide(); return end
    local scale=1/zoom
    marker:SetScale(scale); marker:SetSize(22,22); marker:ClearAllPoints()
    marker:SetPoint("CENTER",canvas,"TOPLEFT",w*x/scale+2,-h*y/scale)
    marker:Show()
end
local function attach()
    if not ForeverQOLMapOverlaysAllowed() then return end
    if attached or not ForeverQOLDB or not WorldMapFrame or not WorldMapFrame.GetCanvas
        or not C_Map or not C_Map.GetPlayerMapPosition then return end
    local canvas=WorldMapFrame:GetCanvas()
    marker=CreateFrame("Frame",nil,canvas)
    marker:SetFrameLevel(canvas:GetFrameLevel()+150); marker:EnableMouse(false)
    local art=marker:CreateTexture(nil,"OVERLAY"); art:SetAllPoints()
    art:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\BlueGlobe")
    marker:Hide(); attached=true
    ForeverQOLRegisterMapOverlay("player-marker",update,true)
end
ForeverQOLTogglePlayerMarker=function()
    ForeverQOLDB.highResolutionPlayerMarker=ForeverQOLDB.highResolutionPlayerMarker==false
    attach(); update()
    DEFAULT_CHAT_FRAME:AddMessage("FQOL blue player marker: "..(ForeverQOLDB.highResolutionPlayerMarker~=false and "on" or "off"))
end
local loader=CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED"); loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent",attach)

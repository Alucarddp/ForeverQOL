-- Tells you when a rare is up: a box with his portrait and a click to target him. Looks at
-- what the game itself shows: marks on the minimap, nameplates, your mouse and your group.
local _,ns=...
local R={}
ns.RareAlert=R
local STAY,AGAIN=45,600
local frame,face,title,line,way,click
local shown,armed -- what the box is about, and whether the secure button is over it
local told={} -- who was reported, and when
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function text(v) return public(v) and type(v)=="string" and v~="" and v or nil end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,...)
    if ok and public(v) then return v end
end
local function combat() return InCombatLockdown and InCombatLockdown() and true or false end
-- Until you choose: on, unless RareScanner does the same already.
function R.on()
    local v=ForeverQOLDB and ForeverQOLDB.rareAlert
    if v~=nil then return v==true end
    return read(C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded,"RareScanner")~=true
end
function R.set(on)
    ForeverQOLDB.rareAlert=on and true or false
    if not on then R.hide() end
end
local function place()
    local at=ForeverQOLDB.rareAlertAt
    frame:ClearAllPoints()
    if type(at)=="table" and type(at.x)=="number" and type(at.y)=="number" then
        frame:SetPoint("CENTER",UIParent,"BOTTOMLEFT",at.x*UIParent:GetWidth(),at.y*UIParent:GetHeight())
    else frame:SetPoint("TOP",UIParent,"TOP",0,-190) end
end
-- Only a secure button may target, and that cannot be shown, hidden or moved in a fight. So
-- it is a button of its own on top of the box, tied to the screen and not to the box.
local function arm()
    if combat() then return end
    local name=shown and shown.name
    if name and frame:IsShown() then
        local x,y=frame:GetCenter()
        if not x or not y then return end
        click:ClearAllPoints();click:SetSize(frame:GetWidth()-62,frame:GetHeight())
        click:SetPoint("LEFT",UIParent,"BOTTOMLEFT",x-frame:GetWidth()/2,y)
        local skull=ForeverQOLDB.bossSkull~=false
        click:SetAttribute("macrotext1",(skull and "/cleartarget\n" or "").."/targetexact "..name..(skull and "\n/tm [harm,nodead] !8" or ""))
        if not armed then armed=true;RegisterStateDriver(click,"visibility","[combat] hide; show") end
    elseif armed then
        armed=nil;UnregisterStateDriver(click,"visibility");click:Hide()
    end
end
function R.hide()
    shown=nil
    if frame then frame:Hide();arm() end
end
local function button(label,wide)
    local b=CreateFrame("Button",nil,frame)
    b:SetSize(wide,20)
    local back=b:CreateTexture(nil,"BACKGROUND");back:SetAllPoints();back:SetColorTexture(.16,.14,.10,.95)
    local over=b:CreateTexture(nil,"HIGHLIGHT");over:SetAllPoints();over:SetColorTexture(1,.82,.25,.18)
    local t=b:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");t:SetPoint("CENTER");t:SetText(label)
    return b
end
local function build()
    frame=CreateFrame("Frame","ForeverQOLRareAlert",UIParent,"BackdropTemplate")
    frame:SetSize(290,58);frame:SetFrameStrata("HIGH");frame:SetClampedToScreen(true)
    frame:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    frame:SetBackdropColor(.03,.03,.035,.92);frame:SetBackdropBorderColor(1,.80,.25,1)
    frame:SetMovable(true);frame:EnableMouse(true);frame:RegisterForDrag("LeftButton")
    local function drag() if not combat() then frame.moving=true;frame:StartMoving() end end
    local function drop()
        if not frame.moving then return end
        frame.moving=nil;frame:StopMovingOrSizing()
        local x,y=frame:GetCenter()
        local w,h=UIParent:GetWidth(),UIParent:GetHeight()
        if x and y and w>0 and h>0 then ForeverQOLDB.rareAlertAt={x=x/w,y=y/h} end
        place();arm()
    end
    frame:SetScript("OnDragStart",drag);frame:SetScript("OnDragStop",drop)
    frame:SetScript("OnMouseUp",function(_,key) if key=="RightButton" then R.hide() end end)
    local glow=frame:CreateTexture(nil,"BORDER");glow:SetPoint("TOPLEFT",1,-1);glow:SetPoint("BOTTOMRIGHT",-1,1);glow:SetColorTexture(1,.80,.25,1)
    face=frame:CreateTexture(nil,"ARTWORK");face:SetSize(46,46);face:SetPoint("LEFT",6,0)
    title=frame:CreateFontString(nil,"OVERLAY","GameFontNormal");title:SetPoint("TOPLEFT",60,-11);title:SetWidth(166);title:SetJustifyH("LEFT");title:SetWordWrap(false)
    line=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");line:SetPoint("TOPLEFT",60,-32);line:SetWidth(166);line:SetJustifyH("LEFT");line:SetWordWrap(false)
    local x=button("X",20);x:SetPoint("TOPRIGHT",-5,-5);x:SetScript("OnClick",R.hide)
    way=button("Arrow",50);way:SetPoint("BOTTOMRIGHT",-5,5)
    way:SetScript("OnClick",function()
        if shown and shown.go then shown.go();R.hide() end
    end)
    frame:SetScript("OnUpdate",function(_,dt)
        frame.t=(frame.t or 0)+dt
        -- A few flashes, then quiet.
        glow:SetAlpha(frame.t<2.4 and .30*math.abs(math.sin(frame.t*math.pi/.8)) or 0)
        if frame.t>STAY and not frame.moving and not frame:IsMouseOver() then R.hide() end
    end)
    click=CreateFrame("Button","ForeverQOLRareAlertTarget",UIParent,"SecureActionButtonTemplate")
    click:SetFrameStrata("DIALOG");click:RegisterForClicks("AnyDown","AnyUp");click:SetAttribute("type1","macro")
    click:RegisterForDrag("LeftButton");click:SetScript("OnDragStart",drag);click:SetScript("OnDragStop",drop)
    click:SetScript("PostClick",function(_,key,down)
        if down then return end
        if key=="RightButton" then R.hide();return end
        local found=read(UnitExists,"target")==true
        line:SetText(found and "Targeted" or "Not in range yet, click again")
        -- Enough said once he is the target.
        if found and frame.t and frame.t<STAY-4 then frame.t=STAY-4 end
    end)
    click:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_BOTTOM");GameTooltip:SetText(shown and shown.name or "Rare",1,.82,.25)
        GameTooltip:AddLine("Click: target him",1,1,1);GameTooltip:AddLine("Right-click: close",1,1,1);GameTooltip:AddLine("Drag: move this box",.75,.8,.9);GameTooltip:Show()
    end)
    click:SetScript("OnLeave",function() GameTooltip:Hide() end)
    click:Hide();frame:Hide()
    place()
end
-- name: as the game spells it, or nothing when it keeps that to itself. unit: for the
-- portrait. go: leads there, where there is a route.
function R.show(name,unit,display,go)
    if not frame then build() end
    shown={name=name,go=go}
    title:SetText((name or "A rare").." is up!")
    local level=unit and read(UnitLevel,unit)
    local near=type(level)=="number" and level>0 and "Level "..level or "Rare"
    line:SetText(near..(name and (combat() and " - after the fight: click to target" or " - click to target") or " - look for his nameplate"))
    way:SetShown(go~=nil)
    local ok=unit and type(SetPortraitTexture)=="function" and pcall(SetPortraitTexture,face,unit)
    if not ok and display and type(SetPortraitTextureFromCreatureDisplayID)=="function" then ok=pcall(SetPortraitTextureFromCreatureDisplayID,face,display) end
    if not ok then face:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03") end
    frame.t=0
    frame:Show();arm()
    if ForeverQOLDB.rareAlertSound~=false and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound,SOUNDKIT.RAID_WARNING) end
end
function R.example() R.show("Deathsworn Captain",nil,nil,nil) end
-- Once per rare, until he may be back.
local function fresh(key)
    local now=GetTime()
    if told[key] and now-told[key]<AGAIN then return false end
    told[key]=now
    return true
end
local function report(name,guid,unit)
    if not fresh(name or guid or "a rare") then return end
    R.show(name,unit)
    print("Forever QOL - "..(name or "A rare").." is up!")
end
-- In a dungeon with a boss screen that one reports him: it knows who belongs there.
local function inside() return ns.DungeonPanel and ns.DungeonPanel.isShown and ns.DungeonPanel.isShown() and ns.RouteBook and ns.RouteBook.here() or nil end
local function look(unit)
    if not R.on() or inside() then return end
    local kind=text(read(UnitClassification,unit))
    if kind~="rare" and kind~="rareelite" then return end
    if read(UnitIsDead,unit)~=false or read(UnitPlayerControlled,unit)==true or read(UnitCanAttack,"player",unit)==false then return end
    local name,guid=text(read(UnitName,unit)),text(read(UnitGUID,unit))
    -- You found him yourself.
    if unit=="target" then told[name or guid or "a rare"]=GetTime();return end
    report(name,guid,unit)
end
-- The marks that the game puts on the minimap, further away than any nameplate.
local function marks()
    local V=C_VignetteInfo
    if not V or not V.GetVignettes or not V.GetVignetteInfo or not R.on() then return end
    local list=read(V.GetVignettes)
    if type(list)~="table" then return end
    for _,id in ipairs(list) do
        local i=public(id) and read(V.GetVignetteInfo,id)
        if type(i)=="table" then
            local guid,atlas,name=text(i.objectGUID),text(i.atlasName),text(i.name)
            local dead=public(i.isDead) and i.isDead==true
            -- The same marks are used for chests and events.
            if guid and guid:match("^Creature") and not dead and (not atlas or atlas:lower():find("kill",1,true)) then
                if inside() then
                    local T=ns.DungeonTour
                    if T and T.marked then T.marked(name,tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")) end
                else report(name,guid) end
            end
        end
    end
end
local due
local events=CreateFrame("Frame")
for _,e in ipairs({"NAME_PLATE_UNIT_ADDED","UPDATE_MOUSEOVER_UNIT","PLAYER_TARGET_CHANGED","UNIT_TARGET","VIGNETTE_MINIMAP_UPDATED","VIGNETTES_UPDATED",
    "PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD"}) do pcall(events.RegisterEvent,events,e) end
events:SetScript("OnEvent",function(_,event,unit)
    if not ForeverQOLDB then return end
    if event=="NAME_PLATE_UNIT_ADDED" then if text(unit) then look(unit) end
    elseif event=="UPDATE_MOUSEOVER_UNIT" then look("mouseover")
    elseif event=="PLAYER_TARGET_CHANGED" then look("target")
    elseif event=="UNIT_TARGET" then
        unit=text(unit)
        if unit and (unit:match("^party%d$") or unit:match("^raid%d+$")) then look(unit.."target") end
    elseif event=="PLAYER_REGEN_ENABLED" then
        if frame then
            arm()
            if shown and shown.name then line:SetText("Rare - click to target") end
        end
    elseif event=="PLAYER_ENTERING_WORLD" then R.hide()
    elseif not due then
        due=true
        C_Timer.After(.3,function() due=nil;marks() end)
    end
end)
SLASH_FOREVERQOLRARE1="/fqrare"
SlashCmdList.FOREVERQOLRARE=function() R.example() end

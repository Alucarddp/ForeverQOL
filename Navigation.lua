-- Parse pasted directions as text only. Uses public position APIs and addon-owned UI.
local _,ns=...
local watcher=CreateFrame("Frame")
local route,db,editor,hud,arrow,title,big,detail
local deferredClear
local arrivedAt,stop
local writingWaypoint=false
local maps,seenMaps={},{}
local pins={}
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function number(v) return public(v) and type(v)=="number" and v==v and v>-math.huge and v<math.huge end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local function text(v) return public(v) and type(v)=="string" and v or nil end
local function trim(v) return (v:gsub("^%s+",""):gsub("%s+$","")) end
local function normalize(v) return trim(v:lower():gsub("Ã¢â‚¬â„¢","'"):gsub('"',''):gsub("%s+"," ")) end
local function say(v) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForever QOL:|r "..v) end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function rememberMap(id)
    if not number(id) or id<1 or seenMaps[id] then return end
    local info=read(C_Map and C_Map.GetMapInfo,id)
    if public(info) and type(info)=="table" and text(info.name) then
        seenMaps[id]=true
        local name=info.name
        maps[#maps+1]={id=id,name=name,key=normalize(name)}
        if name:match("^The ") then maps[#maps+1]={id=id,name=name,key=normalize(name:sub(5))} end
        if name:match(" City$") then maps[#maps+1]={id=id,name=name,key=normalize(name:sub(1,-6))} end
    end
end
local discovered=false
local function discoverMaps()
    if discovered then return end
    discovered=true
    -- Forever uses Classic zone IDs. Also discover any additional continent children.
    for id=1400,1500 do rememberMap(id) end
    for _,root in ipairs({1414,1415}) do
        local children=read(C_Map and C_Map.GetMapChildrenInfo,root,nil,true)
        if public(children) and type(children)=="table" then
            for _,info in ipairs(children) do
                if public(info) and type(info)=="table" then rememberMap(info.mapID) end
            end
        end
    end
end
local function resolveMap(line)
    local explicit=line:match("[Mm][Aa][Pp]%s*:%s*(%d+)")
    if explicit then
        local id=tonumber(explicit); rememberMap(id)
        for _,map in ipairs(maps) do if map.id==id then return map.id,map.name end end
        return nil,"Unknown map ID: "..explicit
    end
    discoverMaps()
    local input=normalize(line)
    local found={}
    for _,map in ipairs(maps) do
        local start,finish=input:find(map.key,1,true)
        if start then
            local before=input:sub(start-1,start-1)
            local after=input:sub(finish+1,finish+1)
            if (start==1 or not before:match("[%a]")) and (after=="" or not after:match("[%a]")) then found[map.id]=map end
        end
    end
    local chosen
    for _,map in pairs(found) do
        if chosen and chosen.id~=map.id then return nil,"More than one zone on this line. Use one destination per line, or map:ID." end
        chosen=map
    end
    if chosen then return chosen.id,chosen.name end
    return nil,"Zone not recognised. Include its map name, e.g. Loch Modan, or map:1432."
end
local function parseLine(line)
    line=trim(line)
    line=line:gsub("^/[Ww][Aa][Yy]%s+","")
    local hash=line:match("^#(%d+)%s+")
    if hash then line=line:gsub("^#%d+%s+","map:"..hash.." ",1) end
    if line=="" then return nil end
    if line:match("[%s,(]%.%d") then return nil,"Use a leading zero for decimals, e.g. 0.5, 21.7." end
    if line:match("%d+%.?%d*%s*,%s*%d+%.?%d*%s*,%s*%d") then return nil,"Use only two coordinates per destination." end
    local coordinates=line:gsub("[Mm][Aa][Pp]%s*:%s*%d+","")
    local xs,ys=coordinates:match("(%d+%.?%d*)%s*,%s*(%d+%.?%d*)")
    if not xs then xs,ys=coordinates:match("(%d+%.?%d*)%s+(%d+%.?%d*)") end
    if not xs then return nil,"No coordinate pair found. Use 71.7, 21.7." end
    local pairsFound=0
    for _ in line:gmatch("%d+%.?%d*%s*,%s*%d+%.?%d*") do pairsFound=pairsFound+1 end
    if pairsFound>1 then return nil,"Use one coordinate pair per line." end
    -- Reject negative values instead of accidentally reading their positive suffix.
    if line:match("%-%s*%d+%.?%d*%s*[, ]%s*%d") or line:match("[, ]%s*%-%s*%d") then return nil,"Coordinates must be between 0 and 100." end
    local x,y=tonumber(xs),tonumber(ys)
    if not x or not y or x<0 or x>100 or y<0 or y>100 then return nil,"Coordinates must be between 0 and 100." end
    local id,name=resolveMap(line)
    if not id then return nil,name end
    return {mapID=id,mapName=name,x=x/100,y=y/100,label=line:sub(1,240)}
end
local function parseWay(input)
    if type(input)~="string" or #input>8000 or input:find("[\r\n]") then
        return nil,"Use /way Zone X Y Label, or /way #MapID X Y Label."
    end
    input=trim(input):gsub("^/[Ww][Aa][Yy]%s+","")
    input=input:gsub("(%d)%s*,%s+(%d)","%1 %2")
    local tokens={}
    for token in input:gmatch("%S+") do tokens[#tokens+1]=token end
    local at
    if tokens[1] and tokens[1]:match("^#%d+$") then at=2
    else
        for i=1,#tokens-1 do
            if tonumber(tokens[i]) and tonumber(tokens[i+1]) then at=i; break end
        end
    end
    if not at then return nil,"Use /way Ironforge 52.5 41.5 Bengus Deepforge." end
    local x,y=tonumber(tokens[at]),tonumber(tokens[at+1])
    if not number(x) or not number(y) or x<0 or x>100 or y<0 or y>100 then
        return nil,"Coordinates must be between 0 and 100."
    end
    local zone
    if tokens[1]:match("^#%d+$") then zone="map:"..tokens[1]:sub(2)
    elseif at>1 then zone=table.concat(tokens," ",1,at-1)
    else
        local id=read(C_Map and C_Map.GetBestMapForUnit,"player")
        if not number(id) then return nil,"Include a zone name or #MapID here." end
        zone="map:"..id
    end
    local id,name=resolveMap(zone)
    if not id then return nil,name end
    local label=table.concat(tokens," ",at+2)
    return {mapID=id,mapName=name,x=x/100,y=y/100,label=label~="" and label:sub(1,240) or name}
end

local function parse(input)
    if type(input)~="string" or #input>8000 then return nil,"Paste up to 8000 characters." end
    local points={}
    for line in (input.."\n"):gmatch("([^\r\n]*)[\r\n]") do
        if trim(line)~="" then
            local point,err=parseLine(line)
            if not point then return nil,"Line "..(#points+1)..": "..err end
            points[#points+1]=point
            if #points>20 then return nil,"Use at most 20 points." end
        end
    end
    if #points==0 then return nil,"Paste at least one direction with a zone and coordinates." end
    return points
end
local function target() return route and route.points[route.index] end
local function xy(position)
    if not public(position) or not position then return end
    local kind=type(position)
    if kind~="table" and kind~="userdata" then return end
    local ok,x,y=pcall(function()
        -- Native API structures may be plain {x,y} fields, while mixin vectors
        -- provide GetXY. Forever exposes both forms in map/waypoint APIs.
        if number(position.x) and number(position.y) then return position.x,position.y end
        if type(position.GetXY)=="function" then return position:GetXY() end
    end)
    if not ok then return end
    if number(x) and number(y) then return x,y end
end
local function vector(x,y) return read(CreateVector2D,x,y) end
local function matchesWaypoint(point)
    local pin=read(C_Map and C_Map.GetUserWaypoint)
    if not public(pin) or type(pin)~="table" or not number(pin.uiMapID) or pin.uiMapID~=point.mapID then return false end
    local x,y=xy(pin.position)
    return number(x) and math.abs(x-point.x)<.00001 and math.abs(y-point.y)<.00001
end
local function nativeWaypoint(point)
    if combat() or not C_Map or not C_Map.SetUserWaypoint then return false end
    local allowed=read(C_Map.CanSetUserWaypointOnMap,point.mapID)
    if allowed==false then return false end
    local position=vector(point.x,point.y)
    if not position then return false end
    local pin={uiMapID=point.mapID,position=position}
    if UiMapPoint and UiMapPoint.CreateFromCoordinates then
        pin=read(UiMapPoint.CreateFromCoordinates,point.mapID,point.x,point.y) or pin
    end
    writingWaypoint=true
    local ok=pcall(C_Map.SetUserWaypoint,pin)
    if ok and matchesWaypoint(point) and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint,true)
    end
    writingWaypoint=false
    return ok
end
local function clearMatchingWaypoint(point)
    if not matchesWaypoint(point) or not C_Map.ClearUserWaypoint then return end
    writingWaypoint=true
    local ok=pcall(C_Map.ClearUserWaypoint)
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint,false)
    end
    writingWaypoint=false
end
local function save() if db then db.navigationRoute=route end end
local function geometry(point)
    local id=read(C_Map and C_Map.GetBestMapForUnit,"player")
    if not number(id) then return end
    local pos=read(C_Map and C_Map.GetPlayerMapPosition,id,"player")
    local px,py=xy(pos)
    if not (number(px) and number(py)) then return end
    local north,west
    if C_Map.GetWorldPosFromMapPos then
        local dest=vector(point.x,point.y)
        if dest then
            local continent,world=read(C_Map.GetWorldPosFromMapPos,id,pos)
            local destContinent,destWorld=read(C_Map.GetWorldPosFromMapPos,point.mapID,dest)
            local x,y=xy(world); local tx,ty=xy(destWorld)
            if number(continent) and number(destContinent) and continent==destContinent
                and number(x) and number(y) and number(tx) and number(ty) then north,west=tx-x,ty-y end
        end
    end
    if not north and id==point.mapID and C_Map.GetMapWorldSize then
        local width,height=read(C_Map.GetMapWorldSize,id)
        if number(width) and number(height) and width>0 and height>0 then
            north=(py-point.y)*height; west=(px-point.x)*width
        end
    end
    if not number(north) or not number(west) then return end
    return math.atan2(west,north),math.sqrt(north*north+west*west)
end
local function mapPins()
    if not ForeverQOLMapOverlaysAllowed() then return end
    for _,pin in ipairs(pins) do pin:Hide() end
    if not route or route.source=="map-pin" or not WorldMapFrame or not WorldMapFrame:IsShown() or not WorldMapFrame.GetCanvas then return end
    local mapID=read(WorldMapFrame.GetMapID,WorldMapFrame)
    local canvas=WorldMapFrame:GetCanvas()
    local width,height=read(canvas.GetWidth,canvas),read(canvas.GetHeight,canvas)
    local zoom=read(WorldMapFrame.GetCanvasScale,WorldMapFrame) or 1
    if not(number(mapID) and number(width) and number(height) and number(zoom)) or zoom<=0 then return end
    local scale=1/zoom
    for index,point in ipairs(route.points) do
        if index>=route.index and point.mapID==mapID then
            local pin=pins[index]
            if not pin then
                pin=CreateFrame("Frame",nil,canvas); pins[index]=pin
                pin:SetFrameLevel(canvas:GetFrameLevel()+170); pin:EnableMouse(false)
                pin.art=pin:CreateTexture(nil,"ARTWORK"); pin.art:SetAllPoints()
                pin.label=pin:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall"); pin.label:SetPoint("CENTER")
            end
            pin:SetScale(scale); pin:SetSize(20,20); pin:ClearAllPoints()
            pin:SetPoint("CENTER",canvas,"TOPLEFT",width*point.x/scale,-height*point.y/scale)
            if index==route.index then pin.art:SetColorTexture(1,.7,.05,.95) else pin.art:SetColorTexture(.1,.6,1,.9) end
            pin.label:SetText(index); pin:Show()
        end
    end
end
local bearing,displayedAngle
local note,away="",0
-- The look of the dungeon arrow, and its size setting: /fqroute arrow 0.8
local function resize()
    local s=ns.RouteArrow.scale()
    hud:SetAlpha(ns.RouteArrow.alpha())
    if hud.size==s then return end
    hud.size=s
    hud:SetSize(260*s,178*s)
    -- Only the arrow itself takes the mouse, so the world stays clickable.
    hud:SetHitRectInsets(86*s,86*s,22*s,70*s)
    arrow:SetSize(96*s,96*s); arrow:ClearAllPoints(); arrow:SetPoint("TOP",hud,"TOP",0,-17*s)
    for _,line in ipairs({{title,-2,16},{big,-114,18},{detail,-136,12}}) do
        line[1]:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",math.max(9,line[3]*s),"OUTLINE")
        line[1]:ClearAllPoints(); line[1]:SetPoint("TOP",hud,"TOP",0,line[2]*s); line[1]:SetWidth(258)
    end
    hud.bar:SetScale(math.max(.8,s)); hud.bar:ClearAllPoints(); hud.bar:SetPoint("TOP",hud,"TOP",0,-152*s/math.max(.8,s))
end
local function animateArrow(_,dt)
    -- The buttons appear while the mouse is on the arrow. Several steps need Next, so then they stay.
    local over=hud:IsMouseOver(-20,-10,24,-24)
    if over then away=0 else away=away+dt end
    hud.bar:SetShown(hud.multi or away<.5)
    detail:SetText(over and "Drag the arrow to move it" or note)
    if not bearing then arrow:Hide(); return end
    local facing=read(GetPlayerFacing)
    if not number(facing) then arrow:Hide(); displayedAngle=nil; return end
    local targetAngle=bearing-facing
    if displayedAngle then
        local difference=(targetAngle-displayedAngle+math.pi)%(2*math.pi)-math.pi
        displayedAngle=displayedAngle+difference*(1-math.exp(-dt/.07))
    else
        displayedAngle=targetAngle
    end
    ns.RouteArrow.paint(arrow,displayedAngle)
    arrow:Show()
end
local function yards(distance)
    local v=tostring(math.floor(distance+.5))
    return (#v>3 and v:sub(1,-4)..","..v:sub(-3) or v).." yd"
end
local function update()
    local point=target()
    if not point then bearing,displayedAngle=nil,nil; if hud then hud:Hide() end; mapPins(); return end
    resize()
    -- One arrow at a time: in a dungeon its own route goes first.
    hud:SetShown(not ns.RouteArrow.isOpen())
    local multi=#route.points>1
    if hud.multi~=multi then
        hud.multi=multi
        hud.nextButton:SetShown(multi)
        hud.stopButton:ClearAllPoints()
        hud.stopButton:SetPoint("LEFT",multi and hud.nextButton or hud.mapButton,"RIGHT",4,0)
        hud.bar:SetWidth(multi and 200 or 132)
    end
    title:SetText(multi and (route.index.."/"..#route.points.."  "..point.label) or point.label)
    local angle,distance=geometry(point)
    -- Auto-clear single destinations only; pasted multi-step routes keep manual Next.
    if #route.points==1 and number(distance) and distance<=12 then
        arrivedAt=arrivedAt or GetTime()
        if GetTime()-arrivedAt>=20 then
            arrivedAt=nil; stop(); return
        end
    else arrivedAt=nil end
    if number(angle) and number(distance) then
        bearing=angle
        big:SetText(distance<=12 and "You are here" or yards(distance))
        note=point.mapName~=point.label and point.mapName or ""
        if arrivedAt then note="Clears in "..math.max(0,math.ceil(20-(GetTime()-arrivedAt))).." s" end
    else
        bearing,displayedAngle=nil,nil
        big:SetText("No direction from here")
        note=point.mapName
    end
    mapPins()
end
stop=function()
    arrivedAt=nil
    local point=target()
    if point and combat() then deferredClear=point
    elseif point then clearMatchingWaypoint(point) end
    route=nil; save(); update()
end
local function activate(points)
    arrivedAt=nil
    route={points=points,index=1}; save()
    route.nativeLinked=nativeWaypoint(target()); update()
    say("Route started: "..#points.." point(s). Arrow is a direct bearing; use Next when each step is finished.")
end
local function nextPoint()
    if not route then return end
    if route.index>=#route.points then stop(); say("Route finished."); return end
    route.index=route.index+1; save(); nativeWaypoint(target()); update()
end
local function openMap()
    local point=target()
    if not point then return end
    if OpenWorldMap then pcall(OpenWorldMap,point.mapID)
    elseif WorldMapFrame and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(point.mapID); WorldMapFrame:Show() end
end
local function button(parent,label,x,y,action)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    ForeverQOLStyleButton(b)
    b:SetSize(68,22); b:SetPoint("BOTTOMLEFT",x,y); b:SetText(label); b:SetScript("OnClick",action)
    return b
end
local function createHUD()
    if hud then return end
    hud=CreateFrame("Frame","ForeverQOLNavigation",UIParent,"BackdropTemplate")
    hud:SetPoint("TOP",UIParent,"TOP",0,-96)
    hud:SetMovable(true); hud:SetClampedToScreen(true); hud:EnableMouse(true); hud:RegisterForDrag("LeftButton")
    local moving=false
    local function finishMove()
        if not moving then return end
        hud:StopMovingOrSizing(); moving=false
        local point,_,relative,x,y=hud:GetPoint()
        if db then db.navigationPosition={point=point,relative=relative,x=x,y=y} end
        if ForeverQOLTravelDrag then ForeverQOLTravelDrag(hud,false) end
    end
    hud:SetScript("OnDragStart",function()
        if ForeverQOLTravelDrag then ForeverQOLTravelDrag(hud,true) end
        moving=true; hud:StartMoving()
    end)
    hud:SetScript("OnDragStop",finishMove)
    hud:SetScript("OnHide",finishMove)
    arrow=hud:CreateTexture(nil,"ARTWORK")
    arrow:SetTexture(ns.RouteArrow.texture,nil,nil,"TRILINEAR")
    arrow:Hide()
    local function line(r,g,b)
        local t=hud:CreateFontString(nil,"OVERLAY","GameFontNormal")
        t:SetJustifyH("CENTER"); t:SetWordWrap(false); t:SetTextColor(r,g,b)
        return t
    end
    title,big,detail=line(1,.82,.25),line(1,1,1),line(.80,.84,.90)
    hud.bar=CreateFrame("Frame",nil,hud); hud.bar:SetSize(132,24); hud.bar:Hide()
    local function hudButton(label,action)
        local b=button(hud.bar,label,0,0,action)
        b:SetSize(64,22); b:ClearAllPoints()
        return b
    end
    hud.mapButton=hudButton("Map",openMap); hud.mapButton:SetPoint("LEFT")
    hud.nextButton=hudButton("Next",nextPoint); hud.nextButton:SetPoint("LEFT",hud.mapButton,"RIGHT",4,0)
    hud.stopButton=hudButton("Stop",stop)
    resize()
    hud:SetScript("OnUpdate",animateArrow)
    hud:Hide()
    if ForeverQOLRegisterTravelFrame then ForeverQOLRegisterTravelFrame(hud,"navigation") end
end
local function openEditor()
    if not editor then
        editor=CreateFrame("Frame","ForeverQOLRouteImport",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
        ForeverQOLStyleDialog(editor,560,340)
        editor:SetSize(560,340); editor:SetPoint("CENTER"); editor:SetFrameStrata("DIALOG")
        editor.TitleText:SetText("Paste directions - one destination per line")
        local hint=editor:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        hint:SetPoint("TOPLEFT",16,-35); hint:SetWidth(520)
        hint:SetText("Example: Grab the shipment at 71.7, 21.7 in Loch Modan.\nOr: Loch Modan 71.7 21.7 Shipment. Direct bearings, not road pathfinding.")
        local scroll=CreateFrame("ScrollFrame",nil,editor,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",16,-77); scroll:SetPoint("BOTTOMRIGHT",-35,48)
        local edit=CreateFrame("EditBox",nil,scroll); editor.edit=edit
        edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(490); edit:SetHeight(200); edit:SetMaxLetters(8000)
        edit:SetScript("OnEscapePressed",function() editor:Hide() end)
        edit:SetScript("OnTextChanged",function(self)
            self:SetHeight(math.max(200,self:GetNumLines()*16+20)); scroll:UpdateScrollChildRect()
        end)
        scroll:SetScrollChild(edit)
        button(editor,"Start",16,12,function()
            local points,err=parse(edit:GetText())
            if not points then say(err); return end
            activate(points); editor:Hide()
        end)
        button(editor,"Cancel",96,12,function() editor:Hide() end)
    end
    editor:SetScript("OnHide",function() editor.edit:ClearFocus() end)
    editor:Show(); editor.edit:SetFocus()
end
ForeverQOLNavigationCommand=function(command,input)
    if not db then return end
    if command=="go" or (command=="route" and input and input~="" and input~="clear" and input~="next" and input~="map") then
        local points,err=parse(input)
        if not points then say(err); return end
        activate(points)
    elseif input=="clear" then stop(); say("Route cleared.")
    elseif input=="next" then nextPoint()
    elseif input=="map" then openMap()
    else openEditor() end
end
local function wayCommand(input)
    if not db then return end
    local action=trim(input or ""):lower()
    if action=="clear" or action=="reset" then stop(); say("Waypoint cleared."); return end
    local point,err=parseWay(input)
    if not point then say(err); return end
    activate({point})
end
ForeverQOLWayCommand=wayCommand
-- Keep another addon's /way if it already owns it. /fqway always remains ours.
SLASH_FOREVERQOLWAY1="/fqway"
SlashCmdList.FOREVERQOLWAY=wayCommand
local function claimWay()
    for key,value in pairs(_G) do
        if type(key)=="string" and key:match("^SLASH_") and public(value) and type(value)=="string"
            and value:lower()=="/way" then return end
    end
    SLASH_FOREVERQOLWAY2="/way"
end
local function syncMapWaypoint()
    if writingWaypoint or not db then return end
    -- Only lent to the dungeon arrow: the route is still wanted outside.
    if type(db.lentMarker)=="table" and db.lentMarker.way then return end
    local pin=read(C_Map and C_Map.GetUserWaypoint)
    local tracked=read(C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint)
    local point=target()
    if route and (route.source=="map-pin" or (#route.points==1 and route.nativeLinked)) then
        if not point or not matchesWaypoint(point) or tracked==false then
            -- Untracking keeps the placed pin, but dismisses our arrow.
            route=nil; arrivedAt=nil; save(); update()
        else return end
    end
    if tracked~=true or not public(pin) or type(pin)~="table" or not number(pin.uiMapID) then return end
    local x,y=xy(pin.position)
    if not number(x) or not number(y) or x<0 or x>1 or y<0 or y>1 then return end
    if route and matchesWaypoint(target()) then return end
    -- Do not duplicate a point already being supplied by Polestar's own arrow.
    local nav=Polestar and Polestar.Nav
    local other=nav and read(nav.GetTarget)
    if type(other)=="table" and number(other.map) and number(other.x) and number(other.y)
        and other.map==pin.uiMapID and math.abs(other.x/100-x)<.00001 and math.abs(other.y/100-y)<.00001 then return end
    local info=read(C_Map.GetMapInfo,pin.uiMapID)
    local name=type(info)=="table" and text(info.name) or "Map "..pin.uiMapID
    arrivedAt=nil
    route={source="map-pin",nativeLinked=true,index=1,points={{mapID=pin.uiMapID,x=x,y=y,mapName=name,label="Map pin"}}}
    save(); update()
end
watcher:SetScript("OnEvent",function(_,event,addon)
    if event=="USER_WAYPOINT_UPDATED" or event=="SUPER_TRACKING_CHANGED" then syncMapWaypoint(); return end
    if event=="ADDON_LOADED" and addon~="ForeverQOL" then return end
    if not ForeverQOLDB then return end
    if event=="PLAYER_LOGIN" then claimWay() end
    db=ForeverQOLDB; createHUD()
    if event=="PLAYER_REGEN_ENABLED" and deferredClear then
        clearMatchingWaypoint(deferredClear)
        deferredClear=nil
    end
    if db.navigationPosition then
        local p=db.navigationPosition
        if text(p.point) and text(p.relative) and number(p.x) and number(p.y) then
            hud:ClearAllPoints(); hud:SetPoint(p.point,UIParent,p.relative,p.x,p.y)
            if ForeverQOLTravelSetManual then ForeverQOLTravelSetManual(hud) end
        end
    end
    if not route and type(db.navigationRoute)=="table" then
        local saved=db.navigationRoute
        if type(saved.points)=="table" and #saved.points>0 and #saved.points<=20 and number(saved.index) and saved.index%1==0 and saved.index>=1 and saved.index<=#saved.points then
            local valid=true
            for _,p in ipairs(saved.points) do
                if type(p)~="table" or not number(p.mapID) or not number(p.x) or not number(p.y)
                    or p.x<0 or p.x>1 or p.y<0 or p.y>1 or not text(p.mapName) or not text(p.label) then valid=false; break end
            end
            if valid then route=saved end
        end
    end
    if event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" or (route and route.source=="map-pin") then syncMapWaypoint() end
    update()
end)
watcher:RegisterEvent("USER_WAYPOINT_UPDATED"); watcher:RegisterEvent("SUPER_TRACKING_CHANGED")
watcher:RegisterEvent("PLAYER_LOGIN"); watcher:RegisterEvent("ADDON_LOADED"); watcher:RegisterEvent("PLAYER_ENTERING_WORLD"); watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
local elapsed=0
watcher:SetScript("OnUpdate",function(_,delta)
    if not db or not route then return end
    elapsed=elapsed+delta; if elapsed<.2 then return end; elapsed=0; update()
end)

-- Fixed, read-only diagnostics: no arbitrary scripts or protected state changes.
ForeverQOLNavigationStatus=function()
    local function show(v)
        if not public(v) then return "restricted" end
        if type(v)=="string" or type(v)=="number" or type(v)=="boolean" or v==nil then return tostring(v) end
        return type(v)
    end
    local pin=read(C_Map and C_Map.GetUserWaypoint)
    say("Nav initialized="..show(db~=nil).."; tracked="..show(read(C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint))
        .."; pin="..show(pin).."; route="..show(route and route.source or route~=nil).."; HUD="..show(hud and hud:IsShown()))
    if type(pin)=="table" then
        say("Pin map="..show(pin.uiMapID).."; alternate map="..show(pin.mapID).."; position="..show(pin.position))
        local x,y=xy(pin.position); say("Pin XY="..show(x)..", "..show(y))
    end
end

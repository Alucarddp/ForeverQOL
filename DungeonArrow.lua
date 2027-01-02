-- The large route arrow. Turns smoothly, shows where to go and how far.
local _,ns=...
local A={}
ns.RouteArrow=A
local sin,cos,pi,abs,floor,min,max=math.sin,math.cos,math.pi,math.abs,math.floor,math.min,math.max
local TEX="Interface\\AddOns\\ForeverQOL\\Textures\\RouteArrow.tga"
local CELLS=64
local f,art,title,big,small
local want,shown,state,staleAt,dim,note
local words="all"
local colours={route={1,.80,.22},ahead={.35,1,.45},back={.45,.78,1},gap={1,.52,.2},old={.62,.62,.66},calib={.80,.84,.95},search={.80,.84,.95}}
local function wrap(a) return math.atan2(sin(a),cos(a)) end
local function saved()
    if not ForeverQOLDB then return {} end
    if type(ForeverQOLDB.routeArrow)~="table" then ForeverQOLDB.routeArrow={} end
    return ForeverQOLDB.routeArrow
end
local USUAL=.8
-- One fixed colour instead of green ahead and gold to the side. The colours that
-- mean something else, such as blue for off the route, stay as they are.
local paints={gold={1,.80,.22},green={.35,1,.45},blue={.40,.72,1},white={1,1,1},red={1,.36,.32},purple={.78,.52,1}}
local function place()
    local db=saved()
    local scale=A.scale()
    f:SetScale(scale)
    f:ClearAllPoints()
    if type(db.x)=="number" and type(db.y)=="number" then
        f:SetPoint("CENTER",UIParent,"BOTTOMLEFT",db.x*UIParent:GetWidth()/scale,db.y*UIParent:GetHeight()/scale)
    else f:SetPoint("TOP",UIParent,"TOP",0,-96/scale) end
    -- Only the arrow itself takes the mouse, so the world stays clickable.
    f:SetHitRectInsets(86,86,22,70)
    f:EnableMouse(true)
end
-- One half turn is drawn. The other half is its mirror image.
local function cell(texture,angle)
    local i=floor(abs(angle)/pi*(CELLS-1)+.5)
    local col,row=i%8,floor(i/8)
    local l,r=col/8,(col+1)/8
    -- Positive angles are to the left.
    if angle>0 then l,r=r,l end
    texture:SetTexCoord(l,r,row/8,(row+1)/8)
end
local function draw(angle) cell(art,angle) end
-- Transparency, and which of the three lines of text to show.
local function look()
    if not f then return end
    f:SetAlpha(A.alpha())
    words=A.words()
    title:SetShown(words=="all")
    big:SetShown(words~="none")
end
-- Green ahead, gold to the side.
local function blend(texture,angle,alpha)
    local t=min(1,max(0,(abs(angle)-.25)/.6))
    local p,q=colours.ahead,colours.route
    local own=paints[saved().color]
    if own then p,q=own,own end
    texture:SetVertexColor(p[1]+(q[1]-p[1])*t,p[2]+(q[2]-p[2])*t,p[3]+(q[3]-p[3])*t,alpha)
end
-- The same arrow for the map pin.
A.texture=TEX
function A.paint(texture,angle)
    angle=wrap(angle)
    cell(texture,angle); blend(texture,angle,1)
end
local function tint(angle)
    local c=colours[state] or colours.route
    local a=1
    if state=="route" then
        blend(art,angle,dim and .72 or 1)
        return
    end
    if state=="old" then a=.45 end
    -- Slow pulse: this is the last known direction, not a measured one.
    if state=="calib" or state=="search" then a=.42+.20*sin(GetTime()*4) end
    art:SetVertexColor(c[1],c[2],c[3],a)
end
local function text(y,size,r,g,b)
    local t=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
    t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size,"OUTLINE")
    t:SetPoint("TOP",f,"TOP",0,y)
    t:SetWidth(258);t:SetWordWrap(false);t:SetJustifyH("CENTER")
    t:SetTextColor(r,g,b)
    return t
end
-- Levels the camera with the game's own camera controls, at a click only.
-- The tracker reads the tilt meanwhile, which also shows the right direction.
local LEVEL,STEEP=-.5,-.9
local mover
local function tilt()
    local e=ns.DungeonGrid
    local t=e and e.track
    return t and t.on and type(t.pitch)=="number" and t.pitch or nil
end
function A.steep()
    local p=tilt()
    return p and p<STEEP and type(MoveViewUpStart)=="function" and type(MoveViewDownStart)=="function"
        and type(MoveViewUpStop)=="function" and type(MoveViewDownStop)=="function" or false
end
local function halt()
    if not mover then return end
    mover:Hide()
    pcall(MoveViewUpStop);pcall(MoveViewDownStop)
end
function A.level()
    local from=tilt()
    if not from or not A.steep() or mover and mover:IsShown() then return end
    local db=saved()
    local ok,rate=pcall(C_CVar and C_CVar.GetCVar or GetCVar,"cameraPitchMoveSpeed")
    rate=ok and (not issecretvalue or not issecretvalue(rate)) and tonumber(rate) or 90
    local speed=.5
    local need=math.deg(LEVEL-from)/max(10,rate*speed)
    if not mover then
        mover=CreateFrame("Frame");mover:Hide()
        mover:SetScript("OnUpdate",function(self,dt)
            self.t=self.t+dt
            local p=tilt()
            if p and p>=LEVEL then halt();return end
            -- Tilting further down instead: go the other way, and remember it.
            if p and p<self.from-.06 and not self.turned then
                self.turned=true
                pcall(self.up and MoveViewUpStop or MoveViewDownStop)
                self.up=not self.up;saved().levelUp=self.up or nil
                self.need=self.t+self.need
                pcall(self.up and MoveViewUpStart or MoveViewDownStart,self.speed)
            end
            if self.t>=self.need then
                -- It did not help as far as anyone can see: try the other way next time.
                if not (p and p>self.from+.06) then saved().levelUp=not self.up or nil end
                halt()
            end
        end)
    end
    mover.t,mover.from,mover.need,mover.speed=0,from,min(2,need),speed
    mover.turned,mover.up=false,db.levelUp==true
    mover:Show()
    pcall(mover.up and MoveViewUpStart or MoveViewDownStart,speed)
end
local function build()
    f=CreateFrame("Frame","ForeverQOLRouteArrow",UIParent)
    f:SetSize(260,178);f:SetFrameStrata("HIGH")
    f:SetMovable(true);f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    local dragged
    f:SetScript("OnMouseDown",function() dragged=nil end)
    f:SetScript("OnMouseUp",function(_,button) if button=="LeftButton" and not dragged then A.level() end end)
    f:SetScript("OnDragStart",function(self) dragged=true;if not saved().locked then self:StartMoving() end end)
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local x,y=self:GetCenter()
        local w,h,s=UIParent:GetWidth(),UIParent:GetHeight(),self:GetScale()
        if x and y and w>0 and h>0 then local db=saved();db.x,db.y=x*s/w,y*s/h end
        place()
    end)
    art=f:CreateTexture(nil,"ARTWORK")
    art:SetSize(96,96);art:SetPoint("TOP",f,"TOP",0,-17)
    art:SetTexture(TEX,nil,nil,"TRILINEAR")
    title=text(-2,16,1,.82,.25)
    big=text(-114,18,1,1,1)
    small=text(-136,12,.80,.84,.90)
    f:SetScript("OnUpdate",function(_,dt)
        local over=f:IsMouseOver(-20,-10,24,-24)
        local hover=over and (A.steep() and "Click to level the camera" or not saved().locked and "Drag the arrow to move it") or nil
        if hover or note then small:SetText(hover or note) end
        small:SetShown(hover~=nil or words=="all" or words=="short")
        -- The preview looks around by itself, so every direction can be judged.
        if A.sample then want,state,staleAt=wrap(sin(GetTime()*.6)*2.4),"route",nil end
        if not want then return end
        if staleAt and GetTime()>staleAt then want=nil;A.angle=nil;art:Hide();return end
        if state=="search" then
            shown=wrap((shown or 0)-dt*1.6);want=shown
            draw(shown);tint(shown)
            return
        end
        shown=shown and shown+wrap(want-shown)*(1-math.exp(-dt/.07)) or want
        shown=wrap(shown)
        draw(shown);tint(shown)
    end)
    place()
    look()
    f:Hide()
end
function A.open(heading)
    if not f then build() end
    A.sample=nil
    if A.outline then A.outline:Hide() end
    f:SetFrameStrata("HIGH")
    title:SetText(heading or "")
    f:Show()
end
-- angle: turn to make in radians, positive to the left.
-- guess: worked out without a fresh position, drawn slightly fainter.
function A.aim(angle,how,guess)
    if not f then build() end
    dim=guess
    want,state,staleAt=wrap(angle),how or "route",nil
    A.angle=want
    if not art:IsShown() then shown=want;art:Show() end
end
-- The direction is not known at all: turn slowly on the spot until it is.
function A.search()
    if not f then build() end
    A.angle,staleAt,state=nil,nil,"search"
    if not art:IsShown() then shown=shown or 0;art:Show() end
    want=shown or 0
end
-- Without a position the last direction fades, then disappears.
function A.lose()
    if f and want and not staleAt and not A.sample then state,staleAt="old",GetTime()+.8 end
end
function A.clear()
    want,shown,staleAt,A.angle=nil,nil,nil,nil
    if art then art:Hide() end
end
function A.say(heading,main,hint,turn)
    if not f then build() end
    title:SetText(heading or "");big:SetText(main or "")
    note=hint or ""
    small:SetText(note)
    -- A corner coming up stands out from the other hints.
    if turn then small:SetTextColor(1,.82,.25) else small:SetTextColor(.80,.84,.90) end
    if small.turn~=(turn and true or false) then
        small.turn=turn and true or false
        small:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",turn and 17 or 12,"OUTLINE")
    end
    if state=="calib" or state=="search" then big:SetTextColor(1,.62,.22) else big:SetTextColor(1,1,1) end
end
-- The same direction at the edge of the minimap, for who looks there. Our own small
-- arrow: the one of the game jumps along with the markers the position comes from.
local spot,mark,bearing,fresh
-- The route itself, drawn on the minimap from you to the edge, so a corner shows before
-- you are there. The arrow then sits where the line ends. Without the scale of the
-- minimap there is only the arrow at the edge.
local REACH,INNER=120,7
local lines,used={},0
local midX,midY
local function yards()
    if not C_Minimap or not C_Minimap.GetViewRadius then return end
    local ok,v=pcall(C_Minimap.GetViewRadius)
    if not ok or issecretvalue and issecretvalue(v) then return end
    return type(v)=="number" and v>5 and v<2000 and v or nil
end
local function line(x1,y1,x2,y2,c,alpha)
    used=used+1
    local l=lines[used]
    if not l then
        l={spot:CreateLine(nil,"BACKGROUND"),spot:CreateLine(nil,"ARTWORK")}
        l[1]:SetThickness(5);l[2]:SetThickness(2.5)
        lines[used]=l
    end
    for i=1,2 do
        l[i]:SetStartPoint("CENTER",Minimap,x1,y1);l[i]:SetEndPoint("CENTER",Minimap,x2,y2)
        l[i]:Show()
    end
    l[1]:SetColorTexture(0,0,0,.55*alpha);l[2]:SetColorTexture(c[1],c[2],c[3],alpha)
end
local function wipeLines(from)
    for i=from,#lines do lines[i][1]:Hide();lines[i][2]:Hide() end
end
-- Returns where the line ends, and its direction there.
local function trail(dt)
    used=0
    local view=A.route and yards()
    if not view then return end
    local path,s,x,y,how=A.route()
    if not path then midX=nil;return end
    -- A correction of the position slides in, it does not jump.
    if midX and (x-midX)^2+(y-midY)^2<625 then
        local t=1-math.exp(-dt/.1)
        midX,midY=midX+(x-midX)*t,midY+(y-midY)*t
    else midX,midY=x,y end
    local w=Minimap:GetWidth()/2
    local k,rim=w/view,w-6
    local step=ns.RouteFollow.STEP
    local c=how=="back" and colours.back or paints[saved().color] or colours.ahead
    local alpha=how=="guess" and .7 or 1
    local first=floor(s/step)+2
    local px,py,ex,ey,dir=0,0,nil,nil,nil
    for i=first,min(#path,first+floor(REACH/step)) do
        -- North is up and west is left.
        local qx,qy=(midY-path[i].y)*k,(path[i].x-midX)*k
        local far=qx*qx+qy*qy
        if far>INNER*INNER or ex then
            local sx,sy=px,py
            if not ex then local d=far^.5;sx,sy=qx/d*INNER,qy/d*INNER end
            local out=far>rim*rim
            if out then
                local dx,dy=qx-sx,qy-sy
                local a,b,e=dx*dx+dy*dy,sx*dx+sy*dy,sx*sx+sy*sy-rim*rim
                local t=a>0 and max(0,min(1,(-b+max(0,b*b-a*e)^.5)/a)) or 0
                qx,qy=sx+dx*t,sy+dy*t
            end
            if (qx-sx)^2+(qy-sy)^2>.04 then
                line(sx,sy,qx,qy,c,alpha)
                dir=math.atan2(-(qx-sx),qy-sy)
            end
            ex,ey,px,py=qx,qy,qx,qy
            if out then break end
        end
    end
    return ex,ey,dir
end
local function around(_,dt)
    if not bearing or GetTime()-fresh>1.5 or not Minimap or not Minimap:IsVisible() then midX=nil;spot:Hide();return end
    local ex,ey,dir=trail(dt)
    wipeLines(used+1)
    if ex and dir then
        mark=mark and mark+wrap(dir-mark)*min(1,dt*12) or dir
        spot:ClearAllPoints();spot:SetPoint("CENTER",Minimap,"CENTER",ex,ey)
        -- At the end of a line it is only a tip. Alone at the edge it has to be found.
        spot:SetSize(18,18);cell(spot.art,wrap(mark))
        return
    end
    mark=mark and mark+wrap(bearing-mark)*min(1,dt*7) or bearing
    local r=Minimap:GetWidth()/2-7
    spot:ClearAllPoints()
    spot:SetPoint("CENTER",Minimap,"CENTER",-sin(mark)*r,cos(mark)*r)
    spot:SetSize(26,26);cell(spot.art,wrap(mark))
end
-- way: where to go as seen from above, in radians from north, positive to the west.
-- guess: worked out without a fresh position, drawn slightly fainter.
function A.point(way,guess)
    if not way or saved().minimap==false or not Minimap
        or GetCVarBool and GetCVarBool("rotateMinimap") then
        bearing=nil
        if spot then spot:Hide() end
        return
    end
    if not spot then
        spot=CreateFrame("Frame",nil,Minimap);spot:SetSize(30,30);spot:EnableMouse(false)
        spot:SetFrameLevel(Minimap:GetFrameLevel()+6)
        spot.art=spot:CreateTexture(nil,"OVERLAY");spot.art:SetAllPoints();spot.art:SetTexture(TEX)
        spot:Hide();spot:SetScript("OnUpdate",around)
    end
    bearing,fresh=way,GetTime()
    if not spot:IsShown() then mark,midX=nil,nil;spot:Show();around(nil,0) end
    local c=paints[saved().color] or colours.ahead
    spot.art:SetVertexColor(c[1],c[2],c[3],guess and .75 or 1)
end
function A.compass(v)
    if v then saved().minimap=nil elseif v==false then saved().minimap=false;A.point() end
    return saved().minimap~=false
end
function A.close()
    halt()
    A.point()
    A.sample=nil
    if A.outline then A.outline:Hide() end
    A.clear()
    if f then f:Hide() end
end
function A.scale(v)
    if v then saved().scale=max(.5,min(2,v));if f then place() end end
    return type(saved().scale)=="number" and max(.5,min(2,saved().scale)) or USUAL
end
function A.isOpen() return f~=nil and f:IsShown() end
function A.alpha(v)
    if v then saved().alpha=max(.2,min(1,v));look() end
    return type(saved().alpha)=="number" and max(.2,min(1,saved().alpha)) or 1
end
function A.color(v)
    if v then saved().color=paints[v] and v or nil end
    return paints[saved().color] and saved().color or "auto"
end
-- all, short: without the name, distance: only the yards, none.
function A.words(v)
    if v then saved().words=v~="all" and v or nil;look() end
    local w=saved().words
    return (w=="short" or w=="distance" or w=="none") and w or "all"
end
function A.locked(v)
    if v~=nil then
        saved().locked=v and true or nil
        if A.sample then A.outline:Mark(v) end
    end
    return saved().locked==true
end
function A.reset()
    local db=saved()
    db.x,db.y,db.scale,db.locked,db.alpha,db.color,db.words=nil,nil,nil,nil,nil,nil,nil
    if f then place();look() end
    if A.sample then A.outline:Mark(false) end
end
-- An example to set up its place and look with, anywhere. A real arrow goes first.
function A.preview(on)
    if not on then if A.sample then A.close() end;return end
    if A.isOpen() then return end
    A.open("Darkmaster Gandling")
    A.aim(0,"route")
    A.say("Darkmaster Gandling","125 yd","Going up")
    A.sample=true
    A.outline=A.outline or ForeverQOLExampleOutline(f,58,4,-58,18,16,"Arrow")
    A.outline:Mark(A.locked())
    -- Above our settings window, which stands in the DIALOG layer.
    f:SetFrameStrata("FULLSCREEN")
end
function A.option(cmd)
    if not f then build() end
    local db=saved()
    local size=tonumber(cmd)
    if size then db.scale=max(.5,min(2,size))
    elseif cmd=="lock" then db.locked=true
    elseif cmd=="unlock" then db.locked=nil
    elseif cmd=="off" then if A.stop then A.stop() end;return
    elseif cmd=="reset" then A.reset()
    else print("FQ Routes - /fqroute arrow <size 0.5 to 2>, lock, unlock, reset or off.");return end
    place()
    print("FQ Routes - Arrow size "..A.scale()..(db.locked and ", locked" or ", drag to move"))
end

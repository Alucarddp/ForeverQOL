-- Personal routes use the native game position or the shared ForeverQOL tracker.
local _,ns=...
local P=ns.DungeonPosition
local win,plot,hud,status,hint,name,record,follow,summary,player
local routes,r,slot,mode,at,undo,drag,bossEnd
local dots,lines={},{}
local scale,cx,cy=1,0,0
local W,H=390,204
local idle,rec,play,stopName,notice,stopButton,stopUntil
local function cancelStop()
    stopUntil=nil
    stopButton:SetText("Stop")
end
local dirty,elapsed=true,0
local lastTime,latest,heading,reference,lastStamp
local guidance,match
local maxPoints,maxRoutes=2000,20
local guide,lastAt
local lateBoss,tourOnly
local walkedAt,blockedAt
local walked=0 -- yards moved without a position
-- New files only load after a full restart of the game, not a /reload.
local Arrow=ns.RouteArrow
if not Arrow then
    local none=function() end
    Arrow=setmetatable({},{__index=function() return none end})
    print("Forever QOL - Restart the game to load the new dungeon arrow and boss screen.")
end
if not ns.RoutePaths then print("Forever QOL - Restart the game to load the ready-made boss routes.") end
local function touring() return ns.DungeonTour and ns.DungeonTour.active() or false end
local function panelShown() return ns.DungeonPanel and ns.DungeonPanel.isShown() or false end
local function dist(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
end
local function point(f)
    return {x=f.x,y=f.y,z=f.z}
end
local dungeon,title,indexKey,wingSeen
-- The rooms of Dire Maul do not say which wing they are in, but the door does.
local doorWing
-- The wing the player named, where the door does not tell.
local chosen
-- Stratholme before the first position: the gate you walked in through, or after a /reload
-- the side this run was on.
local gate
local function outside()
    local ok,x,y,_,map=pcall(UnitPosition,"player")
    if not ok or not P.number(map) or map~=0 or not P.number(x) or not P.number(y) then return end
    local side=x>2900 and x<3700 and (y<-3750 and "undead" or y>-3650 and y<-3000 and "living") or nil
    gate=side and {side=side,at=GetTime()} or nil
end
local function strat()
    local F=ForeverQOLFarming
    local r=F and F.activeRun and F.activeRun()
    return r and r.map==329 and r or nil
end
local function entry()
    if gate and GetTime()-gate.at<180 then return gate.side end
    local r=strat()
    return r and (r.side=="undead" or r.side=="living") and r.side or nil
end
local function byDoor(id,p)
    -- The service entrance of Stratholme has no name of its own either. The two sides lie
    -- next to each other, so any place tells.
    if id==329 then return (p.x>3780 or p.y<-3560) and "undead" or "living" end
    -- The wings of the Scarlet Monastery lie far apart, each with an entrance of its own.
    if id==189 then
        if p.y>400 then return p.x>1400 and "smgy" or "smcath" end
        return p.x>900 and "smarm" or "smlib"
    end
    if id~=429 then return end
    if p.y<-120 then return "dme" end
    if (p.x-256)^2+(p.y+19)^2<45^2 then return "dmn" end
    if (p.x-33)^2+(p.y-160)^2<45^2 then return "dmw" end
end
local source,presetButton,preset="screen",nil,1
local kinds={"Type","Entrance","Stairs","Door","Boss","Junction","Shortcut","Exit"}
local probeAt,native=0,nil
local function instance()
    local _,_,_,_,_,_,_,id=GetInstanceInfo()
    if P.number(id) then return id end
end
-- Several wings share the same instance. Keep an unclassified library
-- for shared entrances and lock the choice once a wing is identified.
local defaultKey={[34]="stock",[289]="scholo",[329]="strat",[429]="dm",[229]="brs",
    [230]="brd",[349]="mara",[2974]="blackmaw",[3001]="shaper",[109]="st",[189]="map189"}
local books={
    st={109,"Sunken Temple"},
    stock={34,"Stormwind Stockade"},
    scholo={289,"Scholomance"},strat={329,"Stratholme"},
    living={329,"Stratholme: Living","crusader's square","crusaders' square","king's square","market row","festival lane","the scarlet bastion","the crimson throne","the hoard","live side"},
    undead={329,"Stratholme: Undead","the gauntlet","slaughter square","elders' square","service entrance"},
    dm={429,"Dire Maul"},
    dme={429,"Dire Maul: East","warpwood quarter","the conservatory","the hidden reach","the shrine of eldretharr"},
    dmw={429,"Dire Maul: West","capital gardens","court of the highborne","prison of immol'thar","the athenaeum"},
    dmn={429,"Dire Maul: North","gordok's commons","gordok commons","the gordok commons","halls of destruction","the gordok throne","the maul"},
    brs={229,"Blackrock Spire"},
    lbrs={229,"Lower Blackrock Spire","halycon's lair","skitterweb tunnels","tazz'alaor","hordemar city","the burning shrine"},
    ubrs={229,"Upper Blackrock Spire","hall of blackhand","the rookery","dragonspire hall","blackrock stadium","hall of binding"},
    brd={230,"Blackrock Depths"},mara={349,"Maraudon"},
    -- Under the name it had as an unknown dungeon, so recordings from then still count.
    map189={189,"Scarlet Monastery"},
    smgy={189,"Scarlet Monastery: Graveyard","chamber of atonement","forlorn cloister","honor's tomb"},
    smlib={189,"Scarlet Monastery: Library","huntsman's cloister","gallery of treasures"},
    smarm={189,"Scarlet Monastery: Armory","training grounds","footman's armory","crusader's armory","hall of champions"},
    smcath={189,"Scarlet Monastery: Cathedral","chapel gardens","crusader's chapel"},
    blackmaw={2974,"Blackmaw Hold"},shaper={3001,"Shaper's Terrace"},
}
local book
-- Any other dungeon gets a library of its own on the first visit.
local function ensure(id)
    if not id or defaultKey[id] then return id and defaultKey[id] end
    local name,kind,_,_,_,_,_,now=GetInstanceInfo()
    if not P.number(now) or now~=id or issecretvalue and (issecretvalue(name) or issecretvalue(kind)) then return end
    if kind~="party" or type(name)~="string" or name=="" then return end
    local key="map"..id
    defaultKey[id],books[key]=key,{id,name}
    return key
end
local function detect(id)
    if chosen and books[chosen][1]==id then return chosen end
    local name=P.read(GetInstanceInfo)
    local area=P.read(GetSubZoneText)
    local zone=P.read(GetZoneText)
    local mini=P.read(GetMinimapZoneText)
    for key,entry in pairs(books) do
        if entry[1]==id and key~=defaultKey[id] then
            for j=2,#entry do
                local label=entry[j]:lower()
                if (type(name)=="string" and name:lower()==label)
                    or (type(area)=="string" and area:lower()==label)
                    or (type(mini)=="string" and mini:lower()==label)
                    or (type(zone)=="string" and zone:lower()==label) then return key end
            end
        end
    end
    if doorWing and books[doorWing][1]==id then return doorWing end
    return defaultKey[id]
end
local function stopTracker()
    local e=ns.DungeonGrid
    if e and e.route then e.stop() end
    probeAt,native=0,nil
end
local function track(now)
    if not mode or now<probeAt then return end
    local e=ns.DungeonGrid
    probeAt=now+(e and e.quick and .005 or .04)
    native=P.sample("Native")
    if native and (native.instance~=dungeon or (native.x==0 and native.y==0 and native.z==0)) then native=nil end
    if native or instance()~=dungeon then
        if e and e.route then e.stop() end
        return
    end
    if not e or (e.enabled and not e.route) then return end
    if not e.route then e.start(dungeon,source) end
    if e.enabled and e.route==dungeon then e.tick(now) end
end
local function sample()
    if instance()~=dungeon then return nil,"Enter "..title end
    if native and GetTime()<probeAt+.1 then return native end
    local e=ns.DungeonGrid
    if not e or e.route~=dungeon then return nil,"Tracker busy" end
    if InCombatLockdown() and not e.useScreen then return nil,"Combat pause" end
    if e.raw and e.raw.stationary and ns.RouteCal and not ns.RouteCal.still() then return nil,"Reacquiring" end
    if not e.live then
        local reason=e.reason or "acquiring"
        if e.screen then
            local s=e.screen
            if s.last=="restricted" then return nil,"Restricted" end
            if s.blind then return nil,"New dungeon: stand still, camera level" end
            if e.track and s.last~="restricted" then
                return nil,s.count==0 and "Level the camera, then hold it still" or "Hold the camera still"
            end
            if s.count<2 then return nil,"Level camera ("..s.count.." visible)" end
            if s.count<4 then return nil,s.rearFit or "Seeking markers" end
            return nil,s.why=="Live" and "Reacquiring" or s.why
        end
        if reason=="sampling" then reason=e.started and GetTime()-e.started>4 and "No reliable fix" or "Getting position" end
        return nil,reason
    end
    local f=e.raw
    local age=GetTime()-f.t
    if age<0 or age>.65 then return nil,"Stale position" end
    local face=P.read(GetPlayerFacing)
    local speed=P.read(GetUnitSpeed,"player")
    return {x=f.x,y=f.y,z=f.z,age=age,provider=f.screen and "Screen" or "FQ",residual=f.r,
        cameraYaw=f.screen and age<=.25 and f.cameraYaw or nil,
        speed=P.number(speed) and speed or f.speed,facing=P.number(face) and face or nil}
end
-- For the light on the boss screen: is there a position to lead the arrow with?
-- good: the last exact position. lostAt: since when there is none, for no clear reason.
local good,lostAt
local function tracker()
    local now,e=GetTime(),ns.DungeonGrid
    local rough=e and e.rough
    if good and now-good<1.5 or rough and now-rough.t<.5 then lostAt=nil;return "ok","Tracking" end
    local blocked=ns.RouteBook.blocked()
    if blocked and InCombatLockdown() and e.lends and e.lends() and not blocked:find("marker") then lostAt=nil;return "wait","Quest marker clears after the fight" end
    if blocked then lostAt=nil;return "bad",(blocked:find("quest") and "Quest tracked" or blocked:find("waypoint") and "Waypoint set" or "Other marker")..". Click to clear" end
    local _,why=sample()
    local reason=e and e.reason
    if reason=="world map open" then lostAt=nil;return "bad","Paused: map is open" end
    if reason=="API unavailable" or why=="Restricted" then return "bad","Not available here" end
    if InCombatLockdown() then lostAt=nil;return "wait","Waiting: in a fight" end
    lostAt=lostAt or now
    if now-lostAt>(e and e.ever and 30 or 90) then return "bad","Lost. Stand still a moment" end
    local steep=ns.RouteBook.steep()
    if steep then return "wait",steep:find("Click") and "Click arrow to level camera" or steep end
    return "wait",why=="Level the camera, then hold it still" and "Level the camera, hold still"
        or why=="Hold the camera still" and why or "Calibrating"
end
local function screen(p)
    return W/2+(cy-p.y)*scale,H/2+(p.x-cx)*scale
end
local function stroke(frame,line,x,y,a,b)
    line:SetStartPoint("BOTTOMLEFT",frame,x,y)
    line:SetEndPoint("BOTTOMLEFT",frame,a,b)
    line:SetShown(math.abs(a-x)+math.abs(b-y)>.01)
end
local function preview(x,y)
    local dot=dots[at]
    if not dot or x<0 or x>W or y<0 or y>H then return end
    dot:ClearAllPoints()
    dot:SetPoint("CENTER",plot,"BOTTOMLEFT",x,y)
    if at>1 and lines[at] and not r[at].gap then
        stroke(plot,lines[at],x,y,screen(r[at-1]))
    end
    if r[at+1] and lines[at+1] and not r[at+1].gap then
        stroke(plot,lines[at+1],x,y,screen(r[at+1]))
    end
end
local function draw()
    if not win:IsShown() then return end
    if dirty then
        local lo,hi,left,right=math.huge,-math.huge,math.huge,-math.huge
        for _,p in ipairs(r) do
            lo,hi=math.min(lo,p.x),math.max(hi,p.x)
            left,right=math.min(left,p.y),math.max(right,p.y)
        end
        if #r>0 then
            cx,cy=(lo+hi)/2,(left+right)/2
            scale=math.min((W-36)/math.max(40,right-left),(H-36)/math.max(40,hi-lo))
        end
        for _,l in pairs(lines) do l:Hide() end
        for _,d in ipairs(dots) do d:Hide() end
        local a,b
        for i,p in ipairs(r) do
            local x,y=screen(p)
            if i>1 and not p.gap then
                local l=lines[i] or plot:CreateLine(nil,"ARTWORK")
                lines[i]=l
                l:SetThickness(2)
                l:SetColorTexture(.76,.52,.18,.95)
                stroke(plot,l,a,b,x,y)
            end
            local d=dots[i] or plot:CreateTexture(nil,"OVERLAY")
            dots[i]=d
            d:ClearAllPoints()
            d:SetPoint("CENTER",plot,"BOTTOMLEFT",x,y)
            local size=i==at and 11 or p.label and 9 or 5
            d:SetSize(size,size)
            if i==at then d:SetColorTexture(1,1,1)
            elseif p.gap then d:SetColorTexture(1,.2,.15)
            elseif p.label then d:SetColorTexture(.2,.8,1)
            else d:SetColorTexture(1,.82,.3) end
            d:Show()
            a,b=x,y
        end
        dirty=false
    end
    player:Hide()
    if latest and #r>0 then
        local x,y=screen(latest)
        if x>=0 and x<=W and y>=0 and y<=H then
            player:ClearAllPoints()
            player:SetPoint("CENTER",plot,"BOTTOMLEFT",x,y)
            player:Show()
        end
    end
end
-- Bounded reports survive both failed recordings and the tracker being
-- released before the route receives PLAYER_LEAVING_WORLD.
local report,samples,started
local function beginReport()
    started=GetTime()
    samples={}
    report={version=P.read(C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata,"ForeverQOL","Version") or "unknown",dungeon=title,mode=mode,start=time and time() or 0,
        points=0,reads=0,visible=0,edge=0,bottom=0,top=0,side=0,other=0,
        rejected=0,fixes=0,assisted=0,attempts=0,combat=0,combatFixes=0,
        peak=0,failures={},last="waiting"}
end
-- For testers with the automatic combat log on: where the game puts markers that
-- lie outside the screen, next to the camera it was seen with. One run is kept.
local edgeRows
local function keepEdge(s)
    if not ForeverQOLDB.dungeonLog or s.last~="edge" or not s.sx or not s.sy then return end
    local e=ns.DungeonGrid
    local t=e and e.track
    if not t or not t.on or not t.P or t.turning~=0 or t.settle then return end
    edgeRows=edgeRows or {n=0}
    edgeRows.n=edgeRows.n+1
    local sure=ns.RouteTrack.error(t)<1.5 and e.live
    if #edgeRows>=3000 or s.sy<.02 and edgeRows.n%15~=0 or not sure and edgeRows.n%5~=0 then return end
    edgeRows[#edgeRows+1]=("%d %.5f %.5f %.4f %.4f %.1f %.1f %.1f %.1f %s"):format(s.anchor[1],s.sx,s.sy,t.pitch,t.yaw,t.x,t.y,t.z,t.zoom or 0,sure and "ok" or "lost")
end
-- Also for testers with the automatic combat log on: half a minute of every
-- marker reading out of each two, so a run can be replayed when the arrow was
-- missing. Only the last run is kept.
local replay
local function keepReading(s,combat,now)
    if not ForeverQOLDB.dungeonLog or not s.sx or not s.sy then return end
    replay=replay or {from=now}
    if (now-replay.from)%120>30 or #replay>=16000 then return end
    local e=ns.DungeonGrid
    local t=e and e.track
    local on=t and t.on and t.P
    replay[#replay+1]=("%.3f %d %.5f %.5f %s %.1f %.1f %s%s%s %s"):format(now-replay.from,s.anchor[1],s.sx,s.sy,(s.last or "?"):sub(1,3),
        P.read(GetCameraZoom) or -1,P.read(GetUnitSpeed,"player") or -1,combat and "c" or "-",P.read(IsMouselooking) and "m" or "-",
        not ns.RouteWalking and "?" or ns.RouteWalking()==nil and "?" or ns.RouteWalking() and "w" or "s",
        on and ("%.1f %.1f %.1f %.4f %.4f %.1f %.1f %d"):format(t.x,t.y,t.z,t.yaw,t.pitch,t.dist or 0,ns.RouteTrack.error(t),t.turning or 0) or "off")
end
function ns.RouteReading(s,f,combat,now)
    local d=report
    if not d then return end
    keepEdge(s)
    keepReading(s,combat,now)
    d.reads=d.reads+1
    if s.turn then d.turns=(d.turns or 0)+1 end
    if combat then d.combat=d.combat+1 end
    if s.last=="edge" then
        d.edge=d.edge+1
        local key=(s.calSide=="bottom" or s.rear[s.anchor[1]]) and "bottom" or s.sy and s.sy>=.98 and "top"
            or s.sx and (s.sx<=.02 or s.sx>=.98) and "side" or "other"
        d[key]=d[key]+1
    elseif s.last=="visible" then d.visible=d.visible+1
    else d.rejected=d.rejected+1 end
    if s.usedRear then d.attempts=d.attempts+1 end
    if f then
        if f.compensated then d.compensated=(d.compensated or 0)+1 end
        if f.stationary then d.stationary=(d.stationary or 0)+1 end
        d.fixes=d.fixes+1
        if f.assisted then d.assisted=d.assisted+1 end
        if combat then d.combatFixes=d.combatFixes+1 end
        d.lastFit=s.fit
        d.spread=s.spread
    elseif s.last~="edge" then
        local why=s.last=="visible" and (s.rearFit or s.why) or s.last
        d.failures[why]=(d.failures[why] or 0)+1
    end
    d.peak=math.max(d.peak,s.count)
    d.width,d.height,d.fov=s.width,s.height,s.fov
    d.span=s.span or d.span
    local n=(d.reads-1)%24+1
    local o=samples[n] or {}
    samples[n]=o
    o.t,o.pin,o.kind,o.x,o.y=now-started,s.anchor[1],s.last,s.sx,s.sy
end
function ns.RouteBlocked(why)
    if report then
        report.blocked=(report.blocked or 0)+1
        report.lastBlock=why
    end
end
local function finishReport(reason)
    local d=report
    if not d then return end
    if mode=="follow" then d.target=at end
    d.duration=math.floor(GetTime()-started)
    d.points=#r
    d.reason=reason or "stopped"
    if mode=="record" and d.reason=="zone exit" and #r<2 then
        print(("FQ Routes - %s: no route saved (%d/2 points). %s. /fqrouteinfo last"):format(title,#r,d.wait or d.last))
    end
    d.route=r.name
    d.settle=ns.DungeonGrid and (ns.DungeonGrid.fast and 1 or -1)*ns.DungeonGrid.need
    d.gaps=0
    for _,pt in ipairs(r) do if pt.gap then d.gaps=d.gaps+1 end end
    local rows={}
    for i=math.max(1,d.reads-23),d.reads do
        local o=samples[(i-1)%24+1]
        rows[#rows+1]=("%.3f %d %s %.6f %.6f"):format(o.t,o.pin,o.kind,o.x or -1,o.y or -1)
    end
    d.samples=table.concat(rows,"\n")
    if edgeRows and #edgeRows>=200 then
        ForeverQOLDB.routeEdge={version=d.version,dungeon=d.dungeon,start=d.start,width=d.width,height=d.height,fov=d.fov,rows=table.concat(edgeRows,"\n")}
    end
    edgeRows=nil
    if replay and #replay>=500 then
        ForeverQOLDB.routeReplay={version=d.version,dungeon=d.dungeon,start=d.start,width=d.width,height=d.height,fov=d.fov,rows=table.concat(replay,"\n")}
    end
    replay=nil
    local history=ForeverQOLDB.routeDiagnostics
    if type(history)~="table" then history={};ForeverQOLDB.routeDiagnostics=history end
    table.insert(history,1,d)
    while #history>5 do table.remove(history) end
    report,samples=nil,nil
end
local function showReport(d)
    if not d then print("FQ Routes - No saved report yet.");return end
    print(("FQ %s | %s %s | %ds | %d points | %s"):format(d.version,d.dungeon,d.mode,d.duration,d.points,d.reason))
    if d.start>0 and date then print(date("%d %b %H:%M",d.start).." | "..d.route.." | gaps "..d.gaps) end
    if d.target then
        print(("Target %d/%d | recovered %d times | last stop %s"):format(d.target,d.points,d.rejoins or 0,d.lastStop or "-"))
    end
    if d.slowestPoint then print(("Longest wait %.1fs at point %d"):format(d.longestWait,d.slowestPoint)) end
    if d.arrowState then
        print(("Arrow updates | live %d | last %d | hidden %d | losses %d"):format(
            d.liveArrow or 0,d.lastArrow or 0,d.hiddenArrow or 0,d.arrowLosses or 0))
    end
    if d.hiddenReasons then
        local reason,n="",0
        for cause,count in pairs(d.hiddenReasons) do
            if count>n then reason,n=cause,count end
        end
        print(("Most frequent hidden state: %s (%d updates)"):format(reason,n))
    end
    if d.compensated then print("Motion corrected fixes "..d.compensated) end
    if d.turns then print("Camera resets "..d.turns) end
    if d.stationary then print("Stationary edge fixes "..d.stationary) end
    if d.waits then
        local reason,n="",0
        for cause,count in pairs(d.waits) do if count>n then reason,n=cause,count end end
        print(("Most frequent pause: %s (%d updates)"):format(reason,n))
    end
    if d.lastBlock then print(("Combat stops %d | %s"):format(d.blocked,d.lastBlock)) end
    print(("Screen %d | visible %d | edge %d | rejected %d | peak visible %d"):format(d.reads,d.visible,d.edge,d.rejected,d.peak))
    print(("Bottom candidates %d | top %d | side %d | other %d"):format(d.bottom,d.top,d.side,d.other))
    print(("Fixes %d | assisted %d / %d attempts | combat %d fixes / %d readings"):format(d.fixes,d.assisted,d.attempts,d.combatFixes,d.combat))
    local reason,count="-",0
    for k,n in pairs(d.failures) do if n>count then reason,count=k,n end end
    print("Last "..d.last)
    if d.reads>0 and d.fixes==0 and d.peak<2 then
        print("Too few visible markers. Level the camera and hold it steady.")
    elseif count>0 then print(("Most common issue %s (%d)"):format(reason,count)) end
end
local auto,selectRoute,switch,advance
switch=function(state,limit,reason)
    guidance,match,guide,lastAt=nil,nil,nil,nil
    if not state and touring() then ns.DungeonTour.stop() end
    lateBoss=nil
    -- Aborted automatic runs only fill the list.
    if mode=="record" and auto and #r<12 and routes[auto.index]==r and auto.previous~=auto.index and routes[auto.previous] then
        local onlyStart=true
        for i=2,#r do if r[i].label then onlyStart=false end end
        if onlyStart then
            if auto.index==#routes then routes[auto.index]=nil else routes[auto.index]={name=title.." "..auto.index} end
            for i=#r,1,-1 do r[i]=nil end
        end
    end
    finishReport(reason)
    if auto and state~="record" then
        local previous=auto.previous
        auto=nil
        if #r<2 then selectRoute(previous) end
    end
    bossEnd=limit
    stopTracker()
    cancelStop()
    stopName:ClearFocus()
    stopName:SetText("")
    preset=1;presetButton:SetText(kinds[1])
    name:ClearFocus()
    lastTime=nil
    mode=state
    if state=="follow" and #r>0 then
        print(("FQ Routes - Following #%d %s (%d points)"):format(slot,r.name or title,bossEnd or #r))
    end
    if mode then beginReport() end
    lastStamp,reference,heading,drag=nil,nil,nil,nil
    idle:SetShown(not mode)
    rec:SetShown(mode=="record")
    play:SetShown(mode=="follow")
    hud:SetSize(mode=="record" and 244 or 256,mode=="record" and 80 or 76)
    if state=="follow" then guide=ns.RouteFollow.new(r,bossEnd) end
    summary:ClearAllPoints()
    summary:SetPoint("TOPLEFT",mode and 9 or 52,-7)
    summary:SetWidth(mode and 230 or 200)
    summary:SetMaxLines(mode=="record" and 1 or 3)
    summary:SetText("")
    summary:SetShown(mode~=nil)
    Arrow.close()
    if mode=="follow" then
        Arrow.prev=function() advance(-1) end
        Arrow.next=function() advance(1) end
        Arrow.stop=function() switch(nil);if panelShown() then hud:Hide() end end
        Arrow.open(r.name or title)
    end
    win:Hide()
    -- The boss screen shows the recording, and the arrow has its own buttons.
    -- The old panel for recording by hand. Runs record themselves now.
    hud:Hide()
    record:SetText(#r>0 and "New run" or "Record")
    notice:SetText(("%d/%d   |   %d points"):format(slot,#routes,#r))
    dirty=true
    hint:SetText("Drag to move. Shift-click line to insert. Right-click to delete.")
end
selectRoute=function(i)
    ForeverQOLDB[indexKey]=i
    slot=i
    r=routes[i]
    at,undo,dirty=1,nil,true
    name:SetText(r.name)
    record:SetText(#r>0 and "New run" or "Record")
    notice:SetText(("%d/%d   |   %d points"):format(slot,#routes,#r))
end
local function append(f,label)
    if #r>=maxPoints then switch(nil);notice:SetText("Route full - start another");return end
    local p=point(f)
    p.label=label
    if #r>0 and (dist(p,r[#r])>14 or (lastTime and GetTime()-lastTime>2)) then p.gap=true end
    if report and report.changedSource then
        if #r>0 then p.gap=true end
        report.changedSource=nil
    end
    lastTime=GetTime()
    r[#r+1]=p
    -- Commit only a usable draft. A failed acquisition never consumes a slot.
    if auto and #r==2 then
        routes[auto.index]=r
        selectRoute(auto.index)
    end
    at,dirty=#r,true
end
local function mark()
    if mode~="record" then return end
    cancelStop()
    stopName:ClearFocus()
    local f=sample()
    if not f then return end
    local label=stopName:GetText():gsub("|",""):match("^%s*(.-)%s*$")
    if label=="" and preset>1 then label=kinds[preset] end
    if #r>0 and dist(f,r[#r])<2 then
        r[#r].label=label~="" and label or r[#r].label or "Stop"
        dirty=true
    else
        append(f,label~="" and label or "Stop")
    end
    if mode=="record" then stopName:SetText("");preset=1;presetButton:SetText(kinds[1]) end
end
advance=function(n)
    if mode=="record" then return end
    guidance,match=nil,nil
    at=math.max(1,math.min(bossEnd or #r,at+n))
    if guide then ns.RouteFollow.seek(guide,at) end
    dirty=true
end
local function aim(angle,how)
    Arrow.aim(angle,how)
end
-- Match the end of the first leg only against the start of the second.
-- Avoid jumping to a later crossing or another floor.
local function joinedRoute()
    for i,path in ipairs(routes) do
        if path.joinedStart and #path>=2 then return i end
    end
    if #routes>=maxRoutes then return nil,"No free route slot" end
    local a,b=routes[1],routes[2]
    if not b or #a<2 or #b<2 then return nil,"Need two recordings" end
    local best,cut=4
    for i=1,math.min(12,#b-1) do
        local p=b[i]
        if i>1 and (p.gap or p.label) then break end
        local d=dist(a[#a],p)
        if d<best then best,cut=d,i end
    end
    if not cut or dist(a[#a],b[cut+1])>14 then return nil,"No close overlap found" end
    if #a+#b-cut>maxPoints then return nil,"Combined route too long" end
    local path={name="Stratholme joined",joinedStart=true}
    local function copy(src)
        local p=point(src)
        p.label,p.gap=src.label,src.gap
        path[#path+1]=p
    end
    for _,p in ipairs(a) do copy(p) end
    for i=cut+1,#b do copy(b[i]) end
    routes[#routes+1]=path
    return #routes
end
local function nextStop()
    for i=at,bossEnd or #r do
        if r[i].label then return r[i].label end
    end
    if dungeon==34 and not bossEnd then
        if at>1 and dist(r[1],r[#r])<16 then return "Return to entrance" end
        return at==#r and "Last waypoint" or "Waypoint"
    end
    if not bossEnd and at<#r then return "Waypoint" end
    return bossEnd and "Route end" or "Finish"
end
-- Recover a missed Stockades breadcrumb from measured positions only.
-- Stop the search at a named point. Never jump directly to the finish.
local function stockMatch(f,stamp)
    local limit=bossEnd or #r
    local best,nearest=nil,math.huge
    local travel=0
    for i=at,math.min(at+8,limit) do
        local p=r[i]
        if i>at then
            travel=travel+dist(r[i-1],p)
            if i==limit or travel>110 then break end
        end
        local d=dist(f,p)
        if i==at and d<=3.5 then match=nil;return at end
        local radius=i==limit and 3.5 or (p.label and i>1 and 7 or 5)
        if d<=radius and math.abs(f.z-p.z)<=4 and d<nearest then
            best,nearest=i,d
        end
        if p.label and i>1 then break end
    end
    if not best then match=nil;return end
    if match and match.index==best and match.at==at and stamp-match.t<=.55 then
        if stamp-match.t>=.04 then match=nil;return best end
    else match={at=at,index=best,t=stamp} end
end
local function update(_,dt)
    if not mode and not win:IsShown() then return end
    if mode and not native and InCombatLockdown() and not (ns.DungeonGrid and ns.DungeonGrid.useScreen) then Arrow.lose() end
    if mode then track(GetTime()) end
    elapsed=elapsed+dt
    if elapsed<((mode=="follow" or touring()) and .03 or .15) then
        local grid=ns.DungeonGrid
        if not (mode and (dungeon==429 or dungeon==34) and grid and grid.live and grid.screen and grid.screen.stationaryAt==GetTime()) then return end
    end
    elapsed=0
    local f,why=sample()
    local grid=ns.DungeonGrid
    local screen=mode=="follow" and dungeon==34 and not native and grid and grid.route==34 and grid.screen
    -- Avoid switching to movement direction while a camera fix is aging.
    if screen and f and f.age>.25 and not (grid.track and grid.track.on) then f,why=nil,"Seeking markers" end
    latest=f
    local now=GetTime()
    if stopUntil and now>=stopUntil then cancelStop() end
    if mode=="record" and not f then
        local v=P.read(GetUnitSpeed,"player")
        if P.number(v) then walked=walked+v*math.min(.5,now-(walkedAt or now)) end
    end
    walkedAt=now
    if report then
        report.last=f and f.provider or why or "waiting"
        if not f and why then
            report.wait=why
            report.waits=report.waits or {}
            report.waits[why]=(report.waits[why] or 0)+1
        end
        -- How often the position is missing for each camera tilt and distance.
        local e=ns.DungeonGrid
        local t=e and e.track
        if t and t.on and t.pitch and t.zoom then
            local key=("%d/%d%s"):format(math.floor(math.deg(t.pitch)/10)*10,math.floor(t.zoom/5)*5,InCombatLockdown() and "c" or "")
            report.tilt=report.tilt or {}
            local row=report.tilt[key] or {0,0}
            report.tilt[key]=row
            row[f and 1 or 2]=row[f and 1 or 2]+1
            report.shared=e.shared
        end
        if f and not report.acquired then report.acquired=now-started end
    end
    local arrowState="hiddenArrow"
    local text=why or "Live"
    if not f then
        reference,heading,match=nil,nil,nil
        local g=guidance
        if g and screen and screen==g.screen and screen.turns==g.turns and screen.last~="restricted"
          and grid.raw==g.raw and at==g.index and now-g.t<=.95 and instance()==dungeon
          and not g.raw.stationary and not grid.stalled then
            arrowState="lastArrow"
            aim(g.angle,"old")
            why=("Last %.1fs  |  Seeking"):format(now-g.t)
        else guidance=nil;if mode=="follow" and not touring() then Arrow.lose() end end
    else
        -- Fall back to actual displacement, never a stationary last heading.
        if not reference or now-reference.t>1.2 then
            reference=point(f);reference.t=now;heading=nil
        else
            local x,y=f.x-reference.x,f.y-reference.y
            if x*x+y*y>=2.25 then
                heading=math.atan2(y,x)
                reference=point(f);reference.t=now
            end
        end
        if now-reference.t>.4 or not f.speed or f.speed<1 then heading=nil end
        local stamp=now-f.age
        if mode=="record" and (not lastStamp or stamp>lastStamp+.02) then
            lastStamp=stamp
            if report then
                if report.provider and report.provider~=f.provider then report.changedSource=true end
                report.provider=f.provider
            end
            local d=#r>0 and dist(f,r[#r]) or 0
            -- Faster than any mount since the last point is a bad reading.
            if lastAt and d>6+16*(now-lastAt) then
                if report then report.jumps=(report.jumps or 0)+1 end
            else
                if #r==0 or d>=5 then
                    append(f,#r==0 and "Start" or nil);lastAt=now
                    if #r==1 then ns.RouteEntered(r[1]) end
                end
                lastTime=now
                -- The position was missing at the kill. Name the nearer of the
                -- last spot before it and the first one after.
                if lateBoss then
                    local late,last=lateBoss,r[lateBoss.point]
                    lateBoss=nil
                    if last and not last.label and late.before<=math.min(walked,40) then
                        last.label=late.who;dirty=true
                    elseif walked<40 then
                        if #r>1 and dist(f,r[#r])<3 and not r[#r].label then r[#r].label=late.who
                        else append(f,late.who);lastAt=now end
                    else late=nil end
                    if late then print("FQ Routes - Marked "..late.who..".") end
                end
                walked=0
            end
        elseif mode=="follow" and touring() then
            arrowState="liveArrow"
        elseif mode=="follow" and guide then
            local g=ns.RouteFollow.update(guide,f,now)
            if g and g.done then
                switch(nil,nil,"complete");hud:Hide();print(("FQ Routes - Complete #%d %s (%d points)"):format(slot,r.name or title,#r));return
            end
            if g then
                at=g.index
                local face=f.cameraYaw or f.facing or heading
                local x,y=g.x-f.x,g.y-f.y
                if face and x*x+y*y>=1 then
                    arrowState="liveArrow"
                    aim(math.atan2(y,x)-face,g.lost and "back" or g.gap and "gap" or "route")
                else Arrow.lose() end
                local up=g.z-f.z
                text=g.lost and ("Back to route  |  %.0f yd"):format(math.sqrt(x*x+y*y))
                    or (g.gap and "Guess across a gap" or face and "On route" or "Walk forward")
                    ..(up>4 and "  |  going up" or up<-4 and "  |  going down" or "")
                guide.stop,guide.far=g.label or "End of the route",("%.0f yd"):format(g.toLabel or g.left)
            end
        elseif mode=="follow" and r[at] then
            local target=r[at]
            local distance=dist(f,target)
            -- Rejoin just beyond a missing section if the first point was missed.
            if dungeon~=34 and target.gap and distance>3.5 then
                for i=at+1,math.min(at+4,bossEnd or #r) do
                    if r[i].gap then break end
                    if dist(f,r[i])<=3.5 then
                        at,target,distance=i,r[i],dist(f,r[i])
                        break
                    end
                    if r[i].label then break end
                end
            end
            local hit
            if not lastStamp or stamp>lastStamp+.02 then
                if dungeon==34 then hit=stockMatch(f,stamp)
                elseif distance<=3.5 then hit=at end
            end
            if hit then
                lastStamp=stamp
                if hit>at then
                    if report then report.rejoins=(report.rejoins or 0)+1 end
                    at=hit
                end
                if report and r[at].label then report.lastStop=r[at].label end
                if at==(bossEnd or #r) then
                    switch(nil,nil,"complete");hud:Hide();print(("FQ Routes - Complete #%d %s (%d points)"):format(slot,r.name or title,at));return
                end
                advance(1)
                target=r[at];distance=dist(f,target)
            end
            local camera=f.cameraYaw
            local face=camera or f.facing or heading
            local x,y=target.x-f.x,target.y-f.y
            local info=x*x+y*y<1 and "Check elevation"
                or camera and "Camera" or f.facing and "Facing" or heading and "Movement" or "Walk forward"
            if target.gap then info="Gap / "..(face and "direct" or "walk forward") end
            if face and x*x+y*y>=1 then
                local angle=math.atan2(y,x)-face
                if screen and camera then
                    local g=guidance
                    if g and g.index==at and g.screen==screen and g.turns==screen.turns and stamp-g.t<.25 then
                        local delta=math.atan2(math.sin(angle-g.angle),math.cos(angle-g.angle))
                        if math.abs(delta)<.65 then
                            angle=g.angle+delta*(1-math.exp(-math.max(0,stamp-g.t)/.07))
                        end
                    end
                    guidance={angle=angle,index=at,t=stamp,screen=screen,turns=screen.turns,raw=grid.raw}
                else guidance=nil end
                arrowState="liveArrow"
                aim(angle,target.gap and "gap" or "route")
            else guidance=nil end
            text=("%.0f yd  |  %s"):format(distance,info)
        end
    end
    if f then good=GetTime() end
    if touring() then ns.DungeonTour.tick(f,why,now,f and (f.cameraYaw or f.facing or heading)) elseif f then ns.DungeonTour.near(f) end
    local p=r[at]
    if p and p.gap and not mode then text="Gap - review before joining" end
    -- Say once when something else takes the marker for more than a moment.
    local blocked=auto and mode=="record" and ns.RouteBook.blocked()
    if not blocked then blockedAt=nil
    elseif not blockedAt then blockedAt=now
    elseif blockedAt>0 and now-blockedAt>6 and not InCombatLockdown() then
        blockedAt=-1
        if report then report.foreign=ns.DungeonGrid.foreign end
        print("|cffff7755FQ Routes - Recording paused: "..blocked:sub(1,1):lower()..blocked:sub(2)..".|r Click the red line on the boss screen to clear it.")
    end
    local progress=("%d/%d  %s"):format(p and at or 0,#r,p and p.label or "")
    if mode=="record" then
        local state=f and ("REC "..f.provider) or why
        if InCombatLockdown() and f then state=state.." (fight)" end
        if auto then
            state=f and "REC "..book:upper() or "Auto: "..(why or "waiting")
            if not f and #r<2 then state="|cffff7755"..(why=="Level the camera, then hold it still" and "Level camera, hold still" or why or "waiting").."|r" end
            if #r<2 and not f and now>=auto.warnAt and not (ns.RouteCal and ns.RouteCal.status()) then
                auto.warnAt=math.huge
                print("FQ Routes - No saved route yet for "..title..". "..state..". Check /fqrouteinfo.")
                if why=="DungeonNav active" then
                    print("FQ Routes - Close the DungeonNav map and overlay to resume independent tracking.")
                elseif dungeon==289 and grid and grid.screen then
                    print("FQ Routes - Level the camera and hold still. If stuck, try /fqroute retry outside combat.")
                end
            end
        end
        if (dungeon==429 or dungeon==34) and ns.RouteCal then state=ns.RouteCal.status() or state end
        summary:SetText(("%d pts   |   %s"):format(#r,state))
    elseif mode=="follow" then
        if report and dungeon==34 then
            if report.target~=at then
                report.target=at
                report.targetSince=now-started
            end
            local wait=now-started-report.targetSince
            if wait>(report.longestWait or 0) then
                report.longestWait,report.slowestPoint=wait,at
            end
            if arrowState=="hiddenArrow" then
                local cause=why or (f and "No bearing" or "No position")
                report.hiddenReasons=report.hiddenReasons or {}
                report.hiddenReasons[cause]=(report.hiddenReasons[cause] or 0)+1
            end
            if report.arrowState=="liveArrow" and arrowState~="liveArrow" then
                report.arrowLosses=(report.arrowLosses or 0)+1
            end
            report.arrowState=arrowState
            report[arrowState]=(report[arrowState] or 0)+1
        end
        if touring() then return end
        local note=f and text or why=="Level the camera, then hold it still" and "Level the camera, then hold still" or why
        if guide then Arrow.say(guide.stop or r.name or title,f and guide.far or "",note)
        else Arrow.say(nextStop(),("%d/%d"):format(at,bossEnd or #r),note) end
    end
    status:SetText(("Point %s%s"):format(progress,p and p.gap and "  |  Gap" or ""))
    draw()
end
local function cursor()
    local x,y=GetCursorPosition()
    local s=plot:GetEffectiveScale()
    return x/s-plot:GetLeft(),y/s-plot:GetBottom()
end
local function snapshot()
    undo={at=at}
    for i,p in ipairs(r) do
        local copy=point(p)
        copy.gap,copy.label=p.gap,p.label
        undo[i]=copy
    end
end
local function edit(_,button)
    if mode or #r==0 then return end
    local x,y=cursor()
    local best,index,t=12^2
    local insert=button=="LeftButton" and IsShiftKeyDown()
    for i,p in ipairs(r) do
        local a,b=screen(p)
        local k=0
        if insert and i>1 then
            local u,v=screen(r[i-1])
            local dx,dy=u-a,v-b
            k=math.max(0,math.min(1,((x-a)*dx+(y-b)*dy)/math.max(.01,dx*dx+dy*dy)))
            a,b=a+k*dx,b+k*dy
        end
        local d=(x-a)^2+(y-b)^2
        if d<=best and (not insert or i>1) then best,index,t=d,i,k end
    end
    if not index then return end
    at,dirty=index,true
    if insert and #r<maxPoints then
        snapshot()
        local p,q=r[at],r[at-1]
        table.insert(r,at,{x=cx+(y-H/2)/scale,y=cy-(x-W/2)/scale,z=p.z+(q.z-p.z)*t,gap=p.gap})
    elseif button=="RightButton" then
        snapshot()
        local p=table.remove(r,at)
        if r[at] and p.gap then r[at].gap=true end
        at=math.max(1,math.min(#r,at))
        if r[1] then r[1].gap=nil end
    elseif not insert then drag={x,y} end
end
local function drop()
    if not drag then return end
    local x,y=cursor()
    if x>=0 and x<=W and y>=0 and y<=H and (x-drag[1])^2+(y-drag[2])^2>4 then
        snapshot()
        r[at].x,r[at].y=cx+(y-H/2)/scale,cy-(x-W/2)/scale
        dirty=true
    end
    dirty=true
    drag=nil
end
local function button(parent,title,x,y,w,fn)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    if ForeverQOLStyleButton then ForeverQOLStyleButton(b) end
    b:SetPoint("TOPLEFT",x,-y);b:SetSize(w,24);b:SetText(title);b:SetScript("OnClick",fn)
    return b
end
local function label(parent,x,y,w,font)
    local l=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall")
    l:SetPoint("TOPLEFT",x,-y);l:SetWidth(w);l:SetJustifyH("LEFT")
    return l
end
local function start()
    if mode then return end
    name:ClearFocus()
    if #r>0 then
        if #routes>=maxRoutes then notice:SetText("Full - clear a route in Edit");return end
        routes[#routes+1]={name=title.." "..(#routes+1)}
        selectRoute(#routes)
    end
    undo=nil
    switch("record")
end
local function choose(id,keyName)
    dungeon=id
    book=keyName or defaultKey[id]
    title=books[book][2]
    local key=book.."Routes"
    indexKey=book.."RouteIndex"
    ForeverQOLDB[key]=ForeverQOLDB[key] or {{name=title.." 1"}}
    routes=ForeverQOLDB[key]
    win.TitleText:SetText(title.."  |  Edit route")
    selectRoute(routes[ForeverQOLDB[indexKey]] and ForeverQOLDB[indexKey] or 1)
    switch(nil)
end
local function build()
    win=CreateFrame("Frame","ForeverQOLStratRoutes",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
    win:SetSize(422,329);win:SetPoint("CENTER");ForeverQOLStyleDialog(win,422,329)
    status=label(win,16,32,W,"GameFontHighlight")
    plot=CreateFrame("Frame",nil,win)
    plot:SetSize(W,H);plot:SetPoint("TOPLEFT",16,-50);plot:EnableMouse(true)
    local bg=plot:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints();bg:SetColorTexture(.035,.05,.065,.97)
    for i=1,8 do
        local grid=plot:CreateLine(nil,"BORDER")
        grid:SetThickness(1);grid:SetColorTexture(.46,.65,.8,.13)
        if i<6 then stroke(plot,grid,i*W/6,0,i*W/6,H)
        else stroke(plot,grid,0,(i-5)*H/4,W,(i-5)*H/4) end
    end
    label(plot,6,5,14,"GameFontNormalSmall"):SetText("N")
    player=plot:CreateTexture(nil,"OVERLAY",nil,3)
    player:SetColorTexture(.2,1,.4);player:SetSize(8,8);player:Hide()
    plot:SetScript("OnMouseDown",edit);plot:SetScript("OnMouseUp",drop)
    plot:SetScript("OnUpdate",function() if drag then preview(cursor()) end end)
    win:SetScript("OnHide",function()
        drag=nil;dirty=true
        if not mode and routes then selectRoute(slot) end
    end)
    win:SetMovable(true);win:SetClampedToScreen(true);win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart",function(self) if not drag then self:StartMoving() end end)
    win:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    button(win,"Prev",13,264,48,function() advance(-1) end)
    button(win,"Next",63,264,48,function() advance(1) end)
    button(win,"Stop +/-",113,264,68,function()
        if mode or not r[at] then return end
        snapshot();local p=r[at]
        if p.label then p.label=nil else p.label="Stop" end
        dirty=true
    end)
    button(win,"Join gap",183,264,68,function()
        if not mode and r[at] and r[at].gap then snapshot();r[at].gap=nil;dirty=true end
    end)
    button(win,"Undo",253,264,50,function()
        if mode or not undo then return end
        for i=#r,1,-1 do r[i]=nil end
        for i,p in ipairs(undo) do r[i]=p end
        at,undo,dirty=undo.at,nil,true
    end)
    local confirm,untilTime
    button(win,"Clear",305,264,50,function()
        if mode then return end
        if confirm~=r or GetTime()>untilTime then
            confirm,untilTime=r,GetTime()+4;hint:SetText("Click Clear again within four seconds to empty this route.");return
        end
        snapshot()
        for i=#r,1,-1 do r[i]=nil end
        confirm,at,dirty=nil,1,true
        hint:SetText("Route cleared. Undo restores it.")
    end)
    button(win,"Done",357,264,52,function() win:Hide() end)
    hint=label(win,16,297,W,"GameFontNormalSmall")
    hud=CreateFrame("Frame","ForeverQOLStratTracker",UIParent,"BackdropTemplate")
    hud:SetSize(325,87);hud:SetPoint("TOP",UIParent,"TOP",0,-48)
    hud:SetFrameStrata("DIALOG");hud:SetToplevel(true);hud:SetMovable(true);hud:SetClampedToScreen(true);hud:EnableMouse(true)
    hud:RegisterForDrag("LeftButton")
    hud:SetScript("OnDragStart",function(self) self:StartMoving() end)
    hud:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    local backdrop=hud:CreateTexture(nil,"BACKGROUND")
    backdrop:SetAllPoints();backdrop:SetColorTexture(.025,.017,.01,.94)
    summary=label(hud,52,7,200,"GameFontNormalSmall")
    summary:SetMaxLines(3)
    idle=CreateFrame("Frame",nil,hud);idle:SetAllPoints()
    rec=CreateFrame("Frame",nil,hud);rec:SetAllPoints()
    play=CreateFrame("Frame",nil,hud);play:SetAllPoints()
    notice=label(idle,10,31,236,"GameFontHighlightSmall")
    name=CreateFrame("EditBox",nil,idle,"InputBoxTemplate")
    name:SetSize(140,21);name:SetPoint("TOPLEFT",13,-5);name:SetAutoFocus(false);name:SetMaxLetters(30)
    name:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    name:SetScript("OnEscapePressed",function(self) self:SetText(r.name);self:ClearFocus() end)
    name:SetScript("OnEditFocusLost",function(self)
        local v=self:GetText():gsub("|","")
        if v:find("%S") then r.name=v end
        self:SetText(r.name)
    end)
    stopName=CreateFrame("EditBox",nil,rec,"InputBoxTemplate")
    stopName:SetSize(111,21);stopName:SetPoint("TOPLEFT",13,-23)
    stopName:SetAutoFocus(false);stopName:SetMaxLetters(20)
    local function release(self) self:ClearFocus() end
    stopName:SetScript("OnEnterPressed",release)
    stopName:SetScript("OnEscapePressed",release)
    stopName:SetScript("OnEditFocusGained",cancelStop)
    local placeholder=label(stopName,2,4,106)
    placeholder:SetText("Stop name")
    stopName:SetScript("OnTextChanged",function(self) placeholder:SetShown(self:GetText()=="") end)

    button(idle,"Route >",160,4,63,function() name:ClearFocus();selectRoute(slot%#routes+1);ForeverQOLDB[book.."PlaybackIndex"]=slot end)
    button(idle,"X",225,4,24,function() name:ClearFocus();hud:Hide() end)
    record=button(idle,"Record",7,46,86,start)
    follow=button(idle,"Follow",96,46,78,function()
        if #r<2 then notice:SetText("Record at least two points first.");return end
        ForeverQOLDB[book.."PlaybackIndex"]=slot
        at=1;switch("follow")
    end)
    button(idle,"Edit",177,46,72,function()
        name:ClearFocus();hud:Hide();win:Show();dirty=true;update(nil,.2)
    end)
    presetButton=button(rec,kinds[1],131,21,76,function()
        stopName:ClearFocus();cancelStop()
        preset=preset%#kinds+1
        presetButton:SetText(kinds[preset])
    end)
    button(rec,"Mark",7,50,98,mark)
    stopButton=button(rec,"Stop",109,50,98,function()
        stopName:ClearFocus()
        if stopUntil and GetTime()<stopUntil then
            switch(nil)
        else
            stopUntil=GetTime()+4
            stopButton:SetText("Confirm stop")
        end
    end)
    button(play,"Prev",7,46,78,function() advance(-1) end)
    button(play,"Next",89,46,78,function() advance(1) end)
    button(play,"Stop",171,46,78,function() switch(nil) end)
    win:Hide()
    local worker=CreateFrame("Frame")
    worker:SetScript("OnUpdate",update)
    worker:RegisterEvent("PLAYER_LEAVING_WORLD")
    worker:RegisterEvent("PLAYER_LOGOUT")
    worker:SetScript("OnEvent",function(_,ev) if mode then switch(nil,nil,ev=="PLAYER_LOGOUT" and "logout" or "zone exit");hud:Hide() end end)
end
local function open(id,keyName)
    if not win then build() end
    if mode then return end
    win:Hide()
    name:ClearFocus()
    choose(id,keyName)
    update(nil,.2)
end
local routeCommand
SLASH_FOREVERQOLSTRAT1="/fqroute"
SlashCmdList.FOREVERQOLSTRAT=function(msg)
    local cmd=(msg or ""):lower():match("^%s*(.-)%s*$")
    if cmd=="retry" or cmd=="independent" or cmd=="screen" or cmd=="ranges" then
        if InCombatLockdown() then print("FQ Routes - switch sources outside combat.");return end
        stopTracker()
        local e=ns.DungeonGrid
        if e and e.owner() then print("FQ Routes - waiting for pin release.");return end
        if cmd~="retry" then source=cmd=="ranges" and "ranges" or "screen" end
        reference,heading,lastStamp,latest=nil,nil,nil,nil
        if mode=="record" and #r>0 then lastTime=GetTime()-3 end
        print("FQ Routes - independent. Close other locator windows.")
        if mode then Arrow.lose();update(nil,.2);return end
    end
    routeCommand(cmd)
end
SLASH_FOREVERQOLSCHOLO1="/fqscho"
SLASH_FOREVERQOLSCHOLO2="/fqscholo"
-- Limit playback without modifying or copying the saved recording.
local function bossPoint(path)
    for i=2,#path do
        local v=(path[i].label or ""):lower()
        if v:find("kirtonos",1,true) or v:find("%f[%a]boss%f[%A]") or v=="boss1" then return i end
    end
end
local function freeSlot(list)
    for i,path in ipairs(list) do if #path==0 then return i end end
    return #list+1
end
-- A slot for this run. With all of them taken the weakest recording makes room.
-- The one in use, the one chosen for playback and those with a name of their own stay.
local function slotFor(list,most,key,label)
    local index=freeSlot(list)
    if index<=most then return index end
    local worst,score
    index=nil
    for i,path in ipairs(list) do
        local own=type(path.name)=="string" and not (path.name:sub(1,#label)==label and path.name:sub(#label+1):match("^ %d+$"))
        if i~=ForeverQOLDB[key.."RouteIndex"] and i~=ForeverQOLDB[key.."PlaybackIndex"] and not own then
            local solid,gaps=ns.RouteFollow.quality(path)
            score=solid-2*gaps
            for _,q in ipairs(path) do if q.label then score=score+200 end end
            if not worst or score<worst then worst,index=score,i end
        end
    end
    return index
end
local function beginAuto(once)
    local id=instance()
    local base=ensure(id)
    if mode or not base or not ForeverQOLDB then return end
    local enabled=ForeverQOLDB[base.."AutoRecord"]
    if not once and (enabled==false or (id==34 and not enabled)) then return end
    open(id,detect(id))
    -- Dungeons that file themselves keep their best eight recordings.
    local index=slotFor(routes,base=="map"..id and 8 or maxRoutes,book,title)
    if not index then
        print("FQ Routes - All "..maxRoutes.." "..title.." slots are full. Clear an unwanted route in Edit to record again.")
        hud:Hide()
        return
    end
    auto={previous=slot,index=index,warnAt=GetTime()+12}
    print("FQ Routes - Recording "..title..". /fqroute follow for playback.")
    r={name=routes[index] and routes[index].name or (title.." "..index)}
    at,undo=1,nil
    switch("record")
    update(nil,.2)
end
function ns.StartStockTest()
    if instance()~=34 or mode or P.gridActive or not ns.DungeonGrid or ns.DungeonGrid.owner() then return end
    source="screen"
    beginAuto(true)
    return mode=="record"
end
-- Refile only the current automatic draft. Never move an earlier run.
local function assignWing(key)
    if not auto or key==book or books[key][1]~=dungeon then return end
    local db=ForeverQOLDB
    local list=db[key.."Routes"] or {{name=books[key][2].." 1"}}
    local n=slotFor(list,maxRoutes,key,books[key][2])
    if not n then if not chosen then print("FQ Routes - Wing full. Still recording "..title) end;return end
    if routes[auto.index]==r then
        routes[auto.index]={name=title.." "..auto.index}
        db[indexKey]=auto.previous
    end
    book,title,indexKey=key,books[key][2],key.."RouteIndex"
    routes=list
    db[key.."Routes"]=routes
    slot=routes[db[indexKey]] and db[indexKey] or 1
    auto.previous,auto.index=slot,n
    r.name=routes[n] and routes[n].name or (title.." "..n)
    if #r>=2 then routes[n]=r;slot=n end
    db[indexKey]=slot
    name:SetText(r.name)
    win.TitleText:SetText(title.."  |  Edit route")
    if report then report.dungeon=title end
    print("FQ Routes - Recording "..title)
end
local function markBoss(who)
    local f=sample()
    who=who or "Boss"
    if #r==0 or #r>=maxPoints or not f or (#r==1 and dist(f,r[1])<2) then return false end
    -- BOSS_KILL and ENCOUNTER_END both report the same kill.
    for i=#r,math.max(1,#r-8),-1 do if r[i].label==who then return true end end
    if dist(f,r[#r])<2 and not r[#r].label then r[#r].label=who;dirty=true
    else append(f,who) end
    cancelStop()
    return true
end
-- The first position of a recording.
local function entered(p)
    if not auto or auto.manual or book~=defaultKey[dungeon] then return end
    doorWing=byDoor(dungeon,p)
    if doorWing then assignWing(doorWing) end
end
ns.RouteEntered=entered
local walk=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_LEAVING_WORLD","LOADING_SCREEN_ENABLED","ZONE_CHANGED","ZONE_CHANGED_NEW_AREA"}) do pcall(walk.RegisterEvent,walk,e) end
walk:SetScript("OnEvent",outside)
local listener=CreateFrame("Frame")
listener:RegisterEvent("PLAYER_ENTERING_WORLD")
listener:RegisterEvent("BOSS_KILL")
listener:RegisterEvent("ZONE_CHANGED")
listener:RegisterEvent("ZONE_CHANGED_INDOORS")
listener:RegisterEvent("ZONE_CHANGED_NEW_AREA")
listener:RegisterEvent("ENCOUNTER_END")
listener:SetScript("OnEvent",function(_,event,id,boss,_,_,success)
    if event=="PLAYER_ENTERING_WORLD" then
        wingSeen,doorWing,chosen=nil,nil,nil
        good,lostAt=nil,nil
        -- Manual recording stays available while a navigation HUD handles entry.
        if not _G.FQArrowLabActive then beginAuto() end
        return
    end
    if not auto or instance()~=dungeon then return end
    if event:find("ZONE_CHANGED",1,true) then
        if book==defaultKey[dungeon] and not auto.manual then assignWing(detect(dungeon)) end
        return
    end
    -- Name every boss on the route and keep recording to the end of the run.
    if event=="ENCOUNTER_END" and (not P.number(success) or success~=1) then return end
    local who=(not issecretvalue or not issecretvalue(boss)) and type(boss)=="string" and boss:gsub("|",""):sub(1,24) or nil
    local before,tag=#r,r[#r] and r[#r].label
    if markBoss(who~="" and who or nil) then
        if #r==before and (r[#r].label or "")==(tag or "") then return end
        print("FQ Routes - Marked "..(who or "boss").." at point "..#r..".")
    elseif event=="ENCOUNTER_END" and mode=="record" then lateBoss={who=who or "Boss",point=#r,before=walked};walked=0 end
end)
-- What the boss screen and its arrow need from the recorder.
ns.RouteBook={
    here=instance,
    known=function(id) return ensure(id)~=nil end,
    -- The player said which wing it is, or takes that back with nothing.
    choose=function(key)
        chosen=key and books[key] and key or nil
        wingSeen=chosen
        if chosen and dungeon==instance() then assignWing(chosen) end
    end,
    -- Both sides of Stratholme are connected inside, so look again at every position.
    at=function(f)
        if instance()~=329 then return end
        local side=byDoor(329,f)
        -- Festival Lane belongs to the living side, but is also visited from the undead
        -- one, for Hearthsinger Forresten. Only further on is it another run.
        if side=="living" and (doorWing or entry())=="undead" and f.y<-3300 and f.x>3600 then side="undead" end
        doorWing=side
        local r=strat()
        if r then r.side=doorWing end
    end,
    -- Which wing you are in, or nothing while that is unclear.
    wing=function()
        local id=instance()
        if not id or not defaultKey[id] then return end
        if id==329 and not doorWing then doorWing=entry() end
        -- Most rooms have no name that tells the wing, so keep the last one seen.
        local key=detect(id)
        if key==defaultKey[id] then key=wingSeen or mode and dungeon==id and book or key end
        wingSeen=key~=defaultKey[id] and books[key] and books[key][1]==id and key or nil
        -- Both halves of Blackrock Spire start at the same door. A raid goes up.
        if not wingSeen and id==229 and P.read(IsInRaid)==true then return "ubrs" end
        return wingSeen
    end,
    -- Looking down more than this leaves no marker to work with.
    steep=function()
        local e=ns.DungeonGrid
        local t=e and e.track
        if not (t and t.on and t.pitch and t.pitch<-.9) then return end
        return Arrow.isOpen() and Arrow.steep() and "Click the arrow to level the camera" or "Tilt the camera up a little"
    end,
    -- Another marker on the map keeps the recorder from reading its own.
    blocked=function()
        local e=ns.DungeonGrid
        if not mode or not e or not e.route or e.live then return end
        if e.reason=="Other map pin" or e.reason=="Other tracking" then return "Another map marker is tracked"
        elseif e.reason=="Quest tracked" then return "A quest is tracked"
        elseif e.reason=="Waypoint placed" then return "A waypoint is set" end
    end,
    -- The boss screen can ask before the recorder has seen the dungeon.
    name=function(id)
        local key=ensure(id)
        return key and books[key][2] or "Dungeon"
    end,
    -- The name with the side or wing, where the dungeon has those.
    side=function(id)
        local w=(id==329 or id==429 or id==189) and ns.RouteBook.wing()
        return w and (books[w][2]:gsub("^Stratholme","Strat"):gsub("^Scarlet Monastery","SM")) or nil
    end,
    recordings=function(id)
        local out,keys,current={},{},nil
        for key,entry in pairs(books) do if entry[1]==id then keys[#keys+1]=key end end
        table.sort(keys)
        for _,key in ipairs(keys) do
            local list=ForeverQOLDB[key.."Routes"]
            for _,path in ipairs(type(list)=="table" and list or {}) do
                if type(path)=="table" and #path>1 then out[#out+1]=path;if path==r then current=true end end
            end
        end
        if mode=="record" and dungeon==id and not current and #r>1 then out[#out+1]=r end
        -- The ready-made route comes last, so its boss spots win.
        local made=ns.RoutePaths and ns.RoutePaths[id]
        while made do
            for _,link in ipairs(made.links) do out[#out+1]=link end
            out[#out+1]=made
            made=made.more
        end
        return out,mode=="record" and dungeon==id and r or nil
    end,
    -- Keep recording while the arrow leads. Without recording, only track.
    hold=function(id)
        if mode=="record" and dungeon==id then return true end
        if mode then switch(nil) end
        beginAuto()
        if mode then return true end
        open(id,detect(id))
        r={name="Boss route"};at,undo,tourOnly=1,nil,true
        switch("follow")
        return true
    end,
    release=function()
        if not tourOnly then return end
        tourOnly=nil
        if mode=="follow" then switch(nil) end
        selectRoute(slot)
        hud:Hide()
    end,
    -- Text, whether it is a problem, and the light: ok, wait, bad or off.
    status=function()
        if mode then
            local light,note=tracker()
            return note,light=="bad",light
        else
            local log=ns.DungeonLog
            if log and log.on() then return "Combat log on, run is saved",false end
            if log and ForeverQOLDB.dungeonLog then return "Combat log is off. Click to start",true end
            return "Not recording. Click to open",false
        end
    end,
    -- Points saved of this run, or nothing when it is not being recorded.
    recorded=function() return mode=="record" and #r or nil end,
    controls=function()
        local id=instance()
        if not id or not defaultKey[id] then return end
        if mode~="record" and ns.DungeonLog and ForeverQOLDB.dungeonLog and not ns.DungeonLog.on() then ns.DungeonLog.update();return end
        if ns.RouteBook.blocked() then
            if InCombatLockdown() then print("FQ Routes - Clear it after the fight.");return end
            if C_SuperTrack.ClearAllSuperTracked then pcall(C_SuperTrack.ClearAllSuperTracked)
            else
                pcall(C_SuperTrack.ClearSuperTrackedMapPin)
                pcall(C_SuperTrack.SetSuperTrackedQuestID,0)
            end
            if ns.DungeonGrid.reason=="Waypoint placed" and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
            return
        end
    end,
}
routeCommand=function(cmd)
    local here=instance()
    local code,action=cmd:match("^(%S+)%s*(.*)$")
    if not books[code] then code,action=nil,cmd end
    local setting=cmd:match("^arrow%s*(.*)$")
    if setting then Arrow.option(setting);return end
    if cmd=="bosses" and ns.DungeonPanel then
        ns.DungeonPanel.toggle();return
    end
    local size=tonumber(cmd:match("^bosses%s+([%d%.]+)$"))
    if size and ns.DungeonPanel then ns.DungeonPanel.resize(size);print("FQ Routes - Boss screen size "..size);return end
    local shade=tonumber(cmd:match("^opacity%s+(%d+)%%?$"))
    if shade and ns.DungeonPanel then ns.DungeonPanel.opacity(shade/100);print("FQ Routes - Boss screen background "..math.min(100,shade).."%");return end
    if cmd=="settings" and ForeverQOLOpenSettings then ForeverQOLOpenSettings("Dungeons");return end
    if (cmd=="skip" or cmd=="run") and ns.DungeonTour then
        local T,here=ns.DungeonTour,instance()
        if not here or (cmd=="run" and not T.ask(true)) or (cmd=="skip" and not T.hasRuns(here)) then print("FQ Routes - Only LBRS, UBRS, Scholomance, the Sunken Temple and Zul'Farrak have a run to choose.");return end
        if cmd=="run" then return end
        local on=not T.skipRun(here)
        T.choose(here,on and "skip" or here==229 and "ubrs" or "full")
        T.start()
        print(on and "FQ Routes - Skip run on."..(here==229 and " The jump needs a Hunter with Aspect of the Pack." or "") or "FQ Routes - Skip run off, back to the full clear.")
        return
    end
    if cmd=="go" and ns.DungeonTour then ns.DungeonTour.start();return end
    if (cmd=="log on" or cmd=="log off") and ns.DungeonLog then
        ns.DungeonLog.set(cmd=="log on")
        print("FQ Routes - Combat log in dungeons starts by itself: "..(cmd=="log on" and "on" or "off"))
        return
    end
    if cmd=="help" then
        print("FQ Routes - /fqroute bosses for the boss screen, /fqroute go to follow the boss route, /fqroute arrow 1.2 or bosses 0.9 to resize, /fqroute opacity 40 for the boss screen background.")
        print("FQ Routes - /fqroute settings for every option of the arrow and the boss screen, with a preview.")
        print("FQ Routes - /fqroute run asks again which run it is, in Blackrock Spire, Scholomance, the Sunken Temple and Zul'Farrak. /fqroute skip switches the skip run on or off.")
        print("FQ Routes - /fqroute log on starts the combat log in every dungeon.")
        print("FQ Routes - /fqroute follow, stop, auto on or auto off. Use /fqrouteinfo last for reports.")
        print("Use /fqroute stock list or /fqroute stock follow 3 to remember a playback route.")
        print("Select a library with /fqroute followed by st, stock, dme, dmw, dmn, brd, lbrs, ubrs, mara, blackmaw, shaper, living, undead, scholo, smgy, smlib, smarm or smcath.")
        print("Shared entrances use dm, brs or strat. Example /fqroute dme follow.")
        return
    end
    local selected=hud and hud:IsShown() and dungeon==here and book
    if cmd=="" and here and ns.DungeonPanel then ns.DungeonPanel.toggle();return end
    local key=code or (mode and book) or selected or (here and detect(here))
    if not key and action:match("^auto") then print("FQ Routes - Specify a dungeon, e.g. /fqroute dm auto off.");return end
    key=key or "strat"
    local id=books[key][1]
    local setting=defaultKey[id].."AutoRecord"
    if action=="auto" or action=="auto off" or action=="auto on" then
        if action=="auto off" then
            ForeverQOLDB[setting]=false
            if auto and dungeon==id then switch(nil);hud:Hide() end
        elseif action=="auto on" then
            ForeverQOLDB[setting]=true
            if here==id then beginAuto() end
        end
        print("FQ Routes - "..books[defaultKey[id]][2].." automatic recording "..((ForeverQOLDB[setting]==false or (id==34 and not ForeverQOLDB[setting])) and "off" or "on"))
        return
    end
    if action=="stop" then
        if mode and id==dungeon then switch(nil) end
        return
    end
    local requested=action:match("^follow%s+(%d+)$")
    if action=="list" or action=="follow" or requested then
        local list=ForeverQOLDB[key.."Routes"] or {}
        local preference=key.."PlaybackIndex"
        local remembered=ForeverQOLDB[preference]
        -- Without a choice, use the recording with the most measured ground.
        local bestIndex,bestScore
        for i,path in ipairs(list) do
            if #path>1 and not (auto and path==r) then
                local solid,gaps=ns.RouteFollow.quality(path)
                if not bestScore or solid-2*gaps>bestScore then bestIndex,bestScore=i,solid-2*gaps end
            end
        end
        local index=tonumber(requested) or (remembered and list[remembered] and #list[remembered]>1 and remembered) or bestIndex or 1
        local function describe()
            print("FQ Routes - "..books[key][2].." | /fqroute "..key.." follow <number>")
            for i,path in ipairs(list) do
                local tag=auto and path==r and " (recording)" or i==remembered and " (playback)" or ""
                local solid,gaps=ns.RouteFollow.quality(path)
                print(("#%d %s - %.0f yd recorded, %.0f yd missing%s"):format(i,path.name or "",solid,gaps,tag))
            end
        end
        if action=="list" then describe();return end
        if here~=id then print("FQ Routes - Enter "..books[key][2].." first.");return end
        if mode and not auto then print("FQ Routes - Stop the active route first.");return end
        local path=list[index]
        if not path or #path<2 or (auto and path==r) then
            print("FQ Routes - Route unavailable. Choose a saved route.");describe();return
        end
        if not requested and not remembered and #path==2 then
            for _,other in ipairs(list) do
                if #other>2 and not (auto and other==r) then
                    print("FQ Routes - Only two points selected. Choose a route number.")
                    describe();return
                end
            end
        end
        if auto then switch(nil) end
        if requested then ForeverQOLDB[preference]=index end
        open(id,key);selectRoute(index);switch("follow");update(nil,.2)
        return
    elseif action:match("^follow%s") then
        print("FQ Routes - Use /fqroute "..key.." follow <number>");return
    end
    if auto and code and id==dungeon then
        assignWing(key)
        auto.manual=book==key
        return
    end
    return routeCommand(key.." list")
end
SlashCmdList.FOREVERQOLSCHOLO=function(msg)
    local cmd=(msg or ""):lower():match("^%s*(.-)%s*$")
    if cmd=="auto off" or cmd=="auto on" or cmd=="auto" then return routeCommand("scholo "..cmd) end
    if cmd=="markboss" then
        if mode~="record" or dungeon~=289 then print("FQ Routes - Record in Scholomance first.");return end
        if markBoss() then print("FQ Routes - Boss marked at point "..#r..".")
        else print("FQ Routes - Need a live position beyond the start and space for the boss.") end
        return
    end
    if cmd~="boss" and cmd~="boss end" and not cmd:match("^boss %d+$") then return routeCommand("scholo list") end
    if auto and dungeon~=289 then print("FQ Routes - Stop the current route first.");return end
    if auto then
        -- Follow the previously selected run, never today's unfinished draft.
        local previous=auto.previous
        local path=routes[previous]
        local limit=cmd=="boss end" and #path or tonumber(cmd:match("%d+$")) or bossPoint(path)
        if not limit or limit<2 or not path[limit] or path==r then
            print("FQ Routes - No matching previous route. Auto recording continues.");return
        end
        switch(nil)
        selectRoute(previous)
    end
    if mode then print("FQ Routes - Stop the current route first.");return end
    open(289)
    local limit=cmd=="boss end" and #r or tonumber(cmd:match("%d+$")) or bossPoint(r)
    if #r<2 then print("FQ Routes - Select a recording with at least two points.");return end
    if not limit or limit<2 or not r[limit] then
        print("FQ Routes - No boss point. If the run ends at the boss, use /fqscho boss end.")
        return
    end
    print(("FQ Routes - %s through point %d"):format(r.name,limit))
    switch("follow",limit)
    update(nil,.2)
end

SLASH_FOREVERQOLSTRATREPLAY1="/fqstrat"
SlashCmdList.FOREVERQOLSTRATREPLAY=function()
    if not win then build() end
    if mode then return end
    open(329)
    local index,why=joinedRoute()
    if not index then print("FQ Routes - "..tostring(why));return end
    selectRoute(index)
    switch("follow")
    update(nil,.2)
end

SLASH_FOREVERQOLROUTEINFO1="/fqrouteinfo"
SlashCmdList.FOREVERQOLROUTEINFO=function(msg)
    local arg=(msg or ""):lower():match("^%s*(.-)%s*$")
    local history=ForeverQOLDB.routeDiagnostics or {}
    if arg=="last" or tonumber(arg) or (not mode and history[1]) then
        showReport(history[tonumber(arg) or 1]);return
    end
    local tracker=ns.DungeonGrid
    if tracker and tracker.pull then
        local c=tracker.pull
        print(("Combat %s | pins %d | usable %d | edge %d | fixes %d | %s"):format(
            tracker.inPull and "now" or "last",c.pins,c.usable,c.edges,c.fixes,c.stop or "no block observed"))
    end
    if not mode then print("FQ Routes - idle");return end
    local f,reason=sample()
    local e=ns.DungeonGrid
    print(("FQ Routes - %s / %s / %s / %d points"):format(title,mode,f and f.provider or reason,#r))
    if f then print(("XYZ %.2f %.2f %.2f | age %.2fs"):format(f.x,f.y,f.z,f.age)) end
    if e and e.route then
        local s=e.screen or e.screenFailure
        if s then
            print(("Screen | usable %d | edge %d | rejected %d | recent %d | fixes %d"):format(s.seen,s.edges,s.bad,s.count,s.fixes))
            print(("Bottom %d | assisted fixes %d / %d tries"):format(s.bottom,s.hybrid,s.attempts))
            print(("Last %s | %s | pin %s"):format(s.last or "-",s.why,tostring(e.owner() or "none")))
            print(("View | inliers %d | replacements %d | last %s"):format(s.inliers or 0,s.rotated or 0,s.lastFit or "-"))
            print(("Guided probes %d | direction conflicts %d"):format(s.guided or 0,s.conflicts or 0))
            if not e.live then
                local rays={}
                for id,o in pairs(s.pool) do rays[#rays+1]=("%d %.3f,%.3f"):format(id,o.u,o.v) end
                if #rays>0 then print("Marker rays | "..table.concat(rays," / ")) end
            end
            if s.fit then print(("Last fit %.3f mrad | spread %.2f yd"):format(s.fit,s.spread)) end
            if e.stalled then print("Pin released. Level camera and try /fqroute screen") end
            return
        end
        local results={}
        for _,a in ipairs(P.surveyMath.anchors) do
            results[#results+1]=a[1].."="..(e.reasonsByPin[a[1]] or "-")
        end
        print("Ranges  "..table.concat(results,"  "))
        print(("Immediate %s (%d used) | marker %s | readable %d | moved %d"):format(
            e.immediate or "-",e.instantReads,e.marker,e.visible,e.moves))
        if e.stalled then print("Pin released. /fqroute retry") end
        print(("FQ session | reads %d | fixes %d | rejects %d | last %s | pin %s"):format(
            e.reads,e.fixes,e.rejected or 0,e.lastReject or "-",tostring(e.owner() or "none")))
    end
end

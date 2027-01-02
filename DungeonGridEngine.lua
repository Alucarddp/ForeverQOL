-- Shared landmark tracker for Stockade diagnostics and personal routes. No shared tracker snapshots are restored.
local _,ns=...
local P=ns.DungeonPosition
local M=P.surveyMath
local E={log={},reasons={},reads=0,fixes=0,drops=0,need=2,frame=0,good=0,bad=0}
ns.DungeonGrid=E
local owned,index,before,switched,instant
local nodes
local byID={}
local ranges,times,rates={},{},{}
local activeCapture
local captureLimit=40000

function E.stopCapture(now,reason)
    local run=activeCapture
    if not run then return end
    activeCapture=nil
    run.duration=now-run.started
    run.endReason=reason
    if #run.fixes>0 then ForeverQOLStockadeCapture=run end
    return run
end

function E.startCapture(now)
    if activeCapture then return end
    local _,_,_,_,_,_,_,id=GetInstanceInfo()
    if not E.enabled or not P.number(id) or id~=34 then return end
    local _,build=GetBuildInfo()
    activeCapture={schema=1,frame="FQOL/grid-v1/34",instance=34,units="yards",build=build,
        created=time(),started=now,ranges={},fixes={},events={},count=0}
    return activeCapture
end

function E.capture() return activeCapture end

local function record(now,stream,row)
    local run=activeCapture
    if not run then return end
    local rows=run[stream]
    rows[#rows+1]=row
    run.count=run.count+1
    if run.count>=captureLimit then E.stopCapture(now,"sample limit reached") end
end

local function public(v) return not issecretvalue or not issecretvalue(v) end
local function note(now,msg)
    local i=(E.serial or 0)+1
    E.serial=i;E.log[(i-1)%1200+1]=string.format("%.3f\t%s",now,msg)
end
local function reject(now,msg)
    E.reasons[msg]=(E.reasons[msg] or 0)+1;E.rejected=(E.rejected or 0)+1;E.lastReject=msg;note(now,"reject "..msg)
    if activeCapture then record(now,"events",string.format("%.3f\treject\t%s",now,msg)) end
end
local function invalidate(now,why)
    if E.live then
        E.drops=E.drops+1
        if activeCapture then record(now,"events",string.format("%.3f\tgap\t%d\t%s",now,E.segment,why)) end
    end
    E.live=false
end
-- Inside a dungeon a tracked flight point is always one of our own. The game can
-- report the previous one for a moment, which must not pass for a foreign pin.
local function ours(kind,id)
    if not nodes then
        nodes={}
        for _,a in ipairs(ns.RouteScreen and ns.RouteScreen.geometry.anchors or {}) do nodes[a[1]]=true;byID[a[1]]=a end
    end
    return kind==Enum.SuperTrackingMapPinType.TaxiNode and nodes[id]==true
end
-- Another addon's dungeon map may be stepping through the same markers. Two
-- addons switching one pin leave both without a reading, so let the other one
-- lead and read whichever marker it has just chosen.
local function contested(now,pin)
    if pin==nil or pin==E.beforePin then return end
    if not E.contestAt or now-E.contestAt>2 then E.contestAt,E.contests=now,0 end
    E.contests=E.contests+1
    if E.contests>=5 then E.passive,E.passivePin,E.contestAt=true,nil,nil end
end
local function release()
    if E.passive then owned=nil;return end
    if not owned or InCombatLockdown() then return end
    local st=C_SuperTrack
    local k,id=st.GetSuperTrackedMapPin()
    if not public(k) or not public(id) then return end
    if k==Enum.SuperTrackingMapPinType.TaxiNode and (id==owned or E.route and ours(k,id)) then st.ClearSuperTrackedMapPin() end
    owned=nil
end
function E.suspend(now,why)
    if ns.RouteCal and E.route then ns.RouteCal.cancel(why) end
    if E.reason==why and not E.started and not owned and not E.live then
        P.gridActive=E.enabled
        return
    end
    E.screen=nil
    invalidate(now,why)
    if why~=E.reason then note(now,why) end
    E.reason=why;E.started=nil;E.lastMotion=nil;index=nil;ranges={};times={};rates={}
    release()
    P.gridActive=E.enabled or owned~=nil
end
function E.owner() return owned end
-- The game has one marker, and a tracked quest or a waypoint holds on to it. Neither
-- leads anywhere inside a dungeon. So they give it up for the time being, and get it
-- back outside. Kept with the settings, because a /reload must not lose them.
local tries,triedAt,told=0,0,nil
function E.lends() return not ForeverQOLDB or ForeverQOLDB.freeMarker~=false end
local function borrow(now,quest)
    local db,st=ForeverQOLDB,C_SuperTrack
    if not db or not E.lends() or InCombatLockdown() or now-triedAt<.5 then return end
    -- Something keeps putting it back: leave it, the red light says what is wrong.
    if now-triedAt>20 then tries=0 end
    if tries>=6 then return end
    local id=quest and quest~=0 and quest or nil
    local give=id and st.SetSuperTrackedQuestID or not id and st.SetSuperTrackedUserWaypoint
    if not give then return end
    tries,triedAt=tries+1,now
    if type(db.lentMarker)~="table" then db.lentMarker={} end
    if id then db.lentMarker.quest=db.lentMarker.quest or id else db.lentMarker.way=true end
    pcall(give,id and 0 or false)
    if not told then
        told=true
        print("FQ Routes - Your "..(id and "quest" or "waypoint").." is not tracked on the map in here, because the arrow needs that marker. It comes back when you leave. The quest itself stays as it is.")
    end
end
local giveBack
function giveBack()
    local lent=ForeverQOLDB and ForeverQOLDB.lentMarker
    if type(lent)~="table" or not IsInInstance or P.read(IsInInstance)~=false then return end
    -- Still letting go of the marker itself.
    if owned or InCombatLockdown() then C_Timer.After(5,giveBack);return end
    ForeverQOLDB.lentMarker,told=nil,nil
    local st=C_SuperTrack
    local top=st.GetHighestPrioritySuperTrackingType()
    -- Something else was picked meanwhile: that one stays.
    if not public(top) or top~=nil then return end
    if lent.way and st.SetSuperTrackedUserWaypoint and P.read(C_Map.HasUserWaypoint)==true then pcall(st.SetSuperTrackedUserWaypoint,true)
    elseif P.number(lent.quest) and C_QuestLog and C_QuestLog.IsOnQuest and P.read(C_QuestLog.IsOnQuest,lent.quest)==true then pcall(st.SetSuperTrackedQuestID,lent.quest) end
end
local outside=CreateFrame("Frame")
outside:RegisterEvent("PLAYER_ENTERING_WORLD");outside:RegisterEvent("PLAYER_REGEN_ENABLED")
outside:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_ENTERING_WORLD" then E.unveil() end
    if ForeverQOLDB and ForeverQOLDB.lentMarker then C_Timer.After(3,giveBack) end
end)
-- Damped Gauss-Newton on unsquared ranges; same observations as the baseline.
local function refine(x,y,z,observations)
    local err
    for iter=1,5 do
        local m={{.000001,0,0,0},{0,.000001,0,0},{0,0,.000001,0}}
        err=0
        for i,a in ipairs(M.anchors) do
            local v={x-a[2],y-a[3],z-a[4]}
            local length=math.sqrt(v[1]^2+v[2]^2+v[3]^2)
            if length<.001 then return end
            local r=observations[i]-length;err=err+r*r
            for j=1,3 do v[j]=v[j]/length end
            for j=1,3 do
                for k=1,3 do m[j][k]=m[j][k]+v[j]*v[k] end
                m[j][4]=m[j][4]+v[j]*r
            end
        end
        if iter<5 then local dx,dy,dz=M.system(m);if not dx then return end;x,y,z=x+dx,y+dy,z+dz end
    end
    return x,y,z,math.sqrt(err/#M.anchors)
end
local function calculate(now)
    local earliest=now
    for i=1,#M.anchors do
        if not times[i] then return end
        earliest=math.min(earliest,times[i])
    end
    if now-earliest>1.25 then reject(now,"aged anchor");return end
    -- Bring asynchronous ranges to one common epoch using measured range rate.
    -- Both solvers see exactly the same inputs; the export retains untouched reads.
    local t=0;for _,v in ipairs(times) do t=t+v end;t=t/#times
    -- Interpolate between two measured ranges per landmark while moving.
    -- Use the oldest current reading as the one time all five pairs cover.
    if E.route then
        t=earliest
        if now-t>.55 then return end
        for i=1,#M.anchors do
            if not rates[i] then return end
        end
    end
    local observations={}
    for i,value in ipairs(ranges) do observations[i]=value+(rates[i] or 0)*(t-times[i]) end
    local x,y,z,r=M.solve(observations)
    if not P.number(x) or not P.number(y) or not P.number(z) or not P.number(r) or r>8 then reject(now,"linear residual");return end
    local a,b,c,d=refine(x,y,z,observations)
    if E.route then
        if not P.number(a) or not P.number(b) or not P.number(c) or not P.number(d) or d>1 then
            reject(now,"inconsistent ranges");return
        end
        x,y,z,r=a,b,c,d
    end
    local old=E.raw
    if E.live and old and math.sqrt((x-old.x)^2+(y-old.y)^2)>5+20*(t-old.t) then reject(now,"implausible jump");return end
    -- Sharp turns between samples can exaggerate altitude with distant landmarks.
    if E.route and E.live and old and math.abs(z-old.z)>.4+10*(t-old.t) then
        reject(now,"elevation jump");return
    end
    if not E.live then E.segment=(E.segment or 0)+1 end
    local f={x=x,y=y,z=z,r=r,t=t,segment=E.segment}
    local prev=E.lastMotion
    if not E.live or not prev then E.lastMotion=f
    elseif t-prev.t>=.5 then
        local dx,dy=x-prev.x,y-prev.y
        f.speed=math.sqrt(dx*dx+dy*dy)/(t-prev.t)
        if dx*dx+dy*dy>=2.25 then f.heading=math.deg(math.atan2(dy,dx)) end
        E.lastMotion=f
    else f.speed=old.speed;f.heading=old.heading end
    E.raw=f;E.live=true;E.fixes=E.fixes+1
    if activeCapture and earliest>=activeCapture.started then
        record(now,"fixes",string.format("%.3f\t%.3f\t%d\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f",
            now,t,E.segment,x,y,z,r,now-earliest))
    end
    if not E.acquired then E.acquired=now-E.started end
    note(now,string.format("fix %d epoch %.3f linear %.3f %.3f %.3f rms %.3f iterative %s %s %s rms %s",E.fixes,t,x,y,z,r,tostring(a),tostring(b),tostring(c),tostring(d)))
end
local function distance()
    local ok,value=pcall(C_Navigation.GetDistance)
    if not ok then return nil,"error" end
    if not public(value) then return nil,"restricted" end
    if value==nil then return nil,"missing" end
    if not P.number(value) or value<0 then return nil,"invalid" end
    if value==0 then return nil,"zero" end
    return value
end
local function markerStatus()
    local nav=C_Navigation
    if not nav.GetFrame then return "no frame API" end
    local frame=P.read(nav.GetFrame)
    if not frame then return "no frame" end
    if P.read(frame.IsAnchoringRestricted,frame) then return "restricted" end
    if P.read(nav.HasValidScreenPosition)~=true then return "no screen point" end
    local ok,x,y=pcall(frame.GetCenter,frame)
    if not ok or not P.number(x) or not P.number(y) then return "unreadable" end
    return P.read(nav.WasClampedToScreen) and "edge" or "visible",x,y
end
local function miss(now,reason)
    E.reasonsByPin[owned]=reason
    E.misses=E.misses+1
    local ok,status,x,y=pcall(markerStatus)
    E.marker=ok and status or "error"
    if x then
        E.visible=E.visible+1
        if E.px and (math.abs(x-E.px)+math.abs(y-E.py)>1) then E.moves=E.moves+1 end
        E.px,E.py=x,y
    end
    if E.misses>=#M.anchors*2 then
        E.stalled=true
        E.suspend(now,"No ranges - /fqrouteinfo")
        return true
    end
end
-- Keep the last pull's measurements available after combat ends.
function E.combatBegin()
    if not E.route or not E.useScreen or E.inPull then return end
    if ns.RouteCal then ns.RouteCal.cancel("combat") end
    E.inPull=true
    E.pull={pins=0,usable=0,fixes=0,edges=0,blocked=0}
    if E.track and E.track.on then return end
    invalidate(GetTime(),"combat start")
    E.lastMotion=nil
    if E.screen then E.screen.pool={};E.screen.rear={};E.screen.pending=nil;E.screen.count=0 end
end
function E.combatEnd()
    if not E.inPull then return end
    E.inPull=nil
    if E.pull.stop or not E.enabled then E.suspend(GetTime(),"recovering") end
end
function E.haltPull(why)
    if not E.inPull or E.pull.stop then return end
    E.pull.stop=why
    if ns.RouteBlocked then ns.RouteBlocked(why) end
    E.pull.blocked=E.pull.blocked+1
    E.screenFailure=E.screen
    E.suspend(GetTime(),why)
end
-- In combat the game hides the running speed, but it still tells when the
-- player starts and stops. Standing still is worth the most: the position
-- cannot have changed, so every marker makes it better.
local walking,proven
do
    local feet=CreateFrame("Frame")
    feet:RegisterEvent("PLAYER_STARTED_MOVING")
    feet:RegisterEvent("PLAYER_STOPPED_MOVING")
    feet:SetScript("OnEvent",function(_,event)
        walking=event=="PLAYER_STARTED_MOVING"
        -- Only rely on this once it has been seen to work in a fight.
        if InCombatLockdown() then proven=true end
    end)
end
local function speedNow()
    local v=P.read(GetUnitSpeed,"player")
    if P.number(v) then
        walking=v>0
        if v>8 and P.read(IsMounted)==true then E.ride=v end
        return v
    end
    if proven and walking==false then return 0 end
    -- Riding through a fight goes as fast as before it. On foot he steps back and
    -- aside too much for that: there the markers alone do better.
    if walking and E.ride and P.read(IsMounted)==true then return nil,E.ride end
end
function ns.RouteWalking() return walking end
-- The marker needs a few frames to reach its new place, how many depends on the
-- computer. Measure it: was it there already after E.need frames? Only when that
-- was so ten times running are readings taken that early.
local function center()
    local frame=P.read(C_Navigation.GetFrame)
    if not frame then return end
    local ok,x,y=pcall(frame.GetCenter,frame)
    if ok and P.number(x) and P.number(y) then return x,y end
end
local function settled()
    local t=E.test
    E.test=nil
    local x,y=center()
    if not x or not t.x1 or math.abs(x-t.x)+math.abs(y-t.y)<12 then return end
    if math.abs(x-t.x1)+math.abs(y-t.y1)<1 then
        E.good=E.good+1
        if E.good>=10 then E.fast,E.bad=true,0 end
    elseif math.abs(t.x1-t.x)+math.abs(t.y1-t.y)<3 then
        E.good,E.bad,E.fast=0,E.bad+1,nil
        if E.bad>=3 and E.need<9 then E.need,E.bad=E.need+1,0 end
    end
end
local function screenTick(now,st,taxi)
    local L=ns.RouteScreen
    local s=E.screen
    local T=ns.RouteTrack
    if not s then
        s=L.new(E.route);E.screen=s;s.start=now
        if T then
            -- A map or a quest pin interrupts tracking. Pick up near the last spot.
            local t=E.track
            if not t or t.id~=E.route or not T.resume(t,now) then E.track=T.new(E.route) end
        end
    end
    local trk=T and E.track
    local zoom=P.read(GetCameraZoom)
    if not P.number(zoom) or zoom<0 or zoom>100 then zoom=nil end
    if trk then
        local speed,usual=speedNow()
        T.predict(trk,now,speed,P.read(IsMouselooking) and true or false,zoom,usual)
        -- The floor of the ready-made route saves a marker or two, and shows
        -- when a low ceiling has pushed the camera in.
        local G=ns.RouteGraph
        if T.fall then
            T.fall(trk,P.read(IsFalling)==true,now,G and G.floors and function(x,y) return G.floors(E.route,x,y) end,G and G.drops and G.drops(E.route))
        end
        if G and G.floors and trk.on and now-(trk.floorAt or 0)>.25 then
            trk.floorAt=now
            local floors=G.floors(E.route,trk.x,trk.y)
            if floors then T.stand(trk,floors,P.read(IsFalling)==true) end
        end
    end
    if E.live and now-E.raw.t>.55 then invalidate(now,"screen fix expired") end
    local cal=(E.route==429 or E.route==34) and ns.RouteCal
    if cal then cal.check(s,now,E) end
    if E.passive then s.anchor=E.readNow end
    if s.anchor then
        -- A turning or walking player needs more readings than one who stands.
        E.quick=E.fast and trk and not s.blind and not E.test and (not trk.on or trk.turning>0 or trk.settle~=nil or trk.going or T.error(trk)>2) and true or false
        if not E.passive and now-switched<.035 and not (E.quick and now-switched>=.018 and E.frame-(E.frameAt or 0)>=E.need) then return end
        if E.test then settled() end
        local f
        if cal and cal.scanning(s) then
            f=cal.observe(s,now)
        elseif s.blind then
            -- Nobody knows yet where this dungeon lies on the world map.
            local u,v=L.geometry.read(s)
            s.turn,s.usedRear,s.rearFit,s.why=false,false,nil,"Locating dungeon"
            if u then s.seen=s.seen+1;s.last="visible" else s.last=v;if v=="edge" then s.edges=s.edges+1 end end
            local speed=P.read(GetUnitSpeed,"player")
            T.scanSee(trk,s.anchor,u,u and v,now,P.number(speed) and speed or nil,zoom)
            s.count=trk.scan and trk.scan.n or 0
            local p=zoom and T.scanSolve(trk)
            if p then
                T.learn(E.route,p.x,p.y,p.z)
                s.seed,s.pool,s.rear=nil,{},{}
                T.start(trk,p,now,zoom)
                E.found,E.fixAt=true,now
            end
        else
            f=L.observe(s,s.anchor,now)
            if trk and zoom then
                if f then E.fixAt=now end
                if not trk.on then T.search(trk,now,zoom) end
                if trk.on then
                    local rear=s.last=="edge" and s.rear[s.anchor[1]]
                    if s.last=="visible" and math.abs(s.u)<.76 then T.see(trk,s.anchor,s.u,s.v,now)
                    elseif rear then T.see(trk,s.anchor,rear.b,nil,now)
                    elseif s.last=="edge" and s.sy and s.focal and math.abs(s.sy*s.height-s.height+T.LOW)<.4 and s.sx>.03 and s.sx<.97 then
                        T.low=T.LOW/s.focal
                        T.see(trk,s.anchor,(s.sx-.5)*s.width/((s.sy-.5)*s.height+T.LOW),nil,now,true)
                    end
                end
                if f then T.check(trk,{x=f.x,y=f.y,z=f.z,yaw=s.yawHint,pitch=s.pitchHint,spread=f.r},now,zoom) end
                local unsure
                f,unsure,E.rough=T.fix(trk,now)
                if f then
                    s.why,s.spread,E.fixAt,E.ever="Live",f.r,now,true
                    -- Remember a newly found dungeon once tracking confirms it.
                    if E.found and trk.seen>60 and ForeverQOLDB then
                        E.found=nil
                        if type(ForeverQOLDB.routeOrigins)~="table" then ForeverQOLDB.routeOrigins={} end
                        ForeverQOLDB.routeOrigins[E.route]={math.floor(f.x),math.floor(f.y),math.floor(f.z)}
                    end
                end
            elseif s.turn then invalidate(now,"camera turn");E.lastMotion=nil end
        end
        if ns.RouteReading then ns.RouteReading(s,f,E.inPull,now) end
        if E.inPull then
            if s.last=="restricted" then return E.haltPull("Restricted marker") end
            if s.last=="visible" then E.pull.usable=E.pull.usable+1 end
            if s.last=="edge" then E.pull.edges=E.pull.edges+1 end
            if f then E.pull.fixes=E.pull.fixes+1 end
        end
        if f then
            local prev=E.lastMotion
            if not E.live or not prev or f.t-prev.t>=.35 then
                if prev and E.live then f.speed=math.sqrt((f.x-prev.x)^2+(f.y-prev.y)^2)/(f.t-prev.t) end
                E.lastMotion=f
            else f.speed=E.raw.speed end
            E.live,E.raw,E.fixes=true,f,E.fixes+1
        end
    end
    if now-s.start>12 and s.seen==0 and s.edges==0 then
        if E.inPull then return E.haltPull("No combat markers") end
        E.screenFailure=s
        E.stalled=true
        E.suspend(now,"No screen points")
        return
    end
    -- Locate the dungeon when it is new, or when its known place never fits.
    if trk then
        E.fixAt=E.fixAt or now
        local lost=now-E.fixAt
        local blind=not T.known(E.route) or not E.ever and lost>40 and lost%40<20 and not (cal and cal.scanning(s))
        if blind~=(s.blind or false) then s.blind=blind;T.scanReset(trk) end
    end
    if E.passive then s.anchor=nil;return end
    E.beforePin=owned
    E.frameAt=E.frame
    E.turnAt=(E.turnAt or 0)+1
    -- Standing with the camera at rest: time how fast the marker follows.
    if trk and trk.on and trk.turning==0 and not trk.settle and not trk.going and not P.read(IsMouselooking) and (not E.quick or E.turnAt%8==0) then
        local x,y=center()
        E.test=x and {x=x,y=y} or nil
    else E.test=nil end
    s.anchor=s.blind and T.scanNext(trk) or (cal and cal.next(s)) or (trk and s.limitX and T.next(trk,math.min(s.limitX,.76),s.limitY)) or L.next(s)
    switched=now
    if E.inPull then
        local ok=pcall(st.SetSuperTrackedMapPin,taxi,s.anchor[1])
        if not ok then return E.haltPull("Pin change denied") end
        if E.pull.stop then return end
        local kind,id=st.GetSuperTrackedMapPin()
        if not public(kind) or not public(id) or kind~=nil and not ours(kind,id) then
            return E.haltPull("Pin not confirmed")
        end
        if id~=s.anchor[1] then
            -- Not switched yet. Skip this reading and ask again.
            owned,s.anchor=id,nil
            return
        end
        E.pull.pins=E.pull.pins+1
    else
        st.SetSuperTrackedMapPin(taxi,s.anchor[1])
    end
    owned=s.anchor[1]
end
local function tick(now)
    if not E.enabled then return E.suspend(now,"closed") end
    if E.route and E.stalled then return E.suspend(now,E.screenFailure and "No screen points" or "No ranges - /fqrouteinfo") end
    if InCombatLockdown() then
        if not (E.route and E.useScreen) then return E.suspend(now,"combat") end
        E.combatBegin()
        if E.pull.stop then return end
    elseif E.inPull then E.combatEnd() end
    if not E.started and owned then release();if owned then return end end
    local _,_,_,_,_,_,_,id=GetInstanceInfo()
    if not P.number(id) or id~=(E.route or 34) then return E.suspend(now,"wrong instance") end
    if E.route then
        -- Read only a busy flag. Never request a position or control another addon.
        local other=DungeonNavLocator
        if other then
            local running=P.read(other.IsRunning)
            if running~=false then return E.suspend(now,running and "DungeonNav active" or "DungeonNav status unknown") end
        end
    end
    if WorldMapFrame and WorldMapFrame:IsShown() then return E.suspend(now,"world map open") end
    if E.conflict then return E.suspend(now,E.route and "Other locator loaded" or "comparison addon loaded: "..E.conflict) end
    local st=C_SuperTrack
    local k,pin=st.GetSuperTrackedMapPin()
    local q=st.GetSuperTrackedQuestID();local w=C_Map.HasUserWaypoint()
    local top=st.GetHighestPrioritySuperTrackingType()
    local taxi=Enum.SuperTrackingMapPinType.TaxiNode
    local busy
    if E.route and E.useScreen and public(k) and public(pin) and pin~=owned and (pin==nil or ours(k,pin)) then
        if not E.passive and owned~=nil then contested(now,pin) end
        owned=pin
        if E.screen then E.screen.anchor=nil end
    end
    if not public(k) or not public(pin) or not public(q) or not public(w) or not public(top) then busy="Tracking restricted"
    elseif q and q~=0 then busy="Quest tracked"
    elseif w==true and top==Enum.SuperTrackingType.UserWaypoint then busy="Waypoint placed"
    elseif w~=false and w~=true then busy="Waypoint status unknown"
    elseif pin~=nil and (k~=taxi or pin~=owned) then busy="Other map pin"
    elseif top~=nil and not (owned and top==Enum.SuperTrackingType.MapPin) then busy="Other tracking" end
    E.foreign=busy and not (public(k) and public(pin)) and "restricted" or busy and tostring(k)..":"..tostring(pin) or nil
    if busy then
        if E.inPull then return E.haltPull(busy) end
        E.suspend(now,busy)
        if E.route and (busy=="Quest tracked" or busy=="Waypoint placed") then borrow(now,busy=="Quest tracked" and q or nil) end
        return
    end
    if owned and pin~=owned then return E.suspend(now,"tracking changed") end
    if not E.started then E.started=now;E.acquired=nil;E.reason="sampling";note(now,"acquiring") end
    if E.useScreen then return screenTick(now,st,taxi) end
    if E.live and now-E.raw.t>1.5 then invalidate(now,"fix expired");note(now,"fix expired") end
    if index and now-switched>=(E.route and .04 or .10) then
        local value,why=distance()
        if E.route and not value and instant and (why=="missing" or why=="zero") then
            value=instant
            E.instantReads=E.instantReads+1
        end
        if P.number(value) and value>0 and (not before or math.abs(value-before)>.1) then
            if E.route then E.misses=0;E.reasonsByPin[owned]="ok" end
            rates[index]=nil
            if times[index] and now-times[index]<1.5 then
                local rate=(value-ranges[index])/(now-times[index])
                if math.abs(rate)<=20 then rates[index]=rate end
            end
            ranges[index]=value;times[index]=now;E.reads=E.reads+1
            if activeCapture then record(now,"ranges",string.format("%.3f\t%d\t%.4f",now,owned,value)) end
            note(now,string.format("range %d %.4f",owned,value));calculate(now)
        elseif now-switched<.65 then return
        else
            local reason=why or "unchanged"
            reject(now,reason.." range")
            times[index]=nil
            if E.route and miss(now,reason) then return end
        end
    elseif index then return end
    index=(index or 0)%#M.anchors+1
    before=distance()
    instant=nil
    local nextPin=M.anchors[index][1]
    switched=now
    st.SetSuperTrackedMapPin(taxi,nextPin)
    owned=nextPin
    if E.route then
        local immediate,why=distance()
        E.immediate=why or "unchanged"
        if immediate and (not before or math.abs(immediate-before)>.1) then
            E.immediate="changed"
            instant=immediate
        end
    end
end
function E.tick(now)
    local ok=pcall(tick,now)
    if not ok and E.inPull then E.haltPull("Combat API error");return end
    if not ok then E.enabled=false;pcall(E.suspend,now,"API unavailable");E.reason="API unavailable" end
end
-- The game points to the marker from the edge of the minimap, and that arrow jumps along
-- with every switch. Pushed out far enough it is gone. That goes for every arrow at the
-- edge, so only while the markers are in use.
local veiled,plainSince
local function veil(now)
    local want=E.enabled and E.route and owned~=nil and true or false
    if want then plainSince=nil elseif veiled then plainSince=plainSince or now end
    if want==(veiled or false) or not want and now-plainSince<1.5 or InCombatLockdown() then return end
    local M=C_Minimap
    if not M or not M.SetMinimapInsetInfo or not M.ClearMinimapInsetInfo then return end
    veiled=want
    if ForeverQOLDB then ForeverQOLDB.minimapVeil=want or nil end
    if want then pcall(M.SetMinimapInsetInfo,-1000,1000,100) else pcall(M.ClearMinimapInsetInfo) end
end
-- Left behind by a /reload in a dungeon. Also set anew after every loading screen.
function E.unveil()
    if ForeverQOLDB and ForeverQOLDB.minimapVeil then
        ForeverQOLDB.minimapVeil,veiled,plainSince=nil,nil,nil
        if C_Minimap and C_Minimap.ClearMinimapInsetInfo then pcall(C_Minimap.ClearMinimapInsetInfo) end
    end
end
local watch=CreateFrame("Frame")
watch:SetScript("OnUpdate",function()
    E.frame=E.frame+1
    veil(GetTime())
    local t=E.test
    if t and not t.x1 and E.frame-(E.frameAt or 0)>=E.need then t.x1,t.y1=center() end
    if not E.passive then return end
    if not E.enabled or not E.route then E.passive=nil;return end
    local now=GetTime()
    local k,pin=C_SuperTrack.GetSuperTrackedMapPin()
    if not public(k) or not public(pin) then return end
    if pin~=E.passivePin then E.passivePin,E.passiveSince,E.passiveFrames,E.passiveRead=pin,now,0,false;return end
    E.passiveFrames=E.passiveFrames+1
    -- Nobody is switching any more: take over again.
    if now-(E.passiveSince or now)>.8 then E.passive=nil;return end
    -- The marker needs two frames to reach its new place.
    if E.passiveRead or E.passiveFrames<2 or pin==nil or not ours(k,pin) then return end
    E.passiveRead,E.readNow=true,byID[pin]
    E.shared=(E.shared or 0)+1
    E.tick(now)
    E.readNow=nil
end)
function E.start(route,source)
    -- A stop during combat could not hand back the map pin. Do it now.
    if owned then release() end
    if E.enabled or owned then return end
    E.route=route
    E.pull,E.inPull=nil,nil
    E.fixAt,E.found,E.ever=nil,nil,nil
    E.passive,E.contestAt,E.shared,E.beforePin=nil,nil,nil,nil
    local place=route and ForeverQOLDB and type(ForeverQOLDB.routeOrigins)=="table" and ForeverQOLDB.routeOrigins[route]
    if type(place)=="table" and P.number(place[1]) and P.number(place[2]) and P.number(place[3]) and ns.RouteTrack and not ns.RouteTrack.known(route) then
        ns.RouteTrack.learn(route,place[1],place[2],place[3])
    end
    E.screen,E.screenFailure=nil,nil
    E.useScreen=route and source~="ranges" and ns.RouteScreen and C_Navigation and C_Navigation.GetFrame and true or false
    E.enabled=true;P.gridActive=true;E.conflict=nil
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if route then
        if loaded and loaded("ForeverDungeonRoutes") then E.conflict="ForeverDungeonRoutes" end
        E.reason="acquiring"
        E.stalled,E.misses,E.reasonsByPin=false,0,{}
        E.marker,E.moves,E.visible,E.px,E.py="untested",0,0,nil,nil
        E.immediate,E.instantReads=nil,0
        E.reads,E.fixes,E.rejected,E.lastReject=0,0,0,nil
        return
    end
    for _,name in ipairs({"OneForAll","DungeonNav","ForeverDungeonRoutes","OneForAll_Forever"}) do
        if not loaded or loaded(name) then E.conflict=name;break end
    end
end
function E.stop()
    if ns.RouteCal and E.route then ns.RouteCal.cancel("route stopped") end
    E.enabled=false
    E.route,E.inPull,E.useScreen,E.track=nil,nil,nil,nil
    E.suspend(GetTime(),"closed")
end


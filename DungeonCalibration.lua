-- Dire Maul and Stockades field calibration. Shares the route engine's pin and timer.
local _,ns=...
local P,G=ns.DungeonPosition,ns.RouteScreen.geometry
local C={}
ns.RouteCal=C
local abs,sqrt,sin,cos,atan2=math.abs,math.sqrt,math.sin,math.cos,math.atan2
local function wrap(v) return atan2(sin(v),cos(v)) end

-- Estimate the initial turn from the circular mean of rear bearings.
-- Bottom scale is solved afresh, never inferred from a particular resolution.
local function solve(rear,top,origin,profile,bounds)
    if #rear<7 or #top<2 or #rear+#top<12 then return nil,"Need more top/bottom markers" end
    local x,y,z=unpack(origin,1,3)
    local u,v=0,0
    for _,o in ipairs(rear) do
        local phi=atan2(o.a[3]-y,o.a[2]-x)-math.pi-o.b*(profile and profile.span or 1.2)
        u,v=u+cos(phi),v+sin(phi)
    end
    local yaw,pitch=atan2(v,u),-.65
    for step=1,12 do
        local m={}
        for i=1,5 do
            m[i]={0,0,0,0,0,0,0,0,0,0,0}
            m[i][6+i]=1
        end
        local c,d,h,k=cos(yaw),sin(yaw),cos(pitch),sin(pitch)
        local cost,span=G.rearRows(m,rear,x,y,z,c,d,h,k)
        if not cost then return nil,"Rear geometry" end
        -- Near screen centre, clipping a projected ray at the upper edge
        -- preserves its horizontal/vertical ratio. Reject weak geometry.
        for _,o in ipairs(top) do
            local n,w,t=o.a[2]-x,o.a[3]-y,o.a[4]-z
            local a,r=c*n+d*w,d*n-c*w
            local up,depth=h*t-k*a,h*a+k*t
            if up<=30 or depth<=30 then return nil,"Top geometry" end
            local f=1/(r*r+up*up)
            local err=1000*(atan2(r,up)-o.angle)
            G.normal(m,{1000*f*(-d*up-r*k*c),1000*f*(c*up-r*k*d),
                1000*f*r*h,f*(a*up+k*r*r),f*r*depth},err)
            cost=cost+err*err
        end
        if not G.eliminate(m) then return nil,"Degenerate view" end
        local dx,dy,dz=m[1][6],m[2][6],m[3][6]
        if dx*dx+dy*dy+dz*dz<.01 and abs(m[4][6])+abs(m[5][6])<.05 then
            local rms=sqrt(cost/(#rear+#top-6))
            local spread=sqrt(math.max(0,m[1][7]+m[2][8]+m[3][9]))*math.max(.12,rms)
            if not P.number(spread) or not P.number(rms) or rms>1 or spread>4 then return nil,"Weak edge fit" end
            if profile and abs(span-profile.span)>.012 then return nil,"Edge scale changed" end
            if abs(x-bounds[1])>bounds[4] or abs(y-bounds[2])>bounds[4] or abs(z-bounds[3])>(bounds[5] or 220) then return nil,"Outside dungeon" end
            return {x=x,y=y,z=z,yaw=yaw,pitch=pitch,span=span,r=rms,spread=spread}
        end
        x,y,z=x+dx,y+dy,z+dz
        yaw,pitch=yaw+m[4][6]/1000,pitch+m[5][6]/1000
        if not P.number(x) or not P.number(pitch) or pitch>-.05 or pitch< -1.45 then break end
    end
    return nil,"Unstable view"
end

-- Central rays determine the camera. Rear bearings independently measure
-- the edge scale. Never treat sideways or saturated corner pins as rays.
local function fromVisible(front,rear,bounds)
    if #front<5 or #rear<4 then return end
    local p=G.pose(front,bounds)
    if not p or p.fit>.1 or abs(p.x-bounds[1])>bounds[4] or abs(p.y-bounds[2])>bounds[4]
        or abs(p.z-bounds[3])>(bounds[5] or 220) then return end
    local c,d,h,k=cos(p.yaw),sin(p.yaw),cos(p.pitch),sin(p.pitch)
    local scales={}
    for _,o in ipairs(rear) do
        local x,y,z=o.a[2]-p.x,o.a[3]-p.y,o.a[4]-p.z
        local depth=h*(c*x+d*y)+k*z
        if depth< -40 and abs(o.b)>.08 then
            scales[#scales+1]=atan2(d*x-c*y,-depth)/o.b
        end
    end
    if #scales<4 then return end
    table.sort(scales)
    local mid=scales[math.ceil(#scales/2)]
    local n=0
    for _,v in ipairs(scales) do if abs(v-mid)<.002 then n=n+1 end end
    if mid<.4 or mid>2.8 or n<4 or n<#scales*.8 then return end
    p.span=mid
    return p
end
local function feet(p,zoom)
    return p.x+zoom*cos(p.pitch)*cos(p.yaw),p.y+zoom*cos(p.pitch)*sin(p.yaw),p.z+zoom*sin(p.pitch)-2
end
-- Replay saved marker observations, never saved coordinates or live tracking.
local function replay(log)
    if log.instance~=34 or type(log.readings)~="string" or type(log.key)~="string"
        or not P.number(log.start) or not P.number(log.zoom) or log.zoom<0 or log.zoom>100 then return end
    local w,h,fov=log.key:match("^([%d.]+)/([%d.]+)/([%d.]+)$")
    w,h,fov=tonumber(w),tonumber(h),tonumber(fov)
    if not w or not h or not fov or h<=0 or w<=0 or fov<=10 or fov>170 then return end
    local scale=2*math.tan(math.rad(fov)*.30)
    local pass,front,rear,n={},{},{},0
    for id,kind,x,y in log.readings:gmatch("%S+ (%d+) (%a+) (%S+) (%S+)") do
        n=n+1
        local j=(n-1)%#G.anchors+1
        local a=G.anchors[j]
        x,y=tonumber(x),tonumber(y)
        if a[1]~=tonumber(id) or not x or not y then return end
        if n<=#G.anchors then pass[j]={kind,x,y}
        else
            local old=pass[j]
            if old[1]~=kind or abs(old[2]-x)+abs(old[3]-y)>.001 then return end
            local u=(x-.5)*w/h*scale
            if kind=="visible" and abs(u)<.76 then front[#front+1]={a=a,u=u,v=(y-.5)*scale}
            elseif kind=="bottom" and abs(x-.5)<.395 then rear[#rear+1]={a=a,b=2*x-1} end
        end
    end
    if n~=2*#G.anchors then return end
    local p=fromVisible(front,rear,G.origins[34])
    if not p then return end
    p.x,p.y,p.z=feet(p,log.zoom)
    p.key,p.start=log.key,log.start
    return p
end
local function recover()
    local db=ForeverQOLDB
    if db.stockEdgeProfile then return "Stockades already has a profile." end
    local views={}
    for _,log in ipairs(db.stockCalibrationViews or {}) do
        local p=replay(log)
        if p then
            for _,q in ipairs(views) do
                local delta=sqrt((p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2)
                if p.key==q.key and abs(q.start-p.start)<=90 and abs(wrap(q.yaw-p.yaw))>=.65
                    and abs(q.span-p.span)<.002 and delta<=4 then
                    db.stockEdgeProfile={key=p.key,span=(p.span+q.span)/2,delta=delta,recovered=true}
                    return ("PASS. Stockades profile recovered. Views differ by %.1f yd."):format(delta)
                end
            end
            views[#views+1]=p
        end
    end
    return "No matching saved views. Try /fqcal in Stockades at a shallower angle."
end
local scan,first,untilTime,message,queued
local function prefix(id) return id==34 and "stock" or "dm" end
local N=#G.anchors
local function say(text)
    print("FQ Calibration - "..text)
end
local function key(s)
    if not s.width then return end
    return ("%.2f/%.2f/%.2f"):format(s.width,s.height,s.fov)
end
local function note(text)
    message,untilTime=text,GetTime()+5
end
local function feetStill()
    local speed=P.read(GetUnitSpeed,"player")
    return P.number(speed) and speed==0 and not InCombatLockdown()
end
function C.still()
    return feetStill() and not P.read(IsMouselooking)
end
function C.status()
    if scan then return ("Hold still %d%%"):format(math.floor(scan.n*50/N)) end
    if untilTime and GetTime()<untilTime then return message end
    if first then return "Turn 90 deg, /fqcal" end
end
function C.cancel(why)
    if queued or (scan and scan.manual) or first then say("Stopped ("..why.."). Use /fqcal again.") end
    queued=nil
    if scan then scan.screen.pending=nil end
    first,scan,message,untilTime=nil,nil,nil,nil
end
local function begin(s,manual,now)
    scan={screen=s,n=0,manual=manual,zoom=P.read(GetCameraZoom),key=key(s),start=now,
        pass={},rear={},top={},sides={},front={},raw={},counts={left=0,right=0,top=0,bottom=0,visible=0,missing=0}}
    s.anchor,s.pending,s.pool,s.rear,s.count=nil,nil,{},{},0
    s.edgeStart=nil
end
function C.check(s,now,e)
    local steady=C.still()
    if not steady then
        s.edgeStart=nil
        if queued or scan or (first and not feetStill()) then C.cancel("movement or combat") end
        if e.raw and e.raw.stationary then e.live=false end
        return
    end
    if queued then
        if now>queued then C.cancel("no marker data");return end
        if key(s) then
            queued=nil
            begin(s,true,now)
            say("View 1 - keep still until the result appears.")
        end
        return
    end
    if scan then
        if now-scan.start>16 or scan.zoom~=P.read(GetCameraZoom) or key(s)~=scan.key then
            C.cancel("view changed or timed out")
        end
        return
    end
    if first and (now-first.t>90 or key(s)~=first.key) then C.cancel("first view expired") end
    if first or e.live or s.last~="edge" or s.count>=2 then s.edgeStart=nil;return end
    local profile=ForeverQOLDB[prefix(s.id).."EdgeProfile"]
    if not profile or profile.key~=key(s) or not P.number(profile.span) then return end
    s.edgeStart=s.edgeStart or now
    if now-s.edgeStart>1 and now>(s.retryEdge or 0) then begin(s,false,now) end
end
function C.scanning(s) return scan and scan.screen==s end
function C.next(s)
    if C.scanning(s) then return G.anchors[scan.n%N+1] end
end
local function finish(q,s,now)
    scan=nil
    s.retryEdge=now+(q.manual and 1 or 3)
    local db=ForeverQOLDB
    local tag=prefix(s.id)
    local log={instance=s.id,counts=q.counts,key=q.key,zoom=q.zoom,duration=now-q.start,
        readings=table.concat(q.raw,"\n"),manual=q.manual,start=time()}
    local history=db[tag.."EdgeTests"] or {}
    db[tag.."EdgeTests"]=history
    if not q.manual then
        table.insert(history,1,log)
        if #history>3 then table.remove(history) end
    end
    if q.manual then
        local manual=db[tag.."CalibrationViews"] or {}
        db[tag.."CalibrationViews"]=manual
        table.insert(manual,1,log)
        if #manual>4 then table.remove(manual) end
    end
    local function fail(why)
        log.result=why
        s.why=why
        if q.manual then
            note("Retry /fqcal")
            say(why..". Readings saved. Hold a different view and repeat /fqcal.")
        end
    end
    if q.changed or key(s)~=q.key then return fail("Markers changed between scans") end
    if not P.number(q.zoom) or q.zoom<0 or q.zoom>100 then return fail("Zoom unavailable") end
    local profile
    if not q.manual then profile=db[tag.."EdgeProfile"] end
    local bounds=G.origins[s.id]
    local p,why=solve(q.rear,q.top,s.seed or bounds,profile,bounds)
    if not p and q.manual then
        p=fromVisible(q.front,q.rear,bounds)
        if p then log.source="central rays" end
    end
    if not p then return fail(why) end
    -- Use both side edges as independent orientation checks.
    for _,o in ipairs(q.sides) do
        local right=sin(p.yaw)*(o.a[2]-p.x)-cos(p.yaw)*(o.a[3]-p.y)
        if o.side*right< -20 then return fail("Side bearing conflict") end
    end
    local f={x=p.x+q.zoom*cos(p.pitch)*cos(p.yaw),y=p.y+q.zoom*cos(p.pitch)*sin(p.yaw),
        z=p.z+q.zoom*sin(p.pitch)-2,t=now,cameraYaw=p.yaw,r=p.spread,screen=true,stationary=true}
    log.x,log.y,log.z,log.span,log.rms,log.spread=f.x,f.y,f.z,p.span,p.r,p.spread
    if q.manual then
        if not first then
            first={t=now,key=q.key,f=f,span=p.span}
            log.result="First view"
            note("Turn 90 deg, /fqcal")
            say("View 1 saved. Stay in place, turn the camera about 90 degrees, release the mouse and type /fqcal again.")
            return
        end
        local a=first.f
        if abs(wrap(a.cameraYaw-f.cameraYaw))<.65 then return fail("Turn farther") end
        local delta=sqrt((a.x-f.x)^2+(a.y-f.y)^2+(a.z-f.z)^2)
        log.delta=delta
        if delta>4 or abs(first.span-p.span)>.012 then
            first=nil
            return fail("Views disagree. Restart calibration")
        end
        db[tag.."EdgeProfile"]={key=q.key,span=(p.span+first.span)/2,delta=delta}
        first=nil
        log.result="Calibrated"
        say(("PASS. Views differ by %.1f yd. Stationary edge test enabled."):format(delta))
        note("Calibration passed")
    else log.result="Stationary fix" end
    s.stationaryAt=now
    s.fixes,s.fit,s.spread,s.why=s.fixes+1,p.r,p.spread,"Stationary edge fix"
    s.seed={p.x,p.y,p.z}
    if not q.manual then note("Edge fix") end
    return f
end
function C.observe(s,now)
    local q=scan
    local a=s.anchor
    s.turn=false
    s.sx,s.sy,s.usedRear,s.rearFit=nil,nil,false,nil
    local u,v=G.read(s)
    local side="missing"
    if u then side="visible"
    elseif v=="edge" and s.sx then
        local x,y=s.sx,s.sy
        if y<.04 and abs(x-.5)<.46 then side="bottom"
        elseif y>.96 and abs(x-.5)<.46 then side="top"
        elseif x<.04 then side="left" elseif x>.96 then side="right" end
    end
    s.calSide=side
    s.last=u and "visible" or v
    if u then s.seen=s.seen+1 elseif v=="edge" then s.edges=s.edges+1 else s.bad=s.bad+1 end
    if v=="restricted" then C.cancel("restricted marker");return end
    q.n=q.n+1
    local x,y=s.sx or -1,s.sy or -1
    q.raw[q.n]=("%.3f %d %s %.7f %.7f"):format(now-q.start,a[1],side,x,y)
    if q.n<=N then q.pass[a[1]]={x=x,y=y,side=side};return end
    local old=q.pass[a[1]]
    q.counts[side]=q.counts[side]+1
    if side~="missing" and old.side~="missing" then
        if old.side~=side or abs(x-old.x)+abs(y-old.y)>.001 then q.changed=true end
        if side=="visible" and u and abs(u)<.76 then
            q.front[#q.front+1]={a=a,u=u,v=v}
        elseif side=="bottom" and abs(x-.5)<.395 then
            q.rear[#q.rear+1]={a=a,b=2*x-1}
        elseif side=="top" and abs(x-.5)<.27 then
            q.top[#q.top+1]={a=a,angle=atan2((x-.5)*s.width,(y-.5)*s.height)}
        elseif side=="left" or side=="right" then
            q.sides[#q.sides+1]={a=a,side=side=="left" and -1 or 1}
        end
    end
    if q.n==2*N then return finish(q,s,now) end
end
SLASH_FOREVERQOLCAL1="/fqcal"
SlashCmdList.FOREVERQOLCAL=function(msg)
    local cmd=(msg or ""):lower():match("^%s*(.-)%s*$")
    if cmd=="recover" then
        if scan or first then say("Finish or stop calibration first.");return end
        say(recover());return
    end
    if cmd=="stop" then C.cancel("cancelled");return end
    local _,_,_,_,_,_,_,id=GetInstanceInfo()
    if not P.number(id) then return end
    local tag=prefix(id)
    if id~=34 and id~=429 then
        local stock=(ForeverQOLDB.stockCalibrationViews or {})[1]
        local dm=(ForeverQOLDB.dmCalibrationViews or {})[1]
        if stock and (not dm or stock.start>=dm.start) then tag="stock" end
    end
    if cmd=="status" then
        say(tag=="stock" and "Stormwind Stockade" or "Dire Maul")
        local log=(ForeverQOLDB[tag.."CalibrationViews"] or {})[1]
        local profile=ForeverQOLDB[tag.."EdgeProfile"]
        say(C.status() or (profile and profile.recovered and "Recovered from saved views") or (log and log.result or "No test yet"))
        say(ForeverQOLDB[tag.."EdgeProfile"] and "Stationary profile saved." or "No active profile.")
        if log and log.counts then
            local n=log.counts
            say(("Top %d, bottom %d, left %d, right %d, visible %d."):format(n.top,n.bottom,n.left,n.right,n.visible))
        end
        return
    end
    if cmd=="off" then
        if id~=34 and id~=429 then say("Enter the dungeon to disable its test.");return end
        C.cancel("off");ForeverQOLDB[tag.."EdgeProfile"]=nil;say("Stationary test disabled.");return
    end
    local e=ns.DungeonGrid
    if id~=34 and id~=429 then say("Enter Stockades or Dire Maul first.");return end
    if not C.still() then say("Stand still out of combat, release the mouse and retry.");return end
    if id==34 and e and not e.enabled and ns.StartStockTest then ns.StartStockTest() end
    if id==34 and e and e.route==34 and e.useScreen and e.screen and not key(e.screen) then
        queued=GetTime()+5
        say("Stockades - acquiring markers. Hold still.")
        return
    end
    if not e or e.route~=id or not e.useScreen or not e.screen or not key(e.screen) then
        if id==34 then say("Close other trackers and maps. Check /fqrouteinfo and retry /fqcal.");return end
        say("Start Dire Maul recording with /fqroute dm auto on. Close maps and check /fqrouteinfo.");return
    end
    if scan and scan.manual then say(C.status());return end
    begin(e.screen,true,GetTime())
    say("View "..(first and 2 or 1).." - keep still until the result appears.")
end


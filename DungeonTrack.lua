-- Continuous position filter for routes. Original ForeverQOL work.
-- One running estimate of the player and camera is corrected by every readable
-- game marker, so four simultaneous markers are needed only for the first fix.
-- Walking speed carries it across short stretches without markers.
-- North / west / up in yards, angles in radians.
local _,ns=...
local P=ns.DungeonPosition
local G=ns.RouteScreen.geometry
local T={}
ns.RouteTrack=T
local sin,cos,abs,sqrt,min,max=math.sin,math.cos,math.abs,math.sqrt,math.min,math.max
local atan2=math.atan2
local EYE=2           -- camera focus above the feet
local N=8             -- x y z, camera yaw and pitch, walking direction from the camera, edge scale,
                      -- distance of the camera: walls and low ceilings push it in, unseen by the game's zoom
local SPAN=1.2892     -- bearing covered by half the bottom edge, refined while tracking
local NOISE=.0002^2   -- a still view repeats to a fraction of a pixel
local GATE=13.8       -- a marker this unlikely means the view moved
local STILL=2         -- repeated readings that prove a turn has ended
local SETTLE=5        -- markers solved together after a turn
local MAXAGE,LOST=25,1500
local JUMP,SURE=2,3
local COST=3
local SMOOTH=2.5
local STEADY=.0004
local DRIFT=.5         -- how fast an old camera distance stops counting, per second
local USUAL,SPREAD=.93,.14 -- camera distance as a share of the zoom, and how far off that is
T.GOOD,T.ROUGH=3.5,8
T.HIDDEN=1.5    -- yards per second that a remembered speed may be off
local function wrap(v) return atan2(sin(v),cos(v)) end
local function clone(m)
    local c={}
    local N=#m
    for i=1,N do c[i]={};for j=1,N do c[i][j]=m[i][j] end end
    return c
end
local function vector(s) return {s.x,s.y,s.z,s.yaw,s.pitch,s.off,s.span,s.dist} end
local function store(s,q)
    s.x,s.y,s.z,s.yaw,s.pitch,s.off,s.span=q[1],q[2],q[3],wrap(q[4]),q[5],wrap(q[6]),q[7]
    s.dist=max(0,min(s.zoom,q[8] or s.zoom))
end
function T.new(id) return {id=id,tried={},reads={},tick=0,seen=0,turns=0} end
function T.lose(s) s.on=nil end
function T.error(s)
    local m=s.P
    return sqrt(max(0,m[1][1]+m[2][2]+m[3][3]))
end
function T.start(s,p,now,zoom)
    s.x,s.y,s.z,s.yaw,s.pitch,s.off=p.x,p.y,p.z,p.yaw,p.pitch,0
    s.span=s.span or SPAN
    local r=max(4,3*(p.spread or 1)^2)
    -- The last known camera distance is still the best guess after a restart.
    s.dist=s.dist and min(s.dist,zoom) or zoom*USUAL
    local d={r,r,r,.0004,.0004,.6,s.spanVar or .0004,(zoom*SPREAD)^2}
    s.P={}
    for i=1,N do s.P[i]={};for j=1,N do s.P[i][j]=i==j and d[i] or 0 end end
    s.t,s.seenAt,s.angleAt,s.zoom=now,now,now,zoom
    s.on,s.turning,s.settle,s.miss,s.clash,s.sure,s.aimed=true,0,nil,0,0,1,true
end

-- Finding a dungeon nobody has mapped. Its coordinates can lie anywhere, so
-- collect markers from one still view and try starting points across the world.
-- Only the true place agrees with five or more markers at once.
local STEPS,FITS=1000,.15
local function guesses()
    local out={}
    for x=-12000,12000,STEPS do for y=-9000,9000,STEPS do out[#out+1]={x,y,50} end end
    return out
end
function T.known(id) return G.origins[id]~=nil end
function T.learn(id,x,y,z) G.origins[id]={x,y,z,1300,400} end
function T.scanReset(s) s.scan=nil end
function T.scanNext(s)
    local c=s.scan
    if not c then c={pool={},n=0,at=0,step=0,asked=0};s.scan=c end
    c.step=c.step+1
    -- Regularly look at a known marker again: it shows whether the view moved.
    if c.n>0 and c.step%4==0 then
        local pick
        for _,o in pairs(c.pool) do if not pick or o.t<pick.t then pick=o end end
        return pick.a
    end
    c.at=c.at%#G.anchors+1
    return G.anchors[c.at]
end
-- Returns a rough position once the view is solved.
function T.scanSee(s,a,u,v,now,speed,zoom)
    local c=s.scan
    if not c then return end
    if not speed or speed>.3 or zoom~=c.zoom then c.pool,c.n,c.asked,c.job,c.zoom={},0,0,nil,zoom end
    if not speed or speed>.3 then return end
    local old=c.pool[a[1]]
    if not u or not v or abs(u)>=.76 then
        if old then c.pool,c.n,c.asked,c.job={},0,0,nil end
        return
    end
    if old and abs(old.u-u)+abs(old.v-v)>.0015 then c.pool,c.n,c.asked,c.job={},0,0,nil;old=nil end
    if not old then c.n=c.n+1 end
    c.pool[a[1]]={a=a,u=u,v=v,t=now}
    if c.job then return end
    if c.n>=5 and c.n>c.asked then
        local list={}
        for _,o in pairs(c.pool) do list[#list+1]=o end
        c.asked,c.job=c.n,{list=list,at=0,zoom=zoom}
    end
end
-- A few starting points per call, so the game never stutters.
function T.scanSolve(s)
    local c=s.scan
    local job=c and c.job
    if not job then return end
    T.grid=T.grid or guesses()
    for _=1,40 do
        job.at=job.at+1
        local g=T.grid[job.at]
        if not g then break end
        local p=G.pose(job.list,g,nil,true)
        if p and p.fit<2 then
            local best=job.best
            if best and (p.x-best.x)^2+(p.y-best.y)^2<900 then
                if p.fit<best.fit then job.best=p end
            elseif not best or p.fit<best.fit then job.second,job.best=best,p
            elseif not job.second or p.fit<job.second.fit then job.second=p end
        end
    end
    if job.at<#T.grid then return end
    c.job=nil
    local p,q=job.best,job.second
    if not p or p.fit>FITS or q and q.fit<4*p.fit+.1 then return end
    s.scan=nil
    local h=job.zoom
    return {x=p.x+h*cos(p.pitch)*cos(p.yaw),y=p.y+h*cos(p.pitch)*sin(p.yaw),z=p.z+h*sin(p.pitch)-EYE,
        yaw=p.yaw,pitch=p.pitch,spread=max(1,p.spread)}
end

-- Begin with no fix at all: somewhere in this dungeon, facing anywhere. The
-- first few markers seen from a still camera narrow it down.
function T.search(s,now,zoom)
    local o=G.origins[s.id]
    if not o then return end
    local wide=o[6] or min(400,(o[4] or 850)*.6)
    T.start(s,{x=o[1],y=o[2],z=o[3],yaw=0,pitch=-.3,spread=1},now,zoom)
    for i=1,3 do s.P[i][i]=i<3 and wide^2 or min(80,(o[5] or 220)*.4)^2 end
    s.sure,s.turning,s.reads,s.aimed=0,STILL,{},false
end
-- Continue after an interruption, unsure of the camera and of the distance
-- that could have been walked meanwhile.
function T.resume(s,now)
    if not s.on or now-s.t>45 then return end
    local far=(7*(now-s.t)+2)^2
    s.far=(s.far or 0)+10*(now-s.t)
    for i=1,3 do s.P[i][i]=s.P[i][i]+(i<3 and far or far/9) end
    s.t,s.angleAt,s.seenAt,s.sure,s.settle,s.turning,s.reads=now,now,now,0,nil,STILL,{}
    return true
end

-- Where a marker should be. Front markers give two screen ratios, those behind
-- the camera one bearing, measured along the bottom edge.
local function front(q,zoom,a)
    zoom=q[8]
    local c,d,h,k=cos(q[4]),sin(q[4]),cos(q[5]),sin(q[5])
    local n,w,t=a[2]-q[1]+zoom*h*c,a[3]-q[2]+zoom*h*d,a[4]-q[3]-EYE+zoom*k
    local ahead=c*n+d*w
    local depth=h*ahead+k*t
    if depth<40 then return end
    return (d*n-c*w)/depth,(h*t-k*ahead)/depth
end
local function rear(q,zoom,a)
    zoom=q[8]
    local c,d,h,k=cos(q[4]),sin(q[4]),cos(q[5]),sin(q[5])
    local n,w,t=a[2]-q[1]+zoom*h*c,a[3]-q[2]+zoom*h*d,a[4]-q[3]-EYE+zoom*k
    local depth=h*(c*n+d*w)+k*t
    if depth>-40 then return end
    return atan2(d*n-c*w,-depth)
end
-- With the camera tilted down, a marker ahead slides along the top edge. The
-- game keeps it on the line towards its real place, so the ratio stays known.
-- That line does not start at the middle of the screen but 8 units below it.
-- Leaving this out turns every reading into a small lie.
T.LOW=8
local function above(q,zoom,a)
    local u,v=front(q,zoom,a)
    if u and v>.05 then return u/(v+(T.low or .0106)) end
end
local TOP=.5          -- a ratio is trusted a little less than a full reading
T.front,T.rear,T.above=front,rear,above
-- One marker as linear rows about q: residual and gradient.
local MOVES={1,2,3,4,5,8}
local STEP={.5,.5,.5,.0005,.0005,nil,nil,.5}
local function plain(q,zoom,o)
    local fn=o.v and front or o.top and above or rear
    local a1,a2=fn(q,zoom,o.a)
    if not a1 then return end
    local A,B={0,0,0,0,0,0,0,0},o.v and {0,0,0,0,0,0,0,0}
    for _,i in ipairs(MOVES) do
        local keep=q[i]
        q[i]=keep+STEP[i];local p1,p2=fn(q,zoom,o.a)
        q[i]=keep-STEP[i];local m1,m2=fn(q,zoom,o.a)
        q[i]=keep
        if not p1 or not m1 then return end
        A[i]=((o.v or o.top) and p1-m1 or wrap(p1-m1))/(2*STEP[i])
        if B then B[i]=(p2-m2)/(2*STEP[i]) end
    end
    if o.v then return {{o.u-a1,A},{o.v-a2,B}} end
    if o.top then
        for i=1,N do A[i]=A[i]*TOP end
        return {{(o.u-a1)*TOP,A}}
    end
    A[7]=-o.u
    return {{-wrap(a1-q[7]*o.u),A}}
end
-- With q[9] and q[10], the turning speed of the camera, a reading taken a
-- moment ago is compared with where the camera pointed back then.
local function rows(q,zoom,o)
    if not q[9] or not o.ago then return plain(q,zoom,o) end
    local yaw,pitch=q[4],q[5]
    q[4],q[5]=yaw-q[9]*o.ago,pitch-q[10]*o.ago
    local r=plain(q,zoom,o)
    q[4],q[5]=yaw,pitch
    for _,row in ipairs(r or {}) do
        local H=row[2]
        H[9],H[10]=-H[4]*o.ago,-H[5]*o.ago
    end
    return r
end
-- Kalman update with scalar rows. dq is the shift from the linear point.
local function absorb(m,dq,e,H)
    local g,S={},NOISE
    local N=#m
    for i=1,N do
        local v=0
        for j=1,N do v=v+m[i][j]*H[j] end
        g[i]=v
    end
    for i=1,N do S=S+H[i]*g[i];e=e-H[i]*dq[i] end
    for i=1,N do
        dq[i]=dq[i]+g[i]*e/S
        for j=1,N do m[i][j]=m[i][j]-g[i]*g[j]/S end
    end
    for i=1,N do m[i][i]=max(m[i][i],1e-12) end
    return e*e/S
end
-- Several markers at once, re-linearised until settled. Returns the state,
-- its covariance and the average disagreement.
local function solve(q0,m0,zoom,list)
    local q={}
    local N=#m0
    for i=1,N do q[i]=q0[i] end
    for round=1,8 do
        local m,dq=clone(m0),{}
        for i=1,N do dq[i]=i==4 and wrap(q0[i]-q[i]) or q0[i]-q[i] end
        local sum,n=0,0
        for _,o in ipairs(list) do
            local r=rows(q,zoom,o)
            if not r then return end
            for _,row in ipairs(r) do sum,n=sum+absorb(m,dq,row[1],row[2]),n+1 end
        end
        local big=0
        for i=1,N do
            q[i]=q[i]+dq[i]
            big=max(big,abs(dq[i])*((i<4 or i==8) and .02 or i<6 and 20 or 0))
        end
        if q[5]>1.2 or q[5]<-1.5 then return end
        if big<.01 then return q,m,sum/n end
    end
end

-- Walking this way from now on, as far as anybody can tell. Forgets what was learned.
local function heading(s,off,var)
    local m=s.P
    for i=1,N do m[6][i],m[i][6]=0,0 end
    s.off,m[6][6]=off,var
end
-- Backing up has a speed of its own, on foot and on a mount.
local function backing(v) return v and v>4.3 and v<4.7 end
-- Move the estimate forward. speed is the game's own movement speed. steer is
-- true while the mouse turns camera and character together.
-- usual: the speed seen before, for when the game hides it in combat but still tells
-- that the player moves.
function T.predict(s,now,speed,steer,zoom,usual)
    if not s.on then return end
    local hidden=not speed and usual
    speed=speed or usual
    local dt=now-s.t
    if dt<=0 then return end
    if dt>2 then T.lose(s);return end
    s.t,s.steer,s.speed=now,steer,speed
    s.far=(s.far or 0)+(speed or 10)*dt
    if zoom and zoom~=s.zoom then
        s.dist=max(0,min(zoom,s.dist+max(0,zoom-s.zoom)));s.zoom=zoom
    end
    local m=s.P
    local moving=speed and speed>.5
    local back=moving and backing(speed) or false
    if moving and steer and (not s.going or not s.led or back~=s.back or speed>5 and abs(s.off)>1.9) then
        -- The mouse turns the character along with the camera, so he runs where it looks,
        -- or straight back. What was learned before, in a fight for instance, says nothing.
        heading(s,back and math.pi or 0,.3)
    elseif moving and not s.going then
        -- Setting off: mostly forwards, but it may as well be a sidestep.
        m[6][6]=max(m[6][6],.5)
    end
    s.going,s.back,s.led=moving,back,steer
    if moving then
        if now-s.angleAt>.4 then
            -- No marker lately, so the direction is unknown: stay put and
            -- widen the estimate by the distance walked.
            local grow=2*max(1,T.error(s))*speed*dt
            m[1][1],m[2][2]=m[1][1]+grow,m[2][2]+grow
        else
            local a=s.yaw+s.off
            local dx,dy=speed*dt*cos(a),speed*dt*sin(a)
            s.x,s.y=s.x+dx,s.y+dy
            s.mx,s.my=(s.mx or 0)+dx,(s.my or 0)+dy
            for j=1,N do
                local k=m[4][j]+m[6][j]
                m[1][j]=m[1][j]-dy*k;m[2][j]=m[2][j]+dx*k
            end
            for i=1,N do
                local k=m[i][4]+m[i][6]
                m[i][1]=m[i][1]-dy*k;m[i][2]=m[i][2]+dx*k
            end
        end
    end
    -- An unknown speed still allows a run, never a teleport.
    local q=speed and (moving and (hidden and T.HIDDEN or .5) or .02) or 4
    m[1][1],m[2][2]=m[1][1]+q*q*dt,m[2][2]+q*q*dt
    q=speed and (moving and 1.6 or .05) or 2
    m[3][3]=m[3][3]+q*q*dt
    q=.0008
    m[4][4],m[5][5]=m[4][4]+q*q*dt,m[5][5]+q*q*dt
    -- Steering with the mouse keeps the character walking where the camera
    -- points, so its direction is trusted longer than with keys.
    -- Seen in dungeons: the camera mostly sits a little closer than the zoom,
    -- now and then much closer. So lean towards that, and let the floor and the
    -- markers say otherwise.
    local k=math.exp(-DRIFT*dt)
    s.dist=s.zoom*USUAL+(s.dist-s.zoom*USUAL)*k
    for i=1,N do m[8][i],m[i][8]=m[8][i]*k,m[i][8]*k end
    m[8][8]=m[8][8]+(s.zoom*SPREAD)^2*(1-k*k)+.01*dt
    if s.level and not s.air then
        s.gone=(s.gone or 0)+(speed or 7)*dt
        if s.gone>40 then s.level=nil end
    end
    m[6][6]=min(3,m[6][6]+(moving and (steer and .08 or .3) or .2)*dt)
    for _,list in ipairs({s.settle or {},s.win or {}}) do
        for _,o in ipairs(list) do
            if moving then
                -- Refer older readings to where the player is now.
                local a=s.yaw+s.off
                local b=o.a
                o.a={b[1],b[2]+speed*dt*cos(a),b[3]+speed*dt*sin(a),b[4]}
            end
        end
    end
end

-- How far down after t seconds in the air. Nobody falls faster than 60 yards a second.
local DIVE,FAST=3.12,60.15
local function depth(t) return t<DIVE and 9.645*t*t or 9.645*DIVE*DIVE+FAST*(t-DIVE) end
-- A long way down takes the height along, so the markers still fit at the bottom.
-- spots(x,y): heights known there. drops: the ledges of the route, each with where it ends.
function T.fall(s,falling,now,spots,drops)
    if not s.on then s.air=nil;return end
    local m=s.P
    if falling then
        if not s.air then
            s.air,s.sunk=now,0
            s.edge={s.x,s.y,s.level or T.error(s)<T.ROUGH and s.z or nil}
        end
        local t=now-s.air
        -- An ordinary jump lasts .8 seconds and lands where it began.
        if t>.95 then
            local d=depth(t)
            s.z=s.z-(d-s.sunk)
            m[3][3]=m[3][3]+.1*(d-s.sunk);m[1][1],m[2][2]=m[1][1]+.1*(d-s.sunk),m[2][2]+.1*(d-s.sunk)
            s.sunk=d
        end
        return
    end
    if not s.air then return end
    local t,edge=now-s.air,s.edge
    s.air,s.edge=nil,nil
    if t<=.95 or not edge or not edge[3] then return end
    local d=depth(t)
    local want,room=edge[3]-d+1,4+.1*d
    local best,off
    local function try(z)
        local e=abs(z-want)
        if e<=room and (not off or e<off) then best,off=z,e end
    end
    for _,f in ipairs(spots and spots(s.x,s.y) or {}) do try(f[1]) end
    for _,p in ipairs(drops or {}) do
        if (p[1]-edge[1])^2+(p[2]-edge[2])^2<625 and abs(p[3]-edge[3])<12 then try(p[4]) end
    end
    -- Sliding down a slope takes longer than falling, so it can end much higher than
    -- that, never lower. Then a floor known in between is the better guess.
    local slid
    if not best then
        for _,f in ipairs(spots and spots(s.x,s.y) or {}) do
            if f[1]>want and f[1]<=edge[3]+2 and (not best or f[1]<best) then best,slid=f[1],true end
        end
    end
    for j=1,N do if j~=3 then m[3][j],m[j][3]=0,0 end end
    s.z,m[3][3]=best or want,slid and 16 or best and 4 or max((.5*room)^2,(.3*d)^2)
    s.level,s.gone,s.ban=best,0,nil
    -- Forwards, but nobody knows how far.
    local wide=min(400,(2+2*t)^2)
    m[1][1],m[2][2]=max(m[1][1],wide),max(m[2][2],wide)
    s.turning,s.settle,s.reads=STILL,nil,{}
    s.fallen=now
    return best
end
-- The height of the floor, taken from the route walked before. floors(x,y)
-- returns the heights known near a place, each with its distance.
-- Floors lie above each other here, and the estimate itself may be a whole
-- floor off. So follow the floor the player was on: walking changes the height
-- only bit by bit.
function T.stand(s,floors,falling)
    if not s.on then return end
    if falling or s.air then return end
    -- Markers that fit nowhere for a while: this is the wrong floor.
    if s.level and s.t-s.seenAt>5 and s.t-s.angleAt<.5 and not s.settle then s.level=nil end
    local m=s.P
    if m[1][1]+m[2][2]>64 then return end
    local from,room=s.level,nil
    if from and s.ban and abs(from-s.ban)<4 then s.level,from=nil,nil end
    if from then room=2.5+.9*(s.gone or 0)
    elseif m[3][3]<100 then from,room=s.z,5 end
    if not from then return end
    if s.ban and s.t-s.banAt>20 then s.ban=nil end
    local best,gap,other
    for _,f in ipairs(floors) do
        local d=abs(f[1]-from)
        if d<=room and not (s.ban and abs(f[1]-s.ban)<4) and (not best or f[2]<best[2]) then best=f end
    end
    if not best then return end
    -- Two floors that both fit: wait until it is clear which one it is.
    for _,f in ipairs(floors) do
        if abs(f[1]-best[1])>5 and abs(f[1]-from)<=max(room,8) then other=true end
    end
    if other then return end
    s.level,s.gone=best[1],0
    local sigma=1.2+.15*best[2]
    local e=best[1]-s.z
    local var=m[3][3]+sigma^2
    if e*e>4*var then
        -- The markers keep pulling away from this floor: the player is on ground
        -- that is not on the route, above or below it. Stop holding on to it.
        s.tug=max(0,(s.tug or 0)-(s.t-(s.tugAt or s.t))/3)+1;s.tugAt=s.t
        if s.tug>=3.5 then
            s.level,s.tug,s.ban,s.banAt=nil,nil,best[1],s.t
            return
        end
        -- Far off: the camera distance was wrong. Loosen both and pull back.
        m[3][3]=m[3][3]+e*e
        m[8][8]=max(m[8][8],(.35*s.zoom)^2)
    end
    local k=sqrt(NOISE)/sigma
    local dq={0,0,0,0,0,0,0,0}
    absorb(m,dq,e*k,{0,0,k,0,0,0,0,0})
    local q=vector(s)
    for i=1,N do q[i]=q[i]+dq[i] end
    store(s,q)
    return true
end
-- Angles from a single marker, given the position.
local function align(s,o)
    for _=1,2 do
        local h,k=sin(s.pitch),cos(s.pitch)
        local n=o.a[2]-s.x+s.dist*k*cos(s.yaw)
        local w=o.a[3]-s.y+s.dist*k*sin(s.yaw)
        local t=o.a[4]-s.z-EYE+s.dist*h
        if o.v then
            local u,v=o.u,o.v
            local r=t*sqrt((1+u*u+v*v)/((1+v*v)*max(1,n*n+w*w+t*t)))
            s.pitch=math.asin(max(-1,min(1,r)))-math.atan(v)
            s.yaw=wrap(atan2(w,n)+atan2(u,cos(s.pitch)-v*sin(s.pitch)))
        elseif o.top then
            local slope=o.u*sin(s.pitch)
            local r=o.u*cos(s.pitch)*t/(sqrt(1+slope*slope)*max(1,sqrt(n*n+w*w)))
            s.yaw=wrap(atan2(w,n)+math.asin(max(-1,min(1,r)))-math.atan(slope))
        else s.yaw=wrap(atan2(w,n)-math.pi-s.span*o.u) end
    end
end
local function release(s,yaw,pitch)
    local m=s.P
    for i=4,5 do for j=1,N do m[i][j],m[j][i]=0,0 end end
    m[4][4],m[5][5]=yaw,pitch
end
-- While the camera keeps turning, no two readings belong to the same view. But
-- over half a second a hand turns it fairly evenly. So solve for the turning
-- speed too, and the position stays right without waiting for a standstill.
local SPAN_T,ROWS=.45,10
local function sweep(s,now)
    local w=s.win
    -- With many readings a shorter stretch is enough, and turns more evenly.
    while w[1] and (now-w[1].t>SPAN_T or #w>16 and now-w[1].t>.3) do table.remove(w,1) end
    if not s.home then return end
    local n,kinds,seen=0,0,{}
    for _,o in ipairs(w) do
        n=n+(o.v and 2 or 1);o.ago=now-o.t
        if not seen[o.a[1]] then seen[o.a[1]]=true;kinds=kinds+1 end
    end
    if n<ROWS or kinds<5 then return end
    s.swept=(s.swept or 0)+1
    if s.swept%2~=0 then return end
    local q0,m0=vector(s),clone(s.P)
    for i=4,5 do for j=1,N do m0[i][j],m0[j][i]=0,0 end end
    m0[4][4],m0[5][5]=.02,.02
    q0[9],q0[10]=0,0
    for i=1,N do m0[i][9],m0[i][10]=0,0 end
    for i=9,10 do m0[i]={};for j=1,10 do m0[i][j]=0 end end
    m0[9][9],m0[10][10]=.5,.15
    local q,m,cost=solve(q0,m0,s.zoom,w)
    if not q or cost*n/(n-4)>SMOOTH then return end
    local calm=abs(q[9])<.03 and abs(q[10])<.03
    for i=9,10 do m[i],q[i]=nil,nil end
    for i=1,N do m[i][9],m[i][10]=nil,nil end
    store(s,q);s.P=m
    s.angleAt=now
    s.seen=s.seen+1
    s.sweeps=(s.sweeps or 0)+1
    s.win={}
    s.settle,s.turning=nil,calm and 0 or STILL
    if calm then s.sure=s.sure+1 end
    return true
end
local GUESS={-.3,-.7,-1}
local function swing(s)
    s.turning,s.settle=STILL,nil
    s.turns=s.turns+1
    if not s.home and not s.level then
        -- Not found yet: the camera may be tilted further than assumed.
        s.fails=(s.fails or 0)+1
        if s.fails%3==0 then s.pitch=GUESS[s.fails/3%#GUESS+1] end
    end
    -- Another view, other walls.
    s.P[8][8]=max(s.P[8][8],(s.zoom*SPREAD)^2)
end
-- Returns true when the marker was used. v is nil for a bottom edge marker. For
-- one at the top edge, top is true and u is the ratio across to up.
function T.see(s,a,u,v,now,top)
    if not s.on then return end
    local o={a=a,u=u,v=v,top=top}
    -- Only the same marker, read twice, shows whether the view has stopped.
    -- Different markers also disagree when the position is off.
    local old=s.reads[a[1]]
    local still
    if old and now-old.t<.8 and (old.v==nil)==(v==nil) and old.top==top then
        -- A still view repeats to a hair. Walking shifts a marker a little, by
        -- an amount that is known. Anything beyond that is a turning camera,
        -- and even a slow turn taken for walking moves the position by yards.
        local fn=v and front or top and above or rear
        local q=vector(s)
        local wx,wy=(s.mx or 0)-old.mx,(s.my or 0)-old.my
        local a1,a2=fn(q,s.zoom,a)
        q[1],q[2]=q[1]-wx,q[2]-wy
        local b1,b2=fn(q,s.zoom,a)
        local range=sqrt((a[2]-s.x)^2+(a[3]-s.y)^2)
        local walked=max(sqrt(wx*wx+wy*wy),(s.speed or 7)*(now-old.t))
        local room=(STEADY+.6*walked/range)*(top and 2 or 1)
        if a1 and b1 then
            local du=u-old.u
            local want=a1-b1
            if not v and not top then want=want/s.span end
            still=abs(du-want)<room and (not v or abs(v-old.v-a2+b2)<room)
        else still=false end
    end
    s.reads[a[1]]={u=u,v=v,t=now,top=top,mx=s.mx or 0,my=s.my or 0}
    if s.turning>0 or s.settle then
        s.win=s.win or {}
        s.win[#s.win+1]={a=a,u=u,v=v,top=top,t=now}
        if sweep(s,now) then
            return true
        end
    else s.win=nil end
    if s.turning>0 then
        -- Take only the camera direction while the view swings, so a turn is
        -- never mistaken for movement.
        local yaw,off=s.yaw,s.off
        align(s,o)
        if s.steer then s.off=off else s.off=wrap(off-wrap(s.yaw-yaw)) end
        s.angleAt,s.miss,s.aimed=now,0,true
        if still then s.turning=s.turning-1 elseif old then s.turning=STILL end
        if s.turning==0 then s.settle={o} end
        return true
    end
    if s.settle then
        if still==false then swing(s);return end
        s.settle[#s.settle+1]=o
        s.angleAt=now
        local points,wide,high=0,false,0
        for _,p in ipairs(s.settle) do
            points=points+(p.v and 2 or 1);wide=wide or p.v
            if p.top then high=high+1;wide=wide or high>1 end
        end
        if points<(wide and SETTLE or SETTLE+2) then return end
        release(s,.09,.09)
        local q,m,cost=solve(vector(s),s.P,s.zoom,s.settle)
        if not q or cost>COST then
            -- The markers agree with each other but not with this position.
            -- home is the last certain place, far the distance walked since:
            -- the player cannot be much further off than that. Several markers
            -- can agree on a wrong spot by chance, but not again and again.
            local wideP=clone(s.P)
            local room=s.home and min(30,4+.5*s.far) or 30
            for i=1,3 do wideP[i][i]=wideP[i][i]+(i<3 and room^2 or room^2/9) end
            q,m,cost=solve(vector(s),wideP,s.zoom,s.settle)
            if (not q or cost>COST) and s.home then
                s.odd=(s.odd or 0)+1
                if s.odd>=5 then s.home,s.odd=nil,0 end
            end
        end
        if q and cost<=COST then
            -- A jump after a turn needs the next markers to agree as well.
            if (q[1]-s.x)^2+(q[2]-s.y)^2+(q[3]-s.z)^2>JUMP^2 then s.sure=0 end
            store(s,q);s.P=m;s.settle=nil
            s.seenAt,s.seen=now,s.seen+1
            return true
        end
        if #s.settle>=9 then swing(s) end
        return
    end
    local q=vector(s)
    local r=rows(q,s.zoom,o)
    if not r then
        s.miss=s.miss+1
        if s.miss>=5 then swing(s);s.miss=0 end
        return false
    end
    local m,dq,cost=clone(s.P),{0,0,0,0,0,0,0,0},0
    for _,row in ipairs(r) do cost=cost+absorb(m,dq,row[1],row[2]) end
    if cost>GATE or still==false then swing(s);return false end
    for i=1,N do q[i]=q[i]+dq[i] end
    store(s,q);s.P=m
    s.miss,s.seenAt,s.angleAt=0,now,now
    s.seen,s.sure=s.seen+1,s.sure+1
    if s.sure>=6 and T.error(s)<2.5 then s.home,s.far,s.fails,s.odd=true,0,0,0 end
    return true
end
-- A full solution from four or more markers starts the filter, and restarts
-- it when the two keep disagreeing by more than their combined uncertainty.
function T.check(s,p,now,zoom)
    -- It was worked out with the full zoom. Use the real camera distance.
    if s.dist and p.pitch and p.yaw then
        local back=zoom-s.dist
        p.x=p.x-back*cos(p.pitch)*cos(p.yaw)
        p.y=p.y-back*cos(p.pitch)*sin(p.yaw)
        p.z=p.z-back*sin(p.pitch)
    end
    if s.on then
        if s.turning>0 then return end
        local d=sqrt((p.x-s.x)^2+(p.y-s.y)^2+(p.z-s.z)^2)
        if d<=4+2*(T.error(s)+(p.spread or 1)) then s.clash=0;return end
        s.clash=s.clash+1
        if s.clash<(s.home and d>1.3*s.far+8 and 9 or 3) then return end
    end
    T.start(s,p,now,zoom)
end
-- Never show or record a guess: a recent marker and a small uncertainty.
function T.fix(s,now)
    if not s.on then return end
    local e=T.error(s)
    if now-s.angleAt>MAXAGE or e>LOST then T.lose(s);return end
    -- In the air there is no ground to record.
    if s.air and now-s.air>.95 then return nil,e end
    if e>T.GOOD or s.sure<SURE or now-s.angleAt>.8 then
        -- Too rough to record, yet good enough to point the way.
        if s.home and e<=T.ROUGH and now-s.angleAt<=.8 then return nil,e,{x=s.x,y=s.y,z=s.z,t=now,r=e,cameraYaw=s.yaw} end
        return nil,e
    end
    return {x=s.x,y=s.y,z=s.z,t=now,r=min(3,e),screen=true,cameraYaw=s.yaw,assisted=true,filtered=true}
end
-- Ask for markers that should be readable now, least recently tried first.
-- With few in front, alternate with the ones along the bottom edge.
function T.next(s,limitX,limitY)
    if not s.on or not limitX or s.t-s.angleAt>.25 or not s.aimed then return end
    s.tick=s.tick+1
    s.busy=s.home and InCombatLockdown and InCombatLockdown() and true or false
    if s.turning>0 and s.pair and s.pair[2] and (s.busy and s.tick%3~=0 and s.tick%2==0 or not s.busy and s.tick%6~=0) then
        -- Alternate two markers to notice the end of a turn quickly. In a fight
        -- the camera hardly rests, so look at more of them there.
        s.pair[1],s.pair[2]=s.pair[2],s.pair[1]
        local r=s.reads[s.pair[2][1]]
        if r and s.t-r.t<.35 then return s.pair[2] end
    end
    local q=vector(s)
    local best,rank,back,low,high,upper
    local n=0
    for _,a in ipairs(G.anchors) do
        local score=s.tried[a[1]] or -99
        local u,v=front(q,s.zoom,a)
        if u then
            if abs(u)<limitX*.97 and abs(v)<limitY*.97 then
                n=n+1
                if not rank or score<rank then best,rank=a,score end
            elseif v>limitY*1.04 and abs(u/v)<.92*limitX/limitY and (not upper or score<upper) then high,upper=a,score end
        else
            local r=rear(q,s.zoom,a)
            if r and abs(r/s.span)<.85 and (not low or score<low) then back,low=a,score end
        end
    end
    if (back or high) and (n==0 or n<3 and s.tick%2==0 or n<6 and s.tick%4==0) then
        -- Along the edges, take turns between those ahead and those behind.
        s.side=not s.side
        best=s.side and high or back or high
    end
    if best then
        s.tried[best[1]]=s.tick
        s.pair={best,s.pair and s.pair[1]}
    end
    return best
end

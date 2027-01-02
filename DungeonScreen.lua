-- Original camera pose estimator. North / west / up in yards.
-- Only public, unclamped game marker centers give full perspective rays.
local _,ns=...
local P=ns.DungeonPosition
local L={}
ns.RouteScreen=L
local anchors={
    {84,2998.71, -3050.10, 117.19},
    {85,3109.31, -4285.13, 109.45},
    {87,1857.56, -3658.47, 143.73},
    {86,2499.23, -4742.85, 93.50},
    {67,2271.09, -5340.80, 87.11},
    {61,2302.39, -2524.55, 104.40},
    {66,931.32, -1430.11, 64.67},
    {64,2721.99, -3880.64, 100.87},
    {11,1568.62, 267.97, -43.10},
    {13,-0.06, -859.91, 58.83},
    {17,-916.29, -3496.89, 70.45},
    {65,6205.88, -1949.63, 571.29},
    {26,6341.38, 557.68, 16.29},
    {559,5283.19, -3306.70, 1658.93},
    {76,-635.26, -4720.50, 5.38},
    {3242,4393.52, -2836.35, 1108.13},
    {43,283.74, -2002.76, 194.74},
    {44,3661.52, -4390.38, 113.05},
    {49,7458.45, -2487.21, 462.33},
    {33,2681.13, 1461.68, 232.88},
    {32,-3825.37, -4516.58, 10.44},
    {27,8643.59, 841.05, 23.30},
    {10,478.86, 1536.59, 131.32},
    {6,-4821.78, -1155.44, 502.21},
    {16,-1240.53, -2515.11, 22.16},
    {52,6799.24, -4742.44, 701.50},
    {30,-5407.71, -2414.30, 90.32},
    {38,-1767.64, 3263.89, 4.94},
    {14,-711.48, -515.48, 26.11},
    {41,-4373.80, 3338.65, 12.27},
    {55,-3147.39, -2842.18, 34.61},
    {62,7793.61, -2403.47, 489.32},
    {73,-6761.83, 772.03, 88.91},
    {39,-7223.97, -3734.59, 8.39},
    {79,-6113.82, -1142.70, -187.63},
    {21,-6633.99, -2180.05, 244.14},
    {37,139.24, 1325.82, 193.50},
    {77,-2380.67, -1882.67, 95.85},
    {23,1677.59, -4315.71, 61.17},
    {28,2827.34, -289.24, 107.16},
    {29,966.57, 1040.32, 104.27},
    {48,5068.40, -337.22, 367.41},
    {53,6813.06, -4611.12, 710.67},
    {58,3374.71, 996.97, 5.19},
    {63,7787.72, -2404.10, 489.56},
    {68,2327.41, -5286.89, 81.78},
    {69,7470.39, -2123.38, 492.34},
    {80,-894.59, -3773.01, 11.48},
    {3203,-7923.74, -4782.96, 21.58},
    {3276,-9104.10, -4830.47, 23.19},
}
-- Coarse starting guesses in instance yards, not recorded waypoints.
local seeds={
    [109]={-500,80,-100,500,300},
    [34]={100,0,-25,180,80},
    [289]={150,100,105,500,220},[329]={3800,-3600,140},
    [429]={250,0,-40,1100},[229]={50,-250,40},[230]={800,-350,-60},
    [349]={450,-300,-100},[2974]={3500,3250,100,1200,400},
    [3001]={-5700,-1250,30,1200,400},
    -- The entrance of every other dungeon. Without it the tracker has to search the whole
    -- world first, which takes a player who stands still. A few hundred yards off is fine.
    [209]={1214,842,9,1300,400},[36]={-16,-383,62,1300,400},[33]={-229,2109,77,1300,400},
    [43]={-163,133,-74,1300,400},[48]={-152,107,-40,1300,400},[90]={-332,-2,-151,1300,400},
    [47]={1943,1545,82,1300,400},[129]={2593,1108,51,1300,400},[70]={-227,49,-46,1300,400},
    [389]={4,-15,-18,1300,400},[3065]={-96,0,511,1300,400},
    -- The four wings of the Scarlet Monastery lie around this spot.
    [189]={1000,450,19,1700,400,900},
}
local sin,cos,abs,sqrt=math.sin,math.cos,math.abs,math.sqrt
local function normal(m,j,error)
    for i=1,5 do
        local row=m[i]
        for k=1,5 do row[k]=row[k]+j[i]*j[k] end
        row[6]=row[6]-j[i]*error
    end
end
-- Eliminate with pivoting and carry the inverse to check observability.
local function eliminate(m)
    for i=1,5 do
        local p=i
        for k=i+1,5 do if abs(m[k][i])>abs(m[p][i]) then p=k end end
        m[i],m[p]=m[p],m[i]
        local a=m[i][i]
        if abs(a)<1e-8 then return false end
        for k=i,11 do m[i][k]=m[i][k]/a end
        for j=1,5 do
            if j~=i then
                local b=m[j][i]
                for k=i,11 do m[j][k]=m[j][k]-b*m[i][k] end
            end
        end
    end
    return true
end
-- Solve the two ray constraints per landmark. Angle increments use milliradians.
-- Bottom markers measure only a bearing. Fit its unknown screen scale
-- each round by projecting the angular residuals off the screen-X vector.
-- This also removes the nuisance parameter from the pose Jacobian.
local function rearRows(m,rear,x,y,z,c,s,h,k)
    local rows,dot,norm={}, {0,0,0,0,0,0},0
    for _,o in ipairs(rear) do
        local n,w,t=o.a[2]-x,o.a[3]-y,o.a[4]-z
        local a,r=c*n+s*w,s*n-c*w
        local d=h*a+k*t
        if d>=-40 then return end
        local inv=1/(r*r+d*d)
        local row={
            1000*(d*s-r*h*c)*inv,1000*(-d*c-r*h*s)*inv,-1000*r*k*inv,
            (-d*a-h*r*r)*inv,r*(h*t-k*a)*inv,1000*math.atan2(r,-d)
        }
        norm=norm+o.b*o.b
        for i=1,6 do dot[i]=dot[i]+row[i]*o.b end
        rows[#rows+1]=row
    end
    if norm<.15 then return end
    local span=dot[6]/norm/1000
    if span<.4 or span>2.8 then return end
    local cost=0
    for j,row in ipairs(rows) do
        for i=1,6 do row[i]=row[i]-dot[i]*rear[j].b/norm end
        normal(m,row,row[6])
        cost=cost+row[6]^2
    end
    return cost,span
end
local function pose(obs,seed,rear,loose)
    local first=obs[#obs]
    local x,y,z=seed[1],seed[2],seed[3]
    local a=first.a
    local dx,dy=a[2]-x,a[3]-y
    local pitch=math.atan2(a[4]-z,sqrt(dx*dx+dy*dy))-math.atan(first.v)
    local yaw=math.atan2(dy,dx)+math.atan(first.u*cos(pitch))
    for round=1,7 do
        local m={}
        for i=1,5 do
            m[i]={0,0,0,0,0,0,0,0,0,0,0}
            m[i][6+i]=1
        end
        local c,s,h,k=cos(yaw),sin(yaw),cos(pitch),sin(pitch)
        local cost=0
        for _,o in ipairs(obs) do
            local b,u,v=o.a,o.u,o.v
            local n,w,t=b[2]-x,b[3]-y,b[4]-z
            local ahead,right=c*n+s*w,s*n-c*w
            local up,depth=h*t-k*ahead,h*ahead+k*t
            if depth<40 then return nil,"inconsistent view" end
            local f=1000/depth
            local du,dv=f*(right-u*depth),f*(up-v*depth)
            local q=k+v*h
            normal(m,{f*(u*h*c-s),f*(c+u*h*s),f*u*k,(ahead+u*h*right)/depth,-u*up/depth},du)
            normal(m,{f*q*c,f*q*s,f*(v*k-h),q*right/depth,-1-v*up/depth},dv)
            cost=cost+du*du+dv*dv
        end
        local span
        if rear then
            local extra
            extra,span=rearRows(m,rear,x,y,z,c,s,h,k)
            if not extra then return nil,"rear geometry" end
            cost=cost+extra
        end
        if not eliminate(m) then return nil,"weak geometry" end
        local mx,my,mz=m[1][6],m[2][6],m[3][6]
        if mx*mx+my*my+mz*mz<.0001 and abs(m[4][6])+abs(m[5][6])<.01 then
            local rms=sqrt(cost/(2*#obs-5+(rear and #rear-1 or 0)))
            local spread=sqrt(math.max(0,m[1][7]+m[2][8]+m[3][9]))*math.max(.10,rms)
            if not P.number(spread) or spread>(loose and 60 or 4) or rms>(loose and 3 or 1) then return nil,"weak fit" end
            return {x=x,y=y,z=z,yaw=yaw,pitch=pitch,fit=rms,spread=spread,span=span}
        end
        x,y,z=x+mx,y+my,z+mz
        yaw,pitch=yaw+m[4][6]/1000,pitch+m[5][6]/1000
        if not P.number(x) or abs(x-seed[1])+abs(y-seed[2])>(loose and 3000 or 1800) or abs(z-seed[3])>(loose and 900 or 450) or abs(pitch)>1.55 then
            return nil,"view changed"
        end
    end
    return nil,"unstable"
end
local function read(s)
    local nav=C_Navigation
    local marker=P.read(nav.GetFrame)
    if not marker then return nil,"missing" end
    if marker.IsAnchoringRestricted and P.read(marker.IsAnchoringRestricted,marker)~=false then return nil,"restricted" end
    local valid=P.read(nav.HasValidScreenPosition)
    if valid==nil then return nil,"restricted" end
    if not valid then return nil,"invalid" end
    local edge=P.read(nav.WasClampedToScreen)
    if edge==nil then return nil,"restricted" end

    local ok,x,y=pcall(marker.GetCenter,marker)
    if not ok or not P.number(x) or not P.number(y) then return nil,"restricted" end
    local root=WorldFrame or UIParent
    local scale=P.read(marker.GetEffectiveScale,marker)
    local base=P.read(root.GetEffectiveScale,root)
    local w,h=P.read(root.GetWidth,root),P.read(root.GetHeight,root)
    if not (P.number(scale) and P.number(base) and P.number(w) and P.number(h) and w>0 and h>0 and base>0 and scale>0) then return nil,"scale" end
    local value=P.read(C_CVar and C_CVar.GetCVar or GetCVar,"cameraFov")
    local angle=tonumber(value) or 90
    if angle<10 or angle>170 then return nil,"field of view" end
    local px,py=x*scale/base,y*scale/base
    s.width,s.height,s.fov=w,h,angle
    if not P.number(px) or not P.number(py) or px<0 or py<0 or px>w or py>h then return nil,edge and "edge" or "offscreen" end
    if s.lastWidth and (s.lastWidth~=w or s.lastHeight~=h or s.lastFov~=angle) then
        s.rear,s.pool,s.span,s.pending={},{},nil,nil
        s.velocity,s.motionRef=nil,nil
    end
    s.lastWidth,s.lastHeight,s.lastFov=w,h,angle
    s.sx,s.sy=px/w,py/h
    local focal=h*.5/math.tan(math.rad(angle)*.30)
    s.limitX,s.limitY,s.focal=w*.49/focal,h*.49/focal,focal
    if edge then
        local b=2*s.sx-1
        if s.sy>=0 and s.sy<=.018 and abs(b)<.91 then return nil,"edge",b end
        return nil,"edge"
    end
    local u,v=(x*scale/base-w*.5)/focal,(y*scale/base-h*.5)/focal
    if not P.number(u) or not P.number(v) or abs(u)>3 or abs(v)>2 then return nil,"offscreen" end
    return u,v
end
-- Shared projection and linear algebra for the optional stationary test.
L.geometry={pose=pose,anchors=anchors,origins=seeds,read=read,normal=normal,eliminate=eliminate,rearRows=rearRows}
function L.new(id)
    return {id=id,pool={},rear={},bottom=0,hybrid=0,attempts=0,tried={},cursor=0,cycle=0,seen=0,edges=0,bad=0,count=0,fixes=0,why="Scanning markers"}
end
-- Estimate camera angles from each ray and a rough origin. These angles
-- are used only for choosing landmarks, never as a position or facing fix.
local function consensus(obs,seed)
    local yaw,pitch={},{}
    for i,o in ipairs(obs) do
        local dx,dy,dz=o.a[2]-seed[1],o.a[3]-seed[2],o.a[4]-seed[3]
        local h=dz*sqrt((1+o.u^2+o.v^2)/math.max(1,dx*dx+dy*dy+dz*dz))
        pitch[i]=math.asin(math.max(-1,math.min(1,h)))-math.atan(o.v)
        yaw[i]=math.atan2(dy,dx)+math.atan2(o.u,cos(pitch[i])-o.v*sin(pitch[i]))
    end
    local best,k={},1
    for i=1,#obs do
        local group={}
        for j,o in ipairs(obs) do
            if cos(yaw[i]-yaw[j])>0.955 and abs(pitch[i]-pitch[j])<.18 then group[#group+1]=o end
        end
        if #group>=#best then best,k=group,i end
    end
    return best,yaw[k],pitch[k]
end
local function probe(s)
    local origin=s.seed or seeds[s.id]
    local c,d=cos(s.yawHint),sin(s.yawHint)
    local h,k=sin(s.pitchHint),cos(s.pitchHint)
    local best,score
    for _,a in ipairs(anchors) do
        if not s.pool[a[1]] then
            local x,y,z=a[2]-origin[1],a[3]-origin[2],a[4]-origin[3]
            local forward=c*x+d*y
            local depth=k*forward+h*z
            if depth>100 then
                local u,v=abs(d*x-c*y)/depth,abs(k*z-h*forward)/depth
                if u<s.limitX and v<s.limitY and (s.id~=34 or u<.76) then
                    -- Prefer untested pins, then revisit the least recently tried.
                    local rank=(s.tried[a[1]] or -50)+u+v+depth/20000
                    if not score or rank<score then best,score=a,rank end
                end
            end
        end
    end
    return best
end
-- Retain a changing set of visible landmarks and keep probing for new ones.
function L.next(s)
    s.cycle=s.cycle+1
    local oldest,n=nil,0
    for _,o in pairs(s.pool) do
        n=n+1
        if not oldest or o.t<oldest.t then oldest=o end
    end
    -- In Scholomance, search the predicted field of view first. Refresh
    -- the oldest ray before it expires and still sample rear bearings.
    if s.id==289 and n>0 and n<4 and not s.rescan and s.yawHint then
        if s.observedAt-oldest.t>=.30 or (n>=2 and s.cycle%3==0) then return oldest.a end
        if s.cycle%4~=0 then
            local candidate=probe(s)
            if candidate then s.guided=(s.guided or 0)+1;return candidate end
        end
    end
    -- Keep two or three front rays fresh while cycling through rear pins.
    if n>=2 and n<=3 and not s.rescan then
        local pick,nRear=nil,0
        for _,o in pairs(s.rear) do
            nRear=nRear+1
            if not pick or o.t<pick.t then pick=o end
        end
        if s.cycle%3==0 then return oldest.a end
        if s.id==34 and s.yawHint and s.cycle-s.hintAt<8 and s.cycle%5==0 then
            local front=probe(s)
            if front then s.guided=(s.guided or 0)+1;return front end
        end
        if nRear>=5 and s.cycle%11~=0 then return pick.a end
        -- Look behind the inferred camera while front rays are scarce.
        if s.yawHint and s.cycle-s.hintAt<8 and s.cycle%4~=0 then
            local origin=s.seed or seeds[s.id]
            local c,d=cos(s.yawHint),sin(s.yawHint)
            local best,rank
            for _,a in ipairs(anchors) do
                if not s.rear[a[1]] and not s.pool[a[1]] then
                    local x,y=a[2]-origin[1],a[3]-origin[2]
                    local back=-c*x-d*y
                    if back>100 and abs(d*x-c*y)<1.7*back then
                        local score=(s.tried[a[1]] or -50)+back/15000
                        if not rank or score<rank then best,rank=a,score end
                    end
                end
            end
            if best then return best end
        end
    end
    if not s.rescan and (n>=7 or (n>=4 and s.cycle%4~=0) or (n>=2 and s.cycle%3==0)) then return oldest.a end
    s.rescan=nil
    if s.yawHint and s.cycle-s.hintAt<8 and s.cycle%5~=0 then
        local candidate=probe(s)
        if candidate then s.guided=(s.guided or 0)+1;return candidate end
    end
    for i=1,#anchors do
        s.cursor=s.cursor%#anchors+1
        local a=anchors[s.cursor]
        if not s.pool[a[1]] then return a end
    end
    return oldest.a
end
-- Express each older landmark relative to the camera at the newest reading.
-- No extrapolated player position is emitted. Require measured displacement,
-- game speed agreement and a better fit to the same markers.
local function aligned(list,now,v)
    if not list then return end
    local out={}
    for i,o in ipairs(list) do
        local dt=now-o.t
        local a=o.a
        out[i]={u=o.u,v=o.v,b=o.b,a={a[1],a[2]+dt*v.x,a[3]+dt*v.y,a[4]}}
    end
    return out
end
local function movingPose(s,obs,origin,rear,now)
    local result,why=pose(obs,origin,rear)
    local v=s.velocity
    if not v or now-v.t>.55 then return result,why end
    local speed=P.read(GetUnitSpeed,"player")
    if not P.number(speed) or speed<2 or abs(speed-v.speed)>1.5 then
        s.velocity=nil
        return result,why
    end
    local alt=pose(aligned(obs,now,v),origin,aligned(rear,now,v))
    if alt and (not result or alt.fit<result.fit*.9 and alt.spread<=result.spread+.2) then
        alt.compensated=true
        return alt
    end
    return result,why
end
local function measureMotion(s,p)
    local ref=s.motionRef
    if not ref or p.t-ref.t>.7 then
        s.motionRef,s.velocity=p,nil
    elseif p.t-ref.t>=.34 then
        local dt=p.t-ref.t
        local dx,dy=p.x-ref.x,p.y-ref.y
        local d=sqrt(dx*dx+dy*dy)
        local speed=P.read(GetUnitSpeed,"player")
        s.motionRef,s.velocity=p,nil
        if P.number(speed) and speed>=2 and speed<=14 and d>1 and abs(d/dt-speed)<speed*.45 and abs(p.z-ref.z)<1.5 then
            s.velocity={x=speed*dx/d,y=speed*dy/d,t=p.t,speed=speed}
        end
    end
end
function L.observe(s,a,now)
    s.tried[a[1]]=s.cycle
    s.sx,s.sy,s.rearFit,s.usedRear=nil,nil,nil,false
    local u,v,b=read(s)
    if s.id==34 and u and abs(u)>=.76 then u,v=nil,"side distortion" end
    s.turn,s.calSide=false,nil
    if s.id==289 then
        s.observedAt=now
        -- The selector must never count expired rays as usable landmarks.
        for id,o in pairs(s.pool) do if now-o.t>.55 then s.pool[id]=nil end end
        if not next(s.pool) then s.yawHint=nil end
    end
    if s.id==429 or s.id==34 or s.id==289 then
        -- Compare the same landmark across frames, not different landmarks
        -- selected in succession. Discard pre-turn rays before fitting.
        local old=s.pool[a[1]]
        local rear=s.rear[a[1]]
        if (old and now-old.t<.55 and (v=="edge" or (u and (u-old.u)^2+(v-old.v)^2>.0025)))
          or (rear and now-rear.t<.55 and b and abs(b-rear.b)>.055) then
            s.turn,s.pool,s.rear,s.pending,s.yawHint=true,{},{},nil,nil
            s.velocity,s.motionRef=nil,nil
            s.turns=(s.turns or 0)+1
        end
    end
    s.rear[a[1]]=nil
    local backs={}
    for id,o in pairs(s.rear) do
        if now-o.t>.55 then s.rear[id]=nil else backs[#backs+1]=o end
    end
    if b then
        s.bottom=s.bottom+1
        s.rear[a[1]]={a=a,b=b,t=now}
    end
    s.pool[a[1]]=nil
    if not u then
        if v=="edge" then s.edges=s.edges+1 else s.bad=s.bad+1 end
        s.last=v
        s.count=0
        for _,o in pairs(s.pool) do if now-o.t<=.55 then s.count=s.count+1 end end
        return
    end
    if s.u==u and s.v==v and s.pin~=a[1] then s.bad=s.bad+1;s.last="unchanged";return end
    s.seen=s.seen+1;s.last="visible"
    s.u,s.v,s.pin=u,v,a[1]
    local obs={}
    for _,o in pairs(s.pool) do
        if now-o.t<=.55 then obs[#obs+1]=o end
    end
    local current={a=a,u=u,v=v,t=now}
    s.pool[a[1]]=current
    obs[#obs+1]=current
    s.count=#obs
    local origin=s.seed or seeds[s.id]
    -- One ray can guide the search, but cannot produce a position.
    if s.id==289 and #obs==1 then
        local _,yaw,pitch=consensus(obs,origin)
        s.yawHint,s.pitchHint,s.hintAt=yaw,pitch,s.cycle
    end
    local result,why
    if #obs>=4 then result,why=movingPose(s,obs,origin,nil,now) end
    s.inliers=0
    if not result and #obs>=2 then
        local group,yaw,pitch=consensus(obs,origin)
        if #group>=2 and #group>#obs/2 then
            s.yawHint,s.pitchHint,s.hintAt=yaw,pitch,s.cycle
            if #group<#obs then
                local dropped=#obs-#group
                s.rotated=(s.rotated or 0)+dropped
                s.conflicts=(s.conflicts or 0)+dropped
                s.pool={}
                for _,o in ipairs(group) do s.pool[o.a[1]]=o end
                obs=group
                s.count=#obs
                s.rescan=true
                if group[#group]~=current then
                    s.lastFit="direction conflict";s.why="Replacing marker"
                    return
                end
                if #obs>=4 then result,why=movingPose(s,obs,origin,nil,now) end
            end
        end
    end
    -- Only a fresh front observation may advance the route. Use multiple
    -- distinct bearings and keep the same residual and uncertainty tests.
    if not result and #obs>=2 and #backs>=4 and 2*#obs+#backs>=9 then
        s.usedRear=true
        s.attempts=s.attempts+1
        result,s.rearFit=movingPose(s,obs,origin,backs,now)
        if result then
            s.rearFit="fit"
            if s.span and abs(result.span-s.span)>.008 then
                s.pending=nil
                s.rearFit="scale changed"
                s.span=nil
                result=nil
            else s.span=result.span end
        end
    end
    if not result and #obs<4 then s.why=s.rearFit or "Need more markers";return end
    if not result then
        s.why,s.lastFit,s.pending=why,why,nil
        s.failures=(s.failures or 0)+1
        if s.failures>=3 then
            local oldest=obs[1]
            for _,o in ipairs(obs) do if o.t<oldest.t then oldest=o end end
            s.pool[oldest.a[1]]=nil
            s.count,s.failures,s.rescan=#obs-1,0,true
            s.rotated=(s.rotated or 0)+1
        end
        return
    end
    s.yawHint,s.pitchHint,s.hintAt=result.yaw,result.pitch,s.cycle
    s.inliers,s.failures,s.lastFit=#obs,0,"fit"
    local zoom=P.read(GetCameraZoom)
    if not P.number(zoom) or zoom<0 or zoom>100 then s.why="Zoom unavailable";return end
    local x=result.x+zoom*cos(result.pitch)*cos(result.yaw)
    local y=result.y+zoom*cos(result.pitch)*sin(result.yaw)
    local z=result.z+zoom*sin(result.pitch)-2
    local seed=seeds[s.id]
    if not (P.number(x) and P.number(y) and P.number(z)) or abs(x-seed[1])>(seed[4] or 850) or abs(y-seed[2])>(seed[4] or 850) or abs(z-seed[3])>(seed[5] or 220) then
        s.why="Outside dungeon";return
    end
    local prev=s.pending
    s.pending={x=x,y=y,z=z,t=now}
    if not prev or now-prev.t>.6 or (x-prev.x)^2+(y-prev.y)^2+(z-prev.z)^2>(2+15*(now-prev.t))^2 then
        s.why="Checking position";return
    end
    if s.id==34 or s.id==289 then measureMotion(s,s.pending) end
    s.seed={result.x,result.y,result.z}
    if result.span then s.hybrid=s.hybrid+1 end
    s.why="Live";s.fixes=s.fixes+1
    s.fit,s.spread=result.fit,result.spread
    return {x=x,y=y,z=z,t=now,r=result.spread,compensated=result.compensated,screen=true,assisted=result.span~=nil,cameraYaw=result.yaw}
end


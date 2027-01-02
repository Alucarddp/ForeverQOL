-- Guidance along a recorded route. Works out how far along the path the player
-- is and aims at a spot further on, so a missed point never turns the arrow
-- around. Reads recordings without changing them.
local _,ns=...
local F={}
ns.RouteFollow=F
F.HOP=14 -- yards bridged in a straight line after losing the position briefly
local sqrt,abs,min,max=math.sqrt,math.abs,math.min,math.max
local AHEAD,NEAR,FAR=16,15,30
local function dist(a,b) return sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
-- Fights leave short loops. Skip any that come back to the same spot, unless a
-- named stop lies on them.
function F.path(route,limit)
    local n=min(limit or #route,#route)
    local out,i={},1
    while i<=n do
        local p=route[i]
        out[#out+1]={x=p.x,y=p.y,z=p.z,label=p.label,gap=p.gap,index=i}
        local travel,skip=0,nil
        for j=i+1,n do
            local q=route[j]
            travel=travel+dist(route[j-1],q)
            if travel>90 then break end
            if travel>8 and abs(q.z-p.z)<3 and dist(p,q)<5 then skip=j end
            if q.label then break end
        end
        i=skip or i+1
        if skip and skip==n then i=n+1;if route[n].label then out[#out].label=route[n].label end
        elseif skip then i=skip+1;if route[skip].label then out[#out].label=route[skip].label end end
    end
    local at=0
    for k,p in ipairs(out) do
        if k>1 then at=at+dist(out[k-1],p) end
        p.at=at
    end
    out.length=at
    return out
end
-- How much of a recording was measured rather than guessed across a gap.
function F.quality(route)
    local solid,gaps=0,0
    for i=2,#route do
        local d=dist(route[i-1],route[i])
        if route[i].gap and d>F.HOP then gaps=gaps+d else solid=solid+d end
    end
    return solid,gaps
end
function F.new(route,limit)
    return {path=F.path(route,limit),s=0}
end
local function spot(path,s)
    s=max(0,min(path.length,s))
    for k=2,#path do
        local b=path[k]
        if b.at>=s then
            local a=path[k-1]
            local t=b.at>a.at and (s-a.at)/(b.at-a.at) or 1
            return {x=a.x+(b.x-a.x)*t,y=a.y+(b.y-a.y)*t,z=a.z+(b.z-a.z)*t},k
        end
    end
    local p=path[#path]
    return {x=p.x,y=p.y,z=p.z},#path
end
-- A place on the route, as far beyond the current progress as asked.
function F.ahead(g,distance) return (spot(g.path,g.s+distance)) end
local function nearest(path,f,from,to,bias)
    local best,where,off
    for k=2,#path do
        local a,b=path[k-1],path[k]
        if b.at>=from and a.at<=to then
            local x,y,z=b.x-a.x,b.y-a.y,b.z-a.z
            local l=x*x+y*y+z*z
            local t=l>0 and max(0,min(1,((f.x-a.x)*x+(f.y-a.y)*y+(f.z-a.z)*z)/l)) or 0
            local dz=f.z-a.z-z*t
            local d=sqrt((f.x-a.x-x*t)^2+(f.y-a.y-y*t)^2+dz*dz)
            local s=a.at+(b.at-a.at)*t
            if s>=from-.01 and s<=to+.01 and abs(dz)<7 then
                local score=d+(bias and .06*abs(s-bias) or 0)
                if not best or score<best then best,where,off=score,s,d end
            end
        end
    end
    return where,off
end
-- The path in equal steps, made once. For drawing it and for finding its corners.
F.STEP=3
function F.even(path)
    if path.even then return path.even end
    local out,k={},2
    for at=0,path.length,F.STEP do
        while k<#path and path[k].at<at do k=k+1 end
        local a,b=path[k-1],path[k]
        if not b then break end
        local t=b.at>a.at and min(1,(at-a.at)/(b.at-a.at)) or 1
        out[#out+1]={x=a.x+(b.x-a.x)*t,y=a.y+(b.y-a.y)*t}
    end
    local stop=path[#path]
    if stop then out[#out+1]={x=stop.x,y=stop.y} end
    path.even=out
    return out
end
-- Corners: where the nine yards behind and the nine ahead differ by 45 degrees or more.
-- One corner for each bend, at its sharpest spot. Positive is to the left.
local SHARP=math.rad(45)
function F.corners(path)
    if path.corners then return path.corners end
    local e,out,best=F.even(path),{},nil
    for i=4,#e-3 do
        local a,m,b=e[i-3],e[i],e[i+3]
        local ax,ay,bx,by=m.x-a.x,m.y-a.y,b.x-m.x,b.y-m.y
        local turn=0
        if ax*ax+ay*ay>16 and bx*bx+by*by>16 then turn=math.atan2(ax*by-ay*bx,ax*bx+ay*by) end
        if abs(turn)<SHARP then best=nil
        elseif best and best.turn*turn>0 then
            if abs(turn)>abs(best.turn) then best.turn,best.at=turn,(i-1)*F.STEP end
        else best={turn=turn,at=(i-1)*F.STEP};out[#out+1]=best end
    end
    -- A step aside and back, such as around a mob, is no corner.
    local kept,i={},1
    while i<=#out do
        local c,n=out[i],out[i+1]
        local near=n and n.at-c.at<=24 and n.turn*c.turn<0
        if near then
            local p,q=c.at/F.STEP+1,n.at/F.STEP+1
            local a,b,d=e[max(1,p-4)],e[q],e[min(#e,q+4)]
            local ax,ay,bx,by=e[p].x-a.x,e[p].y-a.y,d.x-b.x,d.y-b.y
            near=abs(math.atan2(ax*by-ay*bx,ax*bx+ay*by))<math.rad(35)
        end
        if near then i=i+2 else kept[#kept+1]=c;i=i+1 end
    end
    path.corners=kept
    return kept
end
-- The next corner within reach: how far, and which way.
function F.corner(g,reach,walked)
    if not g.joined or g.lost then return end
    for _,c in ipairs(F.corners(g.path)) do
        local left=c.at-g.s-(walked or 0)
        if left>reach then return end
        if left>-2 then return max(0,left),c.turn end
    end
end
-- The next place where the route goes down over an edge: how far, and how deep.
function F.jump(g,reach)
    if not g.joined or g.lost then return end
    local path=g.path
    if not path.jumps then
        path.jumps={}
        for k=2,#path do
            local a,b=path[k-1],path[k]
            local deep=a.z-b.z
            if b.gap and deep>6 and sqrt((a.x-b.x)^2+(a.y-b.y)^2)<1.3*deep then path.jumps[#path.jumps+1]={at=a.at,deep=deep} end
        end
    end
    for _,j in ipairs(path.jumps) do
        local left=j.at-g.s
        if left>reach then return end
        if left>-3 then return max(0,left),j.deep end
    end
end
-- What to do now in words, and always the same as the arrow shows: angle is where it points,
-- positive to the left. Only while it points straight on the next corner gets its turn.
-- was: the word of a moment ago, so it does not flicker between two.
function F.steer(angle,left,turn,was)
    if angle then
        angle=math.atan2(math.sin(angle),math.cos(angle))
        local a=abs(angle)
        local side=angle>0 and "left" or "right"
        local function over(limit,past) return a>limit+(past and -.08 or .08) end
        if over(2.5,was==3) then return "Turn around",3 end
        if over(1.05,was==2 or was==3) then return "Turn "..side,2 end
        if over(.42,was and was>0) then return "Slightly "..side,1 end
    end
    if not left then return nil,0 end
    local yards=max(5,math.floor(left/5+.5)*5)
    if abs(turn)>2.4 then return ("Turn around in %d yd"):format(yards),0 end
    return ("%s in %d yd"):format(turn>0 and "Left" or "Right",yards),0
end
-- Jump to a recorded point, used by the Prev and Next buttons.
function F.seek(g,index)
    for _,p in ipairs(g.path) do
        if p.index>=index then g.s=p.at;g.joined=true;return end
    end
    g.s=g.path.length
end
function F.update(g,f,now)
    local path=g.path
    if #path<2 then return end
    local s,off
    -- After a while without a position the player can be as much further on as one rides in
    -- that time. Without this the arrow first points back to where it last saw him.
    if g.joined then s,off=nearest(path,f,g.s-8,g.s+45+min(350,16*max(0,now-(g.on or now))),g.s) end
    if s and off<=NEAR then
        g.on=now
        -- Progress only moves forward; a step back in a fight changes nothing.
        g.s=max(g.s,s);g.lost=nil
    else
        g.lost=g.lost or now
        -- Off the route for a while, or just starting: rejoin the closest part.
        if not g.joined or now-g.lost>4 then
            local a,b=nearest(path,f,0,path.length)
            if a and b<=FAR then g.s,g.joined,g.lost,off=a,true,nil,b end
        end
    end
    local here=spot(path,g.s)
    -- Look further ahead on straight parts, less around corners.
    local goal,k
    for ahead=AHEAD,4,-3 do
        goal,k=spot(path,g.s+ahead)
        local ok=true
        for _,step in ipairs({.33,.66}) do
            local m=spot(path,g.s+ahead*step)
            local ex,ey=here.x+(goal.x-here.x)*step,here.y+(goal.y-here.y)*step
            if (m.x-ex)^2+(m.y-ey)^2>4 then ok=false end
        end
        if ok then break end
    end
    -- A place to stand on before going on, such as the edge of a jump: no short cut there.
    local wait=g.hold and g.joined and not g.lost and g.s<g.hold-1
    if wait and path[k].at>g.hold then goal,k=spot(path,g.hold) end
    -- Where the route doubles back, the spot ahead can be right here. That bit
    -- counts as walked, unless a named stop lies on it: then go there first.
    if g.joined and not g.lost and not (wait and g.hold-g.s<12) then
        local far=4
        while (goal.x-f.x)^2+(goal.y-f.y)^2<9 and far<40 and g.s+far<path.length do
            local stop
            for _,p in ipairs(path) do
                if p.label and p.at>g.s+3 and p.at<=g.s+far then stop=p;break end
            end
            if stop then
                if (stop.x-f.x)^2+(stop.y-f.y)^2>=9 then goal,k=spot(path,stop.at);break end
                g.s=stop.at;far=4
            end
            far=far+3
            goal,k=spot(path,g.s+far)
            local dx,dy=goal.x-f.x,goal.y-f.y
            if dx*dx+dy*dy<9 and abs(goal.z-f.z)<4 then g.s=g.s+far;far=4 end
        end
    end
    if g.lost or not g.joined then goal,k=here,select(2,spot(path,g.s)) end
    local out={x=goal.x,y=goal.y,z=goal.z,gap=path[k].gap,index=path[k].index,
        left=path.length-g.s,off=off,lost=not g.joined or g.lost~=nil}
    for q=1,#path do
        if path[q].label and path[q].at>g.s+3 then out.label,out.toLabel=path[q].label,path[q].at-g.s;break end
    end
    out.done=g.joined and not g.lost and out.left<4
    return out
end

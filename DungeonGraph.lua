-- Joins every recording of a dungeon into one map of walked ground and finds
-- the shortest known way between two places on it.
local _,ns=...
local G={}
ns.RouteGraph=G
local sqrt,floor,abs,max,min=math.sqrt,math.floor,math.abs,math.max,math.min
local LIMIT,CELL,LINK=2500,12,4.5
local function dist(a,b) return sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
local function join(a,b,cost,gap,down)
    a.to[#a.to+1]=b;a.cost[#a.cost+1]=cost
    if not down then b.to[#b.to+1]=a;b.cost[#b.cost+1]=cost end
    if gap then a.gaps=a.gaps or {};a.gaps[b]=true;b.gaps=b.gaps or {};b.gaps[a]=true end
end
local function key(x,y) return floor(x/CELL)*4096+floor(y/CELL) end
-- lists: any number of recordings, each an array of {x,y,z,gap,label}.
-- pause: called between steps, so the work can be spread over many frames.
-- floors: heights of the ready-made route near a place, if there is one.
function G.build(lists,pause,floors)
    pause=pause or function() end
    -- Older recordings slipped to a wrong height at times, which looks like a way
    -- through the floor. Where the real floor is known, leave such points out.
    local function slipped(p)
        local near
        for _,f in ipairs(floors(p.x,p.y) or {}) do
            if f[2]<5 then
                if abs(f[1]-p.z)<3.5 then return false end
                near=true
            end
        end
        return near
    end
    local order={}
    for i,path in ipairs(lists) do
        if #path>1 then
            local solid,gaps=ns.RouteFollow.quality(path)
            order[#order+1]={path=path,index=i,score=solid-2*gaps}
            pause()
        end
    end
    table.sort(order,function(a,b)
        if (a.path.sure or false)~=(b.path.sure or false) then return a.path.sure==true end
        if a.score==b.score then return a.index<b.index end
        return a.score>b.score
    end)
    local g={nodes={},stops={},runs={}}
    local grid={}
    local marked={}
    for n,item in ipairs(order) do
        local path=item.path
        -- Enough ground known: only a recording with a new boss still counts.
        local full,new=n>1 and #g.nodes+#path>LIMIT,nil
        for _,p in ipairs(path) do
            if p.label and p.label~="Start" and not marked[p.label] then new=true end
        end
        if not full or new and #g.nodes+#path<=2*LIMIT then
        for _,p in ipairs(path) do if p.label then marked[p.label]=true end end
        local run,prev={stops={},index=item.index,sure=path.sure},nil
        g.runs[#g.runs+1]=run
        local check,off=floors and not path.sure,{}
        if check then
            local near,bad=0,0
            for i,p in ipairs(path) do
                local out=slipped(p)
                if out~=nil then near=near+1 end
                if out then off[i]=true;bad=bad+1 end
                pause()
            end
            -- Mostly at another height: a different part of the dungeon, above or below.
            if bad>.3*near then check,off=false,{} end
        end
        for i,p in ipairs(path) do
            if off[i] and not p.label then prev=nil
            else
            local q={x=p.x,y=p.y,z=p.z,run=run,at=i,to={},cost={}}
            g.nodes[#g.nodes+1]=q
            local rise=prev and abs(prev.z-q.z) or 0
            if prev and not (check and rise>3 and rise>1.1*sqrt((prev.x-q.x)^2+(prev.y-q.y)^2)) and not (check and p.gap and rise>4) then
                local d=dist(prev,q)
                -- A gap may cut through a wall. Use one only when nothing else fits.
                -- A short one is only a moment without a position.
                local gap=p.gap and (d>ns.RouteFollow.HOP or p.drop)
                -- On a ready-made route a player really went that way.
                -- Steeper than any stairs: a drop from a ledge. No way back up.
                local fall,flat=prev.z-q.z,sqrt((prev.x-q.x)^2+(prev.y-q.y)^2)
                local down=gap and (p.drop or fall>8 and flat<(path.sure and 1.3 or .8)*fall)
                join(prev,q,gap and (path.sure and d*2+(path.extra or 0) or d*4+20) or p.gap and d*1.2 or d,gap,down)
                if not gap then
                    local k=key((prev.x+q.x)/2,(prev.y+q.y)/2)
                    grid[k]=grid[k] or {}
                    grid[k][#grid[k]+1]={prev,q}
                end
            end
            if p.label and p.label~="Start" then
                run.stops[#run.stops+1]=q
                g.stops[#g.stops+1]={label=p.label,node=q,gap=p.gap,index=item.index}
            end
            prev=q
            end
            pause()
        end
        end
    end
    -- Where two stretches pass the same spot, allow changing between them.
    for _,q in ipairs(g.nodes) do
        pause()
        local best={}
        for i=-1,1 do for j=-1,1 do
            for _,s in ipairs(grid[key(q.x+i*CELL,q.y+j*CELL)] or {}) do
                local a,b=s[1],s[2]
                if a~=q and b~=q and (a.run~=q.run or abs(a.at-q.at)>3) then
                    local x,y,l=b.x-a.x,b.y-a.y,(b.x-a.x)^2+(b.y-a.y)^2
                    local t=l>0 and max(0,min(1,((q.x-a.x)*x+(q.y-a.y)*y)/l)) or 0
                    local dx,dy,dz=q.x-a.x-x*t,q.y-a.y-y*t,q.z-a.z-(b.z-a.z)*t
                    local d=sqrt(dx*dx+dy*dy)
                    local slot=a.run
                    if d<LINK and abs(dz)<3 and (not best[slot] or d<best[slot][1]) then best[slot]={d,a,b,a.x+x*t,a.y+y*t,a.z+(b.z-a.z)*t} end
                end
            end
        end end
        -- Every other run that came past here confirms this spot, and pulls it
        -- towards the middle of where you usually walk.
        local n,sx,sy,sz=1,q.x,q.y,q.z
        for slot,v in pairs(best) do
            if slot~=q.run then n,sx,sy,sz=n+1,sx+v[4],sy+v[5],sz+v[6] end
        end
        q.runs,q.mx,q.my,q.mz=n,sx/n,sy/n,sz/n
        -- A ready-made route comes from several players and needs no confirming.
        if q.run.sure then q.runs,q.mx,q.my,q.mz=max(3,n),q.x,q.y,q.z end
        for _,v in pairs(best) do
            join(q,v[2],dist(q,v[2])+1);join(q,v[3],dist(q,v[3])+1)
        end
    end
    return g
end
local function push(h,cost,node)
    local i=#h+1
    h[i]={cost,node}
    while i>1 do
        local p=floor(i/2)
        if h[p][1]<=h[i][1] then break end
        h[p],h[i]=h[i],h[p];i=p
    end
end
local function pop(h)
    local top,n=h[1],#h
    h[1]=h[n];h[n]=nil;n=n-1
    local i=1
    while true do
        local c=i*2
        if c>n then break end
        if c<n and h[c+1][1]<h[c][1] then c=c+1 end
        if h[i][1]<=h[c][1] then break end
        h[i],h[c]=h[c],h[i];i=c
    end
    return top
end
-- Entry points onto the map near a position.
function G.near(g,f)
    local out,best,where={},math.huge,nil
    for _,q in ipairs(g.nodes) do
        local dz=abs(q.z-f.z)
        if dz<60 then
            local d=dist(q,f)
            if d<10 and dz<5 then out[#out+1]={q,d} end
            -- Prefer the same floor over a nearer spot above or below.
            d=d+3*max(0,dz-6)
            if d<best then best,where=d,q end
        end
    end
    if #out==0 and where and best<220 then out[1]={where,best} end
    return out,best
end
-- Ground walked in one run only counts as longer than ground walked every time,
-- so a single detour or wipe does not become the route.
local habit={1.5,1.15}
-- Returns a path of points ending at one of the goal nodes, and its length.
function G.path(g,f,goals)
    local starts=G.near(g,f)
    if #starts==0 then return end
    local goal={}
    for _,q in ipairs(goals) do goal[q]=true end
    local cost,from,done,h={},{},{},{}
    for _,s in ipairs(starts) do
        cost[s[1]]=s[2]*1.5
        push(h,cost[s[1]],s[1])
    end
    local hit
    while #h>0 do
        local top=pop(h)
        local q=top[2]
        if not done[q] then
            done[q]=true
            if goal[q] then hit=q;break end
            for i,n in ipairs(q.to) do
                local c=top[1]+q.cost[i]*(habit[min(q.runs or 1,n.runs or 1)] or 1)
                if not done[n] and (not cost[n] or c<cost[n]) then
                    cost[n],from[n]=c,q
                    push(h,c,n)
                end
            end
        end
    end
    if not hit then return end
    local back,q={},hit
    while q do back[#back+1]=q;q=from[q] end
    local out={{x=f.x,y=f.y,z=f.z}}
    for i=#back,1,-1 do
        local p,prev=back[i],back[i+1]
        if i<#back or dist(p,f)>1 then
            local own=i==1 -- the boss itself stays where it was marked
            out[#out+1]={x=own and p.x or p.mx or p.x,y=own and p.y or p.my or p.y,z=own and p.z or p.mz or p.z,gap=prev and prev.gaps and prev.gaps[p] or not prev and dist(p,f)>25 or nil}
        end
    end
    if #out==1 then out[2]={x=hit.x,y=hit.y,z=hit.z} end
    local length=0
    for i=2,#out do length=length+dist(out[i-1],out[i]) end
    return out,length
end
-- The long drops of the ready-made route: the edge, and the height below it.
local ledges={}
function G.drops(id)
    if ledges[id] then return ledges[id] end
    local out={}
    local function add(path)
        for i=2,#(path or {}) do
            local a,b=path[i-1],path[i]
            if b.gap and a.z-b.z>12 then out[#out+1]={a.x,a.y,a.z,b.z} end
        end
    end
    local made=ns.RoutePaths and ns.RoutePaths[id]
    while made do
        add(made);add(made.skip)
        for _,link in ipairs(made.links) do add(link) end
        made=made.more
    end
    ledges[id]=out
    return out
end
-- Heights of the ready-made route near a place, for the position tracker.
local grounds={}
function G.floors(id,x,y)
    local made=ns.RoutePaths and ns.RoutePaths[id]
    if not made then return end
    local grid=grounds[id]
    if not grid then
        grid={};grounds[id]=grid
        local function add(path)
            for i=2,#path do
                local a,b=path[i-1],path[i]
                if not b.gap then
                    local n=max(1,floor(dist(a,b)/2+.5))
                    for j=0,n do
                        local t=j/n
                        local p={a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t,a.z+(b.z-a.z)*t}
                        local k=key(p[1],p[2])
                        grid[k]=grid[k] or {}
                        grid[k][#grid[k]+1]=p
                    end
                end
            end
        end
        while made do
            add(made)
            for _,link in ipairs(made.links) do add(link) end
            made=made.more
        end
    end
    local out={}
    for i=-1,1 do for j=-1,1 do
        for _,p in ipairs(grid[key(x+i*CELL,y+j*CELL)] or {}) do
            local d=sqrt((p[1]-x)^2+(p[2]-y)^2)
            if d<12 then
                -- Keep the nearest spot of every floor.
                local seen
                for _,f in ipairs(out) do
                    if abs(f[1]-p[3])<3 then seen=true;if d<f[2] then f[1],f[2]=p[3],d end end
                end
                if not seen then out[#out+1]={p[3],d} end
            end
        end
    end end
    return out
end

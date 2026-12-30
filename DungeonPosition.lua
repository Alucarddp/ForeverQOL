-- Shared read-only provider interface. Each fix carries its own frame identity.
local _,ns=...
local P={}
ns.DungeonPosition=P
function P.number(v)
    return (not issecretvalue or not issecretvalue(v)) and type(v)=="number" and v==v and math.abs(v)<math.huge
end
function P.read(fn,...)
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,...)
    if ok and (not issecretvalue or not issecretvalue(v)) then return v end
end
local number,read=P.number,P.read
local function clean(v) if number(v) then return v end end
function P.sample(mode)
    local name,kind,_,_,_,_,_,id=GetInstanceInfo()
    if not number(id) or (issecretvalue and (issecretvalue(name) or issecretvalue(kind))) or kind~="party" then return end
    if mode=="Grid" then
        local e=ns.DungeonGrid
        local f=e and e.raw
        if id==34 and e and not e.route and e.live and f and GetTime()-f.t<=1.5 then
            return {provider="Grid",frame="FQOL/grid-v1/34",instance=34,dungeon=name,floor="Stockade main floor",units="yards",x=f.x,y=f.y,z=f.z,age=GetTime()-f.t,residual=f.r,speed=f.speed,movementHeading=f.heading and math.rad(f.heading),timestamp=time()}
        end
        return
    end
    if mode=="Survey" then return P.independent and P.independent() end
    local provider,x,y,z,h,age,speed,res
    if mode=="Auto" or mode=="Native" then
        if UnitPosition then
            local ok,a,b,c,map=pcall(UnitPosition,"player")
            if ok and number(map) and map==id and number(a) and number(b) and number(c) then
                provider,x,y,z,age="Native",a,b,c,0
                speed=read(GetUnitSpeed,"player")
            end
        end
    end
    if not provider then return end
    return {provider=provider,frame=provider.."/instance/"..id,units="yards",instance=id,dungeon=name,
        floor=id==34 and "Stockade main floor" or nil,x=x,y=y,z=z,age=age,speed=clean(speed),
        movementHeading=clean(h),facing=clean(read(GetPlayerFacing)),residual=clean(res),timestamp=time()}
end

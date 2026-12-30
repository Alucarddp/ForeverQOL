-- Small, opt-in stationary survey. Coordinates below are game TaxiNodes facts
-- (Forever 1.60.1.71091, via Checkov23's MIT Data/TaxiNodes.lua; see notices).
local _,ns=...
local P=ns.DungeonPosition
local anchors={{2,-8832.77,478.62,109.62},{4,-10628.89,1036.68,34.06},
    {5,-9429.10,-2231.40,68.65},{6,-4821.78,-1155.44,502.21},{16,-1240.53,-2515.11,22.16}}
-- Subtract squared range equations and solve least squares with pivoting.
local function linearSystem(m)
    for j=1,3 do
        local pivot=j
        for i=j+1,3 do if math.abs(m[i][j])>math.abs(m[pivot][j]) then pivot=i end end
        m[j],m[pivot]=m[pivot],m[j]
        local div=m[j][j];if math.abs(div)<1e-8 then return end
        for k=j,4 do m[j][k]=m[j][k]/div end
        for i=1,3 do if i~=j then
            local factor=m[i][j];for k=j,4 do m[i][k]=m[i][k]-factor*m[j][k] end
        end end
    end
    return m[1][4],m[2][4],m[3][4]
end
local function solve(ranges)
    local m={{0,0,0,0},{0,0,0,0},{0,0,0,0}}
    local a=anchors[1]
    for i=2,#anchors do
        local b=anchors[i]
        local v={};local rhs=ranges[1]^2-ranges[i]^2
        for j=1,3 do v[j]=2*(b[j+1]-a[j+1]);rhs=rhs+b[j+1]^2-a[j+1]^2 end
        for j=1,3 do
            for k=1,3 do m[j][k]=m[j][k]+v[j]*v[k] end
            m[j][4]=m[j][4]+v[j]*rhs
        end
    end
    local x,y,z=linearSystem(m)
    if not x then return end
    local err=0
    for i,b in ipairs(anchors) do
        local d=math.sqrt((x-b[2])^2+(y-b[3])^2+(z-b[4])^2)-ranges[i];err=err+d*d
    end
    return x,y,z,math.sqrt(err/#anchors)
end
P.surveyMath={anchors=anchors,solve=solve,system=linearSystem}
local fix
function P.independent()
    if fix and GetTime()-fix.at<=1.5 then fix.age=GetTime()-fix.at;return fix end
end
function P.survey()
    if P.gridActive then return "Close the continuous locator first." end
    fix=nil
    local _,_,_,_,_,_,_,id=GetInstanceInfo()
    if not P.number(id) or id~=34 then return "Stockade only." end
    if InCombatLockdown() or P.read(GetUnitSpeed,"player")~=0 then return "Stand still outside combat." end
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not loaded then return "Cannot check competing addons." end
    for _,name in ipairs({"DungeonNav","ForeverDungeonRoutes","OneForAll","OneForAll_Forever"}) do
        if loaded(name) then return "Separate test session required: disable "..name.." and reload." end
    end
    local st,nav=C_SuperTrack,C_Navigation
    if not (st and nav and nav.GetDistance and st.GetSuperTrackedMapPin and st.ClearSuperTrackedMapPin and st.SetSuperTrackedMapPin and st.GetHighestPrioritySuperTrackingType and st.GetSuperTrackedQuestID and C_Map and C_Map.HasUserWaypoint and Enum and Enum.SuperTrackingMapPinType) then return "Tracking API unavailable." end
    local taxi=Enum.SuperTrackingMapPinType.TaxiNode
    local function ordinary(v) return not issecretvalue or not issecretvalue(v) end
    local function empty()
        local kind=st.GetHighestPrioritySuperTrackingType()
        local q=st.GetSuperTrackedQuestID();local w=C_Map.HasUserWaypoint()
        return ordinary(kind) and kind==nil and ordinary(q) and (q==nil or q==0) and ordinary(w) and w==false
    end
    local owner,ranges=nil,{}
    local function ours()
        local kind,pin=st.GetSuperTrackedMapPin()
        return ordinary(kind) and ordinary(pin) and kind==taxi and pin==owner
    end
    local function measure()
        if not empty() then return "Tracking in use; survey skipped." end
        local k,p=st.GetSuperTrackedMapPin()
        if not ordinary(k) or not ordinary(p) or p~=nil then return "A map pin is already tracked." end
        for i,a in ipairs(anchors) do
            if owner and not ours() then return "Tracking changed; survey stopped." end
            local before=nav.GetDistance()
            owner=a[1];st.SetSuperTrackedMapPin(taxi,owner)
            if not ours() then return "Taxi pin unavailable." end
            local after=nav.GetDistance()
            if not P.number(after) or after<=0 or (P.number(before) and math.abs(after-before)<1) then return "No fresh synchronous distance." end
            ranges[i]=after
        end
        local x,y,z,res=solve(ranges)
        if not P.number(res) or res>2 then return "Ranges disagree; no fix." end
        fix={provider="Survey",frame="FQOL/survey-v1/34",units="yards",instance=34,dungeon="Stormwind Stockade",
            floor="Stockade main floor",x=x,y=y,z=z,residual=res,at=GetTime(),timestamp=time(),speed=0,age=0,facing=P.read(GetPlayerFacing)}
        if not P.number(fix.facing) then fix.facing=nil end
        return "Survey fix."
    end
    local ok,msg=pcall(measure)
    if owner then
        local checked,owned=pcall(ours)
        if checked and owned then pcall(st.ClearSuperTrackedMapPin) end
    end
    return ok and msg or "Survey unavailable on this client."
end

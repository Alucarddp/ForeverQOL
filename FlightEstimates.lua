-- Optional integration with installed Polestar's exported Maps helpers.
-- No timetable or implementation is copied. Query only while choosing a route;
-- cache within that taxi-map visit so repeated tooltip hovers do no graph work.
local cache={}
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
function ForeverQOLResetFlightEstimates() cache={} end
function ForeverQOLFlightEstimate(origin,destination)
    if not public(origin) or not public(destination) or type(origin)~="string" or type(destination)~="string" then return end
    local maps=Polestar and Polestar.Maps
    if not maps or type(maps.TaxiNodeByName)~="function" or type(maps.FlightSeconds)~="function" then return end
    local key=origin.."\031"..destination
    local saved=cache[key]
    if saved then return saved.seconds,false,saved.source end
    local faction=call(maps.Faction)
    local from=call(maps.TaxiNodeByName,origin,faction)
    local to=call(maps.TaxiNodeByName,destination,faction)
    if type(from)~="number" or type(to)~="number" then return end
    local seconds,source=call(maps.FlightSeconds,from,to,origin,destination)
    if type(seconds)~="number" or seconds~=seconds or seconds<1 or seconds>7200 then return end
    local label=source=="learned" and "Polestar recorded" or "Polestar estimate"
    cache[key]={seconds=seconds,source=label}
    return seconds,false,label
end

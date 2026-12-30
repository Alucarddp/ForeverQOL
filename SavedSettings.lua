-- Validate persisted layout/data before consumers run their ADDON_LOADED handlers.
-- Valid values and unknown keys are retained; repairs never reset a whole profile.
local anchors={TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,CENTER=true,
    TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function finite(v) return type(v)=="number" and v==v and v>-math.huge and v<math.huge end
function ForeverQOLValidPosition(p,array,relative)
    if type(p)~="table" then return false end
    local a,b,x,y
    if array then a,b,x,y=p[1],p[2],p[3],p[4]
    else a,b,x,y=p.point,p[relative or "relativePoint"],p.x,p.y end
    return anchors[a]==true and anchors[b]==true and finite(x) and finite(y)
end
local watcher=CreateFrame("Frame")
watcher:RegisterEvent("ADDON_LOADED")
watcher:SetScript("OnEvent",function(self,_,addon)
    if addon~="ForeverQOL" then return end
    local fresh=type(ForeverQOLDB)~="table"
    if fresh then ForeverQOLDB={} end
    local db=ForeverQOLDB
    -- "new" and "old" players both see the welcome window once; then it is "welcomed".
    if db.setup==nil then db.setup=fresh and "new" or "old" end
    if db.autoServices==nil then db.autoServices=true end
    for _,key in ipairs({"routes","cooldownNumbers","compactLFG","clickPurify","bagPositions","damageMeterPositions","buffAssignments","minimap"}) do
        if type(db[key])~="table" then db[key]={} end
    end
    for _,pair in ipairs({{db.cooldownNumbers,"disabledBars"},{db.compactLFG,"hiddenLeaders"}}) do
        if type(pair[1][pair[2]])~="table" then pair[1][pair[2]]={} end
    end
    for _,key in ipairs({"timerPosition","errorButtonPosition","weaponPickerPosition","blessingReminderPosition"}) do
        if not ForeverQOLValidPosition(db[key]) then db[key]=nil end
    end
    for _,key in ipairs({"settingsPosition","sleepingBagPosition","blessingPanelPosition"}) do
        if not ForeverQOLValidPosition(db[key],true) then db[key]=nil end
    end
    if not ForeverQOLValidPosition(db.navigationPosition,false,"relative") then db.navigationPosition=nil end
    for _,key in ipairs({"bagPositions","damageMeterPositions"}) do
        for scope,positions in pairs(db[key]) do
            if type(positions)~="table" then db[key][scope]={}
            else
                for id,p in pairs(positions) do
                    if type(p)~="table" or not finite(p.x) or not finite(p.y) then positions[id]=nil end
                end
            end
        end
    end
    for scope,routes in pairs(db.routes) do
        if type(routes)~="table" then db.routes[scope]={}
        else
            for route,record in pairs(routes) do
                if type(record)~="table" or not finite(record.seconds) or record.seconds<2 or record.seconds>=7200 then routes[route]=nil end
            end
        end
    end
    for _,entry in ipairs({{db,"flightFontSize",14,11,18},{db.cooldownNumbers,"fontSize",20,10,32}}) do
        local value=tonumber(entry[1][entry[2]])
        if not finite(value) then value=entry[3] end
        entry[1][entry[2]]=math.max(entry[4],math.min(entry[5],math.floor(value)))
    end
    local angle=tonumber(db.minimap.minimapPos)
    db.minimap.minimapPos=finite(angle) and angle%360 or 225
    self:UnregisterAllEvents()
end)

-- Coordinate only ForeverQOL-owned panels. Polestar remains untouched and owns
-- its live transport schedules, alerts, sounds and settings. Frame names are
-- optional integration points: absent/disabled Polestar leaves us standalone.
local entries={}
local driver=CreateFrame("Frame")
driver:Hide()
local function visible(f) return f and f:IsVisible() end
local function restore(e)
    if e.saved then
        local p=e.saved
        e.frame:ClearAllPoints()
        e.frame:SetPoint(p[1],p[2] or UIParent,p[3],p[4],p[5])
        e.saved=nil
    end
    e.target=nil
end
local function place(e,target)
    -- A position chosen by the user takes priority over automatic stacking.
    if e.manual or e.dragging then return end
    if not visible(e.frame) then restore(e); return end
    if not target then restore(e); return end
    if not e.saved then e.saved={e.frame:GetPoint()} end
    local _,relative=e.frame:GetPoint()
    if e.target~=target or relative~=target then
        e.frame:ClearAllPoints()
        e.frame:SetPoint("TOP",target,"BOTTOM",0,-10)
        e.target=target
    end
end
local function layout()
    local active=false
    local target,lowest
    for _,name in ipairs({"PolestarAlert","PolestarFlightTimer","PolestarNavArrow"}) do
        local other=_G[name]
        if visible(other) then
            if not target then target=other end
            local ok,bottom,scale=pcall(function() return other:GetBottom(),other:GetEffectiveScale() end)
            if ok and (not issecretvalue or (not issecretvalue(bottom) and not issecretvalue(scale)))
                and type(bottom)=="number" and type(scale)=="number" then
                bottom=bottom*scale
                if not lowest or bottom<lowest then target,lowest=other,bottom end
            end
        end
    end
    -- Stable order prevents anchors that refer back to one another.
    for _,kind in ipairs({"navigation","flight","rest"}) do
        for _,e in ipairs(entries) do
            if e.kind==kind then
                place(e,target)
                if visible(e.frame) then
                    active=true
                    if not e.dragging then target=e.frame end
                end
            end
        end
    end
    if not active then driver:Hide() end
end
local elapsed=0
 driver:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed<.25 then return end
    elapsed=0; layout()
end)
function ForeverQOLRegisterTravelFrame(frame,kind)
    for _,e in ipairs(entries) do if e.frame==frame then return end end
    local e={frame=frame,kind=kind}; entries[#entries+1]=e
    frame:HookScript("OnShow",function() driver:Show(); layout() end)
    frame:HookScript("OnHide",function() restore(e); layout() end)
    if visible(frame) then driver:Show(); layout() end
end
function ForeverQOLTravelDrag(frame,starting)
    for _,e in ipairs(entries) do
        if e.frame==frame then
            if starting then
                -- StartMoving keeps the current screen position. Restoring an
                -- old anchor here made the panel jump under the cursor.
                e.saved=nil; e.target=nil; e.manual=true
            end
            e.dragging=starting
            if not starting and visible(frame) then driver:Show() end
            return
        end
    end
end

function ForeverQOLTravelSetManual(frame)
    for _,e in ipairs(entries) do
        if e.frame==frame then e.saved=nil; e.target=nil; e.manual=true; return end
    end
end

function ForeverQOLTravelResetPosition(frame)
    for _,e in ipairs(entries) do
        if e.frame==frame then e.saved=nil; e.target=nil; e.manual=false; e.dragging=false end
    end
    layout()
end

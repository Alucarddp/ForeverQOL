-- Local feasibility probe. Only the open diagnostics window samples providers.
local window, body, copy, frozen
local samples, changes = {}, {}
local previous, closeResult, elapsed = nil, "not observed", 0
local questID = 387 -- Quell The Uprising; /fqoldg <id> selects another quest.
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,...)
    if ok and public(v) then return v end
end
local function num(v)
    return public(v) and type(v)=="number" and v==v and math.abs(v)<math.huge
end
local function fmt(v) return num(v) and string.format("%.2f",v) or "n/a" end
local function flag(v) if v==true then return "yes" elseif v==false then return "no" end return "unknown" end
local function append(t,v,limit)
    if #t>=limit then table.remove(t,1) end
    t[#t+1]=v
end
local function version(name)
    return read(C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata,name,"Version")
end
local function snapshot()
    local dv=version("DungeonNav")
    local locator=DungeonNavLocator
    local open=DungeonNavFrame and read(DungeonNavFrame.IsShown,DungeonNavFrame) or false
    -- Shown for conflict reports only. DungeonNav's positions are not read.
    local x,y,z,h,age,speed,res
    local state="addon unavailable"
    if dv then
        local running=locator and flag(read(locator.IsRunning)) or "unknown"
        state="installed, running "..running
    end
    local name,_,_,_,_,_,_,instance=GetInstanceInfo()
    if not public(name) then name=nil end
    if not num(instance) then instance=nil end
    local st=C_SuperTrack or {}
    local q=read(st.GetSuperTrackedQuestID)
    local wp=flag(read(st.IsSuperTrackingUserWaypoint))
    local placed=flag(read(C_Map and C_Map.HasUserWaypoint))
    local api=Polestar and Polestar.API and Polestar.API.version
    local compat=api==1 and Polestar.Compat or {}
    local qs=string.format("on log %s / ready %s / turned in %s",flag(read(compat.IsOnQuest,questID)),
        flag(read(compat.IsQuestReadyForTurnIn,questID)),flag(read(compat.IsQuestCompleted,questID)))
    local tracking="quest "..tostring(q or "unknown").." / waypoint placed "..placed.." / tracked "..wp
    if previous and previous.open and not open then
        closeResult=previous.state.." before close -> "..state.." after"
    end
    local stamp=date("%H:%M:%S")
    local summary=(open and "open" or "closed").." / "..state.." / "..tracking
    if not previous or previous.summary~=summary then append(changes,stamp.." "..summary,24) end
    previous={open=open,state=state,summary=summary}
    local facing=read(GetPlayerFacing)
    local metrics=table.concat({fmt(x),fmt(y),fmt(z),fmt(h),fmt(facing),fmt(age),fmt(speed),fmt(res)}," ")
    append(samples,stamp.." "..tostring(instance or "?").." "..(open and "open" or "closed").." "..state.." "..metrics,90)
    return table.concat({"ForeverQOL "..tostring(version("ForeverQOL") or "?").." | "..stamp,
        "Instance: "..(name or "unknown").." ("..tostring(instance or "?")..")",
        "DungeonNav: "..(dv or "not detected").." | window "..(open and "open" or "closed"),
        "Position: not read | "..state,
        "X "..fmt(x).."   Y "..fmt(y).."   Z "..fmt(z),
        "Heading (rad): player "..fmt(facing).." / movement "..fmt(h),
        "Age "..fmt(age).." s   Speed "..fmt(speed).." yd/s   Fit residual "..fmt(res).." yd",
        "Last DungeonNav close: "..closeResult,
        "Tracking: "..tracking,
        "Polestar: "..(version("Polestar") or "not detected").." | API "..tostring(api or "unavailable"),
        "Original guide registration: "..(api==1 and type(Polestar.RegisterGuide)=="function" and "API available" or "unavailable"),
        "Quest "..questID..": "..qs},"\n")
end
local function update()
    body:SetText(snapshot())
end
SLASH_FOREVERQOLDUNGEONGUIDES1="/fqoldg"
SlashCmdList.FOREVERQOLDUNGEONGUIDES=function(arg)
    local id=tonumber(arg)
    if id and id>0 and id==math.floor(id) then questID=id end
    if not window then
        window=CreateFrame("Frame","ForeverQOLDungeonProbe",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
        window:SetSize(560,338); window:SetPoint("TOPLEFT",UIParent,"TOPLEFT",12,-80)
        ForeverQOLStyleDialog(window,560,338); window.TitleText:SetText("Dungeon Guides | Experimental diagnostics")
        window:SetFrameStrata("DIALOG"); window:SetMovable(true); window:EnableMouse(true)
        window:RegisterForDrag("LeftButton"); window:SetScript("OnDragStart",window.StartMoving)
        window:SetScript("OnDragStop",window.StopMovingOrSizing)
        body=window:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        body:SetPoint("TOPLEFT",14,-40); body:SetWidth(532); body:SetJustifyH("LEFT"); body:SetSpacing(4)
        local scroll=CreateFrame("ScrollFrame",nil,window,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",14,-38); scroll:SetPoint("BOTTOMRIGHT",-32,48); scroll:Hide()
        local box=CreateFrame("EditBox",nil,scroll)
        box:SetMultiLine(true); box:SetAutoFocus(false); box:SetFontObject("ChatFontNormal"); box:SetWidth(500)
        scroll:SetScrollChild(box)
        copy=CreateFrame("Button",nil,window,"UIPanelButtonTemplate")
        if ForeverQOLStyleButton then ForeverQOLStyleButton(copy) end
        copy:SetPoint("BOTTOMLEFT",14,12); copy:SetSize(145,24); copy:SetText("Export diagnostics")
        local function live()
            frozen=false; scroll:Hide(); box:ClearFocus(); body:Show(); copy:SetText("Export diagnostics")
        end
        copy:SetScript("OnClick",function()
            if frozen then live(); update(); return end
            local latest=snapshot(); frozen=true; body:Hide(); scroll:Show()
            box:SetText(latest.."\n\nTransitions\n"..table.concat(changes,"\n")..
                "\n\nRecent samples: time instance window availability X Y Z movementHeading playerFacing age speed residual\n"..table.concat(samples,"\n"))
            box:SetFocus(); box:HighlightText(); copy:SetText("Resume live view")
        end)
        window:SetScript("OnHide",function() live(); previous=nil end)
        window:SetScript("OnUpdate",function(_,dt)
            if frozen then return end
            elapsed=elapsed+dt
            if elapsed>=1 then elapsed=0; update() end
        end)
    end
    window:Show(); if not frozen then update() end
end

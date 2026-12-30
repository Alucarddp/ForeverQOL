local _,ns=...
local P=ns.DungeonPosition
local objectives={
    entrance={"Travel","Enter the Stockade and stop inside the entrance."},
    corridor={"Travel","Follow the entrance corridor to its first junction."},
    junction={"Travel","At the junction, choose a branch and turn into it."},
    branch={"Travel","Stop just inside the branch. Mark the doorway before continuing."},
    boss={"Encounter","Find and defeat Bazil Thredd. Confirm the kill here."},
    quell={"Quest","Check your objectives for Quell The Uprising.",387},
    back={"Travel","Return to the marked junction and retrace the entrance corridor."}
}
local routes={{"Stockade walkthrough",{"entrance","corridor","junction","branch","boss","quell","back"}},
    {"Stockade calibration walk",{"entrance","corridor","junction","branch","back"}}}
local ui,body,input,notice,exportBox,exportScroll
local draws=0
local mode,route,tick,trace="Auto",1,0,{}
local function db()
    ForeverQOLDB.dungeonFieldwork=ForeverQOLDB.dungeonFieldwork or {marks={},runs={}}
    return ForeverQOLDB.dungeonFieldwork
end
local function run()
    local _,guid=pcall(UnitGUID,"player")
    local key=(type(guid)=="string" and (not issecretvalue or not issecretvalue(guid))) and guid or nil
    if not key then return end
    local runs=db().runs
    runs[key]=runs[key] or {}
    runs[key][route]=runs[key][route] or {index=1,status={}}
    return runs[key][route]
end
local function quest()
    local compat=Polestar and Polestar.API and Polestar.API.version==1 and Polestar.Compat or {}
    local q=C_QuestLog or {}
    local done=P.read(compat.IsQuestCompleted or q.IsQuestFlaggedCompleted,387)
    local ready=P.read(compat.IsQuestReadyForTurnIn or q.ReadyForTurnIn,387)
    local active=P.read(compat.IsOnQuest or q.IsOnQuest,387)
    local lines={}
    local list=P.read(q.GetQuestObjectives,387)
    if active and type(list)=="table" then
        for _,o in ipairs(list) do
            if not issecretvalue or not issecretvalue(o) then
                if P.number(o.numFulfilled) and P.number(o.numRequired) then lines[#lines+1]=o.numFulfilled.."/"..o.numRequired end
            end
        end
    end
    return done and "turned in" or ready and "ready to turn in" or active and ("active "..table.concat(lines,", ")) or active==false and "not active" or "unknown",done or ready
end
local columns={"label","dungeon","instance","floor","provider","frame","units","x","y","z","age","residual","speed","movementHeading","facing","timestamp"}
local function row(f)
    local values={}
    for i,k in ipairs(columns) do values[i]=tostring(f[k] or ""):gsub("[%c]"," ") end
    return table.concat(values,"\t")
end
local function render()
    local r=run()
    if not r then body:SetText("Waiting for character identity.");return end
    local steps=routes[route][2]
    local key=steps[r.index]
    local q,done=quest()
    if key=="quell" and done and not r.status[key] then r.status[key]="quest verified" end
    local n=0
    for _,k in ipairs(steps) do if r.status[k] then n=n+1 end end
    local nextStep=steps[r.index+1]
    local fix=P.sample(mode)
    body:SetText(string.format("Dungeon: Stormwind Stockade   |   %s\nStep %d/%d   |   %d resolved\n\n%s  •  %s\n%s\nNext: %s\n\nQuest 387: %s\nPosition: %s   |   Calibration samples: %d",
        routes[route][1],r.index,#steps,n,objectives[key][1],r.status[key] or "open",objectives[key][2],
        nextStep and objectives[nextStep][2] or "End of guide",q,fix and fix.provider or "Manual",#db().marks))
    return fix
end
local function move(delta,status)
    local r=run();if not r then return end
    local steps=routes[route][2]
    if status then r.status[steps[r.index]]=status end
    r.index=math.max(1,math.min(#steps,r.index+delta));render()
end
local function label()
    return input:GetText():match("^%s*(.-)%s*$")
end
local function mark()
    if mode=="Survey" and label()~="" then
        local msg=P.survey();if not P.independent() then notice:SetText(msg);return end
    end
    local f=P.sample(mode)
    if not f or label()=="" then notice:SetText("Enter a landmark name and wait for a fresh dungeon fix.");return end
    local marks=db().marks
    if #marks>=2000 then notice:SetText("Sample limit reached. Export and remove old samples.");return end
    f.label=label();marks[#marks+1]=f;notice:SetText("Saved sample "..#marks.." at "..f.label);render()
end
local function edit(remove)
    local id,name=label():match("^(%d+)%s*(.*)$");id=tonumber(id)
    local marks=db().marks
    if not id or not marks[id] or (not remove and name=="") or (remove and name~="") then
        notice:SetText(remove and "Enter the sample number from the export." or "Enter: sample number followed by new name.");return
    end
    if remove then table.remove(marks,id) else marks[id].label=name end
    notice:SetText(remove and "Sample deleted. Later sample numbers shifted." or "Sample renamed.");render()
end
local function export()
    local lines={"ForeverQOL Stockade calibration | fit residual is not measured positional error",
        "sample\t"..table.concat(columns,"\t")}
    for i,f in ipairs(db().marks) do lines[#lines+1]=i.."\t"..row(f) end
    lines[#lines+1]="Recent observations (client uptime seconds; sampling interval 0.25 s)"
    for _,v in ipairs(trace) do lines[#lines+1]=v end
    exportScroll:Show();exportBox:SetText(table.concat(lines,"\n"));exportBox:SetFocus();exportBox:HighlightText()
end
local function build()
    ui=CreateFrame("Frame","ForeverQOLDungeonWalk",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
    ui:SetSize(570,425);ui:SetPoint("CENTER");ForeverQOLStyleDialog(ui,570,425);ui.TitleText:SetText("Dungeon Guides | Stockade field test")
    ui:SetMovable(true);ui:EnableMouse(true);ui:RegisterForDrag("LeftButton");ui:SetScript("OnDragStart",ui.StartMoving);ui:SetScript("OnDragStop",ui.StopMovingOrSizing)
    body=ui:CreateFontString(nil,"OVERLAY","GameFontHighlight");body:SetPoint("TOPLEFT",14,-65);body:SetWidth(540);body:SetJustifyH("LEFT")
    local function button(name,x,y,w,fn)
        local b=CreateFrame("Button",nil,ui,"UIPanelButtonTemplate")
        if ForeverQOLStyleButton then ForeverQOLStyleButton(b) end
        b:SetSize(w,24);b:SetPoint("TOPLEFT",x,-y);b:SetText(name);b:SetScript("OnClick",fn);return b
    end
    button("Stockade: change guide",12,34,170,function() route=3-route;render() end)
    local modes={"Auto","Native","Survey","Manual"}
    button("Source: Auto",190,34,145,function(self)
        for i,m in ipairs(modes) do if m==mode then mode=modes[i%4+1];break end end
        self:SetText("Source: "..mode);render()
    end)
    button("Previous",12,238,90,function() move(-1) end);button("Next",110,238,70,function() move(1) end)
    button("Complete",188,238,100,function() move(1,"confirmed") end);button("Skip",296,238,70,function() move(1,"skipped") end)
    input=CreateFrame("EditBox",nil,ui,"InputBoxTemplate");input:SetSize(300,25);input:SetPoint("TOPLEFT",18,-280);input:SetAutoFocus(false);input:SetMaxLetters(96)
    button("Capture",330,280,85,mark);button("Rename",12,314,85,function() edit(false) end);button("Delete",105,314,75,function() edit(true) end)
    button("Export",188,314,80,export)
    notice=ui:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");notice:SetPoint("TOPLEFT",14,-352);notice:SetWidth(540);notice:SetJustifyH("LEFT");notice:SetText("Type a landmark name. Use the same name on your return trip.")
    exportScroll=CreateFrame("ScrollFrame",nil,ui,"UIPanelScrollFrameTemplate");exportScroll:SetPoint("TOPLEFT",12,-60);exportScroll:SetPoint("BOTTOMRIGHT",-34,195)
    exportBox=CreateFrame("EditBox",nil,exportScroll);exportBox:SetWidth(514);exportBox:SetMultiLine(true);exportBox:SetAutoFocus(false);exportBox:SetFontObject("ChatFontNormal");exportScroll:SetScrollChild(exportBox);exportScroll:Hide()
    exportScroll:HookScript("OnShow",function() body:Hide() end)
    local function closeExport() exportBox:ClearFocus();exportScroll:Hide();body:Show() end
    exportBox:SetScript("OnEscapePressed",closeExport);ui:SetScript("OnHide",closeExport)
    ui:SetScript("OnUpdate",function(_,dt)
        tick=tick+dt;if tick<.25 then return end;tick=0
        local f=P.sample(mode)
        if #trace>=240 then table.remove(trace,1) end
        trace[#trace+1]=string.format("%.2f",GetTime()).."\t"..(f and row(f) or mode.." unavailable")
        draws=draws+1
        if not exportScroll:IsShown() and draws%4==0 then render() end
    end)
end
SLASH_FOREVERQOLWALK1="/fqolwalk"
SlashCmdList.FOREVERQOLWALK=function() if not ui then build() end;ui:Show();render() end

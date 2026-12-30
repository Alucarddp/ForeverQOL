local _,ns=...
local E=ns.DungeonGrid
local ui,plot,dot,stats,input,scroll,box,hint
local captureButton,saveButton
local trail,marks={},{}
local sx,sy,cx,cy,last,segment
local elapsed,reportAt,reads,fixes,cpu,frames=0,0,0,0,0,0
local rateR,rateF,ms=0,0,0
local function book()
    ForeverQOLDB.stockadeGridMarks=ForeverQOLDB.stockadeGridMarks or {}
    return ForeverQOLDB.stockadeGridMarks
end
local function spot(size,r,g,b)
    local tex=plot:CreateTexture(nil,"ARTWORK");tex:SetSize(size,size);tex:SetColorTexture(r,g,b,1);tex:Hide();return tex
end
-- North (+X) up, west (+Y) left; three UI units per yard.
local function place(tex,x,y)
    local u,v=(cy-y)*3,(x-cx)*3
    tex:ClearAllPoints();tex:SetPoint("CENTER",plot,"CENTER",u,v)
    tex:SetShown(math.abs(u)<132 and math.abs(v)<100)
end
local function n(v) return v and string.format("%.2f",v) or "--" end
local function capture()
    local f=E.raw
    local label=input:GetText():match("^%s*(.-)%s*$")
    if not E.live or GetTime()-f.t>1.5 or label=="" then hint:SetText("A fresh fix and landmark name are required.");return end
    local list=book()
    if #list>=500 then hint:SetText("Notebook is full (500 samples).");return end
    list[#list+1]={label=label,x=f.x,y=f.y,z=f.z,r=f.r,t=time(),age=GetTime()-f.t}
    hint:SetText("Captured "..label.." (#"..#list..")");input:ClearFocus()
end
local function export()
    local lines={"ForeverQOL Stockade continuous locator v1 | instance 34 | north/west/up yards",
        "Rolling observations; timestamps are client uptime. Residual is not location accuracy.",
        "reads "..E.reads.." fixes "..E.fixes.." drops "..E.drops.." state "..tostring(E.reason).." measured ms/s "..n(ms)}
    for why,count in pairs(E.reasons) do lines[#lines+1]="Rejected "..why..": "..count end
    for _,m in ipairs(book()) do lines[#lines+1]=string.format("landmark\t%s\t%d\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f",m.label:gsub("[%c]"," "),m.t,m.x,m.y,m.z,m.r,m.age) end
    local serial=E.serial or 0
    for i=math.max(1,serial-1199),serial do lines[#lines+1]=E.log[(i-1)%1200+1] end
    scroll:Show();plot:Hide();stats:Hide();box:SetText(table.concat(lines,"\n"));box:SetFocus();box:HighlightText()
end
local function closeExport() box:ClearFocus();scroll:Hide();stats:Show();plot:Show() end
local function captureStatus()
    local run=E.capture()
    local saved=ForeverQOLStockadeCapture
    captureButton:SetText(run and "Stop Capture" or "Start Capture")
    saveButton:SetEnabled(not run and saved~=nil and not InCombatLockdown())
    if run then
        return string.format("Recording: %d fixes%s",#run.fixes,E.live and "" or " (waiting for position)")
    elseif saved then
        return string.format("Run ready: %d fixes (%s)",#saved.fixes,saved.endReason)
    end
    return ""
end
local function draw(dt)
    local start=debugprofilestop and debugprofilestop()
    local now=GetTime()
    elapsed=elapsed+dt
    if elapsed>=.05 then elapsed=0;E.tick(now) end
    local f=E.raw
    if f and E.live then
        local reset=segment~=f.segment
        if reset then sx,sy=f.x,f.y;segment=f.segment;for _,t in ipairs(trail) do t.x=nil;t:Hide() end end
        local k=1-math.exp(-dt/.1)
        sx,sy=sx+(f.x-sx)*k,sy+(f.y-sy)*k
        if not cx or math.abs(sy-cy)>40 or math.abs(sx-cx)>30 then cx,cy=math.floor(sx/10+.5)*10,math.floor(sy/10+.5)*10 end
        if last~=E.fixes then
            last=E.fixes;local t=trail[(last-1)%#trail+1];t.x,t.y=f.x,f.y
            for _,p in ipairs(trail) do if p.x then place(p,p.x,p.y) end end
        end
        place(dot,sx,sy);dot:SetColorTexture(.25,1,.4,1)
        local list=book()
        for i,m in ipairs(marks) do local p=list[#list-i+1];if p then place(m,p.x,p.y) else m:Hide() end end
    elseif f and cx then
        place(dot,f.x,f.y);dot:SetColorTexture(.55,.55,.55,1)
    else dot:Hide() end
    frames=frames+1
    if now-reportAt>=1 then
        local span=now-reportAt
        rateR,rateF,ms=(E.reads-reads)/span,(E.fixes-fixes)/span,cpu/span
        reportAt,reads,fixes,cpu,frames=now,E.reads,E.fixes,0,0
    end
    if not ui.lastText or now-ui.lastText>.25 then
        ui.lastText=now
        stats:SetText(table.concat({(E.live and "LIVE" or f and "STALE | last measured" or "NO FIX").."  •  "..(E.reason or "starting"),
            captureStatus(),
            "Pin owner: "..(E.owner() and ("FQOL "..E.owner()) or "none").."  Combat: "..(InCombatLockdown() and "yes" or "no"),
            "Ranges/s "..n(rateR).."    New fixes/s "..n(rateF),
            "Acquired in "..n(E.acquired).." s    Age "..n(f and now-f.t).." s",
            "Raw X "..n(f and f.x).."  Y "..n(f and f.y),
            "Z "..n(f and f.z).."   RMS "..n(f and f.r).." yd",
            "Motion "..n(f and E.live and f.speed).." yd/s   Bearing "..n(f and E.live and f.heading),
            "Drops "..E.drops.. "   Rejects "..(E.rejected or 0).." "..(E.lastReject or "none"),
            "Measured callback time "..n(ms).." ms/s",
            "North up • 10 yd grid • gold = landmarks"},"\n"))
    end
    if start then cpu=cpu+debugprofilestop()-start end
end
local function build()
    ui=CreateFrame("Frame","ForeverQOLStockadeGrid",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
    ui:SetSize(615,336);ui:SetPoint("CENTER");ForeverQOLStyleDialog(ui,615,336);ui.TitleText:SetText("Stockade | Independent position test")
    ui:SetMovable(true);ui:EnableMouse(true);ui:RegisterForDrag("LeftButton");ui:SetScript("OnDragStart",ui.StartMoving);ui:SetScript("OnDragStop",ui.StopMovingOrSizing)
    plot=CreateFrame("Frame",nil,ui);plot:SetSize(270,210);plot:SetPoint("TOPLEFT",12,-40)
    for i=-4,4 do local l=spot(1,.3,.3,.3);l:SetSize(1,210);l:SetPoint("CENTER",i*30,0);l:Show() end
    for i=-3,3 do local l=spot(1,.3,.3,.3);l:SetSize(270,1);l:SetPoint("CENTER",0,i*30);l:Show() end
    for i=1,40 do trail[i]=spot(3,.3,.7,.85) end
    for i=1,16 do marks[i]=spot(6,1,.75,.1) end
    dot=spot(9,.2,1,.4)
    stats=ui:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");stats:SetPoint("TOPLEFT",293,-48);stats:SetWidth(312);stats:SetJustifyH("LEFT");stats:SetSpacing(4)
    input=CreateFrame("EditBox",nil,ui,"InputBoxTemplate");input:SetPoint("BOTTOMLEFT",19,50);input:SetSize(170,24);input:SetMaxLetters(60);input:SetAutoFocus(false)
    hint=ui:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");hint:SetPoint("BOTTOMLEFT",16,17);hint:SetText("Start at the entrance. Save & Reload writes the latest stopped run to disk.")
    local function button(label,x,width,click)
        local b=CreateFrame("Button",nil,ui,"UIPanelButtonTemplate")
        if ForeverQOLStyleButton then ForeverQOLStyleButton(b) end
        b:SetPoint("BOTTOMLEFT",x,50);b:SetSize(width,24);b:SetText(label);b:SetScript("OnClick",click)
        return b
    end
    button("Mark",195,65,capture)
    captureButton=button("Start Capture",266,110,function()
        if E.capture() then
            local run=E.stopCapture(GetTime(),"stopped")
            hint:SetText(#run.fixes>0 and "Run ready. Click Save & Reload to export it to disk." or "No fixes captured. Wait for LIVE, then start again.")
        elseif E.startCapture(GetTime()) then
            hint:SetText("Recording. Run the dungeon, then click Stop Capture.")
        else
            hint:SetText("Open the locator inside Stockades to start a run.")
        end
        captureStatus()
    end)
    saveButton=button("Save & Reload",382,112,function()
        if not E.capture() and ForeverQOLStockadeCapture and not InCombatLockdown() then ReloadUI() end
    end)
    button("Diagnostics",500,97,function() if scroll:IsShown() then closeExport() else export() end end)
    local mapButton=button("Survey Map",500,97,ns.ShowStockadeSurveyMap)
    mapButton:ClearAllPoints();mapButton:SetPoint("BOTTOMRIGHT",-18,11)
    captureStatus()
    scroll=CreateFrame("ScrollFrame",nil,ui,"UIPanelScrollFrameTemplate");scroll:SetPoint("TOPLEFT",14,-35);scroll:SetSize(552,210)
    box=CreateFrame("EditBox",nil,scroll);box:SetMultiLine(true);box:SetWidth(530);box:SetFontObject("ChatFontNormal");box:SetAutoFocus(false);scroll:SetScrollChild(box);scroll:Hide();box:SetScript("OnEscapePressed",closeExport)
    ui:SetScript("OnUpdate",function(_,dt) draw(dt) end)
    ui:SetScript("OnHide",function() E.stopCapture(GetTime(),"window closed");E.stop();closeExport() end)
end
local events=CreateFrame("Frame")
for _,ev in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD","ADDON_LOADED","PLAYER_LOGOUT","ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN"}) do events:RegisterEvent(ev) end
events:SetScript("OnEvent",function(_,ev,name,action)
    if ev=="ADDON_ACTION_BLOCKED" or ev=="ADDON_ACTION_FORBIDDEN" then
        if E.inPull and (not issecretvalue or (not issecretvalue(name) and not issecretvalue(action)))
            and name=="ForeverQOL" and type(action)=="string" and action:find("SetSuperTrackedMapPin",1,true) then
            E.haltPull("Pin change blocked")
        end
        return
    end
    if ev=="PLAYER_LOGOUT" then E.stopCapture(GetTime(),"logout or reload");if E.route then E.stop() end;return end
    if not E.enabled and not E.owner() then return end
    if ev=="ADDON_LOADED" then
        if name=="ForeverDungeonRoutes" or (not E.route and (name=="OneForAll" or name=="DungeonNav")) then E.conflict=name end
    elseif ev=="PLAYER_REGEN_DISABLED" and E.route and E.useScreen then E.combatBegin()
    elseif ev=="PLAYER_REGEN_ENABLED" and E.inPull then E.combatEnd()
    elseif ev=="PLAYER_LEAVING_WORLD" or ev=="PLAYER_REGEN_DISABLED" then E.suspend(GetTime(),ev)
    elseif not E.enabled then E.stop() end
end)
SLASH_FOREVERQOLGRID1="/fqolgrid"
SlashCmdList.FOREVERQOLGRID=function()
    if E.route then print("Stop the active route first.");return end
    if not ui then build() end
    if not E.enabled then E.start();reportAt=GetTime();reads,fixes=E.reads,E.fixes end
    ui:Show()
end

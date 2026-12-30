-- One explicit capture at a time. No per-frame work outside a capture.
local P={}
ForeverQOLPerformance=P
local driver=CreateFrame("Frame")
driver:Hide()
local active,view,window,refresh,export
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(v)) then return v end
end
local function number(v)
    if (not issecretvalue or not issecretvalue(v)) and type(v)=="number" and v>=0 and v<math.huge then return v end
end
local function fmt(n,form) return n and (form or "%.1f"):format(n) or "-" end
local function clock(t) return ("%d:%02d"):format(math.floor(t/60),math.floor(t)%60) end
local function say(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc55FQ Performance|r  "..msg) end
local function settings()
    local values={}
    for _,key in ipairs({"gxApi","gxVSync","maxFPS","targetFPS","RenderScale","ResampleQuality",
        "graphicsQuality","graphicsTextureResolution","graphicsTextureFiltering","textureFilteringMode",
        "graphicsShadowQuality","graphicsProjectedTextures","graphicsEnvironmentDetail","ffxAntiAliasing",
        "MSAAQuality","cameraSmoothStyle","cameraTerrainTilt","cameraSmoothTrackingStyle"}) do
        local value=read(C_CVar and C_CVar.GetCVar or GetCVar,key)
        if type(value)=="string" and value~="" then values[#values+1]=key.."="..value end
    end
    return table.concat(values," ")
end
-- FPS from mean duration of the slowest 1% of frames. Histogram bins
-- are tenths of a millisecond. Preserve actual durations in the sums.
local function low(hist,n)
    if n==0 then return end
    local keys={}
    for key in pairs(hist) do keys[#keys+1]=key end
    table.sort(keys)
    local need,total=math.ceil(n/100),0
    local left=need
    for i=#keys,1,-1 do
        local bin=hist[keys[i]]
        local take=math.min(left,bin[1])
        total=total+bin[2]*take/bin[1]
        left=left-take
        if left==0 then break end
    end
    return 1000*need/total
end
local function add(hist,key,n,ms)
    local bin=hist[key]
    if bin then bin[1],bin[2]=bin[1]+n,bin[2]+ms else hist[key]={n,ms} end
end
local function bucket()
    return {n=0,dt=0,peak=0,slow=0,hitch=0,hist={}}
end
local function sample(s)
    local b=s.b
    if b.n==0 then return end
    local _,_,home,world=GetNetStats()
    local _,_,_,_,_,_,_,id=GetInstanceInfo()
    local metric=Enum and Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric.RecentAverageTime
    local cpu=metric and read(C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric,"ForeverQOL",metric)
    for key,bin in pairs(b.hist) do add(s.hist,key,bin[1],bin[2]) end
    b.low=low(b.hist,b.n)
    b.hist=nil
    b.t=s.elapsed
    b.fps=b.n/b.dt
    b.home,b.world=number(home),number(world)
    b.cpu=number(cpu)
    b.map=number(id)
    b.speed=number(read(GetUnitSpeed,"player"))
    b.combat=InCombatLockdown() and 1 or 0
    s.rows[#s.rows+1]=b
    s.b=bucket()
end
local function stop(reason)
    local s=active
    if not s then return end
    driver:Hide()
    sample(s)
    s.low=low(s.hist,s.n)
    s.hist,s.b=nil,nil
    s.reason=reason or "Stopped"
    active=nil
    if s.n>0 then ForeverQOLPerformanceRun=s else view=ForeverQOLPerformanceRun end
    if reason~="Logout/reload" then say(s.reason.." at "..clock(s.elapsed)..". /fqperf export") end
    if refresh then refresh() end
end
local function start()
    if active then say("Already recording.") return end
    local client,build=GetBuildInfo()
    local zone=read(GetInstanceInfo)
    active={version=C_AddOns.GetAddOnMetadata("ForeverQOL","Version"),client=client,build=build,
        start=date("%Y-%m-%d %H:%M:%S"),zone=type(zone)=="string" and zone or "Unknown",
        settings=settings(),elapsed=0,n=0,peak=0,slow=0,hitch=0,hist={},b=bucket(),rows={},marks={}}
    view=active
    driver:Show()
    say("Recording for up to 2 hours. /fqperf stairs or /fqperf floor to mark an issue.")
    if refresh then refresh() end
end
local function mark(kind)
    if not active then say("Start with /fqperf start first.") return end
    local marks=active.marks
    if #marks>=100 then say("100 markers saved. Recording continues.") return end
    marks[#marks+1]={t=active.elapsed,kind=kind}
    say(clock(active.elapsed).."  "..kind.." marked.")
end
driver:SetScript("OnUpdate",function(_,dt)
    local s=active
    if not s or dt<=0 then return end
    local b,ms=s.b,dt*1000
    s.n=s.n+1; b.n=b.n+1
    s.elapsed=s.elapsed+dt; b.dt=b.dt+dt
    if ms>b.peak then b.peak=ms end
    if ms>s.peak then s.peak=ms end
    if ms>=33.333 then b.slow=b.slow+1; s.slow=s.slow+1 end
    if ms>=50 then b.hitch=b.hitch+1; s.hitch=s.hitch+1 end
    add(b.hist,math.floor(ms*10+.5),1,ms)
    if s.elapsed>=7200 then stop("Two-hour limit")
    elseif b.dt>=1 then
        sample(s)
        if window and window:IsShown() then refresh() end
    end
end)
driver:RegisterEvent("PLAYER_LOGOUT")
driver:SetScript("OnEvent",function() stop("Logout/reload") end)
function P.recording() return active~=nil end
function P.status()
    if not active then return end
    local b=active.rows[#active.rows]
    return ("REC %s   1%% low %s FPS   %d slow frames"):format(clock(active.elapsed),fmt(b and b.low,"%.0f"),active.slow)
end
local function summary(s)
    return ("%.1f FPS   /   1%% low %s FPS   /   worst %.1f ms   /   %d slow   /   %d severe"):format(
        s.elapsed>0 and s.n/s.elapsed or 0,fmt(s.low),s.peak,s.slow,s.hitch)
end
local function report(s,full)
    local header=("ForeverQOL %s performance | %s build %s | %s | %s | %s | %.2fs | %d frames"):format(
        s.version,s.client,s.build,s.start,s.zone,s.reason,s.elapsed,s.n)
    local lines={header,summary(s),s.settings,
        "Low = FPS from slowest 1% mean frame time. Slow >=33.33ms includes severe >=50ms. Loading gaps may count.",
        "Each row ends at t. Latency is the client estimate. Speed, combat and FQ recent CPU sampled at row end. - unavailable."}
    local wanted={}
    local worst={}
    for i,b in ipairs(s.rows) do
        if #worst<8 or b.peak>s.rows[worst[#worst]].peak then
            worst[#worst+1]=i
            table.sort(worst,function(a,c) return s.rows[a].peak>s.rows[c].peak end)
            worst[9]=nil
        end
    end
    for _,i in ipairs(worst) do wanted[i]=true end
    for _,m in ipairs(s.marks) do lines[#lines+1]=("MARK %.2f %s"):format(m.t,m.kind) end
    lines[#lines+1]=full and "All intervals" or "Highlights: worst frames, every minute and +/- 5s around marks"
    local columns="end_s dt_s map fps low1 avg_ms peak_ms slow severe home_ms world_ms yd/s combat FQ_ms"
    lines[#lines+1]=columns
    local marker,minute=1,0
    for i,b in ipairs(s.rows) do
        while s.marks[marker] and s.marks[marker].t<b.t-b.dt-5 do marker=marker+1 end
        if full or wanted[i] or i==#s.rows or b.t>=minute or (s.marks[marker] and s.marks[marker].t<=b.t+5) then
            lines[#lines+1]=table.concat({fmt(b.t,"%.2f"),fmt(b.dt,"%.3f"),b.map or "-",fmt(b.fps),fmt(b.low),
                fmt(1000/b.fps),fmt(b.peak),b.slow,b.hitch,b.home or "-",b.world or "-",fmt(b.speed),b.combat,fmt(b.cpu,"%.3f")}," ")
        end
        if b.t>=minute then minute=minute+60 end
    end
    local pages,part,size={},{},0
    for _,line in ipairs(lines) do
        if size+#line>11500 then
            pages[#pages+1]=table.concat(part,"\n")
            part,size={header,columns},#header+#columns+2
        end
        part[#part+1]=line; size=size+#line+1
    end
    pages[#pages+1]=table.concat(part,"\n")
    return pages
end
local function dialog(name,title,w,h)
    local f=CreateFrame("Frame",name,UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
    f:SetSize(w,h); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
    ForeverQOLStyleDialog(f,w,h)
    f.TitleText:SetText(title)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    UISpecialFrames[#UISpecialFrames+1]=name
    return f
end
local function text(f,x,y,w)
    local t=f:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    t:SetPoint("TOPLEFT",x,-y); t:SetWidth(w); t:SetJustifyH("LEFT")
    return t
end
local function button(f,title,x,y,w,fn)
    local b=CreateFrame("Button",nil,f,"BackdropTemplate")
    ForeverQOLStyleSettingsButton(b); b:SetPoint("TOPLEFT",x,-y); b:SetSize(w,28)
    b:SetText(title); b:SetScript("OnClick",fn)
    return b
end
local function graph(f,y)
    local title=text(f,18,y,584)
    local bg=f:CreateTexture(nil,"BACKGROUND",nil,2)
    bg:SetPoint("TOPLEFT",16,-y-19); bg:SetSize(588,76); bg:SetColorTexture(.01,.01,.015,1)
    local bars={}
    for i=1,60 do
        local pair={}
        bars[i]=pair
        for j=1,2 do
            local t=f:CreateTexture(nil,"ARTWORK")
            t:SetPoint("BOTTOMLEFT",bg,"BOTTOMLEFT",4+(i-1)*9.7+(j-1)*4,2)
            t:SetWidth(4)
            if j==1 then t:SetColorTexture(.32,.8,1,1) else t:SetColorTexture(1,.68,.20,1) end
            pair[j]=t
        end
    end
    return function(rows,latency)
        local cap=latency and 100 or 34
        for i=math.max(1,#rows-59),#rows do
            local b=rows[i]
            cap=math.max(cap,latency and math.max(b.home or 0,b.world or 0) or b.peak)
        end
        local latest=rows[#rows]
        local function pair(b)
            if not b then return end
            if latency then return b.home,b.world end
            return 1000/b.fps,b.peak
        end
        local a,b=pair(latest)
        title:SetText(("%s    |cff51ccff%s %s|r    |cffffae33%s %s|r    /    scale 0-%d ms"):format(
            latency and "Latency" or "Frame time",latency and "Home" or "Avg",fmt(a),latency and "World" or "Peak",fmt(b),math.ceil(cap)))
        for i,bar in ipairs(bars) do
            local x,z=pair(rows[#rows-60+i])
            bar[1]:SetShown(x~=nil); bar[2]:SetShown(z~=nil)
            if x then bar[1]:SetHeight(math.max(1,72*x/math.ceil(cap))) end
            if z then bar[2]:SetHeight(math.max(1,72*z/math.ceil(cap))) end
        end
    end
end
local copyWindow,pages,page,editor,scroll,pageLabel
local function selectPage(i)
    page=math.min(#pages,math.max(1,i))
    pageLabel:SetText(("Part %d of %d  |  Ctrl+C to copy"):format(page,#pages))
    editor:SetText(pages[page]); editor:SetCursorPosition(0)
    scroll:SetVerticalScroll(0); editor:SetFocus(); editor:HighlightText(0,-1)
end
export=function(full)
    if active then say("Stop recording before exporting.") return end
    local s=ForeverQOLPerformanceRun
    if not s then say("No recording yet. /fqperf start") return end
    if not copyWindow then
        copyWindow=dialog("ForeverQOLPerfCopy","Performance report",750,480)
        copyWindow:SetFrameStrata("FULLSCREEN_DIALOG")
        scroll=CreateFrame("ScrollFrame",nil,copyWindow,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",16,-42); scroll:SetSize(694,380)
        editor=CreateFrame("EditBox",nil,scroll)
        editor:SetMultiLine(true); editor:SetAutoFocus(false); editor:SetFontObject(ChatFontNormal)
        editor:SetWidth(682); editor:SetHeight(380); editor:SetMaxLetters(15000)
        scroll:SetScrollChild(editor)
        editor:SetScript("OnTextChanged",function(self)
            self:SetHeight(math.max(380,self:GetNumLines()*20+20)); scroll:UpdateScrollChildRect()
        end)
        editor:SetScript("OnEscapePressed",function() copyWindow:Hide() end)
        copyWindow:SetScript("OnHide",function() editor:ClearFocus(); pages=nil end)
        pageLabel=text(copyWindow,16,440,305)
        button(copyWindow,"Previous",330,433,94,function() selectPage(page-1) end)
        button(copyWindow,"Next",430,433,80,function() selectPage(page+1) end)
        button(copyWindow,"Select all",516,433,106,function() selectPage(page) end)
        button(copyWindow,"Close",630,433,95,function() copyWindow:Hide() end)
    end
    pages=report(s,full)
    copyWindow:Show(); copyWindow:Raise(); selectPage(1)
end
local function open()
    if not window then
        window=dialog("ForeverQOLPerfWindow","Performance monitor",620,424)
        local status=text(window,18,42,585)
        local stats=text(window,18,67,585)
        local frames=graph(window,98)
        local ping=graph(window,206)
        text(window,18,310,592):SetText("Latest 60 intervals  |  Slow 33.3+ ms  |  Severe 50+ ms  |  Lower frame time is better")
        local hint=text(window,18,336,585)
        local toggle=button(window,"Record",16,375,108,function() if active then stop() else start() end end)
        local stairs=button(window,"Stairs",130,375,86,function() mark("stairs") end)
        local floor=button(window,"Floor",222,375,82,function() mark("floor") end)
        local quick=button(window,"Export",310,375,96,function() export(false) end)
        local full=button(window,"Full log",412,375,92,function() export(true) end)
        button(window,"Hide",510,375,92,function() window:Hide() end)
        refresh=function()
            local s=view or ForeverQOLPerformanceRun
            toggle:SetText(active and "Stop" or "Record")
            stairs:SetEnabled(active~=nil); floor:SetEnabled(active~=nil)
            quick:SetEnabled(not active and s~=nil); full:SetEnabled(not active and s~=nil)
            local rows=s and s.rows or {}
            status:SetText(s and ((active and "|cffff8055RECORDING|r" or s.reason).."  "..clock(s.elapsed).."  |  "..s.zone.."  |  "..#s.marks.." marks") or "Ready to record your next run")
            if active then
                local b=rows[#rows]
                stats:SetText(b and ("Last interval  %.1f FPS   /   1%% low %.1f   /   Run  %d slow   /   %d severe"):format(b.fps,b.low,s.slow,s.hitch) or "Collecting frames...")
            else stats:SetText(s and summary(s) or "Start inside the dungeon. Hide this window while recording.") end
            frames(rows,false); ping(rows,true)
            hint:SetText(active and "Recording continues when hidden. Mark issues with /fqperf stairs or /fqperf floor." or "Export includes highlights. Full log includes every interval. Only the latest run is kept.")
        end
    end
    window:Show(); window:Raise(); refresh()
end
P.open=open
SLASH_FOREVERQOLPERF1="/fqperf"
SlashCmdList.FOREVERQOLPERF=function(msg)
    local cmd=msg:lower():match("^%s*(%S*)")
    if cmd=="start" then start()
    elseif cmd=="stop" then stop()
    elseif cmd=="stairs" or cmd=="floor" or cmd=="mark" or cmd=="up" or cmd=="down" then mark(cmd)
    elseif cmd=="export" or cmd=="full" then export(cmd=="full")
    else open() end
end

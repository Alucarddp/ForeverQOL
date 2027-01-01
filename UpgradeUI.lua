local G=ForeverQOLScoring
local D=G.catalog
local function duration(n)
    return ("%02d:%02d"):format(math.floor(n/60),math.floor(n%60))
end
local function timer(frame,fn)
    local elapsed=.5
    frame:HookScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=.5 then elapsed=0; fn() end
    end)
end
local function details(tab)
    ForeverQOLOpenSettings("FQ Upgrades",tab or 2)
end
local function pause()
    D.pause(not D.paused())
end
function D.dashboard(w,button,label,build,controls)
    local panel=CreateFrame("Frame",nil,w,"BackdropTemplate")
    panel:SetPoint("TOPLEFT",397,-69); panel:SetPoint("BOTTOMRIGHT",-10,22)
    if ForeverQOLStyleSettingsPanel then ForeverQOLStyleSettingsPanel(panel) end
    local function line(y,font,x,width)
        local t=label(panel,x or 12,-y,width or 320,font or "GameFontHighlightSmall")
        if not width then t:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-12,-y) end
        if font then t:SetTextColor(.71,.87,1) end
        return t
    end
    local title=line(10,"GameFontNormal",12,225)
    local settings=button(panel,"Settings",253,-5,81,function()details()end)
    settings:ClearAllPoints(); settings:SetPoint("TOPRIGHT",-10,-6)
    local stage=line(32)
    local function meter(y)
        local caption=line(y,"GameFontNormalSmall")
        local bar=CreateFrame("StatusBar",nil,panel)
        bar:SetHeight(10); bar:SetPoint("TOPLEFT",12,-y-17); bar:SetPoint("TOPRIGHT",-12,-y-17)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetMinMaxValues(0,1); bar:SetStatusBarColor(.22,.63,.91)
        local bg=bar:CreateTexture(nil,"BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.035,.062,.10,1)
        return function(name,n,total)
            local v=total and total>0 and math.min(1,n/total)
            caption:SetText(v and ("%s   %d / %d   %.0f%%"):format(name,n,total,v*100) or name.."   --")
            bar:SetValue(v or 0)
        end
    end
    local capture,process=meter(54),meter(124)
    local found,dup,added,remaining,clock,speed,mode=line(88),line(104),line(158),line(174),line(199),line(216),line(233)
    local hint=line(256,"GameFontNormalSmall",12,320)
    hint:SetWordWrap(true); hint:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-12,40)
    local function toggle(show)
        panel:SetShown(show)
        if show then
            for _,f in ipairs(controls) do f:Hide() end
        else
            for _,f in ipairs(controls) do f:Show() end
            D.redraw()
        end
    end
    local a=button(panel,"Pause",10,-318,90,function()
        if D.busy() or D.paused() then pause()
        elseif D.pending>0 then D.retry() else details() end
    end)
    local b=button(panel,"Cancel",104,-318,96,function()
        if D.busy() then D.abort() else details() end
    end)
    local c=button(panel,"Hide progress",204,-318,130,function() toggle(false) end)
    c:ClearAllPoints(); c:SetPoint("BOTTOMRIGHT",-10,10)
    a:ClearAllPoints(); a:SetPoint("BOTTOMLEFT",10,10)
    b:ClearAllPoints(); b:SetPoint("LEFT",a,"RIGHT",5,0)
    local last,at,rate,kind,samples,showCancel
    local function update()
        local busy=D.busy()
        local caption=not (D.scanning() or D.paused()) and "AH Scan"
            or panel:IsShown() and "Hide Progress" or "View Progress"
        if build:GetText()~=caption then build:SetText(caption) end
        if not panel:IsShown() then kind=nil; return end
        local r=D.run
        if not r then stage:SetText(D.stage());return end
        D.finish()
        title:SetText(busy and (r.quick and "Bulk price refresh" or "Database Builder") or r.partial and "Partial results" or "Database Summary")
        stage:SetText(D.stage())
        local s,p=D.stats,D.pass or D.lastPass
        local rows=r.total and s.rows or 0
        capture(r.partial and "Rows read (unconfirmed)" or "Auction rows",rows,r.total)
        found:SetText(("Unique gear  %d     Reused  %d"):format(r.found,s.reused))
        dup:SetText(("Duplicates skipped  %d     Missing links  %d"):format(s.dupes,s.missing or 0))
        if r.quick and r.total then
            process("Known prices updated",r.found,D.count)
        else
            process(p and "Equipment pass "..p.attempt or "Equipment",p and p.checked or 0,p and p.total)
        end
        added:SetText(("Library  %d     Added  %d     Pending  %d"):format(D.count,s.new-r.added,D.pending))
        remaining:SetText(("Unresolved  %d     Complete records  %d"):format(busy and (p and p.info+p.variant+p.stats+p.errors or 0) or D.pending,D.count-D.partial))
        local now=GetTime()
        local ranking=not busy and D.isRanking() and D.ranking
        local phase=ranking or D.progress or D.pass
        local n=ranking and ranking.checked or D.progress and rows or D.pass and D.pass.checked
        local total=phase and phase.total
        if not phase or phase~=kind or D.paused() or D.suspended or phase.waiting or phase==D.pass and D.needsAH() then
            rate,samples=nil,0
        elseif now>at then
            local delta=(n-last)/(now-at)
            rate=rate and rate*.75+delta*.25 or delta
            samples=samples+1
        end
        last,at,kind=n,now,phase
        local eta=rate and samples>=5 and rate>0 and total>n and duration((total-n)/rate)
        clock:SetText("Total  "..duration((D.workEnd or now)-(D.workAt or r.at)).."      Stage ETA  "..(eta or "--"))
        speed:SetText(("Speed  %s     FPS  %.0f"):format(rate and ("%.1f/s"):format(rate) or "--",GetFramerate and GetFramerate() or s.fps or 0))
        mode:SetText("Mode  "..(D.options.mode or "Balanced")..((busy or ranking) and D.throttled and "   -   Reduced frame budget" or ""))
        local cooldown=math.max(0,math.max(D.book and D.book.request or 0,D.book and D.book.fresh or 0,D.cooldown or 0)+900-time())
        if not D.loaded then
            title:SetText("Opening saved gear")
            capture(D.loadStage or "Reading local data",D.loadedRows or 0,D.blockCount)
            found:SetText("Local data only. No auction request.")
            dup:SetText("")
            process(("Gear indexed  %d"):format(D.count),D.count)
            added:SetText(("Prices  %d     Pending  %d"):format(D.quotes or 0,D.pending))
            remaining:SetText("")
        elseif ranking then
            title:SetText("Finding upgrades")
            stage:SetText((ranking.sorting and "Sorting " or "Scoring ")..(ranking.slot or "gear"))
            process("Gear checked",ranking.checked,ranking.total)
            capture("Slots ready",ranking.ready,ranking.slots)
            found:SetText(("Cached scores  %d     New scores  %d"):format(ranking.reused or 0,ranking.scored or 0))
            dup:SetText(("Outside filters  %d"):format(ranking.skipped or 0))
        end
        local msg=not D.loaded and (D.error or "Saved gear opens in the background. You can close this panel.")
            or ranking and "View Upgrades to see finished slots. Click a slot to check it first."
            or D.live and "Checking live gear listings. Keep FQ Upgrades open."
            or D.needsAH() and "Keep the Auction House open until auction data collection is complete."
            or D.error or r.failed and D.note or r.interrupted and "Capture stopped. Saved equipment retained."
            or busy and D.options.background==false and "Closing the Auction House pauses local processing."
            or busy and D.paused() and "Saved items are safe. Resume when ready."
            or busy and D.loaded and "You can now close the Auction House. Equipment processing will continue in the background."
            or r.browsed and (("%d live gear prices read. View Upgrades for matches."):format(r.priceRows or 0))
            or r.partial and "Only cached or unconfirmed rows available. Use AH Scan after cooldown for a fresh scan."
            or r.captured and r.quick and "Prices refreshed. Shift-click AH Scan to discover new equipment."
            or r.captured and D.pending==0 and "Capture finished. You can now close the Auction House."
            or D.pending>0 and "Idle. Retry checks missing item details only. View Upgrades shows matching gear."
            or D.note or "Browse your saved equipment."
        hint:SetText(msg..(cooldown>0 and ("\nFull scan cooldown  "..duration(cooldown)) or ""))
        a:SetText(D.paused() and "Resume" or busy and "Pause" or D.pending>0 and "Retry" or "Details")
        b:SetText(busy and "Cancel" or "Details")
        local hasCancel=busy or D.pending>0
        if showCancel~=hasCancel then
            showCancel=hasCancel
            b:SetShown(hasCancel)
            c:ClearAllPoints()
            c:SetPoint("BOTTOMLEFT",hasCancel and b or a,"BOTTOMRIGHT",5,0)
            c:SetPoint("BOTTOMRIGHT",panel,"BOTTOMRIGHT",-10,10)
        end
        b:SetEnabled(not busy or D.loaded)
        c:SetText(busy and "Hide Progress" or "View Upgrades")
    end
    panel:Hide()
    D.show=function(show) toggle(show);update() end
    D.panel=panel
    timer(w,update)
    update()
end

function ForeverQOLBuildUpgradePage(p,card,text,action,selector,switch,window)
    local P=D.options
    local pages,tabs={},{}
    local function group(i,title,top,h)
        return card(pages[i],title,-top,h,"FQ Upgrades")
    end
    local function open(progress,weights)
        if P.enabled==false then print("Enable FQ Upgrades first.");return end
        window:Hide()
        if weights then ForeverQOLOpenUpgradeWeights() else ForeverQOLOpenUpgrades() end
        if D.show then D.show(progress) end
    end
    local function check(panel,i,label,key,getTable)
        local function obj() return getTable and getTable() or P end
        switch(panel,{label=label,get=function() return obj()[key]~=false end,
            set=function(v)
                obj()[key]=v
                if key=="enabled" then D.wake() end
                if key=="background" and v and D.backgroundHold then D.pause(false) end
                D.configure()
            end},16+(i%2)*375,-40-math.floor(i/2)*40,p)
    end
    p.selectTab=function(i)
        for n,v in ipairs(pages) do
            v:SetShown(n==i)
            if ForeverQOLStyleSettingsButton then ForeverQOLStyleSettingsButton(tabs[n],n==i) end
        end
    end
    for i,title in ipairs({"Recommendations","Database","Performance & Market"}) do
        local k=i
        tabs[i]=action(p.frame,title,(i-1)*259,0,252,function()p.selectTab(k)end,p)
        pages[i]=CreateFrame("Frame",nil,p.frame)
        pages[i]:SetAllPoints(p.frame)
    end
    local function viewUpgrades() open(false) end
    local c=group(1,"General",42,143)
    local view=action(c,"View upgrades",0,0,165,viewUpgrades,p)
    view:ClearAllPoints()
    view:SetPoint("TOPRIGHT",-12,-2)
    local dungeon=action(c,"Dungeon upgrades",0,0,165,function() window:Hide(); ForeverQOLOpenDungeonUpgrades() end,p)
    dungeon:ClearAllPoints()
    dungeon:SetPoint("TOPRIGHT",-184,-2)
    check(c,0,"Enable FQ Upgrades","enabled")
    check(c,1,"Show Auction House tab (after reload)","tab")
    check(c,2,"Remember last specialization","remember",G.shopCharacter)
    check(c,3,"Remember selected slot","rememberSlot",G.shoppingFilters)
    local prefs=group(1,"Shopping preferences",194,222)
    local filters=G.shoppingFilters
    selector(prefs,16,-42,193,function()
        local v,name=G.rankMode(filters())
        return v,"Sort: "..tostring(name or v)
    end,function()return G.rankModes end,function(v)filters().ranking=v;D.configure()end,p)
    local function input(x,name,key,y,default,low,high)
        y=y or 43
        text(prefs,name,x,-y-6,119,"GameFontHighlightSmall")
        local box=CreateFrame("EditBox",nil,prefs,"InputBoxTemplate")
        box:SetSize(77,24);box:SetPoint("TOPLEFT",x+125,-y);box:SetAutoFocus(false)
        local function load()
            if not box:HasFocus() then box:SetText(tostring(filters()[key] or default)) end
        end
        box:SetScript("OnTextChanged",function(self,user)
            local n=tonumber(self:GetText())
            if user and n and n>=(low or 0) and n<math.huge and (not high or n<=high) and not InCombatLockdown() then filters()[key]=n; D.configure() end
        end)
        if default then
            box:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(name)
                GameTooltip:AddLine(key=="valueCopper" and "Coppers added to price for ranking only. Higher gives cheap upgrades more room. Default 500 (5s)."
                    or "Price sensitivity from 1 to 100. Higher favours savings. Default 50.",1,.86,.58,true)
                GameTooltip:Show()
            end)
            box:SetScript("OnLeave",function() GameTooltip:Hide() end)
        end
        box:SetScript("OnEditFocusLost",load)
        box:SetScript("OnEnterPressed",function(self)self:ClearFocus()end)
        ForeverQOLStyleInput(box)
        table.insert(p.updates,load)
    end
    input(245,"Max gold","gold");input(492,"Min upgrade %","percent")
    local switches=CreateFrame("Frame",nil,prefs)
    switches:SetPoint("TOPLEFT",0,-40);switches:SetSize(754,138)
    check(switches,0,"Show pre-raid BiS ranks","bis",filters)
    check(switches,1,"Show over-budget gear","over",filters)
    check(switches,2,"Show incomplete scores","partial",filters)
    check(switches,3,"Include saved and unpriced upgrades","stale",filters)
    local qualities={"Any quality","Common","Uncommon","Rare","Epic","Legendary"}
    selector(prefs,16,-165,193,function()local q=filters().quality or 0;return q,"Min quality: "..(q==0 and "any" or qualities[q+1]) end,
        function()local list={};for i,v in ipairs(qualities) do list[i]={i-1,v} end;return list end,
        function(q)filters().quality=q;D.configure()end,p)
    input(245,"Smart cushion (c)","valueCopper",166,500,0,100000000)
    input(492,"Cost weight %","valueWeight",166,50,1,100)
    local weights=group(1,"Specialization & stat weights",425,119)
    selector(weights,16,-44,247,function() return G.selection(),(G.selection()==0 and "Auto - " or "")..(G.shockadin() and "Shockadin DPS" or G.title() or "Loading") end,
        G.choices,function(v)G.select(v);D.configure()end,p)
    action(weights,"Edit stat weights",276,-43,182,function()open(false,true)end,p)
    action(weights,"Restore profile weights",476,-43,220,function()G.reset();D.configure()end,p)
    local preset=selector(weights,16,-79,247,G.holyProfile,G.holyChoices,
        function(v) G.selectHoly(v);D.configure() end,p)
    local versus=selector(weights,276,-79,247,G.compareSelection,G.compareChoices,function(v) G.compareWith(v);D.configure() end,p)
    local info=text(weights,"",534,-86,212,"GameFontHighlightSmall")
    table.insert(p.updates,function()
        local active=G.holyProfile()
        if preset then preset:SetShown(active~=nil) end
        -- Close the gap while there is no preset to choose.
        local x=active~=nil and 276 or 16
        if versus.at~=x then
            versus.at=x
            versus:ClearAllPoints(); versus:SetPoint("TOPLEFT",x,-79)
            info:ClearAllPoints(); info:SetPoint("TOPLEFT",x+260,active~=nil and -80 or -86)
            info:SetWidth(active~=nil and 212 or 460)
        end
        info:SetText(G.shockadin() and "Shockadin DPS - set target and seal in Edit stat weights." or active and "Holy preset applies to upgrades and tooltips." or "Automatic follows your talents.")
    end)
    local health=group(2,"Equipment library",42,236)
    local state=text(health,"",17,-46,736,"GameFontNormal")
    local sample=text(health,"",435,-69,315,"GameFontHighlightSmall")
    local activity=text(health,"",17,-69,410,"GameFontHighlightSmall")
    local meter=CreateFrame("StatusBar",nil,health)
    meter:SetPoint("TOPLEFT",17,-90); meter:SetSize(730,7)
    meter:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    meter:SetStatusBarColor(.22,.63,.91); meter:SetMinMaxValues(0,1)
    local track=meter:CreateTexture(nil,"BACKGROUND")
    track:SetAllPoints(); track:SetColorTexture(.035,.062,.10,1)
    local left=text(health,"",17,-108,365,"GameFontHighlightSmall")
    local right=text(health,"",389,-108,355,"GameFontHighlightSmall")
    left:SetSpacing(8);right:SetSpacing(8)
    local function when(stamp) return stamp and stamp>0 and date("%d %b %H:%M",stamp) or "Unknown" end
    local tools=group(2,"Database controls",288,139)
    local start=action(tools,"AH Scan",14,-42,168,function()
        if D.busy() or D.paused() then open(true);return end
        if not D.atAH() then print("Open the auction house to update the database.");return end
        local rebuild=IsShiftKeyDown()
        open(true); if P.enabled~=false and not D.busy() then D.start(rebuild) end
    end,p)
    start:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Click to refresh prices. Shift-click to rebuild gear.")
        GameTooltip:Show()
    end)
    start:SetScript("OnLeave",function() GameTooltip:Hide() end)
    action(tools,"View Progress",199,-42,165,function()open(true)end,p)
    action(tools,"Retry unresolved",386,-42,172,D.retry,p)
    action(tools,"Diagnostics",574,-42,150,function()SlashCmdList.FOREVERQOLDB("")end,p)
    local control=action(tools,"Pause",14,-85,168,pause,p)
    action(tools,"View upgrades",199,-85,165,viewUpgrades,p)
    local reason=text(tools,"",386,-83,350,"GameFontHighlightSmall")
    local reset=group(2,"Reset data",437,111)
    local warning=text(reset,"Choose a reset to see what it removes.",15,-40,735,"GameFontHighlightSmall")
    local target
    local function ask(k)
        target=k
        warning:SetText(k=="market" and "Clear prices for this market only? All gear and preferences stay." or
            "Delete all shared gear records and pending links? Prices and preferences stay.")
    end
    action(reset,"Reset equipment",14,-67,174,function()ask("items")end,p)
    action(reset,"Reset prices",201,-67,157,function()ask("market")end,p)
    local confirm=action(reset,"Confirm deletion",380,-67,180,function()
        if not target then return end
        if D.busy() or not D.loaded or D.error then warning:SetText("Finish or cancel processing first.")
        else D.reset(target);warning:SetText("Reset complete.") end
        target=nil
    end,p)
    local cancel=action(reset,"Cancel",576,-67,104,function()target=nil;warning:SetText("No changes made.")end,p)
    pages[2]:SetScript("OnHide",function() target=nil; warning:SetText("Choose a reset to see what it removes.") end)
    local perf=group(3,"Processing",42,224)
    selector(perf,16,-44,192,function() return P.mode or "Balanced" end,
        function()return {{"Eco","Eco"},{"Balanced","Balanced"},{"Fast","Fast"}}end,function(v)P.mode=v end,p)
    local pauseButton=action(perf,"Pause",228,-43,130,pause,p)
    local perfStatus=text(perf,"",380,-49,360,"GameFontHighlightSmall")
    local opts=CreateFrame("Frame",nil,perf);opts:SetSize(756,110);opts:SetPoint("TOPLEFT",0,-51)
    check(opts,0,"Pause during combat","combat")
    check(opts,1,"Continue after auction house closes","background")
    text(perf,"Eco uses less frame time. Balanced adapts to frame duration. Fast allows more work per frame.",18,-148,721,"GameFontHighlightSmall")
    text(perf,"Only captured items can be processed after closing the auction house.",18,-176,720,"GameFontHighlightSmall")
    local market=group(3,"Market & integrations",280,225)
    check(market,0,"Use Auctionator scanner","auctionator")
    check(market,1,"Import Cheap Upgrades scans","cheap")
    check(market,2,"OneForAll pre-raid lists","ofa")
    selector(market,17,-135,190,function()local h=P.hours or 8;return h,h.." hours"end,
        function()return {{1,"1 hour"},{4,"4 hours"},{8,"8 hours"},{24,"24 hours"}}end,function(v)P.hours=v;D.configure()end,p)
    text(market,"Older prices are marked Saved. Gear stays visible by default.",220,-142,507,"GameFontHighlightSmall")
    text(market,"Imports apply to future scans. Direct Mastercraft pricing is unavailable.",17,-186,715,"GameFontHighlightSmall")
    local function update()
        confirm:SetShown(target~=nil);cancel:SetShown(target~=nil)
        start:SetText((D.busy() or D.paused()) and "View Progress" or "AH Scan")
        local caption=D.paused() and "Resume" or "Pause"
        control:SetText(caption);pauseButton:SetText(caption)
        local title,detail,v=D.activity()
        state:SetText("FQ Upgrades  |  "..title)
        local u=D.usage
        local usage=u and u.kb and ("All FQ  %.1f MB%s  (%ds ago)"):format(u.kb/1024,u.cpu and (" / %.2f ms"):format(u.cpu) or "",GetTime()-u.at)
        sample:SetText(usage or "Hover FPS to sample total addon usage.")
        activity:SetWordWrap(false)
        activity:SetText(detail or "")
        meter:SetShown(v~=nil)
        if v then meter:SetValue(v) end
        perfStatus:SetText(title)
        local last=D.pass or D.lastPass
        if last and D.pending>0 then
            reason:SetText(("Item data %d    Variant mismatch %d\nStats or tooltip %d    Errors %d"):format(last.info,last.variant,last.stats,last.errors))
        else reason:SetText("Updates need an open auction house.") end
        left:SetText(("Unique item IDs   %d\nEquipment variants   %d\nComplete records   %d\nPartial scores   %d\nPending   %d     Unresolved   %d"):format(D.unique,D.count,D.count-D.partial,D.partial,D.pending,D.pass and (D.pass.info+D.pass.variant+D.pass.stats+D.pass.errors) or D.busy() and 0 or D.pending))
        right:SetText(("Market prices   %d\nSchema   %s\nLast gear update   %s\nLast price   %s\nSaved size   %s"):format(D.quotes or 0,D.library and D.library.schema or "--",when(D.library and D.library.updated),when(D.book and D.book.updated),D.size and ("~%.2f MiB"):format(D.size) or title:find("Estimating",1,true) and "Calculating..." or "Run diagnostics"))
    end
    table.insert(p.updates,update)
    timer(p.frame,function()
        if pages[1]:IsVisible() then
            for _,fn in ipairs(p.updates) do fn() end
        else update() end
    end)
    p.selectTab(1)
end


-- How far the scan is: a thin bar above the status line, and a card where the items
-- of the chosen slot will come. New players wait minutes for their first scan.
function D.scanMeter(window,listView,label)
    local function meter(parent)
        local bar=CreateFrame("StatusBar",nil,parent)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetMinMaxValues(0,1); bar:SetStatusBarColor(.22,.63,.91)
        local bg=bar:CreateTexture(nil,"BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.035,.062,.10,1)
        return bar
    end
    local thin=meter(window); thin:Hide()
    D.placeScan=function(width,y)
        thin:ClearAllPoints(); thin:SetPoint("TOPLEFT",10,-y); thin:SetSize(width,4)
    end
    local card=CreateFrame("Frame",nil,listView)
    card:SetPoint("TOPLEFT",0,-10); card:SetPoint("TOPRIGHT",0,-10); card:SetHeight(140); card:Hide()
    local title=label(card,8,-6,300,"GameFontNormal")
    local stage=label(card,8,-30,200)
    local left=label(card,8,-30,200); left:SetJustifyH("RIGHT")
    left:ClearAllPoints(); left:SetPoint("TOPRIGHT",-8,-30)
    local bar=meter(card); bar:SetHeight(12); bar:SetPoint("TOPLEFT",8,-48); bar:SetPoint("TOPRIGHT",-8,-48)
    local ready=label(card,8,-66,300)
    local note=label(card,8,-88,320); note:SetWordWrap(true)
    note:ClearAllPoints(); note:SetPoint("TOPLEFT",8,-88); note:SetPoint("TOPRIGHT",-8,-88)
    note:SetTextColor(.72,.81,.92)
    local kind,last,at,rate,samples
    -- What is running, how much of it is done, and the time left once that is steady.
    local function state()
        if not D.loaded then
            if not D.blockCount or D.blockCount<1 then return end
            return "Opening your gear library",math.min(1,D.loadedRows/D.blockCount)
        end
        local r=D.isRanking() and D.ranking
        if not r then return end
        local part=r.total>0 and math.min(1,r.checked/r.total) or 1
        local now=GetTime()
        if kind~=r then kind,last,at,rate,samples=r,r.checked,now,nil,0
        elseif now-at>=1 then
            local speed=(r.checked-last)/(now-at)
            rate=rate and rate*.7+speed*.3 or speed
            last,at,samples=r.checked,now,samples+1
        end
        local time
        if samples>=3 and rate>0 and not D.suspended then
            local s=(r.total-r.checked)/rate
            time=s<50 and "less than a minute left" or ("about %d min left"):format(math.max(1,math.floor(s/60+.5)))
        end
        return (r.sorting and "Sorting " or "Scoring ")..(r.slot or "gear"),part,time,r
    end
    local function halted() return InCombatLockdown() and "Paused during combat" or "Paused" end
    local function update()
        local name,part,time,r=state()
        thin:SetShown(name~=nil)
        if name then thin:SetValue(part) end
        local show=name~=nil and D.slotOpen~=false
        card:SetShown(show)
        if show then
            title:SetText(r and r.first and "First scan of your gear library" or r and "Checking your gear library" or "Opening your gear library")
            stage:SetText(D.suspended and halted() or ("%s   %d%%"):format(r and name or "Reading",math.floor(part*100)))
            left:SetText(time or "")
            bar:SetValue(part)
            ready:SetText(r and ("%d of %d slots ready"):format(r.ready or 0,r.slots) or "")
            note:SetText(not r and "" or (r.first and "Only the first scan takes this long. After that it is much quicker, also with new gear or a new level.\n\n" or "")
                .."You can close this window or /reload. It carries on where it stopped.")
        end
        return name,part,time
    end
    D.scanProgress=function()
        local name,part,time=update()
        if not name then return end
        return ("%s   %d%%%s"):format(D.suspended and halted() or name,math.floor(part*100),time and "   "..time or "")
    end
end

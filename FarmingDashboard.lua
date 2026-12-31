local F = ForeverQOLFarming
local function duration(seconds)
    if not seconds then return "--" end
    seconds = math.floor(math.max(0, seconds))
    if seconds >= 3600 then return ("%d:%02d:%02d"):format(math.floor(seconds/3600), math.floor(seconds/60)%60, seconds%60) end
    return ("%d:%02d"):format(math.floor(seconds/60), seconds%60)
end

local function ownerName(owner)
    local name = owner.name or "Unknown character"
    return owner.realm and owner.realm ~= "" and (name.." - "..owner.realm) or name
end

local function estimate(owner, run)
    local profit, missing = F.estimate(owner, run)
    return F.cash(profit)..(missing > 0 and (" (+%d unpriced)"):format(missing) or "")
end

local function mode(run)
    if run.group == nil then return "Unknown" end
    return run.group and "Group" or "Solo"
end

-- Wings of one dungeon are farmed separately. The bosses that died tell which
-- one it was, so runs saved before this split up as well. The first boss of
-- each wing is its last one: killing it settles the matter.
local wings={
    [229]={mixed="Blackrock Spire: Both sides",
        {"Lower Blackrock Spire","overlord wyrmthalak","highlord omokk","shadow hunter vosh'gajin","war master voone",
            "mother smolderweb","urok doomhowl","quartermaster zigris","halycon","gizrul the slavener","mor grayhoof",
            "bannok grimaxe","crystal fang","ghok bashguud","spirestone butcher","spirestone battle lord","spirestone lord magus","burning felguard"},
        {"Upper Blackrock Spire","general drakkisath","pyroguard emberseer","solakar flamewreath","goraluk anvilcrack",
            "warchief rend blackhand","gyth","the beast","jed runewatcher","lord valthalak"}},
    [329]={mixed="Stratholme: Both sides",
        {"Stratholme: Undead","baron rivendare","ramstein the gorger","baroness anastari","nerub'enkan","maleki the pallid",
            "magistrate barthilas","stonespine","black guard swordsmith"},
        {"Stratholme: Living","balnazzar","the unforgiven","timmy the cruel","malor the zealous","cannon master willey",
            "archivist galford","crimson hammersmith","hearthsinger forresten","skul","ezra grimm","postmaster malown"}},
    [429]={mixed="Dire Maul: Several wings",
        {"Dire Maul: East","alzzin the wildshaper","zevrim thornhoof","hydrospawn","lethtendris","pusillin","isalien"},
        {"Dire Maul: West","prince tortheldrin","tendris warpwood","illyanna ravenoak","magister kalendris","immol'thar","tsu'zee","lord hel'nurath"},
        {"Dire Maul: North","king gordok","guard mol'dar","stomper kreeg","guard fengus","guard slip'kik","captain kromcrush","cho'rush the observer"}},
}
local wingOf={}
for map,list in pairs(wings) do
    wingOf[map]={}
    for i,wing in ipairs(list) do for n=2,#wing do wingOf[map][wing[n]]=i end end
end
local function runName(run)
    local list=wings[run.map]
    if not list or not run.name then return run.name end
    local count,finished,last={},0,nil
    for _,kill in pairs(run.bosses or {}) do
        local name=type(kill)=="table" and type(kill.name)=="string" and kill.name:lower() or ""
        local i=wingOf[run.map][name]
        if i then
            count[i]=(count[i] or 0)+1
            if name==list[i][2] then finished,last=finished+1,i end
        end
    end
    if finished>1 then return list.mixed end
    if last then return list[last][1] end
    local best,most,tie=nil,0,false
    for i,n in pairs(count) do
        if n>most then best,most,tie=i,n,false elseif n==most then tie=true end
    end
    if best and not tie then return list[best][1] end
    return run.name
end

-- A visit to several wings, or one that never showed its wing, says nothing
-- about what either wing earns.
local function oneWing(run)
    local list=wings[run.map]
    if not list then return true end
    local name=runName(run)
    for _,wing in ipairs(list) do if wing[1]==name then return true end end
    return false
end

-- Stepped in and out again: no boss, no loot, no repairs. Not a run, even
-- when it was marked as completed.
local function blank(run)
    return run.exited and not run.suspended and run~=F.activeRun() and (run.raw or 0)==0 and (run.repairs or 0)==0
        and not next(run.items or {}) and not next(run.made or {}) and not next(run.bosses or {}) or false
end

local function status(run, legacy, split)
    if split then return "Split record" end
    if legacy then return "Legacy / unknown" end
    if run == F.activeRun() then return run.cleared and "Cleared / inside" or "In progress" end
    if run.suspended then return run.cleared and "Cleared / suspended" or "Suspended" end
    return run.cleared and "Completed" or "Incomplete"
end

local function tint(run, value, legacy, split)
    if legacy or split or run==F.activeRun() or run.suspended then return "|cff9fb4cc"..value.."|r" end
    return (run.cleared and "|cff7be0a0" or "|cfff2b65a")..value.."|r"
end

-- Pre-0.1.165 could seal a run at the timestamp of the next cast. A chain
-- of these boundaries with changing cast tokens is not reliable history.
local function flaggedSplits(runs)
    local flags={}
    local first,short=1,0
    local function finish(last)
        if last-first>=2 and short>=2 then
            for i=first,last do flags[runs[i]]=true end
        end
        first,short=last+1,0
    end
    for i,run in ipairs(runs) do
        if (run.seconds or math.huge)<=15 then short=short+1 end
        local older=runs[i+1]
        if not (older and older.sealed and older.exited==run.entered and older.map==run.map
            and older.difficulty==run.difficulty and older.copy and run.copy and older.copy~=run.copy) then
            finish(i)
        end
    end
    return flags
end

local function collect(character, days, archived, all)
    local rows = {}
    local cutoff = days > 0 and time()-days*86400 or 0
    local function append(owner, records, legacy)
        local flags=not legacy and flaggedSplits(records or {})
        for _, run in ipairs(records or {}) do
            if type(run) == "table" and (run.entered or 0) >= cutoff and
                (all or (not not run.archived) == archived) then
                rows[#rows+1] = {owner=owner, run=run, legacy=legacy, split=flags and flags[run],blank=not legacy and blank(run)}
            end
        end
    end
    for guid, owner in pairs(F.characters()) do
        if character == "" or character == guid then
            append(owner, owner.farming and owner.farming.runs, false)
            append(owner, owner.history, true)
            if owner.run then append(owner, {owner.run}, true) end
        end
    end
    table.sort(rows, function(a,b)
        local x, y = a.run, b.run
        if x.entered ~= y.entered then return (x.entered or 0) > (y.entered or 0) end
        if a.owner ~= b.owner then return ownerName(a.owner) < ownerName(b.owner) end
        return (x.uid or 0) > (y.uid or 0)
    end)
    return rows
end

-- Exited visits include partial clears. Unlike clear-time averages, these totals
-- include the money from farming trash or leaving before the final boss.
local function counted(entry,scope)
    local r=entry.run
    return not entry.legacy and not entry.split and not entry.blank and r.exited and not r.suspended and r~=F.activeRun()
        and (scope=="all" or (scope=="clear" and r.cleared) or scope==mode(r))
end

local function earnings(entries,scope)
    local groups,rows={},{}
    local total={count=0,seconds=0,timed=0,mixed=0}
    for _,entry in ipairs(entries) do
        local r=entry.run
        if counted(entry,scope) and not oneWing(r) then
            total.mixed=total.mixed+1
        elseif counted(entry,scope) then
            local name=runName(r)
            local s=groups[name]
            if not s then
                s={name=name,map=r.map,latest=entry,count=0,clears=0,raw=0,repairs=0,profit=0,missing=0,
                    seconds=0,timed=0,timedRuns=0,clearCount=0,clearSeconds=0}
                groups[name]=s
                rows[#rows+1]=s
            end
            local profit,missing=F.estimate(entry.owner,r)
            s.count=s.count+1
            if r.cleared then
                s.clears=s.clears+1
                if r.clearSeconds then
                    s.clearCount=s.clearCount+1
                    s.clearSeconds=s.clearSeconds+r.clearSeconds
                    s.best=math.min(s.best or r.clearSeconds,r.clearSeconds)
                end
            end
            s.raw=s.raw+r.raw
            s.repairs=s.repairs+r.repairs
            s.profit=s.profit+profit
            s.missing=s.missing+missing
            total.count=total.count+1
            if (r.seconds or 0)>0 then
                s.seconds=s.seconds+r.seconds
                s.timed=s.timed+profit
                s.timedRuns=s.timedRuns+1
                total.seconds=total.seconds+r.seconds
                total.timed=total.timed+profit
            end
        end
    end
    total.rate=F.rate(total.timed,total.seconds)
    for _,s in ipairs(rows) do
        s.rate=F.rate(s.timed,s.seconds)
        s.average=s.profit/s.count
        s.length=s.timedRuns>0 and s.seconds/s.timedRuns or nil
        s.clearTime=s.clearCount>0 and s.clearSeconds/s.clearCount or nil
        -- Against the hourly average of all these runs together.
        s.versus=s.rate and total.rate and total.rate>0 and s.rate/total.rate-1 or nil
    end
    return rows,total
end

-- Best first. Only the length of a run is better when it is lower.
local function ranked(rows,key)
    table.sort(rows,function(a,b)
        local x,y=a[key],b[key]
        if x~=y then
            if not x or not y then return x~=nil end
            if key=="length" then return x<y end
            return x>y
        end
        return a.name<b.name
    end)
    return rows
end

-- One lucky run should not be called the best farm while others are proven.
local PROVEN=3
local function bestOf(rows,key)
    local best
    for _,s in ipairs(rows) do
        local value=s[key]
        if value then
            local proven=s.count>=PROVEN
            local better=not best or (key=="length" and value<best[key]) or (key~="length" and value>best[key])
            if not best or (proven and best.count<PROVEN) or (proven==(best.count>=PROVEN) and better) then best=s end
        end
    end
    return best
end

local themes={[329]="Cinders",[289]="Spire",[230]="Forge",[229]="Forge",[48]="Spire",
        [429]="Grove",[349]="Grove",[109]="Grove",[43]="Grove",[189]="Cinders",[33]="Spire",
        [70]="Ruins",[209]="Ruins",[34]="Forge",[36]="Forge"}
-- Aggregate runs retain their original names and use a representative wing.
local journalNames={
    ["Stratholme"]="Stratholme: Living", ["Stratholme: Undead"]="Stratholme: Living",
    ["Stratholme: Both sides"]="Stratholme: Living", ["Blackrock Spire"]="Lower Blackrock Spire",
    ["Upper Blackrock Spire"]="Lower Blackrock Spire", ["Blackrock Spire: Both sides"]="Lower Blackrock Spire",
    ["Dire Maul"]="Dire Maul: East", ["Dire Maul: West"]="Dire Maul: East", ["Dire Maul: North"]="Dire Maul: East",
    ["Dire Maul: Several wings"]="Dire Maul: East", ["Scarlet Monastery"]="Scarlet Monastery: Cathedral",
    ["The Shaper's Terrace"]="Shaper's Terrace", ["The Temple of Atal'Hakkar"]="Sunken Temple",
    ["Stormwind Stockade"]="The Stockade", ["Deadmines"]="The Deadmines",
}
function F.setGoldCardArt(art,s,width,tall)
    -- Resolve at paint time so the journal can load after ForeverQOL.
    local journal=_G.ForeverDungeonJournal_NS
    local images=type(journal)=="table" and journal.DUNGEON_HOME_ART
    if type(images)=="table" then
        local key=images[s.name] and s.name or journalNames[s.name]
        local path=images[key]
        if (type(path)=="string" and path~="" or type(path)=="number" and path>0)
            and art:SetTexture(path)~=false and (not art.GetTexture or art:GetTexture()) then
            local crops=journal.DUNGEON_HOME_TEXCOORD
            local uv=type(crops)=="table" and crops[key]
            local l,r,t,b=0,1,0,1
            if type(uv)=="table" and type(uv[1])=="number" and type(uv[2])=="number"
                and type(uv[3])=="number" and type(uv[4])=="number" then
                l,r,t,b=uv[1],uv[2],uv[3],uv[4]
            end
            -- Keep the journal's focal point in our smaller thumbnail.
            local inset=tall and 0 or (b-t)*.18
            local side=(r-l)*(1-(width or 1))/2
            art:SetTexCoord(l+side,r-side,t+inset,b-inset)
            return
        end
    end
    art:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\Farm"..(themes[s.map] or "Peak"))
    local side=(1-(width or 1)*(tall and .64 or 1))/2
    art:SetTexCoord(side,1-side,0,1)
end

-- Two units are enough to compare dungeons, and whole gold from 10g for a
-- rounded total. Tooltips keep the exact copper.
local function coins(value,round)
    if not value then return "--" end
    local n=math.floor(math.abs(value))
    local g,s,c=math.floor(n/10000),math.floor(n/100)%100,n%100
    local function part(amount,unit,color,second) return (second and "%02d|cff%s%s|r" or "%d|cff%s%s|r"):format(amount,color,unit) end
    local out
    if g>=100 then out=part(g,"g","ffd24a")
    elseif g>=10 and round then out=part(g,"g","ffd24a")
    elseif g>0 then out=part(g,"g","ffd24a").." "..part(s,"s","c3ccd8",true)
    elseif s>0 then out=part(s,"s","c3ccd8").." "..part(c,"c","dd9a66",true)
    else out=part(c,"c","dd9a66") end
    return (value<0 and "-" or "")..out
end

local function minutes(seconds)
    if not seconds then return "--" end
    local m=math.max(1,math.floor(seconds/60+.5))
    return m>=60 and ("%dh %02dm"):format(math.floor(m/60),m%60) or m.." min"
end

local function plural(n,word) return n.." "..word..(n==1 and "" or "s") end

local CARD,CARD_STEP,CARD_WIDTH,LIST_HEIGHT=78,84,366,330
local function goldCards(panel,text,open)
    local scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",0,-124)
    scroll:SetSize(744,LIST_HEIGHT)
    local child=CreateFrame("Frame",nil,scroll)
    child:SetSize(744,LIST_HEIGHT)
    scroll:SetScrollChild(child)
    local pool,data,top={},{},0
    local function tooltip(b)
        local s=b.stat
        if not s then return end
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:SetText(s.name)
        local function line(k,v) GameTooltip:AddDoubleLine(k,v,.80,.86,.94,1,1,1) end
        line("Average per hour",F.cash(s.rate))
        line("Average per run",F.cash(s.average))
        line("Average time inside",duration(s.length))
        line("Visits / completed",s.count.." / "..s.clears)
        line("Average clear",duration(s.clearTime))
        line("Best clear",duration(s.best))
        line("Total time inside",duration(s.seconds))
        line("Coin looted",F.cash(s.raw))
        line("Loot value (vendor)",F.cash(s.profit-s.raw+s.repairs))
        line("Repairs",F.cash(s.repairs))
        line("Total profit",F.cash(s.profit))
        if s.missing>0 then line("Unpriced items",tostring(s.missing)) end
        GameTooltip:AddLine("Click to see these runs",.61,.85,1)
        GameTooltip:Show()
    end
    for i=1,(math.ceil(LIST_HEIGHT/CARD_STEP)+1)*2 do
        local b=CreateFrame("Button",nil,child)
        pool[i]=b
        b:SetSize(CARD_WIDTH,CARD)
        local function rect(layer,x,y,w,h,r,g,blue,a)
            local t=b:CreateTexture(nil,layer)
            t:SetPoint("TOPLEFT",x,-y); t:SetSize(w,h); t:SetColorTexture(r,g,blue,a)
            return t
        end
        rect("BACKGROUND",0,0,CARD_WIDTH,CARD,.095,.128,.178,1)
        rect("HIGHLIGHT",0,0,CARD_WIDTH,CARD,.54,.78,1,.12)
        b.art=b:CreateTexture(nil,"ARTWORK")
        b.art:SetPoint("TOPLEFT",4,-4); b.art:SetSize(94,70)
        local function label(x,y,w,align,font)
            local t=text(b,"",x,-y,w,font)
            t:SetJustifyH(align); t:SetWordWrap(false); t:SetMaxLines(1)
            return t
        end
        b.title=label(106,7,252,"LEFT")
        b.visits=label(106,29,124,"LEFT","GameFontHighlightSmall")
        b.rate=label(230,24,128,"RIGHT")
        b.rate:SetFont(STANDARD_TEXT_FONT,19,"")
        rect("ARTWORK",106,49,252,3,.16,.22,.30,1)
        b.bar=rect("OVERLAY",106,49,252,3,.98,.76,.32,1)
        b.length=label(106,58,56,"LEFT","GameFontHighlightSmall")
        b.average=label(162,58,106,"CENTER","GameFontHighlightSmall")
        b.versus=label(268,58,90,"RIGHT","GameFontHighlightSmall")
        b:SetScript("OnEnter",tooltip)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b:SetScript("OnClick",function(self)
            if self.stat then GameTooltip:Hide(); open(self.stat) end
        end)
    end
    local function small(word) return "|cffadc4de"..word.."|r" end
    local function paint()
        local first=math.floor(scroll:GetVerticalScroll()/CARD_STEP)*2
        for i,b in ipairs(pool) do
            local index=first+i
            local s=data[index] or nil
            b.stat=s
            b:SetShown(s~=nil)
            if s then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT",(index-1)%2*(CARD_WIDTH+8),-math.floor((index-1)/2)*CARD_STEP)
                F.setGoldCardArt(b.art,s,.47,true)
                b.title:SetText(s.name)
                b.visits:SetText(s.count==1 and "only 1 run" or plural(s.count,"run"))
                if s.count<PROVEN then b.visits:SetTextColor(.95,.70,.35) else b.visits:SetTextColor(.68,.77,.87) end
                -- Green pays better than your average hour, red pays worse.
                local r,g,blue=1,.90,.62
                if (s.rate or 0)<0 or (s.versus and s.versus<=-.1) then r,g,blue=.96,.48,.42
                elseif s.versus and s.versus>=.1 then r,g,blue=.48,.88,.63 end
                b.rate:SetTextColor(r,g,blue)
                b.rate:SetText(coins(s.rate)..(s.missing>0 and "*" or "")..small("/h"))
                b.bar:SetShown((s.rate or 0)>0)
                b.bar:SetColorTexture(r,g,blue,1)
                b.bar:SetWidth(math.max(2,252*math.min(1,math.max(0,s.rate or 0)/math.max(1,top))))
                b.length:SetText(minutes(s.length))
                b.average:SetText(coins(s.average)..small(" a run"))
                b.versus:SetText(s.versus and ("%+d%%"):format(math.floor(s.versus*100+.5))..small(" vs avg") or "")
                b.versus:SetTextColor(r,g,blue)
                if GameTooltip:IsOwned(b) then tooltip(b) end
            end
        end
    end
    scroll:HookScript("OnVerticalScroll",paint)
    return function(list,reset)
        data,top=list,0
        for _,s in ipairs(list) do top=math.max(top,s.rate or 0) end
        local height=math.max(LIST_HEIGHT,math.ceil(#data/2)*CARD_STEP)
        child:SetHeight(height)
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(reset and 0 or math.min(scroll:GetVerticalScroll(),height-LIST_HEIGHT))
        paint()
    end
end

local function performance(rows, sortKey)
    local byDungeon, result = {}, {}
    for _, entry in ipairs(rows) do
        local run = entry.run
        if not entry.legacy and not entry.split and not entry.blank and run.exited and run ~= F.activeRun() then
            local key = runName(run)
            local stats = byDungeon[key]
            if not stats then
                stats = {name=key, mode=mode(run), difficulty=run.difficulty, completed=0, clears=0,
                    clearSeconds=0, timed=0, count=0, seconds=0, copper=0, ratedCopper=0, missing=0, raw=0, recent=0}
                byDungeon[key] = stats
                result[#result+1] = stats
            end
            stats.recent = math.max(stats.recent, run.entered or 0)
            if stats.mode~=mode(run) then stats.mode="All modes" end
            if run.cleared then
                stats.completed = stats.completed + 1
                if run.clearSeconds then
                    stats.clears = stats.clears + 1
                    stats.clearSeconds = stats.clearSeconds + run.clearSeconds
                    stats.fastest = math.min(stats.fastest or run.clearSeconds, run.clearSeconds)
                end
            end
            if run.cleared or not F.get("excludeIncomplete") then
                local copper, missing = F.estimate(entry.owner, run)
                stats.count = stats.count + 1
                stats.copper = stats.copper + copper
                stats.raw = stats.raw + run.raw
                stats.missing = stats.missing + missing
                if run.seconds > 0 then
                    stats.timed = stats.timed + 1
                    stats.seconds = stats.seconds + run.seconds
                    stats.ratedCopper = stats.ratedCopper + copper
                end
            end
        end
    end
    for _,stats in ipairs(result) do
        stats.rate = F.rate(stats.ratedCopper, stats.seconds)
        stats.average = stats.count>0 and stats.copper/stats.count or nil
        stats.total = stats.count>0 and stats.copper or nil
    end
    table.sort(result, function(a,b)
        if sortKey and sortKey~="name" then
            local x, y = a[sortKey] or -math.huge, b[sortKey] or -math.huge
            if x ~= y then return x > y end
        end
        if a.name ~= b.name then return a.name < b.name end
        if a.difficulty ~= b.difficulty then return a.difficulty < b.difficulty end
        return a.mode < b.mode
    end)
    return result
end

local function lootRows(entry)
    local items = {}
    local prices = entry.owner.farming and entry.owner.farming.prices or {}
    for key, count in pairs(entry.run.items or {}) do
        local item = prices[key]
        local remaining=F.remaining(entry.run,key)
        items[#items+1] = {key=key,count=count,remaining=remaining,name=item and item.name or key,price=item and item.price}
    end
    table.sort(items, function(a,b)
        if a.name == b.name then return a.key < b.key end
        return a.name < b.name
    end)
    return items
end

-- A bounded pool keeps scrolling large account histories inexpensive.
local function list(parent, text, x, y, width, height, rowHeight, onClick, isSelected, columns, rightClick)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetSize(width, height)
    scroll:SetPoint("TOPLEFT", x, y)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, height)
    scroll:SetScrollChild(child)
    local pool, data, formatter = {}, {}, nil
    local function paint()
        local first = math.floor(scroll:GetVerticalScroll()/rowHeight)
        for i, button in ipairs(pool) do
            local index = first+i
            local entry = data[index]
            button.entry = entry
            button:SetShown(entry ~= nil)
            if entry then
                button:SetPoint("TOPLEFT", 0, -(index-1)*rowHeight)
                local values=formatter(entry)
                if columns then
                    for k,label in ipairs(button.labels) do label:SetText(values[k] or "") end
                else
                    button.label:SetText(values)
                    button.label:SetTextColor(1,.86,.62)
                end
                if button.selection then button.selection:SetShown(isSelected(entry)) end
            end
        end
    end
    for i=1,math.ceil(height/rowHeight)+1 do
        local button = CreateFrame("Button", nil, child)
        button:SetSize(width-4, rowHeight)
        if columns then
            button.labels={}
            for k,col in ipairs(columns) do
                local label=text(button,"",col[1],-4,col[2],"GameFontHighlightSmall")
                label:SetHeight(rowHeight-6); label:SetJustifyV("MIDDLE")
                label:SetJustifyH(col[3] or "LEFT"); label:SetWordWrap(false)
                label:SetMaxLines(rowHeight>=36 and 2 or 1)
                if k>1 then label:SetTextColor(.85,.82,.76) end
                button.labels[k]=label
            end
        else
            button.label = text(button, "", 5, -4, width-12, "GameFontHighlightSmall")
            button.label:SetHeight(rowHeight-5)
            button.label:SetJustifyV("TOP")
            button.label:SetWordWrap(true)
        end
        if isSelected then
            button.selection = button:CreateTexture(nil, "BACKGROUND")
            button.selection:SetAllPoints()
            button.selection:SetColorTexture(.11,.32,.52,.80)
        end
        if onClick then
            local highlight = button:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(.23,.52,.75,.44)
            if rightClick then button:RegisterForClicks("RightButtonUp") end
            button:SetScript("OnClick", function(self) if self.entry then onClick(self.entry,self) end end)
        else
            button:EnableMouse(false)
        end
        pool[i] = button
    end
    scroll:HookScript("OnVerticalScroll", paint)
    return function(rows, formatRow, reset)
        data, formatter = rows, formatRow
        local size = math.max(height, #rows*rowHeight)
        child:SetHeight(size)
        scroll:UpdateScrollChildRect()
        scroll:SetVerticalScroll(reset and 0 or math.min(scroll:GetVerticalScroll(), size-height))
        paint()
    end
end

local function tsv()
    local rows = {}
    local function row(...)
        local fields = {}
        for index=1,select("#", ...) do
            local value = select(index, ...)
            fields[index] = tostring(value == nil and "" or value):gsub("[%c]", " ")
        end
        rows[#rows+1] = table.concat(fields, "\t")
    end
    row("run", "character", "dungeon", "map", "difficulty", "entry epoch", "exit epoch", "status", "group",
        "seconds", "observed seconds", "active seconds", "inactive seconds", "clear epoch", "clear seconds", "clear source",
        "raw copper", "vendor estimate copper", "unpriced items", "repair copper", "legacy wallet net copper", "legacy vendor copper", "archived", "disenchant estimate copper")
    for index, entry in ipairs(collect("", 0, false, true)) do
        local run = entry.run
        if entry.legacy then
            row(index, ownerName(entry.owner), run.name, run.id, nil, run.entered, run.left, status(run, true), nil,
                run.left and run.entered and run.left-run.entered, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
                run.earned, run.vendor, run.archived == true)
        else
            local seconds, observed, active = F.timing(run)
            local value, missing = F.valuation(entry.owner, run.items,run.removed)
            row(index, ownerName(entry.owner), run.name, run.map, run.difficulty, run.entered, run.exited,
                status(run,false,entry.split), mode(run), seconds, observed, active, observed-active, run.cleared, run.clearSeconds,
                run.clearSource, run.raw, value, missing, run.repairs, nil, nil, run.archived == true, F.madeValue(run))
        end
        for _, item in ipairs(lootRows(entry)) do row("item", index, item.key, item.name, item.count, item.price, item.remaining, item.count-item.remaining) end
        if not entry.legacy then
            for _, kill in pairs(run.bosses) do row("boss", index, kill.name, kill.at, kill.seconds) end
        end
    end
    local parts, lines, bytes = {}, {}, 0
    for _, line in ipairs(rows) do
        if bytes+#line > 12000 and #lines > 0 then
            parts[#parts+1] = table.concat(lines, "\n").."\n"
            lines, bytes = {}, 0
        end
        lines[#lines+1] = line
        bytes = bytes+#line+1
    end
    parts[#parts+1] = table.concat(lines, "\n").."\n"
    return parts
end

function ForeverQOLBuildFarmingPage(page, card, text, action, selector, switch, styleButton)
    local parent = page.frame
    local panels, tabs = {}, {}
    local tab, selected, archived, showSplits = "Dungeon Gold", nil, false, false
    local period="session"
    local character, days = "", 0
    -- Open on the character being played. An alt without runs shows everyone.
    local characterChosen=false
    local function playedCharacter()
        local guid=UnitGUID("player")
        if type(guid)~="string" or (issecretvalue and issecretvalue(guid)) then return end
        local owner=F.characters()[guid]
        return owner and owner.farming and owner.farming.runs and #owner.farming.runs>0 and guid or ""
    end
    local function defaultCharacter()
        if not characterChosen then character=playedCharacter() or character end
    end
    local dungeon=""
    local refreshList, render
    local function notice(panel, label, x, y, width)
        return text(panel, label, x, y, width, "GameFontHighlightSmall")
    end
    local function filters(panel,characterWidth,dateX,dateWidth)
        selector(panel, 0, -3, characterWidth or 280, function()
            defaultCharacter()
            local owner = F.characters()[character]
            return character, owner and ownerName(owner) or "All characters"
        end, function()
            local choices = {{"", "All characters"}}
            for guid, owner in pairs(F.characters()) do choices[#choices+1] = {guid, ownerName(owner)} end
            return choices
        end, function(value) character = value; characterChosen = true; selected = nil; refreshList(true) end, page)
        local names = {[0]="All dates", [7]="Past 7 days", [30]="Past 30 days", [90]="Past 90 days"}
        selector(panel, dateX or 292, -3, dateWidth or 140, function() return days, names[days] end,
            function() return {{0,names[0]},{7,names[7]},{30,names[30]},{90,names[90]}} end,
            function(value) days = value; selected = nil; refreshList(true) end, page)
    end
    local function setTabStyle(button, active)
        styleButton(button, active)
        button.farmingIndicator:SetShown(active)
    end
    local historyBack="Dungeon Gold"
    local function selectTab(name,keepScroll)
        if not tabs[name] then return end
        if name=="Run History" and tab~=name then
            historyBack=tab=="Dungeon Performance" and tab or "Dungeon Gold"
        end
        panels[tab]:Hide()
        setTabStyle(tabs[tab],false)
        tab=name
        panels[tab]:Show()
        setTabStyle(tabs[tab],true)
        refreshList(not keepScroll)
        render()
    end
    page.selectTab=selectTab
    local tabWidths = {158,142,198,125,115}
    local left = 0
    for i, name in ipairs({"Dungeon Gold", "Run History", "Dungeon Performance", "Overview", "Settings"}) do
        local panel = CreateFrame("Frame", nil, parent)
        panel:SetPoint("TOPLEFT", 0, -43)
        panel:SetPoint("BOTTOMRIGHT")
        panels[name] = panel
        panel:SetShown(name == tab)
        local button = action(parent, name, left, 0, tabWidths[i], function()
            selectTab(name)
        end, page)
        button:SetWidth(tabWidths[i])
        button.farmingIndicator = button:CreateTexture(nil,"ARTWORK")
        button.farmingIndicator:SetPoint("BOTTOMLEFT",8,-3)
        button.farmingIndicator:SetPoint("BOTTOMRIGHT",-8,-3)
        button.farmingIndicator:SetHeight(2)
        button.farmingIndicator:SetColorTexture(.61,.85,1,1)
        tabs[name] = button
        setTabStyle(button, name == tab)
        left = left+tabWidths[i]+8
    end

    local overview = panels.Overview
    local green, red, gold, muted = {.39,.80,.51}, {.90,.38,.33}, {.98,.76,.32}, {.68,.77,.87}
    local function valueColor(value)
        if not value or value==0 then return muted end
        return value>0 and green or red
    end
    local function moneyText(label, value, color)
        label:SetText(F.cash(value))
        label:SetTextColor(unpack(color or valueColor(value)))
    end
    local function panel(parent,x,y,w,h)
        local f=CreateFrame("Frame",nil,parent,"BackdropTemplate")
        f:SetPoint("TOPLEFT",x,y); f:SetSize(w,h)
        ForeverQOLStyleSettingsPanel(f)
        return f
    end
    local function metric(x)
        local tile=panel(overview,x,-38,185,74)
        local caption=notice(tile,"",12,-10,162)
        caption:SetTextColor(unpack(muted))
        local value=text(tile,"--",12,-31,162,"GameFontNormal")
        return function(label,amount,color)
            caption:SetText(label)
            moneyText(value,amount,color)
        end
    end
    local balanceCard,accountCard,profitCard,rateCard=metric(0),metric(195),metric(390),metric(585)
    local periods={{"session","Session"},{"today","Today"},{"7","7 days"},{"30","30 days"}}
    local periodNames={session="Session",today="Today",["7"]="7 days",["30"]="30 days"}
    notice(overview,"Farming period",5,-10,111)
    selector(overview,116,-3,108,function() return period,periodNames[period] end,
        function() return periods end,function(value) period=value; refreshList(true); render() end,page)
    local worldNote=notice(overview,"",240,-10,374)
    worldNote:SetTextColor(unpack(muted))
    worldNote:SetWordWrap(false)
    action(overview,"Reset session",630,-3,140,F.resetSession,page)

    local cashPanel=panel(overview,0,-122,270,146)
    text(cashPanel,"Session cash flow",12,-11,244,"GameFontNormal")
    local cashBars={}
    for i,label in ipairs({"Received","Spent","Net cash"}) do
        local y=-40-(i-1)*30
        notice(cashPanel,label,12,y,92)
        local value=notice(cashPanel,"",109,y,148); value:SetJustifyH("RIGHT")
        local track=cashPanel:CreateTexture(nil,"ARTWORK")
        track:SetPoint("TOPLEFT",12,y-19); track:SetSize(245,4); track:SetColorTexture(.08,.14,.22,1)
        local fill=cashPanel:CreateTexture(nil,"OVERLAY")
        fill:SetPoint("LEFT",track,"LEFT"); fill:SetHeight(4)
        cashBars[i]={value=value,fill=fill}
    end
    local graph=panel(overview,280,-122,490,146)
    local graphTitle=text(graph,"",12,-11,315,"GameFontNormal")
    local graphAmount=notice(graph,"",326,-14,151); graphAmount:SetJustifyH("RIGHT")
    local graphEmpty=notice(graph,"",15,-65,457); graphEmpty:SetJustifyH("CENTER")
    local graphNote=notice(graph,"",13,-123,462)
    graphNote:SetTextColor(unpack(muted))
    local graphBars={}
    for i=1,30 do
        local mark=CreateFrame("Frame",nil,graph)
        mark:EnableMouse(true)
        local fill=mark:CreateTexture(nil,"ARTWORK")
        mark.fill=fill
        mark:SetScript("OnEnter",function(self)
            if not self.bucket then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(self.bucket.label)
            GameTooltip:AddLine(self.bucket.value~=nil and F.cash(self.bucket.value) or "No tracked runs")
            GameTooltip:Show()
        end)
        mark:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        mark:Hide()
        graphBars[i]=mark
    end
    local baseline=graph:CreateTexture(nil,"BORDER")
    baseline:SetPoint("TOPLEFT",13,-80); baseline:SetSize(462,1)
    baseline:SetColorTexture(.42,.56,.72,.8); baseline:Hide()
    local function drawGraph(buckets)
        local maxValue,present=0,false
        for _,bucket in ipairs(buckets) do
            if bucket.value~=nil then present=true; maxValue=math.max(maxValue,math.abs(bucket.value)) end
        end
        graphEmpty:SetShown(not present)
        baseline:SetShown(present)
        local step=462/math.max(1,#buckets)
        for i,mark in ipairs(graphBars) do
            local bucket=buckets[i]
            mark.bucket=bucket
            mark:SetShown(present and bucket~=nil)
            if present and bucket then
                mark:SetPoint("TOPLEFT",13+(i-1)*step,-43); mark:SetSize(step,74)
                local value=bucket.value
                mark.fill:SetShown(value~=nil)
                if value~=nil then
                    local height=maxValue>0 and math.abs(value)/maxValue*34 or 0
                    mark.fill:ClearAllPoints()
                    mark.fill:SetPoint(value<0 and "TOP" or "BOTTOM",mark,"TOP",0,-37)
                    mark.fill:SetSize(math.min(38,step*.68),math.max(2,height))
                    mark.fill:SetColorTexture(unpack(valueColor(value)))
                end
            end
        end
    end
    local explanation=notice(overview,"",4,-274,760)
    explanation:SetTextColor(unpack(muted)); explanation:SetWordWrap(true)
    local recent=card(overview,"Recent dungeon activity", -310, 127)
    local recentCols={{2,269},{276,131},{419,80,"RIGHT"},{509,205,"RIGHT"}}
    local recentScope=notice(recent,"",449,-10,304); recentScope:SetJustifyH("RIGHT")
    for i,label in ipairs({"Dungeon","Status","Inside","Est. loot profit"}) do
        local col=recentCols[i]
        local heading=notice(recent,label,col[1]+10,-40,col[2])
        heading:SetJustifyH(col[3] or "LEFT"); heading:SetTextColor(unpack(muted))
    end
    local recentList=list(recent,text,10,-58,724,65,21,function(entry)
        if entry.empty then return end
        character,days,archived,dungeon="",0,false,""
        characterChosen=true
        selected=entry
        selectTab("Run History")
    end,nil,recentCols)
    local compare=panel(overview,0,-447,770,62)
    text(compare,"Dungeon comparison",12,-8,286,"GameFontNormal")
    local comparison1=notice(compare,"",12,-35,363)
    local comparison2=notice(compare,"",392,-35,362)
    comparison1:SetWordWrap(false); comparison2:SetWordWrap(false)

    local goldPanel=panels["Dungeon Gold"]
    -- This page answers one question: what is worth farming now. It has its own
    -- filters, and the ones for looking back are on Dungeon Performance.
    local sortKey,longest,goldScope="rate",0,"clear"
    local sorts={rate="Best gold per hour",average="Best gold per run",length="Shortest runs"}
    local lengths={[0]="Any run length",[30]="Up to 30 minutes",[45]="Up to 45 minutes",[60]="Up to 1 hour"}
    local goldScopes={clear="Completed runs only",all="Include unfinished runs"}
    selector(goldPanel,0,-3,250,function() return sortKey,sorts[sortKey] end,function()
        return {{"rate",sorts.rate},{"average",sorts.average},{"length",sorts.length}}
    end,function(v) sortKey=v; refreshList(true) end,page)
    selector(goldPanel,260,-3,250,function() return longest,lengths[longest] end,function()
        return {{0,lengths[0]},{30,lengths[30]},{45,lengths[45]},{60,lengths[60]}}
    end,function(v) longest=v; refreshList(true) end,page)
    selector(goldPanel,520,-3,250,function() return goldScope,goldScopes[goldScope] end,function()
        return {{"clear",goldScopes.clear},{"all",goldScopes.all}}
    end,function(v) goldScope=v; refreshList(true) end,page)
    local function goldTile(i,label,hero)
        local tile=panel(goldPanel,(i-1)*195,-38,185,76)
        if hero then
            ForeverQOLStyleSettingsPanel(tile,.155,.125,.062)
            tile:SetBackdropBorderColor(.78,.60,.27,1)
        end
        local caption=notice(tile,label,12,-9,162)
        caption:SetTextColor(unpack(hero and {.96,.84,.58} or muted))
        local value=text(tile,"--",12,-27,166,"GameFontNormal")
        value:SetFont(STANDARD_TEXT_FONT,hero and 23 or 19,"")
        value:SetTextColor(1,.90,.62); value:SetWordWrap(false)
        local detail=notice(tile,"",12,-54,162)
        detail:SetTextColor(unpack(muted)); detail:SetWordWrap(false)
        return function(amount,line) value:SetText(amount); detail:SetText(line) end
    end
    local hourTile,runTile=goldTile(1,"Best per hour",true),goldTile(2,"Best per run")
    local shortTile,averageTile=goldTile(3,"Shortest run"),goldTile(4,"Your average per hour")
    local goldEmpty=notice(goldPanel,"No finished dungeon runs match these filters.",8,-154,700)
    local goldHint=notice(goldPanel,"",4,-463,756)
    local paintGold=goldCards(goldPanel,text,function(s)
        archived=false; dungeon=s.name; selected=s.latest
        character,days,characterChosen=playedCharacter() or "",0,false
        selectTab("Run History")
    end)
    local perf = panels["Dungeon Performance"]
    filters(perf,184,390,118)
    local scope,perfSort="all","name"
    local scopes={all="All visits",Solo="Solo",Group="Group",clear="Completed"}
    local perfSorts={name="Name",recent="Most recent",total="Total profit",rate="Profit / hour",average="Profit / run",raw="Coin looted"}
    local function dungeonPicker(parent,x,y,width)
        return selector(parent,x,y,width,function() return dungeon,dungeon=="" and "All dungeons" or dungeon end,function()
            local names,seen={},{}
            for _,entry in ipairs(collect(character,days,parent==panels["Run History"] and archived)) do
                local name=runName(entry.run)
                if name and not seen[name] then seen[name]=true; names[#names+1]=name end
            end
            table.sort(names)
            local choices={{"","All dungeons"}}
            for _,name in ipairs(names) do choices[#choices+1]={name,name} end
            return choices
        end,function(value) dungeon=value; selected=nil; refreshList(true); render() end,page)
    end
    dungeonPicker(perf,190,-3,194)
    selector(perf,514,-3,132,function() return scope,scopes[scope] end,function()
        return {{"all",scopes.all},{"Solo",scopes.Solo},{"Group",scopes.Group},{"clear",scopes.clear}}
    end,function(v) scope=v; refreshList(true) end,page)
    selector(perf,652,-3,118,function() return perfSort,perfSorts[perfSort] end,function()
        return {{"name",perfSorts.name},{"recent",perfSorts.recent},{"total",perfSorts.total},
            {"rate",perfSorts.rate},{"average",perfSorts.average},{"raw",perfSorts.raw}}
    end,function(v) perfSort=v; refreshList(true) end,page)
    local performanceCols={{6,222},{235,88,"RIGHT"},{330,139,"RIGHT"},{474,111,"RIGHT"},{591,135,"RIGHT"}}
    for i,label in ipairs({"Dungeon / mode","Completed","Clear avg / best","Est. / run","Est. / hour"}) do
        local col=performanceCols[i]
        local heading=notice(perf,label,col[1],-43,col[2])
        heading:SetJustifyH(col[3] or "LEFT"); heading:SetTextColor(1,.75,.31)
    end
    local statsList=list(perf,text,0,-65,743,174,34,function(stat)
        dungeon=stat.name; selected=nil; refreshList(false,true)
    end,function(stat) return stat.name==dungeon end,performanceCols)
    local runsTitle=notice(perf,"",5,-249,730)
    local runCols={{5,145},{156,178},{340,128},{477,92,"RIGHT"},{580,144,"RIGHT"}}
    for i,label in ipairs({"Entered","Dungeon","Status","Time inside","Est. profit"}) do
        local col=runCols[i]
        local heading=notice(perf,label,col[1],-275,col[2])
        heading:SetJustifyH(col[3] or "LEFT"); heading:SetTextColor(1,.75,.31)
    end
    local dungeonRuns=list(perf,text,0,-296,743,158,26,function(entry)
        archived=false; selected=entry; selectTab("Run History")
    end,function(entry) return selected and selected.run==entry.run end,runCols)
    notice(perf, "Clear times use completed runs. Hourly rates use time inside. * Some items are unpriced.", 3,-467,752)
    local noStats = notice(perf, "Dungeon statistics appear after your first tracked exit.", 7,-78,700)

    local hist = panels["Run History"]
    filters(hist)
    local archiveView = action(hist, "Show archived", 440,-1,143,function()
        archived = not archived
        selected = nil
        refreshList(true)
    end,page)
    local markClear = action(hist, "Mark current run clear", 595,-1,175,function() F.markClear() end,page)
    local detail = card(hist, "Selected run", -35, 470)
    detail:SetPoint("TOPLEFT", 278,-35)
    detail:SetClipsChildren(true)
    action(detail,"Back to dungeon list",282,-1,184,function()
        selectTab(historyBack,true)
    end,page)
    local headerDivider = detail:CreateTexture(nil,"ARTWORK")
    headerDivider:SetColorTexture(.35,.49,.64,.8)
    headerDivider:SetPoint("TOPLEFT", 10,-236)
    headerDivider:SetSize(460,1)
    local historyDungeon=dungeonPicker(hist,0,-38,248)
    local historyRows = list(hist, text, 0,-72,248,369,24,function(entry)
        selected = entry
        refreshList(false)
        render()
    end,function(entry)
        return selected and selected.run == entry.run
    end,{{5,107},{115,123,"RIGHT"}})
    local empty = notice(hist, "No runs match these filters.", 5,-83,226)
    local detailText = notice(detail, "", 12,-45,452)
    local details={}
    for i=1,12 do
        local x=12+((i-1)%2)*230
        local y=-78-math.floor((i-1)/2)*26
        local label=notice(detail,"",x,y,99)
        label:SetTextColor(unpack(muted))
        local value=notice(detail,"",x+100,y,122)
        value:SetJustifyH("RIGHT"); value:SetWordWrap(false)
        details[i]={label=label,value=value}
    end
    local function showFacts(facts)
        for i,cell in ipairs(details) do
            local fact=facts and facts[i]
            cell.label:SetText(fact and fact[1] or "")
            cell.value:SetText(fact and fact[2] or "")
        end
    end
    local itemHint=notice(detail,"Right-click loot to adjust its estimated value.",12,-243,440)
    itemHint:SetTextColor(unpack(muted))
    itemHint:Hide()
    local itemList=list(detail,text,10,-264,438,152,31,function(item,button)
        if not selected or item.empty then return end
        local owner,run=selected.owner,selected.run
        if owner~=F.getOverview() then return end
        ForeverQOLMenu(button,function(_,menu)
            menu:CreateTitle(item.name)
            if item.remaining>0 then
                menu:CreateButton("Remove one from estimate",function()
                    if F.adjustLoot(owner,run,item.key,1) then render() end
                end)
            end
            if item.remaining<item.count then
                menu:CreateButton("Restore one to estimate",function()
                    if F.adjustLoot(owner,run,item.key,-1) then render() end
                end)
            end
        end)
    end,nil,nil,true)
    local archiveRun
    archiveRun = action(detail, "Archive selected run", 12,-428,210,function()
        if not selected or selected.run == F.activeRun() or selected.run.suspended then return end
        selected.run.archived = not selected.run.archived
        selected = nil
        refreshList(false)
    end,page)
    local completeRun
    completeRun = action(detail,"Mark as completed",232,-428,210,function()
        if selected then F.setCompleted(selected.run,not selected.run.cleared) end
    end,page)
    selector(hist,0,-447,252,function()
        return showSplits and "all" or "reliable",showSplits and "Show all records" or "Hide split and empty records"
    end,function() return {{"all","Show all records"},{"reliable","Hide split and empty records"}} end,function(value)
        showSplits=value=="all"; selected=nil; refreshList(true)
    end,page)
    selector(hist, 0,-479,252,function()
        local exclude = F.get("excludeIncomplete")
        return exclude and "exclude" or "include", exclude and "Averages: completed only" or "Averages: include incomplete"
    end, function()
        return {{"exclude","Averages: completed only"},{"include","Averages: include incomplete"}}
    end,function(value) F.set("excludeIncomplete",value=="exclude") end,page)

    local settings = panels.Settings
    local settingsCard = card(settings, "Tracking and automation", 0, 246)
    local fields = {{"track","Track dungeon runs"},{"world","Track open-world farming"},{"inactivity","Track idle time"},
        {"autoSellJunk","Sell grey junk at vendors"},{"summary","Print a summary on dungeon exit"},{"alts","Show alt balances in the gold tooltip"}}
    for i, field in ipairs(fields) do
        local key = field[1]
        switch(settingsCard, {label=field[2], get=function()
            if key=="alts" then return F.getDisplay(key) end
            return F.get(key)
        end,set=function(value)
            if key=="alts" then F.setDisplay(key,value) else F.set(key,value) end
        end}, 10+((i-1)%2)*375,-41-math.floor((i-1)/2)*43,page)
    end
    local function saveThreshold(box)
        F.set("idleSeconds", box:GetText())
        box:SetText(tostring(F.get("idleSeconds")))
        box:ClearFocus()
    end
    local threshold = CreateFrame("EditBox", nil, settingsCard, "InputBoxTemplate")
    local caption = notice(settingsCard, "Idle threshold", 14,-186,143)
    caption:SetTextColor(1,.86,.62)
    threshold:SetSize(57,25); threshold:SetPoint("TOPLEFT", 150,-181); threshold:SetAutoFocus(false)
    threshold:SetNumeric(true); threshold:SetMaxLetters(3)
    threshold:SetScript("OnEnterPressed", saveThreshold)
    threshold:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:SetText(tostring(F.get("idleSeconds"))) end)
    ForeverQOLStyleInput(threshold)
    notice(settingsCard, "seconds (15-600)", 216,-186,131)
    action(settingsCard, "Save threshold", 347,-179,135,function() saveThreshold(threshold) end,page)
    notice(settingsCard, "Open a vendor while holding Shift to bypass automatic junk selling for that visit.", 14,-218,733)

    local data = card(settings, "History and export", -256, 111)
    local instructions = notice(data, "Export includes archived and legacy runs.", 14,-44,730)
    local parts, part = {}, 1
    local previousPart, nextPart
    local exportPanel = CreateFrame("Frame", nil, data, "BackdropTemplate")
    exportPanel:SetPoint("TOPLEFT",14,-110)
    exportPanel:SetPoint("TOPRIGHT",-14,-110)
    exportPanel:SetHeight(119)
    ForeverQOLStyleSettingsPanel(exportPanel)
    exportPanel:Hide()
    local exportScroll = CreateFrame("ScrollFrame", nil, exportPanel, "UIPanelScrollFrameTemplate")
    exportScroll:SetPoint("TOPLEFT",8,-6)
    exportScroll:SetPoint("BOTTOMRIGHT",-29,7)
    local edit = CreateFrame("EditBox", nil, exportScroll)
    edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(695); edit:SetHeight(107); edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    exportScroll:SetScrollChild(edit)
    local function showExport()
        if not parts[part] then return end
        data:SetHeight(242)
        exportPanel:Show()
        edit:SetText(parts[part]); edit:SetHeight(math.max(107, (edit:GetNumLines() or 1)*select(2,edit:GetFont())+8))
        edit:SetCursorPosition(0); exportScroll:SetVerticalScroll(0); edit:SetFocus(); edit:HighlightText()
        previousPart:SetShown(part>1)
        nextPart:SetShown(part<#parts)
        instructions:SetText(#parts==1 and "Press Ctrl+C to copy the export."
            or ("Part %d of %d. Press Ctrl+C and paste each part in order."):format(part,#parts))
    end
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput and parts[part] then showExport() end
    end)
    action(data, "Generate TSV", 14,-64,142,function() parts,part = tsv(),1; showExport() end,page)
    previousPart = action(data, "Previous part", 160,-64,134,function() if part>1 then part=part-1; showExport() end end,page)
    nextPart = action(data, "Next part", 300,-64,115,function() if part<#parts then part=part+1; showExport() end end,page)
    previousPart:Hide()
    nextPart:Hide()

    local function historyLabel(entry)
        local run=entry.run
        local started=run.entered and date("%d %b %H:%M",run.entered) or "Date unknown"
        if dungeon~="" then return {started,tint(run,status(run,entry.legacy,entry.split),entry.legacy,entry.split)} end
        local name=run.name=="Stormwind Stockade" and "Stockade" or runName(run) or "Unknown dungeon"
        return {started,tint(run,name,entry.legacy,entry.split)}
    end

    local historical={}
    local function periodBuckets(now)
        local buckets,byDay={},{}
        local today=date("%Y-%m-%d",now)
        if period=="today" then
            for hour=0,20,4 do
                buckets[#buckets+1]={label=("%02d:00"):format(hour)}
            end
            return buckets,function(stamp)
                if date("%Y-%m-%d",stamp)==today then
                    local hour=tonumber(date("%H",stamp)) or 0
                    return buckets[math.floor(hour/4)+1]
                end
            end
        end
        local count=tonumber(period) or 1
        local anchor=date("*t",now)
        local noon=time{year=anchor.year,month=anchor.month,day=anchor.day,hour=12}
        for days=count-1,0,-1 do
            local stamp=noon-days*86400
            local bucket={label=date("%d %b",stamp)}
            buckets[#buckets+1]=bucket
            byDay[date("%Y-%m-%d",stamp)]=bucket
        end
        return buckets,function(stamp) return byDay[date("%Y-%m-%d",stamp)] end
    end

    local function compareDungeons(rows)
        local stats=performance(rows)
        local best={}
        for _,stat in ipairs(stats) do
            local rate=F.rate(stat.ratedCopper,stat.seconds)
            if rate then stat.rate=rate; best[#best+1]=stat end
        end
        table.sort(best,function(a,b)
            if a.rate==b.rate then return a.name<b.name end
            return a.rate>b.rate
        end)
        local function summary(stat)
            return ("%s (%s)   %s / hr"):format(stat.name,stat.mode,F.cash(stat.rate))
        end
        comparison1:SetText(best[1] and summary(best[1]) or "No eligible dungeon comparisons for this period.")
        comparison2:SetText(best[2] and summary(best[2]) or "")
    end

    refreshList = function(reset,resetRunScroll)
        local rows
        defaultCharacter()
        if tab == "Overview" then
            rows=collect("",0,false)
            local session=F.getCashSession()
            local began=session and session.started
            local buckets,getBucket
            if period~="session" then buckets,getBucket=periodBuckets(time()) end
            local recentRows,eligible={},{}
            local amount,seconds,missing=0,0,0
            for _,entry in ipairs(rows) do
                local run=entry.run
                local stamp=run.exited or (entry.legacy and run.left) or run.entered
                local bucket=getBucket and stamp and getBucket(stamp)
                local inPeriod=period=="session" and (not began or (stamp or 0)>=began) or bucket~=nil
                if (inPeriod or (period=="session" and run==F.activeRun())) and not entry.split and not entry.blank and #recentRows<3 then
                    recentRows[#recentRows+1]=entry
                end
                if inPeriod and not entry.split and not entry.blank then
                    if not entry.legacy and run.exited and (period~="session" or began) then
                        eligible[#eligible+1]=entry
                        if bucket then
                            local profit,unpriced=F.estimate(entry.owner,run)
                            bucket.value=(bucket.value or 0)+profit
                            amount,seconds,missing=amount+profit,seconds+run.seconds,missing+unpriced
                        end
                    end
                end
            end
            historical={buckets=buckets,amount=amount,seconds=seconds,missing=missing,count=#eligible}
            compareDungeons(eligible)
            recentScope:SetText(period=="session" and not began and "Latest saved runs" or periodNames[period])
            if #recentRows==0 then recentRows[1]={empty=true} end
            recentList(recentRows,function(entry)
                if entry.empty then return {"No dungeon activity in this period."} end
                local run=entry.run
                local elapsed=entry.legacy and (run.left and run.entered and run.left-run.entered) or run.seconds
                return {runName(run) or "Unknown dungeon",tint(run,status(run,entry.legacy),entry.legacy),duration(elapsed),
                    not entry.legacy and F.cash(F.estimate(entry.owner,run)) or "--"}
            end,reset)
        elseif tab == "Dungeon Gold" then
            local all,t=earnings(collect(playedCharacter() or "",0,false),goldScope)
            local cards={}
            for _,s in ipairs(all) do
                if longest==0 or (s.length and s.length<=longest*60) then cards[#cards+1]=s end
            end
            local function winner(tile,key,show)
                local s=bestOf(cards,key)
                tile(s and show(s[key]) or "--",s and s.name or "No runs yet")
            end
            winner(hourTile,"rate",coins)
            winner(runTile,"average",coins)
            winner(shortTile,"length",minutes)
            averageTile(coins(t.rate),"across "..plural(t.count,"run"))
            goldEmpty:SetShown(#cards==0)
            goldHint:SetText("Profit = coin + vendor value of loot - repairs.   * Some loot has no price yet."
                ..(t.mixed>0 and ("   Left out: %s with mixed or unknown wings."):format(plural(t.mixed,"run")) or ""))
            paintGold(ranked(cards,sortKey),reset)
        elseif tab == "Dungeon Performance" then
            local entries={}
            for _,entry in ipairs(collect(character,days,false)) do
                if scope=="all" or counted(entry,scope) then entries[#entries+1]=entry end
            end
            local filtered={}
            local profit,coin=0,0
            for _,entry in ipairs(entries) do
                if (showSplits or not (entry.split or entry.blank)) and (dungeon=="" or runName(entry.run)==dungeon) then
                    filtered[#filtered+1]=entry
                    if counted(entry,scope) then
                        profit,coin=profit+F.estimate(entry.owner,entry.run),coin+entry.run.raw
                    end
                end
            end
            rows = performance(entries,perfSort)
            runsTitle:SetText(("%s  |  %s  |  %s profit, %s of it coin"):format(dungeon=="" and "All dungeons" or dungeon,
                plural(#filtered,"run"),coins(profit,true),coins(coin,true)))
            dungeonRuns(filtered,function(entry)
                local r=entry.run
                return {date("%d %b %Y %H:%M",r.entered or 0),runName(r) or "Unknown",tint(r,status(r,entry.legacy,entry.split),entry.legacy,entry.split),
                    duration(r.seconds),entry.legacy and "--" or estimate(entry.owner,r)}
            end,reset or resetRunScroll)
            noStats:SetShown(#rows == 0)
            statsList(rows,function(stat)
                local label = ("%s / %s"):format(stat.name, stat.mode)
                return {label,tostring(stat.completed),
                    duration(stat.clears>0 and stat.clearSeconds/stat.clears).." / "..duration(stat.fastest),
                    F.cash(stat.count>0 and stat.copper/stat.count),
                    F.cash(F.rate(stat.ratedCopper,stat.seconds))..(stat.missing>0 and " *" or "")}
            end,reset)
        elseif tab == "Run History" then
            historyDungeon:SetText(dungeon=="" and "All dungeons" or dungeon)
            rows = collect(character,days,archived)
            if not showSplits or dungeon~="" then
                local filtered={}
                for _,entry in ipairs(rows) do
                    if (showSplits or not (entry.split or entry.blank)) and (dungeon=="" or runName(entry.run)==dungeon) then filtered[#filtered+1]=entry end
                end
                rows=filtered
            end
            local found
            for _, entry in ipairs(rows) do
                if selected and entry.run == selected.run then found = true; break end
            end
            if not found then selected = rows[1] end
            historyRows(rows,historyLabel,reset)
            empty:SetShown(#rows == 0)
            archiveView:SetText(archived and "Show current" or "Show archived")
        end
    end

    local lastSelected, lastItemRevision
    render = function()
        if tab == "Overview" then
            local owner,total,session,profit,missing,seconds,worldSeconds,worldItems,worldMissing=F.getOverview()
            if not owner then return end
            if (worldSeconds or 0)>0 and period=="session" then
                worldNote:SetText(("Open world  %s coin + %s items  |  %s%s"):format(
                    F.cash(session.worldRaw),F.cash(worldItems),duration(worldSeconds),
                    worldMissing>0 and " *" or ""))
            else worldNote:SetText("") end
            balanceCard("Character balance",owner.balance,gold)
            accountCard("Tracked account total",total,gold)
            local net=session.income-session.spent
            local maximum=math.max(1,session.income,session.spent,math.abs(net))
            local cash={session.income,-session.spent,net}
            for i,bar in ipairs(cashBars) do
                local value=cash[i]
                moneyText(bar.value,value)
                bar.fill:SetShown(value~=0)
                bar.fill:SetWidth(math.max(1,245*math.abs(value)/maximum))
                bar.fill:SetColorTexture(unpack(valueColor(value)))
            end
            if period=="session" then
                profitCard("Session net cash",net)
                rateCard("Net cash / hr",F.rate(net,seconds))
                graphTitle:SetText("Session farming estimate")
                moneyText(graphAmount,profit,gold)
                local made=F.madeValue(session)
                local items=profit-session.raw+session.repairs-made
                local buckets={}
                if session.raw~=0 or items~=0 or session.repairs~=0 or made~=0 then
                    buckets={{label="Coin looted",value=session.raw},{label="Priced loot",value=items},{label="Tracked repairs",value=-session.repairs}}
                    if made>0 then table.insert(buckets,3,{label="Disenchanted, at auction price",value=made}) end
                end
                graphEmpty:SetText(missing>0 and "Waiting for vendor prices." or "No farming income recorded this session.")
                graphNote:SetText("Looted coin  ·  Vendor value  ·  Repairs"..(missing>0 and ("   |   %d unpriced"):format(missing) or ""))
                drawGraph(buckets)
            else
                local amount=historical.count>0 and historical.amount or nil
                local rate=F.rate(historical.amount,historical.seconds)
                profitCard("Dungeon loot profit",amount)
                rateCard("Dungeon gold / hr",rate)
                graphTitle:SetText(period=="today" and "Dungeon farming · 4-hour bins" or "Dungeon farming · by day")
                moneyText(graphAmount,amount,gold)
                graphEmpty:SetText("No usable dungeon estimates in this period.")
                graphNote:SetText("Exited runs, all tracked characters"..(historical.missing>0 and ("   |   %d unpriced"):format(historical.missing) or ""))
                drawGraph(historical.buckets or {})
            end
            explanation:SetText("Cash flow includes vendor sales. Farming combines looted coin, adjusted vendor estimates and disenchants at auction price, less confirmed run repairs.")
        elseif tab == "Run History" then
            local active = F.activeRun()
            markClear:SetShown(active ~= nil and not active.cleared)
            local run = selected and selected.run
            itemHint:SetShown(run and run.items and next(run.items)~=nil and selected.owner==F.getOverview() or false)
            archiveRun:SetShown(run ~= nil and run ~= F.activeRun() and not run.suspended)
            completeRun:SetShown(run~=nil and not selected.legacy and not selected.split and run.exited~=nil
                and not run.suspended and (not run.cleared or run.clearSource=="manual"))
            if run then
                completeRun:SetText(run.cleared and "Mark as incomplete" or "Mark as completed")
                archiveRun:SetText(run.archived and "Restore selected run" or "Archive selected run")
                local heading=(runName(run) or "Dungeon").."  ·  "..ownerName(selected.owner)
                local state=status(run,selected.legacy,selected.split)
                if selected.legacy then
                    detailText:SetText(heading.."\n"..state)
                    showFacts({
                        {"Entered",run.entered and date("%d %b %H:%M:%S",run.entered) or "--"},
                        {"Exited",run.left and date("%d %b %H:%M:%S",run.left) or "--"},
                        {"Time inside",duration(run.left and run.entered and run.left-run.entered)},
                        {"Wallet change",F.cash(run.earned)},{"Vendor sales",F.cash(run.vendor)},
                    })
                else
                    local seconds, observed, active = F.timing(run)
                    local value=F.valuation(selected.owner,run.items,run.removed)
                    local kills=0
                    for _ in pairs(run.bosses or {}) do kills=kills+1 end
                    detailText:SetText(heading.."\n"..mode(run).."  ·  "..tint(run,state,false,selected.split)..
                        (selected.split and "  ·  Excluded from comparisons and charts" or ""))
                    showFacts({
                        {"Entered",run.entered and date("%d %b %H:%M:%S",run.entered) or "--"},
                        {"Exited",run.exited and date("%d %b %H:%M:%S",run.exited) or "--"},
                        {"Time inside",duration(seconds)},{"Clear time",duration(run.clearSeconds)},
                        {"Active / idle",duration(observed>0 and active).." / "..duration(observed>0 and observed-active)},
                        {"Bosses killed",tostring(kills)},
                        {"Coin looted",F.cash(run.raw)},{"Vendor value",F.cash(value)},
                        {"Repairs",F.cash(run.repairs)},{"Est. profit",estimate(selected.owner,run)},
                        F.madeValue(run)>0 and {"Disenchanted",F.cash(F.madeValue(run))} or {"Clear method",run.clearSource or "--"},
                        {"Est. / hour",not selected.split and F.cash(F.rate(F.estimate(selected.owner,run),seconds)) or "--"},
                    })
                end
                if lastSelected ~= run or lastItemRevision ~= F.revision() then
                    if lastSelected ~= run and not selected.legacy then F.refreshPrices(selected.owner,run) end
                    local rows = lootRows(selected)
                    if #rows == 0 then rows[1] = {empty=true} end
                    itemList(rows,function(item)
                        if item.empty then return selected.legacy and "Item details unavailable for legacy records." or "No item loot recorded." end
                        local removed=item.count-item.remaining
                        if removed>0 then
                            return ("%dx %s  |  %d excluded  |  %s"):format(item.count,item.name,removed,
                                item.remaining==0 and "No vendor value" or (item.price and F.cash(item.price*item.remaining) or "Unpriced"))
                        end
                        return ("%dx %s  |  %s each"):format(item.count,item.name,item.price and F.cash(item.price) or "Unpriced")
                    end,lastSelected ~= run)
                end
            else
                detailText:SetText("Select a dungeon run to see timing and loot.")
                showFacts()
                if lastSelected then itemList({},nil,true) end
            end
            lastSelected,lastItemRevision = run,F.revision()
        end
    end

    local lastRevision, lastDay, elapsed = -1, nil, 0
    page.updates[#page.updates+1] = function()
        if not threshold:HasFocus() then threshold:SetText(tostring(F.get("idleSeconds"))) end
        threshold:SetEnabled(not InCombatLockdown())
        refreshList(false)
        render()
    end
    parent:SetScript("OnUpdate",function(_,dt)
        elapsed = elapsed + dt
        if elapsed < 2 then return end
        elapsed = 0
        local day=tab=="Overview" and period~="session" and date("%Y-%m-%d") or nil
        if lastRevision ~= F.revision() or lastDay~=day then
            lastRevision,lastDay=F.revision(),day
            refreshList(false)
        end
        render()
    end)
end

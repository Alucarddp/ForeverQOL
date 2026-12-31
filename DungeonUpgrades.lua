-- Dungeon drops and quest rewards that beat the equipped gear.
-- The loot lists are read live from the Dungeon Journal addon by Exehn. Nothing
-- of it is copied or changed here. Item stats come from the game itself.
local _,ns=...
local G=ForeverQOLScoring
local U=G.upgradeUI
local label,button,groupName=U.label,U.button,U.groupName
local window,status,summary,heading,leftTitle
local profile,viewButton,whereButton,lootButton,sortButton,targetButton,minimum,search
local previous,nextButton,empty
local tiles,rows={},{}
local pages,byName={},{}
-- Session caches: item facts by ID, and their scores for the gear worn now.
local facts,scored,unread={},{},{}
-- Every scored item per dungeon, the list of the chosen tile, and how many
-- items each entry of the dungeon or slot menu has.
local all,chosen,menuCounts={},nil,{}
-- Set pieces a quest chain trades for better ones, by item ID.
local trades={}
local left,right={},{}
local leftFirst,first=1,1
local worker,working,progress,key
local nextKey,nextPublish=0,0
local showTargets=false
local targetRows

local function public(v) return not issecretvalue or not issecretvalue(v) end
local function options()
    local o=ForeverQOLDB.dungeonUpgrades
    if type(o)~="table" then o={}; ForeverQOLDB.dungeonUpgrades=o end
    o.min=tonumber(o.min) or 5
    -- The pre-raid view of 0.1.378 and older is now a filter for both views.
    if o.view=="bis" then o.view,o.loot="dungeons","bis" end
    return o
end
-- Quests, rare spawns and alerts are on until switched off. The rest is opt-in.
local function enabled(name)
    local v=options()[name]
    if v==nil and name=="tier" then return trades.started==true end
    if v==nil then return name~="trash" and name~="event" and name~="lower" and name~="light" end
    return v==true
end
local function journal()
    local j=ForeverDungeonJournal_NS
    return type(j)=="table" and type(j.DB)=="table" and next(j.DB) and j or nil
end

-- Targets, saved per character.
local function targets()
    local all=ForeverQOLDB.dungeonTargets
    if type(all)~="table" then all={}; ForeverQOLDB.dungeonTargets=all end
    local guid=UnitGUID("player")
    if not guid or not public(guid) then return {} end
    all[guid]=all[guid] or {}
    return all[guid]
end
-- Used by the dungeon boss screen: names of targeted items this boss can drop.
function ns.DungeonTargets(npc,name)
    local list
    for _,t in pairs(targets()) do
        for _,p in ipairs(t.places or {}) do
            if (npc and p.npc==npc) or (name and p.boss==name) then
                list=list or {}
                list[#list+1]=t.link or t.name
                break
            end
        end
    end
    return list
end
local function owned(id)
    local count=C_Item.GetItemCount or GetItemCount
    if not count then return false end
    local n=count(id,true)
    return public(n) and type(n)=="number" and n>0
end

-- ---------------------------------------------------------------- loot lists
local function questOpen(q,faction,class,race,level)
    if q.unavailable or q.profession or type(q.rewardItems)~="table" then return false end
    if q.faction and q.faction~="Both" and q.faction~=faction then return false end
    if (tonumber(q.requires) or 0)>level then return false end
    if q.classOnly then
        local found=q.classOnly==class
        if type(q.classOnly)=="table" then
            for _,c in pairs(q.classOnly) do if c==class then found=true end end
        end
        if not found then return false end
    end
    if type(q.unavailableRaces)=="table" and q.unavailableRaces[race] then return false end
    local done=C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if done and tonumber(q.id) then
        local ok,v=pcall(done,q.id)
        if ok and public(v) and v then return false end
    end
    return true
end
-- Tier 0.5: the quest chain takes the dungeon set piece and gives a better one.
-- Steps, pieces and rewards are read live from the Dungeon Journal.
local function collectTrades(j,faction,class)
    trades={}
    local page=j.TIER05_PAGE and j.DB[j.TIER05_PAGE]
    local chains,details,rewards,boxes=j.QUEST_PREREQ_CHAINS,j.QUEST_PREREQ_DETAILS,j.PREREQ_REWARD_ITEMS_FALLBACK,j.BOX_CONTENTS
    if type(page)~="table" or type(page.quests)~="table" or type(chains)~="table" or type(details)~="table" then return end
    local last
    for _,q in ipairs(page.quests) do if q.classOnly==class and q.faction==faction then last=q end end
    if not last then return end
    local function done(id)
        local ok,v=pcall(j.QuestTurnedIn or function() end,id)
        return ok and public(v) and v==true
    end
    local function place(id)
        local _,_,_,where=C_Item.GetItemInfoInstant(id)
        return where=="INVTYPE_ROBE" and "INVTYPE_CHEST" or where
    end
    local first
    local function step(id,name,takes,gives,turnin)
        if type(takes)~="table" or type(gives)~="table" then return end
        local new={}
        for _,r in ipairs(gives) do
            local box=type(boxes)=="table" and boxes[r[1]]
            for _,item in ipairs(type(box)=="table" and box or {r[1]}) do new[#new+1]=item end
        end
        local finished=done(id)
        for _,t in ipairs(takes) do
            if type(t)=="table" and tonumber(t[1]) and place(t[1]) then
                local got,mine={},false
                for _,item in ipairs(new) do
                    if place(item)==place(t[1]) then
                        got[#got+1]=item
                        if owned(item) then mine=true end
                    end
                end
                if finished or mine then trades.started=true
                elseif #got>0 then trades[t[1]]={items=got,quest=name,turnin=turnin} end
            end
        end
    end
    for _,s in ipairs(type(chains[last.id])=="table" and chains[last.id] or {}) do
        if type(s)=="table" and s.id then
            first=first or s.id
            local d,r=details[s.id],type(rewards)=="table" and rewards[s.id]
            if type(d)=="table" and type(r)=="table" then step(s.id,s.name,d.requiredItems,r.items,d.turnin) end
        end
    end
    step(last.id,last.name,last.requiredItems,last.rewardItems,last.turnin)
    if first and done(first) then trades.started=true end
end
local function bossKind(b)
    if b.lootChest then return "chest" end
    if b.trash then return "trash" end
    if b.rareLabel or b.summonItem then return "event" end
    if b.rare then return "rare" end
    return b.optional and "optional" or "boss"
end
local kindOrder={quest=1,boss=2,chest=3,optional=4,rare=5,event=6,trash=7}
local function collect()
    pages,byName={},{}
    local j=journal()
    if not j then return end
    local faction,_,class=UnitFactionGroup("player"),UnitClass("player")
    local _,race=UnitRace("player")
    local level=UnitLevel("player")
    -- A change in the journal's quest data must not cost the loot lists.
    if not pcall(collectTrades,j,faction,class) then trades={} end
    for name,data in pairs(j.DB) do
        if type(name)=="string" and type(data)=="table" and not data.raidPage and not data.recipeSearch
            and type(data.bosses)=="table" and type(data.level)=="string" then
            local page={name=name,level=data.level,icon=data.icon,items={},list={}}
            local low,high=data.level:match("(%d+)%D+(%d+)")
            low=tonumber(low or data.level:match("%d+")) or 0
            page.distance=math.max(0,low-level,level-(tonumber(high) or low))
            page.low=low
            local times,index,any={},{},false
            for _,b in ipairs(data.bosses) do
                for _,l in ipairs(type(b.loot)=="table" and b.loot or {}) do
                    if tonumber(l[1]) then times[l[1]]=(times[l[1]] or 0)+1; any=true end
                end
            end
            local function add(id,place)
                local item=index[id]
                if not item then
                    item={id=id,places={}}
                    index[id]=item
                    page.items[#page.items+1]=item
                end
                item.places[#item.places+1]=place
            end
            for _,b in ipairs(data.bosses) do
                local loot=type(b.loot)=="table" and b.loot or {}
                local kind=bossKind(b)
                -- An item several bosses share is rarer on each of them.
                local weight=0
                for _,l in ipairs(loot) do if times[l[1]] then weight=weight+1/times[l[1]] end end
                if not b.factionOnly or b.factionOnly==faction then
                    for _,l in ipairs(loot) do
                        if times[l[1]] then
                            add(l[1],{boss=b.name or "Unknown",npc=b.npcID,kind=kind,count=#loot,why=type(b.rareLabel)=="string" and b.rareLabel or nil,
                                odds=l.dropNote and .01 or kind=="trash" and .005 or 1/times[l[1]]/weight})
                        end
                    end
                end
            end
            for _,q in ipairs(any and type(data.quests)=="table" and data.quests or {}) do
                if questOpen(q,faction,class,race,level) then
                    for _,r in ipairs(q.rewardItems) do
                        if type(r)=="table" and (tonumber(r[1]) or 0)>0 then
                            add(r[1],{boss=q.name or "Quest",quest=q.id,pickup=q.pickup,kind="quest",odds=1})
                        end
                    end
                end
            end
            if any then pages[#pages+1]=page; byName[name]=page end
        end
    end
    table.sort(pages,function(a,b)
        if a.distance~=b.distance then return a.distance<b.distance end
        return a.name<b.name
    end)
end

-- ------------------------------------------------------------------- scoring
-- Everything that moves a score. Cheap enough to check once per second.
local function gearKey()
    local parts={U.guide() and G.preRaidList() and 1 or 0,G.title() or "",G.activePreset() or "",UnitLevel("player"),G.holyLightInterval() or 0}
    for slot=1,18 do
        local link=G.worn(slot)
        parts[#parts+1]=public(link) and link or ""
    end
    for _,choice in ipairs(G.statChoices()) do parts[#parts+1]=G.weight(choice[1]) end
    return table.concat(parts,"|")
end
local function wanted(id)
    local _,_,_,location,_,classID,subID=C_Item.GetItemInfoInstant(id)
    if not location or location=="" or not G.comparisonSlots(location) then return false end
    local _,class=UnitClass("player")
    return not (classID==4 and subID and subID>=1 and subID<=4 and subID>(U.heaviest[class] or 4))
end
-- nil: not loaded yet. false: not for this character.
local function fact(id)
    local known=facts[id]
    if known~=nil then return known end
    if not wanted(id) then facts[id]=false; return false end
    local name,link,quality,itemLevel,required,_,_,_,slot,icon=C_Item.GetItemInfo(id)
    if not name or not link then return end
    if (required or 0)>UnitLevel("player") or not C_Item.IsEquippableItem(link) then facts[id]=false; return false end
    local raw,red=G.captureEquipment(link)
    if not raw then return end
    -- Red text: another class, a missing skill or a reputation.
    local _,_,_,_,_,classID,subID=C_Item.GetItemInfoInstant(id)
    local light=classID==4 and subID and subID>=1 and subID<=4 and slot~="INVTYPE_CLOAK" and subID<(U.heaviest[select(2,UnitClass("player"))] or 4)
    known=not red and {id=id,light=light,name=name,link=link,quality=quality,level=itemLevel,required=required,slot=slot,icon=icon,raw=raw} or false
    facts[id]=known
    return known
end
-- Trinkets and relics are mostly effects that a score cannot see. A worn one can
-- score 0, and then any healer trinket with some mana looks like an upgrade.
-- Those go by their place on the pre-raid list. Off the list they are no upgrade.
local function byList(entry,rank,record,worn,slots)
    if not entry or not entry.partial or record.slot~="INVTYPE_TRINKET" and record.slot~="INVTYPE_RELIC" then return entry end
    if not rank then
        entry.unsure,entry.baseline,entry.percent,entry.gain=true,0,nil,0
        return entry
    end
    local worst,where=0,slots[1]
    for _,slot in ipairs(slots) do
        local link=worn.gear[slot]
        local place=link and (G.preRaidRank(link) or 99) or 100
        if place>worst then worst,where=place,slot end
    end
    entry.unsure,entry.slot,entry.baseline,entry.percent=true,where,0,nil
    entry.gain=rank<worst and .001 or 0
    return entry
end
local function evaluate(record,worn)
    local slots=G.comparisonSlots(record.slot)
    if not slots then return false end
    -- Everything the character can wear gets a score. The filters pick from that.
    local rank,spec
    if U.guide() then rank,spec=G.preRaidRank(record.link) end
    local entry,missing,which=G.shoppingGain(record.link,rank or 0,G.localEquipment(record,worn),record.slot,worn,slots)
    if missing then return nil,which end
    entry=byList(entry,rank,record,worn,slots)
    if not entry then return false end
    entry.record,entry.link=record,record.link
    entry.guideRank,entry.guideSpec=rank,spec
    return entry
end
local function allowed(place)
    local k=place.kind
    if k=="quest" or k=="rare" or k=="trash" or k=="event" then return enabled(k) end
    return true
end
-- The score of an item. A piece the quest chain trades in counts as what it becomes.
local function result(id)
    local e,trade=scored[id],trades[id]
    if e==nil or not trade or not facts[id] or not enabled("tier") then return e end
    local best
    for _,item in ipairs(trade.items) do
        local c=scored[item]
        if c and (not best or c.gain>best.gain) then best=c end
    end
    if not best or e and e.gain>=best.gain then return e end
    return setmetatable({record=facts[id],link=facts[id].link,becomes=best.link,becomesName=best.record.name,trade=trade},{__index=best})
end
-- One row per item and dungeon, made after each scoring step. The filters only
-- pick from these rows, so changing a filter never scores anything again.
local function publish()
    all={}
    local have={}
    for _,page in ipairs(pages) do
        for _,item in ipairs(page.items) do
            local e=result(item.id)
            if e then
                if have[item.id]==nil then have[item.id]=owned(item.id) end
                local row={entry=e,id=item.id,page=page,places=item.places,slot=groupName(e.slot),mine=have[item.id]}
                local miss,okMiss=1,1
                for _,p in ipairs(item.places) do
                    miss=miss*(1-math.min(1,p.odds))
                    if not row.anyTop or kindOrder[p.kind]<kindOrder[row.anyTop.kind] then row.anyTop=p end
                    if allowed(p) then
                        okMiss=okMiss*(1-math.min(1,p.odds))
                        if not row.okTop or kindOrder[p.kind]<kindOrder[row.okTop.kind] then row.okTop=p end
                    end
                end
                row.anyOdds,row.okOdds=1-miss,1-okMiss
                all[#all+1]=row
            end
        end
    end
end

-- ------------------------------------------------------------------- filters
local ALL="*"
local loots={{"up","Upgrades"},{"bis","Pre-raid list"},{"all","All drops"}}
local itemSorts={{"gain","Biggest upgrade"},{"odds","Best odds"},{"value","Best per run"},{"rank","Pre-raid rank"}}
local pageSorts={{"slots","Most slots"},{"best","Biggest upgrade"},{"value","Best per run"}}
local function pick(list,value)
    for _,c in ipairs(list) do if c[1]==value then return c[1],c[2] end end
    return list[1][1],list[1][2]
end
local function loot() return pick(loots,options().loot) end
local function bySlot() return options().view~="dungeons" end
-- The pre-raid list opens in list order. Each kind of list keeps its own order.
local function itemSort()
    local o=options()
    if loot()=="bis" then return pick(itemSorts,o.bisSort or "rank") end
    return pick(itemSorts,o.itemSort)
end
local function pageSort() return pick(pageSorts,options().sort) end
local function better(a,b)
    if a.mine~=b.mine then return b.mine==true end
    if a.entry.gain~=b.entry.gain then return a.entry.gain>b.entry.gain end
    if a.entry.unsure and b.entry.unsure then
        local x,y=a.entry.guideRank or 99,b.entry.guideRank or 99
        if x~=y then return x<y end
    end
    if a.odds~=b.odds then return a.odds>b.odds end
    if a.id~=b.id then return a.id<b.id end
    return a.page.name<b.page.name
end
local function byRank(a,b)
    if a.group~=b.group then return a.group<b.group end
    local x,y=a.entry.guideRank or 99,b.entry.guideRank or 99
    if x~=y then return x<y end
    return better(a,b)
end
local function inOrder(list)
    local mode=itemSort()
    if mode=="rank" then table.sort(list,byRank)
    elseif mode=="gain" then table.sort(list,better)
    else
        table.sort(list,function(a,b)
            local x,y=a.odds,b.odds
            if mode=="value" then x,y=x*a.entry.gain,y*b.entry.gain end
            if x~=y then return x>y end
            return better(a,b)
        end)
    end
    return list
end
local function nearLevel(page) return page.distance==0 end
-- Decides whether a row is shown, and with which source and odds.
local function admit(row,mode,minGain,text)
    local e=row.entry
    local up=e.gain>0
    if mode=="bis" then
        if row.mine or not (e.guideRank or e.becomes) then return false end
        -- What scores lower than the worn item is no find. Only the first pick
        -- of a list stays in view, the rest is shown on request.
        if not (up or e.becomes or e.guideRank==1 or enabled("lower")) then return false end
        row.top,row.odds,row.all=row.anyTop,row.anyOdds,true
    else
        if not row.okTop then return false end
        if mode=="up" and (row.mine or not up or e.percent and e.percent+1e-8<minGain) then return false end
        if mode=="all" and e.record.light and not enabled("light") then return false end
        row.top,row.odds,row.all=row.okTop,row.okOdds,nil
    end
    row.group=not up and ((e.becomes or e.guideRank==1) and 3 or 4) or row.top.kind=="event" and 2 or 1
    if text=="" then return true end
    if e.record.name:lower():find(text,1,true) or row.page.name:lower():find(text,1,true) then return true end
    for _,p in ipairs(row.places) do if (row.all or allowed(p)) and p.boss:lower():find(text,1,true) then return true end end
    return false
end
local function arrange()
    local o=options()
    local mode,slots=loot(),bySlot()
    local text=((search and search:GetText()) or ""):lower():gsub("^%s+",""):gsub("%s+$","")
    local lists,every,counts={},{},{}
    local onlyPage,onlySlot=o.onlyPage,o.onlySlot
    if onlyPage and onlyPage~="near" and not byName[onlyPage] then onlyPage=nil end
    for _,row in ipairs(all) do
        if admit(row,mode,o.min,text) then
            local a,b=row.slot,row.page.name
            local other=slots and b or a
            counts[other]=(counts[other] or 0)+1
            local open
            if slots then open=not onlyPage or onlyPage==b or onlyPage=="near" and nearLevel(row.page)
            else open=not onlySlot or onlySlot==a end
            if open then
                local name=slots and a or b
                lists[name]=lists[name] or {}
                lists[name][#lists[name]+1]=row
                every[#every+1]=row
            end
        end
    end
    menuCounts=counts
    -- What the tiles say about their list.
    local function tile(name,list,extra)
        local t=extra or {}
        t.key,t.list,t.names,t.best,t.value,t.finds,t.summoned,t.champions=name,inOrder(list),{},0,0,0,0,0
        local seen={}
        for _,row in ipairs(list) do
            local e=row.entry
            if e.gain>0 and not row.mine then
                t.best=math.max(t.best,e.gain)
                t.value=t.value+e.gain*row.odds
                if row.top.kind=="event" then t.summoned=t.summoned+1
                else
                    t.finds=t.finds+1
                    if e.guideRank==1 then t.champions=t.champions+1 end
                end
                if not seen[row.slot] or seen[row.slot]<e.gain then
                    if not seen[row.slot] then t.names[#t.names+1]=row.slot end
                    seen[row.slot]=e.gain
                end
            end
        end
        table.sort(t.names,function(a,b) if seen[a]~=seen[b] then return seen[a]>seen[b] end return a<b end)
        return t
    end
    left={}
    if slots then
        for _,slot in ipairs(U.slotOrder) do
            local name=groupName(slot)
            left[#left+1]=tile(name,lists[name] or {},{slot=slot})
        end
        left[#left+1]=tile(ALL,every)
    else
        for _,page in ipairs(pages) do
            if lists[page.name] then left[#left+1]=tile(page.name,lists[page.name],{page=page}) end
        end
        local order=pageSort()
        table.sort(left,function(a,b)
            local x,y=order=="slots" and #a.names or a[order],order=="slots" and #b.names or b[order]
            if x~=y then return x>y end
            if a.value~=b.value then return a.value>b.value end
            return a.key<b.key
        end)
        if #left>0 then table.insert(left,1,tile(ALL,every)) end
    end
    chosen=nil
    local wantedKey=slots and o.slotKey or not slots and o.pageKey or ALL
    for _,t in ipairs(left) do if t.key==wantedKey then chosen=t end end
    if not chosen then
        for _,t in ipairs(left) do if t.key==ALL then chosen=t end end
    end
    if showTargets then right=targetRows() else right=chosen and chosen.list or {} end
end

-- ------------------------------------------------------------------- display
local kindText={quest="Quest reward",chest="Chest",optional="Optional boss",rare="Rare spawn",event="Summoned boss",trash="Trash drop"}
local function oddsText(row)
    if row.mine then return "You have it" end
    if row.top.kind=="event" then return "|cffff9a3cSummoned boss|r" end
    if row.all and row.entry.gain<=0 then
        return row.entry.unsure and "Lower on list" or row.entry.guideRank==1 and "BiS, but lower" or "Worn is better"
    end
    if row.top.kind~="boss" then return kindText[row.top.kind] end
    local bosses=0
    for _,p in ipairs(row.places) do if p.kind=="boss" then bosses=bosses+1 end end
    if bosses>1 then return bosses.." bosses" end
    return row.top.count and "1 of "..row.top.count.." drops" or ""
end
-- Points compare across slots, percent only within one.
local function gainText(e,short)
    if e.unsure then return e.gain>0 and "by list" or "not scored" end
    local points=("%+.0f"):format(e.gain)
    if points=="-0" then points="+0" end
    if short then return points..(e.partial and "*" or "") end
    return points..(e.percent and e.baseline>=1 and (" (%.0f%%)"):format(e.percent) or "")..(e.partial and "*" or "")
end
local function sourceText(row,withPage)
    local others=0
    for _,p in ipairs(row.places) do if p~=row.top and (row.all or allowed(p)) and p.boss~=row.top.boss then others=others+1 end end
    local text=row.top.boss..(others>0 and " +"..others or "")
    return withPage and row.page.name.." - "..text or text
end
function targetRows()
    local list={}
    for id,t in pairs(targets()) do
        local row
        for _,r in ipairs(all) do if r.id==id and (not row or r.anyOdds>row.anyOdds) then row=r end end
        if row then
            row=setmetatable({top=row.anyTop,odds=row.anyOdds,all=true},{__index=row})
        else
            local p=t.places and t.places[1] or {}
            local record=facts[id] or nil
            row={id=id,odds=0,page={name=p.page or "?"},places=t.places or {},saved=t,
                top={boss=p.boss or "?",kind=p.kind or "boss"},
                entry={gain=0,baseline=0,none=true,slot=0,link=t.link,record=record or {id=id,name=t.name,icon=t.icon}}}
        end
        list[#list+1]=row
    end
    table.sort(list,better)
    return list
end
local function slotNames(list)
    local out={}
    for i,name in ipairs(list) do out[i]=U.slotLabel(name) end
    return table.concat(out,", ")
end
local function plural(n,one,many) return n.." "..(n==1 and one or many or one.."s") end
local function place(f,x,y,width)
    f:ClearAllPoints(); f:SetPoint("TOPLEFT",x,y); f:SetWidth(width)
end
-- Without the brackets of the link, to save room.
local function itemName(e) return (U.itemLabel(e):gsub("|h%[(.-)%]|h","|h%1|h")) end
local function drawTile(tile,t,slots,mode)
    tile.data=t
    tile:SetShown(t~=nil)
    if not t then return end
    local top,every=t.list[1],t.key==ALL
    local wide=not slots or every
    tile.highlight:SetShown(not showTargets and t==chosen)
    tile:SetAlpha(top and 1 or .65)
    place(tile.caption,44,-1,wide and 139 or 72)
    place(tile.gain,wide and 137 or 115,wide and -14 or -1,wide and 46 or 68)
    place(tile.item,44,-14,wide and 92 or 139)
    local mine,marked=targets(),false
    for _,row in ipairs(t.list) do if mine[row.id] then marked=true; break end end
    tile.star:SetShown(marked)
    tile.gain:SetText(t.best>=.5 and ("%+.0f"):format(t.best) or "")
    if wide then
        tile.icon:SetTexture(every and "Interface\\Icons\\INV_Misc_Bag_10" or t.page.icon or "Interface\\Icons\\INV_Misc_Book_09")
        tile.icon:SetDesaturated(false)
        tile.caption:SetText(every and (slots and "All slots" or "All dungeons") or t.page.name)
        if mode=="bis" then
            tile.item:SetText(t.finds>0 and "|cffffd050"..plural(t.finds,"upgrade").."|r" or "No upgrade")
            tile.source:SetText((t.champions>0 and t.champions.." BiS  " or "")..(t.summoned>0 and "|cffff9a3c+"..t.summoned.." summoned|r" or "")
                ..(t.finds==0 and t.summoned==0 and plural(#t.list,"item").." lower" or ""))
        else
            tile.item:SetText("|cffffd050"..plural(#t.names,"slot").."|r, "..plural(#t.list,"item"))
            tile.source:SetText(every and "" or #t.names>0 and slotNames(t.names) or "Nothing better")
        end
        return
    end
    tile.icon:SetTexture(top and top.entry.record.icon or GetInventoryItemTexture("player",t.slot) or tile.emptyIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
    tile.icon:SetDesaturated(not top)
    tile.caption:SetText(U.slotLabel(t.key))
    tile.gain:SetText(top and gainText(top.entry,true) or "")
    if top and top.entry.gain>0 then tile.gain:SetTextColor(.52,1,.62) else tile.gain:SetTextColor(.62,.66,.72) end
    tile.item:SetText(top and itemName(top.entry) or working and "Checking..." or mode=="all" and "No drops" or "No upgrade")
    tile.source:SetText(top and top.page.name..(#t.list>1 and "  |cff8b96a5+"..(#t.list-1).."|r" or "") or "")
end
local function filterText()
    local o=options()
    if bySlot() then
        if o.onlyPage=="near" then return "For my level" end
        return o.onlyPage and byName[o.onlyPage] and o.onlyPage or "All dungeons"
    end
    return o.onlySlot and U.slotLabel(o.onlySlot) or "All slots"
end
local function render()
    if not window then return end
    local slots,mode=bySlot(),loot()
    profile:SetText(select(2,G.activePreset()) or G.title() or "Profile")
    window.TitleText:SetText("Forever QOL - Dungeon upgrades"..U.versus())
    viewButton:SetText(slots and "View: slots" or "View: dungeons")
    whereButton:SetText(filterText())
    lootButton:SetText((select(2,loot())))
    sortButton:SetText("Sort: "..select(2,itemSort()))
    leftTitle:SetText(slots and "Best drop per slot" or "Dungeons")
    local count=0
    for _ in pairs(targets()) do count=count+1 end
    targetButton:SetText(showTargets and "Back" or "Targets ("..count..")")
    leftFirst=math.max(1,math.min(leftFirst,math.ceil((#left-#tiles)/2)*2+1))
    for i,tile in ipairs(tiles) do drawTile(tile,left[leftFirst+i-1],slots,mode) end
    first=math.max(1,math.min(first,#right-#rows+1))
    local last=math.min(#right,first+#rows-1)
    local title=showTargets and "My targets" or not chosen and "Items"
        or chosen.key==ALL and (slots and "All slots" or "All dungeons") or slots and U.slotLabel(chosen.key) or chosen.key
    heading:SetText(title..(#right>0 and ("  |cff8b96a5%d-%d of %d|r"):format(first,last,#right) or ""))
    previous:SetShown(#right>#rows); nextButton:SetShown(#right>#rows)
    previous:SetEnabled(first>1); nextButton:SetEnabled(last<#right)
    local mine=targets()
    local withPage=showTargets or slots or chosen and chosen.key==ALL
    for i,row in ipairs(rows) do
        local r=right[first+i-1]
        local hovered=row.data~=r and GameTooltip:IsOwned(row)
        row.data=r
        row:SetShown(r~=nil)
        if r then
            local e=r.entry
            row.selection:SetShown(mine[r.id]~=nil)
            row.star:SetDesaturated(not mine[r.id]); row.star:SetAlpha(mine[r.id] and 1 or .28)
            row.icon:SetTexture(e.record.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.item:SetText(e.link and itemName(e) or e.record.name or "?")
            row.gain:SetText(e.none and "" or gainText(e))
            if e.gain>0 then row.gain:SetTextColor(.52,1,.52) else row.gain:SetTextColor(.62,.66,.72) end
            row.source:SetText(sourceText(r,withPage))
            row.tag:SetText(e.none and "Not in the lists" or oddsText(r))
            row.summon:SetShown(r.top.kind=="event")
            row.icon:SetDesaturated(not e.none and (e.gain<=0 or r.mine==true))
            row.stats:SetText(e.becomes and "Trades in for "..e.becomesName or e.record.raw and U.statLine(e) or "")
            if hovered then GameTooltip:Hide() end
        end
    end
    local message
    local text=search:GetText() or ""
    if not journal() then
        message="The loot lists come from the Dungeon Journal addon by Exehn.\n\nInstall or enable \"Dungeon Journal\", then type /reload."
    elseif not G.shoppingFilters() then message="Waiting for your talents to load."
    elseif #right==0 then
        local narrowed=slots and options().onlyPage or not slots and options().onlySlot
        message=showTargets and "No targets yet.\n\nClick an item to target it. You get an alert when it drops, and a star on its boss in the dungeon boss screen."
            or working and "Reading item stats..."
            or text~="" and "Nothing matches \""..text.."\"."
            or mode=="bis" and not (U.guide() and G.preRaidList()) and "The pre-raid lists come from the OneForAll addon.\n\nInstall or enable it, and keep \"Show pre-raid BiS ranks\" on in the FQ Upgrades settings."
            or (mode=="bis" and "Nothing on the pre-raid list beats your gear here." or mode=="all" and "No drops for you here." or "Nothing here beats your gear.")
                ..(narrowed and "\n\nOnly \""..filterText().."\" is searched. Pick \""..(slots and "All dungeons" or "All slots").."\" above to see more."
                or mode~="all" and "\n\nChange \""..select(2,loot()).."\" to \"All drops\" above to see everything that drops." or "")
    end
    empty:SetText(message or "")
    if slots then
        local n=0
        for _,t in ipairs(left) do if t.key~=ALL and #t.list>0 then n=n+1 end end
        summary:SetText(n.." / "..(#left-1).." slots")
    else
        summary:SetText(#left>#tiles and ("%d-%d of %d"):format(leftFirst,math.min(#left,leftFirst+#tiles-1),#left) or "")
    end
    if not journal() then status:SetText("Dungeon Journal is not loaded.")
    elseif working then
        status:SetText(InCombatLockdown() and "Paused in combat." or ("Checking items: %d of %d"):format(progress.done,progress.total))
    else
        local n=0
        for _ in pairs(unread) do n=n+1 end
        status:SetText("Loot: Dungeon Journal by Exehn"..(mode=="bis" and ". Lists: OneForAll" or "")..(n>0 and "  ("..plural(n,"item").." not read)" or ""))
    end
end
local function redraw() arrange(); render() end

-- -------------------------------------------------------------------- worker
local clock=debugprofilestop
local function work()
    unread={}
    local order,seen={},{}
    for _,page in ipairs(pages) do
        for _,item in ipairs(page.items) do
            if not seen[item.id] then seen[item.id]=true; order[#order+1]=item.id end
        end
    end
    for _,trade in pairs(trades) do
        for _,id in ipairs(type(trade)=="table" and enabled("tier") and trade.items or {}) do
            if not seen[id] then seen[id]=true; order[#order+1]=id end
        end
    end
    progress.total=#order
    local gear={}
    for slot=1,18 do gear[slot]=G.worn(slot) or "" end
    local worn=G.shoppingContext(gear)
    local waiting,sent=order,0
    for attempt=1,24 do
        local later,before={},progress.done
        for _,id in ipairs(waiting) do
            local record=fact(id)
            local entry=false
            if record then entry=evaluate(record,worn) end
            if record==nil or entry==nil then
                later[#later+1]=id
                if record==nil and (attempt==1 or attempt%6==0) and C_Item.RequestLoadItemDataByID then
                    C_Item.RequestLoadItemDataByID(id)
                    sent=sent+1
                    if sent%20==0 then coroutine.yield() end
                end
            else
                scored[id]=entry
                progress.done=progress.done+1
            end
            if clock()>=progress.stop then coroutine.yield() end
        end
        waiting=later
        if #waiting==0 then break end
        -- The worn gear can still be loading right after login.
        worn=G.shoppingContext(gear)
        local resume=GetTime()+(progress.done>before and .25 or .6)
        while GetTime()<resume do coroutine.yield() end
    end
    for _,id in ipairs(waiting) do unread[id]=true end
end
local function start()
    if not journal() or not G.shoppingFilters() then working=false; return end
    if #pages==0 then collect() end
    key=gearKey()
    scored={}
    progress={done=0,total=0,stop=0}
    worker=coroutine.create(work)
    working=true
end
local function tick()
    local now=GetTime()
    if now>=nextKey then
        nextKey=now+1
        if journal() and G.shoppingFilters() and not InCombatLockdown() and key~=gearKey() then start(); nextPublish=now+.2 end
    end
    if not working then return end
    if not InCombatLockdown() then
        progress.stop=clock()+4
        local ok,err=coroutine.resume(worker)
        if not ok then
            working=false
            redraw()
            status:SetText("The check stopped. See the Lua error report.")
            geterrorhandler()(err)
            return
        end
        if coroutine.status(worker)=="dead" then
            working=false
            publish(); redraw()
            return
        end
    end
    if now>=nextPublish then nextPublish=now+.5; publish(); redraw() end
end

-- ------------------------------------------------------------------- targets
local function toggleTarget(row)
    local mine=targets()
    if mine[row.id] then mine[row.id]=nil
    else
        local places={}
        for i,p in ipairs(row.places) do
            if i>12 then break end
            places[i]={page=row.page.name,boss=p.boss,npc=p.npc,kind=p.kind}
        end
        local r=row.entry.record
        mine[row.id]={name=r.name,link=row.entry.link,icon=r.icon,places=places}
    end
    if window then redraw() end
    if ns.DungeonPanel then pcall(ns.DungeonPanel.refresh) end
end
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForever QOL|r: "..text) end
-- Our own big line. A message put into Blizzard's raid warning frame makes the
-- next boss emote there fail, because the game no longer trusts that frame.
local banner
local function shout(text)
    if not banner then
        banner=CreateFrame("Frame",nil,UIParent)
        banner:SetSize(700,40); banner:SetPoint("TOP",0,-200)
        banner:SetFrameStrata("HIGH"); banner:EnableMouse(false)
        banner.text=banner:CreateFontString(nil,"OVERLAY","GameFontNormalHuge")
        banner.text:SetPoint("CENTER"); banner.text:SetWidth(700)
        banner:SetScript("OnUpdate",function(self)
            local left=self.till-GetTime()
            if left<=0 then self:Hide() else self:SetAlpha(math.min(1,left)) end
        end)
    end
    banner.text:SetText(text); banner.text:SetTextColor(1,.28,0)
    banner.till=GetTime()+5
    banner:SetAlpha(1); banner:Show()
end
local function alert(link)
    say(link.." is on your target list!")
    pcall(shout,"Target dropped: "..link)
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound,SOUNDKIT.RAID_WARNING) end
end
local events=CreateFrame("Frame")
events:SetScript("OnEvent",function(_,event,arg)
    if not ForeverQOLDB then return end
    if event=="START_LOOT_ROLL" then
        if not enabled("alert") or not GetLootRollItemLink then return end
        local ok,link=pcall(GetLootRollItemLink,arg)
        if not ok or not public(link) or type(link)~="string" then return end
        local id=tonumber(link:match("item:(%d+)"))
        if id and targets()[id] then alert(link) end
    elseif event=="BAG_UPDATE_DELAYED" then
        local mine=targets()
        if not next(mine) then return end
        for id,t in pairs(mine) do
            if owned(id) then
                mine[id]=nil
                say((t.link or t.name).." is yours now. Removed from your targets.")
            end
        end
        if window and window:IsVisible() and not working then publish(); redraw() end
    elseif event=="QUEST_TURNED_IN" or event=="PLAYER_LEVEL_UP" then
        pages,byName={},{}
        if event=="PLAYER_LEVEL_UP" then facts={} end
        key=nil
    end
end)
for _,event in ipairs({"START_LOOT_ROLL","BAG_UPDATE_DELAYED","QUEST_TURNED_IN","PLAYER_LEVEL_UP"}) do pcall(events.RegisterEvent,events,event) end

-- -------------------------------------------------------------------- window
-- OneForAll shows measured drop chances on its dungeon pages. Its public API can open them.
local function chances()
    local api=OneForAll_API
    return type(api)=="table" and type(api.OpenDungeon)=="function" and api.OpenDungeon or nil
end
local function openChances(page)
    local open=chances()
    if not open then return end
    for _,name in ipairs({page,(page:gsub(":.*",""))}) do
        local ok,found=pcall(open,name)
        if ok and found then window:Hide(); return end
    end
    say("OneForAll has no page for "..page..".")
end
local function itemTooltip(self,r)
    r=r or self.data
    if not r then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(r.entry.link or "item:"..r.id)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(r.page.name,1,.82,.25)
    local shown=0
    for _,p in ipairs(r.places) do
        if r.all or allowed(p) then
            shown=shown+1
            if shown<=8 then
                GameTooltip:AddLine((p.kind=="quest" and "Quest: " or "")..p.boss
                    ..(kindText[p.kind] and p.kind~="quest" and " ("..kindText[p.kind]:lower()..")" or ""),1,1,1)
                if p.kind=="event" then
                    GameTooltip:AddLine((p.why and p.why..". " or "").."Only there when someone summons it, so not a boss to farm.",1,.6,.24,true)
                end
                if p.pickup then GameTooltip:AddLine("Starts at "..p.pickup,.7,.76,.85,true) end
            end
        end
    end
    if shown>8 then GameTooltip:AddLine("and "..(shown-8).." more",.7,.76,.85) end
    local e=r.entry
    if e.guideRank then GameTooltip:AddLine(e.guideSpec.." pre-raid "..(e.guideRank==1 and "BiS" or "#"..e.guideRank).." (OneForAll list)",1,.82,.31) end
    if e.becomes then
        GameTooltip:AddLine("Trades in for "..e.becomes,1,.82,.31)
        GameTooltip:AddLine("Quest: "..tostring(e.trade.quest or "?")..(e.trade.turnin and ", at "..e.trade.turnin or ""),.7,.76,.85,true)
        GameTooltip:AddLine("Rank and score are for the piece you get.",.7,.76,.85,true)
    end
    if not e.none and not r.mine then
        GameTooltip:AddLine("Replaces "..(G.worn(e.slot) or "an empty slot")..(G.comparison() and "  ("..G.comparison()..")" or ""),.7,.76,.85)
        if e.unsure then GameTooltip:AddLine(e.guideRank and "One of the two has an effect that cannot be scored, so this goes by the OneForAll list."
            or "One of the two has an effect that cannot be scored. Read both and judge for yourself.",1,.8,.2,true)
        else GameTooltip:AddLine(("Score %.1f to %.1f (%+.1f points)"):format(e.baseline,e.baseline+e.gain,e.gain),.52,1,.62) end
        if e.setNote then GameTooltip:AddLine(e.setNote,1,1,1,true) end
        if e.partial and not e.unsure then GameTooltip:AddLine("* Some effects are not scored.",1,.8,.2) end
        if r.top.kind=="boss" and r.top.count then
            GameTooltip:AddLine("\"1 of 8 drops\" means the boss can drop 8 different items. It is not a measured chance.",.7,.76,.85,true)
        end
    end
    if chances() and not self.caption then GameTooltip:AddLine("Right-click for the drop chances in OneForAll",.4,1,.5) end
    if not self.caption then GameTooltip:AddLine(targets()[r.id] and "Click to remove it from your targets" or "Click to target it",.4,1,.5) end
    GameTooltip:Show()
end
local function tileTooltip(self)
    local t=self.data
    if not t then return end
    if t.slot and t.list[1] then
        self.row=t.list[1]
        return itemTooltip(self,t.list[1])
    end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText(t.page and t.page.name or t.slot and U.slotLabel(t.key) or t.key==ALL and "Everything in this view" or t.key)
    if t.page then GameTooltip:AddLine("Level "..t.page.level,.7,.76,.85) end
    local shown={}
    local n=0
    for _,row in ipairs(t.list) do
        if row.entry.gain>0 and not shown[row.slot] and n<12 then
            shown[row.slot]=true; n=n+1
            GameTooltip:AddDoubleLine(U.slotLabel(row.slot)..": "..U.itemLabel(row.entry),gainText(row.entry,true),1,1,1,.52,1,.62)
        end
    end
    if n==0 then GameTooltip:AddLine("Nothing here beats your gear.",.7,.76,.85,true) end
    GameTooltip:Show()
end
local function hide() GameTooltip:Hide() end
local function menu(owner,fill)
    ForeverQOLMenu(owner,function(_,root) fill(root) end)
end
local function choose(owner,choices,fn)
    menu(owner,function(root)
        for _,c in ipairs(choices) do root:CreateButton(c[2],function() fn(c[1]) end) end
    end)
end
local function refresh() publish(); redraw() end
local function build()
    window=CreateFrame("Frame","ForeverQOLDungeonUpgrades",UIParent,"BasicFrameTemplate")
    U.decorate(window)
    window:SetSize(750,450); window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG"); window:SetToplevel(true)
    window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart",window.StartMoving); window:SetScript("OnDragStop",window.StopMovingOrSizing)
    window:SetClampedToScreen(true); window.TitleText:SetText("Forever QOL - Dungeon upgrades")
    table.insert(UISpecialFrames,"ForeverQOLDungeonUpgrades")
    local function top() showTargets=false; first=1 end
    profile=button(window,"Profile",12,-39,146,function(self)
        G.profileMenu(self,function() nextKey=0; redraw() end)
    end)
    viewButton=button(window,"View",162,-39,122,function()
        options().view=bySlot() and "dungeons" or "slots"
        top(); leftFirst=1
        redraw()
    end)
    whereButton=button(window,"Where",288,-39,146,function(self)
        local o=options()
        menu(self,function(root)
            if root.SetScrollMode then root:SetScrollMode(420) end
            local function add(text,field,value)
                root:CreateButton(text,function() o[field]=value; top(); redraw() end)
            end
            local function counted(text,n) return text..(n and "  |cffffd050"..n.."|r" or "") end
            if bySlot() then
                add("All dungeons","onlyPage",nil)
                add("For my level","onlyPage","near")
                for _,page in ipairs(pages) do
                    local n=menuCounts[page.name]
                    if n then add(counted(page.name.."  |cff8b96a5"..page.level.."|r",n),"onlyPage",page.name) end
                end
            else
                add("All slots","onlySlot",nil)
                for _,slot in ipairs(U.slotOrder) do
                    local name=groupName(slot)
                    add(counted(U.slotLabel(name),menuCounts[name]),"onlySlot",name)
                end
            end
        end)
    end)
    lootButton=button(window,"Loot",438,-39,112,function(self)
        choose(self,loots,function(v) options().loot=v; top(); redraw() end)
    end)
    label(window,554,-24,84):SetText("Min upgrade %")
    minimum=CreateFrame("EditBox",nil,window,"InputBoxTemplate")
    minimum:SetPoint("TOPLEFT",561,-40); minimum:SetSize(48,22); minimum:SetAutoFocus(false)
    minimum:SetText(tostring(options().min))
    minimum:SetScript("OnTextChanged",function(self,user)
        local n=tonumber(self:GetText())
        if user and n and n>=0 and n<=1000 then options().min=n; redraw() end
    end)
    minimum:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    minimum:SetScript("OnEscapePressed",function(self) self:SetText(tostring(options().min)); self:ClearFocus() end)
    label(window,642,-24,98):SetText("Search")
    search=CreateFrame("EditBox",nil,window,"InputBoxTemplate")
    search:SetPoint("TOPLEFT",625,-40); search:SetSize(113,22); search:SetAutoFocus(false)
    search:SetScript("OnTextChanged",function(_,user) if user then top(); redraw() end end)
    search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    search:SetScript("OnEscapePressed",function(self) self:SetText(""); self:ClearFocus(); redraw() end)
    leftTitle=label(window,12,-75,134,"GameFontNormal")
    button(window,"Auction gear",150,-68,108,function() window:Hide(); ForeverQOLOpenUpgrades() end)
    summary=label(window,262,-76,123); summary:SetJustifyH("RIGHT"); summary:SetTextColor(.8,.76,.64)
    heading=label(window,397,-75,196,"GameFontNormal")
    sortButton=button(window,"Sort",596,-68,144,function(self)
        menu(self,function(root)
            for _,c in ipairs(itemSorts) do
                root:CreateButton("Items: "..c[2],function()
                    options()[loot()=="bis" and "bisSort" or "itemSort"]=c[1]; first=1
                    redraw()
                end)
            end
            if not bySlot() then
                for _,c in ipairs(pageSorts) do
                    root:CreateButton("Dungeons: "..c[2],function() options().sort=c[1]; leftFirst=1; redraw() end)
                end
            end
        end)
    end)
    local function leftWheel(_,delta) leftFirst=leftFirst-delta*2; render() end
    local leftView=CreateFrame("Frame",nil,window)
    leftView:SetPoint("TOPLEFT",12,-93); leftView:SetSize(377,334)
    leftView:EnableMouseWheel(true); leftView:SetScript("OnMouseWheel",leftWheel)
    for i=1,16 do
        local tile=CreateFrame("Button",nil,leftView)
        tile:SetPoint("TOPLEFT",((i-1)%2)*190,-math.floor((i-1)/2)*42); tile:SetSize(187,40)
        tile:EnableMouseWheel(true); tile:SetScript("OnMouseWheel",leftWheel)
        tile.highlight=U.card(tile,187,40)
        tile.icon=tile:CreateTexture(nil,"ARTWORK"); tile.icon:SetSize(34,34); tile.icon:SetPoint("LEFT",5,0)
        tile.icon:SetTexCoord(.06,.94,.06,.94)
        tile.caption=label(tile,44,-1,72,"GameFontNormalSmall")
        tile.gain=label(tile,115,-1,68); tile.gain:SetJustifyH("RIGHT"); tile.gain:SetTextColor(.52,1,.62)
        tile.item=label(tile,44,-14,139)
        tile.source=label(tile,44,-27,139,"GameFontNormalSmall"); tile.source:SetTextColor(.66,.72,.80)
        tile.star=tile:CreateTexture(nil,"OVERLAY"); tile.star:SetSize(13,13); tile.star:SetPoint("TOPLEFT",28,-24)
        tile.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"); tile.star:Hide()
        tile:SetScript("OnClick",function(self)
            local t=self.data
            if not t then return end
            local best=t.slot and t.list[1]
            if best and best.entry.link and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
                HandleModifiedItemClick(best.entry.link)
                return
            end
            options()[bySlot() and "slotKey" or "pageKey"]=t.key
            top()
            redraw()
        end)
        tile:SetScript("OnEnter",tileTooltip); tile:SetScript("OnLeave",hide)
        tiles[i]=tile
    end
    local view=CreateFrame("Frame",nil,window)
    view:SetPoint("TOPLEFT",397,-93); view:SetSize(343,307)
    local function move(n) first=first+n; render() end
    local function wheel(_,delta) move(-delta) end
    view:EnableMouseWheel(true); view:SetScript("OnMouseWheel",wheel)
    for i=1,7 do
        local row=CreateFrame("Button",nil,view)
        row:SetPoint("TOPLEFT",0,-(i-1)*44); row:SetSize(343,43)
        row:EnableMouseWheel(true); row:SetScript("OnMouseWheel",wheel)
        row.selection=U.card(row,343,43)
        row.icon=row:CreateTexture(nil,"ARTWORK"); row.icon:SetSize(34,34); row.icon:SetPoint("TOPLEFT",5,-4)
        row.icon:SetTexCoord(.06,.94,.06,.94)
        -- The quest mark: this boss has to be summoned.
        row.summon=row:CreateTexture(nil,"OVERLAY"); row.summon:SetSize(20,20); row.summon:SetPoint("TOPLEFT",22,-20)
        row.summon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon"); row.summon:Hide()
        row.item=label(row,44,-2,205,"GameFontHighlight")
        row.gain=label(row,250,-3,70); row.gain:SetJustifyH("RIGHT"); row.gain:SetTextColor(.52,1,.52)
        row.star=row:CreateTexture(nil,"OVERLAY"); row.star:SetSize(14,14); row.star:SetPoint("TOPRIGHT",-4,-3)
        row.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        row.source=label(row,44,-17,295,"GameFontNormalSmall")
        row.stats=label(row,44,-30,196)
        row.tag=label(row,242,-30,97,"GameFontNormalSmall"); row.tag:SetJustifyH("RIGHT"); row.tag:SetTextColor(.8,.76,.64)
        row:RegisterForClicks("LeftButtonUp","RightButtonUp")
        row:SetScript("OnClick",function(self,mouse)
            local r=self.data
            if not r then return end
            if mouse=="RightButton" then openChances(r.page.name); return end
            if r.entry.link and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
                HandleModifiedItemClick(r.entry.link)
                return
            end
            toggleTarget(r)
            if self.data==r then itemTooltip(self) end
        end)
        row:SetScript("OnEnter",function(self) itemTooltip(self) end); row:SetScript("OnLeave",hide)
        rows[i]=row
    end
    empty=label(view,24,-70,295); empty:SetWordWrap(true); empty:SetJustifyH("CENTER")
    previous=button(window,"Previous",397,-406,82,function() move(-#rows) end)
    nextButton=button(window,"Next",484,-406,82,function() move(#rows) end)
    button(window,"Show",569,-406,78,function(self)
        menu(self,function(root)
            for _,c in ipairs({{"quest","Quest rewards"},{"rare","Rare spawns"},{"event","Summoned bosses"},{"trash","Trash drops"},
                {"tier","Tier 0.5 trade-in pieces"},{"light","Lighter armor in All drops"},{"lower","Pre-raid items that score lower"},
                {"alert","Alert when a target drops"}}) do
                root:CreateCheckbox(c[2],function() return enabled(c[1]) end,function()
                    options()[c[1]]=not enabled(c[1])
                    if c[1]=="tier" then key=nil; nextKey=0 end
                    refresh()
                end)
            end
        end)
    end)
    targetButton=button(window,"Targets",650,-406,90,function()
        showTargets=not showTargets; first=1
        redraw()
    end)
    status=label(window,12,-433,377)
    label(window,397,-433,343):SetText("Click: target.  Shift-click: link.  Right-click: drop chances.")
    window:SetScript("OnShow",function()
        nextKey,nextPublish=0,0
        if next(unread) then key=nil end
        publish(); redraw()
    end)
    window:SetScript("OnUpdate",tick)
end
-- ------------------------------------------------------------ loot of one boss
-- Opened from the dungeon boss screen with a right-click. Same lists and scores as
-- the window above, for one boss.
local one={rows={},list={},first=1}
local SHOWN,HIGH=11,29
local function bossItems(b)
    if #pages==0 and journal() then collect() end
    local list,have={},{}
    for _,page in ipairs(pages) do
        for _,item in ipairs(page.items) do
            for _,p in ipairs(have[item.id] and {} or item.places) do
                if not p.quest and (b.npc and p.npc==b.npc or p.boss==b.name) then
                    have[item.id]=true
                    list[#list+1]={id=item.id,page=page,places=item.places,top=p,all=true,order=#list,mine=owned(item.id)}
                    break
                end
            end
        end
    end
    return list
end
-- True once there is nothing more to find out about this item.
local function bossScore(row)
    if not row.name then
        local name,link,_,_,_,kind,_,_,slot,icon=C_Item.GetItemInfo(row.id)
        if name and link then row.name,row.link,row.icon,row.gear=name,link,icon,slot and slot~="" and not slot:find("NON_EQUIP") and _G[slot]
            if row.gear=="" then row.gear=nil end
            row.slotName=row.gear or kind
        elseif not row.asked and C_Item.RequestLoadItemDataByID then row.asked=true; C_Item.RequestLoadItemDataByID(row.id) end
    end
    -- Scores need values that the game hides in combat.
    if not row.name or InCombatLockdown() then return false end
    local record=fact(row.id)
    if record==nil then return false end
    if not record then row.other=true; return true end
    if not G.shoppingFilters() then row.entry={record=record,link=record.link,gain=0,none=true}; return true end
    if not one.worn then
        local gear={}
        for slot=1,18 do gear[slot]=G.worn(slot) or "" end
        one.worn=G.shoppingContext(gear)
    end
    local entry=evaluate(record,one.worn)
    if entry==nil then return false end
    local trade,best=trades[row.id],nil
    for _,id in ipairs(type(trade)=="table" and enabled("tier") and trade.items or {}) do
        local piece=fact(id)
        if piece==nil then
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            return false
        end
        local e=piece and evaluate(piece,one.worn)
        if e==nil then return false end
        if e and (not best or e.gain>best.gain) then best=e end
    end
    if best and (not entry or best.gain>entry.gain) then
        entry=setmetatable({record=record,link=record.link,becomes=best.link,becomesName=best.record.name,trade=trade},{__index=best})
    end
    if entry then row.entry=entry else row.other=true end
    return true
end
local function bossDraw()
    local f,mine=one.window,targets()
    one.first=math.max(1,math.min(one.first,#one.list-SHOWN+1))
    for i,line in ipairs(one.rows) do
        local r=one.list[one.first+i-1]
        line.data=r
        line:SetShown(r~=nil)
        if r then
            local e=r.entry
            line.icon:SetTexture(r.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            line.icon:SetDesaturated(r.other==true)
            line.item:SetText(e and itemName(e) or r.link and r.link:gsub("|h%[(.-)%]|h","|h%1|h") or r.lost and "Unknown item" or "Loading...")
            line.item:SetAlpha(r.other and .6 or 1)
            line.slot:SetText(r.slotName or "")
            line.star:SetShown(mine[r.id]~=nil)
            local good=e and not e.none and e.gain>0 and not r.mine
            line.gain:SetText(r.mine and "You have it" or r.other and (r.gear and "Not for you" or "") or not e and ((InCombatLockdown() or r.lost) and "" or "...") or e.none and ""
                or good and gainText(e,true) or e.unsure and gainText(e,true) or "Lower")
            if good then line.gain:SetTextColor(.52,1,.52) else line.gain:SetTextColor(.62,.66,.72) end
        end
    end
    local n,act=math.min(SHOWN,math.max(1,#one.list)),one.act
    f:SetHeight(34+n*HIGH+48)
    f.empty:SetShown(#one.list==0)
    f.empty:SetText(journal() and "The Dungeon Journal lists no loot for this boss." or "The loot lists come from the addon Dungeon Journal by Exehn. Install it to see them here.")
    f.more:SetText(#one.list>SHOWN and one.first.."-"..math.min(#one.list,one.first+SHOWN-1).." of "..#one.list.."  (scroll)" or "")
    f.way:SetText(act.leads() and "Stop the arrow" or "Arrow to boss"); f.way:SetEnabled(act.can()); f.skip:SetText(act.onRoute() and "Skip on route" or "Put on route")
end
local function bossTip(self)
    local r=self.data
    if not r then return end
    if r.entry then itemTooltip(self,r)
        GameTooltip:AddLine(targets()[r.id] and "Click to remove it from your targets" or "Click to target it: you get an alert when it drops",.4,1,.5,true)
    else GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetHyperlink(r.link or "item:"..r.id) end
    GameTooltip:Show()
end
-- The same background, border and size as the boss screen it belongs to.
local function bossLook()
    local f,P=one.window,ns.DungeonPanel
    if not f then return end
    local v=P and P.shade and P.shade() or .5
    f:SetBackdropColor(.03,.03,.035,v)
    f:SetBackdropBorderColor(.62,.58,.50,v==0 and 0 or .3+.7*v)
    f:SetScale(P and P.size and P.size() or 1)
end
-- Text with a shadow, so it stays readable without a background.
local function bossText(t,size)
    t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size,"")
    t:SetShadowOffset(1,-1); t:SetShadowColor(0,0,0,1)
    t:SetWordWrap(false)
    return t
end
local function bossWindow()
    local f=CreateFrame("Frame","ForeverQOLBossLoot",UIParent,"BackdropTemplate")
    one.window=f
    f:SetSize(292,200); f:SetFrameStrata("HIGH"); f:SetToplevel(true); f:SetClampedToScreen(true); f:EnableMouse(true); f:EnableMouseWheel(true)
    f:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    f.title=bossText(label(f,11,-8,245,"GameFontNormal"),12); f.title:SetTextColor(1,.82,0)
    local x=CreateFrame("Button",nil,f,"UIPanelCloseButton"); x:SetSize(18,18); x:SetPoint("TOPRIGHT",-4,-4); x:SetScript("OnClick",function() f:Hide() end)
    local rule=f:CreateTexture(nil,"ARTWORK"); rule:SetHeight(1); rule:SetColorTexture(.62,.52,.30,.45)
    rule:SetPoint("TOPLEFT",11,-25); rule:SetPoint("TOPRIGHT",-11,-25)
    -- A left-click anywhere else closes it. The right button turns the camera.
    f:SetScript("OnShow",function(self) pcall(self.RegisterEvent,self,"GLOBAL_MOUSE_DOWN") end)
    f:SetScript("OnHide",function(self) pcall(self.UnregisterEvent,self,"GLOBAL_MOUSE_DOWN") end)
    f:SetScript("OnEvent",function(self,_,mouse)
        if mouse=="LeftButton" and not self:IsMouseOver() and not one.act.icon() then self:Hide() end
    end)
    for i=1,SHOWN do
        local line=CreateFrame("Button",nil,f)
        line:SetSize(276,HIGH-1); line:SetPoint("TOPLEFT",8,-30-(i-1)*HIGH)
        local glow=line:CreateTexture(nil,"HIGHLIGHT"); glow:SetAllPoints(); glow:SetColorTexture(1,.82,.25,.10)
        line.icon=line:CreateTexture(nil,"ARTWORK"); line.icon:SetSize(25,25); line.icon:SetPoint("LEFT",2,0); line.icon:SetTexCoord(.06,.94,.06,.94)
        line.star=line:CreateTexture(nil,"OVERLAY"); line.star:SetSize(13,13); line.star:SetPoint("TOPLEFT",20,-1)
        line.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        line.item=bossText(label(line,34,-2,172,"GameFontHighlightSmall"),11)
        line.slot=bossText(label(line,34,-15,172,"GameFontDisableSmall"),10); line.slot:SetTextColor(.75,.75,.75)
        line.gain=bossText(label(line,204,-8,70,"GameFontNormalSmall"),11); line.gain:SetJustifyH("RIGHT")
        line.caption=true
        line:SetScript("OnClick",function(self)
            local r=self.data
            if not r then return end
            if r.link and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then HandleModifiedItemClick(r.link); return end
            if not r.entry then return end
            toggleTarget(r); bossDraw(); bossTip(self)
        end)
        line:SetScript("OnEnter",bossTip); line:SetScript("OnLeave",hide)
        one.rows[i]=line
    end
    f.empty=label(f,16,-36,258); f.empty:SetWordWrap(true)
    f.more=bossText(label(f,11,0,270,"GameFontDisableSmall"),10); f.more:SetTextColor(.75,.75,.75); f.more:ClearAllPoints(); f.more:SetPoint("BOTTOMLEFT",11,33)
    f.way=button(f,"Arrow to boss",0,0,132,function() one.act.way(); bossDraw() end); f.way:ClearAllPoints(); f.way:SetPoint("BOTTOMLEFT",9,9)
    f.skip=button(f,"Skip on route",0,0,132,function() one.act.skip(); bossDraw() end); f.skip:ClearAllPoints(); f.skip:SetPoint("BOTTOMRIGHT",-9,9)
    f.way:SetHeight(20); f.skip:SetHeight(20)
    f:SetScript("OnMouseWheel",function(_,d) one.first=one.first-d; bossDraw() end)
    f:SetScript("OnUpdate",function(_,dt)
        one.wait=(one.wait or 0)-dt
        if not one.busy or one.wait>0 then return end
        one.wait=.1
        local stop,left=clock()+4,0
        for _,r in ipairs(one.list) do
            if not r.done then
                if clock()<stop then
                    r.done=bossScore(r)
                    -- An item the game never sends must not keep the others unsorted.
                    if not InCombatLockdown() then r.tries=(r.tries or 0)+1 end
                    if (r.tries or 0)>60 then r.done,r.lost=true,true end
                end
                if not r.done then left=left+1 end
            end
        end
        if left==0 then
            one.busy=false
            table.sort(one.list,function(a,b)
                local x=a.entry and (a.mine and -1 or a.entry.gain) or -1e6
                local y=b.entry and (b.mine and -1 or b.entry.gain) or -1e6
                if x~=y then return x>y end
                return a.order<b.order
            end)
        end
        bossDraw()
    end)
    f:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames,"ForeverQOLBossLoot") end
end
ns.BossLoot={
    shown=function() return one.window and one.window:IsShown() and one.window or nil end,
    hide=function() if one.window then one.window:Hide() end end,
    look=bossLook,
    toggle=function(b,anchor,onRight,act)
        if not one.window then bossWindow() end
        local f=one.window
        if f:IsShown() and one.boss==b then f:Hide(); return end
        one.boss,one.act,one.first,one.worn,one.wait=b,act,1,nil,0
        one.list=bossItems(b); one.busy=#one.list>0
        f.title:SetText(b.name)
        bossLook()
        f:ClearAllPoints()
        if onRight then f:SetPoint("TOPRIGHT",anchor,"TOPLEFT",-4,0) else f:SetPoint("TOPLEFT",anchor,"TOPRIGHT",4,0) end
        f:Show()
        bossDraw()
    end,
}
function ForeverQOLOpenDungeonUpgrades()
    if not ForeverQOLDB then return end
    if not window then
        build()
        window:Hide()
        window:Show()
        return
    end
    window:SetShown(not window:IsShown())
end
SLASH_FOREVERQOLDUNGEONUPGRADES1="/fqdungeon"
SLASH_FOREVERQOLDUNGEONUPGRADES2="/fqdung"
SlashCmdList.FOREVERQOLDUNGEONUPGRADES=ForeverQOLOpenDungeonUpgrades

local G=ForeverQOLScoring
local AH=C_AuctionHouse
local events=CreateFrame("Frame")
local window,status,profile,budget,minimum,sortButton
local tiles,groups={},{}
local selected,heading,previous,nextButton
local listView,selectedLink,summary
local incomplete,preferred={},{}
local rows,results={},{}
local D=G.catalog
local atAH,liveBrowse,lastGuide
local checkedPass,partialScan={},{}
-- What the last finished scan of each slot listed: item names, and IDs without a readable name.
local listed={}
local manualSearch,resumeSlot
local function notListed(scan,r)
    return scan and r.name and (r.required or 0)>=(scan.minLevel or 0)
        and (not scan.armor or scan.armor[r.subID or -1])
        and not scan.names[r.name] and not scan.ids[r.id]
end
local lastScan
local first=1
local orders={{"rank","Ranked"},{"percent","Gain %"},{"points","Points"},{"cheap","Price low"},{"high","Price high"},{"stock","Quantity"}}
local order=orders[1]
local names={"Head","Neck","Shoulders","Shirt","Chest","Waist","Legs","Feet","Wrists","Hands","Ring 1","Ring 2","Trinket 1","Trinket 2","Back","Main hand","Off hand","Ranged"}
local slotOrder={1,2,3,15,5,9,10,6,7,8,11,13,16,17,18}
local slotArt={[1]="Head",[2]="Neck",[3]="Shoulder",[5]="Chest",[6]="Waist",[7]="Legs",
    [8]="Feet",[9]="Wrist",[10]="Hands",[11]="Finger0",[13]="Trinket0",[15]="Back",
    [16]="MainHand",[17]="SecondaryHand",[18]="Ranged"}
local function groupName(slot)
    return (names[slot]:gsub(" [12]$",""))
end
-- Paladins, Druids and Shamans carry a relic where others carry a ranged weapon.
local relicClass={PALADIN=true,DRUID=true,SHAMAN=true}
local function usesRelic() return relicClass[select(2,UnitClass("player"))]==true end
local function slotLabel(name)
    if name=="Head" then return "Helm" end
    return name=="Ranged" and usesRelic() and "Relic" or name
end
local function gainText(entry)
    local value=entry.baseline>=1 and entry.percent and string.format("%+.1f%%",entry.percent) or string.format("%+.2f pts",entry.gain)
    return value..(entry.partial and "*" or "")
end
local function buyout(copper)
    local gold=math.floor(copper/10000)
    local silver=math.floor(copper/100)%100
    local coins={}
    if gold>0 then coins[#coins+1]=gold.."g" end
    if silver>0 then coins[#coins+1]=silver.."s" end
    if copper%100>0 or #coins==0 then coins[#coins+1]=(copper%100).."c" end
    return table.concat(coins," ")
end
local function priceLabel(entry)
    if not entry.price then return "Price unknown" end
    local seen=entry.observed or 0
    local age=math.max(0,time()-seen)
    local stamp=age>=86400 and math.floor(age/86400).."d" or age>=3600 and math.floor(age/3600).."h" or math.floor(age/60).."m"
    if entry.unconfirmed or entry.history or seen==0 or age>=(D.options.hours or 8)*3600 then
        return buyout(entry.price).." |cffffcc66Saved"..(seen>0 and " "..stamp or "").."|r"
    end
    local qty=entry.quantity and ("  x"..entry.quantity) or ""
    if age<60 and checkedPass[groupName(entry.slot)] then
        return buyout(entry.price)..qty.."  |cff82e7c0Live|r"
    end
    return buyout(entry.price)..qty.."  "..stamp.." ago"
end
local function itemAction(entry,search)
    if not entry then return end
    if IsModifiedClick("CHATLINK") then
        -- Opening the game's chat box from an addon breaks it until a reload.
        if not HandleModifiedItemClick(entry.link) then
            DEFAULT_CHAT_FRAME:AddMessage("FQOL: Open the chat box first, then Shift-click the item to link it.")
        end
        return true
    end
    if IsModifiedClick("DRESSUP") then HandleModifiedItemClick(entry.link); return true end
    if not search then return end
    local ah=AuctionHouseFrame
    local name=C_Item.GetItemInfo(entry.link)
    local tab=ah and (ah.BuyTab or (ah.Tabs and ah.Tabs[1]))
    if not atAH or not ah or not ah:IsShown() then status:SetText("Visit the auction house to search for this item."); return true end
    if not name or not tab or not tab.Click or not ah.SearchBar then status:SetText("The auction search is not ready yet."); return true end
    if selected==groupName(entry.slot) then selectedLink=entry.link end
    tab:Click()
    manualSearch={id=entry.record.id,name=entry.record.name,text='"'..name..'"',at=GetTime()}
    ah.SearchBar.SearchBox:SetText('"'..name..'"')
    ah.SearchBar:StartSearch()
    return true
end
-- An empty Buy tab search settles it, unless a category or filter narrowed it.
local function checkManualSearch()
    local m=manualSearch
    if not m then return end
    local ah=AuctionHouseFrame
    local bar=ah and ah.SearchBar
    if GetTime()-m.at>20 or not bar or bar.SearchBox:GetText()~=m.text then manualSearch=nil; return end
    if not AH.HasFullBrowseResults() then return end
    manualSearch=nil
    if #(AH.GetBrowseResults() or {})>0 then return end
    local categories=ah.CategoriesList
    if categories and categories.GetSelectedCategory and categories:GetSelectedCategory() then return end
    local clear=bar.FilterButton and bar.FilterButton.ClearFiltersButton
    if clear and clear:IsShown() then return end
    D.markMissing(m.id,m.name)
    D.message(m.name.." is not listed. Removed from upgrades.")
end
local primary={strength=true,agility=true,stamina=true,intellect=true,spirit=true,armor=true}
local function itemLabel(entry)
    local rank=entry.guideRank
    return (rank and ("|cffffd050"..(rank==1 and "BiS" or ("PR#"..rank)).."|r ") or "")..entry.link
end
-- Read the installed addon's normal per-item GearScore line. Keep this
-- optional display adapter separate from stat weights and the ranking loop.
local gsTip,gsBusy
local gsSlots={}
local function scanGS(link)
    gsTip:SetOwner(UIParent,"ANCHOR_NONE")
    gsTip:ClearLines()
    gsTip:SetHyperlink(link)
    for i=gsTip:NumLines(),1,-1 do
        local line=_G["ForeverQOLItemGSScanTextLeft"..i]
        local value=line and line:GetText()
        if not (issecretvalue and issecretvalue(value)) and type(value)=="string" then
            local score=value:match("^GearScore%s*:%s*(%d+)%s*$")
            if score then return tonumber(score) end
        end
    end
end
local function slotGS(slot)
    local link=G.worn(slot)
    if (issecretvalue and issecretvalue(link)) or type(link)~="string" then return end
    local saved=gsSlots[slot]
    if saved and saved.link==link and (saved.score or GetTime()<saved.retry) then return saved.score end
    if not gsTip then
        gsTip=CreateFrame("GameTooltip","ForeverQOLItemGSScan",UIParent,"GameTooltipTemplate")
    end
    gsBusy=true
    local ok,value=pcall(scanGS,link)
    gsTip:Hide()
    gsBusy=false
    local score=ok and value or nil
    gsSlots[slot]={link=link,score=score,retry=GetTime()+2}
    return score
end
local function equippedGS(entry)
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if gsBusy or not loaded or not loaded("Gearscore_Forever") or InCombatLockdown() then return end
    if GearscoreForeverDB and GearscoreForeverDB.showItemTooltip==false then return end
    local value=slotGS(entry.slot)
    if not value then return end
    if entry.bothHands then
        local off=slotGS(17)
        if not off then return end
        return ("%s GS: %d + %d (both hands)"):format(G.comparison() and "Set item" or "Equipped",value,off)
    end
    local suffix=({[11]=" (Ring 1)",[12]=" (Ring 2)",[13]=" (Trinket 1)",[14]=" (Trinket 2)"})[entry.slot]
    return (G.comparison() and "Set item" or "Equipped").." GS: "..value..(suffix or "")
end
local function upgradeTooltip(owner,entry)
    if not entry then return end
    local gs=equippedGS(entry)
    GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(entry.link)
    if gs and GameTooltip:IsOwned(owner) then
        GameTooltip:AddLine(gs,.28,.8,1)
        GameTooltip:Show()
    end
end
local function itemDetails(entry)
    local lines={}
    if entry.guideRank then lines[1]=entry.guideSpec.." pre-raid #"..entry.guideRank.." (OneForAll)" end
    local item=G.localEquipment(entry.record)
    local values,buff=item.values,item.effectNote
    if entry.price then
        if entry.quantity and not entry.history then
            lines[#lines+1]="Last seen: "..entry.quantity.." available across all prices."
        end
        lines[#lines+1]=(entry.history or entry.unconfirmed) and "Last known price. Right-click to check availability." or "Last seen ("..(entry.source or "auction house").."). Verify availability."
        if entry.over then lines[#lines+1]="|cffff9955"..buyout(entry.over).." over budget|r" end
    end
    values=values or {}
    if buff then lines[#lines+1]=buff end
    for _,choice in ipairs(G.statChoices()) do
        local key,name=choice[1],choice[2]
        local value=values[key]
        if value and value~=0 then
            local color=primary[key] and "|cffffffff" or "|cff55ee55"
            lines[#lines+1]=color..string.format("%s %+g",name,value).."|r"
        end
    end
    local equipped=G.worn(entry.slot) or "Empty slot"
    if entry.bothHands then equipped=equipped.." + "..(G.worn(17) or "") end
    if G.comparison() then equipped=equipped.."  ("..G.comparison()..")" end
    lines[#lines+1]="Replaces  "..equipped
    local gs=equippedGS(entry)
    if gs then lines[#lines+1]="|cff48ccff"..gs.."|r" end
    lines[#lines+1]=string.format("Score  %.1f to %.1f  (%+.1f points)",entry.baseline,entry.baseline+entry.gain,entry.gain)
    if entry.setNote then lines[#lines+1]=entry.setNote end
    if entry.partial then lines[#lines+1]="* Some effects are unscored." end
    return table.concat(lines,"\n")
end
local short={agility="Agi",stamina="Sta",intellect="Int",strength="Str",spirit="Spi",armor="Armor"}
local stats
local function statLine(entry)
    stats=stats or G.statChoices()
    local item=G.localEquipment(entry.record)
    local values=item.values or {}
    local parts={}
    for _,choice in ipairs(stats) do
        local key=choice[1]
        local value=values[key]
        if value and value~=0 and key~="armor" then
            parts[#parts+1]=("%s %+g"):format(short[key] or choice[2],value)
        end
    end
    if values.armor and values.armor~=0 then parts[#parts+1]=("Armor %+g"):format(values.armor) end
    if #parts==0 then return item.effectNote or "See tooltip for details" end
    return table.concat(parts,"  ")
end
local function recommendation(entry,picks)
    local best=picks and picks.smart
    if not best then return "" end
    local tags={}
    if entry==best then tags[#tags+1]="Recommended" end
    if entry==picks.value then tags[#tags+1]="Best Budget" end
    if entry==picks.gain then tags[#tags+1]="Best Available" end
    return table.concat(tags," / ")
end
local function difference(entry,best)
    if not best or not entry.price or entry==best then return "" end
    local delta=entry.price-best.price
    local cost=delta==0 and "0c" or (delta>0 and "+" or "-")..buyout(math.abs(delta))
    return ("%s / %+.2f pts"):format(cost,entry.gain-best.gain)
end
local function inspectRow(row)
    local entry=row.entry
    if not entry then return end
    upgradeTooltip(row,entry)
    if GameTooltip:IsOwned(row) then
        if row.tags~="" then GameTooltip:AddLine(row.tags,1,.83,.4,true) end
        GameTooltip:AddLine(itemDetails(entry),1,1,1,true)
        if row.delta~="" then GameTooltip:AddLine("vs Recommended: "..row.delta,1,.83,.4,true) end
        GameTooltip:Show()
    end
end
local function displayed()
    local list=groups[selected]
    return list and (list.display or list) or {}
end
local function render(changedFamily)
    results=displayed()
    local filters=G.shoppingFilters()
    local noMatch=filters and filters.stale~=false and "No upgrade" or "No recent match"
    local matches=0
    for _,tile in ipairs(tiles) do
        local options=groups[tile.key]
        local top=preferred[tile.key]
        if top and top.priority~=0 then top=nil end
        local empty=options and not top and not incomplete[tile.key]
        tile.icon:SetDesaturated(empty)
        tile:SetAlpha(empty and .65 or 1)
        if top then matches=matches+1 end
        local changedPick=tile.best~=top
        tile.best=top
        if changedPick and GameTooltip.IsOwned and GameTooltip:IsOwned(tile) then
            if top then upgradeTooltip(tile,top) else GameTooltip:Hide() end
        end
        tile.item:SetText(top and itemLabel(top) or (incomplete[tile.key] and "Details missing"
            or options and (#options>0 and options.display and #options.display==0 and "Already owned"
                or partialScan[tile.key] and "None verified" or checkedPass[tile.key] and "No live upgrade"
                or #options>0 and "No priced match" or noMatch)
            or D.loaded and "Checking..." or "Indexing..."))
        tile.price:SetText(liveBrowse and liveBrowse.slot==tile.slot and "Scanning..." or top and priceLabel(top) or "")
        tile.gain:SetText(top and gainText(top) or "")
        local texture=top and top.record.icon or GetInventoryItemTexture("player",tile.slot)
        tile.icon:SetTexture(texture or tile.emptyIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
        tile.highlight:SetShown(tile.key==selected)
    end
    summary:SetText(("%d / %d slots"):format(matches,#tiles))
    D.slotOpen=not groups[selected]
    -- Updating another tile must not reset a user's scroll or rebuild item details.
    if changedFamily and changedFamily~=selected and
        not (changedFamily=="Main hand" and selected=="Off hand") then return end
    local label=selected and slotLabel(selected) or "Slot"
    local note=incomplete[selected] and " - details missing"
        or groups[selected] and #results==0 and filters and filters.stale==false and (" - no match within %dh"):format(D.options.hours or 8)
        or not groups[selected] and (D.loaded and " - checking gear..." or " - indexing...")
    first=math.max(1,math.min(first,#results-#rows+1))
    local last=math.min(#results,first+#rows-1)
    heading:SetText(label..(note or (#results>0 and (" options   %d-%d of %d"):format(first,last,#results) or " options (0)")))
    local show=#results>#rows and not (D.panel and D.panel:IsShown())
    previous:SetShown(show)
    nextButton:SetShown(show)
    previous:SetEnabled(first>1)
    nextButton:SetEnabled(last<#results)
    local picks=results.picks
    for i,row in ipairs(rows) do
        local entry=results[first+i-1]
        local refresh=row.entry~=entry and GameTooltip.IsOwned and GameTooltip:IsOwned(row)
        row.entry=entry
        row:SetShown(entry~=nil)
        if entry then
            row.selection:SetShown(entry.link==selectedLink)
            row.icon:SetTexture(entry.record.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.item:SetText(itemLabel(entry))
            row.gain:SetText(gainText(entry))
            row.price:SetText(priceLabel(entry))
            row.tags=recommendation(entry,picks)
            row.delta=difference(entry,picks and picks.smart)
            local badge=row.tags:gsub("Recommended","Smart"):gsub("Best Budget","Budget"):gsub("Best Available","Best")
            if entry.over then badge="Over by "..buyout(entry.over) end
            row.tag:SetText(badge)
            row.tag:SetTextColor(1,entry.over and .55 or .83,.3)
            row.stats:SetWidth(row:GetWidth()-(badge=="" and 48 or 178))
            row.stats:SetText(statLine(entry))
            if refresh then inspectRow(row) end
        elseif refresh then GameTooltip:Hide() end
    end
end
local scoreCache,context,viewKey={},nil,nil
local catalogItems
local queued,equipped,parked
local expiry={}
local quotes,quoteVersion={},0
-- Shared weapons can beat either hand. Publish the two lists together.
local function family(name)
    return name=="Off hand" and "Main hand" or name
end
local function clearView()
    quotes={}
    groups,incomplete,preferred={},{},{}
    viewKey,expiry,selectedLink=nil,{},nil
    first=1
end
local function forget()
    clearView()
    scoreCache,context,lastGuide={},nil,nil
end
-- What items are worth, from this session and earlier ones. In scoreCache false means
-- no upgrade, a number means an upgrade of less than that many percent.
local memory=G.equipmentCodec.memory
memory.lists={}
local function listName(location,required) return location.."/"..required end
local function eachList(k,fn)
    for location,levels in pairs(D.indexes.location) do
        local slots=G.comparisonSlots(location)
        if slots and family(groupName(slots[1]))==k then
            for required,list in pairs(levels) do fn(listName(location,required),list,required) end
        end
    end
end
-- Another spec or other weights: other scores.
function memory.prepare()
    local key,weights=(G.title() or "").."|"..(G.activePreset() or ""),{}
    for i,choice in ipairs(G.statChoices()) do weights[i]=G.weight(choice[1]) end
    local all=key.."|"..table.concat(weights,",")
    memory.usable=G.canBound()
    if memory.now~=all or memory.records~=D.records then
        memory.now,memory.key,memory.weights,memory.records=all,key,weights,D.records
        memory.lists={}
    end
    -- A new weapon or armour skill: what could not be worn is open again.
    local skills=memory.skills()
    if memory.had~=skills then
        for _,rec in pairs(memory.lists) do
            rec.fits=false
            for i,c in pairs(rec.new) do if c==1 then rec.new[i]=0 end end
        end
        memory.had=skills
    end
end
-- One list of items with their scores. New ones stay in a table until they are saved.
function memory.fetch(name,list)
    local rec=memory.lists[name]
    if rec and rec.list==list then return rec end
    rec={list=list,n=0,new={},shift=0}
    local most=D.paged and D.paged[name]
    if most then
        local exact,near,add=memory.open(memory.key,memory.weights)
        for i,book in ipairs({exact or false,near or false}) do
            local saved=book and book.lists[name]
            if saved and not rec.data then
                rec.data,rec.n=memory.read(saved,list,most,coroutine.yield)
                rec.n=rec.n or 0
                if i==2 then rec.shift,rec.changed=add,rec.data~=nil end
                local skills=memory.skills()
                rec.fits=skills~=nil and skills==saved.skills
            end
        end
    end
    memory.lists[name]=rec
    return rec
end
function memory.get(rec,i)
    local c=rec.new[i]
    if c then return c end
    if i>rec.n then return 0 end
    c=memory.at(rec.data,i)
    if c==1 then return rec.fits and 1 or 0 end
    if c<3 or rec.shift==0 then return c end
    c=c+rec.shift
    return c>4095 and 2 or math.max(3,c)
end
local function store(name,rec,list,n,code,rest)
    local saved=memory.write(list,n,code,rest)
    local book=saved and memory.make(memory.key,memory.weights)
    if not book then return end
    saved.skills=memory.skills()
    book.lists[name]=saved
    rec.changed=nil
end
-- Save the lists of a slot that is done. Only saved items have a fixed place.
function memory.keep(k)
    if not D.paged then return end
    eachList(k,function(name,list)
        local rec,n=memory.lists[name],D.paged[name]
        if rec and rec.changed and n and n<=#list then
            store(name,rec,list,n,function(i) return memory.get(rec,i) end,coroutine.yield)
        end
    end)
end
-- Logging out or reloading: also keep a slot that was only half done, and gear that is
-- new to the library. order: the new items as the next session will list them.
D.saved=function(order)
    if memory.records~=D.records then return end
    for name,rec in pairs(memory.lists) do
        if rec.changed or order[name] and next(rec.new) then
            local n=D.paged and D.paged[name] or 0
            local all,codes={},{}
            for i=1,n do all[i],codes[i]=rec.list[i],memory.get(rec,i) end
            if order[name] then
                local known={}
                for i=n+1,#rec.list do known[rec.list[i]]=rec.new[i] end
                for _,id in ipairs(order[name]) do all[#all+1]=id; codes[#all]=known[id] or 0 end
            end
            store(name,rec,all,#all,function(i) return codes[i] end)
        end
    end
    if memory.complete then memory.finished() end
end
function memory.finished()
    memory.complete=true
    local book=memory.now and memory.open(memory.key,memory.weights)
    if book then book.done=true end
end
-- Codes up to the first number are no upgrade, up to the second one too small.
function memory.limits(location,slots,worn,minimum)
    local floor=memory.usable and G.slotFloor(slots,location,worn)
    if not floor then return 0,0 end
    return memory.limit(floor),floor>0 and memory.limit(floor*(1+minimum/100)) or 0
end
local function comparisonKey()
    local parts={G.title() or "",UnitGUID("player") or "",UnitLevel("player"),G.holyLightInterval() or 0,
        G.comparisonSlots("INVTYPE_WEAPONOFFHAND") and 1 or 0}
    parts[#parts+1]=G.activePreset() or ""
    if G.shockadin() then
        local f=G.shoppingFilters()
        local m,s=G.hitTargets()
        parts[#parts+1]=table.concat({f.target,f.seal,tostring(f.twoOnly),m or "-",s or "-",
            G.talent("Divine Precision"),G.talent("Precision"),G.talent("Two-Handed Weapon Specialization")},"/")
        -- Any hit swap changes the marginal value in all slots.
        for slot=1,18 do parts[#parts+1]=G.worn(slot) or "" end
    end
    -- Shield state can change block bonuses on every slot.
    parts[#parts+1]=G.worn(17) or ""
    parts[#parts+1]=G.comparison() or ""
    parts[#parts+1]=G.gearState()
    parts[#parts+1]=memory.skills() or ""
    for _,choice in ipairs(G.statChoices()) do parts[#parts+1]=G.weight(choice[1]) end
    return table.concat(parts,"|")
end
local function visible()
    return window and window:IsVisible()
end
local function report()
    if visible() then
        local text=D.scanProgress and D.scanProgress()
        status:SetText(D.rankError and "Ranking failed. /fquperror for details. Click a slot to retry." or text or D.status())
    end
end
D.onStatus=report
local runningFilter,serial=nil,0
-- Track changed variants, including new ones that just finished parsing.
-- Ignore prices when no view exists: the first pass reads the current book.
function D.quoteChanged(id)
    if not viewKey then return end
    local r=D.records[id]
    local slots=r and G.comparisonSlots(r.slot)
    if not slots or r.required>UnitLevel("player") then return end
    local k=family(groupName(slots[1]))
    local delta=quotes[k] or {ids={},seen={}}
    quotes[k]=delta
    quoteVersion=quoteVersion+1
    delta.version=quoteVersion
    if not delta.seen[id] then
        delta.ids[#delta.ids+1]=id
        delta.seen[id]=true
    end
end
-- Each utility strictly increases with gain. At equal gain cheaper wins.
-- Therefore no dominated item can win any of the three picks.
local function smartParams(f)
    local copper=math.max(0,math.min(100000000,tonumber(f.valueCopper) or 500))
    local weight=math.max(1,math.min(100,tonumber(f.valueWeight) or 50))
    return copper,weight/100
end
local function metrics(e,cushion,power)
    local price=e.price
    e.efficiency=price and e.gain/price or 0
    e.smart=price and e.gain/(price+cushion)^power or 0
end
local function ahead(a,b,mode)
    if a.priority~=b.priority then return a.priority<b.priority end
    if mode=="smart" and a.smart~=b.smart then return a.smart>b.smart end
    if mode=="value" and a.efficiency~=b.efficiency then return a.efficiency>b.efficiency end
    if a.gain~=b.gain then return a.gain>b.gain end
    if a.price~=b.price then return (a.price or math.huge)<(b.price or math.huge) end
    if a.state~=b.state then return a.state<b.state end
    return a.link<b.link
end
-- List order is independent of the budget-safe winners computed with ahead().
local function browseAhead(a,b,sort,mode)
    -- After a slot scan, every sort keeps saved offers below verified listings.
    if (not not a.unconfirmed)~=(not not b.unconfirmed) then return not a.unconfirmed end
    if sort=="stock" and (a.quantity or 0)~=(b.quantity or 0) then
        return (a.quantity or 0)>(b.quantity or 0)
    elseif sort=="percent" then
        local x=a.baseline>=1 and a.percent or -1
        local y=b.baseline>=1 and b.percent or -1
        if x~=y then return x>y end
        if x==-1 and a.gain~=b.gain then return a.gain>b.gain end
    elseif sort=="points" and a.gain~=b.gain then return a.gain>b.gain
    elseif (sort=="cheap" or sort=="high") and a.price~=b.price then
        if not a.price then return false end
        if not b.price then return true end
        if sort=="cheap" then return a.price<b.price end
        return a.price>b.price
    end
    return ahead(a,b,mode)
end
local function newerOffer(a,b)
    if (not not a.unconfirmed)~=(not not b.unconfirmed) then return not a.unconfirmed end
    if not a.price or not b.price then return a.price and true or false end
    if a.history~=b.history then return not a.history end
    if a.observed~=b.observed then return (a.observed or 0)>(b.observed or 0) end
    if a.price~=b.price then return a.price<b.price end
    return b.partial and not a.partial
end
-- Select before emitting rows so switching sort direction never changes the quote.
local function visibleOffers(list)
    local seen,keep={},{}
    for i,entry in ipairs(list) do
        local key=entry.displayKey
        local candidate=seen[key]
        while candidate and (entry.gain~=candidate.entry.gain or
            not D.sameDisplayItem(entry.record,candidate.entry.record)) do
            candidate=candidate.next
        end
        if not candidate then
            seen[key]={entry=entry,next=seen[key]}
            keep[entry]=true
        elseif newerOffer(entry,candidate.entry) then
            keep[candidate.entry]=nil
            candidate.entry=entry
            keep[entry]=true
        end
        if i%64==0 then coroutine.yield() end
    end
    return keep
end
-- Ownership affects shopping only. Keep the full scored list for later bag changes.
local inventoryRevision,bankOpen,bankLinks=0,false,{}
local function rememberLink(set,link)
    if not link or (issecretvalue and issecretvalue(link)) then return end
    local key,id=D.identity(link)
    if key then set[D.displayKey(key)]=true; set[id]=true end
end
local function readBag(set,bag)
    local api=C_Container or {}
    local size=api.GetContainerNumSlots or GetContainerNumSlots
    local link=api.GetContainerItemLink or GetContainerItemLink
    if not size or not link then return end
    for slot=1,size(bag) or 0 do rememberLink(set,link(bag,slot)) end
end
local function lastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end
local function readBank()
    bankLinks={}
    readBag(bankLinks,Enum and Enum.BagIndex and Enum.BagIndex.Bank or -1)
    for bag=lastBag()+1,lastBag()+(NUM_BANKBAGSLOTS or 7) do readBag(bankLinks,bag) end
end
local function ownership(gear)
    local carried,counts={},{}
    for slot=1,18 do rememberLink(carried,gear[slot]) end
    for bag=0,lastBag() do readBag(carried,bag) end
    local count=C_Item and C_Item.GetItemCount or GetItemCount
    local function amount(id,bank)
        if not count then return end
        local n=count(id,bank,false,bank,false)
        if not (issecretvalue and issecretvalue(n)) and type(n)=="number" then return n end
    end
    return function(entry)
        local id,key=entry.record.id,entry.displayKey
        if carried[key] then return true end
        local plain=key=="item:"..id
        if not plain and not bankLinks[key] then return false end
        if counts[id]==nil then
            local total=amount(id,true)
            local bags=total and total>0 and amount(id,false)
            counts[id]={total=total,bank=bags and total>bags}
        end
        local c=counts[id]
        if c.total==nil then return bankLinks[key] end
        if c.total<=0 then return false end
        if c.bank and bankLinks[id] then return bankLinks[key] end
        -- Closed banks expose counts by ID only. Never guess a random suffix.
        return plain and (c.bank or not carried[id])
    end
end
local function rank(retry)
    if not visible() or D.options.enabled==false then return end
    report()
    if not D.loaded then render(); return end
    local f=G.shoppingFilters()
    if not f then return end
    if D.rankError then
        forget()
        D.rankError=nil
    end
    local key=comparisonKey()
    memory.prepare()
    local gear,changed={},false
    for slot=1,18 do
        gear[slot]=G.worn(slot) or ""
        if equipped and equipped[slot]~=gear[slot] then changed=true end
    end
    local guide=D.options.ofa~=false and f.bis~=false and G.preRaidList()
    local mode=G.rankMode(f)
    local cushion,power=smartParams(f)
    local sort=order[1]
    local orderKey=table.concat({mode,cushion,power,sort},"/")
    local eligibility=table.concat({f.gold,f.percent,f.quality or 0,tostring(f.partial),
        tostring(f.over),tostring(f.stale),D.options.hours or 8,key},"/")
    local revisionAtStart=inventoryRevision
    local inputs=eligibility.."/"..orderKey.."/"..revisionAtStart
    -- Let discovery finish the current snapshot; a revision check queues the next one.
    if not changed and D.isRanking() and runningFilter==inputs and guide==lastGuide then
        if queued then queued(selected) end
        render()
        return
    end
    if context~=key or guide~=lastGuide or catalogItems~=D.records then
        forget()
        catalogItems=D.records
        context,lastGuide=key,guide
    elseif changed then
        for slot=1,18 do
            if equipped[slot]~=gear[slot] then
                local k=family(groupName(slot))
                scoreCache[k]=nil
                for _,tile in ipairs(tiles) do
                    local name=tile.key
                    if family(name)==k then
                        groups[name],incomplete[name],preferred[name]=nil,nil,nil
                        if selected==name then first,selectedLink=1,nil end
                    end
                end
            end
        end
    end
    equipped=gear
    serial=serial+1
    local ticket=serial
    D.cancel()
    queued,runningFilter=nil,nil
    local revision=D.revision
    local filter=eligibility.."/"..revision
    local stamp=time()
    if viewKey~=filter then
        clearView()
        viewKey=filter
    end
    local minimumGain,cap=f.percent,math.floor(f.gold*10000+1e-7)
    local quality,showOver,showStale,showPartial=f.quality or 0,f.over~=false,f.stale~=false,f.partial~=false
    local maxAge=(D.options.hours or 8)*3600
    local function better(a,b)
        return browseAhead(a,b,sort,mode)
    end
    local function position(list,entry)
        local lo,hi=1,#list+1
        while lo<hi do
            local mid=math.floor((lo+hi)/2)
            if better(list[mid],entry) then lo=mid+1 else hi=mid end
        end
        return lo
    end
    local tasks,order,done={},{},{}
    local progress={checked=0,total=0,slots=#tiles,skipped=0,reused=0,scored=0}
    local started=GetTime()
    local level=UnitLevel("player")
    local function enqueue(name,delta)
        local k=family(name)
        if tasks[k] or (done[k] and not delta) then return end
        local job={slices={},names={k},version=quotes[k] and quotes[k].version}
        if k=="Main hand" then job.names[2]="Off hand" end
        tasks[k]=job
        order[#order+1]=k
        if groups[k] and groups[k].orderKey~=orderKey then
            if k==family(selected) then first,selectedLink=1,nil end
            if not quotes[k] and not incomplete[k] and (not expiry[k] or stamp<expiry[k])
                and (k~="Main hand" or groups["Off hand"] and not incomplete["Off hand"]) then
                job.resort=true
                return
            end
        elseif groups[k] and groups[k].inventoryRevision~=revisionAtStart and not quotes[k]
            and (not expiry[k] or stamp<expiry[k]) and (k~="Main hand" or groups["Off hand"]) then
            -- Reuse the sorted candidates, without opening equipment pages or repricing.
            job.patch=true
            return
        elseif delta and not delta.rebuild and #delta.ids<=64 and scoreCache[k] then
            job.patch=true
            job.slices[1]={list=delta.ids,n=#delta.ids}
            progress.total=progress.total+#delta.ids
            return
        end
        expiry[k]=nil
        for location,levels in pairs(D.indexes.location) do
            local slots=G.comparisonSlots(location)
            if slots and family(groupName(slots[1]))==k then
                for required,list in pairs(levels) do
                    if required<=level then
                        job.slices[#job.slices+1]={list=list,n=#list,location=location,slots=slots,name=listName(location,required)}
                        progress.total=progress.total+#list
                    end
                end
            end
        end
    end
    local function priceTasks()
        for k,delta in pairs(quotes) do
            if not tasks[k] then
                if groups[k] and (k~="Main hand" or groups["Off hand"]) then
                    enqueue(k,delta)
                else
                    done[k]=nil
                    enqueue(k)
                end
            end
        end
    end
    local cached=0
    for _,tile in ipairs(tiles) do
        local name=tile.key
        local expires=expiry[family(name)]
        if groups[name] then progress.ready=(progress.ready or 0)+1 end
        if not groups[name] or groups[name].orderKey~=orderKey or groups[name].inventoryRevision~=revisionAtStart or (expires and stamp>=expires) then
            enqueue(name)
        else
            cached=cached+1
            -- Retry missing item data without revisiting every other record.
            if incomplete[name] and not tasks[family(name)] then
                local count=0
                for id in pairs(incomplete[name]) do
                    count=count+1
                    if count>64 then enqueue(name); break end
                    D.quoteChanged(id)
                end
            end
        end
    end
    priceTasks()
    D.stats.cachedSlots=cached
    progress.ready=progress.ready or 0
    D.stats.firstSlot,D.stats.firstMS=nil,nil
    if groups[selected] and not incomplete[selected] then
        D.stats.firstSlot,D.stats.firstMS=selected,0
    end
    render()
    if not next(tasks) then report(); D.resumePending(); return end
    queued=priceTasks
    runningFilter=inputs
    local twoOnly=G.shockadin() and f.twoOnly
    D.rank(function()
        if ticket~=serial then return end
        local owned=ownership(gear)
        local worn=G.shoppingContext(gear)
        local locations={}
        local unresolved,checked=0,0
        local guid=UnitGUID("player")
        local function evaluate(r,id,rec,i,none,little)
            local slots=locations[r.slot]
            if not slots then slots=G.comparisonSlots(r.slot); locations[r.slot]=slots end
            if not slots or twoOnly and (slots[1]==16 or slots[1]==17) and r.slot~="INVTYPE_2HWEAPON" then return false end
            local item=G.localEquipment(r,worn)
            if rec then
                local code=memory.code(G.itemBound(item,r,worn.weights))
                rec.new[i],rec.changed=code,true
                if code>=3 and code<=none then return false end
                if code>=3 and code<=little then return minimumGain end
            end
            -- Rank annotates upgrades without overriding the equipped comparison.
            local entry,missing=G.shoppingGain(r.link,nil,item,r.slot,worn,slots)
            if missing then return end
            if not entry or entry.gain<=0 then return false end
            local guideRank,spec
            if guide then guideRank,spec=G.preRaidRank(r.link) end
            if not guid or guid~=r.wearer then
                if not C_Item.GetItemInfo(r.link) then D.request(r.id); return end
                if not C_Item.IsEquippableItem(r.link) then
                    if rec then rec.new[i]=1 end
                    return false
                end
                local allowed=G.checkRequirements(r.link)
                if not allowed then return allowed end
            end
            entry.guideRank,entry.guideSpec,entry.link,entry.record=guideRank,spec,r.link,r
            return entry
        end
        D.ranking=progress
        progress.first=memory.isFirst()
        memory.complete=nil
        local function work(job)
            local buckets,affected,prices={},{},{}
            if job.resort then
                -- Copy the visible list, never reopen item pages for a mode change.
                for _,name in ipairs(job.names) do
                    local list={}
                    buckets[name]=list
                    for i,e in ipairs(groups[name]) do
                        metrics(e,cushion,power)
                        list[i]=e
                        if i%64==0 then coroutine.yield() end
                    end
                end
            elseif job.patch then
                for _,name in ipairs(job.names) do
                    buckets[name]=groups[name]
                    affected[name]=incomplete[name]
                end
            end
            local cache=scoreCache[job.names[1]] or {}
            scoreCache[job.names[1]]=cache
            local cost=0
            for _,slice in ipairs(job.slices) do
                local rec=slice.name and memory.usable and memory.fetch(slice.name,slice.list)
                local none,little=0,0
                if rec then none,little=memory.limits(slice.location,slice.slots,worn,minimumGain) end
                for i=1,slice.n do
                    local id=slice.list[i]
                    local entry=cache[id]
                    -- A smaller minimum than before needs a real answer.
                    if type(entry)=="number" then if entry<=minimumGain then entry=false else entry=nil end end
                    if entry==nil and rec then
                        -- Known to be worth no more than what you wear: done without opening it.
                        local code=memory.get(rec,i)
                        if code==1 or code>=3 and code<=none then entry=false; cache[id]=false
                        elseif code>=3 and code<=little then entry=false; cache[id]=minimumGain end
                    end
                    if job.patch then
                        for _,name in ipairs(job.names) do
                            local missing=affected[name]
                            if missing then
                                missing[id]=nil
                                if not next(missing) then affected[name]=nil end
                            end
                        end
                    end
                    if entry~=nil then progress.reused=progress.reused+1 end
                    if entry~=false then
                        local q=D.book.quotes[id]
                        if job.patch and entry then
                            local list=buckets[groupName(entry.slot)]
                            -- The score cache also contains filtered items with no sort
                            -- metrics. Only remove actual members, by object identity.
                            for at,member in ipairs(list) do
                                if member==entry then table.remove(list,at); break end
                            end
                        end
                        local state=D.priceState(id,q,stamp,maxAge)
                        if state and (state~=2 or showStale) then
                            q=D.currentQuote(id,q,stamp,maxAge,prices)
                            state=D.priceState(id,q,stamp,maxAge)
                        end
                        local qualifies=state and (showOver or not q or not q.price or q.price<=cap)
                            and (showStale or state~=2)
                        -- Price checks need only the quote, not a decoded item page.
                        local r=qualifies and (entry and entry.record or D.records[id])
                        qualifies=r and (r.quality or 0)>=quality
                        if not qualifies then progress.skipped=progress.skipped+1 end
                        if qualifies and entry==nil then
                            progress.scored=progress.scored+1
                            cost=cost+3
                            entry=evaluate(r,id,rec,i,none,little)
                            cache[id]=entry
                            if type(entry)=="number" then entry=false end
                            if entry==nil then
                                unresolved=unresolved+1
                                for _,slot in ipairs(G.comparisonSlots(r.slot) or {}) do
                                    local name=groupName(slot)
                                    affected[name]=affected[name] or {}
                                    affected[name][id]=true
                                end
                            end
                        end
                        if qualifies and entry and (showPartial or not entry.partial)
                            and (not entry.percent or entry.percent+1e-8>=minimumGain) then
                            if state~=2 then
                                local k=job.names[1]
                                expiry[k]=math.min(expiry[k] or math.huge,q.last+maxAge)
                            end
                            local price=q and q.price and q.price>0 and q.price or nil
                            entry.price,entry.observed,entry.source=price,q and q.last,q and q.source
                            entry.over=price and price>cap and price-cap or nil
                            entry.history=state==2
                            local checked=checkedPass[groupName(entry.slot)]
                            entry.quotePass=q and q.pass or 0
                            entry.unconfirmed=checked and (entry.quotePass<checked or state==2 or not price
                                or entry.source~="browse" and entry.source~="replicate") or false
                            local absent=entry.unconfirmed and notListed(listed[groupName(entry.slot)],r)
                            entry.quantity=state~=2 and not entry.unconfirmed and q and q.listings or nil
                            -- A saved quote remains searchable, but can't win any of the three picks.
                            entry.priority=entry.unconfirmed and 3 or not price and 2 or entry.over and 1 or 0
                            entry.state=state
                            entry.displayKey=entry.displayKey or D.displayKey(id)
                            metrics(entry,cushion,power)
                            local group=groupName(entry.slot)
                            local bucket=buckets[group]
                            if not bucket then bucket={}; buckets[group]=bucket end
                            -- The whole slot was read and nobody is selling this.
                            if absent then D.markGone(id,stamp)
                            elseif job.patch then table.insert(bucket,position(bucket,entry),entry)
                            else bucket[#bucket+1]=entry end
                        end
                    end
                    checked=checked+1
                    progress.checked=checked
                    cost=cost+1
                    if cost>=16 then cost=0; coroutine.yield() end
                end
            end
            job.sorting=not job.patch
            -- Keep even a large single slot interruptible. For oversized groups
            -- use a merge sort with a yield point every 64 entries.
            for _,group in ipairs(job.patch and {} or job.names) do
                local list=buckets[group] or {}
                local n=#list
                if n<=128 then
                    local t=debugprofilestop()
                    table.sort(list,better)
                    D.measure("sort",t)
                    coroutine.yield()
                else
                    local tmp={}
                    local width=1
                    while width<n do
                        local t=debugprofilestop()
                        for left=1,n,2*width do
                            local mid,right=math.min(left+width,n+1),math.min(left+width*2,n+1)
                            local i,j=left,mid
                            for k=left,right-1 do
                                if j>=right or (i<mid and better(list[i],list[j])) then
                                    tmp[k]=list[i]; i=i+1
                                else tmp[k]=list[j]; j=j+1 end
                                if k%64==0 then
                                    D.measure("sort",t)
                                    coroutine.yield()
                                    t=debugprofilestop()
                                end
                            end
                        end
                        list,tmp=tmp,list
                        width=width*2
                        D.measure("sort",t)
                    end
                    buckets[group]=list
                end
            end
            for _,name in ipairs(job.names) do
                local list=buckets[name] or {}
                local picks,keep,display,live={},visibleOffers(list),{},0
                for i,entry in ipairs(list) do
                    if keep[entry] and not owned(entry) then
                        display[#display+1]=entry
                        if not entry.unconfirmed then live=live+1 end
                        if entry.priority==0 then
                            for _,option in ipairs(G.rankModes) do
                                local key=option[1]
                                if not picks[key] or ahead(entry,picks[key],key) then picks[key]=entry end
                            end
                        end
                    end
                    if i%64==0 then coroutine.yield() end
                end
                list.picks,list.orderKey,list.display=picks,orderKey,display
                list.inventoryRevision=revisionAtStart
                display.picks=picks
                local best=picks[mode]
                if not groups[name] then progress.ready=progress.ready+1 end
                groups[name],preferred[name]=list,best
                incomplete[name]=affected[name]
                -- Count the actual visible, deduplicated offers, including newly parsed links.
                local scan=lastScan
                local delta=quotes[job.names[1]]
                if scan and scan.name==name and (not delta or delta.version==job.version) then
                    local result=("%s%s: %d live, %d saved"):format(scan.partial and "Partial " or "",slotLabel(name),live,#display-live)
                    D.lastLookup=result..(" | %d browse rows, %d name searches"):format(scan.count,scan.lookups)
                    if D.note==scan.note or not D.note then
                        scan.note=result
                        D.message(result)
                    end
                end
            end
            job.finished=true
        end
        -- Each slot owns its cursor and merge sort. A click switches work at
        -- the next yield without throwing away the previous slot's progress.
        local cursor=1
        while next(tasks) do
            if ticket~=serial then return end
            local k=family(selected)
            if not tasks[k] then
                while not tasks[order[cursor]] do cursor=cursor+1 end
                k=order[cursor]
            end
            local job=tasks[k]
            progress.slot=family(selected)==k and selected or k
            progress.sorting=job.sorting
            job.resume=job.resume or coroutine.wrap(work)
            job.resume(job)
            if job.finished then
                tasks[k],done[k]=nil,true
                if quotes[k] and quotes[k].version==job.version then quotes[k]=nil end
                if quotes[k] then priceTasks() end
                if k==family(selected) then
                    if not D.stats.firstSlot then
                        D.stats.firstSlot,D.stats.firstMS=selected,(GetTime()-started)*1000
                    end
                end
                local t=debugprofilestop()
                render(k)
                report()
                D.measure("ui",t)
                if not job.patch and not job.resort then memory.keep(k) end
            end
            if next(tasks) then coroutine.yield() end
        end
        queued,runningFilter,D.ranking=nil,nil,nil
        memory.finished()
        report()
        D.stats.checked=checked
        D.resumePending()
        if revision~=D.revision then
            rank()
        elseif unresolved>0 and (retry or 0)<3 then
            D.rankRetry=ticket
            C_Timer.After(2,function()
                if D.rankRetry~=ticket then return end
                D.rankRetry=nil
                if ticket==serial and visible() and viewKey==filter and not D.isRanking() then rank((retry or 0)+1) end
                D.finish()
            end)
        end
    end)
end
D.changed=function() if visible() then rank() end end

-- InventoryType values are not equipment slot IDs (e.g. feet = 8, legs = 7).
-- Each pair is an AH item class and inventory type. Chest includes robes.
local slotFilters={
    [1]={{4,1}},[2]={{4,2}},[3]={{4,3}},[5]={{4,5},{4,20}},[6]={{4,6}},
    [7]={{4,7}},[8]={{4,8}},[9]={{4,9}},[10]={{4,10}},[11]={{4,11}},
    [13]={{4,12}},[15]={{4,16}},[16]={{2,13},{2,17},{2,21}},
    [17]={{2,13},{2,22},{4,14},{4,23}},[18]={{2,15},{2,26},{2,25},{4,28}},
}
-- Armour types worth asking for: 0 other, 1 cloth, 2 leather, 3 mail, 4 plate.
local armorSlots={[1]=true,[3]=true,[5]=true,[6]=true,[7]=true,[8]=true,[9]=true,[10]=true}
local heaviest={WARRIOR=4,PALADIN=4,HUNTER=3,SHAMAN=3,ROGUE=2,DRUID=2,PRIEST=1,MAGE=1,WARLOCK=1}
local function armorTypes(slot,name)
    local _,class=UnitClass("player")
    local top=armorSlots[slot] and heaviest[class]
    if not top then return end
    if top>=3 and UnitLevel("player")<40 then top=top-1 end
    local wanted={[0]=true}
    for kind=1,top do wanted[kind]=true end
    local list,cloth=groups[name],false
    for _,entry in ipairs(list or {}) do
        local kind=entry.record.subID
        if kind then wanted[kind]=true end
        if kind==1 then cloth=true end
    end
    -- Enough real upgrades and none of them cloth: leave cloth out.
    if top>1 and list and #list>=5 and not cloth then wanted[1]=nil end
    return wanted
end
local function filtersFor(slot,armor)
    if not slot then return {{classID=Enum.ItemClass.Armor},{classID=Enum.ItemClass.Weapon}} end
    local filters={}
    for _,pair in ipairs(slotFilters[slot]) do
        -- Slot 18: ask for relics or for ranged weapons, whichever the class can use.
        if slot==18 and (pair[2]==28)~=usesRelic() then
        elseif armor and pair[1]==4 then
            for kind=0,4 do
                if armor[kind] then filters[#filters+1]={classID=4,subClassID=kind,inventoryType=pair[2]} end
            end
        else filters[#filters+1]={classID=pair[1],inventoryType=pair[2]} end
    end
    return filters
end
-- Ask for individual buyouts only when a category row cannot be matched
-- safely (for example, an enchanted copy sharing the same auction key).
-- This runs inside the catalog's browse worker, after the last browse page.
local detailRequest,nameRequest
local finishedAt={}
-- Individual listings are slow to fetch. Skip them for gear already scored as no upgrade.
local function canMatter(name,k)
    local cache=scoreCache[family(name)]
    if not cache then return true end
    local ids=D.indexes.id[k.itemID]
    for _,id in ipairs(ids or {}) do
        local known=cache[id]
        if known~=false and not (type(known)=="number" and viewKey and known<=(G.shoppingFilters() or {percent=0}).percent) then return true end
    end
    return not ids
end
-- Skip low-level gear that cannot matter for this slot. Unlisted upgrades are
-- not in the group, so always leave a wide margin below the character.
local function lowestLevel(name)
    local list=groups[name]
    if not list or #list==0 then return end
    local low=UnitLevel("player")-10
    for _,entry in ipairs(list) do low=math.min(low,entry.record.required or 0) end
    return low>1 and low or nil
end
-- A partial category can miss the entire shortlist. Give the leading
-- candidates a bounded name lookup using the same AH as the Buy tab.
local function retryNames(name,pass,record,scan)
    local list=groups[name]
    if not list or not list.display then return 0 end
    local limit=GetTime()+15
    local attempts,seen=0,{}
    local function active()
        return atAH and selected==name and visible() and GetTime()<limit and not InCombatLockdown()
    end
    for _,entry in ipairs(list.display) do
        if not active() or attempts>=8 then break end
        local r=entry.record
        local q=D.book.quotes[D.identity(entry.link)]
        if r.name and not seen[r.name] and not entry.over and (not q or q.pass~=pass) and not notListed(scan,r) then
            seen[r.name]=true
            while active() and AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() do
                coroutine.yield(true)
            end
            if not active() then break end
            attempts=attempts+1
            D.lookupDetails[attempts]=r.name.." - no reply"
            local request={}
            nameRequest=request
            local ok,result=pcall(AH.SendBrowseQuery,{searchString=r.name,sorts={},filters={},itemClassFilters={}})
            if not ok or result==false then
                D.lookupDetails[attempts]=r.name.." - rejected"
                nameRequest=nil
                break
            end
            local untilTime=GetTime()+1.2
            while active() and not request.ready and GetTime()<untilTime do coroutine.yield(true) end
            nameRequest=nil
            if not request.ready or not active() then break end
            local found=AH.GetBrowseResults() or {}
            D.lookupDetails[attempts]=r.name.." - "..#found.." rows"
            if #found==0 and AH.HasFullBrowseResults() then D.markMissing(r.id,r.name) end
            for _,row in ipairs(found) do
                local k=row.itemKey
                if k and k.itemID==r.id and row.minPrice and row.minPrice>0 then
                    local info=AH.GetItemKeyInfo(k)
                    D.lookupDetails[attempts]=("%s -> %s | level %s, suffix %s | %s x%s"):format(
                        r.name,info and info.itemName or "unknown",tostring(k.itemLevel),tostring(k.itemSuffix),
                        buyout(row.minPrice),tostring(row.totalQuantity))
                    record(k,row.minPrice,row.totalQuantity)
                end
            end
        end
    end
    return attempts
end

local function readListings(k,deadline)
    if not (AH.SendSearchQuery and AH.HasFullItemSearchResults and AH.GetItemSearchResultInfo
        and AH.GetNumItemSearchResults) then return end
    local function available()
        return atAH and visible() and GetTime()<deadline and not InCombatLockdown()
    end
    while available() and AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() do
        coroutine.yield(true)
    end
    if not available() then return end
    local request={key=k}
    detailRequest=request
    local ok,result=pcall(AH.SendSearchQuery,k,{},false)
    local untilTime=math.min(deadline,GetTime()+1.2)
    while ok and result~=false and request==detailRequest and available() and GetTime()<untilTime do
        if request.ready and AH.HasFullItemSearchResults(k) then
            detailRequest=nil
            local grouped={}
            for i=1,AH.GetNumItemSearchResults(k) do
                local info=AH.GetItemSearchResultInfo(k,i)
                local id,itemID=D.identity(info and info.itemLink)
                if itemID==k.itemID and info.buyoutAmount and info.buyoutAmount>0 then
                    local exact=D.displayKey(id)
                    local row=grouped[exact] or {link=info.itemLink,quantity=0,price=info.buyoutAmount}
                    row.price=math.min(row.price,info.buyoutAmount)
                    row.quantity=row.quantity+(info.quantity or 1)
                    grouped[exact]=row
                end
            end
            return grouped
        end
        coroutine.yield(true)
    end
    if request==detailRequest then detailRequest=nil end
end

D.browse=function(timedOut,slot)
    if not visible() or not atAH or liveBrowse or not (AH.GetBrowseResults and AH.SendBrowseQuery and AH.HasFullBrowseResults and AH.RequestMoreBrowseResults) then
        D.message("Gear search unavailable. Saved prices kept.")
        return
    end
    local name=slot and groupName(slot)
    local job={slot=slot}
    liveBrowse=job; D.live=slot and "slot" or true
    if slot then D.lastLookup=nil; D.lookupDetails={}; lastScan=nil; render(name) end
    -- Busy slots hold thousands of rows in pages. Keep reading while pages
    -- arrive, and give up only when the server goes quiet.
    local count,deadline=-1,GetTime()+(slot and 8 or 30)
    local latest=GetTime()+60
    local minLevel=slot and lowestLevel(name)
    local armor=slot and armorTypes(slot,name)
    local names
    local function readNames(snapshot)
        if names then return names end
        names={names={},ids={},minLevel=minLevel,armor=armor}
        for i,row in ipairs(snapshot) do
            local k=row.itemKey
            local info=k and AH.GetItemKeyInfo(k)
            if info and info.itemName then
                names.names[info.itemName]=true
                names.names[info.itemName:gsub(" %(%d+%)$","")]=true
            elseif k then names.ids[k.itemID]=true end
            if i%64==0 then coroutine.yield() end
        end
        return names
    end
    local function finish(note,complete)
        liveBrowse=nil; D.live=nil
        if not slot and D.run then
            D.run.browsed=job.updated or nil
            D.run.failed=not job.updated or nil
        end
        D.message(note)
        if job.updated and not slot then
            D.observeBrowse(nil,nil,D.run and D.run.quick)
        elseif job.updated and complete~=nil then
            local snapshot=AH.GetBrowseResults() or {}
            local lookups=0
            local function checked(pass,unresolved)
                listed[name]=complete and readNames(snapshot) or nil
                checkedPass[name],partialScan[name]=pass,not complete or unresolved
                if selected==name then first,selectedLink=1,nil end
                -- Quotes seen this pass are already dirty. Recheck prior winners
                -- too, including a complete search with zero results.
                for _,entry in ipairs(groups[name] or {}) do D.quoteChanged(D.identity(entry.link)) end
                local k=family(name)
                local delta=quotes[k] or {ids={},seen={}}
                quoteVersion=quoteVersion+1
                delta.version=quoteVersion
                -- If the first ranking is still building, some entries are
                -- not yet in groups and cannot be refreshed by ID.
                if not groups[name] or D.isRanking() then delta.rebuild=true end
                quotes[k]=delta
                lastScan={name=name,partial=partialScan[name],count=#snapshot,note=note,lookups=lookups}
            end
            local detailDeadline=math.min(deadline,GetTime()+2)
            D.observeBrowse(checked,snapshot,false,function(k)
                if not canMatter(name,k) then return {} end
                if complete and selected==name then return readListings(k,detailDeadline) end
            end,function(pass,unresolved,record)
                -- A finished scan already read every name. Only a cut-off one needs more searches.
                if not complete then lookups=retryNames(name,pass,record) end
            end)
        elseif slot and visible() then render(name) end
        D.wake()
    end
    local step
    step=function()
        if job~=liveBrowse then return end
        if slot and D.paused() then finish("Paused. Saved prices kept."); return end
        if D.paused() then deadline=GetTime()+30; C_Timer.After(.5,step); return end
        if not atAH or not visible() or InCombatLockdown() then finish("Gear search stopped"); return end
        if GetTime()>=deadline then
            finish(slot and ("Checking "..slotLabel(name).." upgrades by name...") or "AH timeout. Saved prices kept.",false)
            return
        end
        local ready=not AH.IsThrottledMessageSystemReady or AH.IsThrottledMessageSystemReady()
        if ready and not job.sent then
            -- A click searches the entire slot, even when the saved shortlist
            -- is small, filtered by price, or missing newly listed gear.
            job.sent=true
            local query={searchString="",sorts={},filters={},itemClassFilters=filtersFor(slot,armor)}
            if slot then query.minLevel,query.maxLevel=minLevel,UnitLevel("player") end
            local ok,result=pcall(AH.SendBrowseQuery,query)
            if not ok or result==false then finish("Gear search unavailable"); return end
        elseif job.changed then
            if AH.HasFullBrowseResults() then
                if armor and #(AH.GetBrowseResults() or {})==0 then
                    -- Never trust an empty reply to the narrow search on its own.
                    armor,minLevel=nil,nil
                    job.sent,job.changed,job.updated=false,false,nil
                    count,deadline=-1,GetTime()+8
                    C_Timer.After(.1,step)
                    return
                end
                if slot then finishedAt[slot]=GetTime() end
                finish(slot and ("Checking "..slotLabel(name).." prices...") or "Gear browse complete",true)
                return
            end
            if ready then
                local n=#(AH.GetBrowseResults() or {})
                if n~=count then
                    if n>count then deadline=slot and math.min(latest,GetTime()+8) or GetTime()+30 end
                    job.changed=false
                    count=n
                    if slot then D.message(("Scanning %s: %d results..."):format(slotLabel(name),n)) end
                    local ok,result=pcall(AH.RequestMoreBrowseResults)
                    if not ok or result==false then finish("Partial gear browse",false); return end
                end
            end
        end
        C_Timer.After(slot and .1 or .25,step)
    end
    D.message(slot and ("Scanning "..slotLabel(name).." auctions...") or timedOut and "Full scan delayed. Checking live gear prices..." or "Full scan cooldown. Checking live gear prices...")
    step()
end

-- Serialize slot requests against the shared AH browse buffer. Only the latest
-- click should start another query if a previous request is still finishing.
local pendingSlot
local function refreshSlot(slot)
    if not atAH or not visible() or (liveBrowse and liveBrowse.slot==slot) then
        pendingSlot=nil
        return
    end
    -- Wait for earlier AH work without a time limit. D.browse starts its own
    -- deadline once this slot's query can actually run. Cancel, closing the AH
    -- or picking another slot drops the request.
    local done=finishedAt[slot]
    if done and GetTime()-done<20 then
        D.message(("%s was checked %d seconds ago."):format(slotLabel(groupName(slot)),GetTime()-done))
        pendingSlot=nil
        return
    end
    local request={slot=slot}
    pendingSlot=request
    local function attempt()
        if pendingSlot~=request or not atAH or not visible() or selected~=groupName(slot) then return end
        local reason=D.error or InCombatLockdown() and "Leave combat, then click the slot again. Saved prices kept."
            or D.paused() and "Processing paused. Use /fqdb resume. Saved prices kept."
        if reason then
            pendingSlot=nil
            D.message(reason)
            return
        end
        if D.busy() or not D.loaded then
            if not request.waiting then D.message("Waiting for AH: "..slotLabel(groupName(slot))); request.waiting=true end
            C_Timer.After(.15,attempt)
            return
        end
        pendingSlot=nil
        D.clearCancel()
        D.browse(false,slot)
    end
    attempt()
end

local function dropBrowse()
    pendingSlot=nil;liveBrowse=nil;detailRequest=nil;nameRequest=nil;D.live=nil
end
-- A slot check or loading must not block AH Scan. Drop the check, wait for the
-- rest, then start.
local scanRequest
local function requestScan(rebuild)
    local request={}
    scanRequest=request
    local function attempt()
        if scanRequest~=request then return end
        if atAH and D.busy() and not D.paused() then
            if D.live=="slot" then dropBrowse(); render() end
            if not D.scanQueued then
                D.scanQueued=true
                D.message("AH Scan starts in a moment...")
            end
            C_Timer.After(.15,attempt)
            return
        end
        scanRequest,D.scanQueued=nil,nil
        D.start(rebuild)
    end
    attempt()
end
-- For the title bar, when it is not simply the gear you are wearing.
local function versus()
    local against,gone=G.comparison()
    return against and "  |cff9fd8ffcompared with your "..against..((gone or 0)>0 and " ("..gone.." missing)" or "").."|r" or ""
end
local function sync(returning)
    local f=G.shoppingFilters()
    if not f then return end
    profile:SetText(select(2,G.activePreset()) or G.title())
    window.TitleText:SetText("Forever QOL - Auction upgrades"..versus())
    if not returning or context~=comparisonKey() then
        selected=f.rememberSlot~=false and f.slot or "Head"
    end
    budget:SetText(tostring(f.gold))
    minimum:SetText(tostring(f.percent))
    sortButton:SetText(select(2,G.rankMode(f)))
    rank()
end
local function button(parent,title,x,y,width,click)
    local styled=ForeverQOLStyleButton
    local b
    if styled then
        b=CreateFrame("Button",nil,parent)
        styled(b,title=="AH Scan")
    else
        b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    end
    b:SetSize(width,23); b:SetPoint("TOPLEFT",x,y); b:SetText(title); b:SetScript("OnClick",click)
    return b
end
local function label(parent,x,y,width,style)
    local f=parent:CreateFontString(nil,"OVERLAY",style or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT",x,y); f:SetWidth(width); f:SetJustifyH("LEFT"); f:SetWordWrap(false)
    return f
end
local function field(x,title)
    label(window,x,-24,93):SetText(title)
    local box=CreateFrame("EditBox",nil,window,"InputBoxTemplate")
    box:SetPoint("TOPLEFT",x+3,-40); box:SetSize(61,22); box:SetAutoFocus(false)
    return box
end
local function choose(owner,choices,selectValue)
    ForeverQOLMenu(owner,function(_,root)
        for _,entry in ipairs(choices) do
            root:CreateButton(entry[2],function() selectValue(entry[1]); sync() end)
        end
    end)
end
local holder, tabLib, nativeTab, editor
local tabID="ForeverQOLUpgrades"
local function showWeights()
    if not editor then
        editor=CreateFrame("Frame",nil,window,"BackdropTemplate")
        editor:SetAllPoints(window)
        editor:SetFrameLevel(window:GetFrameLevel()+8)
        editor:EnableMouse(true)
        if ForeverQOLStylePanel then ForeverQOLStylePanel(editor) end
        label(editor,16,-18,250,"GameFontNormalLarge"):SetText("Stat weights")
        local fields={}
        local message=label(editor,16,-398,520)
        local cadenceLabel=label(editor,478,-53,174)
        cadenceLabel:SetText("Holy Light interval (sec)")
        local cadence=CreateFrame("EditBox",nil,editor,"InputBoxTemplate")
        cadence:SetPoint("TOPLEFT",660,-48); cadence:SetSize(50,22); cadence:SetAutoFocus(false)
        local selectProfile,preset,target,seal,hands
        local targetNames={world="Open world (60)",dungeon="Dungeon DPS (62)",raid="Raid DPS (63)"}
        local sealNames={righteousness="Righteousness",command="Command",neutral="No seal bias"}
        local shock=CreateFrame("Frame",nil,editor)
        shock:SetPoint("TOPLEFT",555,-85); shock:SetSize(184,285)
        local function capBox(y,title)
            label(shock,4,y,117):SetText(title)
            local box=CreateFrame("EditBox",nil,shock,"InputBoxTemplate")
            box:SetPoint("TOPLEFT",128,y+5); box:SetSize(47,22); box:SetAutoFocus(false)
            return box
        end
        local melee=capBox(-116,"Melee target %")
        local spell=capBox(-144,"Holy target %")
        label(shock,4,-172,180):SetText("Before talents. Blank resets.")
        label(shock,4,-190,180):SetText("No number = uncapped.")
        label(shock,4,-214,180):SetText("Seal weights are estimates.")
        local function load()
            editor.filters=G.shoppingFilters()
            local interval=G.holyLightInterval()
            cadence:SetShown(interval~=nil); cadenceLabel:SetShown(interval~=nil)
            cadence:SetText(tostring(interval or 0))
            selectProfile:SetText(G.shockadin() and "Shockadin DPS" or (G.title()))
            shock:SetShown(G.shockadin())
            if G.shockadin() then
                local f=editor.filters
                target:SetText(targetNames[f.target])
                seal:SetText(sealNames[f.seal])
                hands:SetText(f.twoOnly and "Two-handed only" or "All usable weapons")
                local m,s=G.hitTargets()
                melee:SetText(tostring(m or "")); spell:SetText(tostring(s or ""))
                melee.original,spell.original=melee:GetText(),spell:GetText()
            end
            local key,name=G.holyProfile()
            editor.holyKey=key
            preset:SetShown(key~=nil)
            preset:SetText(name or "")
            for _,field in ipairs(fields) do
                field.original=tostring(G.weight(field.key))
                field:SetText(field.original)
            end
            message:SetText("Edit weights for this profile, then click Save weights.")
        end
        local function save()
            if editor.filters~=G.shoppingFilters() or editor.holyKey~=G.holyProfile() then load(); return false end
            local interval=tonumber(cadence:GetText())
            if cadence:IsShown() and (not interval or interval~=interval or interval<0 or interval>3600) then
                message:SetText("Enter 0 to disable Holy Light or a cast interval up to 3600 seconds.")
                cadence:SetFocus(); return false
            end
            for _,field in ipairs(fields) do
                local v=tonumber(field:GetText())
                if not v or v~=v or math.abs(v)>10000 then
                    message:SetText("Enter a number between -10000 and 10000 for "..field.caption..".")
                    field:SetFocus(); return false
                end
            end
            if G.shockadin() then
                local f=editor.filters
                for _,box in ipairs({melee,spell}) do
                    local n=tonumber(box:GetText())
                    if box:GetText()~="" and (not n or n~=n or n<0 or n>100) then
                        message:SetText("Hit targets must be blank or 0 to 100 percent.")
                        box:SetFocus(); return false
                    end
                end
                local caps=f.caps[f.target] or {}
                f.caps[f.target]=caps
                if melee:GetText()~=melee.original then caps.melee=tonumber(melee:GetText()) end
                if spell:GetText()~=spell.original then caps.spell=tonumber(spell:GetText()) end
                melee:ClearFocus(); spell:ClearFocus()
            end
            for _,field in ipairs(fields) do
                if field:GetText()~=field.original then G.setWeight(field.key,tonumber(field:GetText())) end
                field:ClearFocus()
            end
            if cadence:IsShown() and editor.filters then editor.filters.holyLightSeconds=interval end
            G.invalidateItems()
            cadence:ClearFocus()
            load(); sync(); message:SetText("Weights saved. Auction upgrades recalculated.")
            return true
        end
        editor.updateProfile=function()
            if editor.filters~=G.shoppingFilters() or editor.holyKey~=G.holyProfile() then
                load()
            else
                -- Keep drafts, but refresh untouched talent-dependent defaults.
                for _,field in ipairs(fields) do
                    if field:GetText()==field.original then
                        field.original=tostring(G.weight(field.key))
                        field:SetText(field.original)
                    end
                end
            end
        end
        local function option(y,key,keys,names)
            local options={}
            for _,k in ipairs(keys) do options[#options+1]={k,names[k]} end
            return button(shock,"",0,y,184,function(self)
                choose(self,options,function(v)
                    if save() then editor.filters[key]=v; G.invalidateItems(); load() end
                end)
            end)
        end
        target=option(0,"target",{"world","dungeon","raid"},targetNames)
        seal=option(-30,"seal",{"righteousness","command","neutral"},sealNames)
        hands=button(shock,"",0,-60,184,function()
            if save() then editor.filters.twoOnly=not editor.filters.twoOnly; load(); sync() end
        end)
        button(editor,"Restore Defaults",555,-386,184,function()
            if editor.filters==G.shoppingFilters() and editor.holyKey==G.holyProfile() then G.reset() end
            load(); sync(); message:SetText("Restored this preset's weights.")
        end)
        cadence:SetScript("OnEnterPressed",save)
        selectProfile=button(editor,"Profile",12,-47,183,function(self)
            ForeverQOLMenu(self,function(_,root)
                for _,entry in ipairs(G.choices()) do
                    root:CreateButton(entry[2],function()
                        if save() then G.select(entry[1]); load(); sync() end
                    end)
                end
            end)
        end)
        preset=button(editor,"Holy preset",555,-85,184,function(self)
            ForeverQOLMenu(self,function(_,root)
                for _,entry in ipairs(G.holyChoices()) do
                    local key=entry[1]
                    root:CreateButton(entry[2],function()
                        if save() then G.selectHoly(key); load(); sync() end
                    end)
                end
            end)
        end)
        button(editor,"Save weights",201,-47,110,save)
        button(editor,"Back to upgrades",320,-47,145,function() if save() then editor:Hide() end end)
        local choices=G.statChoices()
        local perColumn=math.ceil(#choices/3)
        for i,entry in ipairs(choices) do
            local x=12+math.floor((i-1)/perColumn)*183
            local y=-89-((i-1)%perColumn)*24
            local caption=label(editor,x,y,123)
            caption:SetText(entry[2])
            local field=CreateFrame("EditBox",nil,editor,"InputBoxTemplate")
            field:SetPoint("TOPLEFT",x+127,y+5); field:SetSize(44,22); field:SetAutoFocus(false)
            field.key,field.caption=entry[1],entry[2]
            field:SetScript("OnEnterPressed",save)
            fields[i]=field
        end
        editor:SetScript("OnShow",load); editor:Hide()
    end
    editor:Show()
end
-- Solid fills stay sharp at fractional UI scales in both window modes.
local function surface(parent,x,y,width,height,r,g,b,layer)
    local t=parent:CreateTexture(nil,"BACKGROUND",nil,layer or 0)
    t:SetPoint("TOPLEFT",x,-y)
    t:SetSize(width,height)
    t:SetColorTexture(r,g,b,1)
    return t
end
local function decorate(frame)
    local base=surface(frame,4,21,1,1,.042,.052,.069,4)
    base:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-4,4)
    if base.SetGradient and CreateColor then
        base:SetColorTexture(1,1,1,1)
        base:SetGradient("VERTICAL",CreateColor(.033,.042,.058),CreateColor(.10,.126,.155))
    end
    frame.topRule=surface(frame,10,66,730,1,.43,.56,.69,5)
    frame.divider=surface(frame,392,71,1,357,.27,.37,.48,5)
    frame.bottomRule=surface(frame,10,429,730,1,.27,.37,.48,5)
end
local function card(frame,width,height)
    local face=surface(frame,0,0,width,height,.09,.111,.137,-2)
    if face.SetGradient and CreateColor then
        face:SetColorTexture(1,1,1,1)
        face:SetGradient("HORIZONTAL",CreateColor(.115,.145,.178),CreateColor(.074,.089,.113))
    end
    local active=surface(frame,0,0,width,height,.10,.24,.36,-1)
    frame.face=face
    frame.stripe=surface(frame,0,0,2,height,.45,.67,.83,0)
    frame:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    frame:GetHighlightTexture():SetColorTexture(.60,.83,1,.12)
    return active
end
local function build()
    window=CreateFrame("Frame","ForeverQOLUpgradeFinder",UIParent,"BasicFrameTemplate")
    decorate(window)
    window:SetSize(750,450); window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG"); window:SetToplevel(true)
    window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart",window.StartMoving); window:SetScript("OnDragStop",window.StopMovingOrSizing)
    window:SetClampedToScreen(true); window.TitleText:SetText("Forever QOL - Auction upgrades")
    profile=button(window,"Profile",12,-39,175,function(self) G.profileMenu(self,function() sync() end) end)
    sortButton=button(window,"Automatic",192,-39,142,function(self)
        local filters=G.shoppingFilters()
        if ForeverQOLMenu then
            choose(self,G.rankModes,function(v) filters.ranking=v end)
        else
            for i,option in ipairs(G.rankModes) do
                if option[1]==G.rankMode(filters) then
                    filters.ranking=G.rankModes[i%#G.rankModes+1][1]
                    sync()
                    break
                end
            end
        end
    end)
    button(window,"Stat weights",338,-39,98,showWeights)
    budget=field(445,"Max gold")
    minimum=field(524,"Min upgrade %")
    local buildButton=button(window,"AH Scan",672,-39,68,function()
        if D.scanning() or D.paused() then D.show(not D.panel:IsShown()); return end
        requestScan(IsShiftKeyDown())
        D.show(true)
    end)
    buildButton:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("AH Scan")
        GameTooltip:AddLine("Click: bulk price and quantity refresh for known gear.",1,1,1)
        GameTooltip:AddLine("Shift-click: rebuild the library and discover new gear.",1,.82,0)
        GameTooltip:AddLine("An empty library builds automatically.",.75,.8,.85)
        GameTooltip:AddLine("Keep the auction house open until capture finishes.",1,1,1)
        GameTooltip:AddLine("Saved items can finish processing outside the auction house.",1,1,1)
        GameTooltip:AddLine("/fqdb for diagnostics, pause, resume or retry.",1,.82,0)
        GameTooltip:Show()
    end)
    buildButton:SetScript("OnLeave",function() GameTooltip:Hide() end)
    local function apply()
        local g,m=tonumber(budget:GetText()),tonumber(minimum:GetText())
        if not g or not m or g<0 or m<0 or g>=math.huge or m>=math.huge then status:SetText("Enter a non-negative price and upgrade percentage."); return end
        local f=G.shoppingFilters(); f.gold,f.percent=g,m
        budget:ClearFocus(); minimum:ClearFocus(); sync()
    end
    local function remember(box,userInput)
        if not userInput then return end
        local value=tonumber(box:GetText())
        if not value or value<0 or value>=math.huge then return end
        local filters=G.shoppingFilters()
        filters[box==budget and "gold" or "percent"]=value
        local revision=(box.revision or 0)+1
        box.revision=revision
        C_Timer.After(.45,function()
            if box.revision==revision and filters==G.shoppingFilters() and window:IsVisible() then rank() end
        end)
    end
    budget:SetScript("OnTextChanged",remember)
    minimum:SetScript("OnTextChanged",remember)
    button(window,"Apply",607,-39,61,apply)
    budget:SetScript("OnEnterPressed",apply); minimum:SetScript("OnEnterPressed",apply)
    for i,slot in ipairs(slotOrder) do
        local tile=CreateFrame("Button",nil,window)
        tile.slot,tile.key=slot,groupName(slot)
        if GetInventorySlotInfo then
            local _,icon=GetInventorySlotInfo(slotArt[slot].."Slot")
            tile.emptyIcon=slot==18 and usesRelic() and "Interface\\PaperDoll\\UI-PaperDoll-Slot-Relic" or icon
        end
        tile:SetSize(187,40)
        tile:SetPoint("TOPLEFT",12+((i-1)%2)*190,-93-math.floor((i-1)/2)*42)
        tile.highlight=card(tile,187,40)
        tile.icon=tile:CreateTexture(nil,"ARTWORK")
        tile.icon:SetSize(34,34); tile.icon:SetPoint("LEFT",5,0)
        tile.icon:SetTexCoord(.06,.94,.06,.94)
        tile.caption=label(tile,44,-1,72,"GameFontNormalSmall")
        tile.caption:SetText(slotLabel(tile.key))
        tile.gain=label(tile,115,-1,68)
        tile.gain:SetJustifyH("RIGHT"); tile.gain:SetTextColor(.52,1,.62)
        tile.item=label(tile,44,-14,141)
        tile.price=label(tile,44,-27,141,"GameFontNormalSmall")
        tile:RegisterForClicks("LeftButtonUp","RightButtonUp")
        tile:SetScript("OnClick",function(self,mouse)
            if itemAction(self.best,mouse=="RightButton") then return end
            if D.show then D.show(false) end
            selected=self.key; G.shoppingFilters().slot=selected; first=1
            selectedLink=self.best and self.best.link
            if D.rankError then rank() elseif queued then queued(selected) end
            render()
            if mouse=="LeftButton" then refreshSlot(self.slot) end
        end)
        tile:SetScript("OnEnter",function(self)
            upgradeTooltip(self,self.best)
        end)
        tile:SetScript("OnLeave",function() GameTooltip:Hide() end)
        tiles[i]=tile
    end
    listView=CreateFrame("Frame",nil,window)
    listView:SetPoint("TOPLEFT",397,-93); listView:SetSize(343,307)
    local function move(amount)
        local index=math.max(1,math.min(first+amount,#results-#rows+1))
        if index~=first then first=index; render() end
    end
    local function wheel(_,delta) move(-delta) end
    listView:EnableMouseWheel(true)
    listView:SetScript("OnMouseWheel",wheel)
    label(window,12,-75,210,"GameFontNormal"):SetText("Best match per slot")
    button(window,"Dungeon gear",150,-68,108,function()
        if not atAH and window:GetParent()==UIParent then window:Hide() end
        ForeverQOLOpenDungeonUpgrades()
    end)
    summary=label(window,262,-76,123)
    summary:SetJustifyH("RIGHT"); summary:SetTextColor(.8,.76,.64)
    heading=label(window,397,-75,224,"GameFontNormal")
    local browse=button(window,"Sort: Ranked",624,-70,116,function(self)
        local function selectOrder(option)
            order=option
            self:SetText("Sort: "..option[2])
            first,selectedLink=1,nil
            rank()
        end
        if ForeverQOLMenu then
            ForeverQOLMenu(self,function(_,root)
                for _,option in ipairs(orders) do
                    root:CreateButton(option[2],function() selectOrder(option) end)
                end
                local f=G.shoppingFilters()
                root:CreateButton(f.over==false and "Show over budget" or "Hide over budget",function()
                    f.over=f.over==false
                    first,selectedLink=1,nil
                    rank()
                end)
            end)
        else
            for i,option in ipairs(orders) do
                if order==option then selectOrder(orders[i%#orders+1]); break end
            end
        end
    end)
    for i=1,7 do
        local row=CreateFrame("Button",nil,listView)
        row:SetPoint("TOPLEFT",0,-(i-1)*44); row:SetSize(343,43)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel",wheel)
        row.selection=card(row,343,43)
        row.icon=row:CreateTexture(nil,"ARTWORK"); row.icon:SetSize(34,34); row.icon:SetPoint("TOPLEFT",5,-4)
        row.icon:SetTexCoord(.06,.94,.06,.94)
        row.item=label(row,44,-2,295,"GameFontHighlight")
        row.price=label(row,44,-17,201,"GameFontNormalSmall")
        row.gain=label(row,245,-17,94)
        row.gain:SetJustifyH("RIGHT")
        row.gain:SetTextColor(.52,1,.52)
        row.stats=label(row,44,-31,165)
        row.tag=label(row,213,-31,126,"GameFontNormalSmall")
        row.tag:SetJustifyH("RIGHT")
        row:RegisterForClicks("LeftButtonUp","RightButtonUp")
        row:SetScript("OnClick",function(self,mouse)
            if not self.entry or itemAction(self.entry,mouse=="RightButton") then return end
            selectedLink=self.entry.link; render()
        end)
        row:SetScript("OnEnter",inspectRow)
        row:SetScript("OnLeave",function() GameTooltip:Hide() end)
        rows[i]=row
    end
    previous=button(window,"Previous",397,-406,82,function() move(-#rows) end)
    nextButton=button(window,"Next",484,-406,82,function() move(#rows) end)
    local help=label(window,397,-433,343); help:SetText("Click a slot to scan. Right-click an item to search.")
    status=label(window,12,-433,377)
    local setup=button(window,"Settings",569,-406,78,function() ForeverQOLOpenSettings("FQ Upgrades",1) end)
    local show=button(window,"Progress",650,-406,90,function() D.show(true) end)
    local normal={help,heading,listView,previous,nextButton,setup,show,browse}
    -- The AH host can be larger than the standalone dialog. Keep page size
    -- stable while distributing the spare height across both columns.
    local function place(obj,x,y)
        obj:ClearAllPoints()
        obj:SetPoint("TOPLEFT",x,-y)
    end
    local function fit(frame,active,w,h)
        frame:SetSize(w,h)
        frame.face:SetSize(w,h)
        frame.stripe:SetHeight(h)
        active:SetSize(w,h)
    end
    local function layout(_,width,height)
        local dx=math.max(0,math.floor(width-750))
        local dy=math.max(0,math.floor(height-450))
        window.topRule:SetWidth(730+dx)
        window.divider:SetHeight(357+dy)
        window.bottomRule:SetWidth(730+dx)
        place(window.bottomRule,10,429+dy)
        if D.placeScan then D.placeScan(730+dx,427+dy) end
        for i,tile in ipairs(tiles) do
            local n=math.floor((i-1)/2)
            local y=math.floor(n*dy/8)
            local extra=math.floor((n+1)*dy/8)-y
            place(tile,12+(i-1)%2*190,93+n*42+y)
            fit(tile,tile.highlight,187,40+extra)
            place(tile.caption,44,1+math.floor(extra/2))
            place(tile.gain,115,1+math.floor(extra/2))
            place(tile.item,44,14+math.floor(extra/2))
            place(tile.price,44,27+math.floor(extra/2))
        end
        listView:SetSize(343+dx,307+dy)
        for i,row in ipairs(rows) do
            local y=math.floor((i-1)*dy/#rows)
            local extra=math.floor(i*dy/#rows)-y
            local pad=math.floor(extra/2)
            place(row,0,(i-1)*44+y)
            fit(row,row.selection,343+dx,43+extra)
            place(row.icon,5,4+pad)
            place(row.item,44,2+pad)
            row.item:SetWidth(295+dx)
            place(row.price,44,17+pad)
            place(row.gain,245+dx,17+pad)
            place(row.stats,44,30+pad)
            row.stats:SetWidth((row.tag:GetText()=="" and 295 or 165)+dx)
            place(row.tag,213+dx,30+pad)
        end
        place(browse,624+dx,70)
        heading:SetWidth(224+dx)
        place(previous,397,406+dy)
        place(nextButton,484,406+dy)
        place(setup,569+dx,406+dy)
        place(show,650+dx,406+dy)
        place(status,12,433+dy)
        place(help,397,433+dy)
        buildButton:SetWidth(68+dx)
    end
    D.scanMeter(window,listView,label)
    window:SetScript("OnSizeChanged",layout)
    layout(window,window:GetWidth(),window:GetHeight())
    D.redraw=render
    D.dashboard(window,button,label,buildButton,normal)
    window:SetScript("OnShow",function()
        local returning=parked
        if returning then
            parked=nil
            D.resumeRank()
        end
        sync(returning)
        -- The Buy tab uses the same search. Finish the scan it interrupted.
        local again=returning and resumeSlot
        resumeSlot=nil
        if again and selected==groupName(again) then refreshSlot(again) end
        if returning then
            if D.panel:IsShown() then D.show(false) end
        elseif D.needsAH() or D.panel:IsShown() then D.show(not not D.needsAH()) end
    end)
    window:SetScript("OnHide",function()
        -- Opening the tab hides and shows this window again, so keep an earlier value.
        local slot=liveBrowse and liveBrowse.slot or pendingSlot and pendingSlot.slot
        if atAH and slot then resumeSlot=slot end
        pendingSlot=nil
        gsSlots={}
        -- Visiting Buy is a tab switch, not the end of the AH session.
        if atAH and viewKey and D.options.enabled~=false then
            parked=true
            D.holdRank()
            if liveBrowse and D.run then D.run.interrupted=true end
            liveBrowse=nil; D.live=nil
            if editor then editor:Hide() end
            return
        end
        serial=serial+1
        D.cancel()
        -- Keep only the current character/profile context in memory. On the
        -- next open rank() validates gear, filters, price expiry and revision.
        results,queued,runningFilter={},nil,nil
        if D.options.enabled==false then forget() end
        D.stats.retained=0
        for _,list in pairs(groups) do D.stats.retained=D.stats.retained+#list end
        for _,tile in ipairs(tiles) do tile.best=nil end
        for _,row in ipairs(rows) do row.entry=nil end
        if liveBrowse and D.run then D.run.interrupted=true end
        liveBrowse=nil; D.live=nil
        if editor then editor:Hide() end
    end)
end
local function attachTab()
    if D.options.enabled==false or D.options.tab==false or holder or not AuctionHouseFrame then return end
    local ah=AuctionHouseFrame
    holder=CreateFrame("Frame",nil,ah)
    holder:SetPoint("TOPLEFT",ah,"TOPLEFT",5,-28)
    holder:SetPoint("BOTTOMRIGHT",ah,"BOTTOMRIGHT",-5,28)
    holder:SetFrameLevel(ah:GetFrameLevel()+12)
    holder:Hide()
    holder:SetScript("OnShow",function()
        if D.options.enabled==false then holder:Hide(); return end
        if not window then build() end
        for i=#UISpecialFrames,1,-1 do
            if UISpecialFrames[i]=="ForeverQOLUpgradeFinder" then table.remove(UISpecialFrames,i) end
        end
        window:Hide(); window:SetToplevel(false)
        window:SetParent(holder); window:ClearAllPoints(); window:SetAllPoints(holder)
        window:SetFrameStrata(ah:GetFrameStrata()); window:SetFrameLevel(holder:GetFrameLevel()+1)
        window:SetMovable(false); window:RegisterForDrag()
        window.TitleText:Hide(); window.CloseButton:Hide(); window:Show()
    end)
    tabLib=LibStub and LibStub("LibAHTab-1-0",true)
    if tabLib then
        tabLib:CreateTab(tabID,holder,"FQ Upgrades","Forever QOL - Auction upgrades")
    else
        nativeTab=CreateFrame("Button",nil,ah,"AuctionHouseFrameDisplayModeTabTemplate")
        nativeTab:SetText("FQ Upgrades"); PanelTemplates_TabResize(nativeTab,16)
        nativeTab:SetPoint("TOPLEFT",ah.Tabs[#ah.Tabs],"TOPRIGHT",0,0)
        PanelTemplates_DeselectTab(nativeTab)
        nativeTab:SetScript("OnClick",function()
            holder:Show(); PanelTemplates_SelectTab(nativeTab)
            for _,tab in ipairs(ah.Tabs) do PanelTemplates_DeselectTab(tab) end
        end)
        hooksecurefunc(ah,"SetDisplayMode",function() holder:Hide(); PanelTemplates_DeselectTab(nativeTab) end)
    end
end
function ForeverQOLOpenUpgrades()
    if not G.shoppingFilters() then return end

    if D.options.enabled==false then ForeverQOLOpenSettings("FQ Upgrades"); return end
    if atAH and AuctionHouseFrame and D.options.tab~=false then
        attachTab()
        if tabLib then tabLib:SetSelected(tabID) else nativeTab:Click() end
        return
    end
    if not window then build() end
    if holder and window:GetParent()==holder then
        window:Hide(); window:SetParent(UIParent); window:ClearAllPoints()
        window:SetSize(750,450); window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG"); window:SetToplevel(true)
        window:SetMovable(true); window:RegisterForDrag("LeftButton"); window.TitleText:Show(); window.CloseButton:Show()
    end
    local listed=false
    for _,name in ipairs(UISpecialFrames) do if name=="ForeverQOLUpgradeFinder" then listed=true end end
    if not listed then table.insert(UISpecialFrames,"ForeverQOLUpgradeFinder") end
    if window:IsShown() then sync() else window:Show() end
end
function ForeverQOLOpenUpgradeWeights()
    ForeverQOLOpenUpgrades()
    if window and window:IsVisible() then showWeights() end
end
-- Shared with the dungeon window.
G.upgradeUI={label=label,button=button,card=card,decorate=decorate,groupName=groupName,slotLabel=slotLabel,gainText=gainText,
    statLine=statLine,itemLabel=itemLabel,slotOrder=slotOrder,heaviest=heaviest,versus=versus,
    guide=function()
        local f=G.shoppingFilters()
        return D.options.ofa~=false and f and f.bis~=false
    end}
SLASH_FOREVERQOLUPERROR1="/fquperror"
SlashCmdList.FOREVERQOLUPERROR=function()
    print(D.error or D.lastRankError or D.status())
    if D.lastLookup then print(D.lastLookup) end
    for _,line in ipairs(D.lookupDetails or {}) do print(line) end
end
SLASH_FOREVERQOLUPGRADES1="/fqupgrades"
SlashCmdList.FOREVERQOLUPGRADES=ForeverQOLOpenUpgrades
local inventoryPending=false
local function inventoryChanged(event)
    if event=="BANKFRAME_OPENED" then bankOpen=true end
    if event=="BANKFRAME_CLOSED" then bankOpen=false end
    if bankOpen then readBank() end
    inventoryRevision=inventoryRevision+1
    if inventoryPending or not visible() then return end
    inventoryPending=true
    C_Timer.After(.2,function()
        inventoryPending=false
        if visible() then rank() end
    end)
end
local inventoryEvents={BAG_UPDATE_DELAYED=true,BANKFRAME_OPENED=true,BANKFRAME_CLOSED=true,
    PLAYERBANKSLOTS_CHANGED=true,PLAYERBANKBAGSLOTS_CHANGED=true}
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
pcall(events.RegisterEvent,events,"ITEM_SEARCH_RESULTS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent",function(_,event,key)
    if inventoryEvents[event] then inventoryChanged(event); return end
    if event=="PLAYER_EQUIPMENT_CHANGED" then inventoryRevision=inventoryRevision+1 end
    if event=="AUCTION_HOUSE_SHOW" then
        atAH=true
        attachTab()
        if not holder and not AuctionHouseFrame then
            C_Timer.After(0,function() if atAH then attachTab() end end)
        end
        if window and window:GetParent()==UIParent and window:IsShown() then ForeverQOLOpenUpgrades() end
    elseif event=="AUCTION_HOUSE_CLOSED" then
        atAH=false; detailRequest=nil; nameRequest=nil; resumeSlot=nil; finishedAt={}
        scanRequest,D.scanQueued=nil,nil
        if holder then holder:Hide() end
        if parked then
            parked=nil
            serial=serial+1
            D.cancel()
            results,queued,runningFilter={},nil,nil
            for _,tile in ipairs(tiles) do tile.best=nil end
            for _,row in ipairs(rows) do row.entry=nil end
            D.stats.retained=0
            for _,list in pairs(groups) do D.stats.retained=D.stats.retained+#list end
        end
    elseif event=="ITEM_SEARCH_RESULTS_UPDATED" then
        local k=detailRequest and detailRequest.key
        if k and (key==k.itemID or type(key)=="table" and key.itemID==k.itemID and (key.itemSuffix or 0)==(k.itemSuffix or 0)
            and (key.itemLevel or 0)==(k.itemLevel or 0)) then
            detailRequest.ready=true
        end
    elseif event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if nameRequest then
            nameRequest.ready=true
        elseif liveBrowse then
            if liveBrowse.sent then liveBrowse.updated=true; liveBrowse.changed=true end
        elseif atAH then checkManualSearch(); D.observeBrowse() end
    elseif visible() then sync() end
end)
-- Some client builds reject legacy bank events. Keep AH initialization independent.
for event in pairs(inventoryEvents) do pcall(events.RegisterEvent,events,event) end
local refreshQueued=false
local function refreshVisible()
    G.invalidateItems()
    if not visible() then return end
    -- Multiple weights may be saved in one frame. Cancel immediately, but
    -- avoid restarting a large local rescore for duplicate talent events.
    if context and context~=comparisonKey() then
        serial=serial+1
        D.cancel()
        forget()
        queued,runningFilter=nil,nil
        render()
        report()
    end
    if refreshQueued then return end
    refreshQueued=true
    C_Timer.After(0,function()
        refreshQueued=false
        if visible() then
            if editor and editor:IsVisible() then editor.updateProfile() end
            sync()
        end
    end)
end
for _,method in ipairs({"refresh","setWeight","reset"}) do hooksecurefunc(G,method,refreshVisible) end

D.stopBrowse=function() scanRequest,D.scanQueued=nil,nil; dropBrowse() end
D.configure=function()
    if D.options.enabled==false then
        serial=serial+1
        D.cancel()
        forget()
        D.stopBrowse()
        if holder then holder:Hide() end
        if window then window:Hide() end
    elseif visible() then sync() end
end

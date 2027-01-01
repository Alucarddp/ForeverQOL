-- FQ Upgrades. Equipment is account-wide. Quotes are scoped to one auction market.
local G,AH=ForeverQOLScoring,C_AuctionHouse
local D={count=0,pending=0,revision=0,stats={frames=0,ms=0,peak=0,rows=0,dupes=0,reused=0,new=0,requests=0},
    indexes={location={},id={}}}
G.catalog=D
-- 0: seen while browsing, 1: seen in a scan, 2: old price or none.
-- nil: a finished search or complete scan did not find it, so nothing to buy.
-- An ambiguous or interrupted result never counts as missing.
function D.priceState(id,q,stamp,maxAge)
    if q and q.gone then return end
    local b=D.book
    local fresh,last=b.fresh,q and q.last or 0
    if fresh and (last<fresh or last==fresh and b.fullPass and (tonumber(q.pass) or 0)<b.fullPass) then
        local unread=b.freshMissing
        if unread and unread[tonumber(id:match("^item:(%d+)"))] then return 2 end
        return
    end
    if last<=0 or stamp-last>=maxAge then return 2 end
    return q.source=="browse" and 0 or 1
end
local db,book,build,world,paused
local clock=debugprofilestop
local S=D.stats
local worker=CreateFrame("Frame")
local jobs,requests={},{}
local P={}
D.options=P
D.unique,D.partial=0,0
-- The visible clock spans capture, indexing, ranking and follow-up passes.
-- Per-job start times remain separate for /fqdb diagnostics.
local function workStarted()
    if not D.workAt or D.workEnd then D.workAt=GetTime(); D.workEnd=nil end
end
local function begin()
    workStarted()
    S.rows,S.dupes,S.reused,S.missing=0,0,0,0
    D.lastPass=nil
    D.run={at=GetTime(),added=S.new,elapsed=0,found=0,duplicates=0,reused=0}
    D.note=nil
end
local function schedule(name,fn)
    if name~="rank" then jobs.size=nil; D.size=nil end
    if name=="size" then D.measured=0 end
    jobs[name]=coroutine.create(fn)
    worker:Show()
end
local yield=coroutine.yield
local function measure(key,start)
    S[key]=(S[key] or 0)+clock()-start
end
D.measure=measure
function D.message(text)
    D.note=text
    if D.onStatus then D.onStatus() end
end
local function market()
    return GetRealmName().." / "..(UnitFactionGroup("player") or "")
end
local function marketBook(name)
    local b=db.markets[name]
    if not b then b={quotes={}}; db.markets[name]=b end
    return b
end
-- Remove the viewer's level/spec and non-scaling instance serial. Keep gems,
-- enchant, suffix (including negative suffix seed), difficulty and bonus data.
local function identity(link)
    if type(link)~="string" then return end
    local item=link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|%s]+)$")
    if not item or not item:match("^item:[1-9]%d*") or item:find("[^%w%-:]",6) then return end
    if item:match("^item:%d+$") then return item,tonumber(item:sub(6)) end
    local parts={}
    for field in (item:sub(6)..":"):gmatch("([^:]*):") do parts[#parts+1]=field end
    local id=tonumber(parts[1])
    if not id or id<=0 then return end
    for i=2,10 do if parts[i]=="0" then parts[i]="" end end
    if (tonumber(parts[7]) or 0)>=0 and parts[8] then parts[8]="" end
    if parts[9] then parts[9]="" end
    if parts[10] then parts[10]="" end
    return "item:"..table.concat(parts,":"):gsub(":+$",""),id
end
D.identity=identity
-- Schema 2: common fields use Lua's dense array storage. Slots are append-only.
-- Each record remains self-contained. A shared metatable restores named access
-- after login without allocating a separate metatable per item.
local itemField={id=1,raw=2,link=3,name=4,slot=5,required=6,level=7,quality=8,
    vendor=9,bind=10,first=11,verified=12,build=13,parser=14,status=15,wearer=16}
local quoteField={price=1,first=2,last=3,source=4,pass=5,listings=6}
local itemMeta={__index=function(row,k)
    local n=itemField[k]
    if n then return rawget(row,n) end
    if k=="effects" or k=="requirements" then
        local line=rawget(row,k=="effects" and "_e" or "_r")
        if line then return {line} end
    end
    local base=db.base[rawget(row,1)]
    if base then return base[k] end
end}
local quoteMeta={__index=function(row,k)
    local n=quoteField[k]
    if n then return rawget(row,n) end
end,__newindex=function(row,k,v) rawset(row,quoteField[k] or k,v) end}
local function compactItem(r)
    if rawget(r,1) then return setmetatable(r,itemMeta) end
    local a={r.id,r.raw,r.link,r.name,r.slot,r.required,r.level,r.quality,
        r.vendor,r.bind,r.first,r.verified,r.build,r.parser,r.status,r.wearer}
    for k,v in pairs(r) do
        if not itemField[k] then
            if (k=="requirements" or k=="effects") and type(v)=="table" and type(v[1])=="string"
                and next(v)==1 and not next(v,1) then
                a[k=="effects" and "_e" or "_r"]=v[1]
            else a[k]=v end
        end
    end
    return setmetatable(a,itemMeta)
end
local function compactQuote(q)
    if rawget(q,1) or rawget(q,2) then return setmetatable(q,quoteMeta) end
    local a={q.price,q.first,q.last,q.source,q.pass,q.listings}
    for k,v in pairs(q) do if not quoteField[k] then a[k]=v end end
    return setmetatable(a,quoteMeta)
end
local function discardOldComparisons()
    for _,profile in pairs(ForeverQOLDB.scoringCharacters or {}) do
        if type(profile)=="table" and type(profile.shopping)=="table" then
            for _,filters in pairs(profile.shopping) do
                if type(filters)=="table" and type(filters.gearComparisons)=="table"
                    and filters.gearComparisons.version==1 then filters.gearComparisons=nil end
            end
        end
    end
end
local compatible={}
local function setupBuild()
    local version,number,_,interface=GetBuildInfo()
    local suffix="/"..GetLocale()
    local legacy=tostring(number)..suffix
    build=legacy
    compatible={[legacy]=true}
    if version and version~="" and tonumber(interface) and tonumber(interface)>0 then
        build=version.."/"..interface..suffix
        compatible[build]=true
        -- Old records contain only a build number and language.
        if version=="1.60.1" and tonumber(interface)==16001 then
            compatible["71346"..suffix]=true
            compatible["71427"..suffix]=true
        end
    end
end
local pages,owners,queued={},{},{}
local function valid(r)
    return type(r)=="table" and compatible[r.build] and r.parser==1 and type(r.raw)=="table"
        and type(r.raw.values)=="table" and type(r.slot)=="string" and type(r.required)=="number"
        and type(r.link)=="string" and type(r.id)=="number"
end
local function bucket(t,k,v)
    local list=t[k]
    if not list then list={}; t[k]=list end
    list[#list+1]=v
end
local function index(key,r)
    local ix=D.indexes
    local levels=ix.location[r.slot]
    if not levels then levels={}; ix.location[r.slot]=levels end
    bucket(levels,r.required,key)
    if not ix.id[r.id] then D.unique=D.unique+1 end
    if r.status=="partial" then D.partial=D.partial+1 end
    bucket(ix.id,r.id,key)
    D.count=D.count+1
end
local function enqueue(key,link,source,stamp)
    queued[key]=true
    if not db.pending[key] then
        db.pending[key]={link=link,first=stamp,source=source}
        D.pending=D.pending+1
    end
end
local function offer(b,link,price,stamp,source,pass,seen,knownOnly)
    if type(price)~="number" or price<=0 or price>=math.huge or type(stamp)~="number" or stamp<0 then return end
    local key
    if seen then
        key=seen.links[link]
        if not key then
            key=identity(link)
            if key and not seen[key] then seen.links[link]=key end
        end
    else key=identity(link) end
    if not key then return end
    -- The quick pass uses the page index without decoding the item library.
    if knownOnly and not owners[key] and not valid(rawget(db.items,key)) then return end
    local duplicate=seen and seen[key]
    if seen then seen[key]=true end
    if duplicate then S.dupes=S.dupes+1 end
    local q=b.quotes[key]
    if not q then if b==book then D.quotes=(D.quotes or 0)+1 end; q=compactQuote({first=stamp}); b.quotes[key]=q end
    q.first=math.min(q.first,stamp)
    if q.gone and stamp>=q.gone then q.gone=nil end
    if not q.last or stamp>=q.last then
        b.updated=math.max(b.updated or 0,stamp)
        if q.pass~=pass then
            q.last,q.price,q.source,q.pass=stamp,price,source,pass
            q.listings=source=="replicate" and 1 or nil
        else
            q.price=math.min(price,q.price)
            if q.listings then q.listings=q.listings+1 end
        end
    end
    if not duplicate then
        if seen then D.run.found=D.run.found+1 end
        if owners[key] or valid(db.items[key]) then S.reused=S.reused+1
        else enqueue(key,link,source,stamp) end
    end
    return q,key
end
-- Remember that a listing was looked for and not found. The price history stays,
-- and the next listing clears the mark.
function D.markGone(key,stamp)
    local q=book.quotes[key]
    if not q then
        D.quotes=(D.quotes or 0)+1
        q=compactQuote({first=stamp,last=0})
        book.quotes[key]=q
    end
    q.gone=stamp
end
function D.markMissing(id,name)
    local stamp=time()
    for _,key in ipairs(D.indexes.id[id] or {}) do
        local r=db.items[key]
        if r and r.name==name then
            D.markGone(key,stamp)
            if D.quoteChanged then D.quoteChanged(key) end
        end
    end
end
local function nextPass()
    db.sequence=(db.sequence or 0)+1
    return db.sequence
end
local function request(id)
    if D.pass and D.pass.attempt>1 and D.pass.sent[id] then return end
    if not requests[id] or GetTime()-requests[id]>15 then
        requests[id]=GetTime()
        if D.pass then D.pass.sent[id]=true end
        if C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(id)
            S.requests=S.requests+1
        end
    end
end
D.request=request
local function parseOne(key,job)
    local t=clock()
    local name,link,quality,level,required,kind,subtype,_,slot,icon,vendor,classID,subID,bind=C_Item.GetItemInfo(job.link)
    measure("info",t)
    local _,id=identity(job.link)
    if not id then return true end
    if not name or not link or not slot or not required then request(id); return nil,"info" end
    if slot=="" then return true end
    -- A base link returned while the variant is loading cannot verify that variant.
    if identity(link)~=key then request(id); return nil,"variant" end
    local r={id=id,name=name,link=link,quality=quality,level=level,required=required,slot=slot,
        kind=kind,subtype=subtype,icon=icon,vendor=vendor,classID=classID,subID=subID,bind=bind,
        first=job.first,verified=time(),build=build,parser=1,source=job.source}
    t=clock()
    local raw,red=G.captureEquipment(link,r)
    measure("parse",t)
    if not raw then request(id); return nil,"stats" end
    r.raw=raw
    r.status=raw.partial and "partial" or "complete"
    -- Only cache a positive check for its actual wearer. Never export red text
    -- as a global restriction on all other characters.
    if not red and C_Item.IsEquippableItem(link) then r.wearer=UnitGUID("player") end
    -- Share classification fields only when equal. Keep per-variant overrides.
    local common=db.base[id]
    if not common or not compatible[common.build] then
        common={kind=kind,subtype=subtype,classID=classID,subID=subID,icon=icon,build=build}
        db.base[id]=common
    end
    for k,v in pairs(common) do if k~="build" and r[k]==v then r[k]=nil end end
    r=compactItem(r)
    db.items[key]=r
    index(key,r)
    S.new=S.new+1; db.updated=time()
    return true
end
-- Publish small, useful previews without restarting work for each item.
local function publish()
    D.revision=D.revision+1
    if D.changed then D.changed() end
end
local deferred,resume={},false
local function process(all,keepMessage)
    if D.pending==0 or D.cancelled or (not all and not resume and not next(queued)) then return end
    if not D.run or D.run.done then begin() end
    if jobs.items then D.more=true; return end
    schedule("items",function()
        local work,count={},0
        local candidates=queued
        queued={}
        local backlog=resume and deferred
        if resume or all then deferred,resume={},false end
        local function collect(list,recent)
            local n,stamp,age=0,time(),(P.hours or 8)*3600
            for key in pairs(list) do
                local job,q=db.pending[key],book.quotes[key]
                if job and not work[key] and (not recent or
                    (q and job.tried~=q.last and (D.priceState(key,q,stamp,age) or 2)<2)) then
                    work[key]=true
                    count=count+1
                end
                n=n+1
                if n%128==0 then yield() end
            end
        end
        collect(all and db.pending or candidates)
        if backlog and not all then collect(backlog,true) end
        if count==0 then return end
        local sent={}
        local published,deadline=D.count,GetTime()+6
        local bulk=false
        local function publishBatch()
            if bulk then publish()
            elseif D.changed then D.changed() end
            bulk=false
        end
        for attempt=1,3 do
            local pass={sent=sent,attempt=attempt,total=count,checked=0,info=0,variant=0,stats=0,errors=0}
            D.pass=pass
            local key=next(work)
            while key do
                local job=db.pending[key]
                local after=next(work,key)
                local quote=book.quotes[key]
                job.tried=quote and quote.last
                local ok,done,reason=true,valid(db.items[key])
                if not done then
                    local before=D.count
                    ok,done,reason=pcall(parseOne,key,job)
                    if D.count~=before then
                        if D.quoteChanged then D.quoteChanged(key)
                        else bulk=true end
                    end
                end
                if not ok then
                    pass.errors=pass.errors+1
                    D.lastItemError=tostring(done)
                elseif done then
                    db.pending[key]=nil
                    work[key]=nil
                    count=count-1
                    D.pending=D.pending-1
                else
                    reason=reason or "info"
                    pass[reason]=pass[reason]+1
                end
                pass.checked=pass.checked+1
                if D.count>published and not jobs.rank and
                    ((published==0 and D.count>=256) or (D.count-published>=math.max(1024,math.floor(published/2)) and GetTime()>=deadline)) then
                    published,deadline=D.count,GetTime()+6
                    publishBatch()
                end
                key=after
                yield()
            end
            if published~=D.count then
                published=D.count
                publishBatch()
            end
            if count==0 then break end
            if attempt<3 then
                pass.waiting=true
                local untilTime=GetTime()+attempt*2
                repeat yield(true) until GetTime()>=untilTime
            end
        end
        D.pass.sent=nil
        D.lastPass,D.pass=D.pass,nil
        if not keepMessage then
            D.message(D.pending>0 and "Ready. /fqdb for missing details or /fqdb retry." or "Ready. Right-click an item to check listings.")
        end
    end)
end
-- Existing gear gets the first ranking pass. Never make login or a price
-- lookup retry the entire backlog. Retry recent links once per observation.
function D.resumePending()
    if not D.loaded or not next(deferred) or D.cancelled or P.enabled==false or paused then return end
    if P.background==false and not D.atAH() then return end
    resume=true
    process()
end
local function import()
    D.loadStage,D.loadedRows="Importing saved gear",0
    local old=ForeverQOLDB
    if not db.legacyImported then
        for name,snap in pairs(type(old.auctionSnapshots)=="table" and old.auctionSnapshots or {}) do
            if type(snap)=="table" and type(snap.offers)=="table" then
                local b,pass=marketBook(name),nextPass()
                if type(snap.fresh)=="number" then b.fresh=math.max(b.fresh or 0,snap.fresh) end
                for link,p in pairs(snap.offers) do
                    D.loadedRows=D.loadedRows+1
                    offer(b,link,p,tonumber(snap.observed) or tonumber(snap.fresh) or 0,"previous",pass)
                    yield()
                end
            end
        end
        for name,quotes in pairs(type(old.auctionBrowseQuotes)=="table" and old.auctionBrowseQuotes or {}) do
            if type(quotes)=="table" then
                for _,q in pairs(quotes) do
                    D.loadedRows=D.loadedRows+1
                    if type(q)=="table" then offer(marketBook(name),q.link,q.price,q.observed,"browse",nextPass()) end
                    yield()
                end
            end
        end
        db.legacyImported=true
    end
    -- Read only the installed 0.18 compact schema. SavedScan() mutates their DB.
    local cu=P.cheap~=false and CheapUpgrades
    local metadata=C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local version=cu and metadata and metadata("CheapUpgrades","Version")
    local scans=cu and type(cu.db)=="table" and cu.db.scans
    if type(scans)=="table" and type(version)=="string" and version:match("^0%.18%.") and cu.History and cu.History.RealmKey then
        local ok,k=pcall(cu.History.RealmKey)
        local snap=ok and scans[k]
        if type(snap)=="table" and type(snap.time)=="number" and snap.time>(book.cheap or 0)
            and snap.time<=time() and type(snap.items)=="table" then
            local pass=nextPass()
            D.loadStage,D.loadedRows="Importing Cheap Upgrades",0
            for _,row in ipairs(snap.items) do
                D.loadedRows=D.loadedRows+1
                if type(row)=="string" then
                    local link,p=row:match("^(item:[^#]+)#(%d+)$")
                    offer(book,link,tonumber(p),snap.time,"Cheap Upgrades",pass)
                end
                yield()
            end
            book.cheap=snap.time
        end
    end
end
function D.wake() worker:Show() end
local codec=G.equipmentCodec
local native,encode,decode=codec.native,codec.encode,codec.decode
local chunks,metadata=codec.chunks,codec.metadata
local function savePages()
    local probe=decode(encode({[1]=1,[16]=16,flag=true}))
    assert(probe[1]==1 and probe[16]==16 and probe.flag,"Unsupported mixed equipment fields")
    local out={packed=codec.compress and 3 or 2,build=build,pages={},markets={},base=chunks(db.base),pending=chunks(db.pending),
        meta=metadata(db,{base=true,pending=true,markets=true,items=true})}
    for name,b in pairs(db.markets) do
        out.markets[name]={meta=metadata(b,{quotes=true}),quotes=chunks(b.quotes)}
    end
    for _,page in ipairs(pages) do out.pages[#out.pages+1]=page end
    -- Raw keys are additions since loading. Group by slot and recent price
    -- so shopping for one slot need not open historical or unrelated gear.
    local batches={}
    -- New items by slot and level, in the order the next session will list them.
    local order={}
    local function flush(batch)
        if #batch.keys==0 then return end
        for _,k in ipairs(batch.keys) do bucket(order,k[3].."/"..k[4],k[1]) end
        out.pages[#out.pages+1]={index=encode(batch.keys),data=encode(batch.rows)}
        batch.rows,batch.keys={},{}
    end
    local stamp=time()
    local age=(P.hours or 8)*3600
    for key,r in pairs(db.items) do
        if not valid(r) then
            out.other=out.other or {}
            out.other[key]=r
        else
            local state=D.priceState(key,book.quotes[key],stamp,age)
            local group=r.slot..((state and state<2) and ":active" or ":history")
            local batch=batches[group] or {keys={},rows={}}
            batches[group]=batch
            batch.keys[#batch.keys+1]={key,r.id,r.slot,r.required,r.status=="partial"}
            batch.rows[key]=r
            if #batch.keys==128 then flush(batch) end
        end
    end
    for _,batch in pairs(batches) do flush(batch) end
    if out.other then out.other=chunks(out.other) end
    return out,order
end
local function pageLookup(_,key)
    local page=owners[key]
    if not page then return end
    local rows=decode(page.data)
    for id,r in pairs(rows) do
        assert(owners[id]==page,"Equipment page index mismatch")
        r=compactItem(r)
        assert(valid(r),"Invalid equipment page record")
        rows[id]=r
    end
    assert(rows[key],"Equipment record missing")
    -- Publish only after validating the entire page. Retain each compact
    -- record directly so the temporary key-to-record map can be collected.
    for id,r in pairs(rows) do owners[id]=r end
    D.openPages=D.openPages+1
    return rows[key]
end
local function lookup(t,k)
    local owner=owners[k]
    if not owner then return end
    -- Compact rows have a numeric item ID at field 1. Encoded pages do not.
    if rawget(owner,1) then return owner end
    return pageLookup(t,k)
end
local function openPages(saved)
    assert(native,"Native equipment decoder unavailable. Saved data preserved.")
    setupBuild()
    local root=metadata(saved.meta,{})
    root.items,root.markets,root.base,root.pending={},{},{},{}
    local total=#saved.pages+#saved.pending+#saved.base+#(saved.other or {})
    for _,b in pairs(saved.markets) do total=total+#b.quotes end
    D.blockCount,D.loadedRows,D.openPages=total,0,0
    local function step()
        D.loadedRows=D.loadedRows+1
        yield()
    end
    local function restore(target,blocks,quotes)
        local count=0
        for _,data in ipairs(blocks) do
            for k,v in pairs(decode(data)) do
                count=count+1
                target[k]=quotes and compactQuote(v) or v
            end
            step()
        end
        return count
    end
    D.loadStage="Opening prices"
    for name,b in pairs(saved.markets) do
        local marketData=metadata(b.meta,{})
        marketData.quotes={}
        root.markets[name]=marketData
        local count=restore(marketData.quotes,b.quotes,true)
        if name==market() then D.quotes=count end
    end
    restore(root.base,saved.base)
    restore(root.pending,saved.pending)
    restore(root.items,saved.other or {})
    D.loadStage="Opening slot indexes"
    if compatible[saved.build] then
        pages=saved.pages
        local row={}
        for _,page in ipairs(pages) do
            for _,record in ipairs(decode(page.index)) do
                local key=record[1]
                assert(not owners[key] and not root.items[key],"Duplicate equipment key")
                owners[key]=page
                row.id,row.slot,row.required=record[2],record[3],record[4]
                row.status=record[5] and "partial" or "complete"
                index(key,row)
                root.pending[key]=nil
            end
            step()
        end
        setmetatable(root.items,{__index=lookup})
        -- Items from saved pages keep their place in these lists every session.
        D.paged={}
        for location,levels in pairs(D.indexes.location) do
            for required,list in pairs(levels) do D.paged[location.."/"..required]=#list end
        end
    else
        -- A client/locale change must pass through the normal build checks.
        for _,page in ipairs(saved.pages) do
            for k,r in pairs(decode(page.data)) do root.items[k]=r end
            step()
        end
    end
    D.blockCount=nil
    return root
end
-- Pages saved by an older version are compressed one at a time while playing. A
-- page that cannot be compressed stays as it is and keeps working.
local function compact()
    if not codec.compress then return end
    local todo={}
    for _,page in ipairs(pages) do
        if #page.data>=256 and not codec.packed(page.data) then todo[#todo+1]=page end
    end
    if #todo==0 then return end
    schedule("compact",function()
        for _,page in ipairs(todo) do
            page.data=codec.squeeze(page.data)
            page.index=codec.squeeze(page.index)
            yield()
        end
    end)
end
local function init(decoded,paged)
    if db or D.error or (jobs.load and not decoded) then return end
    P=ForeverQOLDB.upgradeOptions or {}
    ForeverQOLDB.upgradeOptions=P
    D.options=P
    paused=P.paused
    D.cancelled=P.cancelled
    begin()
    local saved=decoded or ForeverQOLDB.equipmentLibrary
    if not decoded and type(saved)=="table" and (saved.packed==2 or saved.packed==3) then
        schedule("load",function() init(openPages(saved),true) end)
        return
    end
    if not decoded and type(saved)=="table" and saved.packed==1 then
        D.loadStage,D.loadedRows,D.blockCount=native and "Converting legacy gear" or "Opening equipment blocks",0,#saved.blocks
        schedule("load",function()
            local restored=codec.unpackLegacy(saved,D)
            D.blockCount=nil
            init(restored)
        end)
        return
    end
    if saved and (type(saved)~="table" or (saved.schema~=1 and saved.schema~=2) or type(saved.items)~="table"
        or type(saved.pending)~="table" or type(saved.markets)~="table") then
        D.error="Incompatible equipment database. Original preserved."; D.message(D.error); return
    end
    db=saved or {schema=1,items={},pending={},markets={}}
    db.schema=2
    discardOldComparisons()
    db.base=db.base or {}
    setupBuild()
    book=marketBook(market())
    -- The scans of the first versions are in the library since an earlier session.
    if db.legacyImported and paged then ForeverQOLDB.auctionSnapshots,ForeverQOLDB.auctionBrowseQuotes=nil,nil end
    D.library=db
    D.records=db.items
    D.book=book
    schedule("load",function()
        D.loadStage,D.loadedRows="Indexing prices",0
        for _,marketData in pairs(paged and {} or db.markets) do
            for key,q in pairs(marketData.quotes) do
                marketData.quotes[key]=compactQuote(q)
                D.loadedRows=D.loadedRows+1
                if marketData==book then D.quotes=(D.quotes or 0)+1 end
                if D.loadedRows%16==0 then yield() end
            end
        end
        D.loadStage,D.loadedRows="Counting pending records",0
        local stamp,age=time(),(P.hours or 8)*3600
        for key,job in pairs(db.pending) do
            local q=book.quotes[key]
            if q and q.last and job.tried~=q.last and (D.priceState(key,q,stamp,age) or 2)<2 then
                deferred[key]=true
            end
            D.loadedRows=D.loadedRows+1
            D.pending=D.pending+1
            if D.pending%128==0 then yield() end
        end
        D.loadStage,D.loadedRows="Indexing equipment",0
        for key,r in pairs(db.items) do
            D.loadedRows=D.loadedRows+1
            if type(r)=="table" and (rawget(r,1) or r.id) then
                r=compactItem(r)
                db.items[key]=r
            end
            if valid(r) then
                r[itemField.build]=build
                local base=db.base[r.id]
                if base and compatible[base.build] then base.build=build end
                -- An older client may already have queued this saved record.
                if db.pending[key] then db.pending[key]=nil; D.pending=D.pending-1 end
                index(key,r)
            elseif type(r)=="table" then enqueue(key,r.link or key,r.source,r.first) end
            if D.loadedRows%8==0 then yield() end
        end
        D.loaded=true
        D.openTime=GetTime()-D.workAt
        if D.changed then D.changed() end
        local prior=db.sequence
        import()
        if D.count==0 then D.resumePending() end
        process()
        if prior~=db.sequence then
            D.revision=D.revision+1
            if D.changed then D.changed() end
        end
        compact()
    end)
end

local active,waiting,open,session,consumed,follow,quickSnapshot
local readingSlot
local function rowCount()
    return AH and AH.GetNumReplicateItems and AH.GetNumReplicateItems() or 0
end
local function changed()
    D.revision=D.revision+1
    if D.changed then D.changed() end
    process()
end
local function capture(total,stamp,source)
    if active or not open or total<=0 or not db then return end
    waiting=nil
    D.run.failed,D.run.done,D.run.browsed,D.run.interrupted=nil,nil,nil,nil
    workStarted()
    active=true
    S.dupes,S.reused,S.missing,S.rows=0,0,0,0
    local pass,seen,locations,missing=nextPass(),{links={}},{},{}
    local quick=D.run.quick
    local known=D.indexes.id
    D.run.partial=source~="replicate"
    D.run.receiving=nil
    D.run.total=total
    D.progress={rows=0,total=total,at=GetTime()}
    D.message(quick and "Refreshing known gear prices" or "Rebuilding equipment library")
    schedule("capture",function()
        local lastLinks,quotes={},{}
        local function take(i,id,price)
            if quick then
                if not known[id] then return true end
            else
                local loc=locations[id]
                if loc==nil then
                    loc=select(4,C_Item.GetItemInfoInstant(id))
                    locations[id]=loc
                end
                if loc=="" then return true end
            end
            local link=AH.GetReplicateItemLink(i)
            if link then
                local q=quotes[id]
                if q and lastLinks[id]==link and q.pass==pass then
                    if price<q.price then q.price=price end
                    if q.listings then q.listings=q.listings+1 end
                    S.dupes=S.dupes+1
                else
                    quotes[id]=offer(book,link,price,stamp,source,pass,seen,quick)
                    lastLinks[id]=link
                end
                return true
            end
            if not quick then request(id) end
        end
        local batch=quick and 64 or 8
        for i=0,total-1 do
            local _,_,count,_,_,_,_,_,_,price,_,_,_,_,_,_,id=AH.GetReplicateItemInfo(i)
            if id and (count or 1)<=1 and price and price>0 and not take(i,id,price) then
                missing[#missing+1]={i,id,price}
            end
            S.rows=S.rows+1
            D.progress.rows=i+1
            if i%batch==batch-1 then yield() end
        end
        for attempt=1,(quick and 0 or 3) do
            if #missing==0 then break end
            D.message("Waiting for "..#missing.." auction links")
            local when=GetTime()+1
            repeat yield(true) until GetTime()>=when
            local retry={}
            for _,row in ipairs(missing) do
                if not take(unpack(row)) then retry[#retry+1]=row end
                yield()
            end
            missing=retry
        end
        S.missing=#missing
        D.run.captured=true; D.run.missing=#missing
        active=nil
        consumed=total
        quickSnapshot=quick and {rows=total,stamp=stamp,source=source} or nil
        D.progress=nil
        if source=="replicate" and total>0 and #missing<=500 then
            -- A few unreadable rows only leave doubt about those item IDs.
            local unread
            for _,row in ipairs(missing) do unread=unread or {}; unread[row[2]]=true end
            book.fresh,book.fullPass,book.freshMissing=stamp,pass,unread
        end
        book.captured=time()
        if quick then
            D.message(("Updated %d gear prices | %d missing links"):format(D.run.found,#missing))
            publish()
        else
            D.message(("Captured %d rows | %d missing links | %d queued"):format(total,#missing,D.pending))
            publish()
            process(true)
        end
    end)
end
function D.start(rebuild)
    if D.busy() or P.enabled==false or D.paused() then return end
    if not D.loaded or not db or D.error or not open or not world or InCombatLockdown() then
        D.message(D.error or "Build at the auction house out of combat, one request at a time.")
        return
    end
    if not AH or not AH.GetReplicateItemInfo or not AH.GetReplicateItemLink or not AH.ReplicateItems then
        D.message("Auction replication unavailable"); return
    end
    begin(); follow=follow=="late" and "late" or nil; D.cancelled=nil; P.cancelled=nil
    -- A first install has no price index yet. Seed it with the full build.
    D.run.quick=not rebuild and D.count>0
    D.run.rebuild=not D.run.quick
    local scanner=P.auctionator~=false and Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef
    local last=Auctionator and Auctionator.SavedState and Auctionator.SavedState.TimeOfLastReplicateScan
    local rows=rowCount()
    local recent=math.max(tonumber(last) or 0,book.fresh or 0,book.request or 0)
    D.cooldown=recent
    -- A price-only pass left the server snapshot intact. Shift-click can
    -- discover new variants from those same rows during the cooldown.
    if rebuild and quickSnapshot and rows==quickSnapshot.rows and time()-recent<900 then
        follow=true
        capture(rows,quickSnapshot.stamp,quickSnapshot.source)
        return
    end
    if rows>0 and consumed~=rows and not follow and not (scanner and scanner.inProgress and not session) then
        follow=true
        capture(rows,session or 0,session and "replicate" or "cached")
        return
    end
    if not (scanner and scanner.inProgress) and time()-recent<900 then
        if D.run.rebuild then process(true)
        elseif book.fresh and time()-book.fresh<900 then
            -- Everything was just read. Browsing it all again is slow and adds nothing.
            D.message("Prices are already up to date. Click a slot to double-check it.")
            return
        end
        if D.browse then D.browse() else D.message("Full scan cooldown. Using local gear.") end
        return
    end
    if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
        D.run.failed=true; D.message("Auction house busy. Try AH Scan again shortly."); return
    end
    follow=true
    waiting={prior=rows,deadline=GetTime()+30}
    if not (scanner and scanner.inProgress) then
        local ok
        if scanner and scanner.CanInitiate and scanner.InitiateScan and scanner:CanInitiate() then
            ok=pcall(scanner.InitiateScan,scanner)
        else ok=pcall(AH.ReplicateItems) end
        if not ok then follow=nil; D.run.failed=true; waiting=nil; D.message("Scan rejected. Local gear preserved."); return end
        book.request=time()
    end
    D.message("Waiting for auction data (30s timeout)")
    worker:Show()
end
function D.rank(fn)
    workStarted()
    S.rankStart,S.rankFrames=GetTime(),0
    schedule("rank",fn)
end
-- Keep the scoring cursor while the Buy tab owns the screen. Browse and
-- capture jobs continue using the same worker independently.
local heldRank
function D.holdRank()
    if jobs.rank then heldRank,jobs.rank=jobs.rank,nil end
end
function D.resumeRank()
    if heldRank then jobs.rank,heldRank=heldRank,nil; worker:Show() end
end
function D.cancel() jobs.rank=nil; heldRank=nil; D.ranking=nil; D.rankRetry=nil end
function D.isRanking() return jobs.rank~=nil end
function D.status()
    local p=D.progress
    if D.error then return D.error end
    if D.backgroundHold then return "Local processing paused. Resume with /fqdb resume." end
    if paused then return "Processing paused. Use /fqdb resume." end
    if D.blockCount then return ("%s %d%%"):format(D.loadStage,100*D.loadedRows/math.max(1,D.blockCount)) end
    if not D.loaded then return "Loading equipment library..." end
    if P.combat~=false and InCombatLockdown() and (active or jobs.items or jobs.rank) then return "Processing paused during combat" end
    local line
    if p and p.rows==p.total then line=D.note
    elseif p then line=("AH %d/%d | %d duplicates | %ds"):format(p.rows,p.total,S.dupes,GetTime()-p.at)
    elseif waiting then line=D.run.receiving and D.stage() or D.note
    elseif jobs.load then line="Importing saved gear"
    elseif D.pass then
        local v=D.pass
        line=("Pass %d/3  %d/%d"):format(v.attempt,v.checked,v.total)
        if v.waiting then line=line.."  Waiting to retry" end
    elseif jobs.items then line="Processing saved gear"
    else line=D.note or "Right-click an item to verify its price." end
    if D.ranking and jobs.rank then
        local r=D.ranking
        local label=(r.sorting and "Sorting " or "Scoring ")..(r.slot or "gear")..(" %d/%d"):format(r.checked,r.total)
        line=D.pass and (line.." | "..label) or label
    end
    if D.count==0 and D.pending==0 and not active and not waiting and not jobs.load then
        return D.note or "No equipment yet. Open the auction house and choose AH Scan."
    end
    return ("%d gear | %d pending | %s"):format(D.count,D.pending,line)
end
local function stopCapture()
    if waiting or active then
        waiting,active,jobs.capture,D.progress=nil,nil,nil,nil
        D.run.interrupted=true
        D.message("Capture interrupted. Saved links retained.")
        changed()
    end
end
local function handle(_,event)
    if event=="PLAYER_LOGOUT" then
        -- Keep the original save intact through interrupted loads and errors.
        if db and D.loaded then
            local ok,result,order=false,nil,nil
            if native then ok,result,order=pcall(savePages) end
            if ok then
                ForeverQOLDB.equipmentLibrary=result
                if D.saved then
                    local fine,problem=pcall(D.saved,order)
                    if not fine then geterrorhandler()("Upgrade memory was not saved. "..tostring(problem)) end
                end
            elseif #pages==0 then ForeverQOLDB.equipmentLibrary=codec.packLegacy(db)
            else geterrorhandler()("Equipment save failed. Previous library retained. "..tostring(result)) end
        end
    elseif event=="PLAYER_LOGIN" then init()
    elseif event=="PLAYER_ENTERING_WORLD" then world=true; init()
    elseif event=="PLAYER_LEAVING_WORLD" then world=false; follow=nil; stopCapture()
    elseif event=="AUCTION_HOUSE_SHOW" then
        open=true; D.backgroundHold=nil
        if db and D.loaded and not jobs.load and CheapUpgrades then
            schedule("load",function()
                local prior=book.cheap
                import()
                if prior~=book.cheap then changed() end
            end)
        end
    elseif event=="AUCTION_HOUSE_CLOSED" then
        if D.run and (jobs.browse or D.live) then D.run.interrupted=true end

        jobs.browse=nil
        open,session,consumed,follow,quickSnapshot=nil,nil,nil,nil,nil
        stopCapture()
        if P.background==false and jobs.items then D.backgroundHold=true end
    elseif event=="REPLICATE_ITEM_LIST_UPDATE" and open then
        local rows=rowCount()
        if rows>0 then
            quickSnapshot=nil
            session=time()
            if waiting or follow=="late" then
                -- A server reply can arrive after the UI switched to browsing.
                if follow=="late" then
                    if D.stopBrowse then D.stopBrowse() end
                    jobs.browse=nil
                    follow=true
                end
                capture(rows,session,"replicate")
            elseif follow and ((active and D.progress.total~=rows)
                or (not active and consumed and (rows>consumed or D.run.partial))) then
                -- A later complete snapshot supersedes the earlier batch.
                active,jobs.capture,D.progress=nil,nil,nil
                local quick,rebuild=D.run.quick,D.run.rebuild
                begin()
                D.run.quick,D.run.rebuild=quick,rebuild
                capture(rows,session,"replicate")
            elseif not active and consumed~=rows then consumed=nil end
        end
    end
end
for _,event in ipairs({"PLAYER_LOGOUT","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","REPLICATE_ITEM_LIST_UPDATE"}) do
    worker:RegisterEvent(event)
end
worker:SetScript("OnEvent",handle)
local paint,poll,turn=0,0,0
local function tick(self,dt)
    local blocked=paused or D.backgroundHold or P.enabled==false
    if P.enabled==false then self:Hide(); return end
    if not world or (InCombatLockdown() and (P.combat~=false or active or waiting or jobs.browse)) or (blocked and not jobs.rank and D.loaded) then
        if not D.suspended and D.onStatus then D.onStatus() end
        D.suspended=true
        return
    end
    if D.suspended then D.suspended=nil; paint=0 end
    local now=GetTime()
    if waiting and not blocked and now>=poll then
        poll=now+.5
        local n=rowCount()
        -- Row count can change in batches before REPLICATE_ITEM_LIST_UPDATE.
        D.run.receiving=n~=waiting.prior and n or nil
        if D.onStatus then D.onStatus() end
        if waiting and now>=waiting.deadline then
            if n>0 and n~=waiting.prior then
                capture(n,time(),"unconfirmed")
            else
                -- Keep accepting this request until the AH closes or the user cancels.
                -- A gear browse uses a different API and does not repeat the full scan.
                waiting,follow=nil,"late"
                if D.browse then D.browse(true) end
                if not D.live then
                    D.run.failed=true
                    D.message("No snapshot yet. Open FQ Upgrades and click AH Scan to browse gear.")
                end
            end
        end
    end
    local name
    turn=turn+1
    -- Give the reader at least two frames in three during long rankings.
    if not D.loaded and jobs.load then name="load"
    elseif jobs.rank and (blocked or turn%3==0) then name="rank"
    elseif jobs.capture then name="capture"
    elseif jobs.load then name="load"
    elseif jobs.browse then name="browse"
    elseif jobs.items then name="items"
    elseif jobs.rank then name="rank"
    elseif jobs.size then name="size"
    elseif jobs.compact then name="compact" end
    if not name then
        if not waiting then
            D.finish()
            if D.onStatus then D.onStatus() end
            self:Hide()
        end
        return
    end
    local budget=dt>.033 and .12 or dt>.018 and .28 or .65
    if name=="rank" or name=="load" then
        -- Local indexing and ranking yield aggressively on slow frames.
        local allowance=dt>.033 and .25 or dt>.022 and .65 or dt>.018 and 1.1 or 1.8
        -- Ranking only runs while its window is open, so someone is waiting for it.
        if name=="rank" and dt<=.022 then allowance=dt>.018 and 2 or 3.4 end
        if name=="load" and not D.loaded and dt<.025 then allowance=3.5 end
        budget=allowance*(P.mode=="Eco" and .45 or P.mode=="Fast" and 1.6 or 1)
    else
        budget=budget*(P.mode=="Eco" and .45 or P.mode=="Fast" and 1.7 or 1)
    end
    -- Someone clicked a slot and is watching it. Give that scan a larger share.
    if name=="browse" and readingSlot then
        budget=(dt>.033 and 1 or dt>.022 and 2 or 4)*(P.mode=="Eco" and .5 or P.mode=="Fast" and 1.5 or 1)
    end
    local bulk=name=="capture" and D.run.quick
    if bulk then
        budget=(dt>.033 and 1 or dt>.022 and 2 or 4)*(P.mode=="Eco" and .5 or P.mode=="Fast" and 1.5 or 1)
    end
    D.throttled=dt>.018
    local t=clock()
    local job=jobs[name]
    local limit=bulk and 128 or name=="capture" and 64 or name=="items" and 24 or 384
    local requestStart=S.requests
    for i=1,limit do
        local ok,delay=coroutine.resume(job)
        if not ok or coroutine.status(job)=="dead" then
            if jobs[name]==job then jobs[name]=nil end
            if name=="items" and D.more and ok then D.more=nil; process() end
            if not ok then
                if name=="capture" then active=nil; D.progress=nil end
                local message="Equipment "..name.." stopped: "..tostring(delay)
                if name=="rank" then
                    -- A failed ranking does not invalidate the equipment library.
                    D.rankError,D.lastRankError=message,message
                    D.ranking,D.rankRetry=nil,nil
                    if D.onStatus then D.onStatus() end
                else
                    D.error=message
                    D.message(message)
                end
                geterrorhandler()(message)
            end
            break
        end
        if delay or S.requests-requestStart>=4 or clock()-t>=budget then break end
    end
    if now>=paint then
        paint=now+.5
        if D.onStatus then D.onStatus() end
    end
    local elapsed=clock()-t
    if name=="rank" then
        S.rankFrames=(S.rankFrames or 0)+1
        if not jobs.rank then
            S.lastRank=(now-S.rankStart)*1000
            S.lastRankFrames=S.rankFrames
        end
    end
    S.frames=S.frames+1
    S.ms=S.ms+elapsed
    S.peak=math.max(S.peak,elapsed)
    S[name]=(S[name] or 0)+elapsed
    S.fps=1/math.max(.001,dt)
end
worker:SetScript("OnUpdate",tick)
-- A low-priority estimate of serialized payload, excluding metatables, indexes,
-- WoW indentation and Lua allocator overhead. No second copy of the library.
local function estimate()
    local function bytes(value)
        if type(value)=="string" then return #value+2 end
        if type(value)~="table" then return #tostring(value) end
        local total=2
        for k,v in pairs(value) do total=total+4+bytes(k)+bytes(v) end
        return total
    end
    local total,quotes,partial=0,0,0
    local function sum(list,kind)
        for key,value in pairs(list) do
            D.measured=D.measured+1
            total=total+bytes(key)+bytes(value)+4
            if kind=="quotes" then quotes=quotes+1 end
            if kind=="items" and value.status=="partial" then partial=partial+1 end
            yield()
        end
    end
    sum(db.items,"items")
    for _,page in ipairs(pages) do total=total+#page.data+#page.index; yield() end
    partial=D.partial
    sum(db.base)
    sum(db.pending)
    for _,b in pairs(db.markets) do sum(b.quotes,"quotes") end
    D.size=total/1048576
    print(("FQ DB | %d partial gear | %d market quotes | estimated compact saved data %.2f MiB"):format(partial,quotes,total/1048576))
end
SLASH_FOREVERQOLDB1="/fqdb"
SlashCmdList.FOREVERQOLDB=function(cmd)
    if cmd=="pause" or cmd=="resume" then D.pause(cmd=="pause"); return
    elseif cmd=="retry" then D.retry(); return end
    if D.loaded and not paused and not jobs.size and not jobs.items and not active then schedule("size",estimate) end
    print("FQ DB v2 | "..D.status()..(paused and " | paused" or ""))
    if D.openTime then print(("Local open %.2fs | %d/%d gear pages opened | %s"):format(
        D.openTime,D.openPages or 0,#pages,native and "native codec" or "legacy codec")) end
    local v=D.pass or D.lastPass
    if v then
        print(("Last pass %d | item info %d | different variant %d | stats/tooltip %d | errors %d"):format(
            v.attempt,v.info,v.variant,v.stats,v.errors))
        if v.errors>0 then print("Last item error: "..tostring(D.lastItemError)) end
    end
    print(("Last local ranking %.0f ms across %d frames | %d eligible level checks | /fqdb pause, resume, retry"):format(
        S.lastRank or 0,S.lastRankFrames or 0,S.checked or 0))
    if S.firstSlot then
        print(("First slot %s in %.0f ms | %d cached slots | %d retained picks"):format(
            S.firstSlot,S.firstMS or 0,S.cachedSlots or 0,S.retained or 0))
    end
    print(("Rows %d | duplicate %d | missing links %d | new %d | reused %d | requests %d"):format(S.rows,S.dupes,S.missing or 0,S.new,S.reused,S.requests))
    print(("Worker ms avg %.3f peak %.3f | last %.0f FPS | capture %.1f info %.1f parse %.1f rank %.1f sort %.1f UI %.1f ms"):format(
        S.ms/math.max(1,S.frames),S.peak,S.fps or 0,S.capture or 0,S.info or 0,S.parse or 0,S.rank or 0,S.sort or 0,S.ui or 0))
end

-- Match the actual random suffix and level. The bare item ID alone can
-- describe many weapons with completely different stats.
local function suffix(link)
    local item=link:match("item:([%d:%-]+)")
    return tonumber(item and item:match("^%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([%-0-9]*)")) or 0
end
-- Forever also stores random properties in the bonus list (field 13 is
-- the count). Never substitute a base link for a missing named suffix.
local function bonusList(link)
    local fields={}
    for part in (link:match("item:([%d:%-]+)")..":"):gmatch("([^:]*):") do
        fields[#fields+1]=part
    end
    local n=tonumber(fields[13]) or 0
    if n<1 or n>#fields-13 then return "" end
    return ":"..table.concat(fields,":",14,13+n)..":"
end
local function matchesBrowse(r,k,info)
    if not r or r.id~=k.itemID or not r.name then return false end
    local name=info.itemName
    if name~=r.name and name~=r.name.." ("..tostring(r.required)..")" and name~=r.name.." ("..tostring(r.level)..")" then return false end
    -- Forever's named random properties use bonus IDs on the link. The
    -- browse key can use a different suffix namespace or the equip level.
    -- browseLinks still rejects distinct stat/enchant variants sharing a name.
    if (k.itemLevel or 0)~=0 and k.itemLevel~=r.level and k.itemLevel~=r.required then return false end
    local wanted=k.itemSuffix or 0
    local actual=suffix(r.link)
    if actual==wanted then return true end
    if actual~=0 then return false end
    local bonus=bonusList(r.link)
    if bonus:find(":"..wanted..":",1,true) then return true end
    local base=C_Item.GetItemNameByID and C_Item.GetItemNameByID(k.itemID)
    if not base then base=C_Item.GetItemInfo(k.itemID) end
    return bonus~="" and type(base)=="string" and r.name:sub(1,#base+1)==base.." "
end
local function sameStats(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not sameStats(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
-- Separate stat identity from the AH price of context-only copies. Retain
-- gems, enchant, signed suffix, seed, bonus IDs and non-context modifiers.
local function priceKey(key)
    if not key:find(":",6,true) then return key end
    local fields={}
    for field in (key:sub(6)..":"):gmatch("([^:]*):") do fields[#fields+1]=field end
    local count=tonumber(fields[13]) or 0
    if count<1 or #fields<13+count or (tonumber(fields[7]) or 0)<0 then return key end
    fields[12]=""
    local n=13+count
    if #fields==n+3 and fields[n+1]=="1" and fields[n+2]=="28" then
        return table.concat(fields,":",1,n)
    end
    return table.concat(fields,":")
end
local function equivalent(a,b)
    return a.id==b.id and a.name==b.name and a.level==b.level and a.required==b.required
        and a.quality==b.quality and a.slot==b.slot and sameStats(a.raw,b.raw)
end
-- Display only. A plain drop can carry a source context and modifier 28.
-- Never strip suffixes, seeds, enchants, gems, bonus IDs or other modifiers.
function D.displayKey(key)
    local base=key:match("^(item:%d+):::::::::::%d*::1:28:%d+$")
        or key:match("^(item:%d+):::::::::::%d+$")
    return base or priceKey(key)
end
function D.sameDisplayItem(a,b)
    if a.id~=b.id or a.name~=b.name or a.level~=b.level or a.required~=b.required
        or a.quality~=b.quality or a.slot~=b.slot then return false end
    -- Partial is parser confidence, not an item stat.
    for k,v in pairs(a.raw) do
        if k~="partial" and not sameStats(v,b.raw[k]) then return false end
    end
    for k in pairs(b.raw) do if k~="partial" and a.raw[k]==nil then return false end end
    return true
end
D.priceKey=priceKey
D.equivalent=equivalent
-- Prefer the latest matching live quote without overwriting historical records.
-- Per ranking job, inspect a base ID's keys at most once, lazily.
function D.currentQuote(key,q,stamp,maxAge,cache)
    local id=tonumber(key:match("^item:(%d+)"))
    local keys=D.indexes.id[id]
    if not keys or #keys<2 or not key:find(":",6,true) then return q end
    local byKey=cache[id]
    if not byKey then
        byKey={}
        cache[id]=byKey
        for i,other in ipairs(keys) do
            local candidate=book.quotes[other]
            local state=D.priceState(other,candidate,stamp,maxAge)
            if state and state<2 then
                local signature=priceKey(other)
                local previous=byKey[signature]
                local old=previous and book.quotes[previous]
                if not old or candidate.last>old.last or (candidate.last==old.last and
                    ((candidate.pass or 0)>(old.pass or 0) or candidate.pass==old.pass and candidate.price<old.price)) then
                    byKey[signature]=other
                end
            end
            if i%64==0 then coroutine.yield() end
        end
    end
    local current=byKey[priceKey(key)]
    if current and current~=key and equivalent(db.items[key],db.items[current]) then return book.quotes[current] end
    return q
end
-- One item can have hundreds of stored variants, and one scan can list dozens
-- of them. Group the variants by name once instead of comparing every pair.
local named={}
local function plainName(name) return (name:gsub(" %(%d+%)$","")) end
local function variants(itemID,name)
    local ids=D.indexes.id[itemID]
    if not ids or type(name)~="string" then return end
    local group=named[itemID]
    if not group or group.ids~=ids then group={ids=ids,read=0,names={}}; named[itemID]=group end
    while group.read<#ids do
        local at=group.read+1
        local r=db.items[ids[at]]
        if r and r.name then bucket(group.names,plainName(r.name),ids[at]) end
        group.read=at
        if at%64==0 then yield() end
    end
    return group.names[plainName(name)]
end
local function browseLinks(k,info,exact)
    local first,links
    local candidates
    if exact then candidates=D.indexes.id[k.itemID] else candidates=variants(k.itemID,info.itemName) end
    for index,id in ipairs(candidates or {}) do
        if index%64==0 then yield() end
        local r=db.items[id]
        if (exact and r.id==k.itemID and D.displayKey(id)==exact) or (not exact and matchesBrowse(r,k,info)) then
            if not first then
                first,links=r,{r.link}
            elseif D.displayKey(identity(first.link))==D.displayKey(id) and D.sameDisplayItem(first,r) then
                -- Context-only copies keep their keys, but a live quote must
                -- supersede each equivalent historical listing.
                links[#links+1]=r.link
            else
                -- The browse row cannot disambiguate different equipment.
                return
            end
        end
    end
    if links or exact then return links end
    if (k.itemSuffix or 0)~=0 then return end
    local name,link,_,ilvl=C_Item.GetItemInfo(k.itemID)
    if not link then request(k.itemID); return nil,true end
    if name==info.itemName and ((k.itemLevel or 0)==0 or k.itemLevel==ilvl) and suffix(link)==0 then return {link} end
end
local browseDue
function D.observeBrowse(onComplete,snapshot,knownOnly,resolve,recheck)
    if P.enabled==false or D.cancelled or not D.loaded or not open or not AH or not AH.GetBrowseResults or not AH.GetItemKeyInfo then return end
    -- Late browse notifications must not replace a slot snapshot while
    -- the worker is awaiting item data or individual buyouts.
    if jobs.browse and readingSlot then return end
    if not D.busy() and D.run and D.run.done then begin() end
    browseDue=GetTime()+(snapshot and 0 or .45)
    if jobs.browse then return end
    readingSlot=onComplete~=nil
    local originalDue=browseDue
    schedule("browse",function()
        local updated=false
        repeat
            while GetTime()<browseDue do yield(true) end
            if not open then return end
            local deadline=browseDue
            local rows=snapshot or AH.GetBrowseResults() or {}
            snapshot=nil
            local pass,stamp=nextPass(),time()
            local pending,details={},{}
            local function save(links,price,quantity)
                for _,link in ipairs(links) do
                    local quote,key=offer(book,link,price,stamp,"browse",pass,nil,knownOnly)
                    if quote then
                        if D.run and D.run.browsed then D.run.priceRows=(D.run.priceRows or 0)+1 end
                        -- Browse totals are units across the entire item key, not just the cheapest price.
                        if quote.pass==pass and type(quantity)=="number" and quantity>0 then
                            quote.listings=quantity
                        end
                        updated=true
                        if D.quoteChanged and (owners[key] or valid(db.items[key])) then D.quoteChanged(key) end
                    end
                end
            end
            local function record(k,price,quantity)
                local info=AH.GetItemKeyInfo(k)
                if not info then request(k.itemID); return false end
                local links,loading=browseLinks(k,info)
                if loading then return false end
                if links then
                    save(links,price,quantity)
                elseif resolve and originalDue==deadline then
                    -- No safe summary match. Look up actual buyouts after
                    -- matching the rest of the category, never guess a suffix.
                    details[#details+1]=k
                end
                return true
            end
            for _,row in ipairs(rows) do
                if not open or deadline~=browseDue then break end
                local k=row.itemKey
                if k and k.itemID and row.minPrice and row.minPrice>0 then
                    local loc=D.indexes.id[k.itemID] or select(4,C_Item.GetItemInfoInstant(k.itemID))
                    if not loc then request(k.itemID) end
                    if not loc or loc~="" and not record(k,row.minPrice,row.totalQuantity) then
                        pending[#pending+1]=row
                    end
                end
                yield()
            end
            -- An uncached tooltip must not lose a manual price observation.
            for attempt=1,3 do
                if #pending==0 or not open or deadline~=browseDue then break end
                local due=GetTime()+.25*attempt
                repeat yield(true) until GetTime()>=due or not open or deadline~=browseDue
                local again={}
                for _,row in ipairs(pending) do
                    if not open or deadline~=browseDue then break end
                    local loc=D.indexes.id[row.itemKey.itemID] or select(4,C_Item.GetItemInfoInstant(row.itemKey.itemID))
                    if not loc or loc~="" and not record(row.itemKey,row.minPrice,row.totalQuantity) then again[#again+1]=row end
                    yield()
                end
                pending=again
            end
            local unresolved=false
            if resolve and originalDue==deadline then
                for _,row in ipairs(pending) do details[#details+1]=row.itemKey end
                pending={}
            end
            for _,k in ipairs(details) do
                if not open or deadline~=browseDue then break end
                local grouped=resolve(k)
                if not grouped then unresolved=true end
                for exact,row in pairs(grouped or {}) do
                    -- New variants enter the normal parser with their actual links.
                    local links=browseLinks(k,nil,exact)
                    save(links or {row.link},row.price,row.quantity)
                end
                yield()
            end
            if recheck and originalDue==browseDue and open then
                recheck(pass,unresolved,record)
            end
            if onComplete and originalDue==browseDue and open then
                onComplete(pass,unresolved or #pending>0)
                updated=true
            end
        until deadline==browseDue or not open
        -- A browse changes individual quotes, not the catalog generation.
        if updated then
            if D.changed then D.changed() end
            process(false,onComplete~=nil)
        end
    end)
end


function D.busy()
    return not not (active or waiting or D.live or jobs.browse or jobs.load or jobs.items)
end
-- A whole-auction scan, not a slot check or saved gear loading. Only this
-- turns the AH Scan button into the progress switch.
function D.scanning()
    return not not (D.scanQueued or active or waiting or D.live==true or jobs.browse and not readingSlot
        or jobs.items and D.run and D.run.rebuild)
end
function D.needsAH() return active or waiting or D.live or jobs.browse end
function D.atAH() return open end
function D.paused() return paused or D.backgroundHold end
function D.pause(value)
    paused=value; P.paused=value; D.backgroundHold=nil
    if waiting and not value then waiting.deadline=GetTime()+30 end
    worker:Show()
end
function D.finish()
    if D.run and not D.run.done and not D.busy() then D.run.done=GetTime() end
    if D.workAt and not D.workEnd and not D.busy() and not jobs.rank and not heldRank and not D.rankRetry then
        D.workEnd=GetTime()
    end
end
function D.retry()
    if not db or not D.loaded or D.busy() or P.enabled==false or D.pending==0 then return end
    D.cancelled=nil; P.cancelled=nil; D.pause(false); begin(); process(true)
end
function D.abort()
    if not D.loaded then return end
    if D.stopBrowse then D.stopBrowse() end
    follow=nil
    active,waiting,D.progress,D.pass,D.more=nil,nil,nil,nil,nil
    jobs.capture,jobs.items,jobs.browse,jobs.load=nil,nil,nil,nil
    D.cancelled=true; P.cancelled=true; D.run.interrupted=true
    D.pause(false); D.finish(); publish()
    D.message("Build cancelled. Saved equipment retained.")
end
-- A slot click after Cancel asks for that slot only. Allow new lookups without
-- restarting the cancelled backlog; it stays saved for AH Scan or /fqdb retry.
function D.clearCancel()
    if not D.cancelled then return end
    D.cancelled=nil; P.cancelled=nil
    queued,deferred,resume={},{},false
    if D.run then D.run.interrupted=nil end
end
function D.stage()
    if P.enabled==false then return "FQ Upgrades disabled" end
    if D.error then return "Processing failed / check diagnostics" end
    if D.paused() then return "Paused by user" end
    if (P.combat~=false or D.needsAH()) and InCombatLockdown() and D.busy() then return "Paused during combat" end
    if waiting then return D.run.receiving and ("Receiving auctions  |  "..D.run.receiving.." rows so far") or "Requesting auction data" end
    if active and D.run.quick then return "Bulk refresh of known equipment" end
    if active then return D.progress.rows==D.progress.total and "Waiting for auction links" or "Collecting auction rows" end
    if D.live or jobs.browse then return "Reading gear listings" end
    if jobs.load then return D.loadStage or "Opening local library" end
    if jobs.items then return D.pass and D.pass.waiting and "Waiting for item information" or "Processing equipment information" end
    if D.note and not open and D.note:find("Build at",1,true) then return "Open the auction house to update" end
    if D.run and D.run.failed then return "No fresh auction data" end
    if D.run and D.run.browsed then return "Gear search finished" end
    if D.run and D.run.interrupted or D.cancelled then return "Interrupted / saved gear retained" end
    if D.run and D.run.partial then return "Partial results / snapshot unconfirmed" end
    if D.pending>0 then return "Ready with unresolved equipment" end
    if D.run and (D.run.missing or 0)>0 then return "Partial capture / missing links" end
    return D.count>0 and "Processing complete" or "No equipment yet"
end

-- Constant-time view of the scheduler. No extra scans or timers.
function D.activity()
    if P.enabled==false then return "Disabled" end
    if D.error then return "Processing failed",D.error end
    local labels,counts={},{}
    local fraction
    local function add(label,n,total)
        labels[#labels+1]=label
        if n then
            local v=total and total>0 and math.min(1,n/total)
            counts[#counts+1]=v and ("%d / %d (%.1f%%)"):format(n,total,v*100) or tostring(n)
            if not fraction then fraction=v end
        end
    end
    if jobs.load then add(D.loadStage or "Loading library",D.loadedRows,D.blockCount) end
    if waiting then add("Requesting auction data") end
    if active and D.progress then
        local p=D.progress
        add(p.rows==p.total and "Waiting for auction links" or "Collecting auction rows",p.rows,p.total)
    end
    if D.live or jobs.browse then add("Reading gear listings") end
    if jobs.items then
        local v=D.pass
        if v then add((v.waiting and "Waiting after pass " or "Equipment pass ")..v.attempt.."/3",v.checked,v.total)
        else add("Starting item processing") end
    end
    if jobs.rank then
        local r=D.ranking
        if r and r.sorting then add("Sorting upgrades")
        else add("Scoring gear",r and r.checked,r and r.total) end
    end
    if jobs.size then add("Estimating saved size",D.measured or 0) end
    if #labels==0 then
        local detail=D.pending>0 and (D.pending.." unresolved records saved. Use /fqdb retry.") or D.stage()
        if D.cancelled then detail="Build cancelled. Captured records are saved." end
        return D.paused() and "Paused" or "Idle",detail
    end
    local prefix=""
    if not world then prefix="Loading world  |  "
    elseif InCombatLockdown() and (P.combat~=false or D.needsAH()) then prefix="Combat pause  |  "
    elseif D.paused() and D.loaded then prefix=jobs.rank and "DB paused  |  " or "Paused  |  " end
    local detail=table.concat(counts,"   /   ")
    if jobs.size then detail=detail.." records checked" end
    if detail=="" then detail=D.stage() end
    return prefix..table.concat(labels,"  +  "),detail,fraction
end

function D.reset(kind)
    if D.busy() or not D.loaded or InCombatLockdown() or D.error then return end
    D.cancel(); jobs.size=nil; D.size=nil
    if kind=="market" then
        book.quotes={}; book.updated=nil; book.captured=nil; book.fullPass=nil; book.fresh=nil; book.freshMissing=nil; D.quotes=0
    else
        db.items={}; db.pending={}; db.base={}; db.updated=nil
        pages,owners,queued,named={},{},{},{}
        deferred,resume={},false
        D.openPages=0
        D.paged=nil
        D.records=db.items
        for key in pairs(D.indexes) do D.indexes[key]={} end
        D.count,D.pending,D.unique,D.partial=0,0,0,0
    end
    D.lastPass=nil; consumed=nil; quickSnapshot=nil; D.note=nil
    D.cancelled=nil; P.cancelled=nil; begin(); D.finish()
    D.revision=D.revision+1
    if D.configure then D.configure() end
end

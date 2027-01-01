local yield=coroutine.yield
-- WoW compiles the whole account save as one Lua chunk. Keep the number
-- of literals small. Blocks contain data only, never executable Lua.
local function packLibrary(root)
    local blocks,buf,n={}, {},0
    local function flush()
        blocks[#blocks+1]=table.concat(buf,"",1,n)
        n=0
    end
    local function put(v)
        if n>=2048 then flush() end
        local kind=type(v)
        n=n+1
        if kind=="table" then
            buf[n]="{"
            for k,x in pairs(v) do put(k); put(x) end
            n=n+1
            buf[n]="}"
        elseif kind=="string" then buf[n]="s"..#v..":"..v
        elseif kind=="number" then
            if v%1==0 and math.abs(v)<1e14 then buf[n]="n"..v..":"
            else buf[n]=string.format("n%.17g:",v) end
        elseif kind=="boolean" then buf[n]=v and "T" or "F"
        else error("Unsupported equipment field") end
    end
    put(root)
    flush()
    return {packed=1,blocks=blocks}
end
local function unpackLibrary(saved,progress)
    local stack,keys,depth={}, {},1
    stack[1]={}
    keys[1]="root"
    for b,block in ipairs(saved.blocks) do
        local i,tokens=1,0
        while i<=#block do
            local tag=block:sub(i,i)
            i=i+1
            if tag=="}" then
                assert(depth>1 and not keys[depth],"Invalid equipment table")
                depth=depth-1
            else
                local value
                if tag=="{" then value={}
                elseif tag=="T" then value=true
                elseif tag=="F" then value=false
                else
                    assert(tag=="s" or tag=="n","Invalid equipment field")
                    local stop=assert(block:find(":",i,true))
                    value=assert(tonumber(block:sub(i,stop-1)))
                    i=stop+1
                    if tag=="s" then
                        assert(value>=0 and i+value<=#block+1,"Invalid equipment string")
                        value,i=block:sub(i,i+value-1),i+value
                    end
                end
                local key=keys[depth]
                if key==nil then
                    assert(depth>1 and tag~="{","Invalid equipment key")
                    keys[depth]=value
                else
                    stack[depth][key]=value
                    keys[depth]=nil
                    if tag=="{" then
                        depth=depth+1
                        stack[depth]=value
                    end
                end
            end
            tokens=tokens+1
            if tokens%256==0 then yield() end
        end
        progress.loadedRows=b
        yield()
    end
    assert(depth==1 and type(stack[1].root)=="table","Incomplete equipment library")
    return stack[1].root
end
-- Version 2 stores native CBOR pages. Indexes and prices open first. Item
-- payloads are immutable, so unchanged pages survive logout without decoding.
local codec=C_EncodingUtil
local native=codec and codec.SerializeCBOR and codec.DeserializeCBOR

-- Version 3 also compresses each block, to about a sixth of its size. A "Z" in
-- front marks a compressed block. A plain one holds a table and never starts so.
local method=Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate or 0
local compress=native and codec.CompressString and codec.DecompressString and true or false
local MARK="Z"
local function packed(data) return data:sub(1,1)==MARK end
local function expand(data)
    if not packed(data) then return data end
    assert(codec and codec.DecompressString,"Compressed equipment data needs a newer client")
    local plain=codec.DecompressString(data:sub(2),method)
    assert(type(plain)=="string" and #plain>0,"Unreadable compressed equipment data")
    return plain
end
-- Returns the block itself when compressing fails, does not help or does not
-- give back exactly the same data.
local function squeeze(data)
    if not compress or packed(data) or #data<256 then return data end
    local ok,small=pcall(codec.CompressString,data,method)
    if not ok or type(small)~="string" or #small+1>=#data then return data end
    small=MARK..small
    local same,plain=pcall(expand,small)
    return same and plain==data and small or data
end
local function encode(value)
    local data=codec.SerializeCBOR(value)
    assert(type(data)=="string" and #data>0,"Equipment encoding failed")
    return squeeze(data)
end
local function decode(data)
    local t=codec.DeserializeCBOR(expand(data))
    assert(type(t)=="table","Unreadable equipment page")
    return t
end
local function chunks(rows)
    local blocks,part,n={},{},0
    for k,v in pairs(rows) do
        part[k]=v
        n=n+1
        if n==512 then blocks[#blocks+1]=encode(part); part,n={},0 end
    end
    if n>0 then blocks[#blocks+1]=encode(part) end
    return blocks
end
local function metadata(t,omit)
    local copy={}
    for k,v in pairs(t) do if not omit[k] then copy[k]=v end end
    return copy
end

ForeverQOLScoring.equipmentCodec={
    packLegacy=packLibrary, unpackLegacy=unpackLibrary, native=native,
    encode=encode, decode=decode, chunks=chunks, metadata=metadata,
    compress=compress, squeeze=squeeze, packed=packed,
}

-- What the items of the library are worth for a spec, so that the upgrade scan does
-- not start over after a reload, a level or a new piece of gear. An item is worth the
-- same whatever you wear. Two characters of text per item:
-- 0 not known, 1 cannot be worn, 2 always look again, from 3 on its points,
-- rounded up. Rounding up means a wrong "no" is impossible.
-- Raise this number when item scores change. Everything saved is then forgotten.
local SCORING=1
local STEP,LOW,TOP=1.003,.05,4095
local signs="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+-"
local digit={}
for i=1,64 do digit[signs:byte(i)]=i-1 end
local pairsOf={}
for c=0,TOP do
    local h=math.floor(c/64)
    pairsOf[c]=signs:sub(h+1,h+1)..signs:sub(c%64+1,c%64+1)
end
local function mix(sum,key)
    local a,b,c,d=key:byte(6,9)
    return (sum*33+#key*7+(a or 0)+(b or 0)*3+(c or 0)*5+(d or 0)*11+(key:byte(-1) or 0)*13)%4294967296
end
local memory={DAYS=30,KEEP=4,ALL=10}
ForeverQOLScoring.equipmentCodec.memory=memory
function memory.code(points)
    if not points or points~=points then return 2 end
    if points<=LOW then return 3 end
    local c=3+math.ceil(math.log(points/LOW)/math.log(STEP)-1e-9)
    return c>TOP and 2 or c
end
-- The highest code that is certainly worth no more than this.
function memory.limit(points)
    if not points or points<LOW then return 0 end
    return math.min(TOP,3+math.floor(math.log(points/LOW)/math.log(STEP)+1e-9))
end
function memory.at(data,i)
    local a,b=data:byte(2*i-1,2*i)
    return digit[a]*64+digit[b]
end
-- rest() is called now and then, so that a long list never holds up a frame. The "="
-- in front keeps the text apart from a compressed block.
function memory.write(list,n,code,rest)
    local out,sum,known={},0,0
    for i=1,n do
        local c=code(i)
        if c~=0 then known=known+1 end
        out[i]=pairsOf[c]
        sum=mix(sum,list[i])
        if rest and i%192==0 then rest() end
    end
    return known>0 and {n=n,sum=sum,data=squeeze("="..table.concat(out))} or nil
end
-- The text, or nothing when it does not belong to this list.
function memory.read(saved,list,most,rest)
    local n=type(saved)=="table" and saved.n
    if type(n)~="number" or type(saved.data)~="string" or n<1 or n>most or n>#list then return end
    local ok,data=pcall(expand,saved.data)
    if not ok or type(data)~="string" or #data~=2*n+1 or data:sub(1,1)~="=" then return end
    data=data:sub(2)
    if data:find("[^%w%+%-]") then return end
    local sum=0
    for i=1,n do
        sum=mix(sum,list[i])
        if rest and i%256==0 then rest() end
    end
    if sum==saved.sum then return data,n end
end
-- How much higher an item can score with other weights, as a number of steps.
-- Nothing when they are too far apart.
local function shift(old,new)
    if type(old)~="table" or #old~=#new then return end
    local most=0
    for i,w in ipairs(new) do
        local was=old[i]
        if type(was)~="number" or was<0 or w<0 then return end
        if w>0 then
            if was<=0 then return end
            most=math.max(most,w/was)
        end
    end
    if most<=0 or most>1.35 or most<.6 then return end
    return math.ceil(math.log(most)/math.log(STEP)-1e-9)
end
local function mine(make)
    local guid=UnitGUID("player")
    if type(guid)~="string" or issecretvalue and issecretvalue(guid) then return end
    local all=ForeverQOLDB.upgradeMemory
    if type(all)~="table" or all.scoring~=SCORING then
        if not make then return end
        all={scoring=SCORING}; ForeverQOLDB.upgradeMemory=all
    end
    if type(all[guid])~="table" then
        if not make then return end
        all[guid]={}
    end
    return all[guid],all
end
local function usable(b) return type(b)=="table" and type(b.lists)=="table" and type(b.weights)=="table" and type(b.used)=="number" end
local function same(a,b)
    for i,w in ipairs(b) do if a[i]~=w then return false end end
    return #a==#b
end
-- The scores of this character for a spec: with exactly these weights, and else with
-- weights close to them plus what to add.
function memory.open(key,weights)
    local books=mine()
    local exact,near,add
    for _,b in ipairs(books or {}) do
        if usable(b) and b.key==key then
            if same(b.weights,weights) then exact=b
            else
                local more=shift(b.weights,weights)
                if more and (not add or math.abs(more)<math.abs(add)) then near,add=b,more end
            end
        end
    end
    if exact then exact.used=time() end
    return exact,near,add
end
function memory.make(key,weights)
    local exact=memory.open(key,weights)
    if exact then return exact end
    local books,all=mine(true)
    if not books then return end
    local copy={}
    for i,w in ipairs(weights) do copy[i]=w end
    local now=time()
    local new={key=key,weights=copy,used=now,lists={}}
    for i=#books,1,-1 do if not usable(books[i]) or now-books[i].used>memory.DAYS*86400 then table.remove(books,i) end end
    table.sort(books,function(a,b) return a.used>b.used end)
    for i=#books,memory.KEEP,-1 do table.remove(books,i) end
    books[#books+1]=new
    -- Alts share the room. The one not used for longest goes first.
    while true do
        local n,oldest,where,at=0
        for guid,list in pairs(all) do
            if type(list)=="table" then
                for i,b in ipairs(list) do
                    n=n+1
                    local used=usable(b) and b.used or 0
                    if b~=new and (not oldest or used<oldest) then oldest,where,at=used,list,i end
                end
                if #list==0 and list~=books then all[guid]=nil end
            end
        end
        if n<=memory.ALL or not where then break end
        table.remove(where,at)
    end
    return new
end
-- Weapon and armour skills decide what can be worn. Learning one makes the
-- "cannot be worn" answers unknown again. Nothing when the game does not tell.
function memory.skills()
    local get=C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if not get then return end
    local out={}
    for _,id in ipairs({43,44,45,46,54,55,136,160,172,173,176,226,228,229,473,293,413,414,433,118}) do
        local ok,t=pcall(get,id)
        if ok and not (issecretvalue and issecretvalue(t)) and type(t)=="table" and type(t.rank)=="number" and t.rank>0 then out[#out+1]=id end
    end
    if #out>0 then return table.concat(out,",") end
end
-- The first scan is over once one of them went through all slots.
function memory.isFirst()
    for _,b in ipairs(mine() or {}) do if usable(b) and b.done then return false end end
    return true
end

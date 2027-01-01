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

-- What a character already knows about the library, so a reload does not start the
-- upgrade scan all over. Two bits per item, three items per character of text:
-- 0 not known, 1 no upgrade, 2 an upgrade below the minimum, 3 cannot be worn.
-- Raise this number when item scores change. Every saved answer then counts as unknown.
local SCORING=1
local signs="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+-"
local values={}
for i=1,64 do values[signs:byte(i)]=i-1 end
local function mix(sum,key)
    local a,b,c,d=key:byte(6,9)
    return (sum*33+#key*7+(a or 0)+(b or 0)*3+(c or 0)*5+(d or 0)*11+(key:byte(-1) or 0)*13)%4294967296
end
local memory={DAYS=14,KEEP=4}
ForeverQOLScoring.equipmentCodec.memory=memory
-- rest() is called now and then, so that a long list never holds up a frame.
function memory.write(list,n,state,rest)
    local out,sum,known={},0,0
    for i=1,n,3 do
        local v,place=0,1
        for k=i,math.min(i+2,n) do
            local s=state(list[k])
            if s~=0 then known=known+1 end
            v,place=v+s*place,place*4
            sum=mix(sum,list[k])
        end
        out[#out+1]=signs:sub(v+1,v+1)
        if rest and i%192==1 then rest() end
    end
    return known>0 and {n=n,sum=sum,data=table.concat(out)} or nil
end
-- Hands every known answer to take(). False when the list is not the one it was
-- written for: then nothing is taken.
function memory.read(saved,list,take,rest)
    local n=type(saved)=="table" and saved.n
    if type(n)~="number" or type(saved.data)~="string" or n<1 or n>#list or #saved.data~=math.ceil(n/3) then return false end
    local sum=0
    for i=1,n do
        sum=mix(sum,list[i])
        if rest and i%256==0 then rest() end
    end
    if sum~=saved.sum then return false end
    for i=1,n,3 do
        local v=values[saved.data:byte((i+2)/3)]
        if not v then return false end
        for k=i,math.min(i+2,n) do
            local s=v%4
            v=(v-s)/4
            if s~=0 then take(list[k],s) end
        end
        if rest and i%192==1 then rest() end
    end
    return true
end
-- The saved answers for one character with these weights and this gear.
function memory.open(key,make)
    local guid=UnitGUID("player")
    if type(guid)~="string" or issecretvalue and issecretvalue(guid) then return end
    key=SCORING.."|"..key
    if type(ForeverQOLDB.upgradeMemory)~="table" then
        if not make then return end
        ForeverQOLDB.upgradeMemory={}
    end
    local all=ForeverQOLDB.upgradeMemory
    local mine=all[guid]
    if type(mine)~="table" then
        if not make then return end
        mine={}; all[guid]=mine
    end
    local now=time()
    for i=#mine,1,-1 do
        local m=mine[i]
        if type(m)~="table" or type(m.slots)~="table" or type(m.used)~="number" or now-m.used>memory.DAYS*86400 then table.remove(mine,i) end
    end
    for _,m in ipairs(mine) do if m.key==key then m.used=now; return m end end
    if not make then return end
    table.sort(mine,function(a,b) return a.used>b.used end)
    for i=#mine,memory.KEEP,-1 do table.remove(mine,i) end
    local m={key=key,used=now,slots={}}
    mine[#mine+1]=m
    return m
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

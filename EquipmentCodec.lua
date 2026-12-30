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

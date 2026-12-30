-- Compact Renew countdown from confirmed public own casts. Pre-created own
-- frames update during combat; no health values or combat aura reads needed.
local renew={[139]=true,[6074]=true,[6075]=true,[6076]=true,[6077]=true,[6078]=true,
    [10927]=true,[10928]=true,[10929]=true,[25315]=true}
local driver=CreateFrame("Frame")
local entries,seen,records,pending={},{},{},{}
local rejuvenation={[774]=true,[1058]=true,[1430]=true,[2090]=true,[2091]=true,[3627]=true,
    [8910]=true,[9839]=true,[9840]=true,[9841]=true,[25299]=true}
local selfGUID,trackedSpells
local spellLabel,expectedDuration="Renew",15
local selfNames,realmNames={},{}
local draw,discover
local lastSent,lastSuccess="none","none"
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function enabled() return trackedSpells and ForeverQOLDB and ForeverQOLDB.renewEstimate~=false end
local function identity(unit)
    if unit=="player" then return selfGUID end
    return read(UnitGUID,unit)
end
local function hide(entry)
    entry.labelFrame:Hide()
end
local function clear()
    records={}; pending={}
    for _,entry in ipairs(entries) do hide(entry) end
    driver:SetScript("OnUpdate",nil)
end
local function realmKey(value)
    return type(value)=="string" and value:gsub("[%s%-]",""):lower() or nil
end
local function namesFor(unit)
    local names={}
    for _,fn in ipairs({UnitFullName or false,UnitName or false}) do
        local name,slot=read(fn,unit)
        if type(name)=="string" and name~="" then
            names[name]=true
            if type(slot)=="string" and slot~="" then
                names[name.."-"..slot]=true -- standard name/realm API
                -- Forever's newer API returns first name, surname. Only join
                -- when the public second component isn't our known realm.
                if next(realmNames) and not realmNames[realmKey(slot)] then names[name.." "..slot]=true end
            end
        end
    end
    return names
end
local function samplePlayer()
    if not combat() then
        local _,class=read(UnitClass,"player")
        trackedSpells=class=="PRIEST" and renew or class=="DRUID" and rejuvenation
        spellLabel=class=="DRUID" and "Rejuvenation" or "Renew"
        expectedDuration=class=="DRUID" and 12 or 15
        selfGUID=read(UnitGUID,"player")
        for _,fn in ipairs({GetRealmName or false,GetNormalizedRealmName or false}) do
            local realm=read(fn); local key=realmKey(realm)
            if key then realmNames[key]=true end
        end
        local names=namesFor("player")
        if next(names) then selfNames=names end
    end
end
local function unitFor(frame,fallback)
    local unit=read(frame.GetAttribute,frame,"unit")
    if type(unit)~="string" then unit=public(frame.unit) and frame.unit or nil end
    return type(unit)=="string" and unit or fallback
end
local function attach(owner,fallback)
    if not owner or seen[owner] or combat() then return end
    local unit=unitFor(owner,fallback)
    if unit~="player" and unit~="target" and not (type(unit)=="string" and unit:match("^party[1-4]$")) then return end
    local health=owner.healthBar or owner.healthbar
    -- Forever/Camelot uses the modern nested player frame. Resolve it while
    -- unlocked; only our pre-created display changes during combat.
    if owner==PlayerFrame then
        health=read(PlayerFrame_GetHealthBar) or health or PlayerFrameHealthBar
    end
    if not health and owner.GetHealthBar then health=read(owner.GetHealthBar,owner) end
    if not health then return end
    local labelFrame=CreateFrame("Frame",nil,UIParent)
    labelFrame:SetSize(28,14); labelFrame:EnableMouse(false)
    labelFrame:SetFrameStrata(read(owner.GetFrameStrata,owner) or "MEDIUM")
    labelFrame:SetFrameLevel(health:GetFrameLevel()+4)
    labelFrame:SetPoint("LEFT",health,"RIGHT",26,0)
    local label=labelFrame:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    -- Leave the first 22 pixels beside the bar for the existing Purify icon.
    label:SetAllPoints(labelFrame)
    label:SetTextColor(.4,1,.73); label:SetJustifyH("LEFT")
    local entry={owner=owner,unit=unit,health=health,label=label,labelFrame=labelFrame}
    entries[#entries+1]=entry; seen[owner]=entry; hide(entry)
end
discover=function()
    if combat() or not enabled() then return end
    attach(PlayerFrame,"player"); attach(TargetFrame,"target")
    for i=1,5 do
        attach(_G["CompactPartyFrameMember"..i])
        attach(_G["CompactRaidFrame"..i])
        if i<=4 then attach(_G["PartyMemberFrame"..i],"party"..i) end
        if PartyFrame then attach(PartyFrame["MemberFrame"..i]) end
    end
    if PartyFrame and PartyFrame.PartyMemberFramePool then
        for frame in PartyFrame.PartyMemberFramePool:EnumerateActive() do attach(frame) end
    end
    for _,entry in ipairs(entries) do
        entry.unit=unitFor(entry.owner,entry.unit)
    end
end
local function missingAura(unit,record)
    -- Optional early-removal correction only when the client explicitly permits
    -- public aura access. No aura queries in combat or visibility inference.
    if combat() or GetTime()-record.start<1 then return false end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and read(C_Secrets.ShouldAurasBeSecret)~=false then return false end
    if record.auraChecked and GetTime()-record.auraChecked<1 then return false end
    record.auraChecked=GetTime()
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not get or not record.name then return false end
    local ok,aura=pcall(get,unit,record.name,"HELPFUL|PLAYER")
    return ok and public(aura) and aura==nil
end
draw=function()
    if not enabled() then clear(); return end
    local now=GetTime()
    for guid,record in pairs(records) do if now>=record.expires then records[guid]=nil end end
    for _,entry in ipairs(entries) do
        local unit=unitFor(entry.owner,entry.unit)
        local supported=unit=="player" or unit=="target" or (type(unit)=="string" and unit:match("^party[1-4]$"))
        if supported then entry.unit=unit end
        local guid=supported and identity(unit)
        local record=guid and records[guid]
        if not record or read(entry.owner.IsVisible,entry.owner)~=true then hide(entry)
        else
            local dead=read(UnitIsDeadOrGhost,unit)
            if dead==true or missingAura(unit,record) then records[guid]=nil; hide(entry)
            else
                local seconds=math.ceil(record.expires-now)
                if seconds>0 then
                    entry.label:SetText(seconds.."s")
                    if seconds<=3 then entry.label:SetTextColor(1,.72,.25)
                    else entry.label:SetTextColor(.4,1,.73) end
                    entry.labelFrame:Show()
                else hide(entry) end
            end
        end
    end
    if not next(records) then driver:SetScript("OnUpdate",nil) end
end
local function startTicker()
    local elapsed=0
    driver:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt; if elapsed<.2 then return end; elapsed=0; draw()
    end)
    draw()
end
local function targetIdentity(name)
    if type(name)~="string" or name=="" then return end
    local found
    for _,unit in ipairs({"player","party1","party2","party3","party4","target","mouseover"}) do
        local guid=identity(unit)
        local names=unit=="player" and selfNames or namesFor(unit)
        if type(guid)=="string" and names[name] then
            if found and found~=guid then return end -- ambiguous same-name players
            found=guid
        end
    end
    return found
end
function ForeverQOLSetRenewEstimate(value)
    if not ForeverQOLDB then return end
    ForeverQOLDB.renewEstimate=not not value
    if not value then clear() elseif not combat() then samplePlayer(); discover() end
end
function ForeverQOLRenewStatus()
    local active,visible=0,0
    for _ in pairs(records) do active=active+1 end
    for _,entry in ipairs(entries) do if entry.labelFrame:IsShown() then visible=visible+1 end end
    local message="FQOL "..spellLabel..": enabled="..tostring(not not enabled())..", frames="..#entries..", active="..active..", visible="..visible
        ..". Sent: "..lastSent..". Success: "..lastSuccess
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(message) end
    return message
end

driver:SetScript("OnEvent",function(_,event,unit,a,b,c)
    if event=="ADDON_LOADED" and unit~="ForeverQOL" and unit~="Blizzard_UnitFrame" and unit~="Blizzard_CompactRaidFrames" then return end
    if event=="UNIT_AURA" then
        if not public(unit) or type(unit)~="string" or (unit~="player" and unit~="target" and not unit:match("^party[1-4]$")) then return end
        if unit=="player" and event=="UNIT_AURA" then samplePlayer() end
        if next(records) then draw() end
        return
    end
    if event=="UNIT_SPELLCAST_SENT" then
        if not public(unit) or unit~="player" then return end
        if not enabled() then lastSent="timer inactive"; return end
        if not public(a) or not public(b) or not public(c) then lastSent="cast identity restricted by client"; return end
        if type(a)~="string" or type(b)~="string" or not trackedSpells[c] then return end
        lastSent=spellLabel.." received"
        for guid,sent in pairs(pending) do if GetTime()-sent.time>5 then pending[guid]=nil end end
        samplePlayer()
        local guid=targetIdentity(a)
        if not guid then lastSent=spellLabel.." recipient unavailable ("..a:sub(1,80)..")"
        else lastSent=spellLabel.." prepared" end
        if guid then
            pending[b]={target=guid,spell=c,time=GetTime()}
        end
        return
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        if not public(unit) or unit~="player" or not enabled() then return end
        if not public(a) or not public(b) then lastSuccess="cast identity restricted by client"; return end
        if type(a)~="string" or type(b)~="number" then return end
        local sent=pending[a]; pending[a]=nil
        if trackedSpells[b] then lastSuccess=spellLabel.." success without matching prepared cast" end
        if sent and sent.spell==b and GetTime()-sent.time<5 then
            lastSuccess=spellLabel.." timer started"
            local info=read(C_Spell and C_Spell.GetSpellInfo,b)
            local started=GetTime()
            records[sent.target]={start=started,expires=started+expectedDuration,name=type(info)=="table" and public(info.name) and info.name or nil}
            startTicker()
        end
        return
    elseif event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_INTERRUPTED" then
        if public(a) and type(a)=="string" then pending[a]=nil end
        return
    end
    if event=="PLAYER_DEAD" or event=="PLAYER_ENTERING_WORLD" then clear() end
    samplePlayer()
    if not combat() then discover() end
    if event=="UNIT_AURA" or event=="PLAYER_REGEN_ENABLED" then
        if next(records) then draw() end
    end
    for guid,sent in pairs(pending) do if GetTime()-sent.time>5 then pending[guid]=nil end end
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","PLAYER_TARGET_CHANGED",
    "PLAYER_REGEN_ENABLED","PLAYER_DEAD","SPELLS_CHANGED","UNIT_AURA",
    "UNIT_SPELLCAST_SENT","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTED"}) do driver:RegisterEvent(event) end

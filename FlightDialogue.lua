-- Only opens a taxi service. Never invokes TakeTaxiNode or confirms paid gossip.
local frame=CreateFrame("Frame")
local generation,seen,steps,npc,lastClosed=0,{},0,nil,-100
local taxiIcon
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function safeText(v)
    if public(v) and type(v)=="string" then return v end
    return ""
end
local function read(func,...)
    if type(func)~="function" then return end
    local ok,value=pcall(func,...)
    if ok and public(value) then return value end
end
local function normalize(v)
    return safeText(v):lower():gsub("[%s%.%!%?]+$", "")
end
local function snapshot()
    local options,selectOption,text
    if C_GossipInfo and C_GossipInfo.GetOptions and C_GossipInfo.SelectOption then
        options=read(C_GossipInfo.GetOptions)
        selectOption=C_GossipInfo.SelectOption
        text=safeText(read(C_GossipInfo.GetText))
    elseif GetGossipOptions and SelectGossipOption then
        local values={GetGossipOptions()}; options={}
        for i=1,#values,2 do options[#options+1]={name=values[i],type=values[i+1],gossipOptionID=(i+1)/2} end
        selectOption=SelectGossipOption
        text=safeText(read(GetGossipText))
    end
    return options,selectOption,text or ""
end
local function candidate(options,text)
    -- Mixed services or multiple flight choices remain manual.
    if type(options)~="table" or #options~=1 then return end
    local o=options[1]
    if not public(o) or type(o)~="table" then return end
    for _,field in ipairs({"gossipOptionID","type","icon","overrideIconID","status","flags","cost","money","boxMoney","isAvailable","isLocked","isDisabled","isBoxed","boxText","spellID"}) do
        if not public(o[field]) then return end
    end
    if type(o.gossipOptionID)~="number" then return end
    if (o.cost and o.cost~=0) or (o.money and o.money~=0) or (o.boxMoney and o.boxMoney~=0)
        or (o.flags and o.flags~=0) or (o.spellID and o.spellID~=0) or o.isBoxed
        or safeText(o.boxText)~="" or o.isAvailable==false or o.isLocked or o.isDisabled then return end
    local available=Enum and Enum.GossipOptionStatus and Enum.GossipOptionStatus.Available or 0
    if o.status~=nil and o.status~=available then return end
    if safeText(o.name):match("^%s*<") then return end -- Narrative actions stay manual.
    local icon=o.overrideIconID or o.icon
    local identified=o.type=="taxi" or (taxiIcon and icon==taxiIcon)
        or normalize(icon)=="interface\\gossipframe\\taxigossipicon"
    if not identified then
        -- Narrow English compatibility fallback, only with flight-themed NPC text.
        local name=normalize(o.name)
        local intro=text:lower()
        local flightIntro=intro:find("gryphon",1,true) or intro:find("wyvern",1,true) or intro:find("flight",1,true)
        identified=flightIntro and (name=="sure! let's go for a ride" or name=="i need a ride" or name=="show me where i can fly")
    end
    if not identified then return end
    -- Include page text and option ID, so distinct introduction pages can advance.
    return o.gossipOptionID,text.."\031"..tostring(o.gossipOptionID).."\031"..safeText(o.name)
end
local function attempt(token)
    if token~=generation or not ForeverQOLDB or ForeverQOLDB.autoFlightDialogue==false
        or IsShiftKeyDown() or (InCombatLockdown and InCombatLockdown()) then return end
    if TaxiFrame and TaxiFrame:IsShown() then return end
    if GossipFrame and not GossipFrame:IsShown() then return end
    local options,selectOption,text=snapshot()
    if C_GossipInfo then
        for _,getter in ipairs({C_GossipInfo.GetAvailableQuests or false,C_GossipInfo.GetActiveQuests or false}) do
            local quests=read(getter)
            if type(quests)=="table" and next(quests) then return end
        end
    end
    local id,key=candidate(options,text)
    if not id or seen[key] or steps>=8 then return end
    seen[key]=true; steps=steps+1 -- before selection: synchronous events cannot repeat it
    local ok=pcall(selectOption,id) -- no confirmation, code, cost override or retry
    if not ok then generation=generation+1 end
end
frame:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" then
        if addon~="ForeverQOL" then return end
        if ForeverQOLDB.autoFlightDialogue==nil then ForeverQOLDB.autoFlightDialogue=true end
        taxiIcon=read(GetFileIDFromPath,"Interface\\GossipFrame\\TaxiGossipIcon")
        if type(taxiIcon)~="number" or taxiIcon<=0 then taxiIcon=nil end
    elseif event=="GOSSIP_SHOW" then
        local guid=read(UnitGUID,"npc")
        if guid~=npc or GetTime()-lastClosed>1 and lastClosed>=0 then
            seen,steps={},0
        end
        npc=guid; lastClosed=-100
        generation=generation+1
        local token=generation
        if C_Timer and C_Timer.After then C_Timer.After(0,function() attempt(token) end) end
    elseif event=="GOSSIP_CLOSED" then
        generation=generation+1
        lastClosed=GetTime()
    elseif event=="TAXIMAP_OPENED" or event=="PLAYER_ENTERING_WORLD" then
        generation=generation+1; seen,steps,npc={},0,nil
    end
end)
for _,event in ipairs({"ADDON_LOADED","GOSSIP_SHOW","GOSSIP_CLOSED","TAXIMAP_OPENED","PLAYER_ENTERING_WORLD"}) do frame:RegisterEvent(event) end

-- Observe class plans. PLPWR requests snapshots; edits always belong to the local player.
local classes={"WARRIOR","ROGUE","PRIEST","DRUID","PALADIN","HUNTER","MAGE","WARLOCK","SHAMAN"}
local labels={["1"]="Wisdom",["2"]="Might",["3"]="Kings",["4"]="Salvation",["5"]="Light",
    ["6"]="Sanctuary",["7"]="Sacrifice",["8"]="Horn",n="—",["0"]="—",a="Auto",x="Off"}
local codes={might="2",wisdom="1",kings="3",off="x",auto="a"}
local prefix="FQOLBless1"
local peers,order={},{}
local selected,lastPlan,lastRequest,channel
local frame=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
frame:SetSize(308,346)
frame:SetPoint("RIGHT",UIParent,"RIGHT",-100,0)
frame:SetClampedToScreen(true); frame:SetToplevel(true)
ForeverQOLStyleSettingsPanel(frame)
frame:Hide()
local handle=CreateFrame("Frame",nil,frame)
handle:SetPoint("TOPLEFT",4,-4)
handle:SetPoint("TOPRIGHT",-92,-4)
handle:SetHeight(30)
frame:SetMovable(true)
handle:EnableMouse(true)
handle:RegisterForDrag("LeftButton")
handle:SetScript("OnDragStart",function() frame:StartMoving() end)
local function savePosition()
    frame:StopMovingOrSizing()
    local point,_,relativePoint,x,y=frame:GetPoint()
    ForeverQOLDB.blessingPanelPosition={point,relativePoint,x,y}
end
handle:SetScript("OnDragStop",savePosition)
handle:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_TOP")
    GameTooltip:SetText("Drag to move the blessing panel")
    GameTooltip:Show()
end)
handle:SetScript("OnLeave",function() GameTooltip:Hide() end)
local headerBand=frame:CreateTexture(nil,"BACKGROUND",nil,1)
headerBand:SetPoint("TOPLEFT",4,-4)
headerBand:SetPoint("TOPRIGHT",-4,-4)
headerBand:SetHeight(31)
headerBand:SetColorTexture(.13,.21,.32,1)
local title=frame:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSection")
title:SetPoint("TOPLEFT",13,-10)
title:SetTextColor(1,.82,.36)
local function rule(y)
    local line=frame:CreateTexture(nil,"ARTWORK")
    line:SetPoint("TOPLEFT",12,y)
    line:SetPoint("TOPRIGHT",-12,y)
    line:SetHeight(1)
    line:SetColorTexture(.63,.47,.23,.55)
end
rule(-60)
rule(-273)
for i,class in ipairs(classes) do
    local y=-64-(i-1)*23
    if i%2==1 then
        local stripe=frame:CreateTexture(nil,"BACKGROUND",nil,1)
        stripe:SetPoint("TOPLEFT",11,y)
        stripe:SetPoint("TOPRIGHT",-11,y)
        stripe:SetHeight(22)
        stripe:SetColorTexture(.23,.37,.53,.32)
    end
    local caption=frame:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    caption:SetPoint("TOPLEFT",39,y-4)
    caption:SetWidth(82)
    caption:SetJustifyH("LEFT")
    caption:SetWordWrap(false)
    caption:SetMaxLines(1)
    caption:SetText(LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class:sub(1,1)..class:sub(2):lower())
end
local icons={"Spell_Holy_SealOfWisdom","Spell_Holy_FistOfJustice","Spell_Magic_MageArmor",
    "Spell_Holy_SealOfSalvation","Spell_Holy_PrayerOfHealing02","Spell_Nature_LightningShield",
    "Spell_Holy_SealOfSacrifice","INV_Misc_Horn_03"}
local columns={}
for col=1,3 do
    local x=135+(col-1)*62
    local header=frame:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    header:SetPoint("TOP",frame,"TOPLEFT",x,-42)
    header:SetWidth(59)
    header:SetWordWrap(false)
    header:SetTextColor(1,.82,.52)
    header:SetMaxLines(1)
    header:SetJustifyH("CENTER")
    columns[col]={header=header}
    for i,class in ipairs(classes) do
        local y=-64-(i-1)*23
        if col==1 then
            local tex=frame:CreateTexture(nil,"ARTWORK")
            tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            local coords=CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
            if coords then tex:SetTexCoord(unpack(coords)) end
            tex:SetSize(20,20)
            tex:SetPoint("TOPLEFT",13,y-1)
        end
        local cell=CreateFrame(col==1 and "Button" or "Frame",nil,frame)
        cell:SetSize(24,22)
        cell:SetPoint("TOP",frame,"TOPLEFT",x,y)
        cell:EnableMouse(true)
        cell.border=cell:CreateTexture(nil,"BACKGROUND")
        cell.border:SetAllPoints()
        cell.border:SetColorTexture(1,.06,.06,1)
        cell.icon=cell:CreateTexture(nil,"ARTWORK")
        cell.state=cell:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        cell.state:SetPoint("CENTER")
        cell.icon:SetSize(20,20)
        cell.icon:SetPoint("CENTER")
        cell:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(self.hint)
            GameTooltip:Show()
        end)
        cell:SetScript("OnLeave",function() GameTooltip:Hide() end)
        columns[col][i]=cell
    end
end
local function button(caption,x,y,w,callback)
    local b=CreateFrame("Button",nil,frame)
    ForeverQOLStyleSettingsButton(b)
    b:SetSize(w,24)
    b:SetPoint("TOPLEFT",x,y)
    b:SetText(caption)
    b:SetScript("OnClick",callback)
    return b
end
local samples={
    {name="Arden",source="PallyPower",plan="223311131"},
    {name="Bryn",source="Forever QOL",plan="231122axx"},
}
local plan,cycle,edit,autoButton
local page=1
local preview
local dismissed=false
local function draw()
    if not preview and (dismissed or not selected) then frame:Hide(); return end
    local members={{name="You",source="Forever QOL",plan=plan()}}
    if preview then
        for _,peer in ipairs(samples) do members[#members+1]=peer end
    else
        for _,key in ipairs(order) do members[#members+1]=peers[key] end
    end
    local pages=math.max(1,math.ceil((#members-1)/2))
    page=math.min(page,pages)
    title:SetText(preview and "Blessing preview" or "Group blessings")
    cycle:SetShown(pages>1)
    cycle:SetText(page.."/"..pages)
    for i,class in ipairs(classes) do
        local counts={}
        for _,peer in ipairs(members) do
            local code=peer.plan and peer.plan:sub(i,i)
            if code and icons[tonumber(code)] then counts[code]=(counts[code] or 0)+1 end
        end
        for col,column in ipairs(columns) do
            local peer=members[col==1 and 1 or (page-1)*2+col]
            local cell=column[i]
            if i==1 then column.header:SetText(peer and peer.name or "") end
            cell:SetShown(peer~=nil)
            if peer then
                local code=peer.plan and peer.plan:sub(i,i)
                local art=code and icons[tonumber(code)]
                local overlap=(counts[code] or 0)>1
                cell.border:SetShown(overlap)
                cell.icon:SetTexture("Interface\\Icons\\"..(art or "INV_Misc_QuestionMark"))
                cell.icon:SetShown(art~=nil)
                cell.state:SetText(art and "" or code=="a" and "A" or code and "-" or "...")
                cell.hint=peer.name.." ("..(peer.source or "Awaiting reply")..")\n"..class..": "..(labels[code] or "Unknown")
                    ..(overlap and "\n|cffff5555Duplicate blessing|r" or "")
                if col==1 then
                    local saved=ForeverQOLGetClassBuffSelection(class)
                    cell.hint=cell.hint.."\nSelected: "..(saved=="inherit" and "Party default" or labels[codes[saved]] or "Auto")
                        ..(InCombatLockdown() and "\nLeave combat to change." or "\nLeft-click: next   Right-click: previous")
                end
            end
        end
    end
    frame:Show()
end
cycle=button("",224,-7,47,function()
    page=page % math.max(1,math.ceil(#order/2))+1
    draw()
end)
local close=CreateFrame("Button",nil,frame)
ForeverQOLStyleSettingsButton(close)
close:SetSize(24,24)
close:SetPoint("TOPRIGHT",-7,-7)
ForeverQOLCreateSettingsIcon(close,"Close",18):SetPoint("CENTER")
close:SetScript("OnClick",function()
    preview=nil
    dismissed=selected~=nil
    draw()
end)
function ForeverQOLOpenBlessingPanel()
    dismissed=false
    if not selected and not preview then
        print("Forever QOL: No other paladin in your group. Use the blessing panel preview to try it solo.")
    end
    draw()
end
edit=button("Edit my blessings",12,-281,284,function()
    if not InCombatLockdown() then ForeverQOLOpenMiniAssignments() end
end)
function ForeverQOLToggleBlessingPreview()
    preview=not preview and 1 or nil
    page=1
    draw()
end
local function send(tag,message)
    if channel then C_ChatInfo.SendAddonMessage(tag,message,channel) end
end
autoButton=button("Avoid overlaps",12,-310,284,function()
    if InCombatLockdown() then return end
    ForeverQOLDB.avoidBlessingOverlap=not ForeverQOLDB.avoidBlessingOverlap
    lastPlan=nil
    draw()
end)
local function autoLabel()
    autoButton:SetText("Avoid overlaps: "..(ForeverQOLDB and ForeverQOLDB.avoidBlessingOverlap and "On" or "Off"))
end
autoButton:SetScript("OnShow",autoLabel)
autoButton:HookScript("OnClick",autoLabel)
local function refreshCombatState()
    local editable=not InCombatLockdown()
    edit:SetEnabled(editable)
    autoButton:SetEnabled(editable)
end
local physical={WARRIOR=true,ROGUE=true,HUNTER=true}
function ForeverQOLCoordinatedBlessing(class,choice)
    if not channel or not ForeverQOLDB.avoidBlessingOverlap or choice=="off" then return choice end
    local slot
    for i,c in ipairs(classes) do if c==class then slot=i; break end end
    if not slot then return choice end
    local taken,coordinating={},false
    local mine=ForeverQOLBuffRecipientKey("player")
    if not mine then return choice end
    for full,peer in pairs(peers) do
        if peer.plan then
            -- All cooperating clients must resolve Auto, including the first.
            -- Only earlier cooperating peers and fixed plans reserve spells.
            if peer.adjusting then coordinating=true end
            if not peer.adjusting or full:lower():gsub("%s","")<mine:lower():gsub("%s","") then
                local code=peer.plan:sub(slot,slot)
                if icons[tonumber(code)] then taken[code]=true end
            end
        end
    end
    if not coordinating and not next(taken) then return choice end
    if choice~="auto" and not taken[codes[choice]] then return choice end
    local priorities=physical[class] and {"might","kings"} or {"wisdom","kings","might"}
    for _,family in ipairs(priorities) do
        if not taken[codes[family]] and ForeverQOLKnowsBlessing(family) then return family end
    end
    return "off"
end
plan=function()
    local result={}
    for i,class in ipairs(classes) do
        local choice=ForeverQOLGetClassBuffSelection(class)
        if choice=="inherit" then choice=ForeverQOLGetBuffAssignmentSelection() end
        choice=ForeverQOLCoordinatedBlessing(class,choice)
        result[i]=codes[choice] or "a"
    end
    return table.concat(result)
end
local function sendClassSnapshot(value)
    -- Six unknown rank/talent pairs, followed by the nine Forever class assignments.
    local assignments=value:gsub("[ax]","n")
    send("PLPWR","SELF nnnnnnnnnnnn@"..assignments)
end
local function publish(force)
    local value=plan()
    if force or value~=lastPlan then
        draw()
        send(prefix,ForeverQOLDB.avoidBlessingOverlap and "AUTO1" or "AUTO0")
        send(prefix,"P "..value)
        sendClassSnapshot(value)
        lastPlan=value
    end
end
-- Cycle the saved preference, even when overlap avoidance adjusts the displayed plan.
local rotation={"inherit","might","wisdom","kings","off"}
for index,class in ipairs(classes) do
    local cell=columns[1][index]
    cell:RegisterForClicks("LeftButtonUp","RightButtonUp")
    cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
    cell:SetScript("OnClick",function(self,mouse)
        if InCombatLockdown() then return end
        local current=ForeverQOLGetClassBuffSelection(class)
        local position=1
        for i,mode in ipairs(rotation) do if mode==current then position=i; break end end
        local step=mouse=="RightButton" and -1 or 1
        local mode=rotation[(position-1+step)%#rotation+1]
        if ForeverQOLSetClassBuffAssignment(class,mode) then
            publish(true)
            if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
        end
    end)
end
local function rebuild()
    local found={}
    local raid=IsInRaid()
    local category=LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance)
    local instanceGroup=category and IsInGroup(category) and IsInInstance and IsInInstance()
    local nextChannel=instanceGroup and "INSTANCE_CHAT" or raid and "RAID" or "PARTY"
    local changed=channel~=nextChannel
    if select(2,UnitClass("player"))=="PALADIN" then
        for i=1,(raid and GetNumGroupMembers() or GetNumSubgroupMembers()) do
            local unit=(raid and "raid" or "party")..i
            local connected=not UnitIsConnected or UnitIsConnected(unit)
            if not (issecretvalue and issecretvalue(connected)) and connected~=false
                and UnitExists(unit) and not UnitIsUnit(unit,"player") and select(2,UnitClass(unit))=="PALADIN" then
                local name,realm=UnitFullName(unit)
                if not (issecretvalue and (issecretvalue(name) or issecretvalue(realm))) and type(name)=="string" then
                    local full=name.."-"..((realm and realm~="") and realm or GetNormalizedRealmName())
                    found[full]=peers[full] or {name=name}
                    found[full].unitName=GetUnitName and GetUnitName(unit,true)
                    if not peers[full] then changed=true end
                end
            end
        end
    end
    for full in pairs(peers) do if not found[full] then changed=true end end
    peers=found
    order={}
    for key in pairs(peers) do order[#order+1]=key end
    table.sort(order)
    selected=peers[selected] and selected or order[1]
    channel=selected and nextChannel
    if not selected then dismissed=false end

    refreshCombatState()
    draw()
    if not channel then lastPlan=nil; lastRequest=nil; return end
    if changed or not lastRequest or GetTime()-lastRequest>=60 then
        lastRequest=GetTime()
        send("PLPWR","REQ")
        send(prefix,"?")
        for full,peer in pairs(peers) do
            if not peer.plan then C_ChatInfo.SendAddonMessage(prefix,"?","WHISPER",full) end
        end
        publish(true)
    else publish(false) end
end
local function peerFor(name)
    if peers[name] then return peers[name] end
    local function normalized(full)
        return full:lower():gsub("[%s%p]","")
    end
    local match
    local qualified=name:find("-",1,true)
    for full,peer in pairs(peers) do
        local alias=peer.unitName
        if normalized(qualified and full or peer.name)==normalized(name) or
            (type(alias)=="string" and not (issecretvalue and issecretvalue(alias)) and normalized(alias)==normalized(name)) then
            if match then return end
            match=peer
        end
    end
    return match
end
local lastPPReply
local function receive(tag,msg,distribution,sender,alternate)
    if issecretvalue and (issecretvalue(tag) or issecretvalue(msg) or issecretvalue(distribution)) then return end
    if not channel or (distribution~="PARTY" and distribution~="RAID" and distribution~="INSTANCE_CHAT" and distribution~="WHISPER") then return end
    if tag~=prefix and tag~="PLPWR" then return end
    local function readable(v) return not (issecretvalue and issecretvalue(v)) and type(v)=="string" end
    if readable(alternate) and alternate:find("-",1,true) and (not readable(sender) or not sender:find("-",1,true)) then
        sender=alternate
    end
    if not readable(sender) then return end
    local peer=peerFor(sender)
    if not peer then return end
    if tag==prefix then
        if msg=="AUTO1" or msg=="AUTO0" then peer.adjusting=msg=="AUTO1"; draw(); return end
        if msg=="?" then
            if not peer.lastReply or GetTime()-peer.lastReply>=1 then
                peer.lastReply=GetTime()
                C_ChatInfo.SendAddonMessage(prefix,ForeverQOLDB.avoidBlessingOverlap and "AUTO1" or "AUTO0","WHISPER",sender)
                C_ChatInfo.SendAddonMessage(prefix,"P "..plan(),"WHISPER",sender)
            end
            return
        end
        local value=msg:match("^P ([123ax]+)$")
        if value and #value==9 then peer.source="Forever QOL"; peer.plan=value end
    elseif tag=="PLPWR" then
        if msg=="REQ" then
            if not lastPPReply or GetTime()-lastPPReply>=1 then
                sendClassSnapshot(plan())
                lastPPReply=GetTime()
            end
            return
        end
        if peer.source=="Forever QOL" then return end
        local value=msg:match("^SELF [0-9a-fn]+@([0-8n]+)")
        if value and #value>=9 then peer.source="PallyPower"; peer.plan=value:sub(1,9)
        else
            local name,slot,skill=msg:match("^ASSIGN (.+) ([1-9]) ([0-8])$")
            if name and peerFor(name)==peer and peer.plan then
                slot=tonumber(slot)
                peer.plan=peer.plan:sub(1,slot-1)..skill..peer.plan:sub(slot+1)
            end
        end
    else return end
    draw()
end
local driver=CreateFrame("Frame")
local paladin=ForeverQOLBuffClass()=="PALADIN"
driver:RegisterEvent("PLAYER_LOGIN")
if paladin then
    driver:RegisterEvent("CHAT_MSG_ADDON")
    pcall(driver.RegisterEvent,driver,"CHAT_MSG_ADDON_LOGGED")
    driver:RegisterEvent("GROUP_ROSTER_UPDATE")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
end
local ready,dirty,elapsed=false,true,0
driver:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then
        if paladin then
            C_ChatInfo.RegisterAddonMessagePrefix(prefix)
            C_ChatInfo.RegisterAddonMessagePrefix("PLPWR")
        end
        local pos=ForeverQOLDB and ForeverQOLDB.blessingPanelPosition
        if pos then
            frame:ClearAllPoints()
            frame:SetPoint(pos[1],UIParent,pos[2],pos[3],pos[4])
        end
        ready=paladin
    elseif event=="CHAT_MSG_ADDON" or event=="CHAT_MSG_ADDON_LOGGED" then receive(...); return
    elseif event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_REGEN_ENABLED" then refreshCombatState(); return end
    dirty=true
end)
if not paladin then return end
driver:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if not ready or elapsed<1 then return end
    elapsed=0
    if dirty or (channel and lastRequest and GetTime()-lastRequest>=60) then
        dirty=false
        rebuild()
    elseif channel or preview then
        if channel then publish(false) elseif preview then draw() end
    end
end)

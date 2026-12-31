local bar=CreateFrame("Button","ForeverQOLStatusBar",UIParent)
bar:SetPoint("TOP",UIParent,"TOP",0,0)
bar:SetSize(52,10)
bar:EnableMouse(true)
bar:RegisterForClicks("RightButtonUp")
local presets={
    Slim={height=16,icon=12,font=9,xp=2,rep=2,spacing=2},
    Compact={height=20,icon=14,font=10,xp=4,rep=4,spacing=4},
    Balanced={height=24,icon=18,font=12,xp=6,rep=6,spacing=6},
    Large={height=28,icon=22,font=13,xp=8,rep=8,spacing=8},
}
local limits={height={14,32},icon={10,24},font={8,14},xp={2,10},rep={2,10},spacing={0,16}}
local function appearance(key)
    local saved=ForeverQOLDB.statusAppearance or {}
    local value=saved[key]
    -- Tall presets from 0.1.257 no longer need room for inline text.
    if key=="rep" and (tonumber(value) or 0)>10 then
        return (presets[saved.preset] or presets.Compact).rep
    end
    if limits[key] then
        return math.max(limits[key][1],math.min(limits[key][2],tonumber(value) or presets.Balanced[key]))
    end
    if key=="preset" then return value or "Balanced" end
    if value~=nil then return value end
    return key=="separators"
end
ForeverQOLBarAppearance=appearance
function ForeverQOLSetBarAppearance(key,value)
    local saved=ForeverQOLDB.statusAppearance or {}
    if key=="preset" then
        saved={preset=value}
        for k,v in pairs(presets[value]) do saved[k]=v end
    else saved[key]=value; saved.preset="Custom" end
    ForeverQOLDB.statusAppearance=saved
    ForeverQOLRefreshStatusBar()
end
local sizes={}
-- The size of one real screen pixel in a frame's own units. Lines, icons and
-- letters that start or end between two pixels look blurred.
local function pixelOf(frame)
    local height
    if GetPhysicalScreenSize then height=select(2,GetPhysicalScreenSize()) end
    if type(height)~="number" or height<=0 then height=768 end
    return 768/height/frame:GetEffectiveScale()
end
local background=bar:CreateTexture(nil,"BACKGROUND")
background:SetPoint("TOPLEFT")
background:SetPoint("TOPRIGHT")
background:SetHeight(20)
background:SetTexture("Interface\\Buttons\\WHITE8X8")
background:SetGradient("VERTICAL",CreateColor(.034,.042,.047,.96),CreateColor(.12,.135,.14,.96))
local function trimLine()
    local line=bar:CreateTexture(nil,"ARTWORK")
    line:SetColorTexture(.58,.46,.28,.68)
    return line
end
local trims={}
for _,corner in ipairs({"TOPLEFT","TOPRIGHT"}) do
    local edge=trimLine()
    edge:SetPoint(corner:gsub("TOP","BOTTOM"),bar,corner:gsub("TOP","BOTTOM"))
    edge:SetPoint(corner,bar,corner)
    trims[#trims+1]=edge
end
local text=bar:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
text:SetPoint("TOPLEFT",8,-4)
local accent=trimLine()
accent:SetPoint("TOPLEFT"); accent:SetPoint("TOPRIGHT")
local base=trimLine()
base:SetPoint("BOTTOMLEFT",background); base:SetPoint("BOTTOMRIGHT",background); base:SetAlpha(.5)
local pinDivider=bar:CreateTexture(nil,"ARTWORK")
pinDivider:SetColorTexture(.66,.56,.38,.5)
bar:Hide()

local function numeric(value)
    return (not issecretvalue or not issecretvalue(value)) and type(value)=="number"
        and value==value and math.abs(value)<math.huge
end
local function progressRow(r,g,b)
    local row=CreateFrame("StatusBar",nil,bar)
    row:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    row:SetStatusBarColor(r,g,b)
    row:SetHeight(13)
    row:EnableMouse(false)
    local track=row:CreateTexture(nil,"BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(.1,.13,.15,1)
    row.label=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    row.label:SetPoint("CENTER")
    row:Hide()
    return row
end
local xpRow=progressRow(1,1,1)
xpRow:SetHeight(10.4)
xpRow:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
xpRow:SetStatusBarColor(.24,.39,.84)
local fill=xpRow:GetStatusBarTexture()
local guideMark
local function syncGuideMark()
    local api=Polestar and Polestar.QoL and Polestar.QoL.XPMark
    local original=api and api.frame
    xpRow.label:Show()
    if not (xpRow:IsShown() and original and original:IsShown() and
        original.Label and api.NewDemo and api.FillDemo) then
        if guideMark then guideMark:Hide() end
        return
    end
    if not guideMark then
        guideMark=api.NewDemo(xpRow)
        guideMark:EnableMouse(false)
        guideMark:SetFrameLevel(xpRow:GetFrameLevel()+1)
    end
    api.FillDemo(guideMark,original.Label:GetText(),original.share)
    guideMark.Label:ClearAllPoints()
    if original.share and original.share<.5 then
        guideMark.Label:SetPoint("LEFT",guideMark.Tick,"RIGHT",3,0)
    else
        guideMark.Label:SetPoint("RIGHT",guideMark.Tick,"LEFT",-3,0)
    end
    guideMark:Show()
    if guideMark.Label:IsShown() then xpRow.label:Hide() end
end
xpRow.label:SetFont(STANDARD_TEXT_FONT,10,"OUTLINE")
xpRow.label:SetShadowOffset(0,-1)
xpRow.label:SetShadowColor(0,0,0,1)

local function edge(row,anchor,red,green,blue,alpha)
    local line=row:CreateTexture(nil,"ARTWORK",nil,2)
    line:SetPoint(anchor.."LEFT")
    line:SetPoint(anchor.."RIGHT")
    line:SetColorTexture(red,green,blue,alpha)
    return line
end
local highlight=edge(xpRow,"TOP",.72,.85,1,.45)
local shadow=edge(xpRow,"BOTTOM",0,.02,.08,.9)
local tip=xpRow:CreateTexture(nil,"ARTWORK",nil,1)
tip:SetPoint("TOPRIGHT",fill,"TOPRIGHT")
tip:SetPoint("BOTTOMRIGHT",fill,"BOTTOMRIGHT")
tip:SetColorTexture(.82,.94,1,.92)
local divisions={}
for i=1,19 do
    local tick=xpRow:CreateTexture(nil,"ARTWORK",nil,1)
    tick:SetColorTexture(.8,.89,1,i%5==0 and .75 or .45)
    divisions[i]=tick
end
local function alignDivisions(row)
    local pixel=pixelOf(row)
    local width=row:GetWidth()
    highlight:SetHeight(pixel); shadow:SetHeight(pixel); tip:SetWidth(pixel)
    for i,tick in ipairs(divisions) do
        tick:SetSize(pixel,math.min(row:GetHeight()-pixel,(i%5==0 and 6 or 3)*pixel))
        tick:ClearAllPoints()
        tick:SetPoint("BOTTOMLEFT",row,"BOTTOMLEFT",math.floor(width*i/(20*pixel)+.5)*pixel,pixel)
    end
end
xpRow:SetScript("OnSizeChanged",alignDivisions)
xpRow:SetScript("OnShow",alignDivisions)
local petRow=progressRow(.22,.82,.24)
petRow:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
petRow:EnableMouse(true)
petRow:SetScript("OnEnter",function(self)
    local fmt=BreakUpLargeNumbers or tostring
    local xp,cap=self.petXP,self.petCap
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOM")
    GameTooltip:SetText("Hunter pet XP")
    GameTooltip:AddLine(("%s / %s  (%d%%)"):format(fmt(xp),fmt(cap),math.floor(100*xp/cap)),.55,1,.55)
    GameTooltip:Show()
end)
petRow:SetScript("OnLeave",function() GameTooltip:Hide() end)
local function petExperience()
    if ForeverQOLDB.statusBarPetXP==false or select(2,UnitClass("player"))~="HUNTER"
        or not UnitExists("pet") then return end
    local read=GetPetExperience or (C_PetInfo and C_PetInfo.GetPetExperience)
    if type(read)~="function" then return end
    local ok,xp,cap=pcall(read)
    if ok and numeric(xp) and numeric(cap) and xp>=0 and cap>0 and xp<=cap then
        return xp,cap
    end
end
local repRow=progressRow(1,.16,.12)
local function tintReputation(progress)
    -- Red to yellow to green within the current standing.
    local red=1-.87*math.max(0,2*progress-1)
    local green=.16+.76*math.min(1,2*progress)
    repRow:SetStatusBarColor(red,green,.12)
end
-- Keep the label outside the measured track so it never covers a tick or the fill.
local repBadge=CreateFrame("Frame",nil,repRow)
repBadge:SetSize(50,15)
repBadge:SetPoint("TOPLEFT",repRow,"TOPRIGHT")
local badgeLabel=repBadge:CreateFontString(nil,"OVERLAY","GameFontHighlight")
badgeLabel:SetFont(STANDARD_TEXT_FONT,12,"OUTLINE")
badgeLabel:SetPoint("CENTER")
badgeLabel:SetTextColor(1,.89,.48)
local repTip=repRow:CreateTexture(nil,"OVERLAY",nil,6)
repTip:SetPoint("TOPRIGHT",repRow:GetStatusBarTexture(),"TOPRIGHT")
repTip:SetPoint("BOTTOMRIGHT",repRow:GetStatusBarTexture(),"BOTTOMRIGHT")
repTip:SetColorTexture(1,1,.85,1)
local repRim=edge(repRow,"TOP",1,.83,.46,.16)
local repShadow=edge(repRow,"BOTTOM",.16,.09,.03,.85)
local repTicks={}
for i=1,19 do
    local tick=repRow:CreateTexture(nil,"OVERLAY",nil,2)
    repTicks[i]=tick
end
local function alignRep(row)
    local pixel=pixelOf(row)
    local width=row:GetWidth()
    local height=row:GetHeight()
    repTip:SetWidth(2*pixel)
    repRim:SetHeight(pixel); repShadow:SetHeight(pixel)
    repRim:SetShown(height>=4*pixel)
    repShadow:SetShown(height>=4*pixel)
    for i,tick in ipairs(repTicks) do
        tick:ClearAllPoints()
        tick:SetSize((i%5==0 and 2 or 1)*pixel,height)
        tick:SetPoint("BOTTOMLEFT",row,"BOTTOMLEFT",math.floor(width*i/(20*pixel)+.5)*pixel,0)
    end
end
repRow:SetScript("OnSizeChanged",alignRep)
repRow:SetScript("OnShow",alignRep)
-- Preserve each native bar's alpha and leave visibility/layout to Blizzard.
local previousAlpha={}
local function syncNativeBars()
    if InCombatLockdown() then return end
    -- Ticked by the player: hide both, with or without a bar of our own. Never
    -- touched: only a bar that ours replaces.
    local always=ForeverQOLDB.hideNativeProgress==true
    local replace=bar:IsShown() and ForeverQOLDB.hideNativeProgress~=false
    local hideXP=always or replace and xpRow:IsShown()
    local hideRep=always or replace and repRow:IsShown()
    local hidden={}
    if hideXP and MainMenuExpBar then hidden[MainMenuExpBar]=true end
    if hideRep and ReputationWatchBar then hidden[ReputationWatchBar]=true end
    local types=StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
    local containers=StatusTrackingBarManager and StatusTrackingBarManager.barContainers
    if types and containers and (hideXP or hideRep) then
        local replacedAny,otherVisible=false,false
        for _,container in ipairs(containers) do
            local bars=container.bars
            if bars then
                local xp,rep=bars[types.Experience],bars[types.Reputation]
                if hideXP and xp then hidden[xp]=true end
                if hideRep and rep then hidden[rep]=true end
                if container:IsShown() then
                    local replaced,other=false,false
                    for _,child in pairs(bars) do
                        if child:IsShown() then
                            if hidden[child] then replaced=true else other=true end
                        end
                    end
                    if replaced and not other then hidden[container]=true end
                    replacedAny=replacedAny or replaced
                    otherVisible=otherVisible or other
                end
            elseif container:IsShown() then
                otherVisible=true
            end
        end
        -- Shared artwork belongs to the manager on some layouts.
        if replacedAny and not otherVisible then hidden[StatusTrackingBarManager]=true end
    end
    for frame,alpha in pairs(previousAlpha) do
        if not hidden[frame] then
            if frame:GetAlpha()==0 then frame:SetAlpha(alpha) end
            previousAlpha[frame]=nil
        end
    end
    for frame in pairs(hidden) do
        local alpha=frame:GetAlpha()
        if alpha~=0 then
            previousAlpha[frame]=alpha
            frame:SetAlpha(0)
        end
    end
end
local function watched()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local faction=C_Reputation.GetWatchedFactionData()
        if faction then return faction.name,faction.currentReactionThreshold,faction.nextReactionThreshold,faction.currentStanding end
    elseif GetWatchedFactionInfo then
        local name,_,low,high,value=GetWatchedFactionInfo()
        return name,low,high,value
    end
end
local function reputationProgress(low,high,value)
    if high<low then return end
    if high==low then return "Max",1,1 end
    local span=high-low
    local amount=math.max(0,math.min(span,value-low))
    return ("%d%%"):format(math.floor(100*amount/span)),amount,span
end
local function drawRow(row,label,current,limit,offset)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT",0,-offset)
    row:SetPoint("TOPRIGHT",row==repRow and -repBadge:GetWidth() or 0,-offset)
    row:SetMinMaxValues(0,limit)
    row:SetValue(current)
    row.label:SetText(label)
    row:Show()
    return offset+row:GetHeight()
end
local shortcuts={}
local ownPinName="Forever QOL"
local ownPin={
    icon="Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp",
    OnClick=function(self,mouse) ForeverQOLLauncherClick(self,mouse,false) end,
}
local cheapPinName="Cheap Upgrades"
local cheapPin={
    icon="Interface\\AddOns\\CheapUpgrades\\Media\\minimap",
    OnClick=function(self,mouse) CheapUpgrades_OnAddonCompartmentClick(self,mouse) end,
}
local function pinObject(library,name)
    if name==ownPinName then return ownPin end
    if name==cheapPinName and type(CheapUpgrades_OnAddonCompartmentClick)=="function" then return cheapPin end
    return library and library:GetDataObjectByName(name)
end
local function broker()
    return LibStub and LibStub("LibDataBroker-1.1",true)
end
local function options()
    local db=ForeverQOLDB
    db.statusItems=db.statusItems or {}
    if db.statusItems.performance~=nil then
        for _,key in ipairs({"fps","ping","memory"}) do
            if db.statusItems[key]==nil then db.statusItems[key]=db.statusItems.performance end
        end
        db.statusItems.performance=nil
    end
    db.statusPins=db.statusPins or {ForeverDungeonJournal=true}
    if db.statusPins[ownPinName]==nil then db.statusPins[ownPinName]=true end
    return db.statusItems,db.statusPins
end
local function updatePins(offset,pins)
    local library=broker()
    for _,button in pairs(shortcuts) do button:Hide() end
    local names={}
    for name,on in pairs(pins) do
        if on and pinObject(library,name) then names[#names+1]=name end
    end
    table.sort(names)
    for _,name in ipairs(names) do
        local obj=pinObject(library,name)
        if type(obj.OnClick)=="function" then
            local button=shortcuts[name]
            if not button then
                button=CreateFrame("Button",nil,bar)
                button:SetSize(19,18)
                button.icon=button:CreateTexture(nil,"ARTWORK")
                button.icon:SetSize(14,14); button.icon:SetPoint("CENTER")
                if obj==ownPin or obj==cheapPin then button:RegisterForClicks("LeftButtonUp","RightButtonUp") end
                button:SetScript("OnClick",function(self,mouse) obj.OnClick(self,mouse) end)
                button:SetScript("OnEnter",function(self)
                    if obj==cheapPin and CheapUpgrades_OnAddonCompartmentEnter then
                        CheapUpgrades_OnAddonCompartmentEnter(nil,self)
                        return
                    end
                    GameTooltip:SetOwner(self,"ANCHOR_BOTTOM"); GameTooltip:SetText(name)
                    if obj==ownPin then GameTooltip:AddLine("Left-click: settings"); GameTooltip:AddLine("Right-click: quick menu") end
                    GameTooltip:Show()
                end)
                button:SetScript("OnLeave",function() GameTooltip:Hide() end)
                shortcuts[name]=button
            end
            local art=obj.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
            button.icon:SetTexture(art)
            -- No "TRILINEAR" filter here: with a game icon it crashes the client.
            -- Game icons have a frame of their own that turns to mud at this size.
            if type(obj.iconCoords)=="table" and #obj.iconCoords>=4 then button.icon:SetTexCoord(unpack(obj.iconCoords))
            elseif type(art)=="number" or tostring(art):lower():find("^interface[\\/]icons[\\/]") then button.icon:SetTexCoord(.08,.92,.08,.92)
            else button.icon:SetTexCoord(0,1,0,1) end
            button:SetSize(sizes.icon+2*sizes.pad,sizes.height); button.icon:SetSize(sizes.icon,sizes.icon)
            button:ClearAllPoints(); button:SetPoint("TOPLEFT",offset,0); button:Show()
            offset=offset+button:GetWidth()
        end
    end
    return offset
end
local function pingText(ms)
    local color=ms<=220 and "66dc81" or ms<500 and "ffa54a" or "ff6363"
    return ("|cff%s%d|r"):format(color,ms)
end
local cells={}
local ids={tracker="XP",money="Gold",bags="Bag",gear="Repair",fps="Performance",ping="Performance",memory="Performance",loot="LootType"}
local farming = ForeverQOLFarming
local cash = farming.cash
local sessionStart=GetTime()
local gained,lastGain,lastKillXP=0,0,0
-- Match the localized kill message up to the XP amount. Group and rested
-- bonuses may add text after it. Unnamed/non-kill awards have a different prefix.
local killPatterns={}
for key,formatText in pairs(_G) do
    if type(key)=="string" and key:match("^COMBATLOG_XPGAIN_FIRSTPERSON")
        and type(formatText)=="string" and not key:find("UNNAMED") then
        local prefix=formatText:match("^(.-)%%[2]?%$?d")
        if prefix and (prefix:find("%%s") or prefix:find("%%1%$s")) then
            prefix=prefix:gsub("%%1%$s","MOBNAME"):gsub("%%s","MOBNAME")
            prefix=prefix:gsub("([^%w%s])","%%%1"):gsub("MOBNAME",".-")
            killPatterns[#killPatterns+1]="^"..prefix.."(%d+)"
        end
    end
end
killPatterns[#killPatterns+1]="^.- dies, you gain (%d+) experience"
local function recordKill(message)
    if (issecretvalue and issecretvalue(message)) or type(message)~="string" then return end
    for _,pattern in ipairs(killPatterns) do
        local amount=tonumber(message:match(pattern))
        if amount and amount>0 then lastKillXP=amount; return end
    end
end
local lastXP,lastCap,lastLevel
local function sampleXP()
    local xp,cap,level=UnitXP("player"),UnitXPMax("player"),UnitLevel("player")
    if not (numeric(xp) and numeric(cap) and numeric(level)) then return end
    local delta=0
    if lastLevel==level then delta=xp-lastXP
    elseif lastLevel and level==lastLevel+1 then delta=lastCap-lastXP+xp end
    if delta>0 then gained=gained+delta; lastGain=delta end
    lastXP,lastCap,lastLevel=xp,cap,level
end
local xpFields={
    {"remaining","XP to level",true},{"percent","Level complete",true},{"rested","Rested XP"},
    {"kills","Kills to level",true},{"gains","Estimated XP gains"},{"earned","Session XP"},{"rate","Session XP/hour"},
    {"eta","Time to level"},{"time","Session time"},
}
local xpIcons={}
for _,field in ipairs(xpFields) do xpIcons[field[1]]=true end
local function clockDuration(seconds)
    seconds=math.floor(seconds)
    local hours=math.floor(seconds/3600)
    if hours>0 then return ("%d:%02d:%02d"):format(hours,math.floor(seconds/60)%60,seconds%60) end
    return ("%d:%02d"):format(math.floor(seconds/60),seconds%60)
end
local function xpOptions()
    ForeverQOLDB.statusXPFields=ForeverQOLDB.statusXPFields or {}
    return ForeverQOLDB.statusXPFields
end
local function xpEnabled(field)
    local value=xpOptions()[field[1]]
    if value==nil then return field[3]==true end
    return value
end
-- Nothing left to earn: at the highest level, or with experience switched off.
local function xpDone()
    local function yes(fn)
        if type(fn)~="function" then return false end
        local ok,value=pcall(fn)
        return ok and (not issecretvalue or not issecretvalue(value)) and value==true
    end
    if yes(IsPlayerAtEffectiveMaxLevel) or yes(IsXPUserDisabled) then return true end
    local highest=GetMaxPlayerLevel and GetMaxPlayerLevel()
    local level=UnitLevel("player")
    return numeric(highest) and highest>0 and numeric(level) and level>=highest
end
local function xpValues(xp,cap)
    local remaining=math.max(0,cap-xp)
    local seconds=math.max(1,GetTime()-sessionStart)
    local rate=3600*gained/seconds
    local fmt=BreakUpLargeNumbers or tostring
    local rested=GetXPExhaustion and GetXPExhaustion()
    return {remaining=fmt(remaining),percent=("%.1f%%"):format(100*xp/cap),
        rested=fmt(numeric(rested) and rested or 0),earned=fmt(gained),rate=fmt(math.floor(rate)),
        kills=lastKillXP>0 and tostring(math.ceil(remaining/lastKillXP)) or "--",
        gains=lastGain>0 and tostring(math.ceil(remaining/lastGain)) or "--",
        eta=rate>0 and clockDuration(remaining/rate*3600) or "--",time=clockDuration(seconds)}
end
local function xpMenu(_,menu)
    menu:CreateTitle("XP tracker settings")
    menu:CreateCheckbox("Show XP text labels",function() return xpOptions().labels==true end,function()
        xpOptions().labels=not xpOptions().labels
        ForeverQOLRefreshStatusBar()
    end)
    for _,field in ipairs(xpFields) do
        local f=field
        menu:CreateCheckbox(f[2],function() return xpEnabled(f) end,function()
            xpOptions()[f[1]]=not xpEnabled(f)
            ForeverQOLRefreshStatusBar()
        end)
    end
    menu:CreateButton("Reset XP session",function()
        sampleXP(); gained=0; lastGain=0; lastKillXP=0; sessionStart=GetTime(); ForeverQOLRefreshStatusBar()
    end)
end
local goldRows={
    {"character","Character balance"},{"alts","Alt balances"},{"total","Account total"},
    {"income","Session income"},{"spent","Session expenditure"},{"net","Session net cash"},
    {"duration","Session duration"},{"cashRate","Net cash per hour"},
    {"farm","Estimated farming profit"},{"farmRate","Estimated farming gold per hour"},
}
local coinStyles={{"coins","Coin icons"},{"letters","Gold, silver and copper letters"},
    {"nonzero","Coin icons with nonzero denominations"},{"gold","Decimal gold"}}
local function goldMenu(_,menu)
    menu:CreateTitle("Gold & Farming")
    menu:CreateButton("Open dashboard",function() ForeverQOLOpenSettings("Gold & Farming","Dungeon Gold") end)
    local function choices(label,key,values)
        local sub=menu:CreateButton(label)
        for _,choice in ipairs(values) do
            local value=choice[1]
            sub:CreateRadio(choice[2],function() return farming.getDisplay(key)==value end,function()
                farming.setDisplay(key,value)
                ForeverQOLRefreshStatusBar()
            end)
        end
    end
    choices("Tooltip layout","layout",{{"compact","Compact"},{"detailed","Detailed"}})
    local rows=menu:CreateButton("Tooltip rows")
    for _,entry in ipairs(goldRows) do
        local key=entry[1]
        rows:CreateCheckbox(entry[2],function() return farming.getDisplay(key) end,function()
            farming.setDisplay(key,not farming.getDisplay(key))
        end)
    end
    choices("Tooltip coin format","coins",coinStyles)
    choices("Status bar value","bar",{{"balance","Character balance"},{"profit","Session net cash"},{"rate","Net cash per hour"}})
    choices("Status bar coin format","barCoins",coinStyles)
    menu:CreateDivider()
    menu:CreateCheckbox("Track dungeon runs",function() return farming.get("track") end,function()
        farming.set("track",not farming.get("track"))
    end)
    menu:CreateCheckbox("Sell grey junk",function() return farming.get("autoSellJunk") end,function()
        farming.set("autoSellJunk",not farming.get("autoSellJunk"))
    end)
    menu:CreateButton("Reset gold session",farming.resetSession)
    menu:CreateButton("Full Gold & Farming settings",function() ForeverQOLOpenSettings("Gold & Farming","Settings") end)
end
local goldCoin="|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t"
local silverCoin="|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:0:0|t"
local copperCoin="|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:0:0|t"
local function tooltipCoins(value,signed,style)
    if not numeric(value) then return "--" end
    local copper=math.floor(math.abs(value))
    local sign=""
    if value<0 then sign="|cffff7878-|r"
    elseif signed and value>0 then sign="|cff83de91+|r" end
    local g,s,c=math.floor(copper/10000),math.floor(copper/100)%100,copper%100
    if style=="gold" then return ("%s%.2fg"):format(sign,copper/10000) end
    if style=="letters" then
        return ("%s|cffffd35c%dg|r |cffcbd4dd%02ds|r |cffdc9862%02dc|r"):format(sign,g,s,c)
    end
    if style=="nonzero" then
        local parts={}
        if g>0 then parts[#parts+1]=g..goldCoin end
        if s>0 then parts[#parts+1]=s..silverCoin end
        if c>0 or #parts==0 then parts[#parts+1]=c..copperCoin end
        return sign..table.concat(parts,"  ")
    end
    return ("%s%d%s  %02d%s  %02d%s"):format(sign,g,goldCoin,s,silverCoin,c,copperCoin)
end

local function showGoldTooltip(tooltip,cell)
    tooltip:SetOwner(cell,"ANCHOR_BOTTOM")
    tooltip:SetText("Gold & Farming",1,.82,.38)

    local enabled=farming.getDisplay
    local detailed=enabled("layout")=="detailed"
    local coinStyle=enabled("coins")
    local function row(label,value,signed,r,g,b)
        tooltip:AddDoubleLine(label,tooltipCoins(value,signed,coinStyle),r or .94,g or .93,b or .89,1,1,1)
    end
    local hasRows=false
    local function section(label)
        if not detailed then return end
        if hasRows then tooltip:AddLine(" ") end
        tooltip:AddLine(label,1,.82,.38)
        hasRows=true
    end
    local owner,total,session,profit,missing,seconds=farming.getOverview()
    if owner then
        local character,showAlts,account=enabled("character"),enabled("alts"),enabled("total")
        local alts={}
        if showAlts then
            for _,alt in pairs(farming.characters()) do
                if alt~=owner and numeric(alt.balance) then
                    local name=alt.name or "Unknown character"
                    if alt.realm and alt.realm~="" and alt.realm~=owner.realm then name=name.." - "..alt.realm end
                    alts[#alts+1]={name=name,balance=alt.balance}
                end
            end
            table.sort(alts,function(a,b) return a.name<b.name end)
        end
        if character or #alts>0 or account then
            section("Balances")
            if character then row(owner.name or "This character",owner.balance) end
            for _,alt in ipairs(alts) do row(alt.name,alt.balance) end
            if account then row("Tracked account total",total,false,1,.82,.38) end
        end
        local income,spent,netLine,timeLine,cashRate=enabled("income"),enabled("spent"),enabled("net"),enabled("duration"),enabled("cashRate")
        local net=session.income-session.spent
        if income or spent or netLine or timeLine or cashRate then
            section("This session")
            if income then row("Received",session.income,true) end
            if spent then row("Spent",-session.spent,true) end
            if netLine then
                if net>0 then row("Net cash",net,true,.53,.87,.57)
                elseif net<0 then row("Net cash",net,true,1,.47,.47)
                else row("Net cash",0) end
            end
            if timeLine then tooltip:AddDoubleLine("Session duration",clockDuration(seconds),.94,.93,.89,1,1,1) end
            if cashRate then row("Net cash / hr",farming.rate(net,seconds),true) end
        end
        local farm,farmRate=enabled("farm"),enabled("farmRate")
        if farm or farmRate then
            section("Farming estimate")
            if detailed then
                row("Coin looted",session.raw)
                local made=farming.madeValue(session)
                row("Loot at vendor value",profit-session.raw+session.repairs-made)
                if made>0 then row("Disenchanted, at auction price",made) end
                if session.repairs>0 then row("Recorded repairs",-session.repairs,true) end
            end
            if farm then row("Estimated session total",profit) end
            if farmRate then row("Est. farming / hr",farming.rate(profit,seconds)) end
            if detailed and missing>0 then tooltip:AddLine(("%d unpriced %s"):format(missing,missing==1 and "item" or "items"),.82,.72,.54) end
        end
        local run=detailed and farming.activeRun()
        if run then
            tooltip:AddDoubleLine(run.name,SecondsToTime(math.floor(farming.timing(run))),.80,.79,.74,1,1,1)
        end
    end
    if hasRows then tooltip:AddLine(" ") end
    tooltip:AddLine("Left: Dashboard   Right: Settings",.67,.71,.77)
    tooltip:Show()
end

local frameWindow,slowFrame,lastSlowFrame=0,0,nil
local usageRows,usageTime={},nil
local function metric(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and (not issecretvalue or not issecretvalue(value)) then return value end
end
local function performanceHover(cell)
    local now=GetTime()
    local profiler=C_AddOnProfiler
    local recent=Enum and Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric.RecentAverageTime
    if not usageTime or now-usageTime>=5 then
        usageTime=now
        usageRows={}
        local api=C_AddOns or {}
        metric(api.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage)
        local count=metric(api.GetNumAddOns or GetNumAddOns) or 0
        for i=1,count do
            local name=metric(api.GetAddOnInfo or GetAddOnInfo,i)
            if type(name)=="string" and not name:match("^Blizzard_") and metric(api.IsAddOnLoaded or IsAddOnLoaded,name) then
                local cpu=recent and metric(profiler and profiler.GetAddOnMetric,name,recent)
                local kb=metric(api.GetAddOnMemoryUsage or GetAddOnMemoryUsage,i)
                if name=="ForeverQOL" and ForeverQOLScoring and ForeverQOLScoring.catalog then
                    ForeverQOLScoring.catalog.usage={at=now,cpu=numeric(cpu) and cpu or nil,kb=numeric(kb) and kb or nil}
                end
                usageRows[#usageRows+1]={name=name,cpu=numeric(cpu) and cpu or nil,kb=numeric(kb) and kb or nil}
            end
        end
        table.sort(usageRows,function(a,b)
            if a.cpu~=b.cpu then return (a.cpu or -1)>(b.cpu or -1) end
            if a.kb~=b.kb then return (a.kb or -1)>(b.kb or -1) end
            return a.name<b.name
        end)
    end
    GameTooltip:SetOwner(cell,"ANCHOR_BOTTOM")
    GameTooltip:SetText("Performance")
    local function line(label,value)
        GameTooltip:AddDoubleLine(label,value,.93,.84,.66,1,1,1)
    end
    local fps=GetFramerate()
    if numeric(fps) and fps>0 then line("Frame rate",("%.0f FPS  /  %.1f ms per frame"):format(fps,1000/fps)) end
    if lastSlowFrame then line("Worst frame (last 5s sample)",("%.1f ms"):format(lastSlowFrame*1000)) end
    local _,_,home,world=GetNetStats()
    if numeric(home) then line("Home latency",("%.0f ms"):format(home)) end
    if numeric(world) then line("World latency",("%.0f ms"):format(world)) end
    GameTooltip:AddLine(" ")
    local catalog=ForeverQOLScoring and ForeverQOLScoring.catalog
    if catalog and catalog.activity then line("FQ Upgrades",(catalog.activity())) end
    if ForeverQOLPerformance then
        local state=ForeverQOLPerformance.status()
        if state then GameTooltip:AddLine(state,1,.64,.28) end
        GameTooltip:AddLine("Left-click to open performance recorder",1,.82,.38)
    end
    local hasCPU=usageRows[1] and usageRows[1].cpu~=nil
    GameTooltip:AddLine(hasCPU and "Top addons by recent CPU" or "Addon memory · CPU unavailable",1,.82,.38)
    for i=1,math.min(8,#usageRows) do
        local row=usageRows[i]
        local memory=row.kb and ("%.1f MB"):format(row.kb/1024) or "—"
        line(row.name,row.cpu and ("%.2f ms  /  %s"):format(row.cpu,memory) or memory)
    end
    GameTooltip:Show()
end
local function showInfo(cell)
    if cell.key=="fps" or cell.key=="ping" or cell.key=="memory" then performanceHover(cell); return end
    if xpIcons[cell.key] or cell.key=="tracker" then
        local xp,cap=UnitXP("player"),UnitXPMax("player")
        if numeric(xp) and numeric(cap) and cap>0 then
            local values=xpValues(xp,cap)
            GameTooltip:SetOwner(cell,"ANCHOR_BOTTOM"); GameTooltip:SetText(cell.metricName or "XP tracker")
            GameTooltip:AddDoubleLine("XP this level",xp.." / "..cap)
            for _,f in ipairs(xpFields) do GameTooltip:AddDoubleLine(f[2],values[f[1]]) end
            GameTooltip:AddLine("Right-click for XP settings",.6,.8,.85)
            GameTooltip:Show()
        end
        return
    end
    if cell.key=="money" then showGoldTooltip(GameTooltip,cell); return end
    local id=ids[cell.key]
    local btn=TitanUtils_GetButton and TitanUtils_GetButton(id)
    local reg=btn and btn.registry
    local get=reg and reg.tooltipTextFunction
    if type(get)=="string" then get=_G[get] end
    local ok,body
    if type(get)=="function" then ok,body=pcall(get,id) end
    GameTooltip:SetOwner(cell,"ANCHOR_BOTTOM")
    GameTooltip:SetText(reg and type(reg.tooltipTitle)=="string" and reg.tooltipTitle or id)
    if ok and type(body)=="string" and body:find("%S") then
        for line in (body.."\n"):gmatch("(.-)\n") do
            local left,right=line:match("^(.-)\t(.*)$")
            if right then GameTooltip:AddDoubleLine(left,right,1,.85,.4,1,1,1)
            else GameTooltip:AddLine(line=="" and " " or line,1,1,1,true) end
        end
    else
        GameTooltip:AddLine(cell.label:GetText(),1,1,1)
    end
    if cell.key=="gear" then
        local total,complete=0,true
        for slot=1,19 do
            local current,maximum=GetInventoryItemDurability(slot)
            if numeric(current) and numeric(maximum) and current<maximum then
                local data=C_TooltipInfo and C_TooltipInfo.GetInventoryItem and C_TooltipInfo.GetInventoryItem("player",slot)
                local cost=data and data.repairCost
                if numeric(cost) and cost>0 then total=total+cost else complete=false end
            end
        end
        GameTooltip:AddDoubleLine("Equipped repair estimate",complete and cash(total) or "Price unavailable")
    end
    GameTooltip:Show()
end
xpRow.key="tracker"
xpRow:EnableMouse(true)
xpRow:SetScript("OnEnter",showInfo)
xpRow:SetScript("OnLeave",function() GameTooltip:Hide() end)
local rested=xpRow:CreateTexture(nil,"BACKGROUND",nil,2)
rested:SetColorTexture(.20,.37,.56,.85)
rested:SetPoint("TOPLEFT"); rested:SetPoint("BOTTOMLEFT")
repRow:EnableMouse(true)
repRow:SetScript("OnEnter",function(self)
    local name,low,high,value=watched()
    if (issecretvalue and issecretvalue(name)) or type(name)~="string" then return end
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOM")
    GameTooltip:SetText(name)
    if numeric(low) and numeric(high) and numeric(value) then
        if high>low then
            local standing=math.max(0,math.min(high-low,value-low))
            GameTooltip:AddDoubleLine("Reputation",("%d / %d"):format(standing,high-low),.94,.93,.89,1,1,1)
            GameTooltip:AddDoubleLine("Remaining",("%d  (%d%% complete)"):format(high-low-standing,math.floor(100*standing/(high-low))),.94,.93,.89,1,.82,.42)
        elseif high==low then
            GameTooltip:AddLine("Maximum reputation",.94,.93,.89)
        end
    end
    GameTooltip:Show()
end)
repRow:SetScript("OnLeave",function() GameTooltip:Hide() end)
repBadge:EnableMouse(true)
repBadge:SetScript("OnEnter",repRow:GetScript("OnEnter"))
repBadge:SetScript("OnLeave",repRow:GetScript("OnLeave"))
local function statCell(key)
    if cells[key] then return cells[key] end
    local cell=CreateFrame("Button",nil,bar)
    cell.key=key
    cell.divider=cell:CreateTexture(nil,"ARTWORK")
    cell.divider:SetPoint("LEFT",0,0)
    cell.divider:SetColorTexture(.66,.56,.38,.5)
    local glow=cell:CreateTexture(nil,"HIGHLIGHT")
    glow:SetAllPoints(); glow:SetColorTexture(.8,.66,.39,.12)
    cell.label=cell:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    cell.icon=cell:CreateTexture(nil,"ARTWORK")
    if key=="money" or key=="fps" or key=="ping" or key=="memory" then cell:RegisterForClicks("LeftButtonUp","RightButtonUp")
    else cell:RegisterForClicks("RightButtonUp") end
    cell:SetScript("OnClick",function(self,mouse)
        GameTooltip:Hide()
        if mouse=="LeftButton" and (key=="fps" or key=="ping" or key=="memory") and ForeverQOLPerformance then
            ForeverQOLPerformance.open()
        elseif xpIcons[key] or key=="tracker" then ForeverQOLMenu(self,xpMenu)
        elseif key=="money" then
            if mouse=="LeftButton" then ForeverQOLOpenSettings("Gold & Farming","Dungeon Gold")
            else ForeverQOLMenu(self,goldMenu) end
        else bar:GetScript("OnClick")(bar) end
    end)
    cell:SetScript("OnEnter",showInfo)
    cell:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    cells[key]=cell
    return cell
end
-- Reserve compact, font-measured slots so a ticking clock never moves its neighbors.
-- One set of icons, drawn for this bar in two sizes: four rows of four.
local statArt={}
for i,key in ipairs({"remaining","percent","rested","kills","gains","earned","rate","eta",
    "time","money","bags","gear","fps","ping","memory","loot"}) do
    local column,row=(i-1)%4,math.floor((i-1)/4)
    statArt[key]={column/4,(column+1)/4,row/4,(row+1)/4}
end
local lootKeys={[0]="freeforall","roundrobin","master","group","needbeforegreed","personalloot"}
local lootNames={freeforall="Free for All",roundrobin="Round Robin",master="Master Loot",
    group="Group Loot",needbeforegreed="Need Before Greed",personalloot="Personal Loot"}
local function lootLabel()
    if IsInGroup and not IsInGroup() then return "Solo" end
    local method=C_PartyInfo and C_PartyInfo.GetLootMethod and C_PartyInfo.GetLootMethod()
    if issecretvalue and issecretvalue(method) then return "Unavailable" end
    if method==nil and GetLootMethod then method=GetLootMethod() end
    if issecretvalue and issecretvalue(method) then return "Unavailable" end
    local key=lootKeys[method] or method
    return lootNames[key] or "Unavailable"
end

local previousMethod,previousThreshold
local function qualityLabel(value)
    return _G["ITEM_QUALITY"..value.."_DESC"] or tostring(value)
end

local function checkLootRules()
    local method=lootLabel()
    if method=="Solo" then
        previousMethod,previousThreshold=nil,nil
        return
    end
    if method=="Unavailable" then return end
    local getThreshold=C_PartyInfo and C_PartyInfo.GetLootThreshold or GetLootThreshold
    local threshold=getThreshold and getThreshold()
    local warning
    if previousMethod and method~=previousMethod then
        warning="Loot method changed: "..previousMethod.." → "..method
    end
    if numeric(threshold) then
        if previousThreshold and threshold~=previousThreshold then
            local change="Loot threshold changed: "..qualityLabel(previousThreshold).." → "..qualityLabel(threshold)
            warning=warning and (warning.."\n"..change) or change
        end
        previousThreshold=threshold
    end
    previousMethod=method
    if warning then
        UIErrorsFrame:AddMessage(warning,1,.4,.12)
        DEFAULT_CHAT_FRAME:AddMessage(warning,1,.65,.2)
        if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
    end
end
local measure=bar:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
measure:Hide()
local function refresh()
    local scale=bar:GetEffectiveScale()
    local px=pixelOf(bar)
    -- To whole pixels, so nothing is stretched over two half ones.
    local function snap(v) return math.max(1,math.floor(v/px+.5))*px end
    for key in pairs(limits) do sizes[key]=snap(appearance(key)/scale) end
    sizes.icon=math.min(sizes.height,sizes.icon)
    if appearance("preset")=="Custom" then
        sizes.height=math.min(sizes.height,snap(math.max(sizes.icon,sizes.font)+6/scale))
    end
    -- The icon needs as many pixels above it as below.
    if math.floor((sizes.height-sizes.icon)/px+.5)%2==1 then sizes.height=sizes.height+px end
    sizes.pad=snap((appearance("spacing")/2+2)/scale)
    local gap=snap(4/scale)
    local line=snap(sizes.height*.5)
    if math.floor((sizes.height-line)/px+.5)%2==1 then line=line+px end
    if sizes.px~=px then
        sizes.px=px
        accent:SetHeight(px); base:SetHeight(px); pinDivider:SetWidth(px)
        for _,edge in ipairs(trims) do edge:SetWidth(px) end
    end
    local sheet="Interface\\AddOns\\ForeverQOL\\Textures\\StatusIcons"..(sizes.icon/px>30 and 64 or 32)
    if sizes.font~=measure.lastSize then
        measure:SetFont(STANDARD_TEXT_FONT,sizes.font,""); measure.lastSize=sizes.font
    end
    background:SetHeight(sizes.height)
    xpRow:SetHeight(sizes.xp); repRow:SetHeight(sizes.rep)
    local visible={}
    local previousGroup
    local offset=gap
    local items,pins=options()
    local function add(key,value,metricName)
        if items[key]==false then return end
        local cell=statCell(key)
        local art=statArt[key]
        cell.icon:SetShown(art~=nil)
        local left=sizes.pad
        if art then
            cell.icon:SetTexture(sheet,nil,nil,"LINEAR"); cell.icon:SetTexCoord(unpack(art))
            cell.icon:SetSize(sizes.icon,sizes.icon)
            -- Nothing measured yet, such as kills to level before the first kill.
            cell.icon:SetAlpha(value:find("--",1,true) and .45 or 1)
            cell.icon:SetPoint("LEFT",left,0); left=left+sizes.icon+gap
        end
        cell.label:SetFont(STANDARD_TEXT_FONT,sizes.font,"")
        cell.label:SetWidth(0); cell.label:SetText(value)
        -- Reserve only the current digit count so ticking values keep their columns.
        local shape=value:gsub("|T.-|t","M"):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("%d","8")
        if cell.widthShape~=shape or cell.widthFont~=sizes.font then
            measure:SetText(shape)
            cell.shapeWidth=measure:GetStringWidth()
            cell.widthShape,cell.widthFont=shape,sizes.font
        end
        local width=math.max(cell.shapeWidth,cell.label:GetStringWidth())
        cell.label:SetPoint("LEFT",left,0)
        cell.label:SetJustifyH("LEFT"); cell.label:SetWordWrap(false)
        width=math.ceil((width+left+sizes.pad)/px-.01)*px
        cell.metricName=metricName
        cell:SetSize(width,sizes.height); cell:ClearAllPoints(); cell:SetPoint("TOPLEFT",offset,0)
        local group=xpIcons[key] and "xp" or ((key=="fps" or key=="ping" or key=="memory") and "performance" or key)
        cell.divider:SetShown(appearance("separators") and previousGroup~=nil and previousGroup~=group)
        cell.divider:SetSize(px,line)
        previousGroup=group
        cell:Show()
        visible[key]=true; offset=offset+width
    end
    local xp,cap=UnitXP("player"),UnitXPMax("player")
    if xpDone() then xp,cap=nil,nil end
    if numeric(xp) and numeric(cap) and cap>0 then
        if items.tracker~=false then
            local values=xpValues(xp,cap)
            for _,field in ipairs(xpFields) do
                if xpEnabled(field) then
                    local key=field[1]
                    local prefix=""
                    if xpOptions().labels then
                        prefix=prefix..field[2].." "
                    end
                    add(key,prefix..(values[key]=="--" and "|cff7d8791" or "|cff86da81")..values[key].."|r",field[2])
                end
            end
        end
    end
    -- Keep progress rows flush with the header.
    local height=sizes.height
    xpRow:Hide()
    repRow:Hide()
    if ForeverQOLDB.statusBarXP~=false and numeric(xp) and numeric(cap) and cap>0 then
        height=drawRow(xpRow,appearance("percentage") and ("%d%%"):format(math.floor(100*xp/cap)) or "",xp,cap,height)
    end
    if ForeverQOLDB.statusBarRep~=false then
        local name,low,high,value=watched()
        if (not issecretvalue or not issecretvalue(name)) and type(name)=="string" and numeric(low) and numeric(high) and numeric(value) then
            local label,amount,span=reputationProgress(low,high,value)
            if label then
                tintReputation(amount/span)
                badgeLabel:SetText(label)
                for i,tick in ipairs(repTicks) do
                    if i*span<=20*amount then
                        tick:SetColorTexture(.09,.05,.01,.95)
                    else
                        tick:SetColorTexture(.94,.87,.67,i%5==0 and .95 or .65)
                    end
                end
                height=drawRow(repRow,"",amount,span,height)
                repTip:SetShown(amount>0 and amount<span)
            end
        end
    end
    local petXP,petCap=petExperience()
    if petXP then
        petRow.petXP,petRow.petCap=petXP,petCap
        petRow:SetHeight(sizes.xp)
        height=drawRow(petRow,"",petXP,petCap,height+1/scale)
    else
        petRow:Hide()
    end
    if repRow:IsShown() then height=math.max(height,sizes.height+repBadge:GetHeight()) end
    -- How far the bar and the rows under it reach down, for whatever sits below.
    bar.depth=height
    syncGuideMark()
    syncNativeBars()
    if items.money~=false then
        local mode=farming.getDisplay("bar")
        local copper,prefix
        if mode=="balance" then
            copper,prefix=GetMoney(),""
        else
            local session,seconds=farming.getCashSession()
            if session then copper=session.income-session.spent end
            if mode=="rate" then
                prefix="Net/h "
                if copper then copper=farming.rate(copper,seconds) end
            else
                prefix="Net "
            end
        end
        add("money",prefix..tooltipCoins(copper,mode~="balance",farming.getDisplay("barCoins")))
    end
    local free,total=0,0
    if items.bags~=false and C_Container then
        for bag=0,NUM_BAG_SLOTS or 4 do
            local spaces=C_Container.GetContainerNumFreeSlots(bag)
            local slots=C_Container.GetContainerNumSlots(bag)
            if numeric(spaces) and numeric(slots) then free=free+spaces; total=total+slots end
        end
    end
    if total>0 then
        local used=total-free
        local fill=math.max(0,math.min(1,used/total))
        local red=math.floor(96+159*math.min(1,2*fill))
        local green=math.floor(218-145*math.max(0,2*fill-1))
        add("bags",("|cff%02x%02x55%d/%d|r"):format(red,green,used,total))
    end
    local current,maximum=0,0
    if items.gear~=false then
        for slot=1,19 do
            local value,limit=GetInventoryItemDurability(slot)
            if numeric(value) and numeric(limit) then current=current+value; maximum=maximum+limit end
        end
        if maximum>0 then add("gear",("%d%%"):format(math.floor(100*current/maximum))) end
    end
    local fps=items.fps~=false and GetFramerate()
    if numeric(fps) then add("fps",(ForeverQOLPerformance and ForeverQOLPerformance.recording() and "|cffff7755REC|r " or "")..("%d FPS"):format(math.floor(fps))) end
    if items.ping~=false then
        local _,_,homeLatency,latency=GetNetStats()
        if numeric(homeLatency) and numeric(latency) then
            add("ping",pingText(homeLatency).."/"..pingText(latency).." ms")
        elseif numeric(latency) then add("ping",pingText(latency).." ms") end
    end
    local memory=items.memory==true and gcinfo and gcinfo()
    if items.memory==true and numeric(memory) then add("memory",("%.1f MB"):format(memory/1024)) end
    if items.loot~=false then
        add("loot","Loot: "..lootLabel())
    end
    for key,cell in pairs(cells) do if not visible[key] then cell:Hide() end end
    text:SetShown(not next(visible))
    if not next(visible) then text:SetText("ForeverQOL"); offset=text:GetStringWidth()+12 end
    local width=updatePins(offset,pins)
    pinDivider:SetShown(appearance("separators") and width>offset and next(visible)~=nil)
    pinDivider:SetHeight(line); pinDivider:SetPoint("LEFT",bar,"LEFT",offset,0)
    if repRow:IsShown() then width=math.max(width,repBadge:GetWidth()+100/scale) end
    -- Centred on the screen, so an odd width would put everything half a pixel off.
    local wide=math.ceil((width+gap)/px-.01)
    bar:SetSize((wide+wide%2)*px,sizes.height)
    local bonus=GetXPExhaustion and GetXPExhaustion()
    rested:SetShown(xpRow:IsShown() and numeric(bonus) and bonus>0)
    if rested:IsShown() and numeric(cap) and cap>0 then rested:SetWidth(bar:GetWidth()*math.min(1,(xp+bonus)/cap)) end

end
bar:SetScript("OnClick",function(self)
    local items,pins=options()
    ForeverQOLMenu(self,function(_,menu)
        menu:CreateTitle("ForeverQOL status bar")
        local function toggle(parent,label,group,key,default)
            parent:CreateCheckbox(label,function()
                if group[key]==nil then return default end
                return group[key]
            end,function()
                if group[key]==nil then group[key]=not default else group[key]=not group[key] end
                refresh()
            end)
        end
        goldMenu(self,menu:CreateButton("Gold settings"))
        for _,entry in ipairs({{"tracker","XP tracker"},{"money","Money"},{"bags","Bag space"},{"gear","Durability"},{"loot","Loot mode"}}) do
            toggle(menu,entry[2],items,entry[1],true)
        end
        xpMenu(self,menu:CreateButton("XP tracker settings"))
        local performance=menu:CreateButton("Performance")
        toggle(performance,"Frame rate (FPS)",items,"fps",true)
        toggle(performance,"Home / world ping",items,"ping",true)
        toggle(performance,"Memory usage (MB)",items,"memory",false)
        toggle(menu,"XP progress",ForeverQOLDB,"statusBarXP",true)
        toggle(menu,"Hunter pet XP",ForeverQOLDB,"statusBarPetXP",true)
        toggle(menu,"Watched reputation",ForeverQOLDB,"statusBarRep",true)
        local library=broker()
        local sub=menu:CreateButton("Pinned addons")
        toggle(sub,ownPinName,pins,ownPinName,true)
        local cheapAvailable=pinObject(library,cheapPinName)==cheapPin
        if cheapAvailable then toggle(sub,cheapPinName,pins,cheapPinName,false) end
        if library then
            local names={}
            for name,obj in library:DataObjectIterator() do
                if name~=ownPinName and not (cheapAvailable and name==cheapPinName) and type(obj.OnClick)=="function" then names[#names+1]=name end
            end
            table.sort(names)
            for _,name in ipairs(names) do toggle(sub,name,pins,name,false) end
        end
    end)
end)
local elapsed,refreshPending=0,false
bar:SetScript("OnUpdate",function(_,dt)
    frameWindow=frameWindow+dt
    if dt>slowFrame then slowFrame=dt end
    if frameWindow>=5 then
        lastSlowFrame=slowFrame
        frameWindow,slowFrame=0,0
    end
    elapsed=elapsed+dt
    if refreshPending or elapsed>=2 then
        refreshPending=false; elapsed=0; refresh()
        local owner=GameTooltip:GetOwner()
        if owner and (owner==cells.fps or owner==cells.ping or owner==cells.memory) and GameTooltip:IsShown() then
            performanceHover(owner)
        end
    end
end)
function ForeverQOLRefreshStatusBar()
    if bar:IsShown() then refresh() else syncNativeBars() end
end
-- The game shows its bars again on its own now and then. While our panel is open
-- its own refresh takes care of that.
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(2,function()
        if ForeverQOLDB and ForeverQOLDB.hideNativeProgress==true and not bar:IsShown() then syncNativeBars() end
    end)
end
function ForeverQOLSetStatusBar(enabled)
    ForeverQOLDB.statusBarEnabled=enabled
    bar:SetShown(enabled)
    if enabled then refresh() else syncNativeBars() end
end
for _,event in ipairs({"PLAYER_MONEY","CHAT_MSG_COMBAT_XP_GAIN","PLAYER_LOGIN","PLAYER_XP_UPDATE","PLAYER_LEVEL_UP","UPDATE_FACTION","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","GROUP_LEFT","GROUP_JOINED","GROUP_ROSTER_UPDATE","PARTY_LOOT_METHOD_CHANGED"}) do
    bar:RegisterEvent(event)
end
bar:RegisterUnitEvent("UNIT_PET","player")
-- Some clients update pet XP only on the regular status-bar refresh.
pcall(bar.RegisterEvent,bar,"UNIT_PET_EXPERIENCE")
bar:SetScript("OnEvent",function(_,event,message)
    if event=="GROUP_LEFT" or event=="GROUP_JOINED" then
        previousMethod,previousThreshold=nil,nil
    end
    if event=="GROUP_JOINED" or event=="GROUP_ROSTER_UPDATE" or event=="PARTY_LOOT_METHOD_CHANGED" or event=="PLAYER_ENTERING_WORLD" then
        checkLootRules()
    end
    if event=="CHAT_MSG_COMBAT_XP_GAIN" then recordKill(message) end
    if event=="PLAYER_LOGIN" or event=="PLAYER_XP_UPDATE" then sampleXP() end
    if event=="PLAYER_LOGIN" then
        ForeverQOLSetStatusBar(ForeverQOLDB.statusBarEnabled==true)
    elseif bar:IsShown() then refreshPending=true
    elseif next(previousAlpha) or ForeverQOLDB.hideNativeProgress==true then syncNativeBars() end
end)

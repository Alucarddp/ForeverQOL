-- Read the native group loot history. The panel never submits rolls.
local _,ns=...
local events=CreateFrame("Frame")
local window,scroll,scrollbar,body,empty,toggle
local expanded,refreshPending,resizing
local WINDOW_WIDTH,WINDOW_HEIGHT=244,168
local MAX_WIDTH,MAX_HEIGHT=760,560
local LIST_LEFT,LIST_TOP,LIST_RIGHT,LIST_BOTTOM=8,29,28,7
local THUMB_HEIGHT,GRIP_CLEARANCE=20,10
local DROP_ROW_HEIGHT,ROW_GAP=21,1
local HEADER_BUTTON_SIZE=19
local visibleDrops,followStart
local contentHeight=0
local rows={}
local MAX_DROPS=24
local MAX_PLAYERS=40
local S=Enum and Enum.EncounterLootDropRollState or {}
local states={
    [S.NeedMainSpec or 0]="Need", [S.NeedOffSpec or 1]="Off-spec",
    [S.Transmog or 2]="Transmog", [S.Greed or 3]="Greed",
    [S.NoRoll or 4]="Pending", [S.Pass or 5]="Pass",
}

local rollMarks={
    ["Need"]={"Interface\\Buttons\\UI-GroupLoot-Dice-Up",.78,.90,1},
    ["Off-spec"]={"Interface\\Buttons\\UI-GroupLoot-Dice-Up",.68,.59,.90},
    ["Greed"]={"Interface\\Buttons\\UI-GroupLoot-Coin-Up",1,.82,.36},
    ["Transmog"]={nil,.85,.65,1},
    ["Pass"]={nil,.64,.62,.58},
}

local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function as(value,kind)
    if readable(value) and type(value)==kind then return value end
end

local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and readable(value) then return value end
end

local function prefs()
    if not ForeverQOLDB then return end
    if type(ForeverQOLDB.lootRollPanel)~="table" then ForeverQOLDB.lootRollPanel={} end
    return ForeverQOLDB.lootRollPanel
end

local function readPlayer(info)
    if not as(info,"table") then return end
    local name=as(info.playerName,"string")
    if not name or name=="" then return end
    local class=as(info.playerClass,"string")
    return {name=name,choice=states[as(info.state,"number")] or "Roll",
        score=as(info.roll,"number"),winner=as(info.isWinner,"boolean")==true,
        color=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]}
end

local function playerColor(player,r,g,b)
    local color=player.color
    if color then return color.r,color.g,color.b end
    return r,g,b
end

local function collect()
    local H=C_LootHistory
    if not H then return {},false end
    local encounters=as(read(H.GetAllEncounterInfos),"table")
    if not encounters then return {},false end
    local ordered,results={},{}
    for _,info in ipairs(encounters) do
        if as(info,"table") then
            local id=as(info.encounterID,"number")
            if id then ordered[#ordered+1]={id=id,stamp=as(info.startTime,"number") or 0} end
        end
    end
    table.sort(ordered,function(a,b) return a.stamp==b.stamp and a.id>b.id or a.stamp>b.stamp end)
    for _,encounter in ipairs(ordered) do
        local drops=as(read(H.GetSortedDropsForEncounter,encounter.id),"table")
        for _,info in ipairs(drops or {}) do
            if as(info,"table") then
                local key=as(info.lootListKey,"number")
                local link=as(info.itemHyperlink,"string")
                if key and link and link:find("|Hitem:",1,true) then
                    local row={
                        key=encounter.id..":"..key,encounterID=encounter.id,lootListKey=key,
                        link=link,stamp=as(info.startTime,"number") or encounter.stamp,
                        winner=readPlayer(info.winner),leader=readPlayer(info.currentLeader),
                        passed=as(info.allPassed,"boolean")==true,players={},
                    }
                    for _,player in ipairs(as(info.rollInfos,"table") or {}) do
                        local roll=readPlayer(player)
                        if roll then
                            row.players[#row.players+1]=roll
                            local winner=row.winner
                            if not winner and roll.winner then
                                row.winner=roll
                            elseif winner and winner.name==roll.name then
                                roll.winner=true
                                winner.color=winner.color or roll.color
                                roll.color=roll.color or winner.color
                                if winner.choice=="Roll" or winner.choice=="Pending" then winner.choice=roll.choice end
                                winner.score=winner.score or roll.score
                            end
                            if #row.players>=MAX_PLAYERS then break end
                        end
                    end
                    results[#results+1]=row
                end
            end
        end
        if #results>=MAX_DROPS then break end
    end
    table.sort(results,function(a,b)
        if a.stamp~=b.stamp then return a.stamp>b.stamp end
        if a.encounterID~=b.encounterID then return a.encounterID>b.encounterID end
        return a.lootListKey>b.lootListKey
    end)
    while #results>MAX_DROPS do results[#results]=nil end
    return results,true
end

local function label(parent,font)
    local text=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall")
    text:SetJustifyH("LEFT"); text:SetWordWrap(false); text:SetMaxLines(1)
    return text
end

local function shortName(name)
    return name:match("^[^%s%-]+") or name
end

local function textWidth(text)
    return math.ceil(text:GetUnboundedStringWidth())+4
end

local function fitResultColumn(row,width)
    local limit=row.drop and row.drop.winner and math.floor(width*.4) or width
    row.right:SetWidth(math.min(row.resultWidth,limit))
end

local function resultText(roll)
    return roll.choice..(roll.score and ("  "..roll.score) or "")
end

local function liveChoices(drop)
    local counts={}
    local leader=drop.leader
    local countedLeader=false
    for _,player in ipairs(drop.players) do
        local choice=player.choice
        if leader and player.name==leader.name then
            countedLeader=true
            if choice=="Pending" or choice=="Roll" then choice=leader.choice end
        end
        counts[choice]=(counts[choice] or 0)+1
    end
    if leader and not countedLeader then
        counts[leader.choice]=(counts[leader.choice] or 0)+1
    end
    local total=#drop.players
    if total==0 then return counts end
    if leader and not countedLeader then total=total+1 end
    local responded=total-(counts.Pending or 0)-(counts.Roll or 0)
    return counts,responded.."/"..total
end

local function updateScroll(viewport,offset)
    local range=math.max(0,contentHeight-viewport)
    body:SetHeight(math.max(viewport,contentHeight))
    scroll:UpdateScrollChildRect()
    scrollbar:SetMinMaxValues(0,math.max(1,range))
    scrollbar:SetShown(range>0)
    offset=math.min(offset,range)
    scrollbar:SetValue(offset)
    scroll:SetVerticalScroll(offset)
end

local render
local function getRow(index)
    if rows[index] then return rows[index] end
    local row=CreateFrame("Button",nil,body)
    local background=row:CreateTexture(nil,"BACKGROUND")
    background:SetAllPoints(); background:SetColorTexture(.18,.08,.06,.46)
    row.background=background
    row:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    row.arrow=label(row); row.arrow:SetPoint("LEFT",3,0); row.arrow:SetTextColor(1,.76,.32)
    row.icon=row:CreateTexture(nil,"ARTWORK"); row.icon:SetPoint("LEFT",14,0); row.icon:SetSize(18,18)
    row.icon:SetTexCoord(.075,.925,.075,.925)
    row.mark=row:CreateTexture(nil,"ARTWORK"); row.mark:SetPoint("RIGHT",-2,0); row.mark:SetSize(15,15)
    row.name=label(row)
    row.right=label(row)
    row.right:SetJustifyH("RIGHT")
    row.name:SetPoint("RIGHT",row.right,"LEFT",-5,0)
    row.score=label(row); row.score:SetPoint("RIGHT",-19,0)
    row.score:SetJustifyH("RIGHT"); row.score:SetTextColor(1,.82,.38)
    row.right:SetPoint("RIGHT",row.score,"LEFT",-4,0)
    row:SetScript("OnClick",function(self)
        if not self.drop then return end
        expanded=expanded~=self.drop.key and self.drop.key or nil
        render()
    end)
    row:SetScript("OnEnter",function(self)
        if not self.drop then
            local player=self.player
            if not player then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(player.name,playerColor(player,.89,.84,.77))
            GameTooltip:AddLine(resultText(player))
            GameTooltip:Show()
            return
        end
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.drop.link)
        local winner=self.drop.winner
        local leader=self.drop.leader
        if winner then
            local r,g,b=playerColor(winner,.47,.86,.56)
            GameTooltip:AddDoubleLine(winner.name,resultText(winner),r,g,b,1,1,1)
        elseif not self.drop.passed then
            local counts=self.drop.liveChoices
            if counts then
                for _,choice in ipairs({"Need","Off-spec","Greed","Transmog","Pass","Pending"}) do
                    if counts[choice] then
                        GameTooltip:AddDoubleLine(choice,tostring(counts[choice]),.85,.74,.48,1,1,1)
                    end
                end
            end
            if leader then
                local r,g,b=playerColor(leader,.85,.74,.48)
                GameTooltip:AddDoubleLine("Leading: "..leader.name,resultText(leader),r,g,b,1,1,1)
            end
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    rows[index]=row
    return row
end

render=function()
    if not window or not window:IsShown() then return end
    local drops,available=collect()
    local newestActive
    if available then
        local currentDrops={}
        for _,drop in ipairs(drops) do
            currentDrops[drop.key]=true
            -- History can publish a new item after START_LOOT_ROLL.
            if visibleDrops and not visibleDrops[drop.key] and not newestActive and not drop.winner and not drop.passed then
                newestActive=drop.key
            end
        end
        visibleDrops=currentDrops
    end
    local followOffset=followStart and 0 or nil
    if followStart or newestActive then expanded=nil end
    followStart=nil
    empty:SetShown(#drops==0)
    empty:SetText(available and "No group loot rolls yet." or "Loot history is unavailable.")
    local count,height=0,0
    local function nextRow(h)
        count=count+1
        local row=getRow(count)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT",body,"TOPLEFT",0,-height)
        row:SetPoint("TOPRIGHT",body,"TOPRIGHT",0,-height)
        row:SetHeight(h)
        row.player=nil
        row.score:SetText("")
        row.mark:Hide()
        row:Show()
        height=height+h+ROW_GAP
        return row
    end
    for _,drop in ipairs(drops) do
        if drop.key==newestActive then followOffset=height end
        local row=nextRow(DROP_ROW_HEIGHT)
        row.name:SetPoint("LEFT",36,0)
        local open=expanded==drop.key
        row.drop=drop; row.background:Show()
        if open then
            row.background:SetColorTexture(.12,.27,.41,.86)
        elseif drop.key==newestActive or (not drop.winner and not drop.passed) then
            row.background:SetColorTexture(.13,.20,.31,.72)
        else
            row.background:SetColorTexture(.08,.13,.18,.70)
        end
        row.icon:Show(); row.arrow:SetText(open and "-" or "+")
        local api=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        local icon
        if api then
            local ok,_,_,_,_,texture=pcall(api,drop.link)
            if ok and readable(texture) then icon=texture end
        end
        row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local name=drop.link:match("|h%[(.-)%]|h") or "Loot item"
        local qualityApi=C_Item and C_Item.GetItemQualityByID
        local quality=as(read(qualityApi,drop.link),"number")
        local color=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if color then row.name:SetTextColor(color.r,color.g,color.b) else row.name:SetTextColor(1,.9,.69) end
        row.name:SetText(name)
        local winner=drop.winner
        local liveChoice,progress
        if not winner and not drop.passed then
            drop.liveChoices,progress=liveChoices(drop)
            local counts=drop.liveChoices
            if counts.Need then liveChoice="Need"
            elseif counts["Off-spec"] then liveChoice="Off-spec"
            elseif counts.Greed then liveChoice="Greed"
            elseif counts.Transmog then liveChoice="Transmog" end
        end
        local mark=rollMarks[winner and winner.choice or liveChoice]
        if mark and mark[1] then
            row.mark:SetTexture(mark[1])
            row.mark:SetVertexColor(mark[2],mark[3],mark[4])
            row.mark:Show()
        end
        row.right:SetText(winner and shortName(winner.name)
            or drop.passed and "All passed" or liveChoice or "Rolling")
        row.score:SetText(winner and winner.score and tostring(winner.score) or progress or "")
        if winner then
            row.right:SetTextColor(playerColor(winner,.47,.86,.56))
        elseif mark then
            row.right:SetTextColor(mark[2],mark[3],mark[4])
        else
            row.right:SetTextColor(.76,.72,.65)
        end
        if open then
            if #drop.players==0 then
                local detail=nextRow(19)
                detail.name:SetPoint("LEFT",15,0)
                detail.drop=nil; detail.background:Hide(); detail.icon:Hide(); detail.arrow:SetText("")
                detail.name:SetText("No individual rolls"); detail.name:SetTextColor(.75,.71,.64)
                detail.right:SetText("")
            else
                for _,player in ipairs(drop.players) do
                    local detail=nextRow(19)
                    detail.name:SetPoint("LEFT",15,0)
                    detail.drop=nil; detail.background:Hide(); detail.icon:Hide(); detail.arrow:SetText("")
                    detail.player=player
                    detail.name:SetText(shortName(player.name))
                    detail.right:SetText(player.choice)
                    local choice=rollMarks[player.choice]
                    if choice then
                        detail.right:SetTextColor(choice[2],choice[3],choice[4])
                    else
                        detail.right:SetTextColor(.75,.71,.64)
                    end
                    detail.score:SetText(player.score and tostring(player.score) or "")
                    if player.winner then
                        detail.name:SetTextColor(playerColor(player,.47,.86,.56))
                    else
                        detail.name:SetTextColor(playerColor(player,.89,.84,.77))
                    end
                end
            end
        end
    end
    local width=body:GetWidth()
    for i=1,count do
        local row=rows[i]
        row.score:SetWidth(math.max(26,textWidth(row.score)))
        row.resultWidth=textWidth(row.right)
        fitResultColumn(row,width)
    end
    for i=count+1,#rows do rows[i].drop=nil; rows[i]:Hide() end
    contentHeight=height
    updateScroll(scroll:GetHeight(),followOffset or scroll:GetVerticalScroll())
end

local function fitWindow()
    ForeverQOLFitWindow(window,window:GetWidth(),window:GetHeight())
    toggle:SetScale(window:GetScale())
end

local function savePosition(frame)
    local saved=prefs()
    local point,_,relative,x,y=frame:GetPoint()
    if saved and point then saved.position={point,relative,x,y} end
end

local function finishResize()
    if not resizing then return end
    resizing=nil
    window:StopMovingOrSizing()
    fitWindow()
    local saved=prefs()
    if saved then saved.width,saved.height=window:GetWidth(),window:GetHeight() end
    savePosition(window)
end

local function restoredDimension(value,minimum,maximum)
    value=as(value,"number")
    if not value or value~=value then return minimum end
    return math.max(minimum,math.min(maximum,value))
end

local function toggleWindow()
    if window and window:IsShown() then window:Hide() else ForeverQOLOpenLootRolls() end
end

-- The dice can go for whoever has another addon for this. The window stays: /fqolrolls.
function ForeverQOLLootDice()
    local settings=prefs()
    return not settings or settings.dice~=false
end
function ForeverQOLSetLootDice(value)
    local settings=prefs()
    if settings then settings.dice=not not value end
    if toggle then toggle:SetShown(ForeverQOLLootDice()) end
end

local function build()
    window=CreateFrame("Frame","ForeverQOLLootRolls",UIParent,"BackdropTemplate")
    local settings=prefs()
    window:Hide()
    window:SetSize(restoredDimension(settings and settings.width,WINDOW_WIDTH,MAX_WIDTH),
        restoredDimension(settings and settings.height,WINDOW_HEIGHT,MAX_HEIGHT))
    window:SetPoint("RIGHT",UIParent,"RIGHT",-95,10)
    local position=settings and settings.position
    if ForeverQOLValidPosition(position,true) then
        window:ClearAllPoints(); window:SetPoint(position[1],UIParent,position[2],position[3],position[4])
    end
    window:SetFrameStrata("DIALOG"); window:SetToplevel(true); window:SetClampedToScreen(true)
    window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
    window:SetResizable(true)
    window:SetResizeBounds(WINDOW_WIDTH,WINDOW_HEIGHT,MAX_WIDTH,MAX_HEIGHT)
    window:SetScript("OnDragStart",function(self) self:StartMoving() end)
    window:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        savePosition(self)
    end)
    ForeverQOLStyleSettingsPanel(window)
    local header=window:CreateTexture(nil,"BACKGROUND")
    header:SetPoint("TOPLEFT",4,-4); header:SetPoint("TOPRIGHT",-4,-4)
    header:SetHeight(21); header:SetColorTexture(.13,.21,.32,.95)
    local title=label(window,"ForeverQOLUIFontSmall")
    title:SetPoint("TOPLEFT",9,-7); title:SetText("Loot Rolls"); title:SetTextColor(1,.82,.38)
    local close=CreateFrame("Button",nil,window,"BackdropTemplate")
    close:SetSize(HEADER_BUTTON_SIZE,HEADER_BUTTON_SIZE)
    close:SetPoint("TOPRIGHT",window,"TOPRIGHT",-7,-5)
    ForeverQOLStyleSettingsPanel(close)
    close:SetBackdropColor(.26,.045,.035,1)
    local closeIcon=ForeverQOLCreateSettingsIcon(close,"Close",15)
    closeIcon:SetPoint("CENTER")
    close:SetScript("OnClick",function() window:Hide() end)
    -- Parent the toggle to UIParent so it stays clickable when the panel is hidden.
    toggle=CreateFrame("Button","ForeverQOLLootRollsToggle",UIParent,"BackdropTemplate")
    toggle:SetSize(23,23)
    local dicePosition=settings and settings.dicePosition
    if ForeverQOLValidPosition(dicePosition,true) then
        toggle:SetPoint(dicePosition[1],UIParent,dicePosition[2],dicePosition[3],dicePosition[4])
    else
        toggle:SetPoint("RIGHT",close,"LEFT",-4,0)
    end
    toggle:SetMovable(true)
    toggle:SetClampedToScreen(true)
    toggle:RegisterForDrag("LeftButton")
    local movingDice
    toggle:SetScript("OnDragStart",function(self)
        if not IsShiftKeyDown() then return end
        local x,y=self:GetCenter()
        self:ClearAllPoints()
        self:SetPoint("CENTER",UIParent,"BOTTOMLEFT",x,y)
        movingDice=true
        GameTooltip:Hide()
        self:StartMoving()
    end)
    toggle:SetScript("OnDragStop",function(self)
        if not movingDice then return end
        self:StopMovingOrSizing()
        movingDice=nil
        local point,_,relative,x,y=self:GetPoint()
        local saved=prefs()
        if saved then saved.dicePosition={point,relative,x,y} end
    end)
    -- On the title bar of the open window, which moves forward when clicked. With the
    -- window closed the dice stays behind other windows.
    local function follow()
        if not window:IsShown() then toggle:SetFrameStrata("HIGH"); return end
        local level=window:GetFrameLevel()+5
        if toggle:GetFrameStrata()~="DIALOG" then toggle:SetFrameStrata("DIALOG") end
        if toggle:GetFrameLevel()~=level then toggle:SetFrameLevel(level) end
    end
    local watch=CreateFrame("Frame",nil,window)
    watch:SetScript("OnUpdate",follow); watch:SetScript("OnShow",follow); watch:SetScript("OnHide",follow)
    follow()
    ForeverQOLStyleSettingsPanel(toggle)
    local dice=toggle:CreateTexture(nil,"ARTWORK")
    dice:SetSize(20,20); dice:SetPoint("CENTER")
    dice:SetTexture(rollMarks.Need[1])
    toggle:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    -- Right-click: who gets which blessing or buff, for classes that have them.
    local function buffs() return ForeverQOLBuffClass and ForeverQOLBuffClass() and ForeverQOLOpenMiniAssignments end
    -- With Shift: the boss screen, in a dungeon that has one.
    local function bosses() return ns.DungeonPanel and ns.DungeonPanel.here and ns.DungeonPanel.here() end
    toggle:RegisterForClicks("LeftButtonUp","RightButtonUp")
    toggle:SetScript("OnClick",function(_,mouse)
        if IsShiftKeyDown() then
            if mouse=="RightButton" and bosses() then ns.DungeonPanel.toggle() end
            return
        end
        if mouse=="RightButton" then
            if not buffs() then return end
            local open=ForeverQOLMiniAssignments
            if open and open:IsShown() then open:Hide() else ForeverQOLOpenMiniAssignments() end
            return
        end
        toggleWindow()
    end)
    toggle:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Forever QOL",1,.82,.25)
        GameTooltip:AddLine(window:IsShown() and "Left-click: hide Loot Rolls" or "Left-click: open Loot Rolls",1,1,1)
        if buffs() then GameTooltip:AddLine("Right-click: class buff assignments",1,1,1) end
        if bosses() then GameTooltip:AddLine(ns.DungeonPanel.isShown() and "Shift + right-click: hide the boss screen" or "Shift + right-click: open the boss screen",1,1,1) end
        GameTooltip:AddLine("Shift + left-drag to move",.75,.8,.9)
        GameTooltip:AddLine("To hide this button: Settings, General",.75,.8,.9)
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave",function() GameTooltip:Hide() end)
    toggle:SetShown(ForeverQOLLootDice())
    local line=window:CreateTexture(nil,"ARTWORK")
    line:SetPoint("TOPLEFT",8,-25); line:SetPoint("TOPRIGHT",-8,-25)
    line:SetHeight(1); line:SetColorTexture(.42,.56,.70,.9)
    scroll=CreateFrame("ScrollFrame",nil,window)
    scroll:SetPoint("TOPLEFT",LIST_LEFT,-LIST_TOP)
    body=CreateFrame("Frame",nil,scroll)
    scroll:SetScrollChild(body)

    -- Leave room below the thumb for the resize handle.
    scrollbar=CreateFrame("Slider",nil,window)
    scrollbar:Hide()
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",8,-THUMB_HEIGHT/2)
    scrollbar:SetWidth(10)
    scrollbar:EnableMouse(true)
    local track=scrollbar:CreateTexture(nil,"BACKGROUND")
    track:SetWidth(4); track:SetPoint("CENTER")
    track:SetColorTexture(.13,.20,.31,.9)
    local thumb=scrollbar:CreateTexture(nil,"ARTWORK")
    thumb:SetSize(10,THUMB_HEIGHT)
    thumb:SetColorTexture(.68,.49,.27,1)
    scrollbar:SetThumbTexture(thumb)
    scrollbar:SetScript("OnValueChanged",function(_,offset) scroll:SetVerticalScroll(offset) end)
    local function onMouseWheel(_,delta)
        if not scrollbar:IsShown() then return end
        local offset=scroll:GetVerticalScroll()-delta*(DROP_ROW_HEIGHT+ROW_GAP)
        local _,maximum=scrollbar:GetMinMaxValues()
        scrollbar:SetValue(math.max(0,math.min(offset,maximum)))
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel",onMouseWheel)
    scrollbar:EnableMouseWheel(true)
    scrollbar:SetScript("OnMouseWheel",onMouseWheel)

    local function layout(_,width,height)
        local listWidth=width-LIST_LEFT-LIST_RIGHT
        local listHeight=height-LIST_TOP-LIST_BOTTOM
        local offset=scroll:GetVerticalScroll()
        scroll:SetSize(listWidth,listHeight)
        body:SetWidth(listWidth)
        for _,row in ipairs(rows) do
            if row:IsShown() then fitResultColumn(row,listWidth) end
        end
        scrollbar:SetHeight(listHeight-THUMB_HEIGHT-GRIP_CLEARANCE)
        track:SetHeight(listHeight-GRIP_CLEARANCE)
        updateScroll(listHeight,offset)
    end
    layout(window,window:GetSize())
    window:SetScript("OnSizeChanged",layout)

    local grip=CreateFrame("Button",nil,window)
    grip:SetSize(14,14)
    grip:SetPoint("BOTTOMRIGHT",-3,3)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart",function()
        resizing=true
        window:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnDragStop",finishResize)
    grip:SetScript("OnMouseUp",finishResize)
    window:SetScript("OnHide",finishResize)

    empty=label(window); empty:SetPoint("TOPLEFT",12,-38); empty:SetTextColor(.76,.72,.65)
    fitWindow()
    window:SetScript("OnShow",function() fitWindow(); render() end)
    window:SetScript("OnEvent",fitWindow)
    window:RegisterEvent("UI_SCALE_CHANGED"); window:RegisterEvent("DISPLAY_SIZE_CHANGED")
    if UISpecialFrames then table.insert(UISpecialFrames,"ForeverQOLLootRolls") end
end

function ForeverQOLOpenLootRolls()
    if not window then build() end
    if not window:IsShown() then window:Show() else render() end
    window:Raise()
    toggle:SetFrameLevel(window:GetFrameLevel()+5)
end

function ForeverQOLLootRollAutoOpen()
    local settings=prefs()
    return settings and settings.autoOpen~=false
end

function ForeverQOLSetLootRollAutoOpen(value)
    local settings=prefs()
    if settings then settings.autoOpen=not not value end
end

local function queueRefresh()
    if not window or not window:IsShown() or refreshPending then return end
    refreshPending=true
    C_Timer.After(0,function() refreshPending=nil; render() end)
end

events:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_LOGIN" then
        if not window then build() end
    elseif event=="START_LOOT_ROLL" then
        if window and window:IsShown() then
            followStart=true
        elseif ForeverQOLLootRollAutoOpen() then
            followStart=true
            ForeverQOLOpenLootRolls()
        end
    elseif event=="LOOT_HISTORY_CLEAR_HISTORY" then
        visibleDrops=nil
        expanded=nil
    end
    queueRefresh()
end)
for _,event in ipairs({"PLAYER_LOGIN","START_LOOT_ROLL","LOOT_HISTORY_UPDATE_DROP","LOOT_HISTORY_UPDATE_ENCOUNTER",
    "LOOT_HISTORY_CLEAR_HISTORY","GET_ITEM_INFO_RECEIVED"}) do
    events:RegisterEvent(event)
end

SLASH_FOREVERQOLLOOTROLLS1="/fqolrolls"
SlashCmdList.FOREVERQOLLOOTROLLS=toggleWindow


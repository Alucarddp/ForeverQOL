-- Visible inventory only. No AH queries, saved item copies or secure button overrides.
local G=ForeverQOLScoring
local worker=CreateFrame("Frame")
local marks,watched={},{}
local dirty,job,retry
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function enabled() return ForeverQOLDB and ForeverQOLDB.bagUpgradeArrows~=false end
local function mark(button,on,link)
    local art=marks[button]
    if on and not art then
        art={}
        marks[button]=art
        local function texture()
            local t=button:CreateTexture(nil,"OVERLAY",nil,7)
            art[#art+1]=t
            return t
        end
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-greenarrow") then
            local t=texture()
            t:SetAtlas("bags-greenarrow")
            t:SetSize(17,17)
            t:SetPoint("TOPLEFT",button,"TOPLEFT",1,-1)
        else
            -- Outlined arrow for clients without the native atlas.
            local function bar(x,y,w,h,angle,green)
                local t=texture()
                t:SetSize(w,h)
                t:SetPoint("CENTER",button,"TOPLEFT",x,-y)
                t:SetColorTexture(.03,green,.08,1)
                if angle then t:SetRotation(angle) end
            end
            for _,pad in ipairs({2,0}) do
                local green=pad==0 and 1 or .12
                bar(10,11,4+pad,12+pad,nil,green)
                bar(7,7,11+pad,4+pad,.7854,green)
                bar(13,7,11+pad,4+pad,-.7854,green)
            end
        end
    end
    if art then
        art.link=on and link or nil
        for _,t in ipairs(art) do t:SetShown(on) end
    end
end
local function isUpgrade(gain)
    return gain~=nil and (gain.percent or gain.gain)>=.05
end

-- Highlight only the best legal destination. Textures leave the native
-- paper doll buttons, their tooltips and all equip actions untouched.
local destination={
    [11]="CharacterFinger0Slot",[12]="CharacterFinger1Slot",
    [13]="CharacterTrinket0Slot",[14]="CharacterTrinket1Slot",
    [16]="CharacterMainHandSlot",[17]="CharacterSecondaryHandSlot",
}
local bars,active={},nil
local cursor=CreateFrame("Frame")
cursor:Hide()
local function clearTarget()
    if active then
        active.edge:Hide()
        active.fill:Hide()
        active=nil
    end
end
local function showTarget(b)
    local art=bars[b]
    if not art then
        local function stripe(layer,inset,y,h,r,g,blue)
            local t=b:CreateTexture(nil,"OVERLAY",nil,layer)
            t:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",inset,y)
            t:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-inset,y)
            t:SetHeight(h)
            t:SetColorTexture(r,g,blue,1)
            return t
        end
        art={edge=stripe(6,1,1,6,.01,.08,.02),fill=stripe(7,2,2,4,.16,1,.30)}
        bars[b]=art
    end
    active=art
    art.edge:Show()
    art.fill:Show()
end
local function targetHeldItem()
    -- The bar marks a slot on your character, so it needs the gear you are wearing.
    if not enabled() or InCombatLockdown() or not GetCursorInfo or not G.title() or G.comparison() then return end
    local kind,id,link=GetCursorInfo()
    if not public(kind) or kind~="item" or not public(link) or not public(id) then return end
    -- Never fall back to the base ID for a random-suffix item.
    if type(link)~="string" or link=="" then return true end
    local loc=select(4,C_Item.GetItemInfoInstant(link))
    if not public(loc) then return end
    if not loc then return true end
    if loc~="INVTYPE_FINGER" and loc~="INVTYPE_TRINKET" and loc~="INVTYPE_WEAPON" then return end
    local slots=G.comparisonSlots(loc)
    if not slots or not slots[2] then return end
    if C_Item.IsItemDataCachedByID and C_Item.RequestLoadItemDataByID and id and not C_Item.IsItemDataCachedByID(id) then
        C_Item.RequestLoadItemDataByID(id)
        return true
    end
    if not C_Item.IsEquippableItem(link) then return end
    local gain,missing=G.shoppingGain(link,nil,nil,loc,{},slots)
    if missing then return true end
    if not isUpgrade(gain) then return end
    local b=_G[destination[gain.slot]]
    if b and not (b.IsForbidden and b:IsForbidden()) and b:IsVisible() then showTarget(b) end
end
local remaining,delay=0,0
local function refreshTarget()
    clearTarget()
    cursor:Hide()
    if not enabled() or InCombatLockdown() or not GetCursorInfo then return end
    local panel=PaperDollFrame or CharacterFrame
    if not panel or not panel:IsVisible() then return end
    remaining,delay=4,0
    cursor:Show()
end
cursor:SetScript("OnUpdate",function(self,dt)
    delay=delay-dt
    if delay>0 then return end
    self:Hide()
    remaining=remaining-1
    if targetHeldItem() and remaining>0 then
        delay=.15
        self:Show()
    end
end)
local hooked
local function watchDoll()
    local panel=PaperDollFrame or CharacterFrame
    if panel and panel~=hooked then
        hooked=panel
        panel:HookScript("OnShow",refreshTarget)
        panel:HookScript("OnHide",function() cursor:Hide(); clearTarget() end)
    end
end
watchDoll()
cursor:RegisterEvent("CURSOR_CHANGED")
cursor:RegisterEvent("PLAYER_LOGIN")
cursor:RegisterEvent("ADDON_LOADED")
cursor:SetScript("OnEvent",function(_,event)
    if event~="CURSOR_CHANGED" then watchDoll() end
    refreshTarget()
end)
local function queue()
    refreshTarget()
    dirty,job,retry=true,nil,0
    worker:Show()
end
G.refreshBagArrows=queue
local function watch(frame)
    if not frame or watched[frame] then return end
    watched[frame]=true
    frame:HookScript("OnShow",queue)
    frame:HookScript("OnHide",queue)
end
local function isItemButton(b)
    return public(b) and type(b)=="table" and type(b.IsVisible)=="function"
        and type(b.GetID)=="function" and type(b.CreateTexture)=="function"
end
local function collect()
    local list,seen={},{}
    local function add(b,bag,slot,alternate)
        -- Containers can yield (index, button), bank pools (button, true).
        if not isItemButton(b) then
            if not isItemButton(alternate) then return end
            b=alternate
        end
        if seen[b] or (b.IsForbidden and b:IsForbidden()) or not b:IsVisible() then return end
        if b.GetBagID then
            local id=b:GetBagID()
            if not public(id) then return end
            if id~=nil then bag=id end
        end
        -- The Forever bank window keeps both numbers under names of its own.
        if b.GetBankTabID and b.GetContainerSlotID then
            bag,slot=b:GetBankTabID(),b:GetContainerSlotID()
        else
            slot=slot or (b.GetSlotID and b:GetSlotID()) or b:GetID()
        end
        if not public(bag) or not public(slot) or type(bag)~="number" or type(slot)~="number" or slot<1 then return end
        seen[b]=true
        -- A sort can reassign an existing button long before its scoring turn.
        if marks[b] and marks[b].link then
            local now=C_Container.GetContainerItemLink(bag,slot)
            if not public(now) or marks[b].link~=now then mark(b,false) end
        end
        list[#list+1]={button=b,bag=bag,slot=slot}
    end
    local function container(frame,bank)
        if not frame then return end
        watch(frame)
        if not frame:IsVisible() then return end
        local bag=bank or (frame.GetBagID and frame:GetBagID()) or frame:GetID()
        if frame.EnumerateValidItems then
            for key,value in frame:EnumerateValidItems() do add(value,bag,nil,key) end
        elseif frame.Items then
            for _,b in ipairs(frame.Items) do add(b,bag) end
        elseif frame.GetName and frame:GetName() and not bank then
            for i=1,frame.size or 40 do add(_G[frame:GetName().."Item"..i],bag) end
        end
    end
    container(ContainerFrameCombinedBags)
    for i=1,NUM_CONTAINER_FRAMES or 13 do container(_G["ContainerFrame"..i]) end
    watch(BankFrame)
    if BankFrame and BankFrame:IsVisible() then
        local main=Enum and Enum.BagIndex and Enum.BagIndex.Bank or -1
        for i=1,NUM_BANKGENERIC_SLOTS or 28 do add(_G["BankFrameItem"..i],main,i) end
        container(BankFrame,main)
        container(BankFrame.BankSlotsFrame,main)
        local panel=BankFrame.BankPanel
        -- Another page or tab deals the same buttons out again.
        if panel and not watched[panel] and type(panel.GenerateItemSlotsForSelectedTab)=="function" then
            hooksecurefunc(panel,"GenerateItemSlotsForSelectedTab",queue)
        end
        container(panel,main)
        if panel and panel.EnumerateValidItems==nil and panel.itemButtonPool then
            for key,value in panel.itemButtonPool:EnumerateActive() do add(key,main,nil,value) end
        end
    end
    for b in pairs(marks) do if not seen[b] then mark(b,false) end end
    return {list=list,pos=1,worn={}}
end
local function check(row,worn)
    local b=row.button
    if not b:IsVisible() then return false end
    local link=C_Container.GetContainerItemLink(row.bag,row.slot)
    if not public(link) then return false end
    if not link then
        local id=C_Container.GetContainerItemID and C_Container.GetContainerItemID(row.bag,row.slot)
        return false,public(id) and id~=nil
    end
    local _,_,_,loc=C_Item.GetItemInfoInstant(link)
    if not public(loc) or not loc then return false,true end
    if not G.comparisonSlots(loc) then return false end
    if C_Item.IsItemDataCachedByID and C_Item.RequestLoadItemDataByID then
        local id=tonumber(link:match("item:(%d+)"))
        if id and not C_Item.IsItemDataCachedByID(id) then
            if retry==0 then C_Item.RequestLoadItemDataByID(id) end
            return false,true
        end
    end
    if not C_Item.IsEquippableItem(link) then return false end
    local gain,missing=G.shoppingGain(link,nil,nil,loc,worn)
    -- Match tooltip rounding, including positive partial estimates. AH filters
    -- like budget and minimum purchase gain do not apply to owned items.
    return isUpgrade(gain),missing,link
end
worker:SetScript("OnUpdate",function(self,elapsed)
    if not enabled() or InCombatLockdown() or not G.title() then
        for b in pairs(marks) do mark(b,false) end
        job=nil
        self:Hide()
        return
    end
    if dirty then
        dirty=false
        job=collect()
    end
    local current=job
    if not current then self:Hide(); return end
    local start=debugprofilestop()
    for i=1,12 do
        local row=current.list[current.pos]
        if not row then
            self:Hide()
            if current.missing and retry<3 then
                retry=retry+1
                C_Timer.After(.4,function()
                    if job==current then dirty=true; self:Show() end
                end)
            else job=nil end
            return
        end
        current.pos=current.pos+1
        local on,missing,link=check(row,current.worn)
        if job~=current then return end
        mark(row.button,on,link)
        current.missing=current.missing or missing
        if debugprofilestop()-start> (elapsed>.025 and .25 or .65) then return end
    end
end)
worker:Hide()
worker:SetScript("OnEvent",queue)
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","BAG_OPEN","BAG_CLOSED","BAG_UPDATE_DELAYED",
    "BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","PLAYER_LEVEL_UP"}) do
    pcall(worker.RegisterEvent,worker,event)
end
-- The profile, weight and seal hooks in UpgradeFinder invalidate parsed items.
hooksecurefunc(G,"invalidateItems",queue)
if UpdateContainerFrameAnchors then hooksecurefunc("UpdateContainerFrameAnchors",queue) end

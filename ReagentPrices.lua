-- Shift shows the price of the hovered recipe's required quantity. Keep our
-- display separate: never rewrite another addon's tooltip prices or native slots.
local watcher=CreateFrame("Frame")
local item,owner,panel
local shiftQueued,refreshing
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function number(v) if public(v) and type(v)=="number" and v==v and v>=0 then return v end end
local function hide() if panel then panel:Hide() end end
local function read()
    if not ForeverQOLDB or ForeverQOLDB.reagentPrices==false or not item
        or (InCombatLockdown and InCombatLockdown()) or not GameTooltip:IsShown()
        or GameTooltip:GetOwner()~=owner or not ProfessionsFrame or not ProfessionsFrame:IsShown() then return end
    local form=ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if not form or not form.GetRecipeInfo then return end
    local parent=owner
    for _=1,20 do
        if parent==form then break end
        parent=parent and parent:GetParent()
    end
    if parent~=form then return end
    local info=form:GetRecipeInfo()
    if not public(info) or type(info)~="table" or not number(info.recipeID) then return end
    local schematic=C_TradeSkillUI.GetRecipeSchematic(info.recipeID,false)
    if not public(schematic) or type(schematic)~="table" then return end
    local slots=schematic.reagentSlotSchematics
    if not public(slots) or type(slots)~="table" then return end
    local qty=0
    for _,slot in ipairs(slots) do
        if not public(slot.required) then return end
        if slot.required~=false then
            if not public(slot.reagents) or type(slot.reagents)~="table" then return end
            for _,reagent in ipairs(slot.reagents) do
                if not public(reagent.itemID) then return end
                if reagent.itemID==item then
                    local n=number(slot.quantityRequired)
                    if not n or n<1 then return end
                    -- Ambiguous alternative materials need a selected allocation;
                    -- do not guess a total from a list of possible reagents.
                    if #slot.reagents~=1 then return end
                    qty=qty+n
                end
            end
        end
    end
    if qty<1 then return end
    local get=C_Item and C_Item.GetItemInfo or GetItemInfo
    if not get then return end
    local name,_,_,_,_,_,_,_,_,_,sell=get(item)
    if not public(name) or type(name)~="string" then return end
    sell=number(sell)
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    local auction
    if api and api.GetAuctionPriceByItemID then
        local ok,value=pcall(api.GetAuctionPriceByItemID,"ForeverQOL",item)
        if ok then auction=number(value) end
    end
    return {name=name,quantity=qty,vendor=sell and sell*qty,auction=auction and auction*qty}
end
local function money(value)
    if value==nil then return "Unavailable" end
    value=math.floor(value+.5)
    -- The same coin formatting used by the installed Auctionator tooltip.
    local format=Auctionator and Auctionator.Utilities and Auctionator.Utilities.CreatePaddedMoneyString
    if format then
        local ok,text=pcall(format,value)
        if ok and public(text) and type(text)=="string" then return text end
    end
    if GetMoneyString then return GetMoneyString(value,true) end
    local parts={}
    for _,coin in ipairs({{10000,"Gold"},{100,"Silver"},{1,"Copper"}}) do
        local count=math.floor(value/coin[1]); value=value%coin[1]
        if count>0 or (#parts==0 and coin[1]==1) then
            parts[#parts+1]=count.." |TInterface\\MoneyFrame\\UI-"..coin[2].."Icon:12:12:0:0|t"
        end
    end
    return table.concat(parts," ")
end
local function create()
    if panel then return end
    -- Native tooltip template sizes itself to its text, fonts and coin rows.
    panel=CreateFrame("GameTooltip","ForeverQOLReagentPrices",GameTooltip,"GameTooltipTemplate")
    panel:EnableMouse(false); panel:SetClampedToScreen(true)
end
local function inlineAvailable()
    return Auctionator and Auctionator.Tooltip and type(Auctionator.Tooltip.ShowTipWithPricing)=="function"
        and type(GameTooltip.RefreshData)=="function"
end
local function refresh()
    if inlineAvailable() or not IsShiftKeyDown() then hide(); return end
    local ok,data=pcall(read)
    if not ok or not data then hide(); return end
    create()
    panel:SetOwner(GameTooltip,"ANCHOR_NONE")
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT",ProfessionsFrame,"TOPRIGHT",8,-72)
    panel:ClearLines()
    panel:AddLine(data.name,1,1,1)
    panel:AddLine(data.quantity.." required - 1 craft",0,.8,1)
    panel:AddDoubleLine("Vendor",money(data.vendor),1,.82,0,1,1,1)
    panel:AddDoubleLine("Auction (cached)",money(data.auction),1,.82,0,1,1,1)
    panel:Show()
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,function(tooltip,data)
        if tooltip~=GameTooltip then return end
        item=data and number(data.id) or nil
        owner=tooltip:GetOwner()
        refresh()
    end)
end
function ForeverQOLSetReagentPrices(value)
    ForeverQOLDB.reagentPrices=not not value; refresh()
end
local function refreshInline()
    if shiftQueued or not inlineAvailable() then return end
    shiftQueued=true
    -- Wait just until modifier state has settled, not for the tooltip's periodic
    -- item-data refresh. Coalesce left/right Shift changes in the same frame.
    C_Timer.After(0,function()
        shiftQueued=false
        if refreshing or not inlineAvailable() then return end
        local ok,data=pcall(read)
        if not ok or not data then return end
        refreshing=true
        -- Rebuild the current item once; Auctionator's normal post-call writes
        -- its Vendor/Auction rows with the existing recipe quantity. Never append
        -- a second set of pricing lines or edit Auctionator's saved preferences.
        pcall(GameTooltip.RefreshData,GameTooltip)
        refreshing=false
    end)
end
watcher:SetScript("OnEvent",function(_,event,key)
    if event=="MODIFIER_STATE_CHANGED" then
        if key and key~="LSHIFT" and key~="RSHIFT" then return end
        refresh(); refreshInline()
    elseif event=="TRADE_SKILL_CLOSE" or event=="PLAYER_REGEN_DISABLED" then hide()
    else refresh() end
end)
for _,event in ipairs({"MODIFIER_STATE_CHANGED","GET_ITEM_INFO_RECEIVED","TRADE_SKILL_DETAILS_UPDATE",
    "TRADE_SKILL_CLOSE","PLAYER_REGEN_DISABLED"}) do watcher:RegisterEvent(event) end

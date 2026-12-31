-- Buy missing vendor reagents for the selected recipe, limited by carried
-- non-vendor materials and the requested craft count. No purchases on opening.
local driver=CreateFrame("Frame")
local panel,button,caption,shownPlan,job,merchant,queued,lastRecipe
local materialLabel,maxButton
local refresh,queue
local quantityBox,selectionRecipe,requested,lastNative,customQuantity
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function num(v) if public(v) and type(v)=="number" and v==v then return v end end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function enabled() return ForeverQOLDB and ForeverQOLDB.merchantReagents~=false end
local function context()
    if not merchant or not enabled() or combat() or not MerchantFrame or not MerchantFrame:IsShown()
        or MerchantFrame.selectedTab~=1 or not ProfessionsFrame or not ProfessionsFrame:IsShown() then return end
    local form=ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if not form or not form.GetRecipeInfo then return end
    local info=form:GetRecipeInfo()
    if public(info) and type(info)=="table" then return num(info.recipeID) end
end
local function craftQuantity(recipe)
    local page=ProfessionsFrame and ProfessionsFrame.CraftingPage
    local input=page and page.CreateMultipleInputBox
    local native
    if input and type(input.GetValue)=="function" then
        local ok,value=pcall(input.GetValue,input)
        if ok then native=num(value) end
    end
    if recipe~=selectionRecipe then
        selectionRecipe=recipe; customQuantity=false
        requested=native and native>=1 and math.floor(native) or 1
    elseif native~=lastNative and not customQuantity and native and native>=1 then
        requested=math.floor(native)
    end
    lastNative=native
    return requested
end
local function count(id)
    -- Bags only; bank materials cannot be consumed here for this calculation.
    return num(C_Item.GetItemCount(id,false,false,false))
end
local function itemID(link)
    if public(link) and type(link)=="string" then return tonumber(link:match("item:(%d+)")) end
end
local function vendor(index)
    local data
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then data=C_MerchantFrame.GetItemInfo(index)
    elseif GetMerchantItemInfo then
        local name,_,price,bundle,stock,purchasable,_,extended=GetMerchantItemInfo(index)
        data={name=name,price=price,stackCount=bundle,numAvailable=stock,isPurchasable=purchasable,hasExtendedCost=extended}
    end
    if not public(data) or type(data)~="table" then return end
    local price,bundle,stock=num(data.price),num(data.stackCount),num(data.numAvailable)
    local max=num(GetMerchantItemMaxStack(index))
    if not price or price<0 or not bundle or bundle<1 or not max or max<bundle or not stock
        or not public(data.isPurchasable) or data.isPurchasable~=true
        or not public(data.hasExtendedCost) or data.hasExtendedCost~=false
        or not public(data.name) or type(data.name)~="string" then return end
    local id=itemID(GetMerchantItemLink(index))
    if id then return {id=id,index=index,name=data.name,price=price,bundle=bundle,stock=stock,max=max} end
end
local function build()
    local recipe=context(); if not recipe then return end
    local desired=craftQuantity(recipe)
    if not desired or desired<1 or desired>5000 then return {recipe=recipe,reason="Enter 1 to 5,000 crafts"} end
    local schematic=C_TradeSkillUI.GetRecipeSchematic(recipe,false)
    if not public(schematic) or type(schematic)~="table" then return end
    local slots=schematic.reagentSlotSchematics
    if not public(slots) or type(slots)~="table" then return end
    local reagents={}
    for _,slot in ipairs(slots) do
        if not public(slot.required) then return end
        if slot.required~=false then
            local qty=num(slot.quantityRequired)
            if not qty or qty<1 or not public(slot.reagents) or type(slot.reagents)~="table" or #slot.reagents~=1 then return end
            local id=num(slot.reagents[1].itemID); if not id then return end
            reagents[id]=(reagents[id] or 0)+qty
        end
    end
    local vendors={}
    for index=1,GetMerchantNumItems() do
        local v=vendor(index)
        if v and not vendors[v.id] then vendors[v.id]=v end
    end
    local limitingID, perCraft
    local crafts,held=nil,{}
    for id,qty in pairs(reagents) do
        held[id]=count(id); if not held[id] then return end
        if not vendors[id] then
            local possible=math.floor(held[id]/qty)
            if not crafts or possible<crafts or (possible==crafts and id<limitingID) then
                crafts,limitingID,perCraft=possible,id,qty
            end
        end
    end
    local material
    if limitingID then
        local getter=C_Item.GetItemNameByID or GetItemInfo
        local name=getter and getter(limitingID)
        material=string.format("%d %s / %d per craft = %d crafts",held[limitingID],public(name) and type(name)=="string" and name or "materials",perCraft,crafts)
    end
    local materialMax=crafts
    if crafts and crafts<1 then return {recipe=recipe,material=material,reason="Need carried non-vendor materials"} end
    crafts=math.min(desired,crafts or desired)
    if crafts>5000 then return {recipe=recipe,reason="Batch too large (over 5,000 crafts)"} end
    local plan={material=material,materialMax=materialMax,recipe=recipe,crafts=crafts,requested=desired,items={},cost=0,total=0}
    local calls=0
    for id,qty in pairs(reagents) do
        local v=vendors[id]
        if v then
            local need=math.max(0,crafts*qty-held[id])
            if need>0 then
                v.quantity=math.ceil(need/v.bundle)*v.bundle
                if v.stock~=-1 and v.stock<v.quantity then return {recipe=recipe,reason="Vendor has too little "..v.name} end
                plan.cost=plan.cost+v.quantity/v.bundle*v.price
                plan.total=plan.total+v.quantity
                calls=calls+math.ceil(v.quantity/(math.floor(v.max/v.bundle)*v.bundle))
                plan.items[#plan.items+1]=v
            end
        end
    end
    table.sort(plan.items,function(a,b) return a.id<b.id end)
    if calls>100 then plan.reason="Batch too large (over 100 purchases)"
    elseif #plan.items==0 then plan.reason="You already have enough reagents"
    elseif plan.cost>GetMoney() then plan.reason="Not enough gold for all reagents" end
    local keys={recipe,crafts,desired,plan.cost}
    for _,v in ipairs(plan.items) do keys[#keys+1]=v.id..":"..v.index..":"..v.quantity..":"..v.price..":"..v.bundle end
    plan.key=table.concat(keys,"/")
    return plan
end
local function safePlan()
    if combat() then return end
    local ok,plan=pcall(build); if ok then return plan end
end
local function say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFQOL:|r "..text) end end
local function money(copper)
    return string.format("%dg %ds %dc",math.floor(copper/10000),math.floor(copper/100)%100,copper%100)
end
local function stop(message)
    job=nil
    if message then say(message) end
    refresh()
end
local function step(active)
    if job~=active then return end
    if context()~=active.plan.recipe then stop("Reagent purchase stopped."); return end
    local line=active.plan.items[active.index]
    if not line then stop("Reagents purchased for "..active.plan.crafts.." crafts."); return end
    local current=vendor(line.index)
    if not current or current.id~=line.id or current.price~=line.price or current.bundle~=line.bundle then
        stop("Vendor items changed; purchase stopped."); return
    end
    local quantity=math.min(active.left,math.floor(current.max/current.bundle)*current.bundle)
    if quantity<1 or quantity/current.bundle*current.price>GetMoney() or (current.stock~=-1 and current.stock<quantity) then
        stop("Not enough gold or vendor stock; purchase stopped."); return
    end
    local before=count(line.id); if not before then stop("Item count unavailable; purchase stopped."); return end
    local ok=pcall(BuyMerchantItem,line.index,quantity)
    if not ok then stop("Reagent purchase was blocked."); return end
    -- Never retry an unconfirmed buy (which could double-purchase on lag).
    local function confirm(attempt)
        if job~=active then return end
        if context()~=active.plan.recipe then stop("Reagent purchase stopped."); return end
        local after=count(line.id)
        if after and after>=before+quantity then
            active.left=active.left-quantity
            if active.left<=0 then
                active.index=active.index+1
                local nextLine=active.plan.items[active.index]
                active.left=nextLine and nextLine.quantity or 0
            end
            step(active)
        elseif attempt<4 then C_Timer.After(.5,function() confirm(attempt+1) end)
        else stop("Purchase not confirmed. Check bag space; no further items bought.") end
    end
    C_Timer.After(.25,function() confirm(1) end)
end
local function click()
    if job or not shownPlan or shownPlan.reason then return end
    local plan=safePlan()
    if not plan or plan.reason or plan.key~=shownPlan.key then
        refresh(); say("Reagent quantity or cost changed. Review the updated button."); return
    end
    job={plan=plan,index=1,left=plan.items[1].quantity}
    button:SetEnabled(false); quantityBox:SetEnabled(false); quantityBox:ClearFocus(); caption:SetText("Buying reagents...")
    step(job)
end
local function create()
    if panel then return end
    panel=CreateFrame("Frame","ForeverQOLMerchantReagents",UIParent,"BackdropTemplate")
    panel:SetToplevel(true); panel:SetSize(320,110); panel:SetPoint("TOPLEFT",MerchantFrame,"BOTTOMLEFT",16,-30)
    panel:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12})
    panel:SetBackdropColor(.063,.093,.14,.99)
    panel:SetBackdropBorderColor(.42,.55,.68,1)

    button=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    if ForeverQOLStyleButton then ForeverQOLStyleButton(button) end

    button:SetPoint("BOTTOMLEFT",8,7); button:SetPoint("BOTTOMRIGHT",-8,7); button:SetHeight(23)
    caption=panel:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    caption:SetPoint("BOTTOMLEFT",8,32); caption:SetPoint("BOTTOMRIGHT",-8,32)
    quantityBox=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
    quantityBox:SetSize(48,20); quantityBox:SetPoint("TOPLEFT",64,-10)
    quantityBox:SetAutoFocus(false); quantityBox:SetNumeric(true); quantityBox:SetMaxLetters(4)
    local qtyLabel=panel:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    qtyLabel:SetPoint("RIGHT",quantityBox,"LEFT",-9,0); qtyLabel:SetText("Crafts:")
    quantityBox:SetScript("OnTextChanged",function(self,userInput)
        if not userInput or job then return end
        customQuantity=true; requested=num(self:GetNumber())
        if requested then requested=math.floor(requested) end
        queue()
    end)
    quantityBox:SetScript("OnEnterPressed",function(self) self:ClearFocus(); queue() end)
    quantityBox:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    panel:HookScript("OnHide",function() quantityBox:ClearFocus() end)
    maxButton=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    if ForeverQOLStyleButton then ForeverQOLStyleButton(maxButton) end
    maxButton:SetSize(138,22); maxButton:SetPoint("LEFT",quantityBox,"RIGHT",10,0)
    maxButton:SetText("Use material max")
    maxButton:SetScript("OnClick",function()
        if job or not shownPlan or not shownPlan.materialMax then return end
        requested=math.min(5000,shownPlan.materialMax)
        customQuantity=true
        quantityBox:ClearFocus()
        refresh()
    end)
    materialLabel=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    materialLabel:SetPoint("TOPLEFT",8,-37); materialLabel:SetPoint("TOPRIGHT",-8,-37)
    button:SetScript("OnClick",click)
    button:SetScript("OnEnter",function()
        GameTooltip:SetOwner(button,"ANCHOR_RIGHT"); GameTooltip:SetText("Buy recipe reagents")
        if shownPlan then
            if shownPlan.reason then GameTooltip:AddLine(shownPlan.reason,1,.7,.2,true) end
            for _,v in ipairs(shownPlan.items or {}) do
                GameTooltip:AddLine(v.quantity.." "..v.name.." - "..money(v.quantity/v.bundle*v.price),1,1,1)
            end
        end
        GameTooltip:AddLine("Buys missing vendor reagents for the displayed craft count, limited by carried materials. The count follows the recipe until you edit Crafts here; switching recipes resets it.",.6,.85,1,true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
refresh=function()
    if job then return end
    shownPlan=safePlan()
    if not shownPlan then if panel then panel:Hide() end; return end
    create(); panel:Show()
    if not quantityBox:HasFocus() then quantityBox:SetNumber(requested or 0) end
    quantityBox:SetEnabled(not combat())
    materialLabel:SetText(shownPlan.material or "Choose how many crafts to supply")
    maxButton:SetEnabled((shownPlan.materialMax or 0)>0)
    local items=shownPlan.items or {}
    local detail=#items==1 and (items[1].quantity.." "..items[1].name) or ((shownPlan.total or 0).." reagents")
    button:SetText(shownPlan.reason and "Buy recipe reagents" or ("Buy ("..detail..")"))
    button:SetEnabled(not shownPlan.reason)
    caption:SetText(shownPlan.reason or (shownPlan.crafts..(shownPlan.crafts<shownPlan.requested and "/"..shownPlan.requested or "").." crafts - "..money(shownPlan.cost)))
end
queue=function()
    if queued then return end
    queued=true; C_Timer.After(0,function() queued=false; refresh() end)
end
function ForeverQOLSetMerchantReagents(value)
    ForeverQOLDB.merchantReagents=not not value
    if not value then job=nil end
    queue()
end
driver:SetScript("OnEvent",function(_,event)
    if event=="MERCHANT_SHOW" then
        merchant=true; local elapsed=0; lastRecipe=nil; selectionRecipe=nil; lastNative=nil
        -- Read selection only while a merchant is open; no native methods hooked.
        driver:SetScript("OnUpdate",function(_,dt)
            elapsed=elapsed+dt; if elapsed<.5 then return end; elapsed=0
            local ok,id=pcall(context); if not ok then id=nil end
            local previous=requested
            if id then craftQuantity(id) end
            if id~=lastRecipe or requested~=previous then lastRecipe=id; queue() end
        end)
    elseif event=="MERCHANT_CLOSED" then
        merchant=false; job=nil; driver:SetScript("OnUpdate",nil)
        if panel then panel:Hide() end
        return
    elseif event=="PLAYER_REGEN_DISABLED" or event=="TRADE_SKILL_CLOSE" then
        job=nil; if panel then panel:Hide() end; return
    end
    queue()
end)
for _,event in ipairs({"MERCHANT_SHOW","MERCHANT_CLOSED","MERCHANT_UPDATE","BAG_UPDATE_DELAYED",
    "PLAYER_MONEY","TRADE_SKILL_SHOW","TRADE_SKILL_CLOSE","TRADE_SKILL_DETAILS_UPDATE",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","GET_ITEM_INFO_RECEIVED"}) do driver:RegisterEvent(event) end

-- A targeting-only secure button: no action occurs without an item-target cursor.
local itemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
local picker = CreateFrame("Frame", "ForeverQOLWeaponPicker", UIParent,"BackdropTemplate")
ForeverQOLStylePanel(picker)
picker:SetSize(120, 92)
picker:SetPoint("CENTER", UIParent, "CENTER", 0, -100)
picker:SetFrameStrata("DIALOG")
picker:SetToplevel(true)
picker:SetClampedToScreen(true)
picker:SetMovable(true)
picker:EnableMouse(true)
picker:RegisterForDrag("LeftButton")
local moving = false
local wake
local function startMoving()
    if IsShiftKeyDown() and not InCombatLockdown() then
        moving = true
        picker:StartMoving()
    end
end
local function stopMoving()
    if not moving or InCombatLockdown() then return end
    picker:StopMovingOrSizing()
    moving = false
    if ForeverQOLDB then
        local point, _, relativePoint, x, y = picker:GetPoint()
        ForeverQOLDB.weaponPickerPosition = {point = point, relativePoint = relativePoint, x = x, y = y}
    end
end
picker:SetScript("OnDragStart", startMoving)
picker:SetScript("OnDragStop", stopMoving)
picker:SetScript("OnHide", stopMoving)
local background = picker:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(.025,.035,.06,.96)
local title = picker:CreateFontString(nil, "OVERLAY", "ForeverQOLUIFontSmall")
title:SetPoint("TOP", 0, -6)
title:SetText("Apply to weapon")
local buttons = {}
local preparedItem, preparedUntil, weaponItem, weaponUntil
local function public(value) return not issecretvalue or not issecretvalue(value) end
local function prepareItem(id, link)
    if InCombatLockdown() then return end
    if wake then wake() end
    -- Every new item use replaces the context, including crates/material targets.
    preparedItem,weaponItem=nil,nil
    if ForeverQOLDB and ForeverQOLDB.weaponPicker==false then return end
    if MerchantFrame and MerchantFrame:IsShown() then return end
    -- The bag click is observed AFTER use: the last item may already be gone.
    -- Never pass an empty slot or restricted item value to GetItemInfo.
    if not public(id) or type(id)~="number" or id<=0 then return end
    if not public(link) then return end
    if not link and C_Item and C_Item.GetItemInfo then
        local ok, _, itemLink = pcall(C_Item.GetItemInfo,id)
        if not ok or not public(itemLink) then return end
        link = itemLink
    end
    if type(link)~="string" then return end
    local name = string.lower(link)
    if not (name:find("sharpening stone",1,true) or name:find("weightstone",1,true)
        or name:find("wizard oil",1,true) or name:find("mana oil",1,true)) then return end
    weaponItem,weaponUntil=id,GetTime()+30
    if GetUnitSpeed("player")~=0 then preparedItem,preparedUntil="item:"..id,weaponUntil end
end
-- Observe the completed bag click without wrapping the protected item-use API.
if type(ContainerFrameItemButton_OnClick) == "function" then
    hooksecurefunc("ContainerFrameItemButton_OnClick", function(button, mouseButton)
        if mouseButton ~= "RightButton" or InCombatLockdown() or IsModifiedClick() then return end
        local bag = button.GetBagID and button:GetBagID()
        local slot = button:GetID()
        if not public(bag) or not public(slot) or type(bag) ~= "number" or type(slot) ~= "number" then return end
        prepareItem(C_Container.GetContainerItemID(bag, slot), C_Container.GetContainerItemLink(bag, slot))
    end)
end
if UseAction then
    hooksecurefunc("UseAction", function(slot)
        if InCombatLockdown() or not public(slot) then return end
        local kind, id = GetActionInfo(slot)
        if not public(kind) or not public(id) then return end
        if kind == "item" then prepareItem(id)
        else preparedItem,weaponItem=nil,nil; if wake then wake() end end
    end)
end
picker:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" and not InCombatLockdown() then preparedItem,weaponItem=nil,nil; picker:Hide() end
end)
for i, slot in ipairs({16, 17}) do
    local button = CreateFrame("Button", "ForeverQOLWeaponPickerSlot" .. slot, picker, "SecureActionButtonTemplate")
    button:SetSize(36, 36)
    button:SetPoint("TOPLEFT", 24 + (i - 1) * 90, -28)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("*target-slot1", slot)
    -- Shift is reserved for moving; do not apply the item on Shift-click release.
    button:SetAttribute("shift-target-slot1", "")
    button:SetAttribute("shift-type1", "")
    button:SetAttribute("shift-item1", "")
    button:HookScript("PostClick", function()
        if not IsShiftKeyDown() and GetUnitSpeed("player") == 0 then preparedItem = nil end
    end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", startMoving)
    button:SetScript("OnDragStop", stopMoving)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local label = button:CreateFontString(nil, "OVERLAY", "ForeverQOLUIFontSmall")
    label:SetPoint("TOP", button, "BOTTOM", 0, -4)
    label:SetText(i == 1 and "Main hand" or "Off hand")
    buttons[i] = {button = button, icon = icon, slot = slot}
    -- Avoid opening an item tooltip while the item-target cursor is active.
end
picker:Hide()
local watcher = CreateFrame("Frame")
local elapsed = 0
local function refresh()
    -- Showing/hiding secure buttons is deferred while combat lockdown is active.
    if InCombatLockdown() then return end
    if moving then return end
    local itemCursor=SpellIsTargeting() and (SpellCanTargetItem() or (SpellCanTargetItemID and SpellCanTargetItemID()))
    -- A generic item cursor also fills crates or accepts other materials. Only
    -- show weapon targets after an explicitly recognised weapon stone/oil use.
    local targeting=itemCursor and weaponItem and GetTime()<=weaponUntil
    if not itemCursor and not preparedItem then weaponItem=nil end
    if preparedItem and (GetTime() > preparedUntil or C_Item.GetItemCount(preparedItem) == 0) then preparedItem=nil end
    if targeting then preparedItem=nil end
    for _, entry in ipairs(buttons) do
        entry.button:SetAttribute("type1", preparedItem and "item" or nil)
        entry.button:SetAttribute("item1", preparedItem)
    end
    if not targeting and not preparedItem then
        picker:Hide()
        watcher:SetScript("OnUpdate",nil)
        return
    end
    local count = 0
    for _, entry in ipairs(buttons) do
        local link = GetInventoryItemLink("player", entry.slot)
        local classID
        if link and itemInfoInstant then classID = select(6, itemInfoInstant(link)) end
        if classID == 2 then
            entry.icon:SetTexture(GetInventoryItemTexture("player", entry.slot))
            count = count + 1
            entry.button:ClearAllPoints()
            entry.button:SetPoint("TOPLEFT", count == 1 and 24 or 114, -28)
            entry.button:Show()
        else
            entry.button:Hide()
        end
    end
    picker:SetWidth(count == 2 and 174 or 120)
    if count == 1 then
        for _, entry in ipairs(buttons) do
            if entry.button:IsShown() then
                entry.button:ClearAllPoints()
                entry.button:SetPoint("TOP", picker, "TOP", 0, -28)
            end
        end
    end
    picker:SetShown(count > 0)
end
local function tick(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.1 then return end
    elapsed = 0
    refresh()
end
wake=function() watcher:SetScript("OnUpdate",tick) end
watcher:RegisterEvent("CURSOR_CHANGED")
watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:RegisterEvent("ADDON_LOADED")
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" then
        if addon ~= "ForeverQOL" then return end
        local position = ForeverQOLDB and ForeverQOLDB.weaponPickerPosition
        if position then
            picker:ClearAllPoints()
            picker:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
        end
    else
        if event=="PLAYER_REGEN_DISABLED" then watcher:SetScript("OnUpdate",nil); return end
        wake()
        stopMoving()
        refresh()
    end
end)

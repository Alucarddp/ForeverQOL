-- Trainer services are spells; resolve the crafted item before comparing equipment.
local itemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
local result = CreateFrame("GameTooltip", "ForeverQOLTrainerResult", UIParent, "GameTooltipTemplate")
local equipped = CreateFrame("GameTooltip", "ForeverQOLTrainerEquipped", UIParent, "GameTooltipTemplate")
local second = CreateFrame("GameTooltip", "ForeverQOLTrainerEquippedSecond", UIParent, "GameTooltipTemplate")
for _, tooltip in ipairs({result, equipped, second}) do tooltip:SetClampedToScreen(true) end
local slots = {
    INVTYPE_HEAD = {1}, INVTYPE_NECK = {2}, INVTYPE_SHOULDER = {3},
    INVTYPE_BODY = {4}, INVTYPE_CHEST = {5}, INVTYPE_ROBE = {5},
    INVTYPE_WAIST = {6}, INVTYPE_LEGS = {7}, INVTYPE_FEET = {8},
    INVTYPE_WRIST = {9}, INVTYPE_HAND = {10}, INVTYPE_FINGER = {11, 12},
    INVTYPE_TRINKET = {13, 14}, INVTYPE_CLOAK = {15},
    INVTYPE_WEAPON = {16, 17}, INVTYPE_2HWEAPON = {16, 17},
    INVTYPE_WEAPONMAINHAND = {16}, INVTYPE_WEAPONOFFHAND = {17},
    INVTYPE_SHIELD = {17}, INVTYPE_HOLDABLE = {17},
    INVTYPE_RANGED = {18}, INVTYPE_RANGEDRIGHT = {18}, INVTYPE_THROWN = {18},
}
local service, owner, displayedLink
local function hide()
    result:Hide(); equipped:Hide(); second:Hide()
    displayedLink = nil
end
local function clear()
    service, owner = nil, nil
    hide()
end
local function showEquipped(tooltip, slot, anchor)
    if not GetInventoryItemLink("player", slot) then return false end
    tooltip:SetOwner(owner, "ANCHOR_NONE")
    tooltip:ClearAllPoints()
    tooltip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0)
    tooltip:SetInventoryItem("player", slot)
    tooltip:AddLine("Currently equipped", 0.4, 0.85, 1)
    tooltip:Show()
    return true
end
local function update()
    if ForeverQOLDB and ForeverQOLDB.trainerCompare==false then clear(); return end
    if not service or not owner or not ClassTrainerFrame or not ClassTrainerFrame:IsShown()
        or not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= owner or not owner:IsMouseOver() then
        clear(); return
    end
    if not IsShiftKeyDown() then hide(); return end
    local link = GetTrainerServiceItemLink and GetTrainerServiceItemLink(service)
    if not link or not string.find(link, "item:", 1, true) then hide(); return end
    if displayedLink == link then return end
    if not itemInfoInstant then hide(); return end
    local _, _, _, location = itemInfoInstant(link)
    local itemSlots = slots[location]
    if not itemSlots then hide(); return end
    result:SetOwner(owner, "ANCHOR_NONE")
    result:ClearAllPoints()
    result:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 8, 0)
    result:SetHyperlink(link)
    result:AddLine("Crafted item - Shift comparison", 0.4, 0.85, 1)
    result:Show()
    local anchor = result
    if showEquipped(equipped, itemSlots[1], anchor) then anchor = equipped end
    if itemSlots[2] then showEquipped(second, itemSlots[2], anchor) end
    displayedLink = link
end
if GameTooltip.SetTrainerService then
    hooksecurefunc(GameTooltip, "SetTrainerService", function(tooltip, index)
        clear()
        service, owner = index, tooltip:GetOwner()
        update()
    end)
    GameTooltip:HookScript("OnHide", clear)
    local watcher = CreateFrame("Frame")
    local elapsed = 0
    watcher:SetScript("OnUpdate", function(_, delta)
        if not service then return end
        elapsed = elapsed + delta
        if elapsed < 0.1 then return end
        elapsed = 0
        update()
    end)
    watcher:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    watcher:RegisterEvent("TRAINER_CLOSED")
    watcher:SetScript("OnEvent", function(_, event)
        if event == "TRAINER_CLOSED" then clear() else hide() end
    end)
end

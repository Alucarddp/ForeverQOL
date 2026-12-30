-- Use the same native operation as the vendor's Sell All Junk Items button.
local frame = CreateFrame("Frame")
local visit = 0
local function enabled() return ForeverQOLDB and ForeverQOLDB.autoSellJunk ~= false end
frame:RegisterEvent("MERCHANT_SHOW")
frame:RegisterEvent("MERCHANT_CLOSED")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:SetScript("OnEvent", function(_, event)
    visit = visit + 1
    if event ~= "MERCHANT_SHOW" or not enabled() or IsShiftKeyDown() then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if not C_MerchantFrame or not C_MerchantFrame.SellAllJunkItems or not C_MerchantFrame.GetNumJunkItems then return end
    local currentVisit = visit
    local attempts = 0
    local function sell()
        if visit ~= currentVisit or not enabled() or IsShiftKeyDown() then return end
        if InCombatLockdown and InCombatLockdown() then return end
        if C_MerchantFrame.IsSellAllJunkEnabled and not C_MerchantFrame.IsSellAllJunkEnabled() then return end
        if C_MerchantFrame.GetNumJunkItems() <= 0 then return end
        C_MerchantFrame.SellAllJunkItems()
        attempts = attempts + 1
        if attempts < 3 then C_Timer.After(attempts, sell) end
    end
    C_Timer.After(.3, sell)
end)
ForeverQOLToggleAutoSell = function()
    if not ForeverQOLDB then return end
    ForeverQOLDB.autoSellJunk = not enabled()
    visit = visit + 1
    DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: automatic junk selling " .. (enabled() and "on" or "off") .. ". Hold Shift when opening a vendor to bypass.")
end

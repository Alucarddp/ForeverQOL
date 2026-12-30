-- Use the same native operation as the vendor's Sell All Junk Items button.
local frame = CreateFrame("Frame")
local visit = 0
local function enabled() return ForeverQOLDB and ForeverQOLDB.autoSellJunk ~= false end
-- Polestar, Mastercraft and OneForAll keep greys their guides, sets or trackers need.
-- The native sale cannot know those, so leave selling to them while theirs is on.
local function loaded(name)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(name)
end
-- Polestar and Mastercraft sell by default: a choice that cannot be read counts as on.
-- OneForAll is off until the player turns it on, and its API returns nil for that.
local sellers = {
    {name = "Polestar", on = function()
        local qol = type(Polestar) == "table" and Polestar.QoL
        if type(qol) ~= "table" or type(qol.On) ~= "function" then return true end
        local ok, value = pcall(qol.On, "sellJunk")
        return not ok or value == true
    end},
    {name = "Mastercraft", on = function()
        local settings = type(MastercraftDB) == "table" and MastercraftDB.settings
        return type(settings) ~= "table" or settings.autoJunk ~= false
    end},
    {name = "OneForAll", on = function()
        local api = OneForAll_API
        if type(api) == "table" and type(api.GetOption) == "function" then
            local ok, value = pcall(api.GetOption, "sellJunk")
            if ok then return value == true end
        end
        local settings = type(OneForAllDB) == "table" and OneForAllDB.qol
        return type(settings) == "table" and settings.sellJunk == true
    end},
}
-- The other addons that sell greys right now, as a sentence part and a count.
-- Returns nil when there are none.
function ForeverQOLOtherJunkSellers()
    local names = {}
    for _, seller in ipairs(sellers) do
        if loaded(seller.name) and seller.on() then names[#names + 1] = seller.name end
    end
    local count = #names
    if count == 0 then return end
    local last = table.remove(names)
    return count > 1 and table.concat(names, ", ") .. " and " .. last or last, count
end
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
        if ForeverQOLOtherJunkSellers() then return end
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
    local names, count = ForeverQOLOtherJunkSellers()
    if enabled() and names then
        DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: " .. names .. " already " .. (count > 1 and "sell" or "sells") .. " greys, so Forever QOL does not.")
    end
end

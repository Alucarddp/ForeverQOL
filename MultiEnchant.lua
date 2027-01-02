-- Each click uses the currently selected enchant and Blizzard's selected target.
local function isReplacement(popup, index)
    if popup.which == "REPLACE_ENCHANT" then return true end
    local dialog = StaticPopupDialogs and StaticPopupDialogs[popup.which]
    if dialog and REPLACE_ENCHANT and dialog.text == REPLACE_ENCHANT then return true end

    -- Forever can display the same confirmation under a different dialog key.
    local label = popup.Text or popup.text or _G["StaticPopup"..index.."Text"]
    local message = label and label.GetText and label:GetText()
    if type(message) ~= "string" or (issecretvalue and issecretvalue(message)) then return false end
    message = message:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
    return message:match('^Do you want to replace ".-" with ".-"%s*%?$') ~= nil
end
local function replacementPrompt()
    for i = 1, STATICPOPUP_NUMDIALOGS or 4 do
        local popup = _G["StaticPopup"..i]
        if popup and popup:IsShown() and isReplacement(popup, i) then
            return _G["StaticPopup"..i.."Button1"] or (popup.GetButton1 and popup:GetButton1()) or popup.button1
        end
    end
end

local function attach()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local create = page and page.CreateButton
    if not create or page.ForeverQOLMultiEnchant then return end

    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    if ForeverQOLStyleButton then ForeverQOLStyleButton(button) end
    page.ForeverQOLMultiEnchant = button
    button:SetSize(108, 22)
    button:SetPoint("RIGHT", create, "LEFT", -5, 0)
    button:SetText("Multi-Enchant")

    local function selected()
        return create:IsVisible() and create:GetText() == (ENCHANT or "Enchant")
    end
    local function refresh()
        button:SetShown(selected() and (not ForeverQOLDB or ForeverQOLDB.multiEnchant~=false))
        button:SetEnabled(create:IsEnabled() and not InCombatLockdown())
    end
    local deadline
    local watcher = CreateFrame("Frame", nil, page)
    watcher:Hide()
    local function stop()
        deadline = nil
        watcher:Hide()
    end
    local function checkPrompt()
        if not deadline or GetTime() >= deadline or InCombatLockdown() then
            stop()
            return
        end
        local accept = replacementPrompt()
        if accept and accept:IsVisible() and accept:IsEnabled() then
            stop()
            accept:Click()
        end
    end
    watcher:SetScript("OnUpdate", checkPrompt)
    page:HookScript("OnHide", stop)
    create:HookScript("PreClick", stop)
    button:SetScript("OnClick", function()
        stop()
        if not selected() or not create:IsEnabled() or InCombatLockdown() or replacementPrompt() then return end
        create:Click()
        deadline = GetTime() + 3
        watcher:Show()
        checkPrompt()
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Multi-Enchant")
        GameTooltip:AddLine("Click once per enchant. Confirms replacing the existing enchant on the selected item.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    page:HookScript("OnShow", refresh)
    hooksecurefunc(create, "SetText", refresh)
    create:HookScript("OnShow", refresh)
    create:HookScript("OnHide", refresh)
    create:HookScript("OnEnable", refresh)
    create:HookScript("OnDisable", refresh)
    button:RegisterEvent("PLAYER_REGEN_ENABLED")
    button:RegisterEvent("PLAYER_REGEN_DISABLED")
    button:SetScript("OnEvent", refresh)
    refresh()
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self)
    attach()
    if ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.ForeverQOLMultiEnchant then
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

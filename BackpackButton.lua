-- Hide bag-bar artwork/buttons only. Never replace bag item-use handlers,
-- reparent inventory buttons or alter the combined/reagent/keyring contents.
local watcher=CreateFrame("Frame")
local originals={}
local function combat() return InCombatLockdown and InCombatLockdown() end
local function remember(frame)
    if not frame then return end
    if not originals[frame] then
        originals[frame]={alpha=frame:GetAlpha(),mouse=frame.IsMouseEnabled and frame:IsMouseEnabled()}
    end
    return originals[frame]
end
local function restore()
    for frame,old in pairs(originals) do
        frame:SetAlpha(old.alpha)
        if old.mouse~=nil then frame:EnableMouse(old.mouse) end
        if old.ignore~=nil then frame:SetIgnoreParentAlpha(old.ignore) end
    end
    originals={}
end
local expanded=false
local arrow
local function updateArrow(pack)
    if not arrow then
        arrow=CreateFrame("Button",nil,UIParent)
        arrow:SetSize(22,16)
        arrow:SetFrameStrata("MEDIUM")
        arrow:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
        arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight","ADD")
        arrow:SetPoint("BOTTOM",pack,"TOP",0,0)
        arrow:SetScript("OnClick",function()
            if combat() then return end
            expanded=not expanded
            ForeverQOLApplyBackpackButton()
        end)
        arrow:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_LEFT")
            GameTooltip:SetText(combat() and "Leave combat to change bag slots" or
                (expanded and "Hide equipped bag slots" or "Show equipped bag slots"))
            GameTooltip:Show()
        end)
        arrow:SetScript("OnLeave",function() GameTooltip:Hide() end)
        pack:HookScript("OnHide",function() arrow:Hide() end)
        pack:HookScript("OnShow",function()
            arrow:SetShown(ForeverQOLDB and ForeverQOLDB.backpackOnly~=false)
        end)
    end
    arrow:GetNormalTexture():SetRotation(expanded and math.pi or 0)
    arrow:SetShown(pack:IsVisible())
end
function ForeverQOLApplyBackpackButton()
    if combat() or not ForeverQOLDB then return end
    if ForeverQOLDB.backpackOnly==false then
        expanded=false
        if arrow then arrow:Hide() end
        restore()
        return
    end
    local pack=MainMenuBarBackpackButton
    if not pack then return end
    updateArrow(pack)
    if expanded then restore(); return end
    if BagsBar and pack.SetIgnoreParentAlpha then
        remember(BagsBar); local old=remember(pack)
        if old.ignore==nil then old.ignore=pack.GetIgnoreParentAlpha and pack:GetIgnoreParentAlpha() or false end
        pack:SetIgnoreParentAlpha(true); BagsBar:SetAlpha(0)
    end
    for _,name in ipairs({"CharacterBag0Slot","CharacterBag1Slot","CharacterBag2Slot","CharacterBag3Slot",
        "CharacterReagentBag0Slot","KeyRingButton","BagBarExpandToggle"}) do
        local frame=_G[name]
        if frame then remember(frame); frame:SetAlpha(0); frame:EnableMouse(false) end
    end
end
function ForeverQOLSetBackpackOnly(value)
    if combat() or not ForeverQOLDB then return end
    ForeverQOLDB.backpackOnly=not not value; ForeverQOLApplyBackpackButton()
end
watcher:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" and addon~="ForeverQOL" and addon~="Blizzard_MainMenuBarBagButtons" then return end
    ForeverQOLApplyBackpackButton()
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do watcher:RegisterEvent(event) end

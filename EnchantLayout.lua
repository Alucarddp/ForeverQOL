-- GearScore (Forever) 1.5 creates anonymous enchant labels on equipment buttons.
-- Only adjust its above-slot labels. Leave item links, spell text and scores alone.
local driver=CreateFrame("Frame")
local pending,hooked
local function layoutSlot(slot,id)
    if not slot.GetRegions or (slot.IsForbidden and slot:IsForbidden()) then return end
    for _,label in ipairs({slot:GetRegions()}) do
        if label.IsObjectType and label:IsObjectType("FontString") and type(label.gsfMinWidth)=="number" then
            local anchor,parent,relative=label:GetPoint(1)
            if anchor=="BOTTOM" and parent==slot and relative=="TOP" then
                label:ClearAllPoints()
                if id==18 then
                    -- Ranged enchants have their own space beside the last icon.
                    label:SetPoint("TOPLEFT",slot,"TOPRIGHT",10,0)
                    label:SetPoint("TOPRIGHT",slot,"TOPRIGHT",98,0)
                    label:SetJustifyH("LEFT")
                else
                    -- Paired edges keep the columns separate across GearScore width updates.
                    local side=id==16 and "TOPRIGHT" or "TOPLEFT"
                    local left=id==16 and -75 or 3
                    label:SetPoint("BOTTOMLEFT",slot,side,left,7)
                    label:SetPoint("BOTTOMRIGHT",slot,side,left+72,7)
                    label:SetJustifyH("CENTER")
                end
                label:SetSpacing(2)
                label:SetShadowOffset(1,-1)
            end
        end
    end
end
local function visit(parent,depth)
    if depth>10 or (parent.IsForbidden and parent:IsForbidden()) then return end
    for _,child in ipairs({parent:GetChildren()}) do
        if not child.IsForbidden or not child:IsForbidden() then
            local id=child:GetID()
            if (id==16 or id==17 or id==18) and
                (child:IsObjectType("Button") or child:IsObjectType("ItemButton")) then
                layoutSlot(child,id)
            end
            if child:GetNumChildren()>0 then visit(child,depth+1) end
        end
    end
end
local function apply()
    pending=false
    if InCombatLockdown() or not CharacterFrame or not CharacterFrame:IsShown() then return end
    if CharacterMainHandSlot and CharacterSecondaryHandSlot and CharacterRangedSlot then
        layoutSlot(CharacterMainHandSlot,16)
        layoutSlot(CharacterSecondaryHandSlot,17)
        layoutSlot(CharacterRangedSlot,18)
    else
        visit(CharacterFrame,0)
    end
end
local function schedule()
    if pending or InCombatLockdown() or not CharacterFrame:IsShown() then return end
    pending=true
    C_Timer.After(.25,apply)
end
local function attach()
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if hooked or not CharacterFrame or not loaded or not loaded("Gearscore_Forever") then return end
    hooked=true
    CharacterFrame:HookScript("OnShow",schedule)
    driver:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    schedule()
end
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent",function(_,event)
    if not hooked then attach()
    elseif event~="ADDON_LOADED" then schedule() end
end)

-- Follow the backpack's actual open/close lifecycle without changing keybindings.
local watcher = CreateFrame("Frame")
local hooked, busy = {}, false
local function reagentID()
    return Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag or 5
end
local function public(value) return not issecretvalue or not issecretvalue(value) end
local function combinedMode()
    local getter=C_CVar and C_CVar.GetCVar or GetCVar
    if not getter then return false end
    local ok,value=pcall(getter,"combinedBags")
    return ok and public(value) and (value=="1" or value==true)
end
local function bagID(frame)
    if not frame then return end
    local id = frame.GetBagID and frame:GetBagID() or frame:GetID()
    if public(id) then return id end
end
local function openReagent()
    if combinedMode() or busy or not OpenBag or not IsBagOpen then return end
    local id = reagentID()
    local slots = C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(id)
    if not public(slots) or type(slots) ~= "number" or slots <= 0 or IsBagOpen(id) then return end
    busy = true
    local ok, err = pcall(OpenBag, id)
    busy = false
    if not ok then geterrorhandler()(err) end
end
local function closeReagentNow(frame)
    if combinedMode() or busy or not CloseBag then return end
    if frame ~= ContainerFrameCombinedBags and bagID(frame) ~= 0 then return end
    -- Only close a separate reagent window; a combined window already closes itself.
    local lookup = ContainerFrameUtil_GetShownFrameForID
    local reagent = lookup and lookup(reagentID())
    if not reagent or reagent == frame or reagent == ContainerFrameCombinedBags then return end
    busy = true
    local ok, err = pcall(CloseBag, reagentID())
    busy = false
    if not ok then geterrorhandler()(err) end
end
local closeQueued=false
local function closeReagent(frame)
    if combinedMode() then return end
    if frame==ContainerFrameCombinedBags and C_Timer and C_Timer.After then
        -- ToggleAllBags counts each open bag as it closes it. Closing the reagent
        -- from inside CloseBackpack would change that count and reopen all bags.
        if closeQueued then return end
        closeQueued=true
        C_Timer.After(0,function()
            closeQueued=false
            local open=IsBagOpen and IsBagOpen(0)
            if not public(open) or open then return end
            closeReagentNow(frame)
        end)
        return
    end
    closeReagentNow(frame)
end
local function install()
    -- Combined mode already uses Blizzard's native Open All Bags binding and
    -- its own X closes all bags. Never run bag-opening/closing code from here:
    -- it can taint the native bag state later consumed by protected item use.
    if not ForeverQOLDB or combinedMode() then return end
    if type(ContainerFrame_GenerateFrame) == "function" and not hooked.open then
        hooksecurefunc("ContainerFrame_GenerateFrame", function(frame, size, id)
            if id == 0 then openReagent() end
        end)
        hooked.open = true
    end
    if type(ContainerFrame_OnHide) == "function" and not hooked.close then
        hooksecurefunc("ContainerFrame_OnHide", closeReagent)
        hooked.close = true
    end
end
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "ForeverQOL" and addon ~= "Blizzard_UIPanels_Game" then return end
    if event=="CVAR_UPDATE" and type(addon)=="string" and addon:lower()~="combinedbags" then return end
    install()
end)
watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")

watcher:RegisterEvent("CVAR_UPDATE")

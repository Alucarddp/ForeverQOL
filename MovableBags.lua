-- Move Blizzard bag windows by their title bars; never modify item-button handlers.
local _, ns = ...
local watcher = CreateFrame("Frame")
local db, positions
local entries, hooked = {}, {}
local scope
local function combat() return InCombatLockdown and InCombatLockdown() end
local function number(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end
local function say(message) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForever QOL:|r " .. message) end
local function key(frame)
    if frame == ContainerFrameCombinedBags then return "combined" end
    local id = frame.GetBagID and frame:GetBagID() or frame:GetID()
    -- The reagent window supplies native buttons inside the combined grid.
    -- Its parked position belongs to that layout, not to the separate bag mover.
    local reagentID=Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag or 5
    if id==reagentID and ForeverQOLReagentSlotsMerged and ForeverQOLReagentSlotsMerged() then return end
    if number(id) and id >= 0 and id <= (NUM_TOTAL_BAG_FRAMES or 5) then
        return "bag" .. id
    end
end
local function allowed() return db and db.movableBags ~= false and not combat() end
local function save(entry)
    local frame = entry.frame
    local bag = key(frame)
    if not bag or not positions then return end
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    local scale, rootScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (number(left) and number(bottom) and number(scale) and number(rootScale)
        and number(width) and number(height)) then return end
    if scale <= 0 or rootScale <= 0 or width <= 0 or height <= 0 then return end
    positions[bag] = {x = left * scale / rootScale / width, y = bottom * scale / rootScale / height}
end
local function refreshDragLayers(frame)
    if frame == ContainerFrameCombinedBags and frame:IsShown() and ns.Reagents then
        ns.Reagents:RefreshLayers()
    end
end
local function stop(entry)
    if not entry.moving or combat() then return end
    entry.frame:StopMovingOrSizing()
    entry.moving = false
    save(entry)
    refreshDragLayers(entry.frame)
end
local function restore(entry)
    if not allowed() or entry.moving then return end
    local bag = key(entry.frame)
    local position = bag and positions and positions[bag]
    if not position or not number(position.x) or not number(position.y) then return end
    local frame = entry.frame
    local scale, rootScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (number(scale) and number(rootScale) and number(width) and number(height)) then return end
    if scale <= 0 or rootScale <= 0 then return end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
        position.x * width * rootScale / scale, position.y * height * rootScale / scale)
end
local function attach(frame)
    if not frame or entries[frame] or combat() then return end
    local entry = {frame = frame}
    entries[frame] = entry
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    local handle = CreateFrame("Frame", nil, frame)
    entry.handle = handle
    handle:SetPoint("TOPLEFT", frame, "TOPLEFT", 52, -2)
    handle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -38, -2)
    handle:SetHeight(22)
    handle:SetFrameLevel(frame:GetFrameLevel() + 10)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if not allowed() or not key(frame) then return end
        frame:StartMoving()
        entry.moving = true
        refreshDragLayers(frame)
    end)
    handle:SetScript("OnDragStop", function() stop(entry) end)
    handle:SetScript("OnMouseUp", function() stop(entry) end)
    handle:SetScript("OnHide", function() stop(entry) end)
    handle:SetScript("OnEnter", function()
        if not allowed() then return end
        GameTooltip:SetOwner(handle, "ANCHOR_TOP")
        GameTooltip:SetText("Drag to move this bag")
        GameTooltip:AddLine("/fqol bags reset restores the default layout.", 1, 1, 1)
        GameTooltip:Show()
    end)
    handle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:HookScript("OnShow", function() restore(entry) end)
end
local function refresh()
    if not db or combat() then return end
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do attach(_G["ContainerFrame" .. i]) end
    attach(ContainerFrameCombinedBags)
    for _, entry in pairs(entries) do
        entry.handle:SetShown(db.movableBags ~= false and key(entry.frame) ~= nil)
        if entry.frame:IsShown() then restore(entry) end
    end
end
local function installHooks()
    for _, name in ipairs({"UpdateContainerFrameAnchors", "ContainerFrame_GenerateFrame"}) do
        if type(_G[name]) == "function" and not hooked[name] then
            hooksecurefunc(name, refresh)
            hooked[name] = true
        end
    end
end
ForeverQOLBagCommand = function(command)
    if not db then return end
    if combat() then say("Move or reset bags after combat."); return end
    if command == "reset" then
        for _, entry in pairs(entries) do stop(entry) end
        db.bagPositions[scope] = {}
        positions = db.bagPositions[scope]
        if UpdateContainerFrameAnchors then UpdateContainerFrameAnchors() end
        say("Bag positions reset.")
    elseif command == "toggle" or command == "on" or command == "off" then
        for _, entry in pairs(entries) do stop(entry) end
        if command == "toggle" then db.movableBags = db.movableBags == false
        else db.movableBags = command == "on" end
        if UpdateContainerFrameAnchors then UpdateContainerFrameAnchors() end
        refresh()
        say("Movable bags: " .. (db.movableBags ~= false and "on" or "off"))
    else
        say("Drag a bag title to move it (out of combat). /fqol bags reset | on | off")
    end
end
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon == "ForeverQOL" then
        db = ForeverQOLDB
        if not db then return end
        db.bagPositions = db.bagPositions or {}
    end
    if not db then return end
    if not scope then
        local name = UnitName("player")
        if not name then return end
        scope = (GetRealmName() or "Unknown") .. ":" .. name
        db.bagPositions[scope] = db.bagPositions[scope] or {}
        positions = db.bagPositions[scope]
    end
    if event == "PLAYER_REGEN_ENABLED" then
        for _, entry in pairs(entries) do stop(entry) end
    end
    installHooks()
    refresh()
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED"}) do
    watcher:RegisterEvent(event)
end

-- Shift-drag only the visible session window. Never move the Edit Mode owner.
local watcher = CreateFrame("Frame")
local entries, positions = {}, nil
local hookedOwner
local function combat() return InCombatLockdown and InCombatLockdown() end
-- Off: the meter is left alone completely, Edit Mode or another addon places it.
local function off() return ForeverQOLDB ~= nil and ForeverQOLDB.moveDamageMeter == false end
local function number(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end
local function editing()
    return EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive
        and EditModeManagerFrame:IsEditModeActive()
end
local function save(entry)
    if not positions then return end
    local frame = entry.target
    local x, y = frame:GetLeft(), frame:GetBottom()
    local scale, rootScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (number(x) and number(y) and number(scale) and number(rootScale)
        and number(width) and number(height)) then return end
    if scale <= 0 or rootScale <= 0 or width <= 0 or height <= 0 then return end
    local position = {x = x * scale / rootScale / width, y = y * scale / rootScale / height}
    local windowWidth, windowHeight = frame:GetWidth(), frame:GetHeight()
    if number(windowWidth) and number(windowHeight) and windowWidth > 0 and windowHeight > 0 then
        position.width, position.height = windowWidth, windowHeight
    end
    positions[entry.index] = position
end
local function stop(entry)
    if not entry.moving or combat() then return end
    entry.target:StopMovingOrSizing()
    entry.moving = false
    save(entry)
    entry.handle:EnableMouse(IsShiftKeyDown() and not editing())
    if entry.resize then entry.resize:SetShown(IsShiftKeyDown() and not editing()) end
end
local function restore(entry)
    if off() or combat() or editing() or entry.moving or not positions then return end
    local position = positions[entry.index]
    if not position or not number(position.x) or not number(position.y) then return end
    local frame = entry.target
    local scale, rootScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not (number(scale) and number(rootScale) and number(width) and number(height)) then return end
    if scale <= 0 or rootScale <= 0 then return end
    -- The primary window initially has two owner anchors. Preserve its resolved size
    -- before detaching it, so its scroll box remains correctly sized.
    local windowWidth, windowHeight = frame:GetWidth(), frame:GetHeight()
    if number(position.width) then windowWidth = math.max(200, math.min(1000, position.width)) end
    if number(position.height) then windowHeight = math.max(120, math.min(800, position.height)) end
    if not (number(windowWidth) and number(windowHeight)) then return end
    if windowWidth <= 0 or windowHeight <= 0 then return end
    frame:ClearAllPoints()
    frame:SetSize(windowWidth, windowHeight)
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
        position.x * width * rootScale / scale, position.y * height * rootScale / scale)
end
local function attach(window, index)
    if not window or entries[window] or combat() or off() then return end
    local target = window
    if not target then return end
    target:SetMovable(true)
    target:SetResizable(true)
    target:SetResizeBounds(200, 120, 1000, 800)
    target:SetClampedToScreen(true)
    local entry = {target = target, index = index}
    entries[window] = entry
    local handle = CreateFrame("Frame", nil, window)
    entry.handle = handle
    -- Leave the menu arrow and right-hand controls available even with Shift held.
    handle:SetPoint("TOPLEFT", window, "TOPLEFT", 25, -2)
    handle:SetPoint("TOPRIGHT", window, "TOPRIGHT", -80, -2)
    handle:SetHeight(24)
    handle:SetFrameLevel(window:GetFrameLevel() + 30)
    handle:RegisterForDrag("LeftButton")
    handle:EnableMouse(false)
    handle:SetScript("OnDragStart", function()
        if combat() or editing() or not IsShiftKeyDown() then return end
        local width, height = target:GetWidth(), target:GetHeight()
        if not (number(width) and number(height)) or width <= 0 or height <= 0 then return end
        target:StartMoving()
        target:SetSize(width, height)
        entry.moving = true
    end)
    handle:SetScript("OnDragStop", function() stop(entry) end)
    handle:SetScript("OnMouseUp", function() stop(entry) end)
    handle:SetScript("OnHide", function() stop(entry) end)
    local resize = CreateFrame("Button", nil, window)
    entry.resize = resize
    resize:SetSize(20, 20)
    resize:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -2, 2)
    resize:SetFrameLevel(window:GetFrameLevel() + 31)
    resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resize:RegisterForDrag("LeftButton")
    resize:Hide()
    resize:SetScript("OnDragStart", function()
        if combat() or editing() or not IsShiftKeyDown() then return end
        if window.IsMinimized and window:IsMinimized() then return end
        local left, top = target:GetLeft(), target:GetTop()
        local width, height = target:GetWidth(), target:GetHeight()
        if not (number(left) and number(top) and number(width) and number(height)) then return end
        if width <= 0 or height <= 0 then return end
        -- Detach the session window's owner anchors before resizing; never resize DamageMeter.
        target:ClearAllPoints()
        target:SetSize(width, height)
        target:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        target:StartSizing("BOTTOMRIGHT")
        entry.moving = true
    end)
    resize:SetScript("OnDragStop", function() stop(entry) end)
    resize:SetScript("OnMouseUp", function() stop(entry) end)
    resize:SetScript("OnHide", function() stop(entry) end)
    window:HookScript("OnShow", function() restore(entry) end)
    restore(entry)
end
local function refresh()
    if not positions then return end
    if not combat() then
        if DamageMeter and DamageMeter.SetupSessionWindow and hookedOwner ~= DamageMeter then
            hooksecurefunc(DamageMeter, "SetupSessionWindow", function()
                for i = 1, 3 do attach(_G["DamageMeterSessionWindow" .. i], i) end
            end)
            hookedOwner = DamageMeter
        end
        for i = 1, 3 do attach(_G["DamageMeterSessionWindow" .. i], i) end
    end
    for _, entry in pairs(entries) do
        local enabled = not off() and not combat() and not editing() and (entry.moving or IsShiftKeyDown())
        entry.handle:EnableMouse(enabled)
        local minimized = entry.target.IsMinimized and entry.target:IsMinimized()
        entry.resize:SetShown(enabled and not minimized)
    end
end
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "ForeverQOL" and addon ~= "Blizzard_DamageMeter" then return end
    if not ForeverQOLDB then return end
    if not positions then
        local name = UnitName("player")
        if not name then return end
        ForeverQOLDB.damageMeterPositions = ForeverQOLDB.damageMeterPositions or {}
        local scope = (GetRealmName() or "Unknown") .. ":" .. name
        ForeverQOLDB.damageMeterPositions[scope] = ForeverQOLDB.damageMeterPositions[scope] or {}
        positions = ForeverQOLDB.damageMeterPositions[scope]
    end
    if event == "PLAYER_REGEN_ENABLED" then
        for _, entry in pairs(entries) do stop(entry) end
    end
    refresh()
    if event == "PLAYER_ENTERING_WORLD" then
        -- Allow Blizzard's initial Edit Mode layout to finish before restoring our positions.
        C_Timer.After(1, function()
            refresh()
            for _, entry in pairs(entries) do restore(entry) end
        end)
    end
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_ENTERING_WORLD", "MODIFIER_STATE_CHANGED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED"}) do watcher:RegisterEvent(event) end

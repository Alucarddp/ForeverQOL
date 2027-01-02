local _,ns=...
local records, seen, total, index = {}, {}, 0, 1
local function details(record)
    if not record.blocked then return record.stack end
    local lines={"First seen: "..record.time.." | Last seen: "..record.lastTime,
        "First observation: "..record.firstContext, "Latest observation: "..record.context,
        "First stack:",record.stack}
    if record.latestStack~=record.stack then
        lines[#lines+1]="Latest stack:"
        lines[#lines+1]=record.latestStack
    end
    return table.concat(lines,"\n")
end
-- Which addon an error most likely comes from. Errors from every addon land here,
-- so say so before someone reports another addon's bug to us.
local addonPath="[Aa][Dd][Dd][Oo][Nn][Ss][/\\]([^/\\\r\n]+)[/\\]"
local own="ForeverQOL"
local function blizzard(name) return name:find("^Blizzard_")~=nil end
local function source(record)
    if record.blocked then return own end
    local first=record.message:match(addonPath)
    if first and not blizzard(first) then return first end
    -- Game code failed: the game names the addon that tainted it.
    local taint=record.message:match("tainted by '([^']+)'")
    if taint then return taint end
    for name in record.stack:gmatch(addonPath) do
        if not blizzard(name) then return name end
        first=first or name
    end
    return first
end
local function sourceLine(record)
    local name=source(record)
    if name==own then return "Source: Forever QOL" end
    local line="Source: "..(name and name.." (not Forever QOL)" or "unknown addon")
    if record.stack:find("[/\\]"..own.."[/\\]") then line=line.." - Forever QOL is also in the stack" end
    return line
end
local function ownCount()
    local n=0
    for _,record in ipairs(records) do if source(record)==own then n=n+1 end end
    return string.format("Distinct errors from Forever QOL: %d of %d",n,#records)
end
-- Public report snapshot excludes locals and caps output for issue submissions.
function ForeverQOLBugErrorSummary()
    local lines={string.format("Session occurrences: %d; distinct errors: %d",total,#records),ownCount()}
    for i=math.max(1,#records-4),#records do
        local r=records[i]
        lines[#lines+1]=string.format("Error %d (x%d):\n%s\n%s\nStack:\n%s",i,r.count,sourceLine(r),
            string.sub(r.message,1,1200),string.sub(details(r),1,1200))
    end
    if #records==0 then lines[#lines+1]="No Lua errors captured this session." end
    return table.concat(lines,"\n\n")
end
local badge = CreateFrame("Button", "ForeverQOLLuaErrorButton", UIParent, "UIPanelButtonTemplate")
ForeverQOLStyleButton(badge)
badge:SetSize(130, 24)
badge:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
badge:Hide()
badge:SetMovable(true)
badge:SetClampedToScreen(true)
badge:RegisterForDrag("LeftButton")
badge:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
badge:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if ForeverQOLDB then
        local point, _, relativePoint, x, y = self:GetPoint()
        ForeverQOLDB.errorButtonPosition = {point = point, relativePoint = relativePoint, x = x, y = y}
    end
end)
-- Off for whoever has another addon for this. The errors are still in the bug report.
function ForeverQOLSetErrorButton(on)
    ForeverQOLDB.errorButton = on and true or false
    badge:SetShown(on and #records > 0)
end
local positionLoader = CreateFrame("Frame")
positionLoader:RegisterEvent("ADDON_LOADED")
positionLoader:SetScript("OnEvent", function(_, _, addon)
    if addon ~= "ForeverQOL" then return end
    local position = ForeverQOLDB and ForeverQOLDB.errorButtonPosition
    if position then
        badge:ClearAllPoints()
        badge:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    end
end)
local viewer = CreateFrame("Frame", "ForeverQOLLuaErrorViewer", UIParent, "BasicFrameTemplateWithInset,BackdropTemplate")
viewer:SetSize(720, 440)
ForeverQOLStyleDialog(viewer,720,440)
viewer:SetPoint("CENTER")
viewer:SetFrameStrata("FULLSCREEN_DIALOG")
viewer:SetFrameLevel(100)
viewer:SetMovable(true)
viewer:SetClampedToScreen(true)
viewer:EnableMouse(true)
viewer:RegisterForDrag("LeftButton")
viewer:SetScript("OnDragStart", viewer.StartMoving)
viewer:SetScript("OnDragStop", viewer.StopMovingOrSizing)
viewer.TitleText:SetText("Forever QOL - Lua errors")
viewer:Hide()
local function showViewer()
    if ForeverQOLOptions then ForeverQOLOptions:Hide() end
    viewer:Raise(); viewer:Show()
end
-- Keep this viewer out of Blizzard's shared Escape-menu frame list.
-- Use its close button (or Escape while editing the error text) instead.
local scroll = CreateFrame("ScrollFrame", nil, viewer, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 14, -36)
scroll:SetPoint("BOTTOMRIGHT", -34, 50)
local body = CreateFrame("EditBox", nil, scroll)
body:SetMultiLine(true)
body:SetAutoFocus(false)
body:SetFontObject(ChatFontNormal)
body:SetWidth(660)
body:SetHeight(350)
body:SetScript("OnTextChanged",function(self)
    self:SetHeight(math.max(350,self:GetNumLines()*16+20)); scroll:UpdateScrollChildRect()
end)
viewer:SetScript("OnHide",function() whole=false; body:ClearFocus() end)
body:SetMaxLetters(0)
body:SetScript("OnEscapePressed", function() viewer:Hide() end)
scroll:SetScrollChild(body)
local previousButton, nextButton
-- The report of all errors is shown in this same window, already selected.
local whole=false
local SELECTED="Everything is selected - now press Ctrl+C to copy it"
local function render()
    whole=false
    if previousButton then previousButton:SetText("Previous") end
    local record = records[index]
    local title = "Lua errors"
    if record then
        local addon = source(record)
        title = record.blocked and "ForeverQOL - Protected action" or ((addon or "Unknown addon") .. " - Lua error")
    end
    viewer.TitleText:SetText(string.format("%s | %d occurrences | %d / %d", title, total, record and index or 0, #records))
    body:SetText(record and string.format("%s\nTime: %s\nCount: %d\n\n%s\n\nStack:\n%s\n\nLocals:\n%s", sourceLine(record), record.time, record.count, record.message, details(record), record.locals) or "No Lua errors recorded this session.")
    body:ClearFocus()
    scroll:SetVerticalScroll(0)
    if previousButton then previousButton:SetEnabled(index > 1) end
    if nextButton then nextButton:SetEnabled(index < #records) end
end
local function control(text, x, action)
    local button = CreateFrame("Button", nil, viewer, "UIPanelButtonTemplate")
    ForeverQOLStyleButton(button)
    button:SetSize(100, 24)
    button:SetPoint("BOTTOMLEFT", x, 14)
    button:SetText(text)
    button:SetScript("OnClick", action)
    return button
end
previousButton = control("Previous", 14, function() if not whole then index = math.max(1, index - 1) end; render() end)
nextButton = control("Next", 120, function() index = math.min(#records, index + 1); render() end)
control("Clear", 226, function() records, seen, total, index = {}, {}, 0, 1; badge:Hide(); render() end)
local function copyAll()
    local version, build, _, interface = GetBuildInfo()
    local loadedVersion="unknown"
    local getter=C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    if getter then
        local ok,value=pcall(getter,"ForeverQOL","Version")
        if ok and (not issecretvalue or not issecretvalue(value)) and type(value)=="string" then loadedVersion=value end
    end
    local report = {"Lua error report, collected by Forever QOL from all addons", "ForeverQOL version: "..loadedVersion, "Generated: " .. date("%Y-%m-%d %H:%M:%S"),
        "Client: " .. version .. " / build " .. build .. " / interface " .. interface,
        string.format("Session occurrences: %d | Stored distinct errors: %d (limit 100)", total, #records), ownCount()}
    for i, record in ipairs(records) do
        report[#report+1] = string.format("\n--- Error %d ---\n%s\nTime: %s\nOccurrences: %d\nMessage:\n%s\nStack:\n%s\nLocals:\n%s", i, sourceLine(record), record.time, record.count, record.message, details(record), record.locals)
    end
    if #records == 0 then report[#report+1] = "No errors recorded this session." end
    local reportText = table.concat(report, "\n")
    if C_StringUtil and C_StringUtil.EscapeDecimalNonPrintables then
        reportText = C_StringUtil.EscapeDecimalNonPrintables(reportText)
    end
    whole=true
    viewer.TitleText:SetText(SELECTED)
    body:SetText(reportText)
    previousButton:SetText("Back"); previousButton:SetEnabled(true)
    nextButton:SetEnabled(false)
    if not viewer:IsShown() then showViewer() end
    scroll:SetVerticalScroll(0)
    -- Focus after the opening click has finished so it does not clear selection.
    C_Timer.After(0, function()
        if whole and viewer:IsShown() then body:SetFocus(); body:HighlightText(0, -1) end
    end)
end
body:SetScript("OnKeyDown", function(_, key)
    if key~="C" or not whole or not IsControlKeyDown() then return end
    C_Timer.After(.1, function()
        if whole then viewer.TitleText:SetText("Copied - paste it into the chat with Ctrl+V") end
    end)
end)
-- A click in the report would drop the selection, and Ctrl+C would copy nothing.
local function selectAgain()
    if not whole then return end
    body:SetFocus(); body:HighlightText(0, -1)
    viewer.TitleText:SetText(SELECTED)
end
body:SetScript("OnMouseUp", selectAgain)
body:SetScript("OnEditFocusLost", function()
    if whole then viewer.TitleText:SetText("Click the text, then press Ctrl+C to copy it") end
end)
local selectButton = control("Select all", 332, copyAll)
selectButton:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Select all errors", 1, .82, .25)
    GameTooltip:AddLine("Then press Ctrl+C. The game does not let an addon copy by itself.", 1, 1, 1, true)
    GameTooltip:Show()
end)
selectButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
control("Report bug", 438, function() if ForeverQOLOpenBugReport then ForeverQOLOpenBugReport() end end)
local function capture(message, stack, locals, context)
    if issecretvalue and (issecretvalue(message) or issecretvalue(stack) or issecretvalue(locals)) then return end
    message = tostring(message)
    stack = stack or debugstack(3, 20, 20)
    local key = context and message or message .. "\n" .. stack
    total = total + 1
    local found = seen[key]
    if found then
        local record=records[found]
        record.count=record.count+1
        if context then
            record.lastTime=date("%H:%M:%S")
            record.context=context
            record.latestStack=stack
        end
    elseif #records < 100 then
        records[#records + 1] = {message = message, stack = stack, locals = locals or "", time = date("%H:%M:%S"), count = 1}
        local record=records[#records]
        if context then
            record.blocked=true
            record.firstContext=context
            record.context=context
            record.lastTime=record.time
            record.latestStack=stack
        end
        seen[key] = #records
    end
    badge:SetText("Lua errors: " .. total)
    badge:SetShown(not ForeverQOLDB or ForeverQOLDB.errorButton~=false)
    -- Not while the report is selected for copying.
    if viewer:IsShown() and not whole then render() end
end
-- AddLuaErrorHandler is Blizzard-only in Forever (asserts issecure()).
-- Observe the existing error display rather than registering/replacing handlers.
local hooked = false
local function hookErrorDisplay()
    if hooked or not ScriptErrorsFrame or not ScriptErrorsFrame.DisplayMessageInternal then return end
    hooksecurefunc(ScriptErrorsFrame, "DisplayMessageInternal", function(_, message, messageType, stack, locals)
        if messageType == 0 then capture(message, stack, locals) end
    end)
    hooked = true
end
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("ADDON_ACTION_BLOCKED")
loader:RegisterEvent("ADDON_ACTION_FORBIDDEN")
loader:RegisterEvent("PLAYER_LOGOUT")
loader:SetScript("OnEvent", function(_, event, addon, functionName)
    if event=="ADDON_LOADED" then hookErrorDisplay(); return end
    if event=="PLAYER_LOGOUT" then
        -- Keep the last session's errors, so a reload does not lose them.
        if not ForeverQOLDB then return end
        local list={}
        for i=1,math.min(40,#records) do
            local r=records[i]
            list[i]={message=string.sub(r.message,1,600),stack=string.sub(r.stack,1,3000),count=r.count,time=r.time}
        end
        ForeverQOLDB.lastErrors=total>0 and {total=total,distinct=#records,saved=date("%Y-%m-%d %H:%M:%S"),list=list} or nil
        return
    end
    if issecretvalue and (issecretvalue(addon) or issecretvalue(functionName)) then return end
    if addon~="ForeverQOL" then return end
    local name=type(functionName)=="string" and functionName or "unknown protected function"
    local isolation="unknown"
    if ForeverQOLMapOverlaysAllowed then isolation=ForeverQOLMapOverlaysAllowed() and "off" or "on" end
    local context="Map overlay isolation: "..isolation.." | Combat: "..(InCombatLockdown() and "yes" or "no")
    if name=="Search" or name=="Search()" then
        context=context.." | Native browse test: "..(ns.nativeBrowseTest and "on" or "off")
    end
    capture(event..": ForeverQOL -> "..name, nil, "Blizzard reported a protected action block; the event names the function but does not include the original taint source.", context)
end)
hookErrorDisplay()
if not hooked and C_AddOns and C_AddOns.LoadAddOn then
    C_AddOns.LoadAddOn("Blizzard_ScriptErrorsFrame")
    hookErrorDisplay()
end
-- Observe the native error display without suppressing another diagnostic tool.
-- Respect the user's scriptErrors preference; never change a global diagnostic CVar.
badge:SetScript("OnClick", function() if not IsShiftKeyDown() then index = math.max(1, #records); render(); showViewer() end end)
ForeverQOLErrors = function(command)
    if command == "exporterrors" then
        copyAll()
    elseif command == "testerrors" then
        capture("FQOL navigation test A - sample entry, not a real fault", "Sample stack A", "")
        capture("FQOL navigation test B - sample entry, not a real fault", "Sample stack B", "")
        index = #records
        render()
        showViewer()
    elseif command == "testerror" then
        C_Timer.After(0, function() error("Forever QOL test error - safe to clear after testing.") end)
    else render(); showViewer() end
end

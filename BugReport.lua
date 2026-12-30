-- On-demand, editable report. No uploads, chat reads, saved-variable dumps or timers.
local window,editor,urlBox,includeErrors
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function safe(v)
    if not public(v) then return "unavailable" end
    if type(v)~="string" and type(v)~="number" then return "unavailable" end
    return tostring(v):gsub("[%z\1-\8\11\12\14-\31]", "?")
end
local function metadata(key)
    local getter=C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    if not getter then return end
    local ok,v=pcall(getter,"ForeverQOL",key)
    if ok and public(v) and type(v)=="string" then return v end
end
function ForeverQOLBugReportURL()
    local url=metadata("X-BugReport-URL")
    if url and url:match("^https://github%.com/[%w_.-]+/[%w_.-]+/issues/new/choose$") then return url end
end
function ForeverQOLBuildBugReport(errors)
    local version,build,_,interface=GetBuildInfo()
    local _,class=UnitClass("player")
    local report={"Forever QOL bug report", "", "What were you doing?", "[Describe steps to reproduce]", "",
        "What happened?", "[Describe the problem]", "", "What did you expect?", "[Describe expected behaviour]", "",
        "Diagnostics", "Addon: "..safe(metadata("Version")),
        "Client: "..safe(version).." / build "..safe(build).." / interface "..safe(interface),
        "Class: "..safe(class), "Locale: "..safe(GetLocale()), "", "Feature switches:"}
    local combat=InCombatLockdown and InCombatLockdown()
    if combat then report[#report+1]="Unavailable during combat; reopen and rebuild out of combat."
    else
        local groups={}
        for name in pairs(ForeverQOLSettingsOptions or {}) do groups[#groups+1]=name end
        table.sort(groups)
        for _,name in ipairs(groups) do
            for _,option in ipairs(ForeverQOLSettingsOptions[name]) do
                local ok,v=pcall(option.get)
                local state="unavailable"
                if ok and public(v) and type(v)=="boolean" then state=v and "on" or "off" end
                report[#report+1]=name.." / "..option.label..": "..state
            end
        end
    end
    report[#report+1]="\nLua errors (may originate from other addons):"
    report[#report+1]=errors and ForeverQOLBugErrorSummary and ForeverQOLBugErrorSummary()
        or "Not included. Tick Include error text, then rebuild if needed."
    report[#report+1]="\nOther addons / screenshots: [Add relevant details here]"
    return table.concat(report,"\n")
end
function ForeverQOLOpenBugReport()
    if not window then
        window=CreateFrame("Frame","ForeverQOLBugReport",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
        window:SetSize(760,570); window:SetPoint("CENTER"); window:SetFrameStrata("FULLSCREEN_DIALOG")
        window:SetFrameLevel(120); ForeverQOLStyleDialog(window,760,570)
        window.TitleText:SetText("Forever QOL - Report a bug")
        local function label(value,x,y,width)
            local t=window:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            t:SetPoint("TOPLEFT",x,y); t:SetWidth(width); t:SetJustifyH("LEFT"); t:SetText(value)
            return t
        end
        label("1. Describe the problem below.  2. Select report, Ctrl+C.  3. Copy the link into your browser and paste.\nNothing is sent automatically. Review error text for private information before sharing.",14,-35,730)
        local scroll=CreateFrame("ScrollFrame",nil,window,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",14,-80); scroll:SetPoint("BOTTOMRIGHT",-34,130)
        editor=CreateFrame("EditBox",nil,scroll); window.ReportText=editor
        editor:SetMultiLine(true); editor:SetAutoFocus(false); editor:SetFontObject(ChatFontNormal)
        editor:SetWidth(700); editor:SetHeight(360); editor:SetMaxLetters(40000)
        scroll:SetScrollChild(editor)
        editor:SetScript("OnTextChanged",function(self)
            self:SetHeight(math.max(360,self:GetNumLines()*16+20)); scroll:UpdateScrollChildRect()
        end)
        includeErrors=CreateFrame("CheckButton",nil,window,"UICheckButtonTemplate")
        includeErrors:SetSize(24,24); includeErrors:SetPoint("BOTTOMLEFT",14,100)
        label("Include error text (last 5 errors; excludes locals). Rebuild replaces your edited report.",43,-450,690)
        local function button(title,x,width,callback)
            local b=CreateFrame("Button",nil,window,"BackdropTemplate"); ForeverQOLStyleButton(b)
            b:SetSize(width,26); b:SetPoint("BOTTOMLEFT",x,70); b:SetText(title); b:SetScript("OnClick",callback)
            return b
        end
        window.SelectReport=button("Select report",14,135,function() editor:SetFocus(); editor:HighlightText(0,-1) end)
        window.Rebuild=button("Rebuild report",159,145,function()
            editor:SetText(ForeverQOLBuildBugReport(includeErrors:GetChecked())); editor:ClearFocus(); scroll:SetVerticalScroll(0)
        end)
        urlBox=CreateFrame("EditBox",nil,window,"InputBoxTemplate"); window.LinkText=urlBox
        urlBox:SetSize(710,25); urlBox:SetPoint("BOTTOMLEFT",20,31); urlBox:SetAutoFocus(false)
        window.SelectLink=button("Select GitHub link",314,160,function() urlBox:SetFocus(); urlBox:HighlightText(0,-1) end)
        button("Close",630,110,function() window:Hide() end)
        local function close() window:Hide() end
        editor:SetScript("OnEscapePressed",close); urlBox:SetScript("OnEscapePressed",close)
        window:SetScript("OnHide",function() editor:ClearFocus(); urlBox:ClearFocus() end)
        label("GitHub sign-in is required to submit an issue. Your edits stay here until reload/logout.",14,-551,730)
        editor:SetText(ForeverQOLBuildBugReport(false))
    end
    local url=ForeverQOLBugReportURL()
    urlBox:SetText(url or "GitHub tracker not configured yet. Copy the report and send it to the addon author.")
    window.SelectLink:SetEnabled(url~=nil)
    if ForeverQOLOptions then ForeverQOLOptions:Hide() end
    if ForeverQOLLuaErrorViewer then ForeverQOLLuaErrorViewer:Hide() end
    window:Show(); window:Raise(); editor:ClearFocus(); urlBox:ClearFocus()
end

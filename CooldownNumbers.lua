-- Read-only action queries; never replace secure action scripts or attributes.
local bars = {
    {"main","Main action bar","ActionButton",12},
    {"bottomLeft","Bottom left","MultiBarBottomLeftButton",12},
    {"bottomRight","Bottom right","MultiBarBottomRightButton",12},
    {"right","Right bar","MultiBarRightButton",12},
    {"left","Left bar","MultiBarLeftButton",12},
    {"bar5","Action bar 5","MultiBar5Button",12},
    {"bar6","Action bar 6","MultiBar6Button",12},
    {"bar7","Action bar 7","MultiBar7Button",12},
    {"pet","Pet bar","PetActionButton",10,"pet"},
    {"stance","Stance bar","StanceButton",10,"stance"},
    {"override","Override bar","OverrideActionBarButton",12},
}
local entries, seen, active = {}, {}, {}
local db, scanPending, dirty = nil, true, true
local watcher=CreateFrame("Frame")
local function public(value)
    return not issecretvalue or not issecretvalue(value)
end
local function number(value)
    return public(value) and type(value)=="number"
end
local function query(func,...)
    if type(func)~="function" then return end
    local ok,a,b,c,d=pcall(func,...)
    if not ok or not public(a) then return end
    if type(a)=="table" then
        return a.startTime,a.duration,a.isEnabled,a.modRate,a.isOnGCD
    end
    return a,b,c,d
end
local function competitor()
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if loaded then
        for _,name in ipairs({"OmniCC","tullaCC","CooldownCount","Cooldowns"}) do
            if loaded(name) then return name end
        end
    end
end
local function release(entry)
    entry.text:Hide()
    active[entry]=nil
    if entry.ownsNative then
        pcall(entry.cooldown.SetHideCountdownNumbers,entry.cooldown,entry.nativeHidden)
        entry.ownsNative=nil
    end
    if entry.nativeFallback then
        local cd=entry.cooldown
        for _,setting in ipairs(entry.nativeSettings or {}) do
            pcall(cd[setting.setter],cd,setting.value)
        end
        if entry.nativeFont then
            local font=cd:GetCountdownFontString()
            font:SetFont(entry.nativeFont[1],entry.nativeFont[2],entry.nativeFont[3])
            font:SetTextColor(unpack(entry.nativeColour))
        end
        entry.nativeFallback=nil
    end
end
local function nativeFallback(entry)
    local cd=entry.cooldown
    -- The engine draws secret cooldowns itself. No secret comparisons/conversions.
    if not cd.GetCountdownFontString or not cd.SetMinimumCountdownDuration
        or not cd.GetMinimumCountdownDuration or not cd.SetHideCountdownNumbers
        or not cd.GetHideCountdownNumbers then return false end
    entry.text:Hide(); active[entry]=nil
    if not entry.nativeFallback then
        release(entry)
        local font=cd:GetCountdownFontString()
        if not font then return false end
        entry.nativeFont={font:GetFont()}
        entry.nativeColour={font:GetTextColor()}
        entry.nativeHidden=cd:GetHideCountdownNumbers()
        entry.nativeSettings={}
        for _,names in ipairs({{"GetMinimumCountdownDuration","SetMinimumCountdownDuration"},
            {"GetCountdownMillisecondsThreshold","SetCountdownMillisecondsThreshold"},
            {"GetCountdownAbbrevThreshold","SetCountdownAbbrevThreshold"}}) do
            if cd[names[1]] and cd[names[2]] then
                local ok,value=pcall(cd[names[1]],cd)
                if ok and number(value) then
                    entry.nativeSettings[#entry.nativeSettings+1]={setter=names[2],value=value}
                end
            end
        end
        entry.nativeFallback=true
        entry.ownsNative=true
    end
    local ok=pcall(cd.SetMinimumCountdownDuration,cd,1500)
    if not ok then release(entry); return false end
    if cd.SetCountdownMillisecondsThreshold then pcall(cd.SetCountdownMillisecondsThreshold,cd,db.decimals and 10 or 0) end
    if cd.SetCountdownAbbrevThreshold then pcall(cd.SetCountdownAbbrevThreshold,cd,60) end
    local font=cd:GetCountdownFontString()
    font:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",db.fontSize,"OUTLINE")
    font:SetTextColor(1,1,1)
    pcall(cd.SetHideCountdownNumbers,cd,false)
    return true
end
local function scan()
    if InCombatLockdown and InCombatLockdown() then return end
    scanPending=false
    for _,bar in ipairs(bars) do
        for index=1,bar[4] do
            local button=_G[bar[3]..index]
            local cooldown=button and (button.cooldown or button.Cooldown or _G[bar[3]..index.."Cooldown"])
            if button and cooldown and not seen[button] then
                local overlay=CreateFrame("Frame",nil,button)
                overlay:SetAllPoints(button)
                overlay:SetFrameLevel(math.max(button:GetFrameLevel(),cooldown:GetFrameLevel())+5)
                overlay:EnableMouse(false)
                local text=overlay:CreateFontString(nil,"OVERLAY")
                text:SetPoint("CENTER")
                text:Hide()
                local entry={button=button,cooldown=cooldown,text=text,bar=bar[1],kind=bar[5],index=index}
                seen[button]=entry
                entries[#entries+1]=entry
            end
        end
    end
end
local function cooldownFor(entry)
    if entry.kind=="pet" then return query(GetPetActionCooldown,entry.index) end
    if entry.kind=="stance" then return query(GetShapeshiftFormCooldown,entry.index) end
    local button=entry.button
    local slot=button.action
    if not number(slot) then
        if button.CalculateAction then
            local ok,value=pcall(button.CalculateAction,button)
            if ok then slot=value end
        elseif ActionButton_GetPagedID then
            local ok,value=pcall(ActionButton_GetPagedID,button)
            if ok then slot=value end
        end
    end
    if not number(slot) or slot<=0 then return end
    return query(GetActionCooldown or (C_ActionBar and C_ActionBar.GetActionCooldown),slot)
end
local function otherText(entry)
    -- Unknown providers sometimes attach a timer directly to the swipe.
    if not entry.cooldown.GetRegions then return false end
    for _,region in ipairs({entry.cooldown:GetRegions()}) do
        if region.GetText and region.IsShown and region:IsShown() then
            local value=region:GetText()
            if public(value) and type(value)=="string" and value:find("%d") then
                -- Native font is safe to replace only when we can hide/restore it.
                local native=entry.cooldown.GetCountdownFontString and entry.cooldown:GetCountdownFontString()
                if region~=native then return true end
            end
        end
    end
    return false
end
local function format(seconds)
    if seconds>=60 then return math.ceil(seconds/60).."m" end
    if seconds<10 and db.decimals then return string.format("%.1f",math.max(.1,seconds)) end
    return tostring(math.ceil(seconds))
end
local function draw(entry,now)
    local remaining=entry.finish-now
    if remaining<=0 or not entry.button:IsShown() then release(entry); return end
    local value=format(remaining)
    if entry.lastText~=value then entry.text:SetText(value); entry.lastText=value end
    local colour=remaining<3 and "red" or remaining<=10 and "yellow" or "white"
    if entry.colour~=colour then
        if colour=="red" then entry.text:SetTextColor(1,.15,.12)
        elseif colour=="yellow" then entry.text:SetTextColor(1,.85,.1)
        else entry.text:SetTextColor(1,1,1) end
        entry.colour=colour
    end
    entry.text:Show()
end
local function refresh()
    dirty=false
    if not db then return end
    local blocked=competitor()
    if not db.enabled or blocked then
        for _,entry in ipairs(entries) do
            if active[entry] or entry.ownsNative or entry.nativeFallback then release(entry) end
        end
        return
    end
    local gs,gd=query(GetSpellCooldown or (C_Spell and C_Spell.GetSpellCooldown),61304)
    local hasGCD=number(gs) and number(gd) and gd>0
    local now=GetTime()
    for _,entry in ipairs(entries) do
        if not db.enabled or db.disabledBars[entry.bar] or blocked or not entry.button:IsShown() then
            release(entry)
        else
            local start,duration,enabled,rate,onGCD=cooldownFor(entry)
            local valid=number(start) and number(duration) and public(enabled) and public(onGCD) and public(rate)
            if valid then
                valid=start>0 and duration>0 and enabled~=0 and enabled~=false and onGCD~=true
                if valid and hasGCD then
                    valid=not (math.abs(start-gs)<.05 and math.abs(duration-gd)<.05)
                elseif valid and not hasGCD then
                    -- Conservative legacy fallback when the GCD spell is unavailable.
                    valid=duration>1.5
                end
                if valid and entry.kind=="pet" and duration<=1.5 then valid=false end
            end
            if otherText(entry) then release(entry)
            elseif not valid then
                if not (InCombatLockdown and InCombatLockdown() and nativeFallback(entry)) then release(entry) end
            else
                if entry.nativeFallback then release(entry) end
                if not number(rate) or rate<=0 then rate=1 end
                entry.finish=start+duration/rate
                local cd=entry.cooldown
                if not entry.ownsNative and cd.SetHideCountdownNumbers and cd.GetHideCountdownNumbers then
                    local hidden=cd:GetHideCountdownNumbers()
                    if public(hidden) then
                        entry.nativeHidden=hidden
                        entry.ownsNative=true
                        cd:SetHideCountdownNumbers(true)
                    end
                end
                if entry.ownsNative then cd:SetHideCountdownNumbers(true) end
                if not entry.ownsNative and GetCVar and GetCVar("countdownForCooldowns")=="1" then
                    release(entry)
                else
                    if entry.fontSize~=db.fontSize then
                        entry.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",db.fontSize,"OUTLINE")
                        entry.fontSize=db.fontSize
                    end
                    active[entry]=true
                    draw(entry,now)
                end
            end
        end
    end
end
local panel, checks, sizeLabel
local sizeButtons={}
local function settings()
    if not db then return end
    if not panel then
        panel=CreateFrame("Frame","ForeverQOLSettings",UIParent,"BasicFrameTemplateWithInset,BackdropTemplate")
        ForeverQOLStyleDialog(panel,410,500)
        panel:SetSize(410,500)
        panel:SetPoint("CENTER")
        panel:SetFrameStrata("DIALOG")
        panel.TitleText:SetText("Forever QOL - Cooldown numbers")
        checks={}
        local function checkbox(label,y,get,set)
            local box=CreateFrame("CheckButton",nil,panel,"BackdropTemplate")
            box:SetPoint("TOPLEFT",338,y+2)
            local text=box:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontBody")
            text:SetPoint("LEFT",panel,"TOPLEFT",22,y-10); text:SetWidth(315); text:SetJustifyH("LEFT")
            text:SetText(label)
            local knob=box:CreateTexture(nil,"ARTWORK"); knob:SetSize(14,14)
            local function paint()
                local on=box:GetChecked()
                ForeverQOLStyleToggle(box,knob,on)
                box:SetAlpha(box:IsEnabled() and 1 or .45)
            end
            hooksecurefunc(box,"SetChecked",paint); hooksecurefunc(box,"SetEnabled",paint)
            box:SetScript("OnClick",function(self)
                if InCombatLockdown() then self:SetChecked(get()); return end
                set(self:GetChecked()); paint(); dirty=true
            end)
            checks[#checks+1]={box=box,get=get}
        end
        checkbox("Enable cooldown numbers",-36,function() return db.enabled end,function(v) db.enabled=v end)
        checkbox("Decimals below 10 seconds",-68,function() return db.decimals end,function(v) db.decimals=v end)
        sizeLabel=panel:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontBody")
        sizeLabel:SetPoint("TOPLEFT",24,-110)
        local function sizeButton(label,x,delta)
            local button=CreateFrame("Button",nil,panel,"BackdropTemplate")
            ForeverQOLStyleButton(button)
            sizeButtons[#sizeButtons+1]=button
            button:SetSize(28,22); button:SetPoint("TOPLEFT",x,-103); button:SetText(label)
            button:SetScript("OnClick",function()
                if InCombatLockdown() then return end
                db.fontSize=math.max(10,math.min(32,db.fontSize+delta))
                sizeLabel:SetText("Font size: "..db.fontSize); dirty=true
            end)
        end
        sizeButton("-",235,-1); sizeButton("+",271,1)
        for i,bar in ipairs(bars) do
            local key=bar[1]
            checkbox(bar[2],-136-(i-1)*27,function() return not db.disabledBars[key] end,
                function(v) db.disabledBars[key]=not v end)
        end
        local note=panel:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        note:SetPoint("BOTTOMLEFT",20,15); note:SetWidth(310)
        note:SetText("Another countdown addon takes priority automatically.")
    end
    for _,check in ipairs(checks) do check.box:SetChecked(check.get()) end
    sizeLabel:SetText("Font size: "..db.fontSize)
    local function enabled()
        local unlocked=not InCombatLockdown()
        for _,check in ipairs(checks) do check.box:SetEnabled(unlocked) end
        for _,button in ipairs(sizeButtons) do button:SetEnabled(unlocked) end
    end
    panel:RegisterEvent("PLAYER_REGEN_DISABLED"); panel:RegisterEvent("PLAYER_REGEN_ENABLED")
    panel:SetScript("OnEvent",function() ForeverQOLFitWindow(panel,410,500); enabled() end)
    enabled(); panel:Show()
end
ForeverQOLCooldownSettings=settings
ForeverQOLCooldownStatus=function()
    local version,build,_,interface=GetBuildInfo()
    DEFAULT_CHAT_FRAME:AddMessage("FQOL cooldowns: client "..version.." / "..build.." / "..interface
        .."; action API: "..(GetActionCooldown and "legacy" or C_ActionBar and C_ActionBar.GetActionCooldown and "C_ActionBar" or "unavailable")
        .."; buttons: "..#entries.."; native combat fallback: "
        ..(entries[1] and entries[1].cooldown.SetMinimumCountdownDuration and "available" or "unavailable")
        .."; other provider: "..(competitor() or "none"))
end
watcher:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" and addon=="ForeverQOL" then
        ForeverQOLDB.cooldownNumbers=ForeverQOLDB.cooldownNumbers or {}
        db=ForeverQOLDB.cooldownNumbers
        if db.enabled==nil then db.enabled=true end
        if db.decimals==nil then db.decimals=true end
        db.fontSize=math.max(10,math.min(32,tonumber(db.fontSize) or 20))
        db.disabledBars=db.disabledBars or {}
    end
    if event=="ADDON_LOADED" or event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_REGEN_ENABLED" then scanPending=true end
    dirty=true
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED",
    "ACTIONBAR_UPDATE_COOLDOWN","ACTIONBAR_SLOT_CHANGED","ACTIONBAR_PAGE_CHANGED",
    "UPDATE_SHAPESHIFT_FORM","UPDATE_SHAPESHIFT_FORMS","UPDATE_SHAPESHIFT_COOLDOWN",
    "PET_BAR_UPDATE","PET_BAR_UPDATE_COOLDOWN","SPELL_UPDATE_COOLDOWN","CVAR_UPDATE"}) do
    pcall(watcher.RegisterEvent,watcher,event)
end
local tick,poll=0,0
watcher:SetScript("OnUpdate",function(_,elapsed)
    if not db then return end
    tick,poll=tick+elapsed,poll+elapsed
    if tick<.05 then return end
    tick=0
    if scanPending then scan() end
    if dirty or poll>=.2 then poll=0; refresh() end
    local now=GetTime()
    for entry in pairs(active) do draw(entry,now) end
end)

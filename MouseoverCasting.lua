-- Only friendly mouseovers temporarily override ordinary Blizzard spell keys.
-- The original action slots, macros and targeting remain owned by the player.
local watcher=CreateFrame("Frame")
local proxies={}
local queued=false
local function combat() return InCombatLockdown and InCombatLockdown() end
local function say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("FQOL: "..text) end end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and (not issecretvalue or not issecretvalue(value)) then return value end
end
local bars={{"ACTIONBUTTON",0},{"MULTIACTIONBAR1BUTTON",60},{"MULTIACTIONBAR2BUTTON",48},
    {"MULTIACTIONBAR3BUTTON",24},{"MULTIACTIONBAR4BUTTON",36}}
local bindingState=[[
    self:ClearBindings()
    if newstate=="hover" then
        for i=1,2 do
            local key=self:GetAttribute("key"..i)
            if key then self:SetBindingClick(true,key,self:GetName(),"LeftButton") end
        end
    end
]]
local function rebuild()
    if combat() or not ForeverQOLDB then return end
    local get=C_CVar and C_CVar.GetCVar or GetCVar
    if ForeverQOLDB.friendlyHoverCasting==nil then
        ForeverQOLDB.friendlyHoverCasting=not ForeverQOLDB.mouseoverCastingSetup or read(get,"enableMouseoverCast")=="1"
    end
    for _,proxy in pairs(proxies) do
        UnregisterStateDriver(proxy,"hover")
        ClearOverrideBindings(proxy)
        proxy:SetAttribute("state-hover",nil)
    end
    if not ForeverQOLDB.friendlyHoverCasting then return end
    if read(get,"enableMouseoverCast")=="1" then
        (C_CVar and C_CVar.SetCVar or SetCVar)("enableMouseoverCast","0")
    end
    for _,bar in ipairs(bars) do
        local pages=bar[2]==0 and 6 or 1
        for page=1,pages do
            for i=1,12 do
                local slot=bar[2]+(page-1)*12+i
                local key,second=GetBindingKey(bar[1]..i)
                local kind,id=GetActionInfo(slot)
                local helpful=C_Spell and C_Spell.IsSpellHelpful or IsHelpfulSpell
                if key and kind=="spell" and (read(helpful,id) or read(IsHelpfulAction,slot)) then
                    local name="ForeverQOLFriendly"..bar[1]..slot
                    local proxy=proxies[name]
                    if not proxy then
                        proxy=CreateFrame("Button",name,UIParent,"SecureActionButtonTemplate,SecureHandlerStateTemplate")
                        proxies[name]=proxy
                        proxy:RegisterForClicks("AnyDown","AnyUp")
                        proxy:SetAttribute("type","spell")
                        proxy:SetAttribute("unit","mouseover")
                        proxy:SetAttribute("_onstate-hover",bindingState)
                    end
                    proxy:SetAttribute("spell",id)
                    proxy:SetAttribute("key1",key)
                    proxy:SetAttribute("key2",second)
                    local pageRule=bar[2]==0 and (",bar:"..page..",nobonusbar") or ""
                    RegisterStateDriver(proxy,"hover","[@mouseover,help,nodead,nopossessbar,nooverridebar,novehicleui"..pageRule.."] hover; normal")
                end
            end
        end
    end
end
local function schedule()
    if queued or combat() then return end
    queued=true
    C_Timer.After(0,function() queued=false; rebuild() end)
end
function ForeverQOLMouseoverCastingEnabled()
    return ForeverQOLDB and ForeverQOLDB.friendlyHoverCasting~=false
end
function ForeverQOLSetMouseoverCasting(value)
    if combat() then say("Change mouseover casting after combat ends."); return false end
    ForeverQOLDB.friendlyHoverCasting=value and true or false
    rebuild()
    return true
end
watcher:SetScript("OnEvent",schedule)
for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","UPDATE_BINDINGS","ACTIONBAR_SLOT_CHANGED","SPELLS_CHANGED"}) do watcher:RegisterEvent(event) end

-- Optional strict mouseover heal. Leave existing macros and bar slots under player control.
SLASH_FOREVERQOLFLASH1="/fqolflash"
SlashCmdList.FOREVERQOLFLASH=function(command)
    if combat() then say("Create the Flash of Light macro after combat."); return end
    local _,class=UnitClass("player")
    if class~="PALADIN" then say("This shortcut is for paladins."); return end
    local spell=C_Spell and read(C_Spell.GetSpellName,19750) or read(GetSpellInfo,19750)
    if not spell then say("Flash of Light is unavailable."); return end
    local name="FQOL Flash"
    local body="#showtooltip "..spell.."\n/cast [@mouseover,help,nodead] "..spell
    if command=="test" then
        name="FQOL Hover Test"
        body="#showtooltip "..spell.."\n/run local n=UnitName(\"mouseover\"); print(\"FQOL mouseover:\",issecretvalue and issecretvalue(n) and \"restricted\" or n or \"none\")"
    end
    local existing=GetMacroIndexByName(name)
    if existing and existing>0 then
        if GetMacroBody(existing)~=body then say("A different macro already uses "..name.."."); return end
    else
        local ok,index=pcall(CreateMacro,name,134400,body,true)
        if not ok or not index then say("Could not create FQOL Flash. Check your character macro slots."); return end
    end
    if GetCursorInfo and not GetCursorInfo() and PickupMacro then
        PickupMacro(GetMacroIndexByName(name))
    end
    say("Place "..name.." on the slot you use for Flash of Light. "..(command=="test" and "Press its key while hovering a party frame to print the mouseover name." or "Press its key while hovering a friendly frame."))
end

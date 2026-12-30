-- A small message box of our own. Opening Blizzard's chat box from an addon marks
-- it as ours until a reload, and its own code then fails on protected text.
local prompt
local function deliver(self)
    local body=self:GetText()
    if type(body)~="string" or not body:find("%S") then return end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    local ok,result=pcall(send,body,prompt.channel,nil,prompt.target)
    if not ok or ((not issecretvalue or not issecretvalue(result)) and result==false) then
        prompt.hint:SetText("Could not send this now. The game blocks some messages in combat and dungeons.")
        return
    end
    prompt:Hide()
end
function ForeverQOLChatPrompt(title,body,channel,target)
    if not prompt then
        prompt=CreateFrame("Frame","ForeverQOLMessageBox",UIParent,"BackdropTemplate")
        ForeverQOLStylePanel(prompt)
        prompt:SetSize(440,92)
        prompt:SetFrameStrata("FULLSCREEN_DIALOG"); prompt:EnableMouse(true); prompt:SetClampedToScreen(true)
        prompt.title=prompt:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontBody")
        prompt.title:SetPoint("TOPLEFT",14,-11); prompt.title:SetPoint("TOPRIGHT",-34,-11)
        prompt.title:SetJustifyH("LEFT"); prompt.title:SetWordWrap(false)
        prompt.hint=prompt:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        prompt.hint:SetPoint("BOTTOMLEFT",14,10); prompt.hint:SetPoint("BOTTOMRIGHT",-14,10)
        prompt.hint:SetJustifyH("LEFT"); prompt.hint:SetWordWrap(false); prompt.hint:SetTextColor(.68,.77,.87)
        local close=CreateFrame("Button",nil,prompt,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",-2,-2)
        close:SetScript("OnClick",function() prompt:Hide() end)
        local box=CreateFrame("EditBox",nil,prompt,"InputBoxTemplate")
        box:SetAutoFocus(false); box:SetSize(404,24); box:SetPoint("TOPLEFT",20,-34)
        -- As in the game's chat: links count for what they show.
        if box.SetVisibleTextByteLimit then box:SetMaxBytes(1280); box:SetVisibleTextByteLimit(255) else box:SetMaxLetters(255) end
        box:SetScript("OnEnterPressed",deliver)
        box:SetScript("OnEscapePressed",function() prompt:Hide() end)
        prompt.box=box
        prompt:SetScript("OnHide",function() box:ClearFocus() end)
        prompt:Hide()
        -- Shift-click on an item links it here while this box is the one in use.
        if hooksecurefunc and ChatFrameUtil and ChatFrameUtil.InsertLink then
            hooksecurefunc(ChatFrameUtil,"InsertLink",function(link)
                if not prompt:IsShown() or issecretvalue and issecretvalue(link) or type(link)~="string" then return end
                local current=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
                if current and current~=box then return end
                box:Insert(link); box:SetFocus()
            end)
        end
    end
    prompt.channel,prompt.target=channel,target
    -- Where you type every other message.
    prompt:ClearAllPoints()
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.IsVisible and DEFAULT_CHAT_FRAME:IsVisible() then
        prompt:SetPoint("BOTTOMLEFT",DEFAULT_CHAT_FRAME,"BOTTOMLEFT",-5,-34)
    else prompt:SetPoint("CENTER",0,140) end
    prompt.title:SetText(title)
    prompt.hint:SetText("Enter sends. Escape closes.")
    prompt.box:SetText(body or "")
    prompt:Show()
    -- After the opening click. Never pull the focus out of the game's chat box.
    C_Timer.After(0,function()
        local current=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if prompt:IsShown() and not current then prompt.box:SetFocus() end
    end)
end
-- User-authorized congratulations. Session baselines only; no join/reload spam.
local levels={}
local frame=CreateFrame("Frame")
-- Open a draft only on a click. Enter posts it.
local function openGrats(link)
    if type(link)~="string" then return end
    local level,name=link:match("^addon:ForeverQOL:grats:(%d+):([^|:%c]+)$")
    if not level or not IsInGroup() or IsInRaid() then return end
    local instance=LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
    ForeverQOLChatPrompt(instance and "Message to your instance group" or "Message to your party",
        "Grats on level "..level..", "..name.."!",instance and "INSTANCE_CHAT" or "PARTY")
end
if hooksecurefunc and SetItemRef then hooksecurefunc("SetItemRef",openGrats) end
local function read(func,...)
    if type(func)~="function" then return end
    local ok,value=pcall(func,...)
    if ok and (not issecretvalue or not issecretvalue(value)) then return value end
end
local function check()
    if not ForeverQOLDB then return end
    if IsInRaid and IsInRaid() then levels={}; return end
    local current={}
    for i=1,4 do
        local unit="party"..i
        local guid=read(UnitGUID,unit)
        if type(guid)=="string" then
            current[guid]=true
            local level=read(UnitLevel,unit)
            if type(level)=="number" and level>0 then
                local previous=levels[guid]
                levels[guid]=level -- notify once per observed increase
                if previous and level>previous and ForeverQOLDB.partyLevelGrats~=false then
                    local name=read(UnitName,unit)
                    if type(name)=="string" then
                        DEFAULT_CHAT_FRAME:AddMessage("ForeverQOL: "..name.." reached level "..level.."! |cff80dfff|Haddon:ForeverQOL:grats:"..level..":"..name.."|h[Say grats]|h|r")
                    end
                end
            end
        end
    end
    for guid in pairs(levels) do if not current[guid] then levels[guid]=nil end end
end
frame:SetScript("OnEvent",function(_,event,addon)
    if event=="ADDON_LOADED" then
        if addon~="ForeverQOL" then return end
        if ForeverQOLDB.partyLevelGrats==nil then ForeverQOLDB.partyLevelGrats=true end
    elseif event=="PLAYER_ENTERING_WORLD" then levels={} end
    check()
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","UNIT_LEVEL"}) do
    pcall(frame.RegisterEvent,frame,event)
end
local elapsed=0
frame:SetScript("OnUpdate",function(_,delta)
    elapsed=elapsed+delta
    if elapsed<2 then return end
    elapsed=0; check()
end)
ForeverQOLToggleLevelGrats=function()
    ForeverQOLDB.partyLevelGrats=ForeverQOLDB.partyLevelGrats==false
    DEFAULT_CHAT_FRAME:AddMessage("FQOL party level congratulations: "..(ForeverQOLDB.partyLevelGrats and "on" or "off"))
end

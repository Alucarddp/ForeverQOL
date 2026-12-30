local watcher = CreateFrame("Frame")
local display = CreateFrame("Frame", "ForeverQOLCraftingTimer", UIParent, "BackdropTemplate")
display:SetSize(210,40)
display:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=8})
display:SetBackdropColor(.025,.035,.06,.96); display:SetFrameStrata("HIGH"); display:EnableMouse(false)
ForeverQOLStylePanel(display)
local icon=display:CreateTexture(nil,"ARTWORK")
icon:SetSize(20,20); icon:SetPoint("LEFT",7,2); icon:SetTexCoord(.07,.93,.07,.93)
local label=display:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
label:SetPoint("TOPLEFT",display,"TOPLEFT",33,-6); label:SetPoint("TOPRIGHT",display,"TOPRIGHT",-68,-6); label:SetHeight(13)
label:SetJustifyH("LEFT"); label:SetWordWrap(false); label:SetMaxLines(1)
local clock=display:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
clock:SetPoint("RIGHT",display,"RIGHT",-7,2); clock:SetFontObject("GameFontNormalLarge"); clock:SetTextColor(1,.84,.4)
local countLabel=display:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
countLabel:SetPoint("TOPLEFT",label,"BOTTOMLEFT",0,-1); countLabel:SetTextColor(.65,.72,.84)
local progress=CreateFrame("StatusBar",nil,display)
progress:SetPoint("BOTTOMLEFT",6,5);progress:SetPoint("BOTTOMRIGHT",-6,5);progress:SetHeight(2)
progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar");progress:SetStatusBarColor(.9,.7,.3)
progress:SetMinMaxValues(0,1)
local track=progress:CreateTexture(nil,"BACKGROUND");track:SetAllPoints();track:SetColorTexture(.12,.16,.23,1)
display:Hide()
local batch
local update
local function clear() batch = nil; display:Hide(); watcher:SetScript("OnUpdate",nil) end
local function begin(recipe, count)
    if ForeverQOLDB and ForeverQOLDB.craftingTimer==false then clear(); return end
    if issecretvalue and (issecretvalue(recipe) or issecretvalue(count)) then clear(); return end
    count = tonumber(count) or 1
    if count~=count or count < 1 or count==math.huge then clear(); return end
    batch = {recipe = recipe, total=math.floor(count), remaining = math.floor(count), requested = GetTime(), last = GetTime()}
    watcher:SetScript("OnUpdate",update)
end
if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe then
    hooksecurefunc(C_TradeSkillUI, "CraftRecipe", begin)
end
if C_TradeSkillUI and C_TradeSkillUI.CraftEnchant then
    hooksecurefunc(C_TradeSkillUI, "CraftEnchant", begin)
end
local function readCast(guid)
    if not batch then return end
    local name, _, texture, started, ending, _, _, _, spellID = UnitCastingInfo("player")
    if issecretvalue and (issecretvalue(name) or issecretvalue(started) or issecretvalue(ending) or issecretvalue(spellID)) then clear(); return end
    if not name or type(started)~="number" or type(ending)~="number" then return end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(batch.recipe)
    if spellID ~= batch.recipe and (not info or name ~= info.name) then clear(); return end
    batch.name=name
    label:SetText(name); icon:SetTexture((not issecretvalue or not issecretvalue(texture)) and texture or "Interface\\Icons\\Trade_BlackSmithing")
    batch.duration = (ending - started) / 1000
    if batch.duration<=0 then clear(); return end
    batch.ends = ending / 1000
    batch.started = started
    batch.guid = guid or batch.guid
    batch.last = GetTime()
    local bar = PlayerCastingBarFrame or CastingBarFrame
    if not bar then return end
    display:ClearAllPoints()
    -- Two anchors follow the actual on-screen cast-bar width, including scale.
    -- Leave room for OneForAll's 16-unit timer at +6 and a small gap.
    local offset = 28
    display:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, offset)
    display:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, offset)
    display:Show()
end
for _, event in ipairs({"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UPDATE_TRADESKILL_CAST_STOPPED", "PLAYER_ENTERING_WORLD"}) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent", function(_, event, unit, guid)
    if event == "PLAYER_ENTERING_WORLD" then clear(); return end
    if event == "UPDATE_TRADESKILL_CAST_STOPPED" then
        if not batch then return end
        local name, _, _, started = UnitCastingInfo("player")
        -- The trade-skill UI notification has no cast GUID. Keep tracking a
        -- matching cast that is still running and let its unit events finish it.
        if not batch.ends or (issecretvalue and (issecretvalue(name) or issecretvalue(started)))
            or name ~= batch.name or started ~= batch.started or GetTime() >= batch.ends then
            clear()
        end
        return
    end
    if issecretvalue and (issecretvalue(unit) or issecretvalue(guid)) then clear(); return end
    if unit ~= "player" or not batch then return end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
        readCast(guid)
    elseif guid and guid == batch.guid then
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            batch.remaining = batch.remaining - 1
            batch.ends = nil
            batch.guid = nil
            batch.last = GetTime()
            if batch.remaining <= 0 then clear() end
        else clear() end
    end
end)
local elapsed = 0
update=function(_, delta)
    if not batch then return end
    if ForeverQOLDB and ForeverQOLDB.craftingTimer==false then clear(); return end
    elapsed = elapsed + delta
    if elapsed < 0.1 then return end
    elapsed = 0
    if not batch.duration then
        if GetTime() - batch.requested > 5 then clear() end
        return
    end
    if GetTime() - (batch.ends or batch.last) > 3 then clear(); return end
    local remaining = (batch.remaining - 1) * batch.duration
    remaining = remaining + (batch.ends and math.max(0, batch.ends - GetTime()) or batch.duration)
    remaining = math.ceil(remaining)
    clock:SetText(string.format("~%d:%02d",math.floor(remaining/60),remaining%60))
    countLabel:SetText(batch.remaining.." left")
    progress:SetValue(math.max(0,math.min(1,1-remaining/(batch.total*batch.duration))))
end

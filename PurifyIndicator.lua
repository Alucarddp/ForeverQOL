-- Blizzard's secure aura container owns filtering and display visibility.
-- No addon aura queries, aura booleans, OnUpdate scans, or click decisions.
local entries={}
local unavailable=false
local warriorSilences={[8281]=true,[15487]=true} -- Sonic Burst, Silence
local function magicFilter(warrior)
    return {includeDispelTypes={Magic=true},excludeSpellIDs=warrior and warriorSilences or nil}
end
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function templateAvailable()
    if unavailable then return false end
    if not C_XMLUtil or not C_XMLUtil.GetTemplateInfo then return false end
    local ok,info=pcall(C_XMLUtil.GetTemplateInfo,"CustomAuraContainerTemplate")
    return ok and public(info) and type(info)=="table"
end
local function makeDisplay(button,owner,magic)
    local anchor=owner.healthBar or owner.healthbar or (owner==PlayerFrame and PlayerFrameHealthBar) or owner
    -- Keep health, its numbers and the next party row unobscured.
    -- Renew starts 26 pixels beyond the health bar.
    button:SetSize(magic and 32 or 22,magic and 32 or 22)
    button:SetPoint("LEFT",anchor,"RIGHT",magic and 30 or 4,0)
    button:EnableMouse(false)
    local background=button:CreateTexture(nil,"BACKGROUND")
    background:SetAllPoints(); background:SetColorTexture(.025,.12,.035,.95)
    for _,edge in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},
        {"TOPLEFT","BOTTOMLEFT",false},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
        local line=button:CreateTexture(nil,"OVERLAY")
        line:SetColorTexture(.25,1,.3,1)
        line:SetPoint(edge[1],button,edge[1]); line:SetPoint(edge[2],button,edge[2])
        if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
    end
    local icon=button:CreateTexture(nil,"ARTWORK")
    local size=magic and 28 or 18
    icon:SetSize(size,size); icon:SetPoint("LEFT",button,"LEFT",2,0)
    button:SetIcon(icon)
    if magic then
        local label=button:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
        label:SetPoint("LEFT",button,"RIGHT",3,0)
        label:SetText("DISPEL")
        label:SetTextColor(1,.82,.18)
        label:SetShadowOffset(1,-2)
    end
    -- Parent the outline to the filtered aura button so Blizzard also
    -- removes it when the last matching debuff disappears.
    for _,edge in ipairs({{"TOPLEFT","TOPRIGHT",true},{"BOTTOMLEFT","BOTTOMRIGHT",true},
        {"TOPLEFT","BOTTOMLEFT",false},{"TOPRIGHT","BOTTOMRIGHT",false}}) do
        local stripe=button:CreateTexture(nil,"OVERLAY")
        if magic then stripe:SetColorTexture(1,.7,.1,1) else stripe:SetColorTexture(.2,1,.65,1) end
        stripe:SetPoint(edge[1],anchor,edge[1])
        stripe:SetPoint(edge[2],anchor,edge[2])
        if edge[3] then stripe:SetHeight(2) else stripe:SetWidth(2) end
    end

end
ForeverQOLPreparePurifyIndicator=function(frame,unit,enabled,spellID)
    if InCombatLockdown() then return end
    local entry=entries[frame]
    if not enabled then if entry then entry.container:Hide() end; return end
    local magic=spellID==4987 or spellID==527 or spellID==988
    local _,unitClass=UnitClass(unit)
    local warrior=public(unitClass) and unitClass=="WARRIOR"
    if entry and entry.magic~=magic then entry.container:Hide(); entry=nil end
    if not entry then
        if not templateAvailable() then return end
        local container
        local ok=pcall(function()
            container=CreateFrame("AuraContainer",nil,frame,"CustomAuraContainerTemplate")
            container:SetPoint("TOPLEFT",frame,"TOPLEFT")
            container:EnableMouse(false)
            container:SetFrameLevel(frame:GetFrameLevel()+20)
            container:SetUnit(unit)
            local _,class=UnitClass("player")
            if class~="PRIEST" then
            container:AddAuraSlot("Purify","HARMFUL|RAID",{
                candidateFilters={includeDispelTypes=class=="PRIEST" and {Magic=true} or class=="DRUID" and {Poison=true} or {Poison=true,Disease=true}},
                initializeFrame=function(button) makeDisplay(button,frame) end,
            })
            end
            if magic then
                container:AddAuraSlot("Magic","HARMFUL|RAID",{
                    candidateFilters=magicFilter(warrior),
                    initializeFrame=function(button) makeDisplay(button,frame,true) end,
                })
            end
            container:SetEnabled(true)
        end)
        if not ok then
            if container then container:Hide() end
            unavailable=true; return
        end
        entry={container=container,unit=unit,magic=magic,warrior=warrior}; entries[frame]=entry
    end
    if entry.unit~=unit then entry.container:SetUnit(unit); entry.unit=unit end
    if magic and entry.warrior~=warrior then
        entry.container:SetAuraSlotCandidateFilters("Magic",magicFilter(warrior))
        entry.warrior=warrior
    end
    entry.container:Show()
end
ForeverQOLPurifyIndicatorStatus=function()
    local count=0; for _ in pairs(entries) do count=count+1 end
    if unavailable then return "indicator unavailable on this client" end
    if not templateAvailable() then return "Blizzard aura-display template unavailable" end
    return "dispel indicators prepared on "..count.." frames"
end

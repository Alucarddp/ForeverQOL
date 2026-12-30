-- NPC reward markers only. No shared QuestInfo function hooks, native button
-- fields/scripts/textures, quest selection, quest sharing or map refresh calls.
local markers=setmetatable({}, {__mode="k"})
local waiting={}
local queued=false
local generation=0
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function number(v) return public(v) and type(v)=="number" and v==v and v>=0 and v<math.huge end
local function clear()
    for _,marker in pairs(markers) do marker:Hide() end
end
local function refresh()
    waiting={}; clear()
    if ForeverQOLDB and ForeverQOLDB.questVendorValue==false then return end
    local panel=QuestFrameRewardPanel
    if not panel or not panel:IsShown() or not QuestInfoFrame
        or not public(QuestInfoFrame.questLog) or QuestInfoFrame.questLog then return end
    local rewards=QuestInfoFrame.rewardsFrame
    if not rewards or not rewards.RewardButtons or not C_Item or not C_Item.GetItemInfo then return end
    local count=GetNumQuestChoices()
    if not number(count) or count<2 then return end
    local values,best={},0
    for i=1,count do
        local link=GetQuestItemLink("choice",i)
        local _,_,quantity,_,_,id=GetQuestItemInfo("choice",i)
        if not public(link) or not public(quantity) or (quantity~=nil and not number(quantity)) then return end
        local price=link and select(11,C_Item.GetItemInfo(link))
        if not public(price) then return end
        if price==nil then
            if number(id) and id>0 then
                waiting[id]=true
                if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            end
            return
        end
        if not number(price) then return end
        values[i]=price*(quantity or 1); best=math.max(best,values[i])
    end
    if best<=0 then return end
    for _,button in ipairs(rewards.RewardButtons) do
        local kind=button.type
        if public(kind) and kind=="choice" and button:IsShown() then
            local index=button:GetID()
            if number(index) and values[index]==best then
                local marker=markers[button]
                if not marker then
                    marker=CreateFrame("Frame",nil,panel)
                    marker:SetSize(14,14); marker:EnableMouse(false)
                    marker:SetPoint("TOPRIGHT",button,"TOPRIGHT",-2,-2)
                    local coin=marker:CreateTexture(nil,"OVERLAY")
                    coin:SetAllPoints(); coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
                    markers[button]=marker
                end
                marker:SetFrameLevel(button:GetFrameLevel()+1)
                marker:Show()
            end
        end
    end
end
local function queue()
    if queued then return end
    queued=true
    local token=generation
    C_Timer.After(0,function()
        if token~=generation then return end
        queued=false; refresh()
    end)
end
local watcher=CreateFrame("Frame")
for _,event in ipairs({"QUEST_COMPLETE","QUEST_FINISHED","QUEST_DETAIL","QUEST_ITEM_UPDATE","GET_ITEM_INFO_RECEIVED"}) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent",function(_,event,id,success)
    if event=="QUEST_FINISHED" or event=="QUEST_DETAIL" then
        generation=generation+1; queued=false; waiting={}; clear()
    elseif event=="GET_ITEM_INFO_RECEIVED" then
        if number(id) and public(success) and success and waiting[id] then queue() end
    else queue() end
end)
function ForeverQOLSetQuestVendorValue(enabled)
    if not ForeverQOLDB then return end
    ForeverQOLDB.questVendorValue=not not enabled
    if not enabled then clear() end
    queue()
end

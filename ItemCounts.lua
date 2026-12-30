-- Use the client's inventory/bank totals; no cross-character or auction counts.
local countItems = C_Item and C_Item.GetItemCount or GetItemCount
local function addCounts(tooltip, data)
    if ForeverQOLDB and ForeverQOLDB.itemCounts==false then return end
    if not countItems or (issecretvalue and issecretvalue(data)) or type(data)~="table" then return end
    if issecretvalue and issecretvalue(data.id) then return end
    if type(data.id)~="number" or data.id<=0 then return end
    local carried = countItems(data.id, false, false, false, false)
    local total = countItems(data.id, true, false, true, false)
    if issecretvalue and (issecretvalue(carried) or issecretvalue(total)) then return end
    if type(carried)~="number" or type(total)~="number" then return end
    local bank = math.max(0, total - carried)
    tooltip:AddDoubleLine("Carried: " .. carried, "Bank: " .. bank, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addCounts)
end

-- Relay the client's localized success message once, from the party leader.
local formatText = INSTANCE_RESET_SUCCESS or "%s has been reset."
local startPos, endPos = formatText:find("%s", 1, true)
if not startPos then return end
local function literal(text)
    return (text:gsub("(%W)", "%%%1"))
end
local pattern = "^" .. literal(formatText:sub(1, startPos - 1)) .. ".+" .. literal(formatText:sub(endPos + 1)) .. "$"
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
frame:SetScript("OnEvent", function(_, _, message)
    if ForeverQOLDB and ForeverQOLDB.resetMessage==false then return end
    if not IsInGroup() or IsInRaid() or not UnitIsGroupLeader("player") then return end
    if issecretvalue and issecretvalue(message) then return end
    if type(message) ~= "string" or not message:match(pattern) then return end
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    local instance = LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
    if send then send(message, instance and "INSTANCE_CHAT" or "PARTY") end
end)
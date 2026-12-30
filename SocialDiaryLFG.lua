-- Optional, read-only integration with Social Diary 5.x.
local _, ns = ...
local current, lastBuild, includeStrangers, people
local exchanges = { whisper_in=true, whisper_out=true, party=true, trade=true, group_join=true }

local function key(name)
    if type(name) ~= "string" then return end
    local normalized = name:gsub("%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):lower()
    if normalized ~= "" then return normalized end
end

local function index(data, wide, own)
    local records, byName, mine = {}, {}, {}
    local function record(guid)
        if not records[guid] then records[guid] = {} end
        return records[guid]
    end
    for guid, entry in pairs(data.diary or {}) do
        record(guid).entry = entry
    end
    if wide then
        for _, visit in pairs(data.instances or {}) do
            if visit.me then mine[visit.me] = true end
            for _, member in ipairs(visit.members or {}) do
                if member.guid and member.first then
                    local r = record(member.guid)
                    r.runs = (r.runs or 0) + 1
                    local at = visit.startedAt or 0
                    if not r.at or at > r.at then
                        r.at, r.runName = at, member.first .. " " .. (member.surname or "")
                    end
                end
            end
        end
        for guid, rows in pairs(data.interactions or {}) do
            for _, row in ipairs(rows) do
                if exchanges[row.type] then
                    local r = record(guid)
                    r.count = (r.count or 0) + 1
                end
            end
        end
    end
    local me = UnitGUID("player")
    for guid, r in pairs(records) do
        local character = data.characters and data.characters[guid]
        local names = character and character.names
        local latest = names and names[#names]
        local k = key(latest and latest.first and (latest.first .. " " .. (latest.surname or "")) or r.runName)
        if k and guid ~= me and not mine[guid] and not own[guid] then
            if byName[k] == nil then byName[k] = r else byName[k] = false end
        end
    end
    return byName
end

function ns.CompactDiaryIndex()
    local account, char = SocialDiaryDB, SocialDiaryCharDB
    if type(account) ~= "table" or type(char) ~= "table" then return end
    local settings = char.settings or {}
    if settings.groupFinder == false then return end
    local data = char.data
    if account.settings and account.settings.shareDiary then data = account.shared end
    if type(data) ~= "table" then return end
    local wide = settings.groupFinderStrangers ~= false
    local now = GetTime()
    if current ~= data or includeStrangers ~= wide or now-lastBuild >= 5 then
        people = index(data, wide, account.own or {})
        current, includeStrangers, lastBuild = data, wide, now
    end
    return people
end

function ns.CompactDiaryDetails(byName, item)
    if not byName or item.own or item.header then return end
    local lines, seen = {}, {}
    local function add(name)
        local r = byName[key(name)]
        if not r or seen[r] then return end
        seen[r] = true
        local detail = {}
        if r.entry then
            for _, tag in ipairs(r.entry.tags or {}) do detail[#detail+1] = tag end
            if #detail == 0 then detail[1] = "Diary entry" end
        end
        if r.runs then detail[#detail+1] = r.runs .. (r.runs == 1 and " shared run" or " shared runs") end
        if r.count then detail[#detail+1] = r.count .. (r.count == 1 and " interaction" or " interactions") end
        lines[#lines+1] = name .. "  -  " .. table.concat(detail, ", ")
    end
    add(item.lister or item.name)
    for _, member in ipairs(item.roster or {}) do add(member.name) end
    if #lines > 0 then return table.concat(lines, "\n") end
end

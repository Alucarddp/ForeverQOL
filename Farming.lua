-- Account balance changes and farming attribution have separate sources.
local F = {}
ForeverQOLFarming = F

local ledger, character, profile, session
local frame = CreateFrame("Frame")
frame:Hide()
local inWorld, worldStarted, runStarted, clock, lastActivity, leavingAt, lastBalance
local merchant, revision
local REENTRY = 30 * 60
local pendingPrices,observedLoot = {},{}
local disenchant
-- What a dungeon run looked like when the player walked back into it.
local visit = {}
local DISENCHANT_SPELL=13262
local defaults = {track=true, world=true, inactivity=true, idleSeconds=90, excludeIncomplete=true, alts=true}
local repairDungeon, automaticClear

local function public(value)
    return not issecretvalue or not issecretvalue(value)
end

local function number(value)
    return public(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function stringValue(value)
    return public(value) and type(value) == "string"
end

local function dirty()
    revision = (revision or 0) + 1
end

function F.revision() return revision or 0 end

local function freshSession()
    return {started=time(), income=0, spent=0, raw=0, repairs=0, worldRaw=0, worldSeconds=0, seconds=0, items={}, worldItems={}}
end

local function init()
    local guid = UnitGUID("player")
    if not stringValue(guid) or not ForeverQOLDB then return end
    ForeverQOLDB.goldLedger = ForeverQOLDB.goldLedger or {}
    ledger = ForeverQOLDB.goldLedger
    ledger.characters = ledger.characters or {}
    ledger.farming = ledger.farming or {version=1, settings={}}
    character = ledger.characters[guid] or {}
    ledger.characters[guid] = character
    character.name = GetUnitName and GetUnitName("player", true) or UnitName("player")
    character.realm = GetRealmName and GetRealmName() or ""
    character.farming = character.farming or {runs={}, nextID=0, prices={}}
    profile = character.farming
    -- Check each visit on its own. Never combine different lockouts.
    if not profile.terraceReview1 then
        for _,run in ipairs(profile.runs) do
            if run.map==3001 and run.exited and type(run.bosses)=="table" then automaticClear(run) end
        end
        profile.terraceReview1=true
    end
    if not profile.maraudonRepair1 then
        repairDungeon(profile.runs,349)
        profile.maraudonRepair1=true
    end
    if not profile.brdRepair1 then
        repairDungeon(profile.runs,230)
        profile.brdRepair1=true
    end
    -- Recorded kills outlive the rules. Credit older visits on every character once.
    if not ledger.farming.finalBossReview2 then
        for _,owner in pairs(ledger.characters) do
            for _,run in ipairs(type(owner.farming)=="table" and owner.farming.runs or {}) do
                if run.exited and not run.cleared and type(run.bosses)=="table" then automaticClear(run) end
            end
        end
        ledger.farming.finalBossReview2=true
    end
end

function F.get(key)
    if key == "autoSellJunk" then return ForeverQOLDB.autoSellJunk ~= false end
    local settings = ledger and ledger.farming.settings
    if key == "track" or key == "alts" then settings = ledger end
    local value = settings and settings[key]
    if value ~= nil then return value end
    return defaults[key]
end

local displayDefaults = {
    layout="detailed", bar="balance", coins="coins", barCoins="letters", character=true, total=true, income=true,
    spent=true, net=true, duration=false, cashRate=false, farm=true, farmRate=true,
}
local coinChoices = {coins=true,letters=true,nonzero=true,gold=true}
local displayChoices = {
    layout={compact=true,detailed=true}, bar={balance=true,profit=true,rate=true},
    coins=coinChoices, barCoins=coinChoices,
}

function F.getDisplay(key)
    local settings = ledger and ledger.display
    local value = settings and settings[key]
    local choices = displayChoices[key]
    if choices and choices[value] then return value end
    if not choices and type(value) == "boolean" then return value end
    if key == "alts" then return F.get("alts") end
    return displayDefaults[key]
end

function F.setDisplay(key,value)
    if not ledger then return end
    local choices = displayChoices[key]
    if choices then
        if not choices[value] then return end
    elseif (key ~= "alts" and displayDefaults[key] == nil) or type(value) ~= "boolean" then
        return
    end
    ledger.display = ledger.display or {}
    ledger.display[key] = value
end

function F.cash(value)
    if not number(value) then return "--" end
    local n = math.floor(math.abs(value))
    return ("%s%dg %02ds %02dc"):format(value < 0 and "-" or "", math.floor(n/10000), math.floor(n/100)%100, n%100)
end

function F.rate(value, seconds)
    return seconds and seconds > 0 and value * 3600 / seconds or nil
end

local function current()
    return profile and profile.runs[1]
end

function F.activeRun()
    local run = current()
    return runStarted and run or nil
end

local function location()
    local name, kind, difficulty, _, _, _, _, instance = GetInstanceInfo()
    if not stringValue(kind) then return end
    if kind ~= "party" then return kind end
    if stringValue(name) and number(instance) then
        return kind, name, instance, number(difficulty) and difficulty or 0
    end
end

local function trackClock(now)
    local run = F.activeRun()
    if not run then return end
    local elapsed = math.max(0, now-clock)
    run.seconds = run.seconds + elapsed
    if F.get("inactivity") then
        local speed = GetUnitSpeed("player")
        local fighting = UnitAffectingCombat("player")
        if (number(speed) and speed > 0) or (public(fighting) and fighting == true) then lastActivity = now end
        local active = math.max(0, math.min(elapsed, lastActivity + F.get("idleSeconds") - clock))
        run.active = run.active + active
        run.observed = run.observed + elapsed
    end
    clock = now
end

local function activity()
    local now = GetTime()
    trackClock(now)
    lastActivity = now
end

local function balance(count)
    local amount = GetMoney()
    if not number(amount) or amount < 0 then return end
    if count and lastBalance then
        local delta = amount - lastBalance
        if delta > 0 then
            session.income = session.income + delta
        elseif delta < 0 then
            session.spent = session.spent - delta
            if merchant then
                merchant.debits = merchant.debits + 1
                merchant.debit = -delta
            end
        end
        if delta ~= 0 then dirty() end
    end
    lastBalance, character.balance = amount, amount
end

local function itemValue(key)
    local saved = profile.prices[key]
    if saved and saved.price ~= nil then return saved end
    local api = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not api then return end
    local name, _, _, _, _, _, _, _, _, _, price = api(key)
    if stringValue(name) and number(price) and price >= 0 then
        saved = {name=name, price=price}
        profile.prices[key] = saved
        local id = tonumber(key:match("^item:(%d+)"))
        local waiting = id and pendingPrices[id]
        if waiting then
            waiting[key] = nil
            if not next(waiting) then pendingPrices[id] = nil end
        end
        dirty()
        return saved
    end
    local id = tonumber(key:match("^item:(%d+)"))
    if id then
        if not pendingPrices[id] then pendingPrices[id] = {} end
        pendingPrices[id][key] = true
    end
end

local function requestPrices(items)
    for key in pairs(items) do itemValue(key) end
end

function F.refreshPrices(owner, run)
    if owner == character and run.items then requestPrices(run.items) end
end

function F.remaining(record, key)
    local count=(record.items or {})[key] or 0
    return math.max(0,count-((record.removed or {})[key] or 0))
end

function F.adjustLoot(owner,run,key,change)
    if not profile or owner~=character or not run.items or not run.items[key] then return false end
    local count=run.items[key]
    local before=count-F.remaining(run,key)
    local after=math.max(0,math.min(count,before+change))
    if after==before then return false end
    run.removed=run.removed or {}
    run.removed[key]=after>0 and after or nil
    -- A reset during a run gives the session a different loot boundary.
    -- Credit the adjustment only when the entire run is in this session.
    if session and session.started and run.entered and run.entered>=session.started and session.items[key] then
        session.removed=session.removed or {}
        local removed=math.max(0,math.min(session.items[key],(session.removed[key] or 0)+after-before))
        session.removed[key]=removed>0 and removed or nil
    end
    dirty()
    return true
end

function F.valuation(owner, items, removed)
    local total, missing = 0, 0
    local prices = owner.farming and owner.farming.prices or {}
    for key, count in pairs(items or {}) do
        local remaining=math.max(0,count-((removed or {})[key] or 0))
        local item = prices[key]
        if item then total = total + item.price * remaining else missing = missing + remaining end
    end
    return total, missing
end

-- Shards, dust and essences made from this record's own loot. Vendors pay one
-- copper for them, so they count at auction price less the 5% cut.
local auctionPrice
function F.madeValue(record)
    local total = 0
    for id, made in pairs(record and record.made or {}) do
        -- Made before the auction price was known.
        local price = made.unpriced and auctionPrice(id)
        if price then made.value, made.unpriced = made.value+(price-1)*made.unpriced, nil end
        total = total+(made.value or 0)
    end
    return total
end

function F.estimate(owner, run)
    local value, missing = F.valuation(owner, run.items,run.removed)
    return run.raw + value + F.madeValue(run) - run.repairs, missing
end

-- Total, coins, loot at vendor value, unpriced items and disenchants of a run.
function F.worth(run)
    if not character or not run then return end
    local total, missing = F.estimate(character, run)
    local made = F.madeValue(run)
    return total, run.raw, total-run.raw+run.repairs-made, missing, made
end

local function summary(run)
    if F.get("summary") and DEFAULT_CHAT_FRAME then
        local estimated, missing = F.estimate(character, run)
        DEFAULT_CHAT_FRAME:AddMessage(("Forever QOL | %s | %s | %s elapsed | %s coin | %s estimated%s"):format(
            run.name, run.cleared and "complete" or "incomplete", SecondsToTime(math.floor(run.seconds)),
            F.cash(run.raw), F.cash(estimated), missing > 0 and " (prices pending)" or ""))
    end
end

local function pause(now, epoch)
    if runStarted then
        trackClock(now)
        current().suspended = epoch
        runStarted = nil
        frame:Hide()
    end
    if worldStarted then
        session.worldSeconds = session.worldSeconds + math.max(0, now-worldStarted)
        worldStarted = nil
    end
end

local function exit(run, epoch, sealed)
    if not run.exited then
        run.exited = epoch
        summary(run)
    end
    run.suspended = nil
    if sealed then run.sealed,run.reentry = true,nil end
    dirty()
end

-- Who else is in the group. Only the latest run remembers its group.
local function mates()
    local list, count = {}, 0
    for i = 1, 4 do
        local guid = UnitGUID("party"..i)
        if stringValue(guid) then list[guid] = true; count = count + 1 end
    end
    return list, count
end

local function remember(run)
    run.party = run.party or {}
    local size = 0
    for _ in pairs(run.party) do size = size + 1 end
    for guid in pairs((mates())) do
        if not run.party[guid] and size < 12 then run.party[guid] = true; size = size + 1 end
    end
end

local function start(name, map, difficulty, epoch)
    if profile.runs[1] then profile.runs[1].party = nil end
    profile.nextID = profile.nextID + 1
    local run = {uid=profile.nextID, name=name, map=map, difficulty=difficulty, entered=epoch,
        group=IsInGroup() == true, seconds=0, active=0, observed=0, raw=0, repairs=0, items={}, bosses={}}
    table.insert(profile.runs, 1, run)
    return run
end

local function resume(run, now)
    run.exited, run.suspended = nil, nil
    if IsInGroup() == true then run.group = true end
    runStarted, clock, lastActivity = true, now, now
    frame:Show()
    dirty()
end

local function copyTable(from)
    local out = {}
    for key, value in pairs(from or {}) do out[key] = value end
    return out
end

local function copyMade(from)
    local out
    for id, made in pairs(from or {}) do out = out or {}; out[id] = {count=made.count, value=made.value, unpriced=made.unpriced} end
    return out
end

local tallies = {"seconds","active","observed","raw","repairs"}
local clearFields = {"cleared","clearSeconds","clearSource"}
local function snapshot(run, departure, epoch)
    local v = {run=run, departure=departure, entered=epoch, bosses=copyTable(run.bosses),
        items=copyTable(run.items), removed=copyTable(run.removed), made=copyMade(run.made), party=run.party}
    for _, key in ipairs(tallies) do v[key] = run[key] or 0 end
    for _, key in ipairs(clearFields) do v[key] = run[key] end
    return v
end

-- The player walked back into a fresh copy of the dungeon. Close the old run as
-- it was at the door and move everything since then to a run of its own.
local function split(copy)
    local v = visit
    local old = v.run
    if not old or old ~= F.activeRun() then return end
    trackClock(GetTime())
    visit = {}
    local run = start(old.name, old.map, old.difficulty, v.entered)
    run.copy = copy
    for _, key in ipairs(tallies) do
        run[key] = math.max(0, (old[key] or 0) - v[key])
        old[key] = v[key]
    end
    for key, count in pairs(old.items or {}) do
        local extra = count - (v.items[key] or 0)
        if extra > 0 then run.items[key] = extra end
    end
    for key, count in pairs(old.removed or {}) do
        local extra = math.min(count - (v.removed[key] or 0), run.items[key] or 0)
        if extra > 0 then run.removed = run.removed or {}; run.removed[key] = extra end
    end
    for key, kill in pairs(old.bosses or {}) do
        if not v.bosses[key] then
            run.bosses[key] = {name=kill.name, at=kill.at, seconds=math.max(0, (kill.seconds or 0) - v.seconds)}
        end
    end
    for id, made in pairs(old.made or {}) do
        local was = v.made and v.made[id] or {count=0, value=0}
        if made.count > was.count then
            run.made = run.made or {}
            run.made[id] = {count=made.count-was.count, value=made.value-was.value, unpriced=made.unpriced}
        end
    end
    old.made = v.made
    old.items, old.bosses = v.items, v.bosses
    old.removed = next(v.removed) and v.removed or nil
    for _, key in ipairs(clearFields) do old[key] = v[key] end
    old.exited, old.sealed, old.suspended, old.reentry = v.departure, true, nil, nil
    for _, tracked in pairs(observedLoot) do
        if tracked and tracked.run == old then tracked.run = run end
    end
    automaticClear(run)
    dirty()
    if F.onNewCopy then F.onNewCopy(run) end
end

-- Walking in with a group that shares nobody with the last one is a new run. Who
-- leads a new group may still own the old copy, so that needs a finished dungeon.
local function regroup(entered)
    local run = F.activeRun()
    if not run or visit.run ~= run or visit.entered ~= entered or visit.settled then return end
    local list, count = mates()
    if count == 0 then return end
    visit.settled = true
    local before = visit.party
    if not visit.known and before and next(before) then
        local shared
        for guid in pairs(list) do if before[guid] then shared = true end end
        local leads = UnitIsGroupLeader and UnitIsGroupLeader("player")
        if not shared and (run.cleared or public(leads) and leads == false) then
            split()
            visit.known = true
            run = F.activeRun()
        end
    end
    if run then remember(run) end
end

-- Started by hand, for when nothing gave the new copy away.
function F.newRun()
    local run = F.activeRun()
    if not run then return false end
    if visit.run ~= run then
        trackClock(GetTime())
        visit = snapshot(run, time(), time())
    end
    split()
    visit.known = true
    if F.activeRun() then remember(F.activeRun()) end
    return true
end

-- Creature IDs name the copy of the dungeon they live in. A different copy after
-- walking back in means it was reset, whoever reset it.
local function inspect(unit)
    local run = F.activeRun()
    if not run or visit.known then return end
    local guid = UnitGUID(unit)
    local copy
    -- Kept for troubleshooting: can this client read creature IDs in here at all?
    local tally = profile.copyCheck or {}
    profile.copyCheck = tally
    local field = stringValue(guid) and "read" or "hidden"
    tally[field] = (tally[field] or 0) + 1
    if stringValue(guid) then
        local controlled = UnitPlayerControlled and UnitPlayerControlled(unit)
        if public(controlled) and controlled then return end
        local kind, server, map, zone = guid:match("^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-")
        if (kind == "Creature" or kind == "Vehicle") and tonumber(map) == run.map then copy = server..":"..zone end
    end
    if copy then
        if not run.copy then
            run.copy = copy
            -- Learned after walking back in, this does not prove it is the old copy.
            if visit.run then visit.unsure = true else visit.known = true end
        elseif run.copy == copy then
            if not visit.unsure then visit.known = true; return end
        elseif visit.run == run then split(copy); visit.known = true; return end
    end
    -- Without a known copy, a boss that died before the last exit gives it away.
    if visit.run ~= run or not next(visit.bosses) then return end
    local name = UnitName(unit)
    if not stringValue(name) then return end
    local dead = UnitIsDead(unit)
    local hostile = UnitCanAttack("player", unit)
    if not public(dead) or dead or not public(hostile) or not hostile then return end
    for _, kill in pairs(visit.bosses) do
        if type(kill.name) == "string" and kill.name:lower() == name:lower() then
            split(copy)
            visit.known = copy ~= nil
            return
        end
    end
end

local function enter(_, reloading)
    if not profile then init() end
    if not profile then return end
    if not session then
        session = reloading and profile.session or freshSession()
        session = session or freshSession()
        profile.session = session
        requestPrices(session.items)
        requestPrices(session.worldItems)
    end
    local now, epoch = GetTime(), time()
    pause(now, leavingAt or epoch)
    inWorld = now
    -- Loading can briefly report zero even when the last observed balance was positive.
    local openingBalance = GetMoney()
    if number(openingBalance) and openingBalance == 0 and number(character.balance) and character.balance > 0 then
        lastBalance = nil
        C_Timer.After(.5, function()
            if inWorld == now and lastBalance == nil then balance(false) end
        end)
    else
        balance(false)
    end
    local kind, name, map, difficulty = location()
    local run = current()
    local departure = run and (run.exited or run.suspended)
    local expired = departure and epoch - departure >= REENTRY
    if kind == "party" and F.get("track") then
        -- Forever can report a normal dungeon as either 0 or 1 after zoning.
        local sameDifficulty=run and math.max(1,run.difficulty or 0)==math.max(1,difficulty)
        if not run or run.sealed or run.map ~= map or not sameDifficulty or expired then
            if run and not run.sealed then exit(run, departure or leavingAt or epoch, true) end
            run = start(name, map, difficulty, epoch)
            visit = {}
        else visit = snapshot(run, departure or leavingAt or epoch, epoch) end
        resume(run, now)
        requestPrices(run.items)
        -- The names of the group can arrive a little later than the dungeon.
        regroup(epoch)
        for _, delay in ipairs({2,6}) do C_Timer.After(delay, function() regroup(epoch) end) end
        if visit.run ~= run and F.activeRun() == run then
            remember(run)
            C_Timer.After(4, function() if F.activeRun() == run then remember(run) end end)
        end
    elseif kind and run and not run.sealed and not run.exited then
        exit(run, departure or leavingAt or epoch, not F.get("track"))
    end
    leavingAt = nil
    if kind == "none" and F.get("world") then worldStarted = now end
    dirty()
end

local function leave()
    local now = GetTime()
    leavingAt = leavingAt or time()
    pause(now, leavingAt)
    if inWorld then session.seconds = session.seconds + math.max(0, now-inWorld) end
    inWorld, lastBalance, merchant, disenchant = nil, nil, nil, nil
    dirty()
end

function F.set(key, value)
    if not ledger then return end
    if key == "autoSellJunk" then
        if F.get(key) ~= value then ForeverQOLToggleAutoSell() end
    elseif key == "track" then
        if F.get(key) == value then return end
        local run = current()
        local now, epoch = GetTime(), time()
        if not value and run and not run.sealed then
            trackClock(now)
            runStarted = nil
            frame:Hide()
            exit(run, epoch, true)
        end
        ledger.track = value
        local kind, name, map, difficulty = location()
        visit = {}
        if value and inWorld and kind == "party" then resume(start(name, map, difficulty, epoch), now) end
    elseif key == "alts" then
        ledger.alts = value
    else
        local now = GetTime()
        trackClock(now)
        if key == "world" and inWorld then
            if worldStarted then session.worldSeconds = session.worldSeconds + now-worldStarted end
            worldStarted = value and location() == "none" and now or nil
        end
        if key == "idleSeconds" then value = math.max(15, math.min(600, math.floor(tonumber(value) or 90))) end
        ledger.farming.settings[key] = value
        if key == "inactivity" then lastActivity = now end
    end
    dirty()
end

function F.resetSession()
    if not session then return end
    local now = GetTime()
    session = freshSession()
    profile.session = session
    inWorld = inWorld and now
    worldStarted = worldStarted and now
    merchant = nil
    if inWorld then balance(false) end
    dirty()
end

function F.getCashSession()
    if not session then return end
    return session, session.seconds+(inWorld and GetTime()-inWorld or 0)
end

function F.getOverview()
    local cashSession,seconds = F.getCashSession()
    if not cashSession then return end
    local now = GetTime()
    local total = 0
    for _, owner in pairs(ledger.characters) do total = total + (number(owner.balance) and owner.balance or 0) end
    local estimate, missing = F.estimate(character, session)
    local worldValue, worldMissing = F.valuation(character, session.worldItems,session.worldRemoved)
    return character, total, session, estimate, missing, seconds,
        session.worldSeconds+(worldStarted and now-worldStarted or 0), worldValue, worldMissing
end

function F.characters()
    return ledger and ledger.characters or {}
end

function F.timing(run)
    if run == F.activeRun() then trackClock(GetTime()) end
    return run.seconds, run.observed, run.active
end

local function template(value, replacements)
    if type(value) ~= "string" then return end
    local parts, position, index = {"^"}, 1, 0
    while true do
        local first, last, parameter, specifier = value:find("%%(%d*%$?)([sd])", position)
        local literal = value:sub(position, first and first-1 or #value)
        parts[#parts+1] = literal:gsub("(%W)", "%%%1")
        if not first then break end
        index = index + 1
        local field = tonumber(parameter:match("%d+")) or index
        if not replacements[field] then return end
        parts[#parts+1] = replacements[field]
        position = last + 1
    end
    if index == 0 then return end
    parts[#parts+1] = "$"
    return table.concat(parts)
end

local moneyPatterns, lootPatterns, denominations = {}, {}, {}
local resetPattern = template(INSTANCE_RESET_SUCCESS, {"(.+)"})
local function add(list, pattern)
    if pattern then list[#list+1] = pattern end
end

for _, key in ipairs({"YOU_LOOT_MONEY_GUILD", "LOOT_MONEY_SPLIT_GUILD", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT"}) do
    local value = _G[key]
    -- Positional guild formats can reorder the personal and guild amounts.
    add(moneyPatterns, template(value, {"(.+)", ".-"}))
end

local itemLink = "|H(item:%d+[^|]*)|h"
for _, suffix in ipairs({"_PUSHED_SELF", "_SELF"}) do
    add(lootPatterns, template(_G["LOOT_ITEM"..suffix.."_MULTIPLE"], {"(.+)", "(%d+)"}))
    add(lootPatterns, template(_G["LOOT_ITEM"..suffix], {"(.+)"}))
end

local coinTokens = {GOLD=10000, SILVER=100, COPPER=1}
for coin, multiplier in pairs(coinTokens) do
    local formats = {}
    for _, key in ipairs({coin.."_AMOUNT", coin.."_AMOUNT_SYMBOL"}) do
        local formatText = _G[key]
        if type(formatText) == "string" then
            formats[#formats+1] = formatText:gsub("|4([^:;]+):[^;]+;", "%1")
            formats[#formats+1] = formatText:gsub("|4[^:;]+:([^;]+);", "%1")
        end
    end
    local patterns = {"(%d+)%s*{coin"..coin:lower().."}"}
    for _, formatText in ipairs(formats) do
        local pattern = template(formatText:lower(), {"(%d+)"})
        if pattern then patterns[#patterns+1] = pattern:sub(2, -2) end
    end
    denominations[#denominations+1] = {patterns=patterns, multiplier=multiplier}
end

local function lootedMoney(message)
    if not stringValue(message) then return end
    local amount
    for _, pattern in ipairs(moneyPatterns) do
        amount = message:match(pattern)
        if amount then break end
    end
    if not amount then return end
    amount = amount:lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\194\160", " ")
    amount = amount:gsub("|[ta]([^|]+)|[ta]", function(icon)
        for coin in pairs(coinTokens) do
            local name = coin:lower()
            if icon:find("ui%-"..name.."icon") or icon:find("coin%-"..name) then return "{coin"..name.."}" end
        end
        return ""
    end)
    local total = 0
    for _, row in ipairs(denominations) do
        for _, pattern in ipairs(row.patterns) do
            local parsed = amount:match(pattern)
            if parsed then total = total + tonumber(parsed) * row.multiplier; break end
        end
    end
    return total > 0 and total or nil
end

local function addItem(items, key, count)
    items[key] = (items[key] or 0) + count
end

-- Read bags only around a player disenchant. A confirmed cast and one
-- unambiguous inventory loss are both required before adjusting a run.
local function bagCounts()
    local api=C_Container
    if not api or not api.GetContainerNumSlots or not api.GetContainerItemInfo then return end
    local counts={}
    local function scan(bag)
        local slots=api.GetContainerNumSlots(bag)
        if not number(slots) then return false end
        for slot=1,slots do
            local info=api.GetContainerItemInfo(bag,slot)
            if not public(info) then return false end
            if info then
                if not number(info.itemID) or not number(info.stackCount) then return false end
                addItem(counts,info.itemID,info.stackCount)
            end
        end
        return true
    end
    for bag=0,NUM_BAG_SLOTS or 4 do if not scan(bag) then return end end
    local reagentBag=Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagentBag and reagentBag>(NUM_BAG_SLOTS or 4) and not scan(reagentBag) then return end
    return counts
end

-- Materials from disenchanting, by item ID.
local materials = {}
for _, id in ipairs({10940,11083,11137,11176,16204,10938,10939,10998,11082,11134,11135,11174,11175,16202,16203,
    10978,11084,11138,11139,11177,11178,14343,14344,20725}) do materials[id] = true end

auctionPrice=function(id)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api or type(api.GetAuctionPriceByItemID) ~= "function" then return end
    local ok, price = pcall(api.GetAuctionPriceByItemID, "ForeverQOL", id)
    return ok and number(price) and price > 0 and math.floor(price*.95) or nil
end

-- Which run paid for each recent disenchant. run is false for a world drop.
local broken = {}
local function noteBroken(cast, run)
    table.insert(broken, 1, {at=cast.at or GetTime(), run=run})
    broken[6] = nil
end

local function creditMade(run, id, count)
    local price = auctionPrice(id)
    local each = price or 1
    local records = {}
    if run then records[1] = run end
    if session and (not run or run.entered and run.entered >= session.started) then records[#records+1] = session end
    for _, record in ipairs(records) do
        record.made = record.made or {}
        local made = record.made[id] or {count=0, value=0}
        record.made[id] = made
        made.count, made.value = made.count+count, made.value+each*count
        if not price then made.unpriced = (made.unpriced or 0)+count end
    end
    dirty()
end

-- Bags with loot from several runs: use the newest run that still has the item.
local function runWith(id)
    local now = time()
    for i = 1, math.min(#profile.runs, 8) do
        local run = profile.runs[i]
        if not run.exited or now-run.exited < 6*3600 then
            for key in pairs(run.items or {}) do
                if tonumber(key:match("^item:(%d+)")) == id and F.remaining(run,key) > 0 then return run, key end
            end
        end
    end
end

local function finishDisenchant(cast,final)
    if disenchant~=cast or not cast.succeeded then return end
    local after=bagCounts()
    local lost
    if after then
        for id,count in pairs(cast.before) do
            local delta=count-(after[id] or 0)
            if delta>0 then
                if lost or delta~=1 then disenchant=nil; return end
                lost=id
            end
        end
    end
    if not lost then if final then disenchant=nil end; return end
    disenchant=nil
    local tracked=observedLoot[lost]
    local run,itemKey
    if tracked and tracked.run and F.remaining(tracked.run,tracked.key)>0 then run,itemKey=tracked.run,tracked.key
    elseif not tracked or tracked.run then run,itemKey=runWith(lost) end
    if run then
        F.adjustLoot(character,run,itemKey,1)
        noteBroken(cast,run)
    elseif tracked and tracked.session==session then
        local key=tracked.key
        local count=session.worldItems[key] or 0
        local removed=(session.worldRemoved or {})[key] or 0
        if count-removed==cast.before[lost] then
            session.worldRemoved=session.worldRemoved or {}
            session.removed=session.removed or {}
            session.worldRemoved[key]=removed+1
            session.removed[key]=(session.removed[key] or 0)+1
            noteBroken(cast,false)
            dirty()
        end
    end
end

local function loot(event, message)
    local run = F.activeRun()
    if not run and not worldStarted then return end
    if event == "CHAT_MSG_MONEY" then
        local amount = lootedMoney(message)
        if not amount then return end
        session.raw = session.raw + amount
        if run then run.raw = run.raw + amount else session.worldRaw = session.worldRaw + amount end
    else
        if not stringValue(message) then return end
        local key, count
        for _, pattern in ipairs(lootPatterns) do
            -- Keep capture order stable on clients with positional placeholders.
            local link, quantity = message:match(pattern)
            if link then
                if quantity and link:match("^%d+$") then link, quantity = quantity, link end
                key = link:match(itemLink)
                if key then
                    count = tonumber(quantity) or 1
                    break
                end
            end
        end
        if not key then return end
        local id=tonumber(key:match("^item:(%d+)"))
        local now=GetTime()
        if id and materials[id] and (disenchant and disenchant.succeeded or broken[1] and now-broken[1].at<=4) then
            -- The bags settle a moment later and tell which run the item came from.
            C_Timer.After(1.8,function()
                local best
                for _,b in ipairs(broken) do
                    if math.abs(b.at-now)<=4 and (not best or math.abs(b.at-now)<math.abs(best.at-now)) then best=b end
                end
                if best then creditMade(best.run or nil,id,count)
                else
                    addItem(session.items,key,count)
                    addItem(run and run.items or session.worldItems,key,count)
                    itemValue(key)
                    dirty()
                end
            end)
            if run then activity() end
            return
        end
        addItem(session.items, key, count)
        addItem(run and run.items or session.worldItems, key, count)
        local prior=id and observedLoot[id]
        if id and prior==nil then
            observedLoot[id]={run=run,session=not run and session or nil,key=key}
        elseif prior and (prior.key~=key or prior.run~=run or (not run and prior.session~=session)) then
            observedLoot[id]=false
        end
        itemValue(key)
    end
    if run then activity() end
    dirty()
end

local function repairQuote()
    if not GetRepairAllCost then return end
    local cost, available = GetRepairAllCost()
    if number(cost) and public(available) and (available or cost == 0) then return cost end
end

local function repairCheck(visit)
    if merchant ~= visit then return end
    visit.scheduled = nil
    local after = repairQuote()
    local cost = visit.quote and after and visit.quote-after
    if cost and cost > 0 and visit.durability and visit.debits == 1 and visit.debit == cost
        and visit.run and visit.run == F.activeRun() then
        session.repairs = session.repairs + cost
        visit.run.repairs = visit.run.repairs + cost
        dirty()
    end
    visit.quote, visit.debits, visit.debit, visit.durability = after, 0, nil, false
end

-- A wallet debit alone is ambiguous. Require a matching drop in the repair quote
-- and a durability update during the same merchant transaction.
local function queueRepair(event)
    local visit = merchant
    if not visit then return end
    if event == "UPDATE_INVENTORY_DURABILITY" then visit.durability = true end
    if not visit.scheduled then
        visit.scheduled = true
        C_Timer.After(.2, function() repairCheck(visit) end)
    end
end

-- Encounter IDs and fallback names from recorded boss events.
local clearRules = {
    [109] = {{3584,"shade of eranikus"}},
    [3001] = {{3498,"titanosaur"},{3499,"ravasaur hunters"},{3500,"thunderhoof"},
        {3501,"venomridge"},{3507,"direhorn matriarch"},{3503,"cinder"},
        {3597,"snowtalon"},{3505,"bolt"},{3600,"vitrix"},{3502,"nanaya"}},
    [230] = {{2790,"emperor dagran thaurissan"}},
    [349] = {{422,"noxxion"},{423,"razorlash"},{424,"lord vyletongue"},{425,"celebras the cursed"},
        {426,"landslide"},{427,"tinkerer gizlock"},{428,"rotgrip"},{429,"princess theradras"}},
    [34] = {{2756,"targorr the dread"}, {2757,"kam deepfury"}, {2758,"hamhock"},
        {2759,"dextren ward"}, {2760,"bazil thredd"}},
    [2998] = {{3480,"saltspine"}, {3481,"shadetooth"}, {3482,"relic guardian"}},
    [3065] = {{3493,"faldrim anvilmar"}, {3494,"plunder"}, {3495,"infurnus"}, {3496,"durgen dirgehammer"}},
    [389] = {{2732,"oggleflint"}, {2733,"taragaman the hungerer"}, {2734,"jergosh the invoker"}, {2735,"bazzalan"}},
}
-- These dungeons end with one boss. Optional bosses do not hold back completion,
-- and any wing's last boss finishes a visit to a winged dungeon.
-- Classic and Forever encounter IDs differ, so list both with the name.
local finalBosses = {
    [33] = {471,2755,"archmage arugal"},
    [36] = {167,2747,"edwin vancleef"},
    [43] = {592,"mutanus the devourer"},
    [47] = {443,2778,"charlga razorflank"},
    [48] = {226,2767,2910,"aku'mai"},
    [70] = {554,"archaedas"},
    [90] = {382,2772,"mekgineer thermaplugg"},
    [129] = {437,2785,"amnennar the coldbringer"},
    [189] = {445,2779,447,448,450,"bloodmage thalnos","arcanist doan","herod","high inquisitor whitemane"},
    [209] = {600,"chief ukorz sandscalp"},
    [229] = {275,280,3069,"overlord wyrmthalak","general drakkisath"},
    [289] = {2801,"darkmaster gandling"},
    [329] = {478,484,"balnazzar","baron rivendare"},
    [2959] = {3303,"shade of the archmage"},
    [429] = {346,361,368,"alzzin the wildshaper","prince tortheldrin","king gordok"},
}

local function finalKill(run)
    local wanted = {}
    for _,key in ipairs(finalBosses[run.map] or {}) do wanted[key] = true end
    local first
    for key,kill in pairs(run.bosses) do
        if (wanted[key] or type(kill.name)=="string" and wanted[kill.name:lower()])
            and number(kill.seconds) and number(kill.at) and (not first or kill.seconds<first.seconds) then first = kill end
    end
    return first
end

automaticClear=function(run)
    if run.cleared then return end
    local last = finalBosses[run.map] and finalKill(run)
    if last then
        run.cleared, run.clearSeconds, run.clearSource = last.at, last.seconds, "final boss"
        return
    end
    local rules = clearRules[run.map]
    if not rules or run.cleared then return end
    local latest
    for _, boss in ipairs(rules) do
        local kill = run.bosses[boss[1]] or run.bosses[boss[2]]
        if not kill or not number(kill.seconds) or not number(kill.at) then return end
        if not latest or kill.seconds > latest.seconds then latest = kill end
    end
    run.cleared, run.clearSeconds, run.clearSource = latest.at, latest.seconds, run.map==230 and "Emperor kill" or run.map==109 and "Shade of Eranikus kill" or "boss events"
end

-- Repair the old normal-difficulty split only when consecutive records supply
-- a full set of distinct bosses. Retain the original records inside the run.
repairDungeon=function(runs,map)
    local i=1
    while i<=#runs do
        local last=runs[i]
        if last.map==map and last.exited and not last.cleared then
            local oldest=i
            local kills={}
            for key in pairs(last.bosses or {}) do kills[key]=true end
            local standalone=map==349 and true
            for _,rule in ipairs(clearRules[map]) do if not kills[rule[1]] then standalone=false end end
            while not standalone and oldest<#runs do
                local prev,newer=runs[oldest+1],runs[oldest]
                if prev.map~=map or not prev.exited or prev.cleared or not prev.sealed
                    or prev.group~=last.group or prev.archived~=last.archived
                    or (prev.difficulty or 0)>1 or (newer.difficulty or 0)>1 or prev.difficulty==newer.difficulty
                    or newer.entered<prev.exited or newer.entered-prev.exited>=(map==230 and 300 or REENTRY) then break end
                if map==230 and (not kills[2790] or prev.bosses[2790] or prev.bosses["emperor dagran thaurissan"]) then break end
                if map==349 and not next(prev.bosses or {}) and ((prev.seconds or 0)>60 or newer.entered-prev.exited>60) then break end
                local repeated=false
                for key in pairs(prev.bosses or {}) do if kills[key] then repeated=true end end
                if repeated then break end
                for key in pairs(prev.bosses or {}) do kills[key]=true end
                oldest=oldest+1
            end
            local full=oldest>i
            for _,rule in ipairs(clearRules[map]) do if not kills[rule[1]] then full=false end end
            if full then
                local merged={segments={},items={},removed={},bosses={},seconds=0,active=0,observed=0,raw=0,repairs=0}
                for _,key in ipairs({"uid","name","map","exited","sealed","group","archived"}) do merged[key]=last[key] end
                merged.entered,merged.difficulty=runs[oldest].entered,1
                for n=oldest,i,-1 do
                    local part=table.remove(runs,n)
                    merged.segments[#merged.segments+1]=part
                    for key,kill in pairs(part.bosses or {}) do
                        merged.bosses[key]={name=kill.name,at=kill.at,seconds=merged.seconds+kill.seconds}
                    end
                    for _,key in ipairs({"seconds","active","observed","raw","repairs"}) do
                        merged[key]=merged[key]+(part[key] or 0)
                    end
                    for _,field in ipairs({"items","removed"}) do
                        for key,count in pairs(part[field] or {}) do merged[field][key]=(merged[field][key] or 0)+count end
                    end
                end
                automaticClear(merged)
                table.insert(runs,i,merged)
            else
                automaticClear(last)
            end
        end
        i=i+1
    end
end

function F.markClear(source)
    local run = F.activeRun()
    if not run or run.cleared then return end
    activity()
    run.cleared, run.clearSeconds, run.clearSource = time(), run.seconds, source or "manual"
    dirty()
end

-- Correct a finished visit by hand. Automatic clears keep their boss evidence.
function F.setCompleted(run, value)
    if not run or not run.exited then return end
    if value and not run.cleared then
        run.cleared, run.clearSeconds, run.clearSource = run.exited, run.seconds, "manual"
    elseif not value and run.cleared and run.clearSource == "manual" then
        run.cleared, run.clearSeconds, run.clearSource = nil, nil, nil
    else return end
    dirty()
end

local function boss(id, name)
    local run = F.activeRun()
    if not run then return end
    name = stringValue(name) and name ~= "" and name or nil
    id = number(id) and id > 0 and id or nil
    if not id and not name then return end
    local key = id or name:lower()
    if name then
        for _, rule in ipairs(clearRules[run.map] or {}) do
            if name:lower() == rule[2] then key = rule[1]; break end
        end
    end
    -- The same boss cannot die twice in one copy.
    if visit.run == run and not visit.known and visit.bosses[key] then
        split()
        run = F.activeRun()
    end
    activity()
    local kill = {name=name or ("Encounter "..id), at=time(), seconds=run.seconds}
    run.bosses[key] = run.bosses[key] or kill
    automaticClear(run)
    dirty()
end

local elapsed = 0
frame:SetScript("OnUpdate", function(_, dt)
    if not runStarted then return end
    elapsed = elapsed + dt
    if elapsed >= 2 then elapsed = 0; trackClock(GetTime()) end
end)

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then init(); return end
    if event == "PLAYER_ENTERING_WORLD" then
        enter(...)
        return
    end
    if not profile or not session then return end
    if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then leave(); return end
    if event == "GET_ITEM_INFO_RECEIVED" then
        local id, success = ...
        if number(id) and public(success) and success then
            local waiting = pendingPrices[id]
            if waiting then
                for key in pairs(waiting) do itemValue(key) end
            end
        end
        return
    end
    if not inWorld then return end
    if event == "PLAYER_MONEY" then
        balance(true)
        queueRepair(event)
    elseif event == "MERCHANT_SHOW" then
        balance(true)
        local run = F.activeRun()
        if run then merchant = {quote=repairQuote(), debits=0, run=run} else merchant = nil end
    elseif event == "MERCHANT_CLOSED" then
        balance(true)
        merchant = nil
    elseif event == "UPDATE_INVENTORY_DURABILITY" or event == "MERCHANT_UPDATE" then
        queueRepair(event)
    elseif event == "CHAT_MSG_MONEY" or event == "CHAT_MSG_LOOT" then
        loot(event, ...)
    elseif event == "CHAT_MSG_SYSTEM" then
        local run, message = current(), ...
        if not run or run.sealed or not run.exited or not resetPattern or not stringValue(message) then return end
        local name = message:match(resetPattern)
        if name and name:lower() == run.name:lower() then exit(run,run.exited,true) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        local run = F.activeRun()
        if run and IsInGroup() == true then
            if not run.group then run.group = true; dirty() end
            if visit.run ~= run or visit.settled then remember(run) end
        end
    elseif event == "UNIT_SPELLCAST_SENT" then
        local unit, _, guid, id = ...
        if stringValue(unit) and unit=="player" and number(id) and id==DISENCHANT_SPELL then
            if disenchant and disenchant.succeeded then finishDisenchant(disenchant,true) end
            local before=next(observedLoot) and bagCounts()
            disenchant=before and {guid=stringValue(guid) and guid or nil,before=before,started=GetTime()} or nil
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, guid, id = ...
        local cast=disenchant
        if cast and not cast.succeeded and GetTime()-cast.started<=12 and number(id) and id==DISENCHANT_SPELL
            and (not cast.guid or not stringValue(guid) or guid==cast.guid) then
            cast.succeeded,cast.at=true,GetTime()
            for _, delay in ipairs({.15,.6,1.5}) do
                C_Timer.After(delay,function() finishDisenchant(cast,delay==1.5) end)
            end
        end
        -- A spell-cast GUID can change on every cast in the same instance.
        if F.activeRun() then activity() end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        if F.activeRun() then activity() end
    elseif event == "PLAYER_TARGET_CHANGED" then inspect("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then inspect("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local unit = ...
        if stringValue(unit) then inspect(unit) end
    elseif event == "BOSS_KILL" then
        boss(...)
    elseif event == "ENCOUNTER_END" then
        local id, name, _, _, success = ...
        if public(success) and success == 1 then boss(id, name) end
    end
end)

for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "PLAYER_MONEY", "CHAT_MSG_MONEY", "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "BOSS_KILL", "ENCOUNTER_END", "GET_ITEM_INFO_RECEIVED",
    "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED",
    "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE", "UPDATE_INVENTORY_DURABILITY"}) do
    frame:RegisterEvent(event)
end
frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
frame:RegisterEvent("UNIT_SPELLCAST_SENT")

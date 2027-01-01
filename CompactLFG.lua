-- Standalone presentation of public LFG results. Never writes to native rows,
-- providers, selection state or methods, and never calls native refresh methods.
local _,ns=...
local watcher=CreateFrame("Frame")
local nativeBrowseTest=false
local db,controls,view,scroll,body,status,modeButton,invite,message
local rows,listed={},{}
local selectedID
local spamBox
local filterStrip
local playerClasses={"DRUID","HUNTER","MAGE","PALADIN","PRIEST","ROGUE","SHAMAN","WARLOCK","WARRIOR"}
local searchFailed
local searchInFlight,searchTimedOut
local cache,job={},nil
local activityCache={}
local dungeonZones={
    ["Alcaz Prison"]="Dustwallow Marsh",
    ["Barrow Deeps"]="Mount Hyjal",
    ["Blackfathom Deeps"]="Ashenvale",
    ["Blackmaw Hold"]="Azshara",
    ["Blackrock Depths"]="Searing Gorge",
    ["City of Dalaran"]="Alterac Mountains",
    ["Dire Maul: East"]="Feralas",
    ["Dire Maul: North"]="Feralas",
    ["Dire Maul: West"]="Feralas",
    ["Excavation Site: Wetlands"]="Wetlands",
    ["Gnomeregan"]="Dun Morogh",
    ["Hall of Thanes"]="Ironforge",
    ["Hyjal Summit"]="Mount Hyjal",
    ["Krol'dok Stronghold"]="Riverglades",
    ["Lower Blackrock Spire"]="Searing Gorge",
    ["Maraudon"]="Desolace",
    ["Onyxia's Lair"]="Dustwallow Marsh",
    ["Ragefire Chasm"]="Orgrimmar",
    ["Razorfen Downs"]="The Barrens",
    ["Razorfen Kraul"]="The Barrens",
    ["Ruins of Lordaeron"]="Undercity",
    ["Scarlet Monastery: Armory"]="Tirisfal Glades",
    ["Scarlet Monastery: Cathedral"]="Tirisfal Glades",
    ["Scarlet Monastery: Graveyard"]="Tirisfal Glades",
    ["Scarlet Monastery: Library"]="Tirisfal Glades",
    ["Scholomance"]="Western Plaguelands",
    ["Shadowfang Keep"]="Silverpine Forest",
    ["Shaper's Terrace"]="Un'Goro Crater",
    ["Stratholme"]="Eastern Plaguelands",
    ["The Deadmines"]="Westfall",
    ["The Drowned City"]="Stranglethorn Vale",
    ["The Stockade"]="Stormwind City",
    ["The Temple of Atal'Hakkar"]="Swamp of Sorrows",
    ["Uldaman"]="Badlands",
    ["Upper Blackrock Spire"]="Searing Gorge",
    ["Wailing Caverns"]="The Barrens",
    ["Zul'Farrak"]="Tanaris",
}
-- Who is already at the dungeon. A dungeon can be reached from more than one
-- zone, and a zone name the list does not know is never called wrong.
local near={}
do
    local rock={"Burning Steppes","Blackrock Mountain","Blackrock Spire","Badlands","Redridge Mountains"}
    local also={
        ["Blackrock Depths"]=rock,["Lower Blackrock Spire"]=rock,["Upper Blackrock Spire"]=rock,
        ["Scholomance"]={"Caer Darrow","Eastern Plaguelands"},
        ["Stratholme"]={"Western Plaguelands"},
        ["Zul'Farrak"]={"Un'Goro Crater","Thousand Needles"},
        ["The Temple of Atal'Hakkar"]={"Sunken Temple","Blasted Lands","Deadwind Pass"},
        ["Dire Maul"]={"Thousand Needles","Desolace"},
        ["Maraudon"]={"Feralas","Stonetalon Mountains"},
        ["Uldaman"]={"Loch Modan","Searing Gorge"},
        ["Scarlet Monastery"]={"Undercity","Silverpine Forest","Western Plaguelands"},
        ["The Stockade"]={"Stormwind","Stormwind Stockade"},
        ["Ruins of Lordaeron"]={"Tirisfal Glades"},
    }
    local known={}
    for zone in ("Alterac Mountains,Arathi Highlands,Badlands,Blasted Lands,Burning Steppes,Deadwind Pass,Dun Morogh,Duskwood,"
        .."Eastern Plaguelands,Elwynn Forest,Hillsbrad Foothills,Ironforge,Loch Modan,Redridge Mountains,Searing Gorge,"
        .."Silverpine Forest,Stormwind City,Stormwind,Stranglethorn Vale,Swamp of Sorrows,The Hinterlands,Tirisfal Glades,Undercity,"
        .."Western Plaguelands,Westfall,Wetlands,Ashenvale,Azshara,Darkshore,Darnassus,Desolace,Durotar,Dustwallow Marsh,"
        .."Felwood,Feralas,Moonglade,Mulgore,Orgrimmar,Silithus,Stonetalon Mountains,Tanaris,Teldrassil,The Barrens,"
        .."Thousand Needles,Thunder Bluff,Un'Goro Crater,Winterspring,Mount Hyjal,Riverglades,"
        .."Blackrock Mountain,Blackrock Spire,Warsong Gulch,Arathi Basin,Alterac Valley"):gmatch("[^,]+") do known[zone]=true end
    -- "Stratholme (Main Gate)", "Dire Maul: East" and "Scarlet Monastery - Library"
    -- are parts of one building.
    local function building(name)
        return name:match("^(.-)%s*:%s") or name:match("^(.-)%s+%-%s") or name:match("^(.-)%s*%(") or name
    end
    local buildings={}
    for name,zone in pairs(dungeonZones) do
        buildings[building(name)]=zone
        known[name]=true; known[building(name)]=true; known[zone]=true
    end
    function near.zone(name) return dungeonZones[name] or buildings[building(name)] end
    local english=GetLocale and (GetLocale()=="enUS" or GetLocale()=="enGB")
    -- true: there, false: somewhere else, nil: cannot tell.
    local function at(name,location)
        local zone=near.zone(name)
        if location==name or location==building(name) then return true end
        if not zone then return end
        if location==zone then return true end
        for _,other in ipairs(also[name] or also[building(name)] or {}) do if location==other then return true end end
        if known[location] then return false end
    end
    -- Judged by the dungeons picked in the search, or by everything the
    -- listing is queued for when none is picked.
    function near.judge(item,picked)
        if not english or item.own or not item.location or db.markZone==false then return end
        local names={}
        for _,id in ipairs(picked or {}) do
            local activity=item.activityIDs and item.activityIDs[id] and activityCache[id]
            if activity then names[#names+1]=activity.name end
        end
        if #names==0 then names=item.activities or names end
        local answer
        for _,name in ipairs(names) do
            local there=at(name,item.location)
            if there then return true end
            if there==nil then answer="unknown" elseif answer==nil then answer=false end
        end
        if answer==false then return false end
    end
    near.colours={[true]={.35,.90,.45},[false]={1,.30,.27}}
    near.codes={[true]="ff59e673",[false]="ffff5c54"}
    function near.rank(item) return item.there==true and 1 or item.there==nil and 2 or 3 end
    function near.paint(item,words)
        local code=item.there~=nil and near.codes[item.there]
        return code and ("|c"..code..words.."|r") or words
    end
end
local needsRefresh=true
local displayRows={}
local drawing=false
local contentHeight=1
local metrics={passes=0,reads=0,memberReads=0,draws=0,maxSlice=0}
local function clock() return debugprofilestop and debugprofilestop() or 0 end
-- What happens to listings between two searches. known: the last readable copy
-- of each. gone: rows that turned grey and leave at their time. touched: changed
-- since the last drawing. unread: to be tried again, with the number of tries.
local life={known={},gone={},touched={},unread={},tries={},why={},stay=3}
local function invalidate(full,id)
    if full then cache={}; activityCache={} elseif id then cache[id]=nil; life.touched[id]=true end
    job=nil; needsRefresh=true
end
-- Another search: nothing of the previous one counts any more.
local function startOver()
    life.known,life.gone,life.touched,life.unread,life.tries,life.why={},{},{},{},{},{}
    life.fresh=true
    life.fadeAt,life.retryAt=nil,nil
    invalidate(true)
end
local function onBrowseOpen()
    db.upperOtherCollapsed=true
    startOver()
end
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function kind(v,t) return public(v) and type(v)==t end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local function text(v) if kind(v,"string") then return v end end
local function playerZone(member)
    local zone=text(member.zoneName) or text(member.areaName)
    if zone and zone~="" then return zone end
    if kind(member.areaID,"number") and member.areaID>0 then
        return text(read(C_Map and C_Map.GetAreaInfo,member.areaID))
    end
end
local function yes(v) return public(v) and (v==true or v==1) end
-- These classes only ever fill a DPS slot. Role choices are shared by every
-- character, so a DPS-only class keeps its own switch instead of inheriting
-- (or overwriting) the role picked on a tank or healer.
local dpsClasses={HUNTER=true,ROGUE=true,MAGE=true,WARLOCK=true}
local function dpsOnly()
    local _,class=UnitClass("player")
    return dpsClasses[class]==true
end
-- True means the role is still wanted, false means you bring it.
local function wants(key)
    if dpsOnly() then return key~="dps" or db.dpsOnlyOff==true end
    return db[key]
end
local function unrestrictedRoles()
    local tank,healer,dps=wants("tank"),wants("healer"),wants("dps")
    return (tank and healer and dps) or not (tank or healer or dps)
end
local salePhrases={
    "wts","w t s","want to sell","selling","for sale","sell runs","sell boosts",
    "boost service","boosting service","summon service","summoning service",
    "paid boost","paid carry","paid runs","boost for gold","carry for gold",
    "whisper for price","whisper for prices","w for price","gold per run",
}
local function sellingListing(title,note,playstyle)
    -- The client can display a note whose actual words are unavailable to Lua.
    if playstyle and playstyle:lower()=="carry offered" then return true end
    local words=" "..((title or "").." "..(note or "")):lower():gsub("[^%w]+"," ").." "
    for _,phrase in ipairs(salePhrases) do
        if words:find(" "..phrase.." ",1,true) then return true end
    end
    if words:match("%d+%s*g%s+per%s+run ") or words:match("%d+%s*g%s+run ") then return true end
    local lootRun=words:match(" loot runs? ")
    local contact=words:match(" w info ") or words:match(" whisper for info ") or words:match(" dm for info ")
    return lootRun and contact
end
-- The client draws listing notes but never tells addons what they say, so the
-- phrases above only catch the few texts that stay readable. Sellers also
-- advertise in chat, which is readable: remember who offers a service there.
local offers={"wts","w t s","sell","sells","selling","for sale","verkaufe","verkaufen","vk","biete","vends","vendo","vendu"}
local strong={"boost","boosts","boosting","boosted","carry","carries","carrying","service","services","summon","summons","summoning","summs","lockout","lockouts"}
local weak={"run","runs","kill","kills","boss","bosses","loot","clear","clears","farm","skip","attunement","dungeon","dungeons","raid"}
local buyers={"wtb","w t b","buying","lf boost","lf boosts","lf carry","lf summon","looking for boost","looking for a boost","need boost","need summon","kaufe","suche","cherche"}
local function has(words,list)
    for _,phrase in ipairs(list) do if words:find(" "..phrase.." ",1,true) then return true end end
end
local function serviceAdvert(message)
    -- Linked items are what is dropped or traded, not part of the wording.
    local words=message:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[^:]*:",""):gsub("|H.-|h.-|h"," "):gsub("|r","")
    words=" "..words:lower():gsub("[^%w]+"," ").." "
    if has(words,buyers) then return false end
    local service=has(words,strong)
    if has(words,offers) then return service or has(words,weak) or false end
    -- "SM boost 2g each" names a price instead of saying it is for sale.
    return service and (words:find(" %d+ ?g ") or words:find(" %d+ ?gold ") or words:find(" %d+g%d* ")) and true or false
end
-- Chat may join both parts of a name with a dash and append the realm.
local function person(name)
    if not name or name=="" or name:find("|",1,true) then return end
    local first,second=name:lower():match("^([^%s%-]+)[%s%-]+([^%s%-]+)")
    return first and (first.." "..second) or name:lower()
end
ns.serviceAdvert=serviceAdvert
local roleDefs={
    {key="tank",role="TANK",label="Tank",slots=1},
    {key="healer",role="HEALER",label="Healer",slots=1},
    {key="dps",role="DAMAGER",label="DPS",slots=3},
}
local dungeonTargets={
    [5]={TANK=1,HEALER=1,DAMAGER=3},
    [10]={TANK=2,HEALER=2,DAMAGER=6},
}
local function describeGroup(item)
    local r=item.roleCounts
    local targets=dungeonTargets[item.maxPlayers]
    item.targets=targets
    item.standard=targets and r.TANK<=targets.TANK and r.HEALER<=targets.HEALER and r.DAMAGER<=targets.DAMAGER
    local size=item.maxPlayers and (item.members.."/"..item.maxPlayers) or (item.members.." players")
    if item.maxPlayers and item.members>=item.maxPlayers then return size.."  ·  Full" end
    if not item.standard or item.unknownRoles>0 then return size.."  ·  Open roles unconfirmed" end
    local open={}
    for _,def in ipairs(roleDefs) do
        local n=targets[def.role]-r[def.role]
        if n>0 then open[#open+1]=def.label..(n>1 and (" ×"..n) or "") end
    end
    return size.."  ·  Needs "..table.concat(open,", ")
end
local function dungeonLevelColor(level,lo,hi)
    if not kind(level,"number") or level<=0 then return end
    if lo-level>=5 then return "ffff5555" end
    if level<lo then return "ffff9933" end
    if level<=hi then return "ffffdd55" end
    if level<=hi+5 then return "ff66dd66" end
    return "ffaaaaaa"
end

local function result(id)
    if not kind(id,"number") then return nil,true end
    metrics.reads=metrics.reads+1
    local ok,info=pcall(C_LFGList.GetSearchResultInfo,id)
    if not ok or not public(info) then return nil,true end
    if type(info)~="table" then return nil,"missing" end
    if not kind(info.numMembers,"number") or not public(info.hasSelf) or not public(info.isDelisted) then return nil,true end
    if info.isDelisted then return nil,false,info.numMembers end
    if info.numMembers<1 then return nil,true end
    local lister=text(info.leaderName)
    if lister=="" then lister=nil end
    local item={id=id,name=lister or text(info.name),lister=lister,members=info.numMembers,own=yes(info.hasSelf),roles={}}
    item.partyGUID=text(info.partyGUID)
    if item.members==1 then
        metrics.memberReads=metrics.memberReads+1
        local member=read(C_LFGList.GetSearchResultPlayerInfo,id,1)
        if kind(member,"table") then
            item.location=playerZone(member)
            local memberName=text(member.name)
            if memberName and memberName~="" then
                item.name=memberName
                item.lister=item.lister or memberName
            end
            item.class=text(member.classFilename)
            item.spec=text(member.specName)
            if kind(member.level,"number") then item.level=member.level end
            local roles=member.lfgRoles
            if kind(roles,"table") then
                for _,key in ipairs({"tank","healer","dps"}) do item.roles[key]=yes(roles[key]) end
            end
        end
    end
    if kind(info.generalPlaystyle,"number") then item.playstyle=text(read(GetGeneralPlaystyleString,info.generalPlaystyle)) end
    if item.members>1 then
        item.title=text(info.name) or item.name
        if item.title=="" then item.title=item.name end
        item.roster={}
        local counts={TANK=0,HEALER=0,DAMAGER=0}
        local known=0
        for index=1,math.min(item.members,40) do
            metrics.memberReads=metrics.memberReads+1
            local member=read(C_LFGList.GetSearchResultPlayerInfo,id,index)
            if kind(member,"table") then
                local name=text(member.name)
                local role=text(member.assignedRole)
                local leader=yes(member.isLeader) or (name and name==item.name)
                if leader then
                    if name and name~="" then
                        item.lister=item.lister or name
                        item.name=item.lister
                    end
                    item.level=kind(member.level,"number") and member.level or nil
                    item.class=text(member.classFilename)
                    item.location=playerZone(member)
                end
                if role and counts[role] then counts[role]=counts[role]+1; known=known+1 end
                if name then
                    item.roster[#item.roster+1]={name=name,leader=leader,
                        level=kind(member.level,"number") and member.level or nil,
                        class=text(member.className) or text(member.classFilename) or "Unknown",
                        classFilename=text(member.classFilename),role=role or "UNKNOWN"}
                end
            end
        end
        item.roleCounts=counts
        item.unknownRoles=item.members-known
        item.composition=known>0 and (counts.TANK.." Tank  /  "..counts.HEALER.." Healer  /  "..counts.DAMAGER.." DPS") or "Roles unavailable"
        if known<item.members then item.composition=item.composition.."  ("..(item.members-known).." unknown)" end
    end
    if not item.name or item.name=="" then return nil,true end
    local activityIDs=info.activityIDs
    item.activities={}
    if kind(activityIDs,"table") then
        local seen={}
        item.activityIDs=seen
        local uncertainSize=false
        for _,activityID in ipairs(activityIDs) do
            if not kind(activityID,"number") then return nil,true end
            if not seen[activityID] then
                seen[activityID]=true
                local activity=activityCache[activityID]
                if not activity then
                    local data=read(C_LFGList.GetActivityInfoTable,activityID)
                    if kind(data,"table") then
                        local name=text(data.fullName) or text(data.shortName)
                        if name then
                            activity={name=name,maxPlayers=kind(data.maxNumPlayers,"number") and data.maxNumPlayers or nil}
                            if data.categoryID==2 and kind(data.minLevelSuggestion,"number") and kind(data.maxLevelSuggestion,"number")
                                and data.minLevelSuggestion>0 and data.maxLevelSuggestion>=data.minLevelSuggestion then
                                activity.lo,activity.hi=data.minLevelSuggestion,data.maxLevelSuggestion
                            end
                            activityCache[activityID]=activity
                        end
                    end
                end
                item.activities[#item.activities+1]=activity and activity.name or "Dungeon name unavailable"
                if activity and activity.lo then
                    item.activityRanges=item.activityRanges or {}
                    item.activityRanges[activity.name]=activity
                end
                local cap=activity and activity.maxPlayers
                if not cap or cap<=0 or (item.maxPlayers and item.maxPlayers~=cap) then uncertainSize=true
                else item.maxPlayers=cap end
            end
        end
        if uncertainSize then item.maxPlayers=nil end
    end
    if item.members>1 then item.availability=describeGroup(item) end
    if #item.activities>0 then item.activity=table.concat(item.activities," / ") end
    -- Public listing text plus a narrow roster pattern, not a blanket level cut.
    item.note=text(info.comment)
    local sale=sellingListing(text(info.name),item.note,item.playstyle)
    local levelOne,warlock=false,false
    for _,member in ipairs(item.roster or {}) do
        if member.level==1 then levelOne=true end
        if member.classFilename=="WARLOCK" and member.level and member.level>=20 then warlock=true end
    end
    item.spamAdvert=not not (sale or (levelOne and warlock and #item.activities>=2))
    return item,false
end
local function spamKeys(item)
    local author=item.lister
    local leaderKey=author and not author:find("|",1,true) and ("leader:"..author:lower()) or nil
    local partyKey=item.partyGUID and item.partyGUID~="" and ("party:"..item.partyGUID) or nil
    return leaderKey,partyKey
end
-- Each mark hides a player for a day. The fifth mark hides them for good.
local SPAMDAY,SPAMLIMIT=86400,5
local function spamInfo(name,make)
    local who=person(name)
    if not who then return end
    db.spamPlayers=db.spamPlayers or {}
    if make and not db.spamPlayers[who] then db.spamPlayers[who]={n=0,till=0} end
    return db.spamPlayers[who]
end
local function activeSpam(name)
    local info=spamInfo(name)
    return info and info.till>time() or false
end
-- A player you cleared by hand is not hidden because of chat adverts either.
local function clearedSpam(item)
    local info=spamInfo(item.lister)
    return info and info.ok or false
end
local function markedSpam(item)
    if clearedSpam(item) then return false end
    local _,party=spamKeys(item)
    local parties,sellers=db.spamParties or {},db.sellers or {}
    if activeSpam(item.lister) or party and (parties[party] or 0)>time() then return true end
    local who=person(item.lister)
    if who and sellers[who] then return true end
    -- Sellers take turns as leader, so look at the rest of the group too.
    for _,member in ipairs(item.roster or {}) do
        if member.name and (activeSpam(member.name) or sellers[person(member.name) or ""]) then return true end
    end
    return false
end
local function convertSpamMarks()
    local now=time()
    -- Marks from before this rule count as the first one, starting now.
    for key,value in pairs(type(db.spamMarks)=="table" and db.spamMarks or {}) do
        local name=type(key)=="string" and key:match("^leader:(.+)$")
        if name then
            local info=spamInfo(name,true)
            if info and value then info.n,info.till=math.max(1,info.n),now+SPAMDAY elseif info then info.ok=true end
        end
    end
    db.spamMarks=nil
    for party,till in pairs(type(db.spamParties)=="table" and db.spamParties or {}) do
        if type(till)~="number" or till<now then db.spamParties[party]=nil end
    end
end
-- Lit roles (stored as false) are the ones you bring. One tank and one healer
-- fill a dungeon group, while two more DPS always fit beside you.
local function roomForRole(key)
    return key=="dps" or unrestrictedRoles() or wants(key)
end
local function roomForPlayer(roles)
    if not (roles.tank or roles.healer or roles.dps) then return true end
    return roles.tank and roomForRole("tank") or roles.healer and roomForRole("healer") or roles.dps and roomForRole("dps") or false
end
local function matches(item,grouped,upper)
    item.filterNote=nil
    if item.own then return true end
    local hidden=db.hiddenLeaders
    if hidden and (hidden[item.lister] or hidden[item.name]) then return false,"mine" end
    for _,member in ipairs(hidden and next(hidden) and item.roster or {}) do
        if member.name and hidden[member.name] then return false,"mine" end
    end
    if db.hideSummons and (item.spamAdvert and not clearedSpam(item) or markedSpam(item)) then return false,"spam" end
    local outside=(db.minLevel or db.maxLevel) and
        (not item.level or item.level<(db.minLevel or 1) or item.level>(db.maxLevel or 999))
    if item.members>1 then
        if item.maxPlayers and item.members>=item.maxPlayers then return false,"full" end
        local mismatch=false
        if not unrestrictedRoles() and item.targets then
            local needed=0
            for _,def in ipairs(roleDefs) do
                if not wants(def.key) then
                    if item.roleCounts[def.role]>=item.targets[def.role] then mismatch=true end
                    needed=needed+1
                end
            end
            mismatch=mismatch or item.maxPlayers-item.members<needed
        end
        if outside or mismatch then
            -- UBRS role counts are an estimate. Keep alternatives separate
            -- from matches without changing the player's saved filters.
            if not upper then return false,outside and "level" or "role" end
            item.filterNote=outside and (mismatch and "Role + leader level" or "Leader level") or "Role filter"
        end
        return true
    end
    if outside then return false,"level" end
    if db.playerClasses and not db.playerClasses[item.class] then return false,"class" end
    if not roomForPlayer(item.roles) then return false,"role" end
    return true
end
-- Prefer live role assignments. Forever can also expose assigned roles only
-- in the party's own listing, which may arrive in the last result batch.
local function filterRecruits(done)
    if not done.grouped then return end
    local raid=yes(read(IsInRaid))
    local size=read(GetNumGroupMembers)
    if not kind(size,"number") or size<1 then return end
    local counts={TANK=0,HEALER=0,DAMAGER=0}
    for i=1,math.min(size,5) do
        local role=read(UnitGroupRolesAssigned,i==1 and "player" or ("party"..(i-1)))
        if role and counts[role] then counts[role]=counts[role]+1 end
    end
    local known=counts.TANK+counts.HEALER+counts.DAMAGER
    local standardParty=not raid and size<=5
    for _,item in ipairs(done.items) do
        if item.own then
            if item.maxPlayers and item.maxPlayers~=5 then standardParty=false end
            if item.members==size and item.roleCounts and size-(item.unknownRoles or size)>known then counts=item.roleCounts end
            break
        end
    end
    local write=1
    for _,item in ipairs(done.items) do
        local roles=item.roles
        local eligible=size<5 and ((counts.TANK<1 and roles.tank)
            or (counts.HEALER<1 and roles.healer)
            or (counts.DAMAGER<3 and roles.dps)
            or not (roles.tank or roles.healer or roles.dps))
        if item.members>1 then
            local r=item.roleCounts
            eligible=not item.maxPlayers or size+item.members<=item.maxPlayers
            if eligible and standardParty and item.standard then
                eligible=counts.TANK+r.TANK<=item.targets.TANK and counts.HEALER+r.HEALER<=item.targets.HEALER and counts.DAMAGER+r.DAMAGER<=item.targets.DAMAGER
            end
        elseif not standardParty then
            eligible=true
        end
        if item.own or eligible then done.items[write]=item; write=write+1
        else done.hidden.room=(done.hidden.room or 0)+1 end
    end
    for i=#done.items,write,-1 do done.items[i]=nil end
end
-- Build a new snapshot in short batches. Idle ticks and scrolling never query
-- listings; updates invalidate only the changed result. New searches clear all.
local function collect()
    if not job then
        local total,ids=read(C_LFGList.GetFilteredSearchResults)
        if not kind(ids,"table") then return {},0,true end
        local copy,keep={},{}
        for _,id in ipairs(ids) do copy[#copy+1]=id; if kind(id,"number") then keep[id]=true end end
        for id in pairs(cache) do if not keep[id] then cache[id]=nil end end
        for id in pairs(life.known) do if not keep[id] then life.known[id]=nil end end
        job={why={},unread=0,ids=copy,total=kind(total,"number") and total or #copy,index=1,items={},hidden={},grouped=yes(read(IsInGroup))}
        job.activities={}
        for _,id in ipairs(LFGBrowseFrame.ActivityDropdown.selectedValues) do
            job.activities[#job.activities+1]=id
        end
        metrics.passes=metrics.passes+1
    end
    local started=clock()
    local count=0
    while job.index<=#job.ids and count<16 do
        local id=job.ids[job.index]
        if not kind(id,"number") then job.blocked=true; break end
        local saved=cache[id]
        if not saved then
            local item,restricted,size=result(id)
            if item then life.known[id]=item; life.tries[id]=nil
            elseif restricted then
                -- One listing that cannot be read for a moment keeps its last
                -- state and never empties the list. Without an answer it is gone.
                local tries=(life.tries[id] or 0)+1
                life.tries[id]=tries
                if restricted=="missing" and tries>2 then restricted=false
                else
                    item=life.known[id]
                    life.unread[id]=true
                    life.retryAt=life.retryAt or GetTime()+2
                end
            end
            saved={item=item,restricted=restricted and not item,size=size}; cache[id]=saved
            count=count+1
        end
        if saved.restricted then
            job.unread=job.unread+1
            job.hidden.unread=(job.hidden.unread or 0)+1
        elseif not saved.item then job.hidden.gone=(job.hidden.gone or 0)+1 end
        if saved.item then
            local item=saved.item
            item.order=job.index
            local include=#job.activities==0
            for _,activity in ipairs(job.activities) do
                if item.activityIDs and item.activityIDs[activity] then include=true; break end
            end
            if include then
                -- Apply the selected dungeon's capacity even to mixed UBRS/LBRS listings.
                local activity=#job.activities==1 and activityCache[job.activities[1]]
                local upper=activity and activity.name=="Upper Blackrock Spire"
                if upper and item.members>1 and item.maxPlayers~=10 then
                    local copy={}
                    for k,v in pairs(item) do copy[k]=v end
                    item=copy
                    item.maxPlayers=10
                    item.availability=describeGroup(item)
                end
                local ok,why=matches(item,job.grouped,upper)
                if ok then job.items[#job.items+1]=item
                elseif why then job.hidden[why]=(job.hidden[why] or 0)+1; job.why[id]=why end
            else job.hidden.dungeon=(job.hidden.dungeon or 0)+1 end
        end
        job.index=job.index+1
        if clock()-started>=3 then break end
    end
    metrics.maxSlice=math.max(metrics.maxSlice,clock()-started)
    if job.blocked or job.index>#job.ids then
        local done=job; job=nil
        life.why=done.why
        if #done.ids>0 and done.unread==#done.ids then done.blocked=true end
        if not done.blocked then filterRecruits(done) end
        return done.items,done.total,done.blocked,done.hidden
    end
end

local colours={WARRIOR={.78,.61,.43},PALADIN={.96,.55,.73},HUNTER={.67,.83,.45},ROGUE={1,.96,.41},
    PRIEST={1,1,1},SHAMAN={0,.44,.87},MAGE={.25,.78,.92},WARLOCK={.53,.53,.93},DRUID={1,.49,.04}}
-- Addon-owned tooltip with real pixel-aligned columns (not space padding).
local rosterTooltip
local roleLabels={TANK="Tank",HEALER="Healer",DAMAGER="DPS",UNKNOWN="Unknown"}
-- Let the client render its opaque listing-comment handle. Keep formatting
-- characters in ordinary player-entered notes literal.
local function displayNote(note)
    if note:match("^|K[%w]+|k$") then return note end
    return (note:gsub("|","||"))
end
-- "Scarlet Monastery: Armory, Library" instead of repeating the dungeon name.
local function shortActivities(names)
    local order,parts={},{}
    for _,name in ipairs(names or {}) do
        local base,wing=name:match("^(.-)%s+%-%s+(.+)$")
        if not base then base,wing=name:match("^(.-)%s+%((.+)%)$") end
        base=base or name
        if not parts[base] then parts[base]={}; order[#order+1]=base end
        if wing then table.insert(parts[base],wing) end
    end
    for i,base in ipairs(order) do
        if #parts[base]>0 then order[i]=base..": "..table.concat(parts[base],", ") end
    end
    return table.concat(order,"  /  ")
end
local function listingPreview(item)
    local activity=shortActivities(item.activities):gsub("Blackrock Depths","BRD")
    local note=item.note and item.note:match("^%s*(.-)%s*$")
    if note and note~="" then
        if #item.activities>2 then
            activity=item.activities[1]:gsub("Blackrock Depths","BRD").." +"..(#item.activities-1)
        end
        note=displayNote((note:gsub("%s+"," ")))
        return activity~="" and (activity.."  ·  "..note) or note
    end
    if activity=="" and item.members>1 then return item.members.." players" end
    return activity
end
-- Everything under the name, in one text: what the group needs, where the
-- leader is, whether you met, and what it is listed for.
local function detailText(item)
    local words={}
    if item.faded then words[1]="|cffd8d8d8"..item.faded.."|r"
    elseif item.members>1 then
        words[1]="|cfff5cf80"..item.availability..(item.filterNote and ("  |  "..item.filterNote) or "").."|r"
    end
    if item.there~=nil then words[#words+1]=item.faded and item.location or near.paint(item,item.location) end
    if item.diary then words[#words+1]=item.faded and "Crossed paths" or "|cffffd47aCrossed paths|r" end
    if item.preview and item.preview~="" then words[#words+1]=item.preview end
    return (table.concat(words,"  ·  "):gsub("  ·  "," · "))
end
-- Rows that left the list stay for a moment in grey, with the reason.
local function fadeOut(items)
    local now=GetTime()
    local here={}
    for _,item in ipairs(items) do here[item.id]=true; life.gone[item.id]=nil end
    if not life.fresh then
        for id,item in pairs(listed) do
            if not here[id] and not life.gone[id] and not item.own then
                local saved=cache[id]
                local why
                if not saved or not saved.item then
                    local full=saved and saved.size and item.members>1 and item.maxPlayers and saved.size>=item.maxPlayers
                    why=full and "Group is full" or "No longer listed"
                elseif life.touched[id] then
                    local reason=life.why[id]
                    why=reason=="full" and "Group is full" or reason=="role" and (item.members>1 and "Your spot is taken" or "Changed role")
                        or (reason=="level" or reason=="class") and "Outside your filters" or nil
                end
                if why then
                    local copy={}
                    for k,v in pairs(item) do copy[k]=v end
                    copy.faded,copy.till,copy.line=why,now+life.stay,nil
                    life.gone[id]=copy
                end
            end
        end
    end
    life.fresh=nil; life.touched={}; life.fadeAt=nil
    local output={}
    for _,item in ipairs(items) do output[#output+1]=item end
    for id,item in pairs(life.gone) do
        if now>=item.till then life.gone[id]=nil
        else
            output[#output+1]=item
            life.fadeAt=math.min(life.fadeAt or item.till,item.till)
        end
    end
    return output
end
local function showRoster(owner,item)
    if not rosterTooltip then
        local tip=CreateFrame("Frame","ForeverQOLGroupRosterTooltip",UIParent,"BackdropTemplate")
        rosterTooltip=tip; tip.cells={}; tip.columns={}
        tip:SetFrameStrata("TOOLTIP"); tip:SetClampedToScreen(true); tip:EnableMouse(false)
        tip:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
            tile=true,tileSize=16,edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
        ForeverQOLStyleSettingsPanel(tip)
        tip.title=tip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontBody")
        tip.leader=tip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        tip.summary=tip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        tip.activities=tip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
        tip.activities:SetPoint("TOPLEFT",12,-62); tip.activities:SetJustifyH("LEFT"); tip.activities:SetWordWrap(true)
        tip.title:SetPoint("TOPLEFT",12,-10); tip.leader:SetPoint("TOPLEFT",12,-28); tip.summary:SetPoint("TOPLEFT",12,-45)
        for i,label in ipairs({"Name","Level","Class","Role"}) do
            local font=tip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
            font:SetText(label); tip.columns[i]=font
        end
    end
    local tip=rosterTooltip
    tip.owner=owner
    tip.title:SetText(item.title or item.name)
    local leaderColour=colours[item.class] or {1,.82,0}
    tip.title:SetTextColor(leaderColour[1],leaderColour[2],leaderColour[3])
    local levelText = item.level and item.level > 0 and ("  Lvl " .. item.level) or ""
    tip.leader:SetText((item.members>1 and "Leader: " or "Player: ")..item.name..levelText..(item.location and ("  ·  "..near.paint(item,item.location..(item.there==false and " (not there yet)" or ""))) or ""))
    tip.summary:SetText((item.composition or "")..(item.playstyle and ("  ·  "..item.playstyle) or ""))
    local roster=item.roster or {}
    local activities={}
    for i,name in ipairs(item.activities or {}) do
        local zone=near.zone(name)
        activities[i]=zone and (name.."  ·  "..zone) or name
        local range=item.activityRanges and item.activityRanges[name]
        if range then
            local color=dungeonLevelColor(read(UnitLevel,"player"),range.lo,range.hi) or "ffffffff"
            activities[i]=activities[i]..("  |c%s(%d-%d)|r"):format(color,range.lo,range.hi)
        end
    end
    local description=#activities>0 and ("Queued for:\n"..table.concat(activities,"\n")) or "Dungeon names unavailable"
    if item.note and item.note:find("%S") then
        description=description.."\nNote: "..displayNote(item.note)
    end
    if item.diary then description=description.."\n\n|cffffd47aSocial Diary - People you know|r\n"..item.diary end
    tip.activities:SetText(description)
    local widths={110,34,60,48}
    for index,member in ipairs(item.roster or {}) do
        local cells=tip.cells[index]
        if not cells then
            cells={}; tip.cells[index]=cells
            for column=1,4 do
                local font=tip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
                font:SetJustifyH("LEFT"); font:SetWordWrap(false); font:SetMaxLines(1)
                cells[column]=font
            end
        end
        local values={(member.leader and "|A:groupfinder-icon-leader:14:14|a " or "")..member.name,member.level and tostring(member.level) or "?",member.class,roleLabels[member.role] or "Unknown"}
        local colour=colours[member.classFilename] or {1,1,1}
        for column,font in ipairs(cells) do
            font:SetWidth(0); font:SetText(values[column])
            if column==1 or column==3 then font:SetTextColor(colour[1],colour[2],colour[3])
            else font:SetTextColor(.9,.9,.9) end
            local width=font:GetStringWidth()
            if kind(width,"number") then widths[column]=math.max(widths[column],math.min(column==1 and 260 or 150,width)) end
            font:Show()
        end
    end
    local x={12}
    for column=2,4 do x[column]=x[column-1]+widths[column-1]+14 end
    local totalWidth=x[4]+widths[4]+12
    for _,font in ipairs({tip.title,tip.leader,tip.summary,tip.activities}) do
        local width=font:GetStringWidth()
        if kind(width,"number") then totalWidth=math.max(totalWidth,math.min(650,width+24)) end
    end
    tip.activities:SetWidth(totalWidth-24)
    local activityHeight=read(tip.activities.GetStringHeight,tip.activities)
    if not kind(activityHeight,"number") or activityHeight<=0 then activityHeight=math.max(1,#activities+1)*14 end
    local columnsTop=62+activityHeight+8
    for column,font in ipairs(tip.columns) do
        font:ClearAllPoints(); font:SetPoint("TOPLEFT",tip,"TOPLEFT",x[column],-columnsTop)
        if #roster>0 then font:Show() else font:Hide() end
    end
    for index,cells in ipairs(tip.cells) do
        for column,font in ipairs(cells) do
            if index<=#roster then
                font:ClearAllPoints(); font:SetPoint("TOPLEFT",tip,"TOPLEFT",x[column],-columnsTop-18-(index-1)*18)
                font:SetWidth(widths[column]); font:Show()
            else font:Hide() end
        end
    end
    for _,font in ipairs({tip.title,tip.leader,tip.summary,tip.activities}) do font:SetWidth(totalWidth-24) end
    tip:SetSize(totalWidth,columnsTop+(#roster>0 and 24+#roster*18 or 4))
    tip:ClearAllPoints(); tip:SetPoint("TOPLEFT",owner,"TOPRIGHT",8,0); tip:Show()
end
local function hideRoster(owner)
    if rosterTooltip and (not owner or rosterTooltip.owner==owner) then rosterTooltip:Hide() end
end
local refresh
local function canInvite(item)
    if not item or item.own or item.members~=1 or not C_PartyInfo or not C_PartyInfo.InviteUnit then return false end
    local grouped=read(IsInGroup)
    return grouped==false or yes(read(UnitIsGroupLeader,"player")) or yes(read(UnitIsGroupAssistant,"player"))
end
local function currentItem(id,expectedName)
    if not id or not listed[id] then return end
    local item,restricted=result(id)
    if restricted==true then item=life.known[id] end
    -- Revalidate after a menu opens: pooled rows and listing IDs may change.
    if item and item.name==expectedName then return item end
end
-- Session only. Never inspect whisper text, including protected chat strings.
local recent,pending={},{}
local function recipientKey(name)
    if not text(name) or name=="" then return end
    local who,realm=name:match("^([^-]+)%-(.+)$")
    if not who then who=name; realm=text(read(GetNormalizedRealmName)) or text(read(GetRealmName)) or "" end
    return who:lower().."-"..realm:lower():gsub("%s","")
end
function ForeverQOLQuickWhisperText()
    return db and db.quickWhisper or "Hi! Could I join your group please?"
end
local editors={}
local function validWhisper(value)
    return text(value) and value:find("%S") and #value<=240 and not value:find("[%c|]")
end
function ns.bindQuickWhisper(box,feedback)
    box:SetAutoFocus(false)
    box:SetMaxLetters(240)
    local function reset()
        box:SetText(ForeverQOLQuickWhisperText())
        box:SetCursorPosition(0)
        box:ClearFocus()
        feedback()
    end
    local function save()
        if InCombatLockdown() then feedback("Leave combat to save your whisper."); return end
        local value=box:GetText()
        if not validWhisper(value) then
            feedback("Use plain text up to 240 bytes, without links or line breaks.")
            return
        end
        db.quickWhisper=value
        for _,sync in pairs(editors) do sync() end
        feedback("Quick whisper saved.")
    end
    editors[box]=reset
    box:SetScript("OnEnterPressed",save)
    box:SetScript("OnEscapePressed",reset)
    box:HookScript("OnShow",reset)
    box:HookScript("OnHide",reset)
    reset()
    return save
end
local whisperLabel
function ns.updateWhisperLabel()
    if whisperLabel then
        whisperLabel:SetText(db.quickWhisperEnabled==false and "Whisper is off" or "Shift-click sends:")
    end
end
local function buildWhisperBar(parent)
    whisperLabel=parent:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    whisperLabel:SetPoint("BOTTOMLEFT",12,39)
    whisperLabel:SetFontObject("ForeverQOLUIFontSmall"); whisperLabel:SetTextColor(.72,.81,.92)
    ns.updateWhisperLabel()
    local saveButton=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    ForeverQOLStyleSettingsButton(saveButton)
    saveButton:SetSize(60,22)
    saveButton:SetPoint("BOTTOMRIGHT",-8,33)
    saveButton:SetText("Save")
    local box=CreateFrame("EditBox",nil,parent,"InputBoxTemplate")
    box:SetHeight(22)
    box:SetPoint("LEFT",parent,"BOTTOMLEFT",128,44)
    box:SetPoint("RIGHT",saveButton,"LEFT",-12,0)
    local save=ns.bindQuickWhisper(box,function(note)
        if note then DEFAULT_CHAT_FRAME:AddMessage("FQOL: "..note) end
    end)
    saveButton:SetScript("OnClick",save)
    -- Save only lights up when there is something to save.
    local function edited() saveButton:SetEnabled(box:GetText()~=ForeverQOLQuickWhisperText()) end
    box:HookScript("OnTextChanged",edited)
    edited()
    box:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Quick whisper")
        GameTooltip:AddLine(ForeverQOLQuickWhisperText(),1,1,1,true)
        GameTooltip:AddLine("Enter saves. Escape restores the saved message.",1,.82,.38,true)
        GameTooltip:AddLine(db.quickWhisperEnabled==false and "Enable Shift-click whisper in Group Finder settings."
            or "Shift-left-click a group to whisper its leader.",.8,.8,.8,true)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local function whisperState(name,now)
    local key=recipientKey(name)
    if not key then return end
    local sent=recent[key]
    if sent and now-sent<300 then
        local seconds=math.floor(now-sent)
        return ("Whispered %d:%02d"):format(math.floor(seconds/60),seconds%60)
    end
    if pending[key] and now-pending[key]<5 then return "Sending..." end
end
local function paintWhisper(row,now)
    local item=row.item
    local group=item and item.members>1 and not item.own and not item.faded
    local state=group and whisperState(item.lister,now)
    row.whisper:SetShown(not not state)
    if state then row.whisper:SetText(state) end
    if group then
        row.title:SetPoint("TOPRIGHT",-row.edge-(state and 96 or 0),-4)
        if state then row.whisper:ClearAllPoints(); row.whisper:SetPoint("TOPRIGHT",-row.edge,-5) end
    end
end
local function updateWhispers(now)
    for _,row in ipairs(rows) do
        if row:IsShown() then paintWhisper(row,now) end
    end
end
local whispers=CreateFrame("Frame")
whispers:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
whispers:SetScript("OnEvent",function(_,_,_,recipient)
    local key=recipientKey(recipient)
    if not key then return end
    local now=GetTime()
    pending[key]=nil
    recent[key]=now
    updateWhispers(now)
end)
local nextTick=0
whispers:SetScript("OnUpdate",function(_,dt)
    nextTick=nextTick-dt
    if nextTick>0 then return end
    nextTick=1
    if not next(recent) and not next(pending) then return end
    local now=GetTime()
    for key,t in pairs(recent) do if now-t>=300 then recent[key]=nil end end
    for key,t in pairs(pending) do if now-t>=5 then pending[key]=nil end end
    if view and view:IsVisible() then updateWhispers(now) end
end)
local function quickWhisper(row)
    local old=row.item
    if not old or old.members<=1 or old.own or not old.lister or db.quickWhisperEnabled==false then return end
    local item=currentItem(row.resultID,old.name)
    if not item or item.own or item.members<=1 or item.lister~=old.lister
        or (old.partyGUID and old.partyGUID~=item.partyGUID) then
        DEFAULT_CHAT_FRAME:AddMessage("FQOL: Listing changed. Select the group again.")
        return
    end
    local name=item.lister
    local key=recipientKey(name)
    if not key or key==recipientKey(read(UnitName,"player")) then return end
    local now=GetTime()
    if whisperState(name,now) then
        DEFAULT_CHAT_FRAME:AddMessage("FQOL: Already contacted or sending. Use Whisper to follow up.")
        return
    end
    for box in pairs(editors) do
        if box:IsVisible() then
            local draft=box:GetText()
            if not public(draft) or draft~=ForeverQOLQuickWhisperText() then
                DEFAULT_CHAT_FRAME:AddMessage("FQOL: Save your quick whisper or press Escape before sending.")
                return
            end
        end
    end
    local body=ForeverQOLQuickWhisperText()
    if not validWhisper(body) then
        DEFAULT_CHAT_FRAME:AddMessage("FQOL: Set a short plain-text whisper in Group Finder settings.")
        return
    end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    pending[key]=now
    local ok,result=pcall(send,body,"WHISPER",nil,name)
    if not ok or (public(result) and result==false) then
        pending[key]=nil
        DEFAULT_CHAT_FRAME:AddMessage("FQOL: Could not send. Use the Whisper button.")
    end
    paintWhisper(row,now)
end
local function whisperTo(id,name)
    local item=currentItem(id,name)
    if item and not item.own then ForeverQOLChatPrompt("Whisper to "..item.name,"","WHISPER",item.name) end
end
local function inviteTo(id,name)
    local item=currentItem(id,name)
    if canInvite(item) then C_PartyInfo.InviteUnit(item.name) end
end
local function markSpam(item,value)
    local _,party=spamKeys(item)
    local info=spamInfo(item.lister,true)
    if not info and not party then return end
    local name,say=item.lister or item.name,nil
    db.spamParties=db.spamParties or {}
    if value then
        if info then
            info.n,info.till,info.ok=info.n+1,time()+SPAMDAY,nil
            if info.n>=SPAMLIMIT then
                db.hiddenLeaders=db.hiddenLeaders or {}; db.hiddenLeaders[item.lister]=true
                say=name.." marked "..SPAMLIMIT.." times and hidden for good. Restore hidden listers in the Group Finder settings brings everyone back."
            else say=name.." hidden for 24 hours ("..info.n.." of "..SPAMLIMIT..")." end
        end
        if party then db.spamParties[party]=time()+SPAMDAY end
        db.hideSummons=true
        if spamBox then spamBox:SetChecked(true) end
    else
        if info then info.n,info.till,info.ok=math.max(0,info.n-1),0,true end
        if party then db.spamParties[party]=nil end
        say=name.." is no longer hidden as spam."
    end
    if say then DEFAULT_CHAT_FRAME:AddMessage("FQOL: "..say) end
    selectedID=nil
    invalidate(false); refresh()
end
-- Remember who sells services in chat, for two weeks after the last advert.
local chatWatch=CreateFrame("Frame")
for _,event in ipairs({"CHAT_MSG_CHANNEL","CHAT_MSG_SAY","CHAT_MSG_YELL"}) do chatWatch:RegisterEvent(event) end
chatWatch:SetScript("OnEvent",function(_,_,message,sender)
    if not db or db.hideSummons==false then return end
    message,sender=text(message),text(sender)
    if not message or not sender or #message<6 then return end
    local who=person(sender)
    if not who or who==person(text(read(UnitName,"player"))) or not serviceAdvert(message) then return end
    db.sellers=db.sellers or {}
    local now,known=time(),db.sellers[who]
    db.sellers[who]=now
    if known then return end
    local count,oldest,when=0,nil,nil
    for name,at in pairs(db.sellers) do
        if type(at)~="number" or now-at>14*86400 then db.sellers[name]=nil
        else count=count+1;if not when or at<when then oldest,when=name,at end end
    end
    if count>400 and oldest then db.sellers[oldest]=nil end
    if view and view:IsShown() then invalidate(false) end
end)
local function contextMenu(row)
    local item=row.item
    if not item then return end
    local id,name=item.id,item.name
    hideRoster(row)
    ForeverQOLMenu(row,function(_,root)
        root:CreateTitle(item.own and "Your listing" or name)
        local whisper=root:CreateButton(item.members>1 and "Whisper Leader" or "Whisper",function() whisperTo(id,name) end)
        whisper:SetEnabled(not item.own)
        whisper:SetWhisper(name)
        local inviteButton=root:CreateButton("Group Invite",function() inviteTo(id,name) end)
        inviteButton:SetEnabled(canInvite(item))
        root:CreateDivider()
        if not item.own then
            local leader,party=spamKeys(item)
            local marked=markedSpam(item) or item.spamAdvert and not clearedSpam(item)
            local spamAction=root:CreateButton(marked and "Not spam" or ("Mark as spam (%d of %d)"):format(math.min(SPAMLIMIT,(spamInfo(item.lister) and spamInfo(item.lister).n or 0)+1),SPAMLIMIT),function() markSpam(item,not marked) end)
            spamAction:SetEnabled(leader~=nil or party~=nil)
        end
        if not item.own and item.lister then
            local lister=item.lister
            root:CreateButton("Hide",function()
                -- This local preference belongs to the lister captured when the menu opened.
                -- The result may already have refreshed or moved to a different row.
                db.hiddenLeaders=db.hiddenLeaders or {}; db.hiddenLeaders[lister]=true
                if selectedID==id then selectedID=nil end
                invalidate(false); refresh()
            end)
        end
        root:CreateButton(CANCEL or "Cancel",function() end)
    end)
end
local function updateActions()
    local item=selectedID and listed[selectedID]
    message:SetEnabled(item~=nil and not item.own)
    if message.link then message.link:SetTarget(item and not item.own and item.name or nil) end
    local grouped=read(IsInGroup)
    local canInvite=grouped==false or yes(read(UnitIsGroupLeader,"player")) or yes(read(UnitIsGroupAssistant,"player"))
    invite:SetEnabled(not not (item~=nil and not item.own and item.members==1 and canInvite and C_PartyInfo and C_PartyInfo.InviteUnit~=nil))
end
local function sectionRows(items)
    local own,groups,other,players={},{},{},{}
    for _,item in ipairs(items) do
        local bucket=item.own and own or item.filterNote and other or item.members>1 and groups or players
        bucket[#bucket+1]=item
    end
    -- Whoever is at the dungeon comes first, whoever is elsewhere last. Within that
    -- tanks and healers, the hard ones to find, and then the order of arrival.
    local function before(a,b)
        if a.placeRank~=b.placeRank then return a.placeRank<b.placeRank end
        if a.scarce~=b.scarce then return a.scarce<b.scarce end
        return a.arrival<b.arrival
    end
    for _,list in ipairs({groups,other,players}) do
        for i,item in ipairs(list) do
            item.arrival=item.order or i
            item.placeRank=near.rank(item)
            item.scarce=list~=players and 0 or item.roles.tank and 1 or item.roles.healer and 2 or 3
        end
        table.sort(list,before)
    end
    local output={}
    for _,section in ipairs({{own,"Your listing"},{groups,"Groups"},{other,"Other UBRS groups - outside filters"},{players,"Players"}}) do
        if #section[1]>0 then
            local toggle=section[1]==groups and "groupsCollapsed" or section[1]==other and "upperOtherCollapsed" or section[1]==players and "playersCollapsed" or nil
            local live=0
            for _,item in ipairs(section[1]) do if not item.faded then live=live+1 end end
            output[#output+1]={header=section[2].." ("..live..")",toggle=toggle}
            if not toggle or not db[toggle] then
                for _,item in ipairs(section[1]) do output[#output+1]=item end
            end
        end
    end
    return output
end
local roleAtlases={TANK="groupfinder-icon-role-large-tank",HEALER="groupfinder-icon-role-large-heal",DAMAGER="groupfinder-icon-role-large-dps"}
local specTextures={
    PALADIN={Holy="Spell_Holy_HolyBolt",Protection="Spell_Holy_DevotionAura",Retribution="Spell_Holy_AuraOfLight"},
    WARRIOR={Arms="Ability_Warrior_SavageBlow",Fury="Ability_Warrior_InnerRage",Protection="Ability_Warrior_DefensiveStance"},
    PRIEST={Discipline="Spell_Holy_WordFortitude",Holy="Spell_Holy_HolyBolt",Shadow="Spell_Shadow_ShadowBolt"},
    MAGE={Arcane="Spell_Holy_MagicalSentry",Fire="Spell_Fire_FireBolt02",Frost="Spell_Frost_FrostBolt02"},
    WARLOCK={Affliction="Spell_Shadow_DeathCoil",Demonology="Spell_Shadow_Metamorphosis",Destruction="Spell_Shadow_RainOfFire"},
    DRUID={Balance="Spell_Nature_StarFall",["Feral Combat"]="Ability_Racial_BearForm",Restoration="Spell_Nature_HealingTouch"},
    HUNTER={["Beast Mastery"]="Ability_Hunter_BeastTaming",Marksmanship="Ability_Marksmanship",Survival="Ability_Hunter_SwiftStrike"},
    ROGUE={Assassination="Ability_Rogue_Eviscerate",Combat="Ability_BackStab",Subtlety="Ability_Stealth"},
    SHAMAN={Elemental="Spell_Nature_Lightning",Enhancement="Spell_Nature_LightningShield",Restoration="Spell_Nature_MagicImmunity"},
}
local function playerBadge(item)
    local specs=specTextures[item.class]
    if not specs then return "" end
    local icon=specs[item.spec] or ("ClassIcon_"..item.class)
    return "|TInterface\\Icons\\"..icon..":16:16|t "
end
local function raidRoleSummary(item)
    if math.max(item.maxPlayers or 0,item.members)<=5 then return end
    local r=item.roleCounts
    local unknown=item.unknownRoles or 0
    if unknown==item.members then return "Roles unavailable" end
    return ("%d |A:%s:16:16|a  %d |A:%s:16:16|a  %d |A:%s:16:16|a"):format(
        r.TANK,roleAtlases.TANK,r.HEALER,roleAtlases.HEALER,r.DAMAGER,roleAtlases.DAMAGER)
        ..(unknown>0 and ("  "..unknown.."?") or "")
end
local function showGroupIcons(row,item)
    local roleOrder={}
    for _,role in ipairs({"TANK","HEALER","DAMAGER"}) do
        for count=1,(item.roleCounts[role] or 0) do roleOrder[#roleOrder+1]=role end
    end
    for count=1,(item.unknownRoles or 0) do roleOrder[#roleOrder+1]="UNKNOWN" end
    if item.standard and item.unknownRoles==0 then
        for _,def in ipairs(roleDefs) do
            for n=item.roleCounts[def.role]+1,item.targets[def.role] do roleOrder[#roleOrder+1]=def.role end
        end
    end
    local slots=math.min(5,item.maxPlayers or item.members)
    for index,icon in ipairs(row.memberIcons) do
        if index<=slots then
            local role=roleOrder[index]
            icon:ClearAllPoints()
            icon:SetPoint("RIGHT",row,"TOPRIGHT",-6-(slots-index)*18,-11)
            icon:SetAlpha(item.faded and .3 or index>item.members and .40 or 1)
            icon:SetDesaturated(item.faded~=nil or index>item.members)
            if role=="UNKNOWN" then
                icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); icon:SetSize(16,16)
            elseif role then icon:SetAtlas(roleAtlases[role]); icon:SetSize(16,16)
            else icon:SetAtlas("groupfinder-icon-emptyslot"); icon:SetSize(10,10) end
            icon:Show()
        else icon:Hide() end
    end
end
local function newRow(index)
    local row=CreateFrame("Button",nil,body)
    row.crown=row:CreateTexture(nil,"ARTWORK")
    row.crown:SetAtlas("groupfinder-icon-leader"); row.crown:SetSize(14,14)
    row.crown:SetPoint("TOPLEFT",8,-4); row.crown:Hide()
    row.toggleIcon=row:CreateTexture(nil,"OVERLAY")
    row.toggleIcon:SetSize(16,16); row.toggleIcon:SetPoint("RIGHT",-5,0)
    row.border=row:CreateTexture(nil,"OVERLAY")
    row.border:SetAtlas("common-insideframe"); row.border:SetAllPoints(); row.border:Hide()
    row.place=row:CreateTexture(nil,"ARTWORK")
    row.place:SetWidth(4); row.place:SetPoint("TOPLEFT"); row.place:SetPoint("BOTTOMLEFT"); row.place:Hide()
    row.memberIcons={}
    for i=1,10 do
        local icon=row:CreateTexture(nil,"ARTWORK"); icon:Hide(); row.memberIcons[i]=icon
    end
    row.bg=row:CreateTexture(nil,"BACKGROUND"); row.bg:SetAllPoints(); row.bg:SetColorTexture(.078,.112,.16,1)
    row.title=row:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    row.title:SetPoint("TOPLEFT",8,-4); row.title:SetPoint("TOPRIGHT",-98,-4); row.title:SetJustifyH("LEFT")
    row.detail=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    row.detail:SetJustifyH("LEFT"); row.detail:SetJustifyV("TOP")
    row.detail:SetTextColor(.91,.84,.72)
    row.roles=row:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    row.roles:SetPoint("TOPRIGHT",-8,-5)
    row.roles:SetWidth(104); row.roles:SetJustifyH("RIGHT")
    row.whisper=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    row.whisper:SetTextColor(.45,1,.62)
    row.whisper:Hide()
    for _,font in ipairs({row.title,row.detail,row.roles}) do
        font:SetWordWrap(false); font:SetMaxLines(1)
    end
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row:RegisterForClicks("LeftButtonUp","RightButtonUp")
    row:SetScript("OnClick",function(_,button)
        if row.toggle then
            if button=="LeftButton" then
                db[row.toggle]=not db[row.toggle]
                selectedID=nil; invalidate(false); refresh()
            end
            return
        end
        if not row.resultID then return end
        selectedID=row.resultID
        for _,entry in ipairs(rows) do
            if entry.resultID==selectedID then entry.bg:SetColorTexture(.10,.25,.39,1)
            elseif entry.item then entry.bg:SetColorTexture(.078,.112,.16,1) end
        end
        updateActions()
        if button=="RightButton" then contextMenu(row)
        elseif button=="LeftButton" and IsShiftKeyDown() then quickWhisper(row) end
    end)
    row:SetScript("OnEnter",function()
        local item=row.item
        if not item then return end
        showRoster(row,item)
    end)
    row:SetScript("OnLeave",function() hideRoster(row) end)
    row:SetScript("OnHide",function() hideRoster(row) end)
    return row
end
local function drawRows()
    if drawing or not view or not view:IsShown() then return end
    drawing=true; metrics.draws=metrics.draws+1
    local width=scroll:GetWidth()
    if kind(width,"number") and width>0 then body:SetWidth(width) end
    body:SetHeight(contentHeight); scroll:UpdateScrollChildRect()
    local maximum=read(scroll.GetVerticalScrollRange,scroll) or 0
    local top=math.max(0,math.min(read(scroll.GetVerticalScroll,scroll) or 0,maximum))
    if scroll.ScrollBar then scroll.ScrollBar:SetMinMaxValues(0,maximum); scroll.ScrollBar:SetValue(top)
    else scroll:SetVerticalScroll(top) end
    local height=read(scroll.GetHeight,scroll)
    if not kind(height,"number") or height<=0 then height=400 end
    local used=0
    local lo,hi=1,#displayRows
    while lo<=hi do
        local mid=math.floor((lo+hi)/2)
        local item=displayRows[mid]
        if item.rowOffset+item.rowHeight<top then lo=mid+1 else hi=mid-1 end
    end
    for index=lo,#displayRows do
        local item=displayRows[index]
        if item.rowOffset>top+height then break end
        if item.rowOffset+item.rowHeight>=top then
            used=used+1
            local row=rows[used] or newRow(used); rows[used]=row
            if row.item~=item then hideRoster(row) end
            row.item=nil; if not item.header then row.item=item end; row.resultID=item.id
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT",body,"TOPLEFT",0,-item.rowOffset)
            row:SetPoint("TOPRIGHT",body,"TOPRIGHT",0,-item.rowOffset)
            row:SetHeight(item.rowHeight)
        row.whisper:Hide()
        row.toggle=item.toggle
        row:SetEnabled(not item.faded and (not item.header or item.toggle~=nil))
        row.toggleIcon:Hide()
        row.crown:Hide(); row.border:Hide(); row.place:Hide()
        for _,icon in ipairs(row.memberIcons) do icon:Hide() end
        row.title:SetFontObject(item.header and GameFontNormalSmall or GameFontHighlight)
        row.title:ClearAllPoints(); row.detail:ClearAllPoints()
        row.title:SetPoint("TOPLEFT",8,-4)
        if item.header then
            row.title:SetPoint("TOPRIGHT",-24,-4); row.title:SetText(item.header)
            row.border:Show()
            if item.toggle then
                row.toggleIcon:SetTexture(db[item.toggle] and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
                row.toggleIcon:Show()
            end
            row.title:SetTextColor(1,.82,0)
            row.bg:SetColorTexture(.055,.085,.13,1)
            row.detail:Hide(); row.roles:Hide()
        else
            local group=item.members>1
            local summary=group and raidRoleSummary(item)
            row.roles:ClearAllPoints()
            row.roles:SetPoint("TOPRIGHT",-8,-4)
            local roleWidth=summary and ((item.unknownRoles or 0)>0 and 160 or 130) or 60
            row.roles:SetFontObject(summary and GameFontHighlight or "ForeverQOLUIFontSmall")
            row.roles:SetWidth(roleWidth); row.roles:SetAlpha(item.faded and .35 or 1)
            row.edge=group and not summary and 102 or roleWidth+14
            row.detail:SetMaxLines(item.tall and 2 or 1); row.detail:SetWordWrap(item.tall)
            row.detail:SetHeight(item.tall and 26 or 13)
            local left=group and 25 or 8
            row.title:ClearAllPoints(); row.title:SetPoint("TOPLEFT",left,-4); row.title:SetPoint("TOPRIGHT",-row.edge,-4)
            row.title:SetText((group and "" or playerBadge(item))..item.name..(item.level and ("  Lvl "..item.level) or ""))
            local colour=item.faded and {.5,.52,.56} or colours[item.class] or {1,.82,0}
            row.title:SetTextColor(colour[1],colour[2],colour[3])
            row.detail:SetPoint("TOPLEFT",left,-19); row.detail:SetPoint("TOPRIGHT",-8,-19)
            if item.faded then row.detail:SetTextColor(.5,.52,.56) else row.detail:SetTextColor(.91,.84,.72) end
            row.detail:SetText(item.line); row.detail:Show()
            if group then
                row.crown:Show(); row.crown:SetAlpha(item.faded and .3 or 1)
                if summary then row.roles:SetText(summary) else showGroupIcons(row,item) end
                row.roles:SetShown(summary~=nil)
                paintWhisper(row,GetTime())
            else
                local roles={}
                for _,def in ipairs(roleDefs) do
                    if item.roles[def.key] then roles[#roles+1]=("|A:%s:16:16|a"):format(roleAtlases[def.role]) end
                end
                row.roles:SetText(table.concat(roles," ")); row.roles:Show()
            end
            local mark=not item.faded and item.there~=nil and near.colours[item.there]
            if mark then row.place:SetColorTexture(mark[1],mark[2],mark[3],1); row.place:Show() end
            if item.faded then row.bg:SetColorTexture(.065,.08,.105,1)
            elseif item.id==selectedID then row.bg:SetColorTexture(.10,.25,.39,1) else row.bg:SetColorTexture(.078,.112,.16,1) end
        end
        row:Show()
        end
    end
    for i=used+1,#rows do rows[i].resultID=nil; rows[i].item=nil; rows[i]:Hide() end
    drawing=false
end
local reasons={{"level","outside your level range"},{"class","class filter"},{"role","no room for your role"},
    {"room","no room in your group"},{"full","group is full"},{"spam","spam"},{"mine","hidden by you"},{"dungeon","other dungeons"},{"unread","cannot be read right now"},{"gone","left since your search"}}
local short={level="level",class="class",role="role",room="no room",full="full",spam="spam",mine="hidden by you",dungeon="other dungeon",unread="unreadable",gone="gone"}
local hiddenNow,hiddenTotal={},0
local function showCount(shown,total,hidden)
    hiddenNow,hiddenTotal=hidden or {},math.max(0,total-shown)
    local parts={}
    for _,reason in ipairs(reasons) do
        local n=hiddenNow[reason[1]]
        if n then parts[#parts+1]=n.." "..short[reason[1]] end
    end
    status:SetText(("Showing %d of %d"):format(shown,total)..(#parts>0 and ("   |cff9fb4ccHidden: "..table.concat(parts,", ").."|r") or ""))
end
local function explainCount(owner)
    if hiddenTotal<=0 then return end
    GameTooltip:SetOwner(owner,"ANCHOR_BOTTOM")
    GameTooltip:SetText("Hidden listings")
    local known=0
    for _,reason in ipairs(reasons) do
        local n=hiddenNow[reason[1]]
        if n then known=known+n; GameTooltip:AddDoubleLine(reason[2],tostring(n),.8,.85,.95,1,1,1) end
    end
    if hiddenNow.gone then GameTooltip:AddLine("New listings only appear after a search. Press the refresh button.",.6,.85,1,true) end
    if hiddenTotal>known then GameTooltip:AddDoubleLine("no longer listed",tostring(hiddenTotal-known),.8,.85,.95,1,1,1) end
    GameTooltip:Show()
end
refresh=function()
    if not controls or not controls:IsVisible() then return end
    modeButton:SetText(db.enabled and "Blizzard list" or "FQ list")
    filterStrip:SetShown(db.enabled)
    if not db.enabled then needsRefresh=false; job=nil; view:Hide(); status:SetText(""); return end
    view:Show()
    local category=LFGBrowseFrame.CategoryDropdown:GetValue()
    local needsCategory=not kind(category,"number") or category<=0
    if needsCategory or searchInFlight then
        hideRoster()
        displayRows,listed,selectedID,contentHeight={},{},nil,1
        life.gone,life.fadeAt={},nil
        drawRows()
        updateActions()
        if needsCategory then
            local guid=read(UnitGUID,"player")
            local saved=guid and db.searchByPlayer and db.searchByPlayer[guid]
            local id=saved and saved.activities and saved.activities[1]
            local info=id and read(C_LFGList.GetActivityInfoTable,id)
            local name=info and read(LFGUtil_GetActivityInfoName,info)
            status:SetText(name and ("Last search: "..name) or "Choose a category to search.")
        else
            status:SetText("Searching...")
        end
        needsRefresh=false
        return
    end
    local items,total,blocked,hidden
    if searchFailed or searchTimedOut then
        job=nil
    else
        items,total,blocked,hidden=collect()
        if not items then
            if #displayRows==0 then status:SetText("Updating results...") end
            return
        end
    end
    needsRefresh=false
    if blocked or searchFailed or searchTimedOut then
        hideRoster()
        displayRows,listed,selectedID,contentHeight={},{},nil,1
        drawRows()
        updateActions()
        status:SetText(searchTimedOut and "Search timed out. Reopen Group Finder." or searchFailed and "Search failed. Refresh to try again." or "Listing data unavailable. Use Blizzard list to browse.")
        return
    end
    showCount(#items,total,hidden)
    local picked=LFGBrowseFrame.ActivityDropdown.selectedValues
    for _,item in ipairs(items) do item.there=near.judge(item,picked) end
    displayRows=sectionRows(fadeOut(items))
    listed={}
    local offset=0
    local diary=ns.CompactDiaryIndex()
    local wide=read(scroll.GetWidth,scroll)
    if not kind(wide,"number") or wide<200 then wide=360 end
    if not life.ruler then
        life.ruler=body:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        life.ruler:SetPoint("TOPLEFT"); life.ruler:SetAlpha(0); life.ruler:SetWordWrap(false)
    end
    for _,item in ipairs(displayRows) do
        if not item.header then
            item.diary=ns.CompactDiaryDetails(diary,item)
            if not item.preview then item.preview=listingPreview(item) end
            local line=detailText(item)
            if item.line~=line or item.lineRoom~=wide then
                life.ruler:SetText(line)
                local length=read(life.ruler.GetStringWidth,life.ruler)
                if not kind(length,"number") then length=#line*5.3 end
                -- A row that turns grey keeps its height, so nothing jumps twice.
                if not item.faded then item.tall=length>wide-(item.members>1 and 33 or 16) end
                item.line,item.lineRoom=line,wide
            end
        end
        item.rowHeight=item.header and 20 or item.tall and 48 or 36
        item.rowOffset=offset; offset=offset+item.rowHeight+2
    end
    life.ruler:SetText("")
    contentHeight=math.max(1,offset)
    for _,item in ipairs(items) do listed[item.id]=item end
    if not listed[selectedID] then selectedID=nil end
    drawRows()
    updateActions()
end
local roleBoxes={}
local function syncSpecRole()
    if not db or not db.autoSpecRole or dpsOnly() then return end
    local role=ForeverQOLScoring.detectedFinderRole()
    if not role or (db.lastFinderRole==role and db.openRoleMode) then return end
    db.openRoleMode=true; db.autoRoleApplied=true
    db.lastFinderRole=role
    for _,def in ipairs(roleDefs) do
        db[def.key]=def.key~=role
        if roleBoxes[def.key] then roleBoxes[def.key].paint() end
    end
    invalidate(false)
end
function ForeverQOLSetFinderAutoRole(enabled)
    db.autoSpecRole=enabled
    db.lastFinderRole=nil
    syncSpecRole()
end
hooksecurefunc(ForeverQOLScoring,"refresh",syncSpecRole)
local wasSearching=false
local deadline
local function rememberSelection(frame)
    local category=frame.CategoryDropdown:GetValue()
    local player=read(UnitGUID,"player")
    if not player or not kind(category,"number") or category<=0 then return end
    local ids={}
    for _,id in ipairs(frame.ActivityDropdown.selectedValues or {}) do
        if kind(id,"number") and id>0 then ids[#ids+1]=id end
    end
    db.searchByPlayer=db.searchByPlayer or {}
    db.searchByPlayer[player]={category=category,activities=ids}
end
local function observeSearch(frame)
    local searching=not not frame.searching
    if searching~=wasSearching then
        wasSearching=searching
        searchInFlight=searching
        searchTimedOut=false
        deadline=searching and GetTime()+12 or nil
        if searching then rememberSelection(frame) end
        startOver()
    elseif deadline and GetTime()>=deadline then
        deadline=nil
        searchInFlight=false
        searchTimedOut=true
        startOver()
    end
end

local function attach()
    if nativeBrowseTest or controls or not db or not LFGBrowseFrame or not C_LFGList
        or not C_LFGList.GetSearchResultPlayerInfo then return end
    controls=CreateFrame("Frame",nil,LFGBrowseFrame)
    controls:SetPoint("TOPLEFT",LFGBrowseFrame,"TOPLEFT",19,-79)
    controls:SetScript("OnShow",onBrowseOpen)
    -- The browse frame can already be visible when the addon attaches.
    onBrowseOpen()
    controls:SetPoint("TOPRIGHT",LFGBrowseFrame,"TOPRIGHT",-14,-79)
    controls:SetHeight(28); controls:SetFrameLevel(LFGBrowseFrame:GetFrameLevel()+40)
    filterStrip=CreateFrame("Frame",nil,controls)
    filterStrip:SetAllPoints()
    local heading=filterStrip:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    heading:SetPoint("LEFT",0,0); heading:SetText("I'm playing"); heading:SetTextColor(.84,.92,1)
    for index,def in ipairs(roleDefs) do
        local key=def.key
        local box=CreateFrame("Button",nil,filterStrip)
        box:SetSize(30,28); box:SetPoint("LEFT",78+(index-1)*34,0)
        roleBoxes[key]=box
        local ring=box:CreateTexture(nil,"BACKGROUND")
        ring:SetAllPoints(); ring:SetColorTexture(.45,.82,1,1)
        local well=box:CreateTexture(nil,"BORDER")
        well:SetPoint("TOPLEFT",2,-2); well:SetPoint("BOTTOMRIGHT",-2,2); well:SetColorTexture(.08,.22,.35,1)
        local icon=box:CreateTexture(nil,"ARTWORK")
        icon:SetPoint("CENTER"); icon:SetSize(22,22); icon:SetAtlas(roleAtlases[def.role])
        local hover=false
        -- Saved values mark roles still needed, so your own role is the false one.
        box.paint=function()
            local lit,locked=not wants(key),dpsOnly() and key~="dps"
            ring:SetShown(lit); well:SetShown(lit)
            icon:SetDesaturated(locked or not lit and not hover); icon:SetAlpha(lit and 1 or locked and .2 or hover and .85 or .42)
        end
        box:SetScript("OnEnter",function(self)
            hover=true; self.paint()
            -- Below the buttons, so the dungeon menus above stay readable.
            GameTooltip:SetOwner(self,"ANCHOR_NONE")
            GameTooltip:ClearAllPoints(); GameTooltip:SetPoint("TOPLEFT",self,"BOTTOMLEFT",0,-4)
            GameTooltip:SetText(def.label)
            if not dpsOnly() then
                GameTooltip:AddLine("Light the roles you can fill.",1,1,1)
                GameTooltip:AddLine("Two lit = groups with room for both.",.6,.85,1)
            elseif key=="dps" then
                GameTooltip:AddLine("Lit: groups with room for you.",1,1,1)
                GameTooltip:AddLine("Off: show everyone.",.6,.85,1)
            else
                GameTooltip:AddLine("Your class can only play DPS.",1,1,1)
            end
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave",function(self) hover=false; self.paint(); GameTooltip:Hide() end)
        box:SetScript("OnClick",function()
            if dpsOnly() then
                if key~="dps" then return end
                db.dpsOnlyOff=not db.dpsOnlyOff or nil
            else
                db.autoRoleApplied=false; db[key]=not db[key]
            end
            db.enabled=true; selectedID=nil
            for _,other in pairs(roleBoxes) do other.paint() end
            scroll:SetVerticalScroll(0); invalidate(false); refresh()
        end)
        box.paint()
    end
    modeButton=CreateFrame("Button",nil,controls,"UIPanelButtonTemplate")
    ForeverQOLStyleSettingsButton(modeButton)
    modeButton:SetSize(104,24); modeButton:SetPoint("RIGHT",0,0)
    modeButton:SetScript("OnClick",function() db.enabled=not db.enabled; startOver(); refresh() end)
    view=CreateFrame("Frame",nil,LFGBrowseFrame,"BackdropTemplate")
    ForeverQOLStyleSettingsPanel(view)
    view:SetPoint("TOPLEFT",LFGBrowseFrame,"TOPLEFT",7,-74)
    view:SetPoint("BOTTOMRIGHT",LFGBrowseFrame,"BOTTOMRIGHT",-6,10)
    view:SetFrameLevel(LFGBrowseFrame:GetFrameLevel()+30); view:EnableMouse(true)
    view:SetScript("OnHide",function() hideRoster() end)
    local bg=view:CreateTexture(nil,"BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.052,.077,.112,1)
    local classButton=CreateFrame("Button",nil,view,"UIPanelButtonTemplate")
    ForeverQOLStyleSettingsButton(classButton)
    classButton:SetSize(146,22); classButton:SetPoint("TOPLEFT",12,-36)
    local classNames=LOCALIZED_CLASS_NAMES_MALE or {}
    local function classCaption()
        if not db.playerClasses then return "Players: All classes" end
        local count,last=0,nil
        for _,key in ipairs(playerClasses) do
            if db.playerClasses[key] then count=count+1; last=key end
        end
        if count==1 then return classNames[last] or last end
        return ("Players: %d classes"):format(count)
    end
    local function applyClasses(choices)
        db.playerClasses=choices
        classButton:SetText(classCaption())
        selectedID=nil; scroll:SetVerticalScroll(0); invalidate(false); refresh()
        return "stay"
    end
    classButton:SetText(classCaption())
    classButton:SetScript("OnClick",function(self)
        ForeverQOLMenu(self,function(_,root)
            root:CreateTitle("Show solo players")
            root:CreateButton("Select all",function() return applyClasses(nil) end)
            root:CreateButton("Clear selection",function() return applyClasses({}) end)
            root:CreateDivider()
            for _,class in ipairs(playerClasses) do
                local key=class
                root:CreateCheckbox(classNames[key] or key,function()
                    return not db.playerClasses or db.playerClasses[key]==true
                end,function()
                    local choices={}
                    local count=0
                    for _,token in ipairs(playerClasses) do
                        local checked=not db.playerClasses or db.playerClasses[token]==true
                        if checked~=(token==key) then choices[token]=true; count=count+1 end
                    end
                    if count==#playerClasses then return applyClasses(nil) end
                    return applyClasses(choices)
                end)
            end
        end)
    end)
    spamBox=CreateFrame("CheckButton",nil,view,"UICheckButtonTemplate")
    spamBox:SetSize(24,24); spamBox:SetPoint("TOPRIGHT",-84,-35); spamBox:SetChecked(db.hideSummons)
    spamBox:SetHitRectInsets(0,-70,0,0)
    local spamLabel=spamBox:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    spamLabel:SetPoint("LEFT",spamBox,"RIGHT",1,0); spamLabel:SetText("Hide spam")
    spamBox:RegisterForClicks("LeftButtonUp")
    spamBox:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText("Hide spam")
        GameTooltip:AddLine("Hides Carry Offered listings, players who sell services in chat, and anyone you mark.",1,1,1,true)
        GameTooltip:AddLine("The game does not let addons read listing notes, so some adverts still get through. Right-click one and choose Mark as spam. That hides the player for 24 hours, and for good after five marks.",.72,.78,.86,true)
        GameTooltip:AddLine("Turn off to view marked listings and unmark them. Players hidden for good stay hidden. Bring them back with Restore hidden listers in the Group Finder settings.",.6,.85,1,true)
        GameTooltip:Show()
    end)
    spamBox:SetScript("OnLeave",function() GameTooltip:Hide() end)
    spamBox:SetScript("OnClick",function(self)
        db.hideSummons=not not self:GetChecked()
        selectedID=nil
        invalidate(false); refresh()
    end)
    local counter=CreateFrame("Frame",nil,view)
    counter:SetPoint("TOPLEFT",12,-60); counter:SetPoint("TOPRIGHT",-12,-60); counter:SetHeight(15)
    counter:EnableMouse(true)
    status=counter:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    status:SetAllPoints(); status:SetJustifyH("LEFT"); status:SetWordWrap(false); status:SetMaxLines(1)
    status:SetTextColor(.92,.95,1)
    counter:SetScript("OnEnter",explainCount)
    counter:SetScript("OnLeave",function() GameTooltip:Hide() end)
    scroll=CreateFrame("ScrollFrame",nil,view,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",8,-77); scroll:SetPoint("BOTTOMRIGHT",-28,59)
    buildWhisperBar(view)
    scroll:HookScript("OnVerticalScroll",function() drawRows() end)
    scroll:HookScript("OnSizeChanged",function() drawRows() end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel",function(self,delta)
        local maximum=read(self.GetVerticalScrollRange,self) or 0
        local current=read(self.GetVerticalScroll,self) or 0
        local value=math.max(0,math.min(maximum,current-delta*45))
        if self.ScrollBar then self.ScrollBar:SetValue(value) else self:SetVerticalScroll(value) end
    end)
    body=CreateFrame("Frame",nil,scroll); body:SetSize(360,1); scroll:SetScrollChild(body)
    local function action(label,left,callback)
        local button=CreateFrame("Button",nil,view,"UIPanelButtonTemplate")
        ForeverQOLStyleSettingsButton(button)
        button:SetHeight(24); button:SetText(label)
        button:SetPoint(left and "BOTTOMLEFT" or "BOTTOMRIGHT",left and 8 or -8,6)
        button:SetPoint(left and "BOTTOMRIGHT" or "BOTTOMLEFT",view,"BOTTOM",left and -4 or 4,6)
        button:SetScript("OnClick",callback); return button
    end
    message=action("Whisper",true,function()
        local item=selectedID and listed[selectedID]
        if item then whisperTo(item.id,item.name) end
    end)
    message.link=ForeverQOLWhisperLink(message)
    message:HookScript("OnSizeChanged",function(self)
        if self.link and self.link.wanted then self.link:SetTarget(self.link.wanted) end
    end)
    invite=action("Invite to group",false,function()
        local item=selectedID and listed[selectedID]
        if item then inviteTo(item.id,item.name) end
    end)
    local levelLabel=view:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    levelLabel:SetPoint("LEFT",classButton,"RIGHT",14,0)
    levelLabel:SetText("Level")
    local function levelBox(key,caption,x)
        local box=CreateFrame("EditBox",nil,view,"InputBoxTemplate")
        box:SetSize(32,21)
        box:SetPoint("LEFT",levelLabel,"RIGHT",x,0)
        box:SetAutoFocus(false)
        box:SetNumeric(true)
        box:SetMaxLetters(3)
        box:SetText(db[key] and tostring(db[key]) or "")
        box:SetScript("OnTextChanged",function(self,user)
            if not user then return end
            db[key]=tonumber(self:GetText())
            selectedID=nil
            scroll:SetVerticalScroll(0)
            invalidate(false)
            refresh()
        end)
        box:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
        box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
        box:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(caption.." player or group leader level")
            GameTooltip:AddLine("Leave blank for no limit.")
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    levelBox("minLevel","Minimum",11)
    levelBox("maxLevel","Maximum",64)
    local dash=view:CreateFontString(nil,"OVERLAY","ForeverQOLUIFontSmall")
    dash:SetPoint("LEFT",levelLabel,"RIGHT",49,0)
    dash:SetText("-")
    refresh()
end
watcher:SetScript("OnEvent",function(_,event,arg)
    if not ForeverQOLDB then return end
    if event=="ADDON_LOADED" and arg~="ForeverQOL" and arg~="Blizzard_GroupFinder_VanillaStyle" then return end
    if not db then
        ForeverQOLDB.compactLFG=ForeverQOLDB.compactLFG or {}
        db=ForeverQOLDB.compactLFG
        nativeBrowseTest=ForeverQOLDB.testNativeBrowseOnce==true
        ForeverQOLDB.testNativeBrowseOnce=nil
        ns.nativeBrowseTest=nativeBrowseTest
        if db.playerClass then
            db.playerClasses=db.playerClasses or {[db.playerClass]=true}
            db.playerClass=nil
        end

        for _,key in ipairs({"tank","healer","dps","enabled","hideSummons"}) do if db[key]==nil then db[key]=true end end
        convertSpamMarks()
    end
    if event=="LFG_LIST_SEARCH_FAILED" then searchFailed=true
    elseif event=="LFG_LIST_SEARCH_RESULTS_RECEIVED" then searchFailed=false end
    if controls and (event=="LFG_LIST_SEARCH_FAILED" or event=="LFG_LIST_SEARCH_RESULTS_RECEIVED") then
        deadline=nil
        searchInFlight,searchTimedOut=false,false
        wasSearching=not not LFGBrowseFrame.searching
        rememberSelection(LFGBrowseFrame)
    end
    if event=="LFG_LIST_SEARCH_RESULT_UPDATED" and kind(arg,"number") then invalidate(false,arg)
    elseif event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_ROLES_ASSIGNED" then
        for id,saved in pairs(cache) do if saved.item and saved.item.own then cache[id]=nil end end
        invalidate(false)
    elseif event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_REGEN_ENABLED" then
        -- A fight changes nothing about the listings. Only try the unread ones again.
        if next(life.unread) then life.retryAt=GetTime() end
    else startOver() end
    attach()
    -- Coalesce bursts of listing/member events into the next bounded update.
end)
for _,event in ipairs({"ADDON_LOADED","PLAYER_ENTERING_WORLD","LFG_LIST_SEARCH_RESULTS_RECEIVED",
    "LFG_LIST_SEARCH_RESULT_UPDATED","LFG_LIST_SEARCH_FAILED","GROUP_ROSTER_UPDATE","PLAYER_ROLES_ASSIGNED",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"}) do watcher:RegisterEvent(event) end
local elapsed=0
watcher:SetScript("OnUpdate",function(_,delta)
    elapsed=elapsed+delta; if elapsed<.02 then return end; elapsed=0
    if not controls then return end
    if controls:IsVisible() then observeSearch(LFGBrowseFrame) end
    local now=GetTime()
    if life.fadeAt and now>=life.fadeAt then life.fadeAt=nil; needsRefresh=true end
    if life.retryAt and now>=life.retryAt then
        life.retryAt=nil
        for id in pairs(life.unread) do cache[id]=nil end
        life.unread={}; job=nil; needsRefresh=true
    end
    if needsRefresh then refresh() end
end)
ForeverQOLLFGPerformance=function()
    DEFAULT_CHAT_FRAME:AddMessage(string.format("FQOL group search: %d result reads / %d member reads; %d snapshots; %d draws; %d pooled rows; longest scan batch %.2f ms.",
        metrics.reads,metrics.memberReads,metrics.passes,metrics.draws,#rows,metrics.maxSlice))
end

function ForeverQOLSetCompactLFG(enabled)
    if not db then return end
    db.enabled=not not enabled; selectedID=nil; invalidate(false); refresh()
end

function ForeverQOLSetLFGSummonFilter(enabled)
    if not db then return end
    db.hideSummons=not not enabled; if spamBox then spamBox:SetChecked(db.hideSummons) end; selectedID=nil; invalidate(false); refresh()
end
function ForeverQOLSetLFGZoneMark(enabled)
    if not db then return end
    db.markZone=not not enabled; needsRefresh=true; refresh()
end
function ForeverQOLResetHiddenLFGLeaders()
    if not db then return end
    db.hiddenLeaders={}
    -- Start counting again for players who had reached the limit.
    for who,info in pairs(db.spamPlayers or {}) do if (info.n or 0)>=5 then db.spamPlayers[who]=nil end end
    invalidate(false); refresh()
end

-- Keep the invite controls owned by Blizzard. Our line follows the visible dialog.
do
    local listener=CreateFrame("Frame")
    local generation=0
    local panel,label,owner
    local function key(name)
        if not text(name) or name=="" then return end
        local character,realm=name:match("^([^%-]+)%-(.+)$")
        realm=realm or text(read(GetNormalizedRealmName)) or ""
        return (character or name):lower().."-"..realm:gsub("[%s%-]",""):lower()
    end
    local function details(sender)
        local wanted=key(sender)
        local function match(name,level,class)
            if wanted and key(name)==wanted and kind(level,"number") and level>0 then
                return "Level "..level..(text(class) and ("  "..class) or "")
            end
        end
        local function unitInfo(unit)
            if not yes(read(UnitIsPlayer,unit)) then return end
            return match(read(GetUnitName,unit,true),read(UnitLevel,unit),read(UnitClass,unit))
        end
        for _,unit in ipairs({"target","mouseover","focus"}) do
            local line=unitInfo(unit)
            if line then return line end
        end
        local friends=C_FriendList
        local friend=read(friends and friends.GetFriendInfo,sender)
        if kind(friend,"table") then
            local line=match(friend.name,friend.level,friend.className)
            if line then return line end
        end
        for _,saved in pairs(cache) do
            local item=saved.item
            if item then
                for _,m in ipairs(item.roster or {}) do
                    local line=match(m.name,m.level,m.class)
                    if line then return line.."  (group finder)" end
                end
                if item.members==1 then
                    local class=text(item.class) and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[item.class]
                    local line=match(item.name,item.level,class)
                    if line then return line.."  (group finder)" end
                end
            end
        end
        local count=read(GetNumGuildMembers) or 0
        for i=1,count do
            local ok,name,_,_,level,class=pcall(GetGuildRosterInfo,i)
            local line=ok and match(name,level,class)
            if line then return line.."  (guild roster)" end
        end
        return "Level unavailable"
    end
    local function listingFor(sender)
        local wanted=key(sender)
        if not wanted or searchFailed or not C_LFGList then return end
        local _,ids=read(C_LFGList.GetFilteredSearchResults)
        if not kind(ids,"table") then return end
        local group,member
        for _,id in ipairs(ids) do
            if kind(id,"number") then
                local saved=cache[id]
                local item=saved and saved.item or result(id)
                if item then
                    if key(item.lister)==wanted then return item end
                    for _,player in ipairs(item.roster or {}) do
                        if key(player.name)==wanted then group,member=item,player end
                    end
                end
            end
        end
        return group,member
    end
    local function inviteText(sender)
        local item,member=listingFor(sender)
        local profile=member or item
        local level=profile and profile.level
        local class=profile and profile.class
        class=class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
        local identity=level and level>0 and ("Level "..level..(class and ("  "..class) or "")) or details(sender)
        local lines={"Invite from "..sender,identity}
        if item then
            local caption=member and "Their group is listed for" or "Listed for"
            lines[#lines+1]=caption..": "..(item.activity or "Dungeon unavailable")
            local roles={}
            if item.members==1 then
                if item.roles.tank then roles[#roles+1]="Tank" end
                if item.roles.healer then roles[#roles+1]="Healer" end
                if item.roles.dps then roles[#roles+1]="DPS" end
            else
                if not member then
                    for _,player in ipairs(item.roster) do
                        if key(player.name)==key(sender) then member=player; break end
                    end
                end
                if member and member.role~="UNKNOWN" then roles[1]=roleLabels[member.role] end
            end
            if #roles>0 then lines[#lines+1]="Role: "..table.concat(roles," / ") end
            if item.note and item.note~="" then lines[#lines+1]="Note: "..displayNote(item.note) end
        else
            lines[#lines+1]="No matching listing in current finder results."
        end
        return table.concat(lines,"\n")
    end
    listener:RegisterEvent("PARTY_INVITE_REQUEST")
    listener:SetScript("OnEvent",function(_,_,sender)
        generation=generation+1
        local ticket=generation
        if panel then panel:Hide() end
        if not text(sender) then return end
        C_Timer.After(0,function()
            if generation~=ticket then return end
            for i=1,4 do
                local popup=_G["StaticPopup"..i]
                if popup and popup:IsShown() and (popup.which=="PARTY_INVITE" or popup.which=="PARTY_INVITE_XREALM") then
                    if not panel then
                        panel=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
                        ForeverQOLStyleSettingsPanel(panel)
                        panel:SetFrameStrata("DIALOG")
                        panel:EnableMouse(false)
                        label=panel:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
                        label:SetPoint("TOPLEFT",12,-8)
                        label:SetJustifyH("LEFT")
                        label:SetWordWrap(true)
                        panel:SetScript("OnUpdate",function(self)
                            if not owner:IsShown() or (owner.which~="PARTY_INVITE" and owner.which~="PARTY_INVITE_XREALM") then self:Hide() end
                        end)
                    end
                    owner=popup
                    local width=math.max(160,math.min(400,UIParent:GetWidth()-32))
                    label:SetWidth(width-24)
                    label:SetText(inviteText(sender))
                    panel:SetSize(width,label:GetStringHeight()+16)
                    panel:ClearAllPoints()
                    panel:SetPoint("TOP",popup,"BOTTOM",0,-2)
                    panel:Show()
                    return
                end
            end
            if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(inviteText(sender)) end
        end)
    end)
end

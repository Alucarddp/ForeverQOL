local G=ForeverQOLScoring
local statOrder = {"strength","agility","stamina","intellect","spirit","ap","power","damage","healing","armor","dps","hp5","mp5"}
local statNames = {strength="Str",agility="Agi",stamina="Sta",intellect="Int",spirit="Spi",ap="AP",power="spell power",damage="spell damage",healing="healing",armor="armor",dps="weapon DPS",hp5="health/5s",mp5="mana/5s"}
statOrder[#statOrder+1], statNames.defense = "defense", "Defense"

statOrder[#statOrder+1]="drainPerHit"
statOrder[#statOrder+1]="reflectPerHit"
statNames.drainPerHit="Life drain / hit"
statNames.reflectPerHit="Retaliation / hit"

local slots = {INVTYPE_HEAD={1}, INVTYPE_NECK={2}, INVTYPE_SHOULDER={3}, INVTYPE_CHEST={5}, INVTYPE_ROBE={5}, INVTYPE_WAIST={6}, INVTYPE_LEGS={7}, INVTYPE_FEET={8}, INVTYPE_WRIST={9}, INVTYPE_HAND={10}, INVTYPE_FINGER={11,12}, INVTYPE_TRINKET={13,14}, INVTYPE_CLOAK={15}, INVTYPE_WEAPON={16,17}, INVTYPE_2HWEAPON={16}, INVTYPE_WEAPONMAINHAND={16}, INVTYPE_WEAPONOFFHAND={17}, INVTYPE_SHIELD={17}, INVTYPE_HOLDABLE={17}, INVTYPE_THROWN={18}, INVTYPE_RELIC={18}, INVTYPE_RANGED={18}, INVTYPE_RANGEDRIGHT={18}}
local tokens = {ITEM_MOD_STRENGTH_SHORT="strength", ITEM_MOD_AGILITY_SHORT="agility", ITEM_MOD_STAMINA_SHORT="stamina", ITEM_MOD_INTELLECT_SHORT="intellect", ITEM_MOD_SPIRIT_SHORT="spirit", ITEM_MOD_ATTACK_POWER_SHORT="ap", ITEM_MOD_SPELL_POWER_SHORT="power", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT="damage", ITEM_MOD_SPELL_HEALING_DONE_SHORT="healing", RESISTANCE0_NAME="armor"}
tokens.ITEM_MOD_HEALTH_REGEN_SHORT = "hp5"
tokens.ITEM_MOD_HEALTH_REGENERATION_SHORT = "hp5"
tokens.ITEM_MOD_MANA_REGENERATION_SHORT = "mp5"
tokens.ITEM_MOD_DEFENSE_SKILL_SHORT = "defense"
tokens.ITEM_MOD_HEALTH_SHORT, tokens.ITEM_MOD_MANA_SHORT = "health", "mana"
tokens.ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue"
tokens.ITEM_MOD_POWER_REGEN0_SHORT = "mp5"
-- Percentage weights are per percentage point, never per raw combat rating.
local extraOrder = {"health","mana","hit","crit","dodge","parry","block","blockValue","expertise"}
local extraNames = {health="health",mana="mana",hit="hit %",crit="crit %",dodge="dodge %",parry="parry %",block="block %",blockValue="block value",expertise="dodge/parry reduction %",weaponSkill="weapon skill (situational)",resistance="resistance (situational)"}
for _, stat in ipairs(extraOrder) do statOrder[#statOrder+1]=stat; statNames[stat]=extraNames[stat] end
local ratings = {
    ITEM_MOD_HIT_RATING_SHORT={"hit","CR_HIT_MELEE"},
    ITEM_MOD_CRIT_RATING_SHORT={"crit","CR_CRIT_MELEE"},
    ITEM_MOD_DODGE_RATING_SHORT={"dodge","CR_DODGE"},
    ITEM_MOD_PARRY_RATING_SHORT={"parry","CR_PARRY"},
    ITEM_MOD_BLOCK_RATING_SHORT={"block","CR_BLOCK"},
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT={"defense","CR_DEFENSE_SKILL"},
}
-- A tooltip percentage can resolve legacy API token names without assuming
-- that a melee-only or spell-only rating is a unified Forever bonus.
local legacyRatings = {
    ITEM_MOD_HIT_MELEE_RATING_SHORT="hit", ITEM_MOD_HIT_SPELL_RATING_SHORT="hit", ITEM_MOD_HIT_RANGED_RATING_SHORT="hit",
    ITEM_MOD_CRIT_MELEE_RATING_SHORT="crit", ITEM_MOD_CRIT_SPELL_RATING_SHORT="crit", ITEM_MOD_CRIT_RANGED_RATING_SHORT="crit",
    ITEM_MOD_EXPERTISE_RATING_SHORT="expertise",
}
for stat,label in pairs({spellCrit="spell critical strike %",spellHit="spell hit %",spellHaste="spell haste %",
    haste="attack haste %",rangedDps="ranged weapon DPS",rangedAP="ranged attack power",holyDamage="Holy spell damage"}) do
    statOrder[#statOrder+1]=stat
    statNames[stat]=label
end
tokens.ITEM_MOD_RANGED_ATTACK_POWER_SHORT="rangedAP"
for token,entry in pairs({
    ITEM_MOD_CRIT_SPELL_RATING_SHORT={"spellCrit","CR_CRIT_SPELL"},ITEM_MOD_HIT_SPELL_RATING_SHORT={"spellHit","CR_HIT_SPELL"},
    ITEM_MOD_HASTE_SPELL_RATING_SHORT={"spellHaste","CR_HASTE_SPELL"},ITEM_MOD_HASTE_RATING_SHORT={"genericHaste","CR_HASTE_MELEE"},
    ITEM_MOD_HIT_MELEE_RATING_SHORT={"hit","CR_HIT_MELEE"},ITEM_MOD_CRIT_MELEE_RATING_SHORT={"crit","CR_CRIT_MELEE"},
    ITEM_MOD_HIT_RANGED_RATING_SHORT={"rangedHit","CR_HIT_RANGED"},ITEM_MOD_CRIT_RANGED_RATING_SHORT={"rangedCrit","CR_CRIT_RANGED"}
}) do ratings[token]=entry; legacyRatings[token]=nil end
ratings.ITEM_MOD_CRIT_RATING_SHORT={"genericCrit","CR_CRIT_MELEE"}
ratings.ITEM_MOD_HIT_RATING_SHORT={"genericHit","CR_HIT_MELEE"}
for _,stat in ipairs({"genericCrit","genericHit","genericHaste","rangedHit","rangedCrit"}) do
    statOrder[#statOrder+1]=stat; statNames[stat]=({genericCrit="critical strike %",genericHit="hit %",genericHaste="haste %",rangedHit="ranged hit %",rangedCrit="ranged crit %"})[stat]
end
statNames.hit,statNames.crit="Melee hit %","Melee crit %"
statNames.genericHit,statNames.genericCrit,statNames.genericHaste="Generic hit %","Generic crit %","Generic haste %"
statNames.haste="Melee haste %"
ratings.ITEM_MOD_HASTE_MELEE_RATING_SHORT={"haste","CR_HASTE_MELEE"}
for _,key in ipairs({"swingRate","swingDamage","procDps"}) do statOrder[#statOrder+1]=key end
statNames.procDps="On-hit DPS"
statNames.swingRate,statNames.swingDamage="SoR swings/sec","Command avg hit"
local fixedPatterns = {
    {"genericHaste","^equip: increases haste by ([%d%.]+)%%$"},
    {"crit","^equip: improves your chance to get a critical strike with melee attacks by ([%d%.]+)%%$"},
    {"hit","^equip: improves your chance to hit with melee attacks by ([%d%.]+)%%$"},
    {"holyDamage","^%+(%d+) holy spell damage$"},
    {"spellCrit","^equip: improves your chance to get a critical strike with spells by ([%d%.]+)%%$"},
    {"spellCrit","^equip: increases the critical effect chance of your spells by ([%d%.]+)%%$"},
    {"spellHit","^equip: improves your chance to hit with spells by ([%d%.]+)%%$"},
    {"spellHaste","^equip: increases spell haste by ([%d%.]+)%%$"},
    {"haste","^equip: increases attack speed by ([%d%.]+)%%$"},
    {"holyDamage","^equip: increases damage done by holy spells and effects by up to (%d+)$"},

    {"ap", "^equip: %+(%d+) attack power$"},
    {"ap", "^equip: increases attack power by (%d+)$"},
    {"defense", "^equip: increased defense %+(%d+)$"},
    {"defense", "^equip: increases defense by (%d+)$"},
    {"defense", "^%+(%d+) defense$"},
    {"genericHit", "^equip: improves your chance to hit by ([%d%.]+)%%$"},
    {"genericHit", "^equip: increases your chance to hit by ([%d%.]+)%%$"},
    {"genericHit", "^equip: increases hit chance by ([%d%.]+)%%$"},
    {"genericCrit", "^equip: improves your chance to get a critical strike by ([%d%.]+)%%$"},
    {"genericCrit", "^equip: increases your chance to get a critical strike by ([%d%.]+)%%$"},
    {"genericCrit", "^equip: increases critical strike chance by ([%d%.]+)%%$"},
    {"dodge", "^equip: increases your chance to dodge an attack by ([%d%.]+)%%$"},
    {"dodge", "^equip: increases your chance to dodge by ([%d%.]+)%%$"},
    {"parry", "^equip: increases your chance to parry an attack by ([%d%.]+)%%$"},
    {"parry", "^equip: increases your chance to parry by ([%d%.]+)%%$"},
    {"block", "^equip: increases your chance to block attacks with a shield by ([%d%.]+)%%$"},
    {"blockValue", "^equip: increases the block value of your shield by (%d+)$"},
    {"blockValue", "^(%d+) block$"},
    {"expertise", "^equip: reduces the chance for your attacks to be dodged or parried by ([%d%.]+)%%$"},
    {"expertise", "^equip: reduces the chance for your attacks to be parried or dodged by ([%d%.]+)%%$"},
    {"health", "^%+(%d+) health$"}, {"mana", "^%+(%d+) mana$"},
    {"hp5", "^equip: restores (%d+) health per 5 sec$"},
    {"hp5", "^equip: restores (%d+) health every 5 sec$"},
    {"hp5", "^%+(%d+) health per 5 sec$"},
    {"mp5", "^equip: restores (%d+) mana per 5 sec$"},
    {"mp5", "^equip: restores (%d+) mana every 5 sec$"},
    {"mp5", "^%+(%d+) mana per 5 sec$"},
}
for _,entry in ipairs({{"strength","strength"},{"agility","agility"},{"stamina","stamina"},{"intellect","intellect"},{"spirit","spirit"},
    {"genericCrit","critical strike chance"},{"genericHit","hit chance"},{"spellCrit","spell critical strike chance"}}) do
    local percent=entry[1]=="genericCrit" or entry[1]=="genericHit" or entry[1]=="spellCrit"
    fixedPatterns[#fixedPatterns+1]={entry[1],"^%+([%d%.]+)"..(percent and "%%" or "").." "..entry[2].."$"}
end
fixedPatterns[#fixedPatterns+1]={"expertise","^equip: reduces chance to be dodged or parried by ([%d%.]+)%%$"}
fixedPatterns[#fixedPatterns+1]={"expertise","^equip: reduces the chance to be dodged or parried by ([%d%.]+)%%$"}
local ratingLabels = {hit="ITEM_MOD_HIT_RATING_SHORT",["critical strike"]="ITEM_MOD_CRIT_RATING_SHORT",dodge="ITEM_MOD_DODGE_RATING_SHORT",parry="ITEM_MOD_PARRY_RATING_SHORT",block="ITEM_MOD_BLOCK_RATING_SHORT",defense="ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"}
local situational = {}
for index, school in ipairs({"holy","fire","nature","frost","shadow","arcane"}) do
    local stat=school.."Resistance"
    tokens["RESISTANCE"..index.."_NAME"]=stat
    statOrder[#statOrder+1]=stat; statNames[stat]=school.." resist"
    fixedPatterns[#fixedPatterns+1]={stat,"^%+(%d+) "..school.." resistance$"}
    situational[stat]=true
end
for _, weapon in ipairs({"swords","two-handed swords","axes","two-handed axes","maces","two-handed maces","daggers","staves","polearms","bows","guns","crossbows","fist weapons"}) do
    local stat="skill_"..weapon
    statOrder[#statOrder+1]=stat; statNames[stat]=weapon.." skill"
    fixedPatterns[#fixedPatterns+1]={stat,"^equip: increased "..weapon:gsub("%-","%%-").." %+(%d+)$"}
    fixedPatterns[#fixedPatterns+1]={stat,"^equip: increases your skill in "..weapon:gsub("%-","%%-").." by (%d+)$"}
    situational[stat]=true
end
local function public(value)
    return not issecretvalue or not issecretvalue(value)
end
-- A thrown weapon fits slot 18 but cannot fire Hunter shots.
local function hunterThrown(location)
    return location=="INVTYPE_THROWN" and select(2,UnitClass("player"))=="HUNTER"
end
local function comparisonSlots(location)
    if hunterThrown(location) then return end
    if location == "INVTYPE_WEAPON" or location == "INVTYPE_WEAPONOFFHAND" then
        -- Ask the client about the learned capability, not merely the class.
        -- Missing/restricted API: conservatively allow main-hand weapons only.
        local canDual = false
        if CanDualWield then
            local ok, result = pcall(CanDualWield)
            canDual = ok and public(result) and (result == true or result == 1)
        end
        if location == "INVTYPE_WEAPONOFFHAND" then return canDual and {17} or nil end
        return canDual and {16,17} or {16}
    end
    return slots[location]
end
G.comparisonSlots=comparisonSlots
-- Refreshable buff model. Additional cast triggers need their own usage estimate.
local function castBuff(text)
    local spell,heal,damage,duration=text:match("^equip: your casts of ([%a ']+) in combat grant up to (%d+) increased healing and up to (%d+) increased damage for (%d+) sec$")
    if spell~="holy light" or tonumber(duration)<=0 then return end
    local interval=G.holyLightInterval() or 0
    local uptime=interval>0 and math.min(1,tonumber(duration)/interval) or 0
    return {spell="Holy Light",seconds=tonumber(duration),interval=interval,uptime=uptime,
        healing=tonumber(heal)*uptime,damage=tonumber(damage)*uptime}
end
local function buffSummary(buff)
    local cadence=buff.interval>0 and string.format("one cast every %g sec",buff.interval) or "no casts assumed"
    return string.format("%s in combat: %g sec buff, %s. Est. %.0f%% uptime: %+.1f healing power, %+.1f spell damage.",
        buff.spell,buff.seconds,cadence,buff.uptime*100,buff.healing,buff.damage)
end
-- The client writes "5 Min" as "5 |4Min:Min;" and leaves the choice to the font.
local function plural(s) return (s:gsub("|4([^:;]*):[^;]*;","%1")) end
-- Sustained average when used on cooldown. Require the full effect and a stated cooldown.
local function useEffect(text)
    local body,n,unit=text:match("^use: (.-)%.? %(([%d%.]+) (%a+) cooldown%)$")
    local scale=({sec=1,min=60,hr=3600,hour=3600})[unit]
    local cooldown=scale and tonumber(n) and tonumber(n)*scale
    if not cooldown or cooldown<=0 then return end
    local zone=" this effect is doubled in wasteland and haunted areas"
    local zoned=body:sub(-#zone)==zone
    if zoned then body=body:sub(1,-#zone-1):gsub("%.$","") end
    local low,high=body:match("^restores (%d+) to (%d+) mana$")
    if not low then low=body:match("^restores (%d+) mana$"); high=low end
    if low and tonumber(high)>=tonumber(low) then
        local mp5=(tonumber(low)+tonumber(high))*.5*5/cooldown
        return {mp5=mp5,note=string.format("On use every %g sec: %.1f mana per 5 sec on average%s.",
            cooldown,mp5,zoned and " (base effect outside bonus areas)" or "")}
    end
    if zoned then return end
    local effect,seconds=body:match("^(.-) for (%d+) sec$")
    if not effect or tonumber(seconds)<=0 then return end
    local healing,damage=effect:match("^increases healing done by spells and effects by up to (%d+) and damage done by spells and effects by up to (%d+)$")
    local power=effect:match("^increases damage and healing done by magical spells and effects by up to (%d+)$")
    healing=healing or power or effect:match("^increases healing done by spells and effects by up to (%d+)$")
    damage=damage or power
    if not healing then return end
    local uptime=math.min(1,tonumber(seconds)/cooldown)
    healing,damage=tonumber(healing)*uptime,(tonumber(damage) or 0)*uptime
    return {healing=healing,damage=damage,note=string.format("On use: %s sec every %g sec. Est. %.0f%% uptime: %+.1f healing power, %+.1f spell damage.",
        seconds,cooldown,100*uptime,healing,damage)}
end
-- Set bonuses. The client shows "(3) Set: text" until the bonus is active, then
-- only "Set: text", so remember the number of pieces from when it was visible.
local setGuess,setRead={},{}
local function setBook()
    if not ForeverQOLDB then return {} end
    ForeverQOLDB.setBonuses=type(ForeverQOLDB.setBonuses)=="table" and ForeverQOLDB.setBonuses or {}
    return ForeverQOLDB.setBonuses
end
local function setLine(text)
    local n,body=text:match("^%((%d+)%) [Ss]et: *(.*)$")
    if not n then body=text:match("^[Ss]et: *(.*)$") end
    return body,tonumber(n)
end
local function learnSet(name,lines)
    local book=setBook()
    local known=book[name]
    for text in pairs(known or {}) do if text:find("|4",1,true) then known[text]=nil; setRead[name]=nil end end
    local whole=#lines>0
    for _,line in ipairs(lines) do if line[1]=="" or not line[2] then whole=false end end
    if whole then
        -- Nothing active and every text loaded: this is the complete, current list.
        local same=known~=nil
        local fresh,count={},0
        for _,line in ipairs(lines) do
            if not fresh[line[1]] then count=count+1 end
            fresh[line[1]]=line[2]
            if not known or known[line[1]]~=line[2] then same=false end
        end
        for _ in pairs(known or {}) do count=count-1 end
        if not same or count~=0 then book[name]=fresh; setRead[name]=nil end
        setGuess[name]=nil
        return
    end
    for i,line in ipairs(lines) do
        local text,n=line[1],line[2]
        if text~="" then
            if n then
                if not known then known={}; book[name]=known end
                if known[text]~=n then known[text]=n; setRead[name]=nil end
                if setGuess[name] then setGuess[name][text]=nil end
            elseif not (known and known[text]) then
                -- Bonuses come in order, one more piece each time.
                setGuess[name]=setGuess[name] or {}
                if setGuess[name][text]~=i+1 then setGuess[name][text]=i+1; setRead[name]=nil end
            end
        end
    end
end
local function bonusStats(text)
    local body=text:lower():gsub("%s+$",""):gsub("%.$","")
    if body:match("^%+%d+ all resistances$") then return {} end
    local both=body:match("^increases damage and healing done by magical spells and effects by up to (%d+)$")
    if both then return {damage=tonumber(both),healing=tonumber(both)} end
    local heal,damage=body:match("^increases healing done by spells and effects by up to (%d+) and damage done by spells and effects by up to (%d+)$")
    heal=heal or body:match("^increases healing done by spells and effects by up to (%d+)$")
    if heal then return {healing=tonumber(heal),damage=tonumber(damage)} end
    local armor=body:match("^%+(%d+) armor$")
    if armor then return {armor=tonumber(armor)} end
    for _,form in ipairs({"equip: "..body,body}) do
        local spell=form:match("^equip: increases damage done by magical spells and effects by up to (%d+)$")
        if spell then return {damage=tonumber(spell)} end
        for _,rule in ipairs(fixedPatterns) do
            local n=form:match(rule[2])
            if n then return {[rule[1]]=tonumber(n)} end
        end
    end
end
local function setBonuses(name)
    local list=setRead[name]
    if list then return list end
    list={}
    for _,source in ipairs({setBook()[name] or {},setGuess[name] or {}}) do
        for text,n in pairs(source) do list[#list+1]={n=n,text=text,values=bonusStats(text)} end
    end
    table.sort(list,function(a,b) if a.n==b.n then return a.text<b.text end return a.n<b.n end)
    setRead[name]=list
    return list
end
local recordSets=setmetatable({},{__mode="k"})
local function recordSet(record)
    local line=record and record.set
    if type(line)~="string" then return end
    local name=recordSets[record]
    if name==nil then
        name=line:match("^(.-) %(%d+/%d+%)$") or false
        recordSets[record]=name
        local lines={}
        for _,effect in ipairs(name and record.effects or {}) do
            local body,n=setLine((plural(effect):gsub("%s+$","")))
            if body then lines[#lines+1]={body,n} end
        end
        -- A saved item can be older than the live list. Only fill gaps.
        if name and not setBook()[name] then learnSet(name,lines) end
    end
    return name or nil
end
-- Persist only the inputs to character-dependent calculations.
local function parse(link,meta)
    if not C_Item or not C_Item.GetItemStats then return end
    local stats = C_Item.GetItemStats(link)
    if not public(stats) or type(stats)~="table" then return end
    local values, fallback, pending = {}, {}, {}
    local trigger,activeUse,weaponSpeed,weaponDamage
    local weaponEffects
    local partial, unique, restricted = false, false, false
    local setName,setLines
    local function add(stat, value)
        fallback[stat]=(fallback[stat] or 0)+tonumber(value)
    end
    for token, value in pairs(stats) do
        if not public(token) or not public(value) then return end
        if type(value) == "number" and value ~= 0 then
            local stat = tokens[token]
            if stat then values[stat]=values[stat] and math.max(values[stat],value) or value
            elseif ratings[token] or legacyRatings[token] then pending[token]=value
            else partial=true end
        end
    end
    local tooltip = C_TooltipInfo and C_TooltipInfo.GetHyperlink(link)
    if meta and C_TooltipInfo and (not public(tooltip) or not tooltip or not tooltip.lines or not tooltip.lines[1]) then return end
    local locale = GetLocale()
    if public(tooltip) and tooltip and (locale == "enUS" or locale == "enGB") then
        for _, line in ipairs(tooltip.lines or {}) do
            for _,color in ipairs({line.leftColor or false,line.rightColor or false}) do
                if color and public(color.r) and public(color.g) and public(color.b)
                    and color.r and color.r>.9 and color.g<.25 and color.b<.25 then restricted=true end
            end
            if not public(line.leftText) then return end
            local text=line.leftText or ""
            text = plural(text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            local plain = text:lower():gsub("%s+$", ""):gsub("%.$", "")
            if plain:match("^%d+%s*%-%s*%d+.*damage") then
                weaponDamage=text
                if public(line.rightText) then weaponSpeed=tonumber((line.rightText or ""):match("([%d%.]+)")) end
            elseif plain:match("^chance on hit:") or plain:match("^equip:") and plain:find("chance on hit") then
                if not meta then
                    weaponEffects=weaponEffects or {}
                    weaponEffects[#weaponEffects+1]=plain
                end
            elseif not meta and plain:match("^equip:") and (plain:find("undead") or plain:find("demon")) then
                weaponEffects=weaponEffects or {}
                weaponEffects[#weaponEffects+1]=plain
            end
            if meta then
                if plain:match("^equip:") or plain:match("^use:") or plain:match("^chance on hit:") or plain:find("set:",1,true) then
                    meta.effects=meta.effects or {}
                    table.insert(meta.effects,text)
                elseif plain:match("^classes:") then meta.classes=text
                elseif plain:match("^unique") then meta.uniqueRule=text
                elseif plain:match("^requires ") then
                    meta.requirements=meta.requirements or {}
                    table.insert(meta.requirements,text)
                elseif plain:match("%(%d+/%d+%)$") then meta.set=text
                elseif weaponDamage==text then meta.damage,meta.speed=weaponDamage,weaponSpeed
                end
            end
            if plain=="unique" or plain=="unique-equipped" then unique=true
            elseif plain:match("^unique%-equipped:") or plain:match("^enchanted:") or plain:match("^socket bonus:") then partial=true end
            local recognized = false
            setName=setName or text:match("^(.-) %(%d+/%d+%)$")
            local bonus,pieces=setLine((text:gsub("%s+$","")))
            if bonus then
                setLines=setLines or {}
                setLines[#setLines+1]={bonus,pieces}
                recognized=true -- valued against the pieces worn, not per item
            end
            -- Tooltip expectation per qualifying incoming hit. No assumed mob count or swing rate.
            local effect=plain:gsub("%s+"," ")
            if not activeUse and effect:find("use: ",1,true)==1 then
                activeUse=useEffect(effect)
                recognized=activeUse~=nil
            end
            if effect:find("equip: your casts of ",1,true)==1 then
                if castBuff(effect) then trigger=effect; recognized=true end
            end
            local chance,amount=effect:match("^equip: when struck[,]? has a ([%d%.]+)%% chance of stealing (%d+) life from the attacker over [%d%.]+ sec$")
            if chance and tonumber(chance) and tonumber(chance)<=100 then
                add("drainPerHit",tonumber(chance)*tonumber(amount)/100)
                recognized=true
                partial=true -- full ticks, mitigation and effective healing depend on the pull
            end
            local reflected=effect:match("^equip: when struck in combat[,]? inflicts (%d+) %a+ damage to the attacker$")
            if reflected then
                add("reflectPerHit",reflected)
                recognized=true
                partial=true
            end
            -- Match complete, unconditional sentences. No proc or on-use parsing.
            local healing, damage = plain:match("^equip: increases healing done by up to (%d+) and damage done by up to (%d+) for all magical spells and effects$")
            if not healing then
                healing, damage = plain:match("^equip: increases healing done by spells and effects by up to (%d+) and damage done by up to (%d+)$")
            end
            if not healing then
                healing, damage = plain:match("^equip: increases healing done by spells and effects by up to (%d+) and damage done by spells and effects by up to (%d+)$")
            end
            if healing then add("healing",healing); add("damage",damage); recognized=true end
            local both = plain:match("^equip: increases damage and healing done by magical spells and effects by up to (%d+)$")
            both=both or plain:match("^%+(%d+) spell damage and healing$")
            if both then add("power",both); recognized=true end
            local heal = plain:match("^equip: increases healing done by spells and effects by up to (%d+)$")
            heal=heal or plain:match("^%+(%d+) healing$")
            if heal then add("healing",heal); recognized=true end
            local spellDamage = plain:match("^equip: increases damage done by magical spells and effects by up to (%d+)$")
                or plain:match("^%+(%d+) spell damage$")
            if spellDamage then add("damage",spellDamage); recognized=true end
            for _, rule in ipairs(fixedPatterns) do
                local amount = plain:match(rule[2])
                if amount then add(rule[1],amount); recognized=true; break end
            end
            for label, token in pairs(ratingLabels) do
                local amount=plain:match("^equip: increases "..label.." rating by (%d+)$")
                    or plain:match("^equip: improves "..label.." rating by (%d+)$")
                if amount then pending[token]=pending[token] or tonumber(amount); recognized=true end
            end
            local armor = plain:match("^%+(%d+) armor$") or plain:match("^equip: %+(%d+) armor$")
            if armor and values.armor then recognized=true end -- API total already includes bonus armor.
            local dps = plain:match("^%(([%d%.]+) damage per second%)$")
            if dps then values.dps=tonumber(dps); recognized=true end
            if not recognized and plain:match("^%+[%d%.]+") then partial=true end
            if not recognized and (plain:match("^equip:") or plain:match("^use:")
                or plain:match("^chance on hit:") or plain:find("set:",1,true)) then partial=true end
        end
    else partial=true end
    if setName and setLines then learnSet(setName,setLines) end
    -- Tooltip percentages/skill points take precedence over ambiguous ratings.
    for _,pair in ipairs({{"CRIT","crit"},{"HIT","hit"},{"HASTE","haste"}}) do
        local base="ITEM_MOD_"..pair[1]
        if pending[base.."_RATING_SHORT"] then
            for _,scope in ipairs({"MELEE","SPELL","RANGED"}) do
                local specific=base.."_"..scope.."_RATING_SHORT"
                if pending[specific]==pending[base.."_RATING_SHORT"] then pending[specific]=nil end
            end
        end
    end
    for _,key in ipairs({"crit","hit"}) do
        local generic=key=="crit" and "genericCrit" or "genericHit"
        if fallback[generic] then
            for token,definition in pairs(ratings) do
                if definition[1]:lower():find(key,1,true) then pending[token]=nil end
            end
        end
    end
    -- AH records already store weapon lines and effects in the catalog.
    return {set=not meta and setLines and setName or nil,speed=not meta and weaponSpeed or nil,weaponDamage=not meta and weaponDamage or nil,
        weaponEffects=weaponEffects,values=values, fallback=next(fallback) and fallback, ratings=next(pending) and pending,
        trigger=trigger,activeUse=activeUse,partial=partial or nil,unique=unique or nil},restricted
end
-- Only value a direct hit with an explicit probability and damage. No implicit
-- triggers per minute, hidden cooldowns, dots, or assumptions about extra targets.
local function directProc(text,speed)
    if not speed or speed<=0 then return end
    local chance,body=text:match("^equip: ([%d%.]+)%% chance on hit to (.+)$")
    chance=tonumber(chance)
    if not chance or chance<=0 or chance>100 then return end
    local lo,hi=body:match("^deal (%d+) to (%d+) %a+ damage$")
    if not lo then lo=body:match("^deal (%d+) %a+ damage$"); hi=lo end
    if lo and tonumber(hi)>=tonumber(lo) then
        return (tonumber(lo)+tonumber(hi))*.5*chance/100/speed
    end
end
local empty={}
local function resolve(raw,equip,restricted,record,batch)
    local values={}
    for stat,v in pairs(raw.values) do values[stat]=v end
    local fallback,pending=raw.fallback or empty,raw.ratings or empty
    local partial,unique=raw.partial,raw.unique
    local hybrid=G.shockadin()
    local buff,activeUse=raw.trigger and castBuff(raw.trigger),raw.activeUse
    -- Records saved before these wordings were known.
    if record and partial and not (activeUse and values.expertise) then
        for _,effect in ipairs(record.effects or empty) do
            local first=effect:sub(1,4)
            if first=="Use:" and not activeUse then
                activeUse=useEffect((plural(effect):lower():gsub("%s+"," "):gsub("%.$","")))
            elseif first=="Equi" and not values.expertise then
                local n=effect:lower():match("^equip: reduces chance to be dodged or parried by ([%d%.]+)%%")
                if n then values.expertise=tonumber(n) end
            end
        end
    end
    for token, value in pairs(pending) do
        local definition = ratings[token]
        local stat = definition and definition[1] or legacyRatings[token]
        local unified=hybrid and definition and (stat:lower():find("crit") and fallback.genericCrit
            or stat:lower():find("hit") and fallback.genericHit or stat:lower():find("haste") and fallback.genericHaste)
        if definition and not unified and not fallback[stat] and not values[stat] then
            local index = definition and _G[definition[2]]
            if index and GetCombatRatingBonusForCombatRatingValue then
                local ok, converted = pcall(GetCombatRatingBonusForCombatRatingValue,index,value)
                if ok and public(converted) and type(converted)=="number" and converted>0 then
                    values[stat]=converted
                else partial=true end
            else partial=true end
        end
    end
    for token in pairs(pending) do
        local stat=legacyRatings[token]
        if stat and not fallback[stat] and not values[stat] then partial=true end
    end
    -- Preserve explicit healing AND damage. Shared spell power is a floor for
    -- either channel, never added again to the same bonus.
    local power=math.max(values.power or 0,fallback.power or 0)
    local damage=math.max(values.damage or 0,(fallback.damage or 0)+(fallback.power or 0),power)
    local healing=math.max(values.healing or 0,(fallback.healing or 0)+(fallback.power or 0),power)
    if hybrid and fallback.healing and not fallback.power then
        -- An explicit split overrides ambiguous API spell power.
        damage=fallback.damage or values.damage or 0
    end
    if buff then
        healing=healing+buff.healing
        damage=damage+buff.damage
    end
    if activeUse then
        healing=healing+(activeUse.healing or 0)
        damage=damage+(activeUse.damage or 0)
    end
    values.power=nil
    if damage>0 then values.damage=damage end
    if healing>0 then values.healing=healing end
    -- Do not invent one-third damage when the item doesn't report it: ambiguous
    -- healing-only data stays amber until the actual tooltip/API provides both.

    for stat, value in pairs(fallback) do
        if stat~="power" and stat~="damage" and stat~="healing" then
            -- The API reports only a shield's bonus block value. The text has its own block too.
            if values[stat]==nil or stat=="blockValue" and value>values[stat] then values[stat]=value end
        end
    end
    if activeUse and activeUse.mp5 then values.mp5=(values.mp5 or 0)+activeUse.mp5 end
    -- "known": every line was read, but resistance and weapon skill get no points.
    for stat, value in pairs(values) do if situational[stat] and value~=0 then partial=partial or "known" end end
    if equip=="INVTYPE_RANGED" or equip=="INVTYPE_RANGEDRIGHT" or equip=="INVTYPE_THROWN" then
        values.rangedDps=values.dps; values.dps=nil
    end
    local blockActive=true
    if values.block or values.blockValue then
        local location=equip
        local offhandLocation
        if batch then offhandLocation=batch.offType
        else
            local offhand=G.worn(17)
            if public(offhand) and offhand then offhandLocation=select(4,C_Item.GetItemInfoInstant(offhand)) end
        end
        blockActive=location=="INVTYPE_SHIELD" or offhandLocation=="INVTYPE_SHIELD"
        if not blockActive then partial=true end
    end
    local note=buff and buffSummary(buff)
    if activeUse then note=note and (note.."\n"..activeUse.note) or activeUse.note end
    local speed=raw.speed or (record and rawget(record,"speed"))
    local line=raw.weaponDamage or (record and rawget(record,"damage"))
    local two=equip=="INVTYPE_2HWEAPON"
    if hybrid then
        local function annotate(s) note=note and (note.."\n"..s) or s end
        local conditionalAP,conditionalDamage,proc
        local effects=record and (not batch or raw.partial) and record.effects or raw.weaponEffects
        if effects then
            -- Old compact rows retain the original effect strings. Never mutate them.
            for _,effect in ipairs(effects) do
                local t=effect:lower():gsub("%.$","")
                if t:match("^equip:") and (t:find("undead") or t:find("demon")) then
                    if t:find("attack power") then conditionalAP=true else conditionalDamage=true end
                end
                if t:find("chance on hit",1,true) then
                    local dps=directProc(t,speed)
                    if dps then
                        values.procDps=(values.procDps or 0)+dps
                        annotate("On-hit estimate assumes landed swings, before mitigation.")
                    else proc=true end
                end
                for i=1,3 do
                    local rule=fixedPatterns[i]
                    local n=t:match(rule[2])
                    if n and not values[rule[1]] then values[rule[1]]=tonumber(n) end
                end
            end
        end
        if conditionalDamage then
            -- Do not let an API aggregate turn a restricted tooltip into flat power.
            values.damage=(fallback.damage or 0)+(fallback.power or 0)+(buff and buff.damage or 0)
                +(activeUse and activeUse.damage or 0)
            values.holyDamage=fallback.holyDamage
        end
        if conditionalAP then values.ap=fallback.ap end
        if conditionalDamage or conditionalAP then
            annotate("Undead/Demon bonus excluded.")
            partial=true
        end
        if proc then annotate("On-hit proc unscored."); partial=true end
        if two or equip=="INVTYPE_WEAPON" or equip=="INVTYPE_WEAPONMAINHAND" then
            local low,high
            if type(line)=="string" then low,high=line:match("(%d+)%s*%-%s*(%d+)") end
            if speed and speed>0 and (low or values.dps) then
                local mean=low and (tonumber(low)+tonumber(high))*.5 or values.dps*speed
                values.dps=values.dps or mean/speed
                local seal=batch and batch.seal or G.shoppingFilters().seal
                if seal=="righteousness" then values.swingRate=1/speed
                elseif seal=="command" then values.swingDamage=mean end
                if not batch then annotate(("%.2fs / %.1f avg / %s"):format(speed,mean,seal)) end
            else partial=true; annotate("Weapon speed or damage unavailable.") end
        end
    end
    return {set=raw.set or recordSet(record),speed=speed,two=two,values=values,effectNote=note,buff=buff,partial=partial,unique=unique,blockActive=blockActive,restricted=restricted}
end

local function readItem(link)
    local raw,restricted=parse(link)
    if raw then return resolve(raw,select(4,C_Item.GetItemInfoInstant(link)),restricted) end
end
function G.captureEquipment(link,meta)
    local raw,red=parse((link:gsub("(item:%d+:)[1-9]%d*","%10",1)),meta)
    return raw,red
end
function G.localEquipment(record,batch)
    return resolve(record.raw,record.slot,false,record,batch)
end
-- On another character only the red requirement check needs the live client.
function G.checkRequirements(link)
    if not C_TooltipInfo then return true end
    local tip=C_TooltipInfo.GetHyperlink(link)
    if not public(tip) or not tip or not tip.lines or not tip.lines[1] then return end
    for _,line in ipairs(tip.lines) do
        for _,color in ipairs({line.leftColor or false,line.rightColor or false}) do
            if color and public(color.r) and public(color.g) and public(color.b)
                and color.r and color.r>.9 and color.g<.25 and color.b<.25 then return false end
        end
    end
    return true
end
-- Parsed totals depend on the full item variant, shield state and level-based rating conversions.
local parsed={}
local count=0
local function snapshot(link)
    -- Score the same variant without its applied enchant. Keep suffix and bonus fields intact.
    link=link:gsub("(item:%d+:)[1-9]%d*","%10",1)
    local now=GetTime()
    local key=G.gearTag()..link
    local cached=parsed[key]
    if cached and now-cached.time<2 then return cached.item end
    local item=readItem(link)
    if item and not item.partial and not item.buff then
        if count>=192 then parsed={}; count=0 end
        if not parsed[key] then count=count+1 end
        parsed[key]={item=item,time=now}
    end
    return item
end
local invalidator=CreateFrame("Frame")
invalidator:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
invalidator:RegisterEvent("PLAYER_LEVEL_UP")
invalidator:RegisterEvent("GET_ITEM_INFO_RECEIVED")
function G.invalidateItems() parsed={}; count=0 end
invalidator:SetScript("OnEvent",G.invalidateItems)
local function score(item,parts,weights)
    local result=0
    for stat,value in pairs(item.values) do
        if stat~="damage" and stat~="healing" and (item.blockActive or (stat~="block" and stat~="blockValue")) then
            local points=value*(weights and weights[stat] or G.weight(stat))
            if item.two and G.shockadin() and (stat=="dps" or stat=="swingRate" or stat=="swingDamage") then
                points=points*(1+.02*math.min(3,G.talent("Two-Handed Weapon Specialization")))
            end
            result=result+points
            if parts then parts[stat]=points end
        end
    end
    local damage,healing=item.values.damage or 0,item.values.healing or 0
    local shared=math.min(damage,healing)
    local dw,hw=weights and weights.damage or G.weight("damage"),weights and weights.healing or G.weight("healing")
    local damagePoints=(damage-shared)*dw+(dw>hw and shared*dw or 0)
    local healingPoints=(healing-shared)*hw+(dw<=hw and shared*hw or 0)
    if parts then parts.damage=damagePoints; parts.healing=healingPoints end
    return result+damagePoints+healingPoints
end
-- Hit is marginal to the gear that stays on. Compute the allowance once per
-- slot per job, never per catalog record. Generic hit buys both channels once.
local function inventory(cache,slot)
    if cache and cache.gear then return cache.gear[slot] end
    return G.worn(slot)
end
function G.shoppingContext(links)
    local gear={}
    for slot=1,18 do if links[slot]~="" then gear[slot]=links[slot] end end
    local weights=setmetatable({},{__index=function(t,k)
        local n=G.weight(k)
        t[k]=n
        return n
    end})
    return {gear=gear,weights=weights,seal=G.shoppingFilters().seal,
        mainType=gear[16] and select(4,C_Item.GetItemInfoInstant(gear[16])),
        offType=gear[17] and select(4,C_Item.GetItemInfoInstant(gear[17]))}
end
local function allowance(slot,both,cache)
    local key=both and "hands" or slot
    if cache[key] then return cache[key] end
    local melee,spell=G.hitTargets()
    local precision=math.min(3,G.talent("Precision"))
    melee=(melee or math.huge)-precision
    spell=(spell or math.huge)-precision-4*math.min(2,G.talent("Divine Precision"))
    local missing=false
    for i=1,18 do
        if i~=slot and not (both and i==17) then
            local link=inventory(cache,i)
            if public(link) and link then
                local item=cache[link] or snapshot(link)
                cache[link]=item
                if item then
                    local v=item.values
                    melee=melee-(v.genericHit or 0)-(v.hit or 0)
                    spell=spell-(v.genericHit or 0)-(v.spellHit or 0)
                else missing=true end
            end
        end
    end
    local room={melee=math.max(0,melee),spell=math.max(0,spell),missing=missing}
    cache[key]=room
    return room
end
local function adjustHit(v,other,room,parts)
    local function total(k) return (v[k] or 0)+(other and other[k] or 0) end
    local g,m,s=total("genericHit"),total("hit"),total("spellHit")
    local gm,gs=math.min(room.melee,g),math.min(room.spell,g)
    local shared=math.min(gm,gs)
    local gw,mw,sw=G.weight("genericHit"),G.weight("hit"),G.weight("spellHit")
    local gc=(shared-g)*gw+(gm-shared)*math.min(gw,mw)+(gs-shared)*math.min(gw,sw)
    local mc=(math.min(m,room.melee-gm)-m)*mw
    local sc=(math.min(s,room.spell-gs)-s)*sw
    if parts then
        parts.genericHit=(parts.genericHit or 0)+gc
        parts.hit=(parts.hit or 0)+mc
        parts.spellHit=(parts.spellHit or 0)+sc
    end
    return gc+mc+sc
end
-- Which set bonuses a swap adds or breaks. slots: the equipped slots it empties.
local function itemID(link) return link and link:match("item:(%d+)") end
local function wornSets(cache)
    if cache and cache.sets then return cache.sets end
    local sets,where={},{}
    for slot=1,18 do
        local link=inventory(cache,slot)
        if public(link) and link then
            local item=cache and cache[link] or snapshot(link)
            if cache then cache[link]=item end
            if not item then sets.missing=true
            elseif item.set then
                sets[item.set]=sets[item.set] or {}
                sets[item.set][slot]=itemID(link)
                where[slot]=item.set
            end
        end
    end
    sets={pieces=sets,where=where,missing=sets.missing}
    sets.pieces.missing=nil
    if cache then cache.sets=sets end
    return sets
end
local bothHands,oneSlot={16,17},setmetatable({},{__index=function(t,k) t[k]={k}; return t[k] end})
local function setShift(item,link,slots,cache,weights)
    local sets=wornSets(cache)
    local first,second=sets.where[slots[1]],slots[2] and sets.where[slots[2]]
    if not item.set and not first and not second then return end
    local names={}
    for _,name in ipairs({item.set or false,first or false,second or false}) do if name then names[name]=true end end
    local out={gained=0,lost=0,defense=0,notes={}}
    for name in pairs(names) do
        local before,after,had,has={},{},0,0
        for slot,id in pairs(sets.pieces[name] or {}) do
            if not before[id] then before[id]=true; had=had+1 end
            local leaves=false
            for _,s in ipairs(slots) do if s==slot then leaves=true end end
            if not leaves and not after[id] then after[id]=true; has=has+1 end
        end
        local id=itemID(link)
        if item.set==name and id and not after[id] then has=has+1 end
        for _,bonus in ipairs(setBonuses(name)) do
            local was,now=had>=bonus.n,has>=bonus.n
            if was~=now then
                local points=bonus.values and score({values=bonus.values,blockActive=true},nil,weights) or 0
                if now then out.gained=out.gained+points else out.lost=out.lost+points end
                out.defense=out.defense+(now and 1 or -1)*(bonus.values and bonus.values.defense or 0)
                if not bonus.values then out.unscored=true end
                out.notes[#out.notes+1]={now,bonus.n,bonus.text,bonus.values~=nil,points}
            end
        end
    end
    if sets.missing then out.unscored=true end
    if #out.notes>0 or out.unscored then return out end
end
-- Extra worth of Defense until the player can no longer be critically hit.
local lastDefense
local function defenseSkill(cache)
    if cache and cache.defense then return cache.defense end
    local total
    -- The game only knows the skill you have in the gear you are wearing.
    local elsewhere=G.comparison()
    if UnitDefenseSkill and not elsewhere then
        local ok,base,extra=pcall(UnitDefenseSkill,"player")
        if ok and public(base) and public(extra) and type(base)=="number" and base>0 then
            total=base+(tonumber(extra) or 0)
            lastDefense=total
        end
    end
    if not elsewhere then total=total or lastDefense end
    if not total then
        local ok,level=pcall(UnitLevel,"player")
        total=(ok and public(level) and level or 60)*5+4*math.min(5,G.anticipation())
        for slot=1,18 do
            local link=inventory(cache,slot)
            local item=public(link) and link and snapshot(link)
            if item then total=total+(item.values.defense or 0) end
        end
    end
    if cache then cache.defense=total end
    return total
end
local function defenseExtra(new,old,cache)
    if new==old then return 0,0 end
    local goal,each=G.defenseGoal()
    if not goal then return 0,0 end
    local room=math.max(0,goal-(defenseSkill(cache)-old))
    return math.min(new,room)*each,math.min(old,room)*each
end
-- Changes in other slots that move the value of every comparison.
function G.gearState()
    local parts={}
    for name,pieces in pairs(wornSets().pieces) do
        local list={}
        for slot,id in pairs(pieces) do list[#list+1]=slot.."="..id end
        table.sort(list)
        parts[#parts+1]=name..":"..table.concat(list,",")
    end
    table.sort(parts)
    local goal=G.defenseGoal()
    if goal then parts[#parts+1]=math.max(0,defenseSkill()-goal+60) end
    return table.concat(parts,";")
end
local function setNote(shift)
    local lines={}
    for _,n in ipairs(shift and shift.notes or empty) do
        lines[#lines+1]=(n[1] and "|cff55ee55Set bonus gained" or "|cffff6655Set bonus lost")
            ..(" (%d): "):format(n[2])..n[3]..(n[4] and "" or " (not scored)").."|r"
    end
    return #lines>0 and table.concat(lines,"\n") or nil
end
local function hasHit(v) return v and (v.genericHit or v.hit or v.spellHit) end
-- Return the largest legal single-slot gain. A two-hander replaces both hands.
function G.shoppingGain(link,guideRank,item,location,wornCache,slotsForItem)
    location=location or select(4,C_Item.GetItemInfoInstant(link))
    local function equipped(key)
        if not wornCache then return snapshot(key) end
        if not wornCache[key] then wornCache[key]=snapshot(key) end
        return wornCache[key]
    end
    -- The caller supplies a fresh worn cache for each scoring job.
    local function wornScore(old)
        if not wornCache then return score(old) end
        if not wornCache[old] then wornCache[old]=score(old) end
        return wornCache[old]
    end
    if slotsForItem and hunterThrown(location) then return end
    local candidates=slotsForItem or comparisonSlots(location)
    if not candidates then return end
    item=item or snapshot(link)
    if not item then return nil,true,link end
    if item.restricted then return end
    local mainType
    if wornCache and wornCache.gear then mainType=wornCache.mainType
    elseif candidates[1]==16 or candidates[1]==17 then
        local main=G.worn(16)
        mainType=main and select(4,C_Item.GetItemInfoInstant(main))
    end
    local uniqueSlot
    if item.unique then
        for _,slot in ipairs(candidates) do
            local worn=inventory(wornCache,slot)
            if worn and worn:match("item:(%d+)")==link:match("item:(%d+)") then uniqueSlot=slot end
        end
    end
    local rawScore=score(item,nil,wornCache and wornCache.weights)
    local best,incomplete
    for _,slot in ipairs(candidates) do
        if (not uniqueSlot or slot==uniqueSlot) and
            not ((slot==16 or slot==17) and mainType=="INVTYPE_2HWEAPON" and location~="INVTYPE_2HWEAPON") then
            local worn=inventory(wornCache,slot)
            local old=worn and equipped(worn)
            local points,other=rawScore,nil
            local baseline=old and wornScore(old) or 0
            if worn and not old then incomplete=worn end
            local complete=not worn or old
            local partial=item.partial or (old and old.partial)
            if location=="INVTYPE_2HWEAPON" then
                local off=inventory(wornCache,17)
                if off then
                    other=equipped(off)
                    if not other then incomplete=off end
                    complete=complete and other
                    if other then baseline=baseline+wornScore(other); partial=partial or other.partial end
                end
            end
            if G.shockadin() and (hasHit(item.values) or old and hasHit(old.values) or other and hasHit(other.values)) then
                local room=allowance(slot,location=="INVTYPE_2HWEAPON",wornCache or {})
                points=points+adjustHit(item.values,nil,room)
                baseline=baseline+adjustHit(old and old.values or {},other and other.values,room)
                partial=partial or room.missing
            end
            local shift=setShift(item,link,other and bothHands or oneSlot[slot],wornCache,wornCache and wornCache.weights)
            if shift then
                points,baseline=points+shift.gained,baseline+shift.lost
                partial=partial or shift.unscored
            end
            local had=(old and old.values.defense or 0)+(other and other.values.defense or 0)
            local extra,before=defenseExtra((item.values.defense or 0)+math.max(0,shift and shift.defense or 0),
                had+math.max(0,-(shift and shift.defense or 0)),wornCache)
            points,baseline=points+extra,baseline+before
            local gain=points-baseline
            if complete and (gain>0 or guideRank) and (not best or gain>best.gain) then
                best={gain=gain,baseline=baseline,bothHands=location=="INVTYPE_2HWEAPON" and other~=nil,percent=baseline>0 and gain*100/baseline or nil,slot=slot,partial=partial,setNote=setNote(shift)}
            end
        end
    end
    if incomplete then return nil,true,incomplete end
    return best
end
-- The most an item can be worth, whatever else you wear. Nothing when that cannot be
-- said: set pieces, and effects or ratings the game did not explain.
function G.itemBound(item,record,weights)
    if item.set then return end
    local raw=record.raw
    if raw.trigger and not item.buff or raw.ratings and next(raw.ratings) and item.partial==true then return end
    local active=item.blockActive
    item.blockActive=true
    local points=score(item,nil,weights)
    item.blockActive=active
    local goal,each=G.defenseGoal()
    return points+(goal and (item.values.defense or 0)*each or 0)
end
-- The least an item has to beat in these slots. Nothing while your gear is unread.
function G.slotFloor(slots,location,cache)
    local least
    local function worth(slot)
        local link=inventory(cache,slot)
        if not link then return 0 end
        if not cache[link] then cache[link]=snapshot(link) end
        local item=cache[link]
        if not item then return end
        if not cache[item] then cache[item]=score(item) end
        return cache[item]
    end
    for _,slot in ipairs(slots) do
        local points=worth(slot)
        if points and location=="INVTYPE_2HWEAPON" then
            local off=worth(17)
            points=off and points+off
        end
        if not points then return end
        least=math.min(least or points,points)
    end
    return least
end
-- Shockadin hit caps and negative weights make an item's worth depend on the rest.
function G.canBound()
    if G.shockadin() then return false end
    for _,choice in ipairs(G.statChoices()) do if G.weight(choice[1])<0 then return false end end
    return true
end
function G.exportItem(link)
    local item=snapshot(link)
    if item then return item.values,score(item),item.partial,item.effectNote,item.speed end
end
local function deltaColor(delta, partial)
    if partial then return "|cffffcc66" end
    if delta > 0 then return "|cff00ff00" end
    if delta < 0 then return "|cffff3030" end
    return "|cffcccccc"
end
local fullStatNames={strength="Strength",agility="Agility",stamina="Stamina",intellect="Intellect",spirit="Spirit",
    ap="Attack Power",power="Spell Power",damage="Spell Damage",healing="Healing",armor="Armor",
    setBonus="Set bonuses",dps="Damage per second",hp5="Health per 5 sec",mp5="Mana per 5 sec",health="Health",mana="Mana"}
local displayOrder={"dps"}
for _,stat in ipairs(statOrder) do if stat~="dps" then displayOrder[#displayOrder+1]=stat end end
local slotNames={[11]="Ring 1",[12]="Ring 2",[13]="Trinket 1",[14]="Trinket 2",[16]="Main Hand",[17]="Off Hand"}
function G.statChoices()
    local list={}
    for _,key in ipairs(displayOrder) do
        if key~="power" and not situational[key] then list[#list+1]={key,fullStatNames[key] or statNames[key]} end
    end
    return list
end
function G.shoppingReasons(entry)
    local totals={}
    local function include(link,sign)
        if not link then return true end
        local item=snapshot(link)
        if not item then return false end
        local parts={}
        score(item,parts)
        for key,value in pairs(parts) do totals[key]=(totals[key] or 0)+sign*value end
        return true
    end
    if not include(entry.link,1) or not include(G.worn(entry.slot),-1)
        or (entry.bothHands and not include(G.worn(17),-1)) then return end
    local candidate=snapshot(entry.link)
    local shift=candidate and setShift(candidate,entry.link,entry.bothHands and {16,17} or {entry.slot})
    if shift then totals.setBonus=shift.gained-shift.lost end
    local sorted={}
    for key,value in pairs(totals) do
        if math.abs(value)>=.05 then sorted[#sorted+1]={key=key,value=value} end
    end
    table.sort(sorted,function(a,b)
        if math.abs(a.value)==math.abs(b.value) then return a.key<b.key end
        return math.abs(a.value)>math.abs(b.value)
    end)
    local reasons={}
    for i=1,math.min(3,#sorted) do
        local e=sorted[i]
        reasons[i]=string.format("%s %+.1f",fullStatNames[e.key] or statNames[e.key] or e.key,e.value)
    end
    return table.concat(reasons,"  /  ")
end
local function changes(candidate, current)
    local lines, gains, losses = {}, false, false
    for _, stat in ipairs(displayOrder) do
        local delta = (candidate.values[stat] or 0) - (current.values[stat] or 0)
        if math.abs(delta) > .001 then
            local name=fullStatNames[stat] or statNames[stat]:gsub("^%l",string.upper)
            lines[#lines+1] = deltaColor(delta) .. string.format("%+g %s", delta, name) .. "|r"
            gains = gains or delta > 0
            losses = losses or delta < 0
        end
    end
    return lines, gains and losses
end
-- Shift only. Use the scorer's own allocations, including shared spell
-- bonuses and conditional block points. Never re-read a hovered tooltip.
local function statLabel(k)
    return fullStatNames[k] or statNames[k] or k
end
local function explain(tip,item,parts)
    local custom,ranks=G.weightDetails()
    tip:AddLine((custom and "Custom weights" or "Default weights").."  |  Amount x weight = points",1,.82,.25)
    local keys={}
    for k,v in pairs(item.values) do if v~=0 then keys[#keys+1]=k end end
    table.sort(keys)
    local shared=math.min(item.values.damage or 0,item.values.healing or 0)
    for _,k in ipairs(keys) do
        local amount,w=item.values[k],G.weight(k)
        local points=parts[k] or 0
        local reason=""
        if (k=="block" or k=="blockValue") and not item.blockActive then
            reason=" (inactive)"
        elseif math.abs(amount*w-points)>.00001 then
            reason=item.two and G.shockadin() and (k=="dps" or k=="swingRate" or k=="swingDamage")
                and " (two-handed talent)" or " (shared)"
        end
        local name=statLabel(k)
        local formula=string.format("%g x %g = %.2f",amount,w,points)
        if reason~="" then formula=string.format("%g at %g  ->  %.2f",amount,w,points)..reason end
        if tip.AddDoubleLine then tip:AddDoubleLine(name,formula,.85,.87,.95,1,1,1)
        else tip:AddLine(name.."  "..formula,1,1,1,true) end
    end
    if shared>0 then tip:AddLine("Shared healing and damage count once at the higher weight.",.72,.82,.95,true) end
    if ranks and (item.values.spellCrit or item.values.genericCrit) then
        tip:AddLine(("Illumination ranks detected: %d. Spell crit weight: %g"):format(ranks,G.weight("spellCrit")),.72,.82,.95,true)
    end
    if item.values.intellect or item.values.spirit then
        tip:AddLine("No separate mana, crit or regen points derived from attributes.",.72,.82,.95,true)
    end
    local goal,each=G.defenseGoal()
    if goal and item.values.defense then
        tip:AddLine(("Defense counts %g more per point until you reach %d."):format(each,goal),.72,.82,.95,true)
    end
    if item.partial then tip:AddLine("Incomplete estimate. Some stats or effects are unsupported.",1,.8,.2,true) end
end
local function explainDifference(tip,label,candidate,current,parts,old)
    local rows={}
    local function add(k)
        local diff=(parts[k] or 0)-(old[k] or 0)
        if math.abs(diff)>=.005 then rows[#rows+1]=string.format("%s %+.2f",statLabel(k),diff) end
    end
    for k in pairs(parts) do add(k) end
    for k in pairs(old) do if parts[k]==nil then add(k) end end
    table.sort(rows)
    tip:AddLine(string.format("Score difference%s: %+.2f",label,candidate-current),1,.82,.25)
    if #rows>0 then tip:AddLine(table.concat(rows,"  /  "),.86,.9,1,true) end
end
-- What the item does for your other specs, each against its own gear.
local others={}
local function otherSpec(link,location)
    local id=itemID(link)
    for _,slot in ipairs(comparisonSlots(location) or empty) do
        if itemID(G.worn(slot))==id then return "in your "..(G.comparison() or "worn gear"),.45,.78,1 end
    end
    local gain,missing=G.shoppingGain(link,0,nil,location)
    if missing then return end
    if not gain then return "not for this spec",.6,.63,.68 end
    local where=slotNames[gain.slot] and " ("..slotNames[gain.slot]..")" or ""
    if gain.bothHands then where=" (both hands)" end
    if not gain.percent then
        if gain.gain<=0 then return "no upgrade",.6,.63,.68 end
        return ("+%.0f points"):format(gain.gain)..where,.35,1,.45
    end
    if gain.percent<.05 then
        if gain.partial and gain.percent>-10 then return "close, compare the effects",1,.8,.35 end
        return "no upgrade",.6,.63,.68
    end
    return ("%+.1f%%"):format(gain.percent)..(gain.partial and "*" or "")..where,gain.partial and 1 or .35,gain.partial and .8 or 1,gain.partial and .35 or .45
end
function G.otherSpecs(tooltip,link,location)
    if ForeverQOLDB.otherSpecTooltip==false or not tooltip.AddDoubleLine then return end
    local key,now=G.gearTag()..link,GetTime()
    if others.key~=key or now-others.time>3 then
        others={key=key,time=now}
        for _,p in ipairs(G.otherProfiles()) do
            local text,r,g,b=G.asProfile(p[1],otherSpec,link,location)
            if text then others[#others+1]={p[2],text,r,g,b}
            else others.time=now-2.5 end
        end
    end
    if #others==0 then return end
    tooltip:AddLine("Your other specs",1,.82,.25)
    for _,o in ipairs(others) do tooltip:AddDoubleLine(o[1],o[2],.85,.87,.95,o[3],o[4],o[5]) end
end
local function advice(tooltip, data)
    if tooltip==ForeverQOLItemGSScan then return end
    if ForeverQOLDB and ForeverQOLDB.gearAdvice==false then return end
    local title,mode,role=G.title()
    if not title or not public(data) or type(data)~="table" then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    if ForeverQOLHiddenTooltip(tooltip) then return end
    if not tooltip.AddLine or not C_Item or not C_Item.GetItemInfoInstant then return end
    local link = data.hyperlink
    if not public(link) then return end
    local info = tooltip.processingInfo or tooltip.info
    if info and info.getterName == "GetHyperlink" and info.getterArgs then
        local requested=info.getterArgs[1]
        if not public(requested) then return end
        if type(requested)=="string" then link=requested end
    end
    if not link and tooltip.GetItem then
        local _, itemLink = tooltip:GetItem()
        if not public(itemLink) then return end
        link = itemLink
    end
    if not public(link) or type(link)~="string" or not link:match("item:%d+") then return end
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    local compact=loaded and (loaded("CheapUpgrades") or loaded("Mastercraft")) and not IsShiftKeyDown()
    local _, _, _, location = C_Item.GetItemInfoInstant(link)
    local itemSlots = comparisonSlots(location)
    if not itemSlots then return end
    if C_Item.IsEquippableItem and not C_Item.IsEquippableItem(link) then return end
    local candidateItem = snapshot(link)
    if not candidateItem then return end
    if candidateItem.restricted then
        tooltip:AddLine("FQOL: item requirements or restrictions apply",1,.8,.2)
        return
    end
    local detailed=IsShiftKeyDown()
    local parts=detailed and {} or nil
    local candidate = score(candidateItem,parts)
    local partial = candidateItem.partial
    tooltip:AddLine(" ")
    local holyKey,holyName=G.holyProfile()
    tooltip:AddLine("FQOL Item Score - "..(holyName or G.shockadin() and "Shockadin DPS" or title),.2,.85,1)
    local against=G.comparison()
    if against then tooltip:AddLine("Compared with your "..against,.72,.82,.95) end
    if detailed and holyKey then
        tooltip:AddLine(title.."  |  Weighted gear change, not healing output.",.72,.82,.95,true)
    end
    local guideRank,guideSpec=G.preRaidRank(link)
    if guideRank then tooltip:AddLine(guideSpec.." pre-raid "..(guideRank==1 and "BiS" or ("#"..guideRank)),1,.82,.25) end
    if candidateItem.effectNote then tooltip:AddLine(candidateItem.effectNote,.45,.85,1,true) end
    if not compact then
    tooltip:AddLine(mode.." / "..role,.7,.8,.86)
    tooltip:AddLine(string.format("New item score: %.2f",candidate),.9,.9,.9)
    end
    if detailed then explain(tooltip,candidateItem,parts) end
    local alreadyEquipped = false
    local uniqueSlot
    for _, slot in ipairs(itemSlots) do
        local worn = G.worn(slot)
        if not public(worn) then return end
        if worn then
            local sameID = candidateItem.unique and link:match("item:(%d+)")
            if sameID and sameID==worn:match("item:(%d+)") then uniqueSlot=slot end
            if worn==link then alreadyEquipped=true end
        end
    end
    for _, slot in ipairs(itemSlots) do
        local equipped = G.worn(slot)
        if not public(equipped) then return end
        if (not uniqueSlot or slot==uniqueSlot) and equipped and equipped ~= link then
            local _, _, _, equippedLocation = C_Item.GetItemInfoInstant(equipped)
            -- Do not equate a 2H weapon to a single half of a dual-wield setup.
            if location ~= "INVTYPE_2HWEAPON" and equippedLocation == "INVTYPE_2HWEAPON" and (slot==16 or slot==17) then
                tooltip:AddLine("Weapon setup differs: compare both hands manually", 1,.8,.2)
            else
                local currentItem = snapshot(equipped)
                local oldParts=detailed and {} or nil
                local current = currentItem and score(currentItem,oldParts)
                local comparisonPartial = candidateItem.partial or (currentItem and currentItem.partial)
                local label = #itemSlots > 1 and (" vs " .. (slotNames[slot] or ("slot "..slot))) or ""
                if location=="INVTYPE_2HWEAPON" then
                    local offLink=G.worn(17)
                    if not public(offLink) then return end
                    if offLink then
                        label=" vs both hands"
                        local off=snapshot(offLink)
                        if currentItem and off then
                            local totals={}
                            for stat,value in pairs(currentItem.values) do totals[stat]=value end
                            for stat,value in pairs(off.values) do totals[stat]=(totals[stat] or 0)+value end
                            local offParts=detailed and {} or nil
                            current=current+score(off,offParts)
                            if detailed then
                                for k,v in pairs(offParts) do oldParts[k]=(oldParts[k] or 0)+v end
                            end
                            currentItem={values=totals,partial=currentItem.partial or off.partial}
                            comparisonPartial=candidateItem.partial or currentItem.partial
                        else
                            current,currentItem=nil,nil
                        end
                    end
                end
                local candidate=candidate
                local parts=parts
                if G.shockadin() and current and (hasHit(candidateItem.values) or hasHit(currentItem.values)) then
                    local room=allowance(slot,location=="INVTYPE_2HWEAPON",{})
                    if detailed then parts={}; score(candidateItem,parts) end
                    candidate=candidate+adjustHit(candidateItem.values,nil,room,parts)
                    current=current+adjustHit(currentItem.values,nil,room,oldParts)
                    comparisonPartial=comparisonPartial or room.missing
                end
                local shift=currentItem and setShift(candidateItem,link,location=="INVTYPE_2HWEAPON" and {16,17} or {slot})
                if currentItem then
                    partial = partial or currentItem.partial
                    local moved=shift and shift.defense or 0
                    local extra,before=defenseExtra((candidateItem.values.defense or 0)+math.max(0,moved),
                        (currentItem.values.defense or 0)+math.max(0,-moved))
                    local gained,lost=shift and shift.gained or 0,shift and shift.lost or 0
                    candidate,current=candidate+gained+extra,current+lost+before
                    comparisonPartial=comparisonPartial or shift and shift.unscored
                    partial=partial or shift and shift.unscored
                    if detailed and (gained~=0 or lost~=0 or extra~=0 or before~=0) then
                        -- The same table serves the next slot. Leave it alone.
                        local copy={}
                        for k,v in pairs(parts) do copy[k]=v end
                        parts=copy
                        parts.setBonus,oldParts.setBonus=gained,lost
                        parts.defense,oldParts.defense=(parts.defense or 0)+extra,(oldParts.defense or 0)+before
                    end
                end
                local broken=setNote(shift)
                if broken then tooltip:AddLine((#itemSlots>1 and label:gsub("^ ","").."\n" or "")..broken,1,1,1,true) end
                if currentItem and currentItem.effectNote and not compact then tooltip:AddLine((against and "Set item" or "Equipped")..label.." - "..currentItem.effectNote,.65,.8,.9,true) end
                if current and not compact then tooltip:AddLine(string.format("%s score%s: %.2f",against and "Set item" or "Equipped",label,current),.9,.9,.9) end
                if candidate==0 and candidateItem.partial=="known" and current and current>0 then
                    tooltip:AddLine("No upgrade"..label..": none of its stats count for this spec",.6,.63,.68)
                elseif candidate==0 and candidateItem.partial and current and current>0 then
                    tooltip:AddLine("Incomplete item score"..label..": upgrade unknown",1,.8,.2)
                elseif current and current >= 1 then
                    local change = (candidate/current-1)*100
                    if math.abs(change) < .05 then change=0 end
                    tooltip:AddLine(deltaColor(change, comparisonPartial) .. string.format("%s%s: %+.1f%%",comparisonPartial and "Scored stats only" or change>0 and "Upgrade" or change<0 and "Downgrade" or "Equivalent",label,change) .. "|r")
                elseif current then
                    local difference = candidate-current
                    if math.abs(difference) < .005 then difference=0 end
                    tooltip:AddLine(deltaColor(difference, comparisonPartial) .. string.format("%+.2f score points%s (low baseline)", difference, label) .. "|r")
                else tooltip:AddLine("Equipped item data unavailable" .. label, 1,.8,.2) end
                if guideRank and current and candidate<current then
                    tooltip:AddLine("Pre-raid pick, lower weighted score"..label..".",.7,.84,1,true)
                    if not detailed and not compact then tooltip:AddLine("Hold Shift for the score breakdown.",.65,.7,.75) end
                end
                if detailed and current then
                    explainDifference(tooltip,label,candidate,current,parts,oldParts)
                    if holyKey then
                        local defense={}
                        for _,k in ipairs({"armor","blockValue","block","stamina","health"}) do
                            local delta=(candidateItem.values[k] or 0)-(currentItem.values[k] or 0)
                            if delta~=0 then defense[#defense+1]=("%+g %s"):format(delta,statLabel(k)) end
                        end
                        if #defense>0 then tooltip:AddLine("Survival"..label..": "..table.concat(defense,", "),.5,.85,1,true) end
                    end
                end
                if currentItem and not compact then
                    local lines, mixed = changes(candidateItem, currentItem)
                    if #lines>0 then
                        local heading=#itemSlots>1 and ("Stat changes vs "..(slotNames[slot] or ("slot "..slot))..":") or "Stat changes if equipped:"
                        tooltip:AddLine(heading,1,.82,0)
                        for _,line in ipairs(lines) do tooltip:AddLine(line,1,1,1,false) end
                    end
                end
            end
        elseif not equipped and not uniqueSlot then
            local main=slot==17 and G.worn(16)
            if not public(main) then return end
            local mainType=main and select(4,C_Item.GetItemInfoInstant(main))
            if mainType=="INVTYPE_2HWEAPON" then
                tooltip:AddLine("Off hand requires replacing your two-handed weapon",1,.8,.2)
            else
                tooltip:AddLine((slotNames[slot] or "Equipment slot").." is empty",.8,.8,.8)
            end
        end
    end
    if alreadyEquipped then tooltip:AddLine(against and "Already in your "..against or "Already equipped",.8,.8,.8) end
    if partial=="known" then tooltip:AddLine("Resistance and weapon skill get no points.",.65,.7,.75,true)
    elseif partial then tooltip:AddLine("Partial estimate: some stats/effects unscored", 1,.8,.2, true) end
    G.otherSpecs(tooltip,link,location)
    if compact then tooltip:AddLine("Hold Shift for scores and stat changes",.65,.7,.75); return end
    tooltip:AddLine(G.shockadin() and "Base score before caps. Comparisons use selected hit targets." or "Weighted estimate; caps and unmodeled effects excluded", .65,.65,.65)
end
if TooltipDataProcessor then TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, advice) end
ForeverQOLGearProfile=function(command)
    local aliases={holy=1,prot=2,ret=3,shockadin=5,shock=5,farm=4}
    if command=="auto" then G.select(0)
    elseif select(2,UnitClass("player"))=="PALADIN" and aliases[command] then G.select(aliases[command]) end
    local title,mode=G.title()
    DEFAULT_CHAT_FRAME:AddMessage("Forever QOL: "..(title or "No profile").." ("..(mode or "unknown")..")")
end

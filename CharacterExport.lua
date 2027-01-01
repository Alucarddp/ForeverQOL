-- Collect on request. Clipboard and full-file snapshots are saved per character.
local G=ForeverQOLScoring
local NA="unavailable"
local function safe(fn,...)
    if not fn then return end
    local ok,a,b,c,d,e,f,g,h,i,j,k=pcall(fn,...)
    if ok then
        if issecretvalue then
            for _,v in pairs({a,b,c,d,e,f,g,h,i,j,k}) do if issecretvalue(v) then return end end
        end
        return a,b,c,d,e,f,g,h,i,j,k
    end
end
local function known(v) if v==nil or (issecretvalue and issecretvalue(v)) then return NA end return v end
local function list() return setmetatable({},{list=true}) end
local function append(t,v) t[#t+1]=v end
local function quote(s)
    return '"'..s:gsub('[%z\1-\31|\\"]',function(c)
        if c=='"' or c=='\\' then return '\\'..c end
        return string.format('\\u%04x',c:byte())
    end)..'"'
end
local function encode(v,depth,plain,pause)
    if type(v)~='table' then
        if type(v)=='string' then return plain and v or quote(v) end
        return tostring(v)
    end
    pause()
    local arr=getmetatable(v) and getmetatable(v).list
    local keys,out={},{}
    for k in pairs(v) do append(keys,k) end
    table.sort(keys)
    local indent=string.rep('  ',depth+1)
    for _,k in ipairs(keys) do
        local key=plain and tostring(k)..': ' or arr and '' or quote(k)..': '
        append(out,indent..key..encode(v[k],depth+1,plain,pause))
    end
    if plain then return #out>0 and '\n'..table.concat(out,'\n') or '(none)' end
    return (arr and '[' or '{')..(#out>0 and '\n'..table.concat(out,',\n')..'\n'..string.rep('  ',depth) or '')..(arr and ']' or '}')
end
-- One readable, reversible path per line. Container markers preserve empty slots/lists.
local function plainText(root,pause)
    local rows={}
    local function walk(path,value)
        if type(value)~="table" then
            append(rows,path.." = "..encode(value,0,false,pause)); return
        end
        pause()
        local array=getmetatable(value) and getmetatable(value).list
        append(rows,path.." = "..(array and "[]" or "{}"))
        local keys={}
        for k in pairs(value) do append(keys,k) end
        table.sort(keys)
        for _,k in ipairs(keys) do walk(path.."/"..tostring(k):gsub("~","~0"):gsub("/","~1"),value[k]) end
    end
    walk("",root)
    return table.concat(rows,"\n")
end
-- LZW with 16-bit codes; printable hex avoids chat/clipboard control bytes.
local function compact(s,pause)
    local dict,out,nextCode={},{"FQCHAR1:"},256
    local prev=s:byte(1)
    for i=2,#s do
        if i%2048==0 then pause() end
        local b=s:byte(i)
        local key=prev*256+b
        if dict[key] then prev=dict[key]
        else
            append(out,string.format('%04x',prev))
            if nextCode<65536 then dict[key]=nextCode; nextCode=nextCode+1 end
            prev=b
        end
    end
    append(out,string.format('%04x',prev))
    return table.concat(out)
end
local function overview()
    local spec,pts=G.exportDetection()
    local a,b=G.title()
    return {name=known(safe(UnitName,"player")),realm=known(safe(GetRealmName)),race=known(safe(UnitRace,"player")),
        class=known(safe(UnitClass,"player")),level=known(safe(UnitLevel,"player")),detectedSpecialization=known(spec),
        activePreset=known(G.activePreset()),activeSpecializationIndex=known(G.activeGroup()),
        detectedPlaystyle=G.detectedPlaystyle(),
        activeConfigID=known(safe(C_ClassTalents and C_ClassTalents.GetActiveConfigID)),
        talentPointsByTree=pts and setmetatable({unpack(pts)},{list=true}) or NA,scoringSpecialization=known(a),scoringMode=known(b),holyPreset=safe(G.holyProfile)}
end
local schools={"Physical","Holy","Fire","Nature","Frost","Shadow","Arcane"}
local function statistics()
    local s={maxHealth=known(safe(UnitHealthMax,"player")),maxMana=known(safe(UnitPowerMax,"player",0)),attributes={},schools={}}
    for i,name in ipairs({"Strength","Agility","Stamina","Intellect","Spirit"}) do
        local base,total,pos,neg=safe(UnitStat,"player",i)
        s.attributes[name]={base=known(base),effective=known(total),positiveModifier=known(pos),negativeModifier=known(neg)}
    end
    local base,armor=safe(UnitArmor,"player")
    s.baseArmor=known(base); s.effectiveArmor=known(armor)
    local ap,p,n=safe(UnitAttackPower,"player")
    s.attackPower=ap and p and n and ap+p+n or NA
    local lo,hi,olo,ohi=safe(UnitDamage,"player")
    local speed,off=safe(UnitAttackSpeed,"player")
    s.weapon={mainMin=known(lo),mainMax=known(hi),offMin=known(olo),offMax=known(ohi),mainSpeed=known(speed),offSpeed=known(off)}
    for i,school in ipairs(schools) do
        local _,res=safe(UnitResistance,"player",i-1)
        s.schools[school]={resistance=known(res),spellDamage=known(safe(GetSpellBonusDamage,i)),spellCritPercent=known(safe(GetSpellCritChance,i))}
    end
    -- The school API includes school-only bonuses. The lowest magical
    -- school is an estimate of shared damage, not another additive bonus.
    local common
    for i=2,7 do
        local v=s.schools[schools[i]].spellDamage
        if type(v)~="number" then common=nil; break end
        common=math.min(common or v,v)
    end
    s.spellDamage=known(common)
    s.spellDamageSource="lowest magical school"
    s.holySpellDamage=s.schools.Holy.spellDamage
    s.spellCritPercent=s.schools.Holy.spellCritPercent
    local link=safe(GetInventoryItemLink,"player",16)
    if link then
        local _,_,subtype,loc=safe(C_Item and C_Item.GetItemInfoInstant,link)
        local stats,_,_,_,baseSpeed=safe(G.exportItem,link)
        s.equippedWeaponType=known(subtype)
        s.weaponLocation=known(loc)
        s.weaponDPS=known(stats and stats.dps)
        s.weaponSpeed=known(baseSpeed or speed)
        -- Buffs that speed up swings do not show in the haste rating.
        if type(baseSpeed)=="number" and type(speed)=="number" and speed>0 then
            s.attackSpeedBonusPercent=math.floor((baseSpeed/speed-1)*1000+.5)/10
        end
    end
    local idle,casting=safe(GetManaRegen)
    s.manaRegen={perSecond=known(idle),castingPerSecond=known(casting),perFiveSeconds=idle and idle*5 or NA,castingPerFiveSeconds=casting and casting*5 or NA}
    local def,mod=safe(UnitDefenseSkill,"player")
    if not def then def,mod=safe(UnitDefense,"player") end
    s.defense=def and mod and def+mod or NA
    s.defenseSkillTrained=known(def)
    local goal,extra=G.defenseGoal()
    if goal and s.defense~=NA then
        s.defenseGoal,s.defenseMissing=goal,math.max(0,goal-s.defense)
        s.defenseWeightBelowGoal=G.weight("defense")+extra
    end
    for name,fn in pairs({bonusHealing="GetSpellBonusHealing",meleeCritPercent="GetCritChance",hastePercent="GetHaste",meleeHitModifier="GetHitModifier",spellHitModifier="GetSpellHitModifier",dodgePercent="GetDodgeChance",parryPercent="GetParryChance",blockPercent="GetBlockChance",blockValue="GetShieldBlock"}) do s[name]=known(safe(_G[fn])) end
    -- The modifier holds talents and buffs only. The character sheet adds the rating from gear.
    local function hit(modifier,rating)
        local gear=safe(GetCombatRatingBonus,rating)
        if type(modifier)~="number" then return type(gear)=="number" and gear or NA end
        return modifier+(type(gear)=="number" and gear or 0)
    end
    s.meleeHit=hit(s.meleeHitModifier,6)
    s.spellHit=hit(s.spellHitModifier,8)
    s.movementYardsPerSecond=known(safe(GetUnitSpeed,"player"))
    return s
end
local function lines(t)
    if not t or not t.lines then return NA end
    local out=list()
    for _,line in ipairs(t.lines) do append(out,{left=known(line.leftText),right=known(line.rightText)}) end
    return out
end
local slots={"Head","Neck","Shoulder","Shirt","Chest","Waist","Legs","Feet","Wrist","Hands","Ring 1","Ring 2","Trinket 1","Trinket 2","Back","Main hand","Off hand","Ranged / relic","Tabard"}
local function item(link,slot,includeScore)
    local api=C_Item or {}
    local name,_,quality,level,required,kind,sub,_,location=safe(api.GetItemInfo or GetItemInfo,link)
    local fields={}
    for v in ((link:match("item:([^|]+)") or "")..":"):gmatch("([^:]*):") do append(fields,v) end
    local t={slot=slot,name=known(name),itemID=known(tonumber(fields[1])),itemLink=link,quality=known(quality),itemLevel=known(safe(api.GetDetailedItemLevelInfo,link) or level),
        requiredLevel=known(required),itemType=known(kind),subtype=known(sub),equipLocation=known(location),enchantID=known(tonumber(fields[2])),randomSuffixID=known(tonumber(fields[7])),
        tooltip=lines(safe(C_TooltipInfo and C_TooltipInfo.GetHyperlink,link)),cacheStatus=name and "available" or "uncached"}
    if type(t.tooltip)=="table" then
        t.effects={onUse=list(),equip=list(),set=list(),chanceOnHit=list()}
        for _,row in ipairs(t.tooltip) do
            for _,raw in ipairs({row.left,row.right}) do
                local line=raw:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
                raw=raw:gsub("|4([^:;]*):[^;]*;","%1")
                local name,worn=line:match("^(.-) %((%d+)/%d+%)$")
                if name and not t.setName then t.setName,t.setPieces=name,tonumber(worn) end
                local key=line:match("^Use:") and "onUse" or line:match("^Equip:") and "equip"
                    or line:match("Set:") and "set" or line:match("^Chance on hit:") and "chanceOnHit"
                if key then append(t.effects[key],raw) end
            end
        end
    end
    local values,score,partial=safe(G.exportItem,link)
    t.attributes=known(values)
    t.unscoredEffects=partial and true or nil
    if includeScore then t.score=known(score); t.partialScore=known(partial); t.scoringSpecialization=known(G.title()) end
    return t
end
local function talents(pause)
    local out={trees=list(),legacyPoints=NA}
    local traits=C_Traits or {}
    local cfg=safe(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
    local config=safe(traits.GetConfigInfo,cfg)
    if config and config.treeIDs then
        local class=select(2,UnitClass("player"))
        local choices=G.choices()
        for _,tree in ipairs(config.treeIDs) do
            local nodes=safe(traits.GetTreeNodes,tree)
            local currencies=safe(traits.GetTreeCurrencyInfo,cfg,tree,false)
            local row={treeID=tree,talents=nodes and list() or NA,currencies=currencies and list() or NA}
            for _,currency in ipairs(currencies or {}) do
                local id=currency.traitCurrencyID
                local details=safe(traits.GetTraitCurrencyInfo,id)
                local label=currency.name
                if type(label)~="string" and type(details)=="table" then label=details.name end
                if type(label)~="string" then label=nil end
                append(row.currencies,{currencyID=known(id),name=known(label),spent=known(currency.spent),unspent=known(currency.quantity)})
                if label and label:lower():find("legacy",1,true) and currency.spent and currency.quantity then
                    out.legacyPoints=currency.spent+currency.quantity
                end
            end
            append(out.trees,row)
            for _,id in ipairs(nodes or {}) do
                pause()
                local n=safe(traits.GetNodeInfo,cfg,id) or {}
                for _,entry in ipairs(n.entryIDs or {}) do
                    local e=safe(traits.GetEntryInfo,cfg,entry) or {}
                    local d=safe(traits.GetDefinitionInfo,e.definitionID) or {}
                    local spell=d.spellID or d.overriddenSpellID
                    local name=(d.overrideName~="" and d.overrideName) or safe(C_Spell and C_Spell.GetSpellName,spell)
                    local tab=(ForeverQOLGearTrees[class] or {})[spell] or (ForeverQOLGearTrees[class] or {})[name]
                    local active=type(n.activeEntry)=="table" and n.activeEntry.entryID or n.activeEntry
                    local rank=n.currentRank or n.activeRank or n.ranksPurchased
                    append(row.talents,{name=known(name),spellID=known(spell),specializationTree=tab and choices[tab+1][2] or NA,
                        allocatedRank=known(active and active~=entry and 0 or rank),maximumRank=known(n.maxRanks or e.maxRanks)})
                end
            end
        end
    else
        local count=safe(GetNumTalentTabs)
        if not count then out.trees=NA end
        for i=1,count or 0 do
            local a,b,c,_,e=safe(GetTalentTabInfo,i)
            local num=safe(GetNumTalents,i)
            local row={name=known(type(a)=="string" and a or b),points=known(type(a)=="string" and c or e),talents=num and list() or NA}
            append(out.trees,row)
            for j=1,num or 0 do
                pause()
                local name,_,_,_,rank,max=safe(GetTalentInfo,i,j)
                append(row.talents,{name=known(name),allocatedRank=known(rank),maximumRank=known(max)})
            end
        end
    end
    return out
end
local function spells(pause)
    local book=C_SpellBook or {}
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or "spell"
    local modern=safe(book.GetNumSpellBookSkillLines)
    local count=modern or safe(GetNumSpellTabs)
    if not count then return NA end
    local out=list()
    for i=1,count do
        local tab=safe(book.GetSpellBookSkillLineInfo,i)
        local _,_,offset,num=safe(GetSpellTabInfo,i)
        if tab then offset,num=tab.itemIndexOffset,tab.numSpellBookItems end
        for j=(offset or 0)+1,(offset or 0)+(num or 0) do
            pause()
            local info=safe(book.GetSpellBookItemInfo,j,bank)
            local kind,id=safe(GetSpellBookItemInfo,j,"spell")
            if info then id=info.spellID end
            if id and (info and not info.isOffSpec or not info and kind=="SPELL") then
                local api=C_Spell or {}
                local data=safe(api.GetSpellInfo,id) or {}
                local costs=safe(api.GetSpellPowerCost or GetSpellPowerCost,id)
                local power=costs and list() or NA
                for _,v in ipairs(costs or {}) do append(power,{powerType=known(v.name or v.type),cost=known(v.cost),percent=known(v.costPercent),perSecond=known(v.costPerSec)}) end
                local name,rank,_,cast=safe(GetSpellInfo,id)
                append(out,{spellID=id,name=known(data.name or name),rank=known(safe(api.GetSpellSubtext or GetSpellSubtext,id) or rank),
                    castTimeMs=known(data.castTime or cast),powerCosts=power,description=known(safe(api.GetSpellDescription or GetSpellDescription,id)),
                    tooltip=lines(safe(C_TooltipInfo and C_TooltipInfo.GetSpellByID,id))})
            end
        end
    end
    return out
end
local function buffs()
    local api=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not api and not UnitBuff then return NA end
    local out=list()
    for i=1,255 do
        local data=safe(api,"player",i,"HELPFUL")
        local name,_,stacks,_,duration,expires,_,_,_,id=safe(UnitBuff,"player",i)
        if data then name,id,stacks,duration,expires=data.name,data.spellId,data.applications,data.duration,data.expirationTime end
        if not name then break end
        append(out,{name=known(name),spellID=known(id),stacks=known(stacks),durationSeconds=known(duration),
            remainingSeconds=expires and expires>0 and math.max(0,expires-GetTime()) or NA})
    end
    return out
end
-- The game shows what is in the bank only while its window is open. Remember the
-- gear in it, so an export made anywhere else can include it.
local bankOpen,bankPending=false,false
local function bankBags(kind)
    local out,index={},Enum and Enum.BagIndex or {}
    for i=1,9 do
        local id=index[(kind=="account" and "AccountBankTab_" or "CharacterBankTab_")..i]
        if type(id)=="number" then append(out,id) end
    end
    if #out==0 and kind=="bank" then
        local last=NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
        append(out,index.Bank or -1)
        for i=last+1,last+(NUM_BANKBAGSLOTS or 7) do append(out,i) end
    end
    return out
end
local function wearable(link)
    local _,_,_,location=safe(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant,link)
    return location==nil or location~="" and location~="INVTYPE_NON_EQUIP_IGNORE"
end
local function bankMemory()
    if not ForeverQOLDB then return end
    if type(ForeverQOLDB.bankGear)~="table" then ForeverQOLDB.bankGear={} end
    return ForeverQOLDB.bankGear
end
local function readBank()
    local memory,api,guid=bankMemory(),C_Container or {},safe(UnitGUID,"player")
    if not bankOpen or not memory or type(guid)~="string" then return end
    for _,kind in ipairs({"bank","account"}) do
        local size,items=0,{}
        for _,bag in ipairs(bankBags(kind)) do
            local count=safe(api.GetContainerNumSlots or GetContainerNumSlots,bag)
            count=type(count)=="number" and count or 0
            size=size+count
            for slot=1,count do
                local link=safe(api.GetContainerItemLink or GetContainerItemLink,bag,slot)
                if type(link)=="string" and wearable(link) then items[#items+1]=link end
            end
        end
        -- No room at all means that part of the bank cannot be seen from here.
        if size>0 then memory[kind=="account" and kind or guid]={at=time(),items=items} end
    end
end
-- Leaves out what has been taken out since, as far as the game's own counts tell.
local function bankGear()
    local memory,guid=bankMemory(),safe(UnitGUID,"player")
    if bankOpen then readBank() end
    local own=memory and type(guid)=="string" and memory[guid]
    local shared=memory and memory.account
    local count=C_Item and C_Item.GetItemCount or GetItemCount
    local out={}
    for _,source in ipairs({{own,"bank"},{shared,"account bank"}}) do
        local seen=source[1]
        for _,link in ipairs(type(seen)=="table" and type(seen.items)=="table" and seen.items or {}) do
            local id=tonumber(link:match("item:(%d+)"))
            local account=source[2]=="account bank"
            local all,carried=safe(count,id,not account,false,not account,account),safe(count,id,false,false,false,false)
            if not (type(all)=="number" and type(carried)=="number" and all<=carried) then out[#out+1]={link=link,place=source[2]} end
        end
    end
    return out,type(own)=="table" and own.at or nil
end
local bankEvents=CreateFrame("Frame")
bankEvents:SetScript("OnEvent",function(_,event)
    if event=="BANKFRAME_CLOSED" then bankOpen=false; return end
    if event=="BANKFRAME_OPENED" then
        bankOpen=true
        -- The last items can arrive a little later.
        C_Timer.After(2,readBank)
    end
    if not bankOpen or bankPending then return end
    bankPending=true
    C_Timer.After(.3,function() bankPending=false; readBank() end)
end)
for _,event in ipairs({"BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED","PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED","BAG_UPDATE_DELAYED"}) do
    pcall(bankEvents.RegisterEvent,bankEvents,event)
end
local function inventory(pause,includeScore)
    local api=C_Container or {}
    local function scan(ids)
        if not (api.GetContainerNumSlots or GetContainerNumSlots) or not (api.GetContainerItemLink or GetContainerItemLink) then return NA end
        local out=list()
        for _,bag in ipairs(ids) do
            local count=safe(api.GetContainerNumSlots or GetContainerNumSlots,bag)
            for slot=1,count or 0 do
                pause()
                local link=safe(api.GetContainerItemLink or GetContainerItemLink,bag,slot)
                if link and wearable(link) then append(out,item(link,bag.."/"..slot,includeScore)) end
            end
        end
        return out
    end
    local bags={0}
    local last=NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for i=1,last do append(bags,i) end
    local bagData=scan(bags)
    local gear,at=bankGear()
    local bank=NA
    if at or #gear>0 then
        bank=list()
        for _,v in ipairs(gear) do pause(); append(bank,item(v.link,v.place,includeScore)) end
    end
    return {bags=bagData,bank=bank,bankStatus=bankOpen and "current" or at and "remembered" or NA,bankSeen=at and date("%Y-%m-%d %H:%M",at) or NA}
end
local opts={{"character","Character information"},{"statistics","Character statistics"},{"equipment","Equipped gear"},{"talents","Talents and Legacy talents"},
    {"spells","Known spells and abilities"},{"scoring","Item scoring information"},{"buffs","Active buffs"},{"inventory","Bag and bank equipment"},{"healingPerformance","Healing performance (recent pulls)"}}
local formats={{1,"AI-readable JSON"},{2,"Compact export"},{3,"Plain text"}}
local function dense(value,pause)
    if type(value)~="table" then return encode(value,0,false,pause) end
    pause()
    local array=getmetatable(value) and getmetatable(value).list
    local parts,keys={},{}
    for k in pairs(value) do append(keys,k) end
    table.sort(keys)
    for _,k in ipairs(keys) do
        append(parts,(array and "" or quote(tostring(k))..":")..dense(value[k],pause))
    end
    return (array and "[" or "{")..table.concat(parts,",")..(array and "]" or "}")
end

local function quickStats(s)
    local out={}
    for k,v in pairs(s) do if type(v)=="number" then out[k]=v end end
    out.equippedWeaponType=s.equippedWeaponType
    out.weaponLocation=s.weaponLocation
    out.spellDamageSource=s.spellDamageSource
    out.meleeHit=s.meleeHit
    out.spellHit=s.spellHit
    for k,v in pairs(s.attributes) do if type(v.effective)=="number" then out[k]=v.effective end end
    for _,key in ipairs({"schools","weapon","manaRegen"}) do
        local function measured(source)
            local data={}
            for k,v in pairs(source) do
                if type(v)=="number" then data[k]=v elseif type(v)=="table" then data[k]=measured(v) end
            end
            if next(data) then return data end
        end
        out[key]=measured(s[key])
    end
    return out
end

local function quick(r)
    local out={character=r.character,statistics=quickStats(r.statistics),equipment={},weights={},talents={},buffs=list()}
    for _,v in ipairs(r.equipment) do
        if type(v.itemID)=="number" then
            local gear={id=v.itemID,name=v.name}
            for _,k in ipairs({"enchantID","randomSuffixID"}) do if type(v[k])=="number" and v[k]~=0 then gear[k]=v[k] end end
            if type(v.attributes)=="table" then
                for k,n in pairs(v.attributes) do if type(n)=="number" and n~=0 then gear[k]=n end end
            end
            if v.effects and #v.effects.set>0 then gear.setName,gear.setPieces=v.setName,v.setPieces end
            gear.unscoredEffects=v.unscoredEffects
            for k,lines in pairs(v.effects or {}) do if #lines>0 then gear[k]=lines end end
            out.equipment[v.slot]=gear
        end
    end
    for k,n in pairs(r.talents.learned or {}) do out.talents[k]=n end
    out.legacyPoints=r.talents.legacyPoints
    for _,tree in ipairs(type(r.talents.trees)=="table" and r.talents.trees or {}) do
        for _,t in ipairs(type(tree.talents)=="table" and tree.talents or {}) do
            if type(t.allocatedRank)=="number" and t.allocatedRank>0 then
                out.talents[t.name~=NA and t.name or tostring(t.spellID)]=t.allocatedRank
            end
        end
    end
    for k,n in pairs(r.scoring.weights) do if n~=0 or r.character.activePreset=="pve_dps" and k=="healing" then out.weights[k]=n end end
    out.omittedWeights=0
    if r.scoring.target then
        out.target,out.seal=r.scoring.target,r.scoring.seal
        out.meleeTarget,out.holyTarget=r.scoring.meleeTarget,r.scoring.holyTarget
    end
    if type(r.buffs)=="table" then
        for _,b in ipairs(r.buffs) do append(out.buffs,b.name~=NA and b.name or b.spellID) end
    else out.buffs=NA end
    return out
end

-- One readable page for a chat assistant: the question, the numbers and the
-- item text as the game words it. No codes, no nesting, nothing to stitch together.
local function clean(s)
    if type(s)~="string" or s==NA then return "" end
    s=s:gsub("|4([^:;]*):[^;]*;","%1"):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|T.-|t",""):gsub("|A.-|a","")
    return (s:gsub("[%c]+"," "):gsub("^%s+",""):gsub("%s+$",""))
end
local skipLine={"^Binds ","^Soulbound","^Durability","^Requires Level","^Item Level","^Sell Price","^Unique","^Classes:","^Races:",
    "^Equipped","^Made by","^<","^\"","^Quest Item","^Account","^Warbound","^Refundable","^You may","^Dropped"}
local function itemText(row,bare)
    local seen={}
    for _,line in ipairs(type(bare)=="table" and bare or {}) do
        local left=clean(line.left)
        seen[left]=(seen[left] or 0)+1
    end
    local out,enchant,set={},{},nil
    local block=false
    for i,line in ipairs(type(row.tooltip)=="table" and row.tooltip or {}) do
        local left,right=clean(line.left),clean(line.right)
        if left:find("%(%d+/%d+%)$") then set=left:match("^(.-) %(%d+/%d+%)$"); block=true end
        local bonus=left:find("Set: ",1,true)
        if i>1 and left~="" and not block and not bonus then
            local added=bare and not seen[left]
            if bare and seen[left] then seen[left]=seen[left]>1 and seen[left]-1 or nil end
            local drop=left==row.name or not left:find("%l%l") and not left:find("%d") or left:find("Set:",1,true)
            for _,p in ipairs(skipLine) do if left:find(p) then drop=true end end
            -- "Head  Plate" and "Main Hand  Mace": the slot is already the heading.
            if right~="" and not left:find("%d") then
                drop=true
                if right~=NA and i<9 then table.insert(out,1,right) end
            elseif not left:find("[%d:]") then drop=true end
            if not drop then
                if added then enchant[#enchant+1]=left:gsub("^Enchanted: ","") .. ""
                else out[#out+1]=left..(right~="" and right:find("Speed") and ", "..right or "") end
            end
        end
    end
    for i,line in ipairs(out) do out[i]=line:gsub("^Equip: ",""):gsub("%.$","") end
    return table.concat(out,"; "),table.concat(enchant,"; "),set
end
local enchantable={Head=1,Shoulder=1,Chest=1,Legs=1,Feet=1,Wrist=1,Hands=1,Back=1,["Main hand"]=1,["Off hand"]=1}
local function bareTooltip(link)
    local plain,n=link:gsub("(item:%d+:)[1-9]%d*","%1",1)
    if n==0 then return end
    return lines(safe(C_TooltipInfo and C_TooltipInfo.GetHyperlink,plain))
end
local trades={171,164,333,202,182,165,186,393,197,185,129,356}
local function professions()
    local out={}
    for _,id in ipairs(trades) do
        local t=safe(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID,id)
        if type(t)=="table" and type(t.name)=="string" and type(t.rank)=="number" and t.rank>0 then
            out[#out+1]=t.name.." "..t.rank
        end
    end
    return table.concat(out,", ")
end
local function number(v,digits)
    if type(v)~="number" then return end
    local s=("%."..(digits or 0).."f"):format(v)
    return digits and (s:gsub("%.?0+$","")) or s
end
local function exportGoal()
    local goals=ForeverQOLDB.exportGoals
    local goal=type(goals)=="table" and goals[safe(UnitGUID,"player") or ""]
    return type(goal)=="string" and goal:find("%S") and goal:gsub("^%s+",""):gsub("[%s%.]+$","") or nil
end
local function handout(r,pause)
    local c,s=r.character,quickStats(r.statistics)
    local out={}
    local function add(line) out[#out+1]=line end
    local function row(label,pairs_)
        local parts={}
        for _,p in ipairs(pairs_) do if p[2] then parts[#parts+1]=p[1].." "..p[2]..(p[3] or "") end end
        if #parts>0 then add(label..": "..table.concat(parts,", ")) end
    end
    local _,_,role=G.title()
    local pts=type(c.talentPointsByTree)=="table" and table.concat(c.talentPointsByTree,"/") or NA
    local goal=exportGoal()
    add("I play World of Warcraft: Forever (level 60 Classic-style version, client "..tostring(r.metadata.clientVersion)..")"..(goal and "." or " and want to upgrade my gear."))
    if goal then add("MY GOAL: "..goal..". Judge everything below by that, not by raiding.") end
    add("Please look at the character below and:")
    add("1. Name my weakest slots and why.")
    add("2. For each, suggest 2-3 realistic upgrades with where to get them (dungeon, quest, crafted, reputation, auction house).")
    add("3. Say if a swap would break a set bonus or cost me something important.")
    add("4. Check \"Other gear I own\" first. I may already have something better.")
    if r.runs and #r.runs>0 then add("5. Look at my latest dungeon runs and say what costs me the most time or gold.") end
    add("Items and drops in Forever can differ from Classic, so go by the item text here, look things up if you can, and tell me when you are not sure.")
    add("")
    add("== CHARACTER ==")
    add("Exported "..tostring(r.metadata.timestamp).." with Forever QOL "..tostring(r.metadata.addonVersion))
    add(("%s, level %s %s %s%s"):format(c.name,tostring(c.level),c.race,c.class,(function() local f=safe(UnitFactionGroup,"player") return type(f)=="string" and " ("..f..")" or "" end)()))
    add(("Spec: %s%s, talents %s"):format(tostring(c.scoringSpecialization),role and " - role: "..role or "",pts))
    local talents={}
    for name,n in pairs(r.talents.learned or {}) do talents[#talents+1]=name.." "..n end
    if #talents==0 then
        for _,tree in ipairs(type(r.talents.trees)=="table" and r.talents.trees or {}) do
            for _,t in ipairs(type(tree.talents)=="table" and tree.talents or {}) do
                if type(t.allocatedRank)=="number" and t.allocatedRank>0 and t.name~=NA then talents[#talents+1]=t.name.." "..t.allocatedRank end
            end
        end
    end
    table.sort(talents)
    if #talents>0 then add("Talents: "..table.concat(talents,", ")) end
    local jobs=professions()
    if jobs~="" then add("Professions: "..jobs) end
    local money=safe(GetMoney)
    if type(money)=="number" then add(("Gold: %d"):format(math.floor(money/10000))) end
    add("")
    add("== STATS (as worn, with the buffs listed) ==")
    local active={}
    for _,b in ipairs(type(r.buffs)=="table" and r.buffs or {}) do if b.name~=NA then active[#active+1]=b.name end end
    add("Buffs: "..(#active>0 and table.concat(active,", ") or "none"))
    row("Pools",{{"health",number(s.maxHealth)},{"mana",number(s.maxMana)},{"armor",number(s.effectiveArmor)}})
    row("Attributes",{{"strength",number(s.Strength)},{"agility",number(s.Agility)},{"stamina",number(s.Stamina)},{"intellect",number(s.Intellect)},{"spirit",number(s.Spirit)}})
    local defense=number(s.defense)
    if defense then
        -- Five points per enemy level; 440 is the one for level 63.
        local shift=440-(s.defenseGoal or 440)
        local function needs(level) return level*5+125-shift end
        defense=defense..(" (enemies up to level %d cannot crit me; needed: %d for level 50, %d for level 55, %d for level 60, %d for level 62, %d for level 63 raid bosses)"):format(
            math.floor((s.defense+shift-125)/5),needs(50),needs(55),needs(60),needs(62),needs(63))
    end
    row("Defense",{{"skill",defense},{"dodge",number(s.dodgePercent,1),"%"},{"parry",number(s.parryPercent,1),"%"},{"block",number(s.blockPercent,1),"%"},{"block value",number(s.blockValue)}})
    row("Offense",{{"attack power",number(s.attackPower)},{"melee hit",number(s.meleeHit,1),"%"},{"melee crit",number(s.meleeCritPercent,1),"%"},
        {"spell damage",number(s.spellDamage)},{"healing",number(s.bonusHealing)},{"spell hit",number(s.spellHit,1),"%"},{"spell crit",number(s.spellCritPercent,1),"%"},
        {"mana per 5 sec while casting",number(type(s.manaRegen)=="table" and s.manaRegen.castingPerFiveSeconds,1)}})
    add("")
    add("== EQUIPPED ==")
    local sets,order,worn={},{},{}
    for i,v in ipairs(r.equipment) do
        pause()
        if v.slot~="Shirt" and v.slot~="Tabard" then
            if type(v.itemLink)~="string" then add(v.slot..": empty")
            else
                local text,enchant,set=itemText(v,bareTooltip(v.itemLink))
                if set then
                    if not sets[set] then sets[set]={count=0,lines=v.effects and v.effects.set or {}}; order[#order+1]=set end
                    sets[set].count=sets[set].count+1
                end
                if enchant=="" then enchant=type(v.enchantID)=="number" and v.enchantID>0 and "yes (ID "..v.enchantID..")" or enchantable[v.slot] and "none" or nil end
                add(("%s: %s [item %s, level %s]%s: %s%s"):format(v.slot,tostring(v.name),tostring(v.itemID),tostring(v.itemLevel),
                    set and " (set: "..set..")" or "",text~="" and text or "no stats",enchant and " | Enchant: "..enchant or ""))
                worn[v.itemID]=true
            end
        end
    end
    if #order>0 then
        add("")
        add("== SET BONUSES ==")
        for _,name in ipairs(order) do
            local have,later={},{}
            for _,line in ipairs(sets[name].lines) do
                line=clean(line)
                local n,body=line:match("^%((%d+)%) Set: (.+)$")
                if n then later[#later+1]="("..n..") "..body else body=line:match("^Set: (.+)$"); if body then have[#have+1]=body end end
                if #have>0 then have[#have]=have[#have]:gsub("%.$","") end
                if #later>0 then later[#later]=later[#later]:gsub("%.$","") end
            end
            add(("%s, %d worn. Active: %s. Not active: %s"):format(name,sets[name].count,#have>0 and table.concat(have,"; ") or "none",#later>0 and table.concat(later,"; ") or "none"))
        end
    end
    local bag=r.inventory
    local spare={}
    -- Rated for the other jobs of this class too: a tank rating says little about a farming set.
    local profiles={}
    local current=safe(G.title)
    for _,p in ipairs(safe(G.choices) or {}) do
        if p[1]~=0 and not (type(current)=="string" and current:sub(1,#p[2]+1)==p[2].." ") and p[2]~="Holy" then profiles[#profiles+1]=p end
    end
    for _,source in ipairs({{bag.bags,"bags"},{bag.bank,"bank"}}) do
        for _,v in ipairs(type(source[1])=="table" and source[1] or {}) do
            pause()
            local loc=v.equipLocation
            if type(v.itemLink)=="string" and type(loc)=="string" and G.comparisonSlots(loc) and type(v.quality)=="number" and v.quality>=2
                and safe(C_Item.IsEquippableItem,v.itemLink)~=false and safe(G.checkRequirements,v.itemLink)~=false then
                local gain=safe(G.asWorn,G.shoppingGain,v.itemLink,1)
                local others={}
                for _,p in ipairs(profiles) do
                    local other=safe(G.asProfile,p[1],G.shoppingGain,v.itemLink,1)
                    if type(other)=="table" and other.gain>0 and other.percent and other.percent>=.5 then others[#others+1]=("+%.0f%% as %s"):format(other.percent,p[2]) end
                end
                spare[#spare+1]={others=others,v=v,from=source[2]=="bank" and v.slot or source[2],gain=type(gain)=="table" and gain.gain or -math.huge,percent=type(gain)=="table" and gain.percent}
            end
        end
    end
    add("")
    add("== OTHER GEAR I OWN ("..(type(bag.bank)~="table" and "bags only, bank not checked" or bag.bankStatus=="current" and "bags and bank"
        or "bags, and the bank as seen "..tostring(bag.bankSeen))..") ==")
    table.sort(spare,function(a,b) if a.gain~=b.gain then return a.gain>b.gain end return tostring(a.v.name)<tostring(b.v.name) end)
    if #spare==0 then add("None") end
    for i=1,#spare do
        pause()
        local e=spare[i]; local v=e.v
        local text,_,set=itemText(v)
        add(("- %s [item %s, level %s, %s]%s%s%s"):format(tostring(v.name),tostring(v.itemID),tostring(v.itemLevel),e.from,set and " (set: "..set..")" or "",": "..text,
            (function()
                local rated=e.others
                if e.gain>0 and e.percent then table.insert(rated,1,("+%.0f%% as %s"):format(e.percent,current or "my spec")) end
                return #rated>0 and " -> my addon rates it "..table.concat(rated,", ") or ""
            end)()))
    end
    local weights={}
    for _,choice in ipairs(G.statChoices()) do
        local n=r.scoring.weights[choice[1]]
        if type(n)=="number" and n~=0 and choice[1]:sub(1,7)~="generic" then weights[#weights+1]=choice[2].." "..number(n,3) end
    end
    add("")
    add("== HOW MY ADDON VALUES STATS (points per 1, a rough guide, not a rule) ==")
    add(table.concat(weights,", "))
    if s.defenseWeightBelowGoal then add(("Defense counts %s until %d."):format(number(s.defenseWeightBelowGoal,2),s.defenseGoal)) end
    if r.runs and #r.runs>0 then
        add("")
        add("== MY LATEST DUNGEON RUNS ==")
        for _,run in ipairs(r.runs) do add(run) end
    end
    return table.concat(out,"\n")
end
-- Only the runs, for a chat that already knows the character.
local function runSheet(r)
    local out={"My dungeon runs in World of Warcraft: Forever, exported "..tostring(r.metadata.timestamp).." with Forever QOL "..tostring(r.metadata.addonVersion).."."}
    local goal=exportGoal()
    if goal then out[#out+1]="MY GOAL: "..goal.."." end
    out[#out+1]="Times are minutes:seconds. Gold is per run. In dungeons the game hides health, mana during fights, trash kills and who hit me from addons, so damage taken is by attack only."
    out[#out+1]=""
    for _,run in ipairs(r.runs or {}) do out[#out+1]=run end
    if #(r.runs or {})==0 then out[#out+1]="No dungeon runs recorded yet." end
    return table.concat(out,"\n")
end

-- Dictionaries belong to the export. Never edit a retained pull or its nested tables.
local function referenced(h,pause)
    local defs={equipment={},spells={},effects={}}
    local indexes={equipment={},spells={},effects={}}
    local function intern(group,data)
        local key=dense(data,pause)
        local idx=indexes[group]
        if not idx[key] then
            local id=tostring(#idx+1)
            append(idx,key); idx[key]=id; defs[group][id]=data
        end
        return idx[key]
    end
    local function copy(row)
        local out={}
        for k,v in pairs(row) do out[k]=v end
        return out
    end
    for i,original in ipairs(h.pulls) do
        local r=copy(original); h.pulls[i]=r
        if type(r.startContext)=="table" and type(r.startContext.equipment)=="table" then
            local c=copy(r.startContext); r.startContext=c
            c.equipmentRef=intern("equipment",c.equipment); c.equipment=nil
        end
        for _,group in ipairs({"spells","effects"}) do
            if type(original[group])=="table" then
                r[group]={}
                for id,entry in pairs(original[group]) do
                    local row,def=copy(entry),{}
                    for _,k in ipairs({"name","rank","spellID","description","enchantID","slot"}) do def[k]=row[k]; row[k]=nil end
                    row.definitionRef=intern(group,def)
                    r[group][id]=row
                end
            end
        end
    end
    h.definitions=defs
end
local function analysis(r,pause)
    local h=r.healingPerformance
    local out={character=r.character,statistics=quickStats(r.statistics)}
    if type(h)~="table" then out.healingPerformance=NA; return out end
    out.total=h.retainedSummary
    out.sessions={}
    -- Give repeated sessions a shared column header, including coverage per metric.
    local cols={"totalCombatSeconds","totalEffectiveHealing","effectiveHealingPerSecond","overhealingPercent","totalEstimatedManaSpent","totalIdentifiableManaRestored","externalManaRestoredPerMinute","lowestManaPercent","totalDrinkingSeconds","netObservedManaConsumptionPerMinute"}
    out.sessionColumns=setmetatable(cols,{list=true})
    for id,s in pairs(h.sessions) do
        local values,coverage=list(),list()
        for _,k in ipairs(cols) do append(values,s[k]); append(coverage,s.coverage[k]) end
        out.sessions[id]={dungeon=s.dungeonName,pulls=s.pullCount,values=values,coverage=coverage,meter=s.matchedMeter,review=s.review}
    end
    out.spells={}; out.equipmentChanges=list(); out.assistedPulls=list(); out.latestMeterHealingBySession={}
    out.meterBySpell={}
    local previous
    for i=#h.pulls,1,-1 do
        local p=h.pulls[i]; pause()
        if type(p.latestMeterSession)=="table" then
            if p.meterCoverage=="matched" and type(p.latestMeterSession.healingDoneBySpell)=="table" then
                for id,amount in pairs(p.latestMeterSession.healingDoneBySpell) do
                    if type(amount)=="number" then
                        local m=out.meterBySpell[id] or {healingDone=0,pulls=0}
                        m.healingDone=m.healingDone+amount; m.pulls=m.pulls+1
                        out.meterBySpell[id]=m
                    end
                end
            end
            out.latestMeterHealingBySession[tostring(p.sessionID).."/"..p.latestMeterSession.id]=p.latestMeterSession.playerHealingDone
        end
        if p.externallyAssisted==true or p.innervateObserved==true then append(out.assistedPulls,p.startedAt or i) end
        for id,v in pairs(type(p.spells)=="table" and p.spells or {}) do
            local s=out.spells[id] or {name=v.name,rank=v.rank,matchedPulls=0,castCoverage=0}
            out.spells[id]=s
            if type(v.successfulCasts)=="number" then s.casts=(s.casts or 0)+v.successfulCasts; s.castCoverage=s.castCoverage+1 end
            if type(v.effectiveHealing)=="number" and type(v.estimatedMana)=="number" then
                s.healing=(s.healing or 0)+v.effectiveHealing; s.mana=(s.mana or 0)+v.estimatedMana; s.matchedPulls=s.matchedPulls+1
            end
        end
        local gear=type(p.startContext)=="table" and p.startContext.equipment
        if type(gear)=="table" then
            local delta={}
            for slot,link in pairs(gear) do
                if not previous or previous[slot]~=link then delta[slot]=type(link)=="string" and (link:match("H(item:[^|]+)") or link) or link end
            end
            if next(delta) then append(out.equipmentChanges,{at=p.startedAt or i,slots=delta}) end
            previous=gear
        end
    end
    for _,s in pairs(out.spells) do s.casts=s.casts or NA; s.healingPerEstimatedMana=s.mana and s.mana>0 and s.healing/s.mana or NA end
    return out
end

local function generate(selected,format,pause,mode)
    if mode=="diagnostic" then
        return dense(ForeverQOLHealingDiagnostics(),pause),date("%Y-%m-%d %H:%M:%S")
    end
    local char=overview()
    local version,build,_,interface=safe(GetBuildInfo)
    local addonVersion=safe(C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata,"ForeverQOL","Version")
    local m={schemaVersion=1,addonVersion=known(addonVersion),clientVersion=known(version),clientBuild=known(build),interface=known(interface),
        timestamp=date("%Y-%m-%d %H:%M:%S"),characterLevel=char.level,availability={}}
    local result={metadata=m}
    if selected.character then result.character=char end
    if selected.statistics then result.statistics=statistics() end
    if selected.healingPerformance then result.healingPerformance=ForeverQOLHealingExport and ForeverQOLHealingExport() or NA end
    if selected.buffs then result.buffs=buffs() end
    if selected.scoring then
        local weights={}
        for _,s in ipairs(G.statChoices()) do weights[s[1]]=G.weight(s[1]) end
        result.scoring={specialization=char.scoringSpecialization,mode=char.scoringMode,weights=weights,activePreset=char.activePreset}
        if G.shockadin() then
            local f=G.shoppingFilters()
            result.scoring.target,result.scoring.seal=f.target,f.seal
            result.scoring.meleeTarget,result.scoring.holyTarget=G.hitTargets()
        end
    end
    if selected.equipment then
        local gear=list()
        for i,label in ipairs(slots) do
            local link=safe(GetInventoryItemLink,"player",i)
            local id=safe(GetInventoryItemID,"player",i)
            append(gear,link and item(link,label,selected.scoring) or {slot=label,status=id and "uncached" or "empty or unavailable",itemID=known(id)})
            pause()
        end
        result.equipment=gear
    end
    if selected.talents then
        result.talents=talents(pause)
        result.talents.learned=G.learnedTalents()
        result.talents.detectedSpecialization=char.detectedSpecialization
        result.talents.pointsByTree=char.talentPointsByTree
        result.talents.scoringSpecialization=char.scoringSpecialization
        result.talents.scoringMode=char.scoringMode
    end
    if selected.spells then result.spells=spells(pause) end
    if selected.inventory then result.inventory=inventory(pause,selected.scoring) end
    for _,v in ipairs(opts) do
        local k=v[1]
        m.availability[k]=not selected[k] and "excluded" or result[k]==NA and NA or "collected; see individual fields"
    end
    if mode=="chat" or mode=="runs" then
        local stats=ForeverQOLFarming and ForeverQOLFarming.stats
        result.runs=stats and stats.report(mode=="runs" and 10 or 3,pause) or {}
        if mode=="runs" then return runSheet(result),m.timestamp end
        return handout(result,pause),m.timestamp
    end
    if mode=="quick" then return dense(quick(result),pause),m.timestamp end
    if mode=="summary" then
        local report=analysis(result,pause)
        local review=report.total and report.total.review
        local advice
        if review then
            advice=("Last %d pulls    Combat mana read %d    Post-combat read %d    Drinks observed %s/%d\n%s"):format(
                report.total.pullCount,review.manaRead,review.afterRead,
                review.drinksRead>0 and tostring(review.drinkWindows) or "--",review.drinksRead,review.nextTest)
        end
        return dense(report,pause),m.timestamp,advice
    end
    if mode=="file" then
        if type(result.healingPerformance)=="table" then referenced(result.healingPerformance,pause) end
        m.fileSchema=1
        return dense(result,pause),m.timestamp
    end
    local output=format==3 and plainText(result,pause) or encode(result,0,false,pause)
    return format==2 and compact(output,pause) or output,m.timestamp
end
ForeverQOLGenerateCharacterExport=generate
function ForeverQOLBuildExportPage(page,card,text,action,selector)
    local summary=card(page.frame,"Character overview",0,100)
    local details=text(summary,"",16,-42,735,"GameFontHighlightSmall")
    local stamp="No export generated"
    local function overviewText()
        local c=overview()
        local pts=c.talentPointsByTree
        details:SetText(c.name..(c.realm and c.realm~="" and (" - "..c.realm) or "").."    Level "..c.level.." "..c.race.." "..c.class.."\nDetected: "..c.detectedSpecialization.."    Talents: "..(type(pts)=="table" and table.concat(pts," / ") or NA).."    Scoring: "..c.scoringSpecialization.."\nMana: "..known(safe(UnitPowerMax,"player",0)).."    Bonus healing: "..known(safe(GetSpellBonusHealing)).."    "..stamp)
    end
    page.updates[#page.updates+1]=overviewText
    local options=card(page.frame,"Export mode",-110,120)
    local modes={{"chat","Gear help for ChatGPT / Claude"},{"runs","Dungeon runs for ChatGPT / Claude"},{"quick","Character data (JSON)"},{"summary","Healing Performance Summary"},{"file","Full File Export"},{"legacy","Paginated export (original formats)"},{"diagnostic","Healing API diagnostics"}}
    local mode="chat"
    local switched
    local help=text(options,"",339,-39,415,"GameFontHighlightSmall")
    help:SetHeight(40); help:SetWordWrap(true); help:SetTextColor(.76,.86,.97)
    local hints={chat="Press Ctrl+C, then paste into ChatGPT or Claude.",runs="Your last 10 runs: time, boss kills, damage, gold and gear of each.",diagnostic="Pick this after a pull and copy the report of client events, readable values and API failures.",quick="Character, gear, allocated talents, buffs and weights for sharing.",
        summary="Mana lows, drinking, presets, healing coverage and what to test next.",
        file="Full JSON stays available after /reload. Copy each part in order to a .json file.",
        legacy="Full character and healing history. Copy parts in order with Ctrl+C."}
    page.updates[#page.updates+1]=function()
        local extra=""
        if mode=="chat" then
            local gear,at=bankGear()
            extra=at and ("\nBank included: %d pieces of gear, seen %s."):format(#gear,date("%d %b %H:%M",at)) or "\nOpen your bank once to include the gear in it."
        end
        help:SetText(hints[mode]..extra)
    end
    selector(options,16,-44,307,function()
        for _,entry in ipairs(modes) do if entry[1]==mode then return mode,entry[2] end end
    end,function() return modes end,function(v) mode=v; if switched then switched() end end,page)
    -- What the character is for. Goes on top of the export, so the answer fits the job.
    text(options,"My goal",16,-88,70,"GameFontHighlightSmall")
    local goal=CreateFrame("EditBox",nil,options,"InputBoxTemplate")
    goal:SetSize(440,24); goal:SetPoint("TOPLEFT",92,-82); goal:SetAutoFocus(false); goal:SetMaxLetters(160)
    if ForeverQOLStyleInput then ForeverQOLStyleInput(goal) end
    text(options,"Such as: solo Zul'Farrak gold",548,-88,206,"GameFontHighlightSmall"):SetTextColor(.76,.86,.97)
    local function keepGoal()
        local who=safe(UnitGUID,"player")
        if not who then return end
        ForeverQOLDB.exportGoals=type(ForeverQOLDB.exportGoals)=="table" and ForeverQOLDB.exportGoals or {}
        local words=goal:GetText()
        ForeverQOLDB.exportGoals[who]=words:find("%S") and words or nil
    end
    goal:SetScript("OnEnterPressed",function()
        goal:ClearFocus()
        if switched and (mode=="chat" or mode=="runs") then switched() end
    end)
    goal:SetScript("OnEscapePressed",goal.ClearFocus)
    goal:SetScript("OnEditFocusLost",keepGoal)
    goal:SetScript("OnTextChanged",function(_,typed) if typed then keepGoal() end end)
    page.updates[#page.updates+1]=function() if not goal:HasFocus() then goal:SetText(exportGoal() or "") end end
    local panel=card(page.frame,"Export preview",-240,313)
    local format=1
    selector(panel,16,-43,210,function() return format,mode=="legacy" and formats[format][2] or (mode=="chat" or mode=="runs") and "Plain text" or "AI-readable JSON" end,function() return formats end,function(v) format=v; if switched then switched() end end,page,function() return mode=="legacy" end)
    local status=text(panel,"Pick an export mode and it shows up here.",242,-50,512,"GameFontHighlightSmall")
    local inset=panel:CreateTexture(nil,"BACKGROUND",nil,2)
    inset:SetPoint("TOPLEFT",12,-81); inset:SetPoint("BOTTOMRIGHT",-12,53)
    inset:SetColorTexture(.035,.056,.083,1)
    local scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",22,-90); scroll:SetPoint("BOTTOMRIGHT",-43,62)
    local box=CreateFrame("EditBox",nil,scroll)
    box:SetMultiLine(true); box:SetAutoFocus(false); box:SetFontObject(ChatFontNormal); box:SetWidth(700); box:SetHeight(120)
    box:SetMaxLetters(0)
    if box.SetMaxBytes then box:SetMaxBytes(0) end
    scroll:SetScrollChild(box)
    box:SetScript("OnEscapePressed",box.ClearFocus)
    -- Keep the full snapshot outside the edit widget, including across UI reloads.
    local key=safe(UnitGUID,"player") or (UnitName("player").."@"..GetRealmName())
    ForeverQOLDB.characterExports=ForeverQOLDB.characterExports or {}
    local archive=ForeverQOLDB.characterExports
    local snapshot=archive[key]
    if snapshot and snapshot.file then
        local value=ForeverQOLFileExports and ForeverQOLFileExports[key]
        snapshot=value and {value=value,when=snapshot.when,characters=snapshot.characters,pulls=snapshot.pulls,mode="file"}
    end
    local starts,index,current,turn={},1,"",{}
    local function selectAll()
        box:SetFocus(); box:HighlightText()
        status:SetText("Selected. Press Ctrl+C, then paste.")
    end
    -- Only show an export of the kind that is selected, never an older other one.
    local function fits()
        return snapshot and (snapshot.mode or snapshot.chat and "chat" or snapshot.file and "file" or "quick")==mode
    end
    local function paginate()
        starts={}
        index=1
        if not fits() then return end
        local value=snapshot.value
        local pos=1
        while pos<=#value do
            starts[#starts+1]=pos
            local nextPos=math.min(pos+60000,#value+1)
            while nextPos<=#value and value:byte(nextPos)>=128 and value:byte(nextPos)<192 do
                nextPos=nextPos-1
            end
            pos=nextPos
        end
    end
    local function resize()
        box:SetWidth(math.max(1,scroll:GetWidth()))
        box:SetHeight(math.max(scroll:GetHeight(),(box:GetNumLines() or 1)*select(2,box:GetFont())+8))
    end
    scroll:SetScript("OnSizeChanged",resize)
    local function render()
        current=fits() and snapshot.value:sub(starts[index],(starts[index+1] or #snapshot.value+1)-1) or ""
        box:SetText(current); resize(); box:SetCursorPosition(0); scroll:SetVerticalScroll(0)
        if not fits() then status:SetText("Pick an export mode, or click Generate export.") else
            stamp="Exported "..snapshot.when
            status:SetText(snapshot.chat and ("%s characters, all in one piece"):format(snapshot.characters)
                or ("%s characters  |  %s recorded pulls  |  Part %d/%d"):format(snapshot.characters,snapshot.pulls,index,#starts))
        end
        for _,b in ipairs(turn) do b:SetShown(#starts>1) end
        overviewText()
    end
    box:SetScript("OnTextChanged",function(self,userInput)
        if userInput and self:GetText()~=current then self:SetText(current) end
    end)
    -- One click in the text selects all of it, so Ctrl+C never copies nothing.
    box:SetScript("OnMouseUp",function(self) if current~="" then self:SetFocus(); self:HighlightText() end end)
    box:SetScript("OnKeyUp",function(_,key)
        if key=="C" and IsControlKeyDown() then
            status:SetText(current~="" and "Copied. Paste it with Ctrl+V." or "Nothing to copy yet. Click Generate export.")
        end
    end)
    local generation=0
    local function start()
        generation=generation+1
        local token=generation
        local flags={}
        local chosenMode=mode
        for _,v in ipairs(opts) do
            local k=v[1]
            flags[k]=mode=="file" or mode=="legacy" or k=="character" or k=="statistics"
                or (mode=="summary" and k=="healingPerformance")
                or (mode=="quick" and k~="spells" and k~="inventory" and k~="healingPerformance")
                or (mode=="chat" and k~="spells" and k~="healingPerformance")
        end
        local chosen=chosenMode=="legacy" and format or 1
        local budget
        local function pause() if debugprofilestop()-budget>4 then coroutine.yield() end end
        local pulls=ForeverQOLRecordedHealingPullCount() or NA
        local work=coroutine.create(function() return generate(flags,chosen,pause,chosenMode) end)
        current=""; box:SetText(""); archive.lastError=nil
        status:SetText("Collecting character data...")
        local function step()
            if generation~=token then return end
            budget=debugprofilestop()
            local ok,value,when,advice=coroutine.resume(work)
            if not ok then
                -- Put the reason where the export would be, ready to copy.
                current="Forever QOL export failed ("..chosenMode..", version "..tostring(safe(C_AddOns and C_AddOns.GetAddOnMetadata,"ForeverQOL","Version"))..")\n"..tostring(value)
                box:SetText(current); resize(); box:SetFocus(); box:HighlightText()
                archive.lastError=current
                status:SetText("Export failed. Press Ctrl+C and send me this text.")
                geterrorhandler()(value)
            elseif coroutine.status(work)=="dead" then
                local _,characters=value:gsub("[^\128-\191]","")
                if advice then hints.summary=advice; if mode=="summary" then help:SetText(advice) end end
                snapshot={value=value,when=when,characters=characters,pulls=pulls,chat=(chosenMode=="chat" or chosenMode=="runs") or nil,mode=chosenMode}
                if chosenMode=="file" then
                    ForeverQOLFileExports=ForeverQOLFileExports or {}
                    ForeverQOLFileExports[key]=value
                    archive[key]={file=true,when=when,characters=characters,pulls=pulls}
                else archive[key]=snapshot end
                paginate(); render()
                if #starts==1 and page.frame:IsVisible() then selectAll() end
            else C_Timer.After(0,step) end
        end
        step()
    end
    action(panel,"Generate export",16,-271,168,start,page)
    action(panel,"Select all, then Ctrl+C",192,-271,191,function()
        if fits() then
            if box:GetText()~=current then render() end
            selectAll()
        else start() end
    end,page)
    turn[1]=action(panel,"Previous",391,-271,110,function()
        if index>1 then index=index-1; render() end
    end,page)
    turn[2]=action(panel,"Next",509,-271,92,function()
        if index<#starts then index=index+1; render() end
    end,page)
    action(panel,"Clear export",609,-271,145,function()
        generation=generation+1
        if archive[key] and archive[key].file and ForeverQOLFileExports then ForeverQOLFileExports[key]=nil end
        archive[key]=nil; snapshot=nil; paginate()
        stamp="No export generated"; render(); box:ClearFocus(); status:SetText("Export cleared.")
    end,page)
    -- Picking a report makes it right away.
    switched=function() paginate(); render(); start() end
    paginate()
    render()
end

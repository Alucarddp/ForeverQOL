-- One personal combat interval per pull. Saved records contain no party identities.
local frame=CreateFrame("Frame")
local NA="unavailable"
local history,pull,player,previous,drinkingSince,drinkName
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function number(v) return public(v) and type(v)=="number" end
local logRegistered
local sessionID,sessionKey
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local diagnostics={trackerVersion=6,scope="since UI load",events={},reads={},registration={},combatLogTypes={}}
local function count(t,key) t[key]=(t[key] or 0)+1 end
local function reader(key,fn,...)
    local reason,value
    if type(fn)~="function" then reason="missing API"
    else
        local ok,v=pcall(fn,...)
        if not ok then reason="call failed"
        elseif not public(v) then reason="restricted"
        elseif v==nil then reason="no value"
        else reason="readable"; value=v end
    end
    count(diagnostics.reads,key.." / "..reason)
    return value
end
local function logReader()
    return CombatLogGetCurrentEventInfo or (C_CombatLog and C_CombatLog.GetCurrentEventInfo)
end
function ForeverQOLHealingDiagnostics()
    diagnostics.api={combatLogGlobal=type(CombatLogGetCurrentEventInfo)=="function",
        combatLogNamespaced=type(C_CombatLog and C_CombatLog.GetCurrentEventInfo)=="function",
        unitPower=type(UnitPower)=="function",unitPowerMax=type(UnitPowerMax)=="function",
        powerPercent=type(UnitPowerPercent)=="function",percentCurve=CurveConstants and CurveConstants.ScaleTo100~=nil or false,
        meterList=type(C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions)=="function",
        meterByID=type(C_DamageMeter and C_DamageMeter.GetCombatSessionFromID)=="function",
        meterCurrent=type(C_DamageMeter and C_DamageMeter.GetCombatSessionFromType)=="function"}
    diagnostics.retainedByTracker={}
    for _,r in ipairs(history or {}) do count(diagnostics.retainedByTracker,tostring(r.metricsVersion or "legacy")) end
    return diagnostics
end
local function context()
    local _,intellect=read(UnitStat,"player",4)
    local idle,casting=read(GetManaRegen)
    local gear,weights,points={},{},{}
    for slot=1,19 do gear[tostring(slot)]=read(GetInventoryItemLink,"player",slot) or NA end
    local g=ForeverQOLScoring
    local spec,trees=read(g and g.exportDetection)
    local preset,presetName=read(g and g.holyProfile)
    local custom,ranks=read(g and g.weightDetails)
    if type(trees)=="table" then for i,v in ipairs(trees) do points[tostring(i)]=v end end
    local choices=read(g and g.statChoices)
    for _,choice in ipairs(choices or {}) do weights[choice[1]]=read(g.weight,choice[1]) or NA end
    return {level=read(UnitLevel,"player") or NA,intellect=intellect or NA,
        healingPower=read(GetSpellBonusHealing) or NA,holyCritPercent=read(GetSpellCritChance,2) or NA,
        natureCritPercent=read(GetSpellCritChance,4) or NA,castingMP5=number(casting) and casting*5 or NA,
        idleMP5=number(idle) and idle*5 or NA,equipment=gear,detectedSpec=spec or NA,
        talentPointsByTree=next(points) and points or NA,scoringProfile=read(g and g.title) or NA,
        holyPreset=preset,holyPresetLabel=presetName,illuminationRanks=ranks,customWeights=custom,
        statWeights=next(weights) and weights or NA}
end
local function instance()
    if not GetInstanceInfo then return end
    local name,kind,difficulty,_,_,_,_,id=GetInstanceInfo()
    if public(name) and public(kind) and public(id) and public(difficulty) then return name,kind,id,difficulty end
end
local function identifySession(r)
    local name,kind,id,difficulty=instance()
    local key=table.concat({kind or "?",id or "?",difficulty or "?"},"/")
    if sessionKey~=key then
        ForeverQOLDB.healingSessionSequence=(ForeverQOLDB.healingSessionSequence or 0)+1
        sessionID=tostring(time()).."-"..ForeverQOLDB.healingSessionSequence
        sessionKey=key
    end
    r.sessionID=sessionID
    r.instanceID=id or NA
    r.dungeonName=(kind=="party" or kind=="raid") and name or NA
end
-- Retry unavailable power readers at the next combat boundary, never on every event.
local blockedPower={}
local function powerRead(key,fn,...)
    if blockedPower[key] then return end
    local value=reader(key,fn,...)
    if not number(value) then blockedPower[key]=true; return end
    return value
end
local function percentMana(value,maximum)
    if number(value) and number(maximum) and maximum>0 then return 100*value/maximum end
    if not CurveConstants or not CurveConstants.ScaleTo100 then blockedPower["mana percent"]=true end
    if CurveConstants and CurveConstants.ScaleTo100 then
        local pct=powerRead("mana percent",UnitPowerPercent,"player",0,false,CurveConstants.ScaleTo100)
        if number(pct) then return pct end
    end
end
local function mana()
    local value,maximum=powerRead("mana amount",UnitPower,"player",0),reader("max mana",UnitPowerMax,"player",0)
    return number(value) and value or NA,percentMana(value,maximum) or NA
end
local function sampleMana()
    local r=pull.record
    local value,maxMana=powerRead("mana amount",UnitPower,"player",0),reader("max mana",UnitPowerMax,"player",0)
    local elapsed=GetTime()-pull.start
    if not number(maxMana) then pull.maxUnknown=true
    elseif pull.lastMax and maxMana~=pull.lastMax then r.maximumChanged=true end
    if number(maxMana) then pull.lastMax=maxMana; r.maximumMana=math.max(r.maximumMana or 0,maxMana) end
    if number(value) and (not r.lowestMana or value<r.lowestMana) then r.lowestMana,r.lowestManaAt=value,elapsed end
    local pct=percentMana(value,maxMana)
    if pct then
        r.manaPercentSamples=(r.manaPercentSamples or 0)+1
        if not r.lowestManaPercent or pct<r.lowestManaPercent then
            r.lowestManaPercent,r.lowestManaPercentAt,r.maxManaAtLowestPercent=pct,elapsed,number(maxMana) and maxMana or NA
        end
    end
end
local function ratio(a,b)
    return number(a) and number(b) and b>0 and a/b or NA
end
local function spellRow(id,name)
    local key=tostring(id)
    local row=pull.record.spells[key]
    if not row then
        local api=C_Spell or {}
        local label=api.GetSpellName and api.GetSpellName(id)
        local rank=api.GetSpellSubtext and api.GetSpellSubtext(id)
        if GetSpellInfo and (not label or not rank) then
            local n,r=GetSpellInfo(id)
            label=label or n
            rank=rank or r
        end
        row={spellID=id,name=public(name) and name or (public(label) and label) or NA,
            rank=public(rank) and rank and rank~="" and rank or NA,successfulCasts=0,
            healEvents=0,criticalHeals=0,effectiveHealing=0,overhealing=0,estimatedMana=0}
        pull.record.spells[key]=row
    end
    return row
end
local function snapshotEffects()
    local seen={}
    local api=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not api and not UnitBuff then error("no aura reader") end
    for i=1,255 do
        local id,name,sourceUnit
        if api then
            local aura=api("player",i,"HELPFUL")
            if not public(aura) then error("restricted") end
            if not aura then break end
            id,name,sourceUnit=aura.spellId,aura.name,aura.sourceUnit
        else
            local n,_,_,_,_,_,caster,_,_,spell=UnitBuff("player",i)
            id,name,sourceUnit=spell,n,caster
            if public(name) and not name then break end
        end
        if not number(id) or not public(name) then error("restricted") end
        if id==29166 and public(sourceUnit) and sourceUnit and sourceUnit~="player" then pull.assisted=true end
        seen[tostring(id)]={spellID=id,name=name or NA}
    end
    return seen
end
local function effectDescription(id)
    if not id or not C_Spell or not C_Spell.GetSpellDescription then return end
    local ok,value=pcall(C_Spell.GetSpellDescription,id)
    if ok and public(value) and type(value)=="string" and value~="" then return value end
end
local function sampleEffects(initial)
    local ok,seen=pcall(snapshotEffects)
    if not ok then pull.record.auraCoverage="partial or unavailable"; seen={} end
    if GetWeaponEnchantInfo then
        local valid,main,_,_,mainID,off,_,_,offID=pcall(GetWeaponEnchantInfo)
        if valid then
            local function enchant(active,id,slot)
                if public(active) and active and number(id) then
                    seen[slot..":"..id]={enchantID=id,slot=slot,name="Temporary weapon enchant"}
                end
            end
            enchant(main,mainID,"mainHand"); enchant(off,offID,"offHand")
        end
    end
    local now=GetTime()
    for key,start in pairs(pull.active) do
        if not seen[key] then
            local row=pull.record.effects[key]
            row.observedSeconds=row.observedSeconds+now-start
            if ok then row.removals=row.removals+1 end
            pull.active[key]=nil
        end
    end
    for key,info in pairs(seen) do
        if not pull.active[key] then
            local row=pull.record.effects[key]
            if not row then
                row=info; row.description=effectDescription(info.spellID); row.presentAtStart=initial; row.observedSeconds=0; row.gains=0; row.removals=0
                pull.record.effects[key]=row
            end
            if not initial then row.gains=row.gains+1 end
            pull.active[key]=now
        end
    end
end
local function stopDrink()
    if drinkingSince then
        previous.drinkingSeconds=previous.drinkingSeconds+GetTime()-drinkingSince
        drinkingSince=nil
    end
end
local function sampleDrink()
    if not previous or previous.drinkingSeconds==NA then return end
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    local ok,aura=false,nil
    if get and drinkName then ok,aura=pcall(get,"player",drinkName,"HELPFUL") end
    if not ok or not public(aura) then
        drinkingSince=nil
        previous.drinkingSeconds=NA
    elseif aura then
        drinkingSince=drinkingSince or GetTime()
    else stopDrink() end
end
local function trinketSpells()
    local out={}
    local get=C_Item and C_Item.GetItemSpell or GetItemSpell
    if get and GetInventoryItemLink then
        for slot=13,14 do
            local link=GetInventoryItemLink("player",slot)
            if public(link) and link then
                local ok,_,id=pcall(get,link)
                if ok and number(id) then out[id]=true end
            end
        end
    end
    return out
end
local function restorationKind(id,label)
    local lower=label:lower()
    if id==20272 then return "Illumination" end
    if id==29166 or lower:find("innervate",1,true) then return "Innervate" end
    if pull.trinkets[id] or id==18385 or lower:find("trinket",1,true) then return "Trinket" end
    if (lower:find("mana",1,true) and lower:find("potion",1,true)) or id==17531 or id==17530 or id==11903 or id==2023 or id==437 then return "Mana potion" end
    return "Other identified effect"
end
-- Consume healing and restoration from CLEU only. Identical periodic ticks can be real.
local function logEvent(_,event,_,source,_,_,_,dest,_,_,_,id,name,_,amount,extra,power,critical)
    if not public(event) then
        count(diagnostics.reads,"combat log / restricted event type")
        pull.logIncomplete=true
        return
    end
    if not event then count(diagnostics.reads,"combat log / empty payload"); pull.logIncomplete=true; return end
    if event=="SPELL_HEAL" or event=="SPELL_PERIODIC_HEAL" or event=="SPELL_ENERGIZE" or event=="SPELL_PERIODIC_ENERGIZE" then count(diagnostics.combatLogTypes,event) end
    pull.observed=true
    if event=="SPELL_HEAL" or event=="SPELL_PERIODIC_HEAL" then
        if not public(source) then count(diagnostics.reads,"heal / restricted source"); pull.healIncomplete=true; return end
        if source~=player then return end
        if not number(amount) or not number(extra) or not number(id) then count(diagnostics.reads,"heal / missing or restricted amount, overheal or spell ID"); pull.healIncomplete=true; return end
        local effective=math.max(0,amount-extra)
        pull.healed=pull.healed+effective
        pull.over=pull.over+extra
        local row=spellRow(id,name)
        row.effectiveHealing=row.effectiveHealing+effective
        row.overhealing=row.overhealing+extra
        row.healEvents=row.healEvents+1
        if not public(critical) then row.critUnknown=true
        elseif critical then row.criticalHeals=row.criticalHeals+1 end
    elseif event=="SPELL_ENERGIZE" or event=="SPELL_PERIODIC_ENERGIZE" then
        if not public(dest) then count(diagnostics.reads,"restoration / restricted destination"); pull.refundIncomplete=true; return end
        if dest~=player then return end
        if not public(source) then pull.externalUnknown=true; source=nil end
        -- Modern payload: amount, overEnergize, powerType. Legacy: amount, powerType.
        local resource=power
        if public(resource) and resource==nil then resource=extra end
        if not number(resource) or not number(id) then pull.refundIncomplete=true; return end
        if resource~=0 then return end
        local key=tostring(id)
        local row=pull.record.restoration[key]
        if not row then
            local label=public(name) and name or NA
            local category=restorationKind(id,label)
            row={spellID=id,name=label,category=category,events=0,restoredMana=0}
            pull.record.restoration[key]=row
        end
        row.events=row.events+1
        if source==player then row.fromSelf=true elseif source then row.fromOther=true end
        if not source then pull.externalUnknown=true
        elseif source~=player then
            pull.assisted=true
            if number(amount) then pull.external=pull.external+amount end
        end
        if not number(amount) then row.restoredMana=NA; pull.refundIncomplete=true; return end
        if number(row.restoredMana) then row.restoredMana=row.restoredMana+amount end
        pull.restored=pull.restored+amount
        if id==20272 then pull.refunded=pull.refunded+amount end
    end
end
local function castCost(id)
    local get=C_Spell and C_Spell.GetSpellPowerCost or GetSpellPowerCost
    if not get or not number(id) then return end
    local ok,costs=pcall(get,id)
    if not ok or not public(costs) or type(costs)~="table" then return end
    local sum=0
    for _,cost in ipairs(costs) do
        if not public(cost) or type(cost)~="table" or not number(cost.type) then return end
        if not public(cost.requiredAuraID) or not public(cost.hasRequiredAura) then return end
        if cost.type==0 and (cost.requiredAuraID==nil or cost.requiredAuraID==0 or cost.hasRequiredAura==true) then
            if not number(cost.cost) or cost.cost<0 then return end
            sum=sum+cost.cost
        end
    end
    return sum
end
-- Compare the list before and after a personal combat interval. A reused
-- or cumulative session has no unique new ID and cannot fund a pull ratio.
local function meterList()
    local api=C_DamageMeter
    local rows=reader("meter sessions",api and api.GetAvailableCombatSessions)
    if type(rows)~="table" then return end
    local ids={}
    for _,row in ipairs(rows) do
        if not public(row) or not number(row.sessionID) then return end
        ids[row.sessionID]=number(row.durationSeconds) and row.durationSeconds or false
    end
    return ids
end
local function meterMatch(r,before)
    if not before then return "no start baseline" end
    local after=meterList()
    if not after then return "no end baseline" end
    local id
    for candidate in pairs(after) do
        if before[candidate]==nil then
            if id then return "multiple new segments" end
            id=candidate
        end
    end
    if not id then return "no unique new segment" end
    local api=C_DamageMeter
    local kind=Enum and Enum.DamageMeterType and Enum.DamageMeterType.HealingDone
    if not kind then return "no healing meter" end
    local session=reader("meter by ID",api.GetCombatSessionFromID,id,kind)
    if type(session)~="table" then return "session unavailable" end
    local duration=number(session.durationSeconds) and session.durationSeconds or after[id]
    if not duration or duration<=0 or math.abs(duration-r.durationSeconds)>math.min(2,r.durationSeconds*.1) then
        return "segment duration mismatch or unavailable"
    end
    if not public(session.combatSources) or type(session.combatSources)~="table" then return "sources unavailable" end
    for _,source in ipairs(session.combatSources) do
        if public(source) and public(source.isLocalPlayer) and source.isLocalPlayer and number(source.totalAmount) then
            local amount=source.totalAmount
            local data={id=id,playerHealingDone=amount,durationSeconds=duration,basis="unique new segment by ID"}
            -- HealingDone is the client's meter metric. Its definition on Forever
            -- is not established by the field name; keep separate from CLEU effective healing.
            data.healingDonePerSecond=ratio(amount,r.durationSeconds)
            data.healingDonePerEstimatedMana=ratio(amount,r.estimatedCastMana)
            local detail=reader("meter spell detail",api.GetCombatSessionSourceFromID,id,kind,player,nil)
            if type(detail)=="table" and public(detail.combatSpells) and type(detail.combatSpells)=="table" then
                data.healingDoneBySpell={}
                for _,spell in ipairs(detail.combatSpells) do
                    if public(spell) and number(spell.spellID) and number(spell.totalAmount) then
                        local key=tostring(spell.spellID)
                        data.healingDoneBySpell[key]=(data.healingDoneBySpell[key] or 0)+spell.totalAmount
                    end
                end
            end
            r.latestMeterSession=data
            return "matched"
        end
    end
    return "no readable local player"
end
local function captureMeter(r,before)
    if r.latestMeterSession then return end
    local ok,reason=pcall(meterMatch,r,before)
    r.meterCoverage=ok and reason or "reader failed"
    count(diagnostics.reads,"healing meter / "..r.meterCoverage)
end
local function finish()
    local r=pull.record
    local baseline=pull.meterBaseline
    r.durationSeconds=GetTime()-pull.start
    blockedPower={}
    r.endMana,r.endManaPercent=mana()
    local known=pull.observed and not pull.logIncomplete
    r.effectiveHealing=known and not pull.healIncomplete and pull.healed or NA
    r.illuminationMana=known and not pull.refundIncomplete and pull.refunded or NA
    r.estimatedCastMana=pull.costKnown and pull.cost or NA
    r.effectiveHealingPerEstimatedMana=number(r.effectiveHealing) and number(r.estimatedCastMana) and r.estimatedCastMana>0 and r.effectiveHealing/r.estimatedCastMana or NA
    sampleMana()
    for key,start in pairs(pull.active) do
        local row=r.effects[key]
        row.observedSeconds=row.observedSeconds+GetTime()-start
    end
    for key,effect in pairs(r.effects) do
        local category=effect.spellID==29166 and "Innervate" or pull.trinkets[effect.spellID] and "Trinket"
        if category then
            local source=r.restoration[key] or {spellID=effect.spellID,name=effect.name,category=category,restoredMana=NA,events=0}
            source.observedAuraSeconds=effect.observedSeconds
            source.auraGains=effect.gains
            r.restoration[key]=source
        end
    end
    for key,spell in pairs(r.spells) do
        local category=restorationKind(spell.spellID,spell.name)
        if spell.successfulCasts>0 and (category=="Trinket" or category=="Innervate" or category=="Mana potion") then
            local source=r.restoration[key] or {spellID=spell.spellID,name=spell.name,category=category,restoredMana=NA,events=0}
            source.successfulActivations=spell.successfulCasts
            r.restoration[key]=source
        end
    end
    r.overhealing=known and not pull.healIncomplete and pull.over or NA
    r.rawHealing=number(r.effectiveHealing) and r.effectiveHealing+r.overhealing or NA
    local fraction=ratio(r.overhealing,r.rawHealing)
    r.overhealingPercent=number(fraction) and fraction*100 or NA
    r.estimatedGrossManaPerMinute=ratio(r.estimatedCastMana,r.durationSeconds/60)
    r.identifiedRestoredMana=known and not pull.refundIncomplete and pull.restored or NA
    r.combatLogStatus=not logRegistered and "API or registration unavailable" or pull.logIncomplete and "restricted or unreadable events" or not pull.observed and "no readable events" or "received events"
    r.effectiveHealingSource=number(r.effectiveHealing) and "combat log" or NA
    r.healingCoverage=known and not pull.healIncomplete and "observed" or NA
    r.restorationCoverage=known and not pull.refundIncomplete and "observed" or NA
    for _,row in pairs(r.spells) do
        if r.healingCoverage==NA then row.effectiveHealing,row.overhealing,row.healEvents=NA,NA,NA end
        if row.critUnknown or r.healingCoverage==NA then row.criticalHeals=NA end
        local crit=ratio(row.criticalHeals,row.healEvents)
        row.criticalHealPercent=number(crit) and crit*100 or NA
        row.averageEffectiveHealingPerCast=ratio(row.effectiveHealing,row.successfulCasts)
        row.effectiveHealingPerEstimatedMana=ratio(row.effectiveHealing,row.estimatedMana)
    end
    r.externalRestoredMana=known and not pull.refundIncomplete and not pull.externalUnknown and pull.external or NA
    r.externallyAssisted=pull.assisted or (r.externalRestoredMana==NA and NA) or false
    local innervate=r.restoration["29166"]
    r.innervateObserved=innervate~=nil
    if not innervate and (r.restorationCoverage==NA or r.auraCoverage~="observed") then r.innervateObserved=NA end
    r.observedManaDrop=number(r.startMana) and number(r.endMana) and r.startMana-r.endMana or NA
    r.netObservedManaConsumed=not r.maximumChanged and not pull.maxUnknown and r.observedManaDrop or NA
    r.drinkingSeconds=0
    r.drinkingWindow="in progress"
    captureMeter(r,baseline)
    if not r.latestMeterSession and baseline and C_Timer and C_Timer.After then
        C_Timer.After(1,function() if previous==r and not pull then captureMeter(r,baseline) end end)
    end
    table.insert(history,1,r)
    history[51]=nil
    previous,pull=r,nil
    sampleDrink()
    -- A delayed reading can include regeneration. Never substitute it for a combat low.
    if C_Timer and C_Timer.After and not r.endedByDeath then
        local ended=GetTime()
        C_Timer.After(.5,function()
            if previous~=r or pull or drinkingSince or r.drinkingSeconds~=0 or GetTime()-ended>2 then return end
            local value=reader("post combat mana",UnitPower,"player",0)
            local cap=reader("post combat maximum",UnitPowerMax,"player",0)
            if number(value) and number(cap) and cap>0 then
                r.afterCombatManaPercent=100*value/cap
                r.afterCombatDelay=GetTime()-ended
            end
        end)
    end
end
local totals={totalCombatSeconds="durationSeconds",totalEffectiveHealing="effectiveHealing",
    totalRawHealing="rawHealing",totalOverhealing="overhealing",totalEstimatedManaSpent="estimatedCastMana",
    totalIdentifiableManaRestored="identifiedRestoredMana",totalDrinkingSeconds="drinkingSeconds",
    lowestManaPercent="lowestManaPercent"}
local rates={
    effectiveHealingPerEstimatedMana={"effectiveHealing","estimatedCastMana",1},
    effectiveHealingPerSecond={"effectiveHealing","durationSeconds",1},
    overhealingPercent={"overhealing","rawHealing",100},
    estimatedGrossManaPerMinute={"estimatedCastMana","durationSeconds",60},
    identifiableManaRestoredPerMinute={"identifiedRestoredMana","durationSeconds",60},
    illuminationManaPerMinute={"illuminationMana","durationSeconds",60},
    externalManaRestoredPerMinute={"externalRestoredMana","durationSeconds",60},
    netObservedManaConsumptionPerMinute={"netObservedManaConsumed","durationSeconds",60}}
-- Generated on export from the same retained rows, including older records.
local function review(rows)
    local a={manaRead=0,afterRead=0,drinksRead=0,refundsRead=0,deaths=0,presets={},meterStatus={}}
    local low,after,drinks,refunds=0,0,0,0
    for _,r in ipairs(rows) do
        local c=type(r.startContext)=="table" and r.startContext or {}
        local label=c.holyPresetLabel or c.scoringProfile or NA
        if c.customWeights then label=label.." (custom)" end
        count(a.presets,label)
        count(a.meterStatus,r.meterCoverage or NA)
        if r.endedByDeath then a.deaths=a.deaths+1 end
        if number(r.lowestManaPercent) then
            a.manaRead=a.manaRead+1
            if r.lowestManaPercent<=20 then low=low+1 end
        end
        if number(r.afterCombatManaPercent) then
            a.afterRead=a.afterRead+1
            if r.afterCombatManaPercent<=20 then after=after+1 end
        end
        if r.drinkingWindow=="complete" and number(r.drinkingSeconds) then
            a.drinksRead=a.drinksRead+1
            if r.drinkingSeconds>0 then drinks=drinks+1 end
        end
        if number(r.illuminationMana) then a.refundsRead=a.refundsRead+1; refunds=refunds+r.illuminationMana end
    end
    a.pullsAtOrBelow20=a.manaRead>0 and low or NA
    a.afterAtOrBelow20=a.afterRead>0 and after or NA
    a.drinkWindows=a.drinksRead>0 and drinks or NA
    a.illuminationMana=a.refundsRead>0 and refunds or NA
    if #rows==0 then a.nextTest="Record a dungeon run first."
    elseif low>=2 then a.nextTest="Repeated low mana. Compare drinking time with more regeneration on similar pulls."
    elseif a.manaRead==0 and after>=2 then a.nextTest="Low after combat. Compare end reserves on similar pulls. Combat lows unknown."
    elseif a.manaRead==0 then a.nextTest="Combat mana unavailable. Compare drinks and post-combat reserves across similar runs."
    elseif a.manaRead<#rows or low>0 then a.nextTest="Repeat similar pulls and check mana coverage before changing weights."
    else a.nextTest="No sampled lows. Compare healing and drinking time on similar pulls before changing gear." end
    return a
end
local function summarize(rows)
    local summary={review=review(rows),pullCount=#rows,coverage={},restoredBySource={}}
    local measured,seconds,healing,pairedMana,pairedHealing,paired=0,0,0,0,0,0
    for _,r in ipairs(rows) do
        local m=r.latestMeterSession
        if r.meterCoverage=="matched" and m and number(m.playerHealingDone) and number(r.durationSeconds) then
            measured=measured+1; seconds=seconds+r.durationSeconds; healing=healing+m.playerHealingDone
            if number(r.estimatedCastMana) then
                paired=paired+1; pairedMana=pairedMana+r.estimatedCastMana; pairedHealing=pairedHealing+m.playerHealingDone
            end
        end
    end
    summary.matchedMeter={pulls=measured,manaPairedPulls=paired,healingDone=measured>0 and healing or NA,
        healingDonePerSecond=ratio(healing,seconds),healingDonePerEstimatedMana=ratio(pairedHealing,pairedMana)}
    for key,field in pairs(totals) do
        local total,count=0,0
        for _,r in ipairs(rows) do
            local value=r[field]
            if number(value) and (field~="drinkingSeconds" or r.drinkingWindow=="complete") then
                if key=="lowestManaPercent" then total=count==0 and value or math.min(total,value)
                else total=total+value end
                count=count+1
            end
        end
        summary[key]=count>0 and total or NA
        summary.coverage[key]=count
    end
    for key,fields in pairs(rates) do
        local numerator,denominator,count=0,0,0
        for _,r in ipairs(rows) do
            local n,d=r[fields[1]],r[fields[2]]
            if number(n) and number(d) and (fields[2]~="durationSeconds" or d>0) then
                numerator=numerator+n; denominator=denominator+d; count=count+1
            end
        end
        summary[key]=denominator>0 and numerator*fields[3]/denominator or NA
        summary.coverage[key]=count
    end
    local covered=0
    for _,r in ipairs(rows) do
        if type(r.restoration)=="table" and r.restorationCoverage=="observed" then
            covered=covered+1
            for id,entry in pairs(r.restoration) do
                local bySource=summary.restoredBySource[id] or {name=entry.name,category=entry.category,measuredPulls=0,amount=NA}
                if number(entry.restoredMana) then
                    bySource.amount=(number(bySource.amount) and bySource.amount or 0)+entry.restoredMana
                    bySource.measuredPulls=bySource.measuredPulls+1
                end
                summary.restoredBySource[id]=bySource
            end
        end
    end
    summary.coverage.restoredBySource=covered
    if covered==0 then summary.restoredBySource=NA end
    return summary
end
function ForeverQOLRecordedHealingPullCount()
    return history and #history
end
function ForeverQOLHealingExport()
    local rows=setmetatable({},{list=true})
    for i,r in ipairs(history or {}) do
        local copy={}
        for key,val in pairs(r) do copy[key]=val end
        if r==previous and drinkingSince then copy.drinkingSeconds=copy.drinkingSeconds+GetTime()-drinkingSince end
        for key,fields in pairs(rates) do
            local value=ratio(copy[fields[1]],copy[fields[2]])
            copy[key]=number(value) and value*fields[3] or NA
        end
        for _,field in ipairs({"startContext","sessionID","instanceID","dungeonName","externalRestoredMana",
            "netObservedManaConsumed","lowestManaPercent","externallyAssisted","innervateObserved","rawHealing",
            "overhealing","identifiedRestoredMana","lowestMana","lowestManaAt","lowestManaPercentAt","maximumMana"}) do
            if copy[field]==nil then copy[field]=NA end
        end
        rows[i]=copy
    end
    local groups,sessions={},{}
    for _,r in ipairs(rows) do
        if r.sessionID~=NA then
            groups[r.sessionID]=groups[r.sessionID] or {}
            table.insert(groups[r.sessionID],r)
        end
    end
    for id,group in pairs(groups) do
        local summary=summarize(group)
        summary.dungeonName=group[1].dungeonName
        summary.instanceID=group[1].instanceID
        sessions[id]=summary
    end
    return {schemaVersion=3,pulls=rows,retainedSummary=summarize(rows),sessions=sessions,
        coverageBasis="Count of retained pulls contributing measured values; ratios use matched totals. Drinking totals use completed intervals.",
        observedManaBasis="Start minus end mana; signed, excludes pulls with changing or unknown maximum mana. No inference of passive regeneration.",
        externalManaBasis="Mana energize events attributed to a source other than the player.",
        scope="Personal combat intervals; latest 50 completed pulls",manaBasis="Estimated spellbook costs of successful casts, before refunds"}
end
frame:SetScript("OnEvent",function(_,event,unit,cast,id,...)
    if event:sub(1,5)=="UNIT_" then
        if not public(unit) or unit~="player" then return end
        if event~="UNIT_AURA" and not pull then return end
        if (event=="UNIT_POWER_UPDATE" or event=="UNIT_MAXPOWER" or event=="UNIT_POWER_FREQUENT")
            and (not public(cast) or (cast~=nil and cast~="MANA")) then return end
    end
    count(diagnostics.events,event)
    if event=="PLAYER_LOGIN" then
        local _,class=UnitClass("player")
        if class~="PALADIN" and class~="PRIEST" and class~="DRUID" then return end
        player=UnitGUID("player")
        if not public(player) or not player then return end
        ForeverQOLDB.healingPulls=ForeverQOLDB.healingPulls or {}
        history=ForeverQOLDB.healingPulls[player] or {}
        ForeverQOLDB.healingPulls[player]=history
        if history[1] and history[1].drinkingWindow=="in progress" then history[1].drinkingWindow="interrupted" end
        drinkName=C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(430) or (GetSpellInfo and GetSpellInfo(430))
        -- Forever blocks addon registration itself, even inside pcall.
        logRegistered=false
        diagnostics.registration.combatLog="skipped: restricted on WoW Forever"
    elseif history then
        if event=="PLAYER_REGEN_DISABLED" and not pull then
            if previous then stopDrink(); previous.drinkingWindow="complete"; previous=nil end
            local r={startedAt=time(),zone=GetRealZoneText and GetRealZoneText() or NA}
            blockedPower={}
            local baseline=read(meterList)
            r.startMana,r.startManaPercent=mana()
            identifySession(r)
            r.startContext=context()
            r.metricsVersion=6
            r.spells,r.restoration,r.effects={},{},{}
            r.auraCoverage="observed"
            pull={record=r,meterBaseline=baseline,start=GetTime(),cost=0,costKnown=true,refunded=0,healed=0,over=0,restored=0,active={},external=0,completedCasts={},pendingCosts={},trinkets=trinketSpells()}
            sampleMana()
            sampleEffects(true)
        elseif event=="PLAYER_REGEN_ENABLED" and pull then finish()
        elseif event=="COMBAT_LOG_EVENT_UNFILTERED" and pull then
            local ok
            if type(unit)=="number" and public(cast) and type(cast)=="string" then
                ok=pcall(logEvent,unit,cast,id,...)
                count(diagnostics.reads,"combat log / event payload")
            else
                local fn=logReader()
                ok=fn and pcall(function() logEvent(fn()) end)
                count(diagnostics.reads,not fn and "combat log / missing reader" or ok and "combat log / reader returned" or "combat log / read failed")
            end
            if not ok then pull.logIncomplete=true end
        elseif pull and (event=="UNIT_POWER_UPDATE" or event=="UNIT_POWER_FREQUENT" or event=="UNIT_MAXPOWER") then
            if event=="UNIT_MAXPOWER" or not blockedPower["mana amount"] or not blockedPower["mana percent"] then sampleMana() end
        elseif pull and (event=="UNIT_AURA" or event=="UNIT_INVENTORY_CHANGED") then sampleEffects(false)
        elseif pull and event=="UNIT_SPELLCAST_START" and public(cast) and cast and number(id) then
            pull.pendingCosts[cast]=castCost(id)
        elseif event=="UNIT_SPELLCAST_SUCCEEDED" and pull and public(unit) and unit=="player" then
            if not number(id) or not public(cast) or not cast then pull.costKnown=false; return end
            if public(cast) and cast then
                if pull.completedCasts[cast] then return end
                pull.completedCasts[cast]=true
            end
            local row=spellRow(id)
            row.successfulCasts=row.successfulCasts+1
            local cost=public(cast) and cast and pull.pendingCosts[cast]
            if public(cast) and cast then pull.pendingCosts[cast]=nil end
            cost=cost or castCost(id)
            if cost and number(row.estimatedMana) then row.estimatedMana=row.estimatedMana+cost else row.estimatedMana=NA end
            if cost then pull.cost=pull.cost+cost else pull.costKnown=false end
        elseif event=="UNIT_AURA" and previous and public(unit) and unit=="player" then sampleDrink()
        elseif pull and (event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_INTERRUPTED") then
            if public(cast) and cast then pull.pendingCosts[cast]=nil end
        elseif event=="PLAYER_DEAD" and previous then
            stopDrink(); previous.drinkingWindow="interrupted"; previous=nil
        elseif event=="PLAYER_DEAD" and pull then
            pull.record.endedByDeath=true
            finish()
            stopDrink(); previous.drinkingWindow="interrupted"; previous=nil
        elseif event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_LOGOUT" then
            sessionKey=nil
            if previous then stopDrink(); previous.drinkingWindow="interrupted"; previous=nil end
            pull=nil
        end
    end
end)
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_LEAVING_WORLD","PLAYER_DEAD","PLAYER_LOGOUT"}) do frame:RegisterEvent(event) end
frame:RegisterUnitEvent("UNIT_AURA","player")
frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")

for _,event in ipairs({"UNIT_POWER_UPDATE","UNIT_MAXPOWER","UNIT_INVENTORY_CHANGED","UNIT_SPELLCAST_START","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTED"}) do frame:RegisterUnitEvent(event,"player") end

diagnostics.registration.frequentPower="unused; mana updates only"

-- FQOL settings hub: addon-owned pages, controls and character assignments.
local _,ns=...
local function flag(key) return function() return ForeverQOLDB[key]~=false end end
local function put(key) return function(v) ForeverQOLDB[key]=not not v end end
local function toggle(key,name)
    return function(v)
        if (ForeverQOLDB[key]~=false)~=v and _G[name] then _G[name]() end
    end
end
local function option(label,get,set,hint) return {label=label,get=get,set=set,hint=hint} end
local function paladinOnly(...)
    local entry=option(...)
    entry.class="PALADIN"
    return entry
end
local options={
    General={
        option("FQ bar",function() return ForeverQOLDB.statusBarEnabled==true end,function(v) ForeverQOLSetStatusBar(v) end,"Keep your stats visible at the top of the screen."),
        option("XP progress bar",flag("statusBarXP"),function(v) ForeverQOLDB.statusBarXP=v; ForeverQOLRefreshStatusBar() end,"Show experience progress in the FQ bar. It hides by itself at the highest level."),
        option("Hide standard XP and reputation bars",function()
            local v=ForeverQOLDB.hideNativeProgress
            if v==nil then return ForeverQOLDB.statusBarEnabled==true end
            return v
        end,function(v) ForeverQOLDB.hideNativeProgress=v; ForeverQOLRefreshStatusBar() end,"Hides the game's own XP and reputation bars, also when you do not use the ones in the FQ bar."),
        option("Reputation progress bar",flag("statusBarRep"),function(v) ForeverQOLDB.statusBarRep=v; ForeverQOLRefreshStatusBar() end,"Show the faction you track in the Reputation window in the FQ bar."),
        option("Minimap button",function() return not ForeverQOLDB.minimap or not ForeverQOLDB.minimap.hide end,function(v) ForeverQOLSetMinimap(v) end,"Left-click opens the settings, right-click a menu."),
        option("Quick banker and vendor dialogue",flag("autoServices"),put("autoServices"),"Goes straight to the shop or bank window when that is all an NPC offers. In Shadowfang Keep it also asks the freed prisoner to unlock the courtyard door. Hold Shift to keep the dialogue."),
        option("Sell grey junk at vendors",flag("autoSellJunk"),toggle("autoSellJunk","ForeverQOLToggleAutoSell"),"Waits while Polestar, Mastercraft or OneForAll sells your greys, because they keep the ones you still need."),
        option("Notify me of party level-ups",flag("partyLevelGrats"),toggle("partyLevelGrats","ForeverQOLToggleLevelGrats"),"A chat message when someone in your party gains a level, with a link that prepares your congratulations."),
        option("Open loot rolls by itself",function() return ForeverQOLLootRollAutoOpen and ForeverQOLLootRollAutoOpen() or false end,function(v) if ForeverQOLSetLootRollAutoOpen then ForeverQOLSetLootRollAutoOpen(v) end end,"Opens the loot roll window when something is rolled for. You can always open it with /fqolrolls."),
        option("Dice button for loot rolls",function() return not ForeverQOLLootDice or ForeverQOLLootDice() end,function(v) if ForeverQOLSetLootDice then ForeverQOLSetLootDice(v) end end,"The small dice on your screen. Turn it off when another addon shows your rolls. /fqolrolls still opens the window."),
        option("Tell the party when I reset dungeons",flag("resetMessage"),put("resetMessage"),"Passes the reset message on to your party chat when you are the leader."),
        option("Lua error button",flag("errorButton"),function(v) ForeverQOLSetErrorButton(v) end,"A button that appears when an addon has an error. Turn it off when another addon collects your errors."),
        option("Shift-drag the damage meter",flag("moveDamageMeter"),put("moveDamageMeter"),"Hold Shift to move or resize the game's own damage meter. After turning it off, type /reload to have the meter back where Edit Mode puts it."),
        paladinOnly("Oath of Light countdown",flag("oathTimer"),put("oathTimer"),"Time left on your Oath of Light next to the party frame of whoever has it, in the last 15 minutes."),
    },
    Buffing={
        option("Scroll-up party buff queue",flag("partyBlessings"),toggle("partyBlessings","ForeverQOLTogglePartyBlessings"),"Refresh eligible Priest buffs and your own normal Paladin blessings at 15 minutes remaining. Buffs lasting 15 minutes or less refresh at half duration. Scroll up once per buff outside combat."),
        option("Scroll-up buffs over party frames",flag("partyBlessingHover"),toggle("partyBlessingHover","ForeverQOLToggleBlessingHover"),"Scroll up over someone's party or raid frame to buff them. Ctrl+scroll up over the frame changes the buff for that one person, out of combat."),
        option("Scroll-up buffs over nearby players",flag("mouseoverBlessings"),toggle("mouseoverBlessings","ForeverQOLToggleMouseoverBlessings"),"Scroll up over a friendly player in the world to buff them."),
        paladinOnly("Greater Blessings when they are free",flag("greaterBlessings"),put("greaterBlessings"),"With the Legacy perk Reagent Economy, scrolling up casts the longer Greater Blessings on you and your group. Players outside your group, and classes with mixed assignments, get the normal ones."),
        paladinOnly("Missing Wisdom reminder",flag("wisdomReminder"),function(v) ForeverQOLSetWisdomReminder(v) end,"Shows a reminder while you miss Blessing of Wisdom."),
        paladinOnly("Missing Wisdom reminder in every spec",function() return ForeverQOLDB.wisdomTank==true end,function(v) ForeverQOLSetWisdomTank(v) end,"Off: the reminder shows in Holy spec only."),
        paladinOnly("Righteous Fury reminder in tank spec",flag("furyReminder"),put("furyReminder"),"Your frame glows orange when Righteous Fury is missing or has 10 minutes or less left. Scroll up over your frame to cast it. Needs scroll-up buffs over party frames."),
        paladinOnly("Aura bar warnings",flag("auraWarning"),function(v)
            if ForeverQOLSetAuraWarning then ForeverQOLSetAuraWarning(v) else ForeverQOLDB.auraWarning=v end
        end,"Show when you have no aura selected or another Paladin is using the same aura. Drag the warning to move it, right-click it to put it back above the stance buttons."),
    },
    Bags={
        option("One combined bag, including reagents",function()
            local get=C_CVar and C_CVar.GetCVar or GetCVar
            if not get then return false end
            local ok,v=pcall(get,"combinedBags")
            return ok and (not issecretvalue or not issecretvalue(v)) and v=="1"
        end,function(v) ForeverQOLOneBagCommand(v and "on" or "off") end),
        option("Drag bag titles to move them",flag("movableBags"),function(v) ForeverQOLBagCommand(v and "on" or "off") end),
        option("Show only the backpack button",flag("backpackOnly"),function(v) ForeverQOLSetBackpackOnly(v) end,"Hides extra bag, reagent and keyring icons on the bottom bar. Their contents stay available."),
        option("Green upgrade arrows in bags and bank",flag("bagUpgradeArrows"),function(v)
            ForeverQOLDB.bagUpgradeArrows=v
            ForeverQOLScoring.refreshBagArrows()
        end,"Mark gear that scores higher than your own for your active FQ Upgrades profile. Hold a ring, trinket or dual-wield weapon to see a green bar on the recommended character slot."),
    },
    ["Group Finder"]={
        option("Use current spec role",function() return ForeverQOLDB.compactLFG and ForeverQOLDB.compactLFG.autoSpecRole end,
            ForeverQOLSetFinderAutoRole,"Select your role on a clear talent-role change. You can still change the filters manually."),
        option("Compact group search",function() return not ForeverQOLDB.compactLFG or ForeverQOLDB.compactLFG.enabled~=false end,
            function(v) if ForeverQOLSetCompactLFG then ForeverQOLSetCompactLFG(v) end end),
        option("Shift-click whisper",function() return not ForeverQOLDB.compactLFG or ForeverQOLDB.compactLFG.quickWhisperEnabled~=false end,
            function(v) ForeverQOLDB.compactLFG.quickWhisperEnabled=v; ns.updateWhisperLabel() end,"Shift-left-click a group to whisper its leader immediately."),
        option("Spam filter",function() return not ForeverQOLDB.compactLFG or ForeverQOLDB.compactLFG.hideSummons~=false end,function(v) ForeverQOLSetLFGSummonFilter(v) end,"Hide likely adverts and listings you mark as spam. Right-click a listing to mark it."),
        option("Mark who is at the dungeon",function() return not ForeverQOLDB.compactLFG or ForeverQOLDB.compactLFG.markZone~=false end,function(v) ForeverQOLSetLFGZoneMark(v) end,"Green: at the dungeon or next door, listed first. Red: somewhere else, listed last. Groups go by their leader."),
    },
    ["Maps & Routes"]={
        option("Zone entrance arrows",flag("zoneLinks"),toggle("zoneLinks","ForeverQOLToggleZoneLinks")),
        option("Boat docks and shipping routes",flag("boatDocks"),toggle("boatDocks","ForeverQOLToggleDocks")),
        option("Blue player map marker",flag("highResolutionPlayerMarker"),toggle("highResolutionPlayerMarker","ForeverQOLTogglePlayerMarker")),
        option("Rare alert",function() return ns.RareAlert~=nil and ns.RareAlert.on() end,function(v) if ns.RareAlert then ns.RareAlert.set(v) end end,"A box when a rare is near. Click it to target him. Starts switched off if you use RareScanner."),
        option("Rare alert sound",flag("rareAlertSound"),put("rareAlertSound"),"The raid warning sound along with the box."),
    },
    Dungeons={
        option("Dungeon boss screen",flag("dungeonPanel"),toggle("dungeonPanel","ForeverQOLToggleDungeonPanel"),"Shows bosses, time and gold in dungeons with routes. Click a boss to target it, double-click for the arrow, right-click for its loot."),
        option("Close dungeon trackers of other addons",function() return ForeverQOLDB.closeOtherTrackers==true end,function(v) if ns.CloseOtherTrackers then ns.CloseOtherTrackers(v) end end,"Keeps the dungeon trackers of Dungeon Journal and OneForAll closed, so only the Forever QOL boss screen opens. Their loot lists and other windows keep working."),
        option("Combat log in dungeons",function() return ForeverQOLDB.dungeonLog==true end,function(v) if ns.DungeonLog then ns.DungeonLog.set(v) end end,"Starts /combatlog by itself when you enter a dungeon and stops it a few minutes after you leave. The files are saved in the game's Logs folder and can grow large."),
    },
    ["Gold & Farming"]={},
    ["Travel Timers"]={
        option("Flight bar",flag("flightTimerEnabled"),function(v)
        ForeverQOLDB.flightTimerEnabled=v; ForeverQOLApplyFlightSettings()
    end),
        option("Skip flight master dialogue",flag("autoFlightDialogue"),put("autoFlightDialogue")),
        option("Sleeping bag stack countdown",flag("sleepingBagTimer"),function(v) ForeverQOLSetSleepingBagTimer(v) end),
    },
    Professions={
        option("Instant recipe price totals (hold Shift)",flag("reagentPrices"),function(v) ForeverQOLSetReagentPrices(v) end),
        option("Buy recipe reagents at vendors",flag("merchantReagents"),function(v) ForeverQOLSetMerchantReagents(v) end),
        option("Crafting batch timer",flag("craftingTimer"),put("craftingTimer")),
        option("Multi-Enchant button",flag("multiEnchant"),put("multiEnchant"),"A button next to Enchant that also confirms replacing the old enchant. Shows from the next time you open the window."),
        option("Weapon stone and oil helper",flag("weaponPicker"),put("weaponPicker"),"Shows your weapons when you use a sharpening stone, weightstone or oil, so you can click the one to apply it to."),
        option("Shift-hover trainer item comparisons",flag("trainerCompare"),put("trainerCompare")),
    },
    ["FQ Upgrades"]={},
    Tooltips={
        option("Carried / bank item counts",flag("itemCounts"),put("itemCounts")),
        option("Gear score comparisons in tooltips",flag("gearAdvice"),put("gearAdvice")),
        option("Show my other specs on item tooltips",flag("otherSpecTooltip"),put("otherSpecTooltip"),"Shows whether an item is an upgrade for the specs you are not playing. Each is compared with its own equipment set, or with what you last fought in as that spec."),
        option("Highlight highest-value quest reward",flag("questVendorValue"),function(v) ForeverQOLSetQuestVendorValue(v) end),
    },
    Combat={
        option("Friendly mouseover casting",function() return ForeverQOLMouseoverCastingEnabled() end,function(v) ForeverQOLSetMouseoverCasting(v) end,"Hover a living ally and press a helpful spell key on the standard action bars. Attacks use your selected target. Custom macros keep their own targeting rules."),
        option("Renew / Rejuvenation timer",flag("renewEstimate"),function(v) ForeverQOLSetRenewEstimate(v) end,"Small seconds-only countdown beside your player, target and party health bars. Tracks your own Renew (15 seconds) or Rejuvenation (estimated 12 seconds) and turns amber in the final 3 seconds; early dispels may remain until expiry in combat."),
        option("Action-bar cooldown numbers",function() return not ForeverQOLDB.cooldownNumbers or ForeverQOLDB.cooldownNumbers.enabled~=false end,
            function(v) ForeverQOLDB.cooldownNumbers=ForeverQOLDB.cooldownNumbers or {}; ForeverQOLDB.cooldownNumbers.enabled=v end),
        option("Cooldown decimals below 10 seconds",function() return not ForeverQOLDB.cooldownNumbers or ForeverQOLDB.cooldownNumbers.decimals~=false end,
            function(v) ForeverQOLDB.cooldownNumbers=ForeverQOLDB.cooldownNumbers or {}; ForeverQOLDB.cooldownNumbers.decimals=v end),
        option("Click to dispel and show indicators",function() return not ForeverQOLDB.clickPurify or ForeverQOLDB.clickPurify.enabled~=false end,
            function(v) ForeverQOLPurifyCommand(v and "on" or "off") end),
    },
    ["Character Export"]={},
    About={
    },
}
ForeverQOLSettingsOptions=options
local window,content
local current="General"
local pages,nav={},{}
local selectPage,refresh
local order={"General","Buffing","Bags","Group Finder","Maps & Routes","Dungeons","Travel Timers","Gold & Farming","Professions","FQ Upgrades","Tooltips","Combat","Character Export","About"}
local descriptions={
    General="Everyday conveniences and the FQ bar.",
    Buffing="Scroll-up casting and your character's party assignments.",
    Bags="Combined inventory, reagents and movable bag windows.",
    ["Group Finder"]="Compact listings, role filters and hidden summon services.",
    ["Maps & Routes"]="Zone connections, map markers and waypoint routes.",
    Dungeons="The route arrow and the boss screen: what they do and how they look.",
    ["Travel Timers"]="Flight countdowns, sleeping bag progress and timer appearance.",
    ["Gold & Farming"]="Gold balances, dungeon farming performance and run history.",
    Professions="Crafting, reagent purchases and recipe price totals.",
    ["FQ Upgrades"]="Equipment recommendations, database health and auction prices.",
    Tooltips="Item information and equipment comparisons.",
    Combat="Mouseover casting, healing timers, cooldowns and party dispels.",
    ["Character Export"]="Share a character snapshot with external analysis tools.",
    About="Version, useful commands and diagnostics.",
}
local notes={
    Buffing="One scroll casts one spell. Choices prepare out of combat; party frames can use their prepared spell in combat. Unlearned spells are skipped.",
    ["Maps & Routes"]="Click a placed map pin to start its waypoint, or enter /fqway. These options only affect the markers of Forever QOL.",
    ["Travel Timers"]="Polestar's visible flight bar takes priority. Its boat alerts keep their own settings.",
    Combat="The dispel is the best one you know: Cleanse or Purify, Abolish or Cure Poison, or Dispel Magic. Every other click works as usual.",
    Tooltips="Changes appear when the tooltip opens again. Gear scores are estimates, not a complete simulation.",
    Professions="Reagent purchases use your selected craft count and carried materials. Shift recipe prices use Auctionator's cached prices when available.",
    Bags="Bag positions are saved. Reset them if a bag ends up out of reach.",
}
local function combat() return InCombatLockdown and InCombatLockdown() end
local function text(parent,value,x,y,width,font)
    local t=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    t:SetFontObject(font=="GameFontNormalLarge" and ForeverQOLUIFontTitle
        or font=="GameFontNormal" and ForeverQOLUIFontSection
        or font=="GameFontHighlightSmall" and ForeverQOLUIFontSmall or ForeverQOLUIFontBody)
    t:SetPoint("TOPLEFT",x,y); if width then t:SetWidth(width) end
    t:SetJustifyH("LEFT"); t:SetSpacing(3); t:SetText(value); return t
end
local settingsButton=ForeverQOLStyleSettingsButton
-- Measure an unconstrained caption so shorter buttons can grow again on a label change.
local function fitCaption(button,limit,padding)
    local measure=button:CreateFontString(nil,"OVERLAY","GameFontNormal")
    measure:Hide()
    local lastCaption,lastFont
    local function resize()
        local caption=button:GetText() or ""
        local font=button.GetNormalFontObject and button:GetNormalFontObject() or ForeverQOLUIFontSmall
        if caption==lastCaption and font==lastFont then return end
        lastCaption,lastFont=caption,font
        measure:SetFontObject(font)
        measure:SetText(caption)
        local width=measure.GetStringWidth and measure:GetStringWidth() or #caption*7
        button:SetWidth(math.min(limit,math.max(38,math.ceil(width)+padding)))
    end
    hooksecurefunc(button,"SetText",resize)
    resize()
end
local background=ForeverQOLStyleSettingsPanel
local function divider(parent,x,y,width)
    local line=parent:CreateTexture(nil,"BORDER")
    line:SetColorTexture(.43,.59,.74,.44)
    line:SetHeight(1); line:SetPoint("TOPLEFT",x,y)
    if width then line:SetWidth(width) else line:SetPoint("TOPRIGHT",-x,y) end
end
-- Full-colour sidebar art, independent of the smaller header and action icons.
local navArt={
    General="INV_Misc_Gear_01", Buffing="Spell_Holy_WordFortitude", Bags="INV_Misc_Bag_10",
    ["Group Finder"]="INV_Misc_GroupNeedMore", ["Maps & Routes"]="INV_Misc_Map_01", Dungeons="INV_Misc_Bone_HumanSkull_01",
    ["FQ Upgrades"]="INV_Chest_Plate04", ["Gold & Farming"]="INV_Misc_Coin_01",
    ["Travel Timers"]="INV_Misc_PocketWatch_01", Professions="Trade_BlackSmithing",
    Tooltips="INV_Misc_Spyglass_03", Combat="INV_Sword_04",
    ["Character Export"]="INV_Misc_Note_01", About="INV_Misc_Book_09",
}
local function navIcon(button,name)
    local icon=ForeverQOLCreateSettingsIcon(button,name,22)
    if navArt[name] then
        icon:SetTexture("Interface\\Icons\\"..navArt[name])
        icon:SetTexCoord(.08,.92,.08,.92)
    end
    icon:SetPoint("LEFT",button,"LEFT",9,0)
    local label=button:GetFontString()
    label:ClearAllPoints(); label:SetPoint("LEFT",button,"LEFT",39,0)
    label:SetPoint("RIGHT",button,"RIGHT",-5,0); label:SetJustifyH("LEFT")
end
local function menuButton(parent,name,i)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(166,36)
    b:SetPoint("TOPLEFT",12,-91-(i-1)*39)
    local fill=b:CreateTexture(nil,"BACKGROUND")
    fill:SetAllPoints()
    ForeverQOLBlueBand(fill,true)
    local rail=b:CreateTexture(nil,"ARTWORK")
    rail:SetPoint("TOPLEFT"); rail:SetPoint("BOTTOMLEFT"); rail:SetWidth(3)
    rail:SetColorTexture(.64,.89,1,1)
    local hover=b:CreateTexture(nil,"HIGHLIGHT")
    hover:SetAllPoints(); hover:SetColorTexture(.54,.78,1,.14)
    local caption=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    caption:SetFontObject(ForeverQOLUIFontSmall)
    caption:SetWordWrap(false); caption:SetMaxLines(1)
    b:SetFontString(caption); b:SetText(name)
    navIcon(b,name)
    b.selectFeature=function(active)
        rail:SetShown(active); fill:SetShown(active)
        if active then caption:SetTextColor(1,1,1)
        else caption:SetTextColor(.78,.85,.94) end
    end
    b:SetScript("OnClick",function() selectPage(name) end)
    return b
end
local function card(parent,title,y,height,iconName)
    local c=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    c:SetPoint("TOPLEFT",0,y); c:SetPoint("TOPRIGHT",0,y); c:SetHeight(height)
    background(c)
    local header=c:CreateTexture(nil,"BACKGROUND",nil,1)
    ForeverQOLBlueBand(header)
    header:SetPoint("TOPLEFT",1,-1); header:SetPoint("TOPRIGHT",-1,-1); header:SetHeight(33)
    local icon=ForeverQOLCreateSettingsIcon(c,iconName or current,23)
    icon:SetPoint("TOPLEFT",14,-5)
    text(c,title,44,-9,690,"GameFontNormal"):SetTextColor(.91,.96,1)
    divider(c,16,-33)
    return c
end
local function action(parent,label,x,y,width,callback,page,iconName)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    settingsButton(b)
    b:SetSize(width,30); b:SetPoint("TOPLEFT",x,y); b:SetText(label)
    if not page.fixedButtons then fitCaption(b,width,iconName and 44 or 20) end
    if iconName then
        local icon=ForeverQOLCreateSettingsIcon(b,iconName,23); icon:SetPoint("LEFT",8,0)
        local caption=b:GetFontString(); caption:ClearAllPoints()
        caption:SetPoint("LEFT",b,"LEFT",36,0); caption:SetPoint("RIGHT",b,"RIGHT",-7,0)
    end
    b:SetScript("OnClick",function() if not combat() then callback(); refresh() end end)
    page.buttons[#page.buttons+1]=b; return b
end
local function chain(first,...)
    for _,b in ipairs({...}) do
        b:ClearAllPoints(); b:SetPoint("LEFT",first,"RIGHT",8,0); first=b
    end
end
-- Short pages have room to explain each setting beside its checkbox. Named after the
-- setting, so a new one cannot shift the explanations of the others.
local explained={Bags=true,["Maps & Routes"]=true,["Group Finder"]=true,Professions=true,["Travel Timers"]=true,Tooltips=true,Combat=true}
local explain={
    ["One combined bag, including reagents"]="Keep regular items and crafting reagents together in one inventory.",
    ["Drag bag titles to move them"]="Grab a bag by its title to reposition it.",
    ["Show only the backpack button"]="Hide the extra bag and keyring buttons while keeping their contents available.",
    ["Green upgrade arrows in bags and bank"]="Mark gear that scores higher than yours. Hold a ring, trinket or weapon to see its best slot.",
    ["Zone entrance arrows"]="Show where paths cross into neighbouring zones.",
    ["Boat docks and shipping routes"]="Show dock locations and the routes between them.",
    ["Blue player map marker"]="Use a high-resolution blue marker for your position on the map.",
    ["Use current spec role"]="Update your role when your talent specialization changes.",
    ["Compact group search"]="Light up the role you play to see only groups with room for it. Blizzard list shows the standard results.",
    ["Shift-click whisper"]="Shift-click a group to send the message below to its leader.",
    ["Spam filter"]="Hide suspected adverts and listings you mark as spam.",
    ["Instant recipe price totals (hold Shift)"]="Hold Shift on a recipe to see the estimated reagent cost.",
    ["Buy recipe reagents at vendors"]="Buy what your recipe still needs in one go, for the number you want to craft.",
    ["Crafting batch timer"]="See how long the current crafting batch has left.",
    ["Shift-hover trainer item comparisons"]="Hold Shift over a trainer recipe to compare the item with your gear.",
    ["Flight bar"]="Show your destination and estimated time remaining while flying.",
    ["Skip flight master dialogue"]="Open the flight map directly when talking to a flight master.",
    ["Sleeping bag stack countdown"]="Show the time until the next sleeping bag stack.",
    ["Carried / bank item counts"]="Show how many copies you carry and how many are in the bank.",
    ["Gear score comparisons in tooltips"]="Compare equipment using the specialization and weights below.",
    ["Show my other specs on item tooltips"]="Show whether an item is an upgrade for the specs you are not playing.",
    ["Friendly mouseover casting"]="Hover an ally and press a helpful spell on your standard action bars to cast it on them.",
    ["Renew / Rejuvenation timer"]="Count down your own Renew or Rejuvenation beside player, target and party health bars.",
    ["Action-bar cooldown numbers"]="Show the seconds left on your action buttons.",
    ["Cooldown decimals below 10 seconds"]="Show tenths of a second when a cooldown is almost over.",
    ["Click to dispel and show indicators"]="Mark party members you can cleanse, and dispel them with the click chosen below.",
    ["Highlight highest-value quest reward"]="Mark the reward with the highest vendor price.",
}
local function switch(parent,entry,x,y,page,description)
    local row=CreateFrame("Frame",nil,parent)
    row:SetSize(description and 742 or 365,description and 60 or 40)
    row:SetPoint("TOPLEFT",x,y)
    local label=text(row,entry.label,4,0,description and 678 or 286,description and "GameFontHighlight" or "GameFontHighlightSmall")
    local tight=page.tight
    label:SetHeight(description and 21 or tight and 26 or 30); label:SetWordWrap(true); label:SetMaxLines(2); label:SetTextColor(.92,.95,1)
    if description then
        local detail=text(row,description,4,-24,678,"GameFontHighlightSmall")
        detail:SetTextColor(.67,.78,.90); detail:SetWordWrap(true); detail:SetMaxLines(2)
    end
    divider(row,4,description and -53 or tight and -29 or -35,description and 728 or 350)
    local b=CreateFrame("Button",nil,row,"BackdropTemplate")
    b:SetPoint("TOPRIGHT",tight and -11 or -9,description and -7 or tight and 0 or -2)
    background(b)
    local knob=b:CreateTexture(nil,"ARTWORK")
    b:SetSize(tight and 26 or 30,tight and 26 or 30)
    b:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    b:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    knob:SetAllPoints(b)
    knob:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    local function update()
        local locked=combat()
        b:SetEnabled(not locked)
        knob:SetShown(entry.get())
        b:SetAlpha(locked and .45 or 1)
    end
    b:SetScript("OnClick",function() if not combat() then entry.set(not entry.get()); refresh() end end)
    b:SetScript("OnEnter",function()
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT"); GameTooltip:SetText(entry.label)
        GameTooltip:AddLine(entry.hint or explain[entry.label] or "Click to turn this feature on or off. Changes save automatically.",.8,.85,.95,true); GameTooltip:Show()
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    page.updates[#page.updates+1]=update; b.option=entry
    return b
end
local function selector(parent,x,y,width,get,choices,set,page,available,token)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    settingsButton(b)
    b:SetSize(width,28); b:SetPoint("TOPLEFT",x,y)
    -- A separate chevron leaves room for long assignment labels.
    local caption=b:GetFontString()
    caption:ClearAllPoints(); caption:SetPoint("LEFT",b,"LEFT",8,0); caption:SetPoint("RIGHT",b,"RIGHT",-25,0)
    local arrow=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    arrow:SetPoint("RIGHT",-9,0); arrow:SetText("v"); arrow:SetTextColor(.8,.85,.95)
    caption:SetJustifyH("LEFT")
    local function update()
        local value,label=get(); b:SetText(label or value or "Auto")
        b:SetEnabled(not combat() and (not available or available()))
    end
    b:SetScript("OnClick",function()
        if combat() or (available and not available()) then return end
        local expected=token and token()
        local function apply(value)
            if combat() or (token and token()~=expected) then refresh(); return end
            set(value); refresh()
        end
        local list=choices(); local selected=get()
        if ForeverQOLMenu then
            ForeverQOLMenu(b,function(_,root)
                for _,entry in ipairs(list) do
                    local value,label=entry[1],entry[2]
                    root:CreateRadio(label,function() return get()==value end,function() apply(value) end)
                end
            end)
        else
            for i,entry in ipairs(list) do if entry[1]==selected then apply(list[i%#list+1][1]); return end end
            if list[1] then apply(list[1][1]) end
        end
    end)
    page.updates[#page.updates+1]=update; return b
end
local mini,miniPage
local function assignments(parent,page,y,compact)
    local c=compact and parent or card(parent,"Class buff assignments",y,362)
    local _,class=ForeverQOLBuffChoices()
    local startX,stepX=compact and 126 or 138,compact and 50 or 58
    local startY,stepY=compact and 58 or 68,compact and 30 or 32
    local buffs=class=="PRIEST" and {
        {"fortitude","Fortitude","Spell_Holy_WordFortitude","Fort"},
        {"spirit","Divine Spirit","Spell_Holy_DivineSpirit","Spirit"},
        {"shadow","Shadow Protection","Spell_Shadow_AntiShadow","Shadow"},
    } or {
        {"might","Might","Spell_Holy_FistOfJustice"},
        {"wisdom","Wisdom","Spell_Holy_SealOfWisdom"},
        {"kings","Kings","Spell_Magic_MageArmor"},
    }
    if not compact then
        text(c,"Class",16,-46,100,"GameFontHighlightSmall")
        text(c,"Casts",366,-46,72,"GameFontHighlightSmall"):SetTextColor(.72,.81,.92)
        local separator=c:CreateTexture(nil,"BORDER")
        separator:SetPoint("TOPLEFT",446,-46); separator:SetPoint("BOTTOMLEFT",446,16)
        separator:SetWidth(1); separator:SetColorTexture(.43,.59,.74,.44)
        text(c,"Party default",464,-46,288,"GameFontHighlightSmall")
        selector(c,464,-69,288,function()
            local value=ForeverQOLGetBuffAssignmentSelection()
            return value,class and ForeverQOLBuffAssignmentLabel(value) or "Unavailable"
        end,ForeverQOLBuffChoices,function(value) ForeverQOLSetBuffAssignment(nil,value) end,page,function() return class~=nil end)
        local function note(value,top)
            local t=text(c,value,464,-top,288,"GameFontHighlightSmall")
            t:SetTextColor(.72,.81,.92); t:SetWordWrap(true)
        end
        note(class=="PRIEST" and "Lit: always cast, in any combination. None lit: the addon picks for you (Auto)."
            or "Lit: always cast. None lit: the addon picks for you (Auto).",105)
        if class=="PALADIN" then
            note("Ctrl+scroll up over a party or raid frame changes the blessing for that one person.",141)
            text(c,"Specs with their own blessing",464,-180,288,"GameFontHighlightSmall")
        else
            note("Light the red sign to skip a class completely.",141)
            note("Ctrl+scroll up over a party or raid frame changes the buff for that one person.",177)
        end
        action(c,"Reset this character",464,class=="PALADIN" and -329 or -317,288,ForeverQOLResetBuffAssignments,page)
    end
    local classes={{"WARRIOR","Warrior"},{"PALADIN","Paladin"},{"HUNTER","Hunter"},{"ROGUE","Rogue"},
        {"PRIEST","Priest"},{"SHAMAN","Shaman"},{"MAGE","Mage"},{"WARLOCK","Warlock"},{"DRUID","Druid"}}
    local size=compact and 24 or 26
    -- The icon is the button: lit when chosen, grey when not.
    local function choice(targetClass,label,mode,x,y,icon,other,parent)
        local b=CreateFrame("Button",nil,parent or c)
        b:SetSize(size+4,size+4); b:SetPoint("TOPLEFT",x,y)
        b.buffClass=targetClass; b.buffMode=mode
        local skip=mode=="off"
        local ring=b:CreateTexture(nil,"BACKGROUND")
        ring:SetAllPoints()
        if skip then ring:SetColorTexture(1,.42,.40,1) else ring:SetColorTexture(.45,.82,1,1) end
        local well=b:CreateTexture(nil,"BORDER")
        well:SetPoint("TOPLEFT",2,-2); well:SetPoint("BOTTOMRIGHT",-2,2)
        well:SetColorTexture(.03,.045,.07,1)
        local spell=b:CreateTexture(nil,"ARTWORK")
        spell:SetSize(skip and size-6 or size,skip and size-6 or size); spell:SetPoint("CENTER")
        local dash
        if skip then
            -- A white horizontal bar keeps the meaning visible without colour.
            if b.CreateMaskTexture and spell.AddMaskTexture then
                local circle=b:CreateMaskTexture()
                circle:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
                circle:SetAllPoints(spell)
                spell:SetColorTexture(.85,.15,.18,1)
                spell:AddMaskTexture(circle)
            else
                spell:SetTexture("Interface\\FriendsFrame\\StatusIcon-DnD")
            end
            dash=b:CreateTexture(nil,"OVERLAY")
            dash:SetPoint("CENTER",spell,"CENTER",0,0); dash:SetSize(12,4)
            dash:SetColorTexture(1,1,1,1)
        else
            spell:SetTexture("Interface\\Icons\\"..icon)
            spell:SetTexCoord(.07,.93,.07,.93)
        end
        local selected,hover=false,false
        local function paint()
            local alpha=selected and 1 or hover and .85 or .34
            ring:SetShown(selected)
            spell:SetAlpha(alpha)
            if dash then dash:SetAlpha(alpha) else spell:SetDesaturated(not selected and not hover) end
        end
        page.updates[#page.updates+1]=function()
            local value=(other and ForeverQOLGetOtherBuffSelection or ForeverQOLGetClassBuffSelection)(targetClass)
            selected=value==mode
            if not skip and ForeverQOLAssignedBuffFamilies then
                for _,family in ipairs(ForeverQOLAssignedBuffFamilies(value) or {}) do
                    if family==mode then selected=true end
                end
            end
            b:SetEnabled(class~=nil and not combat()); b:SetAlpha(combat() and .45 or 1)
            paint()
        end
        b:SetScript("OnClick",function()
            if combat() or not class then return end
            if other then ForeverQOLToggleOtherBuff(targetClass,mode)
            elseif not skip then ForeverQOLToggleClassBuff(targetClass,mode)
            else
                local value=ForeverQOLGetClassBuffSelection(targetClass)
                ForeverQOLSetClassBuffAssignment(targetClass,value=="off" and "auto" or "off")
            end
            refresh()
        end)
        b:SetScript("OnEnter",function()
            hover=b:IsEnabled(); paint()
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT"); GameTooltip:SetText(label)
            local hint=other and (targetClass=="PALADIN" and "Only for Paladins who heal: you by your talents, others by their group role."
                    or targetClass=="SHAMAN" and "Only for Shamans who do not heal, known by their group role or Lightning Shield. Healers use Water Shield."
                    or targetClass=="PRIEST" and "Only for Priests in Shadowform or with another group role than healer."
                    or "Only for Druids who do not heal, known by Moonkin Form, their group role or fighting in cat or bear form.").." Click again to give them the same as their class."
                or skip and "Never buff this class. Click again to return to Auto."
                or class=="PRIEST" and "Click to turn this buff on or off for the class. Any combination works."
                or "Click to cast this blessing on the class. Click again to return to Auto."
            GameTooltip:AddLine(hint,.8,.85,.95,true); GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() hover=false; paint(); GameTooltip:Hide() end)
        b:SetScript("OnHide",function() hover=false; paint() end)
    end
    local function heading(label,column)
        local t=text(c,label,startX+(column-1)*stepX-14,compact and -38 or -46,size+32,"GameFontHighlightSmall")
        t:SetJustifyH("CENTER"); t:SetWordWrap(false); t:SetTextColor(.72,.81,.92)
    end
    for j,buff in ipairs(buffs) do heading(buff[4] or buff[2],j) end
    heading("Skip",4)
    -- In the small window every line is a frame of its own, so it can leave some out.
    local lines={}
    local function line(key)
        if not compact then return end
        local f=CreateFrame("Frame",nil,c); f:SetSize(313,stepY); f.key=key
        f.stripe=f:CreateTexture(nil,"BACKGROUND",nil,2); f.stripe:SetPoint("TOPLEFT",10,1); f.stripe:SetSize(313,stepY)
        f.stripe:SetColorTexture(1,1,1,.06)
        lines[#lines+1]=f
        return f
    end
    for i=1,compact and 0 or #classes,2 do
        local stripe=c:CreateTexture(nil,"BACKGROUND",nil,2)
        stripe:SetPoint("TOPLEFT",10,-startY-(i-1)*stepY+1)
        stripe:SetSize(426,stepY)
        stripe:SetColorTexture(.23,.37,.53,.18)
    end
    local rows={}
    for i,entry in ipairs(classes) do rows[i]=line(entry[1]) end
    -- Specs that want another blessing than the rest of their class.
    if class=="PALADIN" then
        for i,entry in ipairs({{"PRIEST","Shadow Priest","Shadow"},{"DRUID","Feral, Balance","Druid DPS"},
            {"SHAMAN","Shaman DPS","Sham. DPS"},{"PALADIN","Holy Paladin","Holy Pal."}}) do
            local row=line(entry[1].."+")
            local left,rowY=compact and 0 or 448,compact and 0 or -167-i*32
            local name=text(row or c,compact and entry[3] or entry[2],left+45,rowY-8,compact and startX-46 or 96,"GameFontHighlightSmall")
            name:SetWordWrap(false)
            local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry[1]]
            if color then name:SetTextColor(color.r,color.g,color.b) end
            local coords=CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[entry[1]]
            if coords then
                local icon=(row or c):CreateTexture(nil,"ARTWORK"); icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                icon:SetTexCoord(unpack(coords)); icon:SetSize(22,22); icon:SetPoint("TOPLEFT",left+16,rowY-4)
            end
            for j,buff in ipairs(buffs) do choice(entry[1],entry[2]..": "..buff[2],buff[1],(compact and startX or 600)+(j-1)*(compact and stepX or 40),rowY,buff[3],true,row) end
            choice(entry[1],"Skip "..entry[2],"off",(compact and startX or 600)+3*(compact and stepX or 40),rowY,nil,true,row)
        end
    end
    local legend
    if compact then
        legend=text(c,"Lit = always cast.   None lit = Auto.",16,0,300,"GameFontHighlightSmall")
        legend:SetTextColor(.72,.81,.92)
    end
    for i,entry in ipairs(classes) do
        local targetClass,label=entry[1],entry[2]
        local row=rows[i]
        local rowY=compact and 0 or -startY-(i-1)*stepY
        local name=text(row or c,label,45,rowY-8,startX-50,"GameFontHighlightSmall")
        name:SetWordWrap(false)
        local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[targetClass]
        if color then name:SetTextColor(color.r,color.g,color.b) end
        local coords=CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[targetClass]
        if coords then
            local icon=(row or c):CreateTexture(nil,"ARTWORK"); icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            icon:SetTexCoord(unpack(coords)); icon:SetSize(22,22); icon:SetPoint("TOPLEFT",16,rowY-4)
        end

        for j,buff in ipairs(buffs) do
            choice(targetClass,buff[2],buff[1],startX+(j-1)*stepX,rowY,buff[3],nil,row)
        end
        choice(targetClass,"Skip "..label,"off",startX+3*stepX,rowY,nil,nil,row)
        if not compact and class then
            local status=text(c,"",366,rowY-8,76,"GameFontHighlightSmall")
            status:SetTextColor(.65,.76,.88)
            page.updates[#page.updates+1]=function()
                local mode=ForeverQOLGetClassBuffSelection(targetClass)
                local default=ForeverQOLGetBuffAssignmentSelection()
                status:SetText(mode=="off" and "Skip"
                    or mode=="inherit" and (default=="auto" and "Auto" or "Default")
                    or mode=="auto" and "Auto" or class=="PALADIN" and ForeverQOLBuffAssignmentLabel(mode) or "Custom")
            end
        end
    end
    -- Puts the wanted lines below each other. Returns the height that takes.
    return function(wanted)
        local n=0
        for _,f in ipairs(lines) do
            local on=not wanted or wanted[f.key]==true
            f:SetShown(on)
            if on then
                f:ClearAllPoints(); f:SetPoint("TOPLEFT",0,-startY-n*stepY)
                n=n+1; f.stripe:SetShown(n%2==1)
            end
        end
        legend:ClearAllPoints(); legend:SetPoint("TOPLEFT",16,-startY-n*stepY-6)
        return startY+n*stepY+22
    end
end
local FILTER=25 -- height of the line with the check box
-- The same assignments, sorted by blessing: one line per blessing with the classes
-- that get it. Paladins only, a Priest can give one class several buffs.
local function byBlessing(parent,page,resize,wanted)
    local lines={{"might","Might","Spell_Holy_FistOfJustice"},{"wisdom","Wisdom","Spell_Holy_SealOfWisdom"},
        {"kings","Kings","Spell_Magic_MageArmor"},{"off","Skip"},{"auto","Auto","INV_Misc_QuestionMark"}}
    local tiles={{"WARRIOR","Warrior"},{"PALADIN","Paladin"},{"HUNTER","Hunter"},{"ROGUE","Rogue"},{"PRIEST","Priest"},
        {"SHAMAN","Shaman"},{"MAGE","Mage"},{"WARLOCK","Warlock"},{"DRUID","Druid"},
        {"PALADIN","Holy Paladin","Spell_Holy_HolyBolt"},{"PRIEST","Shadow Priest","Spell_Shadow_Shadowform"},
        {"SHAMAN","Shaman DPS","Spell_Nature_LightningShield"},{"DRUID","Druid DPS: Feral, Balance","Ability_Druid_CatForm"}}
    local SIZE,GAP,PER=26,4,5
    local order={"might","wisdom","kings","off","auto"}
    -- The blessing someone ends up with, and whether that was chosen for them.
    local function value(tile)
        local mode="inherit"
        if tile.spec then mode=ForeverQOLGetOtherBuffSelection(tile.class) end
        local own=mode~="inherit"
        if not own then mode=ForeverQOLGetClassBuffSelection(tile.class) end
        if mode=="inherit" then mode=ForeverQOLGetBuffAssignmentSelection() end
        return mode,own
    end
    local function give(tile,new)
        if combat() then return end
        if tile.spec then
            if ForeverQOLGetOtherBuffSelection(tile.class)~=new then ForeverQOLToggleOtherBuff(tile.class,new) end
        else ForeverQOLSetClassBuffAssignment(tile.class,new) end
        refresh()
    end
    local function move(tile,step)
        -- A spec without a blessing of its own follows its class, so it needs no Auto.
        local count=tile.spec and 4 or 5
        local mode,at=value(tile),0
        for i=1,count do if order[i]==mode then at=i end end
        if at==0 and step<0 then at=1 end
        give(tile,order[(at-1+step)%count+1])
    end
    -- Dragging: a copy follows the mouse, and the line under it lights up. Skip and
    -- Auto show up meanwhile, so they can be dropped on as well.
    local held,ghost,justDragged
    local function under()
        local x,y=GetCursorPosition()
        local s=parent:GetEffectiveScale()
        local left,top=parent:GetLeft(),parent:GetTop()
        if not (x and left and top) then return end
        x,y=x/s-left,y/s-top
        if x<0 or x>parent:GetWidth() then return end
        for _,line in ipairs(lines) do
            if line.on and y<=line.top and y>line.top-line.high then return line end
        end
    end
    local function drop(keep)
        if not held then return end
        local tile,line=held,not keep and under() or nil
        held=nil; ghost:Hide()
        for _,l in ipairs(lines) do l.glow:Hide() end
        -- The game may count letting go as a click too.
        justDragged=true
        C_Timer.After(0,function() justDragged=nil end)
        if line and not combat() and line[1]~=value(tile) then give(tile,line[1]) else refresh() end
    end
    local function dress(b,tile)
        local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[tile.class] or {r=.6,g=.7,b=.8}
        b.ring:SetColorTexture(color.r,color.g,color.b,1)
        local coords=CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[tile.class]
        if tile.spec then b.icon:SetTexture("Interface\\Icons\\"..tile[3]); b.icon:SetTexCoord(.07,.93,.07,.93)
        elseif coords then b.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"); b.icon:SetTexCoord(unpack(coords)) end
        return color
    end
    local function skin(b)
        b.ring=b:CreateTexture(nil,"BACKGROUND"); b.ring:SetAllPoints()
        b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetPoint("TOPLEFT",2,-2); b.icon:SetPoint("BOTTOMRIGHT",-2,2)
    end
    local function follow()
        if combat() then drop(true); return end
        local x,y=GetCursorPosition()
        ghost:SetScale(parent:GetEffectiveScale()/UIParent:GetEffectiveScale())
        local s=ghost:GetEffectiveScale()
        ghost:ClearAllPoints(); ghost:SetPoint("CENTER",UIParent,"BOTTOMLEFT",x/s,y/s)
        local line=under()
        for _,l in ipairs(lines) do l.glow:SetShown(l==line) end
    end
    local function lift(tile)
        if combat() then return end
        if not ghost then
            ghost=CreateFrame("Frame",nil,UIParent); ghost:SetSize(30,30)
            ghost:SetFrameStrata("TOOLTIP"); ghost:EnableMouse(false); skin(ghost)
            ghost:SetScript("OnUpdate",follow)
        end
        dress(ghost,tile)
        held=tile
        GameTooltip:Hide()
        refresh(); follow(); ghost:Show()
    end
    parent:SetScript("OnHide",function() drop(true) end)
    for _,line in ipairs(lines) do
        line.back=parent:CreateTexture(nil,"BACKGROUND",nil,2); line.back:SetColorTexture(1,1,1,.06)
        line.glow=parent:CreateTexture(nil,"BACKGROUND",nil,3); line.glow:SetColorTexture(1,.82,.25,.28); line.glow:Hide()
        line.icon=parent:CreateTexture(nil,"ARTWORK"); line.icon:SetSize(20,20)
        if line[3] then line.icon:SetTexture("Interface\\Icons\\"..line[3]); line.icon:SetTexCoord(.07,.93,.07,.93)
        else line.icon:SetTexture("Interface\\FriendsFrame\\StatusIcon-DnD") end
        line.name=text(parent,line[2],35,0,60,"GameFontHighlightSmall"); line.name:SetWordWrap(false); line.name:SetShadowOffset(1,-1); line.name:SetShadowColor(0,0,0,1)
    end
    for i,tile in ipairs(tiles) do
        tile.class,tile.spec=tile[1],tile[3]~=nil
        local b=CreateFrame("Button",nil,parent); tile.button=b
        b:SetSize(SIZE,SIZE); b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        skin(b)
        local color=dress(b,tile)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart",function() lift(tile) end)
        b:SetScript("OnDragStop",function() drop() end)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
        local function tooltip()
            local mode,own=value(tile)
            local label=mode=="off" and "No blessing" or mode=="auto" and "Auto: the addon picks" or ForeverQOLBuffAssignmentLabel(mode)
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT"); GameTooltip:SetText(tile[2],color.r,color.g,color.b)
            GameTooltip:AddLine(label..(tile.spec and not own and " (same as the class)" or ""),1,1,1)
            GameTooltip:AddLine("Drag it to a blessing. Or click for the next one, right-click for the one before.",.7,.78,.88,true); GameTooltip:Show()
        end
        b:SetScript("OnClick",function(_,mouse)
            if held or justDragged then return end
            move(tile,mouse=="RightButton" and -1 or 1)
            if b:IsMouseOver() then tooltip() else GameTooltip:Hide() end
        end)
        b:SetScript("OnEnter",function() if not held then tooltip() end end); b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        b:SetScript("OnHide",function() GameTooltip:Hide() end)
    end
    page.updates[#page.updates+1]=function()
        if not parent:IsShown() then return end
        local members,only={},wanted()
        for _,tile in ipairs(tiles) do
            local on=not only or only[tile.class..(tile.spec and "+" or "")]==true
            tile.button:SetShown(on)
            if on then
                local mode=value(tile)
                members[mode]=members[mode] or {}
                table.insert(members[mode],tile)
            end
            tile.button:SetEnabled(not combat()); tile.button:SetAlpha(combat() and .45 or tile==held and .3 or 1)
        end
        -- No wider than five icons need.
        local names=ForeverQOLDB.assignmentNames~=false
        local left=names and 94 or 36
        local width=left+PER*(SIZE+GAP)-GAP+9
        local y,shown=-27,0
        for i,line in ipairs(lines) do
            local list=members[line[1]] or {}
            -- Skip and Auto only when somebody is in them.
            local on=i<=3 or #list>0 or held~=nil and (i==4 or not held.spec)
            line.on=on
            line.icon:SetShown(on); line.name:SetShown(on and names)
            if on then
                shown=shown+1
                local rows=math.max(1,math.ceil(#list/PER))
                -- More than fit on one line are spread evenly: 7 become 4 and 3.
                local per=math.max(1,math.ceil(#list/rows))
                local high=rows*(SIZE+GAP)+GAP
                line.top,line.high=y,high
                line.glow:ClearAllPoints(); line.glow:SetPoint("TOPLEFT",5,y); line.glow:SetSize(width-10,high)
                line.back:ClearAllPoints(); line.back:SetPoint("TOPLEFT",5,y); line.back:SetSize(width-10,high)
                line.icon:ClearAllPoints(); line.icon:SetPoint("TOPLEFT",9,y-(high-20)/2)
                line.name:ClearAllPoints(); line.name:SetPoint("TOPLEFT",35,y-(high-12)/2)
                for n,tile in ipairs(list) do
                    tile.button:ClearAllPoints()
                    tile.button:SetPoint("TOPLEFT",left+(n-1)%per*(SIZE+GAP),y-GAP-math.floor((n-1)/per)*(SIZE+GAP))
                end
                y=y-high
            end
            line.back:SetShown(on and shown%2==1)
        end
        -- Below it the check box, next to the corner that sizes the window.
        resize(width,-y+FILTER)
    end
end
function ForeverQOLOpenMiniAssignments()
    if not mini then
        mini=CreateFrame("Frame","ForeverQOLMiniAssignments",UIParent,"BackdropTemplate")
        mini:SetSize(333,ForeverQOLBuffClass()=="PALADIN" and 478 or 358)
        mini:SetFrameStrata("DIALOG")
        miniPage={updates={},buttons={}}
        local paladin=ForeverQOLBuffClass()=="PALADIN"
        local grid,sorted,window
        local wide=mini:GetWidth()
        -- The classes to show, or nothing for all of them.
        local before,waiting
        local function wanted()
            if not ForeverQOLDB.assignmentParty then before=nil; return end
            local now,unknown=ForeverQOLGroupClasses()
            if unknown then
                -- Someone is still loading: keep what was there, and look again.
                for class in pairs(before or {}) do now[class]=true end
                if not waiting then
                    waiting=true
                    C_Timer.After(2,function() waiting=nil; if mini:IsShown() then refresh() end end)
                end
            end
            before=now
            return now
        end
        local function sort() return paladin and ForeverQOLDB.assignmentStyle=="blessing" end
        local function apply()
            grid:SetShown(not sort())
            if sorted then sorted:SetShown(sort()) end
            refresh()
        end
        window=ForeverQOLFloat(mini,"assignment","Buff assignments",{hint=paladin and "Style, background and size" or nil,
            -- The same background as the boss screen, until it gets one of its own.
            shade=function() return ns.DungeonPanel and ns.DungeonPanel.shade and ns.DungeonPanel.shade() end,
            changed=function() refresh() end,
            menu=paladin and function(root)
                root:CreateTitle("Style")
                root:CreateRadio("Table",function() return not sort() end,function() ForeverQOLDB.assignmentStyle=nil; apply() end)
                root:CreateRadio("By blessing",sort,function() ForeverQOLDB.assignmentStyle="blessing"; apply() end)
                if sort() then
                    root:CreateCheckbox("Names of the blessings",function() return ForeverQOLDB.assignmentNames~=false end,function()
                        if ForeverQOLDB.assignmentNames==false then ForeverQOLDB.assignmentNames=nil else ForeverQOLDB.assignmentNames=false end
                        apply()
                    end)
                end
            end or nil})
        -- The title is lower than on the settings page, so the table moves up a bit.
        grid=CreateFrame("Frame",nil,mini); grid:SetPoint("TOPLEFT",0,8); grid:SetPoint("BOTTOMRIGHT")
        local arrange=assignments(grid,miniPage,0,true)
        miniPage.updates[#miniPage.updates+1]=function()
            -- It hangs 8 higher than the window.
            if grid:IsShown() then window.fit(wide,arrange(wanted())-8+FILTER) end
        end
        local only=CreateFrame("CheckButton",nil,mini,"UICheckButtonTemplate")
        only:SetSize(20,20); only:SetPoint("BOTTOMLEFT",6,3)
        local label=mini:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        label:SetPoint("LEFT",only,"RIGHT",1,0); label:SetShadowOffset(1,-1); label:SetShadowColor(0,0,0,1)
        only:SetHitRectInsets(0,-84,0,0)
        only:SetScript("OnClick",function(self) ForeverQOLDB.assignmentParty=self:GetChecked() and true or nil; refresh() end)
        only:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText(label:GetText(),1,.82,.25)
            GameTooltip:AddLine("Shows only the classes that are with you now. On your own that is just you. The others keep their buffs, you only do not see them.",1,1,1,true)
            GameTooltip:Show()
        end)
        only:SetScript("OnLeave",function() GameTooltip:Hide() end)
        miniPage.updates[#miniPage.updates+1]=function()
            only:SetChecked(ForeverQOLDB.assignmentParty==true)
            label:SetText(IsInRaid and IsInRaid() and "Only my raid" or "Only my party")
        end
        if paladin then
            sorted=CreateFrame("Frame",nil,mini); sorted:SetAllPoints()
            byBlessing(sorted,miniPage,window.fit,wanted)
        end
        apply()
        mini:RegisterEvent("PLAYER_REGEN_ENABLED")
        mini:RegisterEvent("PLAYER_REGEN_DISABLED")
        mini:RegisterEvent("GROUP_ROSTER_UPDATE")
        mini:RegisterEvent("PLAYER_ROLES_ASSIGNED")
        mini:SetScript("OnEvent",function() if mini:IsShown() then refresh() end end)
    end
    mini:Show()
    mini:Raise()
    refresh()
end
-- Arrow and boss screen, each with an example that opens outside a dungeon too.
local function dungeonPage(p,features,y)
    local arrow,panel=ns.RouteArrow,ns.DungeonPanel
    if ForeverQOLOpenSetup then
        action(features,"Boss screens of other addons",395,-90,330,function() window:Hide(); ForeverQOLOpenSetup("dungeon") end,p)
    end
    -- A choice whose button names the setting as well as its value.
    local function pick(c,x,row,width,label,list,get,set)
        selector(c,x,row,width,function()
            local v=get()
            for _,entry in ipairs(list) do if entry[1]==v then return v,label..": "..entry[2] end end
            return v,label..": "..tostring(v)..(type(v)=="number" and "%" or "")
        end,function() return list end,set,p)
    end
    local function slide(c,x,row,width,label,room,low,high,get,set)
        local s=ForeverQOLSlider(c,width,"ForeverQOLUIFontSmall")
        s:SetPoint("TOPLEFT",x,row); s:SetNameWidth(room)
        s:Bind(label,low,high,get,function(v) if not combat() then set(v) end end)
        p.updates[#p.updates+1]=function() s:Refresh() end
    end
    local function whole(v) return math.floor(v*100+.5) end
    -- One button for both, so nobody has to find out which example is which.
    local failed
    local function open() return arrow.sample or panel and panel.sample end
    local function flip()
        local on=not open()
        failed=nil
        for _,part in ipairs({arrow,panel}) do
            local fine,why=pcall(part.preview,on)
            if not fine then
                failed=tostring(why)
                if geterrorhandler then geterrorhandler()(why) end
            end
        end
    end
    local function caption() return open() and "Hide the examples" or "Show both on my screen" end
    local show=action(p.frame,caption(),16,y+4,240,flip,p)
    local hint=text(p.frame,"",250,y+4,520,"GameFontHighlightSmall")
    hint:ClearAllPoints(); hint:SetPoint("LEFT",show,"RIGHT",14,0)
    hint:SetTextColor(.68,.79,.91); hint:SetWordWrap(true)
    p.updates[#p.updates+1]=function()
        show:SetText(caption())
        if failed then hint:SetText("The example could not open: "..failed)
        elseif open() then hint:SetText("Both have a blue outline. Drag them to their place, or change them below. They close with this window.")
        else hint:SetText("Opens the arrow and the boss screen as an example, also outside a dungeon, so you can choose their place and look.") end
    end
    y=y-38
    local c=card(p.frame,"Dungeon arrow",y,162)
    slide(c,20,-45,222,"Size",38,50,200,function() return whole(arrow.scale()) end,function(v) arrow.scale(v/100) end)
    slide(c,266,-45,242,"Opacity",58,20,100,function() return whole(arrow.alpha()) end,function(v) arrow.alpha(v/100) end)
    pick(c,528,-44,226,"Colour",{{"auto","green and gold"},{"gold","gold"},{"green","green"},{"blue","blue"},{"white","white"},{"red","red"},{"purple","purple"}},
        function() return arrow.color() end,function(v) arrow.color(v) end)
    pick(c,168,-84,208,"Text",{{"all","everything"},{"short","no boss name"},{"distance","distance only"},{"none","none"}},
        function() return arrow.words() end,function(v) arrow.words(v) end)
    action(c,"Reset arrow",16,-84,150,function() arrow.reset() end,p)
    switch(c,option("Lock the arrow in place",function() return arrow.locked() end,function(v) arrow.locked(v) end,
        "The arrow can no longer be dragged. Size, colour and opacity also apply to the waypoint arrow, which has a place of its own."),389,-83,p)
    switch(c,option("Draw the route on the minimap",function() return arrow.compass()~=false end,function(v) arrow.compass(v) end,
        "A line from you along the route, so you see the next corner coming. Not while the minimap turns with you."),14,-123,p)
    switch(c,option("Free the map marker in dungeons",function() return ForeverQOLDB.freeMarker~=false end,function(v) if v then ForeverQOLDB.freeMarker=nil else ForeverQOLDB.freeMarker=false end end,
        "The arrow needs the marker that a tracked quest or a waypoint uses. With this on, they let go of it in dungeons and get it back when you leave. Quests stay in your log and in your list."),389,-123,p)
    if not panel then return end
    c=card(p.frame,"Dungeon boss screen",y-172,204)
    slide(c,20,-45,222,"Size",38,60,160,function() return whole(panel.size()) end,function(v) panel.resize(v/100) end)
    slide(c,266,-45,242,"Background",82,0,100,function() return whole(panel.shade()) end,function(v) panel.opacity(v/100) end)
    pick(c,528,-44,226,"Style",{{"grid","portraits"},{"list","list with names"}},function() return panel.listed() and "list" or "grid" end,function(v) panel.set("style",v=="list" and v or nil) end)
    -- One button for the size of both styles.
    selector(c,528,-164,226,function()
        if panel.listed() then local v=panel.lines();return v,"Bosses in the list: "..(v>=40 and "all" or v) end
        return panel.columns(),"Portraits in a row: "..panel.columns()
    end,function()
        return panel.listed() and {{4,"4"},{5,"5"},{6,"6"},{8,"8"},{10,"10"},{40,"all"}} or {{5,"5"},{6,"6"},{7,"7"},{8,"8"},{10,"10"}}
    end,function(v) panel.set(panel.listed() and "lines" or "columns",v~=5 and v or nil) end,p)
    local function on(key) return function() return ForeverQOLDB[key]~=false end end
    local function shown(key) return function(v) if v then panel.set(key,nil) else panel.set(key,false) end end end
    for i,entry in ipairs({
        option("Time, bosses and gold",on("bossPanelInfo"),shown("info"),"The row of numbers below the dungeon name."),
        option("Route numbers on the portraits",on("bossPanelNumbers"),shown("numbers"),"The order in which the arrow leads you past the bosses."),
        option("Mark a clicked boss with a skull",on("bossSkull"),function(v) panel.set("skull",v) end,"Only outside combat, and only when the boss is in range."),
        option("Lock the boss screen in place",function() return ForeverQOLDB.bossPanelLocked==true end,function(v) panel.set("locked",v or nil) end,"The boss screen can no longer be dragged or sized."),
    }) do switch(c,entry,14+((i-1)%2)*375,-83-math.floor((i-1)/2)*40,p) end
    local reset=action(c,"Reset boss screen",16,-164,190,function() panel.reset() end,p)
    -- The real one, after it was closed by its cross.
    local again=action(c,"Close boss screen",220,-164,190,function() panel.toggle() end,p)
    -- Not in the list that switches every button on after a fight: this one needs a dungeon.
    p.buttons[#p.buttons]=nil
    local note=text(c,"",424,-168,330,"GameFontHighlightSmall"); note:SetTextColor(.68,.79,.91)
    chain(reset,again); note:ClearAllPoints(); note:SetPoint("TOPRIGHT",c,"TOPRIGHT",-18,-14); note:SetJustifyH("RIGHT")
    p.updates[#p.updates+1]=function()
        local inside=panel.here()
        again:SetText(inside and panel.isShown() and "Close boss screen" or "Open boss screen")
        again:SetEnabled(inside and not combat())
        note:SetText(inside and (not ForeverQOLLootDice or ForeverQOLLootDice()) and "Also: Shift + right-click the loot rolls dice." or inside and "Also: /fqroute bosses" or "Works in a dungeon with a boss screen.")
    end
end
local function buildPage(name)
    local p={updates={},buttons={},fixedButtons=name=="Character Export" or name=="FQ Upgrades"}
    p.frame=CreateFrame("Frame",nil,window)
    p.frame:SetPoint("TOPLEFT",210,-84); p.frame:SetPoint("BOTTOMRIGHT",-20,54)
    if name=="FQ Upgrades" then
        ForeverQOLBuildUpgradePage(p,card,text,action,selector,switch,window)
        return p
    end
    if name=="Gold & Farming" then
        ForeverQOLBuildFarmingPage(p,card,text,action,selector,switch,settingsButton)
        return p
    end
    local entries=options[name]
    if name=="Buffing" or name=="General" then
        entries={}
        for _,entry in ipairs(options[name]) do
            if not entry.class or entry.class==ForeverQOLBuffClass() then entries[#entries+1]=entry end
        end
    end
    local rows=math.ceil(#entries/2)
    local info=explained[name]
    -- The assignments below leave room for three normal rows.
    local step=name=="General" and 32 or name=="Buffing" and rows>3 and 35 or 42
    local height=info and 46+#entries*60 or rows*step+(step==42 and 48 or 50)
    if name=="Bags" then height=height+40 end
    local features
    if #entries>0 then
        local c=card(p.frame,"Features",0,height,name); features=c
        -- Many switches on this page, so its rows are lower.
        p.tight=name=="General"
        for i,entry in ipairs(entries) do
            if info then
                switch(c,entry,16,-43-(i-1)*60,p,explain[entry.label] or entry.hint or "")
            else
                switch(c,entry,16+((i-1)%2)*375,(step==42 and -46 or -43)-math.floor((i-1)/2)*step,p)
            end
        end
        p.tight=nil
    end
    local y=-height-(name=="Buffing" and (step==42 and 10 or 8) or 16)
    if name=="Buffing" then assignments(p.frame,p,y)
    elseif name=="Tooltips" and ForeverQOLScoring then
        local g=ForeverQOLScoring
        local c=card(p.frame,"Item scoring",y,180)
        selector(c,16,-43,350,function()
            local title,mode=g.title()
            return g.selection(),(mode or "Automatic").." / "..(title or "Loading")
        end,g.choices,g.select,p)
        local stat="healing"
        local label="Healing"
        local box=CreateFrame("EditBox",nil,c,"InputBoxTemplate")
        box:SetSize(68,24); box:SetPoint("TOPLEFT",260,-85); box:SetAutoFocus(false)
        local function updateWeight() box:SetText(tostring(g.weight(stat))) end
        selector(c,16,-83,225,function() return stat,"Weight: "..label end,g.statChoices,function(key)
            stat=key
            for _,entry in ipairs(g.statChoices()) do if entry[1]==key then label=entry[2]; break end end
            updateWeight()
        end,p)
        local function save()
            if not combat() then g.setWeight(stat,tonumber(box:GetText())) end
            box:ClearFocus(); updateWeight()
        end
        box:SetScript("OnEnterPressed",save)
        box:SetScript("OnEscapePressed",function(self) self:ClearFocus(); updateWeight() end)
        ForeverQOLStyleInput(box)
        action(c,"Save weight",344,-82,145,save,p)
        chain(action(c,"Reset profile weights",16,-131,225,function() g.reset(); updateWeight() end,p),
            action(c,"All stat weights",250,-131,170,function() ForeverQOLOpenUpgradeWeights() end,p),
            action(c,"Auction upgrades",430,-131,170,function() ForeverQOLOpenUpgrades() end,p))
        p.updates[#p.updates+1]=function()
            if not box:HasFocus() then updateWeight() end
        end
    elseif name=="Travel Timers" then
        local c=card(p.frame,"Timer appearance",y,220)
        local fonts={}
        for v=11,18 do fonts[#fonts+1]={v,"Text size: "..v.." px"} end
        selector(c,16,-44,200,function()
            local v=math.max(11,math.min(18,math.floor(tonumber(ForeverQOLDB.flightFontSize) or 14)))
            return v,"Text size: "..v.." px"
        end,function() return fonts end,function(v) ForeverQOLDB.flightFontSize=v; ForeverQOLApplyFlightSettings(); if ForeverQOLRestyleSleepingBag then ForeverQOLRestyleSleepingBag() end end,p)
        local preview=CreateFrame("Frame",nil,c,"BackdropTemplate")
        preview:SetPoint("TOPLEFT",16,-88); background(preview)
        local destination=preview:CreateFontString(nil,"OVERLAY","GameFontHighlight")
        local countdown=preview:CreateFontString(nil,"OVERLAY","GameFontHighlight")
        local progress=CreateFrame("StatusBar",nil,preview)
        progress:SetMinMaxValues(0,1); progress:SetValue(.4)
        destination:SetText("Thelsamar"); countdown:SetText("~3:46")
        p.updates[#p.updates+1]=function()
            ForeverQOLStyleFlightBar(preview,destination,countdown,progress)
        end
        local function open() return ForeverQOLFlightExample() or ForeverQOLSleepingBagExample() end
        local function caption() return open() and "Hide the examples" or "Show both on my screen" end
        local b=action(c,caption(),16,-149,240,function()
            local on=not open()
            ForeverQOLFlightExample(on); ForeverQOLSleepingBagExample(on)
        end,p)
        p.updates[#p.updates+1]=function() b:SetText(caption()) end
        chain(b,action(c,"Reset flight position",260,-149,190,ForeverQOLResetFlightPosition,p),
            action(c,"Reset sleeping bag position",460,-149,240,ForeverQOLResetSleepingBagPosition,p))
        local tip=text(c,"The examples of the flight and sleeping bag timers have a blue outline. Drag them to their place.",16,-190,738,"GameFontHighlightSmall")
        tip:SetTextColor(.68,.79,.91)
    elseif name=="Bags" then
        action(features,"Reset bag positions",20,-height+42,232,function() ForeverQOLBagCommand("reset") end,p,"Reset")
    elseif name=="Group Finder" then
        action(p.frame,"Restore hidden listers",16,y,210,ForeverQOLResetHiddenLFGLeaders,p)
        local c=card(p.frame,"Quick whisper",y-48,152)
        text(c,"Shift-left-click a group to send this message to its leader.",16,-43,730,"GameFontHighlightSmall")
        local box=CreateFrame("EditBox",nil,c,"InputBoxTemplate")
        box:SetSize(605,26); box:SetPoint("TOPLEFT",23,-68)
        local hint=text(c,"",16,-111,735,"GameFontHighlightSmall")
        local save=ns.bindQuickWhisper(box,function(note)
            hint:SetText(note or "Repeat quick whispers are blocked for five minutes. Use the Whisper button for follow-ups.")
        end)
        ForeverQOLStyleInput(box)
        action(c,"Save",654,-66,88,save,p)
    elseif name=="Maps & Routes" then
        chain(action(p.frame,"Open route editor",16,y,190,function() window:Hide(); ForeverQOLNavigationCommand("route","") end,p),
            action(p.frame,"Arrow size and look",220,y,220,function() selectPage("Dungeons") end,p),
            action(p.frame,"Show a rare alert",440,y,190,function() if ns.RareAlert then ns.RareAlert.example() end end,p))
    elseif name=="Dungeons" then
        dungeonPage(p,features,y)
    elseif name=="Combat" then
        action(p.frame,"Cooldown bar options",16,y,200,function() window:Hide(); ForeverQOLCooldownSettings() end,p)
        local c=card(p.frame,"Dispel click binding (Priest / Paladin / Druid)",y-48,95)
        selector(c,16,-44,340,function()
            local value=ForeverQOLDB.clickPurify and ForeverQOLDB.clickPurify.mode or "shift"
            local labels={shift="Shift + left-click",middle="Middle-click",left="Left-click (always casts)"}
            return value,labels[value]
        end,function() return {{"shift","Shift + left-click"},{"middle","Middle-click"},{"left","Left-click (always casts)"}} end,
        function(v) ForeverQOLPurifyCommand(v) end,p)
    elseif name=="General" then
        local reset=action(p.frame,"Reset minimap position",16,y,210,ForeverQOLResetMinimap,p)
        local conflicts=action(p.frame,"Check addon conflicts",185,y,210,function() ForeverQOLCheckAddonConflicts() end,p)
        local actionWidth=210
        if ForeverQOLOpenSetup then
            local setup=action(p.frame,"Open welcome setup",400,y,210,function() window:Hide(); ForeverQOLOpenSetup() end,p)
            setup:SetWidth(actionWidth); setup:ClearAllPoints(); setup:SetPoint("LEFT",conflicts,"RIGHT",8,0)
        end
        reset:SetWidth(actionWidth); conflicts:SetWidth(actionWidth)
        reset:ClearAllPoints(); conflicts:ClearAllPoints()
        reset:SetPoint("TOPLEFT",p.frame,"TOPLEFT",16,y)
        conflicts:SetPoint("LEFT",reset,"RIGHT",8,0)
        if ForeverQOLBarAppearance then
            local c=card(p.frame,"FQ bar appearance",y-40,222)
            local fields={{"preset","Preset",{"Slim","Compact","Balanced","Large"}},{"height","Max bar height",14,32},
                {"icon","Icon size",10,24},{"font","Text size",8,14},{"xp","XP height",2,10},
                {"rep","Reputation height",2,10},{"spacing","Module spacing",0,16}}
            for i,field in ipairs(fields) do
                local key,label=field[1],field[2]
                local choices={}
                if field[4] then
                    for n=field[3],field[4] do choices[#choices+1]={n,n.." px"} end
                else for _,v in ipairs(field[3]) do choices[#choices+1]={v,v} end end
                selector(c,16+((i-1)%3)*249,-40-math.floor((i-1)/3)*32,240,function()
                    local value=ForeverQOLBarAppearance(key)
                    return value,label..": "..value..(field[4] and " px" or "")
                end,function() return choices end,function(v) ForeverQOLSetBarAppearance(key,v) end,p)
            end
            for i,field in ipairs({{"percentage","Show XP percentage"},{"separators","Show module separators"}}) do
                local key=field[1]
                switch(c,{label=field[2],get=function() return ForeverQOLBarAppearance(key) end,
                    set=function(v) ForeverQOLSetBarAppearance(key,v) end},14+(i-1)*375,-141,p)
            end
            local _,class=UnitClass("player")
            if class=="HUNTER" then
                switch(c,option("Hunter pet XP",flag("statusBarPetXP"),function(v)
                    ForeverQOLDB.statusBarPetXP=v
                    ForeverQOLRefreshStatusBar()
                end,"Show a green XP bar when your active Hunter pet has experience data."),389,-181,p)
            end
            action(c,"Reset appearance",14,-183,210,function() ForeverQOLSetBarAppearance("preset","Balanced") end,p)
        end
    elseif name=="Character Export" then
        ForeverQOLBuildExportPage(p,card,text,action,selector)
    elseif name=="About" then
        local version=C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("ForeverQOL","Version")
        local c=card(p.frame,"Forever QOL",0,100)
        text(c,"An everyday companion for WoW Forever, by Alucarddp."..(version and "  Version "..version.."." or ""),16,-45,730)
        text(c,"Ideas and bugs: github.com/Alucarddp/ForeverQOL/issues",16,-70,730,"GameFontHighlightSmall"):SetTextColor(.68,.79,.91)
        c=card(p.frame,"Open",-112,90)
        local row={}
        for _,entry in ipairs({{"FQ Upgrades",ForeverQOLOpenUpgrades},{"Dungeon upgrades",ForeverQOLOpenDungeonUpgrades},
            {"Loot rolls",ForeverQOLOpenLootRolls},{"Welcome setup",ForeverQOLOpenSetup}}) do
            local fn=entry[2]
            if fn then row[#row+1]=action(c,entry[1],16+#row*180,-46,190,function() window:Hide(); fn() end,p) end
        end
        if row[1] then chain(unpack(row)) end
        c=card(p.frame,"Commands",-214,170)
        for i,entry in ipairs({{"/fqol","settings"},{"/fqsetup","welcome setup"},{"/fqupgrades","gear on the auction house"},
            {"/fqdungeon","gear from dungeons"},{"/fqolrolls","loot rolls"},{"/fqway","set a waypoint"},
            {"/fqol route","paste a route"},{"/fqroute bosses","boss screen, or its example"},{"/fqroute go","follow the boss route"},
            {"/fqroute help","all route commands"},{"/fqol bug","report a bug"},{"/fqol errors","captured Lua errors"}}) do
            local x,top=16+((i-1)%2)*375,-44-math.floor((i-1)/2)*20
            text(c,entry[1],x,top,125,"GameFontHighlightSmall"):SetTextColor(1,.86,.55)
            text(c,entry[2],x+130,top,225,"GameFontHighlightSmall")
        end
        c=card(p.frame,"Problem solving",-396,90)
        chain(action(c,"View Lua errors",16,-46,160,function() ForeverQOLErrors("") end,p),
            action(c,"Performance report",190,-46,175,ForeverQOLPerformanceReport,p),
            action(c,"Check addon conflicts",380,-46,200,function() ForeverQOLCheckAddonConflicts() end,p))
        text(p.frame,"Most settings are shared by all your characters. Class buff assignments are kept per character.",16,-500,738,"GameFontHighlightSmall"):SetTextColor(.68,.79,.91)
    end
    if notes[name] and name~="Buffing" then
        local extra={["Group Finder"]=200,["Travel Timers"]=220,Combat=143,Tooltips=180,["Maps & Routes"]=30}
        local top=height+(extra[name] and extra[name]+16 or 0)+12
        local note=text(p.frame,notes[name],16,-top,738,"GameFontHighlightSmall")
        note:SetTextColor(.68,.79,.91); note:SetWordWrap(true)
    end
    return p
end
refresh=function()
    if miniPage and mini:IsShown() then
        for _,update in ipairs(miniPage.updates) do update() end
    end
    if not window or not content then return end
    local p=pages[current]; if not p then return end
    for _,fn in ipairs(p.updates) do fn() end
    for _,b in ipairs(p.buttons) do b:SetEnabled(not combat()) end
    window.Footer:SetText(combat() and "Leave combat to change settings." or "Changes save automatically.")
end
selectPage=function(name)
    if not options[name] or name=="Buffing" and not ForeverQOLBuffClass() then name="General" end
    -- A login or talent swap can leave the shopping profile unavailable.
    if name=="FQ Upgrades" and not ForeverQOLScoring.shoppingFilters() then
        print("FQ Upgrades is waiting for your character profile. Open this page again once talents load.")
        if content then return end
        name="General"
    end
    if content then content:Hide() end
    current=name
    if not pages[name] then pages[name]=buildPage(name) end
    content=pages[name].frame; content:Show()
    window.PageTitle:SetText(name); window.Subtitle:SetText(descriptions[name])
    for key,b in pairs(nav) do b.selectFeature(key==name) end
    refresh()
end
-- For our own windows, when something the page shows has changed elsewhere.
ns.RefreshSettings=function() if window and window:IsShown() then refresh() end end
function ForeverQOLOpenSettings(name,tab)
    if not ForeverQOLDB then return end
    if not window then
        window=CreateFrame("Frame","ForeverQOLOptions",UIParent,"BackdropTemplate")
        window:SetSize(1000,700); window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG")
        window:SetToplevel(true)
        -- The game closes windows on this list with Escape.
        if UISpecialFrames then table.insert(UISpecialFrames,"ForeverQOLOptions") end
        background(window,.038,.058,.086,1)
        window:SetClampedToScreen(true); window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
        ForeverQOLFitWindow(window,1000,700)
        window:SetScript("OnDragStart",window.StartMoving)
        window:SetScript("OnDragStop",function(self)
            self:StopMovingOrSizing()
            local point,_,relative,x,y=self:GetPoint()
            ForeverQOLDB.settingsPosition={point,relative,x,y}
        end)
        local pos=ForeverQOLDB.settingsPosition
        if type(pos)=="table" then window:ClearAllPoints(); window:SetPoint(pos[1],UIParent,pos[2],pos[3],pos[4]) end
        local sidebar=CreateFrame("Frame",nil,window,"BackdropTemplate")
        sidebar:SetPoint("TOPLEFT",1,-1); sidebar:SetPoint("BOTTOMLEFT",1,1); sidebar:SetWidth(190)
        background(sidebar,.062,.090,.132,1)
        local logo=sidebar:CreateTexture(nil,"ARTWORK")
        logo:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp")
        logo:SetSize(38,38); logo:SetPoint("TOPLEFT",12,-12)
        text(sidebar,"FOREVER QOL",56,-24,125,"GameFontHighlightSmall"):SetTextColor(.86,.94,1)
        divider(sidebar,12,-60,166)
        text(sidebar,"FEATURES",12,-69,166,"GameFontHighlightSmall"):SetTextColor(.62,.75,.90)
        -- Only Paladins and Priests have anything to set on the Buffing page.
        local place=0
        for _,label in ipairs(order) do
            if label~="Buffing" or ForeverQOLBuffClass() then
                place=place+1
                nav[label]=menuButton(sidebar,label,place)
            end
        end
        local version=C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("ForeverQOL","Version")
        divider(sidebar,12,-649,166)
        text(sidebar,version and ("v"..version) or "Forever QOL",12,-667,110,"GameFontHighlightSmall"):SetTextColor(.76,.84,.94)
        local beta=text(sidebar,"BETA",120,-667,58,"GameFontHighlightSmall")
        beta:SetJustifyH("RIGHT"); beta:SetTextColor(.48,.80,1)
        window.PageTitle=text(window,"",210,-15,700,"GameFontNormalLarge"); window.PageTitle:SetTextColor(.90,.95,1)
        window.Subtitle=text(window,"",210,-53,745,"GameFontHighlightSmall"); window.Subtitle:SetTextColor(.68,.78,.9)
        window.Footer=text(window,"",210,-668,560,"GameFontHighlightSmall"); window.Footer:SetTextColor(.68,.78,.9)
        divider(window,210,-650,770)
        local close=CreateFrame("Button",nil,window,"BackdropTemplate")
        settingsButton(close); close:SetSize(27,27); close:SetText("")
        local closeIcon=ForeverQOLCreateSettingsIcon(close,"Close",23); closeIcon:SetPoint("CENTER")
        close:SetPoint("TOPRIGHT",-9,-9); close:SetScript("OnClick",function() window:Hide() end)
        local report=CreateFrame("Button",nil,window,"BackdropTemplate")
        settingsButton(report); report:SetSize(120,30); report:SetPoint("BOTTOMRIGHT",-112,10)
        report:SetText("Report a bug"); report:SetScript("OnClick",function() if ForeverQOLOpenBugReport then ForeverQOLOpenBugReport() end end)
        local done=CreateFrame("Button",nil,window,"BackdropTemplate")
        settingsButton(done)
        done:SetSize(84,30); done:SetPoint("BOTTOMRIGHT",-20,10); done:SetText("Close"); done:SetScript("OnClick",function() window:Hide() end)
        window:HookScript("OnHide",function()
            if ns.DungeonPanel then ns.DungeonPanel.preview(false) end
            if ns.RouteArrow then ns.RouteArrow.preview(false) end
            if ForeverQOLFlightExample then ForeverQOLFlightExample(false) end
            if ForeverQOLSleepingBagExample then ForeverQOLSleepingBagExample(false) end
        end)
        window:SetScript("OnEvent",function()
            if window:IsShown() then ForeverQOLFitWindow(window,1000,700); refresh() end
        end)
        for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","GROUP_ROSTER_UPDATE","SPELLS_CHANGED","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED"}) do window:RegisterEvent(event) end
    end
    ForeverQOLFitWindow(window,1000,700); window:Show(); selectPage(name or current)
    if tab and pages[current].selectTab then pages[current].selectTab(tab) end
    window:Raise()
end

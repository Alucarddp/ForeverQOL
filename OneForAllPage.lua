-- A page for Forever QOL in OneForAll's plugins tab. Uses only what OneForAll
-- offers other addons (OneForAll_API). Nothing happens when it is not installed.
local _,ns=...
local KEY="foreverqol"
local function fighting() return InCombatLockdown and InCombatLockdown() and true or false end
local function calm() return not fighting() end
local function flag(key) return function() return ForeverQOLDB and ForeverQOLDB[key]~=false or false end end
-- Some of these switches touch frames the game locks during a fight.
local function guarded(fn) return function(...) if calm() then fn(...) end end end
local function open(label,desc,name,...)
    local args={...}
    return {type="button",label=label,desc=desc,text="Open",onClick=function()
        if type(_G[name])=="function" then _G[name](unpack(args)) end
    end}
end
local function rows()
    local list={
        {type="heading",text="Open"},
        open("FQ Upgrades","Search the auction house for gear that improves your spec.","ForeverQOLOpenUpgrades"),
        open("Dungeon upgrades","Which dungeons and bosses improve your gear the most.","ForeverQOLOpenDungeonUpgrades"),
        open("Gold & Farming","Gold per run, per hour and per dungeon.","ForeverQOLOpenSettings","Gold & Farming"),
        open("Loot rolls","What dropped, who rolled and who won.","ForeverQOLOpenLootRolls"),
        open("Dungeon arrow and boss screen","Their size, colours and place, with a preview.","ForeverQOLOpenSettings","Dungeons"),
        open("All settings","Every option of Forever QOL.","ForeverQOLOpenSettings"),
        {type="heading",text="Dungeons"},
        {type="toggle",label="Boss screen",desc="Bosses, time and gold. Double-click a boss for the arrow, right-click for its loot.",
            get=flag("dungeonPanel"),enabled=calm,
            set=guarded(function(v) if (ForeverQOLDB.dungeonPanel~=false)~=v then ForeverQOLToggleDungeonPanel() end end)},
    }
    local function add(row) list[#list+1]=row end
    local panel,arrow=ns.DungeonPanel,ns.RouteArrow
    if panel then
        add({type="slider",label="Boss screen background",min=0,max=100,step=5,format="%d %%",indent=true,enabled=flag("dungeonPanel"),
            get=function() return math.floor(panel.shade()*100+.5) end,set=function(v) panel.opacity(v/100) end})
        add({type="slider",label="Boss screen size",min=60,max=160,step=5,format="%d %%",indent=true,
            enabled=function() return calm() and ForeverQOLDB.dungeonPanel~=false end,
            get=function() return math.floor(panel.size()*100+.5) end,set=guarded(function(v) panel.resize(v/100) end)})
    end
    if arrow then
        add({type="slider",label="Route arrow size",min=50,max=200,step=5,format="%d %%",
            get=function() return math.floor(arrow.scale()*100+.5) end,set=function(v) arrow.scale(v/100) end})
    end
    if ns.DungeonLog then
        add({type="toggle",label="Combat log in dungeons",desc="Starts /combatlog by itself. The files can grow large.",
            get=function() return ForeverQOLDB.dungeonLog==true end,set=function(v) ns.DungeonLog.set(v) end})
    end
    add({type="heading",text="Gear"})
    add({type="toggle",label="Upgrade arrows in bags and bank",desc="Marks gear that scores higher than what you wear.",
        get=flag("bagUpgradeArrows"),set=function(v) ForeverQOLDB.bagUpgradeArrows=v;ForeverQOLScoring.refreshBagArrows() end})
    if select(2,UnitClass("player"))=="PALADIN" then
        add({type="heading",text="Paladin"})
        add({type="toggle",label="Missing Wisdom reminder",get=flag("wisdomReminder"),
            set=function(v) ForeverQOLSetWisdomReminder(v) end})
        add({type="toggle",label="In every spec, not only Holy",indent=true,enabled=flag("wisdomReminder"),
            get=function() return ForeverQOLDB.wisdomTank==true end,set=function(v) ForeverQOLSetWisdomTank(v) end})
        add({type="toggle",label="Righteous Fury reminder in tank spec",desc="Your frame glows orange at 10 minutes left. Scroll up over it to cast.",
            get=flag("furyReminder"),set=function(v) ForeverQOLDB.furyReminder=v end})
        add({type="toggle",label="Aura bar warnings",desc="No aura selected, or another Paladin uses the same one.",
            get=flag("auraWarning"),set=function(v)
                if ForeverQOLSetAuraWarning then ForeverQOLSetAuraWarning(v) else ForeverQOLDB.auraWarning=v end
            end})
    end
    return list
end
local watcher=CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:SetScript("OnEvent",function(self)
    self:UnregisterAllEvents()
    local api=OneForAll_API
    if type(api)~="table" or type(api.version)~="number" or type(api.RegisterPanel)~="function" or not ForeverQOLDB then return end
    -- Kept for a bug report: why OneForAll did not take the page.
    local ok,done,why=pcall(api.RegisterPanel,{addon="Forever QOL",key=KEY,label="Forever QOL",
        desc="Upgrades, dungeons and quick settings of Forever QOL.",
        icon="Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp",settings=rows()})
    ns.oneForAllPage=ok and done==true or tostring(ok and why or done)
end)

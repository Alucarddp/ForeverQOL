-- Welcome window: only the dungeon route, or a customised setup page by page. It also
-- keeps other addons' boss screens from doubling ours. /fqsetup opens it again.
local _,ns=...
local WIDE,HIGH=860,600
local window
local pages,order,step,path={},{"welcome"},1,nil
local rail,back,forward,undo,note,progress
local before
local function combat() return InCombatLockdown and InCombatLockdown() end
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForever QOL|r: "..text) end

-- ------------------------------------------------------------------ features
-- The switches are those of the settings window, so both always agree.
local function option(page,label)
    for _,entry in ipairs((ForeverQOLSettingsOptions or {})[page] or {}) do
        if entry.label==label then return entry end
    end
end
local function class()
    local _,token=UnitClass("player")
    return public(token) and token or nil
end
local function forClasses(...)
    local list={...}
    return function() local mine=class(); for _,c in ipairs(list) do if c==mine then return true end end return false end
end
-- One page per part. Every line can switch several settings that belong together.
local parts={
    {id="panel",name="FQ bar",icon="INV_Misc_PocketWatch_01",detail="Your stats in one slim bar at the top of your screen.",rows={
        {"Show the FQ bar","XP, gold, bag space, durability and FPS, always in sight.",{{"General","FQ bar"}}},
        {"XP bar","Experience progress under the FQ bar.",{{"General","XP progress bar"}}},
        {"Reputation bar","The faction you track, under the FQ bar.",{{"General","Reputation progress bar"}}},
        {"Hide the standard bars","Hides the game's own XP and reputation bars.",{{"General","Hide standard XP and reputation bars"}}},
        {"Minimap button","Quick way to every Forever QOL window.",{{"General","Minimap button"}}},
        {"Party level-ups","Tells you when someone in your party gains a level.",{{"General","Notify me of party level-ups"}}},
    }},
    {id="travel",name="Flight paths and maps",icon="Ability_Mount_Wyvern_01",detail="Know how long you fly, and where to go next.",rows={
        {"Flight timer","A bar with the time left until you land.",{{"Travel Timers","Flight bar"}}},
        {"Skip flight master talk","Opens the flight map right away.",{{"Travel Timers","Skip flight master dialogue"}}},
        {"Zone entrances","Arrows on the map where paths lead into the next zone.",{{"Maps & Routes","Zone entrance arrows"}}},
        {"Boats","Docks and shipping routes on the map.",{{"Maps & Routes","Boat docks and shipping routes"}}},
        {"Player marker","A sharp blue marker for your position on the map.",{{"Maps & Routes","Blue player map marker"}}},
        {"Sleeping bag timer","Countdown for your next sleeping bag stack.",{{"Travel Timers","Sleeping bag stack countdown"}}},
    }},
    {id="buffs",name="Buffing and combat",icon="Spell_Holy_GreaterBlessingofKings",detail="Keep your group buffed without searching for buttons.",rows={
        {"Scroll-up buffs","Scroll up over a party member to cast the buff they need.",{{"Buffing","Scroll-up party buff queue"},{"Buffing","Scroll-up buffs over party frames"},{"Buffing","Scroll-up buffs over nearby players"},{"Buffing","Greater Blessings when they are free"}},forClasses("PALADIN","PRIEST")},
        {"Paladin reminders","Righteous Fury, Blessing of Wisdom and your aura.",{{"Buffing","Righteous Fury reminder in tank spec"},{"Buffing","Missing Wisdom reminder"},{"Buffing","Aura bar warnings"}},forClasses("PALADIN")},
        {"Click to dispel","Click a party frame to remove poison, disease or magic.",{{"Combat","Click to dispel and show indicators"}},forClasses("PALADIN","PRIEST","DRUID")},
        {"Heal over time timer","Seconds left on your Renew or Rejuvenation.",{{"Combat","Renew / Rejuvenation timer"}},forClasses("PRIEST","DRUID")},
        {"Mouseover casting","Helpful spells go to the player under your mouse.",{{"Combat","Friendly mouseover casting"}}},
        {"Cooldown numbers","Seconds left on your action buttons.",{{"Combat","Action-bar cooldown numbers"},{"Combat","Cooldown decimals below 10 seconds"}}},
    }},
    {id="bags",name="Bags and gear",icon="INV_Misc_Bag_08",detail="Find your things, and see what is an upgrade.",rows={
        {"One big bag","All bags and reagents in one window. Drag its title to move it.",{{"Bags","One combined bag, including reagents"},{"Bags","Drag bag titles to move them"}}},
        {"Only the backpack button","Hides the other bag buttons on the bottom bar.",{{"Bags","Show only the backpack button"}}},
        {"Upgrade arrows","A green arrow on bag items that are better for your spec.",{{"Bags","Green upgrade arrows in bags and bank"}}},
        {"Gear scores","Compares an item with what you wear, in its tooltip.",{{"Tooltips","Gear score comparisons in tooltips"}}},
        {"Item counts","How many you carry and have in the bank.",{{"Tooltips","Carried / bank item counts"}}},
        {"Best quest reward","Marks the reward that sells for the most.",{{"Tooltips","Highlight highest-value quest reward"}}},
    }},
    {id="town",name="Groups and town",icon="INV_Misc_GroupLooking",detail="Find a group faster, and spend less time at vendors.",rows={
        {"Compact group finder","A short list without adverts. Shift-click whispers the leader.",{{"Group Finder","Compact group search"},{"Group Finder","Shift-click whisper"},{"Group Finder","Spam filter"}}},
        {"Loot rolls","A window with who rolled what, and a dice button to open it.",{{"General","Dice button for loot rolls"},{"General","Open loot rolls by itself"}}},
        {"Sell grey items","Sells your junk when you open a vendor.",{{"General","Sell grey junk at vendors"}}},
        {"Skip small talk","Goes straight to the bank or shop window.",{{"General","Quick banker and vendor dialogue"}}},
        {"Recipe help","Cost of a recipe, and a button that buys its reagents.",{{"Professions","Instant recipe price totals (hold Shift)"},{"Professions","Buy recipe reagents at vendors"}}},
        {"Crafting help","Batch timer, and item comparison at trainers.",{{"Professions","Crafting batch timer"},{"Professions","Shift-hover trainer item comparisons"}}},
    }},
}
local function arrowOption() return option("Dungeons","Dungeon boss screen") end
local function value(entry)
    local ok,v=pcall(entry.get)
    return ok and v and true or false
end
local function assign(entry,on)
    if entry and value(entry)~=on then pcall(entry.set,on) end
end
local function featureOn(f)
    local entry=option(f[3][1][1],f[3][1][2])
    return entry~=nil and value(entry)
end
local function setFeature(f,on)
    for _,ref in ipairs(f[3]) do assign(option(ref[1],ref[2]),on) end
end
-- Settings are shared by all characters, so this covers every class.
local function each(fn)
    for _,list in pairs(ForeverQOLSettingsOptions or {}) do
        for _,entry in ipairs(list) do fn(entry) end
    end
end
local function remember()
    before={}
    each(function(entry) before[entry]=value(entry) end)
end
local function changed()
    for entry,v in pairs(before or {}) do if value(entry)~=v then return true end end
    return false
end
local function arrowOnly()
    local keep,log=option("General","Minimap button"),option("Dungeons","Combat log in dungeons")
    local arrow,close=arrowOption(),option("Dungeons","Close dungeon trackers of other addons")
    each(function(entry) if entry~=keep and entry~=log and entry~=arrow and entry~=close then assign(entry,false) end end)
    assign(arrow,true)
end

-- -------------------------------------------------------- other boss screens
local function loaded(name)
    local check=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(name) and true or false
end
local others={
    {name="Dungeon Journal",
        -- Its own setting "Never track dungeons". Its loot lists and run log keep working.
        state=function()
            local j=ForeverDungeonJournal_NS
            if not loaded("ForeverDungeonJournal") or type(j)~="table" or type(j.TrackerOption)~="function" or type(j.SetTrackerOption)~="function" then return end
            local ok,never=pcall(j.TrackerOption,"never")
            if not ok then return end
            return not never
        end,
        change=function(on) pcall(ForeverDungeonJournal_NS.SetTrackerOption,"never",not on) end,
        on="Its dungeon tracker also shows the bosses.",off="Its dungeon tracker is off. Loot lists and run log keep working."},
    {name="OneForAll",
        -- Its options are the player's and cannot be set from outside, so show the way.
        state=function()
            local api=OneForAll_API
            if not loaded("OneForAll") or type(api)~="table" or type(api.GetOption)~="function" then return end
            local ok,v=pcall(api.GetOption,"runTracker")
            return ok and v==true and not ForeverQOLDB.closeOtherTrackers
        end,
        guide=true,
        on="Its dungeon tracker also shows the bosses.",off="Its dungeon tracker is off."},
}
-- Dungeon Journal hides its tracker for one run only when it is closed with the X, so
-- it is back in the next dungeon. Its own setting "never" keeps it away. OneForAll's
-- setting cannot be changed from outside, so its tracker is closed when it opens.
local hooked
local function closeOpen()
    local f=_G.OneForAllRunTracker
    if not ForeverQOLDB or not ForeverQOLDB.closeOtherTrackers or type(f)~="table" or type(f.HookScript)~="function" then return end
    if not hooked then
        hooked=true
        f:HookScript("OnShow",function() C_Timer.After(0,closeOpen) end)
    end
    -- In combat its boss buttons cannot go along. It closes right after the fight.
    if not combat() and f:IsShown() then f:Hide() end
end
local function closeOthers()
    if not ForeverQOLDB then return end
    local journal=others[1]
    if ForeverQOLDB.closeOtherTrackers then
        if journal.state() then journal.change(false); ForeverQOLDB.closedJournal=true end
        closeOpen()
    elseif ForeverQOLDB.closedJournal then
        -- Give back only what was turned off here.
        ForeverQOLDB.closedJournal=nil
        if journal.state()==false then journal.change(true) end
    end
end
function ns.CloseOtherTrackers(on)
    ForeverQOLDB.closeOtherTrackers=on and true or nil
    closeOthers()
end
local closer=CreateFrame("Frame")
closer:RegisterEvent("PLAYER_ENTERING_WORLD")
closer:RegisterEvent("PLAYER_REGEN_ENABLED")
closer:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_REGEN_ENABLED" then closeOpen(); return end
    -- The other addons open their tracker a moment after the loading screen.
    closeOthers()
    for _,wait in ipairs({2,6,15}) do C_Timer.After(wait,closeOthers) end
end)
-- How many other boss screens are on.
local function doubles()
    local n=0
    for _,o in ipairs(others) do if o.state() then n=n+1 end end
    return n
end
ns.OtherBossScreens=doubles
local banner
local function guide()
    local api=OneForAll_API
    if type(api.OpenTab)~="function" or not pcall(api.OpenTab,"qol") then
        say("Type /ofa, open Quality of Life and untick \"Dungeon tracker\".")
        return
    end
    if not banner then
        banner=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
        banner:SetSize(470,58); banner:SetPoint("TOP",0,-14); banner:SetFrameStrata("FULLSCREEN_DIALOG")
        ForeverQOLStylePanel(banner)
        local t=banner:CreateFontString(nil,"OVERLAY"); t:SetFontObject(ForeverQOLUIFontBody)
        t:SetPoint("TOPLEFT",14,-10); t:SetWidth(442); t:SetText("In OneForAll: Quality of Life > Dungeon tracker. Untick it.\nThe Forever QOL setup comes back by itself.")
        banner:SetScript("OnUpdate",function(self,dt)
            self.t=(self.t or 0)+dt
            if self.t<.3 then return end
            self.t=0
            local ok,open=pcall(OneForAll_API.IsWindowShown)
            if others[2].state() and ok and open then return end
            self:Hide()
            window.away=nil
            window:Show()
        end)
    end
    window.away=true
    window:Hide()
    banner.t=0
    banner:Show()
end

-- -------------------------------------------------------------------- pieces
local function text(parent,x,y,width,font,value,r,g,b)
    local t=parent:CreateFontString(nil,"OVERLAY")
    t:SetFontObject(font or ForeverQOLUIFontBody)
    t:SetPoint("TOPLEFT",x,y); if width then t:SetWidth(width) end
    t:SetJustifyH("LEFT"); t:SetJustifyV("TOP"); t:SetWordWrap(true)
    t:SetTextColor(r or .86,g or .90,b or .96)
    t:SetText(value or "")
    return t
end
local function button(parent,label,width,click)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    ForeverQOLStyleButton(b)
    b:SetSize(width,28); b:SetText(label)
    b:SetScript("OnClick",click)
    return b
end
local function panel(parent,x,y,width,height)
    local p=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    p:SetPoint("TOPLEFT",x,y); p:SetSize(width,height)
    ForeverQOLStyleSettingsPanel(p,.072,.098,.139,.99)
    return p
end
local function picture(parent,name,size,x,y)
    local t=parent:CreateTexture(nil,"ARTWORK"); t:SetSize(size,size); t:SetPoint("TOPLEFT",x,y)
    t:SetTexture("Interface\\Icons\\"..name); t:SetTexCoord(.07,.93,.07,.93)
    return t
end
local function block(parent,layer,r,g,b,a)
    local t=parent:CreateTexture(nil,layer); t:SetColorTexture(r,g,b,a or 1)
    return t
end
local refresh
local function check(parent,x,y,width,title,detail,get,set)
    local row=CreateFrame("Button",nil,parent)
    row:SetPoint("TOPLEFT",x,y); row:SetSize(width,44)
    row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
    row:GetHighlightTexture():SetColorTexture(.35,.62,.92,.12)
    local box=row:CreateTexture(nil,"ARTWORK"); box:SetSize(28,28); box:SetPoint("LEFT",6,0); box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    local mark=row:CreateTexture(nil,"OVERLAY"); mark:SetAllPoints(box); mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    text(row,42,-5,width-48,ForeverQOLUIFontBody,title,1,1,1):SetWordWrap(false)
    text(row,42,-24,width-48,ForeverQOLUIFontSmall,detail,.66,.76,.88):SetWordWrap(false)
    row:SetScript("OnClick",function()
        if combat() then return end
        set(not get()); refresh()
    end)
    row.refresh=function() mark:SetShown(get()) end
    return row
end

-- ------------------------------------------------------------------ previews
local TEX="Interface\\AddOns\\ForeverQOL\\Textures\\RouteArrow.tga"
local stops={
    {"Kirtonos the Herald",186,{-.5,.35,-1.1,.2,0}},
    {"Jandice Barov",142,{1.2,.3,-.4,.8,0}},
    {"Darkmaster Gandling",204,{-1.7,-.6,.5,-.3,0}},
    {"Exit",231,{2.6,1.1,-.5,.3,0}},
}
-- The dungeon arrow, walking a made-up route. tall: text around it, else beside it.
local function arrow(p,tall)
    local title,art,big,small
    art=p:CreateTexture(nil,"ARTWORK"); art:SetTexture(TEX,nil,nil,"TRILINEAR"); art:SetTexCoord(0,.125,0,.125)
    if tall then
        art:SetSize(112,112); art:SetPoint("TOP",0,-28)
        title=text(p,10,-8,p:GetWidth()-20,ForeverQOLUIFontSection,"",1,.82,.25)
        big=text(p,10,-142,p:GetWidth()-20,ForeverQOLUIFontSection,"",1,1,1)
        title:SetJustifyH("CENTER"); big:SetJustifyH("CENTER")
    else
        art:SetSize(100,100); art:SetPoint("TOPLEFT",90,-6)
        title=text(p,230,-20,360,ForeverQOLUIFontSection,"",1,.82,.25)
        big=text(p,230,-46,360,ForeverQOLUIFontSection,"",1,1,1)
        small=text(p,230,-74,360,ForeverQOLUIFontSmall,"",.70,.80,.92)
    end
    local i,t,shown=1,0,0
    p:SetScript("OnUpdate",function(_,dt)
        t=t+math.min(dt,.1)
        local walk,rest=8,1.8
        if t>walk+rest then i=i%#stops+1; t=0 end
        local stop=stops[i]
        title:SetText(stop[1])
        if t>=walk then
            art:Hide(); big:SetText("You are here")
            if small then small:SetText(i==#stops and "The exit is right here" or "On to the next one") end
            return
        end
        local turns=stop[3]
        local at=t/walk*(#turns-1)+1
        local k=math.min(#turns-1,math.floor(at))
        local want=turns[k]+(turns[k+1]-turns[k])*(at-k)
        shown=shown+(want-shown)*(1-math.exp(-dt/.18))
        local frame=math.max(0,math.min(63,math.floor(math.abs(shown)/math.pi*63+.5)))
        local col,row=frame%8,math.floor(frame/8)
        local l,r=col/8,(col+1)/8
        if shown>0 then l,r=r,l end
        art:SetTexCoord(l,r,row/8,(row+1)/8)
        local f=math.min(1,math.max(0,(math.abs(shown)-.25)/.6))
        art:SetVertexColor(.35+.65*f,1-.2*f,.45-.23*f)
        art:Show()
        big:SetText(("%d yd"):format(math.max(7,stop[2]*(1-t/walk))))
        if small then small:SetText(math.abs(shown)<.3 and "Straight on" or shown>0 and "Turn left" or "Turn right") end
    end)
end
local previews={}
-- The bar as it looks at the top of the screen, and a choice of sizes.
local ICONS="Interface\\AddOns\\ForeverQOL\\Textures\\StatusIcons64"
function previews.panel(p)
    local bar=CreateFrame("Frame",nil,p); bar:SetPoint("TOPLEFT",18,-14); bar:SetSize(580,30)
    block(bar,"BACKGROUND",.075,.088,.094,.97):SetAllPoints()
    for _,side in ipairs({"TOP","BOTTOM"}) do
        local line=block(bar,"BORDER",.58,.46,.28,side=="TOP" and .8 or .4)
        line:SetPoint(side.."LEFT"); line:SetPoint(side.."RIGHT"); line:SetHeight(1)
    end
    local x=12
    -- Place in the icon sheet, text, colour, width.
    for i,v in ipairs({{1,"62,400","86da81",88},{10,"148g 20s","ffd35c",100},{11,"23/60","b8da55",82},{12,"91%","ffffff",74},{13,"144 FPS","ffffff",96},{14,"32 ms","66dc81",80}}) do
        local icon=bar:CreateTexture(nil,"ARTWORK"); icon:SetSize(18,18); icon:SetPoint("LEFT",x,0)
        icon:SetTexture(ICONS,nil,nil,"LINEAR")
        local column,row=(v[1]-1)%4,math.floor((v[1]-1)/4)
        icon:SetTexCoord(column/4,(column+1)/4,row/4,(row+1)/4)
        text(bar,x+24,-8,v[4]-26,ForeverQOLUIFontSmall,"|cff"..v[3]..v[2].."|r"):SetWordWrap(false)
        if i>1 then local line=block(bar,"ARTWORK",.66,.56,.38,.5); line:SetSize(1,15); line:SetPoint("LEFT",x-8,0) end
        x=x+v[4]
    end
    local logo=bar:CreateTexture(nil,"ARTWORK"); logo:SetSize(20,20); logo:SetPoint("RIGHT",-10,0)
    logo:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp")
    local state=text(p,18,-50,580,ForeverQOLUIFontSmall,"",.70,.80,.92)
    local sizes={}
    for i,name in ipairs({"Slim","Compact","Balanced","Large"}) do
        local b=button(p,name,112,function()
            if combat() then return end
            assign(option("General","FQ bar"),true)
            ForeverQOLSetBarAppearance("preset",name); refresh()
        end)
        b:SetPoint("TOPLEFT",18+(i-1)*120,-72)
        sizes[name]=b
    end
    return function()
        local entry=option("General","FQ bar")
        local on=entry~=nil and value(entry)
        bar:SetAlpha(on and 1 or .35)
        state:SetText(on and "The bar is on. Look at the top of your screen, and pick a size:"
            or "The bar is off. Tick \"Show the FQ bar\" below, or pick a size to turn it on:")
        local now=on and ForeverQOLBarAppearance("preset")
        for name,b in pairs(sizes) do b:SetText(name==now and "|cffffd84a"..name.."|r" or name) end
    end
end
function previews.travel(p)
    text(p,18,-18,400,ForeverQOLUIFontBody,"Stormwind to Ironforge",1,.82,.25)
    local left=text(p,498,-18,100,ForeverQOLUIFontBody,"",1,1,1); left:SetJustifyH("RIGHT")
    local track=block(p,"ARTWORK",.16,.21,.30); track:SetPoint("TOPLEFT",18,-44); track:SetSize(580,16)
    local fill=block(p,"OVERLAY",.27,.62,.95); fill:SetPoint("TOPLEFT",18,-44); fill:SetSize(1,16)
    text(p,18,-76,580,ForeverQOLUIFontSmall,"Time for a coffee, or not? The bar tells you.",.70,.80,.92)
    local t=0
    p:SetScript("OnUpdate",function(_,dt)
        t=(t+dt*12)%222
        local gone=math.min(t,210)
        fill:SetWidth(math.max(1,580*gone/210))
        local rest=math.ceil(210-gone)
        left:SetText(("%d:%02d"):format(math.floor(rest/60),rest%60))
    end)
end
function previews.buffs(p)
    local cells={}
    for i,name in ipairs({"Tank","Healer","Mage","Rogue"}) do
        local c=panel(p,18+(i-1)*147,-18,139,50)
        text(c,10,-8,80,ForeverQOLUIFontSmall,name,1,1,1)
        local hp=block(c,"ARTWORK",.24,.66,.36); hp:SetPoint("TOPLEFT",10,-30); hp:SetSize(84,8)
        c.buff=picture(c,"Spell_Holy_FistOfJustice",28,101,-11)
        cells[i]=c
    end
    text(p,18,-80,580,ForeverQOLUIFontSmall,"Scroll up over each frame, and everyone has their buff.",.70,.80,.92)
    local t=0
    p:SetScript("OnUpdate",function(_,dt)
        t=(t+dt)%6
        for i,c in ipairs(cells) do
            c.buff:SetShown(t>i*.9)
            if math.abs(t-i*.9)<.35 then c:SetBackdropBorderColor(1,.80,.25,1) else c:SetBackdropBorderColor(.30,.42,.58,1) end
        end
    end)
end
function previews.bags(p)
    for i,v in ipairs({{"INV_Helmet_01",true},{"INV_Chest_Plate03"},{"INV_Sword_04",true},{"INV_Shield_04"},{"INV_Potion_54"},{"INV_Misc_Herb_07"},{"INV_Ore_Copper_01"},{"INV_Fabric_Wool_01"},{"INV_Misc_Food_15"},{"INV_Boots_01",true}}) do
        picture(p,v[1],46,18+(i-1)*59,-18)
        if v[2] then
            local up=p:CreateTexture(nil,"OVERLAY"); up:SetSize(24,24); up:SetPoint("TOPLEFT",18+(i-1)*59+24,-14)
            up:SetTexture(TEX); up:SetTexCoord(0,.125,0,.125); up:SetVertexColor(.35,1,.45)
        end
    end
    text(p,18,-80,580,ForeverQOLUIFontSmall,"The green arrows mark gear that is better for your spec.",.70,.80,.92)
end
function previews.town(p)
    for i,v in ipairs({{"Scholomance","Needs healer","3/5"},{"Stratholme Undead","Needs tank, damage","2/5"}}) do
        local r=panel(p,18,-12-(i-1)*34,580,30)
        text(r,12,-8,220,ForeverQOLUIFontSmall,v[1],1,.82,.25)
        text(r,240,-8,220,ForeverQOLUIFontSmall,v[2],.86,.90,.96)
        local n=text(r,500,-8,66,ForeverQOLUIFontSmall,v[3],1,1,1); n:SetJustifyH("RIGHT")
    end
    text(p,18,-86,580,ForeverQOLUIFontSmall,"Short, readable listings instead of a wall of text.",.70,.80,.92)
end

-- --------------------------------------------------------------------- pages
local function go(id)
    for i,v in ipairs(order) do if v==id then step=i end end
    refresh()
end
local function choose(which)
    path=which
    -- The FQ bar comes along in the short setup too: it is off until someone picks it.
    order={"welcome","dungeon",parts[1].id}
    if which=="custom" then for i=2,#parts do order[#order+1]=parts[i].id end end
    order[#order+1]="ready"
end
local function page(id,name,icon)
    local p=CreateFrame("Frame",nil,window)
    if id=="welcome" then p:SetPoint("TOPLEFT",22,-16); p:SetSize(WIDE-44,HIGH-32)
    else p:SetPoint("TOPLEFT",222,-62); p:SetSize(616,HIGH-126) end
    p.id,p.name,p.icon,p.updates=id,name,icon,{}
    pages[id]=p
    return p
end
local function heading(p,title,detail)
    text(p,0,-2,480,ForeverQOLUIFontSection,title,1,.82,.25)
    text(p,0,-28,610,ForeverQOLUIFontBody,detail)
end
local function finish() window:Hide() end

local function welcome()
    local p=page("welcome")
    local logo=p:CreateTexture(nil,"ARTWORK"); logo:SetSize(104,104); logo:SetPoint("TOP",0,-6)
    logo:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp")
    local t=text(p,0,-116,WIDE-44,ForeverQOLUIFontTitle,"Welcome to Forever QOL",1,1,1); t:SetJustifyH("CENTER")
    local s=text(p,0,-156,WIDE-44,ForeverQOLUIFontBody,"What would you like to use?",.74,.83,.94); s:SetJustifyH("CENTER")
    local function card(x,title,detail,label,click)
        local c=CreateFrame("Button",nil,p,"BackdropTemplate")
        c:SetPoint("TOPLEFT",x,-186); c:SetSize(400,322)
        ForeverQOLStyleSettingsPanel(c,.072,.098,.139,.99)
        c:SetHighlightTexture("Interface\\Buttons\\WHITE8X8"); c:GetHighlightTexture():SetColorTexture(.35,.62,.92,.08)
        local h=text(c,16,-184,368,ForeverQOLUIFontSection,title,1,1,1); h:SetJustifyH("CENTER")
        local d=text(c,24,-212,352,ForeverQOLUIFontBody,detail,.78,.86,.95); d:SetJustifyH("CENTER")
        local b=button(c,label,220,click); b:SetPoint("BOTTOM",0,14)
        c:SetScript("OnClick",click)
        return c
    end
    local left=card(0,"Dungeon route","An arrow leads you from boss to boss. Made for tanks, handy for everyone. All other features are turned off.","Only the dungeon route",function()
        if combat() then return end
        arrowOnly(); choose("route"); go("dungeon")
    end)
    local demo=CreateFrame("Frame",nil,left); demo:SetPoint("TOPLEFT",0,0); demo:SetSize(400,176); arrow(demo,true)
    local right=card(416,"Customised","Choose page by page what you want. Every part shows what it does.","Let me choose",function()
        choose("custom"); go("dungeon")
    end)
    local shown={{name="Dungeon route",icon="INV_Misc_Map_01"}}
    for _,part in ipairs(parts) do shown[#shown+1]=part end
    for i,part in ipairs(shown) do
        local x,y=22+((i-1)%2)*186,-24-math.floor((i-1)/2)*50
        picture(right,part.icon,36,x,y)
        text(right,x+44,y-10,140,ForeverQOLUIFontSmall,part.name,.93,.97,1):SetWordWrap(false)
    end
    local keep=button(p,"",260,finish); keep:SetPoint("BOTTOM",0,6)
    p.updates[1]=function() keep:SetText(ForeverQOLDB.setup=="new" and "Skip, use the standard settings" or "Close, keep my settings") end
end
local function dungeon()
    local p=page("dungeon","Dungeon route","INV_Misc_Map_01")
    heading(p,"Dungeon route","|cffffd84aDouble-click a boss|r on the boss screen, and the arrow leads you there and on from boss to boss.")
    arrow(panel(p,0,-68,616,112))
    local own=check(p,0,-184,616,"Boss screen and dungeon arrow","Opens by itself when you enter a dungeon.",
        function() local e=arrowOption() return e and value(e) or false end,function(on) assign(arrowOption(),on) end)
    p.updates[1]=own.refresh
    text(p,6,-230,604,ForeverQOLUIFontSmall,"|cff82e7c0Ready to use:|r Scholomance, Stratholme, Blackrock Spire, Dire Maul, Stormwind Stockade, and Blackrock Depths up to the Emperor. Clear any other dungeon once, and the arrow knows the way next time.",.74,.83,.94)
    text(p,0,-272,250,ForeverQOLUIFontSection,"Boss screens of other addons",.93,.97,1)
    local hint=text(p,256,-275,360,ForeverQOLUIFontSmall)
    local function closing() return option("Dungeons","Close dungeon trackers of other addons") end
    local auto=check(p,0,-292,616,"Keep them closed for me","They no longer open by themselves in a dungeon. Loot lists and other windows keep working.",
        function() local e=closing() return e and value(e) or false end,function(on) assign(closing(),on) end)
    p.updates[3]=auto.refresh
    local rows={}
    for i,o in ipairs(others) do
        local r=panel(p,0,-340-(i-1)*62,616,56)
        text(r,16,-9,380,ForeverQOLUIFontBody,o.name,1,1,1)
        r.detail=text(r,16,-30,390,ForeverQOLUIFontSmall,"",.70,.80,.92)
        r.act=button(r,"",180,function()
            if combat() then return end
            if o.guide then guide() else o.change(not o.state()); refresh() end
        end)
        r.act:SetPoint("RIGHT",-14,0)
        rows[i]=r
    end
    p.updates[2]=function()
        local at,on,any=0,0,false
        for i,o in ipairs(others) do
            local state=o.state()
            if state~=nil then any=true end
            local r=rows[i]
            r:SetShown(state~=nil)
            if state~=nil then
                r:ClearAllPoints(); r:SetPoint("TOPLEFT",0,-340-at*62)
                at=at+1; if state then on=on+1 end
                r.act:SetShown(not ForeverQOLDB.closeOtherTrackers)
                r.detail:SetText((state and "|cffffb84a" or "|cff82e7c0")..(state and o.on or o.off).."|r")
                r.act:SetText(o.guide and (state and "Show me the setting" or "Open its settings") or state and "Turn it off" or "Turn it on again")
            end
        end
        auto:SetShown(any)
        hint:SetText(at==0 and "None found. You're all set."
            or on==0 and "All off. You see one boss screen."
            or "Two boss screens get in each other's way. Turn off the others.")
    end
end
local function feature(part)
    local p=page(part.id,part.name,part.icon)
    heading(p,part.name,part.detail)
    p.updates[1]=previews[part.id](panel(p,0,-54,616,108))
    local list={}
    for _,f in ipairs(part.rows) do
        if (not f[4] or f[4]()) and option(f[3][1][1],f[3][1][2]) then
            local row=check(p,0,-172-#list*48,616,f[1],f[2],function() return featureOn(f) end,function(on) setFeature(f,on) end)
            p.updates[#p.updates+1]=row.refresh
            list[#list+1]=f
        end
    end
    local function allOn() for _,f in ipairs(list) do if not featureOn(f) then return false end end return true end
    local all=button(p,"",120,function()
        if combat() then return end
        local on=not allOn()
        for _,f in ipairs(list) do setFeature(f,on) end
        refresh()
    end)
    all:SetPoint("TOPRIGHT",0,0)
    p.updates[#p.updates+1]=function() all:SetText(allOn() and "Turn all off" or "Turn all on") end
end
local function ready()
    local p=page("ready","Ready","INV_Misc_Rune_01")
    heading(p,"You're ready","Have fun out there.")
    local lines={
        {"In a dungeon","|cffffd84aDouble-click a boss|r for the arrow. Drag the arrow to where you like it. |cffffd84aFind exit|r leads you to the exit."},
        {"Best results","Keep the camera a little behind you. On Calibrating, hold it still for a second."},
        {"Next upgrade","|cffffd84a/fqupgrades|r searches the auction house, |cffffd84a/fqdung|r the dungeons."},
        {"All settings","|cffffd84a/fqol|r opens every option. |cffffd84a/fqsetup|r opens this window again."},
    }
    for i,l in ipairs(lines) do
        local r=panel(p,0,-62-(i-1)*70,616,62)
        text(r,16,-10,584,ForeverQOLUIFontBody,l[1],1,1,1)
        text(r,16,-32,584,ForeverQOLUIFontSmall,l[2],.74,.83,.94)
    end
    local more=panel(p,0,-352,616,62)
    text(more,16,-10,380,ForeverQOLUIFontBody,"Want more than the arrow?",1,1,1)
    text(more,16,-32,380,ForeverQOLUIFontSmall,"All other features are off now. Pick the ones you like.",.74,.83,.94)
    local b=button(more,"Choose features",180,function() choose("custom"); go(parts[1].id) end); b:SetPoint("RIGHT",-14,0)
    p.updates[1]=function() more:SetShown(path=="route") end
end
local function build()
    window=CreateFrame("Frame","ForeverQOLSetup",UIParent,"BackdropTemplate")
    window:SetSize(WIDE,HIGH); window:SetPoint("CENTER"); window:SetFrameStrata("DIALOG"); window:SetToplevel(true)
    ForeverQOLStylePanel(window); ForeverQOLFitWindow(window,WIDE,HIGH)
    window:SetClampedToScreen(true); window:SetMovable(true); window:EnableMouse(true); window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart",window.StartMoving); window:SetScript("OnDragStop",window.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames,"ForeverQOLSetup") end

    -- Title and list of pages, on every page but the first.
    rail=CreateFrame("Frame",nil,window); rail:SetAllPoints()
    local band=rail:CreateTexture(nil,"BACKGROUND",nil,1); ForeverQOLBlueBand(band)
    band:SetPoint("TOPLEFT",1,-1); band:SetPoint("TOPRIGHT",-1,-1); band:SetHeight(46)
    local logo=rail:CreateTexture(nil,"ARTWORK"); logo:SetSize(34,34); logo:SetPoint("TOPLEFT",16,-7)
    logo:SetTexture("Interface\\AddOns\\ForeverQOL\\Textures\\FQLogo.blp")
    text(rail,60,-15,500,ForeverQOLUIFontSection,"Forever QOL setup",.93,.97,1)
    local line=block(rail,"ARTWORK",.22,.31,.43); line:SetPoint("TOPLEFT",206,-47); line:SetPoint("BOTTOMLEFT",206,1); line:SetWidth(1)

    welcome(); dungeon()
    for _,part in ipairs(parts) do feature(part) end
    ready()

    rail.rows={}
    for i=1,#parts+2 do
        local r=CreateFrame("Button",nil,rail)
        r:SetPoint("TOPLEFT",1,-58-(i-1)*42); r:SetSize(204,38)
        r:SetHighlightTexture("Interface\\Buttons\\WHITE8X8"); r:GetHighlightTexture():SetColorTexture(.35,.62,.92,.12)
        r.here=block(r,"BACKGROUND",.13,.30,.46,.9); r.here:SetAllPoints()
        r.edge=block(r,"ARTWORK",.55,.85,1); r.edge:SetPoint("TOPLEFT"); r.edge:SetPoint("BOTTOMLEFT"); r.edge:SetWidth(3)
        r.icon=picture(r,"INV_Misc_Map_01",24,14,-7)
        r.label=text(r,46,-12,154,ForeverQOLUIFontSmall,""); r.label:SetWordWrap(false)
        r:SetScript("OnClick",function() step=i+1; refresh() end)
        rail.rows[i]=r
    end

    back=button(window,"Back",100,function() step=math.max(1,step-1); refresh() end); back:SetPoint("BOTTOMRIGHT",-152,16)
    forward=button(window,"Continue",120,function()
        if step==#order then finish() else step=step+1; refresh() end
    end); forward:SetPoint("BOTTOMRIGHT",-22,16)
    undo=button(window,"Undo my changes",150,function()
        if combat() then return end
        for entry,v in pairs(before) do assign(entry,v) end
        refresh()
    end); undo:SetPoint("BOTTOMLEFT",222,16)
    note=text(window,0,0,240,ForeverQOLUIFontSmall,"",1,.72,.35); note:ClearAllPoints(); note:SetPoint("BOTTOMLEFT",384,24)
    local track=block(rail,"ARTWORK",.16,.21,.30); track:SetPoint("BOTTOMLEFT",16,22); track:SetSize(174,8)
    progress=block(rail,"OVERLAY",.27,.62,.95); progress:SetPoint("BOTTOMLEFT",16,22); progress:SetSize(1,8)
    rail.count=text(rail,0,0,174,ForeverQOLUIFontSmall,"",.70,.80,.92); rail.count:ClearAllPoints(); rail.count:SetPoint("BOTTOMLEFT",16,36)
    local x=CreateFrame("Button",nil,window,"UIPanelCloseButton"); x:SetPoint("TOPRIGHT",-6,-8)
    x:SetFrameLevel((window:GetFrameLevel() or 1)+10)
    x:SetScript("OnClick",finish)

    local t=0
    window:SetScript("OnUpdate",function(_,dt) t=t+dt; if t>.5 then t=0; refresh() end end)
    -- Hide first: hiding with the handler in place would count as closing the setup.
    window:Hide()
    window:SetScript("OnHide",function()
        if window.away then return end
        local first=ForeverQOLDB.setup~="welcomed"
        ForeverQOLDB.setup="welcomed"
        if first then
            say("|cffffd84a/fqsetup|r opens the setup again, |cffffd84a/fqol|r has every setting.")
            if ForeverQOLCheckAddonConflicts then ForeverQOLCheckAddonConflicts() end
        end
    end)
end
function refresh()
    local id=order[step]
    for k,p in pairs(pages) do p:SetShown(k==id) end
    for _,fn in ipairs(pages[id].updates) do fn() end
    local first=id=="welcome"
    rail:SetShown(not first); back:SetShown(not first); forward:SetShown(not first)
    forward:SetText(step==#order and "Finish" or "Continue")
    undo:SetShown(not first and changed())
    note:ClearAllPoints(); note:SetPoint("BOTTOMLEFT",first and 596 or 384,first and 30 or 24)
    note:SetText(combat() and "Leave combat to change settings." or "")
    for i,r in ipairs(rail.rows) do
        local p=order[i+1] and pages[order[i+1]]
        r:SetShown(p~=nil)
        if p then
            local here=i+1==step
            r.icon:SetTexture("Interface\\Icons\\"..p.icon)
            r.label:SetText(p.name)
            if here then r.label:SetTextColor(1,1,1) else r.label:SetTextColor(.66,.76,.88) end
            r.here:SetShown(here); r.edge:SetShown(here)
        end
    end
    if not first then
        progress:SetWidth(174*(step-1)/(#order-1))
        rail.count:SetText(("Step %d of %d"):format(step-1,#order-1))
    end
end
-- where: a page to open right away, such as "dungeon".
function ForeverQOLOpenSetup(where)
    if not ForeverQOLDB or not ForeverQOLSettingsOptions then return end
    if not window then build() end
    if banner and banner:IsShown() then return end
    if not window:IsShown() then remember() end
    choose("custom"); step=1
    window:Show()
    if where then go(where) else refresh() end
end
SLASH_FOREVERQOLSETUP1="/fqsetup"
SlashCmdList.FOREVERQOLSETUP=function() ForeverQOLOpenSetup() end

-- Everyone sees the welcome once, as soon as they are out of combat and dungeons.
local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
local function due()
    if not ForeverQOLDB or ForeverQOLDB.setup=="welcomed" or window and window:IsShown() then return end
    local inside=IsInInstance and IsInInstance()
    if combat() or public(inside) and inside or CinematicFrame and CinematicFrame:IsShown() then C_Timer.After(5,due)
    else ForeverQOLOpenSetup() end
end
events:SetScript("OnEvent",function(self) self:UnregisterAllEvents(); C_Timer.After(4,due) end)

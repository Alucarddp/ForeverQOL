-- Dungeon boss screen and boss-to-boss guidance on our own recorded map.
local _,ns=...
local T={}
ns.DungeonTour=T
local sqrt,floor,max,min,abs=math.sqrt,math.floor,math.max,math.min,math.abs
local function public(v) return not issecretvalue or not issecretvalue(v) end
local function text(v) return public(v) and type(v)=="string" and v~="" and v or nil end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,a=pcall(fn,...)
    if ok and public(a) then return a end
end
-- Name, creature ID and whether the boss is optional. Optional bosses are
-- summoned, rare or a detour, and stay off the default route until added.
local O=true
local bosses={
    [289]={{"Kirtonos the Herald",10506,O},{"Blood Steward of Kirtonos",14861,O},{"Jandice Barov",10503},{"Rattlegore",11622},
        {"Death Knight Darkreaver",14516,O},{"Kormok",16118,O},{"Marduk Blackpool",10433},{"Vectus",10432},{"Ras Frostwhisper",10508},
        {"Instructor Malicia",10505},{"Doctor Theolen Krastinov",11261},{"Lorekeeper Polkelt",10901},{"The Ravenian",10507},
        {"Lord Alexei Barov",10504},{"Lady Illucia Barov",10502},{"Darkmaster Gandling",1853}},
    [329]={{"The Unforgiven",10516},{"Timmy the Cruel",10808},{"Malor the Zealous",11032},{"Cannon Master Willey",10997},
        {"Archivist Galford",10811},{"Balnazzar",10813},{"Nerub'enkan",10437},{"Baroness Anastari",10436},
        {"Maleki the Pallid",10438},{"Magistrate Barthilas",10435},{"Ramstein the Gorger",10439},{"Baron Rivendare",10440},
        {"Hearthsinger Forresten",10558,O},{"Skul",10393,O},{"Stonespine",10809,O},{"Postmaster Malown",11143,O},
        {"Ezra Grimm",11058,O},{"Crimson Hammersmith",11120,O},{"Black Guard Swordsmith",11121,O}},
    [429]={{"Zevrim Thornhoof",11490},{"Hydrospawn",13280},{"Lethtendris",14327},{"Alzzin the Wildshaper",11492},{"Pusillin",14354,O},
        {"Tendris Warpwood",11489},{"Illyanna Ravenoak",11488},{"Magister Kalendris",11487},{"Immol'thar",11496},{"Prince Tortheldrin",11486},{"Tsu'zee",11467,O},{"Lord Hel'nurath",14506,O},
        {"Guard Mol'dar",14326},{"Stomper Kreeg",14322},{"Guard Fengus",14321},{"Guard Slip'kik",14323},{"Captain Kromcrush",14325},{"King Gordok",11501},{"Cho'Rush the Observer",14324,O}},
    [229]={{"Highlord Omokk",9196},{"Shadow Hunter Vosh'gajin",9236},{"War Master Voone",9237},{"Mother Smolderweb",10596},
        {"Quartermaster Zigris",9736},{"Halycon",10220},{"Gizrul the Slavener",10268},{"Overlord Wyrmthalak",9568},{"Urok Doomhowl",10584,O},
        {"Pyroguard Emberseer",9816},{"Solakar Flamewreath",10264},{"Goraluk Anvilcrack",10899,O},{"Warchief Rend Blackhand",10429},
        {"The Beast",10430},{"Lord Valthalak",16042,O},{"General Drakkisath",10363},{"Jed Runewatcher",10509,O}},
    [230]={{"High Interrogator Gerstahn",9018},{"Lord Roccor",9025},{"Houndmaster Grebmar",9319},{"Pyromancer Loregrain",9024},
        {"Fineous Darkvire",9056},{"Warder Stilgiss",9041},{"Lord Incendius",9017},{"Bael'Gar",9016},{"General Angerforge",9033},
        {"Golem Lord Argelmach",8983},{"Hurley Blackbreath",9537},{"Phalanx",9502},{"Ribbly Screwspigot",9543},{"Plugger Spazzring",9499},
        {"Ambassador Flamelash",9156},{"The Seven",9039},{"Magmus",9938},{"Emperor Dagran Thaurissan",9019}},
    [349]={{"Noxxion",13282},{"Razorlash",12258},{"Lord Vyletongue",12236},{"Celebras the Cursed",12225},{"Tinkerer Gizlock",13601},
        {"Landslide",12203},{"Rotgrip",13596},{"Princess Theradras",12201},{"Meshlok the Harvester",12237,O}},
    [109]={{"Atal'alarion",8580},{"Jammal'an the Prophet",5710},{"Dreamscythe",5721},{"Weaver",5720},{"Morphaz",5719},{"Hazzas",5722},
        {"Shade of Eranikus",5709},{"Avatar of Hakkar",8443,O}},
    [34]={{"Targorr the Dread",1696},{"Kam Deepfury",1666},{"Hamhock",1717},{"Dextren Ward",1663},{"Bazil Thredd",1716},{"Bruegal Ironknuckle",1720,O}},
    -- "aside": a full boss, but off the way to the last one.
    [2974]={{"Impaan the Imprisoner",247206,"aside"},{"Withermaw",247195,"aside"},{"Bonesnout the Unbroken",247198,"aside"},{"Unbound Spirit",247231,"aside"},{"Elder Shaman Bloodmane",247209,"aside"},
        {"Blackmaw Behemoth",247996},{"Varrox Bleakhoof",247234}},
    [3001]={{"Cinder",261974},{"Titanosaur",253201},{"Snowtalon",262297},{"Vitrix",272561},{"Venomridge",261813},{"Bolt",262081},
        {"Thunderhoof",261812},{"Nanaya",261809},{"Direhorn Matriarch",262127},{"Ravasaur Hunters",253218,"aside"}},
    [209]={{"Theka the Martyr",7272},{"Antu'sul",8127},{"Witch Doctor Zum'rah",7271},{"Nekrum Gutchewer",7796},{"Shadowpriest Sezz'ziz",7275},
        {"Chief Ukorz Sandscalp",7267},{"Hydromancer Velratha",7795},{"Gahz'rilla",7273,O},{"Dustwraith",10081,O},{"Zerillis",10082,O},{"Sandarr Dunereaver",10080,O}},
    -- Without a route so far: the boss screen still shows who is in there.
    [389]={{"Oggleflint",11517},{"Taragaman the Hungerer",11520},{"Jergosh the Invoker",11518},{"Bazzalan",11519}},
    [43]={{"Lord Cobrahn",3669},{"Lady Anacondra",3671},{"Kresh",3653},{"Lord Pythas",3670},{"Skum",3674},{"Lord Serpentis",3673},
        {"Verdan the Everliving",5775},{"Mutanus the Devourer",3654},{"Deviate Faerie Dragon",5912,O}},
    [36]={{"Rhahk'Zor",644},{"Sneed",643},{"Gilnid",1763},{"Mr. Smite",646},{"Captain Greenskin",647},{"Edwin VanCleef",639},{"Cookie",645},{"Miner Johnson",3586,O}},
    -- "herd": a few creatures that nobody counts as a boss, but worth the steps aside.
    [33]={{"Rethilgore",3914},{"Razorclaw the Butcher",3886},{"Baron Silverlaine",3887},{"Commander Springvale",4278},{"Odo the Blindwatcher",4279},
        {"Fenrus the Devourer",4274},{"Wolf Master Nandos",3927},{"Archmage Arugal",4275},{"Shadow Charger",3865,"herd"},{"Deathsworn Captain",3872,O}},
    [3065]={{"Faldrim Anvilmar",261306},{"Magmatus",261316},{"Plunder",261311},{"Durgen Dirgehammer",261319}},
    [189]={{"Interrogator Vishas",3983},{"Bloodmage Thalnos",4543},{"Ironspine",6489,O},{"Azshir the Sleepless",6490,O},{"Fallen Champion",6488,O},
        {"Houndmaster Loksey",3974},{"Arcanist Doan",6487},{"Herod",3975},
        {"High Inquisitor Fairbanks",4542,O},{"Scarlet Commander Mograine",3976},{"High Inquisitor Whitemane",3977}},
    [48]={{"Ghamoo-ra",4887},{"Lady Sarevess",4831},{"Gelihast",6243},{"Lorgus Jett",12902},{"Old Serra'kis",4830},{"Twilight Lord Kelris",4832},{"Aku'mai",4829}},
    [90]={{"Grubbis",7361},{"Viscous Fallout",7079},{"Electrocutioner 6000",6235},{"Crowd Pummeler 9-60",6229},{"Mekgineer Thermaplugg",7800},{"Dark Iron Ambassador",6228,O}},
    [47]={{"Roogug",6168},{"Aggem Thorncurse",4424},{"Death Speaker Jargba",4428},{"Overlord Ramtusk",4420},{"Agathelos the Raging",4422},{"Charlga Razorflank",4421},
        {"Blind Hunter",4425,O},{"Earthcaller Halmgar",4842,O}},
    [129]={{"Tuten'kash",7355},{"Mordresh Fire Eye",7357},{"Glutton",8567},{"Amnennar the Coldbringer",7358},{"Plaguemaw the Rotting",7356,O},{"Ragglesnout",7354,O}},
    [70]={{"Revelosh",6910},{"Ironaya",7228},{"Obsidian Sentinel",7023},{"Ancient Stone Keeper",7206},{"Galgann Firehammer",7291},{"Grimlok",4854},{"Archaedas",2748}},
}
-- Dungeons with several wings: how many bosses in the lists above belong to each.
-- Rare and summoned bosses only show on the side they belong to.
local rareSide={skul="living",["postmaster malown"]="living",["ezra grimm"]="living",
    ["crimson hammersmith"]="living",stonespine="undead",["black guard swordsmith"]="undead"}
local wings={[229]={{"lbrs",9},{"ubrs",8}},[329]={{"living",6},{"undead",6}},[429]={{"dme",5},{"dmw",7},{"dmn",7}},
    [189]={{"smgy",5},{"smlib",2},{"smarm",1},{"smcath",3}}}
-- The game calls one fight by another name than the boss has.
local alias={infurnus="magmatus"}
local function norm(s) s=s:lower():gsub("[^%w%s]",""):gsub("%s+"," ");return alias[s] or s end
-- Encounters can use a shorter name, such as Kirtonos, and stored route labels
-- are cut off after 24 characters.
local function same(a,b)
    a,b=norm(a),norm(b)
    if a==b then return true end
    local n=min(#a,#b)
    return n>=4 and a:sub(1,n)==b:sub(1,n)
end
-- The creature behind a boss of a dungeon that fills its list from your own runs. The
-- game does not tell it inside a dungeon, so without these there is only his initials.
T.faces={["saltspine"]=260322,["shadetooth"]=260325,["relic guardian"]=260326,
    ["atrexis the grave knight"]=247126,["arcane anomaly"]=245999,["fel ancient"]=246003,["unstable sentinel"]=246017,["mana devourer"]=246008,["shade of the archmage"]=246020,["arcanic enigma"]=246016,["lyn the ignored"]=247032,
    ["faldrim anvilmar"]=261306,["plunder"]=261311,["durgen dirgehammer"]=261319,
    ["the baron"]=250660,["witherfang"]=250483,["viktor the vile"]=256035,["the abandoned"]=250631,["bjork"]=256097,["rathmael"]=250657,
    ["interrogator vishas"]=3983,["bloodmage thalnos"]=4543,["azshir the sleepless"]=6490,["fallen champion"]=6488,["ironspine"]=6489,["houndmaster loksey"]=3974,["arcanist doan"]=6487,["herod"]=3975,
    ["high inquisitor fairbanks"]=4542,["scarlet commander mograine"]=3976,["high inquisitor whitemane"]=3977,
    ["zulalai"]=258905,["vartaka"]=258924,["captain dreadrise"]=260042,["minloth the serpent"]=260274,["gill"]=264177,["umbra"]=264172,
    ["slavecrusher grox"]=258966,["twilight commander zarmok"]=258972,["war handler ashka"]=259281,["nargurk"]=258964,["overlord mugg"]=258968,["bossman toof"]=264773,["kroog"]=262716,
    ["overseer wrex"]=255391,["the questioner"]=256236,["tidemistress cazass"]=255997,["katerina the cleaner"]=257016,["blazeroar"]=255702,
    ["theldren"]=16059,["ring of law"]=9027,["the vault"]=9476,["mor grayhoof"]=16080,["isalien"]=16097,["panzor the invincible"]=8923,["king op"]=261993}
-- Rares by the game's own marking: inside a dungeon that can be read, a name cannot.
T.rares={["jed runewatcher"]=1,["bruegal ironknuckle"]=1,skul=1,stonespine=1,["hearthsinger forresten"]=1,dustwraith=1,zerillis=1,["sandarr dunereaver"]=1,
    ["meshlok the harvester"]=1,tsuzee=1,["miner johnson"]=1,["deathsworn captain"]=1,["dark iron ambassador"]=1,["blind hunter"]=1,["earthcaller halmgar"]=1,
    ragglesnout=1,["deviate faerie dragon"]=1,["panzor the invincible"]=1,ironspine=1,["azshir the sleepless"]=1,["fallen champion"]=1}
-- The game reports the other bosses when they die. These it never does.
T.silent={["solakar flamewreath"]=1,["goraluk anvilcrack"]=1,["postmaster malown"]=1,["death knight darkreaver"]=1,["chorush the observer"]=1}
T.reported={skul=1,stonespine=1,["hearthsinger forresten"]=1}
local lists={}
local function info() ForeverQOLDB.bossInfo=type(ForeverQOLDB.bossInfo)=="table" and ForeverQOLDB.bossInfo or {};return ForeverQOLDB.bossInfo end
-- Places from the game's own combat log, for a boss that was killed while the
-- recorder had no position. Used once a recording passes that spot.
local spots={[289]={["kirtonos the herald"]={x=301,y=95,z=104},kormok={x=-30,y=129,z=83.3},["death knight darkreaver"]={x=140,y=168,z=94}},
    [329]={skul={x=3482,y=-3318,z=131},stonespine={x=4005,y=-3590,z=129},["ezra grimm"]={x=3484,y=-3306,z=131},["postmaster malown"]={x=3698,y=-3391,z=132},
        ["crimson hammersmith"]={x=3578,y=-3000,z=125},["black guard swordsmith"]={x=3829,y=-3691,z=143}},
    [229]={["goraluk anvilcrack"]={x=133,y=-261,z=91.3},["jed runewatcher"]={x=133,y=-309,z=72}},
    [209]={gahzrilla={x=1681,y=1206,z=10}},
    [33]={["deathsworn captain"]={x=-207,y=2112,z=97.5}},
    [429]={["chorush the observer"]={x=828,y=487,z=37}},
    [34]={["bruegal ironknuckle"]={x=157,y=-45,z=-35}}}
-- Bosses that stand in another cell every time. The arrow leads to the place with
-- all of those cells in reach, and a click on the portrait finds the boss.
-- Bosses that are up in one of a few places, when they are up at all. The arrow goes past
-- them one by one, the nearest first.
local places={[329]={["hearthsinger forresten"]={{x=3679,y=-3512,z=135.5},{x=3689.5,y=-3365,z=128.5}}}}
local roams={[34]={["targorr the dread"]={x=130,y=0,z=-25.8},["dextren ward"]={x=152,y=106,z=-35.4}}}
-- What a boss needs before he can be fought, shown under the arrow.
local needs={[429]={["immolthar"]="All 5 crystals must be off",
        ["guard slipkik"]="Door key is in Fengus's chest",["captain kromcrush"]="Guard Mol'dar has the door key"},
    [229]={["pyroguard emberseer"]="Door opens after all 7 side rooms"},
    [230]={magmus="Light both braziers to open the door"},
    [33]={["wolf master nandos"]="The 4 Voidwalkers open the door"},
    [109]={["shade of eranikus"]="Dragonkin left alive join his fight"},
    [209]={["nekrum gutchewer"]="Free the prisoners, then hold the stairs",["chief ukorz sandscalp"]="Ask Weegli to blow up the door",["gahzrilla"]="Needs the Mallet of Zul'Farrak"}}
-- Two that are one fight: the game only names the first.
local pairsUp={[109]={hazzas="Morphaz"},[189]={["scarlet commander mograine"]="High Inquisitor Whitemane"}}
local onArrival={[429]={["guard slipkik"]="Shift+right-click to skip it",["captain kromcrush"]="Shift+right-click to skip it"},
    [33]={["deathsworn captain"]="Patrols this roof, if he is up",["shadow charger"]="Kill the horses, they drop bags"},
    [229]={["pyroguard emberseer"]="Kill the Incarcerators to free him"}}
-- Entrances of wings without a ready-made route, for the way out.
local exits={[36]={{x=-109,y=-1005,z=35.7}},[429]={{x=193,y=-242,z=-28}},[3001]={{x=-6053,y=-1673,z=13}}}
-- Places the arrow can lead to that are no boss: the way out, and Vaelan, who
-- takes the Seal of Ascension quests in Lower Blackrock Spire.
local function quest(fn,q) return C_QuestLog and read(C_QuestLog[fn],q)==true end
-- done: has the key. ready: something to hand in. busy: still collecting. none: not started.
local function seal()
    if quest("IsQuestFlaggedCompleted",4743) then return "done" end
    for _,q in ipairs({4743,4742}) do
        if quest("IsOnQuest",q) then return (quest("ReadyForTurnIn",q) or quest("IsComplete",q)) and "ready" or "busy",q end
    end
    return "none"
end
local vaelan={key="vaelan",name="Vaelan",stop=true,here="Talk to the Scarshield Infiltrator",spot={x=57.1,y=-399.7,z=43.6}}
local wayOut={key="way out",name="Exit",label="Find exit",stop=true,here="The exit is right here"}
-- The last two of the five crystals that shield Immol'thar are off the way to
-- him, one on each side. The other three are passed anyway.
local crystals={
    -- The Deadmines: the powder from the side cave fires the cannon that opens the iron
    -- door. past: who walks on past here has dealt with it, one way or another: someone
    -- else took the powder, or a Rogue picks the lock. item: looted by anyone, so done.
    [36]={
    {key="gunpowder",name="Gunpowder",stop=true,boss="mr smite",item=5397,past=-636,here="Loot the small powder barrel",rogue="Loot it, or the Rogue picks the iron door",spot={x=-107.5,y=-617,z=13.9}},
    {key="defias cannon",name="Defias Cannon",stop=true,boss="mr smite",past=-667,here="Fire it at the iron door",rogue="Fire it, or the Rogue picks the door",spot={x=-106.5,y=-653,z=7.9}}},
    -- Shadowfang Keep: the prisoner unlocks the door to the courtyard. Alliance and Horde each
    -- have their own. talk: done once you chose his line. horde: the one for that side.
    [33]={
    {key="prisoner",name="Ashcrombe",horde="Adamant",stop=true,boss="razorclaw the butcher",early="shadow charger",last="rethilgore",reach=9,talk=true,through={-236,-190,2184,2245},here="Pull the lever by his cell and talk to him",spot={x=-239,y=2122,z=78.3}}},
    -- The Hall of Thanes: the lever behind the last boss opens the two doors on the straight
    -- way out. last: of use once this boss is dead. cue: what the game says when it is pulled.
    -- through: who stands here has come through such a door.
    [3065]={
    {key="lever",name="Lever",stop=true,boss="way out",last="durgen dirgehammer",reach=9,cue="heavy metal grinding",through={90,126,-7,7},here="Pull it, it opens the way out",spot={x=387,y=11,z=500.2}}},
    [429]={
    {key="crystal north",name="North crystal",stop=true,boss="immolthar",here="Kill every elemental around it",spot={x=95.5,y=706,z=-25}},
    {key="crystal south",name="South crystal",stop=true,boss="immolthar",here="Kill every elemental around it",spot={x=-170.5,y=704.5,z=-24.8}}},
    -- Stratholme: the acolytes in the ziggurat behind each of these three keep the gate
    -- to Ramstein shut. after: the boss that stands in front of it.
    [329]={
    {key="tower nerubenkan",name="Nerub'enkan's ziggurat",stop=true,after="nerubenkan",gate="ramstein the gorger",here="Kill the 5 acolytes inside",spot={x=3840.5,y=-3491,z=137.6}},
    {key="tower anastari",name="Anastari's ziggurat",stop=true,after="baroness anastari",gate="ramstein the gorger",here="Kill the 5 acolytes inside",spot={x=3847.5,y=-3756.8,z=143.4}},
    {key="tower maleki",name="Maleki's ziggurat",stop=true,after="maleki the pallid",gate="ramstein the gorger",here="Kill the 5 acolytes inside",spot={x=4063.5,y=-3673.5,z=130}}}}
-- Where running out is the slow way: leaving the party puts you outside after a minute.
local quicker={[109]={way="Quicker: leave the party or hearthstone",done="Done: leave the party or hearth"}}
quicker[2974]={way=quicker[109].way,done=quicker[109].done,none="No way up known: leave the party or hearth"}
quicker[230]=quicker[2974]
-- Here the last cliff is the way out: whoever jumps lands outside.
quicker[3001]={way="Jump off the cliff, it takes you outside",done="Done: Find exit leads to the cliff",here="Jump off the cliff here"}
-- Drops that end in water, by the edge to jump from.
-- Nearly everyone runs out here, the exit is right behind the last boss. So the arrow goes
-- on to it without being asked.
local runOut={[36]=true,[3065]=true,[33]=true}
local lakes={[2974]={{x=3469.6,y=3192.5},{x=3416,y=2934.5}}}
function T.stops(id)
    wayOut.needs=quicker[id] and quicker[id].way or nil
    wayOut.here=quicker[id] and quicker[id].here or "The exit is right here"
    if id==229 and seal()~="done" then return {vaelan,wayOut} end
    return {wayOut}
end
-- A dungeon without a list of its own starts from the bosses in the gold log.
local function import(id)
    local all=info()
    if all[id] then return end
    all[id]={}
    local best,count
    local chars=ForeverQOLDB.goldLedger and ForeverQOLDB.goldLedger.characters
    for _,who in pairs(type(chars)=="table" and chars or {}) do
        for _,r in ipairs(type(who.farming)=="table" and who.farming.runs or {}) do
            if r.map==id and type(r.bosses)=="table" then
                local list={}
                for _,k in pairs(r.bosses) do if text(k.name) then list[#list+1]=k end end
                if #list>(count or 0) then best,count=list,#list end
            end
        end
    end
    if not best then return end
    table.sort(best,function(a,b) return (a.seconds or 0)<(b.seconds or 0) end)
    for i=1,math.min(#best,24) do all[id][i]={name=best[i].name} end
end
function T.list(id)
    if not id then return end
    if not bosses[id] then
        if not ForeverQOLDB or not ns.RouteBook.known(id) then return end
        bosses[id]={}
        import(id)
    end
    if not lists[id] then
        local out={}
        for _,b in ipairs(bosses[id]) do out[#out+1]={name=b[1],npc=b[2],optional=b[3],key=norm(b[1])} end
        if id==329 then for _,b in ipairs(out) do b.wing=rareSide[b.key] end end
        local at=0
        for _,w in ipairs(wings[id] or {}) do
            for i=at+1,at+w[2] do if out[i] then out[i].wing=w[1] end end
            at=at+w[2]
        end
        -- In a dungeon with a list, a boss that only turned up in a run is summoned
        -- or rare. It must not pull the arrow back once the others are dead.
        local extra=#out>0 or nil
        for _,b in ipairs(info()[id] or {}) do
            local have
            for _,o in ipairs(out) do if same(o.name,b.name) then have=true;o.npc=o.npc or b.npc;break end end
            if not have then out[#out+1]={name=b.name,npc=b.npc,optional=extra,key=norm(b.name),learned=b} end
        end
        for _,b in ipairs(out) do b.npc=b.npc or T.faces[b.key];b.rare=T.rares[b.key]~=nil;b.silent=T.silent[b.key]~=nil or b.optional=="herd" or b.rare and not T.reported[b.key];b.spot=spots[id] and spots[id][b.key];b.roam=roams[id] and roams[id][b.key];b.needs=needs[id] and needs[id][b.key];b.here=onArrival[id] and onArrival[id][b.key]
            b.places=places[id] and places[id][b.key];b.with=pairsUp[id] and pairsUp[id][b.key]
            if b.places then b.spot,b.here=b.places[1],"In a house here, if he is up" end
        end
        lists[id]=out
    end
    return lists[id]
end
-- Only the wing you are in, once the game has told which one that is.
local function here(b,wing)
    return not wing or not b.wing or b.wing==wing
end
function T.shown(id)
    local wing,out=ns.RouteBook.wing(),{}
    for _,b in ipairs(T.list(id) or {}) do if here(b,wing) then out[#out+1]=b end end
    return out
end
local function find(id,name)
    for _,b in ipairs(T.list(id) or {}) do if same(b.name,name) then return b end end
end
-- New dungeons fill their list from the encounters themselves.
-- The creature behind a boss that is listed without one, for his portrait.
local function face(id,b,npc)
    b.npc=npc;T.dirty=true
    local all,entry=info(),b.learned
    all[id]=all[id] or {}
    for _,v in ipairs(all[id]) do if same(v.name,b.name) then entry=v end end
    if not entry then
        if #all[id]>=24 then return end
        entry={name=b.name};table.insert(all[id],entry)
    end
    entry.npc=npc
end
local function learn(id,name)
    if not T.list(id) then return end
    local b=find(id,name)
    if not b then
        local all=info()
        all[id]=all[id] or {}
        if #all[id]>=24 then return end
        local entry={name=name}
        table.insert(all[id],entry)
        b={name=name,key=norm(name),learned=entry};b.npc=T.faces[b.key]
        table.insert(T.list(id),b)
        T.dirty=true
    end
    if not b.npc then
        for _,unit in ipairs({"boss1","target"}) do
            local who,guid=text(read(UnitName,unit)),text(read(UnitGUID,unit))
            local npc=guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
            if npc and who and (same(who,name) or unit=="boss1") then face(id,b,npc);break end
        end
    end
    return b
end
-- A dungeon can have a skip run: fewer bosses, over a short cut that not every group
-- can take. It is a mode of its own, so the normal route never leads there.
local function skipLine(id)
    local made=ns.RoutePaths and ns.RoutePaths[id]
    while made do
        local s=made.skip
        if s then
            if not s.on then
                s.on,s.notes={},{}
                for _,name in ipairs(s.bosses) do s.on[norm(name)]=true end
                for name,note in pairs(s.here or {}) do s.notes[norm(name)]=note end
                s.open={}
                for name in pairs(s.free or {}) do s.open[norm(name)]=true end
            end
            return s
        end
        made=made.more
    end
end
-- The skip run in use here, or nothing.
function T.skipRun(id)
    local on=ForeverQOLDB and ForeverQOLDB.skipRuns
    return type(on)=="table" and on[id]==true and skipLine(id) or nil
end
-- The short cut in use: that of the skip run, or for an arrow straight to its last boss
-- with a Hunter in the group.
function T.shortcut(id)
    return T.skipRun(id) or T.on and T.manual and T.ledge and skipLine(id) or nil
end
local function skips(id)
    ForeverQOLDB.bossRoute=type(ForeverQOLDB.bossRoute)=="table" and ForeverQOLDB.bossRoute or {}
    ForeverQOLDB.bossRoute[id]=ForeverQOLDB.bossRoute[id] or {}
    return ForeverQOLDB.bossRoute[id]
end
function T.onRoute(id,b)
    local s=T.skipRun(id)
    if s and b.wing==s.wing then
        local v=skips(id.."skip")[b.key]
        if v~=nil then return v end
        -- An optional boss you put on the full route is wanted here too.
        if (s.whole or s.keep) and b.optional and skips(id)[b.key]==true then return true end
        return s.on[b.key]==true
    end
    local v=skips(id)[b.key]
    if v~=nil then return v end
    -- Elites: on the way of whoever can take them.
    if b.optional=="herd" then local level=read(UnitLevel,"player");return type(level)=="number" and level>=20 end
    return not b.optional
end
function T.toggle(id,b)
    local s=T.skipRun(id)
    skips(s and b.wing==s.wing and id.."skip" or id)[b.key]=not T.onRoute(id,b)
    T.dirty,T.replan=true,true
end
-- Kills come from the gold log, which survives a reload, and from this visit.
local killed,killedRun={},nil
-- Rare and optional bosses noticed alive on this run.
local seen={}
local function run()
    local F=ForeverQOLFarming
    return F and F.activeRun and F.activeRun() or nil
end
function T.dead(id,b)
    -- Vaelan is done once he has taken or given the quest.
    if b.boss or b.after then
        -- Kept with the run, so a /reload does not send you back.
        local r=run()
        if r and r.map==id and type(r.cleared)=="table" and r.cleared[b.key]==true then return true end
        return killed[b.key]==true and (not r or r.uid==killedRun)
    end
    if b.stop then return b==vaelan and b.was~=nil and b.was~="busy" and seal()~=b.was end
    local r=run()
    if r and r.map==id then
        if r.uid~=killedRun then killedRun,killed,seen=r.uid,{},{};T.rareIs=nil end
        for _,kill in pairs(r.bosses or {}) do if text(kill.name) and (same(kill.name,b.name) or b.with and same(kill.name,b.with)) then return true end end
    end
    return killed[b.key]==true or r and r.map==id and type(r.found)=="table" and r.found[b.key]==true or false
end
-- Some bosses, such as Solakar Flamewreath, die without the game saying so. Then the
-- body tells, as long as someone in the group still has it targeted.
-- Which rare this is: the one that belongs here, or the only one it can be.
function T.whichRare(id)
    -- Found with a click on his own portrait: then the game looked for that name only.
    local a=T.asked
    local b=a and a.boss and a.boss.rare and not a.was and GetTime()-a.at<.6 and a.boss or T.rareIs
    if b and not T.dead(id,b) then return b end
    local f,one,n,best,near=T.lastFix,nil,0,nil,nil
    for _,b in ipairs(T.shown(id)) do
        if b.rare and not T.dead(id,b) then
            local p=b.spot
            if p and f then
                for _,q in ipairs(b.places or {p}) do
                    local d=(q.x-f.x)^2+(q.y-f.y)^2
                    if d<4900 and (not near or d<near) then best,near=b,d end
                end
            else one,n=b,n+1 end
        end
    end
    return best or n==1 and one or nil
end
function T.isRare(unit)
    local kind=text(read(UnitClassification,unit))
    return (kind=="rare" or kind=="rareelite") and read(UnitPlayerControlled,unit)~=true
end
local watch={"target","mouseover","focus"}
for i=1,4 do watch[#watch+1]="party"..i.."target" end
for i=1,15 do watch[#watch+1]="raid"..i.."target" end
local watchAt=0
local function bodies(id)
    local now=GetTime()
    if now<watchAt then return end
    watchAt=now+.4
    for _,unit in ipairs(watch) do
        if read(UnitIsDead,unit)==true then
            local who,guid=text(read(UnitName,unit)),text(read(UnitGUID,unit))
            local npc=guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
            local rare=not npc and not who and T.isRare(unit) and T.whichRare(id) or nil
            for _,b in ipairs((npc or who or rare) and T.list(id) or {}) do
                -- By its creature ID where there is one: a player can carry any name.
                local it=b==rare or b.npc and npc and npc==b.npc or not guid and who and norm(who)==norm(b.name)
                if it and not T.dead(id,b) then
                    killed[b.key]=true
                    -- In the run itself, so a reload does not forget it.
                    local r=run()
                    if r and r.map==id then r.found=type(r.found)=="table" and r.found or {};r.found[b.key]=true end
                    T.dirty,T.replan=true,T.on
                end
            end
        end
    end
end
local map,mapID,mapSize,mapLive,mapAt,mapBuilt
-- Joining all recordings takes longer than the game allows in one go, above all
-- in combat. The work is spread over many frames; the old map serves meanwhile.
local job
local worker=CreateFrame("Frame")
worker:Hide()
local clock=debugprofilestop or function() return GetTime()*1000 end
local until_=0
local steps=0
local function pause()
    steps=steps+1
    if steps%8==0 and (clock()>=until_ or steps>=4000) then coroutine.yield() end
end
local function join(id,paths)
    local floors=ns.RoutePaths and ns.RoutePaths[id] and function(x,y) return ns.RouteGraph.floors(id,x,y) end
    local g=ns.RouteGraph.build(paths,pause,floors)
    g.at={}
    for _,s in ipairs(g.stops) do
        local b=find(id,s.label)
        if b then
            local old=g.at[b.key]
            -- Prefer a measured spot, then the newest recording.
            if not old or (old.gap and not s.gap) or (old.index<s.index and (old.gap or not s.gap)) then g.at[b.key]=s end
            s.boss=b
        end
    end
    for _,b in ipairs(T.list(id) or {}) do
        -- Where such a boss died last time says nothing about today.
        if b.roam then
            local best,near
            for _,q in ipairs(g.nodes) do
                local d=(q.x-b.roam.x)^2+(q.y-b.roam.y)^2+4*(q.z-b.roam.z)^2
                if d<64 and (not near or d<near) then best,near=q,d end
            end
            if best then g.at[b.key]={label=b.name,node=best,boss=b,index=best.run.index} end
            pause()
        end
        if b.spot and not g.at[b.key] then
            local best,near
            for _,q in ipairs(g.nodes) do
                local d=(q.x-b.spot.x)^2+(q.y-b.spot.y)^2+(q.z-b.spot.z)^2
                if d<144 and (not near or d<near) then best,near=q,d end
            end
            if best then
                local s={label=b.name,node=best,boss=b,index=best.run.index}
                g.stops[#g.stops+1]=s;g.at[b.key]=s
                table.insert(best.run.stops,best)
                table.sort(best.run.stops,function(u,v) return u.at<v.at end)
            end
            pause()
        end
    end
    -- The places that are no boss, as the nearest spots on the map.
    g.ways={}
    local function way(b,p,reach)
        local best,near
        for _,q in ipairs(g.nodes) do
            local d=(q.x-p.x)^2+(q.y-p.y)^2+4*(q.z-p.z)^2
            if d<reach*reach and (not near or d<near) then best,near=q,d end
        end
        if best then g.ways[b.key]=g.ways[b.key] or {};table.insert(g.ways[b.key],best) end
        pause()
    end
    if id==229 then way(vaelan,vaelan.spot,12) end
    for _,c in ipairs(crystals[id] or {}) do way(c,c.spot,12) end
    for _,b in ipairs(T.list(id) or {}) do
        for i,p in ipairs(b.places or {}) do way({key=b.key..i},p,14) end
    end
    local made=ns.RoutePaths and ns.RoutePaths[id]
    if made then
        while made do way(wayOut,made[1],12);made=made.more end
        for _,p in ipairs(exits[id] or {}) do way(wayOut,p,12) end
    else
        -- A recording can start halfway, after a reload. Two that start at the same
        -- spot are the entrance.
        local starts={}
        for _,p in ipairs(paths) do if p[1] and p[1].label=="Start" then starts[#starts+1]=p[1] end end
        for i,p in ipairs(starts) do
            for k=1,i-1 do
                local o=starts[k]
                if (p.x-o.x)^2+(p.y-o.y)^2<900 and abs(p.z-o.z)<8 then way(wayOut,p,12);break end
            end
        end
    end
    return g
end
worker:SetScript("OnUpdate",function()
    if not job then worker:Hide();return end
    steps,until_=0,clock()+(InCombatLockdown() and 2 or 4)
    local ok,out=coroutine.resume(job.run)
    if ok and coroutine.status(job.run)~="dead" then return end
    local done=job
    job=nil
    worker:Hide()
    mapAt=GetTime()
    if ok then
        map,mapID,mapSize,mapLive,mapBuilt=out,done.id,done.size,done.live,mapAt
        T.dirty=true
        if T.on and not T.target() then T.replan=true end
    else
        -- Try again later, and let the error show once.
        mapAt=mapAt+40
        error(out,0)
    end
end)
-- Recordings without the ground that only the skip run uses. That one is ready-made.
local function apartFrom(paths,z)
    local out={}
    for i,p in ipairs(paths) do
        local q=p
        if z and not p.sure then
            local cut
            q={}
            for _,a in ipairs(p) do
                if a.x>z[1] and a.x<z[2] and a.y>z[3] and a.y<z[4] and a.z>z[5] then cut=true
                else q[#q+1]=cut and {x=a.x,y=a.y,z=a.z,label=a.label,gap=true} or a;cut=nil end
            end
        end
        out[i]=q
        pause()
    end
    return out
end
-- Recordings without the steps through this box. What lies on both sides is no longer joined.
local function parted(paths,z)
    local out={}
    local function inside(a,b)
        for i=0,8 do
            local t=i/8
            local x,y=a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t
            if x>z[1] and x<z[2] and y>z[3] and y<z[4] and a.z+(b.z-a.z)*t>z[5] then return true end
        end
    end
    for _,p in ipairs(paths) do
        local cuts={}
        if not p.sure then
            for i=2,#p do if inside(p[i-1],p[i]) then cuts[#cuts+1]=i end;if i%16==0 then pause() end end
        end
        if not cuts[1] then out[#out+1]=p
        else
            cuts[#cuts+1]=#p+1
            local from=1
            for _,i in ipairs(cuts) do
                if i-from>1 then
                    local q={name=p.name}
                    for k=from,i-1 do q[#q+1]=p[k] end
                    out[#out+1]=q
                end
                from=i
            end
        end
    end
    return out
end
-- The map of this dungeon, or nothing while the first one is being made.
-- Doors that are shut until a lever is pulled: nothing leads through them before that.
local doors={[3065]={lever="lever",{-4,30,-9,9,480},{90,126,-9,9,480}}}
local function shut(id)
    local d=doors[id]
    for _,c in ipairs(d and crystals[id] or {}) do if c.key==d.lever and not T.dead(id,c) then return d end end
end
local mapCut,mapShut
local function graph(id)
    local now=GetTime()
    local cut,closed=T.shortcut(id),shut(id)
    -- Another set of ways: make the map anew.
    if mapCut~=cut or mapShut~=closed then mapCut,mapShut=cut,closed;map,mapID,mapAt,job=nil,nil,nil,nil end
    local have=mapID==id and map or nil
    if job and job.id==id or mapAt and mapAt>now or have and now-mapAt<20 then return have end
    local paths,current=ns.RouteBook.recordings(id)
    local size,live=0,current and #current or 0
    for _,p in ipairs(paths) do if p~=current then size=size+#p+1 end end
    mapAt=now
    -- The recording in progress keeps growing, so join it in now and then only.
    if have and mapSize==size and (live-mapLive<40 and live>=mapLive or now-mapBuilt<60) then return have end
    local s,skipping=skipLine(id),cut
    job={id=id,size=size,live=live,run=coroutine.create(function()
        if s then paths=apartFrom(paths,s.zone) end
        if closed then
            local open={}
            for _,p in ipairs(paths) do if not p.door then open[#open+1]=p end end
            paths=open
            for _,z in ipairs(closed) do paths=parted(paths,z) end
        end
        if s and s.split then paths=parted(paths,s.split) end
        if skipping and skipping.whole then
            -- It has the whole run, so the normal line stays out.
            local base,rest={},{}
            local made=ns.RoutePaths[id]
            while made do base[made]=true;for _,l in ipairs(made.links) do base[l]=true end;made=made.more end
            for _,p in ipairs(paths) do if not base[p] then rest[#rest+1]=p end end
            paths=rest
        end
        if skipping then
            for _,link in ipairs(skipping.links) do paths[#paths+1]=link end
            paths[#paths+1]=skipping
        end
        return join(id,paths)
    end)}
    worker:Show()
    return have
end
function T.setSkip(id,on)
    if not skipLine(id) or (T.skipRun(id)~=nil)==(on==true) then return end
    if type(ForeverQOLDB.skipRuns)~="table" then ForeverQOLDB.skipRuns={} end
    ForeverQOLDB.skipRuns[id]=on and true or nil
    -- Another set of ways: make the map anew.
    map,mapID,mapAt,job=nil,nil,nil,nil
    T.manual=nil
    T.dirty,T.replan=true,true
end
-- What each recording knows. A recording only grows, so look at new points only.
local known,knownAt={},0
local looked=setmetatable({},{__mode="k"})
function T.located(id,b)
    local now=GetTime()
    if known.id~=id or now-knownAt>5 then
        known,knownAt={id=id},now
        local list=T.list(id) or {}
        for _,p in ipairs(ns.RouteBook.recordings(id)) do
            local l=looked[p]
            if not l or l.n>#p or l.bosses~=#list or l.last~=(p[l.n] and p[l.n].label) then l={n=0,keys={},bosses=#list};looked[p]=l end
            for i=l.n+1,#p do
                local q=p[i]
                if q.label and q.label~="Start" then local w=find(id,q.label);if w then l.keys[w.key]=true end end
                for _,w in ipairs(list) do
                    if w.spot and not l.keys[w.key] and (q.x-w.spot.x)^2+(q.y-w.spot.y)^2+(q.z-w.spot.z)^2<144 then l.keys[w.key]=true end
                end
            end
            l.n,l.last=#p,p[#p] and p[#p].label
            for k in pairs(l.keys) do known[k]=true end
        end
    end
    return known[b.key]==true
end
-- Boss order of the default route: the fullest recording near the player, with
-- bosses that only other recordings of the same wing know put in between.
function T.order(id,f)
    local g=graph(id)
    if not g then return {} end
    local best,score
    for _,r in ipairs(g.runs) do
        r.bosses={}
        local seen={}
        for _,q in ipairs(r.stops) do
            for _,s in ipairs(g.stops) do
                if s.node==q and s.boss and not seen[s.boss.key] then seen[s.boss.key]=true;r.bosses[#r.bosses+1]=s.boss end
            end
        end
        r.seen=seen
        -- A route through the other wing is no use here.
        local n=0
        local w=ns.RouteBook.wing()
        for _,b in ipairs(r.bosses) do if not w or b.wing==w then n=n+1 end end
        if f and n>0 then
            local close=math.huge
            for _,q in ipairs(g.nodes) do if q.run==r then close=min(close,(q.x-f.x)^2+(q.y-f.y)^2) end end
            if close>60^2 then n=n-100 end
        end
        if n~=0 and (not score or n>score) then best,score=r,n end
    end
    if not best then return {} end
    local out,have={},{}
    for _,b in ipairs(best.bosses) do out[#out+1]=b;have[b.key]=true end
    local changed=true
    while changed do
        changed=false
        for _,r in ipairs(g.runs) do
            local shares,missing
            for _,b in ipairs(r.bosses) do if have[b.key] then shares=true else missing=true end end
            if shares and missing then
                local at=0
                for _,b in ipairs(r.bosses) do
                    if have[b.key] then for i,o in ipairs(out) do if o==b then at=i end end
                    else at=at+1;table.insert(out,at,b);have[b.key]=true;changed=true end
                end
            end
        end
    end
    -- Forresten is next to the service entrance: from there he comes before the others.
    if ns.RouteBook.wing()=="undead" then
        for _,b in ipairs(T.list(id)) do
            if b.places then
                for i,o in ipairs(out) do if o==b then table.remove(out,i);break end end
                table.insert(out,1,b)
            end
        end
    end
    return out
end
local function apart(c,f) return sqrt((c.spot.x-f.x)^2+(c.spot.y-f.y)^2),abs(c.spot.z-f.z) end
-- The crystal to clear before this boss: the one you are at, or the first left.
local function crystal(id,b,f)
    local first
    for _,c in ipairs(crystals[id] or {}) do
        if (c.boss==b.key or c.early==b.key) and not T.dead(id,c) then
            if c.horde and read(UnitFactionGroup,"player")=="Horde" then c.name=c.horde end
            if apart(c,f)<40 then return c end
            first=first or c
        end
    end
    return first
end
local function clear(id,c)
    local r=run()
    if r and r.map==id and r.uid~=killedRun then killedRun,killed,seen=r.uid,{},{};T.rareIs=nil end
    c.near,killed[c.key]=nil,true
    if r and r.map==id then
        r.cleared=type(r.cleared)=="table" and r.cleared or {};r.cleared[c.key]=true
    end
    T.replan,T.dirty=true,true
end
-- The ziggurat to clear now: the nearest one whose boss is dead, until the gate is open.
local function tower(id,f)
    local best,near
    for _,c in ipairs(crystals[id] or {}) do
        if c.after and not T.dead(id,c) then
            local dead,open
            for _,b in ipairs(T.list(id)) do
                if b.key==c.after then dead=T.dead(id,b) elseif b.key==c.gate then open=T.dead(id,b) end
            end
            local d=dead and not open and apart(c,f)
            if d and (not near or d<near) then best,near=c,d end
        end
    end
    return best
end
-- A crystal counts as off once you were at it and walked on, alive and out of combat.
-- The same goes for a ziggurat.
local function visit(id,f)
    local r=crystals[id] and run()
    for _,c in ipairs(crystals[id] or {}) do
        -- Having been there counts for this run only.
        if c.run~=(r and r.uid) then c.run,c.near=r and r.uid,nil end
        if read(UnitIsDeadOrGhost,"player") then c.near=nil
        else
            local d,up=apart(c,f)
            local count=c.item and C_Item and C_Item.GetItemCount and read(C_Item.GetItemCount,c.item)
            if (c.past and f.y<c.past or type(count)=="number" and count>0) and not T.dead(id,c) then clear(id,c)
            elseif c.through and f.x>c.through[1] and f.x<c.through[2] and f.y>c.through[3] and f.y<c.through[4] and not T.dead(id,c) then clear(id,c)
            elseif d<(c.reach or 16) and up<8 and (not c.last or T.dead(id,{key=c.last,name=c.last})) then c.near=true
            elseif d>(c.reach and c.reach+8 or 32) and c.near and not InCombatLockdown() then
                clear(id,c)
            end
        end
    end
end
-- The powder in the bags of someone else counts as well: the chat tells who loots it.
local looted=CreateFrame("Frame")
looted:RegisterEvent("CHAT_MSG_LOOT")
looted:SetScript("OnEvent",function(_,_,said)
    local id=ns.RouteBook.here()
    said=crystals[id or 0] and text(said)
    if not said then return end
    for _,c in ipairs(crystals[id]) do
        if c.item and said:find("item:"..c.item..":",1,true) and not T.dead(id,c) then clear(id,c) end
    end
end)
-- You chose the line that makes the prisoner open the door, by hand or automatically.
function T.talked()
    local id=ns.RouteBook.here()
    for _,c in ipairs(crystals[id or 0] or {}) do
        if c.talk and c.near and not T.dead(id,c) then clear(id,c) end
    end
end
if C_GossipInfo and C_GossipInfo.SelectOption and hooksecurefunc then pcall(hooksecurefunc,C_GossipInfo,"SelectOption",function() T.talked() end) end
-- By hand: the lever is pulled already, or he does not want it.
function T.pastLever(id)
    local c=T.target()
    if c and c.boss=="way out" and not T.dead(id,c) then clear(id,c);return true end
end
-- Another wing has other bosses, and its own first one.
local function side(f)
    ns.RouteBook.at(f)
    local w=ns.RouteBook.wing()
    if w~=T.wing then T.wing=w;T.dirty,T.replan=true,true end
end
-- Also without the arrow, for whoever switches it on later in the run.
function T.near(f)
    local id=ns.RouteBook.here()
    if id then side(f);visit(id,f) end
end
-- The crystal in a ziggurat breaks with the last acolyte, and the whole dungeon hears it.
local yell=CreateFrame("Frame")
yell:RegisterEvent("CHAT_MSG_MONSTER_YELL")
-- What the game itself says, in whatever kind of message. Not what players write.
local told=CreateFrame("Frame")
for _,e in ipairs({"MONSTER_EMOTE","MONSTER_SAY","MONSTER_YELL","MONSTER_PARTY","MONSTER_WHISPER","RAID_BOSS_EMOTE","RAID_BOSS_WHISPER","SYSTEM",
    "BG_SYSTEM_NEUTRAL","BG_SYSTEM_ALLIANCE","BG_SYSTEM_HORDE","TEXT_EMOTE","EMOTE","OPENING","IGNORED","COMBAT_MISC_INFO","TRADESKILLS"}) do
    pcall(told.RegisterEvent,told,"CHAT_MSG_"..e)
end
for _,e in ipairs({"RAID_BOSS_EMOTE","RAID_BOSS_WHISPER","UI_INFO_MESSAGE"}) do pcall(told.RegisterEvent,told,e) end
-- These come from the game alone. When the words are hidden, one of them next to the
-- lever is reason enough.
local sure={CHAT_MSG_MONSTER_EMOTE=1,CHAT_MSG_RAID_BOSS_EMOTE=1,CHAT_MSG_BG_SYSTEM_NEUTRAL=1,RAID_BOSS_EMOTE=1}
told:SetScript("OnEvent",function(_,event,a,b)
    local id=ns.RouteBook.here()
    for _,c in ipairs(crystals[id or 0] or {}) do
        if c.cue and not T.dead(id,c) then
            local said=text(event=="UI_INFO_MESSAGE" and b or a)
            if said and said:lower():find(c.cue,1,true) or not said and a~=nil and not public(a) and sure[event] and c.near and not InCombatLockdown() then clear(id,c) end
        end
    end
end)
yell:SetScript("OnEvent",function(_,_,said)
    said=text(said)
    if not said or not said:find("Ash'ari",1,true) or ns.RouteBook.here()~=329 then return end
    for _,c in ipairs(crystals[329]) do if c.near and not T.dead(329,c) then clear(329,c);return end end
end)
local remember
-- Some groups leave Cookie for the way out: the jump off the ship lands next to him. Who is
-- past him and up on the ship has chosen that, so he comes after the ones up there.
local onWayOut={[36]={cookie={above=22}}}
local function postponed(id,b,f,order)
    local p=onWayOut[id] and onWayOut[id][b.key]
    if not p or not f or f.z<p.above or T.manual==b or T.dead(id,b) then return end
    local past
    for _,o in ipairs(order or T.order(id,f)) do
        if past and T.onRoute(id,o) and not T.dead(id,o) and not (T.passed and T.passed[o.key]) then return true end
        past=past or o==b
    end
end
local function nextBoss(id,f)
    -- On the way out past a lever that opens it.
    if T.manual==wayOut then
        for _,c in ipairs(crystals[id] or {}) do
            if c.boss==wayOut.key and not T.dead(id,c) and T.dead(id,{key=c.last,name=c.last}) then return c end
        end
    end
    if T.manual then
        local b=T.manual
        if not T.dead(id,b) then return b end
        T.manual,T.ledge=nil,nil
        -- Someone who went straight to a boss does not go back for the ones before it.
        if not b.stop and not b.places then
            local order,at=T.order(id,f),nil
            for i,o in ipairs(order) do if o==b then at=i end end
            for i=1,(at or 1)-1 do
                if not (onWayOut[id] and onWayOut[id][order[i].key]) then T.passed=T.passed or {};T.passed[order[i].key]=true end
            end
            remember()
        end
    end
    -- The forged seal goes to Vaelan first, he stands on the way in. The gems are
    -- complete after the last boss, so that visit comes at the end.
    local state,which=seal()
    local call=id==229 and state=="ready" and ns.RouteBook.wing()~="ubrs" and not (T.passed and T.passed.vaelan)
    if call and which==4743 then vaelan.was=state;return vaelan end
    local z=f and tower(id,f)
    if z then return z end
    local order=T.order(id,f)
    for i,b in ipairs(order) do
        -- His death is not reported, so a later boss that is dead says enough.
        local by
        if b.silent then for k=i+1,#order do by=by or here(order[k],ns.RouteBook.wing()) and not order[k].silent and T.dead(id,order[k]) end end
        if not by and here(b,ns.RouteBook.wing()) and T.onRoute(id,b) and not T.dead(id,b) and not (T.passed and T.passed[b.key]) and not postponed(id,b,f,order) then return f and crystal(id,b,f) or b end
    end
    if call then vaelan.was=state;return vaelan end
end
local guide,target,planned,arrived
local last,walked,coastAt=nil,0,0
local held -- the last real position on this route, for as long as it takes
function T.active() return T.on==true end
function T.target() return T.on and target or nil end
-- The arrow comes back after a loading screen, as long as it is the same run.
-- Switched off by hand, or with nothing left to do, it stays off.
function remember()
    local r,old=run(),ForeverQOLDB.arrowRun
    local uid=r and r.map==T.map and r.uid or type(old)=="table" and old.map==T.map and old.uid or nil
    local passed
    for key,on in pairs(T.passed or {}) do if on then passed=passed or {};passed[key]=true end end
    ForeverQOLDB.arrowRun={map=T.map,uid=uid,key=T.manual and T.manual.key or nil,passed=passed,at=time()}
end
function T.off(why)
    T.stop(why)
    ForeverQOLDB.arrowRun=nil
end
function T.kept(id)
    local s,r=ForeverQOLDB.arrowRun,run()
    if type(s)~="table" or s.map~=id then return end
    if r and r.map==id and s.uid then return s.uid==r.uid and s or nil end
    return time()-(tonumber(s.at) or 0)<1800 and s or nil
end
function T.resume()
    local id=ns.RouteBook.here()
    local s=id and not T.on and T.kept(id)
    if not s then return T.on==true end
    local b
    for _,w in ipairs(T.list(id) or {}) do if w.key==s.key then b=w end end
    for _,w in ipairs(T.stops(id)) do if w.key==s.key then b=w end end
    if b and T.dead(id,b) then b=nil end
    T.start(b)
    if not T.on then return false end
    T.passed=s.passed
    remember()
    ns.DungeonPanel.refresh();ns.DungeonPanel.say("The arrow carries on",.4,1,.5)
    return true
end
function T.stop(why)
    if not T.on then return end
    if why then ForeverQOLDB.arrowRun=nil else remember() end
    T.on,T.manual,T.ledge,T.passed,guide,target,arrived=nil,nil,nil,nil,nil,nil,nil
    last,held=nil,nil
    T.dirty=true
    ns.RouteArrow.close()
    ns.RouteBook.release()
    if why and not ns.DungeonPanel.say(why) then print("FQ Routes - "..why) end
end
-- On the boss screen when it is open, otherwise in chat.
function T.tell(why)
    if not ns.DungeonPanel.say(why) then print("FQ Routes - "..why) end
end
function T.start(b)
    local id=ns.RouteBook.here()
    if not id or not T.list(id) then print("FQ Routes - Enter a dungeon first.");return end
    if b==vaelan then b.was=seal() end
    if b and b.stop then
        local g=graph(id)
        if g and not g.ways[b.key] then T.tell("No way out known here yet.");return end
    elseif b and not T.located(id,b) then
        T.tell("No route to "..b.name.." yet. Kill him once, then the arrow knows the way.");return
    end
    if b and T.dead(id,b) then T.tell(b.name.." is already dead.");return end
    if not b then
        local any
        for _,w in ipairs(T.list(id)) do if T.located(id,w) then any=true end end
        if not any then T.tell("No route here yet. Clear it once, then the arrow knows the way.");return end
    end
    if not ns.RouteBook.hold(id) then return end
    -- Someone who sent Vaelan away does not want him after the next boss either.
    if b and T.passed then T.passed[b.key]=nil else T.passed=nil end
    T.on,T.manual,T.replan,T.dirty,T.map=true,b,true,true,id
    T.looked=nil
    local s=b and not b.stop and skipLine(id)
    T.ledge=s and s.buff and norm(s.last)==b.key and T.hunter() or nil
    remember()
    guide,target,arrived=nil,b,nil
    ns.RouteArrow.stop=function() T.off() end
    ns.RouteArrow.open(b and b.name or "Next boss")
    ns.RouteArrow.say(b and b.name or "Next boss","","Finding your position")
end
local function plan(id,f,now)
    local g=graph(id)
    -- The map is still being made: ask again on the next position.
    if not g then T.replan=true;return end
    planned,T.replan,last=now,nil,nil
    local b=nextBoss(id,f)
    T.dirty=true
    if not b then
        -- Another wing of this dungeon may have a route, but not this one.
        if #T.order(id,f)==0 then T.stop("No route for this wing yet. Clear it once, then the arrow knows the way.");return end
        -- The last gem is looted after the kill, so the quest can become ready later.
        T.finished=id
        if runOut[id] and g.ways[wayOut.key] then
            T.stops(id);T.manual=wayOut
            remember();b=nextBoss(id,f)
            ns.DungeonPanel.say("All done, the arrow leads you out.")
        else
        T.stop(quicker[id] and quicker[id].done or "Every boss on the route is done.");return
        end
    end
    if b~=target then arrived=nil end
    target=b
    local spots={}
    if b.stop then
        spots=g.ways[b.key]
        if not spots then T.stop("The way there is not known yet.");return end
    elseif T.ledge and b==T.manual then
        -- From the ledge or in his own hall, whichever is nearer.
        for _,s in ipairs(g.stops) do if s.boss==b and not s.gap then spots[#spots+1]=s.node end end
    elseif b.places then
        for i in ipairs(b.places) do
            if not (T.looked and T.looked[i]) then for _,q in ipairs(g.ways[b.key..i] or {}) do spots[#spots+1]=q end end
        end
        if not spots[1] and g.at[b.key] then spots[1]=g.at[b.key].node end
    elseif g.at[b.key] then spots[1]=g.at[b.key].node end
    local path,length=ns.RouteGraph.path(g,f,spots)
    if not path then guide=nil;return end
    path[#path].label=b.name
    guide=ns.RouteFollow.new(path)
    guide.length=length
    local s,to=T.shortcut(id),path[#path]
    local on=s and s[#s]
    T.onLedge=on and (to.x-on.x)^2+(to.y-on.y)^2+(to.z-on.z)^2<9 or nil
    if s and s.jump then
        for _,p in ipairs(guide.path) do
            if (p.x-s.jump.x)^2+(p.y-s.jump.y)^2<4 then guide.jump=p.at;if s.text then guide.hold=p.at end;break end
        end
    end
end
-- Turning or tilting the camera costs the position for a moment. Assume the
-- player keeps walking the route, and take the camera direction from whichever
-- single marker is still readable, so the arrow does not blink out.
local function coast(now)
    if not last or not guide or guide.lost or arrived then return end
    local E=ns.DungeonGrid
    local trk=E and E.track
    local seen=trk and trk.on and trk.yaw and trk.angleAt and now-trk.angleAt<.6
    if now-last.t>(seen and 7 or .9) or walked>25 then return end
    local a,b=ns.RouteFollow.ahead(guide,walked),ns.RouteFollow.ahead(guide,walked+12)
    local x,y=b.x-a.x,b.y-a.y
    if x*x+y*y<9 then return end
    return math.atan2(y,x)-(seen and trk.yaw or last.face),max(0,last.left-walked)
end
-- No position for longer: keep showing the last known direction and say so. The
-- camera direction still comes from any single marker that can be read.
local function hold(now)
    if not held or not guide or held.guide~=guide or arrived then return end
    local E=ns.DungeonGrid
    local trk=E and E.track
    local seen=trk and trk.on and trk.yaw and trk.angleAt and now-trk.angleAt<.6
    if seen then held.face=trk.yaw end
    -- Too long ago or too far away to still mean anything.
    if walked>20 or now-held.t>(seen and 15 or 3) then return end
    local far=walked
    local a=ns.RouteFollow.ahead(guide,far)
    for _,step in ipairs({12,20,30}) do
        local b=ns.RouteFollow.ahead(guide,far+step)
        local x,y=b.x-a.x,b.y-a.y
        if x*x+y*y>=9 then return math.atan2(y,x)-held.face,max(0,held.left-far) end
    end
end
local BLUR=14
-- A position too rough to record still shows the direction, so the arrow stays
-- while the camera turns. Look further ahead, that makes the error matter less.
local function roughly(now)
    local E=ns.DungeonGrid
    local r=E and E.rough
    if not guide or not guide.joined or guide.lost or arrived then return end
    if not r or now-r.t>.25 then
        -- The running estimate carries on while the camera turns, and stays within a
        -- yard or so for a few seconds. Much better than assuming you follow the route.
        local trk=E and E.track
        if not trk or not trk.on or not trk.home or not trk.P or not trk.angleAt or now-trk.angleAt>.8 then return end
        local off=ns.RouteTrack.error(trk)
        if off>BLUR then return end
        r={x=trk.x,y=trk.y,z=trk.z,r=off,cameraYaw=trk.yaw}
    end
    local s=guide.s
    local g=ns.RouteFollow.update(guide,r,now)
    if not g or g.lost then guide.s,guide.lost=s,nil;return end
    -- The same spot ahead as with a measured position, so the arrow does not swing when
    -- that one comes back. Further on when the place is less certain or the spot is near.
    local x,y=g.x-r.x,g.y-r.y
    if (r.r or 9)>5 or x*x+y*y<36 then
        local to=ns.RouteFollow.ahead(guide,(r.r or 9)>5 and 28 or 14)
        x,y=to.x-r.x,to.y-r.y
        if x*x+y*y<36 then return end
    end
    local way=math.atan2(y,x)
    return way-r.cameraYaw,max(0,g.left),r.cameraYaw,way
end
-- Without any position: the direction of the route itself, as far along as you can have
-- walked. Seen from above that needs no camera, so the minimap arrow keeps going.
local function onward()
    if not guide or not guide.joined or guide.lost or arrived or walked>45 then return end
    local a,b=ns.RouteFollow.ahead(guide,walked),ns.RouteFollow.ahead(guide,walked+14)
    local x,y=b.x-a.x,b.y-a.y
    return x*x+y*y>=9 and math.atan2(y,x) or nil
end
-- Nobody home: after a few quiet seconds on to his next place, or on with the route.
local waitAt
local function lookFor(b,f,now)
    if InCombatLockdown() or not arrived then waitAt=nil;return end
    local who=text(read(UnitName,"target"))
    if who and same(who,b.name) then waitAt=nil;return end
    waitAt=waitAt or now
    if now-waitAt<6 then return end
    waitAt=nil
    local best,near
    for i,p in ipairs(b.places) do
        local d=(p.x-f.x)^2+(p.y-f.y)^2
        if not near or d<near then best,near=i,d end
    end
    T.looked=T.looked or {};T.looked[best]=true
    local left
    for i in ipairs(b.places) do if not T.looked[i] then left=true end end
    T.replan,T.dirty=true,true
    if left then ns.DungeonPanel.say("Not here, on to his other spot",1,.82,.25);return end
    ns.DungeonPanel.say(b.name.." is not up this time",1,.82,.25)
    T.looked=nil
    if T.manual==b then T.manual=nil end
    T.passed=T.passed or {};T.passed[b.key]=true
    remember()
end
local hints={["Level the camera, then hold it still"]="Hold the camera still for a moment",["Hold the camera still"]="Hold the camera still"}
-- What gets the position back soonest.
local function advice(why)
    if read(IsMouselooking) then return "Let go of the mouse for a moment" end
    return hints[why or ""]
end
-- What to know about the jump of a skip run, from a little before it.
local function jump(id)
    local s=guide and guide.jump and T.shortcut(id)
    local left=s and guide.joined and not guide.lost and guide.jump-guide.s
    if not left or left<-3 or left>70 then return end
    if s.text then return s.text[left<12 and 1 or 2] end
    local ready=s.buff and C_UnitAuras and read(C_UnitAuras.GetPlayerAuraBySpellID,s.buff)~=nil
    if ready then return left<12 and "Run and jump onto the ledge" or s.need.." is on, jump ahead" end
    return left<12 and "Jump: needs "..s.need or "Jump ahead: needs "..s.need
end
-- What to do at a boss once you are there.
local function onSpot(b)
    if b.rogue and T.inGroup and T.inGroup("ROGUE") then return b.rogue end
    local s=T.onLedge and T.shortcut(ns.RouteBook.here())
    return s and s.notes[b.key] or b.here
end
-- What he needs first, unless the skip run goes around that.
local function need(b)
    local s=b.needs and T.skipRun(ns.RouteBook.here())
    return not (s and s.open[b.key]) and b.needs or nil
end
-- What to do about a boss that is not always in the same place.
local function find_him(b)
    if not b or not b.roam then return end
    local who=text(read(UnitName,"target"))
    if who and same(who,b.name) then return ForeverQOLDB.bossSkull~=false and "Targeted: look for the skull" or "Targeted" end
    return "Click his portrait to find him"
end
-- Where he is on the route right now, for the line on the minimap. Asked for every frame.
local function onMap()
    if not T.on or not guide or not guide.joined or not target or arrived then return end
    local F,E,now=ns.RouteFollow,ns.DungeonGrid,GetTime()
    local trk=E and E.track
    local even=F.even(guide.path)
    if trk and trk.on and trk.home and trk.P and trk.angleAt and now-trk.angleAt<.8 then
        local off=ns.RouteTrack.error(trk)
        if off<=BLUR then return even,guide.s,trk.x,trk.y,guide.lost and "back" or off>5 and "guess" or nil end
    end
    local f=T.lastFix
    if f and T.fixAt and now-T.fixAt<.5 then return even,guide.s,f.x,f.y,guide.lost and "back" or nil end
    if guide.lost or walked>45 then return end
    local p=F.ahead(guide,walked)
    return even,guide.s+walked,p.x,p.y,"guess"
end
-- The next corner in words, early enough to steer for it.
local function corner(angle,further)
    local left,turn=ns.RouteFollow.corner(guide,35,further)
    local words
    words,T.word=ns.RouteFollow.steer(angle,left,turn,T.word)
    return words
end
-- Over an edge: said early enough to walk up to it.
local function edgeAhead()
    local left,deep=ns.RouteFollow.jump(guide,25)
    if not left then return end
    return left<6 and "Jump down here" or ("Jump down in %d yd"):format(max(5,floor(left/5+.5)*5))
end
-- Called by the route tracker with every position, or the reason there is none.
function T.tick(f,why,now,face)
    if not T.on then return end
    local id=ns.RouteBook.here()
    local A=ns.RouteArrow
    if not id then T.stop();return end
    if target and T.dead(id,target) then T.replan,T.dirty,target,guide,arrived=true,true,nil,nil,nil;A.clear() end
    if not f then
        local speed=read(GetUnitSpeed,"player")
        walked=walked+(type(speed)=="number" and speed or 0)*min(.5,now-coastAt)
        coastAt=now
        local angle,left,face,way=roughly(now)
        way=way or onward()
        if way and target and A.point and not ns.RouteBook.blocked() then A.route=onMap;A.point(way,true) end
        if angle then
            last={t=now,face=face,left=left};held={guide=guide,t=now,face=face,left=left}
            walked=0
        else angle,left=coast(now) end
        if angle and target then
            A.aim(angle,"route",true)
            local bend=corner(angle,walked)
            A.say(target.name,("%.0f yd"):format(left),bend or "",bend)
            return
        end
        if arrived and target then A.clear();A.say(target.name,target.roam and "In a cell near here" or "You are here",find_him(target) or onSpot(target) or need(target) or "Shift+right-click to skip it");return end
        angle,left=hold(now)
        local blocked=ns.RouteBook.blocked()
        if angle and target and not blocked then
            A.aim(angle,"calib")
            A.say(target.name,"Calibrating",("about %.0f yd  -  %s"):format(left,ns.RouteBook.steep() or advice(why) or "hold the camera still"))
            return
        end
        if blocked then A.clear();A.say(target and target.name or "Next boss","",blocked)
        else
            A.search()
            A.say(target and target.name or "Next boss","Calibrating",ns.RouteBook.steep() or advice(why) or why or "Finding your position")
        end
        return
    end
    T.lastFix,T.fixAt=f,now
    side(f)
    visit(id,f)
    bodies(id)
    if target and onWayOut[id] and postponed(id,target,f) then T.replan=true end
    if T.replan or (not guide and (not planned or now-planned>2)) then plan(id,f,now) end
    if not T.on then return end
    if not guide or not target then
        A.clear()
        if T.replan or not target then A.say(target and target.name or "Next boss","","Working out the route")
        else A.say(target.name,"",target==wayOut and quicker[id] and quicker[id].none or "Walk back to a recorded part of the dungeon") end
        return
    end
    local g=ns.RouteFollow.update(guide,f,now)
    if not g then return end
    -- Off the route: find a new way from here instead of insisting on the old one.
    if g.lost and now-(guide.lost or now)>1.5 and now-planned>2.5 then plan(id,f,now);return end
    local stop=guide.path[#guide.path]
    local far=sqrt((stop.x-f.x)^2+(stop.y-f.y)^2)
    -- The height of the cliff is a guess, so it does not count there.
    if far<7 and (math.abs(stop.z-f.z)<6 or target==wayOut and quicker[id] and quicker[id].here) then arrived=true elseif far>12 then arrived=nil end
    if target.places then lookFor(target,f,now);if T.replan then return end end
    if g.done and not arrived and now-planned>2.5 then plan(id,f,now);return end
    if arrived then A.clear();if A.point then A.point() end;A.say(target.name,target.roam and "In a cell near here" or "You are here",find_him(target) or onSpot(target) or need(target) or "Shift+right-click to skip it");return end
    local x,y=g.x-f.x,g.y-f.y
    if A.point and x*x+y*y>=1 then A.route=onMap;A.point(math.atan2(y,x)) end
    local how=g.lost and "back" or g.gap and "gap" or "route"
    if g.lost then last=nil elseif face then last={t=now,face=face,left=max(far,g.left)};walked,coastAt=0,now end
    if face then held={guide=guide,t=now,face=face,left=max(far,g.left)};if g.lost then walked,coastAt=0,now end end
    local angle=not face and coast(now)
    local up=g.z-f.z
    if face and x*x+y*y>=1 then A.aim(math.atan2(y,x)-face,how)
    elseif angle then A.aim(angle,how,true)
    else A.lose() end
    local s,lake=guide.hold and not g.lost and T.shortcut(id),nil
    for _,l in ipairs(g.gap and not g.lost and up<-.5 and lakes[id] or {}) do
        local d=(l.x-f.x)^2+(l.y-f.y)^2
        if d<900 then lake=d<36 and "Jump off here, into the water" or "Jump ahead, into the water" end
    end
    local bend=corner(face and x*x+y*y>=1 and math.atan2(y,x)-face or angle or nil)
    local over=edgeAhead()
    local hint=g.lost and "Back to the route" or s and s.text and jump(id) or lake or over or g.gap and up<-5 and (x*x+y*y<(1.6*up)^2 and "Jump down here" or "Going down") or g.gap and up<-.5 and "Jump down ahead" or g.gap and "Unrecorded stretch, check the map"
        or not face and not angle and "Walk forward" or jump(id)
    A.say(target.name,("%.0f yd"):format(max(far,g.left)),hint or bend or up>4 and "Going up" or up<-4 and "Going down" or find_him(target) or need(target) or "",over and hint==over or not hint and bend)
end

-- Boss screen -------------------------------------------------------------
local P,cells,art,queue,tries={},{},nil,{},{}
ns.DungeonPanel=P
local SIZE,GAP,PAD=30,6,11
-- Title bar, then the numbers, then the portraits.
local BAND=22
local COLS,TOP,WIDE
-- Two styles: portraits in a grid, or a list with a name on every line.
local LINE,HEAD=28,46
function P.listed() return ForeverQOLDB.bossPanelStyle=="list" end
function P.lines()
    local v=ForeverQOLDB.bossPanelLines
    return type(v)=="number" and max(3,min(40,floor(v))) or 5
end
local function measure()
    if P.listed() then COLS,TOP,WIDE=5,HEAD,238;return end
    local v=ForeverQOLDB.bossPanelColumns
    COLS=type(v)=="number" and max(5,min(10,floor(v))) or 5
    TOP=ForeverQOLDB.bossPanelInfo==false and 34 or 62
    WIDE=COLS*SIZE+(COLS-1)*GAP+PAD*2
end
-- The dungeon of the example that can be opened anywhere, see P.preview.
local SAMPLE=289
-- Clicking a portrait targets the boss, which only a secure button may do. That
-- makes the whole screen protected: it cannot move, resize or hide in combat.
local function locked() return InCombatLockdown and InCombatLockdown() and true or false end
local frame,titleText,status,foot,go,wait,rule,rareText,purse,again
local extras
local function font(parent,size,r,g,b)
    local t=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
    t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size,"")
    t:SetTextColor(r or .94,g or .95,b or 1)
    t:SetWordWrap(false)
    -- Readable without a background behind it.
    t:SetShadowOffset(1,-1);t:SetShadowColor(0,0,0,1)
    return t
end
-- Ask the game for each creature's portrait once and keep the answer.
local function display(npc)
    local db=ForeverQOLDB
    -- Before 0.1.445 a boss could be saved with the face of the one asked before.
    if type(db.bossArt)~="table" or db.bossArtMade~=2 then db.bossArt,db.bossArtMade={},2 end
    local v=db.bossArt[npc]
    if v then return v end
    if not tries[npc] then tries[npc]=0;queue[#queue+1]=npc end
end
-- A creature the game still has to look up leaves the model as it was. So each request
-- starts from a model that is no boss, and only a change from that counts as an answer.
local BLANK=11686
local function fetch(now)
    if not art then
        local ok,m=pcall(CreateFrame,"PlayerModel",nil,frame)
        if not ok or not m.SetCreature or not m.GetDisplayInfo then queue={};art=false;return end
        m:SetSize(2,2);m:SetPoint("BOTTOMLEFT");m:SetAlpha(0)
        art={model=m}
    end
    if art.npc then
        local id=read(art.model.GetDisplayInfo,art.model)
        if type(id)=="number" and id>0 and id~=BLANK and id~=art.was then
            ForeverQOLDB.bossArt[art.npc]=id;art.npc=nil;P.stale=true
        elseif now-art.at>1.5 then
            tries[art.npc]=tries[art.npc]+1
            if tries[art.npc]<4 then queue[#queue+1]=art.npc end
            art.npc=nil
        end
    elseif queue[1] then
        art.npc,art.at=table.remove(queue,1),now
        pcall(art.model.ClearModel,art.model)
        pcall(art.model.SetDisplayInfo,art.model,BLANK)
        art.was=read(art.model.GetDisplayInfo,art.model)
        pcall(art.model.SetCreature,art.model,art.npc)
    end
end
local function skull() return ForeverQOLDB.bossSkull~=false end
-- A line of one pixel around something.
local function rim(c)
    local out={}
    for k=1,4 do
        local t=c:CreateTexture(nil,"OVERLAY");out[k]=t
        if k==1 then t:SetPoint("TOPLEFT");t:SetPoint("TOPRIGHT");t:SetHeight(1)
        elseif k==2 then t:SetPoint("BOTTOMLEFT");t:SetPoint("BOTTOMRIGHT");t:SetHeight(1)
        elseif k==3 then t:SetPoint("TOPLEFT");t:SetPoint("BOTTOMLEFT");t:SetWidth(1)
        else t:SetPoint("TOPRIGHT");t:SetPoint("BOTTOMRIGHT");t:SetWidth(1) end
    end
    return out
end
local function edge(c,r,g,b,a)
    for _,t in ipairs(c.edges) do t:SetColorTexture(r,g,b,a or 1) end
end
local function targeted(b)
    local who=text(read(UnitName,"target"))
    if who then return same(who,b.name) end
    -- Inside a dungeon the game keeps the name to itself. What the last click found counts
    -- until the target changes.
    return P.picked==b and read(UnitExists,"target")==true
end
-- Right before a click looks for somebody: what can be told afterwards depends on it.
local function ask_for(b,down)
    local a=T.asked
    -- Pressing and letting go are one click. The game may have looked on the first already.
    if not down and a and a.boss==b and GetTime()-a.at<1 then a.at=GetTime();return end
    local fight=locked()
    T.asked={boss=b,at=GetTime(),cleared=skull() and not fight,was=(fight or not skull()) and T.isRare("target")}
    P.picked=nil
end
-- Whether that click found him. Nothing when the game leaves no way to tell. Without a
-- boss: whether it found any rare.
local function found(b)
    local a,who=T.asked or {},text(read(UnitName,"target"))
    if who and b then return same(who,b.name) end
    if read(UnitExists,"target")~=true then return false end
    local rare=T.isRare("target")
    if not b then return rare end
    if b.rare then
        if not rare then return false end
        -- Another rare may have been the target all along.
        if a.was then return T.rareIs==b or nil end
        return true
    end
    if rare then return false end
    -- The click let go of the old target first, so whoever is there now is him.
    return a.cleared and true or nil
end
-- Every rare of this dungeon in one go. One that is not there leaves the target as it is.
local function sweep(list)
    local names,size={},60
    for _,b in ipairs(list) do
        if b.rare and size+#b.name+14<250 then names[#names+1]="/targetexact "..b.name;size=size+#b.name+14 end
    end
    if not names[1] then return end
    return "/cleartarget [nocombat]\n"..table.concat(names,"\n")..(skull() and "\n/tm [nocombat,harm,nodead] !8" or "")
end
-- Outside combat a click also puts a skull on the boss. The old target goes first, so
-- the skull cannot land on it when the boss is out of range. "!" leaves a skull that is
-- already there. In combat that would drop your target, so there a click only targets.
local function macro(b)
    -- A list learned from encounters may hold a shortened name.
    local line=(b.learned and "/target " or "/targetexact ")..b.name
    if b.npc==3865 then line=line.."\n/targetexact Fel Steed" end
    if b.npc==10813 then line="/targetexact Grand Crusader Dathrohan\n"..line end
    if skull() then line="/cleartarget [nocombat]\n"..line.."\n/tm [nocombat,harm,nodead] !8" end
    return line
end
local function button(parent,label,wide)
    -- Dark with a thin gold line, as the rest of this screen.
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(wide,22)
    b.back=b:CreateTexture(nil,"BACKGROUND");b.back:SetAllPoints()
    b.edges=rim(b);edge(b,.60,.51,.34,.6)
    local words=font(b,11,.93,.90,.82);words:SetPoint("LEFT",2,0);words:SetPoint("RIGHT",-2,0);words:SetJustifyH("CENTER")
    b:SetFontString(words);b:SetText(label)
    local function calm() b.back:SetColorTexture(.09,.085,.075,.9);edge(b,.60,.51,.34,.6) end
    calm()
    b:HookScript("OnEnter",function() b.back:SetColorTexture(.30,.24,.10,.95);edge(b,1,.82,.25,.9) end)
    b:HookScript("OnLeave",calm);b:HookScript("OnHide",calm)
    return b
end
-- Which run it is -----------------------------------------------------------
-- Both halves of Blackrock Spire start at the same door, so nothing there tells them
-- apart. Ask once per run, and lead the arrow and file the recording accordingly.
local runs={[229]={
    {key="lbrs",wing="lbrs",short="LBRS",last="Overlord Wyrmthalak",tip="From Highlord Omokk to Overlord Wyrmthalak."},
    {key="ubrs",wing="ubrs",short="UBRS",last="General Drakkisath",tip="The full clear, from Pyroguard Emberseer to General Drakkisath."},
    {key="skip",wing="ubrs",short="UBRS skip run",last="General Drakkisath",skip=true,tip="Pyroguard Emberseer, Solakar Flamewreath, then a jump onto the ledge below General Drakkisath. Nobody makes that jump without Aspect of the Pack."}},
    [109]={
    {key="full",short="Full run",last="Shade of Eranikus",tip="The trolls on the balconies, Jammal'an the Prophet, then the dragons. The arrow knows the way to Morphaz and the Shade of Eranikus."},
    {key="skip",short="Shade skip run",last="Shade of Eranikus",skip=true,tip="Straight to Morphaz and the Shade of Eranikus, for Ysera's Tear. It leaves out the trolls and Jammal'an. A jump onto a ledge takes you past the dragonkin at the hall, any class can make it. Hunters dismiss their pet first. Walking in works too, then the arrow follows."}},
    [289]={
    {key="full",short="Full run",last="Darkmaster Gandling",tip="Jandice Barov first, then Rattlegore for the key and the rest of the school."},
    {key="skip",short="Jump run",last="Darkmaster Gandling",skip=true,tip="Leaves out Jandice Barov. Go past the guards at the entrance and run off the edge of the walkway into the room below. It costs about a fifth of your health, any class can do it. Then Rattlegore for the key, and the rest as usual."}},
    [209]={
    {key="full",short="Full run",last="Chief Ukorz Sandscalp",tip="All bosses, with the prisoners on the pyramid. Weegli blows up the door to Chief Ukorz Sandscalp."},
    {key="skip",short="Pyramid skip run",last="Chief Ukorz Sandscalp",skip=true,tip="Leaves out the prisoners, Nekrum and Sezz'ziz. Stay on your mount, ride up the rock beside the closed door and jump onto the top of the wall, then go on over the door. Landed between the rock and the wall? Back up the rock, mount there and jump again."}}}
function T.choice(id)
    local c=ForeverQOLDB and ForeverQOLDB.runChoice
    if type(c)~="table" or c.map~=id then return end
    for _,o in ipairs(runs[id] or {}) do if o.key==c.key then return o end end
end
function T.choose(id,key)
    local r=run()
    ForeverQOLDB.runChoice=key and {map=id,key=key,uid=r and r.map==id and r.uid or nil} or nil
    local o=T.choice(id)
    ns.RouteBook.choose(o and o.wing)
    T.setSkip(id,o~=nil and o.skip==true)
    T.manual=nil
    T.dirty,T.replan,P.stale,P.orderMap=true,true,true,nil
end
local ask
local ASK,LINE=196,28
function T.inGroup(wanted)
    for i=0,40 do
        local unit=i==0 and "player" or i<=4 and "party"..i or nil
        for _,u in ipairs({unit or false,i>0 and "raid"..i or false}) do
            if u then
                local ok,_,class=pcall(UnitClass,u)
                if ok and public(class) and class==wanted then return true end
            end
        end
    end
    return false
end
local function hunter() return T.inGroup("HUNTER") end
T.hunter=hunter
local function buildAsk()
    -- The same frame as the boss screen, and as small.
    ask=CreateFrame("Frame","ForeverQOLRunChoice",UIParent,"BackdropTemplate")
    ask:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    ask:SetSize(ASK,110)
    ask:SetFrameStrata("DIALOG");ask:SetToplevel(true);ask:EnableMouse(true);ask:SetClampedToScreen(true)
    ask:SetMovable(true);ask:RegisterForDrag("LeftButton")
    ask:SetScript("OnDragStart",function(self) if not self.docked then self.moving=true;self:StartMoving() end end)
    ask:SetScript("OnDragStop",function(self)
        if not self.moving then return end
        self.moving=nil;self:StopMovingOrSizing()
        local x,y,s=self:GetLeft(),self:GetTop(),self:GetScale()
        if x and y then ForeverQOLDB.runChoiceAt={x=x*s,y=y*s} end
    end)
    local title=font(ask,12,1,.82,0);title:SetPoint("TOPLEFT",PAD,-8);title:SetText("Which run?")
    local x=CreateFrame("Button",nil,ask,"UIPanelCloseButton");x:SetSize(18,18);x:SetPoint("TOPRIGHT",-4,-4)
    x:SetScript("OnClick",function() ask.open=nil;ask:Hide() end)
    ask.rows={}
    for i=1,3 do
        -- A line of a list: the chosen one has a gold bar, the one under the mouse lights up.
        local b=CreateFrame("Button",nil,ask);b:SetSize(ASK-12,LINE-2);b:SetPoint("TOPLEFT",6,-27-(i-1)*LINE)
        b.back=b:CreateTexture(nil,"BACKGROUND");b.back:SetAllPoints()
        b.bar=b:CreateTexture(nil,"ARTWORK");b.bar:SetColorTexture(1,.82,.25,1);b.bar:SetWidth(3)
        b.bar:SetPoint("TOPLEFT");b.bar:SetPoint("BOTTOMLEFT")
        b.words=font(b,13);b.words:SetPoint("LEFT",11,0);b.words:SetJustifyH("LEFT");b:SetFontString(b.words)
        function b.paint(over)
            local on=b.option and T.choice(ask.map)==b.option
            b.bar:SetShown(on or false)
            if over then b.back:SetColorTexture(1,.80,.25,.20) else b.back:SetColorTexture(1,1,1,on and .09 or .05) end
            if on or over then b.words:SetTextColor(1,.86,.40) else b.words:SetTextColor(.94,.95,1) end
        end
        b:SetScript("OnClick",function(self)
            local id=ns.RouteBook.here()
            ask.open=nil;ask:Hide()
            if ask.map~=id then return end
            T.pick(id,self.option)
        end)
        b:SetScript("OnEnter",function(self)
            self.paint(true)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(self.option.short,1,.82,.25)
            GameTooltip:AddLine(self.option.tip,1,1,1,true)
            GameTooltip:AddLine("The arrow starts right away.",.4,1,.5,true);GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function(self) self.paint();GameTooltip:Hide() end)
        ask.rows[i]=b
    end
    -- At the end of a line that needs something you may not have.
    ask.note=font(ask,10,1,.60,.45)
    local always=CreateFrame("Button",nil,ask);always:SetSize(ASK-PAD*2,18);always:SetPoint("BOTTOMLEFT",PAD,7)
    local box=CreateFrame("Frame",nil,always);box:SetSize(13,13);box:SetPoint("LEFT")
    local back=box:CreateTexture(nil,"BACKGROUND");back:SetAllPoints();back:SetColorTexture(0,0,0,.7)
    box.edges=rim(box);edge(box,.75,.65,.42,1)
    always.tick=box:CreateTexture(nil,"OVERLAY",nil,2);always.tick:SetSize(15,15);always.tick:SetPoint("CENTER",1,1)
    always.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    always.text=font(always,11,.86,.88,.92);always.text:SetPoint("LEFT",box,"RIGHT",6,0);always.text:SetText("Ask when I walk in")
    function always.paint() always.tick:SetShown(ForeverQOLDB.askRun~=false) end
    always:SetScript("OnEnter",function(self)
        self.text:SetTextColor(1,.86,.40)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Ask when I walk in",1,.82,.25)
        GameTooltip:AddLine("Without it, click the name at the top of the boss screen to pick or change the run.",1,1,1,true);GameTooltip:Show()
    end)
    always:SetScript("OnLeave",function(self) self.text:SetTextColor(.86,.88,.92);GameTooltip:Hide() end)
    always:SetScript("OnClick",function()
        if ForeverQOLDB.askRun==false then ForeverQOLDB.askRun=nil else ForeverQOLDB.askRun=false end
        always.paint()
    end)
    ask.always=always
    -- Opened from the boss screen it is a menu: a click elsewhere closes it.
    ask:SetScript("OnEvent",function(self)
        if self.docked and not self:IsMouseOver() and not P.name:IsMouseOver() then self.open=nil;self:Hide() end
    end)
    local tick=0
    function ask.update()
        if ask.map~=ns.RouteBook.here() then ask.open=nil;ask:Hide();return end
        ask.note:SetText(ask.map==229 and not hunter() and "no Hunter" or "")
    end
    ask:SetScript("OnUpdate",function(_,dt)
        tick=tick+dt
        if tick>=1 then tick=0;ask.update() end
    end)
    ask:SetScript("OnShow",function(self) if self.docked then pcall(self.RegisterEvent,self,"GLOBAL_MOUSE_DOWN") end end)
    ask:SetScript("OnHide",function(self) pcall(self.UnregisterEvent,self,"GLOBAL_MOUSE_DOWN");GameTooltip:Hide() end)
    ask:Hide()
end
-- Size, background and place, taken from the boss screen.
local function dressAsk()
    local v,s,at=P.shade(),P.size(),ForeverQOLDB.runChoiceAt
    -- On top of the boss screen nothing may shine through.
    if ask.docked then v=.96 end
    ask:SetBackdropColor(.03,.03,.035,v)
    ask:SetBackdropBorderColor(.62,.58,.50,v==0 and 0 or .3+.7*v)
    ask:SetScale(s);ask:ClearAllPoints()
    if ask.docked then ask:SetPoint("TOPLEFT",P.name,"BOTTOMLEFT",-PAD,-1)
    elseif type(at)=="table" and type(at.x)=="number" and type(at.y)=="number" then ask:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",at.x/s,at.y/s)
    else ask:SetPoint("TOP",UIParent,"TOP",0,-170/s) end
end
function T.hasRuns(id) return id and runs[id]~=nil or false end
-- Opens the question. By hand it always opens, else only where it is wanted.
-- Picked by hand: the arrow sets off with it, without Start route.
function T.pick(id,option)
    T.choose(id,option.key)
    T.start()
    P.refresh()
    P.say(T.on and option.short..": follow the arrow" or option.short.." it is",.4,1,.5)
end
function T.ask(force,docked)
    local id=ns.RouteBook.here()
    local list=id and runs[id]
    if not list then return false end
    if not force and (ForeverQOLDB.askRun==false or ForeverQOLDB.dungeonPanel==false or P.closed==id) then return false end
    if not ask then buildAsk() end
    if ask:IsShown() then ask:Hide() end
    ask.map,ask.open,ask.docked=id,true,docked
    for i,b in ipairs(ask.rows) do
        local o=list[i]
        b.option=o;b:SetShown(o~=nil)
        if o then b:SetText(o.short);b.paint() end
        if o and o.skip then ask.note:SetParent(b);ask.note:ClearAllPoints();ask.note:SetPoint("RIGHT",b,"RIGHT",-7,0) end
    end
    ask:SetHeight(27+#list*LINE+29)
    ask.always.paint();dressAsk();ask.update()
    -- Never in the way of a fight. It comes back after that.
    ask:SetShown(force or not InCombatLockdown())
    return true
end
-- Walked in, or reloaded: the same run keeps its answer, a new one asks.
function T.arrive()
    local id=ns.RouteBook.here()
    if not id or not runs[id] then return end
    local o,r=T.choice(id),run()
    local uid=o and ForeverQOLDB.runChoice.uid
    local boss=o and find(id,o.last)
    local same=o and (not r or r.map~=id or uid==nil or uid==r.uid)
    -- With the last boss dead only an arrow to one place, such as the exit, goes on.
    local kept=T.kept(id)
    if same and (not (boss and T.dead(id,boss)) or kept and kept.key) then T.choose(id,o.key);T.resume();return end
    -- No run picked, but the arrow was on.
    if not o and T.resume() then return end
    T.choose(id,nil)
    ForeverQOLDB.arrowRun=nil
    T.ask()
end
-- A short answer on the screen itself, instead of a line in the chat.
function P.say(note,r,g,b)
    if not frame or not frame:IsShown() then return false end
    P.note,P.noteUntil,P.noteColor=note,GetTime()+4,{r or 1,g or .82,b or 0}
    P.stale=true
    return true
end
-- True when the screen stands on the right half, so there is more room to its left.
function P.onRight()
    local x,scale=frame:GetCenter(),frame:GetEffectiveScale()
    return x and x*scale>UIParent:GetWidth()*UIParent:GetEffectiveScale()/2 or false
end
-- Beside the screen, so the tooltip does not cover the bosses.
local function tip(owner)
    GameTooltip:SetOwner(owner,"ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    -- Past the loot table when that is open.
    local by=ns.BossLoot and ns.BossLoot.shown() or frame
    if P.onRight() then GameTooltip:SetPoint("TOPRIGHT",by,"TOPLEFT",-4,0)
    else GameTooltip:SetPoint("TOPLEFT",by,"TOPRIGHT",4,0) end
end
-- Double-click or shift-click: the arrow leads straight to this boss, then on along
-- the route from there. On the boss it already leads to, the arrow stops.
local function leads(b) return T.on and (T.manual==b or T.target()==b) or false end
local function lead(id,b)
    if T.dead(id,b) then P.say("Already dead this run",.6,.6,.6)
    elseif leads(b) then T.off();P.say("Arrow off",.75,.78,.86)
    elseif T.located(id,b) then T.start(b);if T.on then P.say("Straight to this boss",.4,1,.5) end
    else P.say("No route to this boss yet",1,.6,.45) end
end
local function skip(id,b)
    T.toggle(id,b)
    if T.manual==b and not T.onRoute(id,b) then T.manual=nil end
end
local function loot(id,b)
    if not ns.BossLoot then return end
    GameTooltip:Hide()
    ns.BossLoot.toggle(b,frame,P.onRight(),{
        way=function() lead(id,b);P.refresh() end,
        can=function() return T.located(id,b) and not T.dead(id,b) and true or false end,
        skip=function() skip(id,b);P.refresh() end,
        leads=function() return leads(b) end,
        onRoute=function() return T.onRoute(id,b) end,
        -- A click on a portrait is handled by the portrait itself.
        icon=function()
            for _,c in ipairs(cells) do if c:IsShown() and c:IsMouseOver() then return true end end
            return false
        end})
end
local function cell(i)
    if cells[i] then return cells[i] end
    local c=CreateFrame("Button",nil,frame,"SecureActionButtonTemplate")
    c:SetSize(SIZE,SIZE)
    c:RegisterForClicks("AnyDown","AnyUp")
    c:SetAttribute("type1","macro")
    -- The line of the list: gold at the boss the arrow leads to.
    c.glow=c:CreateTexture(nil,"BACKGROUND",nil,-4);c.glow:SetAllPoints()
    c.bar=c:CreateTexture(nil,"ARTWORK");c.bar:SetPoint("TOPLEFT");c.bar:SetPoint("BOTTOMLEFT");c.bar:SetWidth(3)
    c.line=c:CreateTexture(nil,"BACKGROUND",nil,-3);c.line:SetPoint("BOTTOMLEFT",5,0);c.line:SetPoint("BOTTOMRIGHT",-5,0);c.line:SetHeight(1)
    c.line:SetColorTexture(.62,.52,.30,.22)
    c.note=font(c,10,.62,.66,.72);c.note:SetPoint("RIGHT",-8,0);c.note:SetJustifyH("RIGHT")
    c.label=font(c,12);c.label:SetPoint("LEFT",37,0);c.label:SetPoint("RIGHT",c.note,"LEFT",-4,0);c.label:SetJustifyH("LEFT");c.label:SetWordWrap(false)
    c.shine=c:CreateTexture(nil,"HIGHLIGHT");c.shine:SetAllPoints();c.shine:SetColorTexture(1,.85,.40,.08)
    -- The portrait has a frame of its own, as it is as large as the button or only its left end.
    local art=CreateFrame("Frame",nil,c);c.art=art;art:EnableMouse(false)
    local back=art:CreateTexture(nil,"BACKGROUND");back:SetAllPoints();back:SetColorTexture(.03,.03,.035,1)
    c.face=art:CreateTexture(nil,"ARTWORK");c.face:SetPoint("TOPLEFT",1,-1);c.face:SetPoint("BOTTOMRIGHT",-1,1)
    c.face:SetTexCoord(.14,.86,.14,.86)
    c.initials=font(art,12,.75,.82,.92);c.initials:SetPoint("CENTER")
    -- Thick frame around the boss that is selected or targeted.
    c.halo=art:CreateTexture(nil,"BACKGROUND",nil,-2)
    c.halo:SetPoint("TOPLEFT",-2,2);c.halo:SetPoint("BOTTOMRIGHT",2,-2);c.halo:Hide()
    c.edges=rim(art)
    c.tick=art:CreateTexture(nil,"OVERLAY",nil,2);c.tick:SetSize(18,18);c.tick:SetPoint("CENTER",0,0)
    c.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    -- This boss can drop an item from the player's dungeon target list.
    c.wish=art:CreateTexture(nil,"OVERLAY",nil,3);c.wish:SetSize(13,13);c.wish:SetPoint("TOPRIGHT",3,3)
    c.wish:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1");c.wish:Hide()
    -- Place on the route, on a dark corner so it reads over any portrait.
    c.badge=art:CreateTexture(nil,"OVERLAY",nil,2);c.badge:SetPoint("BOTTOMRIGHT",-1,1);c.badge:SetSize(14,12)
    c.badge:SetColorTexture(0,0,0,.75)
    c.number=font(art,10,1,.86,.35);c.number:SetPoint("CENTER",c.badge,"CENTER",0,0)
    c:SetScript("PreClick",function(self,button,down)
        if button=="LeftButton" and self.boss and not P.sample then ask_for(self.boss,down) end
    end)
    -- After the secure click has targeted the boss. Runs once, on release.
    c:SetScript("PostClick",function(self,button,down)
        if down then return end
        if P.sample then P.say("This is only an example",.75,.78,.86);return end
        local b,id=self.boss,ns.RouteBook.here()
        if not b or not id then return end
        -- Without a way to him there is no arrow: then it is somebody clicking until he is in range.
        local twice=self.at and self.atBoss==b and GetTime()-self.at<.4 and (leads(b) or T.located(id,b)) and true or false
        if button=="RightButton" then
            if not IsShiftKeyDown() then loot(id,b);return end
            skip(id,b)
        elseif button~="LeftButton" then return
        elseif IsShiftKeyDown() or twice then lead(id,b)
        elseif T.dead(id,b) then P.say("Already dead this run",.6,.6,.6)
        elseif found(b) then
            P.picked,P.pickedAt=b,GetTime()
            if b.rare then T.rareIs,seen[b.key]=b,true end
            P.say(b.rare and b.name.." is up!" or "Found and targeted",.4,1,.5)
        elseif found(b)==nil then P.say("Targeted, if he is in range",1,.82,.25)
        else P.say(T.located(id,b) and not leads(b) and "Not in range. Double-click: arrow" or "Not in range, or not up",1,.6,.45) end
        -- A second click soon after this one starts the arrow.
        if button=="LeftButton" and not IsShiftKeyDown() then self.at,self.atBoss=not twice and GetTime() or nil,b end
        P.refresh()
        if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
    end)
    c:SetScript("OnEnter",function(self)
        local b,id=self.boss,ns.RouteBook.here()
        if not b or not id or P.sample then return end
        tip(self)
        GameTooltip:SetText(b.name,1,.82,.25)
        for _,item in ipairs(ns.DungeonTargets and ns.DungeonTargets(b.npc,b.name) or {}) do GameTooltip:AddLine("Your target: "..item,1,.82,.25) end
        if T.target()==b then GameTooltip:AddLine("The arrow leads here",1,.80,.15) end
        if T.dead(id,b) then GameTooltip:AddLine("Killed this run",.4,1,.5)
        elseif not T.located(id,b) then
            if seen[b.key] then GameTooltip:AddLine("Seen alive this run",.4,1,.5) end
            GameTooltip:AddLine("No route yet. Kill it once while recording to get one.",1,.6,.45,true)
        end
        GameTooltip:AddDoubleLine("Click","Target it",1,.82,.25,1,1,1)
        if T.located(id,b) and not T.dead(id,b) then GameTooltip:AddDoubleLine("Double-click",leads(b) and "Stop the arrow" or "Straight to this boss",1,.82,.25,1,1,1) end
        GameTooltip:AddDoubleLine("Right-click","Loot table",1,.82,.25,1,1,1)
        GameTooltip:AddDoubleLine("Shift+right-click",T.onRoute(id,b) and "Skip on the route" or "Put on the route",1,.82,.25,1,1,1)
        if skull() and not T.dead(id,b) then GameTooltip:AddLine("A click also gives it a skull, if it is in range and you are not in combat.",.7,.76,.85,true) end
        if not T.onRoute(id,b) then GameTooltip:AddLine(b.optional and "Optional boss, not on the route." or "Skipped on the route.",.7,.76,.85,true) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave",function() GameTooltip:Hide() end)
    cells[i]=c
    return c
end
local function initials(name)
    local out=""
    for w in name:gmatch("%a[%a']*") do if w~="the" and w~="The" and w~="of" and #out<2 then out=out..w:sub(1,1) end end
    return out
end
-- How much of the game shows through behind the text, 0 to 1.
local function opacity()
    local v=ForeverQOLDB.bossPanelOpacity
    return type(v)=="number" and max(0,min(1,v)) or .5
end
local function look()
    local v=opacity()
    frame:SetBackdropColor(.03,.03,.035,v)
    frame:SetBackdropBorderColor(.62,.58,.50,v==0 and 0 or .3+.7*v)
    if ns.BossLoot then ns.BossLoot.look() end
end
-- Where the screen is, and how far it reaches at its largest. It grows to the
-- right and is pushed back to the left at the edge of the game window.
function P.space()
    local x,y,w,full=frame:GetLeft(),frame:GetTop(),frame:GetWidth(),UIParent:GetWidth()
    if not (public(x) and public(y) and x and y) then return end
    local s=P.size()
    local left,most=x*s,w*1.6
    return {left=left,right=left+w*s,top=y*s,farLeft=max(0,min(left,full-most)),farRight=min(full,left+most)}
end
local function options(owner)
    ForeverQOLMenu(owner,function(_,root)
        local function choice(label,on,fn)
            if root.CreateRadio then root:CreateRadio(label,on,fn) else root:CreateButton((on() and "> " or "")..label,fn) end
        end
        if run() and not P.sample then
            root:CreateTitle("Run")
            root:CreateButton("Start a new run",function() ForeverQOLFarming.newRun();P.refresh() end)
        end
        local id=ns.RouteBook.here()
        if not P.sample and id and runs[id] then
            root:CreateTitle("Which run")
            for _,o in ipairs(runs[id]) do
                choice(o.short,function() return T.choice(id)==o end,function() T.pick(id,o) end)
            end
            root:CreateCheckbox("Ask when I walk in",function() return ForeverQOLDB.askRun~=false end,function() if ForeverQOLDB.askRun==false then ForeverQOLDB.askRun=nil else ForeverQOLDB.askRun=false end end)
        end
        if not P.sample then
            root:CreateTitle("Arrow")
            root:CreateButton(T.on and "Stop the arrow" or "Follow the route",function() if T.on then T.off() else T.start() end;P.refresh() end)
        end
        root:CreateTitle("Click on a boss")
        root:CreateCheckbox("Mark it with a skull",skull,function() ForeverQOLDB.bossSkull=not skull();P.refresh() end)
        root:CreateTitle("Look")
        choice("Portraits",function() return not P.listed() end,function() P.set("style",nil) end)
        choice("List with names",P.listed,function() P.set("style","list") end)
        root:CreateSlider("Background",0,100,function() return floor(opacity()*100+.5) end,function(v) P.opacity(v/100) end)
        root:CreateSlider("Size",60,160,function() return floor(P.size()*100+.5) end,function(v) P.resize(v/100) end)
        if ForeverQOLOpenSettings then
            root:CreateDivider()
            root:CreateButton("All arrow and boss screen settings",function() ForeverQOLOpenSettings("Dungeons") end)
        end
    end,P.space())
end
-- The corner that sizes the screen. The top left corner stays where it is, and
-- the screen follows the mouse along its diagonal.
local grip
local function where()
    local x,y=GetCursorPosition()
    local s=UIParent:GetEffectiveScale()
    return x/s,y/s
end
local function anchor()
    local x,y=frame:GetLeft(),frame:GetTop()
    if x and y then ForeverQOLDB.bossPanelAt={x=x,y=y} end
end
local function sized()
    tip(grip);GameTooltip:SetText(("Size %d%%"):format(floor(P.size()*100+.5)),1,.82,.25)
    GameTooltip:AddLine("Drag to make the boss screen larger or smaller.",1,1,1,true);GameTooltip:Show()
end
local function letGo()
    if not grip.from then return end
    grip.from=nil;grip:SetScript("OnUpdate",nil)
    if not locked() then anchor();P.place() end
    if not grip:IsMouseOver() then GameTooltip:Hide() end
    if ns.RefreshSettings then ns.RefreshSettings() end
end
local function follow()
    if locked() or not IsMouseButtonDown("LeftButton") then letGo();return end
    local g=grip.from
    local x,y=where()
    local v=g.size*(1+((x-g.x)*g.w+(g.y-y)*g.h)/(g.w*g.w+g.h*g.h))
    v=max(60,min(160,floor(v*100+.5)))/100
    if math.abs(v-P.size())<.005 then return end
    P.resize(v);sized()
end
local function buildGrip()
    grip=CreateFrame("Button",nil,frame);grip:SetSize(15,15);grip:SetPoint("BOTTOMRIGHT",-3,3)
    grip:SetFrameLevel(frame:GetFrameLevel()+10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown",function(_,mouse)
        if mouse~="LeftButton" or ForeverQOLDB.bossPanelLocked then return end
        if locked() then P.say("Not during a fight",1,.6,.45);P.refresh();return end
        anchor()
        local s=P.size()
        local x,y=where()
        grip.from={x=x,y=y,size=s,w=frame:GetWidth()*s,h=frame:GetHeight()*s}
        grip:SetScript("OnUpdate",follow)
    end)
    grip:SetScript("OnMouseUp",letGo);grip:SetScript("OnHide",letGo)
    grip:SetScript("OnEnter",sized)
    grip:SetScript("OnLeave",function() if not grip.from then GameTooltip:Hide() end end)
end
-- Asks once more, so a stray click does not cut the run in two.
local function restart()
    if not run() then P.say("No run to reset yet",.75,.78,.86)
    elseif P.sure and GetTime()<P.sure then
        P.sure,P.note=nil,nil
        ForeverQOLFarming.newRun()
        P.say("New run started",.4,1,.5)
    else P.sure=GetTime()+5;P.say("Click again to start a new run",1,.82,.25) end
    P.refresh()
end
-- The arrow leads past the bosses. On the way to the exit it does not.
local function following() return T.on and T.manual~=wayOut and T.target()~=wayOut or false end
local function build()
    measure()
    frame=CreateFrame("Frame","ForeverQOLDungeonPanel",UIParent,"BackdropTemplate")
    frame:SetSize(WIDE,200);frame:SetFrameStrata("MEDIUM");frame:SetToplevel(true)
    frame:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    look()
    frame:SetMovable(true);frame:SetClampedToScreen(true);frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",function(self) if not locked() and not ForeverQOLDB.bossPanelLocked then P.moving=true;self:StartMoving() end end)
    frame:SetScript("OnDragStop",function(self)
        if not P.moving then return end
        P.moving=nil
        self:StopMovingOrSizing()
        local x,y=self:GetLeft(),self:GetTop()
        if x and y then ForeverQOLDB.bossPanelAt={x=x,y=y} end
        P.place()
    end)
    titleText=font(frame,12,1,.82,0);titleText:SetPoint("TOPLEFT",PAD,-8);titleText:SetWidth(WIDE-PAD-62);titleText:SetJustifyH("LEFT")
    -- Where there is more than one run, the name opens the choice.
    local name=CreateFrame("Button",nil,frame);P.name=name;name:SetPoint("TOPLEFT",PAD,-5);name:SetSize(WIDE-PAD-62,19)
    name.arrow=name:CreateTexture(nil,"OVERLAY");name.arrow:SetSize(12,12)
    name.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow");name.arrow:SetRotation(-math.pi/2)
    name:RegisterForDrag("LeftButton")
    name:SetScript("OnDragStart",function() frame:GetScript("OnDragStart")(frame) end)
    name:SetScript("OnDragStop",function() frame:GetScript("OnDragStop")(frame) end)
    name:SetScript("OnClick",function()
        GameTooltip:Hide()
        if P.sample or not T.hasRuns(ns.RouteBook.here()) then return end
        if ask and ask:IsShown() and ask.docked then ask.open=nil;ask:Hide() else T.ask(true,true) end
    end)
    name:SetScript("OnEnter",function(self)
        if P.sample or not T.hasRuns(ns.RouteBook.here()) then return end
        titleText:SetTextColor(1,1,1);tip(self)
        GameTooltip:SetText("Change the run",1,.82,.25);GameTooltip:AddLine("The bosses, their order and the arrow follow the run you pick.",1,1,1,true);GameTooltip:Show()
    end)
    name:SetScript("OnLeave",function() titleText:SetTextColor(1,.82,0);GameTooltip:Hide() end)
    local x=CreateFrame("Button",nil,frame,"UIPanelCloseButton");x:SetSize(18,18);x:SetPoint("TOPRIGHT",-4,-4)
    local cog=CreateFrame("Button",nil,frame);cog:SetSize(13,13);cog:SetPoint("RIGHT",x,"LEFT",-4,0)
    cog:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    cog:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton","ADD")
    cog:SetScript("OnClick",options)
    cog:SetScript("OnEnter",function(self) tip(self);GameTooltip:SetText("New run, which run, arrow, skull mark, background and size",1,.82,0);GameTooltip:Show() end)
    cog:SetScript("OnLeave",function() GameTooltip:Hide() end)
    again=CreateFrame("Button",nil,frame);again:SetSize(16,16);again:SetPoint("RIGHT",cog,"LEFT",-3,0)
    again.icon=ForeverQOLCreateSettingsIcon(again,"Reset",16);again.icon:SetPoint("CENTER")
    again:SetScript("OnClick",function() if P.sample then P.say("This is only an example",.75,.78,.86) else restart() end end)
    again:SetScript("OnEnter",function(self)
        self.over=true;P.refresh()
        tip(self);GameTooltip:SetText("Reset the run",1,.82,.25)
        GameTooltip:AddLine("Starts a new run from when you last walked in, or from now if you never left. The run before that stays in your history.",1,1,1,true)
        GameTooltip:AddLine("Click twice. This only resets the count, not the dungeon.",.7,.76,.85,true)
        GameTooltip:Show()
    end)
    again:SetScript("OnLeave",function(self) self.over=nil;P.refresh();GameTooltip:Hide() end)
    x:SetScript("OnClick",function() if P.sample then P.preview(false);return end;P.closed=ns.RouteBook.here() or true;P.hide();print("FQ Routes - "..((not ForeverQOLLootDice or ForeverQOLLootDice()) and "Shift + right-click the loot rolls dice or type" or "Type").." /fqroute bosses to open this screen again."..(T.on and " /fqroute arrow off stops the arrow." or "")) end)
    status=CreateFrame("Button",nil,frame);status:SetSize(WIDE-PAD*2,14)
    status.text=font(status,10,.75,.75,.75);status.text:SetPoint("LEFT",13,0);status.text:SetWidth(WIDE-PAD*2-13);status.text:SetJustifyH("LEFT")
    -- Green, orange or red: does the arrow know where you are?
    local function lamp(size,layer)
        local t=status:CreateTexture(nil,layer);t:SetSize(size,size);t:SetPoint("CENTER",status,"LEFT",5,0)
        pcall(function()
            local m=status:CreateMaskTexture();m:SetAllPoints(t)
            m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE");t:AddMaskTexture(m)
        end)
        return t
    end
    lamp(10,"BACKGROUND"):SetColorTexture(0,0,0,.8);status.light=lamp(8,"ARTWORK")
    status:SetScript("OnClick",function() if not P.sample then ns.RouteBook.controls() end end)
    status:SetScript("OnEnter",function(self)
        if P.sample then return end
        tip(self);GameTooltip:SetText("Position tracker",1,.82,.25)
        GameTooltip:AddLine("Green: the arrow knows where you are.",.3,1,.4,true)
        GameTooltip:AddLine("Orange: it is finding you. Hold the camera still for a moment.",1,.62,.15,true)
        GameTooltip:AddLine("Red: it cannot find you, the text says why.",1,.35,.3,true)
        local points=ns.RouteBook.recorded()
        GameTooltip:AddLine(points and ("Recording this run, %d points."):format(points) or "This run is not being recorded.",.72,.78,.86,true)
        if ns.RouteBook.blocked() then GameTooltip:AddLine("Something else is tracked on the map, and the tracker needs that marker. Click to clear it.",1,1,1,true) end
        if ns.DungeonLog.on() then GameTooltip:AddLine("Combat log is on: this run is saved in the Logs folder.",.4,1,.5,true)
        else GameTooltip:AddLine("Combat log is off.",1,.6,.45,true) end
        GameTooltip:Show()
    end)
    status:SetScript("OnLeave",function() GameTooltip:Hide() end)
    -- Only there once every boss on the route is dead.
    go=button(frame,"Start a new run",WIDE-PAD*2);go:SetHeight(20);go:Hide()
    go:SetScript("OnClick",restart)
    P.lead=button(frame,"Start route",(WIDE-PAD*2-4)/2);P.lead:SetHeight(20)
    P.lead:SetScript("OnClick",function()
        if P.sample then P.say("This is only an example",.75,.78,.86);return end
        if following() then T.off() else T.start() end
        P.refresh()
    end)
    P.lead:SetScript("OnEnter",function(self)
        tip(self);GameTooltip:SetText(following() and "Stop route" or "Start route",1,.82,.25)
        GameTooltip:AddLine(following() and "Puts the arrow away." or "The arrow leads you from boss to boss, in the order of the numbers.",1,1,1,true)
        GameTooltip:AddLine("Double-click a boss to go straight there, without the ones before it.",.7,.76,.85,true)
        GameTooltip:Show()
    end)
    P.lead:SetScript("OnLeave",function() GameTooltip:Hide() end)
    extras={}
    for i,b in ipairs({wayOut,vaelan}) do
        local e=button(frame,b.label or b.name,WIDE-PAD*2)
        e:SetHeight(20);e.stop=b;extras[i]=e
        e:SetScript("OnClick",function()
            if P.sample then P.say("This is only an example",.75,.78,.86);return end
            -- Vaelan came up by himself: a click sends him away and the bosses go on.
            if b==wayOut and T.pastLever(ns.RouteBook.here()) then P.say("On to the exit.")
            elseif T.target()==b and T.manual~=b then T.passed=T.passed or {};T.passed[b.key]=true;T.replan=true
            elseif T.target()==b or T.manual==b then T.off() else T.start(b) end
            P.refresh()
        end)
        e:SetScript("OnEnter",function(self)
            tip(self);GameTooltip:SetText(b.label or b.name,1,.82,.25)
            if b==wayOut then GameTooltip:AddLine("Shows the arrow to the exit of the dungeon.",1,1,1,true)
                local tip=quicker[ns.RouteBook.here() or 0];if tip then GameTooltip:AddLine(tip.way..". Leaving the party puts you outside after a minute.",.4,1,.5,true) end
            else
                local state,q=seal()
                GameTooltip:AddLine(state=="ready" and "Seal of Ascension is ready to hand in. Shows the arrow to Vaelan."
                    or state=="none" and "Starts Seal of Ascension, the quest for the Upper Blackrock Spire key."
                    or q==4743 and "Not ready yet: forge the seal at Emberstrife, in the Wyrmbog in Dustwallow Marsh."
                    or "Not ready yet: he wants the three gemstones and the Unadorned Seal of Ascension.",1,1,1,true)
                GameTooltip:AddLine("He is disguised as an orc, the Scarshield Infiltrator.",.7,.76,.85,true)
            end
            GameTooltip:Show()
        end)
        e:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    foot={}
    for i,name in ipairs({"Time","Bosses","Gold"}) do
        local h=font(frame,10,1,.82,0);h:SetText(name)
        local v=font(frame,12,1,1,1)
        local wide,at=(WIDE-PAD*2)/3,PAD+(i-1)*(WIDE-PAD*2)/3
        h:SetWidth(wide);v:SetWidth(wide);h:SetJustifyH("LEFT");v:SetJustifyH("LEFT")
        h:SetPoint("TOPLEFT",at,-BAND-4);v:SetPoint("TOPLEFT",at,-BAND-16)
        foot[i]={h,v}
    end
    purse=CreateFrame("Frame",nil,frame);purse:SetSize((WIDE-PAD*2)/3,28)
    purse:SetPoint("TOPLEFT",PAD+(WIDE-PAD*2)*2/3,-BAND-3);purse:EnableMouse(true)
    purse:SetScript("OnEnter",function(self)
        local F,r=ForeverQOLFarming,run()
        if not r or not F or not F.worth then return end
        local total,raw,loot,missing,made=F.worth(r)
        if not total then return end
        tip(self);GameTooltip:SetText("Gold this run",1,.82,0)
        GameTooltip:AddDoubleLine("Coins looted",F.cash(raw),1,1,1,1,1,1)
        GameTooltip:AddDoubleLine("Loot at vendor value",F.cash(loot),1,1,1,1,1,1)
        if (made or 0)>0 then GameTooltip:AddDoubleLine("Disenchanted, at auction price",F.cash(made),1,1,1,1,1,1) end
        if r.repairs>0 then GameTooltip:AddDoubleLine("Repairs","-"..F.cash(r.repairs),1,1,1,1,.6,.45) end
        GameTooltip:AddDoubleLine("Total",F.cash(total),1,.82,0,1,.82,0)
        if missing>0 then GameTooltip:AddLine(missing.." items without a price yet",.7,.7,.7) end
        GameTooltip:Show()
    end)
    purse:SetScript("OnLeave",function() GameTooltip:Hide() end)
    purse:RegisterForDrag("LeftButton")
    purse:SetScript("OnDragStart",function() frame:GetScript("OnDragStart")(frame) end)
    purse:SetScript("OnDragStop",function() frame:GetScript("OnDragStop")(frame) end)
    -- The list folds: what is dead and what comes much later stays out of sight.
    local function fold()
        local b=CreateFrame("Button",nil,frame);b:SetSize(140,18)
        b.sign=b:CreateTexture(nil,"ARTWORK");b.sign:SetSize(12,12);b.sign:SetPoint("LEFT",1,0)
        b.sign:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
        b.words=font(b,11,.70,.72,.76);b.words:SetPoint("LEFT",17,0);b.words:SetJustifyH("LEFT")
        b:SetScript("OnEnter",function(self) self.words:SetTextColor(1,.86,.40) end)
        b:SetScript("OnLeave",function(self) self.words:SetTextColor(.70,.72,.76) end)
        b:SetScript("OnClick",function()
            if locked() then P.say("Opens after the fight",1,.82,.25);return end
            P.open=not P.open;P.refresh()
        end)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart",function() frame:GetScript("OnDragStart")(frame) end)
        b:SetScript("OnDragStop",function() frame:GetScript("OnDragStop")(frame) end)
        return b
    end
    P.head,P.more=fold(),fold()
    P.head:SetPoint("TOPLEFT",PAD-3,-25)
    rule=frame:CreateTexture(nil,"ARTWORK");rule:SetHeight(1);rule:SetColorTexture(.62,.52,.30,.45)
    rule:SetPoint("TOPLEFT",PAD,-TOP+5);rule:SetPoint("TOPRIGHT",-PAD,-TOP+5)
    rareText=font(frame,10,1,.82,0);rareText:SetText("Rare and optional");rareText:SetJustifyH("LEFT")
    -- Rares walk around. One click looks for all of them, as often as you like on the way in.
    local f=CreateFrame("Button","ForeverQOLFindRare",frame,"SecureActionButtonTemplate")
    P.finder=f
    -- A spyglass after the last of them, the same size as a portrait.
    f:SetSize(SIZE,SIZE)
    local glass=f:CreateTexture(nil,"ARTWORK");glass:SetPoint("TOPLEFT",1,-1);glass:SetPoint("BOTTOMRIGHT",-1,1)
    glass:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03");glass:SetTexCoord(.08,.92,.08,.92)
    f.edges=rim(f);edge(f,1,.80,.25,.9)
    local shine=f:CreateTexture(nil,"HIGHLIGHT");shine:SetAllPoints();shine:SetColorTexture(1,1,1,.22)
    f:RegisterForClicks("AnyDown","AnyUp");f:SetAttribute("type1","macro")
    f:SetScript("PreClick",function(_,_,down) if not P.sample then ask_for(nil,down) end end)
    f:SetScript("PostClick",function(_,key,down)
        if down or key~="LeftButton" then return end
        if P.sample then P.say("This is only an example",.75,.78,.86);return end
        local id=ns.RouteBook.here()
        if not id then return end
        if not found(nil) then P.say("No rare in range",1,.6,.45);return end
        local b=T.whichRare(id)
        if b then P.picked,P.pickedAt,T.rareIs,seen[b.key]=b,GetTime(),b,true end
        if read(UnitIsDead,"target")==true then P.say("That rare is dead",.6,.6,.6)
        else P.say((b and b.name or "A rare").." is up: targeted",.4,1,.5) end
    end)
    f:HookScript("OnEnter",function(self)
        tip(self);GameTooltip:SetText("Find rare",1,.82,.25)
        GameTooltip:AddLine("Targets the rare that is up, as soon as the game has him in range. Click again while you run in, also in combat.",1,1,1,true)
        for _,b in ipairs(P.list or {}) do if b.rare then GameTooltip:AddLine(b.name,.7,.76,.85) end end
        GameTooltip:Show()
    end)
    f:HookScript("OnLeave",function() GameTooltip:Hide() end)
    local tick=0
    frame:SetScript("OnUpdate",function(_,dt)
        tick=tick+dt
        if art~=false and (queue[1] or art and art.npc) then
            wait=(wait or 0)+dt
            if wait>.1 then wait=0;fetch(GetTime()) end
        end
        if tick<.5 and not T.dirty and not P.stale then return end
        tick=0;P.refresh()
    end)
    frame:HookScript("OnHide",function()
        if ns.BossLoot then ns.BossLoot.hide() end
        if ask and ask.docked then ask.open=nil;ask:Hide() end
    end)
    buildGrip()
    P.place()
    frame:Hide()
end
-- Everything that depends on the width of the screen or on the row of numbers.
-- Time, bosses and gold: at the top, or below the list.
function P.numbers(y)
    local inner,on=WIDE-PAD*2,ForeverQOLDB.bossPanelInfo~=false
    for i,pair in ipairs(foot) do
        for k,t in ipairs(pair) do
            t:SetWidth(inner/3);t:SetShown(on)
            t:ClearAllPoints();t:SetPoint("TOPLEFT",PAD+(i-1)*inner/3,y-(k==1 and 4 or 16))
        end
    end
    purse:SetWidth(inner/3);purse:SetShown(on)
    purse:ClearAllPoints();purse:SetPoint("TOPLEFT",PAD+inner*2/3,y-3)
end
local function arrange()
    measure()
    local inner=WIDE-PAD*2
    frame:SetWidth(WIDE)
    titleText:SetWidth(WIDE-PAD-62);P.name:SetWidth(WIDE-PAD-62)
    status:SetWidth(inner);status.text:SetWidth(inner-13);go:SetWidth(inner)
    P.numbers(-BAND)
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT",PAD,-TOP+5);rule:SetPoint("TOPRIGHT",-PAD,-TOP+5)
    foot[2][1]:SetText(P.listed() and "Gold / hour" or "Bosses")
    P.head:SetShown(P.listed());P.more:Hide()
    P.finder:SetSize(P.listed() and 19 or SIZE,P.listed() and 19 or SIZE)
    grip:SetShown(not ForeverQOLDB.bossPanelLocked)
end
function P.place()
    if locked() then P.due=true;return end
    arrange()
    local at=ForeverQOLDB.bossPanelAt
    local size=ForeverQOLDB.bossPanelScale
    frame:SetScale(type(size)=="number" and max(.6,min(1.6,size)) or 1)
    frame:ClearAllPoints()
    if type(at)=="table" and type(at.x)=="number" and type(at.y)=="number" then frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",at.x,at.y)
    else frame:SetPoint("RIGHT",UIParent,"RIGHT",-60,120) end
end
function P.hide()
    if not frame then return end
    if locked() then P.due,P.hideDue=true,true;print("FQ Routes - The boss screen closes after combat.");return end
    P.hideDue=nil
    P.real()
    frame:Hide()
    if ns.RefreshSettings then ns.RefreshSettings() end
end
-- Back from the example to the real screen.
function P.real()
    if not P.sample then return end
    P.sample,P.note=nil,nil
    P.outline:Hide()
    frame:SetFrameStrata("MEDIUM")
end
-- An example with made-up progress, to set up the place and look of the screen
-- anywhere. In a dungeon the real screen does that job.
function P.preview(on)
    if not on then if P.sample then P.hide() end;return end
    if locked() then return end
    local id=ns.RouteBook.here()
    if id and T.list(id) then P.show(true);return end
    if not frame then build() end
    P.outline=P.outline or ForeverQOLExampleOutline(frame,-4,4,4,-4,12,"Boss screen")
    P.outline:Mark(ForeverQOLDB.bossPanelLocked)
    P.sample,P.note=SAMPLE,nil
    -- Above our settings window, which stands in the DIALOG layer.
    frame:SetFrameStrata("FULLSCREEN")
    frame:Show()
    P.refresh()
end
function P.flip() if frame and frame:IsShown() then P.hide() else P.preview(true) end end
-- Opens or closes the screen by hand. Outside a dungeon this is the example, to set up
-- its place and look.
function P.here() local id=ns.RouteBook.here();return id and T.list(id) and true or false end
function P.toggle()
    if not P.here() then P.flip()
    elseif P.isShown() then P.hide()
    else
        P.show(true)
        if locked() then print("FQ Routes - The boss screen opens after combat.") end
    end
end
-- The switches and choices of the settings page.
local keys={columns="bossPanelColumns",info="bossPanelInfo",numbers="bossPanelNumbers",locked="bossPanelLocked",skull="bossSkull",style="bossPanelStyle",lines="bossPanelLines"}
function P.set(key,v)
    ForeverQOLDB[keys[key]]=v
    if P.sample then P.outline:Mark(ForeverQOLDB.bossPanelLocked) end
    if frame then P.place();P.refresh() end
end
function P.columns() measure();return COLS end
function P.reset()
    for _,key in ipairs({"bossPanelAt","bossPanelScale","bossPanelOpacity","bossPanelColumns","bossPanelInfo","bossPanelNumbers","bossPanelLocked","bossPanelStyle","bossPanelLines"}) do ForeverQOLDB[key]=nil end
    if frame then look();P.place();P.refresh() end
    if P.sample then P.outline:Mark(false) end
    if ns.BossLoot then ns.BossLoot.look() end
end
function P.size() return type(ForeverQOLDB.bossPanelScale)=="number" and max(.6,min(1.6,ForeverQOLDB.bossPanelScale)) or 1 end
P.shade=opacity
function P.opacity(v)
    ForeverQOLDB.bossPanelOpacity=max(0,min(1,v))
    if frame then look() end
    if ask then dressAsk() end
    if ns.RefreshSettings then ns.RefreshSettings() end
end
function P.resize(v)
    local old=type(ForeverQOLDB.bossPanelScale)=="number" and ForeverQOLDB.bossPanelScale or 1
    v=max(.6,min(1.6,v))
    ForeverQOLDB.bossPanelScale=v
    local at=ForeverQOLDB.bossPanelAt
    if type(at)=="table" and at.x and at.y then at.x,at.y=at.x*old/v,at.y*old/v end
    if frame then P.place() end
    if ask then dressAsk() end
    if ns.BossLoot then ns.BossLoot.look() end
    if ns.RefreshSettings then ns.RefreshSettings() end
end
local function clock(s)
    s=floor(s or 0)
    if s>=3600 then return ("%d:%02d:%02d"):format(s/3600,s/60%60,s%60) end
    return ("%d:%02d"):format(s/60,s%60)
end
-- The lines of the list: who is alive, in the order of the arrow, as many as fit. Unfolded
-- it has everyone, with the dead and the optional ones.
local function lines(id,list,sample)
    if P.open then return list,0 end
    local out,first,alive={},nil,0
    for i,b in ipairs(list) do
        local dead,want
        if sample then dead,want=i<=2,i<=P.main
        else dead,want=T.dead(id,b),T.onRoute(id,b) or i<=P.main or seen[b.key] end
        if not dead then alive=alive+1 end
        if not dead and want then
            out[#out+1]=b
            if not sample and T.target()==b then first=#out end
        end
    end
    local most=P.lines()
    -- He is always in sight, also when you went straight to one of the last.
    if first and first>most then table.insert(out,1,table.remove(out,first)) end
    for i=#out,most+1,-1 do out[i]=nil end
    -- The dead ones are in the count above the list already.
    return out,alive-#out
end
-- A box of the grid or a line of the list.
local function shape(c,listed)
    if c.listed==listed then return end
    c.listed,c.px=listed,nil
    c:SetSize(listed and WIDE-12 or SIZE,listed and LINE or SIZE)
    c.art:ClearAllPoints()
    if listed then c.art:SetSize(22,22);c.art:SetPoint("LEFT",9,0) else c.art:SetSize(SIZE,SIZE);c.art:SetPoint("TOPLEFT") end
    for _,t in ipairs({c.glow,c.bar,c.line,c.label,c.note,c.shine}) do t:SetShown(listed) end
    c.tick:SetSize(listed and 15 or 18,listed and 15 or 18)
end
local LIGHTS={ok={.15,.9,.3},wait={1,.58,.05},bad={.95,.15,.12},off={.45,.47,.52}}
function P.refresh()
    if not frame or not frame:IsShown() then return end
    local sample=P.sample
    local id=sample or ns.RouteBook.here()
    local list=id and T.list(id)
    if not list then if not locked() then frame:Hide() end;return end
    local calm=not locked()
    if not calm then P.due=true end
    local w=not sample and ns.RouteBook.wing() or nil
    if not sample and (P.orderMap~=map or P.orderID~=id or P.orderWing~=w) then
        P.orderID,P.order=id,T.order(id,T.lastFix)
        P.orderMap,P.orderWing=map,w
    end
    -- The boxes cannot change during a fight, so neither may the list behind them.
    if calm or not P.list or P.listID~=id then
        -- Rare and optional bosses go below the others, in a group of their own.
        local all,rest={},{}
        for _,b in ipairs(T.shown(id)) do if b.optional then rest[#rest+1]=b else all[#all+1]=b end end
        -- In the order the arrow visits them: the first box is the first boss.
        local at={}
        for i,b in ipairs(all) do at[b]=100+i end
        for i,b in ipairs(not sample and P.order or {}) do if at[b] then at[b]=i end end
        table.sort(all,function(a,b) return at[a]<at[b] end)
        P.main=#all
        for _,b in ipairs(rest) do all[#all+1]=b end
        P.list,P.listID=all,id
    end
    list=P.list
    if not sample then T.located(id,{key=""});bodies(id) end
    T.dirty,P.stale=nil,nil
    local chosen=not sample and T.choice(id)
    titleText:SetText(chosen and chosen.short or not sample and ns.RouteBook.side(id) or ns.RouteBook.name(id))
    local runs=not sample and T.hasRuns(id)
    P.name.arrow:SetShown(runs)
    titleText:SetWidth(WIDE-PAD-62-(runs and 13 or 0))
    if runs then P.name.arrow:ClearAllPoints();P.name.arrow:SetPoint("LEFT",min(WIDE-PAD-74,titleText:GetStringWidth()+1),-1) end
    -- Red while it waits for the second click.
    if P.sure and GetTime()<P.sure then again.icon:SetVertexColor(1,.35,.25)
    elseif again.over then again.icon:SetVertexColor(1,1,1)
    else again.icon:SetVertexColor(1,.82,.25,(sample or run()) and 1 or .4) end
    -- Number the default route once some of it is known.
    local place={}
    local n=0
    local left=false
    for _,b in ipairs(not sample and P.order or {}) do
        if here(b,ns.RouteBook.wing()) and T.onRoute(id,b) then n=n+1;place[b]=n;left=left or not b.silent and not T.dead(id,b) end
    end
    -- Everything the arrow can lead to is dead: offer a new run instead.
    P.done=n>0 and not left and run()~=nil
    local down,total=0,0
    local step=SIZE+GAP
    local rows=math.ceil(P.main/COLS)
    local rareY=-TOP-rows*step-(rows>0 and 1 or 0)
    local hunt=sweep(list)
    local head=14
    local extra=#list-P.main
    if calm then
        P.finder:SetShown(hunt~=nil)
        local act=not sample and hunt or nil
        if P.finder.act~=act then P.finder.act=act;P.finder:SetAttribute("macrotext1",act) end
        P.finder:ClearAllPoints();P.finder:SetPoint("TOPLEFT",PAD+(extra%COLS)*step,rareY-head-floor(extra/COLS)*step)
        if hunt then extra=extra+1 end
    end
    -- The list shows some of them, the count is about all.
    local listed,index,hidden=P.listed(),{},0
    for i,b in ipairs(list) do
        index[b]=i
        local route,dead
        if sample then route,dead=i<=P.main,i<=2 else route,dead=T.onRoute(id,b),T.dead(id,b) end
        if route and (dead or not b.silent) then total=total+1;if dead then down=down+1 end end
    end
    local shown=list
    if listed then
        if calm or not P.rows or P.rowsID~=id then P.rows,P.hidden=lines(id,list,sample);P.rowsID=id end
        shown,hidden=P.rows,P.hidden
    end
    for n,b in ipairs(shown) do
        local i=index[b] or n
        local c=calm and cell(n) or cells[n]
        if not c then break end
        if calm then
            -- Only while nothing is locked: these buttons are protected.
            shape(c,listed)
            local k,y=i-1,-TOP
            if i>P.main then k,y=i-1-P.main,rareY-head end
            local px,py=PAD+(k%COLS)*step,y-floor(k/COLS)*step
            if listed then px,py=6,-TOP-(n-1)*LINE end
            if c.px~=px or c.py~=py then c.px,c.py=px,py;c:ClearAllPoints();c:SetPoint("TOPLEFT",px,py) end
        end
        if calm and (c.boss~=b or c.skull~=skull() or c.sample~=sample) then
            c.boss,c.skull,c.sample=b,skull(),sample
            -- A click on the example must not touch your target.
            c:SetAttribute("macrotext1",not sample and macro(b) or nil)
        end
        local dead,route,there,lead,mine,up,wish,spot
        if sample then
            -- Two dead, the arrow on the third, the fifth targeted, a rare one up.
            route,there=i<=P.main,true
            dead,lead,mine,up,wish=i<=2,i==3,i==5,i==P.main+1,i==4
            spot=route and not dead and i
        else
            dead,route,there=T.dead(id,b),T.onRoute(id,b),T.located(id,b)
            lead,mine=T.target()==b,targeted(b)
            up=b.optional and seen[b.key] and not dead
            wish=not dead and ns.DungeonTargets and ns.DungeonTargets(b.npc,b.name)~=nil or false
            spot=not dead and place[b]
        end
        if ForeverQOLDB.bossPanelNumbers==false then spot=nil end
        local look=b.npc and display(b.npc)
        local drawn=look and type(SetPortraitTextureFromCreatureDisplayID)=="function" and pcall(SetPortraitTextureFromCreatureDisplayID,c.face,look)
        c.face:SetShown(drawn and true or false);c.initials:SetShown(not drawn);c.initials:SetText(initials(b.name))
        if c.face.SetDesaturated then c.face:SetDesaturated(dead or not there) end
        c.face:SetAlpha(dead and .4 or not there and .5 or route and 1 or .7)
        c.tick:SetShown(dead)
        c.wish:SetShown(wish)
        c.number:SetText(spot and tostring(spot) or "");c.badge:SetShown(spot and true or false)
        if up then
            if c.face.SetDesaturated then c.face:SetDesaturated(false) end
            c.face:SetAlpha(1)
        end
        c.halo:SetShown(lead or mine)
        if lead then c.halo:SetColorTexture(1,.80,.15,1) elseif mine then c.halo:SetColorTexture(1,.25,.20,1) end
        if (lead or mine) and not dead then
            if c.face.SetDesaturated then c.face:SetDesaturated(false) end
            c.face:SetAlpha(1)
        end
        if lead then edge(c,1,.80,.15)
        elseif mine then edge(c,1,.25,.20)
        elseif dead then edge(c,.20,.42,.22)
        elseif up then edge(c,.35,1,.40)
        elseif route and there then edge(c,.60,.51,.34)
        elseif there then edge(c,.40,.38,.35)
        else edge(c,.27,.27,.28) end
        if listed then
            c.halo:Hide();c.label:SetText(b.name)
            c.bar:SetShown(lead or mine)
            if lead then c.bar:SetColorTexture(1,.80,.15,1);c.glow:SetColorTexture(1,.80,.25,.16);c.label:SetTextColor(1,.86,.35)
            elseif mine then c.bar:SetColorTexture(1,.25,.20,1);c.glow:SetColorTexture(1,.25,.20,.13);c.label:SetTextColor(1,.62,.55)
            else
                c.glow:SetColorTexture(0,0,0,0)
                if dead then c.label:SetTextColor(.50,.52,.55) elseif route and there then c.label:SetTextColor(.93,.94,.97) else c.label:SetTextColor(.68,.70,.74) end
            end
            c.note:SetText(dead and "" or up and "|cff59ff66is up|r" or not route and (b.optional and "optional" or "skipped") or not there and "no route" or spot and "|cffd9b64e"..spot.."|r" or "")
            -- The portrait is too small here to carry the number as well.
            c.number:SetText("");c.badge:Hide()
        end
        if calm then c:Show() end
    end
    if calm then for i=#shown+1,#cells do cells[i]:Hide() end end
    extra=#list-P.main+(hunt and 1 or 0)
    local y=extra>0 and rareY-head-math.ceil(extra/COLS)*step or rareY
    if listed then
        y=-TOP-#shown*LINE
        P.head.words:SetText(("%d / %d defeated"):format(down,total));P.head.sign:SetRotation(P.open and -math.pi/2 or 0)
        local tail=hidden>0 or P.open
        P.more.words:SetText(P.open and "Show less" or ("%d more"):format(hidden));P.more.sign:SetRotation(P.open and math.pi/2 or -math.pi/2)
        if calm then
            P.finder:ClearAllPoints();P.finder:SetPoint("TOPRIGHT",-PAD,-25)
            P.more:SetShown(tail);P.more:ClearAllPoints();P.more:SetPoint("TOPLEFT",PAD-3,y-2)
        end
        if tail then y=y-21 end
        if calm then
            rule:ClearAllPoints();rule:SetPoint("TOPLEFT",PAD,y-2);rule:SetPoint("TOPRIGHT",-PAD,y-2)
            P.numbers(y-2)
        end
        y=ForeverQOLDB.bossPanelInfo~=false and y-38 or y-8
        extra=0
    end
    if calm then
        rareText:SetShown(extra>0);rareText:ClearAllPoints();rareText:SetPoint("TOPLEFT",PAD,rareY)
        go:SetShown(P.done==true and not T.on)
        go:ClearAllPoints();go:SetPoint("TOPLEFT",PAD,y)
    end
    if P.done and not T.on then y=y-24 end
    local stops=sample and {wayOut} or T.stops(id)
    -- Route and exit share a row. Vaelan, where he is, has the one below.
    local half=(WIDE-PAD*2-4)/2
    P.lead:SetText(following() and "Stop route" or "Start route")
    if calm then P.lead:SetWidth(half);P.lead:ClearAllPoints();P.lead:SetPoint("TOPLEFT",PAD,y) end
    for _,e in ipairs(extras) do
        local b=e.stop
        local on=b==wayOut or stops[1]==b
        local mark=""
        if b==vaelan then
            local state=seal()
            mark="|TInterface\\GossipFrame\\"..(state=="ready" and "ActiveQuestIcon" or state=="none" and "AvailableQuestIcon" or "IncompleteQuestIcon")..":14:14|t "
        end
        e:SetText((T.target()==b and "|cffffd84a> |r" or "")..mark..(b.label or b.name))
        if calm then
            local exit=b==wayOut
            e:SetShown(on);e:SetWidth(exit and half or WIDE-PAD*2)
            e:ClearAllPoints();e:SetPoint("TOPLEFT",exit and PAD+half+4 or PAD,exit and y or y-24)
        end
    end
    y=y-(stops[2] and 48 or 24)
    if calm then status:ClearAllPoints();status:SetPoint("TOPLEFT",PAD,y) end
    local note,bad,light
    if sample then note,light="Only an example","ok" else note,bad,light=ns.RouteBook.status() end
    local glow=LIGHTS[light] or LIGHTS.off
    status.light:SetColorTexture(glow[1],glow[2],glow[3],1)
    if P.note and GetTime()<P.noteUntil then
        status.text:SetText(P.note);status.text:SetTextColor(P.noteColor[1],P.noteColor[2],P.noteColor[3])
    else
        P.note=nil
        status.text:SetText(note);status.text:SetTextColor(bad and 1 or light=="wait" and 1 or .72,bad and .55 or light=="wait" and .8 or .78,bad and .42 or light=="wait" and .5 or .86)
    end
    if sample then
        foot[1][2]:SetText("24:10");foot[2][2]:SetText(listed and "30|cffffd84ag|r" or ("%d / %d"):format(down,total))
        foot[3][2]:SetText("12|cffffd84ag|r 40|cffc8d0dcs|r")
        if calm then frame:SetHeight(-y+21) end
        return
    end
    local r=run()
    if r and r.map~=id then r=nil end
    foot[1][2]:SetText(r and clock(r.seconds) or "--")
    foot[2][2]:SetText(("%d / %d"):format(down,total))
    -- Coins plus loot at vendor value, the same total as the gold page.
    local F=ForeverQOLFarming
    local coins=r and (F and F.worth and F.worth(r) or r.raw)
    foot[3][2]:SetText(type(coins)=="number" and ("%d|cffffd84ag|r %02d|cffc8d0dcs|r"):format(floor(coins/10000),floor(coins/100)%100) or "--")
    -- Too early in the run one good drop would promise a fortune.
    if listed then foot[2][2]:SetText(type(coins)=="number" and r.seconds and r.seconds>=60 and ("%d|cffffd84ag|r"):format(floor(coins*3600/r.seconds/10000+.5)) or "--") end
    if calm then frame:SetHeight(-y+21) end
end
function P.show(force)
    local id=ns.RouteBook.here()
    if locked() then P.due=true;if id and T.list(id) and (force or ForeverQOLDB.dungeonPanel~=false and P.closed~=id) then P.showDue,P.hideDue=true,nil end;return end
    if not id or not T.list(id) or not ForeverQOLDB then if frame and not P.sample then frame:Hide() end return end
    if not force and (ForeverQOLDB.dungeonPanel==false or P.closed==id) then return end
    if force then P.closed=nil end
    if not frame then build() end
    P.real()
    frame:Show()
    P.refresh()
end
function P.isShown() return frame~=nil and frame:IsShown() and not P.sample end
function ForeverQOLToggleDungeonPanel()
    ForeverQOLDB.dungeonPanel=ForeverQOLDB.dungeonPanel==false
    if ForeverQOLDB.dungeonPanel then P.show(true) else P.hide() end
end
-- Optional combat log for every dungeon visit, so nobody has to remember
-- /combatlog. Only a log started here is stopped again.
local L={}
ns.DungeonLog=L
local function logging() return read(LoggingCombat)==true end
L.on=logging
local function start(try)
    if not ForeverQOLDB.dungeonLog or not ns.RouteBook.here() or not T.list(ns.RouteBook.here()) then return end
    if logging() then
        if try then print("FQ Routes - Combat log on for this dungeon.") end
        return
    end
    -- Positions are only written with the advanced option.
    if C_CVar and C_CVar.GetCVar and read(C_CVar.GetCVar,"advancedCombatLogging")=="0" then pcall(C_CVar.SetCVar,"advancedCombatLogging","1") end
    pcall(LoggingCombat,true)
    ForeverQOLDB.dungeonLogOurs=true
    try=(try or 0)+1
    -- The game may ignore the request while it is still loading.
    if try<=5 then C_Timer.After(try==1 and .5 or 3,function() start(try) end)
    else print("|cffff7755FQ Routes - The combat log did not start. Type /combatlog.|r") end
end
function L.update()
    if type(LoggingCombat)~="function" then return end
    if ForeverQOLDB.dungeonLog and ns.RouteBook.here() and T.list(ns.RouteBook.here()) then start();return end
    if not ForeverQOLDB.dungeonLogOurs then return end
    -- Keep going through a short trip outside, such as a run back after dying.
    local function stop()
        if not ForeverQOLDB.dungeonLogOurs then return end
        if ForeverQOLDB.dungeonLog and T.list(ns.RouteBook.here()) then return end
        ForeverQOLDB.dungeonLogOurs=nil
        if logging() then pcall(LoggingCombat,false);print("FQ Routes - Combat log off.") end
    end
    if ForeverQOLDB.dungeonLog then C_Timer.After(300,stop) else stop() end
end
function L.set(on)
    ForeverQOLDB.dungeonLog=on and true or nil
    L.update()
end
-- A fight at the place of a boss whose death is not reported: the arrow goes on after it.
function T.atSilent()
    local b,f=T.target(),T.lastFix
    local stop=b and b.silent and guide and guide.path[#guide.path]
    if stop and f and (stop.x-f.x)^2+(stop.y-f.y)^2<625 and math.abs(stop.z-f.z)<12 then return b end
end
function T.pass(b)
    T.passed=T.passed or {}
    if T.manual==b then
        -- Whoever went straight to him does not go back for the ones before.
        local order,at=T.order(ns.RouteBook.here()),0
        for i,o in ipairs(order) do if o==b then at=i end end
        for i=1,at do T.passed[order[i].key]=true end
        T.manual,T.ledge=nil,nil
    end
    T.passed[b.key]=true
    -- Nobody reports these, so the fight at their place counts as their end.
    if b.optional=="herd" then
        killed[b.key]=true
        local r=run()
        if r and r.map==ns.RouteBook.here() then r.found=type(r.found)=="table" and r.found or {};r.found[b.key]=true end
    end
    T.dirty,T.replan=true,true
    remember()
end
local events=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","ENCOUNTER_START","ENCOUNTER_END","BOSS_KILL",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_TARGET_CHANGED","QUEST_LOG_UPDATE"}) do events:RegisterEvent(e) end
local leftID,leftAt
-- The gold log noticed a freshly reset dungeon: every boss is alive again.
if ForeverQOLFarming then
    ForeverQOLFarming.onNewCopy=function()
        killed,killedRun,seen={},nil,{}
        T.rareIs,T.asked,P.picked=nil,nil,nil
        T.passed=nil
        -- Counted as a new run, but you already said which one it is.
        local r,c=run(),ForeverQOLDB.runChoice
        if r and type(c)=="table" and c.map==r.map then c.uid=r.uid end
        if T.on then remember() end
        T.dirty,T.replan,P.stale=true,T.on,true
        print("FQ Routes - New run started.")
    end
end
-- A rare or optional boss is up: say so once per run.
local function announce(what,mine,...)
    P.say(what,.4,1,.5)
    print("FQ Routes - "..what)
    local A=ns.RareAlert
    -- Whoever targets him already needs no box for that.
    if mine then return end
    if A and A.on() then A.show(...)
    elseif PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound,SOUNDKIT.RAID_WARNING) end
end
function T.up(id,b,unit)
    if seen[b.key] or T.dead(id,b) then return end
    seen[b.key]=true
    announce(b.name.." is up!",unit=="target",b.name,unit,b.npc and display(b.npc),T.located(id,b) and function() T.start(b) end or nil)
end
-- The game marks a rare on the minimap, long before his nameplate shows.
function T.marked(name,npc)
    local id=ns.RouteBook.here()
    if not id then return end
    if not name and not npc then local b=T.whichRare(id);if b then T.up(id,b) end;return end
    for _,b in ipairs(T.list(id) or {}) do
        if b.optional==O and (npc and npc==b.npc or name and norm(name)==norm(b.name)) then T.up(id,b);return end
    end
end
local function spot(unit)
    local id=P.isShown() and ns.RouteBook.here()
    if not id then return end
    local who,guid=text(read(UnitName,unit)),text(read(UnitGUID,unit))
    local npc=guid and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
    if not who and not npc then
        if not T.isRare(unit) or read(UnitIsDead,unit)~=false then return end
        local b,now=T.whichRare(id),GetTime()
        if b then T.up(id,b,unit);return end
        if seen["a rare"] and now-seen["a rare"]<180 then return end
        seen["a rare"]=now
        announce("A rare is up!",unit=="target",nil,unit)
        return
    end
    for _,b in ipairs(T.list(id) or {}) do
        if npc and who and not b.npc and norm(who)==norm(b.name) then face(id,b,npc) end
        if b.optional and b.optional~="aside" and b.optional~="herd" and not seen[b.key] and (npc and npc==b.npc or who and norm(who)==norm(b.name)) then
            if read(UnitIsDead,unit)~=false or T.dead(id,b) then return end
            T.up(id,b,unit)
            return
        end
    end
end
for _,e in ipairs({"NAME_PLATE_UNIT_ADDED","UPDATE_MOUSEOVER_UNIT"}) do events:RegisterEvent(e) end
events:SetScript("OnEvent",function(_,event,encounter,name,_,_,success)
    if not ForeverQOLDB then return end
    if event=="NAME_PLATE_UNIT_ADDED" then
        if text(encounter) then spot(encounter) end
        return
    elseif event=="UPDATE_MOUSEOVER_UNIT" then spot("mouseover");return end
    if event=="QUEST_LOG_UPDATE" then
        if ns.RouteBook.here()~=229 then return end
        local state=seal()
        if state==T.sealWas then return end
        T.sealWas,P.stale=state,true
        if T.on then T.replan=true
        elseif state=="ready" and T.finished==229 then
            T.finished=nil
            T.start(vaelan)
            P.say("Seal quest ready: on to Vaelan",.4,1,.5)
        end
        return
    end
    if event=="PLAYER_TARGET_CHANGED" then
        -- Not for the change that the click itself made.
        if P.picked and GetTime()-(P.pickedAt or 0)>.3 then P.picked=nil end
        P.stale=true;spot("target");return
    end
    if event=="PLAYER_REGEN_DISABLED" then
        -- Last moment before the screen locks: let go of it if it is being dragged.
        if P.moving then P.moving=nil;frame:StopMovingOrSizing() end
        P.preview(false);ns.RouteArrow.preview(false)
        if ask then ask:Hide() end
        T.fight={at=GetTime(),boss=T.atSilent()}
        return
    elseif event=="PLAYER_REGEN_ENABLED" then
        local was=T.fight
        T.fight=nil
        local b=T.atSilent() or was and was.boss
        if b and was and b==T.target() and GetTime()-was.at>=(b.optional=="herd" and 4 or 10) and read(UnitIsDeadOrGhost,"player")==false then T.pass(b) end
        if ask and ask.open and not ask.docked then ask:Show() end
        if not P.due then return end
        local hide,show=P.hideDue,P.showDue
        P.due,P.hideDue,P.showDue=nil,nil,nil
        if hide then P.hide() elseif show then P.show(true) elseif frame and frame:IsShown() then P.place();P.refresh() end
        return
    end
    if event=="PLAYER_LEAVING_WORLD" then
        leftID,leftAt=ns.RouteBook.here(),GetTime()
        if ask then ask.open=nil;ask:Hide() end
        T.stop()
        return
    end
    local id=ns.RouteBook.here()
    if event=="PLAYER_ENTERING_WORLD" then
        -- First of all: trouble with the screen must not cost the log of the run.
        L.update()
        P.preview(false);ns.RouteArrow.preview(false)
        T.finished=nil
        if id~=leftID or not leftAt or GetTime()-leftAt>1800 then killed,seen={},{};T.rareIs,T.asked,P.picked=nil,nil,nil end
        if P.closed~=id then P.closed=nil end
        if id and T.list(id) then P.show() elseif frame then P.hide() end
        -- The gold log and the recorder settle first: they know whether it is a new run.
        if id and T.list(id) then C_Timer.After(1.5,runs[id] and T.arrive or T.resume) end
        return
    end
    name=text(name)
    if not id or not name then return end
    local b=learn(id,name)
    if event=="ENCOUNTER_START" then return end
    if event=="ENCOUNTER_END" and not (public(success) and success==1) then return end
    if b then killed[b.key]=true;T.dirty,T.replan=true,T.on end
end)

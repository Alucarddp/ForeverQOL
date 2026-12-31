-- Small original textures shared by our own controls; no native UI reskinning.
local root="Interface\\AddOns\\ForeverQOL\\Textures\\"
local function font(name,size,r,g,b)
    local object=CreateFont(name)
    object:SetFont("Fonts\\FRIZQT__.TTF",size,"")
    object:SetTextColor(r or .94,g or .95,b or 1)
    return object
end
ForeverQOLUIFontSmall=font("ForeverQOLUIFontSmall",13)
ForeverQOLUIFontBody=font("ForeverQOLUIFontBody",14)
ForeverQOLUIFontTitle=font("ForeverQOLUIFontTitle",32)
ForeverQOLUIFontSection=font("ForeverQOLUIFontSection",17)
local disabled=font("ForeverQOLUIFontDisabled",13,.47,.5,.56)
function ForeverQOLStyleButton(button,selected)
    if not button.fqolStyled then
        button.fqolStyled=true
        if button.SetBackdrop then
            button:SetBackdrop(nil)
        end
        -- The template's red art shares our layer and could draw on top of it.
        -- Alpha survives the template's own texture updates on show and enable.
        for _,key in ipairs({"Left","Middle","Right","Center"}) do
            local art=button[key]
            if type(art)=="table" and art.SetAlpha and art.SetTexture then art:SetAlpha(0) end
        end
        local label=button:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        label:SetPoint("LEFT",button,"LEFT",6,0); label:SetPoint("RIGHT",button,"RIGHT",-6,0)
        label:SetJustifyH("CENTER"); label:SetWordWrap(false); label:SetMaxLines(1)
        button:SetFontString(label)
        button:SetNormalFontObject(ForeverQOLUIFontSmall)
        button:SetHighlightFontObject(ForeverQOLUIFontSmall)
        button:SetDisabledFontObject(disabled)
        -- Native HIGHLIGHT draws above OVERLAY text: an opaque hover image
        -- hides the caption. Keep all state backgrounds below our font string.
        -- SetHighlightTexture requires a non-nil asset on this client.
        -- Hide any inherited highlight without an invalid setter call.
        local inherited=button:GetHighlightTexture()
        if inherited then inherited:SetAlpha(0) end
        local hover=button:CreateTexture(nil,"BACKGROUND",nil,1)
        button.fqolHover=hover
        hover:SetAllPoints(button)
        hover:SetTexture(root.."ButtonHover.tga",nil,nil,"LINEAR"); hover:Hide()
        button:HookScript("OnEnter",function() if button:IsEnabled() then hover:Show() end end)
        button:HookScript("OnLeave",function() hover:Hide() end)
        button:HookScript("OnHide",function() hover:Hide() end)
        hooksecurefunc(button,"Disable",function() hover:Hide() end)
        hooksecurefunc(button,"SetEnabled",function(_,enabled) if not enabled then hover:Hide() end end)
        button:SetPushedTexture(root.."ButtonActive.tga")
        button:GetPushedTexture():SetDrawLayer("BACKGROUND",2)
        button:GetPushedTexture():SetTexture(root.."ButtonActive.tga",nil,nil,"LINEAR")
    end
    button:SetNormalTexture(root..(selected and "ButtonActive.tga" or "Button.tga"))
    button:GetNormalTexture():SetDrawLayer("BACKGROUND",0)
    button:GetNormalTexture():SetTexture(root..(selected and "ButtonActive.tga" or "Button.tga"),nil,nil,"LINEAR")
end

-- Shared surfaces for our own frames. Keep native game chrome untouched.
local white="Interface\\Buttons\\WHITE8X8"
local border={bgFile=white,edgeFile=white,edgeSize=1}
function ForeverQOLStyleSettingsButton(button,selected)
    button.fqolSelected=not not selected
    ForeverQOLStyleButton(button,selected)
end
function ForeverQOLStyleSettingsPanel(frame,r,g,b,a)
    frame:SetBackdrop(border)
    frame:SetBackdropColor(r or .072,g or .098,b or .139,a or .99)
    frame:SetBackdropBorderColor(.36,.47,.60,.96)
end
function ForeverQOLStylePanel(frame)
    ForeverQOLStyleSettingsPanel(frame,.048,.071,.108,.99)
end
-- Tint the header using native gradients so the edges remain sharp at UI scale.
function ForeverQOLBlueBand(t,active)
    local r,g,b=.145,.224,.324
    if active then r,g,b=.15,.37,.55 end
    if t.SetGradient and CreateColor then
        t:SetColorTexture(1,1,1,1)
        t:SetGradient("HORIZONTAL",CreateColor(r,g,b),CreateColor(.075,.118,.18))
    else t:SetColorTexture(r,g,b,1) end
end
-- A thin progress line: flat track, a fill that brightens towards the end, a lit tip.
function ForeverQOLStyleProgress(bar,r,g,b)
    if not bar.fqTip then
        bar:SetStatusBarTexture(white)
        local track=bar:CreateTexture(nil,"BACKGROUND")
        track:SetAllPoints(); track:SetColorTexture(.03,.045,.07,1)
        local fill=bar:GetStatusBarTexture()
        bar.fqTip=bar:CreateTexture(nil,"OVERLAY"); bar.fqTip:SetWidth(2)
        bar.fqTip:SetPoint("TOPRIGHT",fill,"TOPRIGHT"); bar.fqTip:SetPoint("BOTTOMRIGHT",fill,"BOTTOMRIGHT")
    end
    bar.fqTip:SetColorTexture(math.min(1,r*.5+.5),math.min(1,g*.5+.5),math.min(1,b*.5+.5),1)
    bar:SetStatusBarColor(r,g,b)
    local fill=bar:GetStatusBarTexture()
    if fill and fill.SetGradient and CreateColor then
        bar:SetStatusBarColor(1,1,1)
        fill:SetGradient("HORIZONTAL",CreateColor(r*.45,g*.45,b*.45,1),CreateColor(r,g,b,1))
    end
end
-- Input boxes in the colours of the buttons. Call it after setting the box's scripts.
function ForeverQOLStyleInput(box)
    if box.fqInput then return end
    box.fqInput=true
    for _,key in ipairs({"Left","Middle","Right"}) do
        if type(box[key])=="table" and box[key].SetAlpha then box[key]:SetAlpha(0) end
    end
    local back=box:CreateTexture(nil,"BACKGROUND",nil,1)
    back:SetPoint("TOPLEFT",-6,0); back:SetPoint("BOTTOMRIGHT",3,0); back:SetColorTexture(.025,.04,.065,1)
    local lines={}
    for i=1,4 do
        local t=box:CreateTexture(nil,"BORDER"); lines[i]=t
        if i==1 then t:SetPoint("TOPLEFT",back); t:SetPoint("TOPRIGHT",back); t:SetHeight(1)
        elseif i==2 then t:SetPoint("BOTTOMLEFT",back); t:SetPoint("BOTTOMRIGHT",back); t:SetHeight(1)
        elseif i==3 then t:SetPoint("TOPLEFT",back); t:SetPoint("BOTTOMLEFT",back); t:SetWidth(1)
        else t:SetPoint("TOPRIGHT",back); t:SetPoint("BOTTOMRIGHT",back); t:SetWidth(1) end
    end
    local function paint(on) for _,t in ipairs(lines) do if on then t:SetColorTexture(.64,.89,1,1) else t:SetColorTexture(.36,.47,.60,1) end end end
    paint(false)
    box:HookScript("OnEditFocusGained",function() paint(true) end)
    box:HookScript("OnEditFocusLost",function() paint(false) end)
end
-- A name, a slider and a box to type the percentage in. get returns the whole
-- percentage, set receives it.
function ForeverQOLSlider(parent,width,font)
    local f=CreateFrame("Frame",nil,parent); f:SetSize(width,26)
    f.label=f:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    f.label:SetPoint("LEFT",0,0); f.label:SetJustifyH("LEFT"); f.label:SetWordWrap(false); f.label:SetTextColor(.94,.95,1)
    local sign=f:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    sign:SetPoint("RIGHT",0,0); sign:SetText("%"); sign:SetTextColor(.72,.81,.92)
    local box=CreateFrame("EditBox",nil,f,"InputBoxTemplate"); f.box=box
    box:SetSize(32,20); box:SetPoint("RIGHT",-19,0); box:SetAutoFocus(false); box:SetNumeric(true); box:SetMaxLetters(3)
    box:SetJustifyH("CENTER")
    local bar=CreateFrame("Slider",nil,f); f.bar=bar
    bar:SetOrientation("HORIZONTAL"); bar:SetHeight(20); bar:SetPoint("RIGHT",box,"LEFT",-16,0); bar:EnableMouse(true)
    local track=bar:CreateTexture(nil,"BACKGROUND"); track:SetHeight(4); track:SetPoint("LEFT"); track:SetPoint("RIGHT")
    track:SetColorTexture(.20,.28,.38,1)
    local thumb=bar:CreateTexture(nil,"OVERLAY"); thumb:SetSize(9,16); thumb:SetColorTexture(.64,.89,1,1)
    bar:SetThumbTexture(thumb)
    local fill=bar:CreateTexture(nil,"ARTWORK"); fill:SetHeight(4); fill:SetPoint("LEFT"); fill:SetPoint("RIGHT",thumb,"CENTER")
    fill:SetColorTexture(.35,.62,.92,1)
    local quiet=false
    local function apply(v)
        v=math.max(f.low,math.min(f.high,math.floor(v+.5)))
        if v~=f.get() then f.set(v) end
    end
    function f:Refresh()
        local v=self.get()
        quiet=true; bar:SetValue(v); quiet=false
        if not box:HasFocus() then box:SetText(tostring(v)) end
    end
    function f:Bind(name,low,high,get,set)
        self.low,self.high,self.get,self.set=low,high,get,set
        self.label:SetText(name)
        quiet=true
        bar:SetMinMaxValues(low,high); bar:SetValueStep(1)
        if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
        quiet=false
        self:Refresh()
    end
    -- Room for the name, so that sliders below each other start at the same place.
    function f:SetNameWidth(w) bar:SetPoint("LEFT",w,0) end
    f:SetNameWidth(80)
    bar:SetScript("OnValueChanged",function(_,v)
        if quiet or not f.get then return end
        if box:HasFocus() then box:ClearFocus() end
        apply(v); f:Refresh()
    end)
    -- Follows while you type, as soon as the number is one that is allowed.
    box:SetScript("OnTextChanged",function(self,user)
        local v=user and f.get and tonumber(self:GetText())
        if not v or v<f.low or v>f.high then return end
        apply(v)
        quiet=true; bar:SetValue(v); quiet=false
    end)
    box:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost",function(self)
        self:HighlightText(0,0)
        if not f.get then return end
        local v=tonumber(self:GetText())
        if v and not self.cancel then apply(v) end
        self.cancel=nil
        self:SetText(tostring(f.get())); f:Refresh()
    end)
    box:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed",function(self) self.cancel=true; self:ClearFocus() end)
    box:SetScript("OnHide",function(self) if self:HasFocus() then self:ClearFocus() end end)
    ForeverQOLStyleInput(box)
    return f
end
-- The blue outline around something that is only shown to choose its place.
function ForeverQOLExampleOutline(owner,left,top,right,bottom,size,what,above)
    local f=CreateFrame("Frame",nil,owner)
    f:SetPoint("TOPLEFT",left,top); f:SetPoint("BOTTOMRIGHT",right,bottom); f:EnableMouse(false)
    for i=1,4 do
        local t=f:CreateTexture(nil,"OVERLAY"); t:SetColorTexture(.40,.80,1,.9)
        if i==1 then t:SetPoint("TOPLEFT"); t:SetPoint("TOPRIGHT"); t:SetHeight(2)
        elseif i==2 then t:SetPoint("BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT"); t:SetHeight(2)
        elseif i==3 then t:SetPoint("TOPLEFT"); t:SetPoint("BOTTOMLEFT"); t:SetWidth(2)
        else t:SetPoint("TOPRIGHT"); t:SetPoint("BOTTOMRIGHT"); t:SetWidth(2) end
    end
    local tab=f:CreateTexture(nil,"ARTWORK"); tab:SetColorTexture(.05,.20,.32,.95)
    f.label=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    f.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size or 12,"")
    f.label:SetTextColor(.80,.94,1); if above then f.label:SetPoint("BOTTOM",f,"TOP",0,3) else f.label:SetPoint("TOP",f,"BOTTOM",0,-3) end
    tab:SetPoint("TOPLEFT",f.label,"TOPLEFT",-6,3); tab:SetPoint("BOTTOMRIGHT",f.label,"BOTTOMRIGHT",6,-3)
    function f:Mark(locked) self.label:SetText((what or "Example")..(locked and " - locked in place" or " - drag me")); self:Show() end
    f:Hide()
    return f
end
function ForeverQOLFitWindow(frame,width,height)
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if type(w)=="number" and type(h)=="number" and w>32 and h>32 then
        frame:SetScale(math.min(1,(w-32)/width,(h-32)/height))
    end
end
function ForeverQOLStyleDialog(frame,width,height)
    if frame.NineSlice then frame.NineSlice:Hide() end
    if frame.Bg then frame.Bg:Hide() end
    if frame.Inset then frame.Inset:Hide() end
    if frame.TitleBg then frame.TitleBg:Hide() end
    ForeverQOLStylePanel(frame)
    if frame.TitleText then
        frame.TitleText:SetFontObject(ForeverQOLUIFontBody)
        frame.TitleText:SetTextColor(.84,.92,1)
        frame.TitleText:ClearAllPoints()
        frame.TitleText:SetPoint("TOPLEFT",14,-9)
        frame.TitleText:SetPoint("TOPRIGHT",-36,-9)
        frame.TitleText:SetWordWrap(false); frame.TitleText:SetMaxLines(1)
    end
    frame:SetClampedToScreen(true)
    -- Comes forward as a whole when shown or clicked. Without this the parts of two
    -- windows on the same layer mix: icons of one over the background of the other.
    frame:SetToplevel(true)
    local function fit() ForeverQOLFitWindow(frame,width,height) end
    frame:HookScript("OnShow",fit)
    frame:RegisterEvent("UI_SCALE_CHANGED"); frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:HookScript("OnEvent",function() if frame:IsShown() then fit() end end)
    fit()
end
function ForeverQOLStyleToggle(button,knob,on)
    if not button.fqToggleStyled then
        button.fqToggleStyled=true
        button:SetSize(52,25)
        knob:SetSize(21,21)
        button:SetHighlightTexture(root.."ToggleHover.tga")
    end
    knob:ClearAllPoints()
    local side=on and "RIGHT" or "LEFT"
    knob:SetPoint(side,button,side,on and -3 or 3,0)
    button:SetBackdrop(nil)
    button:SetNormalTexture(root..(on and "ToggleOn.tga" or "ToggleOff.tga"))
    button:GetNormalTexture():SetTexture(root..(on and "ToggleOn.tga" or "ToggleOff.tga"),nil,nil,"LINEAR")
    knob:SetTexture(root.."ToggleKnob.tga",nil,nil,"LINEAR")
end

-- Original antialiased icons in a static, power-of-two atlas.
local settingsIcons={General=0,Buffing=1,Bags=2,["Group Finder"]=3,["Maps & Routes"]=4,
    ["Travel Timers"]=5,Professions=6,Tooltips=7,Combat=8,["Character Export"]=9,About=9,Reset=10,Close=11,Diamond=12,
    Dungeons=13,["FQ Upgrades"]=14,["Gold & Farming"]=15}
function ForeverQOLCreateSettingsIcon(parent,name,size)
    local index=settingsIcons[name] or 0
    local icon=parent:CreateTexture(nil,"ARTWORK")
    icon:SetSize(size or 24,size or 24)
    icon:SetTexture(root.."SettingsIcons.tga",nil,nil,"LINEAR")
    local x,y=index%8,math.floor(index/8)
    icon:SetTexCoord(x/8,(x+1)/8,y/2,(y+1)/2)
    return icon
end

-- Our own menus. The game draws all of its menus from one shared set of frames
-- and variables. Using that from an addon marks it as touched by the addon, and
-- then menus the game must protect fail in dungeons, such as Target Marker on a mob.
local ROW,LINE,EDGE,SLIDE=20,9,6,28
local function tall(entry) return entry.kind=="line" and LINE or entry.kind=="slider" and SLIDE or ROW end
-- Whisper through the game's own chat box. An addon may not open it: that marks the box
-- as ours and breaks it later. But a click on a player's name in a link frame of the game
-- runs only the game's code. So lay an unseen player link over the button.
local CLEAR="|TInterface\\AddOns\\ForeverQOL\\Textures\\RouteArrow.tga:%d:%d:0:0:1024:1024:0:4:0:4|t"
function ForeverQOLWhisperLink(button)
    local ok,frame=pcall(CreateFrame,"Frame",nil,button,"InlineHyperlinkFrameTemplate")
    if not ok or not frame then return end
    frame:SetAllPoints(button); frame:SetFrameLevel(button:GetFrameLevel()+5)
    local label=frame:CreateFontString(nil,"OVERLAY")
    label:SetPoint("CENTER"); label:SetWordWrap(false)
    -- The game shows a tooltip for links here, which player links do not have.
    frame:SetScript("OnHyperlinkEnter",function() button:LockHighlight() end)
    frame:SetScript("OnHyperlinkLeave",function() button:UnlockHighlight() end)
    function frame:SetTarget(name,width,height)
        name=type(name)=="string" and name~="" and not name:find("[|:]") and name or nil
        self.wanted=name
        self:SetShown(name~=nil)
        if not name then button:UnlockHighlight(); return end
        width,height=math.floor(width or button:GetWidth()),math.floor(height or button:GetHeight())
        if width<1 or height<4 then self:Hide(); return end
        if self.name==name and self.width==width and self.height==height then return end
        self.name,self.width,self.height=name,width,height
        label:SetFont(STANDARD_TEXT_FONT,height-3,"")
        label:SetText("|Hplayer:"..name.."|h"..CLEAR:format(height,width).."|h")
    end
    frame:Hide()
    return frame
end
local levels,opened,closedOwner,closedAt,onClose={},nil,nil,0,nil
local function number(v) return not (issecretvalue and issecretvalue(v)) and type(v)=="number" and v or nil end
local Item={}
Item.__index=Item
local function add(self,kind,text,fn,get)
    local item=setmetatable({kind=kind,text=text,fn=fn,get=get,items={}},Item)
    self.items[#self.items+1]=item
    return item
end
function Item:CreateTitle(text) return add(self,"title",text) end
function Item:CreateButton(text,fn) return add(self,"button",text,fn) end
function Item:CreateCheckbox(text,get,fn) return add(self,"check",text,fn,get) end
function Item:CreateRadio(text,get,fn) return add(self,"radio",text,fn,get) end
function Item:CreateDivider() return add(self,"line") end
-- A percentage from low to high. The menu stays open.
function Item:CreateSlider(text,low,high,get,fn)
    local item=add(self,"slider",text,fn,get)
    item.low,item.high=low,high
    return item
end
function Item:SetEnabled(on) self.off=not on end
-- The entry opens a whisper to this player in the game's chat box.
function Item:SetWhisper(name) self.whisper=name end
function Item:SetScrollMode(height) self.scroll=height end
local function closeFrom(level)
    for i=level,#levels do levels[i].item=nil; levels[i]:Hide() end
end
local function close()
    if not opened then return end
    closedOwner,closedAt=opened,GetTime()
    opened=nil
    closeFrom(1)
    local after=onClose
    onClose=nil
    if after then after() end
end
ForeverQOLCloseMenu=close
local show
local function paint(level)
    local frame=levels[level]
    local item=frame.item
    local y,last=-EDGE,frame:GetHeight()-EDGE
    local top=frame.first
    for i,row in ipairs(frame.rows) do
        local entry=item.items[i]
        local high=entry and tall(entry) or 0
        local fits=entry and i>=top and -y+high<=last+.5
        row.entry=entry
        row:SetShown(fits and true or false)
        if fits then
            row:ClearAllPoints(); row:SetPoint("TOPLEFT",EDGE,y); row:SetPoint("RIGHT",-EDGE,0); row:SetHeight(high)
            y=y-high
            local kind=entry.kind
            local on=kind~="title" and kind~="line" and not entry.off
            row:EnableMouse(kind~="line" and kind~="slider")
            row.line:SetShown(kind=="line")
            row.label:SetText((kind=="line" or kind=="slider") and "" or tostring(entry.text or ""))
            if kind=="slider" then
                if not row.slider then
                    row.slider=ForeverQOLSlider(row,200)
                    row.slider:SetPoint("LEFT",6,0); row.slider:SetPoint("RIGHT",-6,0)
                end
                row.slider:Bind(entry.text,entry.low,entry.high,entry.get,entry.fn)
            end
            if row.slider then row.slider:SetShown(kind=="slider") end
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT",(kind=="check" or kind=="radio") and 22 or 6,0)
            if kind=="title" then row.label:SetTextColor(1,.82,.25) elseif on then row.label:SetTextColor(.94,.95,1) else row.label:SetTextColor(.47,.50,.56) end
            row.box:SetShown(kind=="check" or kind=="radio")
            local set=(kind=="check" or kind=="radio") and entry.get and entry.get()
            row.mark:SetShown(set and true or false)
            row.arrow:SetShown(#entry.items>0)
            if entry.whisper and row.whisper==nil then
                row.whisper=ForeverQOLWhisperLink(row) or false
                -- Runs after the game's own click.
                if row.whisper then row.whisper:HookScript("OnHyperlinkClick",function() close() end) end
            end
            if row.whisper then row.whisper:SetTarget(on and entry.whisper or nil,frame:GetWidth()-EDGE*2,ROW) end
        elseif entry and i>=top then y=-1e5 end
    end
    frame.up:SetShown(top>1)
    frame.down:SetShown(y<-1e4)
end
local function pick(level,entry)
    if entry.off or entry.kind=="title" or entry.kind=="line" or entry.kind=="slider" then return end
    if #entry.items>0 and not entry.fn then return end
    local before=opened
    local answer=entry.fn and entry.fn()
    -- The action may have opened another menu or closed this one.
    if opened~=before or not opened then return end
    local stay=answer=="stay" or entry.kind=="check"
    if entry.kind=="radio" then
        for _,other in ipairs(levels[level].item.items) do if other.kind~="radio" then stay=true end end
    end
    if not stay then close(); return end
    for i=1,#levels do if levels[i].item then paint(i) end end
end
local function build(level)
    local frame=CreateFrame("Frame","ForeverQOLMenu"..level,UIParent,"BackdropTemplate")
    frame:SetFrameStrata("FULLSCREEN_DIALOG"); frame:SetFrameLevel(20+level*20)
    frame:SetClampedToScreen(true); frame:EnableMouse(true)
    ForeverQOLStylePanel(frame)
    frame.rows={}
    local function arrow(point,y,turn)
        local t=frame:CreateTexture(nil,"OVERLAY"); t:SetSize(14,14); t:SetPoint(point,-2,y)
        t:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); t:SetRotation(turn)
        return t
    end
    frame.up,frame.down=arrow("TOPRIGHT",-3,math.pi/2),arrow("BOTTOMRIGHT",3,-math.pi/2)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel",function(self,delta)
        if not self.item or not (delta>0 and self.up:IsShown() or delta<0 and self.down:IsShown()) then return end
        self.first=math.max(1,self.first-delta*3)
        closeFrom(level+1)
        paint(level)
        -- Never past the end.
        while self.first>1 and not self.down:IsShown() do
            self.first=self.first-1; paint(level)
            if self.down:IsShown() then self.first=self.first+1; paint(level); break end
        end
    end)
    if level==1 then
        -- Escape closes it.
        table.insert(UISpecialFrames,"ForeverQOLMenu1")
        frame:SetScript("OnHide",function() if opened then close() end end)
        local wait=0
        frame:SetScript("OnUpdate",function(_,dt)
            wait=wait+dt
            if wait<.2 then return end
            wait=0
            if opened and opened.IsVisible and not opened:IsVisible() then close() end
        end)
        frame:RegisterEvent("GLOBAL_MOUSE_DOWN")
        frame:SetScript("OnEvent",function()
            if not opened then return end
            for _,f in ipairs(levels) do if f:IsShown() and f:IsMouseOver() then return end end
            close()
        end)
    end
    levels[level]=frame
    return frame
end
local function newRow(frame,level)
    local row=CreateFrame("Button",nil,frame)
    row:RegisterForClicks("LeftButtonUp","RightButtonUp")
    local hover=row:CreateTexture(nil,"HIGHLIGHT"); hover:SetAllPoints(); hover:SetColorTexture(.35,.62,.92,.28)
    -- The game's font, so that names in any alphabet are readable.
    row.label=row:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    row.label:SetJustifyH("LEFT"); row.label:SetWordWrap(false)
    row.line=row:CreateTexture(nil,"ARTWORK"); row.line:SetHeight(1); row.line:SetPoint("LEFT",4,0); row.line:SetPoint("RIGHT",-4,0)
    row.line:SetColorTexture(.36,.47,.60,.7)
    row.box=row:CreateTexture(nil,"ARTWORK"); row.box:SetSize(12,12); row.box:SetPoint("LEFT",4,0); row.box:SetColorTexture(.20,.28,.38,1)
    row.mark=row:CreateTexture(nil,"OVERLAY"); row.mark:SetSize(8,8); row.mark:SetPoint("CENTER",row.box); row.mark:SetColorTexture(1,.80,.20,1)
    row.arrow=row:CreateTexture(nil,"ARTWORK"); row.arrow:SetSize(14,14); row.arrow:SetPoint("RIGHT",-1,0)
    row.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    row:SetScript("OnEnter",function(self)
        local entry=self.entry
        if not entry then return end
        if #entry.items>0 and not entry.off then
            local nextLevel=levels[level+1]
            if not nextLevel or nextLevel.item~=entry then show(level+1,entry,self) end
        else closeFrom(level+1) end
    end)
    row:SetScript("OnClick",function(self) if self.entry then pick(level,self.entry) end end)
    frame.rows[#frame.rows+1]=row
    return row
end
function show(level,item,anchor,clear)
    closeFrom(level+1)
    local frame=levels[level] or build(level)
    frame.item,frame.first=item,1
    local width,height,settings=90,EDGE*2,false
    for i,entry in ipairs(item.items) do
        local row=frame.rows[i] or newRow(frame,level)
        row.label:SetText(tostring(entry.text or ""))
        local w=number(row.label:GetStringWidth()) or 120
        width=math.max(width,w+((entry.kind=="check" or entry.kind=="radio") and 34 or 18)+(#entry.items>0 and 16 or 0))
        if entry.kind=="slider" then width,settings=math.max(width,290),true end
        height=height+tall(entry)
    end
    -- A menu with sliders stays open while you try things, so it gets a cross as well.
    if settings and not frame.cross then
        local x=CreateFrame("Button",nil,frame,"UIPanelCloseButton"); frame.cross=x
        x:SetSize(18,18); x:SetPoint("TOPRIGHT",-4,-4); x:SetFrameLevel(frame:GetFrameLevel()+10)
        x:SetScript("OnClick",function() close(); closedOwner=nil end)
    end
    if frame.cross then frame.cross:SetShown(settings) end
    frame.up:SetPoint("TOPRIGHT",settings and -24 or -2,-3)
    local scale=UIParent:GetEffectiveScale()
    local room=(number(UIParent:GetHeight()) or 768)-40
    if item.scroll then room=math.min(room,item.scroll) end
    frame:SetSize(math.ceil(width)+EDGE*2,math.min(height,room))
    frame:ClearAllPoints()
    if anchor then
        local right,screen=number(anchor:GetRight()),number(UIParent:GetRight())
        if right and screen and right+frame:GetWidth()+8>screen then frame:SetPoint("TOPRIGHT",anchor,"TOPLEFT",-EDGE,EDGE)
        else frame:SetPoint("TOPLEFT",anchor,"TOPRIGHT",EDGE,EDGE) end
    elseif clear then
        -- Beside what the menu changes: left of it, else right of it. With too
        -- little room for its largest size, beside the size it has now.
        local w,gap,screen=frame:GetWidth(),8,number(UIParent:GetWidth()) or 1365
        local x
        if clear.farLeft-gap-w>=0 then x=clear.farLeft-gap-w
        elseif clear.farRight+gap+w<=screen then x=clear.farRight+gap
        elseif clear.left-gap-w>=0 then x=clear.left-gap-w
        elseif clear.right+gap+w<=screen then x=clear.right+gap
        else x=clear.left>screen-clear.right and 0 or screen-w end
        frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x,clear.top)
    else
        local x,y=GetCursorPosition()
        frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",(number(x) or 400)/scale+2,(number(y) or 400)/scale)
    end
    frame:Show()
    paint(level)
end
-- fill(owner,root) adds the entries. A second click on the same button closes it.
-- clear: the part of the screen to keep in view, else the menu opens at the mouse.
function ForeverQOLMenu(owner,fill,clear)
    if opened then close() end
    if closedOwner==owner and GetTime()-closedAt<.35 then closedOwner=nil; return end
    local root=setmetatable({items={}},Item)
    fill(owner,root)
    if #root.items==0 then return end
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    show(1,root,nil,clear)
    opened=owner
end

-- The look of the boss screen for another window of ours: see-through background,
-- a title, a cog with a menu, a corner that sizes it, and it stays where you put it.
-- key: the start of its names in ForeverQOLDB. o.shade: background when none is set.
-- o.menu(root) adds its own entries above the look. o.changed() runs after locking.
function ForeverQOLFloat(frame,key,title,o)
    local F={}
    -- Escape closes the window. The game hides everything on its list at once, so the
    -- window is off that list while its menu is open: the menu goes first.
    local function escape(on)
        for i=#UISpecialFrames,1,-1 do
            if UISpecialFrames[i]==frame:GetName() then table.remove(UISpecialFrames,i) end
        end
        if on then table.insert(UISpecialFrames,frame:GetName()) end
    end
    escape(true)
    local function saved(name,low,high,standard)
        local v=ForeverQOLDB[key..name]
        return type(v)=="number" and math.max(low,math.min(high,v)) or standard
    end
    local function changed() if o.changed then o.changed() end end
    function F.shade() return saved("Opacity",0,1,o.shade and o.shade() or .5) end
    function F.size() return saved("Scale",.6,1.6,1) end
    local function still() return ForeverQOLDB[key.."Locked"]==true end
    function F.look()
        local v=F.shade()
        frame:SetBackdropColor(.03,.03,.035,v)
        frame:SetBackdropBorderColor(.62,.58,.50,v==0 and 0 or .3+.7*v)
        F.grip:SetShown(not still())
    end
    -- Top left corner in units of the whole screen, whatever the size of the window.
    local function corner()
        local x,y=number(frame:GetLeft()),number(frame:GetTop())
        if x and y then return x*F.size(),y*F.size() end
    end
    local function keep()
        local x,y=corner()
        if x then ForeverQOLDB[key.."At"]={x=x,y=y} end
    end
    function F.place()
        local at,s=ForeverQOLDB[key.."At"],F.size()
        frame:SetScale(s); frame:ClearAllPoints()
        if type(at)=="table" and type(at.x)=="number" and type(at.y)=="number" then frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",at.x/s,at.y/s)
        else frame:SetPoint("CENTER") end
    end
    function F.resize(v)
        keep(); ForeverQOLDB[key.."Scale"]=math.max(.6,math.min(1.6,v)); F.place()
    end
    -- Another width or height grows to the right and down.
    function F.fit(width,height)
        if math.abs(frame:GetWidth()-width)<1 and math.abs(frame:GetHeight()-height)<1 then return end
        local x,y=corner()
        local s=F.size()
        if x and not F.moving then frame:ClearAllPoints(); frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x/s,y/s) end
        frame:SetSize(width,height)
    end
    frame:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    frame:SetToplevel(true)
    frame:SetMovable(true); frame:SetClampedToScreen(true); frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",function(self) if not still() then F.moving=true; self:StartMoving() end end)
    frame:SetScript("OnDragStop",function(self)
        if not F.moving then return end
        F.moving=nil; self:StopMovingOrSizing(); keep(); F.place()
    end)
    local name=frame:CreateFontString(nil,"OVERLAY","GameFontNormal")
    name:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",12,""); name:SetTextColor(1,.82,0)
    name:SetShadowOffset(1,-1); name:SetShadowColor(0,0,0,1); name:SetWordWrap(false)
    name:SetPoint("TOPLEFT",9,-8); name:SetText(title)
    local x=CreateFrame("Button",nil,frame,"UIPanelCloseButton"); x:SetSize(18,18); x:SetPoint("TOPRIGHT",-4,-4)
    x:SetScript("OnClick",function() frame:Hide() end)
    local cog=CreateFrame("Button",nil,frame); cog:SetSize(13,13); cog:SetPoint("RIGHT",x,"LEFT",-4,0); F.cog=cog
    cog:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    cog:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton","ADD")
    cog:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText(o.hint or "Background and size",1,.82,0); GameTooltip:Show() end)
    cog:SetScript("OnLeave",function() GameTooltip:Hide() end)
    cog:SetScript("OnClick",function(self)
        -- Beside the window, so that every change can be seen.
        local left,top=corner()
        local space
        if left then
            local w,full=frame:GetWidth(),UIParent:GetWidth()
            space={left=left,right=left+w*F.size(),top=top,farLeft=math.max(0,math.min(left,full-w*1.6)),farRight=math.min(full,left+w*1.6)}
        end
        ForeverQOLMenu(self,function(_,root)
            if o.menu then o.menu(root) end
            root:CreateTitle("Look")
            root:CreateSlider("Background",0,100,function() return math.floor(F.shade()*100+.5) end,function(v) ForeverQOLDB[key.."Opacity"]=v/100; F.look() end)
            root:CreateSlider("Size",60,160,function() return math.floor(F.size()*100+.5) end,function(v) F.resize(v/100) end)
            root:CreateCheckbox("Lock place and size",still,function() ForeverQOLDB[key.."Locked"]=not still() or nil; F.look(); changed() end)
            root:CreateDivider()
            root:CreateButton("Standard look and place",function()
                for _,part in ipairs({"Opacity","Scale","Locked","At"}) do ForeverQOLDB[key..part]=nil end
                F.look(); F.place(); changed()
            end)
        end,space)
        if opened==self then
            escape(false)
            -- Back on it a moment later, not while the game is still going through it.
            onClose=function() C_Timer.After(0,function() if opened~=cog then escape(true) end end) end
        end
    end)
    -- The corner follows the mouse along the diagonal of the window.
    local grip=CreateFrame("Button",nil,frame); F.grip=grip
    grip:SetSize(15,15); grip:SetPoint("BOTTOMRIGHT",-3,3); grip:SetFrameLevel(frame:GetFrameLevel()+10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    local from
    local function where()
        local px,py=GetCursorPosition()
        local s=UIParent:GetEffectiveScale()
        return px/s,py/s
    end
    local function sized()
        GameTooltip:SetOwner(grip,"ANCHOR_RIGHT"); GameTooltip:SetText(("Size %d%%"):format(math.floor(F.size()*100+.5)),1,.82,.25)
        GameTooltip:AddLine("Drag to make this window larger or smaller.",1,1,1,true); GameTooltip:Show()
    end
    local function letGo()
        if not from then return end
        from=nil; grip:SetScript("OnUpdate",nil)
        if not grip:IsMouseOver() then GameTooltip:Hide() end
    end
    local function follow()
        if not IsMouseButtonDown("LeftButton") then letGo(); return end
        local px,py=where()
        local v=from.size*(1+((px-from.x)*from.w+(from.y-py)*from.h)/(from.w*from.w+from.h*from.h))
        v=math.max(60,math.min(160,math.floor(v*100+.5)))/100
        if math.abs(v-F.size())<.005 then return end
        F.resize(v); sized()
    end
    grip:SetScript("OnMouseDown",function(_,mouse)
        if mouse~="LeftButton" or still() then return end
        local px,py=where()
        local s=F.size()
        from={x=px,y=py,size=s,w=frame:GetWidth()*s,h=frame:GetHeight()*s}
        grip:SetScript("OnUpdate",follow)
    end)
    grip:SetScript("OnMouseUp",letGo); grip:SetScript("OnHide",letGo)
    grip:SetScript("OnEnter",sized); grip:SetScript("OnLeave",function() if not from then GameTooltip:Hide() end end)
    F.look(); F.place()
    return F
end

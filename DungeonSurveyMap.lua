local _, ns = ...
local locator = ns.DungeonGrid
local isNumber = ns.DungeonPosition.number
local frame, plot, traceStatus, markStatus, player, playerStatus
local traceDots, surveyPins = {}, {}
local displayedCapture
local displayedNotebook, displayedMarkCount
local instanceID = 34
local coordinateFrame = "FQOL/grid-v1/34"
local minNorth, maxNorth = 40, 180
local minWest, maxWest = -150, 45
local scale = 2.6
local plotWidth = (maxWest - minWest) * scale
local gold = {1, .78, .38}
local teal = {.39, .82, .80}
local traceColor = {teal[1], teal[2], teal[3], .60}
local green = {.32, 1, .43}
local surveyColor = {.70, .78, .95}
local bossColor = {1, .62, .58}
local bossNames = {hamhock = "Hamhock", ["bazil thredd"] = "Bazil Thredd"}

-- Survey landmarks in the recorder's north/west yard coordinates.
local entrance = {50, .7}
local foot = {73.2, .7}
local junction = {130.1, .9}
local hallwayEnd = {173.8, .3}
local leftStairs = {129.1, 11.8}
local rightStairs = {128.9, -10.4}
local rightBottom = {129, -32.3}
local rooms = {
    {{84.7, 7.1}, {84.6, 25.5}, "Room 1"},
    {{84.8, -5.6}, {84.6, -24.1}, "Room 2"},
    {{106.9, 6.7}, {106.4, 26}, "Room 3"},
    {{107.1, -5.5}, {106.7, -24}, "Room 4"},
}

local function project(north, west)
    return (maxWest - west) * scale, -(maxNorth - north) * scale
end

local function position(region, north, west, anchor, offsetX, offsetY)
    local x, y = project(north, west)
    region:ClearAllPoints()
    region:SetPoint(anchor or "CENTER", plot, "TOPLEFT", x + (offsetX or 0), y + (offsetY or 0))
end

local function square(size, color, layer, sublevel)
    local texture = plot:CreateTexture(nil, layer, nil, sublevel)
    texture:SetSize(size, size)
    texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return texture
end

local function line(a, b, color, thickness, layer)
    local x1, y1 = project(a[1], a[2])
    local x2, y2 = project(b[1], b[2])
    local stroke = plot:CreateLine(nil, layer)
    stroke:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    stroke:SetThickness(thickness)
    stroke:SetStartPoint("TOPLEFT", plot, x1, y1)
    stroke:SetEndPoint("TOPLEFT", plot, x2, y2)
end

local function connection(a, b)
    local dn, dw = b[1] - a[1], b[2] - a[2]
    local pieces = math.max(1, math.ceil(math.sqrt(dn * dn + dw * dw) / 3))
    for i = 0, pieces - 1 do
        local start, finish = i / pieces, (i + .55) / pieces
        line({a[1] + dn * start, a[2] + dw * start},
            {a[1] + dn * finish, a[2] + dw * finish}, gold, 2, "ARTWORK")
    end
end

local function landmark(point, name, left, dy)
    position(square(6, gold, "OVERLAY", 1), point[1], point[2])
    if not name then return end
    local label = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetText(name)
    position(label, point[1], point[2], left and "RIGHT" or "LEFT", left and -8 or 8, dy)
end

local function inside(north, west)
    return north >= minNorth and north <= maxNorth and west >= minWest and west <= maxWest
end

local function showCapture()
    local capture = ForeverQOLStockadeCapture
    if displayedCapture == capture then return end
    displayedCapture = capture
    local fixes = capture and capture.frame == coordinateFrame and capture.fixes or {}
    local seen, count = {}, 0
    for _, row in ipairs(fixes) do
        local north, west = row:match("^[^\t]+\t[^\t]+\t[^\t]+\t([^\t]+)\t([^\t]+)\t")
        north, west = tonumber(north), tonumber(west)
        if north and west and inside(north, west) then
            local key = math.floor(north / 3) .. ":" .. math.floor(west / 3)
            if not seen[key] then
                seen[key] = true
                count = count + 1
                local marker = traceDots[count] or square(3, traceColor, "ARTWORK", -1)
                traceDots[count] = marker
                position(marker, north, west)
                marker:Show()
            end
        end
    end
    for i = count + 1, #traceDots do traceDots[i]:Hide() end
    traceStatus:SetText(#fixes > 0 and ("Latest capture: " .. #fixes .. " fixes") or "No capture available")
end

local function createSurveyPin()
    local pin = CreateFrame("Frame", nil, plot)
    pin:SetSize(10, 10)
    pin:EnableMouse(true)
    pin.dot = pin:CreateTexture(nil, "ARTWORK")
    pin.dot:SetPoint("CENTER")
    pin.label = pin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pin.label:SetPoint("RIGHT", pin, "LEFT", -3, 6)
    pin.label:SetTextColor(bossColor[1], bossColor[2], bossColor[3])
    pin:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.markName)
        GameTooltip:Show()
    end)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    pin:SetScript("OnLeave", hideTooltip)
    pin:SetScript("OnHide", hideTooltip)
    return pin
end

local function showLandmarks()
    local marks = ForeverQOLDB and ForeverQOLDB.stockadeGridMarks
    local total = marks and #marks or 0
    if displayedNotebook == marks and displayedMarkCount == total then return end
    displayedNotebook, displayedMarkCount = marks, total
    local count = 0
    for i = 1, total do
        local mark = marks[i]
        if type(mark) == "table" and type(mark.label) == "string"
            and isNumber(mark.x) and isNumber(mark.y) and inside(mark.x, mark.y) then
            count = count + 1
            local pin = surveyPins[count] or createSurveyPin()
            surveyPins[count] = pin
            local boss = bossNames[mark.label:lower()]
            local color = boss and bossColor or surveyColor
            local size = boss and 8 or 4
            pin.markName = boss or mark.label
            pin.label:SetText(boss or "")
            pin.dot:SetSize(size, size)
            pin.dot:SetColorTexture(color[1], color[2], color[3], 1)
            position(pin, mark.x, mark.y)
            pin:Show()
        end
    end
    for i = count + 1, #surveyPins do surveyPins[i]:Hide() end
    markStatus:SetText(count == total and (count .. " saved landmarks") or (count .. " of " .. total .. " landmarks shown"))
end

local function refresh()
    showCapture()
    showLandmarks()
    local fix = locator.raw
    if locator.enabled and locator.live and fix and GetTime() - fix.t <= 1.5 then
        local _, _, _, _, _, _, _, currentInstance = GetInstanceInfo()
        if isNumber(currentInstance) and currentInstance == instanceID and inside(fix.x, fix.y) then
            position(player, fix.x, fix.y)
            player:Show()
            playerStatus:SetText("Live position")
            return
        end
    end
    player:Hide()
    playerStatus:SetText("Live dot requires a fix\nfrom the recorder.")
end

local function legend(text, y, color)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", 18 + plotWidth + 24, -y)
    label:SetWidth(174)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    if color then label:SetTextColor(color[1], color[2], color[3]) end
    return label
end

local function build()
    frame = CreateFrame("Frame", "ForeverQOLStockadeSurveyMap", UIParent, "BasicFrameTemplateWithInset,BackdropTemplate")
    frame:Hide()
    frame:SetSize(744, 440)
    frame:SetPoint("CENTER", UIParent, "CENTER", 100, 0)
    frame:SetFrameStrata("DIALOG")
    ForeverQOLStyleDialog(frame, 744, 440)
    frame.TitleText:SetText("Stockades | Survey Map")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    plot = CreateFrame("Frame", nil, frame)
    plot:SetPoint("TOPLEFT", 18, -38)
    plot:SetSize(plotWidth, (maxNorth - minNorth) * scale)
    local background = plot:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(.055, .085, .12, 1)
    local grid = {.17, .23, .30}
    for north = minNorth, maxNorth, 10 do line({north, minWest}, {north, maxWest}, grid, 1, "BORDER") end
    for west = minWest, maxWest, 10 do line({minNorth, west}, {maxNorth, west}, grid, 1, "BORDER") end

    connection(entrance, foot)
    connection(foot, junction)
    connection(junction, hallwayEnd)
    connection(junction, leftStairs)
    connection(junction, rightStairs)
    connection(rightStairs, rightBottom)
    landmark(entrance, "Entrance")
    landmark(foot, "Stair foot", false, -8)
    landmark(junction, "T-junction", false, 14)
    landmark(hallwayEnd, "Hallway end")
    landmark(leftStairs, "Left stairs", true, 9)
    landmark(rightStairs)
    landmark(rightBottom, "Right stairs", true, -12)
    for _, room in ipairs(rooms) do
        local door, interior, label = room[1], room[2], room[3]
        connection({door[1], .7}, door)
        connection(door, interior)
        landmark(door)
        landmark(interior, label, interior[2] > 0, 10)
    end

    legend("North up  |  10-yard grid", 56)
    legend("Entrance survey connections", 104, gold)
    legend("Latest recorded trail", 144, teal)
    traceStatus = legend("No capture available", 162)
    markStatus = legend("", 206, surveyColor)
    legend("Hover a pin for its label.", 224)
    playerStatus = legend("", 270, green)
    legend("Right-wing pins mark observed\npoints. Wall outlines are pending.", 344)
    player = square(9, green, "OVERLAY", 3)
    player:Hide()

    local elapsed = 0
    frame:SetScript("OnShow", refresh)
    frame:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= .2 then
            elapsed = 0
            refresh()
        end
    end)
end

function ns.ShowStockadeSurveyMap()
    if not frame then build() end
    frame:Show()
    frame:Raise()
end

SLASH_FOREVERQOLSURVEYMAP1 = "/fqolmap"
SlashCmdList.FOREVERQOLSURVEYMAP = ns.ShowStockadeSurveyMap

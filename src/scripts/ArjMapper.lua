-- ArjMapper v1.0 - Custom Mapper for Duris MUD
--
-- v1.0:
--   - Initial release for Arjinius Client
--   - Bronze/gold theme with smart room positioning
--   - Section colors, door detection, tooltips, zoom

ArjMapper = ArjMapper or {}

-- ============================================================
-- CONFIGURATION
-- ============================================================

ArjMapper.config = {

    wildFontSize = 11,
    wildZoom     = 1.4,
    
    roomSize     = 14,
    cellSize     = 18,
    passageWidth = 14,
    viewRadius   = 5,  -- Reduced for performance (was 7)
    playerDotSize = 6,
    
    debug = false,

    colors = {
        background     = {12, 11, 9},       -- warm dark (matches UI console bg)
        floorColor     = {90, 75, 55},      -- muted bronze for rooms AND passages
        wallColor      = {25, 22, 18},      -- warm dark walls
        roomHighlight  = {120, 95, 65},     -- brighter bronze for current room
        playerDot      = {255, 95, 85},     -- coral red (good contrast)
        playerGlow     = {255, 120, 100},   -- glow effect
        doorClosed     = {160, 70, 70},     -- muted red for doors
        doorOpen       = {180, 150, 90},    -- warm gold (fits theme)
        upExit         = {230, 220, 195},   -- cream/parchment (unified arrows)
        downExit       = {230, 220, 195},   -- cream/parchment (unified arrows)
        farExit        = {110, 90, 70},     -- darker warm brown
    },
    
    -- Colors for different disconnected sections (far exits) - warm bronze variants
    sectionColors = {
        {140, 110, 80},   -- muted bronze
        {110, 90, 70},    -- darker bronze
        {130, 100, 75},   -- warm tan
        {100, 85, 65},    -- deep bronze
        {150, 120, 90},   -- light bronze
        {120, 95, 70},    -- medium bronze
        {95, 80, 60},     -- shadow bronze
        {135, 105, 80},   -- copper
    },
}

-- ============================================================
-- STATE
-- ============================================================

ArjMapper.state = {
    enabled        = true,
    lastRenderTime = 0,  -- Throttle rendering
    currentZone    = nil,
    currentRoom    = nil,
    currentCoords  = nil,
    currentZ       = 0,
    inWilderness   = false,
    zoneData       = {},
    visitedRooms   = {},
    roomDoors      = {},   -- [roomId] = { north = true, south = false, ... }
    lastZoneId     = nil,
    lastDisplayMode = nil,
}

ArjMapper.ui = {
    wildConsole   = nil,
    zoneContainer = nil,
    roomLabels    = {},
}

ArjMapper.handlers = {}

-- ============================================================
-- DURIS COLORS IN THE PROFILE'S ANSI PALETTE
-- ============================================================

-- Use the same profile palette for foregrounds and backgrounds as game text.
ArjMapper.ansiColors = {
    l = "ansi_000", L = "ansi_008",
    r = "ansi_001", R = "ansi_009",
    g = "ansi_002", G = "ansi_010",
    y = "ansi_003", Y = "ansi_011",
    b = "ansi_004", B = "ansi_012",
    m = "ansi_005", M = "ansi_013",
    c = "ansi_006", C = "ansi_014",
    w = "ansi_007", W = "ansi_015",
}

-- ============================================================
-- WILDERNESS PARSER
-- ============================================================

-- Keep each glyph with its complete color state so clipping never splits a
-- color code or loses the foreground/background set outside the viewport.
local function wildernessRows(self, rawMap)
    -- Resolve at each paint so profile color changes also affect cached maps.
    local palette = {}
    for code, name in pairs(self.ansiColors) do
        palette[code] = table.concat(color_table[name], ",")
    end
    local rows, row = {}, {}
    local i, len = 1, #rawMap
    local currentFg, currentBg = nil, nil

    local function cellChunk(ch)
        if not currentFg and not currentBg then return ch end
        local prefix
        if currentFg and currentBg then
            prefix = "<" .. currentFg .. ":" .. currentBg .. ">"
        elseif currentFg then
            prefix = "<" .. currentFg .. ">"
        else
            prefix = "<:" .. currentBg .. ">"
        end
        return prefix .. ch .. "<r>"
    end

    while i <= len do
        local ch = rawMap:sub(i, i)
        if ch == "&" and i < len then
            local nxt = rawMap:sub(i+1, i+1)
            -- Duris color codes replace the whole attribute, rather than
            -- independently changing ANSI foreground/background state.
            if nxt == "+" and palette[rawMap:sub(i+2, i+2)] then
                currentFg = palette[rawMap:sub(i+2, i+2)]
                currentBg = nil
                i = i + 3
            elseif nxt == "-" and palette[rawMap:sub(i+2, i+2)] then
                currentFg = nil
                currentBg = palette[rawMap:sub(i+2, i+2)]
                i = i + 3
            elseif nxt == "=" and palette[rawMap:sub(i+2, i+2)]
                    and palette[rawMap:sub(i+3, i+3)] then
                -- &=XY is background X, foreground Y (AnsiString::ansi).
                currentBg = palette[rawMap:sub(i+2, i+2)]
                currentFg = palette[rawMap:sub(i+3, i+3)]
                i = i + 4
            elseif nxt == "n" or nxt == "N" or nxt == "]" then
                currentFg, currentBg = nil, nil
                i = i + 2
            else
                row[#row + 1] = cellChunk(ch)
                i = i + 1
            end
        elseif ch == "\r" then
            i = i + 1
        elseif ch == "\n" or rawMap:sub(i, i+1) == "\\n" then
            rows[#rows + 1], row = row, {}
            currentFg, currentBg = nil, nil
            i = i + (ch == "\n" and 1 or 2)
        else
            -- Duris sends one UTF-8 character per tile.
            local glyph = rawMap:match("^.[\128-\191]*", i)
            row[#row + 1] = cellChunk(glyph)
            i = i + #glyph
        end
    end
    if #row > 0 then rows[#rows + 1] = row end
    return rows
end

-- The legend uses the same color decoder without viewport positioning.
function ArjMapper:parseWildernessMap(rawMap)
    local lines = {}
    for i, row in ipairs(wildernessRows(self, rawMap or "")) do
        lines[i] = table.concat(row)
    end
    return "<r>" .. table.concat(lines, "\n") .. "<r>"
end

-- ============================================================
-- WILDERNESS DETECTION
-- ============================================================

function ArjMapper:isWilderness(roomData)
    if not roomData then return false end
    if not roomData.num or roomData.num == 0 then return true end
    -- Wilderness exits are booleans; checking any one exit is enough.
    if roomData.exits then
        local _, dest = next(roomData.exits)
        if type(dest) == "boolean" then return true end
    end
    return false
end

-- ============================================================
-- UI SETUP
-- ============================================================

-- The saved WILDERNESS size is the wilderness grid at its normal zoom. Keep the
-- existing + / − zoom steps and use the same size for drawing and centering.
function ArjMapper:wildernessFontSize()
    local configured = ArjUI and ArjUI.panelFontSizes and ArjUI.panelFontSizes.WILDERNESS
    local normal = self.config.wildFontSize
    local scale = configured and configured / math.floor(normal * 1.4) or 1
    return math.max(1, math.floor(normal * self.config.wildZoom * scale))
end

function ArjMapper:setupUI()
    if not ArjUI or not ArjUI.mapWrap then return false end

    local bg = self.config.colors.background

    if self.ui.wildConsole then self.ui.wildConsole:hide() end
    self.ui.wildConsole = Geyser.MiniConsole:new({
        name = "ArjMapper_Wild",
        x = 0, y = 0, width = "100%", height = "100%",
    }, ArjUI.mapWrap)
    self.ui.wildConsole:setColor(bg[1], bg[2], bg[3])
    self.ui.wildConsole:setFontSize(self:wildernessFontSize())
    self.ui.wildConsole:setFont("Consolas")
    self.ui.wildConsole:hide()

    if self.ui.zoneContainer then self.ui.zoneContainer:hide() end
    self.ui.zoneContainer = Geyser.Label:new({
        name = "ArjMapper_Zone",
        x = 0, y = 0, width = "100%", height = "100%",
    }, ArjUI.mapWrap)
    -- Add clipping to prevent room labels from rendering outside the container
    -- TODO: Will need to handle this differently since Qt Labels don't clip children by default
    self.ui.zoneContainer:setStyleSheet(string.format(
        "QLabel { background-color: rgb(%d,%d,%d); }", bg[1], bg[2], bg[3]))
    self.ui.zoneContainer:hide()

    -- Create hover tooltip label (instant, no delay)
    self.ui.hoverLabel = Geyser.Label:new({
        name = "ArjMapper_Hover",
        x = 0, y = 0, width = 200, height = 24,
    }, ArjUI.mapWrap)
    self.ui.hoverLabel:setStyleSheet([[
        QLabel {
            background-color: rgba(15, 14, 12, 240);
            color: #d4a855;
            border: 1px solid #5a4b37;
            border-radius: 3px;
            padding: 2px 6px;
            font-size: 11px;
            font-weight: bold;
        }
    ]])
    self.ui.hoverLabel:hide()
    self.ui.hoverLabel:enableClickthrough()
    self.ui.hoverLabel:raise()

    -- Create control buttons
    self:setupControls()

    return true
end

-- ============================================================
-- UI CONTROLS (Zoom, World Map, Zone Link)
-- ============================================================

function ArjMapper:setupControls()
    if not ArjUI or not ArjUI.mapWrap then return end
    
    local btnStyle = [[
        QLabel {
            background-color: rgba(10, 9, 8, 220);
            color: #a09080;
            border: 1px solid #5a4b37;
            border-radius: 3px;
            font-size: 14px;
            font-weight: bold;
        }
        QLabel:hover {
            background-color: rgba(22, 20, 15, 240);
            color: #d0c0a0;
            border-color: #8c6e46;
        }
    ]]

    -- Zoom In button (+)
    if self.ui.zoomIn then self.ui.zoomIn:hide() end
    self.ui.zoomIn = Geyser.Label:new({
        name = "ArjMapper_ZoomIn",
        x = "82%", y = "2%",
        width = "8%", height = "8%",
    }, ArjUI.mapWrap)
    self.ui.zoomIn:setStyleSheet(btnStyle)
    self.ui.zoomIn:echo("<center>+</center>")
    self.ui.zoomIn:setClickCallback(function()
        ArjMapper:zoomIn()
    end)
    self.ui.zoomIn:show()
    self.ui.zoomIn:raise()

    -- Zoom Out button (-)
    if self.ui.zoomOut then self.ui.zoomOut:hide() end
    self.ui.zoomOut = Geyser.Label:new({
        name = "ArjMapper_ZoomOut",
        x = "91%", y = "2%",
        width = "8%", height = "8%",
    }, ArjUI.mapWrap)
    self.ui.zoomOut:setStyleSheet(btnStyle)
    self.ui.zoomOut:echo("<center>−</center>")
    self.ui.zoomOut:setClickCallback(function()
        ArjMapper:zoomOut()
    end)
    self.ui.zoomOut:show()
    self.ui.zoomOut:raise()
end

-- ============================================================
-- ZOOM FUNCTIONS
-- ============================================================

function ArjMapper:zoomIn()
    if not self.state or not self.state.enabled or not self.config then return end
    
    -- Don't zoom zone map when in wilderness mode
    if self.state.inWilderness or self.state.lastDisplayMode == "wilderness" then
        -- Wilderness zoom: increase font size
        self.config.wildZoom = math.min(2.0, (self.config.wildZoom or 1.0) + 0.1)
        if self.ui and self.ui.wildConsole then
            self.ui.wildConsole:setFontSize(self:wildernessFontSize())
            self:updateWildernessMap(self.state.lastWildernessMap)
        end
        return
    end
    
    local newSize = self.config.roomSize + 2
    if newSize <= 24 then
        self.config.roomSize = newSize
        self.config.cellSize = newSize + 6
        self.config.passageWidth = math.max(4, math.floor(newSize / 3))
        self:clearZoneDisplay()
        self:renderZoneMap()
    end
end

function ArjMapper:zoomOut()
    if not self.state or not self.state.enabled or not self.config then return end
    
    -- Don't zoom zone map when in wilderness mode
    if self.state.inWilderness or self.state.lastDisplayMode == "wilderness" then
        -- Wilderness zoom: decrease font size
        self.config.wildZoom = math.max(0.5, (self.config.wildZoom or 1.0) - 0.1)
        if self.ui and self.ui.wildConsole then
            self.ui.wildConsole:setFontSize(self:wildernessFontSize())
            self:updateWildernessMap(self.state.lastWildernessMap)
        end
        return
    end
    
    local newSize = self.config.roomSize - 2
    if newSize >= 8 then
        self.config.roomSize = newSize
        self.config.cellSize = newSize + 6
        self.config.passageWidth = math.max(4, math.floor(newSize / 3))
        self:clearZoneDisplay()
        self:renderZoneMap()
    end
end

-- ============================================================
-- WILDERNESS DISPLAY
-- ============================================================

function ArjMapper:showWilderness()
    if not self.ui.wildConsole and not self:setupUI() then return end
    if self.state.lastDisplayMode == "wilderness" then return end

    self:clearZoneDisplay()
    if self.ui.zoneContainer then self.ui.zoneContainer:hide() end
    if ArjUI and ArjUI.mapper then ArjUI.mapper:hide() end

    self.state.lastDisplayMode = "wilderness"
    if ArjUI and ArjUI.panelIsVisible and not ArjUI:panelIsVisible("map") then return end
    self.ui.wildConsole:show()
end

-- Duris sends 2*n+1 columns. Text look can prepend eleven terminal
-- spaces to every row, making the width even. Never trim terrain margins.
local function wildernessIndent(rows, width)
    if width < 12 or width % 2 ~= 0 then return 0 end
    for _, row in ipairs(rows) do
        if #row ~= width then return 0 end
        for i = 1, 11 do
            if row[i] ~= " " then return 0 end
        end
    end
    return 11
end

-- Fit an odd number of whole cells. The leftover pixels are shared by
-- both sides so the middle tile stays at the viewport midpoint.
local function wildernessAxis(pixels, cell, count)
    local radius = math.max(0, math.floor((pixels / cell - 1) / 2))
    local inset = math.max(0, math.floor((pixels - (2 * radius + 1) * cell) / 2))
    local offset = radius - math.floor(count / 2)
    return inset, math.max(0, offset), math.max(0, -offset), 2 * radius + 1
end

function ArjMapper:updateWildernessMap(mapData)
    local console = self.ui.wildConsole
    if not console or type(mapData) ~= "table" or type(mapData.map) ~= "string" then return end

    self.state.lastWildernessMap = {map=mapData.map}
    local rows = wildernessRows(self, mapData.map)
    local width = 0
    for _, row in ipairs(rows) do width = math.max(width, #row) end
    local indent = wildernessIndent(rows, width)
    local cw, ch = calcFontSize(console.name)
    local wrap = ArjUI.mapWrap
    local x, left, skipX, cols = wildernessAxis(wrap:get_width(), cw, width - indent)
    local y, top, skipY, lines = wildernessAxis(wrap:get_height(), ch, #rows)
    console:move(x, y)
    -- Leave one pixel of slack for fractional Geyser geometry.
    console:resize("100%-"..math.max(0, 2*x-1).."px", "100%-"..math.max(0, 2*y-1).."px")
    setWindowWrap(console.name, cols + 1)

    local output = {}
    local prefix = string.rep(" ", left)
    local first = indent + skipX + 1
    for i = skipY + 1, math.min(#rows, skipY + lines) do
        local row = rows[i]
        output[#output + 1] = prefix .. table.concat(row, "", first, math.min(#row, first + cols - 1))
    end
    console:clear()
    console:decho("<r>" .. string.rep("\n", top) .. table.concat(output, "\n") .. "<r>")
end

-- Geometry changes redraw only accepted session data; never fetch or query.
function ArjMapper:refreshViewport()
    if not self.ui.zoneContainer then return end
    if self.viewportTimer then killTimer(self.viewportTimer) end
    self.viewportTimer=tempTimer(.05,function()
        self.viewportTimer=nil
        if not self.state.enabled or not ArjUI or not ArjUI.panels or not ArjUI:panelIsVisible("map") then return end
        if self.ui.hoverLabel then self.ui.hoverLabel:hide() end
        if self.state.lastDisplayMode=="wilderness" then
            self.ui.zoneContainer:hide()
            self.ui.wildConsole:show()
            if self.state.lastWildernessMap then self:updateWildernessMap(self.state.lastWildernessMap) end
        else
            self.ui.wildConsole:hide()
            self.ui.zoneContainer:show()
            self:renderZoneMap()
        end
    end)
end

-- ============================================================
-- ZONE - CLEAR
-- ============================================================

function ArjMapper:clearZoneDisplay()
    for _, label in pairs(self.ui.roomLabels) do
        if type(label) == "table" and label.hide then 
            label:hide() 
        end
    end
    self.ui.roomLabels = {}
end

-- ============================================================
-- ZONE - SHOW
-- ============================================================

function ArjMapper:showZoneMap()
    if self.state.lastWildernessMap and self.ui.wildConsole then
        self.ui.wildConsole:clear()
    end
    self.state.lastWildernessMap=nil
    if not self.ui.zoneContainer and not self:setupUI() then return end

    if self.ui.wildConsole then self.ui.wildConsole:hide() end
    if ArjUI and ArjUI.mapper then ArjUI.mapper:hide() end

    self.state.lastDisplayMode = "zone"
    if ArjUI and ArjUI.panelIsVisible and not ArjUI:panelIsVisible("map") then return end
    self.ui.zoneContainer:show()

    self:renderZoneMap()
end

-- ============================================================
-- ZONE LAYOUT WITH SECTION DETECTION
-- ============================================================

function ArjMapper:computeZoneLayout(zoneId)
    local data = self.state.zoneData[zoneId]
    if not data or not data.nodes or not data.edges then return false end
    if data.layoutComputed then return true end

    local nodesById = {}
    local exitCount = {}  -- track how many exits each room has (hub detection)
    for _, n in ipairs(data.nodes) do
        nodesById[n.id] = n
        n.gx, n.gy, n.gz = nil, nil, nil
        n.exits = {}
        n.section = nil
        exitCount[n.id] = 0
    end

    -- Build adjacency and reverse adjacency (for bidirectional detection)
    local adjacency = {}
    local reverseAdj = {}  -- reverseAdj[to][from] = dir
    for _, e in ipairs(data.edges) do
        if e.from and e.to and e.direction then
            local dir = e.direction:lower():gsub("%s+", "")
            adjacency[e.from] = adjacency[e.from] or {}
            table.insert(adjacency[e.from], { to = e.to, dir = dir })
            
            reverseAdj[e.to] = reverseAdj[e.to] or {}
            reverseAdj[e.to][e.from] = dir
            
            if nodesById[e.from] then
                nodesById[e.from].exits[dir] = e.to
                exitCount[e.from] = (exitCount[e.from] or 0) + 1
            end
        end
    end

    local dirVec = {
        north     = {  0,  1,  0 },
        south     = {  0, -1,  0 },
        east      = {  1,  0,  0 },
        west      = { -1,  0,  0 },
        up        = {  0,  0,  1 },
        down      = {  0,  0, -1 },
        northeast = {  1,  1,  0 },
        northwest = { -1,  1,  0 },
        southeast = {  1, -1,  0 },
        southwest = { -1, -1,  0 },
    }
    
    local occupied = {}
    local function gridKey(x, y, z) return x .. "," .. y .. "," .. z end
    local function isOccupied(x, y, z) return occupied[gridKey(x, y, z)] ~= nil end
    local function occupy(x, y, z, id) occupied[gridKey(x, y, z)] = id end

    -- Check if placing at (tx, ty) would close a loop with an already-placed neighbor
    local function wouldCloseLoop(nodeId, tx, ty, tz)
        local node = nodesById[nodeId]
        if not node then return false end
        
        for dir, targetId in pairs(node.exits) do
            local target = nodesById[targetId]
            if target and target.gx then
                local vec = dirVec[dir]
                if vec then
                    local expectedX = tx + vec[1]
                    local expectedY = ty + vec[2]
                    local expectedZ = tz + vec[3]
                    if target.gx == expectedX and target.gy == expectedY and (target.gz or 0) == expectedZ then
                        return true  -- This placement closes a loop!
                    end
                end
            end
        end
        return false
    end

    -- Find free spot with loop closure awareness
    local function findFreeSpot(tx, ty, tz, dirHintX, dirHintY, nodeId)
        if not isOccupied(tx, ty, tz) then
            return tx, ty, tz
        end
        
        local candidates = {}
        for r = 1, 50 do
            for dx = -r, r do
                for dy = -r, r do
                    if math.abs(dx) == r or math.abs(dy) == r then
                        local nx, ny = tx + dx, ty + dy
                        if not isOccupied(nx, ny, tz) then
                            local score = r * 10
                            
                            -- Direction preference
                            if dirHintX and dirHintX ~= 0 then
                                if (dirHintX > 0 and dx < 0) or (dirHintX < 0 and dx > 0) then
                                    score = score + 100
                                elseif (dirHintX > 0 and dx > 0) or (dirHintX < 0 and dx < 0) then
                                    score = score - 5
                                end
                            end
                            if dirHintY and dirHintY ~= 0 then
                                if (dirHintY > 0 and dy < 0) or (dirHintY < 0 and dy > 0) then
                                    score = score + 100
                                elseif (dirHintY > 0 and dy > 0) or (dirHintY < 0 and dy < 0) then
                                    score = score - 5
                                end
                            end
                            
                            -- Bonus for loop closure
                            if nodeId and wouldCloseLoop(nodeId, nx, ny, tz) then
                                score = score - 200  -- Strong preference for loop closure
                            end
                            
                            table.insert(candidates, {x = nx, y = ny, score = score})
                        end
                    end
                end
            end
            
            if #candidates > 0 then
                table.sort(candidates, function(a, b) return a.score < b.score end)
                return candidates[1].x, candidates[1].y, tz
            end
        end
        return tx, ty, tz
    end

    -- Sort nodes by exit count (hubs first) for better initial placement
    local sortedNodes = {}
    for _, n in ipairs(data.nodes) do
        table.insert(sortedNodes, n)
    end
    table.sort(sortedNodes, function(a, b)
        return (exitCount[a.id] or 0) > (exitCount[b.id] or 0)
    end)

    -- Track sections and their bounds for packing
    local currentSection = 0
    local globalVisited = {}
    local sectionBounds = {}  -- [section] = {minX, maxX, minY, maxY}

    for _, startNode in ipairs(sortedNodes) do
        if not globalVisited[startNode.id] then
            currentSection = currentSection + 1
            sectionBounds[currentSection] = {minX = 0, maxX = 0, minY = 0, maxY = 0}
            
            local startId = startNode.id
            if nodesById[startId].gx == nil then
                local sx, sy, sz = 0, 0, 0
                if currentSection > 1 then
                    -- Pack sections: place new section after previous section's bounds
                    local prevBounds = sectionBounds[currentSection - 1]
                    sx = prevBounds.maxX + 3  -- 3 cell gap between sections
                end
                local fx, fy, fz = findFreeSpot(sx, sy, sz, 0, 0, startId)
                nodesById[startId].gx, nodesById[startId].gy, nodesById[startId].gz = fx, fy, fz
                occupy(fx, fy, fz, startId)
                sectionBounds[currentSection].minX = fx
                sectionBounds[currentSection].maxX = fx
                sectionBounds[currentSection].minY = fy
                sectionBounds[currentSection].maxY = fy
            end
            nodesById[startId].section = currentSection

            -- BFS with priority for bidirectional edges
            local queue = { startId }
            local qIdx = 1
            globalVisited[startId] = true

            while qIdx <= #queue do
                local id = queue[qIdx]
                qIdx = qIdx + 1

                local node = nodesById[id]
                if node and node.gx then
                    local baseX, baseY, baseZ = node.gx, node.gy, node.gz or 0
                    local neighbors = adjacency[id] or {}
                    
                    -- Sort neighbors: bidirectional edges first, then by exit count
                    table.sort(neighbors, function(a, b)
                        local aHasReturn = reverseAdj[id] and reverseAdj[id][a.to]
                        local bHasReturn = reverseAdj[id] and reverseAdj[id][b.to]
                        if aHasReturn and not bHasReturn then return true end
                        if bHasReturn and not aHasReturn then return false end
                        return (exitCount[a.to] or 0) > (exitCount[b.to] or 0)
                    end)

                    for _, edge in ipairs(neighbors) do
                        local target = nodesById[edge.to]
                        if target then
                            if target.gx == nil then
                                local vec = dirVec[edge.dir]
                                local idealX, idealY, idealZ
                                if vec then
                                    idealX = baseX + vec[1]
                                    idealY = baseY + vec[2]
                                    idealZ = baseZ + vec[3]
                                else
                                    idealX, idealY, idealZ = baseX + 1, baseY, baseZ
                                end

                                local dirHintX = vec and vec[1] or 0
                                local dirHintY = vec and vec[2] or 0
                                local fx, fy, fz = findFreeSpot(idealX, idealY, idealZ, dirHintX, dirHintY, target.id)
                                target.gx, target.gy, target.gz = fx, fy, fz
                                occupy(fx, fy, fz, target.id)
                                
                                -- Update section bounds
                                local bounds = sectionBounds[currentSection]
                                if fx < bounds.minX then bounds.minX = fx end
                                if fx > bounds.maxX then bounds.maxX = fx end
                                if fy < bounds.minY then bounds.minY = fy end
                                if fy > bounds.maxY then bounds.maxY = fy end
                            end
                            
                            target.section = currentSection
                            
                            if not globalVisited[target.id] then
                                globalVisited[target.id] = true
                                table.insert(queue, target.id)
                            end
                        end
                    end
                end
            end
        end
    end

    data.sectionCount = currentSection
    data.sectionBounds = sectionBounds
    data.layoutComputed = true
    return true
end

-- ============================================================
-- GET SECTION COLOR
-- ============================================================

function ArjMapper:getSectionColor(section)
    local colors = self.config.sectionColors
    if not section or section < 1 then return colors[1] end
    local idx = ((section - 1) % #colors) + 1
    return colors[idx]
end

-- ============================================================
-- CHECK IF EXIT IS FAR AND GET TARGET SECTION
-- ============================================================

function ArjMapper:getExitInfo(node, dir, nodesById)
    local targetId = node.exits[dir]
    if not targetId then return nil end
    
    local target = nodesById[targetId]
    if not target or not target.gx or not target.gy then return nil end
    
    local dx = math.abs(target.gx - node.gx)
    local dy = math.abs(target.gy - node.gy)
    
    return {
        isFar = (dx > 1 or dy > 1),
        targetSection = target.section,
        targetId = targetId
    }
end

-- ============================================================
-- CREATE OR GET LABEL
-- ============================================================

function ArjMapper:getLabel(key, x, y, w, h, tooltip, roomId)
    local label = self.ui.roomLabels[key]
    if not label then
        label = Geyser.Label:new({
            name = "Arj_" .. key,
            x = x, y = y,
            width = w, height = h,
        }, self.ui.zoneContainer)
        self.ui.roomLabels[key] = label
    else
        label:move(x, y)
        label:resize(w, h)
    end
    
    -- Set instant hover tooltip if provided (for room labels)
    if tooltip and roomId then
        label:setOnEnter(function()
            if ArjMapper.ui.hoverLabel then
                ArjMapper.ui.hoverLabel:echo("<center>" .. tooltip .. "</center>")
                -- Keep tooltips inside the map at narrow window sizes.
                local mapWidth = ArjUI.mapWrap:get_width()
                local tooltipWidth = math.min(200, math.max(1, mapWidth - 4))
                ArjMapper.ui.hoverLabel:resize(tooltipWidth, 24)
                local labelX = math.max(2, math.min(x + w/2 - tooltipWidth/2, mapWidth - tooltipWidth - 2))
                local labelY = y - 28  -- above the room
                if labelY < 0 then labelY = y + h + 4 end  -- below if too high
                ArjMapper.ui.hoverLabel:move(labelX, labelY)
                ArjMapper.ui.hoverLabel:show()
                ArjMapper.ui.hoverLabel:raise()
            end
        end)
        label:setOnLeave(function()
            if ArjMapper.ui.hoverLabel then
                ArjMapper.ui.hoverLabel:hide()
            end
        end)
    else
        -- Player dots and exit decorations must not intercept room hover.
        label:enableClickthrough()
    end
    
    return label
end
-- ZONE RENDER
-- ============================================================

function ArjMapper:renderZoneMap()
    if ArjUI and ArjUI.panelIsVisible and not ArjUI:panelIsVisible("map") then return end
    if not self.ui.zoneContainer then return end
    
    -- Coalesce rapid updates using wall time, retaining the final update.
    -- os.clock() measures CPU time and can leave an idle client's map stale.
    local now = getEpoch()
    if now - (self.state.lastRenderTime or 0) < 0.25 then
        if not self.renderTimer then
            self.renderTimer = tempTimer(0.25, function()
                self.renderTimer = nil
                if self.state.enabled then self:renderZoneMap() end
            end)
        end
        return
    end
    self.state.lastRenderTime = now

    local zoneId = self.state.currentZone
    local currentRoom = self.state.currentRoom
    local data = self.state.zoneData[zoneId]

    if self.state.lastZoneId ~= zoneId then
        self:clearZoneDisplay()
        self.state.lastZoneId = zoneId
    end
    self.ui.zoneContainer:echo("")

    if not data or not data.nodes or #data.nodes == 0 then
        self.ui.zoneContainer:echo([[
            <center><br/><br/><font color='#888' size='4'>No map data</font></center>
        ]])
        return
    end

    if not self:computeZoneLayout(zoneId) then
        self.ui.zoneContainer:echo([[
            <center><br/><br/><font color='#888' size='4'>Layout failed</font></center>
        ]])
        return
    end

    -- Find player
    local playerGX, playerGY, playerGZ = 0, 0, 0
    local playerNode = nil
    local nodesById = {}
    
    for _, node in ipairs(data.nodes) do
        nodesById[node.id] = node
        if node.id == currentRoom and node.gx and node.gy then
            playerGX, playerGY = node.gx, node.gy
            playerGZ = node.gz or 0
            playerNode = node
        end
    end
    
    if not playerNode and ArjUI.mapOrigin ~= ArjUI.webOrigin then
        self:clearZoneDisplay()
        self.ui.zoneContainer:echo("<center><br/><br/><font color='#888'>Room missing<br/>from this map</font></center>")
        return
    end
    self.state.currentZ = playerGZ

    local containerW = self.ui.zoneContainer:get_width() or 250
    local containerH = self.ui.zoneContainer:get_height() or 250

    local roomSize = self.config.roomSize
    local cellSize = self.config.cellSize
    local passageWidth = self.config.passageWidth
    local viewRadius = self.config.viewRadius

    local centerX = math.floor(containerW / 2)
    local centerY = math.floor(containerH / 2)

    self.ui.zoneContainer:echo("")

    local colors = self.config.colors
    local activeLabels = {}
    
    -- Get doors for current room from state
    local currentRoomDoors = self.state.roomDoors[currentRoom] or {}

    -- Render rooms on current Z level
    for _, node in ipairs(data.nodes) do
        if node.gx and node.gy and (node.gz or 0) == playerGZ then
            local dx = node.gx - playerGX
            local dy = node.gy - playerGY

            if math.abs(dx) <= viewRadius and math.abs(dy) <= viewRadius then
                local cellCenterX = centerX + (dx * cellSize)
                local cellCenterY = centerY - (dy * cellSize)
                
                local roomX = cellCenterX - roomSize/2
                local roomY = cellCenterY - roomSize/2

                -- Only render rooms that are fully within the container bounds (with small margin)
                if roomX >= 0 and roomX + roomSize <= containerW and
                   roomY >= 0 and roomY + roomSize <= containerH then

                    -- Build tooltip with room info (format like web: #ID - Name)
                    local roomName = node.label or node.name or ("Room " .. tostring(node.id))
                    -- Strip Duris color codes (&+X, &-X, &=XY, &N, &], etc.)
                    roomName = roomName:gsub("&%+%a", ""):gsub("&%-%a", ""):gsub("&=%a%a", ""):gsub("&[nN%]]", "")
                    local tooltip = "#" .. tostring(node.id) .. " - " .. roomName

                    -- Unified floor approach: room and passages are same color, walls only on outer edges
                    local roomKey = "room_" .. tostring(node.id)
                    local roomLabel = self:getLabel(roomKey, roomX, roomY, roomSize, roomSize, tooltip, node.id)
                    local isCurrentRoom = (node.id == currentRoom)
                    local floorC = colors.floorColor
                    local roomC = isCurrentRoom and colors.roomHighlight or floorC
                    local exits = node.exits or {}
                    
                    -- Get door info for this room (only current room has live door data)
                    local doorInfo = {}
                    if node.id == currentRoom then
                        doorInfo = currentRoomDoors
                    end
                    
                    -- Floor tile with subtle rounded corners
                    local cornerRadius = 3
                    roomLabel:setStyleSheet(string.format(
                        "background-color: rgb(%d,%d,%d); border-radius: %dpx;",
                        roomC[1], roomC[2], roomC[3], cornerRadius))
                    roomLabel:show()
                    roomLabel:raise()
                    activeLabels[roomKey] = true

                    -- Helper to get passage color (same as floor, unless door/far)
                    local function getPassageColor(dir)
                        if doorInfo[dir] then
                            return colors.doorClosed
                        end
                        local exitInfo = self:getExitInfo(node, dir, nodesById)
                        if exitInfo and exitInfo.isFar then
                            return colors.farExit
                        end
                        return floorC  -- same as room floor
                    end

                    -- Passages extend the floor - same color as room
                    -- North passage
                    if exits.north then
                        local passKey = "pass_n_" .. tostring(node.id)
                        local passX = cellCenterX - passageWidth/2
                        local passY = roomY - (cellSize - roomSize)/2
                        local passH = (cellSize - roomSize)/2
                        
                        local passLabel = self:getLabel(passKey, passX, passY, passageWidth, passH)
                        local pc = getPassageColor("north")
                        passLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d);", pc[1], pc[2], pc[3]))
                        passLabel:show()
                        activeLabels[passKey] = true
                    end

                    -- South passage
                    if exits.south then
                        local passKey = "pass_s_" .. tostring(node.id)
                        local passX = cellCenterX - passageWidth/2
                        local passY = roomY + roomSize
                        local passH = (cellSize - roomSize)/2
                        
                        local passLabel = self:getLabel(passKey, passX, passY, passageWidth, passH)
                        local pc = getPassageColor("south")
                        passLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d);", pc[1], pc[2], pc[3]))
                        passLabel:show()
                        activeLabels[passKey] = true
                    end

                    -- East passage
                    if exits.east then
                        local passKey = "pass_e_" .. tostring(node.id)
                        local passX = roomX + roomSize
                        local passY = cellCenterY - passageWidth/2
                        local passW = (cellSize - roomSize)/2
                        
                        local passLabel = self:getLabel(passKey, passX, passY, passW, passageWidth)
                        local pc = getPassageColor("east")
                        passLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d);", pc[1], pc[2], pc[3]))
                        passLabel:show()
                        activeLabels[passKey] = true
                    end

                    -- West passage
                    if exits.west then
                        local passKey = "pass_w_" .. tostring(node.id)
                        local passX = roomX - (cellSize - roomSize)/2
                        local passY = cellCenterY - passageWidth/2
                        local passW = (cellSize - roomSize)/2
                        
                        local passLabel = self:getLabel(passKey, passX, passY, passW, passageWidth)
                        local pc = getPassageColor("west")
                        passLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d);", pc[1], pc[2], pc[3]))
                        passLabel:show()
                        activeLabels[passKey] = true
                    end

                    -- Up indicator (arrow in top-right corner)
                    if exits.up then
                        local upKey = "up_" .. tostring(node.id)
                        local indSize = 10
                        local upLabel = self:getLabel(upKey, roomX + roomSize - indSize, roomY, indSize, indSize)
                        local uc = colors.upExit
                        upLabel:setStyleSheet(string.format(
                            "background-color: transparent; color: rgb(%d,%d,%d); font-size: 9px; font-weight: bold;",
                            uc[1], uc[2], uc[3]))
                        upLabel:echo("<center>▲</center>")
                        upLabel:show()
                        upLabel:raise()
                        activeLabels[upKey] = true
                    end

                    -- Down indicator (arrow in bottom-right corner)
                    if exits.down then
                        local downKey = "down_" .. tostring(node.id)
                        local indSize = 10
                        local downLabel = self:getLabel(downKey, roomX + roomSize - indSize, roomY + roomSize - indSize, indSize, indSize)
                        local dc = colors.downExit
                        downLabel:setStyleSheet(string.format(
                            "background-color: transparent; color: rgb(%d,%d,%d); font-size: 9px; font-weight: bold;",
                            dc[1], dc[2], dc[3]))
                        downLabel:echo("<center>▼</center>")
                        downLabel:show()
                        downLabel:raise()
                        activeLabels[downKey] = true
                    end

                    -- Diagonal passages with small connecting squares
                    -- Creates a visual "stepping stone" path in the diagonal direction
                    local diagPassSize = math.floor(passageWidth * 0.8)
                    local diagOffset = math.floor(cellSize / 3)
                    
                    -- Northeast passage
                    if exits.northeast or exits.ne then
                        local neKey = "pass_ne_" .. tostring(node.id)
                        local neX = roomX + roomSize - 2
                        local neY = roomY - diagOffset + diagPassSize/2
                        local neLabel = self:getLabel(neKey, neX, neY, diagPassSize, diagPassSize)
                        local pc = getPassageColor("northeast")
                        neLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d); border-radius: 2px;",
                            pc[1], pc[2], pc[3]))
                        neLabel:show()
                        activeLabels[neKey] = true
                    end
                    
                    -- Northwest passage
                    if exits.northwest or exits.nw then
                        local nwKey = "pass_nw_" .. tostring(node.id)
                        local nwX = roomX - diagOffset + diagPassSize/2
                        local nwY = roomY - diagOffset + diagPassSize/2
                        local nwLabel = self:getLabel(nwKey, nwX, nwY, diagPassSize, diagPassSize)
                        local pc = getPassageColor("northwest")
                        nwLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d); border-radius: 2px;",
                            pc[1], pc[2], pc[3]))
                        nwLabel:show()
                        activeLabels[nwKey] = true
                    end
                    
                    -- Southeast passage
                    if exits.southeast or exits.se then
                        local seKey = "pass_se_" .. tostring(node.id)
                        local seX = roomX + roomSize - 2
                        local seY = roomY + roomSize - diagPassSize/2
                        local seLabel = self:getLabel(seKey, seX, seY, diagPassSize, diagPassSize)
                        local pc = getPassageColor("southeast")
                        seLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d); border-radius: 2px;",
                            pc[1], pc[2], pc[3]))
                        seLabel:show()
                        activeLabels[seKey] = true
                    end
                    
                    -- Southwest passage
                    if exits.southwest or exits.sw then
                        local swKey = "pass_sw_" .. tostring(node.id)
                        local swX = roomX - diagOffset + diagPassSize/2
                        local swY = roomY + roomSize - diagPassSize/2
                        local swLabel = self:getLabel(swKey, swX, swY, diagPassSize, diagPassSize)
                        local pc = getPassageColor("southwest")
                        swLabel:setStyleSheet(string.format(
                            "background-color: rgb(%d,%d,%d); border-radius: 2px;",
                            pc[1], pc[2], pc[3]))
                        swLabel:show()
                        activeLabels[swKey] = true
                    end
                end
            end
        end
    end

    -- Player dot with glow effect
    if playerNode then
        -- Outer glow ring
        local glowKey = "player_glow"
        local glowSize = self.config.playerDotSize + 4
        local glowLabel = self:getLabel(glowKey, centerX - glowSize/2, centerY - glowSize/2, glowSize, glowSize)
        local gc = colors.playerGlow
        glowLabel:setStyleSheet(string.format(
            "background-color: rgba(%d,%d,%d,80); border-radius: %dpx;",
            gc[1], gc[2], gc[3], math.floor(glowSize/2)))
        glowLabel:show()
        glowLabel:raise()
        activeLabels[glowKey] = true
        
        -- Inner dot
        local dotKey = "player_dot"
        local dotSize = self.config.playerDotSize
        local dotLabel = self:getLabel(dotKey, centerX - dotSize/2, centerY - dotSize/2, dotSize, dotSize)
        local dc = colors.playerDot
        dotLabel:setStyleSheet(string.format(
            "background-color: rgb(%d,%d,%d); border-radius: %dpx; border: 1px solid rgba(255,255,255,100);",
            dc[1], dc[2], dc[3], math.floor(dotSize/2)))
        dotLabel:show()
        dotLabel:raise()
        activeLabels[dotKey] = true
    end

    -- Hide unused
    for key, label in pairs(self.ui.roomLabels) do
        if not activeLabels[key] and type(label) == "table" and label.hide then
            label:hide()
        end
    end
    
    -- Raise our zoom buttons above the map after rendering
    if self.ui.zoomIn then self.ui.zoomIn:raise() end
    if self.ui.zoomOut then self.ui.zoomOut:raise() end
end

-- ============================================================
-- FETCH ZONE DATA
-- ============================================================

local function validZoneData(data)
    if type(data) ~= "table" or type(data.nodes) ~= "table" or type(data.edges) ~= "table" then return false end
    local ids = {}
    for _, node in ipairs(data.nodes) do
        if type(node) ~= "table" or type(node.id) ~= "number" or ids[node.id] then return false end
        if node.name ~= nil and type(node.name) ~= "string" then return false end
        if node.label ~= nil and type(node.label) ~= "string" then return false end
        ids[node.id] = true
    end
    for _, edge in ipairs(data.edges) do
        if type(edge) ~= "table" or type(edge.from) ~= "number" or type(edge.to) ~= "number" or type(edge.direction) ~= "string" then return false end
    end
    return true
end

function ArjMapper:cancelZoneRequests()
    for _, request in pairs(self.requests or {}) do request.finish() end
    self.requests = {}
end

function ArjMapper:invalidateZoneData()
    self:cancelZoneRequests()
    self.state.zoneData = {}
    self.state.lastZoneId = nil
end

function ArjMapper:fetchZoneData(zoneId, callback)
    if not zoneId or not ArjUI.mapOrigin then return end

    if self.state.zoneData[zoneId] then
        if callback then callback(self.state.zoneData[zoneId]) end
        return
    end

    self.requests = self.requests or {}
    if self.requests[zoneId] then return end
    self.requestSerial = (self.requestSerial or 0) + 1

    local url = ArjUI.mapOrigin .. "/api/wiki/zones/" .. tostring(zoneId) .. "/map-data"
    -- Mudlet opens the destination after the HTTP reply arrives. Removing the
    -- private directory at timeout or cancellation prevents a later file write.
    local downloadDir = string.format("%s/arjmapper-map-%.0f-%d", getMudletHomeDir(), getEpoch() * 1000, self.requestSerial)
    if not lfs.mkdir(downloadDir) then
        self:out("<yellow>[Mapper]<reset> Could not create a zone download directory\n")
        return
    end
    local tempFile = downloadDir .. "/map.json"
    local request = {}
    self.requests[zoneId] = request
    function request.finish()
        if request.done then return end
        request.done = true
        if request.success then killAnonymousEventHandler(request.success) end
        if request.failure then killAnonymousEventHandler(request.failure) end
        if request.timeout then killTimer(request.timeout) end
        if self.requests[zoneId] == request then self.requests[zoneId] = nil end
        os.remove(tempFile)
        lfs.rmdir(downloadDir)
    end

    request.success = registerAnonymousEventHandler("sysDownloadDone", function(_, filename)
        if filename ~= tempFile or self.requests[zoneId] ~= request then return end
        local data
        local file = io.open(filename, "r")
        if file then
            local content = file:read("*a")
            file:close()
            local ok, decoded = pcall(yajl.to_value, content)
            if ok and validZoneData(decoded) then data = decoded end
        end
        request.finish()
        if not data then
            self:out("<yellow>[Mapper]<reset> Invalid zone map response\n")
            return
        end
        self.state.zoneData[zoneId] = data
        self:out(string.format("<green>[Mapper]<reset> Zone %s: %d rooms\n", tostring(zoneId), #data.nodes))
        -- Cache delayed replies, but only paint the active, unpaused zone.
        if callback and self.state.enabled and self.state.currentZone == zoneId and not self.state.inWilderness then
            callback(data)
        end
    end)

    local function fail(message)
        if self.requests[zoneId] ~= request then return end
        request.finish()
        self:out(message)
    end
    request.failure = registerAnonymousEventHandler("sysDownloadError", function(_, _, filename)
        if filename == tempFile then fail("<yellow>[Mapper]<reset> Zone fetch failed\n") end
    end)
    request.timeout = tempTimer(15, function()
        fail("<yellow>[Mapper]<reset> Zone fetch timed out; move or look to retry\n")
    end)
    local ok = downloadFile(tempFile, url)
    if not ok then request.finish() end
end

-- ============================================================
-- PARSE DOORS FROM GMCP EXITS
-- Duris uses # to mark doors, e.g., "South#" means south has a door
-- ============================================================

function ArjMapper:parseDoorsFromGMCP(roomData)
    local doors = {}
    
    -- Door markers are not available from Room.Info exits yet
    -- ({ "North", "South#" } or { north = 123 }); nothing is detected.
    return doors
end

-- ============================================================
-- PROCESS ROOM
-- ============================================================

function ArjMapper:processRoom(roomData)
    if not self.state.enabled or not roomData then return end

    local wasWild = self.state.inWilderness
    local isWild = self:isWilderness(roomData)

    self.state.inWilderness = isWild

    if isWild then
        if not wasWild then self:out("<yellow>[Mapper]<reset> Wilderness\n") end
        self:showWilderness()
        return
    end

    if wasWild then self:out("<green>[Mapper]<reset> Zone\n") end

    local roomId = roomData.num
    local zoneId = roomData.zone
    if not roomId or roomId == 0 then return end

    self.state.currentRoom = roomId
    self.state.currentZone = zoneId
    self.state.currentCoords = roomData.coords
    self.state.visitedRooms[roomId] = true
    
    local doors = {}
    local directions = {n="north", e="east", s="south", w="west", u="up", d="down",
      ne="northeast", nw="northwest", se="southeast", sw="southwest"}
    -- Older payloads used a trailing #; explicit door state takes precedence.
    for dir in pairs(roomData.exits or {}) do
        if dir:find("#", 1, true) then
            local key = dir:lower():gsub("#", ""):gsub("%s+", "")
            doors[directions[key] or key] = true
        end
    end
    for dir, door in pairs(roomData.doors or {}) do
        if type(door) == "table" then
            doors[directions[dir] or dir] = door.closed == true
        end
    end
    self.state.roomDoors[roomId] = doors

    if zoneId and not self.state.zoneData[zoneId] then
        -- Retire the previous zone/wilderness while a new map is unavailable.
        self:showZoneMap()
        self:fetchZoneData(zoneId, function() self:showZoneMap() end)
    else
        self:showZoneMap()
    end
end

function ArjMapper:reloadZone()
    local zoneId = self.state.currentZone
    if not self.state.enabled or not zoneId or self.state.inWilderness then return end
    self:showZoneMap()
    self:fetchZoneData(zoneId, function() self:showZoneMap() end)
end

function ArjMapper:processWildernessMap(mapData)
    if not self.state.enabled then return end
    self:updateWildernessMap(mapData)
end

-- ============================================================
-- EVENT HANDLERS
-- ============================================================

function ArjMapper:setupHandlers()
    for _, h in ipairs(self.handlers) do killAnonymousEventHandler(h) end
    self.handlers = {}

    table.insert(self.handlers, registerAnonymousEventHandler("gmcp.Room.Info", function()
        if not ArjUI:atAccountMenu() and gmcp and gmcp.Room and gmcp.Room.Info then
            ArjMapper:processRoom(gmcp.Room.Info)
        end
    end))

    table.insert(self.handlers, registerAnonymousEventHandler("gmcp.Room.Map", function()
        if ArjUI.rustRoster and ArjUI.rosterSelection then ArjUI.entryMap=true end
        if not ArjUI:atAccountMenu() and gmcp and gmcp.Room and gmcp.Room.Map then
            ArjMapper:processWildernessMap(gmcp.Room.Map)
        end
    end))
end

-- ============================================================
-- WILDERNESS LEGEND (mapper legend)
-- ============================================================
-- The server's default glyphs (Duris src/world/map.c sector_symbol[]), with
-- their colour codes, rendered through the same parser and profile palette as
-- the map. Players who choose other glyphs with the game's `glyphs` command
-- will see those on the map instead.
ArjMapper.LEGEND = {
    { "Terrain", {
        { "&=wl^", "town" }, { "&+L+", "road" }, { "&+g.", "field" }, { "&+g*", "forest" },
        { "&=lg*", "snowy forest" }, { "&+y^", "hills" }, { "&+yM", "mountains" }, { "&=yY.", "desert" },
        { "&+W.", "tundra" }, { "&=mL*", "swamp" }, { "&=cwr", "shallows" }, { "&=bB ", "deep water" },
        { "&=rR ", "lava, fire" } } },
    { "Underdark", {
        { "&=mL.", "wilds" }, { "&=wl*", "city" }, { "&+m.", "inside" }, { "&+LM", "mountains" },
        { "&=rL*", "slime" }, { "&+M,", "low ceiling" }, { "&+Mo", "mushrooms" } } },
    { "Places", {
        { "&=wL#", "castle wall" }, { "&=wB^", "castle gate" }, { "&+rO", "castle" }, { "&+C#", "building" },
        { "&+MO", "portal" }, { "&+CG", "guildhall" }, { "&+Ym", "mine" }, { "&+ym", "gem mine" } } },
    { "Beings", {
        { "&+W@", "you" }, { "&=LGP", "group" }, { "&=LYP", "good player" }, { "&=LRP", "evil player" },
        { "&=LWP", "player" }, { "&=LBM", "mob" }, { "&=LRD", "dragon" }, { "&=LWW", "witch" } } },
    { "Ships", {
        { "&+W^>v<", "your ship" }, { "&+YS", "good" }, { "&+RS", "evil" }, { "&+LS", "undead" },
        { "&+MS", "neutral" }, { "&+WS", "other" }, { "&+WF", "ferry" }, { "&=bLo", "cargo" } } },
    { "Marks", {
        { "&+rC", "corpse" }, { "&+Y.", "tracks" }, { "&+R.", "blood" }, { "&+r.", "old blood" },
        { "&+LD", "magic dark" }, { "&+WL", "magic light" }, { "&=LYF", "CTF flag" } } },
    { "Resources", {
        { "&+Wo", "stone" }, { "&+Gt", "timber" }, { "&+Yf", "flax" }, { "&+Cw", "spring" },
        { "&+wo", "UD ore" }, { "&+mm", "UD fungus" }, { "&+mf", "UD silk" }, { "&+cw", "UD pool" } } },
}

-- decho lines for the legend, one category per line.
function ArjMapper:legendLines()
    local lines = {}
    for _, group in ipairs(self.LEGEND) do
        local cells = {}
        for _, entry in ipairs(group[2]) do
            cells[#cells + 1] = self:parseWildernessMap(entry[1]) .. " " .. entry[2]
        end
        lines[#lines + 1] = string.format("<200,170,110>%-10s<r>", group[1]) .. table.concat(cells, "  ")
    end
    return lines
end

function ArjMapper:showLegend()
    local window = ArjUI and ArjUI.console and ArjUI:outputName()
    local function put(text) if window then decho(window, text) else decho(text) end end
    put("\n<200,170,110>== Wilderness map legend (server defaults) ==<r>\n")
    for _, line in ipairs(self:legendLines()) do put(line .. "\n") end
    put("<128,128,128>Your own choices from the game's 'glyphs' command replace these on the map.<r>\n")
end

-- ============================================================
-- UTILITY
-- ============================================================

function ArjMapper:out(text)
    if ArjUI and ArjUI.console then
        cecho(ArjUI:outputName(), text)
    else
        cecho(text)
    end
end

-- ============================================================
-- COMMANDS
-- ============================================================

function ArjMapper:setupAliases()
    if self.alias then killAlias(self.alias) end

    self.alias = tempAlias("^mapper ?(.*)$", function()
        local cmd = (matches[2] or ""):lower()

        if cmd == "on" then
            local resuming = not ArjMapper.state.enabled
            ArjMapper.state.enabled = true
            ArjMapper:out("<green>[Mapper]<reset> Enabled\n")
            if resuming then
                ArjUI:applyPanelFont("WILDERNESS")
                if ArjMapper.state.lastDisplayMode == "zone" then ArjMapper:reloadZone() end
            end

        elseif cmd == "off" then
            ArjMapper.state.enabled = false
            ArjMapper:out("<yellow>[Mapper]<reset> Disabled\n")
            
        elseif cmd == "debug" then
            -- Show current room's GMCP data
            if gmcp and gmcp.Room and gmcp.Room.Info then
                ArjMapper:out("<cyan>[Debug] Room Info:<reset>\n")
                ArjMapper:out(string.format("  num = %s\n", tostring(gmcp.Room.Info.num)))
                ArjMapper:out(string.format("  zone = %s\n", tostring(gmcp.Room.Info.zone)))
                
                if gmcp.Room.Info.exits then
                    ArjMapper:out("<cyan>[Debug] Exits (raw):<reset>\n")
                    for k, v in pairs(gmcp.Room.Info.exits) do
                        ArjMapper:out(string.format("  key='%s' (%s) -> value='%s' (%s)\n", 
                            tostring(k), type(k), tostring(v), type(v)))
                    end
                end
                
                -- Show what doors we detected
                local roomId = gmcp.Room.Info.num
                if roomId and ArjMapper.state.roomDoors[roomId] then
                    ArjMapper:out("<cyan>[Debug] Detected doors:<reset>\n")
                    for dir, val in pairs(ArjMapper.state.roomDoors[roomId]) do
                        ArjMapper:out(string.format("  %s = %s\n", dir, tostring(val)))
                    end
                else
                    ArjMapper:out("<cyan>[Debug] No doors detected<reset>\n")
                end
                
                -- Show zone data exits for this room
                local zoneId = gmcp.Room.Info.zone
                if zoneId and ArjMapper.state.zoneData[zoneId] then
                    local data = ArjMapper.state.zoneData[zoneId]
                    for _, node in ipairs(data.nodes or {}) do
                        if node.id == roomId then
                            ArjMapper:out("<cyan>[Debug] Zone data exits for this room:<reset>\n")
                            for dir, dest in pairs(node.exits or {}) do
                                ArjMapper:out(string.format("  %s -> %s\n", dir, tostring(dest)))
                            end
                            break
                        end
                    end
                end
            else
                ArjMapper:out("<yellow>[Debug] No GMCP Room data available<reset>\n")
            end

        elseif cmd == "status" then
            ArjMapper:showStatus()

        elseif cmd == "legend" then
            ArjMapper:showLegend()

        elseif cmd == "reload" then
            ArjMapper:invalidateZoneData()
            ArjMapper:clearZoneDisplay()
            ArjMapper:out("<cyan>[Mapper]<reset> Cache cleared\n")

        elseif cmd:match("^size%s+(%d+)") then
            local val = tonumber(cmd:match("^size%s+(%d+)"))
            if val and val >= 8 and val <= 20 then
                ArjMapper.config.roomSize = val
                ArjMapper.config.cellSize = val + 6
                ArjMapper:clearZoneDisplay()
                ArjMapper:renderZoneMap()
                ArjMapper:out(string.format("<cyan>[Mapper]<reset> Room size: %d\n", val))
            end

        else
            ArjMapper:out("<cyan>[Mapper v1.0]<reset>\n")
            ArjMapper:out("  on | off | status | reload | debug | legend\n")
            ArjMapper:out("  size <8-20> - room size\n")
            ArjMapper:out("\n")
            ArjMapper:out("  <90,170,255>▲<reset>=Up  <90,210,130>▼<reset>=Down  <255,70,70>●<reset>=You\n")
            ArjMapper:out("  <220,70,70>━<reset>=Door  <255,200,100>■<reset>=Diagonal  Colored=Section\n")
        end
    end)
    
    -- Alias to reload/refresh map layout
    self.reloadAlias = tempAlias("^/mapreload$", function()
        ArjMapper:invalidateZoneData()
        ArjMapper:clearZoneDisplay()
        ArjMapper:out("<cyan>[Mapper]<reset> Cache cleared. Move or 'look' to reload.\n")
    end)
end

function ArjMapper:showStatus()
    self:out(ArjUI:gameStatus() .. "\n")
    self:out("\n<cyan>══ ArjMapper v1.0 ══<reset>\n")
    self:out(string.format("  Mode: %s\n",
        self.state.inWilderness and "<yellow>Wild<reset>" or "<green>Zone<reset>"))
    self:out(string.format("  Zone: %s | Room: %s | Z: %d\n",
        tostring(self.state.currentZone), tostring(self.state.currentRoom), self.state.currentZ or 0))
    
    local data = self.state.zoneData[self.state.currentZone]
    if data and data.sectionCount then
        self:out(string.format("  Sections: %d disconnected areas\n", data.sectionCount))
    end
    
    local cached = 0
    for _ in pairs(self.state.zoneData) do cached = cached + 1 end
    self:out(string.format("  Cached: %d zones\n", cached))
    self:out("<cyan>════════════════════<reset>\n")
end

-- ============================================================
-- INIT / CLEANUP
-- ============================================================

function ArjMapper:kill()
    if self.viewportTimer then killTimer(self.viewportTimer); self.viewportTimer=nil end
    if self.initTimer then killTimer(self.initTimer); self.initTimer = nil end
    if self.renderTimer then killTimer(self.renderTimer); self.renderTimer = nil end
    self:cancelZoneRequests()
    for _, h in ipairs(self.handlers) do killAnonymousEventHandler(h) end
    self.handlers = {}
    if self.alias then killAlias(self.alias); self.alias = nil end
    if self.reloadAlias then killAlias(self.reloadAlias); self.reloadAlias = nil end
    self:clearZoneDisplay()
    for _, widget in pairs(self.ui) do
        if type(widget) == "table" and widget.hide then
            if widget.delete then widget:delete() else widget:hide() end
        end
    end
    self.ui = { roomLabels = {} }
end

function ArjMapper:resetSession()
    if self.viewportTimer then killTimer(self.viewportTimer); self.viewportTimer=nil end
    self.state.lastWildernessMap=nil
    if self.renderTimer then killTimer(self.renderTimer); self.renderTimer = nil end
    self:cancelZoneRequests()
    self.state.currentRoom, self.state.currentZone, self.state.currentCoords = nil, nil, nil
    self.state.inWilderness = false
    self.state.roomDoors, self.state.visitedRooms = {}, {}
    self:clearZoneDisplay()
    if self.ui.wildConsole then self.ui.wildConsole:clear(); self.ui.wildConsole:hide() end
    self:showZoneMap()
end

function ArjMapper:init()
    self:kill()

    -- ArjUI builds mapWrap before this script runs. Install the console
    -- before subscribing so an early Room.Map survives the delayed banner.
    self.state.lastDisplayMode = nil
    self:setupUI()
    self.initTimer = tempTimer(0.5, function()
        self.initTimer = nil
        ArjMapper:out("\n<green>══ ArjMapper v1.0 ══<reset>\n")
        ArjMapper:out("  <dim_gray>Type 'mapper' for help<reset>\n")
        ArjMapper:out("<green>════════════════════<reset>\n\n")
    end)

    self:setupHandlers()
    self:setupAliases()
end

ArjMapper:init()

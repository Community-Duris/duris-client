local T = DurisTest
ArjUI.initialDataRequested = true
local automatic

-- Model display_map_room's odd grid, including invisible terrain margins.
local function surface(n, indent, glyph, newline)
    local rows = {}
    local half = math.floor(.6 * n)
    for y = -half, half do
        local row = string.rep(" ", indent)
        for x = -n, n do
            if x == 0 and y == 0 then
                row = row .. "&+W" .. glyph
            elseif y*y + 2*x*x <= n*n then
                row = row .. "&+G."
            else
                row = row .. "&n "
            end
        end
        rows[#rows+1] = row
    end
    T.emit("Room.Map", {map=table.concat(rows, newline)..newline})
end

local function centered(marker)
    local console = ArjMapper.ui.wildConsole
    local text = T.lines(console.name)
    local before = text:sub(1, assert(text:find(marker, 1, true))-1)
    local _, row = before:gsub("\n", "")
    local col = utf8.len(before:match("[^\n]*$"))
    local cw, ch = calcFontSize(console.name)
    local wrap = ArjUI.mapWrap
    local dx = console:get_x() - wrap:get_x() + (col+.5)*cw - wrap:get_width()/2
    local dy = console:get_y() - wrap:get_y() + (row+.5)*ch - wrap:get_height()/2
    T.check(math.abs(dx)<=1 and math.abs(dy)<=1, "center offset "..dx..", "..dy)
    return text
end

T.steps({
    {name="automatic", run=function()
        T.emit("Room.Info",{num=0,zone=600,name="Surface",area="Open plains",exits={north=true}})
        surface(8, 0, "@", "\n")
        automatic = centered("@")
    end},
    {name="manual-look", run=function()
        surface(8, 11, "@", "\r\n")
        T.check(centered("@")==automatic, "terminal indentation leaves grid unchanged")
    end},
    {name="forest", run=function()
        surface(3, 0, "@", "\\n")
        centered("@")
    end},
    {name="ship", run=function()
        surface(10, 11, ">", "\n")
        centered(">")
    end},
    {name="oversized", run=function()
        surface(30, 0, "@", "\n")
        centered("@")
    end},
    {name="zoom", run=function()
        ArjMapper:zoomIn()
        centered("@")
        ArjMapper:zoomOut()
        centered("@")
    end},
    {name="font", run=function()
        expandAlias("ui font wilderness 10")
    end, verify=function()
        T.check(getFontSize(ArjMapper.ui.wildConsole.name)==10, "wilderness font applied")
        centered("@")
    end},
    {name="maximize", wait=.5, run=function()
        ArjUI:panelAction("map","maximize")
    end, verify=function()
        centered("@")
    end},
    {name="restore", wait=.5, run=function()
        ArjUI:panelAction("map","maximize")
        expandAlias("ui font wilderness reset")
    end, verify=function()
        centered("@")
    end},
    {name="custom", run=function()
        T.emit("Room.Map", {map="&+G\195\169.&+W*&+G.."})
        T.check(centered("*"):find("\195\169.",1,true), "single-cell UTF-8 terrain survives")
    end},
    {name="startup", wait=.8, run=function()
        ArjMapper:resetSession()
        ArjMapper:init()
        surface(3, 0, "@", "\n")
        T.emit("Room.Info",{num=0,zone=600,name="Surface",exits={north=true}})
        centered("@")
    end, verify=function()
        T.check(not ArjMapper.ui.wildConsole.hidden, "startup timer preserves early map")
        centered("@")
    end},
    {name="return-without-map", run=function()
        T.emit("Room.Info",{num=101,name="Zone",exits={}})
        T.emit("Room.Info",{num=0,zone=600,name="Return",exits={north=true}})
        T.check(not T.lines(ArjMapper.ui.wildConsole.name):find("@",1,true),
            "no previous terrain on return before Room.Map")
        surface(8, 0, "@", "\n")
        centered("@")
    end},
    {name="invalid-payload", run=function()
        T.emit("Room.Map",{map=42})
        ArjMapper:refreshViewport()
    end, verify=function()
        T.check(centered("@")==automatic, "invalid data cannot poison the cached grid")
    end},
    {name="pause-resume", run=function()
        local name = ArjMapper.ui.wildConsole.name
        local size = getFontSize(name)
        expandAlias("mapper off")
        ArjMapper:zoomIn()
        T.check(centered("@")==automatic and getFontSize(name)==size, "paused zoom stays frozen")
        ArjMapper:zoomOut()
        expandAlias("ui font wilderness 10")
        T.emit("Room.Map",{map="IGNORED"})
        T.check(getFontSize(name)==size and T.lines(name)==automatic, "paused font and data deferred")
        expandAlias("mapper on")
    end, verify=function()
        T.check(getFontSize(ArjMapper.ui.wildConsole.name)==10, "resume applies saved font")
        centered("@")
    end},
})

-- Test the scrolling GAME OUTPUT mini-console, independently of the MAP panel.
local T, output = DurisTest, "ArjUI_Console"
local function height() return getLastLineNumber(output) end
local function rows(first) return getLines(output, first, height()) or {} end
local function contains(text) return T.lines(output):find(text, 1, true) end
local function wilderness()
  T.emit("Room.Info", {num=0, name="Stone Highway", area="Surface", exits={e=true}})
end

local function terrain(label)
  feedTriggers(" \n           ..^..\n           ++#++\n           ..M..\n"..label.."\n")
end

local function checkPending(label)
  terrain(label)
  T.check(not contains(label) and T.lines("main"):find(label,1,true),label.." is pending only in GAME OUTPUT")
end

-- Observe the console *after* the package's router on each main-window line.
-- Checking only the settled scrollback misses the visible multi-frame jump.
local function walk(game, width, stride, prompt)
  local start, startMain, probe, changes, prompts, partial, echoHeight
  local function queueMoves()
    ArjUI:mirrorMain()
    startMain=getLastLineNumber("main")-1
    start, changes, prompts, partial = height(), {}, {}, {}
    probe=tempRegexTrigger("^.*$", function()
      if isPrompt() then
        prompts[#prompts+1]=line
        changes[#changes+1]=height()-start
      elseif height()~=start+(changes[#changes] or 0) then
        partial[#partial+1]=line
      end
    end)
    T.originalSend("e")
    T.originalSend("east")
    T.originalSend("SW")
    echoHeight=height()-start
  end
  return {name=game.."-walk", wait=1, run=function()
    ArjUI:gameCommand(game)
    ArjUI.initialDataRequested=true
    -- Send on the real GA prompt before the controller can type its next command.
    tempRegexTrigger("^Starting position> $",function() tempTimer(0,queueMoves) end,1)
    T.originalSend("surface-"..game,false)
  end, verify=function()
    T.check(probe and ArjUI.state.roomNum==0,"wilderness and initial prompt ready")
    killTrigger(probe)
    T.check(echoHeight==0,"queued walking directions do not scroll GAME OUTPUT before the reply")
    T.check(#partial==0,"only the prompt releases a move, first premature line: "..tostring(partial[1]))
    T.check(#prompts==3 and #changes==3,"three distinct GA prompts")
    local centers, names = {}, {}
    for i,text in ipairs(rows(start)) do
      if text:find("@",1,true) then
        centers[#centers+1]=i
        T.check(#text==11+width and text:find("@",1,true)==12+math.floor(width/2),
          "map margins, player column and width preserved")
      end
      if text:match("^Stone Highway %d$") then names[#names+1]=text end
    end
    T.check(#centers==3 and table.concat(names,",")=="Stone Highway 1,Stone Highway 2,Stone Highway 3",
      "one complete room for each actual move, in order")
    for i=1,3 do
      T.check(prompts[i]==prompt and changes[i]==stride*i,
        "fixed number of rows at prompt "..i.." ("..tostring(changes[i])..")")
      T.check(changes[i]-centers[i]==stride-centers[1],"player settles on the same screen row")
    end
    T.check(height()==start+3*stride,"no extra echoes after the idle mirror timer")
    local main=table.concat(getLines("main",startMain,getLastLineNumber("main")),"\n")
    T.check(main:find("Starting position> e\neast\nSW\n",1,true),
      "native prompt echo and queued commands stay in the main window")
    moveCursor(output,0,start+centers[3]-1)
    selectSection(output,11+math.floor(width/2),1)
    local r,g,b=getFgColor(output)
    deselect(output); moveCursorEnd(output)
    T.check(r==255 and g==255 and b==255,"ANSI player color survives the copy")
    if game=="newduris" then
      moveCursor(output,0,start+centers[3])
      selectSection(output,22,1)
      local red,green,blue=getBgColor(output)
      deselect(output); moveCursorEnd(output)
      T.check(blue>red and blue>green,"a colored space on the water tile retains its background")
    end
  end}
end

T.steps({
  {name="connect",wait=.6,run=function()
    setConfig("showSentText",true)
    connectToServer("127.0.0.1",T.config.gmcp_port)
  end,
   verify=function() T.check(select(3,getConnectionInfo()),"connected to loopback") end},
  walk("sbs",13,12,"Custom prompt> "),
  walk("newduris",15,16,"<> "),
  {name="narrow-scope",run=function()
    ArjUI:mirrorMain()
    local first=height()
    T.emit("Room.Map",{map="...+...\n..@+...\n...+..."})
    feedTriggers("Ordinary output after a GMCP-only update\n")
    T.check(height()==first+1 and contains("Ordinary output"),"no synthetic text map or delay after Room.Map")
    feedTriggers(" \nNot an indented map\n")
    T.check(contains("Not an indented map"),"a rejected separator releases immediately")
    ArjMapper.state.enabled=false
    first=height()
    feedTriggers("e\n")
    echo("north\n")
    T.originalSend("NORTH")
    T.originalSend("north gate")
    T.originalSend("look east")
    setConfig("showSentText",false)
    echo("south\n")
    T.originalSend("south")
    setConfig("showSentText",true)
    T.check(table.concat(rows(first),"|")=="e|north|north gate|look east|south",
      "server and script directions, arguments and silent sends survive independently of mapper pause")
    -- The loot shortcut sends west without an echo, even with profile echo enabled.
    first=height()
    local savedSend=send
    send=T.originalSend
    echo("west\n")
    expandAlias("wlc",false)
    send=savedSend
    T.check(table.concat(rows(first),"|")=="west","silent movement preserves an identical script row")
    ArjMapper.state.enabled=true
    T.emit("Room.Info",{num=4101,name="Gate",exits={e=4102}})
    first=height()
    T.originalSend("north")
    terrain("Ordinary zone text")
    T.check(rows(first)[1]=="north" and contains("Ordinary zone text"),"zone commands and output remain immediate")
  end},
  {name="missing-prompt",wait=.45,run=function()
    wilderness()
    ArjUI:mirrorMain()
    T.first=height()
    ArjUI.settings.chatGag=true
    checkPending("UPPER-MARGIN")
    echo("MID-SCRIPT\n")
    T.originalSend("south")
    ArjUI:note("<cyan>MID-NOTE")
    echo("BEFORE-MAPPER\n")
    ArjMapper:out("<yellow>MID-MAPPER<reset>\n")
    T.originalSend("look gate")
    feedTriggers("Companion tells your racewar: 'TEXT-FIRST'\n")
    T.emit("Comm.Channel",{channel="nchat",sender="Companion",text="TEXT-FIRST"})
    T.emit("Comm.Channel",{channel="nchat",sender="Companion",text="GMCP-FIRST"})
    feedTriggers("Companion tells your racewar: 'GMCP-FIRST'\n")
    feedTriggers("LOWER-MARGIN\n")
    T.check(height()==T.first,"custom glyphs, scripts, chat and interleaved input stay together")
  end,verify=function()
    ArjUI.settings.chatGag=false
    local text=table.concat(rows(T.first),"|")
    T.check(text==" |           ..^..|           ++#++|           ..M..|UPPER-MARGIN|MID-SCRIPT|MID-NOTE|BEFORE-MAPPER|MID-MAPPER|look gate|LOWER-MARGIN",
      "missing prompt releases ordered output once, honoring both chat gag orders: "..text)
    T.check(T.lines("main"):find("TEXT-FIRST",1,true) and T.lines("main"):find("GMCP-FIRST",1,true),
      "the main window retains gagged chat")
    T.check(not ArjUI.surfaceBatch,"fallback retired")
  end},
  {name="wrap-and-link",wait=.4,run=function()
    ArjUI:mirrorMain()
    scrollTo(output)
    checkPending("LONG-ROOM")
    feedTriggers("BANNER-"..string.rep("z",360).."-END\n")
    echoLink("main","SURFACE-LINK",[[DurisTest.linkClicked=true]],"Check link",true)
    echo("main","\n")
    ArjUI:mirrorMain()
    T.check(not contains("SURFACE-LINK"),"rich text waits for the same flush")
  end,verify=function()
    local text=T.lines(output):gsub("\n","")
    T.check(text:find("BANNER-"..string.rep("z",360).."-ENDSURFACE-LINK",1,true),
      "long server row and clickable text survive panel wrapping")
  end,actions=function()
    local c=ArjUI.console
    local cw,fh=calcFontSize(output)
    local bottom=c:get_y()+math.floor(c:get_height()/fh)*fh
    -- The open row can be on-screen or below the last completed line.
    return {{type="click",x=c:get_x()+4*cw,y=bottom-.5*fh},
            {type="click",x=c:get_x()+4*cw,y=bottom-1.5*fh}}
  end},
  {name="bounded",run=function()
    T.check(T.linkClicked,"staged link remains clickable")
    checkPending("FIRST-LOOK")
    checkPending("SECOND-LOOK")
    T.check(contains("FIRST-LOOK"),"another map releases the previous incomplete move")
    feedTriggers(string.rep("SUSTAINED-OUTPUT\n",130))
    T.check(contains("SECOND-LOOK") and not ArjUI.surfaceBatch,"a long burst bounds the pending window")
    local first=height()
    checkPending("BEFORE-LEGEND")
    expandAlias("mapper legend")
    T.check(height()==first,"legend stays with the pending map")
    feedTriggers("END-LEGEND\n")
    ArjUI:flushSurfaceOutput()
    T.check(table.concat(rows(first),"|"):find("BEFORE-LEGEND|mapper legend||== Wilderness map legend",1,true),
      "mapper alias precedes its legend")
    for _,writer in ipairs({"note","mapper"}) do
      first=height()
      checkPending("CAP-"..writer)
      feedTriggers(string.rep("FILL\n",122))
      T.check(height()==first,"127 rows still wait for the prompt")
      if writer=="note" then ArjUI:note("ROW-128") else ArjMapper:out("ROW-128\n") end
      T.check(height()==first+128 and rows(first)[128]=="ROW-128",writer.." releases the batch at 128 rows")
    end
    checkPending("SEARCH-DURING-LOOK")
    ArjUI:searchOutput("older","SEARCH-DURING-LOOK")
    T.check(ArjUI.outputSearch.mark,"search sees the pending room")
    ArjUI:clearSearchHighlight()
    scrollTo(output)
  end},
  {name="hide-and-zone",wait=.4,run=function()
    checkPending("BEFORE-HIDE")
    ArjUI:setVisible(false)
    feedTriggers("HIDDEN-SERVER-TEXT\n")
    ArjUI:setVisible(true)
    T.check(contains("BEFORE-HIDE") and not contains("HIDDEN-SERVER-TEXT"),"hide preserves pending history only")
    checkPending("BEFORE-ZONE")
    T.emit("Room.Info",{num=4101,name="Gate",exits={}})
    T.check(contains("BEFORE-ZONE") and not ArjUI.surfaceBatch,"entering a zone retires the pending map")
    T.settled=height()
  end,verify=function()
    T.check(height()==T.settled,"canceled timeouts cannot replay old rooms")
  end},
  {name="protocol-reset",run=function()
    wilderness()
    checkPending("BEFORE-GMCP-OFF")
    raiseEvent("sysProtocolDisabled","GMCP")
    T.check(contains("BEFORE-GMCP-OFF") and not ArjUI.surfaceBatch,"GMCP off releases current lines")
    local first=height()
    T.originalSend("west")
    T.check(rows(first)[1]=="west","stale wilderness state cannot suppress later commands")
  end},
  {name="disconnect",wait=.4,run=function()
    wilderness()
    checkPending("BEFORE-DISCONNECT")
    disconnect()
  end,verify=function()
    T.check(not select(3,getConnectionInfo()),"disconnected")
    T.check(contains("BEFORE-DISCONNECT") and not ArjUI.surfaceBatch and not ArjUI.state.roomNum,
      "disconnect drains pending text without retaining wilderness state")
  end},
})

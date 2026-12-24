local T=DurisTest
ArjUI.initialDataRequested=true
local output="ArjUI_Console"
local path=getMudletHomeDir().."/arjui_settings.json"
local function saved()
 local f=io.open(path); local text=f and f:read("*a") or ""; if f then f:close() end
 local ok,data=pcall(yajl.to_value,text)
 return ok and type(data)=="table" and data.outputFontSize or nil
end
local function size() return ArjUI.outputFontSize end
local columns={}
local long=string.rep("FONT-WRAP-PROBE ",40)
-- Compare fresh routed text with Mudlet's column count. The final-column
-- marker in each screenshot also checks the actual right edge beside the scrollbar.
local function probeOutput(stamped)
  expandAlias("ui set timestamps "..(stamped and "on" or "off"))
  expandAlias("ui font 16")
  local wrap=T.wrapWidth(output)
  clearWindow(output)
  local words=string.rep("Across the courtyard a row of torches burns beside the gate. ",5).."END OF DESCRIPTION."
  feedTriggers(words.."\n")
  local rows=getLines(output,0,getLastLineNumber(output)+1)
  local longest=0
  for _,row in ipairs(rows) do longest=math.max(longest,#row) end
  -- Put a bright marker in the last configured column of the next row.
  cecho(output,string.rep("=",wrap-1).."<yellow>|<reset>\n")

  T.check(table.concat(rows," "):gsub("%s+"," "):find(words,1,true),"all words of the fresh room description reach GAME OUTPUT")
  T.check(wrap>0 and longest<=wrap,"routed prose fits the measured wrap width")
end
local function clickEntry(text)
  local menu=assert(ArjUI.currentMenu,"menu open")
  local entries=menu.windowList[menu.name.."_entries"]
  for _,item in pairs(entries.windowList) do
    if item.message==text then
      return {{type="click",x=menu:get_x()+2+item:get_x()+20,y=menu:get_y()+22+item:get_y()+10}}
    end
  end
  error("missing menu entry "..text)
end
T.steps({
 {name="default-controls",run=function()
  local f=ArjUI.OUTPUT_FONT
  T.check(size()==f.default and getFontSize(output)==10,"GAME OUTPUT starts at size 10")
  local reset,smaller,larger=ArjUI.resetLayoutButton,ArjUI.fontSmallerButton,ArjUI.fontLargerButton
  T.check(smaller.hidden~=true and larger.hidden~=true,"both text-size buttons are shown")
  T.check(smaller:get_y()==reset:get_y() and larger:get_y()==reset:get_y(),"they sit level with Reset layout")
  T.check(smaller:get_x()==reset:get_x()+reset:get_width()+4 and larger:get_x()==smaller:get_x()+smaller:get_width()+4,
   "smaller then larger follow Reset layout, 4px apart")
  T.check(larger:get_x()+larger:get_width()-ArjUI.panelsButton:get_x()==ArjUI.HEADER_CONTROLS,"HEADER_CONTROLS is the strip's real width")
  T.check(ArjUI.musicFits and ArjUI.musicPrev:get_x()>=larger:get_x()+larger:get_width()+12,"the music strip stays clear of them")
  columns[10]=T.wrapWidth(output)
  feedTriggers(long.."\n")
 end,actions=function() return {T.click(ArjUI.fontLargerButton)} end},
 {name="larger-click",run=function()
  T.check(size()==11 and getFontSize(output)==11,"a real click on A▲ enlarges GAME OUTPUT text by one")
  T.check(saved()==11,"the new size is saved")
  columns[11]=T.wrapWidth(output)
  T.check(columns[11]<columns[10],"a long line wraps into shorter rows at the larger size ("..columns[11].." < "..columns[10]..")")
  T.check(getFontSize("ArjUI_ChatBox")==9,"the chat console keeps its own size")
 end,actions=function() return {T.click(ArjUI.fontSmallerButton),T.click(ArjUI.fontSmallerButton)} end},
 {name="smaller-clicks",run=function()
  T.check(size()==9 and getFontSize(output)==9 and saved()==9,"two real clicks on A▼ reduce it by two and save")
  T.check(T.wrapWidth(output)>columns[10],"a long line wraps into longer rows at the smaller size")
  local f=ArjUI.OUTPUT_FONT
  expandAlias("ui font 99")
  T.check(size()==f.max and getFontSize(output)==f.max,"ui font clamps to the largest size")
  T.check(ArjUI:stepOutputFont(1) and size()==f.max,"A▲ at the largest size changes nothing")
  expandAlias("ui font 1")
  T.check(size()==f.min and getFontSize(output)==f.min,"ui font clamps to the smallest size")
  T.check(ArjUI:stepOutputFont(-1) and size()==f.min,"A▼ at the smallest size changes nothing")
  expandAlias("ui font +"); expandAlias("ui font +"); expandAlias("ui font -")
  T.check(size()==f.min+1,"ui font + and - step by one")
  expandAlias("ui font 14")
  T.check(size()==14 and getFontSize(output)==14 and saved()==14,"ui font <size> sets and saves the size")
  expandAlias("ui font bogus")
  T.check(size()==14 and T.lines(output):find("ui font <7-24> | + | - | reset",1,true),"an unknown argument prints usage and changes nothing")
  expandAlias("ui font")
  T.check(T.lines(output):find("GAME OUTPUT text size: 14",1,true),"ui font alone reports the size")
  local plain=T.wrapWidth(output)
  expandAlias("ui set timestamps on"); expandAlias("ui font 15")
  local stamped=T.wrapWidth(output)
  expandAlias("ui set timestamps off")
  T.check(stamped==T.wrapWidth(output)-13 and stamped<plain-13,"a size change with timestamps shown still leaves room for the time column")
  expandAlias("ui font 14")
  local save=ArjUI.saveSettings
  ArjUI.saveSettings=function() return false end
  T.check(ArjUI:setOutputFontSize(12)==false and size()==14 and getFontSize(output)==14,"a failed save leaves the size as it was")
  ArjUI.saveSettings=save
 end},
 {name="size-16-plain",run=function() probeOutput(false) end},
 {name="size-16-stamped",run=function() probeOutput(true) end},
 {name="large-text",run=function()
  expandAlias("ui set timestamps off"); expandAlias("ui font 14")
  feedTriggers(long.."\n")
 end,actions=function() return {T.click(ArjUI.panelsButton)} end},
 {name="panels-menu",run=function() end,actions=function() return clickEntry("Text size…") end},
 {name="panel-sizes",run=function() end,actions=function() return clickEntry("CHAT · 9") end},
 {name="chat-size-picker",run=function() end,actions=function() return clickEntry("16") end},
 {name="panel-sizes-applied",run=function()
  for _,box in pairs(ArjUI.chatPanels) do T.check(getFontSize(box.name)==16,"CHAT menu sets "..box.name) end
  T.check(getFontSize(output)==14,"changing CHAT preserves GAME OUTPUT")
  ArjUI.console:setFontSize(21)
  expandAlias("ui font 14")
  T.check(getFontSize(output)==14,"a saved size can be reapplied after the raw Lua workaround")
  expandAlias("ui font character 13")
  T.check(getFontSize(ArjUI.statsBox.name)==13 and ArjUI:panelFont("GROUP")==13,"CHARACTER sizes all its tabs")
  expandAlias("ui font stats 9"); expandAlias("ui font character 17")
  T.check(getFontSize(ArjUI.statsBox.name)==9 and getFontSize(ArjUI.invBox.name)==17,"an explicit tab override survives a change to CHARACTER")
  expandAlias("ui font stats reset")
  T.check(getFontSize(ArjUI.statsBox.name)==17,"resetting a tab restores inheritance")
  expandAlias("ui font character reset")
  T.check(getFontSize(ArjUI.statsBox.name)==9 and ArjUI:panelFont("GROUP")==8,"resetting CHARACTER restores individual factory defaults")
  expandAlias("ui font list")
  T.check(T.lines(output):find("TANK / BUFFS",1,true),"ui font list prints player-facing names")
  for _,panel in ipairs({"room","players","group","stats","gear","spells","who","ship","map","wilderness","vitals","tank / buffs","target / debuffs","private tells"}) do
    expandAlias("ui font "..panel.." 16")
  end
  for _,box in ipairs({ArjUI.mobsBox,ArjUI.objsBox,ArjUI.enemyBox,ArjUI.statsBox,ArjUI.invBox,ArjUI.eqBox,
      ArjUI.spellsBox,ArjUI.whoBox,ArjUI.shipBox,ArjUI.buffsBox,ArjUI.debuffsBox,ArjMapper.ui.wildConsole}) do
    T.check(getFontSize(box.name)==16,box.name.." takes its named setting")
  end
  T.check(tonumber(ArjUI.hpGauge.text.fontSize)==16 and tonumber(ArjUI.timeLabel.fontSize)==16,"MAP and VITALS readouts scale")
  ArjUI:openPrivateChat("Fontprobe")
  T.check(getFontSize(ArjUI.privateChats.fontprobe.historyBox.name)==16,"new private conversation takes the saved size")
  expandAlias("ui font private tells -")
  T.check(getFontSize(ArjUI.privateChats.fontprobe.historyBox.name)==15,"an existing conversation resizes")
  ArjUI:panelAction("tell:fontprobe","hide")
  local save=ArjUI.saveSettings; ArjUI.saveSettings=function() return false end
  expandAlias("ui font chat 20")
  ArjUI.saveSettings=save
  T.check(ArjUI:panelFont("CHAT")==16 and getFontSize(ArjUI.chatBox.name)==16,"a failed panel save leaves preferences and widgets intact")
  T.emit("Group.Status",{size=2,members={{name="First",hp=200,maxHp=500},{name="Second",hp=350,maxHp=500}}})
 end,verify=function()
  local row=ArjUI.groupWidgets[1]
  T.check(tonumber(row.nameLabel.fontSize)==16 and tonumber(row.hpGauge.text.fontSize)==16 and row.container:get_height()>38,
    "GROUP names and HP gauges use the larger rows")
  T.check(ArjUI.groupWidgets[2].container:get_y()>=row.container:get_y()+row.container:get_height(),"roster rows do not overlap")
 end},
 {name="ship-text",run=function()
  ArjUI:switchTab("ship")
  T.check(tonumber(ArjUI.shipWidgets.identity.fontSize)==16,"SHIP bridge text follows its details console size")
 end},
 {name="reload",run=function()
  ArjUI:kill()
  ArjUI:init(); ArjUI:setupAliases()
  T.check(size()==14 and getFontSize(output)==14,"after a reload GAME OUTPUT is rebuilt at the saved size")
  expandAlias("ui layout reset")
  T.check(size()==14,"Reset layout leaves the text size alone")
  T.check(getFontSize(ArjUI.chatBox.name)==16 and getFontSize(ArjUI.spellsBox.name)==16 and tonumber(ArjUI.hpGauge.text.fontSize)==16,
    "panel fonts survive reconstruction and layout reset")
  expandAlias("ui font chat reset")
  T.check(getFontSize(ArjUI.chatBox.name)==9 and getFontSize(ArjUI.statsBox.name)==16,"reset restores only the named panel")
  local file=assert(io.open(path,"w"))
  file:write('{"outputFontSize":12,"panelFontSizes":{"CHAT":{},"GEAR":18,"UNKNOWN":20}}'); file:close()
  ArjUI:loadSettings()
  T.check(size()==12 and ArjUI:panelFont("CHAT")==9 and ArjUI:panelFont("GEAR")==18 and not ArjUI.panelFontSizes.UNKNOWN,
    "a bad panel setting cannot erase valid sizes or import unknown panels")
  expandAlias("ui font reset")
  T.check(size()==10 and getFontSize(output)==10 and saved()==10,"ui font reset restores size 10")
  for _,bad in ipairs({'"huge"','-3','null','{}'}) do
   local f=assert(io.open(path,"w")); f:write('{"outputFontSize":'..bad..'}'); f:close()
   ArjUI:loadSettings()
   local want=bad=="-3" and ArjUI.OUTPUT_FONT.min or 10
   T.check(size()==want,"a saved size of "..bad.." loads as "..want)
  end
  ArjUI.outputFontSize=10; ArjUI:saveSettings()
 end},
})

local T=DurisTest
local c=ArjUI.console
ArjUI.initialDataRequested=true
local steps={}
local records={}
local mode=os.getenv("DURIS_WRAP_LAYOUT") or "maximized"
assert(mode=="docked" or mode=="minimum" or mode=="maximized","invalid DURIS_WRAP_LAYOUT")
local function clocks(on)
  ArjUI.settings.timestamps=on
  ArjUI:applyTimestamps()
end
local function marker(rgb)
  return "<255,255,255:"..rgb.."> <r>"
end
local function strip(s) return (s:gsub("%s","")) end
for _,stamped in ipairs({false,true}) do
 for size=7,24 do
  steps[#steps+1]={name=string.format("size-%02d-%s",size,stamped and "on" or "off"),run=function()
    if ArjUI.maximizedPanel then ArjUI:panelAction("output","restore") end
    ArjUI:panelAction("output","dock")
    clocks(false)
    ArjUI:setOutputFontSize(7)
    local oldWidth=T.wrapWidth(c.name)
    clearWindow(c.name)
    c:decho(marker("25,175,75")..string.rep("H",oldWidth-2)..marker("225,65,95").."\n")
    local oldRow=getLines(c.name,0,getLastLineNumber(c.name)+1)[1]
    if mode=="minimum" then
      local panel=ArjUI.panels.output
      panel.state.rect={.2,.03,.01,.70}
      ArjUI:panelAction("output","float")
    elseif mode=="maximized" then ArjUI:panelAction("output","maximize") end
    ArjUI:setOutputFontSize(size)
    clocks(stamped)
    local kept=getLines(c.name,0,getLastLineNumber(c.name)+1)
    T.check(oldRow and oldRow:find("H",1,true) and kept[1]==oldRow,"retained scrollback keeps its physical row")
    local oldLongest=0
    for _,row in ipairs(kept) do oldLongest=math.max(oldLongest,#row) end
    local wrap=getWindowWrap(c.name)
    local words="A copper bell swings over the quay. Its last note fades."
    feedTriggers(words.."\n")
    local token="quay-"..string.rep("1234567890",12).."-end"
    c:echoLink(token,function() T.wrapLinkClicked=true end,"Read the quay marker",true)
    c:echo("\n")
    local colored="東門 café — lanterns"
    feedTriggers("\27[31m"..colored.."\27[0m\n",true)
    local rows=getLines(c.name,0,getLastLineNumber(c.name)+1)
    local joined=strip(table.concat(rows))
    T.check(joined:find(strip(words),1,true) and joined:find(token,1,true) and joined:find(strip(colored),1,true),
      "room prose, long link and colored Unicode survive size "..size..", timestamps "..tostring(stamped))
    c:decho(marker("23,145,201")..string.rep("=",math.max(0,wrap-2))..marker("211,83,197").."\n")
    records[#records+1]={size=size,stamped=stamped,wrap=wrap,layout=mode,oldWidth=oldWidth,oldLongest=oldLongest,width=c:get_width()}

  end}
 end
end
steps[#steps+1]={name="survey-complete",run=function()
  T.write("wrap-metrics",{cases=records})
end}
T.steps(steps)

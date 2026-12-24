-- ArjUI Core v1.2 (Mudlet 4.19.1)
-- GMCP-based UI for Duris MUD
-- Dark Fantasy Aesthetic

ArjUI = ArjUI or {}
ArjUI.VERSION = "1.3.0"
ArjUI.eventHandlers = ArjUI.eventHandlers or {}
ArjUI.playerName = ArjUI.playerName or nil
ArjUI.captureTriggers = ArjUI.captureTriggers or {}
ArjUI.capturing = nil
ArjUI.captureBuffer = {}
ArjUI.customCommands = ArjUI.customCommands or {
  players = {},    -- { {text="Label", cmd="command"}, ... } - target auto-appended
  mobs = {},
  objects = {},
  inventory = {},
  equipment = {}
}
-- Private messaging system (session-only, not persisted)
ArjUI.privateChats = {}  -- { [playerName] = { window, history, unread } }
ArjUI.tellContacts = {}  -- List of players we've had tells with

-- ============================================================
-- CLEANUP
-- ============================================================

function ArjUI:kill()
  self:flushSurfaceOutput()
  self:stopSounds()
  self:musicStop()
  if self.panelGesture then self:finishPanelGesture(self.panelGesture) end
  if self.panels then self:saveLayout() end
  for _,panel in pairs(self.panels or {}) do self:disposeWidget(panel.frame) end
  self.panels=nil; self.maximizedPanel=nil
  self:clearGMCPNegotiation()
  for id in pairs(self.timers or {}) do killTimer(id) end
  self.timers = {}
  for _, id in ipairs(self.runtimeTriggers or {}) do killTrigger(id) end
  self.runtimeTriggers = {}
  for _, id in ipairs(self.captureTriggerIds or {}) do killTrigger(id) end
  self.captureTriggerIds = {}
  for _, key in ipairs({"uiOnAlias", "uiOffAlias", "debugAlias"}) do
    if self[key] then killAlias(self[key]); self[key] = nil end
  end
  for _, id in ipairs(self.portAliases or {}) do killAlias(id) end
  self.portAliases = {}
  self:bindOutputKeys(false)
  for _, handler in ipairs(self.eventHandlers) do
    killAnonymousEventHandler(handler)
  end
  self.eventHandlers = {}
  -- Kill capture triggers
  for _, tid in pairs(self.captureTriggers or {}) do
    pcall(function() killTrigger(tid) end)
  end
  self.captureTriggers = {}
  self.capturing = nil
  self.captureBuffer = {}
  if self.teardownPorted then self:teardownPorted() end
  if self.mirrorTimer then killTimer(self.mirrorTimer); self.mirrorTimer = nil end
  -- Kill routeall trigger
  if self.routeAllTriggerId then
    pcall(function() killTrigger(self.routeAllTriggerId) end)
    self.routeAllTriggerId = nil
  end
  -- Also kill by name in case it's a permanent trigger
  if exists("ArjUI_RouteAll", "trigger") > 0 then
    pcall(function() killTrigger("ArjUI_RouteAll") end)
  end
  -- Clean up popup if open
  if self.addCmdPopup then self:disposeWidget(self.addCmdPopup); self.addCmdPopup = nil end
  if self.currentMenu then self:disposeWidget(self.currentMenu); self.currentMenu = nil end
  if self.bg then
    self:disposeWidget(self.bg)
    self.bg = nil
  end
  self.backdrop, self.frameArt, self.artwork = nil, nil, nil
  if self.main then
    self:disposeWidget(self.main)
    self.main = nil
  end
  self.uiRoot, self.console = nil, nil
  -- Old Geyser retains hidden primitives. Release Lua references as well as
  -- callback/registry ownership so a removed frame cannot remain active.
  for key,value in pairs(self) do
    if type(value)=="table" and type(value.name)=="string" and value.name:match("^ArjUI_") then self[key]=nil end
  end
  self.tabPanels,self.tabButtons,self.chatPanels,self.chatTabs=nil,nil,nil,nil
  self.roomViews,self.roomTabs,self.gearViews,self.gearTabs,self.spellTabs=nil,nil,nil,nil,nil
  self.shipWidgets,self.shipControls,self.shipPaintTimer=nil,nil,nil
  self.shipActionHeight,self.shipPlotOpen=nil,nil
  self.privateChats, self.tellContacts = {}, {}
  self.exitButtonsStatic, self.groupWidgets, self.groupPaintTimer = nil, {}, nil
  self.playerName, self.damage = nil, nil
  -- Restore default borders so main console is visible again
  setBorderTop(0)
  setBorderBottom(0)
  setBorderLeft(0)
  setBorderRight(0)
  -- Mudlet's main command line remains available while the UI is hidden.
end

function ArjUI:disposeWidget(widget)
  -- Adjustable menus live outside the frame's child tree in older Mudlet.
  -- Remove only this instance's menu labels and registry entries.
  if widget.expiryTimer then killTimer(widget.expiryTimer); self.timers[widget.expiryTimer]=nil; widget.expiryTimer=nil end
  if widget.adjLabel then
    local function disposeMenu(menu)
      if not menu then return end
      for _,label in pairs(menu.MenuLabels or {}) do
        disposeMenu(label)
        self:disposeWidget(label)
      end
      menu.MenuLabels={}
    end
    disposeMenu(widget.rCLabel)
    if Adjustable.Container.all[widget.name]==widget then
      Adjustable.Container.all[widget.name]=nil
      for i=#Adjustable.Container.all_windows,1,-1 do
        if Adjustable.Container.all_windows[i]==widget.name then table.remove(Adjustable.Container.all_windows,i) end
      end
    end
  end
  -- Geyser delete() is available on newer Mudlet releases. Older releases
  -- retain hidden primitives; stable names allow them to be reused on import.
  if widget.delete then widget:delete()
  else
    widget:hide()
    for _,child in pairs(widget.windowList or {}) do self:disposeWidget(child) end
    for _,method in ipairs({"setClickCallback","setReleaseCallback","setMoveCallback","setOnEnter","setOnLeave"}) do
      if widget[method] then widget[method](widget,function() end) end
    end
    if widget.setAction then widget:setAction(function() end) end
    if widget.container then widget.container:remove(widget) end
  end
end

function ArjUI:after(delay, callback)
  self.timers = self.timers or {}
  local id
  id = tempTimer(delay, function()
    self.timers[id] = nil
    callback()
  end)
  self.timers[id] = true
  return id
end

function ArjUI:addRuntimeTrigger(pattern, callback)
  local id = tempRegexTrigger(pattern, callback)
  self.runtimeTriggers = self.runtimeTriggers or {}
  table.insert(self.runtimeTriggers, id)
  return id
end

function ArjUI:setVisible(visible)
  if not self.main then return end
  self:flushSurfaceOutput()
  self.hidden = not visible
  if visible then
    -- Text read in the main window while the UI was hidden stays there.
    self:resetMainMirror()
    self:bindOutputKeys(true)
    self.bg:show()
    self.main:show()
    self:layout()
    self:applyPanelLayout()
  else
    self.main:hide()
    self.bg:hide()
    -- The main window is readable again, so Mudlet's own F3 search returns.
    self:bindOutputKeys(false)
    if self.currentMenu then self.currentMenu:hide() end
    for _, chat in pairs(self.privateChats) do
      if chat.window then chat.window:hide() end
      chat.visible = false
    end
    if self.panelGesture then self:finishPanelGesture(self.panelGesture) end
    setBorderTop(0)
    setBorderBottom(0)
    setBorderLeft(0)
    setBorderRight(0)
  end
end

function ArjUI:findArtwork(name)
  local home=getMudletHomeDir()
  local roots={home,home.."/profiles/"..getProfileName()}
  for _,root in ipairs(roots) do
    for _,package in ipairs({"Arjinius Client","Arjinius Client V1.0"}) do
      local path=(root.."/"..package.."/"..name):gsub("\\","/")
      -- Decode with Mudlet, so a corrupt file takes the same fallback as a missing one.
      local w,h=getImageSize(path)
      if w and h and w>0 and h>0 then return {path=path,width=w,height=h} end
    end
  end
end

function ArjUI:applyBackground()
  if not self.bg then return end
  self.artwork={frame=self:findArtwork("duris-frame-slim.png"),
    scene=self:findArtwork("duris-backdrop-stormwatch.png")}
  self:layoutBackground(getMainWindowSize())
end

-- The decorated frame's rail is square at every corner, so it is as thick on
-- the sides as at the top and bottom. Inset the panels by that same rail on
-- all edges, otherwise wide windows leave a strip of backdrop at each side.
local function frameRail(w,h)
  return math.max(1,math.floor(math.min(w*.025,h*.028)))
end

function ArjUI:layoutBackground(w,h)
  if not self.bg then return end
  self.bg:move(0,0); self.bg:resize(w,h)
  -- Equal logical corner dimensions avoid stretching the decorated rectangle.
  local rail=frameRail(w,h)
  self.frameArt:resize(w,h)
  local frame=self.artwork and self.artwork.frame
  if frame then
    self.frameArt:setStyleSheet(string.format('background-color: transparent; border: %dpx solid transparent; border-image: url("%s") 96 96 96 96 stretch stretch;',rail,frame.path))
  else
    self.frameArt:setStyleSheet("background-color: transparent; border: 2px solid #8c6e46;")
  end
  local scene=self.artwork and self.artwork.scene
  local vw,vh=math.max(1,w-2*rail),math.max(1,h-2*rail)
  self.backdrop:move(rail,rail); self.backdrop:resize(vw,vh)
  if scene and not self.settings.compactHeader then
    -- A zero-width Qt border paints only the center slice: centered cover crop,
    -- not browser background-size or a stretched panorama. Round source pixels.
    local scale=math.max(vw/scene.width,vh/scene.height)
    local cx=math.max(0,math.floor((scene.width-vw/scale)/2+.5))
    local cy=math.max(0,math.floor((scene.height-vh/scale)/2+.5))
    self.backdrop:setStyleSheet(string.format('background-color: transparent; border: 0px; border-image: url("%s") %d %d %d %d stretch stretch;',scene.path,cy,cx,cy,cx))
    if not self.hidden then self.backdrop:show() end
  else self.backdrop:hide() end
end

-- ============================================================
-- UTILITIES
-- ============================================================

local function styleSafe(widget, css)
  if widget and widget.setStyleSheet then
    widget:setStyleSheet(css)
  end
end

local function labelSet(labelObj, text)
  if not labelObj then return end
  if labelObj.clear then labelObj:clear() end
  if labelObj.echo then labelObj:echo(text or "") end
end

local function makePanel(parent, name, x, y, w, h, css)
  local panel = Geyser.Label:new({
    name = name, x = x, y = y, width = w, height = h,
  }, parent)
  styleSafe(panel, css)
  labelSet(panel, "")
  return panel
end

local function makeConsole(parent, name, x, y, w, h, fontSize, bgColor)
  local console = Geyser.MiniConsole:new({
    name = name, x = x, y = y, width = w, height = h, fontSize = fontSize or 10, autoWrap = true
  }, parent)
  -- Default to the warm panel color; the main MUD feed supplies black.
  bgColor = bgColor or {12, 11, 9}
  console:setBgColor(unpack(bgColor))
  console:setFgColor(200, 200, 200)
  setBackgroundColor(console.name, bgColor[1], bgColor[2], bgColor[3], 255)
  return console
end

-- Mudlet cannot style a ScrollBox, so its viewport shows the desktop palette
-- (light grey on some systems). A colored label under the content hides it.
local function makeScrollFill(box, color)
  local fill = Geyser.Label:new({name=box.name.."_Fill", x=0, y=0, width="100%-4px", height="100%-4px"}, box)
  fill:setStyleSheet("background-color: "..(color or "#0c0b09").."; border: none;")
  return fill
end

-- Cover content down to `bottom`. Stay inside the frame, and while content
-- scrolls leave the gutter it reserves for the scrollbar, so the fill never
-- adds a scrollbar of its own.
local function fitScrollFill(fill, box, bottom, gutter)
  local overflow = bottom > box:get_height()-4
  local w, h = overflow and "100%-"..gutter.."px" or "100%-4px", overflow and bottom or "100%-4px"
  if fill.fitW ~= w or fill.fitH ~= h then fill.fitW, fill.fitH = w, h; fill:resize(w, h) end
end

-- ============================================================
-- PLAYER LAYOUT (normal rectangles are fractions of uiRoot)
-- ============================================================

local function makeTabs(parent, prefix, names, selectTab)
  local buttons = {}
  local width = 96 / #names
  for i, name in ipairs(names) do
    local button = Geyser.Label:new({name=prefix..name, x=(2+(i-1)*width).."%", y=1,
      width=(width-1).."%", height=18}, parent)
    button:echo("<center>"..name:upper().."</center>")
    button:setClickCallback(function(event)
      if event.button=="LeftButton" then selectTab(name) end
    end)
    button:setOnEnter(function() button:setCursor("PointingHand") end)
    button:setOnLeave(function() button:setCursor("Arrow") end)
    buttons[name] = button
  end
  return buttons
end

local function showTab(views, active)
  for name, view in pairs(views) do
    if name == active then view:show() else view:hide() end
  end
end

ArjUI.panelDefinitions = {
  {id="map", title="MAP", home={0,0,.165,.45}, minimum={190,170}},
  {id="room", title="ROOM", home={0,.46,.165,.33}, minimum={150,95}},
  {id="output", title="GAME OUTPUT", home={.167,0,.57,.79}, minimum={340,180}, essential=true},
  {id="character", title="CHARACTER", home={.739,0,.26,.45}, minimum={285,160}},
  {id="players", title="PLAYERS", home={.739,.46,.26,.33}, minimum={190,95}},
  {id="chat", title="CHAT", home={.739,.80,.26,.20}, minimum={285,110}},
  {id="vitals", title="VITALS", home={0,.80,.165,.195}, minimum={150,110}},
  {id="tank", title="TANK / BUFFS", home={.167,.80,.283,.195}, minimum={220,110}},
  {id="target", title="TARGET / DEBUFFS", home={.455,.80,.282,.195}, minimum={220,110}},
}

local function copyRect(rect) return {rect[1],rect[2],rect[3],rect[4]} end
local function panelDefault(def)
  return {rect=copyRect(def.home), mode=def.private and "floating" or "docked",
          locked=not def.private, hidden=false, minimized=false}
end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function validRect(rect)
  if type(rect)~="table" then return false end
  for i=1,4 do if not finite(rect[i]) then return false end end
  return rect[1]>=0 and rect[2]>=0 and rect[1]<1 and rect[2]<1
    and rect[3]>0 and rect[3]<=1 and rect[4]>0 and rect[4]<=1
end

-- Profile JSON files share one replacement and recovery path.
local function readJSONFile(path)
  local file=io.open(path,"rb")
  if not file then return nil,false end
  local text=file:read("*a"); file:close()
  local ok,data=pcall(yajl.to_value,text)
  if ok and type(data)=="table" then return data,true end
  return nil,true
end

function ArjUI:readProfileJSON(path)
  local data,exists=readJSONFile(path)
  if data then return data,true end
  local backup,backupExists=readJSONFile(path..".bak")
  return backup,exists or backupExists
end

function ArjUI:writeProfileJSON(path, data, label)
  local tmp,backup=path..".tmp",path..".bak"
  local ok,err=pcall(function()
    local text=yajl.to_string(data)
    local file=assert(io.open(tmp,"wb"))
    local written,writeError=file:write(text)
    local closed,closeError=file:close()
    assert(written,writeError); assert(closed,closeError)
    local installed,why=os.rename(tmp,path)
    if not installed then
      -- Windows cannot rename over an existing destination. Preserve the old
      -- document before installing the new one, including after recovery.
      local prior,exists=readJSONFile(path)
      assert(exists,why)
      local recovered=not prior and readJSONFile(backup)
      if recovered then
        assert(os.remove(path))
      else
        local _,backupExists=readJSONFile(backup)
        if backupExists then assert(os.remove(backup)) end
        assert(os.rename(path,backup))
      end
      installed,why=os.rename(tmp,path)
      if not installed then
        local restored=os.rename(backup,path)
        error(tostring(why)..(restored and "" or ". Previous data retained at "..backup))
      end
    end
    os.remove(backup)
  end)
  if not ok then
    os.remove(tmp)
    self:note("<indian_red>Cannot save "..label..": "..tostring(err))
  end
  return ok
end

local layoutFile="arjui_layout_v2.json"

function ArjUI:loadLayout()
  for _,def in ipairs(self.panelDefinitions) do self.panels[def.id].state=panelDefault(def) end
  self.activeRoomTab="mobs"
  local directory=getMudletHomeDir().."/"
  local data,exists=self:readProfileJSON(directory..layoutFile)
  local version=2
  if not exists then
    data,exists=self:readProfileJSON(directory.."arjui_layout.json")
    version=1
  end
  if not exists then return end
  if not data or data.version~=version or type(data.panels)~="table" then
    self:note("<indian_red>Saved panel layout is invalid or unsupported; using defaults.")
    return
  end
  if data.roomTab=="items" then self.activeRoomTab="items" end
  local function validState(saved)
    return type(saved)=="table" and validRect(saved.rect)
      and (saved.mode=="docked" or saved.mode=="floating")
      and type(saved.locked)=="boolean" and type(saved.hidden)=="boolean"
      and type(saved.minimized)=="boolean"
  end
  local invalid=false
  for _,def in ipairs(self.panelDefinitions) do
    local saved=data.panels[def.id]
    if saved~=nil then
      if validState(saved) then
        self.panels[def.id].state={rect=copyRect(saved.mode=="docked" and def.home or saved.rect),mode=saved.mode,
          locked=saved.locked,hidden=not def.essential and saved.hidden,
          minimized=not def.essential and saved.minimized}
      else invalid=true end
    end
  end
  -- Combine old panels without hiding content that used to be visible.
  if data.panels.room==nil then
    local mobs,items=data.panels.mobs,data.panels.items
    local room=self.panels.room.state
    local function visible(saved) return validState(saved) and not saved.hidden and not saved.minimized end
    local function floating(saved) return validState(saved) and saved.mode=="floating" end
    local position=(floating(mobs) and mobs) or (floating(items) and items)
    if visible(items) and not visible(mobs) then self.activeRoomTab="items" end
    if position then
      room.rect,room.mode,room.locked=copyRect(position.rect),position.mode,position.locked
    elseif validState(mobs) then
      room.locked=mobs.locked
    elseif validState(items) then
      room.locked=items.locked
    end
    if validState(mobs) and validState(items) then
      room.hidden=mobs.hidden and items.hidden
      room.minimized=not room.hidden and not visible(mobs) and not visible(items)
    end
  end
  self:updateTabStyles()
  if invalid then self:note("<indian_red>Invalid saved panel entries replaced with defaults.") end
end

function ArjUI:saveLayout()
  if not self.panels then return end
  local data={version=2,panels={},roomTab=self.activeRoomTab}
  for _,def in ipairs(self.panelDefinitions) do data.panels[def.id]=self.panels[def.id].state end
  return self:writeProfileJSON(getMudletHomeDir().."/"..layoutFile,data,"panel layout")
end

local dockNeighbor={room="vitals",vitals="room",players="chat",chat="players"}

-- Home rectangles were drawn for a root 95% of the window wide. The root now
-- reaches the frame rail, so the side columns keep their old share of the
-- window and the center column (GAME OUTPUT, TANK, TARGET) takes the rest.
local centerLeft,centerRight=.167,.737
function ArjUI:dockedRect(def)
  local home=def.home
  local rootW=math.max(1,self.uiRoot:get_width())
  local k=math.min(1,getMainWindowSize()*.95/rootW)
  local left,right=centerLeft*k,1-(1-centerRight)*k
  local function edge(e)
    if e<=centerLeft then return e*k end
    if e>=centerRight then return 1-(1-e)*k end
    return left+(e-centerLeft)*(right-left)/(centerRight-centerLeft)
  end
  local x1,x2=edge(home[1]),edge(home[1]+home[3])
  return {x1,home[2],x2-x1,home[4]}
end

function ArjUI:panelBounds(panel)
  local w,h=math.max(1,self.uiRoot:get_width()),math.max(1,self.uiRoot:get_height())
  local docked=panel.state.mode=="docked"
  local rect=docked and self:dockedRect(panel.def) or panel.state.rect
  local id=panel.def.id
  if self.maximizedPanel==id then return 0,0,w,h end
  local pw=math.min(w,math.max(panel.def.minimum[1],rect[3]*w))
  local normalHeight=math.min(h,math.max(panel.def.minimum[2],rect[4]*h))
  local ph=math.min(h,math.max(normalHeight,panel.fontMinHeight or 0))
  if docked and panel.fontMinHeight and (id=="tank" or id=="target") then
    local output=self.panels.output
    if output.state.mode=="docked" then
      -- Let larger combat fonts use spare room without taking the essential
      -- feed's minimum. In a short viewport keep the normal combat height.
      ph=math.min(ph,math.max(normalHeight,h-output.def.minimum[2]-h*.01))
    end
  end
  if id=="output" and docked and not self.maximizedPanel then
    for _,other in ipairs({"tank","target"}) do
      local lower=self.panels[other]
      if lower and lower.fontMinHeight and lower.state.mode=="docked" and not lower.state.hidden then
        local _,top=self:panelBounds(lower)
        ph=math.max(1,math.min(ph,top-rect[2]*h-h*.01))
      end
    end
  end
  if panel.state.minimized then ph=math.min(h,22) end
  local neighbor=self.panels[dockNeighbor[id]]
  if docked and not self.maximizedPanel and not panel.state.hidden
      and neighbor and neighbor.state.mode=="docked" and not neighbor.state.hidden then
    local neighborTop=neighbor.def.home[2]*h
    if rect[2]>neighbor.def.home[2] then
      -- Keep some space for the upper title when minimum heights cannot fit.
      ph=math.min(ph,h-neighborTop-math.min(22,h*.1))
    else
      local _,bottomTop=self:panelBounds(neighbor)
      ph=math.min(ph,bottomTop-rect[2]*h-h*.01)
    end
  end
  return math.max(0,math.min(rect[1]*w,w-pw)),math.max(0,math.min(rect[2]*h,h-ph)),pw,ph
end

-- Whether the panel body can actually be read, independent of saved normal state.
function ArjUI:panelIsVisible(id)
  if self.hidden or (self.maximizedPanel and self.maximizedPanel~=id) then return false end
  local panel=self.panels and self.panels[id]
  return not panel or self.maximizedPanel==id or (not panel.state.hidden and not panel.state.minimized)
end

function ArjUI:reconcilePanelViews()
  if self.state and self.buffsBox and self.debuffsBox then self:renderAffects(true) end
  showTab(self.tabPanels, self.activeTab)
  showTab(self.roomViews, self.activeRoomTab)
  if self.activeTab=="gear" then showTab(self.gearViews, self.activeGearTab) end
  self:reconcileShipViews()
  for name,widget in pairs(self.chatPanels or {}) do
    if name==self.activeChatTab then widget:show() else widget:hide() end
  end
  if self.chatUnread and self:panelIsVisible("chat") then
    self.chatUnread[self.activeChatTab]=nil
    self:updateChatTabStyles()
  end
  -- Parent show() recursively exposes inactive views. Hide them again without
  -- switching tabs (which can send a server command or clear scrollback).
  if self.mapper then self.mapper:hide() end
  if ArjMapper and ArjMapper.ui then
    local ui=ArjMapper.ui
    if ui.hoverLabel then ui.hoverLabel:hide() end
    if ArjMapper.state.lastDisplayMode=="wilderness" then
      if ui.zoneContainer then ui.zoneContainer:hide() end
    elseif ui.wildConsole then ui.wildConsole:hide() end
  end
  for _,panel in pairs(self.panels or {}) do
    if self.hidden or (self.maximizedPanel and self.maximizedPanel~=panel.def.id) or (panel.state.hidden and self.maximizedPanel~=panel.def.id) then panel.frame:hide()
    elseif panel.state.minimized and self.maximizedPanel~=panel.def.id then panel.frame.Inside:hide() end
  end
  if self.creditTooltip then self.creditTooltip:hide() end
end

function ArjUI:applyPanel(panel)
  local frame,state=panel.frame,panel.state
  if panel.def.private then
    local chat=self.privateChats[panel.def.id:sub(6)]
    if chat then
      local visible=self:panelIsVisible(panel.def.id)
      if visible and not chat.visible then
        chat.unread=0
        self:renderTellContacts()
      end
      chat.visible=visible
    end
  end
  local x,y,w,h=self:panelBounds(panel)
  local previousWidth=frame:get_width()
  frame:move(x,y); frame:resize(w,h)
  -- SHIP uses pixel-sized cards/buttons; a covered resize needs a later paint.
  if panel.def.id=="character" and frame:get_width()~=previousWidth then self.shipDirty=true end
  frame.locked=state.locked or self.maximizedPanel==panel.def.id
  local maximized=self.maximizedPanel==panel.def.id
  frame.minimized=state.minimized and not maximized
  frame.Inside:move(5,22)
  frame.Inside:resize("100%-10px","100%-27px")
  if self.hidden or (self.maximizedPanel and not maximized) or (state.hidden and not maximized) then frame:hide()
  else
    frame:show()
    if state.minimized and not maximized then frame.Inside:hide() else frame.Inside:show() end
  end
  if panel.def.essential then frame.exitLabel:hide(); frame.minimizeLabel:hide() end
end

function ArjUI:applyPanelLayout()
  for _,panel in pairs(self.panels or {}) do self:applyPanel(panel) end
  self:reconcilePanelViews()
  if self.maximizedPanel and not self.hidden then self.panels[self.maximizedPanel].frame:raiseAll() end
  if self.panelsButton then
    self.panelsButton:raise(); self.resetLayoutButton:raise()
    self.fontSmallerButton:raise(); self.fontLargerButton:raise()
  end
  if self.musicTitle and self.music.show and self.musicFits then
    for _,w in ipairs(self:musicWidgets()) do w:raise() end
  end
end

function ArjUI:finishPanelGesture(panel)
  if self.panelGesture~=panel then return end
  panel.frame:onRelease(panel.frame.adjLabel,{button="LeftButton"})
  self.panelGesture=nil
end

function ArjUI:capturePanelGesture(panel)
  local frame,state=panel.frame,panel.state
  local w,h=math.max(1,self.uiRoot:get_width()),math.max(1,self.uiRoot:get_height())
  local x=frame:get_x()-self.uiRoot:get_x()
  local y=frame:get_y()-self.uiRoot:get_y()
  local wasDocked=state.mode=="docked"
  state.mode="floating"
  state.rect={math.max(0,x/w),math.max(0,y/h),math.min(1,frame:get_width()/w),
    state.minimized and state.rect[4] or math.min(1,frame:get_height()/h)}
  self:applyPanel(panel)
  local id=panel.def.id
  local neighbor=self.panels[dockNeighbor[id]]
  if neighbor then self:applyPanel(neighbor) end
  if wasDocked and panel.fontMinHeight and (id=="tank" or id=="target") then
    self:applyPanel(self.panels.output)
  end
  self:reconcilePanelViews()
end

function ArjUI:createPanel(def)
  local frame=Adjustable.Container:new({name="ArjUI_Panel_"..def.id:gsub(":","_"),
    x=0,y=0,width=200,height=180,autoSave=false,autoLoad=false,dragOut=false,
    padding=5,buttonsize=15,titleText=def.title,titleTxtColor="tan",titleFormat="l8",
    adjLabelstyle="background-color: #0f0e0c; border: 2px solid #5a4b37; color: #d4a855;",
    buttonstyle="background-color: #1a1610; color: #d4a855; border: none;"},self.uiRoot)
  local panel={def=def,frame=frame,state=panelDefault(def)}
  self.panels[def.id]=panel
  frame.adjLabel:setClickCallback(function(event)
    if event.button=="RightButton" then self:showPanelMenu(def.id); return end
    frame:raiseAll()
    if not frame.locked and event.button=="LeftButton" then
      -- Prime hit testing on click too: no dependence on a preceding hover.
      frame:onMove(frame.adjLabel,event)
      frame:onClick(frame.adjLabel,event)
      self.panelGesture=panel
    end
  end)
  frame.adjLabel:setMoveCallback(function(event)
    frame:onMove(frame.adjLabel,event)
    if self.panelGesture==panel then self:capturePanelGesture(panel) end
  end)
  frame.adjLabel:setReleaseCallback(function(event)
    if event.button=="LeftButton" and self.panelGesture==panel then
      self:finishPanelGesture(panel)
      self:saveLayout()
      self:refreshPanelContent(def.id)
    end
  end)
  frame.exitLabel:setClickCallback(function() self:panelAction(def.id,"hide") end)
  frame.minimizeLabel:setClickCallback(function()
    self:panelAction(def.id,panel.state.minimized and "restore" or "minimize")
  end)
  return frame.Inside
end

function ArjUI:refreshPanelContent(id)
  if ArjMapper and ArjMapper.state.enabled and self:panelIsVisible("map") then
    ArjMapper:refreshViewport()
  end
  if (not id or id=="character" or self.shipDirty) and self.activeTab=="ship" then self:renderShipIfActive() end
  -- Restoring another maximized panel also uncovers Character.
  if self.activeTab=="group" then self:requestGroupPaint() end
end

function ArjUI:panelAction(id,action)
  -- Keep saved aliases for the former frames usable.
  if id=="mobs" or id=="items" then id="room" end
  local panel=self.panels and self.panels[id]
  local contact=type(id)=="string" and id:match("^tell:(.+)$")
  if not panel and contact and self.privateChats[contact] then
    self:openPrivateChat(contact)
    panel=self.panels[id]
  end
  if not panel then self:note("<indian_red>Unknown panel: "..tostring(id)); return false end
  if (action=="hide" or action=="minimize") and panel.def.essential then
    self:note("<tan>Game output stays visible. Use maximize, float or dock."); return false
  end
  if action=="dock" and panel.def.private then self:note("<tan>Private chats float inside the dashboard."); return false end
  if self.panelGesture then self:finishPanelGesture(self.panelGesture) end
  local state=panel.state
  if action=="maximize" then
    if self.maximizedPanel==id then self.maximizedPanel=nil else self.maximizedPanel=id end
  elseif action=="restore" then
    if self.maximizedPanel==id then self.maximizedPanel=nil
    else state.hidden=false; state.minimized=false end
  elseif action=="show" then state.hidden=false; state.minimized=false
  elseif action=="hide" then state.hidden=true
  elseif action=="minimize" then state.minimized=true
  elseif action=="dock" then
    state.mode="docked"; state.rect=copyRect(panel.def.home); state.hidden=false; state.minimized=false
  elseif action=="float" then state.mode="floating"
  elseif action=="lock" then state.locked=true
  elseif action=="unlock" then state.locked=false
  else return false end
  if action~="maximize" and self.maximizedPanel==id and action~="lock" and action~="unlock" then self.maximizedPanel=nil end
  self:applyPanelLayout()
  if self:panelIsVisible(id) then panel.frame:raiseAll() end
  self:refreshPanelContent(id)
  if panel.def.private then self:renderTellContacts() end
  self:saveLayout()
  return true
end

function ArjUI:showPanelMenu(id)
  local panel=self.panels[id]
  local items={}
  for _,action in ipairs({"show","hide","minimize","restore","maximize","dock","float","lock","unlock"}) do
    if not ((panel.def.essential and (action=="hide" or action=="minimize")) or (panel.def.private and action=="dock")) then
      table.insert(items,{text=action:sub(1,1):upper()..action:sub(2),callback=function() self:panelAction(id,action) end})
    end
  end
  self:showContextMenu(items)
end

function ArjUI:showPanelsMenu()
  local items={}
  for _,def in ipairs(self.panelDefinitions) do
    table.insert(items,{text=def.title,callback=function()
      self:panelAction(def.id,"show"); self:showPanelMenu(def.id)
    end})
  end
  for name in pairs(self.privateChats) do
    table.insert(items,{text="Tell: "..name,callback=function() self:openPrivateChat(name); self:showPanelMenu("tell:"..name) end})
  end
  table.insert(items,1,{text="Text size…",callback=function() self:showFontMenu() end})
  self:showContextMenu(items)
end

function ArjUI:resetLayout()
  if self.panelGesture then self:finishPanelGesture(self.panelGesture) end
  self.maximizedPanel=nil
  if self.currentMenu then self:disposeWidget(self.currentMenu); self.currentMenu=nil end
  if self.addCmdPopup then self:disposeWidget(self.addCmdPopup); self.addCmdPopup=nil end
  for _,panel in pairs(self.panels) do
    panel.state=panelDefault(panel.def)
    if panel.def.private then panel.state.hidden=true end
  end
  for _,chat in pairs(self.privateChats) do if chat.window then chat.visible=false end end
  self.activeTab="group"; self.activeChatTab="all"
  self.activeRoomTab="mobs"; self.activeGearTab="inv"
  self:updateTabStyles(); self:updateChatTabStyles()
  self:applyPanelLayout(); self:renderActiveTab(); self:refreshPanelContent()
  self:saveLayout()
end

function ArjUI:setupPanelControls()
  self.panelsButton=makePanel(self.main,"ArjUI_PanelsButton",0,0,76,22,self.styles.header)
  self.panelsButton:echo("Panels")
  self.panelsButton:setClickCallback(function() self:showPanelsMenu() end)
  self.resetLayoutButton=makePanel(self.main,"ArjUI_ResetLayoutButton",0,0,92,22,self.styles.header)
  self.resetLayoutButton:echo("Reset layout")
  self.resetLayoutButton:setClickCallback(function() self:resetLayout() end)
  self.fontSmallerButton=makePanel(self.main,"ArjUI_FontSmallerButton",0,0,self.FONT_BUTTON,22,self.styles.header)
  self.fontSmallerButton:echo("A▼")
  self.fontSmallerButton:setClickCallback(function() self:stepOutputFont(-1) end)
  self.fontLargerButton=makePanel(self.main,"ArjUI_FontLargerButton",0,0,self.FONT_BUTTON,22,self.styles.header)
  self.fontLargerButton:echo("A▲")
  self.fontLargerButton:setClickCallback(function() self:stepOutputFont(1) end)
  self:renderFontControls()
end

-- ============================================================
-- PANEL TEXT SIZES (Panels menu, GAME OUTPUT shortcuts, ui font)
-- ============================================================
ArjUI.OUTPUT_FONT = { default = 10, min = 7, max = 24 }
ArjUI.FONT_BUTTON = 28
-- Panels (76) + Reset layout (92) + the two font buttons, 4px apart.
ArjUI.HEADER_CONTROLS = 76 + 4 + 92 + 2 * (4 + ArjUI.FONT_BUTTON)

-- The same player-facing names drive the picker, command and profile settings.
-- A single setting follows a logical panel across its child consoles.
local characterTabs = {"group","stats","gear","spells","who","ship"}
local fontPanels = {
  CHARACTER = {default=9},
  ["GAME OUTPUT"] = {default=10, "console"},
  CHAT = {default=9, "chatBox", "tellsBox", "nchatBox", "roomBox", "guildBox", "groupChatBox"},
  ROOM = {default=9, "mobsBox", "objsBox"},
  PLAYERS = {default=9, "enemyBox"},
  GROUP = {default=8},
  STATS = {default=9, "statsBox"},
  GEAR = {default=9, "invBox", "eqBox"},
  SPELLS = {default=9, "spellsBox"},
  WHO = {default=9, "whoBox"},
  SHIP = {default=9, "shipBox"},
  VITALS = {default=8, "hpGauge", "mpGauge", "mvGauge", "posLabel", "prepLabel"},
  ["TANK / BUFFS"] = {default=8, "tankNameLabel", "tankPosLabel", "tankHpGauge", "buffsHeader", "buffsBox"},
  ["TARGET / DEBUFFS"] = {default=8, "targetNameLabel", "targetPosLabel", "targetHpGauge", "debuffsHeader", "damageLabel", "debuffsBox"},
  MAP = {default=8, "areaLabel", "timeLabel", "mapper"},
  WILDERNESS = {default=15}, -- grid text at normal map zoom
  ["PRIVATE TELLS"] = {default=9},
}
local mapHeaderButtonWidth = "40%"
local fontOrder = {"GAME OUTPUT","CHAT","ROOM","PLAYERS","CHARACTER","GROUP","STATS","GEAR","SPELLS","WHO",
  "SHIP","VITALS","TANK / BUFFS","TARGET / DEBUFFS","MAP","WILDERNESS","PRIVATE TELLS"}

local function normalizeFont(name, size)
  size = tonumber(size)
  if not finite(size) then return fontPanels[name].default end
  return math.max(ArjUI.OUTPUT_FONT.min, math.min(ArjUI.OUTPUT_FONT.max, math.floor(size + .5)))
end

for _,tab in ipairs(characterTabs) do fontPanels[tab:upper()].parent="CHARACTER" end

function ArjUI:panelFont(name)
  if name == "GAME OUTPUT" then return self.outputFontSize or fontPanels[name].default end
  local spec = fontPanels[name]
  return self.panelFontSizes[name] or self.panelFontSizes[spec.parent] or spec.default
end

function ArjUI:showFontMenu(name)
  local items = {}
  if name then
    local current = self:panelFont(name)
    items[1] = {text="‹ Choose panel", callback=function() self:showFontMenu() end}
    local spec=fontPanels[name]
    local resetLabel=spec.parent and "Use CHARACTER default" or ("Reset to "..spec.default)
    items[2] = {text=resetLabel, callback=function() self:setPanelFont(name,nil) end}
    for size=self.OUTPUT_FONT.min,self.OUTPUT_FONT.max do
      items[#items+1] = {text=(size==current and "✓  " or "")..size, callback=function() self:setPanelFont(name,size) end}
    end
  else
    for _,panel in ipairs(fontOrder) do
      items[#items+1] = {text=panel.." · "..self:panelFont(panel), callback=function() self:showFontMenu(panel) end}
    end
  end
  self:showContextMenu(items,nil,nil,nil,name or "Text size")
end

-- Grow the fixed combat rows with the text and leave room for at least one affect.
local function combatLineHeight(size)
  return 16 + math.max(0, select(2,calcFontSize(size))-select(2,calcFontSize(8)))
end

function ArjUI:applyPanelFont(name)
  local size = self:panelFont(name)
  for _,field in ipairs(fontPanels[name]) do self[field]:setFontSize(size) end
  if name == "CHARACTER" then
    for _,tab in ipairs(characterTabs) do self:applyPanelFont(tab:upper()) end
  elseif name == "GAME OUTPUT" then
    self:renderFontControls()
  elseif name == "PRIVATE TELLS" then
    for _,chat in pairs(self.privateChats) do
      if chat.historyBox then chat.historyBox:setFontSize(size) end
    end
  elseif name == "GROUP" then
    self:renderGroup()
  elseif name == "SHIP" then
    self:renderShip()
  elseif name == "MAP" then
    local line = combatLineHeight(size)+2
    self.areaLabel:resize(mapHeaderButtonWidth,line)
    self.mapSourceBtn:resize(mapHeaderButtonWidth,line)
    -- Stack the time beneath the exit buttons when the enlarged caption needs
    -- the full width of a docked map.
    local stacked = size>8
    local footer = line+2+(stacked and 20 or 0)
    self.mapWrap:move("3%",line+4); self.mapWrap:resize("94%","100%-"..(line+footer+6).."px")
    self.exitsSection:move(0,"100%-"..footer.."px"); self.exitsSection:resize(stacked and "100%" or "50%",20)
    self.timeSection:move(stacked and 0 or "51%","100%-"..(line+2).."px")
    self.timeSection:resize(stacked and "100%" or "49%",line+2)
    if ArjMapper then ArjMapper:refreshViewport() end
  elseif name == "WILDERNESS" and ArjMapper and ArjMapper.state.enabled and ArjMapper.ui.wildConsole then
    ArjMapper.ui.wildConsole:setFontSize(ArjMapper:wildernessFontSize())
    ArjMapper:refreshViewport()
  elseif name == "VITALS" then
    local stacked = size>8
    -- Give the position and preparation timer a full row each at reading sizes.
    for i,gauge in ipairs({self.hpGauge,self.mpGauge,self.mvGauge}) do
      gauge:move("4%",(stacked and (i-1)*20+1 or (i-1)*22+4).."%")
    end
    self.posLabel:move("4%",stacked and "61%" or "70%")
    self.posLabel:resize(stacked and "92%" or "45%",stacked and "18%" or "26%")
    self.prepLabel:move(stacked and "4%" or "51%",stacked and "81%" or "70%")
    self.prepLabel:resize(stacked and "92%" or "45%",stacked and "18%" or "26%")
    self.panels.vitals.fontMinHeight = stacked and math.ceil((combatLineHeight(size)+2)/.18)+24 or nil
  elseif name == "TANK / BUFFS" or name == "TARGET / DEBUFFS" then
    local tank = name == "TANK / BUFFS"
    local line = combatLineHeight(size)
    self.panels[tank and "tank" or "target"].fontMinHeight = size>8 and 4*line+32 or nil
    local label = tank and self.tankNameLabel or self.targetNameLabel
    local pos = tank and self.tankPosLabel or self.targetPosLabel
    local gauge = tank and self.tankHpGauge or self.targetHpGauge
    local header = tank and self.buffsHeader or self.debuffsHeader
    local box = tank and self.buffsBox or self.debuffsBox
    local posW = math.ceil(4*calcFontSize(size))+4
    if size>8 then
      label:move(tank and "3%" or (posW+12),0)
      label:resize("94%-"..(posW+4).."px",line)
      pos:move(tank and ("97%-"..posW.."px") or "3%",0); pos:resize(posW,line)
    else
      label:move(tank and "3%" or "17%",0); label:resize("80%",line)
      pos:move(tank and "85%" or "3%",0); pos:resize("12%",line)
    end
    gauge:move("3%",line+2); gauge:resize("94%",line)
    header:move("3%",2*line+4); header:resize(tank and "94%" or "62%",line-2)
    if not tank then self.damageLabel:move("66%",2*line+4); self.damageLabel:resize("31%",line-2) end
    box:move("3%",3*line+4); box:resize("94%","100%-"..(3*line+4).."px")
  end
end

function ArjUI:renderFontControls()
  if not self.fontSmallerButton then return end
  local f, size = self.OUTPUT_FONT, self.outputFontSize or self.OUTPUT_FONT.default
  local now = " (now " .. size .. ")"
  self.fontSmallerButton:setToolTip(size <= f.min and "GAME OUTPUT text is at its smallest" .. now or "Smaller GAME OUTPUT text" .. now)
  self.fontLargerButton:setToolTip(size >= f.max and "GAME OUTPUT text is at its largest" .. now or "Larger GAME OUTPUT text" .. now)
end

-- Returns true when the size is in effect and saved (or already was).
function ArjUI:setPanelFont(name, size)
  local output = name=="GAME OUTPUT"
  local previous = output and self.outputFontSize or self.panelFontSizes[name]
  local spec = fontPanels[name]
  if size~=nil or output then size=normalizeFont(name,size) end
  if not (output or spec.parent or name=="CHARACTER") and size==spec.default then size=nil end
  if size==previous then
    -- A direct Lua font change from older instructions bypasses the saved size.
    if output and self.console and tonumber(self.console.fontSize)~=size then self:applyPanelFont(name) end
    return true
  end
  if output then self.outputFontSize=size else self.panelFontSizes[name]=size end
  if not self:saveSettings() then
    if output then self.outputFontSize = previous else self.panelFontSizes[name] = previous end
    return false
  end
  self:applyPanelFont(name)
  if name=="VITALS" or name=="TANK / BUFFS" or name=="TARGET / DEBUFFS" then self:applyPanelLayout() end
  return true
end

function ArjUI:setOutputFontSize(size) return self:setPanelFont("GAME OUTPUT",size) end

function ArjUI:stepOutputFont(delta)
  return self:setOutputFontSize(self:panelFont("GAME OUTPUT") + delta)
end

function ArjUI:fontCommand(arg)
  arg = (arg or ""):upper():match("^%s*(.-)%s*$"):gsub("%s+", " ")
  if arg == "LIST" then
    for _,name in ipairs(fontOrder) do self:note(("%s: %d"):format(name,self:panelFont(name))) end
    return
  end
  local name, action = arg:match("^(.*) (%S+)$")
  if fontPanels[arg] then name, action = arg, ""
  elseif not name then name, action = "GAME OUTPUT", arg end
  local spec = fontPanels[name]
  if not spec or not (action=="" or action=="+" or action=="-" or action=="RESET" or action:match("^%d+$")) then
    self:note("<tan>ui font <7-24> | + | - | reset, or ui font <panel> <size>. Use ui font list for panel names.")
    return
  end
  local size = self:panelFont(name)
  if action=="+" then size=size+1 elseif action=="-" then size=size-1
  elseif action=="RESET" then size=nil elseif action~="" then size=tonumber(action) end
  if action=="" or self:setPanelFont(name,size) then
    self:note(("<tan>%s text size: <white>%d<tan> (default %d, 7-24)."):format(name,self:panelFont(name),self.panelFontSizes[spec.parent] or spec.default))
  end
end

function ArjUI:layoutCommand(action)
  if action=="reset" then self:resetLayout()
  elseif action=="lock" or action=="unlock" then
    for _,panel in pairs(self.panels) do panel.state.locked=action=="lock" end
    if self.panelGesture then self:finishPanelGesture(self.panelGesture) end
    self:applyPanelLayout(); self:saveLayout()
  else
    self:note("<tan>ui layout reset|lock|unlock; ui panel <id> show|hide|minimize|restore|maximize|dock|float|lock|unlock")
    for name in pairs(self.privateChats) do self:note("tell:"..name.." (session conversation)") end
    for _,def in ipairs(self.panelDefinitions) do
      local s=self.panels[def.id].state
      self:note(def.id..": "..s.mode..(s.locked and " locked" or " unlocked")..(s.hidden and " hidden" or "")..(s.minimized and " minimized" or ""))
    end
  end
end

local function toNum(x) return tonumber(x) end

local function upper3(pos)
  if not pos or type(pos) ~= "string" then return "" end
  return string.upper(pos:sub(1,3))
end

local function pick(tbl, ...)
  if not tbl then return nil end
  for i = 1, select("#", ...) do
    local k = select(i, ...)
    local v = tbl[k]
    if v ~= nil then return v end
  end
  return nil
end

local function stripColors(text)
  if not text then return "" end
  text = text:gsub("&%+.", "")
  text = text:gsub("&=..", "")
  text = text:gsub("&[nN%]]", "")
  text = text:gsub("\27%][^\7]*\7", "")
  text = text:gsub("\27%][^\27]*\27\\", "")
  text = text:gsub("\27%[%d*;?%d*m", "")
  return text
end

-- Duris color code to decho RGB format (for MiniConsoles)
local durisColors = {
  r = "<128,0,0>",       R = "<255,0,0>",
  g = "<0,128,0>",       G = "<0,255,0>",
  b = "<0,0,170>",       B = "<85,85,255>",
  c = "<0,128,128>",     C = "<0,255,255>",
  m = "<128,0,128>",     M = "<255,0,255>",
  y = "<128,128,0>",     Y = "<255,255,0>",
  w = "<192,192,192>",   W = "<255,255,255>",
  L = "<96,96,96>",      l = "<96,96,96>",
}

-- Convert Duris color codes to Mudlet decho format (RGB)
local function durisToDecho(text)
  if not text then return "" end
  local result = {}
  local i, len = 1, #text
  local currentColor = nil
  local buffer = ""
  
  local function flushBuffer()
    if buffer ~= "" then
      if currentColor then
        table.insert(result, currentColor .. buffer)
      else
        table.insert(result, buffer)
      end
      buffer = ""
    end
  end
  
  while i <= len do
    local ch = text:sub(i, i)
    if ch == "&" and i < len then
      local nxt = text:sub(i+1, i+1)
      if nxt == "+" and i + 2 <= len then
        flushBuffer()
        local colorCode = text:sub(i+2, i+2)
        currentColor = durisColors[colorCode]
        i = i + 3
      elseif nxt == "n" or nxt == "N" or nxt == "]" then
        flushBuffer()
        currentColor = nil
        i = i + 2
      elseif nxt == "=" and i + 3 <= len then
        flushBuffer()
        local fgCode = text:sub(i+2, i+2)
        currentColor = durisColors[fgCode]
        i = i + 4
      else
        i = i + 1
      end
    else
      buffer = buffer .. ch
      i = i + 1
    end
  end
  
  flushBuffer()
  return table.concat(result)
end




-- ============================================================
-- TARGET NORMALIZATION (FIX: clickable mobs/objs passing tags)
-- ============================================================

local function trim(s)
  return (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function normalizeTargetName(name)
  if not name then return "" end

  -- 1) remove formats we already handle
  local s = stripColors(name)

  -- 2) remove Mudlet-style tags like <red>, <reset>, etc.
  s = s:gsub("<[^>]+>", "")

  -- 2b) sometimes we get partial/broken tag fragments; strip common leftovers
  s = s:gsub("</[%w_]+", "")
       :gsub("<[%w_]+", "")
       :gsub("/[%w_]+>", "")

  -- 3) collapse whitespace
  s = trim(s):gsub("%s+", " ")

  -- 4) optionally strip leading articles (often helps targeting)
  s = s:gsub("^[Aa]n%s+", "")
       :gsub("^[Aa]%s+", "")
       :gsub("^[Tt]he%s+", "")

  return trim(s)
end

local function roomSelector(value)
  return type(value) == "string" and value:match("^[1-9]%d*%.[^%c%s;|]+$")
end

local function quoteIfNeeded(s)
  s = trim(s or "")
  if s:find("%s") then
    return "'" .. s .. "'"
  end
  return s
end

local function durisTargetKey(name)
  -- Start from the clean display name
  local s = normalizeTargetName(name)
  s = trim(s)
  if s == "" then return "" end

  -- If it has an "of ..." tail, drop it (corpse of a raccoon -> corpse)
  -- This avoids the classic "that isn't a container" / parse confusion.
  if s:find("%s+[Oo][Ff]%s+") then
    local head = s:match("^(.-)%s+[Oo][Ff]%s+.+$")
    if head and head ~= "" then s = trim(head) end
  end

  -- If it's still multi-word, prefer the last word as a stable keyword
  -- (black wolf -> wolf) which Duris will generally match.
  if s:find("%s") then
    s = s:match("(%S+)$") or s
  end

  return trim(s)
end

-- ============================================================
-- UI INITIALIZATION
-- ============================================================

function ArjUI:resetCharacterState()
  self.soundArmed = nil
  self.chatGagQueue = nil
  self.state = {
    hp = 1, hpmax = 1, mana = 1, manamax = 1, move = 1, movemax = 1,
    position = "standing",
    area = "Unknown", room = "Unknown", roomId = nil, zoneId = nil,
    exits = {}, exitsRaw = {}, npcs = {}, items = {}, players = {},
    target = nil, targetHpPct = 100, targetCond = nil, targetPos = nil,
    tank = nil, tankHp = nil, tankMaxHp = nil, tankCond = nil, tankPos = nil, iAmTank = false,
    group = {}, groupSize = 0, groupMax = 0, affects = {},
    doors = {},
    coins = { platinum = 0, gold = 0, silver = 0, copper = 0 },
    usesMana = true, fighting = nil,
    charLevel = nil, charClass = nil, charRace = nil, charGuild = nil, charTitle = nil,
    quest = nil,
    timeOfDay = nil,  -- unknown until structured time or a legacy reply arrives
  }

  self.initialDataRequested,self.entryResumed = false,nil
  self.spellCapture, self.prepTimer = nil, nil
  self.state.spellView = "interface"

  self.playerName = nil
  self.timeQuerySilent = false
  self.timeQueryTimer = nil
  self.accountMenuBorder = false
  self.rustRoster,self.rosterHeader,self.rosterSelection=nil,nil,nil
  self.entryRoom,self.entryMap=nil,nil
  self.capturing, self.captureBuffer = nil, {}
  self:cancelGroupPaint()
  self:resetShip()
end

function ArjUI:endSession()
  self:flushSurfaceOutput()
  if self.currentMenu then self:disposeWidget(self.currentMenu); self.currentMenu=nil end
  if self.addCmdPopup then self:disposeWidget(self.addCmdPopup); self.addCmdPopup=nil end
  self:invalidateOwnerItems()
  self.combatRevision,self.damageSequence=nil,nil
  for id in pairs(self.timers or {}) do
    if id~=self.gmcpRetryTimer then killTimer(id); self.timers[id]=nil end
  end
  if self.scanTimer then killTimer(self.scanTimer); self.scanTimer = nil end
  self.scanCounts = {}
  self:clearCast()
  self:resetCharacterState()
  self:invalidateRoomMenu()
  self.damage = {fight=0, fightHits=0, session=0, sessionHits=0, sessionStart=os.time(), lastHit=0,incomplete=self.combatStopped==true}
  if ArjAuto and ArjAuto.resetSession then ArjAuto:resetSession() end
  if ArjMapper and ArjMapper.resetSession then ArjMapper:resetSession() end
  self:renderAll()
  self:renderDamage()
  self:renderStats()
  self:renderInventory()
  self:renderEq()
  self:renderSpells()
  self:renderSpellPreparation()
  self:renderWho()
  self:renderShip()
end

local preparationStream = "Char.SpellPreparation"

-- Mudlet sends its own Supports.Set. Follow it with one Add so the Duris
-- control rate limit still allows our versioned streams on a fresh socket.
ArjUI.gmcpModules = {"Char.Vitals", "Char.Status", "Char.Affects", "Room.Info", "Room.Map",
  "Group.Status", "Comm.Channel", "Combat.Update", "Quest.Status", "Ship.Info", "Ship.Contacts",
  "Duris.Capabilities", preparationStream, "Duris.Links", "Duris.Time", "Duris.Session",
  "Duris.Combat", "Char.Items"}

local function contains(list, value)
  if type(list)~="table" then return false end
  for _, item in ipairs(list) do if item==value then return true end end
  return false
end

function ArjUI:cancelGMCPRetry()
  if not self.gmcpRetryTimer then return end
  killTimer(self.gmcpRetryTimer)
  self.timers[self.gmcpRetryTimer]=nil
  self.gmcpRetryTimer=nil
end

function ArjUI:clearGMCPNegotiation(preserveEntry)
  self:cancelGMCPRetry()
  self.gmcpNegotiation,self.preparationActive=nil,nil
  if (self.protocolActive or {})["Duris.Time"] and self.state then self.state.timeOfDay,self.state.gameHour=nil,nil end
  self.protocolActive={}
  self.session=nil
  if not preserveEntry then self.initializedEntry,self.damageSequence=nil,nil end
  self.timeRevision,self.timeProcess,self.combatRevision=nil,nil,nil
  self.combatStopped=nil
  self:invalidateOwnerItems()
  -- The support and interest sets are shared by the socket. Leave them in
  -- place until disconnect. Teardown cannot establish exclusive ownership or
  -- safely replace the current interests with a cached capabilities reply.
end

function ArjUI:enableGMCP()
  if self.gmcpNegotiation then return end
  self.gmcpNegotiation={advertisements=0,subscriptions=0}
  sendGMCP('Core.Hello {"client":"Mudlet-ArjUI","version":"' .. ArjUI.VERSION .. '"}')
  self:requestGMCPState()
end

function ArjUI:requestGMCPState()
  local negotiation=self.gmcpNegotiation
  if not negotiation or negotiation.synced then return end
  local message,modules,attempts
  local caps=negotiation.capabilities
  if not caps then
    message,modules="Core.Supports.Add ",{}
    for _,module in ipairs(self.gmcpModules) do modules[#modules+1]=module.." 1" end
    negotiation.advertisements=negotiation.advertisements+1
    attempts=negotiation.advertisements
  else
    message,modules="Duris.Subscribe ",{}
    local wanted=self:protocolInterests()
    negotiation.pendingInterests=wanted
    -- Replies to this request may arrive after Combat is wanted again.
    if not wanted["Duris.Combat"] then negotiation.droppedCombat=true end
    -- Subscribe replaces all interests. Build the set from the latest reply.
    for _,name in ipairs(type(caps.interested)=="table" and caps.interested or {}) do
      local version=caps.features[name]
      if wanted[name]==nil and type(name)=="string" and finite(version) then
        modules[#modules+1]=name.." "..version
      end
    end
    for _,name in ipairs({preparationStream,"Duris.Time","Duris.Combat","Char.Items"}) do
      if wanted[name] and caps.features[name]==1 and contains(caps.supported,name) then
        modules[#modules+1]=name.." 1"
      end
    end
    negotiation.subscriptions=negotiation.subscriptions+1
    attempts=negotiation.subscriptions
  end
  -- Duris refills each control family by one token per second. Schedule
  -- before sending so a capability reply can cancel or advance the retry.
  if attempts<3 then
    self.gmcpRetryTimer=self:after(1.1,function()
      self.gmcpRetryTimer=nil
      self:requestGMCPState()
    end)
  end
  if attempts<=3 then sendGMCP(message..yajl.to_string(modules)) end
end

function ArjUI:onDurisCapabilities()
  local caps = gmcp and gmcp.Duris and gmcp.Duris.Capabilities
  if type(caps)~="table" or caps.version~=1 then return end
  local before=self.protocolActive or {}
  if caps.enabled==false and next(before) then self:retireProtocolActions() end
  self.protocolActive={}
  if caps.enabled==true then
    for _,name in ipairs(type(caps.active)=="table" and caps.active or {}) do self.protocolActive[name]=true end
  end
  if self.protocolActive["Duris.Time"] then self:cancelTimeQuery()
  elseif before["Duris.Time"] then
    self.timeRevision,self.timeProcess,self.state.timeOfDay=nil,nil,nil
    self:renderTime()
  end
  if before["Char.Items"] and not self.protocolActive["Char.Items"] then
    self:invalidateOwnerItems(); self:renderInventory(); self:renderEq()
  end
  if before["Duris.Combat"] and not self.protocolActive["Duris.Combat"] then
    local own=self.gmcpNegotiation and self.gmcpNegotiation.droppedCombat
    if caps.enabled==true and not own and not contains(caps.interested,"Duris.Combat") then self.combatStopped=true end
    self.damage.incomplete=true
    self:renderDamage()
  end
  if caps.enabled==false then self.combatRevision=nil end
  if self.session and type(caps.control)=="table" and not contains(caps.control,"Duris.Session") then
    self:endSession(); self.session=nil
  end
  self.preparationActive = contains(caps.active, preparationStream)
  if not self.preparationActive then self:setSpellPreparation(nil) end

  local negotiation=self.gmcpNegotiation
  if not negotiation or type(caps.features)~="table" then return end
  local firstReply=not negotiation.capabilities
  negotiation.capabilities=caps
  if negotiation.synced then return end
  local matched=true
  for name,wanted in pairs(self:protocolInterests()) do
    local expected=wanted and caps.features[name]==1 and contains(caps.supported,name) or false
    if contains(caps.interested,name)~=expected then matched=false end
  end
  if firstReply and matched and type(caps.active)=="table" and #caps.active>0 then
    -- Reinstall on an already streaming socket needs fresh snapshots too.
    self:cancelGMCPRetry()
    self:requestGMCPState()
  elseif matched then
    negotiation.synced=true
    negotiation.pendingInterests,negotiation.droppedCombat=nil,nil
    self:cancelGMCPRetry()
  elseif firstReply then
    -- An already active stream needs a new snapshot for this UI instance.
    self:cancelGMCPRetry()
    self:requestGMCPState()
  end
end

function ArjUI:protocolInterests()
  return {[preparationStream]=true,["Duris.Time"]=true,
    ["Duris.Combat"]=self.settings and self.settings.damageTracker and not self.combatStopped or false,
    ["Char.Items"]=self.activeTab=="gear"}
end

function ArjUI:changeProtocolInterest(retry)
  local n=self.gmcpNegotiation
  if not n or not n.capabilities then return end
  -- An explicit request restarts an unanswered subscription once retries are spent.
  retry=retry and not n.synced and not self.gmcpRetryTimer
  local caps,wanted=n.capabilities,self:protocolInterests()
  local matched,pending=true,n.pendingInterests~=nil
  for name,enabled in pairs(wanted) do
    local expected=enabled and caps.features[name]==1 and contains(caps.supported,name) or false
    if contains(caps.interested,name)~=expected then matched=false end
    if n.pendingInterests and n.pendingInterests[name]~=enabled then pending=false end
  end
  if not retry and (pending or (matched and not n.pendingInterests)) then return end
  n.synced=false; n.subscriptions=0
  self:cancelGMCPRetry()
  self:requestGMCPState()
end

-- Compare protocol counters without converting uint64 strings to Lua doubles.
local function decimal(value)
  return type(value)=="string" and #value<=20 and value:match("^%d+$") and value or nil
end
local function newer(value, previous)
  if not decimal(value) then return false end
  if not previous then return true end
  local a,b=value:gsub("^0+",""),previous:gsub("^0+","")
  return #a>#b or (#a==#b and a>b)
end
local function marker(value)
  return type(value)=="string" and #value>0 and #value<=128 and not value:find("[%c%s]")
end

function ArjUI:cancelTimeQuery()
  if self.timeQueryTimer then killTimer(self.timeQueryTimer); self.timers[self.timeQueryTimer]=nil end
  self.timeQueryTimer,self.timeQuerySilent=nil,false
end

function ArjUI:onDurisTime()
  local data=gmcp.Duris.Time
  if not (self.protocolActive or {})["Duris.Time"] or type(data)~="table"
      or not decimal(data.revision) or not marker(data.process)
      or not finite(data.hour) or data.hour%1~=0 or data.hour<0 or data.hour>23 then return end
  local phase=data.hour<4 and "night" or data.hour<9 and "dawn" or data.hour<16 and "day" or data.hour<19 and "dusk" or "night"
  if data.phase~=phase then return end
  if self.session and (self.session.state~="playing" or data.process~=self.session.process) then return end
  if data.process==self.timeProcess and not newer(data.revision,self.timeRevision) then return end
  self.timeProcess,self.timeRevision=data.process,data.revision
  self.state.timeOfDay,self.state.gameHour=phase,data.hour
  self:cancelTimeQuery(); self:renderTime()
end

function ArjUI:protocolScope(data)
  local s=self.session
  return s and s.state=="playing" and data.context==s.context and data.process==s.process
    and data.generation==s.generation and data.bodyRevision==s.bodyRevision
end

function ArjUI:onDurisSession()
  local data=gmcp.Duris.Session
  if type(data)~="table" or not marker(data.context) or not marker(data.process)
      or not decimal(data.generation) or not ({account=true,chargen=true,playing=true})[data.state] then return end
  local character=type(data.character)=="table" and data.character or nil
  if data.state=="playing" and (not character or not decimal(character.bodyRevision)
      or type(character.name)~="string") then return end
  local previous=self.session
  if previous and previous.context==data.context and newer(previous.generation,data.generation) then return end
  local entry=data.context..":"..data.generation
  -- Legacy bootstrap can precede the first Supports acknowledgment. Adopt its
  -- already initialized entry rather than running login actions a second time.
  if not previous and not self.initializedEntry and self.initialDataRequested and data.state=="playing" then
    self.initializedEntry=entry
  end
  -- The server sends no second bootstrap for a Supports acknowledgment, so the
  -- first snapshot of an entry this instance already shows must keep its state.
  local adopted=not previous and data.state=="playing" and self.initialDataRequested and self.initializedEntry==entry
  local boundary=not adopted and (not previous or previous.context~=data.context or previous.generation~=data.generation
    or previous.process~=data.process or previous.bodyRevision~=(character and character.bodyRevision)
    or previous.state~=data.state)
  if boundary then
    local initialized=self.initializedEntry==entry
    local damage=self.damage
    local clock={phase=self.state.timeOfDay,hour=self.state.gameHour,revision=self.timeRevision,process=self.timeProcess}
    local sameEntryProcess=previous and previous.context==data.context and previous.process==data.process
      and previous.generation==data.generation and previous.state=="playing" and data.state=="playing"
    self:endSession()
    if initialized then
      self.damage=damage; self.damage.fight,self.damage.fightHits,self.damage.lastBest=0,0,nil
      if previous and previous.process~=data.process then self.damage.incomplete=true end
    end
    self.timeRevision,self.timeProcess,self.combatRevision,self.damageSequence=nil,nil,nil,nil
    if sameEntryProcess then
      -- Time belongs to the connection/process, not the morphed/switched body.
      self.state.timeOfDay,self.state.gameHour,self.timeRevision,self.timeProcess=clock.phase,clock.hour,clock.revision,clock.process
    else self.state.timeOfDay,self.state.gameHour=nil,nil end
    self:renderTime()
    self:invalidateOwnerItems()
  end
  self.rustRoster,self.rosterHeader,self.rosterSelection=nil,nil,nil
  self.entryRoom,self.entryMap=nil,nil
  self.session={context=data.context,process=data.process,generation=data.generation,
    state=data.state,bodyRevision=character and character.bodyRevision}
  if data.state=="playing" then
    if self.initializedEntry~=entry then
      self.initializedEntry=entry
      self:onLoginDetected()
    else self.initialDataRequested=true end
  end
end

function ArjUI:onDurisCombat()
  local data=gmcp.Duris.Combat
  if not (self.protocolActive or {})["Duris.Combat"] or type(data)~="table" or data.version~=1
      or not self:protocolScope(data) or not newer(data.sequence,self.damageSequence)
      or data.kind~="damage" or data.outcome~="applied" or not finite(data.damage)
      or data.damage<=0 or data.damage%1~=0 then return end
  self.damageSequence=data.sequence
  self.damage.gmcpAvailable=true
  self:addDamage(data.damage,"gmcp")
end

function ArjUI:invalidateOwnerItems(keepTop)
  local inv,eq=self.itemViews and self.itemViews.inv,self.itemViews and self.itemViews.eq
  if self.itemGetTimer then killTimer(self.itemGetTimer); self.timers[self.itemGetTimer]=nil; self.itemGetTimer=nil end
  self.itemGetRequest=nil
  if self.currentMenu and self.currentMenu.itemEpoch then self:disposeWidget(self.currentMenu); self.currentMenu=nil end
  self.itemViews,self.itemPages={},{}
  self.itemEpoch={}
  if keepTop then
    -- Old selectors expire with the revision. Keep the lists visible, unlinked, until replaced.
    for location,view in pairs({inv=inv,eq=eq}) do
      self.itemViews[location]={available=view.available,items=view.items,stale=true}
    end
  end
  self.itemRevision,self.itemTopRevision,self.itemRequested,self.itemLocation=nil,nil,nil,nil
  if self.state then
    self.state.inventory,self.state.equipment,self.state.invCapture,self.state.eqCapture=nil,nil,nil,nil
    if self.state.capturing=="inv" or self.state.capturing=="eq" then self.state.capturing=nil end
  end
end

local function itemSelector(value)
  return type(value)=="string" and #value<=512 and value:sub(1,3)=="@i:"
    and not value:find("[%c%s;|]")
end

function ArjUI:onOwnerItems()
  local data=gmcp.Char and gmcp.Char.Items and gmcp.Char.Items.List
  if not (self.protocolActive or {})["Char.Items"] or type(data)~="table" or data.version~=1
      or not self:protocolScope(data) or not decimal(data.revision)
      or type(data.page)~="number" or data.page<0 or data.page%1~=0
      or type(data.available)~="boolean" or type(data.complete)~="boolean"
      or type(data.items)~="table" or #data.items>128 then return end
  local location=data.location
  local top=location=="inv" or location=="eq"
  if not top and (not itemSelector(location) or location~=self.itemRequested) then return end
  if self.itemRevision and newer(self.itemRevision,data.revision) then return end
  local items={}
  for _,item in ipairs(data.items) do
    local condition=type(item)=="table" and item.condition
    if type(item)~="table" or type(item.description)~="string" or #item.description>383
        or item.description:find("[%z\1-\31\127]") or item.quantity~=1
        or (condition~=nil and condition~=yajl.null and type(condition)~="string")
        or (type(condition)=="string" and (#condition>128 or condition:find("[%z\1-\31\127]")))
        or (item.selector~=nil and item.selector~=yajl.null and not itemSelector(item.selector))
        or (item.slotName~=nil and (type(item.slotName)~="string" or #item.slotName>128 or item.slotName:find("[%z\1-\31\127]"))) then -- luacheck: ignore 542
      -- Skip only the invalid row so a resync of the same list stays usable.
    else items[#items+1]={description=item.description,quantity=1,condition=type(condition)=="string" and condition or "",
      selector=itemSelector(item.selector) and item.selector or nil,
      slotName=type(item.slotName)=="string" and item.slotName or nil,
      flags=type(item.flags)=="table" and item.flags or {}} end
  end
  if top and data.page==0 and newer(data.revision,self.itemTopRevision) then
    -- Validate the whole page before advancing any revision or expiring actions.
    self:invalidateOwnerItems(true)
    self.itemTopRevision=data.revision
  end
  local stage=self.itemPages[location]
  if data.page==0 then stage={revision=data.revision,page=0,items={}} end
  if not stage or stage.revision~=data.revision or stage.page~=data.page then
    self.itemPages[location]=nil; return
  end
  self.itemRevision=data.revision
  for _,item in ipairs(items) do stage.items[#stage.items+1]=item end
  stage.page=stage.page+1
  if not data.available then
    self.itemViews[location]={available=false,items={}}
    self.itemPages[location]=nil
  elseif data.complete then
    self.itemViews[location]={available=true,items=stage.items}
    self.itemPages[location]=nil
  else self.itemPages[location]=stage end
  self:renderInventory(); self:renderEq()
end

function ArjUI:ownerItemsSupported()
  local n=self.gmcpNegotiation
  local caps=n and n.capabilities
  return caps and caps.enabled==true and type(caps.features)=="table" and caps.features["Char.Items"]==1
    and contains(caps.supported,"Char.Items")
end

function ArjUI:queueOwnerItemsGet(selector)
  self.itemGetRequest=selector or false
  if self.itemGetTimer then return end
  local epoch=self.itemEpoch
  local function request()
    self.itemGetTimer=nil
    if self.itemEpoch~=epoch or not (self.protocolActive or {})["Char.Items"] then return end
    local latest=self.itemGetRequest
    self.itemGetRequest=nil
    self.itemGetAt=getEpoch()
    sendGMCP("Char.Items.Get "..yajl.to_string(latest and {latest} or {}))
  end
  local delay=math.max(0,1.1-(getEpoch()-(self.itemGetAt or 0)))
  if delay==0 then request() else self.itemGetTimer=self:after(delay,request) end
end

function ArjUI:requestOwnerContainer(selector)
  if not (self.protocolActive or {})["Char.Items"] or not itemSelector(selector)
      or not self.itemViews.inv or not self.itemViews.eq then return end
  self.itemRequested,self.itemLocation=selector,selector
  for location in pairs(self.itemPages) do
    if location~="inv" and location~="eq" then self.itemPages[location]=nil end
  end
  for location in pairs(self.itemViews) do
    if location~="inv" and location~="eq" then self.itemViews[location]=nil end
  end
  self.itemViews[selector]=nil
  self:queueOwnerItemsGet(selector)
  self:renderInventory(); self:renderEq()
end

function ArjUI:renderOwnerItems(box,location,category)
  if not self:ownerItemsSupported() then return false end
  local selected=self.itemLocation or location
  local view=(self.itemViews or {})[selected]
  local epoch=self.itemEpoch
  box:clear()
  box:cecho("<dim_gray>── "..(self.itemLocation and "Contents" or location=="inv" and "Inventory" or "Equipment").." ──\n")
  if self.itemLocation then
    box:echoLink("Back to inventory / equipment\n",function()
      self.itemLocation=nil; self:renderInventory(); self:renderEq()
    end,"Return to top-level lists",true)
  end
  if not view then box:echo("Waiting for item snapshot...\n"); return true end
  if not view.available then box:echo("Contents unavailable. Normal access and visibility rules apply.\n"); return true end
  if #view.items==0 then box:echo("(empty)\n"); return true end
  for _,item in ipairs(view.items) do
    local suffix={}
    for _,flag in ipairs(item.flags) do
      if ({invisible=true,glowing=true,humming=true,illuminating=true,magic=true})[flag] then suffix[#suffix+1]=flag end
    end
    local text=(item.slotName and item.slotName.." " or "")..item.description..item.condition
      ..(#suffix>0 and " ("..table.concat(suffix,", ")..")" or "").."\n"
    if item.selector and not view.stale then
      local selector=item.selector
      box:echoLink(text,function()
        if self.itemEpoch~=epoch or not (self.protocolActive or {})["Char.Items"] then return end
        local menu=self:getContextMenuItems(category,selector)
        table.insert(menu,1,{text="View contents",callback=function()
          if self.itemEpoch==epoch then self:requestOwnerContainer(selector) end
        end})
        for _,action in ipairs(menu) do
          local cmd=action.cmd
          if cmd and cmd~="" and not cmd:match("^arjui_") then
            action.cmd=nil
            action.callback=function() if self.itemEpoch==epoch then send(cmd) end end
          end
        end
        self:showContextMenu(menu)
        self.currentMenu.itemEpoch=epoch
      end,"Item actions / view direct contents",true)
    else box:echo(text) end
  end
  return true
end

-- Optional chat snapshots contain literal UTF-8, never Mudlet color markup or
-- executable Lua. Offsets are code points, not UTF-8 bytes.
function ArjUI:decodeChatPresentation(value, maximum)
  if type(value)~="table" or value.version~=1 or type(value.text)~="string"
      or #value.text>(maximum or 65536)*4 or type(value.underline)~="boolean"
      or value.text:find("[%z\1-\8\11-\31\127]") or value.text:find("\194[\128-\159]")
      or type(value.runs)~="table" or #value.runs>4096 then return end
  local ok,length=pcall(utf8.len,value.text)
  if not ok or type(length)~="number" or length>(maximum or 65536) then return end
  local result={version=1,text=value.text,underline=value.underline,runs={},links={}}
  local offset=0
  local function color(id) return type(id)=="number" and id%1==0 and (id==0 or id>=16 and id<=31) end
  for _,run in ipairs(value.runs) do
    if type(run)~="table" or #run~=4 or run[1]~=offset or type(run[2])~="number"
        or run[2]%1~=0 or run[2]<=offset or run[2]>length or not color(run[3]) or not color(run[4]) then return end
    result.runs[#result.runs+1]={run[1],run[2],run[3],run[4]}; offset=run[2]
  end
  if offset~=length then return end
  if value.links~=nil and (type(value.links)~="table" or #value.links>128) then return end
  offset=0
  local bytes=0
  for _,link in ipairs(value.links or {}) do
    if type(link)~="table" or type(link.start)~="number" or type(link["end"])~="number"
        or link.start%1~=0 or link["end"]%1~=0 or link.start<offset or link["end"]<=link.start
        or link["end"]>length or link.kind~="url" or type(link.target)~="string" or #link.target>2048
        or not link.target:match("^[Hh][Tt][Tt][Pp][Ss]?://[^/?#%s]+")
        or link.target:find("[%z\1-\32\127\\\"'<>`]") or link.target:find("\194[\128-\159]") then return end
    bytes=bytes+#link.target; if bytes>32768 then return end
    result.links[#result.links+1]={start=link.start,["end"]=link["end"],kind="url",target=link.target}
    offset=link["end"]
  end
  return result
end

function ArjUI:chatSnapshots(packet)
  local full=self:decodeChatPresentation(packet.presentation,16384)
  local channel=({say={11,"chat.say"},tell={12,"chat.tell"},gcc={18,"chat.guild"}})[packet.channel]
  local p=packet.presentation
  if not channel or not full or p.channelId~=channel[1] or p.channel~=channel[2]
      or not ({preserve=true,static=true,animated=true})[p.policy] then full=nil
  else full.policy=p.policy end
  return {full=full,body=self:decodeChatPresentation(packet.bodyPresentation,65536)}
end

local chatAnsi={0,4,2,6,1,5,3,7,8,12,10,14,9,13,11,15}
function ArjUI:renderChatSnapshot(box,value)
  local snapshot=self:decodeChatPresentation(value,65536)
  if not snapshot then return false end
  local offset,linkIndex=0,1
  for _,run in ipairs(snapshot.runs) do
    local fg=run[3]==0 and {200,200,200} or color_table[string.format("ansi_%03d",chatAnsi[run[3]-15])]
    local bg=run[4]==0 and {12,11,9} or color_table[string.format("ansi_%03d",chatAnsi[(run[4]-16)%8+1])]
    setFgColor(box.name,unpack(fg)); setBgColor(box.name,unpack(bg))
    setBold(box.name,run[3]>=24); setUnderline(box.name,run[4]>=24 and snapshot.underline)
    while offset<run[2] do
      local link=snapshot.links[linkIndex]
      if link and link["end"]<=offset then linkIndex=linkIndex+1
      else
        local active=link and link.start<=offset and link or nil
        local last=math.min(run[2],active and active["end"] or link and link.start or run[2])
        local text=utf8.sub(snapshot.text,offset+1,last)
        if active then
          local target=active.target
          box:echoLink(text,function() openUrl(target) end,target,true)
        else box:echo(text) end
        offset=last
      end
    end
  end
  resetFormat(box.name)
  return true
end

function ArjUI:displayChannelMessage(box,snapshots,prefix,text)
  if snapshots.full and snapshots.full.policy~="preserve" then
    self:renderChatSnapshot(box,snapshots.full); box:echo("\n")
  elseif snapshots.body then
    box:cecho(prefix); self:renderChatSnapshot(box,snapshots.body); box:echo("\n")
  else box:cecho(prefix); box:echo(text.."\n") end
end

function ArjUI:onSpellPreparation()
  if not self.preparationActive then return end
  local data = gmcp and gmcp.Char and gmcp.Char.SpellPreparation
  if type(data)~="table" or not finite(data.estimatedSeconds) or data.estimatedSeconds<0 then return end
  local mode = data.state
  if mode=="active" or mode=="paused" or mode=="complete" then
    self:setSpellPreparation(mode, data.estimatedSeconds)
  end
end

function ArjUI:setSpellPreparation(mode, seconds)
  if self.prepTimer then
    killTimer(self.prepTimer)
    self.timers[self.prepTimer] = nil
    self.prepTimer = nil
  end
  self.state.prepMode, self.state.prepSeconds = mode, seconds
  self.state.prepDeadline = mode=="active" and getEpoch()+seconds or nil
  self:renderSpellPreparation()
end

function ArjUI:renderSpellPreparation()
  -- An in-flight or just-finished cast takes the slot; preparation returns after.
  local castLabel, castHint = self:castDisplay()
  if castLabel then
    self.prepLabel:echo(castLabel)
    self.prepLabel:setToolTip(castHint)
    return
  end
  local mode = self.state.prepMode
  local label, hint = "PREP —", "No spell preparation estimate from the server."
  if mode=="complete" then
    label, hint = "PREP OK", "Spell preparation complete."
  elseif mode then
    local seconds = self.state.prepSeconds
    if mode=="active" then seconds = self.state.prepDeadline-getEpoch() end
    seconds = math.max(0, math.ceil(seconds))
    label = string.format("%s %d:%02d", mode=="paused" and "HOLD" or "PREP", math.floor(seconds/60), seconds%60)
    if mode=="paused" then hint = "Spell preparation paused. Estimated time remaining."
    elseif seconds==0 then hint = "Estimate elapsed. Awaiting server confirmation."
    else hint = "Estimated time until all queued spells or missing slots are ready." end
    if mode=="active" and seconds>0 and not self.prepTimer then
      self.prepTimer = self:after(1, function()
        self.prepTimer = nil
        self:renderSpellPreparation()
      end)
    end
  end
  self.prepLabel:echo(label)
  self.prepLabel:setToolTip(hint)
end

function ArjUI:workspaceGeometry(w,h)
  local rail=frameRail(w,h)
  local x,top,bottom=rail,math.max(rail,24),rail
  return x,top,math.max(0,w-2*x),math.max(0,h-top-bottom),bottom
end

local gameOrigins = {sbs="https://duris.sbs", newduris="https://www.newduris.com"}
local mapSourceNames = {auto="Auto", sbs="SBS", newduris="New Duris"}
local gameHosts = {["mud.duris.sbs"]="sbs", ["duris.sbs"]="sbs",
  ["mud.newduris.com"]="newduris", ["newduris.com"]="newduris"}

function ArjUI:resolveGame()
  local host = getConnectionInfo()
  host = type(host)=="string" and host:lower():gsub("%.$","") or ""
  local game = self.gameMode
  if game=="auto" then game=gameHosts[host] end
  self.gameReason = self.gameMode~="auto" and "profile override" or (game and "hostname" or "unrecognized host")
  local changed = self.game ~= game
  self.game, self.webOrigin = game, gameOrigins[game]
  self:resolveMapSource()
  -- Another world can reuse a zone number.
  if changed and ArjMapper then ArjMapper:invalidateZoneData() end
  return changed
end

function ArjUI:resolveMapSource()
  local source = self.mapSourceMode == "auto" and self.game or self.mapSourceMode
  self.mapOrigin = gameOrigins[source]
  if self.mapSourceBtn then
    local selection = mapSourceNames[self.mapSourceMode]
    if self.mapSourceMode == "auto" then
      selection = selection .. " (" .. (mapSourceNames[self.game] or "game unknown") .. ")"
    end
    self.mapSourceBtn:setToolTip("Map source: " .. selection)
  end
end

function ArjUI:setMapSource(mode)
  local previousMode = self.mapSourceMode
  if mode == previousMode then return end
  self.mapSourceMode = mode
  if not self:saveSettings() then
    self.mapSourceMode = previousMode
    return
  end
  self:resolveMapSource()
  if ArjMapper then
    ArjMapper:invalidateZoneData()
    ArjMapper:reloadZone()
  end
end

function ArjUI:showMapSourceMenu()
  local items = {}
  for _, mode in ipairs({"auto", "sbs", "newduris"}) do
    local selected = mode == self.mapSourceMode and "✓  " or ""
    items[#items+1] = {text=selected .. mapSourceNames[mode], callback=function() self:setMapSource(mode) end}
  end
  local button = self.mapSourceBtn
  self:showContextMenu(items, button:get_x(), button:get_y() + button:get_height(), nil, "Map source")
end

function ArjUI:gameStatus()
  return string.format("Game: %s (%s, %s) | Maps: %s",
    self.game or "unknown", self.gameMode, self.gameReason, self.mapOrigin or "unavailable")
end

function ArjUI:gameFile(name)
  if self.game=="sbs" then return getMudletHomeDir().."/"..name..".json" end
  if self.game=="newduris" then return getMudletHomeDir().."/"..name.."_newduris.json" end
end

function ArjUI:atAccountMenu()
  return self.rustRoster or (self.session and self.session.state~="playing")
end

function ArjUI:changeWorld()
  self:flushSurfaceOutput()
  if self.panelGesture then self:finishPanelGesture(self.panelGesture) end
  for name,chat in pairs(self.privateChats) do
    local id="tell:"..name
    if self.maximizedPanel==id then self.maximizedPanel=nil end
    if chat.window then self:disposeWidget(chat.window) end
    self.panels[id]=nil
  end
  self.privateChats,self.tellContacts={},{}
  self:renderTellContacts()
  self:applyPanelLayout()
  self:loadCustomCommands()
  if ArjAuto then ArjAuto:load(); ArjAuto:setupKeys(); ArjAuto:resetSession() end
  -- Open menus, pending automation and roster tracking followed the other world.
  if self.currentMenu then self:disposeWidget(self.currentMenu); self.currentMenu=nil end
  if self.addCmdPopup then self:disposeWidget(self.addCmdPopup); self.addCmdPopup=nil end
  self.rustRoster,self.rosterHeader,self.rosterSelection=nil,nil,nil
  self.entryRoom,self.entryMap=nil,nil
end

-- An unresolved world leaves its features idle without any other sign.
function ArjUI:noteUnknownGame()
  if self.game or not select(3,getConnectionInfo()) then return end
  self:note("<yellow>[ArjUI] Unrecognized game host. Type <white>ui game sbs<yellow> or <white>ui game newduris<yellow> to select the game for wiki links, automation and custom commands. Use ND / SBS in MAP to choose a map source.")
end

function ArjUI:gameCommand(mode)
  if mode and mode~="" then
    if mode~="auto" and not gameOrigins[mode] then
      self:note("Usage: ui game auto|sbs|newduris")
      return
    end
    self.gameMode=mode
    self:saveSettings()
    if self:resolveGame() then
      -- The socket and its character are unchanged: keep the session, retire
      -- what the other world's settings started and reload the map source.
      self:changeWorld()
      -- Room rows, the spell hint and the damage label differ by game.
      self:renderAll(); self:renderActiveTab(); self:renderDamage()
      if ArjMapper then ArjMapper:reloadZone() end
    end
  end
  self:note(self:gameStatus())
end

function ArjUI:init()
  self:kill()
  self.hidden = false
  self:loadSettings()
  self:resolveGame()
  
  local w, h = getMainWindowSize()

  -- Create background label at ROOT level (no parent) so it sits behind everything including main console
  self.bg = Geyser.Label:new({
    name = "ArjUI_Background", x = 0, y = 0, width = "100%", height = "100%"
  })
  self.bg:setStyleSheet("background-color: qlineargradient(x1:0,y1:0,x2:1,y2:1,stop:0 #0a0908,stop:0.5 #12100c,stop:1 #0a0908);")
  self.backdrop=Geyser.Label:new({name="ArjUI_Backdrop",x=0,y=0,width="100%",height="100%"},self.bg)
  self.frameArt=Geyser.Label:new({name="ArjUI_FrameArt",x=0,y=0,width="100%",height="100%"},self.bg)
  for _,label in ipairs({self.bg,self.backdrop,self.frameArt}) do enableClickthrough(label.name) end
  self:applyBackground()

  -- Reserve ALL space with borders so main console has nowhere to render
  -- This pushes the main console out of view
  setBorderTop(h)
  setBorderBottom(0)
  setBorderLeft(0)
  setBorderRight(0)

  -- Mudlet does not permit disableCommandLine("main"). Use its native input
  -- as our single command line, including history, completion and focus.

  -- Main container for our UI, sits on top of background (transparent so bg shows through gaps)
  self.main = Geyser.Container:new({
    name = "ArjUI_Main", x = 0, y = 0, width = "100%", height = "100%"
  })

  local rootX,rootY,rootW,rootH=self:workspaceGeometry(w,h)

  self.uiRoot = Geyser.Container:new({
    name = "ArjUI_Root", x = rootX, y = rootY, width = rootW, height = rootH
  }, self.main)

  local colors = {
    -- Backgrounds: warm-tinted dark (not pure black)
    bgDark = "#0a0908", bgMid = "#0f0e0c", bgLight = "#16140f",
    -- Border hierarchy: primary (muted bronze), secondary (darker), dividers (near-neutral)
    borderPrimary = "#8c6e46",   -- muted bronze for primary panels
    borderSecondary = "#5a4b37", -- darker bronze for secondary panels  
    borderDivider = "#3c3832",   -- near-neutral warm gray for dividers
    borderDark = "#2a2520",      -- darkest for subtle edges
    accent = "#c9a227",          -- warm gold accent (unchanged)
    -- Text colors (unchanged - no font changes)
    textDim = "#8a8a8a", textMid = "#b0b0b0", textBright = "#e6e6e6",
    textGold = "#d4a855", textRed = "#c45050", textGreen = "#50c070", textBlue = "#7090c0",
  }
  self.colors = colors

  self.styles = {
    -- Primary panels (main output, map, input) - stronger bronze border, near-opaque
    panel = string.format("background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 %s,stop:1 %s); border: 2px solid %s; border-top: 2px solid %s; border-radius: 4px;", colors.bgMid, colors.bgDark, colors.borderSecondary, colors.borderPrimary),
    -- Main output panel - solid black to match the MUD text background
    panelPrimary = "background-color: #000000; border: 2px solid #5a4b37; border-top: 2px solid #8c6e46; border-radius: 4px;",
    -- Secondary panels (side info) - softer border, slight transparency (85-90%)
    panelGlass = "background-color: #0a0908; border: 1px solid #5a4b37; border-top: 1px solid #8c6e46; border-radius: 4px;",
    header = string.format("background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 %s,stop:1 %s); border: 1px solid %s; border-bottom: 1px solid %s; color: %s; qproperty-alignment: 'AlignCenter'; font-size: 9px; font-weight: bold;", colors.bgLight, colors.bgMid, colors.borderDivider, colors.borderSecondary, colors.textDim),
    headerCombat = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #1a100c,stop:1 #0f0e0c); border: 1px solid #4a3028; border-bottom: 1px solid #5a3830; color: #c45050; qproperty-alignment: 'AlignCenter'; font-size: 9px; font-weight: bold;",
    headerTarget = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #18140c,stop:1 #0f0e0c); border: 1px solid #4a4028; border-bottom: 1px solid #5a4830; color: #d4a855; qproperty-alignment: 'AlignCenter'; font-size: 9px; font-weight: bold;",
    headerAffects = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #10140c,stop:1 #0f0e0c); border: 1px solid #384a28; border-bottom: 1px solid #405830; color: #50c070; qproperty-alignment: 'AlignCenter'; font-size: 9px; font-weight: bold;",
    areaName = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #0c1012,stop:1 #0a0908); border: 1px solid #3c3832; border-bottom: 1px solid #5a4b37; color: #70b0c0; qproperty-alignment: 'AlignCenter'; font-weight: bold; font-size: 11px;",
    areaNameHover = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #10141a,stop:1 #0c1012); border: 1px solid #5a4b37; border-bottom: 1px solid #8c6e46; color: #90d0e0; qproperty-alignment: 'AlignCenter'; font-weight: bold; font-size: 11px;",
    exits = string.format("background-color: %s; border: 1px solid %s; color: %s; font-size: 10px;", colors.bgMid, colors.borderDivider, colors.textDim),
    pos = string.format("background-color: %s; border: 1px solid %s; color: %s; qproperty-alignment: 'AlignCenter'; font-size: 9px; font-weight: bold;", colors.bgLight, colors.borderDivider, colors.textBlue),
    posAlert = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #1a0c0c,stop:1 #120808); border: 1px solid #8a4040; border-top: 1px solid #a05050; color: #ff6060; qproperty-alignment: 'AlignCenter'; font-size: 9px; font-weight: bold;",
    tankName = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #10140c,stop:1 #0a0908); border: 1px solid #384a28; border-bottom: 1px solid #405830; color: #70d070; qproperty-alignment: 'AlignLeft'; font-weight: bold; font-size: 11px; padding-left: 4px;",
    tankNameMe = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #1a0c0c,stop:0.5 #200f0f,stop:1 #1a0c0c); border: 1px solid #5a3028; border-bottom: 1px solid #6a3830; color: #ff7070; qproperty-alignment: 'AlignLeft'; font-weight: bold; font-size: 11px; padding-left: 4px;",
    targetName = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #16120a,stop:1 #0a0908); border: 1px solid #5a4b37; border-bottom: 1px solid #8c6e46; color: #e0b060; qproperty-alignment: 'AlignLeft'; font-weight: bold; font-size: 11px; padding-left: 4px;",
    targetDead = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #0c0b0a,stop:1 #0a0908); border: 1px solid #3c3832; border-bottom: 1px solid #3c3832; color: #606060; qproperty-alignment: 'AlignLeft'; font-weight: bold; font-size: 11px; padding-left: 4px;",
    roomName = string.format("background-color: %s; border: 1px solid %s; color: %s; qproperty-alignment: 'AlignCenter'; font-size: 12px; font-weight: bold;", colors.bgMid, colors.borderDivider, colors.textBlue),
    separator = "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #0a0908,stop:0.5 #5a4b37,stop:1 #0a0908); border: none; border-radius: 1px;",  -- warm bronze separator with gradient
    inputBar = "background-color: qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #12100c,stop:1 #0a0908); border: 2px solid #5a4b37; border-top: 2px solid #8c6e46; border-radius: 4px; color: #d0d0d8; font-size: 12px; font-family: Consolas; padding: 3px 6px;",
    exitButton = "background-color: transparent; color: #7090c0; font-size: 10px; font-weight: bold;",
    exitButtonHover = "background-color: #1a2a3a; color: #90b0e0; font-size: 10px; font-weight: bold; border-radius: 2px;",
    exitButtonClosed = "background-color: transparent; color: #b08040; font-size: 10px; font-weight: bold; border-bottom: 1px solid #8a5a20;",
    exitButtonLocked = "background-color: transparent; color: #c05050; font-size: 10px; font-weight: bold; border-bottom: 1px solid #8a3030;",
  }

  self.gaugeStyles = {
    -- Gauge borders use warm-tinted versions of their colors
    hpFront = "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #6b1010,stop:0.5 #8b2020,stop:1 #6b1010); border: none; border-radius: 2px;",
    hpBack = "background-color: #0a0908; border: 1px solid #3a2520; border-radius: 3px;",
    mpFront = "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #102060,stop:0.5 #203080,stop:1 #102060); border: none; border-radius: 2px;",
    mpBack = "background-color: #0a0908; border: 1px solid #2a3040; border-radius: 3px;",
    mvFront = "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #105010,stop:0.5 #207020,stop:1 #105010); border: none; border-radius: 2px;",
    mvBack = "background-color: #0a0908; border: 1px solid #2a3a20; border-radius: 3px;",
    xpFront = "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #301050,stop:0.5 #502080,stop:1 #301050); border: none; border-radius: 2px;",
    xpBack = "background-color: #0a0908; border: 1px solid #302540; border-radius: 3px;",
    targetFront = "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #5a4010,stop:0.5 #7a5520,stop:1 #5a4010); border: none; border-radius: 2px;",
    targetBack = "background-color: #0a0908; border: 1px solid #3c3020; border-radius: 3px;",
    deadFront = "background-color: #1a1816; border: none; border-radius: 2px;",
    deadBack = "background-color: #0a0908; border: 1px solid #2a2520; border-radius: 3px;",
    gaugeText = "color: #e6e6e6; font-size: 9px; font-weight: bold;",
  }

  self.panels={}
  local definitions={}
  for _,def in ipairs(self.panelDefinitions) do definitions[def.id]=def end
  local function panel(id) return self:createPanel(definitions[id]) end

  -- SECTION 1: Area + Map (0% - 35%) - Larger map section
  self.mapSection = panel("map")
  styleSafe(self.mapSection, self.styles.panelGlass)
  
  -- Globe/World Map link (top-left, above area label)
  self.globeBtn = Geyser.Label:new({ name = "ArjUI_GlobeBtn", x = "3%", y = 1, width = "12%", height = 18 }, self.mapSection)
  self.globeBtn:setStyleSheet([[
    QLabel { background-color: #0a0908; color: #7be; border: 1px solid #5a4b37; border-radius: 10px; font-size: 11px; }
    QLabel:hover { background-color: #16140f; color: #9df; border-color: #8c6e46; }
  ]])
  self.globeBtn:echo("<center>🌐</center>")
  self.globeBtn:setClickCallback(function() if self.webOrigin then openUrl(self.webOrigin.."/wiki/map") end end)
  self.globeBtn:setOnEnter(function() if self.globeBtn then self.globeBtn:setCursor("PointingHand") end end)
  self.globeBtn:setOnLeave(function() if self.globeBtn then self.globeBtn:setCursor("Arrow") end end)
  
  -- Area label (next to globe)
  self.areaLabel = Geyser.Label:new({ name = "ArjUI_AreaLabel", x = "16%", y = 1, width = mapHeaderButtonWidth, height = 18 }, self.mapSection)
  styleSafe(self.areaLabel, self.styles.areaName)
  labelSet(self.areaLabel, "Unknown Area")
  self.areaLabel:setClickCallback(function()
    if self.webOrigin and self.state.zoneId then openUrl(self.webOrigin.."/wiki/zones/"..tostring(self.state.zoneId)) end
  end)
  self.areaLabel:setOnEnter(function()
    if self.areaLabel and self.state.zoneId then styleSafe(self.areaLabel, self.styles.areaNameHover); self.areaLabel:setCursor("PointingHand") end
  end)
  self.areaLabel:setOnLeave(function()
    if self.areaLabel then styleSafe(self.areaLabel, self.styles.areaName); self.areaLabel:setCursor("Arrow") end
  end)

  self.mapSourceBtn = Geyser.Label:new({
    name = "ArjUI_MapSourceBtn", x = "57%", y = 1, width = mapHeaderButtonWidth, height = 18,
  }, self.mapSection)
  styleSafe(self.mapSourceBtn, self.styles.areaName)
  labelSet(self.mapSourceBtn, "ND / SBS")
  self.mapSourceBtn:setClickCallback(function() self:showMapSourceMenu() end)
  self.mapSourceBtn:setOnEnter(function()
    styleSafe(self.mapSourceBtn, self.styles.areaNameHover)
    self.mapSourceBtn:setCursor("PointingHand")
  end)
  self.mapSourceBtn:setOnLeave(function()
    styleSafe(self.mapSourceBtn, self.styles.areaName)
    self.mapSourceBtn:setCursor("Arrow")
  end)
  self:resolveMapSource()

  -- Map - below the header (with clipping to prevent overflow)
  self.mapWrap = makePanel(self.mapSection, "ArjUI_MapWrap", "3%", 22, "94%", "100%-44px", self.styles.panel)
  self.mapWrap:setStyleSheet("background-color: #0a0908; border: 2px solid #5a4b37; border-top: 2px solid #8c6e46; border-radius: 4px; overflow: hidden;")
  self.mapper = Geyser.Label:new({ name = "ArjUI_Mapper", x = "2%", y = "2%", width = "96%", height = "96%" }, self.mapWrap)
  self.mapper:setStyleSheet("background-color: #0c0b09; color: #8a8a8a; qproperty-alignment: 'AlignCenter'; font-size: 10px;")
  self.mapper:echo("Waiting for room data")

  -- SECTION 2: Exits + Time (36% - 40%) - Split into two halves
  self.exitsSection = makePanel(self.mapSection, "ArjUI_ExitsSection", 0, "100%-20px", "50%", 20, self.styles.panel)
  styleSafe(self.exitsSection, self.styles.panelGlass)
  
  self.exitsWrap = Geyser.Label:new({ name = "ArjUI_ExitsWrap", x = "3%", y = "5%", width = "94%", height = "90%" }, self.exitsSection)
  styleSafe(self.exitsWrap, self.styles.exits)
  self.exitButtons = {}
  
  -- Time of day section (right half) - clickable to send 'time' command
  self.timeSection = makePanel(self.mapSection, "ArjUI_TimeSection", "51%", "100%-20px", "49%", 20, self.styles.panel)
  styleSafe(self.timeSection, self.styles.panelGlass)
  
  self.timeLabel = Geyser.Label:new({ name = "ArjUI_TimeLabel", x = "5%", y = "5%", width = "90%", height = "90%" }, self.timeSection)
  self.timeLabel:setStyleSheet("background-color: transparent; color: #a0a0b0; font-size: 10px; qproperty-alignment: 'AlignCenter';")
  self.timeLabel:echo("? Unknown")
  self.timeLabel:setClickCallback(function() send("time") end)

  self.roomSection = panel("room")
  styleSafe(self.roomSection, self.styles.panelGlass)
  self.activeRoomTab = "mobs"
  self.roomTabs = makeTabs(self.roomSection, "ArjUI_RoomTab_", {"mobs", "items"}, function(name)
    if self.activeRoomTab == name then return end
    self.activeRoomTab = name
    showTab(self.roomViews, name)
    self:updateTabStyles()
    self:saveLayout()
  end)
  self.mobsBox = makeConsole(self.roomSection, "ArjUI_MobsBox", "3%", 21, "94%", "100%-23px", 9)
  self.objsBox = makeConsole(self.roomSection, "ArjUI_ObjsBox", "3%", 21, "94%", "100%-23px", 9)
  self.roomViews = {mobs=self.mobsBox, items=self.objsBox}
  self.mobsBox:enableScrollBar()
  self.objsBox:enableScrollBar()

  -- CENTER COLUMN (with gaps on sides) - opaque black behind the main MUD feed
  self.centerCol = panel("output")
  styleSafe(self.centerCol, self.styles.panelPrimary)

  self.xpGauge = Geyser.Gauge:new({ name = "ArjUI_TNLTop", x = "0.5%", y = 2, width = "99%", height = 16 }, self.centerCol)
  self.xpGauge.front:setStyleSheet(self.gaugeStyles.xpFront)
  self.xpGauge.back:setStyleSheet(self.gaugeStyles.xpBack)
  self.xpGauge.text:setStyleSheet(self.gaugeStyles.gaugeText)

  local outputToolsY, outputToolsHeight = 20, 18
  self.roomLabel = Geyser.Label:new({ name = "ArjUI_RoomLabel", x = "0.5%", y = outputToolsY, width = "99%-232px", height = outputToolsHeight }, self.centerCol)
  styleSafe(self.roomLabel, self.styles.roomName)
  -- Mudlet's search box and F3 only search its own (covered) main window.
  -- This one searches GAME OUTPUT: Enter or the up arrow finds older matches.
  self.searchBox = Geyser.CommandLine:new({ name = "ArjUI_OutputSearch", x = "99.5%-228px", y = outputToolsY, width = "164px", height = outputToolsHeight }, self.centerCol)
  self.searchBox:setStyleSheet(string.format("QPlainTextEdit { background-color: %s; color: %s; border: 1px solid %s; font-size: 11px; }",
    colors.bgDark, colors.textMid, colors.borderDivider))
  self.searchBox:setAction(function(text)
    ArjUI:searchOutput("older", text)
    -- The box may clear itself after Enter (profile setting); keep the query.
    ArjUI:after(0, function()
      if ArjUI.searchBox and getCmdLine(ArjUI.searchBox.name) == "" then ArjUI.searchBox:print(text) end
    end)
  end)
  for _, spec in ipairs({{"Up", "▲", "-62px", "older", "Older match (Enter, Shift+F3)"}, {"Down", "▼", "-30px", "newer", "Newer match (F3)"}}) do
    local button = Geyser.Label:new({ name = "ArjUI_OutputSearch" .. spec[1], x = "99.5%" .. spec[3], y = outputToolsY, width = "28px", height = outputToolsHeight }, self.centerCol)
    styleSafe(button, self.styles.roomName)
    button:echo("<center>" .. spec[2] .. "</center>")
    button:setToolTip(spec[5])
    button:setClickCallback(function(event) if event.button == "LeftButton" then ArjUI:searchOutput(spec[4]) end end)
    button:setOnEnter(function() button:setCursor("PointingHand") end)
    button:setOnLeave(function() button:setCursor("Arrow") end)
    self["search" .. spec[1]] = button
  end
  self.outputSearch = {}

  self.console = makeConsole(self.centerCol, "ArjUI_Console", "0.5%", 40, "99%", "100%-42px", self.outputFontSize, {0, 0, 0})
  -- Geyser re-wraps through this method on every resize and text-size change.
  self.console.resetAutoWrap = function() self:wrapOutput() end
  -- Mini-consoles start without the main window's scrollbar. Scrolling up
  -- still opens Mudlet's split view, with live output in the lower pane.
  self.console:enableScrollBar()
  self:bindOutputKeys(true)
  -- Echoed commands and script output written to the hidden main window are
  -- mirrored from here on; earlier main-window lines stay where they are.
  self:resetMainMirror()
  self:applyTimestamps()

  -- SECTION 1: Tabbed Pane (0% - 45%) - Info tabs fill top space
  self.tabSection = panel("character")
  styleSafe(self.tabSection, self.styles.panelGlass)

  self.tabPanels = {}
  self.activeTab = "group"
  self.tabButtons = makeTabs(self.tabSection, "ArjUI_Tab_",
    characterTabs, function(name) self:switchTab(name) end)

  -- Tab content area
  self.tabContent = Geyser.Container:new({ name = "ArjUI_TabContent", x = "3%", y = 21, width = "94%", height = "100%-23px" }, self.tabSection)
  
  -- GROUP panel (default) - Container for dynamic gauge widgets
  self.groupContainer = Geyser.ScrollBox:new({ name = "ArjUI_GroupContainer", x = 0, y = 0, width = "100%", height = "100%" }, self.tabContent)
  self.groupFill = makeScrollFill(self.groupContainer)
  self.tabPanels.group = self.groupContainer
  self.groupWidgets = {}  -- Store dynamically created group member widgets
  
  -- STATS panel
  self.statsBox = makeConsole(self.tabContent, "ArjUI_StatsBox", 0, 0, "100%", "100%", 9)
  self.statsBox:hide()
  self.tabPanels.stats = self.statsBox
  
  local gear = Geyser.Container:new({name="ArjUI_Gear",x=0,y=0,width="100%",height="100%"},self.tabContent)
  self.activeGearTab = "inv"
  self.gearTabs = makeTabs(gear, "ArjUI_GearTab_", {"inv", "eq"}, function(name)
    self.activeGearTab = name
    self.itemLocation=nil
    showTab(self.gearViews, name)
    self:updateTabStyles()
    if self:ownerItemsSupported() then self:renderInventory(); self:renderEq()
    else self:requestTabData(name) end
  end)
  self.invBox = makeConsole(gear, "ArjUI_InvBox", 0, 21, "100%", "100%-23px", 9)
  self.eqBox = makeConsole(gear, "ArjUI_EqBox", 0, 21, "100%", "100%-23px", 9)
  self.gearViews = {inv=self.invBox, eq=self.eqBox}
  self.invBox:enableScrollBar()
  self.eqBox:enableScrollBar()
  self.tabPanels.gear = gear

  local spells = Geyser.Container:new({name="ArjUI_Spells",x=0,y=0,width="100%",height="100%"},self.tabContent)
  self.spellTabs = makeTabs(spells, "ArjUI_SpellTab_", {"interface", "spells"}, function(name)
    self:selectSpellView(name)
  end)
  self.spellsBox = makeConsole(spells, "ArjUI_SpellsBox", 0, 21, "100%", "100%-23px", 9)
  self.spellsBox:enableScrollBar()
  self.tabPanels.spells = spells

  -- WHO panel
  self.whoBox = makeConsole(self.tabContent, "ArjUI_WhoBox", 0, 0, "100%", "100%", 9)
  self.whoBox:hide()
  self.tabPanels.who = self.whoBox
  
  -- SHIP panel (GMCP Ship.Info/Ship.Contacts, or 'look contacts' text)
  self.shipRoot = Geyser.Container:new({name="ArjUI_ShipRoot",x=0,y=0,width="100%",height="100%"},self.tabContent)
  self.shipBox = makeConsole(self.shipRoot, "ArjUI_ShipBox", 0, 44, "100%", "100%-44px", 9)
  self.shipBox:enableScrollBar()
  self.shipBox:hide()
  self.shipPage = Geyser.ScrollBox:new({name="ArjUI_ShipPage",x=0,y=44,width="100%",height="100%-44px"},self.shipRoot)
  self.shipFill = makeScrollFill(self.shipPage)
  self.shipWidgets,self.shipControls={},{}
  self:setupShipBridge()
  self.shipRoot:hide()
  self.tabPanels.ship = self.shipRoot
  
  self:updateTabStyles()

  -- PLAYERS mirrors the ROOM panel height.
  self.playersSection = panel("players")
  styleSafe(self.playersSection, self.styles.panelGlass)

  self.enemyBox = makeConsole(self.playersSection, "ArjUI_EnemyBox", "3%", "3%", "94%", "94%", 9)

  -- CHAT sits above the credit box.
  self.chatSection = panel("chat")
  styleSafe(self.chatSection, self.styles.panelGlass)

  -- Chat tabs
  self.chatTabs = {}
  self.chatPanels = {}
  self.activeChatTab = "all"
  self.chatUnread = {}
  
  local chatTabNames = { "all", "tells", "nchat", "room", "guild", "group" }
  local chatTabLabels = { "ALL", "TELLS", "NCHAT", "ROOM", "GUILD", "GROUP" }
  self.chatTabLabels = {}
  for i, tabName in ipairs(chatTabNames) do self.chatTabLabels[tabName] = chatTabLabels[i] end
  local chatTabW = 16  -- percentage width per tab
  
  for i, tabName in ipairs(chatTabNames) do
    local xPos = string.format("%d%%", 2 + (i-1) * chatTabW)
    local btn = Geyser.Label:new({ name = "ArjUI_ChatTab_" .. tabName, x = xPos, y = 1, width = (chatTabW - 1) .. "%", height = 18 }, self.chatSection)
    btn:echo("<center>" .. chatTabLabels[i] .. "</center>")
    self.chatTabs[tabName] = btn
    
    btn:setClickCallback(function() self:switchChatTab(tabName) end)
    btn:setOnEnter(function() btn:setCursor("PointingHand") end)
    btn:setOnLeave(function() btn:setCursor("Arrow") end)
  end
  
  -- Chat content area
  self.chatContent = Geyser.Container:new({ name = "ArjUI_ChatContent", x = "3%", y = 21, width = "94%", height = "100%-23px" }, self.chatSection)
  
  -- ALL chat panel (default)
  self.chatBox = makeConsole(self.chatContent, "ArjUI_ChatBox", 0, 0, "100%", "100%", 9)
  self.chatPanels.all = self.chatBox
  
  -- TELLS panel
  self.tellsBox = makeConsole(self.chatContent, "ArjUI_TellsBox", 0, 0, "100%", "100%", 9)
  self.tellsBox:hide()
  self.chatPanels.tells = self.tellsBox
  
  -- NCHAT panel
  self.nchatBox = makeConsole(self.chatContent, "ArjUI_NchatBox", 0, 0, "100%", "100%", 9)
  self.nchatBox:hide()
  self.chatPanels.nchat = self.nchatBox
  
  -- ROOM panel (say/yell)
  self.roomBox = makeConsole(self.chatContent, "ArjUI_RoomBox", 0, 0, "100%", "100%", 9)
  self.roomBox:hide()
  self.chatPanels.room = self.roomBox
  
  -- GUILD panel
  self.guildBox = makeConsole(self.chatContent, "ArjUI_GuildBox", 0, 0, "100%", "100%", 9)
  self.guildBox:hide()
  self.chatPanels.guild = self.guildBox
  
  -- GROUP panel
  self.groupChatBox = makeConsole(self.chatContent, "ArjUI_GroupChatBox", 0, 0, "100%", "100%", 9)
  self.groupChatBox:hide()
  self.chatPanels.group = self.groupChatBox
  
  self:updateChatTabStyles()

  -- Credit box (directly under chat panel, same width as right column)
  local creditX = "73.9%"  -- same as rightCol
  local creditW = "26%"   -- same width as rightCol (26%)
  local creditY = "97.5%"
  self.creditBox = Geyser.Label:new({
    name = "ArjUI_CreditBox",
    x = creditX, y = creditY, width = creditW, height = 20
  }, self.main)
  self.creditBox:setStyleSheet([[
    background-color: #0f0e0c;
    border: 1px solid #3c3428;
    border-radius: 3px;
    color: #8a7a5a;
    font-size: 9px;
    qproperty-alignment: 'AlignRight | AlignVCenter';
    padding-right: 8px;
  ]])
  self.creditBox:echo("Arjinius Client v" .. self.VERSION)
  
  -- Hover tooltip (appears above credit box)
  local tooltipY = "94%"
  self.creditTooltip = Geyser.Label:new({
    name = "ArjUI_CreditTooltip",
    x = creditX, y = tooltipY, width = creditW, height = 36
  }, self.main)
  self.creditTooltip:setStyleSheet([[
    background-color: #0f0e0c;
    border: 1px solid #5a4b37;
    border-radius: 3px;
    color: #c0b090;
    font-size: 8px;
    padding: 4px;
  ]])
  self.creditTooltip:echo("<center>A Mudlet client for Duris\nCreated by Arjin / Arjinius</center>")
  self.creditTooltip:hide()
  
  self.creditBox:setOnEnter(function()
    self.creditBox:setStyleSheet([[
      background-color: #14120e;
      border: 1px solid #5a4b37;
      border-radius: 3px;
      color: #d4a855;
      font-size: 9px;
      qproperty-alignment: 'AlignRight | AlignVCenter';
      padding-right: 8px;
    ]])
    self.creditTooltip:show()
    self.creditTooltip:raise()
  end)
  self.creditBox:setOnLeave(function()
    self.creditBox:setStyleSheet([[
      background-color: #0f0e0c;
      border: 1px solid #3c3428;
      border-radius: 3px;
      color: #8a7a5a;
      font-size: 9px;
      qproperty-alignment: 'AlignRight | AlignVCenter';
      padding-right: 8px;
    ]])
    self.creditTooltip:hide()
  end)

  -- BOTTOM BAR (aligned with columns above)
  -- Vitals: under left column (0-16.5%)
  -- Tank: first half under output (16.7%-45.2%)
  -- Target: second half under output (45.4%-73.7%)
  self.myVitalsWrap = panel("vitals")
  styleSafe(self.myVitalsWrap, self.styles.panelGlass)

  -- Vamp healing can exceed max HP. Bound the fill while retaining actual HP in state/text.
  self.hpGauge = Geyser.Gauge:new({ name="ArjUI_HP", x="4%", y="4%", width="92%", height="19%", strict=true }, self.myVitalsWrap)
  self.hpGauge.front:setStyleSheet(self.gaugeStyles.hpFront)
  self.hpGauge.back:setStyleSheet(self.gaugeStyles.hpBack)
  self.hpGauge.text:setStyleSheet(self.gaugeStyles.gaugeText)

  self.mpGauge = Geyser.Gauge:new({ name="ArjUI_MP", x="4%", y="26%", width="92%", height="19%" }, self.myVitalsWrap)
  self.mpGauge.front:setStyleSheet(self.gaugeStyles.mpFront)
  self.mpGauge.back:setStyleSheet(self.gaugeStyles.mpBack)
  self.mpGauge.text:setStyleSheet(self.gaugeStyles.gaugeText)

  self.mvGauge = Geyser.Gauge:new({ name="ArjUI_MV", x="4%", y="48%", width="92%", height="19%" }, self.myVitalsWrap)
  self.mvGauge.front:setStyleSheet(self.gaugeStyles.mvFront)
  self.mvGauge.back:setStyleSheet(self.gaugeStyles.mvBack)
  self.mvGauge.text:setStyleSheet(self.gaugeStyles.gaugeText)

  self.posLabel = Geyser.Label:new({ name="ArjUI_PosLabel", x="4%", y="70%", width="45%", height="26%" }, self.myVitalsWrap)
  styleSafe(self.posLabel, self.styles.pos)
  labelSet(self.posLabel, "STANDING")
  self.prepLabel = makePanel(self.myVitalsWrap, "ArjUI_Prep", "51%", "70%", "45%", "26%", self.styles.pos)

  -- TANK (with gap from vitals) - Name as header, HP gauge, buffs below
  -- Tank: 16.7% to 45.2% (first half under output window)
  self.tankWrap = panel("tank")
  styleSafe(self.tankWrap, self.styles.panelGlass)
  
  -- Keep the owner explicit when this display switches between self and others.
  self.tankNameLabel = Geyser.Label:new({ name="ArjUI_TankName", x="3%", y=0, width="80%", height=16 }, self.tankWrap)
  styleSafe(self.tankNameLabel, self.styles.tankName)
  labelSet(self.tankNameLabel, "---")
  
  self.tankPosLabel = Geyser.Label:new({ name="ArjUI_TankPos", x="85%", y=0, width="12%", height=16 }, self.tankWrap)
  styleSafe(self.tankPosLabel, self.styles.pos)
  
  self.tankHpGauge = Geyser.Gauge:new({ name="ArjUI_TankHP", x="3%", y=18, width="94%", height=16, strict=true }, self.tankWrap)
  self.tankHpGauge.front:setStyleSheet(self.gaugeStyles.hpFront)
  self.tankHpGauge.back:setStyleSheet(self.gaugeStyles.hpBack)
  self.tankHpGauge.text:setStyleSheet("color: #d0d0d0; font-size: 10px; font-weight: bold;")
  
  -- Buffs section under tank
  self.buffsHeader = Geyser.Label:new({ name="ArjUI_BuffsHeader", x="3%", y=36, width="94%", height=14 }, self.tankWrap)
  styleSafe(self.buffsHeader, self.styles.headerAffects)
  labelSet(self.buffsHeader, "✦ BUFFS")
  self.buffsBox = makeConsole(self.tankWrap, "ArjUI_BuffsBox", "3%", 52, "94%", "100%-52px", 8)
  self.buffsBox:enableScrollBar()

  -- TARGET (with gap from tank) - Name as header, HP gauge, debuffs below
  -- Target: 45.5% to 73.7% (aligned with output window right edge)
  self.targetWrap = panel("target")
  styleSafe(self.targetWrap, self.styles.panelGlass)
  
  -- Target position label on left (mirrors tank layout)
  self.targetPosLabel = Geyser.Label:new({ name="ArjUI_TargetPos", x="3%", y=0, width="12%", height=16 }, self.targetWrap)
  styleSafe(self.targetPosLabel, self.styles.pos)
  
  -- Target name as header (to the right of position)
  self.targetNameLabel = Geyser.Label:new({ name="ArjUI_TargetName", x="17%", y=0, width="80%", height=16 }, self.targetWrap)
  styleSafe(self.targetNameLabel, self.styles.targetName)
  labelSet(self.targetNameLabel, "No Target")
  
  self.targetHpGauge = Geyser.Gauge:new({ name="ArjUI_TargetHP", x="3%", y=18, width="94%", height=16, strict=true }, self.targetWrap)
  self.targetHpGauge.front:setStyleSheet(self.gaugeStyles.targetFront)
  self.targetHpGauge.back:setStyleSheet(self.gaugeStyles.targetBack)
  self.targetHpGauge.text:setStyleSheet("color: #d0d0d0; font-size: 10px; font-weight: bold;")
  
  -- Debuffs section under target
  self.debuffsHeader = Geyser.Label:new({ name="ArjUI_DebuffsHeader", x="3%", y=36, width="62%", height=14 }, self.targetWrap)
  styleSafe(self.debuffsHeader, self.styles.headerCombat)
  labelSet(self.debuffsHeader, "☠ DEBUFFS")
  
  -- Damage counter for the current fight (see setupDamageTracker)
  self.damageLabel = Geyser.Label:new({ name="ArjUI_DamageLabel", x="66%", y=36, width="31%", height=14 }, self.targetWrap)
  styleSafe(self.damageLabel, self.styles.headerTarget)
  labelSet(self.damageLabel, "⚔ DMG")
  self.damageLabel:setClickCallback(function() self:reportDamage(false) end)
  self.damageLabel:setOnEnter(function() self.damageLabel:setCursor("PointingHand") end)
  self.damageLabel:setOnLeave(function() self.damageLabel:setCursor("Arrow") end)
  self.debuffsBox = makeConsole(self.targetWrap, "ArjUI_DebuffsBox", "3%", 52, "94%", "100%-52px", 8)
  self.debuffsBox:enableScrollBar()

  -- A reinstall keeps the connection and its entered character.
  local entered=self.initialDataRequested
  self:resetCharacterState()
  self.entryResumed=entered
  self:setupPanelControls()
  self:setupMusicPlayer()
  self:loadLayout()
  for name in pairs(self.panelFontSizes) do self:applyPanelFont(name) end

  local hid
  hid = registerAnonymousEventHandler("sysWindowResizeEvent", function() self:layout() end)
  table.insert(self.eventHandlers, hid)
  -- Trimming the main window's oldest lines renumbers those still to mirror.
  hid = registerAnonymousEventHandler("sysBufferShrinkEvent", function(_, name, removed)
    removed = tonumber(removed) or 0
    if self.console and name == self.console.name then self:outputTrimmed(removed); return end
    if name ~= "main" or not self.mainRow then return end
    if self.mainRow < removed then self:resetMainMirror(); return end
    self.mainRow = self.mainRow - removed
    if self.mainPending then
      self.mainPending.row = self.mainPending.row - removed
      if self.mainPending.row < 0 then self.mainPending = nil end
    end
  end)
  table.insert(self.eventHandlers, hid)

  hid = registerAnonymousEventHandler("sysConnectionEvent", function()
    self:applyBackground()
    self:after(0.2, function() if self and self.applyBackground then self:applyBackground() end end)
  end)
  table.insert(self.eventHandlers, hid)

  hid = registerAnonymousEventHandler("sysAppStyleSheetChange", function()
    self:applyBackground()
    self:after(0.2, function() if self and self.applyBackground then self:applyBackground() end end)
  end)
  table.insert(self.eventHandlers, hid)

  self:layout()

  self:loadCustomCommands()
  self:registerGMCPHandlers()
  self:setupPorted()
  self:renderAll()
  self:renderSpellPreparation()
  self:renderSpells()
  
  -- If GMCP data already exists (reconnecting to existing session), render again after short delay
  self:after(1, function()
    if ArjUI and gmcp and gmcp.Char and gmcp.Char.Vitals then
      ArjUI:renderAll()
    end
  end)
  
  -- Output launch message to the UI console
  if self.console then
    self.console:cecho("\n<gold>══ Arjinius Client v" .. ArjUI.VERSION .. " ══<reset>\n")
    self.console:cecho("<dim_gray>  A Mudlet client for Duris<reset>\n")
    self.console:cecho("<dim_gray>  Created by Arjin / Arjinius<reset>\n")
    self.console:cecho("<gold>═══════════════════════════════<reset>\n\n")
  end
  self:noteUnknownGame()
end

function ArjUI:layout()
  if not self.uiRoot or self.hidden then return end
  local w, h = getMainWindowSize()
  setBorderTop(h)
  
  -- Calculate pixel values from percentages for resize
  local insetX,banner,rootW,rootH,insetBottom=self:workspaceGeometry(w,h)
  
  if self.main and w and h then
    self.main:move(0, 0)
    self.main:resize(w, h)
  end
  self:layoutBackground(w,h)
  self.uiRoot:move(insetX, banner)
  self.uiRoot:resize(rootW, rootH)
  if self.panelsButton then
    local controlsY=math.max(0,banner-24)
    self.panelsButton:move(insetX,controlsY)
    self.resetLayoutButton:move(insetX+80,controlsY)
    self.fontSmallerButton:move(insetX+176,controlsY)
    self.fontLargerButton:move(insetX+180+self.FONT_BUTTON,controlsY)
    self:layoutMusic(insetX,controlsY,rootW)
  end
  self:applyPanelLayout()
  self:refreshPanelContent()
  
  -- Reposition credit box and tooltip on resize (aligned under chat/right column)
  if self.creditBox then
    local creditX = insetX + rootW * 0.739  -- 73.9% of rootW from left edge
    local creditW = rootW * 0.26            -- 26% width (same as rightCol)
    local creditY = h - insetBottom + 3
    self.creditBox:move(creditX, creditY)
    self.creditBox:resize(creditW, 20)
    if self.creditTooltip then
      self.creditTooltip:move(creditX, creditY - 38)
      self.creditTooltip:resize(creditW, 36)
    end
  end

end

-- ============================================================
-- CONTEXT MENUS
-- ============================================================

local function staleRoomMenu(ui, menu)
  return menu and menu.roomList and ui.state[menu.roomList] ~= menu.roomSnapshot
end

function ArjUI:invalidateRoomMenu()
  if staleRoomMenu(self, self.currentMenu) then
    self:disposeWidget(self.currentMenu)
    self.currentMenu = nil
  end
end

function ArjUI:showContextMenu(items, x, y, roomList, title)
  -- Hide any existing menu
  if self.currentMenu then self:disposeWidget(self.currentMenu); self.currentMenu=nil end

  -- If caller didn't pass coordinates, use the actual mouse position
  if not x or not y then
    x, y = getMousePosition()
  end

  -- Clamp so it never spawns off-screen
  local winW, winH = getMainWindowSize()
  local menuW = title and 220 or 160
  local rowH = title and 28 or 22
  local menuH = math.min(math.max(26,winH-4),#items * rowH + 26)  -- Extra space for close button

  x = math.max(0, math.min(x, winW - menuW - 2))
  y = math.max(0, math.min(y, winH - menuH - 2))

  local menu = Geyser.Label:new({
    name = "ArjUI_Menu_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000,9999)),
    x = x, y = y, width = menuW, height = menuH,
  }, self.main)
  if roomList then
    menu.roomList, menu.roomSnapshot = roomList, self.state[roomList]
  end
  menu:setStyleSheet("background-color: #0f0e0c; border: 1px solid #5a4b37; border-radius: 3px;")
  menu:raise()
  if title then
    local heading = Geyser.Label:new({name=menu.name.."_title",x=6,y=1,width=menuW-30,height=20},menu)
    heading:echo(title, "tan")
  end
  
  -- Close button at top
  local closeBtn = Geyser.Label:new({
    name = menu.name .. "_close",
    x = menuW - 20, y = 2, width = 18, height = 18,
  }, menu)
  closeBtn:setStyleSheet("background-color: #1a1610; color: #c05050; font-size: 10px; font-weight: bold; border: 1px solid #5a4b37; border-radius: 2px;")
  closeBtn:echo("<center>X</center>")
  closeBtn:setClickCallback(function()
    self:disposeWidget(menu)
    self.currentMenu = nil
  end)
  closeBtn:setOnEnter(function()
    closeBtn:setStyleSheet("background-color: #c05050; color: #ffffff; font-size: 10px; font-weight: bold; border: 1px solid #5a4b37; border-radius: 2px;")
  end)
  closeBtn:setOnLeave(function()
    closeBtn:setStyleSheet("background-color: #1a1610; color: #c05050; font-size: 10px; font-weight: bold; border: 1px solid #5a4b37; border-radius: 2px;")
  end)

  local entries=Geyser.ScrollBox:new({name=menu.name.."_entries",x=2,y=22,width=menuW-4,height=menuH-24},menu)
  fitScrollFill(makeScrollFill(entries, "#0f0e0c"), entries, #items*rowH-2, 16)
  for i, item in ipairs(items) do
    local btn = Geyser.Label:new({
      name = menu.name .. "_" .. i, x = 0, y = (i-1) * rowH, width = menuW-20, height = rowH-2,
    }, entries)
    btn:setStyleSheet("background-color: transparent; color: #c0b8a0; font-size: 10px; padding-left: 5px;")
    if title then btn:setFontSize(12) end
    btn:echo(item.text)

    btn:setClickCallback(function()
      if staleRoomMenu(self, menu) then return end
      self:disposeWidget(menu)
      self.currentMenu = nil
      -- Package actions share the same menu path as existing game commands.
      if item.callback then item.callback()
      elseif item.cmd and item.cmd:match("^arjui_add_") then
        local category = item.cmd:gsub("^arjui_add_", "")
        self:showAddCommandPopup(category)
      elseif item.cmd and item.cmd:match("^arjui_spell_") then
        local category = item.cmd:gsub("^arjui_spell_", "")
        self:showAddSpellPopup(category)
      elseif item.cmd and item.cmd:match("^arjui_remove_") then
        local category = item.cmd:gsub("^arjui_remove_", "")
        self:showRemoveCommandMenu(category)
      elseif item.cmd and item.cmd:match("^arjui_del_") then
        -- Handle actual deletion: arjui_del_category_index
        local parts = item.cmd:match("^arjui_del_(.+)_(%d+)$")
        if parts then
          local cat, idx = item.cmd:match("^arjui_del_(.+)_(%d+)$")
          idx = tonumber(idx)
          if self.customCommands[cat] and idx and self.customCommands[cat][idx] then
            local removed = table.remove(self.customCommands[cat], idx)
            if not self:saveCustomCommands() then
              table.insert(self.customCommands[cat],idx,removed)
              return
            end
            cecho(string.format("<green>[ArjUI]<reset> Removed '%s'.\n", removed.text))
          end
        end
      elseif item.cmd and item.cmd ~= "" then
        send(item.cmd)
      end
    end)

    btn:setOnEnter(function()
      btn:setStyleSheet("background-color: #1a1610; color: #e0d8c0; font-size: 10px; padding-left: 5px;")
    end)

    btn:setOnLeave(function()
      btn:setStyleSheet("background-color: transparent; color: #c0b8a0; font-size: 10px; padding-left: 5px;")
    end)
  end

  -- Auto-hide after 10 seconds so it can't get stuck
  if not title then
    menu.expiryTimer=self:after(10, function()
      menu.expiryTimer=nil
      if self.currentMenu==menu then self.currentMenu=nil end
      self:disposeWidget(menu)
    end)
  end

  self.currentMenu = menu
end

-- ============================================================
-- CUSTOM COMMANDS - LOAD/SAVE
-- ============================================================

function ArjUI:loadCustomCommands()
  self.customCommands={players={},mobs={},objects={},inventory={},equipment={}}
  local path=self:gameFile("arjui_custom_commands")
  local data=path and self:readProfileJSON(path)
  if data then
    self.customCommands=data
    cecho("<dim_gray>[ArjUI] Custom commands loaded.\n")
  end
end

function ArjUI:saveCustomCommands()
  local path=self:gameFile("arjui_custom_commands")
  if not path then self:note("Select a game with ui game before saving commands."); return false end
  return self:writeProfileJSON(path,self.customCommands,"custom commands")
end

-- ============================================================
-- CUSTOM COMMANDS - ADD POPUP
-- ============================================================

function ArjUI:showAddCommandPopup(category)
  -- Clean up any existing popup
  if self.addCmdPopup then
    self.addCmdPopup:hide()
    self.addCmdPopup = nil
  end
  
  local w, h = getMainWindowSize()
  local popupW, popupH = 280, 140
  local popupX = (w - popupW) / 2
  local popupY = (h - popupH) / 2
  
  -- Main popup container
  local popup = Geyser.Label:new({
    name = "ArjUI_AddCmdPopup_" .. os.time(),
    x = popupX, y = popupY, width = popupW, height = popupH
  }, self.main)
  popup:setStyleSheet("background-color: #0f0e0c; border: 2px solid #8c6e46; border-radius: 4px;")
  popup:raise()
  
  -- Title
  local title = Geyser.Label:new({
    name = popup.name .. "_title",
    x = 0, y = 5, width = popupW, height = 20
  }, popup)
  title:setStyleSheet("background-color: transparent; color: #d4a855; font-size: 11px; font-weight: bold;")
  title:echo("<center>Add " .. category:upper() .. " Command</center>")
  
  -- Label field
  local labelLbl = Geyser.Label:new({
    name = popup.name .. "_labelLbl",
    x = 10, y = 30, width = 50, height = 22
  }, popup)
  labelLbl:setStyleSheet("background-color: transparent; color: #a09080; font-size: 10px;")
  labelLbl:echo("Label:")
  
  local labelInput = Geyser.CommandLine:new({
    name = popup.name .. "_labelInput",
    x = 65, y = 30, width = popupW - 80, height = 22
  }, popup)
  labelInput:setStyleSheet("background-color: #16140f; border: 1px solid #5a4b37; color: #d0d0d8; font-size: 10px;")
  
  -- Command field
  local cmdLbl = Geyser.Label:new({
    name = popup.name .. "_cmdLbl",
    x = 10, y = 58, width = 50, height = 22
  }, popup)
  cmdLbl:setStyleSheet("background-color: transparent; color: #a09080; font-size: 10px;")
  cmdLbl:echo("Command:")
  
  local cmdInput = Geyser.CommandLine:new({
    name = popup.name .. "_cmdInput",
    x = 65, y = 58, width = popupW - 80, height = 22
  }, popup)
  cmdInput:setStyleSheet("background-color: #16140f; border: 1px solid #5a4b37; color: #d0d0d8; font-size: 10px;")
  
  -- Help text
  local helpLbl = Geyser.Label:new({
    name = popup.name .. "_help",
    x = 10, y = 82, width = popupW - 20, height = 16
  }, popup)
  helpLbl:setStyleSheet("background-color: transparent; color: #606060; font-size: 9px;")
  helpLbl:echo("Target name auto-added to command")
  
  -- Save button
  local saveBtn = Geyser.Label:new({
    name = popup.name .. "_save",
    x = 10, y = 102, width = (popupW - 30) / 2, height = 28
  }, popup)
  saveBtn:setStyleSheet("background-color: #1a1610; border: 1px solid #5a4b37; color: #d4a855; font-size: 10px; font-weight: bold; border-radius: 3px;")
  saveBtn:echo("<center>Save</center>")
  saveBtn:setClickCallback(function()
    local label = labelInput:getText()
    local cmd = cmdInput:getText()
    if label and label ~= "" and cmd and cmd ~= "" then
      self.customCommands[category] = self.customCommands[category] or {}
      table.insert(self.customCommands[category], { text = label, cmd = cmd })
      if not self:saveCustomCommands() then
        table.remove(self.customCommands[category])
        return
      end
      cecho(string.format("<green>[ArjUI]<reset> Added '%s' to %s menu.\n", label, category))
      popup:hide()
      self.addCmdPopup = nil
    end
  end)
  
  -- Cancel button
  local cancelBtn = Geyser.Label:new({
    name = popup.name .. "_cancel",
    x = (popupW - 30) / 2 + 20, y = 102, width = (popupW - 30) / 2, height = 28
  }, popup)
  cancelBtn:setStyleSheet("background-color: #1a1610; border: 1px solid #5a4b37; color: #a09080; font-size: 10px; font-weight: bold; border-radius: 3px;")
  cancelBtn:echo("<center>Cancel</center>")
  cancelBtn:setClickCallback(function()
    popup:hide()
    self.addCmdPopup = nil
  end)
  
  self.addCmdPopup = popup
  labelInput:setFocus()
end

-- ============================================================
-- CUSTOM COMMANDS - ADD SPELL POPUP
-- ============================================================

function ArjUI:showAddSpellPopup(category)
  -- Clean up any existing popup
  if self.addCmdPopup then
    self.addCmdPopup:hide()
    self.addCmdPopup = nil
  end
  
  local w, h = getMainWindowSize()
  local popupW, popupH = 280, 140
  local popupX = (w - popupW) / 2
  local popupY = (h - popupH) / 2
  
  -- Main popup container
  local popup = Geyser.Label:new({
    name = "ArjUI_AddSpellPopup_" .. os.time(),
    x = popupX, y = popupY, width = popupW, height = popupH
  }, self.main)
  popup:setStyleSheet("background-color: #0f0e0c; border: 2px solid #8c6e46; border-radius: 4px;")
  popup:raise()
  
  -- Title
  local title = Geyser.Label:new({
    name = popup.name .. "_title",
    x = 0, y = 5, width = popupW, height = 20
  }, popup)
  title:setStyleSheet("background-color: transparent; color: #d4a855; font-size: 11px; font-weight: bold;")
  title:echo("<center>Add Spell to " .. category:upper() .. "</center>")
  
  -- Label field
  local labelLbl = Geyser.Label:new({
    name = popup.name .. "_labelLbl",
    x = 10, y = 30, width = 50, height = 22
  }, popup)
  labelLbl:setStyleSheet("background-color: transparent; color: #a09080; font-size: 10px;")
  labelLbl:echo("Label:")
  
  local labelInput = Geyser.CommandLine:new({
    name = popup.name .. "_labelInput",
    x = 65, y = 30, width = popupW - 80, height = 22
  }, popup)
  labelInput:setStyleSheet("background-color: #16140f; border: 1px solid #5a4b37; color: #d0d0d8; font-size: 10px;")
  
  -- Spell name field
  local spellLbl = Geyser.Label:new({
    name = popup.name .. "_spellLbl",
    x = 10, y = 58, width = 50, height = 22
  }, popup)
  spellLbl:setStyleSheet("background-color: transparent; color: #a09080; font-size: 10px;")
  spellLbl:echo("Spell:")
  
  local spellInput = Geyser.CommandLine:new({
    name = popup.name .. "_spellInput",
    x = 65, y = 58, width = popupW - 80, height = 22
  }, popup)
  spellInput:setStyleSheet("background-color: #16140f; border: 1px solid #5a4b37; color: #d0d0d8; font-size: 10px;")
  
  -- Help text
  local helpLbl = Geyser.Label:new({
    name = popup.name .. "_help",
    x = 10, y = 82, width = popupW - 20, height = 16
  }, popup)
  helpLbl:setStyleSheet("background-color: transparent; color: #606060; font-size: 9px;")
  helpLbl:echo("Sends: cast 'spell name' target")
  
  -- Save button
  local saveBtn = Geyser.Label:new({
    name = popup.name .. "_save",
    x = 10, y = 102, width = (popupW - 30) / 2, height = 28
  }, popup)
  saveBtn:setStyleSheet("background-color: #1a1610; border: 1px solid #5a4b37; color: #d4a855; font-size: 10px; font-weight: bold; border-radius: 3px;")
  saveBtn:echo("<center>Save</center>")
  saveBtn:setClickCallback(function()
    local label = labelInput:getText()
    local spell = spellInput:getText()
    if label and label ~= "" and spell and spell ~= "" then
      self.customCommands[category] = self.customCommands[category] or {}
      -- Store with spell flag so we know to format it specially
      table.insert(self.customCommands[category], { text = label, cmd = spell, isSpell = true })
      if not self:saveCustomCommands() then
        table.remove(self.customCommands[category])
        return
      end
      cecho(string.format("<green>[ArjUI]<reset> Added spell '%s' to %s menu.\n", label, category))
      popup:hide()
      self.addCmdPopup = nil
    end
  end)
  
  -- Cancel button
  local cancelBtn = Geyser.Label:new({
    name = popup.name .. "_cancel",
    x = (popupW - 30) / 2 + 20, y = 102, width = (popupW - 30) / 2, height = 28
  }, popup)
  cancelBtn:setStyleSheet("background-color: #1a1610; border: 1px solid #5a4b37; color: #a09080; font-size: 10px; font-weight: bold; border-radius: 3px;")
  cancelBtn:echo("<center>Cancel</center>")
  cancelBtn:setClickCallback(function()
    popup:hide()
    self.addCmdPopup = nil
  end)
  
  self.addCmdPopup = popup
  labelInput:setFocus()
end

-- ============================================================
-- CUSTOM COMMANDS - REMOVE FROM MENU
-- ============================================================

function ArjUI:showRemoveCommandMenu(category)
  local commands = self.customCommands[category] or {}
  if #commands == 0 then
    cecho("<yellow>[ArjUI]<reset> No custom commands to remove.\n")
    return
  end
  
  local items = {}
  for i, cmd in ipairs(commands) do
    table.insert(items, {
      text = "✕ " .. cmd.text,
      cmd = "arjui_del_" .. category .. "_" .. i
    })
  end
  table.insert(items, { text = "───────────", cmd = "" })
  table.insert(items, { text = "Cancel", cmd = "" })
  
  self:showContextMenu(items)
end

-- ============================================================
-- CONTEXT MENU WITH CUSTOM COMMANDS
-- ============================================================

function ArjUI:getContextMenuItems(category, target, roomTarget)
  local items = {}
  
  -- Default commands based on category
  if category == "players" then
    -- Nil retains name targeting for older snapshots and GROUP panel menus.
    -- False means the current server explicitly supplied no usable selector.
    if roomTarget == nil then roomTarget = target end
    if roomTarget then
      items = {
        { text = "Look", cmd = "look " .. roomTarget },
        { text = "Assist", cmd = "assist " .. roomTarget },
        { text = "Follow", cmd = "follow " .. roomTarget },
        { text = "Rescue", cmd = "rescue " .. roomTarget },
      }
    end
    -- Consent scans connected player names. Custom actions retain their name argument.
    if target then items[#items + 1] = { text = "Consent", cmd = "consent " .. target } end
    if roomTarget then items[#items + 1] = { text = "Group", cmd = "group " .. roomTarget } end
  elseif category == "mobs" then
    items = {
      { text = "Look", cmd = "look " .. target },
      { text = "Consider", cmd = "consider " .. target },
      { text = "Kill", cmd = "kill " .. target },
    }
  elseif category == "objects" then
    items = {
      { text = "Examine", cmd = "examine " .. target },
      { text = "Get", cmd = "get " .. target },
    }
  elseif category == "inventory" then
    items = {
      { text = "Examine", cmd = "examine " .. target },
      { text = "Drop", cmd = "drop " .. target },
      { text = "Wear", cmd = "wear " .. target },
      { text = "Wield", cmd = "wield " .. target },
      { text = "Hold", cmd = "hold " .. target },
    }
  elseif category == "equipment" then
    items = {
      { text = "Examine", cmd = "examine " .. target },
      { text = "Remove", cmd = "remove " .. target },
    }
  end
  
  -- A viewer-relative label cannot address a global player or custom command.
  if not target then return items end

  -- Add custom commands (regular commands first, then spells)
  local customCmds = self.customCommands[category] or {}
  local hasRegular = false
  local hasSpells = false
  
  -- First pass: add regular commands
  for _, cmd in ipairs(customCmds) do
    if not cmd.isSpell then
      hasRegular = true
      local finalCmd = cmd.cmd .. " " .. target
      table.insert(items, { text = cmd.text, cmd = finalCmd })
    end
  end
  
  -- Second pass: add spells with separator if we have both
  for _, cmd in ipairs(customCmds) do
    if cmd.isSpell then
      if not hasSpells and hasRegular then
        -- Add separator before first spell if we had regular commands
        table.insert(items, { text = "───────────", cmd = "" })
      end
      hasSpells = true
      local finalCmd = "cast '" .. cmd.cmd .. "' " .. target
      table.insert(items, { text = "✨ " .. cmd.text, cmd = finalCmd })
    end
  end
  
  -- Add/Remove options
  table.insert(items, { text = "───────────", cmd = "" })
  table.insert(items, { text = "➕ Add Command", cmd = "arjui_add_" .. category })
  table.insert(items, { text = "✨ Add Spell", cmd = "arjui_spell_" .. category })
  if #(self.customCommands[category] or {}) > 0 then
    table.insert(items, { text = "➖ Remove Command", cmd = "arjui_remove_" .. category })
  end
  
  return items
end

-- ============================================================
-- PRIVATE MESSAGING SYSTEM
-- ============================================================

function ArjUI:openPrivateChat(playerName)
  local name=playerName:lower()
  local displayName=name:sub(1,1):upper()..name:sub(2)
  local id="tell:"..name
  local chat=self.privateChats[name] or {history={},unread=0}
  self.privateChats[name]=chat
  if not chat.window then
    local w,h=math.max(1,self.uiRoot:get_width()),math.max(1,self.uiRoot:get_height())
    local content=self:createPanel({id=id,title=displayName,private=true,
      home={math.max(0,1-320/w),math.max(0,1-240/h),math.min(1,300/w),math.min(1,220/h)},
      minimum={260,160}})
    chat.window=self.panels[id].frame
    chat.historyBox=makeConsole(content,"ArjUI_PrivateChat_"..name.."_history",0,0,"100%","100%-30px",self:panelFont("PRIVATE TELLS"))
    chat.inputBox=Geyser.CommandLine:new({name="ArjUI_PrivateChat_"..name.."_input",
      x=0,y="100%-26px",width="100%-60px",height=24},content)
    chat.inputBox:setStyleSheet(self.styles.inputBar)
    local function submit(msg)
      if self.privateChats[name]==chat and not self:atAccountMenu() and msg and msg~="" then
        send("tell "..name.." "..msg); chat.inputBox:clear()
      end
    end
    chat.inputBox:setAction(submit)
    chat.sendButton=makePanel(content,"ArjUI_PrivateChat_"..name.."_send","100%-55px","100%-26px",55,24,self.styles.header)
    chat.sendButton:echo("Send")
    chat.sendButton:setClickCallback(function() submit(chat.inputBox:getText()) end)
    chat.displayName=displayName
    for _,msg in ipairs(chat.history) do self:displayPrivateMessage(name,msg.sender,msg.text,msg.outgoing,msg.snapshots,msg.time) end
  end
  self:panelAction(id,"show")
  self:addTellContact(displayName)
  self:renderTellContacts()
end

function ArjUI:addPrivateChatMessage(playerName, sender, text, outgoing, snapshots)
  local name = playerName:lower()
  
  -- Initialize if needed
  self.privateChats[name] = self.privateChats[name] or { history = {}, unread = 0 }
  
  -- Add to history
  table.insert(self.privateChats[name].history, {
    sender = sender,
    text = text,
    outgoing = outgoing,
    snapshots = snapshots,
    time = os.date("%H:%M")
  })
  
  -- Keep history reasonable (last 100 messages)
  while #self.privateChats[name].history > 100 do
    table.remove(self.privateChats[name].history, 1)
  end
  
  -- Check if window exists and is visible using our visible flag
  local windowOpen = self.privateChats[name].window and self.privateChats[name].visible
  
  -- Retained consoles keep receiving data while hidden/minimized.
  if self.privateChats[name].historyBox then self:displayPrivateMessage(name, sender, text, outgoing, snapshots) end
  if windowOpen then
    -- Window is open, so mark as read
    self.privateChats[name].unread = 0
  else
    -- Window not open or not visible, increment unread for incoming messages only
    if not outgoing then
      self.privateChats[name].unread = (self.privateChats[name].unread or 0) + 1
      self:renderTellContacts()
    end
  end
end

function ArjUI:displayPrivateMessage(playerName, sender, text, outgoing, snapshots, stamp)
  local name = playerName:lower()
  local chat = self.privateChats[name]
  if not chat or not chat.historyBox then return end
  
  local prefix=string.format("<dim_gray>[%s] %s<reset>: ",stamp or os.date("%H:%M"),
    outgoing and "<medium_orchid>You" or "<gold>"..sender)
  self:displayChannelMessage(chat.historyBox,snapshots or {},prefix,text)
end

function ArjUI:addTellContact(playerName)
  local displayName = playerName:sub(1,1):upper() .. playerName:sub(2):lower()
  
  -- Check if already in contacts
  for _, contact in ipairs(self.tellContacts) do
    if contact:lower() == displayName:lower() then
      return
    end
  end
  
  -- Add to front of list (most recent first)
  table.insert(self.tellContacts, 1, displayName)
  
  -- Keep list reasonable
  while #self.tellContacts > 20 do
    table.remove(self.tellContacts)
  end
  
  self:renderTellContacts()
end

function ArjUI:handleIncomingTell(sender, text, snapshots)
  self:playSound("tell")
  local name = sender:lower()
  local displayName = sender:sub(1,1):upper() .. sender:sub(2):lower()
  
  -- Add to contacts
  self:addTellContact(displayName)
  
  -- Add message to history (this handles unread count internally)
  self:addPrivateChatMessage(name, displayName, text, false, snapshots)
end

function ArjUI:renderTellContacts()
  if not self.tellsBox then return end
  self:updateChatTabStyles()
  
  self.tellsBox:clear()
  
  if #self.tellContacts == 0 then
    self.tellsBox:cecho("<dim_gray>No recent conversations.\n")
    self.tellsBox:cecho("<dim_gray>Tells will appear here.\n")
    return
  end
  
  self.tellsBox:cecho("<dim_gray>── Recent Conversations ──\n\n")
  
  for _, contact in ipairs(self.tellContacts) do
    local name = contact:lower()
    local unread = 0
    if self.privateChats[name] then
      unread = self.privateChats[name].unread or 0
    end
    
    local displayText
    if unread > 0 then
      displayText = string.format("<gold>%s<reset> <red>(%d new)<reset>\n", contact, unread)
    else
      displayText = string.format("<medium_orchid>%s<reset>\n", contact)
    end
    
    self.tellsBox:cechoLink(displayText, function()
      self:openPrivateChat(contact)
    end, "Click to open chat with " .. contact, true)
  end
end

-- ============================================================
-- DIAGNOSTICS (ui debug)
-- ============================================================

-- GMCP packages the client uses, in report order. Arrival times are recorded
-- by one lightweight handler per package (registerDebugHandlers).
ArjUI.DEBUG_GMCP = {
  "Char.Status", "Char.Vitals", "Char.Affects", "Char.SpellPreparation", "Char.Items.List",
  "Room.Info", "Room.Map", "Group.Status", "Comm.Channel", "Combat.Update",
  "Quest.Status", "Ship.Info", "Ship.Contacts",
  "Duris.Capabilities", "Duris.Session", "Duris.Time", "Duris.Combat",
}

function ArjUI:registerDebugHandlers()
  self.gmcpSeen = self.gmcpSeen or {}
  for _, pkg in ipairs(self.DEBUG_GMCP) do
    local name = pkg
    table.insert(self.eventHandlers, registerAnonymousEventHandler("gmcp." .. name, function()
      if ArjUI and ArjUI.gmcpSeen then ArjUI.gmcpSeen[name] = getEpoch() end
    end))
  end
end

local function countOf(t)
  local n = 0
  if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
  return n
end

local function gmcpValue(path)
  local node = gmcp
  for part in path:gmatch("[^.]+") do
    if type(node) ~= "table" then return nil end
    node = node[part]
  end
  return node
end

-- Plain-text lines describing the client, for bug reports. Every probe is
-- guarded so a missing API on an older Mudlet degrades to "unknown".
function ArjUI:debugReportLines()
  local lines = {}
  local function add(fmt, ...) lines[#lines + 1] = string.format(fmt, ...) end
  local function try(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
  end

  add("Package: Arjinius Client %s", tostring(self.VERSION))
  local mudlet = try(getMudletVersion, "string")
  local os_name, os_version = try(getOS)
  add("Mudlet: %s on %s %s", tostring(mudlet or "unknown"), tostring(os_name or "unknown"), tostring(os_version or ""))
  add("Profile: %s", tostring(try(getProfileName) or "unknown"))
  local mw, mh = try(getMainWindowSize)
  add("Window: %sx%s; UI %s%s", tostring(mw or "?"), tostring(mh or "?"),
    self.hidden and "hidden (ui off)" or "shown",
    self.maximizedPanel and ("; maximized " .. self.maximizedPanel) or "")
  add("%s", self:gameStatus())
  add("Damage source: %s", self:damageSourceLabel())
  local host, port, connected = try(getConnectionInfo)
  add("Connection: %s:%s %s", tostring(host or "?"), tostring(port or "?"),
    connected and "connected" or "not connected")
  local gmcpOn = try(getConfig, "enableGMCP")
  add("GMCP setting: %s", gmcpOn == nil and "unknown" or (gmcpOn and "on" or "OFF"))

  local session = self.session
  add("Session: %s", session and tostring(session.state) or "none (older server or not in game)")
  local active = {}
  for name in pairs(self.protocolActive or {}) do active[#active + 1] = name end
  table.sort(active)
  add("Server capabilities: %s", #active > 0 and table.concat(active, ", ") or "none reported")
  add("Initial data requested: %s", tostring(self.initialDataRequested))
  add("Room: %s", self:roomDetails() ~= "" and self:roomDetails() or "none")

  add("GMCP received (age in seconds):")
  local now = try(getEpoch) or 0
  for _, pkg in ipairs(self.DEBUG_GMCP) do
    local seen = self.gmcpSeen and self.gmcpSeen[pkg]
    local value = gmcpValue(pkg)
    local detail
    if seen then detail = string.format("%.0fs ago", math.max(0, now - seen))
    elseif value ~= nil then detail = "present (before this load)"
    else detail = "never" end
    if pkg == "Char.Affects" and type(value) == "table" then detail = detail .. ", " .. countOf(value) .. " entries" end
    add("  %-22s %s", pkg, detail)
  end

  local timers = countOf(self.timers) + (self.mirrorTimer and 1 or 0) + (self.scanTimer and 1 or 0)
  add("ArjUI resources: %d handlers, %d timers, %d triggers, %d aliases, %d keys",
    countOf(self.eventHandlers), timers, countOf(self.runtimeTriggers) + countOf(self.portTriggers)
      + countOf(self.captureTriggerIds) + countOf(self.captureTriggers) + (self.routeAllTriggerId and 1 or 0),
    countOf(self.portAliases) + (self.uiOnAlias and 1 or 0) + (self.uiOffAlias and 1 or 0) + (self.debugAlias and 1 or 0),
    countOf(self.portKeys) + countOf(self.outputKeys))
  if ArjMapper then
    add("ArjMapper: %s, %d handlers", ArjMapper.state and (ArjMapper.state.enabled and "on" or "off") or "not started",
      countOf(ArjMapper.handlers))
  end
  if ArjAuto then
    add("ArjAuto: %d triggers, %d aliases, %d keys, %d timers", countOf(ArjAuto.triggers), countOf(ArjAuto.aliases),
      countOf(ArjAuto.keys), countOf(ArjAuto.timers))
  end
  if self.sound then
    local on = {}
    for _, c in ipairs(self.SOUND_CHANNELS) do if self.sound.channels[c.key] then on[#on + 1] = c.key end end
    add("Sound: %s, volume %d, channels %s", self.sound.enabled and "on" or "off", self.sound.volume,
      #on > 0 and table.concat(on, " ") or "none")
  end
  if self.music then
    add("Music: %s, %d tracks, volume %d, shuffle %s, player %s", self.musicState or "stopped", #(self.musicTracks or {}),
      self.music.volume, self.music.shuffle and "on" or "off", self.music.show and "shown" or "hidden")
  end
  local art = self.artwork or {}
  add("Artwork: frame %s, backdrop %s", art.frame and "found" or "MISSING", art.scene and "found" or "MISSING")
  return lines
end

function ArjUI:showDebugReport()
  if not self.console then return end
  self:mirrorMain()
  self:flushSurfaceOutput()
  self.console:cecho("\n<gold>══ Arjinius Client diagnostics ══<reset>\n")
  for _, line in ipairs(self:debugReportLines()) do
    self.console:echo(line .. "\n")
  end
  self.console:cecho("<dim_gray>Copy these lines into a bug report (select, right-click, Copy).<reset>\n")
  self.console:cecho("<gold>══════════════════════════════<reset>\n\n")
end

-- ============================================================
-- GMCP HANDLERS
-- ============================================================

function ArjUI:registerGMCPHandlers()
  local h
  self:registerDebugHandlers()
  for event,method in pairs({["Duris.Time"]="onDurisTime",["Duris.Session"]="onDurisSession",
      ["Duris.Combat"]="onDurisCombat",["Char.Items.List"]="onOwnerItems"}) do
    local callback=method
    h=registerAnonymousEventHandler("gmcp."..event,function() self[callback](self) end)
    table.insert(self.eventHandlers,h)
  end
  
  h = registerAnonymousEventHandler("gmcp.Duris.Capabilities", function() self:onDurisCapabilities() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Char.SpellPreparation", function() self:onSpellPreparation() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Char.Vitals", function() self:onCharVitals() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Room.Info", function() self:onRoomInfo() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Combat.Update", function() self:onCombatUpdate() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Group.Status", function() self:onGroupStatus() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Comm.Channel", function() self:onCommChannel() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Char.Affects", function() self:onCharAffects() end)
  table.insert(self.eventHandlers, h)
  -- Ship.Info / Ship.Contacts: periodic while on a ship bridge
  h = registerAnonymousEventHandler("gmcp.Ship.Info", function() self:onShipInfo() end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("gmcp.Ship.Contacts", function() self:onShipContacts() end)
  table.insert(self.eventHandlers, h)
  
  -- Char.Status: sent once on character entry and on level change (self only)
  h = registerAnonymousEventHandler("gmcp.Char.Status", function() self:onCharStatus() end)
  table.insert(self.eventHandlers, h)
  -- Quest.Status: bartender quest state (login, accept, progress, complete)
  h = registerAnonymousEventHandler("gmcp.Quest.Status", function() self:onQuestStatus() end)
  table.insert(self.eventHandlers, h)
  
  -- Prompt-based refresh for immediate updates
  h = registerAnonymousEventHandler("sysDataSendRequest", function(_, command)
    -- Any answer to the roster can start an entry. With game data switched
    -- off, later commands follow before the identity snapshot confirms it.
    if self.rustRoster and trim(command)~="" then self.rosterSelection=true end
    -- Prefer visible output once another command is sent, including a manual
    -- time request while the automatic reply is missing or still in flight.
    self.timeQuerySilent = false
    -- Mudlet echoes the command to the main window just before this event.
    self:mirrorMain(nil, command)
    self:watchSpellCommand(command)
    self:watchCastCommand(command)
    if self.timeQueryTimer and tostring(command):lower():match("^%s*time%s*$") then
      killTimer(self.timeQueryTimer)
      self.timers[self.timeQueryTimer] = nil
      self.timeQueryTimer = nil
    end
    -- Refresh combat displays on every command sent
    self:renderTarget()
    self:renderTank()
  end)
  table.insert(self.eventHandlers, h)
  
  h = registerAnonymousEventHandler("sysProtocolEnabled", function(_, protocol)
    if protocol=="GMCP" then
      -- A package installed while the socket was opening may have attempted
      -- to advertise before Telnet actually enabled GMCP.
      self:clearGMCPNegotiation(true)
      self:enableGMCP()
    end
  end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("sysConnectionEvent", function()
    if self:resolveGame() then self:changeWorld() end
    self:endSession()
    self:noteUnknownGame()
  end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("sysProtocolDisabled", function(_, protocol)
    if protocol=="GMCP" then
      self:flushSurfaceOutput()
      if self.state.roomNum == 0 then self.state.roomNum = nil end
      self:clearGMCPNegotiation(true)
      self:setSpellPreparation(nil)
      self.damage.gmcpAvailable,self.damage.source=false,nil
      self.damage.incomplete=true
      self.state.tnl, self.state.xpProgress = nil, nil
      self:resetExpTracker()
      self:renderTNLBar()
      if self.activeTab == "stats" then self:renderStats() end
      self:retireProtocolActions()
      self:renderInventory(); self:renderEq(); self:renderDamage()
    end
  end)
  table.insert(self.eventHandlers, h)
  h = registerAnonymousEventHandler("sysDisconnectionEvent", function()
    self:clearGMCPNegotiation()
    self:endSession()
  end)
  table.insert(self.eventHandlers, h)
  -- Installing into an already negotiated session must advertise the package too.
  if getConnectionInfo and select(3, getConnectionInfo()) and gmcp then self:enableGMCP() end

  -- Detect character login and render UI.
  -- Primary signal: first gmcp.Char.Status after connect (server sends it once on
  -- character entry, independent of prompt settings). Fallback: default prompt shape.
  self:addRuntimeTrigger("^.*$", function()
    local text=matches[1] or line
    if self.timeQuerySilent=="est" then
      self.timeQuerySilent=false
      if text:match("^%s+%a%a%a %a%a%a +%d+ %d%d:%d%d:%d%d %d%d%d%d %(EST%)$") then deleteLine() end
    end
    self:captureSpellLine(text)
  end)
  self.loginTrigger = self:addRuntimeTrigger("^< \\d+h/\\d+H \\d+v/\\d+V Pos:", function()
    if ArjUI then ArjUI:onLoginDetected() end
  end)
  
  
  -- Room refresh triggers disabled - GMCP Room.Info handles this automatically
  -- self.dropTrigger = self:addRuntimeTrigger("^(You drop|.+ drops) ", function()
  --   self:after(0.3, function() if ArjUI then send("look", false) end end)
  -- end)
  -- self.getTrigger = self:addRuntimeTrigger("^(You get|You pick up|.+ gets) ", function()
  --   self:after(0.3, function() if ArjUI then send("look", false) end end)
  -- end)
  
  -- Trigger to detect when a mob dies (clears target and resets tank bar to self)
  self.deathTrigger = self:addRuntimeTrigger("^.+ is dead! R\\.I\\.P\\.$", function()
    if ArjUI.combatRevision then return end
    -- Clear target
    ArjUI.state.target,ArjUI.state.exactEnemy = nil,nil
    ArjUI.state.targetHpPct = 100
    ArjUI.state.targetCond = nil
    ArjUI.state.targetPos = nil
    ArjUI.state.targetBleeding = false
    -- Reset tank bar to self (combat ended)
    ArjUI.state.iAmTank = true
    ArjUI.state.assistTarget = nil
    ArjUI.state.tank = nil
    ArjUI.state.tankCond = nil
    ArjUI.state.tankHpPct = nil
    ArjUI:renderTarget()
    ArjUI:renderTank()
  end)
  
  -- Trigger to detect flee (clears target and resets tank bar to self)
  self.fleeTrigger = self:addRuntimeTrigger("^You flee ", function()
    if ArjUI.combatRevision then return end
    -- Clear target
    ArjUI.state.target,ArjUI.state.exactEnemy = nil,nil
    ArjUI.state.targetHpPct = 100
    ArjUI.state.targetCond = nil
    ArjUI.state.targetPos = nil
    ArjUI.state.targetBleeding = false
    -- Reset tank bar to self (combat ended for us)
    ArjUI.state.iAmTank = true
    ArjUI.state.assistTarget = nil
    ArjUI.state.tank = nil
    ArjUI.state.tankCond = nil
    ArjUI.state.tankHpPct = nil
    ArjUI:renderTarget()
    ArjUI:renderTank()
  end)
  
  -- The server menu follows this border immediately; mentions in chat or room
  -- descriptions must not discard character state or pending actions.
  self.playerDeathTrigger = self:addRuntimeTrigger("^.*$", function()
    if self.session then return end
    local text = matches[1]
    if self.game=="newduris" then
      if text:match("^Account: %S+$") then
        self.rosterHeader=0
      elseif self.rosterHeader then
        if text=="Characters:" then
          self:endSession()
          self.rustRoster=true
        elseif self.rosterHeader<3 and (text=="" or text:match(" ends on %d%d%d%d%-%d%d%-%d%d %(UTC%)%.$")
            or text:match(" has ended; .+ opens soon%.") or text:match(" has ended%. Entering the game waits")) then
          self.rosterHeader=self.rosterHeader+1
        else self.rosterHeader=nil end
      end
      return
    end
    local precededByBorder = self.accountMenuBorder
    self.accountMenuBorder = text == "/" .. string.rep("=", 43) .. "\\"
    if self.initialDataRequested and precededByBorder
        and text:match("^|         %S+'s ACCOUNT MENU          |$") then
      self:endSession()
    end
  end)
  
  -- Assist changes the tank display; the player's own vitals stay independent.
  self.assistTrigger = self:addRuntimeTrigger("^You are now assisting (.+)\\.$", function()
    if ArjUI.combatRevision then return end
    local assistName = matches[2]
    if assistName and assistName ~= "" then
      ArjUI.state.assistTarget = assistName
      ArjUI.state.iAmTank = false
      ArjUI:updateAssistTarget()
      ArjUI:renderTank()
    end
  end)
  
  -- Trigger to detect stop assisting
  self.stopAssistTrigger = self:addRuntimeTrigger("^You are no longer assisting ", function()
    if ArjUI.combatRevision then return end
    ArjUI.state.assistTarget = nil
    ArjUI.state.iAmTank = true
    ArjUI:renderTank()
  end)
  
  -- Time of day triggers (automatic announcements)
  self.timeDayTrigger = self:addRuntimeTrigger("^The day has begun\\.$", function()
    if (ArjUI.protocolActive or {})["Duris.Time"] then return end
    ArjUI.state.timeOfDay = "day"
    ArjUI:renderTime()
  end)
  self.timeNightTrigger = self:addRuntimeTrigger("^The night has begun\\.$", function()
    if (ArjUI.protocolActive or {})["Duris.Time"] then return end
    ArjUI.state.timeOfDay = "night"
    ArjUI:renderTime()
  end)
  self.timeDawnTrigger = self:addRuntimeTrigger("^(?:The first hint of daylight can be seen on the northern horizon\\.|The first rays of sunlight signal that day is approaching\\.|The sun rises over the northern horizon\\.)$", function()
    if (ArjUI.protocolActive or {})["Duris.Time"] then return end
    ArjUI.state.timeOfDay = "dawn"
    ArjUI:renderTime()
  end)
  self.timeDuskTrigger = self:addRuntimeTrigger("^(?:The sun starts to set in the south\\.|Shadows stretch across the land as the sun limps towards the horizon\\.|The sun vanishes behind the southern horizon\\.)$", function()
    if (ArjUI.protocolActive or {})["Duris.Time"] then return end
    ArjUI.state.timeOfDay = "dusk"
    ArjUI:renderTime()
  end)
  
  -- Parse 'time' command output: "It is 9pm, on the Day of the Deception"
  -- Gag the output if it was from our silent auto-query
  self.timeCommandTrigger = self:addRuntimeTrigger("^It is (\\d+)(am|pm)", function()
    if (ArjUI.protocolActive or {})["Duris.Time"] then return end
    local hour = tonumber(matches[2])
    local ampm = matches[3]
    -- Convert to 24h for easier day/night detection
    if ampm == "pm" and hour ~= 12 then hour = hour + 12 end
    if ampm == "am" and hour == 12 then hour = 0 end
    -- Match the server's astral_clock_setMapModifiers() phase transitions.
    if hour >= 4 and hour < 9 then
      ArjUI.state.timeOfDay = "dawn"
    elseif hour >= 9 and hour < 16 then
      ArjUI.state.timeOfDay = "day"
    elseif hour >= 16 and hour < 19 then
      ArjUI.state.timeOfDay = "dusk"
    else
      ArjUI.state.timeOfDay = "night"
    end
    ArjUI:renderTime()
    -- Gag only while the bounded login query is pending.
    if ArjUI.timeQuerySilent then
      deleteLine()
    end
  end)
  
  -- Gag the additional time output lines when silent
  self.timeGagTrigger1 = self:addRuntimeTrigger("^The \\d+.. Day of the ", function()
    if ArjUI.timeQuerySilent then deleteLine() end
  end)
  self.timeGagTrigger2 = self:addRuntimeTrigger("^Time elapsed since boot-up:", function()
    if ArjUI.timeQuerySilent then deleteLine() end
  end)
  self.timeGagTrigger3 = self:addRuntimeTrigger("^Current time is:", function()
    if ArjUI.timeQuerySilent then deleteLine() end
    -- The Rust reply has one additional, indented EST line.
    ArjUI.timeQuerySilent = ArjUI.timeQuerySilent and ArjUI.game=="newduris" and "est" or false
  end)
  
  -- Rust can omit either role or its posture. Parse optional fields in Lua
  -- so Mudlet 4.x receives only a complete prompt from its regex engine.
  local function role(part,prefix)
    if not part then return end
    local who,cond=part:match("^(.-) "..prefix.."C:%s*(.+)$")
    if not who then return end
    local name,pos=who:match("^(.-) "..prefix.."P:%s*(%w+)%s*$")
    return trim(name or who),pos,trim(cond)
  end
  self:addRuntimeTrigger("^<[^>]*>\\s*$", function()
    if self.game~="newduris" or self.combatRevision or self:atAccountMenu() then return end
    local body=(matches[1] or ""):match("^<(.-)>%s*$")
    if not body then return end
    local s=self.state
    local tank,pos,cond=role(body:match(" T: (.-) E: ") or body:match(" T: (.*)$"),"T")
    if tank then
      s.assistTarget=nil
      self:setTankInfo({name=tank,position=pos,condition=cond},true)
      self:renderTank()
    end
    local enemy,enemyPos,enemyCond=role(body:match(" E: (.*)$"),"E")
    if enemy then
      s.target,s.targetPos,s.targetCond=enemy,enemyPos,enemyCond
      if s.exactEnemy~=enemy then
        s.exactEnemy=nil
        s.targetHpPct=self:conditionToPercent(enemyCond)
        s.promptEnemy=true
      end
      self:renderTarget()
    elseif body:match("^%s*$") and s.promptEnemy and not s.fighting then
      s.target,s.targetCond,s.targetPos,s.promptEnemy=nil,nil,nil,nil
      s.targetHpPct,s.targetBleeding=100,false
      self:endFight()
      self:renderTarget()
    end
  end)
  -- Trigger to parse combat prompt line for tank, target, and positions
  -- Format: < T: Seveiwyn TP: sta TC: excellent E: wolf EP: sta EC: small wounds>
  self.combatPromptTrigger = self:addRuntimeTrigger("^< T: (.+?) TP: (\\w+) TC: (.+?) E: (.+?) EP: (\\w+) EC: ([^>]+)>", function()
    if ArjUI.combatRevision or self.game=="newduris" or self:atAccountMenu() then return end
    local tankName = matches[2]:gsub("%s+$", "")  -- trim trailing space
    local tankPos = matches[3]
    local tankCond = matches[4]:gsub("%s+$", "")  -- trim trailing space
    local enemyName = matches[5]:gsub("%s+$", "")
    local enemyPos = matches[6]
    local enemyCond = matches[7]:gsub("%s+$", "")
    
    -- Combat roles supersede a previous manual assist selection.
    ArjUI.state.assistTarget = nil
    ArjUI:setTankInfo({name=tankName, position=tankPos, condition=tankCond}, true)
    ArjUI:renderTank()
    
    -- Update target info (E: is the enemy)
    if enemyName and enemyName ~= "" then
      ArjUI.state.target = enemyName
      ArjUI.state.targetPos = enemyPos
      ArjUI.state.targetCond = enemyCond
      ArjUI.state.targetHpPct = ArjUI:conditionToPercent(enemyCond)
      ArjUI:renderTarget()
    end
  end)
end

-- Called once per character login (from Char.Status or the prompt fallback)
function ArjUI:onLoginDetected()
  if self:atAccountMenu() then return end
  if self.initialDataRequested then return end
  self.initialDataRequested = true
  if self.game and ArjAuto and not self.entryResumed then
    for _,cmd in ipairs(ArjAuto.loginCommands or {}) do self:sendSilent(cmd) end
  end
  self.entryResumed=nil
  -- Render after short delay to allow any pending GMCP data to arrive
  self:after(0.5, function()
    if ArjUI then ArjUI:renderAll() end
  end)
  -- Query time silently on login
  self.timeQueryTimer = self:after(1.0, function()
    -- Clear ownership before send(), so our native send event cannot cancel us.
    self.timeQueryTimer = nil
    if (self.protocolActive or {})["Duris.Time"] then return end
    -- A pager consumes the next command as its answer. Leave it to the player.
    if self.state.capturing or (self.spellCapture and self.spellCapture.deadline>getEpoch()) then return end
    send("time", false)
    -- send() raises sysDataSendRequest synchronously; arm gagging afterward.
    self.timeQuerySilent = true
    self:after(3.0, function() self.timeQuerySilent = false end)
  end)
end

-- Convert condition text to approximate HP percentage
function ArjUI:conditionToPercent(cond)
  if not cond then return 100 end
  local c = cond:lower()
  if c:find("excellent") then return 100
  elseif c:find("few scratches") then return 90
  elseif c:find("small wounds") then return 80
  elseif c:find("few wounds") then return 70
  elseif c:find("several wounds") then return 60
  elseif c:find("big nasty") then return 40
  elseif c:find("nasty wounds") then return 50
  elseif c:find("pretty hurt") then return 30
  elseif c:find("awful") then return 20
  elseif c:find("bleeding") then return 5
  elseif c:find("dead") then return 0
  else return 50 end
end

local function combatNameKey(name)
  return type(name) == "string" and trim(stripColors(name)):lower() or ""
end

function ArjUI:isPlayerCombatant(name)
  local key = combatNameKey(name)
  return key ~= "" and key == combatNameKey(self.playerName)
end

-- A role change or a complete snapshot cannot inherit another combatant's HP.
-- Partial updates for the same named combatant may retain their own prior data.
function ArjUI:setTankInfo(info, replace)
  local s = self.state
  local name = type(info.name) == "string" and trim(stripColors(info.name)) or ""
  local same = name ~= "" and combatNameKey(name) == combatNameKey(s.tank)
  if replace or not same then
    s.tankHp, s.tankMaxHp, s.tankHpPct, s.tankCond, s.tankPos = nil, nil, nil, nil, nil
  end
  s.tank = name ~= "" and name or nil
  s.iAmTank = not s.tank or self:isPlayerCombatant(name)
  s.tankPos = info.position or s.tankPos

  local hp = toNum(pick(info, "hp", "health", "hitpoints"))
  local maxHp = toNum(pick(info, "maxHp", "maxhp", "max_health", "hpmax"))
  local pct = toNum(pick(info, "healthPercent", "hpPercent", "hp_pct"))
  local cond = info.condition or info.health_desc or (type(info.health) == "string" and not hp and info.health or nil)
  if (hp ~= nil or maxHp ~= nil or pct ~= nil) and cond == nil then s.tankCond = nil end
  if hp ~= nil or maxHp ~= nil then
    s.tankHp, s.tankMaxHp = hp or s.tankHp, maxHp or s.tankMaxHp
    if s.tankHp and s.tankMaxHp and s.tankMaxHp > 0 then
      pct = math.max(0, math.floor(s.tankHp / s.tankMaxHp * 100))
    elseif pct == nil then
      s.tankHpPct = nil
    end
  elseif pct ~= nil or cond ~= nil then
    s.tankHp, s.tankMaxHp = nil, nil
  end
  if cond ~= nil then s.tankCond = cond end
  if pct ~= nil then s.tankHpPct = pct
  elseif cond ~= nil then s.tankHpPct = self:conditionToPercent(cond) end
end

function ArjUI:onCharVitals()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Char or not gmcp.Char.Vitals then return end
  local v = gmcp.Char.Vitals
  local pname = pick(v, "name", "char", "player")
  if pname and type(pname) == "string" and pname ~= "" then self.playerName = self.playerName or pname end
  self.state.hp = toNum(pick(v, "hp", "health")) or self.state.hp
  self.state.hpmax = toNum(pick(v, "maxHp", "maxhp", "max_health")) or self.state.hpmax
  self.state.mana = toNum(pick(v, "mana", "mp")) or self.state.mana
  self.state.manamax = toNum(pick(v, "maxMana", "maxmana", "maxMp")) or self.state.manamax
  self.state.move = toNum(pick(v, "move", "mv")) or self.state.move
  self.state.movemax = toNum(pick(v, "maxMove", "maxmove", "maxMv")) or self.state.movemax
  local newTnl = toNum(pick(v, "tnl", "toNextLevel"))
  local newExp = toNum(pick(v, "exp", "experience"))
  if newTnl or newExp then
    -- A Vitals update can omit XP. Never combine halves from different snapshots.
    self.state.tnl = newTnl
    local threshold = newExp and newTnl and newTnl > 0 and (newExp + newTnl) or nil
    self.state.xpProgress = threshold and threshold > 0 and math.max(0, newExp / threshold) or nil
    if newExp then self:trackExp(newExp, newTnl, threshold) end
  end
  if v.position then self.state.position = v.position end
  if v.usesMana ~= nil then self.state.usesMana = (v.usesMana == true) end
  self.state.fighting = (type(v.fighting) == "string" and v.fighting ~= "") and v.fighting or nil
  local coins = self.state.coins
  coins.platinum = toNum(v.platinum) or coins.platinum
  coins.gold = toNum(v.gold) or coins.gold
  coins.silver = toNum(v.silver) or coins.silver
  coins.copper = toNum(v.copper) or coins.copper
  self:checkVitalSound("lowhp", self.state.hp, self.state.hpmax)
  self:checkVitalSound("lowmove", self.state.move, self.state.movemax)
  self:renderVitals()
  self:renderTNLBar()
  self:renderTank()
  if self.activeTab == "stats" then self:renderStats() end
end

function ArjUI:retireProtocolActions()
  if self.currentMenu then self:disposeWidget(self.currentMenu); self.currentMenu=nil end
  local s=self.state
  s.npcs,s.players,s.items,s.group={},{},{},{}
  s.groupSize,s.groupMax=0,0
  s.target,s.exactEnemy,s.promptEnemy,s.assistTarget,s.fighting=nil,nil,nil,nil,nil
  s.tank,s.tankCond,s.tankHpPct,s.iAmTank=nil,nil,nil,true
  self:resetShip()
  if ArjAuto then ArjAuto:cancelActions() end
  self:renderMobs(); self:renderPlayers(); self:renderItems()
  self:requestGroupPaint(); self:renderTarget(); self:renderTank(); self:renderShipIfActive()
end

function ArjUI:onRoomInfo()
  if self.rustRoster and self.rosterSelection then self.entryRoom=true end
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Room or not gmcp.Room.Info then return end
  local r = gmcp.Room.Info
  if tonumber(r.num) ~= 0 then self:flushSurfaceOutput() end
  local ship=self.state.ship
  if self.game=="newduris" and ship and not ship.shipKey and (ship.info or ship.contacts)
      and self.state.roomNum and r.num
      and (self.state.roomNum~=tonumber(r.num) or self.state.roomZone~=tonumber(r.zone)
        or (tonumber(r.num)==0 and self.state.room~=r.name)) then
    self:resetShip(true)
    self:renderShipIfActive()
  end
  self.state.room = r.name or self.state.room
  self.state.coloredRoom = r.colored_name or r.name or self.state.room
  self.state.area = tostring(r.area or r.zone or self.state.area)
  self.state.roomNum, self.state.roomZone, self.state.roomTerrain = tonumber(r.num), tonumber(r.zone), tonumber(r.terrain)
  local c = type(r.coords) == "table" and r.coords or {}
  self.state.roomCoords = (tonumber(c.x) and tonumber(c.y)) and {tonumber(c.x), tonumber(c.y), tonumber(c.z) or 0} or nil
  self.state.coloredArea = r.colored_area or r.area or self.state.area
  self.state.roomId = r.num or self.state.roomId
  self.state.zoneId = r.zone or self.state.zoneId
  if r.exits then
    self.state.exits = {}
    self.state.exitsRaw = {}
    for dir, _ in pairs(r.exits) do
      local cleanDir = dir:gsub("#", ""):gsub("%s+", "")
      table.insert(self.state.exits, cleanDir:sub(1,1):upper())
      table.insert(self.state.exitsRaw, cleanDir:lower())
    end
    table.sort(self.state.exits)
  end
  self.state.doors = (type(r.doors) == "table") and r.doors or {}
  self.state.npcs = r.npcs or {}
  self.state.items = r.items or {}
  self.state.players = r.players or {}
  self:invalidateRoomMenu()
  
  self:renderRoom()
  self:renderMobs()
  self:renderItems()
  self:renderPlayers()
  if self.activeTab == "stats" then self:renderStats() end
end

function ArjUI:onCombatUpdate()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Combat or not gmcp.Combat.Update then return end
  local c = gmcp.Combat.Update
  if type(c) ~= "table" then return end
  if decimal(c.revision) then
    if not newer(c.revision,self.combatRevision) then return end
    self.combatRevision=c.revision
  end
  
  -- Per-round damage dealt by us (Combat.Update.round {attacker, damage, damageType, critical})
  if not (self.protocolActive or {})["Duris.Combat"] and type(c.round) == "table" and c.round.damage and self.addDamage then
    self.damage.gmcpAvailable = true
    local atk = tostring(c.round.attacker or ""):lower()
    local me = (self.playerName or ""):lower()
    if atk == "you" or (me ~= "" and atk == me) then
      self:addDamage(toNum(c.round.damage), "gmcp")
    end
  end
  
  -- Handle tank info if provided (rescue, swap, flee changes)
  if type(c.tank) == "table" then
    self.state.assistTarget = nil
    self:setTankInfo(c.tank)
    self:renderTank()
  elseif c.tank ~= nil then
    self.state.assistTarget = nil
    self:setTankInfo({}, true)
    self:renderTank()
  end
  
  -- Handle target/enemy info
  -- Mudlet decodes JSON null as a truthy sentinel, not Lua nil.
  if type(c.target) == "table" then
    local t = c.target
    self.state.promptEnemy=nil
    self.state.target = t.name or "Unknown"
    self.state.exactEnemy = self.game=="newduris" and toNum(t.healthPercent) and self.state.target or nil
    self.state.targetHpPct = toNum(pick(t, "healthPercent", "hpPercent", "hp_pct")) or self.state.targetHpPct
    self.state.targetCond = t.health or self.state.targetCond
    self.state.targetPos = t.position or self.state.targetPos
    
    -- Track if target is bleeding to death (only exact match, for persistence)
    local condLower = (self.state.targetCond or ""):lower()
    if condLower:find("bleeding to death") then
      self.state.targetBleeding = true
    else
      self.state.targetBleeding = false
    end
    
    -- Clear the clear timer if we got fresh target data
    if self._targetClearTimer then 
      killTimer(self._targetClearTimer)
      self._targetClearTimer = nil
    end
  elseif c.target ~= nil then
    self.state.target,self.state.exactEnemy,self.state.promptEnemy = nil,nil,nil
    self.state.targetHpPct = 100
    self.state.targetCond, self.state.targetPos, self.state.targetBleeding = nil, nil, false
    self.state.fighting, self.state.tank, self.state.tankCond, self.state.tankHpPct = nil, nil, nil, nil
    self.state.assistTarget, self.state.iAmTank = nil, true
    self:endFight()
    self:renderTank()
  end
  self:renderTarget()
end

function ArjUI:onGroupStatus()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Group or not gmcp.Group.Status then return end
  local g = gmcp.Group.Status
  self.state.group = g.members or {}
  self.state.groupSize = toNum(g.size) or #self.state.group
  self.state.groupMax = toNum(g.maxSize) or 0
  if self.state.assistTarget then self:updateAssistTarget() end
  self:requestGroupPaint()
  self:renderTank()  -- Update tank when group changes
end

function ArjUI:onCharStatus()
  if self.session and self.session.state~="playing" then return end
  -- Handle Char.Status for position updates AND player alignment tracking
  if not gmcp or not gmcp.Char or not gmcp.Char.Status then return end
  local s = gmcp.Char.Status
  if self.rustRoster then
    if type(s.name)~="string" or not self.rosterSelection then return end
    self.rustRoster,self.rosterSelection=nil,nil
    -- A Rust entry can emit Room.Info before its identity snapshot.
    if self.entryRoom then
      self:onRoomInfo()
      if ArjMapper then ArjMapper:processRoom(gmcp.Room.Info) end
    end
    if self.entryMap and ArjMapper then ArjMapper:processWildernessMap(gmcp.Room.Map) end
    self.entryRoom,self.entryMap=nil,nil
  elseif self.game=="newduris" and not self.session and self.playerName and type(s.name)=="string"
      and s.name:lower()~=self.playerName:lower() then
    self:endSession()
  end
  
  -- Track alignment for any player we receive status for
  if s.name and s.alignment then
    self.state.playerAlignments = self.state.playerAlignments or {}
    self.state.playerAlignments[s.name:lower()] = s.alignment:lower()
    self:renderPlayers()  -- Re-render players with updated alignment
  end
  
  -- Char.Status is only ever about ourselves: record identity fields
  if type(s.name) == "string" and s.name ~= "" then
    if self.playerName and self.playerName:lower()~=s.name:lower() then
      self.spellCapture = nil
      self.state.spellList, self.state.spellCommand, self.state.spellOutput = nil, nil, nil
      self.state.spellView = "interface"
      self:renderSpells()
      self:setSpellPreparation(nil)
      self.state.tnl, self.state.xpProgress, self.state.charLevel = nil, nil, nil
      self:resetExpTracker()
    end
    self.playerName = s.name
  end
  local level = toNum(s.level)
  if level and self.state.charLevel and level ~= self.state.charLevel then self:resetExpTracker() end
  self.state.charLevel = level or self.state.charLevel
  self:renderTNLBar()
  self.state.charClass = s.class and stripColors(s.class) or self.state.charClass
  self.state.charRace = s.race and stripColors(s.race) or self.state.charRace
  self.state.charGuild = s.guild and stripColors(s.guild) or self.state.charGuild
  self.state.charTitle = s.title and stripColors(s.title) or self.state.charTitle
  
  -- Update our own position if this is about us
  if s.position then self.state.position = s.position end
  self:renderVitals()
  self:renderTank()
  self:renderTarget()
  if self.activeTab == "stats" then self:renderStats() end
  
  -- First Char.Status after connect = character has entered the game
  self:onLoginDetected()
end

function ArjUI:onQuestStatus()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Quest or not gmcp.Quest.Status then return end
  local q = gmcp.Quest.Status
  if q.active == true then
    self.state.quest = {
      type = q.type, target = q.target or "",
      remaining = toNum(q.remaining),
      killCount = toNum(q.killCount), killRequired = toNum(q.killRequired),
      mapBought = q.mapBought == true,
    }
  else
    self.state.quest = nil
  end
  if self.activeTab == "stats" then self:renderStats() end
end

function ArjUI:onCommChannel()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Comm or not gmcp.Comm.Channel then return end
  local c = gmcp.Comm.Channel
  local channel = c.channel or "unknown"
  local sender = stripColors(c.sender or "Someone")
  local text = stripColors(c.text or "")
  
  -- Parse sender for tells - handle "You -> PlayerName" format for outgoing tells
  local actualSender = sender
  local isOutgoing = false
  if sender:match("^You %-> (.+)$") then
    actualSender = sender:match("^You %-> (.+)$")
    isOutgoing = true
  end
  
  -- Channel names as the server actually emits them (src/net/gmcp.c, chat_presentation.c):
  -- say, tell, gcc (guild), gsay (group), nchat, jchat, petition, wizmsg
  local colors = { tell = "<medium_orchid>", say = "<khaki>", group = "<medium_sea_green>", gsay = "<medium_sea_green>", gtell = "<medium_sea_green>", shout = "<indian_red>", auction = "<plum>", gossip = "<light_gray>", nchat = "<steel_blue>", jchat = "<cadet_blue>", guild = "<dark_orange>", gcc = "<dark_orange>", yell = "<tomato>", petition = "<gold>", wizmsg = "<orchid>" }
  local color = colors[channel] or "<dim_gray>"
  
  -- nchat/jchat carry the speaker's race-war alignment: colour the sender by it
  local senderColored = sender
  if c.alignment then
    local alignColors = { good = "<white>", evil = "<indian_red>", undead = "<medium_purple>", neutral = "<gray>" }
    local ac = alignColors[tostring(c.alignment):lower()]
    if ac then senderColored = ac .. sender .. color end
  end
  local stamp = ""
  if self.settings and self.settings.chatTimestamps then
    local ok, t = pcall(getTime, true, "hh:mm")
    if ok and t then stamp = "<dim_gray>" .. t .. " " end
  end
  local prefix=string.format("%s%s[%s] %s<reset>: ",stamp,color,channel,senderColored)
  local snapshots=self:chatSnapshots(c)
  if self.settings and self.settings.chatGag then self:gagChatLine(channel, sender, text, snapshots.full) end
  
  -- Always send to ALL tab
  self:displayChannelMessage(self.chatBox,snapshots,prefix,text)
  self:noteChatUnread("all")
  
  -- Route to specific tab based on channel
  local channelLower = channel:lower()
  local routed = ({nchat="nchat",newbie="nchat",jchat="nchat",say="room",yell="room",shout="room",
    gcc="guild",guild="guild",clan="guild",group="group",gtell="group",party="group",gsay="group"})[channelLower] or "all"
  local own = sender == "You" or sender:match("^You ") or (self.playerName and sender:lower() == self.playerName:lower())
  local reading = self:panelIsVisible("chat") and (self.activeChatTab == "all" or self.activeChatTab == routed)
  if channelLower ~= "tell" and channelLower ~= "tells" and not own and not reading then self:playSound("chat") end
  if channelLower == "tell" or channelLower == "tells" then
    -- Route to private messaging system only (don't echo to TELLS tab)
    if isOutgoing then
      self:handleOutgoingTell(actualSender, text, snapshots)
    else
      self:handleIncomingTell(actualSender, text, snapshots)
    end
    return  -- Don't continue to other tabs
  elseif channelLower == "nchat" or channelLower == "newbie" or channelLower == "jchat" then
    self:displayChannelMessage(self.nchatBox,snapshots,prefix,text)
    self:noteChatUnread("nchat")
  elseif channelLower == "say" or channelLower == "yell" or channelLower == "shout" then
    self:displayChannelMessage(self.roomBox,snapshots,prefix,text)
    self:noteChatUnread("room")
  elseif channelLower == "gcc" or channelLower == "guild" or channelLower == "clan" then
    self:displayChannelMessage(self.guildBox,snapshots,prefix,text)
    self:noteChatUnread("guild")
  elseif channelLower == "group" or channelLower == "gtell" or channelLower == "party" or channelLower == "gsay" then
    self:displayChannelMessage(self.groupChatBox,snapshots,prefix,text)
    self:noteChatUnread("group")
  end
end

function ArjUI:onCharAffects()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Char or not gmcp.Char.Affects then return end
  if type(gmcp.Char.Affects) ~= "table" then return end
  self.state.affects = gmcp.Char.Affects
  self:renderAffects()
end

-- Debug function to show GMCP player data in chat console
function ArjUI:debugPlayers()
  self.chatBox:cecho("<cyan>── GMCP Room.Info.players ──\n")
  if not gmcp or not gmcp.Room or not gmcp.Room.Info or not gmcp.Room.Info.players then
    self.chatBox:cecho("<dim_gray>No player data available\n")
    return
  end
  local players = gmcp.Room.Info.players
  if #players == 0 then
    self.chatBox:cecho("<dim_gray>No players in room\n")
    return
  end
  for i, p in ipairs(players) do
    self.chatBox:cecho(string.format("<white>Player %d:\n", i))
    for k, v in pairs(p) do
      self.chatBox:cecho(string.format("<dim_gray>  %s = <yellow>%s\n", tostring(k), tostring(v)))
    end
  end
end

-- Register /debugplayers alias

-- ============================================================
-- RENDER FUNCTIONS
-- ============================================================

function ArjUI:getHpBarStyle(pct)
  local r1, g1, b1, r2, g2, b2
  if pct >= 75 then r1,g1,b1,r2,g2,b2 = 16,80,16,32,112,32
  elseif pct >= 50 then r1,g1,b1,r2,g2,b2 = 100,90,16,140,120,32
  elseif pct >= 25 then r1,g1,b1,r2,g2,b2 = 120,60,16,160,80,32
  else r1,g1,b1,r2,g2,b2 = 107,16,16,139,32,32 end
  return string.format("background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 rgb(%d,%d,%d),stop:0.5 rgb(%d,%d,%d),stop:1 rgb(%d,%d,%d)); border: none; border-radius: 2px;", r1,g1,b1,r2,g2,b2,r1,g1,b1)
end

-- Duris sends zero TNL both at the XP threshold and at MAXLVLMORTAL.
local maxMortalLevel = 56

local function tnlDisplay(s)
  local tnl, level = s.tnl, s.charLevel
  if not tnl or tnl < 0 then return "—" end
  if level and level >= maxMortalLevel then return "n/a" end
  if tnl == 0 and level then return "0 (XP ready)", 1 end
  return string.format("%d", tnl), s.xpProgress or 0
end

function ArjUI:renderTNLBar()
  local s = self.state
  local tnl, progress = tnlDisplay(s)
  local label = "TNL: " .. tnl
  if progress and s.lastExpGain then label = label .. string.format("   (last +%d)", s.lastExpGain) end
  self.xpGauge:setValue(progress or 0, 1, label)
end

function ArjUI:renderVitals()
  local s = self.state
  local hpPct = s.hpmax > 0 and math.floor((s.hp / s.hpmax) * 100) or 100
  self.hpGauge.front:setStyleSheet(self:getHpBarStyle(hpPct))
  self.hpGauge:setValue(s.hp, s.hpmax, string.format("YOU HP %d/%d", s.hp, s.hpmax))
  if s.usesMana == false then
    self.mpGauge:setValue(0, 1, "MP n/a")
  else
    self.mpGauge:setValue(s.mana, s.manamax, string.format("MP %d/%d", s.mana, s.manamax))
  end
  self.mvGauge:setValue(s.move, s.movemax, string.format("MV %d/%d", s.move, s.movemax))
  
  local posText = string.upper(s.position or "Standing")
  self.posLabel:echo(posText)
  if posText ~= "STANDING" then
    self.posLabel:setStyleSheet(self.styles.posAlert)
  else
    self.posLabel:setStyleSheet(self.styles.pos)
  end
end

-- Duris sector_types[] (src/core/common.c), indexed by Room.Info terrain.
ArjUI.SECTOR_NAMES = { [0] = "Inside", "City", "Field", "Forest", "Hills", "Mountains", "Water-Swim",
  "Water-NoSwim", "No-Ground", "Underwater", "Underwater-Ground", "Plane-of-Fire", "Ocean", "UD-Wild",
  "UD-City", "UD-Inside", "UD-Water-Swim", "UD-Water-NoSwim", "UD-No-Ground", "Plane-of-Air",
  "Plane-of-Water", "Plane-of-Earth", "Plane-of-Ethereal", "Plane-of-Astral", "Desert", "Tundra/Ice",
  "Swamp", "UD-Mountains", "UD-Slime", "UD-Low Ceilings", "UD-Liquid Mithril", "UD-Mushroom Forest",
  "Outer Castle Wall", "Castle Gate", "Castle", "Negative Plane", "Plane of Avernus", "Patrolled Road",
  "Snowy Forest", "Lava" }

-- "Room 12345 · zone 9001 · Forest · (3, -2, 0)": the parts the server sent.
-- Wilderness rooms hide their vnum and coordinates, so only terrain remains.
function ArjUI:roomDetails()
  local s, parts = self.state, {}
  if s.roomNum and s.roomNum > 0 then parts[#parts + 1] = "Room " .. s.roomNum end
  if s.roomZone and s.roomZone > 0 then parts[#parts + 1] = "zone " .. s.roomZone end
  local terrain = s.roomTerrain and self.SECTOR_NAMES[s.roomTerrain]
  if terrain then parts[#parts + 1] = terrain
  elseif s.roomTerrain then parts[#parts + 1] = "terrain " .. s.roomTerrain end
  if s.roomCoords then parts[#parts + 1] = string.format("(%d, %d, %d)", s.roomCoords[1], s.roomCoords[2], s.roomCoords[3]) end
  return table.concat(parts, " · ")
end

function ArjUI:renderRoom()
  -- Use colored area/room names if available
  local coloredArea = self.state.coloredArea or self.state.area or "Unknown Area"
  local coloredRoom = self.state.coloredRoom or self.state.room or ""
  self.areaLabel:decho(durisToDecho(coloredArea))
  self.roomLabel:decho(durisToDecho(coloredRoom))
  self.areaLabel:setToolTip(stripColors(tostring(coloredArea)))
  local details = self:roomDetails()
  self.roomLabel:setToolTip(stripColors(tostring(coloredRoom)) .. (details ~= "" and ("\n" .. details) or ""))
  self:renderExits()
end


function ArjUI:renderExits()
  -- Static exit button layout so positions never swap when exits update
  if not self.exitButtonsStatic then
    self.exitButtonsStatic = {}

    -- clear container once
    self.exitsWrap:echo("")

    -- Prefix label
    local prefix = Geyser.Label:new({ name = "ArjUI_ExitPrefix", x = 0, y = 0, width = 32, height = "100%" }, self.exitsWrap)
    prefix:setStyleSheet("background-color: transparent; color: #606070; font-size: 10px;")
    prefix:echo("Exits:")
    self.exitButtonsStatic.prefix = prefix

    -- Fixed slots using pixel offsets from prefix (more reliable for small panel)
    local slots = {
      n  = { x = 34,  label = "N",  cmd = "north" },
      e  = { x = 48,  label = "E",  cmd = "east"  },
      s  = { x = 62,  label = "S",  cmd = "south" },
      w  = { x = 76,  label = "W",  cmd = "west"  },
      u  = { x = 90,  label = "U",  cmd = "up"    },
      d  = { x = 104, label = "D",  cmd = "down"  },

      ne = { x = 120, label = "NE", cmd = "northeast" },
      nw = { x = 140, label = "NW", cmd = "northwest" },
      se = { x = 160, label = "SE", cmd = "southeast" },
      sw = { x = 180, label = "SW", cmd = "southwest" },

      ["in"]  = { x = 120, label = "IN",  cmd = "in"  },
      out = { x = 140, label = "OUT", cmd = "out" },
    }

    for key, info in pairs(slots) do
      local w = (info.label:len() == 1) and 12 or 18
      local btn = Geyser.Label:new({ name = "ArjUI_Exit_" .. key, x = info.x, y = 2, width = w, height = "85%" }, self.exitsWrap)
      btn:setStyleSheet(self.styles.exitButton)
      btn:echo("<center>" .. info.label .. "</center>")
      btn:setOnEnter(function() btn:setStyleSheet(self.styles.exitButtonHover); btn:setCursor("PointingHand") end)
      btn:setOnLeave(function() btn:setStyleSheet(self.styles.exitButton); btn:setCursor("Arrow") end)
      btn:hide()

      -- store intended send() command
      btn._cmd = info.cmd
      self.exitButtonsStatic[key] = btn
    end
  end

  -- Hide all buttons, then show only active exits
  for k, btn in pairs(self.exitButtonsStatic) do
    if k ~= "prefix" and btn and btn.hide then btn:hide() end
  end

  local exits = self.state.exitsRaw or {}
  if #exits == 0 then
    -- keep prefix visible; no exits
    return
  end

  -- exitsRaw contains full direction strings (lowercase). We map them to slots.
  for _, dir in ipairs(exits) do
    local d = (dir or ""):lower()

    -- map possible strings to our slot keys
    local keyMap = {
      north="n", n="n",
      east="e", e="e",
      south="s", s="s",
      west="w", w="w",
      up="u", u="u",
      down="d", d="d",
      northeast="ne", ne="ne",
      northwest="nw", nw="nw",
      southeast="se", se="se",
      southwest="sw", sw="sw",
      ["in"]="in",
      out="out",
    }

    local key = keyMap[d]
    local btn = key and self.exitButtonsStatic[key] or nil
    if btn then
      btn:show()
      local cmd = btn._cmd or d
      -- Room.Info.doors[dir] = { name, closed, locked } when the exit has a door
      local door = key and self.state.doors and self.state.doors[key] or nil
      local baseStyle = self.styles.exitButton
      if door and door.closed then
        baseStyle = door.locked and self.styles.exitButtonLocked or self.styles.exitButtonClosed
      end
      btn._baseStyle = baseStyle
      btn:setStyleSheet(baseStyle)
      btn:setOnLeave(function() btn:setStyleSheet(btn._baseStyle or self.styles.exitButton); btn:setCursor("Arrow") end)
      btn:setClickCallback(function() send(cmd) end)
    end
  end
end

function ArjUI:renderMobs()
  local npcs = self.state.npcs or {}
  self.mobsBox:clear()
  if #npcs == 0 then self.mobsBox:cecho("<dim_gray>(none)\n"); return end

  local groups, order, keywordOwners = {}, {}, {}
  for _, npc in ipairs(npcs) do
    if self.game=="newduris" and npc.keyword=="" then
      self.mobsBox:decho(durisToDecho(npc.colored_name or npc.name or "a shape").."\n")
    elseif npc.keyword ~= "" then -- An empty keyword masks an infravision-only NPC.
      local keyword = npc.keyword or npc.name
      local name = npc.name or keyword or "unknown"
      local vnum = tonumber(npc.vnum)
      local key = finite(vnum) and vnum > 0 and vnum % 1 == 0 and vnum or name
      local group = groups[key]
      if not group then
        group = {coloredName = npc.colored_name or name, count = 0,
          legacyTarget = npc.target == nil and keyword or nil}
        groups[key] = group
        order[#order + 1] = group
      end
      group.count = group.count + 1
      if keyword then
        local folded = keyword:lower()
        local owner = keywordOwners[folded]
        keywordOwners[folded] = (owner == nil or owner == group) and group or false
      end
      local target = npc.target
      if not group.target and roomSelector(target) then
        group.target = target
      end
      if type(npc.fighting) == "string" and npc.fighting ~= "" then
        if npc.fighting == "you" or not group.fighting then group.fighting = npc.fighting end
      end
    end
  end

  if self.game=="newduris" then
    for _,p in ipairs(self.state.players or {}) do
      keywordOwners[normalizeTargetName(p.name or ""):lower()]=false
    end
  end
  for _, group in ipairs(order) do
    local coloredDisplay = durisToDecho(group.coloredName)
    local tag = ""
    local f = group.fighting
    if f == "you" then
      tag = " <220,60,60>[vs YOU]"
    elseif f and not f:find("^someone") then
      tag = string.format(" <200,160,60>[vs %s]", stripColors(f):sub(1, 12))
    elseif f then
      tag = " <140,140,140>[fighting]"
    end
    local count = group.count > 1 and string.format(" <128,128,128>(x%d)", group.count) or ""
    local text = coloredDisplay .. count .. tag .. "\n"
    local legacyTarget = group.legacyTarget
    -- A visible overlap on older servers cannot be disambiguated from the first keyword.
    local target = group.target
    if not target and legacyTarget and keywordOwners[legacyTarget:lower()] == group then
      target = legacyTarget
    end
    if target then
      self.mobsBox:dechoLink(text, function()
        if self.state.npcs ~= npcs then return end
        self:showContextMenu(self:getContextMenuItems("mobs", target), nil, nil, "npcs")
      end, "Click for options", true)
    else
      self.mobsBox:decho(text)
    end
  end
end

function ArjUI:renderItems()
  self.objsBox:clear()
  local items = self.state.items or {}
  if #items == 0 then self.objsBox:cecho("<dim_gray>(none)\n"); return end
  
  -- Track by name (for commands), preserve colored_name for display
  local counts, order, coloredNames = {}, {}, {}
  for _, item in ipairs(items) do
    local name = item.name or "something"
    local colored = item.colored_name or name
    if not counts[name] then 
      counts[name] = 0
      table.insert(order, name)
      coloredNames[name] = colored
    end
    counts[name] = counts[name] + 1
  end
  
  for _, name in ipairs(order) do
    local count = counts[name]
    local colored = coloredNames[name] or name
    local coloredDisplay = durisToDecho(colored)
    local cmdName = normalizeTargetName(name)
    local text = count > 1 and string.format("%s <128,128,128>(x%d)\n", coloredDisplay, count) or string.format("%s\n", coloredDisplay)
    self.objsBox:dechoLink(text, function()
      local target = durisTargetKey(cmdName)
      self:showContextMenu(self:getContextMenuItems("objects", target))
    end, "Click for options", true)
  end
end

function ArjUI:renderPlayers()
  self.enemyBox:clear()
  local players = self.state.players or {}
  if #players == 0 then self.enemyBox:decho("<100,100,100>(none)\n"); return end
  
  local alignments = self.state.playerAlignments or {}
  local seen={}
  if self.game=="newduris" then
    for _,p in ipairs(players) do
      local key=normalizeTargetName(p.name or ""):lower()
      seen[key]=(seen[key] or 0)+1
    end
    for _,npc in ipairs(self.state.npcs or {}) do
      local key=stripColors(npc.keyword or ""):lower()
      seen[key]=(seen[key] or 0)+1
    end
  end

  for _, p in ipairs(players) do
    local name = p.name or "Someone"
    local displayName = self.game=="newduris" and stripColors(name) or normalizeTargetName(name)
    
    -- Check for alignment in player data from Room.Info, or from our tracked alignments
    local alignment = p.alignment or alignments[name:lower()] or "unknown"
    if type(alignment) == "string" then alignment = alignment:lower() end
    
    -- Color based on alignment: good=white, evil=red, neutral=gray
    local color
    if alignment == "evil" then
      color = "<220,60,60>"  -- Red for evil
    elseif alignment == "good" then
      color = "<220,220,220>"  -- White for good
    else
      color = "<140,140,140>"  -- Gray for neutral/unknown
    end
    
    local nameTarget = quoteIfNeeded(displayName)
    local roomTarget = p.target
    if roomTarget ~= nil and not roomSelector(roomTarget) then roomTarget = false end
    if self.game=="newduris" then
      local key=displayName:lower()
      if roomTarget==nil and displayName:match("^%a+$") and key~="someone" and seen[key]==1 then
        roomTarget=displayName
      end
      nameTarget=nil
    end
    local row=string.format("%s%s\n",color,displayName)
    if not nameTarget and not roomTarget then
      self.enemyBox:decho(row)
    else
      self.enemyBox:dechoLink(row, function()
        if self.state.players ~= players then return end
        self:showContextMenu(self:getContextMenuItems("players", nameTarget, roomTarget), nil, nil, "players")
      end, "Click for options", true)
    end
  end
end

function ArjUI:renderTarget()
  if self.state.target then
    local pct = self.state.targetHpPct or 100
    local cond = self.state.targetCond or ""
    local condLower = cond:lower()
    
    -- Only show DEAD if condition explicitly contains "dead" as a word (not "bleeding to death")
    local isDead = (condLower == "dead" or condLower:find("^dead") or condLower:find("corpse"))
    
    if isDead then
      self.targetNameLabel:echo("Target: " .. self.state.target .. " [DEAD]")
      self.targetNameLabel:setStyleSheet(self.styles.targetDead)
      self.targetHpGauge.front:setStyleSheet(self.gaugeStyles.deadFront)
      self.targetHpGauge.back:setStyleSheet(self.gaugeStyles.deadBack)
      self.targetHpGauge:setValue(0, 100, "DEAD")
    else
      self.targetNameLabel:echo("Target: " .. self.state.target)
      self.targetNameLabel:setStyleSheet(self.styles.targetName)
      -- Use at least 1% so the bar shows something even when very low
      local displayPct = math.max(1, pct)
      self.targetHpGauge.front:setStyleSheet(self:getHpBarStyle(pct))
      self.targetHpGauge.back:setStyleSheet(self.gaugeStyles.targetBack)
      self.targetHpGauge:setValue(displayPct, 100, string.format("%d%% %s", pct, cond))
    end
    local tpos = upper3(self.state.targetPos)
    self.targetPosLabel:echo(tpos)
    self.targetPosLabel:setStyleSheet(tpos ~= "" and tpos ~= "STA" and self.styles.posAlert or self.styles.pos)
  else
    self.targetNameLabel:echo("No Target")
    self.targetNameLabel:setStyleSheet(self.styles.targetName)
    self.targetPosLabel:echo("")
    self.targetPosLabel:setStyleSheet(self.styles.pos)
    self.targetHpGauge.front:setStyleSheet(self.gaugeStyles.targetFront)
    self.targetHpGauge.back:setStyleSheet(self.gaugeStyles.targetBack)
    self.targetHpGauge:setValue(0, 100, "")
  end
end

-- Find group member by name and update assist target info
function ArjUI:updateAssistTarget()
  if self.combatRevision then return end
  local assistName = self.state.assistTarget
  if not assistName then return end
  
  local members = self.state.group or {}
  for _, mem in ipairs(members) do
    if combatNameKey(mem.name) == combatNameKey(assistName) then
      self:setTankInfo(mem, true)
      return
    end
  end
  self:setTankInfo({name=assistName}, true)
end

function ArjUI:renderTank()
  local s = self.state
  -- Char.Status can arrive after a prompt. Reconcile identity on every paint.
  if self:isPlayerCombatant(s.tank) then
    s.iAmTank, s.assistTarget = true, nil
  end
  
  -- If someone else is tanking (from combat prompt T:), show their info
  if not s.iAmTank and s.tank and s.tank ~= "" then
    local displayName = s.tank
    self.tankNameLabel:echo("Tank: " .. displayName)
    self.tankNameLabel:setStyleSheet(self.styles.tankName)
    
    local tpos = upper3(s.tankPos)
    self.tankPosLabel:echo(tpos)
    self.tankPosLabel:setStyleSheet(tpos ~= "" and tpos ~= "STA" and self.styles.posAlert or self.styles.pos)
    
    -- Health belongs to this tank's snapshot, never to the player or prior tank.
    local pct = s.tankHpPct
    local cond = s.tankCond or ""
    if pct ~= nil then
      self.tankHpGauge.front:setStyleSheet(self:getHpBarStyle(pct))
      local text = string.format("%d%% %s", pct, cond)
      if s.tankHp and s.tankMaxHp and s.tankMaxHp > 0 then
        text = string.format("HP %d/%d   %d%%", s.tankHp, s.tankMaxHp, pct)
      end
      self.tankHpGauge:setValue(pct, 100, text)
    else
      self.tankHpGauge.front:setStyleSheet(self.gaugeStyles.deadFront)
      self.tankHpGauge:setValue(0, 100, "HP unknown")
    end
  else
    -- Show self (You) - I am the tank or no combat
    s.tank = self.playerName or "You"
    s.tankHp = s.hp
    s.tankMaxHp = s.hpmax
    s.tankPos = s.position
    s.iAmTank = true
    
    self.tankNameLabel:echo(self.playerName and ("You: " .. self.playerName) or "You")
    self.tankNameLabel:setStyleSheet(self.styles.tankNameMe)
    
    local tpos = upper3(s.tankPos)
    self.tankPosLabel:echo(tpos)
    self.tankPosLabel:setStyleSheet(tpos ~= "" and tpos ~= "STA" and self.styles.posAlert or self.styles.pos)
    
    local thp = s.tankHp or s.hp or 0
    local tmax = s.tankMaxHp or s.hpmax or 1
    -- Handle negative HP (dying) - clamp to 0 for percentage but show actual value
    local displayHp = thp
    local pct = tmax > 0 and math.max(0, math.floor((thp / tmax) * 100)) or 0
    -- If HP is negative, show critical state
    if thp < 0 then pct = 0 end
    
    self.tankHpGauge.front:setStyleSheet(self:getHpBarStyle(pct))
    local hpText = string.format("HP %d/%d", displayHp, tmax)
    local pctText = string.format("%d%%", pct)
    self.tankHpGauge:setValue(math.max(0, thp), tmax, hpText .. "        " .. pctText)
  end
end

-- Group.Status can arrive several times in one receive batch. State is updated
-- by the handler; widgets are painted after the batch, so game text is not held
-- behind Qt work. Painting uses the newest state and skips an unreadable panel.
function ArjUI:requestGroupPaint()
  if self.groupPaintTimer or self.activeTab~="group" or not self:panelIsVisible("character") then return end
  self.groupPaintTimer=self:after(0,function()
    self.groupPaintTimer=nil
    self:renderGroup()
  end)
end

function ArjUI:cancelGroupPaint()
  if not self.groupPaintTimer then return end
  killTimer(self.groupPaintTimer)
  self.timers[self.groupPaintTimer]=nil
  self.groupPaintTimer=nil
end

function ArjUI:retireGroupWidget(key)
  local entry=self.groupWidgets[key]
  if not entry then return end
  -- Qt defers deletion and does not recompute ScrollBox extents on child
  -- removal. Hide departing rows first to clamp scrolling.
  entry.container:hide()
  self:disposeWidget(entry.container)
  self.groupWidgets[key]=nil
end

function ArjUI:getGroupHpStyle(pct)
  if pct < 25 then
    return "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #6b1010,stop:0.5 #8b2020,stop:1 #6b1010); border: none; border-radius: 2px;"
  elseif pct < 50 then
    return "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #6b4010,stop:0.5 #8b5520,stop:1 #6b4010); border: none; border-radius: 2px;"
  elseif pct < 75 then
    return "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #4a6b10,stop:0.5 #608b20,stop:1 #4a6b10); border: none; border-radius: 2px;"
  else
    return "background-color: qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #106b30,stop:0.5 #208b45,stop:1 #106b30); border: none; border-radius: 2px;"
  end
end

local groupStyles = {
  header = "background-color: transparent; color: #50c878; font-size: 10px; font-weight: bold; qproperty-alignment: 'AlignLeft';",
  name = "background-color: transparent; color: #d0d0d0; font-size: 9px; font-weight: bold; qproperty-alignment: 'AlignLeft';",
  nameAway = "background-color: transparent; color: #707070; font-size: 9px; font-weight: bold; qproperty-alignment: 'AlignLeft';",
  nameWeakest = "background-color: transparent; color: #ff8080; font-size: 9px; font-weight: bold; qproperty-alignment: 'AlignLeft';",
  pos = "background-color: transparent; color: #888888; font-size: 9px; qproperty-alignment: 'AlignRight';",
  posAlert = "background-color: transparent; color: #ff6666; font-size: 9px; font-weight: bold; qproperty-alignment: 'AlignRight';",
  gaugeBack = "background-color: #08080c; border: 1px solid #153015; border-radius: 3px;",
  gaugeText = "color: #e0e0e0; font-size: 8px; font-weight: bold;",
}
-- Scale the name/position row and HP gauge together inside the scrollable roster.
local function groupGeometry(size)
  local extra = math.max(0, select(2,calcFontSize(size))-select(2,calcFontSize(8)))
  return 26+extra, 38+2*extra, 42+2*extra
end

-- Stylesheets and echoes are the expensive Qt calls: issue them only on change.
local function paintGroupLabel(label, style, text)
  if label.groupStyle ~= style then label.groupStyle = style; label:setStyleSheet(style) end
  -- Geyser's default inline foreground overrides stylesheet warning colors.
  if label.groupText ~= text then label.groupText = text; label:echo(text, "nocolor") end
end

local function paintGroupGauge(gauge, style, pct, text)
  if gauge.groupStyle ~= style then gauge.groupStyle = style; gauge.front:setStyleSheet(style) end
  if gauge.groupPct ~= pct or gauge.groupText ~= text then
    gauge.groupPct, gauge.groupText = pct, text
    gauge:setValue(pct, 100, text)
  end
end

function ArjUI:createGroupRow(i, groupRowTop, groupRowHeight, groupRowStep)
  local container = Geyser.Container:new({
    name = "ArjUI_GroupMem_" .. i,
    x = "2%", y = groupRowTop + (i - 1) * groupRowStep,
    width = "90%", height = groupRowHeight
  }, self.groupContainer)
  local row = { container = container }

  local nameLabel = Geyser.Label:new({ name = "ArjUI_GroupName_" .. i, x = 0, y = 0, width = "52%", height = "45%" }, container)
  -- Slots are reused across membership changes: resolve the occupant on click.
  nameLabel:setClickCallback(function()
    self:showContextMenu(self:getContextMenuItems("players", row.memberName))
  end)
  nameLabel:setOnEnter(function() nameLabel:setCursor("PointingHand") end)
  nameLabel:setOnLeave(function() nameLabel:setCursor("Arrow") end)
  row.nameLabel = nameLabel

  row.mvLabel = Geyser.Label:new({ name = "ArjUI_GroupMv_" .. i, x = "52%", y = 0, width = "20%", height = "45%" }, container)
  row.posLabel = Geyser.Label:new({ name = "ArjUI_GroupPos_" .. i, x = "72%", y = 0, width = "28%", height = "45%" }, container)

  local hpGauge = Geyser.Gauge:new({ name = "ArjUI_GroupHP_" .. i, x = 0, y = "50%", width = "100%", height = "45%", strict = true }, container)
  hpGauge.back:setStyleSheet(groupStyles.gaugeBack)
  hpGauge.text:setStyleSheet(groupStyles.gaugeText)
  row.hpGauge = hpGauge
  return row
end

function ArjUI:paintGroupRow(row, mem, isWeakest)
  local name = mem.name or "Unknown"
  local displayName = normalizeTargetName(name)
  local hp = toNum(pick(mem, "hp", "health", "hitpoints"))
  local maxHp = toNum(pick(mem, "maxHp", "maxhp", "max_health", "hpmax"))
  local pos = mem.position or "sta"
  local cond = mem.condition or mem.health_desc or ""

  -- Calculate HP% - use condition if no numeric HP available
  local hpPct
  if hp and maxHp and maxHp > 0 then
    hpPct = math.floor((hp / maxHp) * 100)
  elseif hp and hp > 0 and hp <= 100 then
    -- HP might already be a percentage
    hpPct = hp
  else
    hpPct = 100
  end

  local posUpper = (pos or ""):upper():sub(1,3)
  local isAlert = posUpper ~= "STA" and posUpper ~= ""
  local inRoom = (mem.inRoom ~= false)  -- Group.Status.members[].inRoom
  local mv = toNum(pick(mem, "move", "mv"))
  local maxMv = toNum(pick(mem, "maxMove", "maxmove", "maxMv"))
  local mvPct = (mv and maxMv and maxMv > 0) and math.floor((mv / maxMv) * 100) or nil

  row.memberName = name
  local nameStyle = not inRoom and groupStyles.nameAway or (isWeakest and groupStyles.nameWeakest or groupStyles.name)
  -- Group.Status rank: "head" is the leader; others stand in the front or back rank.
  local isLeader = mem.rank == "head"
  local width = (mem.isNpc and 13 or 14) - (isLeader and 2 or 0)
  paintGroupLabel(row.nameLabel, nameStyle,
    (isLeader and "♔ " or "") .. displayName:sub(1, width) .. (mem.isNpc and "*" or ""))
  local facts = {}
  if isLeader then facts[#facts + 1] = "Leader"
  elseif mem.rank == "front" or mem.rank == "back" then facts[#facts + 1] = mem.rank:sub(1,1):upper() .. mem.rank:sub(2) .. " rank" end
  local level = toNum(mem.level)
  if level and level > 0 then facts[#facts + 1] = "level " .. level end
  if type(mem.class) == "string" and mem.class ~= "" then facts[#facts + 1] = stripColors(mem.class) end
  local tip = #facts > 0 and (displayName .. "\n" .. table.concat(facts, " · ")) or displayName
  if row.nameLabel.groupTip ~= tip then
    row.nameLabel.groupTip = tip
    row.nameLabel:setToolTip(tip)
  end

  -- Moves (middle) - coloured by how spent they are
  if mvPct then
    local mvColor = mvPct < 33 and "#ff6060" or (mvPct < 70 and "#d4a855" or "#60a080")
    paintGroupLabel(row.mvLabel, (groupStyles.pos:gsub("#888888", mvColor)), mvPct .. "mv")
  else
    paintGroupLabel(row.mvLabel, groupStyles.pos, "")
  end

  paintGroupLabel(row.posLabel, isAlert and groupStyles.posAlert or groupStyles.pos,
    inRoom and ("[" .. posUpper .. "]") or "[AWAY]")

  -- HP gauge with condition text
  local hpText
  if hp and maxHp and maxHp > 0 then
    local missing = maxHp - hp
    hpText = missing > 0 and string.format("%d/%d  -%d", hp, maxHp, missing) or string.format("%d/%d", hp, maxHp)
  elseif cond ~= "" then
    hpText = string.format("%d%% %s", hpPct, cond)
  else
    hpText = string.format("HP %d%%", hpPct)
  end
  paintGroupGauge(row.hpGauge, self:getGroupHpStyle(hpPct), hpPct, hpText)
end

function ArjUI:renderGroup()
  if not self.groupContainer or self.activeTab ~= "group" or not self:panelIsVisible("character") then return end
  self:cancelGroupPaint()
  self.groupPaintCount = (self.groupPaintCount or 0) + 1
  local members = self.state.group or {}
  local widgets = self.groupWidgets
  local size = self:panelFont("GROUP")
  local groupRowTop, groupRowHeight, groupRowStep = groupGeometry(size)

  -- Retire departing rows; the rest are reused so scrolling and callbacks stay.
  for i = #widgets, #members + 1, -1 do self:retireGroupWidget(i) end

  if #members == 0 then
    self:retireGroupWidget("header")
    if not widgets.solo then
      local soloLabel = Geyser.Label:new({ name = "ArjUI_GroupSolo", x = "2%", y = "2%", width = "90%", height = "40%" }, self.groupContainer)
      widgets.solo = { container = soloLabel }
    end
    local solo = widgets.solo.container
    if widgets.solo.size ~= size then
      solo:setFontSize(size)
      solo:resize("90%", math.max(80,groupRowHeight*3))
      widgets.solo.size = size
    end
    paintGroupLabel(solo, groupStyles.header, "── Group ──<br/>(solo)<br/>Type 'group &lt;name&gt;' to invite")
    fitScrollFill(self.groupFill, self.groupContainer, solo:get_height(), 20)
    return
  end
  self:retireGroupWidget("solo")

  if not widgets.header then
    widgets.header = { container = Geyser.Label:new({ name = "ArjUI_GroupHeader", x = "2%", y = 0, width = "90%", height = 22 }, self.groupContainer) }
  end
  if widgets.header.size ~= size then
    widgets.header.container:setFontSize(size)
    widgets.header.container:resize("90%",groupRowTop-4)
    widgets.header.size = size
  end
  local sizeText = tostring(self.state.groupSize or #members)
  if (self.state.groupMax or 0) > 0 then sizeText = sizeText .. "/" .. self.state.groupMax end
  paintGroupLabel(widgets.header.container, groupStyles.header, "── Group (" .. sizeText .. ") ──")

  -- Find the most hurt player (not NPC, in room) so their name can be highlighted
  local weakestIdx, weakestPct = nil, 100
  for i, mem in ipairs(members) do
    local hp = toNum(pick(mem, "hp", "health", "hitpoints"))
    local maxHp = toNum(pick(mem, "maxHp", "maxhp", "max_health", "hpmax"))
    if hp and maxHp and maxHp > 0 and mem.isNpc ~= true and mem.inRoom ~= false then
      local p = math.floor((hp / maxHp) * 100)
      if p < weakestPct then weakestIdx, weakestPct = i, p end
    end
  end
  if weakestPct >= 100 then weakestIdx = nil end

  -- Keep rows readable at every group size; overflow scrolls within the panel.
  for i, mem in ipairs(members) do
    local row = widgets[i]
    if not row then
      row = self:createGroupRow(i, groupRowTop, groupRowHeight, groupRowStep)
      widgets[i] = row
    end
    if row.size ~= size then
      row.container:move("2%",groupRowTop+(i-1)*groupRowStep)
      row.container:resize("90%",groupRowHeight)
      for _,widget in ipairs({row.nameLabel,row.mvLabel,row.posLabel,row.hpGauge}) do widget:setFontSize(size) end
      row.size = size
    end
    self:paintGroupRow(row, mem, i == weakestIdx)
  end
  fitScrollFill(self.groupFill, self.groupContainer, groupRowTop + (#members - 1) * groupRowStep + groupRowHeight, 20)
end

-- TAB SWITCHING
function ArjUI:switchTab(tabName)
  if not self.tabPanels[tabName] then return end
  local refresh = self.activeTab == tabName
  if not refresh then
    self.activeTab = tabName
    self:changeProtocolInterest()
    showTab(self.tabPanels, tabName)
    if tabName=="gear" then showTab(self.gearViews, self.activeGearTab) end
    self:updateTabStyles()
    self:renderActiveTab()
  end
  local s = self.state
  local data = {
    stats=s.statsRaw, spells=s.spellList, inv=s.inventory, eq=s.equipment,
    ship=s.ship and (s.ship.contacts or s.ship.textContacts),
  }
  local view = tabName=="gear" and self.activeGearTab or tabName
  if refresh or not data[view] then self:requestTabData(view) end
end

local function styleTabs(buttons, active)
  local activeStyle = "background-color: #16140f; border: 1px solid #5a4b37; border-top: 1px solid #8c6e46; border-bottom: none; color: #e6e6e6; font-size: 8px; font-weight: bold;"
  local inactiveStyle = "background-color: #0a0908; border: 1px solid #3c3832; color: #8a7a5a; font-size: 8px;"
  for name, btn in pairs(buttons) do
    btn:setStyleSheet(name == active and activeStyle or inactiveStyle)
  end
end

function ArjUI:updateTabStyles()
  styleTabs(self.tabButtons, self.activeTab)
  styleTabs(self.roomTabs, self.activeRoomTab)
  styleTabs(self.gearTabs, self.activeGearTab)
end

-- CHAT TAB SWITCHING
function ArjUI:switchChatTab(tabName)
  if self.activeChatTab == tabName then return end
  
  -- Hide current panel
  if self.chatPanels[self.activeChatTab] then
    self.chatPanels[self.activeChatTab]:hide()
  end
  
  -- Show new panel
  self.activeChatTab = tabName
  if self.chatPanels[tabName] then
    self.chatPanels[tabName]:show()
  end
  if self.chatUnread and self:panelIsVisible("chat") then self.chatUnread[tabName] = nil end
  
  self:updateChatTabStyles()
end

-- Count channel lines that arrive in a tab other than the one being read.
-- TELLS counts come from the private conversations instead (see chatTabUnread).
function ArjUI:noteChatUnread(tabName)
  if not self.chatUnread or (tabName == self.activeChatTab and self:panelIsVisible("chat")) then return end
  self.chatUnread[tabName] = (self.chatUnread[tabName] or 0) + 1
  self:updateChatTabStyles()
end

function ArjUI:chatTabUnread(tabName)
  if tabName == "tells" then
    local total = 0
    for _, chat in pairs(self.privateChats or {}) do total = total + (chat.unread or 0) end
    return total
  end
  return self.chatUnread and self.chatUnread[tabName] or 0
end

function ArjUI:updateChatTabStyles()
  if not self.chatTabs then return end
  local activeStyle = "background-color: #16140f; border: 1px solid #5a4b37; border-top: 1px solid #8c6e46; border-bottom: none; color: #e6e6e6; font-size: 7px; font-weight: bold;"
  local inactiveStyle = "background-color: #0a0908; border: 1px solid #3c3832; color: #706050; font-size: 7px;"
  local unreadStyle = "background-color: #0a0908; border: 1px solid #8c6e46; color: #d4af37; font-size: 7px; font-weight: bold;"
  
  for name, btn in pairs(self.chatTabs) do
    local unread = self:chatTabUnread(name)
    local label = self.chatTabLabels and self.chatTabLabels[name] or name:upper()
    -- A gold bullet fits the narrow tabs at every geometry; the count is in the tooltip.
    -- Geyser keeps the last echo colour, so always pass one.
    if unread > 0 then label = "•" .. label end
    if btn.arjLabel ~= label then
      btn:echo("<center>" .. label .. "</center>", unread > 0 and "#d4af37" or "white")
      btn.arjLabel = label
    end
    local tip = unread > 0 and string.format("%d new message%s", unread, unread == 1 and "" or "s") or nil
    if btn.arjTip ~= tip then
      if tip then btn:setToolTip(tip) else btn:resetToolTip() end
      btn.arjTip = tip
    end
    if name == self.activeChatTab then
      btn:setStyleSheet(activeStyle)
    elseif unread > 0 then
      btn:setStyleSheet(unreadStyle)
    else
      btn:setStyleSheet(inactiveStyle)
    end
  end
end

function ArjUI:renderActiveTab()
  if self.activeTab == "group" then
    self:renderGroup()
  elseif self.activeTab == "stats" then
    self:renderStats()
  elseif self.activeTab == "gear" then
    if self.activeGearTab=="eq" then self:renderEq() else self:renderInventory() end
  elseif self.activeTab == "spells" then
    self:renderSpells()
  elseif self.activeTab == "who" then
    self:renderWho()
  elseif self.activeTab == "ship" then
    self:renderShip()
  end
end

function ArjUI:renderStats()
  self.statsBox:clear()
  local s = self.state
  self.statsBox:cecho("<dim_gray>── Live Stats ──\n\n")
  -- Identity (Char.Status: sent on login and level change)
  if self.playerName or s.charLevel then
    local ident = self.playerName or "You"
    if s.charLevel then ident = ident .. string.format(" <dim_gray>L<white>%d", s.charLevel) end
    if s.charClass and s.charClass ~= "" then ident = ident .. " <gold>" .. s.charClass end
    if s.charRace and s.charRace ~= "" then ident = ident .. " <dim_gray>(" .. s.charRace .. ")" end
    self.statsBox:cecho("<white>" .. ident .. "\n")
    if s.charGuild and s.charGuild ~= "" then
      self.statsBox:cecho("<dim_gray>Guild: <dark_orange>" .. s.charGuild .. "\n")
    end
    self.statsBox:cecho("\n")
  end
  self.statsBox:cecho(string.format("<medium_sea_green>HP: <white>%d<dim_gray>/<white>%d\n", s.hp or 0, s.hpmax or 0))
  if s.usesMana == false then
    self.statsBox:cecho("<steel_blue>Mana: <dim_gray>n/a\n")
  else
    self.statsBox:cecho(string.format("<steel_blue>Mana: <white>%d<dim_gray>/<white>%d\n", s.mana or 0, s.manamax or 0))
  end
  self.statsBox:cecho(string.format("<khaki>Move: <white>%d<dim_gray>/<white>%d\n", s.move or 0, s.movemax or 0))
  local tnl = tnlDisplay(s)
  self.statsBox:cecho("<medium_orchid>TNL: <white>" .. tnl .. "\n")
  self.statsBox:cecho(string.format("<dim_gray>Position: <white>%s\n", s.position or "unknown"))
  if s.fighting then
    self.statsBox:cecho(string.format("<dim_gray>Fighting: <indian_red>%s\n", s.fighting))
  end
  -- Coins (Char.Vitals: platinum/gold/silver/copper)
  local c = s.coins or {}
  self.statsBox:cecho(string.format("<dim_gray>Coins: <white>%dp <gold>%dg <light_gray>%ds <sandy_brown>%dc\n",
    c.platinum or 0, c.gold or 0, c.silver or 0, c.copper or 0))
  self.statsBox:cecho(string.format("<dim_gray>Area: <cyan>%s\n", s.area or "Unknown"))
  self.statsBox:cecho(string.format("<dim_gray>Room: <white>%s\n", s.room or "Unknown"))
  -- Quest (Quest.Status)
  local q = s.quest
  if q then
    local line = stripColors(q.target)
    if q.type == "kill" and q.killRequired then
      line = string.format("%s <dim_gray>(%d/%d)", line, q.killCount or 0, q.killRequired)
    end
    if q.remaining then line = line .. string.format(" <dim_gray>(%d more today)", q.remaining) end
    if q.mapBought then line = line .. " <dim_gray>[map]" end
    self.statsBox:cecho("\n<dim_gray>Quest: <gold>" .. line .. "\n")
  end
  self.statsBox:cecho("\n<dim_gray>Click tab to send 'score'\n")
end

function ArjUI:renderInventory()
  if self:renderOwnerItems(self.invBox,"inv","inventory") then return end
  self.invBox:clear()
  local inv = self.state.inventory
  
  if inv and inv.lines and #inv.lines > 0 then
    if inv.header then
      self.invBox:decho("<128,128,128>" .. stripColors(inv.header) .. "\n\n")
    end
    for _, itemLine in ipairs(inv.lines) do
      local coloredLine = durisToDecho(itemLine)
      self.invBox:decho(coloredLine .. "\n")
    end
  else
    self.invBox:cecho("<dim_gray>── Inventory ──\n\n")
    self.invBox:cecho("<dim_gray>(click tab to refresh)\n")
  end
end

function ArjUI:renderEq()
  if self:renderOwnerItems(self.eqBox,"eq","equipment") then return end
  self.eqBox:clear()
  local eq = self.state.equipment
  
  if eq and eq.lines and #eq.lines > 0 then
    self.eqBox:decho("<128,128,128>── Equipment ──\n\n")
    for _, eqLine in ipairs(eq.lines) do
      local coloredLine = durisToDecho(eqLine)
      self.eqBox:decho(coloredLine .. "\n")
    end
  else
    self.eqBox:cecho("<dim_gray>── Equipment ──\n\n")
    self.eqBox:cecho(eq and "<dim_gray>You aren't wearing anything!\n" or "<dim_gray>(click tab to refresh)\n")
  end
end

local spellCommands = {
  memorize=true, pray=true, commune=true, deforest=true,
  assimilate=true, tupor=true, focus=true, will=true,
}

-- Server pager prompt (src/net/prompt.c). Paging is on by default with a
-- 40-line screen, so a caster's personal list or a full memorize reply spans pages.
local pagerPattern = "^%[Return to continue, %(q%)uit, %(r%)efresh, %(b%)ack, or page number %(%d+/%d+%)%]$"

local spellColors = {
  text = {200, 200, 200}, heading = {200, 170, 110}, circle = {120, 160, 220},
  dim = {120, 115, 105}, future = {110, 110, 110},
}

local function spellLineColor(view, text)
  if view=="spells" then
    if text:match("^>====%[") then return spellColors.heading end
    if text:match("^%d+%a%a CIRCLE:$") then return spellColors.circle end
    if text:find("[future circle]",1,true) then return spellColors.future end
    if text:match(" is your spell interface$") or text:match("^See: spells ") then return spellColors.dim end
    return spellColors.text
  end
  if text:match(":$") or text:match("^You can ") then return spellColors.heading end
  return spellColors.text
end

function ArjUI:renderSpells()
  local s, box = self.state, self.spellsBox
  local command = s.spellCommand
  self.spellTabs.interface:setToolTip(command=="will" and "Show will syntax."
    or command and ("Run " .. command .. " to show prepared spells and open slots.")
    or "Show your spell preparation (memorize, pray, commune...).")
  self.spellTabs.spells:setToolTip("List every spell your character knows (spells).")
  styleTabs(self.spellTabs, s.spellView)
  box:clear()
  local function say(r, g, b, text)
    box:setFgColor(r, g, b)
    box:echo(text .. "\n")
  end
  local loading = self.spellCapture and self.spellCapture.deadline>getEpoch()
  local lines
  if s.spellView=="spells" then
    lines = s.spellList
    if not lines then
      say(128, 128, 128, loading and "Loading your spells..." or "Click SPELLS while in game to list your spells.")
    end
  elseif command=="will" then
    say(200, 170, 110, "── WILL ──")
    say(200, 200, 200, "Use will '<spell>' [target] in the command line.")
  elseif s.spellOutput then
    if command then say(200, 170, 110, "── " .. command:upper() .. " ──") end
    lines = s.spellOutput
  elseif command then
    say(128, 128, 128, loading and ("Running " .. command .. "...")
      or ("Click INTERFACE to run " .. command .. " and show your prepared spells."))
  elseif s.spellList then
    local hint = self.game=="newduris" and not s.nonCaster and "Type your preparation command (for example, memorize or pray) to show its reply."
    say(128, 128, 128, hint or "This character has no spell interface.")
  else
    say(128, 128, 128, loading and "Loading your spell interface..."
      or "Click INTERFACE while in game to show your prepared spells.")
  end
  for _, text in ipairs(lines or {}) do
    local color = spellLineColor(s.spellView, text)
    say(color[1], color[2], color[3], text)
  end
  box:setFgColor(200, 200, 200)
end

-- runAfter: a deliberate INTERFACE click that first has to learn the command.
-- passive: the player typed the command; only watch its reply.
function ArjUI:requestSpellOutput(command, runAfter, passive)
  if not self.initialDataRequested then return end
  local active = self.spellCapture
  if active and active.deadline>getEpoch() then
    -- An INTERFACE click during catalog discovery runs the command when it is learned.
    if runAfter and active.command=="spells" then active.runAfter = true end
    return
  end
  self.spellCapture = {command=command, deadline=getEpoch()+8, lines={}, runAfter=runAfter, passive=passive}
  if not passive then send(command) end
  self:renderSpells()
end

-- Keep the panel in step when the player types spells, mem, pray, comm, ...
function ArjUI:watchSpellCommand(command)
  local request = self.spellCapture
  if request and request.waiting then
    -- The player owns this pager. Return shows the next page; any other input
    -- quits or reorders it (show_string in src/net/modify.c).
    if tostring(command or ""):match("^%s*$") then request.waiting, request.deadline = nil, getEpoch()+8
    else self.spellCapture = nil; self:renderSpells() end
    return -- The pager consumes this input; it never runs as a command.
  end
  local word = tostring(command or ""):lower():match("^%s*(%a+)%s*$")
  if not word then return end
  local interface = self.state.spellCommand
  if word=="spells" then
    self:requestSpellOutput("spells", false, true)
  elseif self.game=="newduris" and #word>=3 then
    for name in pairs(spellCommands) do
      if name~="will" and name:sub(1,#word)==word then
        self:requestSpellOutput(name,false,true)
        return
      end
    end
  elseif interface and interface~="will" and #word>=3 and interface:sub(1, #word)==word then
    self:requestSpellOutput(interface, false, true)
  end
end

function ArjUI:selectSpellView(name)
  local s = self.state
  s.spellView = name
  if name=="spells" then
    self:requestSpellOutput("spells")
  elseif s.spellCommand=="will" then -- luacheck: ignore 542
    -- Mana casters have nothing to prepare.
  elseif s.spellCommand then
    self:requestSpellOutput(s.spellCommand)
  elseif not s.spellList then
    self:requestSpellOutput("spells", true)
  end
  self:renderSpells()
end

local function isSpellInterfaceStart(command,text)
  if command=="memorize" or command=="pray" then
    return text=="You have memorized the following spells:"
      or text=="You are currently memorizing the following spells:"
      or text=="You are currently praying for the following spells:"
      or text:match("^You can memorize ") or text:match("^You can pray ")
      or text=="The gods ignore you." or text=="You aren't trained in magic."
      or text=="Try using Assimilate in this form."
  end
  return text=="You currently have the following spell slots available:"
    or text=="The powers of the dark ignore you..."
    or text=="The forces of nature ignore you..."
    or text=="You wave your hands trying to absorb the forces of nature."
    or text=="You have no idea how to even begin."
    or text=="You don't know how to do that!"
end

function ArjUI:captureSpellLine(text)
  local request = self.spellCapture
  if not request then return end
  local s, lines = self.state, request.lines
  if getEpoch()>request.deadline or #lines>=1024 then
    self.spellCapture = nil
    self:renderSpells()
    return
  end
  -- Nothing on this socket continues the reply until the player answers the pager.
  if request.waiting then return end
  if text:match(pagerPattern) then
    -- Only a reply already being collected can own the pager.
    if #lines==0 then return end
    request.paged = true
    if lines[#lines]=="" then lines[#lines] = nil end
    if request.passive then
      -- Wait for the player's answer, however long they read the page.
      request.waiting, request.deadline = true, math.huge
    else
      request.deadline = getEpoch()+8
      deleteLine()
      -- A real blank command reaches the pager on Mudlet 4.19.1 as well.
      expandAlias("", false)
    end
    return
  end
  if request.paged then
    request.paged = nil
    if text=="" then return end
  end
  if (isPrompt and isPrompt()) or text:match("^%s*<%s*%d+h") then
    -- Prompts can belong to commands already queued ahead of this request.
    if #lines==0 then return end
    self.spellCapture = nil
    while lines[#lines]=="" do lines[#lines] = nil end
    if request.rustCatalog then
      s.spellList=lines
      s.nonCaster=lines[1]=="Duh! You aren't of the casting type!"
      if s.nonCaster then s.spellCommand,s.spellOutput=nil,nil end
    elseif request.command~="spells" then
      s.spellOutput=lines
      if self.game=="newduris" and (lines[1]:match("^You can ") or lines[1]:match("^You currently have ")
          or lines[1]:match("^You have memorized ") or lines[1]:match("^You are currently ")) then s.spellCommand=request.command end
    end
    self:renderSpells()
    return
  end
  if request.command=="spells" then
    if #lines==0 then
      local owner=text:match("^>====%[ (%S+) | .+ | Max Circle %d+ %]====<$")
      if owner then
        if self.playerName and owner:lower()~=self.playerName:lower() then return end
      elseif self.game=="newduris" and (text:match("^%d+%a%a CIRCLE:$") or text=="Duh! You aren't of the casting type!") then
        request.rustCatalog=true
      else return end
    end
    local command = text:match("^(%l+) is your spell interface$")
    if spellCommands[command] then request.interface = command end
    if text=="See: spells <class or specialization> | spells info <spell name>" then
      self.spellCapture = nil
      while lines[#lines]=="" do lines[#lines] = nil end
      if s.spellCommand~=request.interface then s.spellOutput = nil end
      s.spellList, s.spellCommand = lines, request.interface
      if request.runAfter and s.spellCommand and s.spellCommand~="will" then
        self:requestSpellOutput(s.spellCommand)
      else
        self:renderSpells()
      end
      return
    end
  elseif #lines==0 and not isSpellInterfaceStart(request.command,text) then
    return
  end
  lines[#lines+1] = text
end

function ArjUI:renderWho()
  self.whoBox:clear()
  local who = self.state.whoList
  
  if who and who.lines and #who.lines > 0 then
    self.whoBox:decho("<128,128,128>── Who's Online ──\n\n")
    for _, whoLine in ipairs(who.lines) do
      local coloredLine = durisToDecho(whoLine)
      self.whoBox:decho(coloredLine .. "\n")
    end
  else
    self.whoBox:cecho("<dim_gray>── Who's Online ──\n\n")
    self.whoBox:cecho("<dim_gray>(click tab to refresh)\n")
  end
end

-- Both servers send newest-first snapshots with a generic shield icon.
-- Some beneficial spells contain the same words as harmful effects.
local beneficialAffects = {["slow poison"]=true, ["path of frost"]=true}
local debuffPatterns = {
  "blind", "poison", "curse", "disease", "plague", "slow", "weak",
  "fear", "stun", "paralyze", "silence", "confuse", "charm", "sleep",
  "bleed", "burn", "frost", "shock", "drain", "doom", "hex", "jinx"
}

local function isDebuff(name)
  local lower = name:lower()
  if beneficialAffects[lower] then return false end
  for _, pattern in ipairs(debuffPatterns) do
    if lower:find(pattern, 1, true) then return true end
  end
  return false
end

local function affectColumns(box)
  -- Leave space for the scrollbar and the final wrap cell.
  return math.max(1, math.floor((box:get_width()-20) / calcFontSize(box.name))-1)
end

local function paintAffects(box, entries, columns, color)
  box:clear()
  if #entries == 0 then
    box:cecho("<dim_gray>(none)")
    return
  end
  -- Mudlet follows the bottom of a console. Keep the newest effects there,
  -- with no trailing blank row, even when only one line fits.
  local rows, row = {}, ""
  for i=#entries,1,-1 do
    local text = entries[i]
    if row ~= "" and #row + 3 + #text > columns then
      rows[#rows+1], row = row, ""
    end
    row = row == "" and text or row .. "   " .. text
  end
  rows[#rows+1] = row
  box:setFgColor(unpack(color))
  box:echo(table.concat(rows, "\n"))
end

function ArjUI:renderAffects(layoutOnly)
  local left, right = affectColumns(self.buffsBox), affectColumns(self.debuffsBox)
  if layoutOnly and self.buffColumns == left and self.debuffColumns == right then return end
  self.buffColumns, self.debuffColumns = left, right
  local buffs, debuffs = {}, {}
  local function add(name, duration)
    if type(name) ~= "string" or name == "" then return end
    local list = isDebuff(name) and debuffs or buffs
    local seconds = tonumber(duration)
    if seconds and seconds >= 60 then
      name = string.format("%s (%dm)", name, math.floor(seconds / 60))
    end
    list[#list+1] = name
  end

  local affects = self.state.affects
  if #affects > 0 then
    for _, aff in ipairs(affects) do
      if type(aff) == "table" then
        add(aff.name, aff.duration or aff.time or aff.remaining)
      else
        add(aff)
      end
    end
  else
    for name, info in pairs(affects) do
      add(name, type(info) == "table" and info.duration or info)
    end
  end
  labelSet(self.buffsHeader, "✦ BUFFS (" .. #buffs .. ")")
  labelSet(self.debuffsHeader, "☠ DEBUFFS (" .. #debuffs .. ")")
  paintAffects(self.buffsBox, buffs, left, {60,179,113})
  paintAffects(self.debuffsBox, debuffs, right, {205,92,92})
end

function ArjUI:renderTime()
  if not self.timeLabel then return end
  local t = self.state.timeOfDay
  local icon, color, text
  if t == "day" then
    icon, color, text = "☀", "#e0c060", "Day"
  elseif t == "night" then
    icon, color, text = "☾", "#8080c0", "Night"
  elseif t == "dawn" then
    icon, color, text = "🌅", "#e0a060", "Dawn"
  elseif t == "dusk" then
    icon, color, text = "🌇", "#c08060", "Dusk"
  else
    icon, color, text = "?", "#a0a0b0", "Unknown"
  end
  self.timeLabel:setStyleSheet(string.format(
    "background-color: transparent; color: %s; font-size: 10px; qproperty-alignment: 'AlignCenter';", color))
  self.timeLabel:echo(icon .. " " .. text)
  self.timeLabel:setToolTip(t and "Click for the full time report" or "Game time unavailable; click for the time report")
end

function ArjUI:renderAll()
  self:renderVitals()
  self:renderTNLBar()
  self:renderRoom()
  self:renderMobs()
  self:renderItems()
  self:renderPlayers()
  self:renderTarget()
  self:renderTank()
  self:renderGroup()
  self:renderAffects()
  self:renderTellContacts()
  self:renderTime()
end

-- ============================================================
-- COMMAND OUTPUT CAPTURE SYSTEM
-- ============================================================
-- Capture system for inv/eq/who output using registerAnonymousEventHandler
function ArjUI:setupCaptureTriggers()
  -- Use sysDataSendRequest to detect when we send commands, then capture output
  -- Instead, we'll use a line-by-line approach with the main trigger system
  
  -- Kill any existing capture triggers
  if self.captureTriggerIds then
    for _, id in ipairs(self.captureTriggerIds) do
      killTrigger(id)
    end
  end
  self.captureTriggerIds = {}
  
  -- Inventory header trigger
  local invId = tempTrigger("You are carrying:", function()
    if ArjUI:ownerItemsSupported() then return end
    ArjUI.state.invCapture = { lines = {}, header = matches[1] or line }
    ArjUI.state.capturing = "inv"
    ArjUI.state.captureCount = 0
    ArjUI.state.capturedLines = {}  -- Reset dedup hash
  end)
  table.insert(self.captureTriggerIds, invId)
  
  -- Equipment header trigger
  local eqId = tempTrigger("You are using:", function()
    if ArjUI:ownerItemsSupported() then return end
    ArjUI.state.eqCapture = { lines = {}, header = matches[1] or line }
    ArjUI.state.capturing = "eq"
    ArjUI.state.captureCount = 0
    ArjUI.state.capturedLines = {}  -- Reset dedup hash
  end)
  table.insert(self.captureTriggerIds, eqId)

  local emptyEqId = tempRegexTrigger("^You aren't wearing anything!$", function()
    if ArjUI:ownerItemsSupported() then return end
    ArjUI.state.equipment = { lines = {} }
    ArjUI.state.capturing = nil
    ArjUI:renderEq()
  end)
  table.insert(self.captureTriggerIds, emptyEqId)
  
  -- Who header trigger
  local whoId = tempTrigger("Listing of the Gods", function()
    ArjUI.state.whoCapture = { lines = {} }
    ArjUI.state.capturing = "who"
    ArjUI.state.captureCount = 0
    ArjUI.state.capturedLines = {}  -- Reset dedup hash
  end)
  table.insert(self.captureTriggerIds, whoId)
  
  -- Generic line capture - fires on every line when capturing
  -- Use a hash to prevent duplicates
  local lineId = tempRegexTrigger(".+", function()
    if not ArjUI.state.capturing then return end
    local currentLine = matches[1] or line
    
    -- Check for prompt (end of capture)
    if (isPrompt and isPrompt()) or currentLine:match("^%s*<%s*%d+h") then
      ArjUI:finishCapture()
      return
    end
    
    -- Capture based on type
    if ArjUI.state.capturing == "inv" then
      -- Duris item short descriptions need not start with an article. Keep
      -- capitalized names, bare names and grouped counts such as "[2] boots".
      if currentLine:match("%S") and not currentLine:match("^You are carrying:") then
        table.insert(ArjUI.state.invCapture.lines, currentLine)
        ArjUI.state.captureCount = (ArjUI.state.captureCount or 0) + 1
      end
    elseif ArjUI.state.capturing == "eq" then
      if currentLine:match("^<[^>]+>") then
        table.insert(ArjUI.state.eqCapture.lines, currentLine)
        ArjUI.state.captureCount = (ArjUI.state.captureCount or 0) + 1
      end
    elseif ArjUI.state.capturing == "who" then
      -- Capture player lines [level class], listing headers, counts, etc.
      if currentLine:match("^%s*%[") or currentLine:match("^%s*Listing of the Mortals") or
         currentLine:match("^There are %d+") or currentLine:match("^Total visible") or 
         currentLine:match("^Record number") or currentLine:match("^<None>") or
         currentLine:match("^There are .* online") then
        table.insert(ArjUI.state.whoCapture.lines, currentLine)
        ArjUI.state.captureCount = (ArjUI.state.captureCount or 0) + 1
      end
    end
  end)
  table.insert(self.captureTriggerIds, lineId)
  
  -- Outgoing tell capture removed - GMCP handles outgoing tells via "You -> PlayerName" format
  -- No need for text trigger since GMCP Comm.Channel already captures both incoming and outgoing
end

-- Handle outgoing tells (sent by player)
function ArjUI:handleOutgoingTell(target, text, snapshots)
  local name = target:lower()
  local displayName = target:sub(1,1):upper() .. target:sub(2):lower()
  
  -- Add to contacts
  self:addTellContact(displayName)
  
  -- Add message to history as outgoing
  self:addPrivateChatMessage(name, "You", text, true, snapshots)
end

function ArjUI:finishCapture()
  local captureType = self.state.capturing
  self.state.capturing = nil
  
  if captureType == "inv" then
    self.state.inventory = self.state.invCapture
    self:renderInventory()
  elseif captureType == "eq" then
    self.state.equipment = self.state.eqCapture
    self:renderEq()
  elseif captureType == "who" then
    self.state.whoList = self.state.whoCapture
    self:renderWho()
  end
end

-- Request data when clicking on a tab - sends command to main console
function ArjUI:requestTabData(tabName)
  if self:atAccountMenu() then return end
  if tabName == "gear" then tabName=self.activeGearTab end
  if (tabName=="inv" or tabName=="eq") and self:ownerItemsSupported() then
    self.itemLocation=nil
    self:changeProtocolInterest(true)
    if (self.protocolActive or {})["Char.Items"] then
      self:queueOwnerItemsGet()
    end
    self:renderInventory(); self:renderEq()
    return
  end
  if tabName == "spells" then
    -- Opening the panel never runs the interface command: it can resume
    -- preparation. The read-only list tells INTERFACE which command to offer.
    if self.state.spellView=="spells" or not self.state.spellList then
      self:requestSpellOutput("spells")
    end
  elseif tabName == "stats" then
    send("score")
  elseif tabName == "who" then
    send("who")
  elseif tabName == "inv" then
    send("inv")
  elseif tabName == "eq" then
    send("eq")
  elseif tabName == "ship" then
    send("look ship")
  end
end

-- ============================================================
-- SETTINGS (persisted to arjui_settings.json)
-- ============================================================

ArjUI.settingsDefaults = {
  compactHeader = false,  -- quiet gradient instead of Stormwatch; same slim frame and workspace
  keypad = true,          -- numpad movement keys
  chatTimestamps = true,  -- [hh:mm] prefix on chat lines
  timestamps = false,     -- Mudlet's per-line time column in GAME OUTPUT
  damageTracker = true,   -- per-fight / session damage tracking
  scanFormat = true,      -- rewrite 'scan' output into aligned columns
  alerts = true,          -- console banners for notable events
  expTracker = true,      -- '+exp' notices with kills-to-level estimate
  chatGag = false,        -- drop chat lines from GAME OUTPUT (they stay in the chat tabs and Mudlet's log)
}

function ArjUI:loadSettings()
  self.settings = {}
  self.shipMode, self.f3Paused = "bridge", false
  self.outputFontSize = self.OUTPUT_FONT.default
  self.panelFontSizes = {}
  for k, v in pairs(self.settingsDefaults) do self.settings[k] = v end
  local data=self:readProfileJSON(getMudletHomeDir().."/arjui_settings.json")
  self.gameMode = data and gameOrigins[data.gameMode] and data.gameMode or "auto"
  self.mapSourceMode = data and gameOrigins[data.mapSourceMode] and data.mapSourceMode or "auto"
  self.sound = self:normalizeSound(data and data.sound)
  self.music = self:normalizeMusic(data and data.music)
  if data then
    self.shipMode = data.shipMode=="details" and "details" or "bridge"
    self.f3Paused = data.f3Paused == true
    self.outputFontSize = normalizeFont("GAME OUTPUT",data.outputFontSize)
    if type(data.panelFontSizes)=="table" then
      for name,value in pairs(data.panelFontSizes) do
        if fontPanels[name] and name~="GAME OUTPUT" then
          if finite(tonumber(value)) then self.panelFontSizes[name]=normalizeFont(name,value) end
        end
      end
    end
    for k, v in pairs(data) do
      if self.settingsDefaults[k] ~= nil then self.settings[k] = (v == true) end
    end
  end
end

function ArjUI:saveSettings()
  local path = getMudletHomeDir() .. "/arjui_settings.json"
  local data = {}; for key,value in pairs(self.settings or self.settingsDefaults) do data[key]=value end
  data.gameMode=self.gameMode
  data.mapSourceMode=self.mapSourceMode
  data.shipMode=self.shipMode or "bridge"
  if self.f3Paused then data.f3Paused = true end
  data.outputFontSize = normalizeFont("GAME OUTPUT",self.outputFontSize)
  data.panelFontSizes = self.panelFontSizes
  if self.sound then data.sound = self:normalizeSound(self.sound) end
  if self.music then data.music = self:normalizeMusic(self.music) end
  return self:writeProfileJSON(path,data,"UI settings")
end

-- The main window's clock button cannot reach a mini-console; this setting
-- drives Mudlet's same timestamp column on GAME OUTPUT (Mudlet 4.x may lack it).
function ArjUI:applyTimestamps()
  if not (self.console and enableTimeStamps and disableTimeStamps) then return end
  if self.settings.timestamps then enableTimeStamps(self.console.name) else disableTimeStamps(self.console.name) end
  self:wrapOutput()
end

-- Mudlet draws the time column ("hh:mm:ss.zzz ", 13 characters) inside the
-- console, but Geyser's auto-wrap measures the whole width: without this the
-- end of every full row is drawn past the right edge.
function ArjUI:wrapOutput()
  local console = self.console
  if not console then return end
  Geyser.MiniConsole.resetAutoWrap(console)
  if console.wrapAt then
    -- Geyser measures fractional layout pixels. Qt can clip the final cell at
    -- the scrollbar when that calculation lands exactly on the viewport edge.
    local clock = self.settings.timestamps and enableTimeStamps and 13 or 0
    setWindowWrap(console.name, math.max(1, console.wrapAt - clock - 1))
  end
end

function ArjUI:setSetting(key, on)
  if self.settingsDefaults[key] == nil then return false end
  local prior=self.settings[key]
  self.settings[key] = on
  if not self:saveSettings() then
    self.settings[key]=prior
    return false
  end
  if key == "keypad" then self:setupKeypad() end
  if key == "timestamps" then self:applyTimestamps() end
  if key == "chatGag" then self.chatGagQueue=nil end
  if key=="damageTracker" then self.combatStopped=nil; self:changeProtocolInterest() end
  if key == "compactHeader" then
    self:applyBackground()
    self:layout()
  end
  return true
end

local function fmtNum(n)
  n = math.floor(tonumber(n) or 0)
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

local function fmtDuration(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  local h = math.floor(seconds / 3600)
  local m = math.floor((seconds % 3600) / 60)
  local s = seconds % 60
  if h > 0 then return string.format("%dh%02dm%02ds", h, m, s) end
  if m > 0 then return string.format("%dm%02ds", m, s) end
  return string.format("%ds", s)
end

function ArjUI:note(text)
  -- An alias's own echoed command precedes its reply.
  self:mirrorMain()
  if self.console then self:appendOutput(cecho, text .. "<reset>\n") else cecho(text .. "<reset>\n") end
end

-- ============================================================
-- PORTED INTELLIGENCE
-- Display-only helpers adapted from the community "lielz scripts"
-- collection (2015-2024). Nothing here sends game commands on its own
-- except the numpad keys, which only fire when the player presses them.
-- ============================================================

function ArjUI:teardownPorted()
  for _, id in ipairs(self.portTriggers or {}) do pcall(function() killTrigger(id) end) end
  self.portTriggers = {}
  for _, id in ipairs(self.portKeys or {}) do pcall(function() killKey(id) end) end
  self.portKeys = {}
  if self.scanTimer then pcall(function() killTimer(self.scanTimer) end); self.scanTimer = nil end
end

function ArjUI:setupPorted()
  self:teardownPorted()
  self.portTriggers = {}
  self.portKeys = {}
  self:setupDamageTracker()
  self:setupScanFormatter()
  self:setupAlerts()
  self:setupCastTracker()
  self:setupShipText()
  self:setupKeypad()
end

local function addTrigger(self, pattern, fn)
  local id = tempRegexTrigger(pattern, fn)
  table.insert(self.portTriggers, id)
  return id
end

-- ------------------------------------------------------------
-- EXPERIENCE TRACKER (GMCP Char.Vitals exp/tnl)
-- ------------------------------------------------------------

function ArjUI:resetExpTracker()
  local s = self.state
  s.exp, s.expThreshold, s.lastExpGain = nil, nil, nil
  s.expRevision = (s.expRevision or 0) + 1
end

function ArjUI:trackExp(exp, tnl, threshold)
  local s = self.state
  local prev, previousThreshold = s.exp, s.expThreshold
  s.exp, s.expThreshold = exp, threshold
  -- A changed threshold makes the delta incomparable even across separate receives.
  if threshold and previousThreshold and threshold ~= previousThreshold then return end
  if not prev or exp <= prev then return end
  local gained, revision = exp - prev, s.expRevision
  -- Vitals can precede the Status that announces a rollover in the same GMCP burst.
  self:after(0, function()
    if s.expRevision ~= revision then return end
    s.lastExpGain = gained
    self:renderTNLBar()
    if not (self.settings and self.settings.expTracker) then return end
    local msg = string.format("<gold>[+%s exp]", fmtNum(gained))
    if tnl and tnl > 0 then
      local more = math.ceil(tnl / gained)
      msg = msg .. string.format(" <dim_gray>%s to level, about %d more like that", fmtNum(tnl), more)
    end
    self:note(msg)
  end)
end

-- ------------------------------------------------------------
-- DAMAGE TRACKER
-- Sources: GMCP Combat.Update.round (preferred) or the server's
-- "[Damage: N ]" display lines on servers without rounds. Once a round
-- stream is observed it remains authoritative across fights: the server may
-- flush the final text damage AFTER its GMCP combat-end packet.
-- ------------------------------------------------------------

function ArjUI:setupDamageTracker()
  self.damage = self.damage or {
    fight = 0, fightHits = 0,
    session = 0, sessionHits = 0, sessionStart = os.time(),
    lastHit = 0, source = nil,
  }
  addTrigger(self, "\\[Damage:\\s*(\\d+)\\s*\\]", function()
    local damage = ArjUI.damage
    if damage.source == "gmcp" or (damage.gmcpAvailable and damage.source ~= "text") then return end
    for n in string.gmatch(line or "", "%[Damage:%s*(%d+)%s*%]") do
      ArjUI:addDamage(tonumber(n), "text")
    end
  end)
  addTrigger(self, "^(?:GMCP data streaming disabled\\.|GMCP off\\. No game data will be sent over GMCP\\.)$", function()
    ArjUI.damage.gmcpAvailable, ArjUI.damage.source = false, nil
    ArjUI:retireProtocolActions()
  end)
  addTrigger(self, "^You receive your share of experience\\.$", function() ArjUI:endFight() end)
  addTrigger(self, "^.+ is dead! R\\.I\\.P\\.$", function() ArjUI:endFight() end)
  self:renderDamage()
end

function ArjUI:addDamage(n, source)
  if not n or n <= 0 then return end
  if not (self.settings and self.settings.damageTracker) then return end
  local d = self.damage
  if d.source and d.source ~= source then return end
  d.source = source
  d.fight = d.fight + n
  d.fightHits = d.fightHits + 1
  d.session = d.session + n
  d.sessionHits = d.sessionHits + 1
  d.lastHit = n
  if n > (d.lastBest or 0) then d.lastBest = n end
  self:renderDamage()
end

function ArjUI:endFight()
  local d = self.damage
  if not d or d.fight <= 0 then return end
  if self.settings and self.settings.damageTracker then
    self:note(string.format("<gold>[Fight damage: %s in %d hits, best %s]", fmtNum(d.fight), d.fightHits, fmtNum(d.lastBest or 0)))
  end
  d.fight, d.fightHits, d.lastBest = 0, 0, 0
  d.source = nil
  self:renderDamage()
end

function ArjUI:renderDamage()
  if not self.damageLabel then return end
  local d = self.damage or { fight = 0 }
  if d.fight > 0 then
    self.damageLabel:echo(string.format("<center>⚔ %s%s</center>", fmtNum(d.fight),(d.incomplete or (self.game=="newduris" and d.source=="text")) and "*" or ""))
  else
    self.damageLabel:echo("<center>⚔ DMG</center>")
  end
  self.damageLabel:setToolTip(d.incomplete and "Damage history is incomplete; the event stream stopped or changed process." or self:damageSourceLabel())
end

function ArjUI:damageSourceLabel()
  local source=self.damage and self.damage.source
  if self.game=="newduris" and not (self.protocolActive or {})["Duris.Combat"] and source~="gmcp" then
    return source=="text" and "Displayed damage (partial; may include pets or observed hits)" or "No attributable damage received"
  end
  return source or "Outgoing applied damage"
end

function ArjUI:reportDamage(reset)
  local d = self.damage
  if reset then
    self.damage = { fight = 0, fightHits = 0, session = 0, sessionHits = 0, sessionStart = os.time(), lastHit = 0, source = d and d.source or nil, gmcpAvailable = d and d.gmcpAvailable or nil, incomplete = self.combatStopped==true }
    self:renderDamage()
    self:note("<cyan>[ArjUI] Damage counters reset.")
    return
  end
  local elapsed = os.time() - (d.sessionStart or os.time())
  local dps = elapsed > 0 and d.session / elapsed or 0
  self:note(string.format("<gold>[Damage] <white>%s<dim_gray> total in %s (%d hits, %.1f dmg/s). Current fight: <white>%s<dim_gray>. Source: %s",
    fmtNum(d.session), fmtDuration(elapsed), d.sessionHits, dps, fmtNum(d.fight), self:damageSourceLabel()))
end

-- ------------------------------------------------------------
-- SCAN FORMATTER
-- "A Drow Elf who is not far off to your east." becomes
-- "[E ] 2  A Drow Elf" with distance and direction coloured, and a
-- per-direction summary line follows the last scan line.
-- ------------------------------------------------------------

local scanDistance = {
  ["close by"]            = { 1, 255, 80, 80 },
  ["not far off"]         = { 2, 255, 150, 60 },
  ["a brief walk away"]   = { 3, 100, 210, 100 },
  ["rather far off"]      = { 4, 90, 150, 255 },
  ["in the distance"]     = { 5, 180, 120, 230 },
  ["almost out of sight"] = { 6, 130, 130, 200 },
}
local scanDirShort = {
  north = "N", south = "S", east = "E", west = "W",
  northeast = "NE", northwest = "NW", southeast = "SE", southwest = "SW",
  above = "U", below = "D",
}
local scanDirOrder = { "N", "NE", "E", "SE", "S", "SW", "W", "NW", "U", "D" }

function ArjUI:setupScanFormatter()
  self.scanCounts = {}
  addTrigger(self, "^You quickly scan the area\\.$", function() ArjUI.scanCounts = {} end)
  local function scanRow()
    if not (ArjUI.settings and ArjUI.settings.scanFormat) then return end
    local who, dist = matches[2], matches[3]
    local bearing=matches[4] or ""
    local dir=bearing:match("^to your (%a+)$") or bearing:match("^(%a+)")
    local d = scanDistance[dist]
    local short = scanDirShort[dir or ""]
    if not d or not short then return end
    local tag = string.format("[%-2s]", short)
    local text = string.format("%s %d  %s", tag, d[1], who)
    selectCurrentLine()
    replace(text)
    selectSection(0, #tag)
    setFgColor(150, 200, 255)
    selectSection(#tag + 1, 1)
    setFgColor(d[2], d[3], d[4])
    deselect()
    local c = ArjUI.scanCounts[short] or { n = 0, nearest = 99 }
    c.n = c.n + 1
    if d[1] < c.nearest then c.nearest = d[1] end
    ArjUI.scanCounts[short] = c
    if ArjUI.scanTimer then pcall(function() killTimer(ArjUI.scanTimer) end) end
    ArjUI.scanTimer = tempTimer(0.4, function() if ArjUI then ArjUI:summarizeScan() end end)
  end
  local range="(close by|not far off|a brief walk away|rather far off|in the distance|almost out of sight) (to your (?:north|south|east|west|northeast|northwest|southeast|southwest)|(?:above|below)(?: you)?)\\.?$"
  addTrigger(self, "^(.+) who is "..range, scanRow)
  addTrigger(self, "^You see (.+?) "..range, function()
    local figure=matches[2]:lower()
    if self.game=="newduris" and not (figure:find("crowd",1,true) or figure:match("^%d+ ") or figure:find("silhouettes",1,true)) then
      scanRow()
    end
  end)
end

function ArjUI:summarizeScan()
  self.scanTimer = nil
  local parts, plain, total = {}, {}, 0
  for _, dir in ipairs(scanDirOrder) do
    local c = self.scanCounts[dir]
    if c then
      total = total + c.n
      table.insert(parts, string.format("<white>%s<dim_gray>:%d (nearest %d)", dir, c.n, c.nearest))
      table.insert(plain, string.format("%s:%d (nearest %d)", dir, c.n, c.nearest))
    end
  end
  self.scanCounts = {}
  if total == 0 then return end
  self:note(string.format("<cyan>[Scan] <white>%d<dim_gray> seen · %s", total, table.concat(parts, " · ")))
  if ArjAuto and ArjAuto.onScanSummary then pcall(function() ArjAuto:onScanSummary(total, plain) end) end
end

-- ------------------------------------------------------------
-- ALERT BANNERS
-- ------------------------------------------------------------

ArjUI.alertPatterns = {
  { "^Your glowing sanctuary fades\\.$",                         "SANCTUARY DOWN",        "<white:red>" },
  { "^Your burning hellfire fades\\.$",                          "HELLFIRE DOWN",         "<white:red>" },
  { "^You feel your skin soften and return to normal\\.$",       "STONE SKIN DOWN",       "<white:dark_red>" },
  { "^Your heroic urges slowly fade away\\.$",                   "HEROISM DOWN",          "<white:dark_red>" },
  { "^You feel yourself return to normal as your rage abates\\.$", "RAGE OUT",            "<white:dark_red>" },
  { "^Your battle frenzy fades\\.$",                             "WAR CRY OUT",           "<white:dark_red>" },
  { "knocks your weapon from your grasp!",                       "YOU WERE DISARMED",     "<yellow:red>" },
  { "forces your weapon out of your hands with a fancy disarming maneuver\\.", "YOU WERE DISARMED", "<yellow:red>" },
  { "^You make a grave error in judgement, and lose control of your weapon\\.", "YOU DROPPED YOUR WEAPON", "<yellow:red>" },
  { "^You fail miserably in your attempt to disarm",             "DISARM FAILED",         "<white:dark_red>" },
  { "^You make a great effort, and send ",                       "DISARM SUCCESS",        "<white:dark_green>" },
  { "^You feel an icy eye watching you\\.$",                     "SOMEONE IS SCRYING YOU", "<white:purple>" },
  { "^You finish your song\\.$",                                 "SONG FINISHED",         "<white:blue>" },
  { "^Uh oh\\.\\. how did the song go, anyway\\?$",              "SONG FAILED",           "<white:red>" },
  { "^You feel your skill in (.+) improving\\.$",                "SKILL UP: %1",          "<black:gold>" },
  { "^(.+) has set off your frost beacon at (.+)$",              "FROST BEACON: %1 at %2", "<black:cyan>" },
  { "^There are (.+) tracks going (.+)\\.$",                     "TRACKS: %1 going %2",   "<black:khaki>" },
}

function ArjUI:setupAlerts()
  for _, a in ipairs(self.alertPatterns) do
    local pattern, label, style = a[1], a[2], a[3]
    addTrigger(self, pattern, function()
      if not (ArjUI.settings and ArjUI.settings.alerts) then return end
      local text = label:gsub("%%(%d)", function(i) return matches[tonumber(i) + 1] or "" end)
      ArjUI:note(string.format("\n%s ══ %s ══", style, text))
      ArjUI:playSound("alert")
    end)
  end
end

-- ------------------------------------------------------------
-- SPELL CASTING PROGRESS
-- Duris prints the cast lifecycle as text (src/net/sparser.c): a start line,
-- "Casting: <spell> ***" progress lines (one * per remaining step, printed
-- only when a skill roll passes, or always for psionicists, mindflayers,
-- druids and blighters), then a completion or abort line. VITALS shows it in
-- the PREP slot while a cast is in flight and returns to preparation after.
ArjUI.CAST_IDLE_SECONDS = 12   -- clear a cast that never resolves (target lost, lag, ...)
ArjUI.CAST_RESULT_SECONDS = 3  -- keep "done"/"aborted" visible briefly

ArjUI.CAST_LINES = {
  start = {
    "^You start chanting\\.\\.\\.$",
    "^You call forth your prepared spell\\.\\.\\.$",
    "^With the absence of sound, you begin using your hands to channel the weave\\.\\.\\.$",
  },
  progress = "^Casting: (.+?) ?(\\**)$",
  complete = {
    "^You complete your spell\\.\\.\\.$",
    "^Your mental manipulations become a reality\\.\\.\\.$",
  },
  abort = {
    "^You abort your spell before it's done!$",
    "^You abort your mental image before it has become reality!$",
    "^You abort your prayer before it's done!$",
  },
}

-- cast 'fireball' target / c 'fireball' / will 'mind blast' -> spell name
function ArjUI:watchCastCommand(command)
  local verb, spell = tostring(command or ""):lower():match("^%s*(%a+)%s+'([^']+)'")
  if spell and (verb == "will" or ("cast"):sub(1, #verb) == verb) then
    self.pendingCastSpell = spell
  end
end

function ArjUI:castEvent(kind, spell, stars)
  local now = getEpoch()
  local cast = self.state.cast
  if kind == "start" then
    cast = { spell = self.pendingCastSpell, phase = "casting", at = now }
  elseif kind == "progress" then
    cast = cast and cast.phase == "casting" and cast or { phase = "casting" }
    cast.spell, cast.stars, cast.at = spell, #(stars or ""), now
  elseif kind == "complete" or kind == "abort" then
    cast = { spell = cast and cast.spell or self.pendingCastSpell, phase = kind == "complete" and "done" or "aborted", at = now }
  end
  if kind ~= "progress" then self.pendingCastSpell = nil end
  self.state.cast = cast
  self:scheduleCastExpiry()
  self:renderSpellPreparation()
end

function ArjUI:scheduleCastExpiry()
  if self.castTimer then
    killTimer(self.castTimer); self.timers[self.castTimer] = nil; self.castTimer = nil
  end
  local cast = self.state.cast
  if not cast then return end
  local wait = cast.phase == "casting" and self.CAST_IDLE_SECONDS or self.CAST_RESULT_SECONDS
  self.castTimer = self:after(wait, function()
    self.castTimer = nil
    self.state.cast = nil
    self:renderSpellPreparation()
  end)
end

function ArjUI:clearCast()
  if self.castTimer then
    killTimer(self.castTimer); self.timers[self.castTimer] = nil; self.castTimer = nil
  end
  self.state.cast, self.pendingCastSpell = nil, nil
end

-- Label text and tooltip while a cast is shown, or nil to show preparation.
function ArjUI:castDisplay()
  local cast = self.state.cast
  if not cast then return nil end
  local spell = cast.spell and stripColors(cast.spell) or nil
  local short = spell and (#spell > 11 and spell:sub(1, 10) .. "…" or spell) or nil
  if cast.phase == "done" then
    return (short or "CAST") .. " OK", (spell and ("Cast " .. spell) or "Spell") .. " complete."
  elseif cast.phase == "aborted" then
    return "ABORTED", (spell and ("Cast of " .. spell) or "Spell") .. " aborted."
  end
  local label = (short or "CASTING") .. (cast.stars and cast.stars > 0 and (" " .. string.rep("*", math.min(cast.stars, 6))) or "")
  local hint = "Casting " .. (spell or "a spell")
  if cast.stars then hint = hint .. string.format(" — %d step%s left", cast.stars, cast.stars == 1 and "" or "s") end
  return label, hint .. "."
end

function ArjUI:setupCastTracker()
  local L = self.CAST_LINES
  for _, pattern in ipairs(L.start) do
    addTrigger(self, pattern, function() if ArjUI then ArjUI:castEvent("start") end end)
  end
  addTrigger(self, L.progress, function() if ArjUI then ArjUI:castEvent("progress", matches[2], matches[3]) end end)
  for _, pattern in ipairs(L.complete) do
    addTrigger(self, pattern, function() if ArjUI then ArjUI:castEvent("complete") end end)
  end
  for _, pattern in ipairs(L.abort) do
    addTrigger(self, pattern, function() if ArjUI then ArjUI:castEvent("abort") end end)
  end
end

-- ------------------------------------------------------------
-- SHIP PANEL
-- GMCP Ship.Info / Ship.Contacts when the server sends them, with the
-- text "Contact listing" output as a fallback. Click the SHIP tab to
-- send 'look contacts'.
-- ------------------------------------------------------------

function ArjUI:resetShip(departed)
  if self.shipPaintTimer then killTimer(self.shipPaintTimer); self.timers[self.shipPaintTimer]=nil; self.shipPaintTimer=nil end
  self.state.ship = { skills = {}, departed = departed == true }
  self.shipSelection = nil
  self.shipDirty=true
end

local function shipCopy(value)
  if type(value) ~= "table" then return value end
  local copy = {}
  for k,v in pairs(value) do copy[k] = shipCopy(v) end
  return copy
end

function ArjUI:acceptShipContacts(packet)
  local s = self.state.ship
  s.contactGeneration=(s.contactGeneration or 0)+1
  s.contacts = shipCopy(type(packet.contacts) == "table" and packet.contacts or packet)
  if type(packet.contacts)=="table" then s.heading, s.speed = packet.heading, packet.speed end
  s.textContacts, s.textCapture, s.target, s.targetName = nil, nil, nil, nil
  for _,contact in ipairs(s.contacts) do
    if type(contact) == "table" and contact.you_targeting == true then s.target, s.targetName = contact.id, contact.name end
  end
end

function ArjUI:setupShipText()
  if not self.state.ship then self:resetShip() end
  local ship = function() return ArjUI.state.ship end
  local function fallback() local s=ship(); return not s.info and not s.departed and s end
  addTrigger(self, "^Contact listing\\s+H:\\s*(\\S+)\\s+S:\\s*(\\S+)", function()
    local s = fallback(); if not s then return end
    s.heading, s.speed = matches[2], matches[3]
    s.textContacts = {}
    s.contactGeneration=(s.contactGeneration or 0)+1
    s.textCapture = true
    ArjUI:renderShipIfActive()
  end)
  addTrigger(self, "^\\[([^\\]]+)\\]\\s+(.+?)\\s+X:\\s*(-?\\d+)\\s+Y:\\s*(-?\\d+)\\s+R:\\s*(\\S+)\\s+B:\\s*(\\S+)\\s+H:\\s*(\\S+)\\s+S:\\s*(\\S+)\\s*\\|([FPRS*])([FPRS*])([FSDA]?)\\s*$", function()
    local s = fallback(); if not s or not s.textCapture then return end
    s.textContacts = s.textContacts or {}
    local side = "unknown"
    selectString("[", 1)
    if isAnsiFgColor(11) then side = "good" elseif isAnsiFgColor(9) then side = "evil"
    elseif isAnsiFgColor(8) then side = "undead" elseif isAnsiFgColor(13) then side = "squid" end
    selectString(matches[2],1); local targeting=isAnsiFgColor(15)
    selectString(matches[3],1); local ours=isAnsiFgColor(10)
    deselect()
    table.insert(s.textContacts, {
      id = matches[2], name = matches[3], x = matches[4], y = matches[5],
      range = tonumber(matches[6]) or matches[6], bearing = matches[7], heading = matches[8], speed = matches[9],
      facing = matches[10], pointing = matches[11], arc=matches[10]..matches[11],
      status=({F="flying",S="sinking",D="docked",A="anchored"})[matches[12]], side = side,
      targeting_you=targeting,you_targeting=ours,
    })
    if ours then s.target=matches[2] end
    ArjUI:renderShipIfActive()
  end)
  addTrigger(self, "^You board (.+)$", function() if ship().info then return end; ArjUI:resetShip(); ship().name = matches[2]; ship().status = "aboard"; ArjUI:renderShipIfActive() end)
  addTrigger(self, "^You disembark this ship\\.$", function() ArjUI:resetShip(true); ArjUI:renderShipIfActive() end)
  addTrigger(self, "^Your ship has completed docking procedures\\.$", function() local s=fallback(); if s then s.status = "docked"; ArjUI:renderShipIfActive() end end)
  addTrigger(self, "^The first officer reports everything is in order and the ship is ready to go\\.$", function() local s=fallback(); if s then s.status = "under way"; ArjUI:renderShipIfActive() end end)
  addTrigger(self, "^Captain:\\s*(\\w+)", function() local s=fallback(); if s then s.captain = matches[2]; ArjUI:renderShipIfActive() end end)
  addTrigger(self, "(?:Speed Range:\\s*0-(\\d+)|^This ship can only go from 0 to (\\d+)\\.$)", function()
    if not fallback() then return end
    local v = matches[2]
    if not v or v == "" then v = matches[3] end
    ship().maxSpeed = v
    ArjUI:renderShipIfActive()
  end)
  addTrigger(self, "^(Deck|Guns|Repair) skill:\\s+(\\d+)", function()
    if ship().departed then return end
    local s, name, val = ship(), matches[2], tonumber(matches[3])
    local prev = s.skills[name]
    if prev and val > prev then ArjUI:note(string.format("<cyan>[Ship] %s skill +%d (now %d)", name, val - prev, val)) end
    s.skills[name] = val
    ArjUI:renderShipIfActive()
  end)
  addTrigger(self, "^Locked onto \\[(.+)\\]: (.+)$", function() local s=fallback(); if s then s.target = matches[2]; s.targetName=matches[3]; ArjUI:renderShipIfActive() end end)
  addTrigger(self, "^Target Cleared\\.$", function() local s=fallback(); if s then s.target = nil; s.targetName=nil; ArjUI:renderShipIfActive() end end)
end

function ArjUI:onShipInfo()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Ship or not gmcp.Ship.Info then return end
  if not self.state.ship then self:resetShip() end
  local info = gmcp.Ship.Info
  if type(info) ~= "table" then return end
  if next(info) == nil then self:resetShip(true) else
    local s = self.state.ship
    local key = type(info.shipKey) == "string" and info.shipKey or nil
    local pending = s.pendingContacts
    if key ~= s.shipKey or (not key and s.info and info.id ~= nil and s.info.id ~= nil and
        (info.id ~= s.info.id or (info.id=="**" and info.name ~= s.info.name))) then
      self:resetShip(); s = self.state.ship
    end
    s.info, s.shipKey, s.departed = shipCopy(info), key, false
    s.name, s.captain, s.status = nil, info.captain~="" and info.captain or nil, nil
    s.maxSpeed = toNum(pick(info,"maxSpeed","max_speed","speedMax"))
    if pending and pending.shipKey == key then self:acceptShipContacts(pending) end
    s.pendingContacts = nil
  end
  self:renderShipIfActive()
end

function ArjUI:onShipContacts()
  if self:atAccountMenu() then return end
  if not gmcp or not gmcp.Ship or not gmcp.Ship.Contacts then return end
  if not self.state.ship then self:resetShip() end
  local c = gmcp.Ship.Contacts
  if type(c) ~= "table" then return end
  local s = self.state.ship
  if self.game=="newduris" and s.departed and c.shipKey==nil then return end
  if type(c.shipKey) == "string" and c.shipKey ~= s.shipKey then
    s.pendingContacts = shipCopy(c)
    return
  end
  if s.shipKey and c.shipKey == nil and next(c.contacts or c) ~= nil then return end
  self:acceptShipContacts(c)
  self:renderShipIfActive()
end

function ArjUI:renderShipIfActive()
  self.shipDirty=true
  if self.shipPaintTimer or self.activeTab~="ship" or not self:panelIsVisible("character") then return end
  self.shipPaintTimer=self:after(0,function()
    self.shipPaintTimer=nil
    if self.activeTab=="ship" and self:panelIsVisible("character") then self:renderShip() end
  end)
end

local function sortedKeys(t)
  local keys = {}
  for k in pairs(t) do table.insert(keys, k) end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

local function shipSideColor(contact)
  local side = tostring(pick(contact, "race", "side", "alignment", "racewar", "faction") or ""):lower()
  if contact.sunk == true then return "<royal_blue>" end
  if side:find("evil") then return "<indian_red>" end
  if side:find("good") then return "<khaki>" end
  if side == "undead" then return "<medium_purple>" end
  if side == "squid" then return "<orchid>" end
  if contact.hostile == true then return "<indian_red>" end
  return "<light_gray>"
end

local function shipPlain(value)
  return value==nil and "?" or stripColors(tostring(value))
end

local function shipHTML(value)
  return shipPlain(value):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;"):gsub("'","&#39;")
end

local shipArcs={{"bow","Forward"},{"port","Port"},{"starboard","Starboard"},{"stern","Rear"}}

function ArjUI:setupShipBridge()
  local actions={
    {"Bridge",function() self.shipMode="bridge"; self:saveSettings(); self:renderShip() end},
    {"Details",function() self.shipMode="details"; self:saveSettings(); self:renderShip() end},
    {"Copy details",function() self:renderShip(); setClipboardText(self.shipDetailsText or "") end},
    {"Bearing glass",function() self.shipPlotOpen=not self.shipPlotOpen; self:renderShip() end},
    {"Look ship",function() send("look ship") end},
    {"Look crew",function() send("look crew") end},
    {"Contacts",function() send("look contacts") end},
  }
  for i,action in ipairs(actions) do
    local button=Geyser.Label:new({name="ArjUI_ShipAction"..i,x=0,y=0,width=40,height=21},self.shipRoot)
    button:echo("<center>"..action[1].."</center>")
    button:setClickCallback(action[2]); self.shipControls[i]=button
  end
end

function ArjUI:reconcileShipViews()
  if not self.shipRoot or self.activeTab~="ship" then return end
  if self.shipMode=="details" then self.shipPage:hide(); self.shipBox:show()
  else
    self.shipBox:hide(); self.shipPage:show()
    for _,widget in pairs(self.shipWidgets or {}) do if not widget.shipUsed then widget:hide() end end
  end
end

function ArjUI:shipView()
  local s=self.state.ship or {}; local info=type(s.info)=="table" and s.info or {}
  local b=type(info.bridge)=="table" and info.bridge or {}
  local contacts={}
  for i,c in ipairs(s.contacts or s.textContacts or {}) do
    if type(c)=="table" then contacts[#contacts+1]={data=c,index=i} end
  end
  table.sort(contacts,function(a,c)
    local ra=tonumber(pick(a.data,"range","distance","r")) or math.huge
    local rb=tonumber(pick(c.data,"range","distance","r")) or math.huge
    if ra~=rb then return ra<rb end
    local ia,ib=tostring(pick(a.data,"id","num","number") or ""),tostring(pick(c.data,"id","num","number") or "")
    if ia~=ib then return ia<ib end
    return a.index<c.index
  end)
  local slots={}
  for _,kind in ipairs({{"weapons","Weapon"},{"equipment","Equipment"}}) do
    for _,item in ipairs(type(info[kind[1]])=="table" and info[kind[1]] or {}) do
      if type(item)=="table" then slots[#slots+1]={kind=kind[2],data=item} end
    end
  end
  for _,item in ipairs(type(info.cargo)=="table" and type(info.cargo.items)=="table" and info.cargo.items or {}) do
    if type(item)=="table" then slots[#slots+1]={kind="Cargo",data=item} end
  end
  table.sort(slots,function(a,c) return (tonumber(a.data.slot) or math.huge)<(tonumber(c.data.slot) or math.huge) end)
  local target
  if b.target~=nil then target=type(b.target)=="table" and b.target or nil
  elseif s.target then
    target={id=s.target,name=s.targetName}
    for _,entry in ipairs(contacts) do if entry.data.you_targeting then target={id=entry.data.id,name=entry.data.name}; break end end
  end
  return {state=s,info=info,bridge=b,contacts=contacts,slots=slots,target=target,
    contactsKnown=type(s.contacts)=="table" or type(s.textContacts)=="table",
    textDerived=not s.info and (s.name~=nil or s.status~=nil or s.textContacts~=nil or s.captain~=nil or next(s.skills or {})~=nil),
    heading=s.heading or pick(info,"heading","course"),speed=s.speed or info.speed,
    name=pick(info,"name","ship","shipName") or s.name,
    maxSpeed=pick(info,"maxSpeed","max_speed","speedMax") or s.maxSpeed}
end

function ArjUI:renderShipBridge()
  local v=self:shipView(); local info,b,s=v.info,v.bridge,v.state
  local renderedContactGeneration=s.contactGeneration
  if self.shipSelection and self.shipSelection.slot~=nil then
    local selected
    for _,entry in ipairs(v.slots) do if entry.data.slot==self.shipSelection.slot then selected=entry.data end end
    if selected then self.shipSelection.arc=selected.position else self.shipSelection=nil end
  end
  local width=math.max(140,self.shipRoot:get_width())
  local wide=width>=720; local contentW=width-20
  local textSize=self:panelFont("SHIP")
  local cellW,cellH=calcFontSize(textSize)
  local lineH,charW=math.max(16,cellH),math.max(7,cellW)
  local gaugeCharW=math.max(7,(calcFontSize(9))) -- the hull diagram labels stay at 9pt
  local function pair(a,c) return shipPlain(a).."/"..shipPlain(c) end
  local function slotText(entry)
    local item=entry.data
    local text="["..shipPlain(item.slot).."] "..entry.kind.." · "..shipPlain(item.name)
    if entry.kind=="Cargo" then
      return text.."\nCrates "..shipPlain(item.crates).." · Invoice "..shipPlain(item.invoicePrice).." · Contraband "..(item.contraband==true and "Yes" or item.contraband==false and "No" or "?")
    end
    if entry.kind=="Weapon" then text=text.."\nPosition "..shipPlain(item.positionLabel or item.position).." · Ammo "..pair(item.ammo,item.maxAmmo)..(tonumber(item.ammo)==0 and " · Out of ammo" or "").." · Destroyed "..(item.destroyed==true and "Yes (bridge **)" or item.destroyed==false and "No" or "?") end
    return text.."\nDamage "..shipPlain(item.damage).." · Server status "..shipPlain(item.statusText).."\nTimer counter "..shipPlain(item.timer).." · Timer ready "..(item.ready==true and "Yes" or item.ready==false and "No" or "?")
  end
  local function contactText(c)
    local arc=c.arc or (c.facing and c.pointing and c.facing..c.pointing)
    local ours,theirs=tostring(arc):match("^([FPRS])([FPRS])$"); local names={F="Forward",P="Port",S="Starboard",R="Rear"}
    return "["..shipPlain(pick(c,"id","num","number")).."] "..shipPlain(pick(c,"name","ship"))..
      "\nX/Y "..pair(c.x,c.y).." · Range "..shipPlain(pick(c,"range","distance","r")).." · Bearing "..shipPlain(pick(c,"bearing","b")).."°"..
      "\nHeading "..shipPlain(pick(c,"heading","h")).."° · Speed "..shipPlain(pick(c,"speed","s"))..
      "\nArc "..shipPlain(arc)..(ours and " · our "..names[ours].." / their "..names[theirs] or "")..
      "\nAllegiance "..shipPlain(pick(c,"race","side","alignment","racewar","faction") or "unknown").." · "..shipPlain(c.status or "")..(c.sunk and " · sunk (legacy)" or "")..
      (c.you_targeting and " · our lock" or "")..(c.targeting_you and " · targeting us" or "")
  end
  local function wrapped(value,w,charWidth)
    local columns=math.max(6,math.floor((w-12)/charWidth)); local lines={}
    for raw in (shipPlain(value).."\n"):gmatch("([^\n]*)\n") do
      local line=""
      for word in raw:gmatch("%S+") do
        if #line>0 and #line+1+#word>columns then lines[#lines+1]=line; line="" end
        while #word>columns do
          -- Server names are UTF-8; break only at character boundaries.
          local cut=columns
          while cut>1 and word:byte(cut+1) and word:byte(cut+1)>=128 and word:byte(cut+1)<192 do cut=cut-1 end
          lines[#lines+1]=word:sub(1,cut); word=word:sub(cut+1)
        end
        line=line..(#line>0 and " " or "")..word
      end
      lines[#lines+1]=line
    end
    local html={}; for _,line in ipairs(lines) do html[#html+1]=shipHTML(line) end
    return table.concat(html,"<br>"),#lines
  end
  for _,widget in pairs(self.shipWidgets) do widget.shipUsed=false end
  local bottom=0
  local function label(key,x,y,w,h,html,callback,css)
    bottom=math.max(bottom,y+h)
    local widget=self.shipWidgets[key]
    if not widget then
      widget=Geyser.Label:new({name="ArjUI_Ship_"..key,x=x,y=y,width=w,height=h},self.shipPage)
      self.shipWidgets[key]=widget
    end
    widget.shipUsed=true
    local geometry=table.concat({x,y,w,h},":")
    if widget.shipGeometry~=geometry then widget:move(x,y); widget:resize(w,h); widget.shipGeometry=geometry end
    local style="background-color:#12110f; color:#d8cfbd; border:1px solid #443b2c; padding:3px; font-family:monospace; font-size:9pt;"..(css or "")
    if widget.shipStyle~=style then widget:setStyleSheet(style); widget.shipStyle=style end
    if widget.shipHTML~=html then widget:echo(html,"nocolor"); widget.shipHTML=html end
    widget:setClickCallback(callback or function() end); widget:show()
    return widget
  end
  local function block(key,x,y,w,text,callback,css)
    local html,lines=wrapped(text,w,charW)
    local h=lines*lineH+8
    local widget=label(key,x,y,w,h,html,callback,css)
    if tonumber(widget.fontSize)~=textSize then widget:setFontSize(textSize) end
    return y+h+4
  end
  local function title(key,x,y,w,text) return block(key,x,y,w,text,nil,"color:#c7a76c;background-color:#211c14;font-weight:bold;") end
  local actionH=width>=600 and 23 or 46
  if self.shipActionHeight~=actionH then
    self.shipPage:move(0,actionH); self.shipPage:resize("100%","100%-"..actionH.."px")
    self.shipBox:move(0,actionH); self.shipBox:resize("100%","100%-"..actionH.."px")
    self.shipActionHeight=actionH
  end
  for i,button in ipairs(self.shipControls) do
    local x,y,w
    if width>=600 then w=width/7; x=(i-1)*w; y=0
    elseif i<=4 then w=width/4; x=(i-1)*w; y=0
    else w=width/3; x=(i-5)*w; y=23 end
    button:move(x,y); button:resize(w-2,21)
    local captions=width>=600 and {"Bridge","Details","Copy details","Bearing glass","Look ship","Look crew","Contacts"} or {"Bridge","Details","Copy","Plot","Look ship","Look crew","Contacts"}
    if button.shipCaption~=captions[i] then button:echo("<center>"..captions[i].."</center>"); button.shipCaption=captions[i] end
    local active=(i==1 and self.shipMode~="details") or (i==2 and self.shipMode=="details") or (i==4 and self.shipPlotOpen)
    button:setStyleSheet("background-color:"..(active and "#40301e" or "#15120e")..";border:1px solid #6b5433;color:#e1c894;font-size:8pt;")
  end
  local y=4
  y=title("identity",0,y,contentW,v.name or "Captain's Table")
  y=block("identityDetails",0,y,contentW,"["..shipPlain(info.id).."]  "..shipPlain(info.status or s.status).."\nCaptain "..shipPlain(info.captain or s.captain).." · Frags "..shipPlain(info.frags)..(v.textDerived and "\nIncludes text-derived facts" or ""))
  if v.target then y=block("target",0,y,contentW,"Locked target ["..shipPlain(v.target.id).."] "..shipPlain(v.target.name)) end
  local populated=v.name or next(info) or v.heading~=nil or v.speed~=nil or #v.contacts>0 or next(s.skills or {}) or s.captain or s.status or v.target
  if not populated or s.departed then
    block("empty",0,y,contentW,"Board a ship. Look ship, Look crew and Contacts request the original read-only reference text.")
  else
    local top=y; local leftW=wide and math.floor((contentW-12)/2) or contentW
    local rightX,rightW=wide and leftW+12 or 0,wide and contentW-leftW-12 or contentW
    y=title("hullTitle",0,y,leftW,"HULL · ARMOR / INTERNAL STRUCTURE")
    local hullY=y; local arcW=wide and math.floor(leftW*.34) or leftW
    local positions=wide and {{leftW*.25,hullY,leftW*.5},{0,hullY+104,arcW},{leftW-arcW,hullY+104,arcW},{leftW*.25,hullY+216,leftW*.5}} or
      {{0,hullY,leftW},{0,hullY+110,leftW},{0,hullY+220,leftW},{0,hullY+330,leftW}}
    if wide then
      label("hullArt",leftW*.37,hullY+86,leftW*.26,132,"<center>↑<br>BOW<br>│<br>MAST<br>│<br>STERN</center>",nil,"border:2px solid #80613c;border-radius:32px;background-color:#242016;color:#a78c60;")
    end
    for i,arc in ipairs(shipArcs) do
      local a=type(info.armor)=="table" and info.armor[arc[1]] or {}
      local h=type(info.internal)=="table" and info.internal[arc[1]] or {}
      a,h=type(a)=="table" and a or {},type(h)=="table" and h or {}
      local x,ay,w=unpack(positions[i]); local selected=self.shipSelection and self.shipSelection.arc==arc[1]
      local function gauge(layer,values,gy)
        local n,m=tonumber(values[1]),tonumber(values[2]); local color,condition="#9b968b","Unknown"
        if n and m and m>0 then
          color,condition="#7aa889","Sound"
          if n<math.floor(m/3) then color,condition="#ce7974","Critical" elseif n<math.floor(m*2/3) then color,condition="#d4b56e","Damaged" end
        end
        local text=layer.." "..pair(values[1],values[2]).." · "..condition
        local html=wrapped(text,w,gaugeCharW)
        label(arc[1]..layer,x,gy,w,38,html,function() self.shipSelection={arc=arc[1]}; self:renderShip() end,"color:"..color..";border:"..(selected and "2px solid #d6b679" or "1px solid #443b2c")..";")
        label(arc[1]..layer.."track",x,gy+38,w,3,"",nil,"padding:0;background-color:#302b24;border:none;")
        if n and m and m>0 then label(arc[1]..layer.."fill",x,gy+38,math.max(0,math.min(1,n/m))*w,3,"",nil,"padding:0;border:none;background-color:"..color..";") end
      end
      label(arc[1].."name",x,ay,w,18,"<center>"..arc[2].."</center>",nil,"padding:0;color:#d6b679;border:none;")
      gauge("Armor",a,ay+18); gauge("Hull",h,ay+59)
    end
    y=hullY+(wide and 320 or 440)
    y=block("sail",0,y,leftW,"Rigging / sail "..pair(info.sail,info.maxSail))
    label("sailTrack",0,y,leftW,4,"",nil,"padding:0;border:none;background-color:#302b24;")
    local sail,maxSail=tonumber(info.sail),tonumber(info.maxSail)
    if sail and maxSail and maxSail>0 then label("sailFill",0,y,math.max(0,math.min(1,sail/maxSail))*leftW,4,"",nil,"padding:0;border:none;background-color:#a58b5b;") end
    y=y+8
    y=title("railsTitle",0,y,leftW,"ARMAMENT ARCS · local inspection")
    for _,entry in ipairs(v.slots) do
      if self.shipSelection and self.shipSelection.slot==entry.data.slot then
        y=block("slotInspector",0,y,leftW,slotText(entry),nil,"border:2px solid #d6b679;")
      end
    end
    for _,arc in ipairs({{"bow","Forward"},{"port","Port"},{"starboard","Starboard"},{"stern","Rear"},{"hold","Unmapped / hold"}}) do
      y=block("rail"..arc[1],0,y,leftW,arc[2],nil,self.shipSelection and self.shipSelection.arc==arc[1] and "border-color:#d6b679;" or nil)
      local count=0; local perRow=math.max(1,math.floor(leftW/54))
      for _,entry in ipairs(v.slots) do local item=entry.data
        local position=({bow=true,port=true,starboard=true,stern=true})[item.position] and item.position or "hold"
        if entry.kind=="Weapon" and position==arc[1] then
          local slot=item.slot; local by=y+math.floor(count/perRow)*25
          label("badge"..shipPlain(slot),(count%perRow)*54,by,51,22,"<center>["..shipHTML(slot).."]</center>",function() self.shipSelection={slot=slot,arc=position}; self:renderShip() end,"padding:0;color:#e1c894;"..(self.shipSelection and self.shipSelection.arc==position and "border:2px solid #d6b679;" or ""))
          count=count+1
        end
      end
      y=y+math.ceil(count/perRow)*25
    end
    local leftBottom=y
    y=wide and top or y+8
    y=title("helmTitle",rightX,y,rightW,"HELM · ACTUAL / ORDERED")
    y=block("helmValues",rightX,y,rightW,"Heading "..shipPlain(v.heading).."° / Ordered "..shipPlain(b.setHeading).."°\nSpeed "..shipPlain(v.speed).." / Ordered "..shipPlain(b.setSpeed).." / Max "..shipPlain(v.maxSpeed).."\nContact range "..shipPlain(info.contactRange))
    local compassY=y; local cx=rightX+rightW/2; local cy=y+68
    label("compass",cx-64,y,128,128,"<center>N<br><br>W　 HELM　 E<br><br>S</center>",nil,"border:2px solid #80613c;border-radius:64px;color:#c2ab80;")
    local actual,ordered=tonumber(v.heading),tonumber(b.setHeading)
    local overlapping=actual and ordered and
      math.abs(math.sin(math.rad(actual))-math.sin(math.rad(ordered)))*45<18 and
      math.abs(math.cos(math.rad(actual))-math.cos(math.rad(ordered)))*45<18
    for _,mark in ipairs({{"actual",v.heading,overlapping and "●◇" or "●"},{"ordered",b.setHeading,"◇"}}) do
      local heading=tonumber(mark[2])
      if heading and not (overlapping and mark[1]=="ordered") then local angle=math.rad(heading%360)
        local markerWidth=overlapping and 36 or 18
        label("heading"..mark[1],cx+math.sin(angle)*45-markerWidth/2,cy-math.cos(angle)*45-9,markerWidth,18,mark[3],nil,"padding:0;border:none;background-color:transparent;color:#eed7a3;")
      end
    end
    y=compassY+134
    y=block("helmLegend",rightX,y,rightW,"● Actual  ◇ Ordered · North up")
    y=block("capacity",rightX,y,rightW,"Hull weight "..shipPlain(b.hullWeight).."\nWeight load "..pair(pick(b.load,"current"),pick(b.load,"max")).."\nCargo "..pair(pick(info.cargo,"current"),pick(info.cargo,"max")).." crates\nPassengers "..pair(info.people,info.maxPeople).."\nRepair stock "..shipPlain(info.repairStock))
    y=title("bearingTitle",rightX,y,rightW,"CONTACT BEARING GLASS")
    if not v.contactsKnown then y=block("plotUnknown",rightX,y,rightW,"Contacts not received") end
    local showPlot=wide or self.shipPlotOpen
    if showPlot then
      local size=math.min(250,rightW-8); local radius=size/2; local centerX=rightX+rightW/2; local centerY=y+radius
      local plotRadius=radius-14
      local maxRange=tonumber(info.contactRange) or 1
      for _,entry in ipairs(v.contacts) do maxRange=math.max(maxRange,tonumber(pick(entry.data,"range","distance","r")) or 0) end
      maxRange=math.max(1,maxRange)
      label("plot",centerX-plotRadius,centerY-plotRadius,plotRadius*2,plotRadius*2,"<center>N<br><br><br>W　 +　 E<br><br><br>S</center>",nil,"border:1px solid #80613c;border-radius:"..plotRadius.."px;background-color:#101613;color:#9eac9d;")
      label("plotRing",centerX-plotRadius/2,centerY-plotRadius/2,plotRadius,plotRadius,"",nil,"border:1px solid #3c5143;border-radius:"..math.floor(plotRadius/2).."px;background-color:transparent;")
      local groups={}
      for _,entry in ipairs(v.contacts) do
        local c=entry.data; local bearing,range=tonumber(pick(c,"bearing","b")),tonumber(pick(c,"range","distance","r"))
        if bearing and range and range>=0 then
          local angle=math.rad(bearing); local distance=range/maxRange*plotRadius
          local px,py=centerX+math.sin(angle)*distance,centerY-math.cos(angle)*distance
          local group
          for i=#groups,1,-1 do
            local candidate=groups[i]
            if math.abs(candidate.x-px)<40 and math.abs(candidate.y-py)<22 then
              if not group then group=candidate
              else
                for _,member in ipairs(candidate.entries) do table.insert(group.entries,member) end
                table.remove(groups,i)
              end
            end
          end
          if not group then group={x=px,y=py,entries={}}; groups[#groups+1]=group end
          table.insert(group.entries,entry)
        end
      end
      local number=0
      for _,group in ipairs(groups) do
        number=number+1
        local ids={}; for _,entry in ipairs(group.entries) do ids[#ids+1]=shipPlain(entry.data.id) end
        local ours,theirs=false,false
        for _,entry in ipairs(group.entries) do ours=ours or entry.data.you_targeting; theirs=theirs or entry.data.targeting_you end
        local flags=(ours and "◇" or "")..(theirs and "!" or "")
        local caption=(flags~="" and flags or "·")..(#ids>1 and tostring(#ids).."×" or ids[1])
        label("contactMarker"..number,group.x-18,group.y-10,40,22,shipHTML(caption),function()
          if self.state.ship~=s then return end
          local signatures,indices={},{}
          for _,entry in ipairs(group.entries) do signatures[#signatures+1]=shipPlain(entry.data.id).."\n"..shipPlain(entry.data.name); indices[#indices+1]=entry.index end
          self.shipSelection={contacts=signatures,contactIndices=indices,contactGeneration=renderedContactGeneration}; self:renderShip()
        end,"padding:0;background-color:#26352d;border-color:#a58b5b;color:#e8dbba;")
      end
      y=y+size+4
      y=block("plotRanges",rightX,y,rightW,"Rings "..string.format("%.1f / %.1f",maxRange/2,maxRange).." server range units")
    else y=block("plotCollapsed",rightX,y,rightW,"Use Bearing glass to expand the local plot. The full contact list is below.") end
    y=block("plotLegend",rightX,y,rightW,"North up · ◇ our lock · ! targeting us\nOverlapping markers reveal all contacts. Reported range includes altitude; this is a bearing/range diagram. X/Y are tactical coordinates about our 50/50 reference.")
    local signatures={}; for _,entry in ipairs(v.contacts) do local key=shipPlain(entry.data.id).."\n"..shipPlain(entry.data.name); signatures[key]=(signatures[key] or 0)+1 end
    local selected={}
    if self.shipSelection and self.shipSelection.contactGeneration==s.contactGeneration and self.shipSelection.contactIndices then
      for _,index in ipairs(self.shipSelection.contactIndices) do selected[index]=true end
    else
      for _,key in ipairs(self.shipSelection and self.shipSelection.contacts or {}) do
        if signatures[key]~=1 then selected={}; self.shipSelection=nil; break end
        for _,entry in ipairs(v.contacts) do if shipPlain(entry.data.id).."\n"..shipPlain(entry.data.name)==key then selected[entry.index]=true end end
      end
    end
    if self.shipSelection and self.shipSelection.contacts and not next(selected) then self.shipSelection=nil end
    for _,entry in ipairs(v.contacts) do
      if selected[entry.index] then y=block("contactInspector"..entry.index,rightX,y,rightW,contactText(entry.data),nil,"border:2px solid #d6b679;") end
    end
    y=math.max(y,leftBottom)+8
    y=title("manifestTitle",0,y,contentW,"ALL SLOTS · numbered manifest")
    local selectedSlot=self.shipSelection and self.shipSelection.slot
    for _,entry in ipairs(v.slots) do
      local item=entry.data; local slot=item.slot
      y=block("slot"..shipPlain(slot),0,y,contentW,slotText(entry),function() self.shipSelection={slot=slot,arc=item.position}; self:renderShip() end,selectedSlot==slot and "border:2px solid #d6b679;" or nil)
    end
    y=block("timerLegend",0,y,contentW,"Timers are server counters, not seconds or firing eligibility. Equipment timers have their own meaning.")
    y=title("crewTitle",0,y,contentW,"CREW WATCH")
    y=block("crew",0,y,contentW,shipPlain(info.crewType).." · Stamina "..pair(b.displayCrewStamina or info.crewStamina,info.maxCrewStamina).."\nRaw stamina "..shipPlain(info.crewStamina).." · "..shipPlain(b.crewStaminaBand))
    for _,skill in ipairs({{"sail","Deck"},{"guns","Guns"},{"repair","Repair"}}) do
      local chief=pick(info.chiefs,skill[1]); local mod=tonumber(pick(info.skillMods,skill[1]))
      y=block("crew"..skill[1],0,y,contentW,skill[2].." · Chief "..(chief=="" and "None" or shipPlain(chief)).."\nSkill "..shipPlain(pick(info.skills,skill[1]) or pick(s.skills,skill[2])).." · Modifier "..(mod and string.format("%+d",mod) or "?"))
    end
    y=title("contactsTitle",0,y,contentW,"CONTACTS ("..(v.contactsKnown and tostring(#v.contacts) or "?")..") · full ledger")
    for _,entry in ipairs(v.contacts) do
      local c=entry.data; local signature=shipPlain(c.id).."\n"..shipPlain(c.name)
      y=block("contact"..entry.index,0,y,contentW,contactText(c),function()
        if self.state.ship~=s then return end
        self.shipSelection={contacts={signature},contactIndices={entry.index},contactGeneration=renderedContactGeneration}; self:renderShip()
      end,selected[entry.index] and "border:2px solid #d6b679;" or nil)
    end
  end
  for _,widget in pairs(self.shipWidgets) do if not widget.shipUsed then widget:hide() end end
  fitScrollFill(self.shipFill,self.shipPage,bottom,20)
  self:reconcileShipViews()
end

function ArjUI:renderShip()
  if not self.shipBox or self.activeTab ~= "ship" or not self:panelIsVisible("character") then return end
  if self.shipPaintTimer then killTimer(self.shipPaintTimer); self.timers[self.shipPaintTimer]=nil; self.shipPaintTimer=nil end
  self.shipDirty=false; self.shipPaintCount=(self.shipPaintCount or 0)+1
  local box = self.shipBox
  if not box.shipScroll then
    local rows=getRowCount(box.name)
    box.shipScroll={top=math.max(0,box:getScroll()-rows),rows=rows}
  end
  box:clear()
  local s = self.state.ship or {}
  box:cecho("<dim_gray>── Ship ──\n")

  local info = type(s.info) == "table" and s.info or {}
  local bridge = type(info.bridge) == "table" and info.bridge or {}
  local shown = false
  -- Local presentation helpers: unknown is not zero; false is a real value.
  -- Strip both server colors and cecho markup in supplied names and values.
  local function text(value)
    if value == nil then return "?" end
    return stripColors(tostring(value))
  end
  local function section(title)
    box:cecho("\n<gold>" .. title .. "\n")
    shown = true
  end
  local function row(label, value)
    if value ~= nil then
      box:cecho("<dim_gray>" .. label .. ": <light_gray>")
      box:echo(text(value) .. "\n")
      shown = true
    end
  end
  local function pair(current, maximum, color)
    local accent = "<light_gray>"
    local condition = ""
    local n, m = tonumber(current), tonumber(maximum)
    if color and n and m and m > 0 then
      accent = n < math.floor(m/3) and "<indian_red>" or (n < math.floor(m*2/3) and "<khaki>" or "<dark_sea_green>")
      condition = n < math.floor(m/3) and " (Critical)" or (n < math.floor(m*2/3) and " (Damaged)" or " (Sound)")
    end
    return accent .. cecho2string(text(current)) .. "/" .. cecho2string(text(maximum)) .. condition
  end
  local function slots(items)
    local list = {}
    for _, item in ipairs(items) do if type(item) == "table" then list[#list+1] = item end end
    table.sort(list, function(a, b) return (tonumber(a.slot) or math.huge) < (tonumber(b.slot) or math.huge) end)
    return list
  end
  local function readiness(item)
    if item.ready == true then return "<dim_gray>Timer: <dark_sea_green>Ready\n" end
    if item.ready == false then return "<dim_gray>Timer: <khaki>Not ready\n" end
    return ""
  end
  local name = pick(info, "name", "ship", "shipName") or s.name
  if name then box:cecho("<white>"); box:echo(text(name) .. "\n"); shown = true end
  row("ID", info.id)
  row("Status", info.status or s.status)
  row("Captain", info.captain or s.captain)
  row("Frags", info.frags)
  local heading = s.heading or pick(info, "heading", "course")
  local speed = s.speed or info.speed
  local maximum = pick(info, "maxSpeed", "max_speed", "speedMax") or s.maxSpeed
  if heading ~= nil or speed ~= nil or maximum ~= nil then
    box:cecho("<yellow>"); box:echo("H:" .. text(heading) .. "  S:" .. text(speed) .. "/" .. text(maximum) .. "\n")
    shown = true
  end
  row("Contact range", info.contactRange)
  row("Ordered heading", bridge.setHeading)
  row("Ordered speed", bridge.setSpeed)
  local target = type(info.bridge) == "table" and bridge.target or nil
  if type(target) == "table" then row("Locked on", "[" .. text(target.id) .. "] " .. text(target.name))
  elseif bridge.target == nil then row("Locked on", s.target and (text(s.target) .. " " .. text(s.targetName or ""))) end
  if not s.info and name then row("Source", "Text-derived fallback") end

  if info.armor or info.internal or info.sail ~= nil or info.maxSail ~= nil then
    section("Condition")
    for _, arc in ipairs({{"bow", "Forward"}, {"port", "Port"}, {"starboard", "Starboard"}, {"stern", "Rear"}}) do
      local armor = type(info.armor) == "table" and info.armor[arc[1]]
      local hull = type(info.internal) == "table" and info.internal[arc[1]]
      if type(armor) == "table" or type(hull) == "table" then
        armor, hull = type(armor) == "table" and armor or {}, type(hull) == "table" and hull or {}
        box:cecho("<white>" .. arc[2] .. "<dim_gray> Armor " .. pair(armor[1], armor[2], true) .. "\n")
        box:cecho("<dim_gray>  Hull " .. pair(hull[1], hull[2], true) .. "\n")
      end
    end
    if info.sail ~= nil or info.maxSail ~= nil then box:cecho("<dim_gray>Sail: " .. pair(info.sail, info.maxSail) .. "\n") end
  end
  if type(info.weapons) == "table" then
    section("Weapons")
    if #info.weapons == 0 then row("Weapons", "None") end
    for _, weapon in ipairs(slots(info.weapons)) do
      box:cecho("<white>"); box:echo("[" .. text(weapon.slot) .. "] " .. text(weapon.name) .. "\n")
      row("Position", weapon.positionLabel or ({bow="Forward", stern="Rear"})[weapon.position] or weapon.position)
      if weapon.ammo ~= nil or weapon.maxAmmo ~= nil then
        box:cecho("<dim_gray>Ammo: " .. pair(weapon.ammo, weapon.maxAmmo) .. (tonumber(weapon.ammo) == 0 and "<indian_red> (empty)" or "") .. "\n")
      end
      if weapon.damage ~= nil then
        box:cecho("<dim_gray>Damage: " .. ((tonumber(weapon.damage) or 0) > 0 and "<indian_red>" or "<light_gray>")); box:echo(text(weapon.damage) .. "\n")
      end
      box:cecho(readiness(weapon))
      row("Server status", weapon.statusText)
      row("Timer count", weapon.timer)
      if weapon.destroyed ~= nil then row("Destroyed", weapon.destroyed and "Yes (bridge ammo **)" or "No") end
    end
  end
  if info.crewType or info.crewStamina ~= nil or info.maxCrewStamina ~= nil or info.people ~= nil or info.maxPeople ~= nil
      or info.repairStock ~= nil or info.chiefs or info.skills or info.skillMods or next(s.skills or {}) then
    section("Crew and supplies")
    row("Crew", info.crewType)
    if info.crewStamina ~= nil or info.maxCrewStamina ~= nil then box:cecho("<dim_gray>Stamina: " .. pair(bridge.displayCrewStamina or info.crewStamina, info.maxCrewStamina) .. "\n") end
    row("Raw stamina", info.crewStamina)
    row("Fatigue", bridge.crewStaminaBand)
    if info.people ~= nil or info.maxPeople ~= nil then box:cecho("<dim_gray>Passengers: " .. pair(info.people, info.maxPeople) .. "\n") end
    row("Repair stock", info.repairStock)
    for _, skill in ipairs({{"sail", "Deck"}, {"guns", "Guns"}, {"repair", "Repair"}}) do
      local key, label = skill[1], skill[2]
      local chief = type(info.chiefs) == "table" and info.chiefs[key] or nil
      row(label .. " chief", chief == "" and "None" or chief)
      row(label .. " skill", pick(info.skills, key) or pick(s.skills, label))
      local modifier = tonumber(pick(info.skillMods, key))
      if modifier then row(label .. " modifier", string.format("%+d", modifier)) end
    end
  end
  if type(info.equipment) == "table" then
    section("Equipment")
    if #info.equipment == 0 then row("Equipment", "None") end
    for _, item in ipairs(slots(info.equipment)) do
      box:cecho("<white>"); box:echo("[" .. text(item.slot) .. "] " .. text(item.name) .. "\n"); box:cecho(readiness(item))
      row("Damage", item.damage); row("Server status", item.statusText); row("Timer count", item.timer)
    end
  end
  if type(info.cargo) == "table" or next(bridge) then
    section("Cargo")
    row("Hull weight", bridge.hullWeight)
    if type(bridge.load) == "table" then row("Weight load", text(bridge.load.current).."/"..text(bridge.load.max)) end
    local cargo = type(info.cargo) == "table" and info.cargo or {}
    if cargo.current ~= nil or cargo.max ~= nil then box:cecho("<dim_gray>Crates: " .. pair(cargo.current, cargo.max) .. "\n") end
    if type(cargo.items) == "table" then
      if #cargo.items == 0 then row("Cargo", "None") end
      for _, item in ipairs(slots(cargo.items)) do
        box:cecho("<white>"); box:echo("[" .. text(item.slot) .. "] " .. text(item.name) .. (item.contraband == true and " (contraband)" or "") .. "\n")
        row("Crates", item.crates)
        row("Invoice price", item.invoicePrice)
      end
    end
  end

  local contacts = s.contacts
  if type(contacts) ~= "table" then contacts = s.textContacts end
  if type(contacts) == "table" and #contacts > 0 then
    local list = {}
    for _,entry in ipairs(self:shipView().contacts) do list[#list+1]=entry.data end
    box:cecho(string.format("\n<dim_gray>Contacts (%d)\n", #list))
    for _, c in ipairs(list) do
      local id = pick(c, "id", "num", "number")
      local contactName = pick(c, "name", "ship") or "?"
      local color = shipSideColor(c)
      local bits = {}
      local b, h, r, sp = pick(c, "bearing", "b"), pick(c, "heading", "h"), pick(c, "range", "distance", "r"), pick(c, "speed", "s")
      if b then table.insert(bits, "B:" .. tostring(b)) end
      if h then table.insert(bits, "H:" .. tostring(h)) end
      if r then table.insert(bits, "R:" .. tostring(r)) end
      if sp then table.insert(bits, "S:" .. tostring(sp)) end
      if c.x ~= nil then table.insert(bits, "X:" .. tostring(c.x)) end
      if c.y ~= nil then table.insert(bits, "Y:" .. tostring(c.y)) end
      if c.arc then
        local ours,theirs=tostring(c.arc):match("^([FPRS])([FPRS])$")
        local names={F="Forward",P="Port",R="Rear",S="Starboard"}
        table.insert(bits,"arc:"..tostring(c.arc)..(ours and " (our "..names[ours].." / their "..names[theirs]..")" or ""))
      end
      table.insert(bits,"Allegiance:"..tostring(pick(c,"race","side","alignment","racewar","faction") or "unknown"))
      if c.status and c.status ~= "" then table.insert(bits, c.status) end
      if c.targeting_you then table.insert(bits, "targeting you") end
      if c.you_targeting then table.insert(bits, "our lock") end
      if c.facing and c.pointing then table.insert(bits, "(" .. c.facing .. "|" .. c.pointing .. ")") end
      if #bits == 0 then
        for _, k in ipairs(sortedKeys(c)) do
          if k ~= "name" and k ~= "id" and type(c[k]) ~= "table" then table.insert(bits, k .. "=" .. tostring(c[k])) end
        end
      end
      box:cecho(color)
      box:echo(string.format("%s[%s] %s%s %s\n", c.you_targeting and "*" or "", text(id or "-"), text(contactName), c.sunk and " (sunk)" or "", text(table.concat(bits, " "))))
    end
    shown = true
  elseif type(contacts) == "table" and shown then
    section("Contacts (0)")
    row("Contacts", "None")
  end

  if not shown then
    box:cecho("<dim_gray>(no ship data)\n\nBoard a ship and click SHIP\nto look at contacts.\n")
  end
  self.shipDetailsText=table.concat(getLines(box.name,0,getLastLineNumber(box.name)+1) or {},"\n")
  self:renderShipBridge()
  -- A contact refresh must not pull the reader away from weapons or cargo.
  -- clear() closes Mudlet's split scrollback. Wait for its geometry to settle;
  -- coalesce consecutive Info/Contacts events into one restoration.
  self:after(0, function()
    if self.shipBox~=box or not box.shipScroll then return end
    local saved=box.shipScroll
    box.shipScroll=nil
    local lines,rows=getLastLineNumber(box.name)+1,getRowCount(box.name)
    if self:panelIsVisible("character") and self.activeTab=="ship" and lines-saved.top>rows then
      local line=saved.top+rows
      box:scrollTo(line)
      if rows>saved.rows then
        -- clear() closed the split. Qt may shrink the viewport one event later.
        -- Ignore later paints and positions outside the viewport adjustment.
        local paint=self.shipPaintCount
        self:after(0,function()
          if self.shipBox~=box or self.shipPaintCount~=paint or self.activeTab~="ship"
              or not self:panelIsVisible("character") then return end
          local settled=getRowCount(box.name)
          local desiredCursor,cursor=saved.top+settled,box:getScroll()
          if settled<rows and cursor>desiredCursor and cursor<=line then box:scrollTo(desiredCursor) end
        end)
      end
    end
  end)
end

-- ------------------------------------------------------------
-- NUMPAD MOVEMENT KEYS
-- 8/2/4/6 = n/s/w/e, 7/9/1/3 = nw/ne/sw/se, - = up, + = down,
-- 5 = look, / = scan, 0 = flee
-- ------------------------------------------------------------

ArjUI.keypadMap = {
  { 56, "north" }, { 50, "south" }, { 52, "west" }, { 54, "east" },
  { 55, "northwest" }, { 57, "northeast" }, { 49, "southwest" }, { 51, "southeast" },
  { 45, "up" }, { 43, "down" }, { 53, "look" }, { 47, "scan" }, { 48, "flee" },
}

function ArjUI:setupKeypad()
  for _, id in ipairs(self.portKeys or {}) do pcall(function() killKey(id) end) end
  self.portKeys = {}
  if not (self.settings and self.settings.keypad) then return end
  local keypad = (mudlet and mudlet.keymodifier and mudlet.keymodifier.Keypad) or 536870912
  for _, k in ipairs(self.keypadMap) do
    local cmd = k[2]
    local ok, id = pcall(tempKey, keypad, k[1], function() send(cmd) end)
    if ok and id then table.insert(self.portKeys, id) end
  end
end

-- ------------------------------------------------------------
-- HELP
-- ------------------------------------------------------------

function ArjUI:showHelp()
  self:note("<gold>══ Arjinius Client commands ══")
  self:note("<white>ui on / ui off<dim_gray>        build or hide the interface")
  self:note("<white>ui debug<dim_gray>              diagnostic report to paste into bug reports")
  self:note("<white>ui sound<dim_gray>              sound alerts (off by default): tells, chat, low HP/moves, banners")
  self:note("<white>ui music<dim_gray>              music player (top right): track list, play/pause/next, volume, shuffle")
  self:note("<white>ui damage<dim_gray>             session damage report; <white>ui damage reset<dim_gray> clears it")
  self:note("<white>ui game [auto|sbs|newduris]<dim_gray>  show or select the connected world")
  self:note("<white>ui layout<dim_gray>             panel controls and reset; right-click a panel title for actions")
  self:note("<white>ui set<dim_gray>                list toggles; <white>ui set <name> on|off<dim_gray> changes one")
  self:note("<white>ui set compactHeader on|off<dim_gray>  quiet gradient (on) or Stormwatch scenery (off)")
  self:note("<white>Ctrl+End / Ctrl+keypad Enter<dim_gray>  return GAME OUTPUT to live text and keep scrollback")
  self:note("<white>ui find <text><dim_gray>       list recent GAME OUTPUT lines containing text; click one to scroll there")
  self:note("<white>ui font <size>|+|-|reset<dim_gray>  GAME OUTPUT text size (also A▼ / A▲). ui font list shows named panels; ui font <panel> <size> changes one")
  self:note("<white>SHIP: Bridge / Details<dim_gray>  local views; Copy exports Details. Look ship / Look crew / Contacts request reference text.")
  self:note("<white>mapper<dim_gray>                mapper help")
  self:note("<white>auto<dim_gray>                  automation and utility aliases (ArjAuto)")
  self:note("<dim_gray>Numpad: 8/2/4/6 move, 7/9/1/3 diagonals, - up, + down, 5 look, / scan, 0 flee")
end

function ArjUI:showSettings()
  self:note("<gold>══ Toggles (ui set <name> on|off) ══")
  local desc = {
    compactHeader = "quiet gradient instead of Stormwatch; same panel bounds",
    keypad = "numpad movement keys", chatTimestamps = "[hh:mm] on chat lines",
    timestamps = "time each GAME OUTPUT line arrived (main window's clock button)",
    damageTracker = "damage counter in the target panel", scanFormat = "aligned, coloured scan output",
    alerts = "banners for sanc/rage/disarm/scry/skill-up", expTracker = "+exp notices with kills-to-level",
    chatGag = "hide chat lines in GAME OUTPUT; they stay in the CHAT tabs",
  }
  for _, k in ipairs(sortedKeys(self.settingsDefaults)) do
    local on = self.settings[k]
    self:note(string.format("%s%-16s<dim_gray> %s  %s", on and "<green>" or "<indian_red>", k, on and "on " or "off", desc[k] or ""))
  end
end

-- ============================================================
-- SOUND ALERTS (ui sound)
-- ============================================================
-- Off until the player runs `ui sound on`. Each channel has its own switch and
-- cooldown; low HP / low moves fire once on crossing below the alert level and
-- re-arm only after recovering past the reset level, so a fight hovering
-- around the threshold does not repeat. Sounds play through Mudlet's media
-- API under one tag, so `ui sound stop` and uninstall stop only ours.
ArjUI.SOUND_TAG = "arjui"
ArjUI.SOUND_CHANNELS = {
  { key = "tell",    file = "duris-tell.wav",    on = true,  cooldown = 2,  desc = "incoming tell" },
  { key = "chat",    file = "duris-tell.wav",    on = false, cooldown = 5,  desc = "channel message in a tab you are not reading" },
  { key = "lowhp",   file = "duris-lowhp.wav",   on = true,  cooldown = 10, desc = "health fell below the alert level" },
  { key = "lowmove", file = "duris-lowmove.wav", on = true,  cooldown = 30, desc = "movement fell below the alert level" },
  { key = "alert",   file = "duris-alert.wav",   on = true,  cooldown = 5,  desc = "alert banners (scry, disarm, sanctuary down, ...)" },
}
ArjUI.SOUND_DEFAULTS = { enabled = false, volume = 70,
  hp = { alert = 25, reset = 40 }, moves = { alert = 20, reset = 35 } }

local function clampInt(v, lo, hi, fallback)
  v = tonumber(v)
  if not v or v ~= v then return fallback end
  return math.max(lo, math.min(hi, math.floor(v + .5)))
end

-- Validate a saved/loaded sound table, falling back to defaults per field.
function ArjUI:normalizeSound(data)
  local d, out = self.SOUND_DEFAULTS, {}
  data = type(data) == "table" and data or {}
  out.enabled = data.enabled == true
  out.volume = clampInt(data.volume, 0, 100, d.volume)
  out.channels = {}
  local saved = type(data.channels) == "table" and data.channels or {}
  for _, c in ipairs(self.SOUND_CHANNELS) do
    if saved[c.key] == nil then out.channels[c.key] = c.on else out.channels[c.key] = saved[c.key] == true end
  end
  for _, k in ipairs({ "hp", "moves" }) do
    local t = type(data[k]) == "table" and data[k] or {}
    local alert = clampInt(t.alert, 1, 99, d[k].alert)
    local reset = clampInt(t.reset, 2, 100, d[k].reset)
    if reset <= alert then alert, reset = d[k].alert, d[k].reset end
    out[k] = { alert = alert, reset = reset }
  end
  return out
end

function ArjUI:soundPath(file)
  local home = getMudletHomeDir()
  for _, root in ipairs({ home, home .. "/profiles/" .. getProfileName() }) do
    for _, package in ipairs({ "Arjinius Client", "Arjinius Client V1.0" }) do
      local path = (root .. "/" .. package .. "/sounds/" .. file):gsub("\\", "/")
      local f = io.open(path, "rb")
      if f then f:close(); return path end
    end
  end
end

-- Play one channel's sound. force skips the master switch, channel switch
-- and cooldown (for `ui sound test`). Returns true when playback was requested.
function ArjUI:playSound(key, force)
  local s = self.sound
  local channel
  for _, c in ipairs(self.SOUND_CHANNELS) do if c.key == key then channel = c end end
  if not (s and channel) then return false end
  if not force and not (s.enabled and s.channels[key]) then return false end
  local now = getEpoch()
  self.soundLast = self.soundLast or {}
  if not force and self.soundLast[key] and now - self.soundLast[key] < channel.cooldown then return false end
  local path = self:soundPath(channel.file)
  self.soundFailures = self.soundFailures or {}
  if not path or not playSoundFile then
    if not self.soundFailures[key] then
      self.soundFailures[key] = true
      self:note("<indian_red>[sound] " .. (path and "this Mudlet cannot play sounds" or ("missing sound file " .. channel.file)))
    end
    return false
  end
  local ok = pcall(playSoundFile, { name = path, volume = s.volume, key = self.SOUND_TAG .. "-" .. key, tag = self.SOUND_TAG })
  if not ok then
    if not self.soundFailures[key] then
      self.soundFailures[key] = true
      self:note("<indian_red>[sound] Mudlet could not play " .. channel.file)
    end
    return false
  end
  self.soundLast[key] = now
  self.soundPlayed = (self.soundPlayed or 0) + 1
  return true
end

function ArjUI:stopSounds()
  if stopSounds then pcall(stopSounds, { tag = self.SOUND_TAG }) end
end

-- Low-vitals latch: fire once below `alert`%, re-arm above `reset`%.
function ArjUI:checkVitalSound(kind, value, max)
  local s = self.sound
  value, max = tonumber(value), tonumber(max)
  if not (s and value and max and max > 0) then return end
  local limits = s[kind == "lowhp" and "hp" or "moves"]
  local pct = value / max * 100
  self.soundArmed = self.soundArmed or { lowhp = true, lowmove = true }
  if pct < limits.alert then
    if self.soundArmed[kind] then
      if self:playSound(kind) then self.soundArmed[kind] = false end
    end
  elseif pct >= limits.reset then
    self.soundArmed[kind] = true
  end
end

function ArjUI:soundStatus()
  local s = self.sound
  self:note(string.format("<gold>══ Sound alerts: %s, volume %d ══", s.enabled and "<green>on<gold>" or "<indian_red>off<gold>", s.volume))
  for _, c in ipairs(self.SOUND_CHANNELS) do
    local on = s.channels[c.key]
    local extra = ""
    if c.key == "lowhp" then extra = string.format(" (below %d%%, re-arms at %d%%)", s.hp.alert, s.hp.reset) end
    if c.key == "lowmove" then extra = string.format(" (below %d%%, re-arms at %d%%)", s.moves.alert, s.moves.reset) end
    self:note(string.format("%s%-8s<dim_gray> %s  %s%s", on and "<green>" or "<indian_red>", c.key, on and "on " or "off", c.desc, extra))
  end
  self:note("<dim_gray>ui sound on|off · ui sound <channel> on|off · ui sound test <channel> · ui sound stop")
  self:note("<dim_gray>ui sound volume <0-100> · ui sound hp|moves <alert%> <reset%>")
end

function ArjUI:soundCommand(args)
  local s = self.sound
  args = (args or ""):lower()
  local words = {}
  for w in args:gmatch("%S+") do words[#words + 1] = w end
  local a, b, c = words[1], words[2], words[3]
  local function known(key)
    for _, ch in ipairs(self.SOUND_CHANNELS) do if ch.key == key then return true end end
  end
  local prior = self:normalizeSound(s)
  local changed = true
  if not a then self:soundStatus(); return
  elseif (a == "on" or a == "off") and not b then s.enabled = a == "on"
  elseif known(a) and (b == "on" or b == "off") and not c then s.channels[a] = b == "on"
  elseif a == "volume" and tonumber(b) and not c then s.volume = clampInt(b, 0, 100, s.volume)
  elseif (a == "hp" or a == "moves") and tonumber(b) and tonumber(c) then
    local alert, reset = clampInt(b, 1, 99, 0), clampInt(c, 2, 100, 0)
    if reset <= alert then self:note("<indian_red>[sound] the reset level must be above the alert level"); return end
    s[a] = { alert = alert, reset = reset }
  elseif a == "test" and known(b) and not c then
    changed = false
    if self:playSound(b, true) then self:note("<dim_gray>[sound] playing " .. b) end
  elseif a == "stop" and not b then changed = false; self:stopSounds()
  else
    self:note("<indian_red>[sound] unknown command. <dim_gray>Type <white>ui sound<dim_gray> for usage.")
    return
  end
  if changed then
    if not self:saveSettings() then self.sound = prior; return end
    self:soundStatus()
  end
end

-- ============================================================
-- MUSIC PLAYER (ui music)
-- ============================================================
-- A small playlist in the header's top-right corner. Tracks come from the
-- package's music/ folder, then the profile's arjui_music/ folder, where a
-- player can drop their own files (`ui music rescan` picks them up). Shuffle
-- is on by default. Nothing plays until the player presses play. Music uses Mudlet's music channel
-- under its own key and tag, so alert sounds neither stop nor replace it.
--
-- Mudlet 4.19.1 has no pauseMusic and its finish event only identifies
-- the file. Newer events identify the playback by key and can report a
-- successful start even for a short track.
ArjUI.MUSIC_TAG = "arjui-music"
ArjUI.MUSIC_FOLDER = "arjui_music"
ArjUI.MUSIC_EXTENSIONS = { mp3 = true, ogg = true, oga = true, opus = true, wav = true,
  flac = true, aac = true, m4a = true }
ArjUI.MUSIC_DEFAULTS = { volume = 40, shuffle = true, show = true }
ArjUI.MUSIC_BUTTON, ArjUI.MUSIC_GAP = 24, 2
ArjUI.MUSIC_TITLE_MIN, ArjUI.MUSIC_TITLE_MAX = 70, 170

function ArjUI:normalizeMusic(data)
  local d = self.MUSIC_DEFAULTS
  data = type(data) == "table" and data or {}
  local out = {
    volume = clampInt(data.volume, 0, 100, d.volume),
    shuffle = d.shuffle,
    show = d.show,
  }
  if type(data.shuffle) == "boolean" then out.shuffle = data.shuffle end
  if type(data.show) == "boolean" then out.show = data.show end
  if type(data.track) == "string" and data.track ~= "" then out.track = data.track end
  return out
end

-- "03 - Storm_over_the_Keep.mp3" -> "Storm over the Keep". Up to three leading
-- digits followed by a separator are a track number; "1984 Theme" keeps its year.
local function musicTitle(file)
  local t = file:gsub("%.[%w]+$", ""):gsub("_", " ")
  local stripped = t:gsub("^%d%d?%d?[%s%-%.%)]+", "")
  if stripped:match("%S") then t = stripped end
  t = t:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
  return t ~= "" and t or file
end

local function shorten(text, chars)
  if #text <= chars then return text end
  -- Cut on a UTF-8 character boundary.
  local cut = math.max(1, chars - 1)
  while cut > 1 and text:byte(cut + 1) and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do cut = cut - 1 end
  return text:sub(1, cut) .. "…"
end

function ArjUI:musicUserFolder()
  return (getMudletHomeDir() .. "/" .. self.MUSIC_FOLDER):gsub("\\", "/")
end

function ArjUI:musicFolders()
  local home = getMudletHomeDir():gsub("\\", "/")
  local folders = {}
  for _, root in ipairs({ home, home .. "/profiles/" .. getProfileName() }) do
    for _, package in ipairs({ "Arjinius Client", "Arjinius Client V1.0" }) do
      folders[#folders + 1] = root .. "/" .. package .. "/music"
    end
  end
  folders[#folders + 1] = self:musicUserFolder()
  return folders
end

-- Rebuild the playlist: each folder in name order, the first copy of a file
-- name wins. Keeps the current track selected when it is still present.
function ArjUI:scanMusic()
  local tracks, seen = {}, {}
  local current = self.musicTracks and self.musicIndex and self.musicTracks[self.musicIndex]
  if lfs and lfs.dir and lfs.attributes then
    for _, folder in ipairs(self:musicFolders()) do
      if lfs.attributes(folder, "mode") == "directory" then
        local names = {}
        pcall(function() for f in lfs.dir(folder) do names[#names + 1] = f end end)
        table.sort(names, function(a, b) return a:lower() < b:lower() end)
        for _, f in ipairs(names) do
          local ext = f:match("%.(%w+)$")
          local path = folder .. "/" .. f
          if f:sub(1, 1) ~= "." and ext and self.MUSIC_EXTENSIONS[ext:lower()] and not seen[f:lower()]
            and lfs.attributes(path, "mode") == "file" then
            seen[f:lower()] = true
            tracks[#tracks + 1] = { file = f, path = path, title = musicTitle(f) }
          end
        end
      end
    end
  end
  self.musicTracks = tracks
  self.musicIndex = nil
  local want = current and current.file or (self.music and self.music.track)
  for i, t in ipairs(tracks) do if t.file == want then self.musicIndex = i end end
  if current and not self.musicIndex and self.musicState ~= "stopped" then self:musicStop() end
  self:renderMusic()
  return tracks
end

function ArjUI:musicFail(text)
  self:note("<indian_red>[music] " .. text)
end

local function musicCallFailed(ok, result, message)
  return not ok or result == false or (result == nil and message ~= nil)
end

function ArjUI:musicPlayIndex(index, resume)
  local tracks = self.musicTracks or self:scanMusic()
  local track = tracks[index]
  if not track then
    self:musicFail("no tracks. Put .mp3 or .ogg files in " .. self:musicUserFolder() .. ", then type ui music rescan.")
    return false
  end
  if not playMusicFile then self:musicFail("this Mudlet cannot play music"); return false end
  if self.music.volume == 0 then
    self:musicFail("music is muted. Set a volume above 0, then press play.")
    return false
  end
  if lfs.attributes(track.path, "mode") ~= "file" then
    self:musicFail("file not found: " .. track.file .. ". Type ui music rescan.")
    return false
  end
  if not resume then
    -- Stop before publishing the new identity. Older Mudlet versions can
    -- report the stop synchronously without the key of the ended playback.
    if self.musicNow then self:musicStop() end
    self.musicSerial = (self.musicSerial or 0) + 1
    self.musicNow = { file = track.file, key = self.MUSIC_TAG .. "-" .. self.musicSerial, started = getEpoch() }
  end
  local playback = self.musicNow
  self.musicIndex, self.musicState = index, "playing"
  local ok, result, err = pcall(playMusicFile, { name = track.path, volume = self.music.volume, loops = 1,
    key = playback.key, tag = self.MUSIC_TAG, continue = resume == true })
  if self.musicNow ~= playback then return false end
  if musicCallFailed(ok, result, err) then
    self:musicStop()
    local reason = ok and err or result
    self:musicFail("Mudlet could not play " .. track.file .. (reason and (": " .. tostring(reason)) or ""))
    return false
  end
  if self.music.track ~= track.file then self.music.track = track.file; self:saveSettings() end
  self:renderMusic()
  return true
end

function ArjUI:musicStop()
  self.musicState, self.musicNow = "stopped", nil
  if stopMusic then pcall(stopMusic, { tag = self.MUSIC_TAG }) end
  self:renderMusic()
end

-- Play from stopped, resume from paused, pause (or stop on 4.19.1) while playing.
function ArjUI:musicToggle()
  local tracks = self.musicTracks or self:scanMusic()
  if self.musicState == "playing" then
    if pauseMusic then
      local ok, result, err = pcall(pauseMusic, { tag = self.MUSIC_TAG })
      if musicCallFailed(ok, result, err) then
        self:musicFail("Mudlet could not pause the current track.")
      else
        self.musicState = "paused"
        self:renderMusic()
      end
    else
      self:musicStop()
    end
  elseif self.musicState == "paused" and self.musicIndex and tracks[self.musicIndex] then
    self:musicPlayIndex(self.musicIndex, true)
  else
    -- A first play with shuffle on starts anywhere in the playlist.
    local first = self.music.shuffle and #tracks > 0 and math.random(#tracks) or 1
    self:musicPlayIndex(self.musicIndex or first)
  end
end

function ArjUI:musicStep(direction)
  local tracks = self.musicTracks or self:scanMusic()
  local n = #tracks
  if n == 0 then return self:musicPlayIndex(1) end
  local i
  if self.music.shuffle and n > 1 then
    repeat i = math.random(n) until i ~= self.musicIndex
  elseif not self.musicIndex then
    i = direction > 0 and 1 or n
  else
    i = (self.musicIndex - 1 + direction) % n + 1
  end
  return self:musicPlayIndex(i)
end

-- sysMediaFinished: (event, fileName, path[, mediaType, key, tag]); Mudlet
-- 5 adds the last three.
function ArjUI:onMusicFinished(file, path, mediaType, key)
  local now = self.musicNow
  if self.musicState ~= "playing" or not now then return end
  if mediaType and (mediaType ~= "music" or key ~= now.key) then return end
  local name = tostring(file ~= nil and file ~= "" and file or path or ""):gsub("\\", "/"):match("[^/]*$")
  if name ~= now.file then return end
  -- Legacy finish events can share a filename with other media. Mudlet 4.19.1
  -- returns the playback list only with the positional form.
  if not mediaType and getPlayingMusic and #(getPlayingMusic(nil, now.key) or {}) > 0 then return end
  self.musicState, self.musicNow = "stopped", nil
  if not now.confirmed and getEpoch() - now.started < 1 then
    self:renderMusic()
    self:musicFail("Mudlet could not play " .. now.file .. ". MP3 plays in every supported Mudlet.")
  elseif not self:musicStep(1) then
    self:renderMusic()
  end
end

function ArjUI:setupMusicPlayer()
  local style = self.styles.header
  local function button(name, text, tip, callback)
    local b = makePanel(self.main, name, 0, 0, self.MUSIC_BUTTON, 22, style)
    b:echo(text)
    b:setToolTip(tip)
    b:setClickCallback(callback)
    return b
  end
  self.musicPrev = button("ArjUI_MusicPrev", "◀◀", "Previous track", function() self:musicStep(-1) end)
  self.musicPlay = button("ArjUI_MusicPlay", "▶", "Play", function() self:musicToggle() end)
  self.musicNext = button("ArjUI_MusicNext", "▶▶", "Next track", function() self:musicStep(1) end)
  self.musicTitle = makePanel(self.main, "ArjUI_MusicTitle", 0, 0, self.MUSIC_TITLE_MAX, 22, style)
  self.musicTitle:setClickCallback(function() self:showMusicMenu() end)
  self.musicTitleWidth = self.MUSIC_TITLE_MAX
  self.musicState = "stopped"
  self.musicNow, self.musicTracks, self.musicIndex = nil, nil, nil
  -- Lua's generator may start from the same seed every session; shuffle
  -- would then replay one order. Seed once per Mudlet session.
  if not ArjUI.musicSeeded then
    math.randomseed(os.time() + math.floor((getEpoch() % 1) * 1000))
    math.random(); ArjUI.musicSeeded = true
  end
  table.insert(self.eventHandlers, registerAnonymousEventHandler("sysMediaStarted", function(_, file, path, mediaType, key)
    local now = self.musicNow
    if now and file == now.file and mediaType == "music" and key == now.key then now.confirmed = true end
  end))
  table.insert(self.eventHandlers, registerAnonymousEventHandler("sysMediaFinished", function(_, file, path, mediaType, key)
    if ArjUI then ArjUI:onMusicFinished(file, path, mediaType, key) end
  end))
  self:scanMusic()
end

function ArjUI:musicWidgets()
  return { self.musicPrev, self.musicPlay, self.musicNext, self.musicTitle }
end

-- Right-aligned in the header band, level with Panels / Reset layout. The
-- title shrinks first; the strip hides when even the shortest one would
-- reach the layout and text-size buttons.
function ArjUI:layoutMusic(insetX, controlsY, rootW)
  if not self.musicTitle then return end
  local b, gap = self.MUSIC_BUTTON, self.MUSIC_GAP
  local buttons = 3 * b + 3 * gap
  local room = rootW - self.HEADER_CONTROLS - 12 - buttons
  local fits = room >= self.MUSIC_TITLE_MIN
  self.musicFits = fits
  if not fits or not self.music.show or self.hidden then
    for _, w in ipairs(self:musicWidgets()) do w:hide() end
    return
  end
  local titleW = math.min(self.MUSIC_TITLE_MAX, room)
  local x = insetX + rootW - buttons - titleW
  for i, w in ipairs({ self.musicPrev, self.musicPlay, self.musicNext }) do
    w:move(x + (i - 1) * (b + gap), controlsY); w:show(); w:raise()
  end
  self.musicTitle:move(x + buttons, controlsY)
  self.musicTitle:resize(titleW, 22)
  self.musicTitle:show(); self.musicTitle:raise()
  if self.musicTitleWidth ~= titleW then self.musicTitleWidth = titleW; self:renderMusic() end
end

function ArjUI:renderMusic()
  if not self.musicTitle then return end
  local tracks = self.musicTracks or {}
  local track = self.musicIndex and tracks[self.musicIndex]
  local playing = self.musicState == "playing"
  local paused = self.musicState == "paused"
  self.musicPlay:echo(playing and "❚❚" or "▶")
  self.musicPlay:setToolTip(playing and (pauseMusic and "Pause" or "Stop") or (paused and "Resume" or "Play"))
  local text, tip
  if #tracks == 0 then
    text = "♪ No music"
    tip = "No tracks found. Click to open the music folder,\nadd .mp3 or .ogg files, then choose Rescan."
  else
    local title = (track or tracks[1]).title
    local chars = math.max(4, math.floor((self.musicTitleWidth - 16) / 6))
    text = "♪ " .. shorten(title, chars)
    tip = string.format("%s\nTrack %d of %d · %s · volume %d%%%s\nClick for the track list and options",
      title, track and self.musicIndex or 1, #tracks, playing and "playing" or (paused and "paused" or "stopped"),
      self.music.volume, self.music.shuffle and " · shuffle" or "")
  end
  -- A label's echo sets its own font color, so the playing gold goes there.
  self.musicTitle:setStyleSheet(self.styles.header .. " qproperty-alignment: 'AlignLeft|AlignVCenter'; padding-left: 4px;")
  self.musicTitle:echo(text, playing and self.colors.textGold or nil)
  self.musicTitle:setToolTip(tip)
end

function ArjUI:openMusicFolder()
  local folder = self:musicUserFolder()
  if lfs and lfs.attributes(folder, "mode") ~= "directory" and lfs.mkdir then lfs.mkdir(folder) end
  local url = "file:///" .. folder:gsub("^/+", "")
  openUrl(url)
  self:note("<dim_gray>[music] your music folder: <white>" .. folder .. "<dim_gray> · add files, then type <white>ui music rescan")
end

function ArjUI:setMusicOption(key, value)
  local prior = self:normalizeMusic(self.music)
  self.music[key] = value
  if not self:saveSettings() then self.music = prior; return false end
  self:renderMusic()
  return true
end

function ArjUI:showMusicMenu()
  local tracks = self.musicTracks or self:scanMusic()
  local m = self.music
  local items = {}
  if self.musicState ~= "stopped" then
    items[#items + 1] = { text = "■ Stop", callback = function() self:musicStop() end }
  end
  items[#items + 1] = { text = "Shuffle: " .. (m.shuffle and "on" or "off"), callback = function() self:setMusicOption("shuffle", not m.shuffle) end }
  for _, step in ipairs({ 10, -10 }) do
    local v = math.max(0, math.min(100, m.volume + step))
    if v ~= m.volume then
      items[#items + 1] = { text = string.format("Volume %d%% → %d%%", m.volume, v), callback = function() self:musicCommand("volume " .. v) end }
    end
  end
  items[#items + 1] = { text = "Open music folder", callback = function() self:openMusicFolder() end }
  items[#items + 1] = { text = "Rescan folders", callback = function() self:musicCommand("rescan") end }
  for i, t in ipairs(tracks) do
    local mark = i == self.musicIndex and (self.musicState == "playing" and "▶ " or "· ") or "   "
    items[#items + 1] = { text = mark .. shorten(t.title, 22), callback = function() self:musicPlayIndex(i) end }
  end
  self:showContextMenu(items)
end

function ArjUI:musicStatus()
  local m, tracks = self.music, self.musicTracks or {}
  local track = self.musicIndex and tracks[self.musicIndex]
  self:note(string.format("<gold>══ Music: %s, volume %d, shuffle %s ══", self.musicState or "stopped", m.volume, m.shuffle and "on" or "off"))
  if #tracks == 0 then
    self:note("<dim_gray>No tracks. Put .mp3 or .ogg files in <white>" .. self:musicUserFolder() .. "<dim_gray>, then type <white>ui music rescan")
  end
  for i, t in ipairs(tracks) do
    self:note(string.format("%s%2d. %s<dim_gray>  %s", t == track and "<gold>" or "<white>", i, t.title, t.file))
  end
  self:note("<dim_gray>ui music play|pause|stop|next|prev · ui music <number> · ui music volume <0-100>")
  self:note("<dim_gray>ui music shuffle on|off · ui music show|hide · ui music folder · ui music rescan")
end

function ArjUI:musicCommand(args)
  args = (args or ""):lower()
  local words = {}
  for w in args:gmatch("%S+") do words[#words + 1] = w end
  local a, b = words[1], words[2]
  if words[3] then a = "?" end
  if not a then self:musicStatus()
  elseif a == "play" and not b then
    if self.musicState ~= "playing" then self:musicToggle() end
  elseif a == "pause" and not b then
    if self.musicState == "playing" then self:musicToggle() end
  elseif a == "stop" and not b then self:musicStop()
  elseif (a == "next" or a == "prev") and not b then self:musicStep(a == "next" and 1 or -1)
  elseif tonumber(a) and not b then
    local n = math.floor(tonumber(a))
    if not (self.musicTracks or {})[n] then self:musicFail("no track " .. a .. ". Type ui music for the list."); return end
    self:musicPlayIndex(n)
  elseif a == "volume" and tonumber(b) then
    local v = clampInt(b, 0, 100, self.music.volume)
    if self:setMusicOption("volume", v) then
      if v == 0 then self:musicStop() end
      self:note(string.format("<dim_gray>[music] volume %d%%%s", v, self.musicState == "stopped" and "" or ", from the next track"))
    end
  elseif a == "shuffle" and (b == "on" or b == "off") then
    if self:setMusicOption("shuffle", b == "on") then self:note("<dim_gray>[music] shuffle " .. b) end
  elseif (a == "show" or a == "hide") and not b then
    if self:setMusicOption("show", a == "show") then self:layout() end
    if a == "show" and not self.musicFits then self:note("<dim_gray>[music] the window is too narrow to show the player") end
  elseif a == "folder" and not b then self:openMusicFolder()
  elseif a == "rescan" and not b then
    local n = #self:scanMusic()
    self:note(string.format("<dim_gray>[music] %d track%s found", n, n == 1 and "" or "s"))
  else
    self:musicFail("unknown command. <dim_gray>Type <white>ui music<dim_gray> for usage.")
  end
end

-- ============================================================
-- ROUTEALL TRIGGER & ALIASES
-- ============================================================

-- Both games prefix a terminal map with one space on its own line, then
-- eleven spaces on each terrain row. Room.Map can precede or follow that
-- text, and also arrives without it. Never paint a second copy from GMCP.
local surfaceBuffer = "ArjUI_SurfaceOutput"
local surfaceIndent = string.rep(" ", 11)

local function inWilderness(ui)
  -- Room.Info is independent of mapper visibility, pause and map source.
  return ui.state.roomNum == 0 and not ui:atAccountMenu()
end

-- Copy one rich row at a time in the same Lua turn. The native window
-- retains its live triggers, command echoes and logging throughout.
function ArjUI:flushSurfaceOutput()
  local batch = self.surfaceBatch
  if not batch then return end
  self.surfaceBatch = nil
  if self.timers[batch.timer] then
    killTimer(batch.timer)
    self.timers[batch.timer] = nil
  end
  for row = 0, getLastLineNumber(surfaceBuffer)-1 do
    moveCursor(surfaceBuffer, 0, row)
    selectCurrentLine(surfaceBuffer)
    copy(surfaceBuffer)
    appendBuffer(self.console.name)
  end
  clearWindow(surfaceBuffer)
end

-- Buffered copies, script messages and blank rows share the same limit.
function ArjUI:appendOutput(write, ...)
  write(self.surfaceBatch and surfaceBuffer or self.console.name, ...)
  if self.surfaceBatch and getLastLineNumber(surfaceBuffer) >= 128 then self:flushSurfaceOutput() end
end

function ArjUI:routeOutputLine(text, prompt)
  if self.surfaceBatch and not self.surfaceBatch.confirmed then
    -- The smallest map has radius two, hence at least five cells.
    if text:sub(1, #surfaceIndent) == surfaceIndent and #text >= #surfaceIndent + 5 then
      self.surfaceBatch.confirmed = true
    else self:flushSurfaceOutput() end
  end
  if text == " " and not prompt and inWilderness(self) then
    self:flushSurfaceOutput()
    if not self.surfaceBufferReady then
      createBuffer(surfaceBuffer)
      -- Preserve rich lines intact until GAME OUTPUT applies its own wrap.
      setWindowWrap(surfaceBuffer, 65536)
      self.surfaceBufferReady = true
    end
    clearWindow(surfaceBuffer)
    local batch = {}
    self.surfaceBatch = batch
    -- A missing GA, a disabled prompt or a burst of unrelated text must
    -- never stall the feed. This deadline does not slide on each line.
    batch.timer = self:after(.2, function()
      if self.surfaceBatch == batch then self:flushSurfaceOutput() end
    end)
  end
  selectCurrentLine()
  copy()
  self:appendOutput(appendBuffer)
end

function ArjUI:setupRouteAll()
  -- Kill existing routeall trigger if any
  if self.routeAllTriggerId then
    pcall(function() killTrigger(self.routeAllTriggerId) end)
    self.routeAllTriggerId = nil
  end
  -- Also kill by name in case it persists
  if exists("ArjUI_RouteAll", "trigger") > 0 then
    pcall(function() killTrigger("ArjUI_RouteAll") end)
  end
  -- Kill event handler if exists
  if self.routeAllHandler then
    pcall(function() killAnonymousEventHandler(self.routeAllHandler) end)
    self.routeAllHandler = nil
  end
  
  -- Script echoes and Mudlet notices can arrive with no server line after
  -- them (a timer, a disconnect). Mirror completed main rows while idle too.
  if self.mirrorTimer then killTimer(self.mirrorTimer) end
  self.mirrorTimer = tempTimer(.25, function() if ArjUI then ArjUI:mirrorMain() end end, true)

  -- Create a regex trigger that matches every line
  -- Pattern "^.*$" matches entire line (same as working manual trigger)
  self.routeAllTriggerId = tempRegexTrigger("^.*$", function()
    if ArjUI and ArjUI.console and not ArjUI.hidden then
      local row, prompt = getLineNumber(), isPrompt()
      -- Commands echoed before this line belong above it.
      ArjUI:mirrorMain(row)
      -- A capture trigger may already have gagged the line; chatGag drops a
      -- line whose Comm.Channel copy already reached the chat tabs.
      if getCurrentLine() == line then
        if not ArjUI:consumeChatGag(line) then
          ArjUI:routeOutputLine(line, prompt)
        end
        -- The line stays in the covered main window, so Mudlet's own logging
        -- records it; mirrorMain() skips its rows once Mudlet has wrapped it.
        ArjUI.mainPending = {row = row, text = line}
      end
      if prompt then ArjUI:flushSurfaceOutput() end
    end
  end)
end

-- CHAT GAG (ui set chatGag on)
-- Duris sends a chat line as text and as Comm.Channel from separate paths, so
-- either may arrive first. A GMCP copy first waits briefly for its text line
-- (consumeChatGag skips mirroring it); a text line first is removed from the
-- newest GAME OUTPUT rows. Each message hides at most one line, and the main
-- window keeps every line, so Mudlet's log is unaffected.
ArjUI.CHAT_GAG_SECONDS = 3

local function chatLineMatches(text, entry)
  if entry.full then return text == entry.full end
  if entry.channel == "wizmsg" then
    local suffix = " [ " .. entry.text .. " ]"
    local prefix = entry.sender .. " : ("
    if text:sub(-#suffix) ~= suffix then return false end
    local header = text:sub(1, #text - #suffix)
    return header:sub(1, #prefix) == prefix and header:sub(#prefix + 1):match("^%d+%)$") ~= nil
  end
  local suffix = "'" .. entry.text .. "'"
  if text:sub(-#suffix) ~= suffix then return false end
  local header = text:sub(1, #text - #suffix):lower()
  for _, prefix in ipairs(entry.headers) do
    if header:sub(1, #prefix) == prefix:lower() and not header:sub(#prefix + 1):find("['\n]") then return true end
  end
  return false
end

-- Legacy terminal headers from Duris actcomm.c, actnew.c and actwiz.c.
-- Prefer the already validated full presentation when the server supplies it.
local function chatHeaders(channel, sender, own)
  local headers = ({say={sender .. " says "},tell={sender .. " tells you "},
    gcc={sender .. " tells "},gsay={sender .. " group-says "},
    nchat={sender .. " tells your racewar: ",sender .. " racewar-chats "},
    jchat={sender .. " jchat: ",sender .. " jchat "},petition={sender .. " petitions "}})[channel] or {}
  local recipient = sender:match("^You %-> (.+)$")
  if channel == "tell" and recipient then headers = {"You tell " .. recipient .. " "}
  elseif own then
    local prefix = ({say="You say ",gcc="You tell ",gsay="You group-say ",
      nchat="You tell your racewar ",jchat="You jchat ",petition="You petition "})[channel]
    if prefix then headers[#headers + 1] = prefix end
    if channel == "nchat" then headers[#headers + 1] = "You racewar chat to " end
  end
  return headers
end

local function recentChatRow(name, row, now)
  local stamp = getTimestamp(name, row)
  local h,m,s,f = tostring(stamp):match("^(%d+):(%d+):(%d+)%.?(%d*)")
  if not h then return false end
  local clock = os.date("*t", math.floor(now))
  local seconds = clock.hour * 3600 + clock.min * 60 + clock.sec + now % 1
  local age = (seconds - (tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s) + (tonumber("0." .. f) or 0))) % 86400
  if age > 43200 then age=age-86400 end
  -- Qt's row timestamp and getEpoch can straddle the same millisecond.
  return age >= -.1 and age <= ArjUI.CHAT_GAG_SECONDS
end

function ArjUI:gagChatLine(channel, sender, text, full)
  local entry = {channel=channel:lower(),sender=sender,text=text,full=full and full.text,at=getEpoch()}
  if entry.text:match("^%s*$") then return end
  entry.headers = chatHeaders(entry.channel,sender,sender == "You" or
    (self.playerName and sender:lower() == self.playerName:lower()))
  -- A text-first copy may still be waiting for the movement prompt. These
  -- rows have not wrapped or acquired a scrollback/search position yet.
  if self.surfaceBatch then
    local staged = getLines(surfaceBuffer, 0, getLastLineNumber(surfaceBuffer)) or {}
    for i = #staged, 1, -1 do
      if chatLineMatches(staged[i],entry) then
        moveCursor(surfaceBuffer, 0, i-1)
        deleteLine(surfaceBuffer)
        moveCursorEnd(surfaceBuffer)
        self.chatGagged = (self.chatGagged or 0) + 1
        return
      end
    end
  end
  local name = self.console and self.console.name
  if name then
    local row = getLastLineNumber(name)
    while row >= 0 do
      local first = row
      while first > 0 and tostring(getTimestamp(name,first)):sub(1,1) == "-" do first=first-1 end
      if not recentChatRow(name,first,entry.at) then break end
      local got = getLines(name,first,row+1) or {}
      if chatLineMatches(table.concat(got,""),entry) then
        for at=row,first,-1 do moveCursor(name,0,at); deleteLine(name) end
        moveCursorEnd(name)
        local removed = row-first+1
        local search = self.outputSearch
        if search and search.row then
          if search.row >= first and search.row <= row then search.row = nil
          elseif search.row > row then search.row = search.row - removed end
        end
        if search and search.mark then
          if search.mark.row >= first and search.mark.row <= row then search.mark=nil
          elseif search.mark.row > row then search.mark.row=search.mark.row-removed end
        end
        self.chatGagged = (self.chatGagged or 0) + 1
        return
      end
      row=first-1
    end
  end
  self.chatGagQueue = self.chatGagQueue or {}
  for i=#self.chatGagQueue,1,-1 do
    if entry.at-self.chatGagQueue[i].at > self.CHAT_GAG_SECONDS then table.remove(self.chatGagQueue,i) end
  end
  table.insert(self.chatGagQueue, entry)
end

function ArjUI:consumeChatGag(text)
  if not (self.settings and self.settings.chatGag) then self.chatGagQueue=nil; return false end
  local queue = self.chatGagQueue
  if not queue or #queue == 0 then return false end
  local now = getEpoch()
  for i = #queue, 1, -1 do
    if now - queue[i].at > self.CHAT_GAG_SECONDS then table.remove(queue, i) end
  end
  for i, entry in ipairs(queue) do
    if chatLineMatches(text, entry) then
      table.remove(queue, i)
      self.chatGagged = (self.chatGagged or 0) + 1
      return true
    end
  end
  return false
end

-- Mudlet's search box searches the main window, which the router empties, so
-- GAME OUTPUT has its own: list the latest matches, each scrolling to its line.
ArjUI.findMarker = "⌕ "
function ArjUI:findInOutput(text)
  if not self.console then return end
  self:mirrorMain()
  self:flushSurfaceOutput()
  local needle = (text or ""):lower()
  local name = self.console.name
  local last = getLastLineNumber(name)
  local lines = getLines(name, 0, last + 1) or {}
  local hits = {}
  for i = #lines, 1, -1 do
    local line = lines[i]
    -- Skip earlier results and the echoed find command itself.
    if line:sub(1, #self.findMarker) ~= self.findMarker and line:lower() ~= "ui find " .. needle
      and line:lower():find(needle, 1, true) then
      table.insert(hits, 1, {line = i - 1, text = line})
      if #hits == 10 then break end
    end
  end
  if #hits == 0 then
    self.console:cecho("<dim_gray>" .. self.findMarker .. "No GAME OUTPUT line contains '" .. text .. "'.<reset>\n")
    return
  end
  self.console:cecho(string.format("<gold>%sLatest %d match%s for '%s' (click to scroll there):<reset>\n",
    self.findMarker, #hits, #hits == 1 and "" or "es", text))
  for _, hit in ipairs(hits) do
    local shown = hit.text:gsub("^%s+", "")
    if #shown > 120 then shown = shown:sub(1, 117) .. "..." end
    self.console:cecho("<dim_gray>" .. self.findMarker .. "<reset>")
    self.console:echoLink(string.format("line %d: %s", hit.line + 1, shown),
      "ArjUI:scrollOutputTo(" .. hit.line .. "," .. (self.outputTrim or 0) .. ")", "Scroll GAME OUTPUT to this line", true)
    self.console:echo("\n")
  end
end

-- Trimming GAME OUTPUT's oldest lines renumbers the rest. Keep the search
-- position and highlight on their lines, and let older find links resolve.
function ArjUI:outputTrimmed(removed)
  self.outputTrim = (self.outputTrim or 0) + removed
  local search = self.outputSearch or {}
  if search.row then search.row = search.row >= removed and search.row - removed or nil end
  if search.mark then
    search.mark.row = search.mark.row - removed
    if search.mark.row < 0 then search.mark = nil end
  end
end

-- scrollTo() names the bottom line of the upper pane, which takes about three
-- quarters of the console once split. Aim to show the match in its upper half.
function ArjUI:scrollOutputTo(line, trimAt)
  if not (self.console and scrollTo) then return end
  -- A find link names its line as numbered when it was listed.
  if trimAt then line = line - ((self.outputTrim or 0) - trimAt) end
  if line < 0 then return end
  local _, rowHeight = calcFontSize(self.console.name)
  local rows = math.max(1, math.floor(self.console:get_height() * .75 / math.max(1, rowHeight or 14)))
  scrollTo(self.console.name, math.min(getLastLineNumber(self.console.name), line + math.floor(rows * .6)))
end

-- Character (not byte) length, as Mudlet cursor columns count characters.
local function chars(text) return utf8 and utf8.len(text) or #text end

-- F3 / Shift+F3 step through GAME OUTPUT matches, as in Mudlet's main window.
-- Mudlet's optional F3 shortcut would take the key first, so it is paused
-- while the UI covers the main window and restored when hidden or removed.
function ArjUI:bindOutputKeys(on)
  -- A script reload can inherit the F3 bindings from an older package.
  for _, id in ipairs(self.outputKeys or self.searchKeys or {}) do pcall(killKey, id) end
  self.searchKeys = nil
  self.outputKeys = {}
  -- The pause is saved with the UI settings: Mudlet saves its own profile
  -- settings on exit, often without this script's teardown having run.
  if not on then
    if self.f3Paused and pcall(setConfig, "f3SearchEnabled", true) then self.f3Paused = false; self:saveSettings() end
    return
  end
  local ok, f3 = pcall(getConfig, "f3SearchEnabled")
  if ok and f3 == true and pcall(setConfig, "f3SearchEnabled", false) then self.f3Paused = true; self:saveSettings() end
  local keys, mods = mudlet.key, mudlet.keymodifier
  local function bind(modifiers, key, callback)
    local bound, id = pcall(tempKey, modifiers, key, callback)
    if bound and id then table.insert(self.outputKeys, id) end
  end
  bind(mods.None, keys.F3, function() self:searchOutput("newer") end)
  bind(mods.Shift, keys.F3, function() self:searchOutput("older") end)
  -- Main Ctrl+Return clears Mudlet's main console before package keys run.
  local function live() scrollTo(self.console.name) end
  bind(mods.Control, keys.End, live)
  bind(mods.Control + mods.Keypad, keys.End, live)
  bind(mods.Control + mods.Keypad, keys.Enter, live)
end

-- Put back the colors under the previous match's highlight.
function ArjUI:clearSearchHighlight()
  local mark = self.outputSearch and self.outputSearch.mark
  if not (mark and self.console) then return end
  self.outputSearch.mark = nil
  local name = self.console.name
  if ((getLines(name, mark.row, mark.row + 1) or {})[1] or "") ~= mark.text then return end
  moveCursor(name, mark.x, mark.row)
  for i, c in ipairs(mark.colors) do
    selectSection(name, mark.x + i - 1, 1)
    setFgColor(name, c[1], c[2], c[3])
    setBgColor(name, c[4], c[5], c[6])
  end
  deselect(name)
  moveCursorEnd(name)
end

-- direction "older" searches up from the newest line, "newer" back down.
-- A new query starts from the bottom, like Mudlet's search box.
function ArjUI:searchOutput(direction, query)
  if not self.console then return end
  self:flushSurfaceOutput()
  local search = self.outputSearch
  if query ~= nil then
    query = query:gsub("^%s+", ""):gsub("%s+$", "")
    if query ~= search.query then search.query, search.row = query, nil end
  end
  self:clearSearchHighlight()
  if not search.query or search.query == "" then return end
  local name = self.console.name
  local last = getLastLineNumber(name)
  local lines = getLines(name, 0, last + 1) or {}
  local needle = search.query:lower()
  local from = search.row or (last + 1)
  local step = direction == "newer" and 1 or -1
  local found
  for row = from + step, step > 0 and last or 0, step do
    local text = lines[row + 1] or ""
    local at = text:lower():find(needle, 1, true)
    if at then found = {row = row, text = text, at = at}; break end
  end
  self.searchBox:setStyleSheet(string.format("QPlainTextEdit { background-color: %s; color: %s; border: 1px solid %s; font-size: 11px; }",
    self.colors.bgDark, self.colors.textMid, found and self.colors.borderDivider or self.colors.textRed))
  if not found then return end
  search.row = found.row
  local x = chars(found.text:sub(1, found.at - 1))
  local length = chars(search.query)
  local mark = {row = found.row, x = x, text = found.text, colors = {}}
  moveCursor(name, x, found.row)
  for i = 0, length - 1 do
    selectSection(name, x + i, 1)
    local r, g, b = getFgColor(name)
    local rb, gb, bb = getBgColor(name)
    mark.colors[i + 1] = {r, g, b, rb, gb, bb}
  end
  selectSection(name, x, length)
  setFgColor(name, 0, 0, 0)
  setBgColor(name, 201, 162, 39)
  deselect(name)
  moveCursorEnd(name)
  -- The highlighted text differs from the plain line only in color.
  search.mark = mark
  self:scrollOutputTo(found.row)
end

-- Mudlet writes echoed commands (per the profile's command-echo preference),
-- echo()/cecho() without a window, and its own notices to the main window,
-- which the UI covers. Copy those into GAME OUTPUT, in order and with their
-- colors. Server lines are routed by the trigger above and stay in the main
-- window for logging; Mudlet wraps them into several rows after the trigger,
-- so the next call skips rows until the routed text's non-space characters
-- are used up. A command typed at a GA prompt is inserted into the prompt's
-- row, so the rest of that row is mirrored as the echo. The main window's last
-- row may still be receiving text and waits; inside the router, `current` is
-- the server line's row, and only rows above it are mirrored.
local function nonSpace(text) return #(text:gsub("%s", "")) end

function ArjUI:resetMainMirror()
  self.mainRow, self.mainCol, self.mainPending = getLastLineNumber("main"), 0, nil
end

function ArjUI:skipRoutedRows(pending, limit)
  local rows = getLines("main", pending.row, limit + 1) or {}
  local want = pending.text:gsub("%s", "")
  local first = (rows[1] or ""):gsub("%s", "")
  -- A gagged or trimmed line no longer starts here: skip nothing.
  if want ~= "" and (first == "" or want:sub(1, #first) ~= first:sub(1, #want)) then return pending.row, 0 end
  local need = #want
  for i, text in ipairs(rows) do
    local n = nonSpace(text)
    if n >= need or i == #rows then
      local col, count = 0, 0
      if need > 0 then
        for j = 1, #text do
          if text:sub(j, j):find("%S") then
            count = count + 1
            if count == need then col = j; break end
          end
        end
        if count < need then col = #text end
      end
      -- Keep the routed line's own trailing spaces out of an inserted echo.
      local trail = #(pending.text:match("%s*$"))
      col = col + math.min(trail, #(text:sub(col + 1):match("^%s*")))
      -- A routed blank line is already handled (see the sentinel below).
      return pending.row + i - 1, math.max(col, 1)
    end
    need = need - n
  end
  return pending.row, 1
end

-- Mudlet stamps a wrapped line's later rows with a dashed placeholder time.
local function continues(row)
  if row < 1 then return false end
  local stamp = getTimestamp("main", row)
  return type(stamp) == "string" and stamp:sub(1, 1) == "-"
end

-- sysDataSendRequest carries the command but not send()'s echo flag.
-- Mirror earlier script rows before automation sends a matching direction.
function ArjUI:sendSilent(command)
  self:mirrorMain()
  send(command, false)
end

-- The direction has already been logged on the covered main console.
-- Only suppress its exact, newly echoed tail during the corresponding send.
-- Never filter incoming text, aliases with arguments or timer-driven mirrors.
local walkDirections = {
  n=true, s=true, e=true, w=true, ne=true, nw=true, se=true, sw=true, u=true, d=true,
  north=true, south=true, east=true, west=true, northeast=true, northwest=true,
  southeast=true, southwest=true, up=true, down=true,
}

function ArjUI:mirrorMain(current, command)
  if not self.console or self.hidden or not self.mainRow then return end
  local limit = current and current - 1 or getLastLineNumber("main") - 1
  if self.mainPending then
    if self.mainPending.row > limit then return end
    self.mainRow, self.mainCol = self:skipRoutedRows(self.mainPending, limit)
    self.mainPending = nil
  end
  local walk = command and inWilderness(self) and walkDirections[trim(command):lower()]
    and getConfig("showSentText")
  local row, col, moved = self.mainRow, self.mainCol, false
  while row <= limit do
    local text = (getLines("main", row, row + 1) or {})[1] or ""
    -- Mudlet's wrap rows of this line, joined back into one GAME OUTPUT line.
    local last = row
    while last < limit and continues(last + 1) do last = last + 1 end
    local tail = text:sub(col + 1)
    local rest = last > row and table.concat(getLines("main", row + 1, last + 1) or {}) or ""
    -- Advance the mirror cursor as usual, even for queued moves.
    local skip = walk and last == limit and tail .. rest == command
    if not skip and (tail .. rest):find("%S") then
      moved = true
      if last == row then
        local x = chars(text:sub(1, col))
        moveCursor("main", x, row)
        if col == 0 then selectCurrentLine("main") else selectSection("main", x, chars(tail)) end
        copy("main")
        self:appendOutput(appendBuffer)
      else
        -- Join the rows in a hidden scratch line, then append that line, so
        -- links survive and GAME OUTPUT wraps it at its own width.
        local scratch = "ArjUI_MirrorScratch"
        createMiniConsole(scratch, 0, 0, 1, 1)
        hideWindow(scratch)
        clearWindow(scratch)
        for r = row, last do
          local rowText = r == row and text or (getLines("main", r, r + 1) or {})[1] or ""
          local x = chars(rowText:sub(1, r == row and col or 0))
          local n = chars(rowText) - x
          if n > 0 then
            moveCursor("main", x, r)
            selectSection("main", x, n)
            copy("main")
            moveCursor(scratch, chars((getLines(scratch, 0, 1) or {})[1] or ""), 0)
            paste(scratch)
          end
        end
        moveCursor(scratch, 0, 0)
        selectCurrentLine(scratch)
        copy(scratch)
        self:appendOutput(appendBuffer)
        clearWindow(scratch)
      end
    elseif not skip and col == 0 then
      self:appendOutput(cecho, "\n")
    end
    -- Column 1 past an empty row marks it handled without emitting it again.
    if last < limit then row, col = last + 1, 0
    else
      row = last
      col = math.max(#((getLines("main", last, last + 1) or {})[1] or ""), 1)
      break
    end
  end
  self.mainRow, self.mainCol = row, col
  -- Leave the main cursor on the line a running trigger is processing.
  if moved then moveCursorEnd("main") end
end

function ArjUI:setupAliases()
  -- Kill existing aliases if any
  if self.uiOnAlias then pcall(function() killAlias(self.uiOnAlias) end) end
  if self.uiOffAlias then pcall(function() killAlias(self.uiOffAlias) end) end
  if self.debugAlias then pcall(function() killAlias(self.debugAlias) end) end
  for _, id in ipairs(self.portAliases or {}) do pcall(function() killAlias(id) end) end
  self.portAliases = {}
  
  -- Hide/show retains state and widgets rather than rebuilding callbacks.
  self.uiOnAlias = tempAlias("^ui on$", function()
    ArjUI:setVisible(true)
    cecho("<green>[ArjUI]<reset> UI enabled.\n")
  end)
  
  -- ui off - kill the UI and restore default Mudlet
  self.uiOffAlias = tempAlias("^ui off$", function()
    ArjUI:setVisible(false)
    cecho("<yellow>[ArjUI]<reset> UI disabled. Type 'ui on' to re-enable.\n")
  end)
  
  -- ui debug - show GMCP data status in ArjUI console
  self.debugAlias = tempAlias("^ui debug$", function()
    if ArjUI then ArjUI:showDebugReport() end
  end)
  
  table.insert(self.portAliases, tempAlias("^ui game(?: (.*))?$", function() self:gameCommand(matches[2]) end))
  table.insert(self.portAliases, tempAlias("^ui layout(?: (reset|lock|unlock))?$", function() ArjUI:layoutCommand(matches[2]) end))
  table.insert(self.portAliases, tempAlias("^ui panel ([a-z0-9_:]+) (show|hide|minimize|restore|maximize|dock|float|lock|unlock)$", function()
    ArjUI:panelAction(matches[2],matches[3])
  end))
  -- ui help
  table.insert(self.portAliases, tempAlias("^/debugplayers$", function() ArjUI:debugPlayers() end))
  table.insert(self.portAliases, tempAlias("^ui help$", function() ArjUI:showHelp() end))
  -- ui damage [reset]
  table.insert(self.portAliases, tempAlias("^ui damage$", function() ArjUI:reportDamage(false) end))
  table.insert(self.portAliases, tempAlias("^ui damage reset$", function() ArjUI:reportDamage(true) end))
  -- ui set [<name> on|off]
  table.insert(self.portAliases, tempAlias("^ui set$", function() ArjUI:showSettings() end))
  -- ui find <text>
  table.insert(self.portAliases, tempAlias("^ui sound(?: (.+))?$", function() ArjUI:soundCommand(matches[2]) end))
  table.insert(self.portAliases, tempAlias("^ui music(?: (.+))?$", function() ArjUI:musicCommand(matches[2]) end))
  table.insert(self.portAliases, tempAlias("^ui find (.+)$", function() ArjUI:findInOutput(matches[2]) end))
  table.insert(self.portAliases, tempAlias("^ui font(?: (.+))?$", function() ArjUI:fontCommand(matches[2]) end))
  table.insert(self.portAliases, tempAlias("^ui set (\\w+) (on|off)$", function()
    local key, val = matches[2], matches[3] == "on"
    if ArjUI:setSetting(key, val) then
      ArjUI:note(string.format("<cyan>[ArjUI] %s is now %s.", key, val and "on" or "off"))
    elseif ArjUI.settingsDefaults[key] == nil then
      ArjUI:note("<indian_red>[ArjUI] Unknown toggle '" .. key .. "'. Type 'ui set' to list them.")
    end
  end))
end

-- ============================================================
-- BOOT
-- ============================================================

-- A manual install doesn't raise sysServerGuiInstalled. Use the same handoff
-- as Mudlet's game installer, without broadcasting a synthetic install event.
-- Base UI owns persistence and waits out package upgrades before restoring.
local function yieldStarterDock()
  local ui = BaseUI
  if type(ui) ~= "table" or type(ui.settings) ~= "table" or ui.settings.hidden
      or ui.settings.standingAside ~= nil or type(ui.standAside) ~= "function"
      or type(ui.serverGuiRemoved) ~= "function" then return end
  local ok = pcall(ui.standAside, nil, "Arjinius Client")
  if not ok then
    cecho("<yellow>[ArjUI] If extra bars cover CHAT, type baseui hide.\n")
  end
end

-- Handle either script order on profile load and later Base UI installation.
yieldStarterDock()
ArjUI:init()
ArjUI:setupCaptureTriggers()
ArjUI:setupRouteAll()
ArjUI:setupAliases()
table.insert(ArjUI.eventHandlers, registerAnonymousEventHandler("sysLoadEvent", yieldStarterDock))
table.insert(ArjUI.eventHandlers, registerAnonymousEventHandler("sysInstallPackage", function(_, name)
  if name == "mudlet-base-ui" then yieldStarterDock() end
end))
table.insert(ArjUI.eventHandlers, registerAnonymousEventHandler("sysUninstallPackage", function(_, name)
  if name ~= "Arjinius Client" then return end
  if ArjAuto then ArjAuto:kill() end
  if ArjMapper then ArjMapper:kill() end
  ArjUI:kill()
end))

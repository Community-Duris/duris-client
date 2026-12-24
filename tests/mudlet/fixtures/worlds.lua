local T = DurisTest
local originalInfo, originalOpen = getConnectionInfo, openUrl
local host, opened = "mud.duris.sbs.example", {}
getConnectionInfo = function() return host,7777,true end
openUrl = function(url) opened[#opened+1] = url end
local function room(zone, id)
  T.emit("Room.Info",{num=id or 90010,zone=zone,name="Gate",area="Test area",exits={n=90011}})
end
local function selectSource(row)
  local menu = assert(ArjUI.currentMenu, "map source menu opened")
  local entries = menu.windowList[menu.name.."_entries"]
  local item = entries.windowList[menu.name.."_"..row]
  -- ScrollBox children report local coordinates.
  return {{type="click", x=menu:get_x()+2+item:get_x()+20, y=menu:get_y()+22+item:get_y()+10}}
end
local function openSources() return {T.click(ArjUI.mapSourceBtn)} end
local retiredFile, pausedDownloads, pausedLabel
local function links() return {T.click(ArjUI.globeBtn),T.click(ArjUI.areaLabel)} end
T.steps({
  {name="unknown",run=function()
    raiseEvent("sysConnectionEvent")
    room(9001)
    T.check(ArjUI.gameMode=="auto" and not ArjUI.game,"unknown hostname stays unresolved")
    T.check(T.lines("ArjUI_Console"):find("Type ui game sbs or ui game newduris",1,true),"unknown host names the selection command")
    T.check(ArjUI.state.room=="Gate" and not next(ArjMapper.requests or {}),"room works without website")
  end,actions=links},
  {name="sbs",run=function()
    T.check(#opened==0,"unresolved wiki buttons stay idle")
    host="MUD.DURIS.SBS."
    raiseEvent("sysConnectionEvent")
    T.emit("Char.Status",{name="Birch",level=30,class="Warrior",race="Human"})
    room(9001)
  end,wait=.6,verify=function()
    T.check(ArjUI.game=="sbs" and ArjMapper.state.zoneData[9001].nodes[1].name=="Bronze Gate","SBS graph via normalized host")
  end,actions=links},
  {name="override",run=function()
    T.check(opened[1]=="https://duris.sbs/wiki/map" and opened[2]=="https://duris.sbs/wiki/zones/9001","SBS wiki destinations")
    room(9002)
    T.check(ArjMapper.requests[9002],"SBS download is outstanding")
    room(9001)
    ArjUI.damage.session=75
    expandAlias("ui game newduris")
    T.check(not next(ArjMapper.state.zoneData) and not ArjMapper.requests[9002],"old cache and request retired")
    T.check(ArjUI.playerName=="Birch" and ArjUI.state.charLevel==30 and ArjUI.state.room=="Gate"
      and ArjUI.initialDataRequested and ArjUI.damage.session==75,"override keeps the connected character")
  end,wait=1.3,verify=function()
    T.check(ArjMapper.state.zoneData[9001].nodes[1].name=="New Duris Gate" and not ArjMapper.state.zoneData[9002],"current zone reloads from the selected world; overlapping zone and late download isolated")
  end,actions=links},
  {name="auto-again",run=function()
    T.check(opened[3]=="https://www.newduris.com/wiki/map" and opened[4]=="https://www.newduris.com/wiki/zones/9001","New Duris wiki destinations")
    ArjUI:loadSettings()
    T.check(ArjUI.gameMode=="newduris","override survives settings reload")
    host="mud.newduris.com"
    expandAlias("ui game auto")
    T.check(ArjUI.game=="newduris" and ArjUI.gameReason=="hostname" and ArjMapper.state.zoneData[9001],"same world keeps the graph")
  end},
  {name="sbs-by-ip",run=function()
    host="74.208.126.44"
    raiseEvent("sysConnectionEvent")
    expandAlias("ui game sbs")
    T.emit("Char.Status",{name="Birch",level=30,class="Warrior",race="Human"})
    room(9001)
  end,wait=.6,verify=function()
    T.check(ArjUI.mapSourceMode=="auto" and ArjUI.game=="sbs","map defaults to Auto on older profiles")
    T.check(ArjMapper.state.zoneData[9001].nodes[1].name=="Bronze Gate","Auto follows the configured SBS game")
    local zoneButton,sourceButton = ArjUI.areaLabel,ArjUI.mapSourceBtn
    T.check(zoneButton:get_width()==sourceButton:get_width() and zoneButton:get_width()<ArjUI.mapSection:get_width()*.42
      and zoneButton:get_x()+zoneButton:get_width()<sourceButton:get_x() and zoneButton:get_y()==sourceButton:get_y(),
      "MAP header has two half-width buttons on one row")
  end,actions=openSources},
  {name="map-source-menu",run=function()
    T.check(ArjUI.currentMenu,"map source menu opened by clicking ND / SBS")
    ArjUI.damage.session=55
    room(9008)
  end,verify=function()
    T.check(ArjMapper.requests[9008],"SBS request for the current zone is still pending")
  end,actions=function()
    retiredFile = T.mapDownloadPaths[#T.mapDownloadPaths]
    return selectSource(3)
  end},
  {name="new-duris-map-on-sbs",run=function()
    T.check(ArjUI.game=="sbs" and ArjUI.gameMode=="sbs" and ArjUI.mapSourceMode=="newduris",
      "New Duris map leaves SBS as the selected game")
    T.check(ArjUI.playerName=="Birch" and ArjUI.damage.session==55 and ArjMapper.state.currentRoom==90010,
      "map source change keeps the character, combat totals and room")
    T.check(not ArjMapper.state.zoneData[9001],"old source cache is cleared")
  end,wait=.5,verify=function()
    T.check(ArjMapper.state.zoneData[9008].nodes[1].name=="New Duris Gate",
      "current zone fetched and rendered from New Duris without a new room event")
    ArjUI:loadSettings()
    T.check(ArjUI.mapSourceMode=="newduris" and ArjUI.gameMode=="sbs","profile reload restores both selections")
  end,actions=links},
  {name="retired-map-download",run=function()
    T.check(opened[5]=="https://duris.sbs/wiki/map" and opened[6]=="https://duris.sbs/wiki/zones/9008",
      "wiki buttons still open the connected game's site")
  end,wait=3,verify=function()
    T.check(ArjMapper.state.zoneData[9008].nodes[1].name=="New Duris Gate" and not next(ArjMapper.requests),
      "late SBS response cannot replace the New Duris graph")
    local file = io.open(retiredFile,"r")
    if file then file:close() end
    T.check(not file,"retired download removed its temporary file")
  end},
  {name="room-missing-from-map",run=function()
    room(9008,90099)
  end,wait=.4,verify=function()
    T.check(not next(ArjMapper.ui.roomLabels) and
      ArjMapper.ui.zoneContainer.message:find("Room missing<br/>from this map",1,true),
      "alternate map without the current room shows an explanation in place of the graph")
  end,actions=openSources},
  {name="select-sbs-map",run=function() room(9001) end,actions=function() return selectSource(2) end},
  {name="sbs-map-restored",run=function()
    T.check(ArjUI.mapSourceMode=="sbs" and ArjUI.game=="sbs","SBS map was selected")
  end,wait=.5,verify=function()
    T.check(ArjMapper.state.zoneData[9001].nodes[1].name=="Bronze Gate","SBS map reloaded")
  end,actions=openSources},
  {name="select-auto-map",run=function() end,actions=function() return selectSource(1) end},
  {name="automatic-map-restored",run=function()
    T.check(ArjUI.mapSourceMode=="auto" and ArjUI.game=="sbs","Auto was restored without changing the game")
  end,wait=.5,verify=function()
    T.check(ArjMapper.state.zoneData[9001].nodes[1].name=="Bronze Gate","Auto reloads from SBS")
    pausedLabel = ArjMapper.ui.roomLabels.room_90010
    pausedDownloads = #T.mapDownloadPaths
    expandAlias("mapper off")
  end,actions=openSources},
  {name="select-new-duris-while-paused",run=function() end,actions=function() return selectSource(3) end},
  {name="map-source-stays-paused",run=function()
    T.check(ArjUI.mapSourceMode=="newduris" and ArjUI.game=="sbs","paused choice is saved independently")
    T.check(#T.mapDownloadPaths==pausedDownloads and ArjMapper.ui.roomLabels.room_90010==pausedLabel
      and not pausedLabel.hidden,"selecting a map source leaves the paused map visible and starts no download")
    expandAlias("mapper on")
  end,wait=.65,verify=function()
    T.check(ArjMapper.state.zoneData[9001].nodes[1].name=="New Duris Gate",
      "resume reloads the current zone using the saved choice")
    getConnectionInfo,openUrl=originalInfo,originalOpen
  end},
})

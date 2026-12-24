local T=DurisTest
local timeBeforePager
local function status(name) T.emit("Char.Status",{name=name,level=12}) end
local function room(n)
  T.emit("Room.Info",{num=n,zone=9001,name="Room "..n,area="Shared number",exits={}})
end
local function count(cmd)
  local n=0
  for _,v in ipairs(T.commands) do if v.command==cmd then n=n+1 end end
  return n
end
local function entries() return count("rust-entry")+count("sbs-entry") end
local function roster()
  feedTriggers("Account: testaccount\nBeta ends on 2027-01-01 (UTC).\n\nCharacters:\n")
end
local function selectCharacter(name)
  raiseEvent("sysDataSendRequest",name)
  room(90010)
  status(name)
end
T.steps({
  {name="world-settings",run=function()
    expandAlias("login add sbs-entry")
    ArjUI.customCommands.players={{text="SBS",cmd="look"}}
    ArjUI:saveCustomCommands()
    ArjUI:openPrivateChat("Alice")
    expandAlias("ui game newduris")
    T.check(not ArjUI.privateChats.alice and not ArjUI.panels["tell:alice"],"private sender retired")
    T.check(not next(ArjAuto.loginCommands) and #ArjUI.customCommands.players==0,"SBS commands isolated")
    expandAlias("login add rust-entry")
    ArjAuto.settings.roller=true
    feedTriggers("Place your bonuses as you think will fit your playing style\n")
    T.check(count("y")==0,"imported roller cannot answer Rust bonus placement")
    status("Arden"); status("Arden")
    feedTriggers("Reconnecting.\n")
    T.check(count("rust-entry")==1 and count("sbs-entry")==0,"one command per entry")
    feedTriggers("Account: madeup\nA player mentions a roster.\nCharacters:\n")
    T.check(ArjUI.playerName=="Arden","unrelated text cannot close character")
  end},
  {name="roster",run=function()
    ArjAuto:startTimer("guard",3,"stale-action")
    ArjAuto:after(1,function() send("stale-action",false) end)
    roster()
    T.check(ArjUI.rustRoster and not ArjUI.playerName and not next(ArjAuto.timers),"roster retires previous entry and timers")
    room(90011); status("Arden")
    T.emit("Group.Status",{members={{name="Old ally"}}})
    T.check(not ArjMapper.state.currentRoom and #ArjUI.state.group==0 and not ArjUI.playerName,"late gameplay ignored in roster")
    ArjUI:requestTabData("who")
    feedTriggers("Reconnecting.\n")
    T.check(count("who")==0 and count("rust-entry")==1,"no menu sends")
    selectCharacter("Arden")
    T.check(ArjUI.playerName=="Arden" and ArjMapper.state.currentRoom==90010 and count("rust-entry")==2,"same character re-entry replays early room once")
    raiseEvent("sysProtocolDisabled","GMCP"); raiseEvent("sysProtocolEnabled","GMCP"); status("Arden")
    T.check(count("rust-entry")==2,"protocol resync is not a login")
    roster(); selectCharacter("Birch")
    T.check(ArjUI.playerName=="Birch" and count("rust-entry")==3,"different character entry")
    -- Game data is off at entry: commands follow the selection before any identity.
    roster()
    for _,command in ipairs({"Cedar","look","toggle gmcp"}) do raiseEvent("sysDataSendRequest",command) end
    room(90010); status("Cedar")
    T.check(ArjUI.playerName=="Cedar" and not ArjUI:atAccountMenu() and ArjMapper.state.currentRoom==90010
      and count("rust-entry")==4,"identity resumed after gameplay commands confirms the entry")
    roster(); selectCharacter("Birch")
    room(90010)
    T.emit("Room.Info",{num=90010,npcs={{name="wolf",keyword="wolf"}},players={{name="Axe"}}})
    T.emit("Group.Status",{members={{name="Old ally"}},size=1})
    T.emit("Ship.Contacts",{contacts={{id="AA",bearing=10,you_targeting=true}}})
    ArjAuto:startTimer("contacts",3,"stale-action")
    feedTriggers("GMCP off. No game data will be sent over GMCP.\n")
    T.check(#ArjUI.state.group==0 and not ArjAuto:targetContact() and not next(ArjAuto.timers),"stream withdrawal retires group and ship actions")
    T.check(#ArjUI.state.npcs==0 and #ArjUI.state.players==0,"in-game GMCP toggle invalidates room targets")
    T.emit("Room.Info",{num=90010,npcs={{name="a red shape",keyword=""}}})
    T.check(T.lines(ArjUI.mobsBox.name):find("a red shape",1,true),"New Duris lists a masked NPC")
    expandAlias("ui game sbs")
    T.check(not T.lines(ArjUI.mobsBox.name):find("a red shape",1,true),"a world change redraws room rows under the selected game")
    T.check(ArjAuto.loginCommands[1]=="sbs-entry" and ArjUI.customCommands.players[1].text=="SBS","legacy SBS settings restored")
    T.check(ArjUI.playerName=="Birch" and ArjUI.initialDataRequested and count("sbs-entry")==0,
      "a world change keeps the entered character and replays no login commands")
    status("Birch")
    T.check(count("sbs-entry")==0,"changing the world mid-entry never replays login commands")
    expandAlias("ui game newduris")
    -- A fresh entry schedules the background clock query behind the pager.
    roster(); selectCharacter("Birch")
    ArjUI:watchSpellCommand("spells")
    feedTriggers("1st CIRCLE:\nmagic missile\n[Return to continue, (q)uit, (r)efresh, (b)ack, or page number (1/2)]\n")
    timeBeforePager=count("time")
  end,wait=1.3,verify=function()
    T.check(count("stale-action")==0,"delayed and repeating sends canceled")
    T.check(ArjUI.spellCapture.waiting and count("time")==timeBeforePager,"background clock leaves the player-owned pager alone")
  end},
  {name="uninstall",run=function()
    uninstallPackage("Arjinius Client")
  end,wait=.3,verify=function()
    assert(installPackage(T.run.."/duris-client.mpackage"))
  end},
  {name="reinstall",run=function() end,wait=.8,verify=function()
    local before=entries()
    status("Birch")
    T.check(ArjUI.initialDataRequested and entries()==before,"an upgrade on a live entry replays no login commands")
    raiseEvent("sysConnectionEvent")
    status("Birch")
    T.check(entries()==before+1,"the next connection runs them once")
  end},
})

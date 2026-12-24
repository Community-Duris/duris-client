local T=DurisTest
local record=send
send=function(...)
  record(...)
  return T.originalSend(...)
end
local function lines(widget) return T.lines(widget.name) end
local function playerClick(index)
  local w,h=calcFontSize(9)
  return {type="click",x=ArjUI.enemyBox:get_x()+w*2,y=ArjUI.enemyBox:get_y()+h*(index-.5)}
end
T.steps({
  {name="connect",run=function()
    expandAlias("ui game newduris")
    connectToServer("127.0.0.1",T.config.gmcp_port)
  end,wait=.4},
  {name="rust-entry",run=function()
    T.originalSend("enter",false)
  end,wait=1.6,verify=function()
    T.check(ArjUI.playerName=="Portmage" and ArjUI.state.hp==31 and ArjUI.state.roomNum==133019,"Rust entry decodes through native GMCP")
    T.check(not ArjUI.session and not ArjUI.gmcpNegotiation.capabilities,"shared panels work without SBS subscriptions")
    T.check(ArjUI.state.timeOfDay=="dusk" or ArjUI.state.timeOfDay=="night","automatic Rust time reply recognized")
    T.check(not lines(ArjUI.console):find("(EST)",1,true),"automatic time trailer hidden")
  end,actions=function() return {T.click(ArjUI.tabButtons.spells)} end},
  {name="catalog",run=function() end,wait=.7,verify=function()
    local n=#(ArjUI.state.spellList or {})
    T.check(n>60,"paginated Rust catalog published: "..n.." lines; pending "..tostring(ArjUI.spellCapture and #ArjUI.spellCapture.lines))
    T.check(not ArjUI.state.spellCommand and not ArjUI.state.spellOutput,"opening catalog sends no preparation command")
    T.originalSend("memorize",false)
  end},
  {name="preparation",run=function() end,wait=.45,verify=function()
    T.check(ArjUI.state.spellCommand=="memorize" and ArjUI.state.spellOutput[1]:find("You can memorize",1,true),"typed preparation reply captured")
  end,actions=function() return {T.click(ArjUI.spellTabs.spells)} end},
  {name="rendered-catalog",run=function() end,wait=.45,verify=function()
    local catalog=lines(ArjUI.spellsBox)
    T.check(catalog:find("magic missile",1,true) and catalog:find("globe of invulnerability",1,true),"native SPELLS click renders the first and last catalog pages")
  end},
  {name="manual-pager",run=function()
    T.originalSend("spells",false)
  end,wait=.4,verify=function()
    T.check(ArjUI.spellCapture and ArjUI.spellCapture.waiting,"manual catalog leaves pager in player control")
    expandAlias("",false)
  end},
  {name="gear",run=function()
    T.check(not ArjUI.spellCapture and ArjUI.state.spellList[#ArjUI.state.spellList]:find("globe of invulnerability",1,true),"manual reply finished")
    ArjUI:requestTabData("inv")
  end,wait=.35,verify=function()
    T.check(lines(ArjUI.invBox):find("[4] a small bandage",1,true),"real Rust carried item multiplicity")
    ArjUI:requestTabData("eq")
  end},
  {name="who",run=function()
    T.check(ArjUI.state.equipment and #ArjUI.state.equipment.lines==0,"real Rust empty equipment")
    ArjUI:requestTabData("who")
  end,wait=.35,verify=function()
    T.check(ArjUI.state.whoList and lines(ArjUI.whoBox):find("visible god",1,true),"Rust WHO captured")
    T.originalSend("time",false)
  end},
  {name="room-refresh",run=function()
    T.check(lines(ArjUI.console):find("(EST)",1,true),"manual time reply remains visible")
    T.originalSend("refresh",false)
  end,wait=.35,verify=function()
    T.check(ArjUI.state.roomNum==2006 and ArjUI.state.affects[1].name=="armor","Rust room and timed affect snapshots")
    T.emit("Room.Info",{num=2006,players={{name="a Human"},{name="a Human"},{name="Runa"}},npcs={{name="a red shape",keyword=""}}})
    T.check(lines(ArjUI.enemyBox):find("a Human",1,true) and lines(ArjUI.mobsBox):find("a red shape",1,true),"viewer-visible labels preserved")
  end,actions=function() return {playerClick(1)} end},
  {name="masked-action",run=function()
    T.check(not ArjUI.currentMenu,"ambiguous player has no clickable action")
  end,actions=function() return {playerClick(3)} end},
  {name="named-action",run=function()
    T.check(ArjUI.currentMenu,"a distinct local name offers room actions")
    local entries=ArjUI:getContextMenuItems("players",nil,"Runa")
    T.check(entries[1].cmd=="look Runa" and #entries==5,"room-only name never offers global consent or custom commands")
    T.emit("Combat.Update",{target={name="wolf",healthPercent=43,health="big nasty wounds"}})
    feedTriggers("< T: Runa TC: pretty hurt E: wolf EC: nasty wounds>\n")
    T.check(ArjUI.state.tank=="Runa" and ArjUI.state.targetHpPct==43,"partial Rust prompt sets tank while preserving exact enemy HP")
    feedTriggers("< T: Runa TP: sta TC: pretty hurt E: wolf EP: sta EC: nasty wounds (warded)>\n")
    T.check(ArjUI.state.targetHpPct==43,"warded full prompt preserves exact percentage")
    feedTriggers("[Damage: 13 ]\n")
    T.check(ArjUI.damage.session==13 and ArjUI:damageSourceLabel():find("partial",1,true),"Rust displayed damage labeled partial")
    T.emit("Combat.Update",yajl.to_value('{"target":null}'))
    T.check(not ArjUI.state.target and ArjUI.state.iAmTank and ArjUI.state.tank==ArjUI.playerName,"combat end restores own tank bar")
    feedTriggers("< E: training EP: sta EC: excellent> \n")
    T.check(ArjUI.state.target=="training" and ArjUI.state.targetHpPct==100,"live dummy enemy-only prompt fills the target")
    feedTriggers("<> \n")
    T.check(not ArjUI.state.target,"empty idle prompt clears the text-owned enemy")
    T.emit("Ship.Contacts",{contacts={{id="**",name="Hidden",bearing=40,you_targeting=true}}})
    T.emit("Ship.Info",{id="**",name="Voyager"})
    T.emit("Room.Info",{num=2007,name="Deck",zone=20})
    T.emit("Ship.Contacts",{contacts={{id="**",name="Late",bearing=20,you_targeting=true}}})
    T.check(ArjUI.state.ship.departed and not ArjAuto:targetContact(),"departed unkeyed ship cannot drive target automation")
    -- Supplement the captured sorcerer with the gateway's non-caster report.
    send=record
    local before=#T.commands
    expandAlias("qkcargo")
    T.check(#T.commands==before,"unverified bridge cannot dispatch a dock run")
    T.emit("Ship.Info",{class=9,captain="Cap",status="&+yDOCKED&N",name="Frigate",id="FF"})
    expandAlias("qkcargo")
    T.check(T.commands[before+3].command=="s" and T.commands[before+4].command=="disembark"
      and T.commands[#T.commands-3].command=="n" and T.commands[#T.commands].command=="order undock","frigate uses its own entrance and return route")
    feedTriggers("You see a scout close by to your east.\n")
    T.check(ArjUI.scanCounts.E and ArjUI.scanCounts.E.n==1,"Rust scan formats a single visible figure")
    feedTriggers("You see a crowd close by to your east.\n")
    T.check(ArjUI.scanCounts.E.n==1,"crowd receives no invented head count")
    T.originalSend("noncaster",false)
    T.originalSend("spells",false)
  end,wait=.35,verify=function()
    T.check(ArjUI.state.nonCaster and #ArjUI.state.spellList==1,"explicit non-caster reply is complete")
  end},
  {name="disconnect",run=function() disconnect() end,wait=.35,verify=function()
    T.check(not ArjUI.playerName and not ArjUI.state.spellList,"disconnect clears Rust character")
  end},
})

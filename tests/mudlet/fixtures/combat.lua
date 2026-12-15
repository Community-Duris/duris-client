local T=DurisTest
ArjUI.initialDataRequested=true
T.emit("Char.Status",{name="VisualTester"})
T.emit("Char.Vitals",{hp=800,maxHp=1000,mana=100,maxMana=100,move=80,maxMove=100})
T.steps({
 {name="combat-affects",run=function()
  T.emit("Combat.Update",{target={name="bronze guardian",healthPercent=40,health="big nasty wounds",position="standing"},round={attacker="VisualTester",damage=73,damageType="slash",critical=false}})
  feedTriggers("[Damage: 73]\n")
  T.check(ArjUI.damage.fight==73,"GMCP damage not duplicated by text")
  feedTriggers("< T: Defender TP: sta TC: excellent E: bronze guardian EP: sta EC: big nasty wounds>\n")
  T.check(ArjUI.state.tank=="Defender" and ArjUI.state.target=="bronze guardian","prompt tank and target")
  T.emit("Char.Affects",{{name="sanctuary",duration=600},{name="heroism with a long name",duration=3600},{name="poison",duration=120},{name="stone skin",duration=60}})
  T.check(T.lines("ArjUI_BuffsBox"):find("heroism with a long name (60m)",1,true),"full buff name and duration rendered")
  T.check(T.lines("ArjUI_DebuffsBox"):find("poison",1,true),"debuff rendered")
 end},
 {name="crowded-affects",run=function()
  -- C affect_to_char prepends. Rust affects_of sorts by list position.
  local effects={{id=1903,name="medicus",duration=375,icon="shield"},
    {id=130,name="slow poison",duration=120},{id=471,name="path of frost",duration=120},
    {id=33,name="poison",duration=90},{id=102,name="slowness",duration=60}}
  for i=1,20 do effects[#effects+1]={name="ward "..i,duration=180} end
  T.emit("Char.Affects",effects)
  local buffs,debuffs=T.lines("ArjUI_BuffsBox"),T.lines("ArjUI_DebuffsBox")
  T.check(buffs:find("ward 20",1,true) and buffs:match("medicus %(6m%)%s*$"),"oldest retained and Medicus at the visible end")
  T.check(buffs:find("slow poison",1,true) and buffs:find("path of frost",1,true),"beneficial effects stay in buffs")
  T.check(debuffs:find("poison",1,true) and debuffs:find("slowness",1,true) and not debuffs:find("slow poison",1,true),"harmful effects stay in debuffs")
  local rows=getLastLineNumber("ArjUI_BuffsBox")
  expandAlias("ui panel tank maximize")
  T.check(getLastLineNumber("ArjUI_BuffsBox")<rows,"wider panel repacks existing effects")
  expandAlias("ui panel tank restore")
  T.check(T.lines("ArjUI_BuffsBox")==buffs,"restoring repacks without losing effects")
 end},
 {name="combat-end",run=function()
  feedTriggers("A bronze guardian is dead! R.I.P.\n")
  T.emit("Combat.Update",yajl.to_value('{"target":null,"tank":null}'))
  T.emit("Char.Affects",{})
  T.check(ArjUI.state.target==nil and ArjUI.damage.fight==0,"JSON null clears combat target and fight damage resets")
  T.check(T.lines("ArjUI_BuffsBox"):find("(none)",1,true),"expired affects cleared")
 end},
 {name="late-text-after-gmcp-end",run=function()
  feedTriggers("[Damage: 73]\n")
  T.check(ArjUI.damage.fight==0 and ArjUI.damage.session==73,"late text cannot double count the closed GMCP fight")
  ArjUI:reportDamage(true)
  feedTriggers("[Damage: 73]\n")
  T.check(ArjUI.damage.session==0,"manual counter reset preserves GMCP stream detection")
 end},
 {name="text-damage-without-stream",run=function()
  feedTriggers("GMCP data streaming disabled.\n")
  feedTriggers("[Damage: 21]\n")
  T.check(ArjUI.damage.fight==21,"disabled GMCP stream uses text damage fallback")
  T.emit("Combat.Update",{round={attacker="VisualTester",damage=21}})
  T.check(ArjUI.damage.fight==21,"text-first damage not duplicated by later GMCP")
 end}
})

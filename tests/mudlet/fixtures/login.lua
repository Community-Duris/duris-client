local T=DurisTest
if BaseUI then
  T.check(BaseUI.settings.hidden or BaseUI.settings.standingAside == "Arjinius Client",
    "installed Mudlet starter UI stays out of CHAT")
else
  -- Simulate a starter package installed after ArjUI in the isolated profile.
  local calls = 0
  BaseUI = {settings = {}, serverGuiRemoved = function() end, standAside = function(_, owner)
    calls = calls + 1
    BaseUI.settings.standingAside = owner
  end}
  raiseEvent("sysInstallPackage", "unrelated")
  T.check(calls == 0, "unrelated installs leave the starter UI alone")
  BaseUI.settings.hidden = true
  raiseEvent("sysInstallPackage", "mudlet-base-ui")
  T.check(calls == 0, "preserve a manually hidden starter UI")
  BaseUI.settings = {standingAside = "another GUI"}
  raiseEvent("sysInstallPackage", "mudlet-base-ui")
  T.check(calls == 0, "preserve another GUI's claim")
  BaseUI.settings = {}
  raiseEvent("sysInstallPackage", "mudlet-base-ui")
  raiseEvent("sysInstallPackage", "mudlet-base-ui")
  T.check(calls == 1 and BaseUI.settings.standingAside == "Arjinius Client",
    "late starter UI yields once under the uninstall package name")
  BaseUI = nil
end
T.async=true
T.emit("Char.Status",{name="VisualTester"})
T.emit("Char.Status",{name="VisualTester",level=26})
tempTimer(1.3,function()
 local ok,err=xpcall(function()
  T.check(#T.commands==1 and T.commands[1].command=="time","one time query per login")
  raiseEvent("sysConnectionEvent")
  T.emit("Char.Status",{name="VisualTester"})
 end,debug.traceback)
 if not ok then T.finish(false,err);return end
 tempTimer(1.3,function()
  local ok,err=xpcall(function() T.check(#T.commands==2 and T.commands[2].command=="time","new connection requests time again") end,debug.traceback)
  T.finish(ok,err)
 end)
end)

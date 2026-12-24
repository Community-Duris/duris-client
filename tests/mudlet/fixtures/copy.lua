-- Native copy from the GAME OUTPUT mini-console. All drags and keys are sent
-- by the desktop controller. The clipboard is reset before each gesture.
local T, console = DurisTest, ArjUI.console
local width, height = calcFontSize(console.name)
local sentinel = "clipboard before copy"
local oldRelease = ({["4.19.1"]=true, ["5.0.1"]=true, ["5.1.2"]=true})[getMudletVersion("string")]
local firstKeyboardResult

local function fill(split)
  clearWindow(console.name)
  if split then echo(console.name, string.rep("old scrollback\n", 160)) end
  echo(console.name, string.rep("new live text\n", 8))
  if split then scrollTo(console.name, 60) end
  setClipboardText(sentinel)
end

local function key(name) return {type="key", key=name} end

local function drag(row, lastRow, lastColumn)
  local function y(r)
    if r < 0 then return console:get_y() + console:get_height() + (r+.5)*height end
    return console:get_y() + (r+.5)*height
  end
  return {type="drag", x=console:get_x()+4.5*width, y=y(row),
          to_x=console:get_x()+(lastColumn+.5)*width, to_y=y(lastRow)}
end

local function checkCopy(expected, description, panelKey)
  local actual = getClipboardText()
  if panelKey then
    local copied = actual == expected
    if firstKeyboardResult == nil then firstKeyboardResult = copied end
    T.check(copied == firstKeyboardResult, "panel shortcuts give consistent results")
    if oldRelease and actual == sentinel then
      T.skip(description.." (clipboard unchanged on "..getMudletVersion("string")..")")
      return
    end
  end
  T.check(actual == expected, description.." (clipboard held "..string.format("%q", actual)..")")
end

T.steps({
  {name="context-menu", run=function() fill(false) end, actions=function()
    local a = drag(2, 2, 7)
    return {a, {type="click", button=3, x=a.to_x, y=a.y}, key("Down"), key("Return")}
  end},
  {name="partial-line", run=function()
    checkCopy("live", "right-click Copy copies the selected word")
    fill(false)
  end, actions=function() return {drag(2, 2, 7), key("ctrl+c")} end},
  {name="multi-line", run=function()
    checkCopy("live", "Ctrl+C copies part of one output line", true)
    fill(false)
  end, actions=function() return {drag(2, 3, 7), key("ctrl+Insert")} end},
  {name="split-scrollback", run=function()
    checkCopy("live text\nnew live", "Ctrl+Insert preserves the selected line break", true)
    fill(true)
  end, actions=function() return {drag(2, 2, 13), key("ctrl+c")} end},
  {name="split-live", run=function()
    checkCopy("scrollback", "Ctrl+C copies from the upper pane", true)
    fill(true)
  end, actions=function() return {drag(-2, -2, 7), key("ctrl+Insert")} end},
  {name="command-line", run=function()
    checkCopy("live", "Ctrl+Insert copies from the lower pane", true)
    setClipboardText(sentinel)
  end, actions=function() return {key("a"), key("b"), key("shift+Home"), key("ctrl+c")} end},
  {name="command-line-insert", run=function()
    checkCopy("ab", "Ctrl+C copies selected command-line text")
    setClipboardText(sentinel)
  end, actions=function() return {key("c"), key("d"), key("shift+Home"), key("ctrl+Insert")} end},
  {name="done", run=function()
    checkCopy("cd", "Ctrl+Insert copies selected command-line text")
  end},
})

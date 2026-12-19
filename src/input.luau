-- Own only inputs sent by this script. Releasing twice is harmless.

-- Do not inject a new virtual key or mouse event into an unfocused window.
-- A held input must still be released if focus changes mid-press.
control.windowActive=true
function control.background()
  return UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or not control.focused()
end
function control.focused()
  local check=isrbxactive or isgameactive
  if type(check)=="function" then
    local ok,active=pcall(check)
    if ok and type(active)=="boolean" then return active end
  end
  return control.windowActive
end
do
  local raw=VIM
  local keys,buttons={},{}
  VIM={
    SendKeyEvent=function(_,down,key,...)
      if down and not control.focused() and not tostring(key.Name):match('^DPad') then
        if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return end
        local name=key.Name
        if not ({W=true,A=true,S=true,D=true,E=true,B=true,F=true,X=true})[name] then return end
      end
      if not down and not keys[key] then return end
      keys[key]=down or nil
      raw:SendKeyEvent(down,key,...)
    end,
    SendMouseButtonEvent=function(_,x,y,button,down,...)
      if down and not control.focused() or not down and not buttons[button] then return end
      buttons[button]=down or nil
      raw:SendMouseButtonEvent(x,y,button,down,...)
    end,
    SendMouseMoveEvent=function(_,...)
      if control.focused() then raw:SendMouseMoveEvent(...) end
    end
  }
end
-- Dispatch only a verified game button. Never replay a click on another signal.
function control.buttonAction(b)
  if type(getconnections)~="function" or not b or not b:IsA("GuiButton") or not b.Active
    or not b:IsDescendantOf(PlayerGui) or b:IsDescendantOf(frame) then return false end
  local obj=b
  while obj and obj~=PlayerGui do
    if obj:IsA("GuiObject") and not obj.Visible or obj:IsA("ScreenGui") and not obj.Enabled then return false end
    obj=obj.Parent
  end
  if obj~=PlayerGui then return false end
  for _,signal in ipairs({b.Activated,b.MouseButton1Click}) do
    local ok,handlers=pcall(getconnections,signal)
    if ok and type(handlers)=="table" and #handlers>0 then
      local fired=false
      for _,conn in ipairs(handlers) do
        if conn.Enabled~=false and type(conn.Fire)=="function" then
          if pcall(function() conn:Fire(nil,1) end) then fired=true end
        end
      end
      if fired then return true end
    end
  end
  return false
end

-- One shared pointer. A panel press owns it until release, even outside the frame.
function control.pointerBusy()
  return control.panelPress~=nil or os.clock()<(control.pointerUntil or 0)
end
function control.movePointer(x,y,target)
  if target then return true end
  if not control.focused() or control.pointerBusy() then return false end
  VIM:SendMouseMoveEvent(x,y,game)
  return true
end
function control.dropPanel()
  if not control.panelPress then return end
  control.panelPress=nil
  control.pointerUntil=os.clock()+.12
end
do
  local function begin(input)
    local kind=input.UserInputType
    if kind~=Enum.UserInputType.MouseButton1 and kind~=Enum.UserInputType.Touch then return end
    if not gui.Enabled or not frame.Visible or control.panelPress then return end
    local pos=input.Position
    local top=frame.AbsolutePosition
    local w=frame.AbsoluteSize
    if pos.X<top.X or pos.Y<top.Y or pos.X>=top.X+w.X or pos.Y>=top.Y+w.Y then return end
    local drag=true
    for _,v in ipairs(PlayerGui:GetGuiObjectsAtPosition(pos.X,pos.Y)) do
      if v==frame then break end
      if v:IsDescendantOf(frame) then
        if v:IsA("GuiButton") or v:IsA("TextBox") or v:IsA("ScrollingFrame") then drag=false break end
      elseif v.Active then return end
    end
    control.panelPress={input=input,touch=kind==Enum.UserInputType.Touch,drag=drag,
      x=pos.X,y=pos.Y,left=frame.Position.X.Offset,top=frame.Position.Y.Offset}
  end
  local function move(input)
    local hold=control.panelPress
    if not hold or not hold.drag then return end
    if hold.touch then
      if input~=hold.input then return end
    elseif input.UserInputType~=Enum.UserInputType.MouseMovement then return end
    local size,extent=gui.AbsoluteSize,frame.AbsoluteSize
    local x=math.clamp(hold.left+input.Position.X-hold.x,8,math.max(8,size.X-extent.X-8))
    local y=math.clamp(hold.top+input.Position.Y-hold.y,8,math.max(8,size.Y-extent.Y-8))
    frame.Position=UDim2.fromOffset(x,y)
  end
  local function finish(input)
    local hold=control.panelPress
    if hold and (hold.input==input or (not hold.touch and input.UserInputType==Enum.UserInputType.MouseButton1)) then
      control.dropPanel()
    end
  end
  if UIS.InputChanged and UIS.InputEnded then
    control.pointerConnections={
      UIS.InputBegan:Connect(begin),UIS.InputChanged:Connect(move),UIS.InputEnded:Connect(finish),
      UIS.WindowFocusReleased:Connect(function()
        control.windowActive=false control.dropPanel()
        for _,release in pairs(control.held) do pcall(release) end
      end),
      gui:GetPropertyChangedSignal("Enabled"):Connect(control.dropPanel)
    }
    if UIS.WindowFocused then table.insert(control.pointerConnections,UIS.WindowFocused:Connect(function() control.windowActive=true end)) end
  end
end
function control.press(id,send)
  if (id=="mouse" or id=="purchaseClose") and control.pointerBusy() then return function() end end
  if control.purchaseHold and id~="purchaseClose" then return function() end end
  if not alive or (not enabled and id~="purchaseClose") then return function() end end
  local function release()
    if control.held[id]~=release then return end
    control.held[id]=nil
    send(false)
  end
  control.held[id]=release
  send(true)
  return release
end
function control.key(code)
  local dir=({W="DPadUp",A="DPadLeft",S="DPadDown",D="DPadRight"})[code.Name]
  local trial=dir and control.trials
  local padMode=dir and control.background()
  if trial and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen then
    if trial.flipInput then padMode=not padMode end
    trial.input=padMode and "DPad" or "WASD"
  end
  if dir and padMode and Enum.KeyCode[dir] then
    local pad=Enum.KeyCode[dir]
    return control.press(code,function(down) VIM:SendKeyEvent(down,pad,false,game) end)
  end
  if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return function() end end
  return control.press(code,function(down) VIM:SendKeyEvent(down,code,false,game) end)
end
-- While the panel owns the pointer, use the game's keyboard activation path.
-- Keep the selection until the input has been delivered, and never replay a stale tap.
function control.keyboardTap(b)
  local idle=function() end
  if not alive or not enabled or control.purchaseHold or control.held.panelKey or not b or
    UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or not b:IsA("GuiButton") or not b.Active or
    not b.Selectable or not b:IsDescendantOf(PlayerGui) or b:IsDescendantOf(frame) then return idle end
  local old=GuiService.SelectedObject
  local function restore()
    if GuiService.SelectedObject==b then GuiService.SelectedObject=old and old.Parent and old or nil end
  end
  local ok=pcall(function()
    GuiService.SelectedObject=b
    if GuiService.SelectedObject~=b then return end
    VIM:SendKeyEvent(true,Enum.KeyCode.Return,false,game)
    VIM:SendKeyEvent(false,Enum.KeyCode.Return,false,game)
  end)
  if not ok then pcall(restore) return idle end
  local function release()
    if control.held.panelKey~=release then return end
    control.held.panelKey=nil
    pcall(restore)
  end
  control.held.panelKey=release
  return release
end
function control.mouse(x,y,checkedText,kind,b,covered)
  if control.pointerBusy() and not b then return function() end end
  if not checkedText and control.guard and not control.guard() then return function() end end
  if control.capture and (kind=="attack" or kind=="move" or kind=="foe" or kind=="rescue") then
    pending=nil
    return function() end
  end
  if b and control.buttonAction(b) then return function() end end
  if control.background() then return function() end end
  if control.pointerBusy() or covered then return control.keyboardTap(b) end
  return control.press("mouse",function(down) VIM:SendMouseButtonEvent(x,y,0,down,game,0) end)
end
local function enable(v)
  if control.sorting and v then epoch=epoch+1 return end
  epoch=epoch+1
  control.stall=nil control.raidClock(os.clock(),v and control.rift~=nil)
  enabled=v
  if not v then
    for _,release in pairs(control.held) do pcall(release) end
    if control.cancel then control.cancel() end
  end
  pending=nil
  nextTick=0
  state.Text=v and "Running" or "Paused"
  toggle.Text=v and "Pause" or "Start"
  toggle.TextColor3=v and ink or dark
  toggle.BackgroundColor3=v and rgb(75,63,112) or mint
  dot.BackgroundColor3=v and mint or muted
  if control.rift then control.paintRaidPage() control.raidPaint() end
  show(v and "Watching battle" or "Stopped")
end
toggle.MouseButton1Click:Connect(function() enable(not enabled) end)
mode.MouseButton1Click:Connect(function()
  prefs.assist=not prefs.assist
  offerKey=nil
  showMode()
  log(prefs.assist and "Automatic move learning on" or "Manual move selection")
end)

local function visible(x)
  if not x then return false end
  while x and x~=PlayerGui do
    if x:IsA("ScreenGui") and not x.Enabled then return false end
    if x:IsA("GuiObject") and not x.Visible then return false end
    x=x.Parent
  end
  return x==PlayerGui
end
local function ready(b)
  return visible(b) and b.Active and b.Interactable and b.AbsoluteSize.X>0 and b.AbsoluteSize.Y>0
end
local function buttons(parent)
  local t={}
  if parent then
    for _,b in ipairs(parent:GetChildren()) do
      if b:IsA("TextButton") and visible(b) then table.insert(t,b) end
    end
  end
  table.sort(t,function(a,b)
    local p,q=a.AbsolutePosition,b.AbsolutePosition
    if p.Y==q.Y then return p.X<q.X end
    return p.Y<q.Y
  end)
  return t
end
local function moveId(b)
  local id
  for _,x in ipairs(b:GetDescendants()) do
    if x:IsA("ImageLabel") and x.Name:sub(1,3)=="mv_" and visible(x) then
      local key=x.Name:sub(4)
      if id and id~=key then return nil end
      id=key
    end
  end
  return id
end

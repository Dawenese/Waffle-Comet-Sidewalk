-- Observe actual progress rather than retries or attempted clicks.
function control.checkStall(w,key,now)
  if w.key~=key then w.key=key w.at=now w.tries=0 return end
  if now-w.at<60 then return end
  w.at=now w.tries=w.tries+1
  return w.tries
end
function control.watchdog(c,now)
  if not enabled or prefs.watchdog==false or not c or control.purchaseHold or control.pointerBusy()
    or UIS:GetFocusedTextBox() or control.pillar or control.capture or control.ev or advice.Visible then
    control.stall=nil return
  end
  local h=matchup.history
  local mode=control.rift and "raid" or control.travel and "travel" or control.farm and "grass" or questOn and "quest" or h.active and "battle"
  if not mode then control.stall=nil return end
  local root=LP.Character and LP.Character.FindFirstChild and LP.Character:FindFirstChild("HumanoidRootPart")
  local d=c:FindFirstChild("Dialog")
  local menu=c:FindFirstChild("Menu")
  local pos=root and root.Position
  local key=mode.."/"..tostring(h.active).."/"..tostring(h.lastText).."/"..tostring(control.raidTotals.hp)
  if not h.active and pos then key=key.."/"..math.floor(pos.X/2).."/"..math.floor(pos.Z/2) end
  for _,v in ipairs({"Acoes","Golpes","Dialogo","RaidBau","Confirmar","Escolha","AprenderGolpe"}) do
    if visible(d and d:FindFirstChild(v)) then key=key.."/"..v end
  end
  for _,v in ipairs({"RaidScreen","Equipe","Mochila"}) do
    if visible(menu and menu:FindFirstChild(v)) then key=key.."/"..v end
  end
  local w=control.stall or {}
  control.stall=w
  local n=control.checkStall(w,key,now)
  if not n then return end
  local reason=mode.." / "..tostring(status.Text)
  if n>=3 then
    enable(false) gui.Enabled=true
    show("Stalled: "..reason) log("Watchdog paused / "..reason)
    return
  end
  if not busy and not questBusy and not control.moving and not chestBusy then
    for _,release in pairs(control.held) do pcall(release) end
    nextTick=0
    if control.rift and not h.active then
      local r=control.rift
      r.retry=0 r.at=0 r.tries=0
      if visible(menu and menu:FindFirstChild("RaidScreen")) then r.confirmed=nil end
    elseif control.travel then control.travel.at=0
    elseif control.farm and control.lane then
      local l=control.lane
      l.goal=l.goal==l.left and l.right or l.left
      control.retryAt=0
    elseif questOn then questAt=0 end
    if not h.active then pending=nil end
  end
  log("Watchdog recheck "..n.." / "..reason)
end

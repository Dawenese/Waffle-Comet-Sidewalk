-- Never interact with purchase choices. Only the observed platform sheet's header X is eligible.
function control.purchaseX(header)
  local amount=header:FindFirstChild("RobuxAmount",true)
  if not amount or not amount:IsA("TextLabel") or not amount.Visible then return end
  local title=amount.Text:lower()
  if title~="buy robux and item" and title~="buy robux" and title~="buy item" then return end
  local c=header:FindFirstChild("Content")
  local x=c and c:FindFirstChild("CloseAffordance")
  local icon=x and x:FindFirstChild("Icon")
  if not (x and x:IsA("ImageButton") and x.Visible and x.Active and x.Interactable and icon
    and icon:IsA("TextLabel") and icon.Visible and icon.Text=="x") then return false end
  return x
end
function control.checkPurchase()
  local core=game:GetService("CoreGui")
  for _,gui in ipairs(core:GetChildren()) do
    if gui.Name=="FoundationOverlay" and gui:IsA("ScreenGui") and gui.Enabled then
      for _,safe in ipairs(gui:GetChildren()) do
        local content=safe.Name=='SafeAreaFrame' and safe
        for _,name in ipairs({"OverlayPortal","SheetContainer","Frame","Sheet","Content","Header"}) do
          if not content or (content:IsA("GuiObject") and not content.Visible) then content=nil break end
          if name=="SheetContainer" then content=content:FindFirstChild("ShadowHost") or content end
          content=content:FindFirstChild(name)
        end
        if content and content.Visible then
          local x=control.purchaseX(content)
          if x~=nil then
            if not x or x.AbsoluteSize.X<8 or x.AbsoluteSize.Y<8 then return false end
            local point=x.AbsolutePosition+x.AbsoluteSize*.5
            for _,obj in ipairs(core:GetGuiObjectsAtPosition(point.X,point.Y)) do
              if obj==x or obj:IsDescendantOf(x) then return x end
              if obj:IsA("GuiButton") and obj.Active then return false end
            end
            return false
          end
        end
      end
    end
  end
end
function control.purchaseStep()
  local now=os.clock()
  if now<(control.purchaseAt or 0) then return control.purchaseHold end
  control.purchaseAt=now+.2
  local ok,x=pcall(control.checkPurchase)
  if not ok and control.purchaseHold then ok=true x=false end
  if not ok or x==nil then
    if control.purchaseHold and ok then log("Robux offer dismissed") end
    control.purchaseHold=nil control.purchaseSince=nil
    return false
  end
  if not control.purchaseHold then
    control.purchaseHold=true control.purchaseSince=now
    for _,release in pairs(control.held) do pcall(release) end
  end
  if now-control.purchaseSince>4 then
    enable(false) control.purchaseHold=nil control.purchaseSince=nil
    show("Check purchase window") log("Paused / unable to close Robux offer")
  elseif x and now-control.purchaseSince>.25 and now>=(control.nextClose or 0) then
    control.nextClose=now+1
    local point=x.AbsolutePosition+x.AbsoluteSize*.5+GuiService:GetGuiInset()
    if control.pointerBusy() then return end
    local valid,current=pcall(control.checkPurchase)
    if not valid or current~=x then return true end
    local release=control.press("purchaseClose",function(down)
      game:GetService("VirtualInputManager"):SendMouseButtonEvent(point.X,point.Y,0,down,game,0)
    end)
    task.delay(.06,release)
  end
  return true
end
function control.pillarStep(menu)
  local window
  if menu then
    for _,v in ipairs(menu:GetChildren()) do
      if v.Name:match("^PillarGuard%d*$") and visible(v) then window=v break end
    end
  end
  local s=control.pillar
  if s and (s.window~=window or s.epoch~=epoch or not visible(window) or UIS:GetFocusedTextBox()) then
    if s.up then s.up() end
    control.pillar=nil s=nil
  end
  if not visible(window) then return false end
  if UIS:GetFocusedTextBox() then return true end
  if not s then
    local board=window:FindFirstChild("Prancha")
    local panel=board and board:FindFirstChild("Painel")
    local field=panel and panel:FindFirstChild("Campo")
    if not visible(field) then return true end
    local keys={}
    for _,b in ipairs(panel:GetChildren()) do
      if b:IsA("ImageButton") and b.Visible then keys[#keys+1]=b end
    end
    if #keys~=3 then return true end
    table.sort(keys,function(a,b) return a.AbsolutePosition.X<b.AbsolutePosition.X end)
    s={window=window,field=field,keys=keys,seen={},epoch=epoch}
    control.pillar=s
    show("Pillar Guard")
  end
  local now=os.clock()
  local beam,orb,dist
  for _,v in ipairs(s.field:GetChildren()) do
    if v:IsA("ImageLabel") and v.Visible then
      local w,h=v.Size.X.Offset,v.Size.Y.Offset
      if w>=31 and v.ImageRectOffset.X==78 then beam=v
      elseif ((w==30 and v.ImageRectOffset.X==34) or (w==22 and v.ImageRectOffset.X==0)) and not s.seen[v] then
        local x,y=v.Position.X.Offset,v.Position.Y.Offset
        local gap=math.abs(x-198)<3 and 86-y or math.abs(x-198)-34
        if gap>=-2 and gap<=(w==30 and 9 or 5) and (not dist or gap<dist) then orb=v dist=gap end
      end
    end
  end
  if s.up then
    if s.beam and beam==s.beam then return true end
    if not beam and not s.beam and now<s.untilAt and not orb then return true end
    s.up() s.up=nil s.beam=nil
  end
  local v=beam or orb
  if not v or control.held.mouse then return true end
  local x=v.Position.X.Offset
  local i=x<180 and 1 or x>216 and 3 or 2
  local b=s.keys[i]
  if not ready(b) then return true end
  local q=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
  if not control.movePointer(q.X,q.Y) then return true end
  s.up=control.mouse(q.X,q.Y,true)
  s.beam=beam s.untilAt=now+.075
  if orb and not beam then s.seen[orb]=true end
  show("Pillar Guard | "..(beam and "Hold " or "Block ")..({"left","up","right"})[i])
  return true
end

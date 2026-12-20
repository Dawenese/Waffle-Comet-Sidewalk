-- Bind each loop to the current rift and verify its title before every launch.
do
  local title="218:67,1:67,105:67,40:67,322:94,257:67,140:67,205:67,257:67,105:67,179:67,218:67,218:67,1:67"
  local rim="218:67,164:94,498:67,49:94,27:94,49:94"
  local itTitle="218:67,1:67,105:67,40:67,322:94,105:67,244:67,1:67,27:67,92:67,105:67"
  local luffy="140:67,49:94,140:94,140:94,237:94"
  local function zoneBoss()
    local r=control.localRaid()
    if r and r.zone==control.raidTarget.zone then return control.raidTarget.name end
  end
  local function atRift(boss)
    if not boss or zoneBoss()~=boss then return false end
    local id=control.raidTarget.zone
    local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    local origin=require(game.ReplicatedStorage.AventuraAnime.Client.Overworld3D).ORIGIN[id]
    if not root or not origin then return false end
    local p=root.Position-origin
    local x,y=math.floor(p.X/4),math.floor(p.Z/4)
    return (x==control.raidTarget.x or x==control.raidTarget.x+1) and y==2
  end
  -- Compare walking distance with the nearest Center plus the three Wisteria crossings.
  function control.itachiCenter(rows,direct)
    for _,row in ipairs(rows) do if row.id=="center_glicinias" and row.n==0 then return end end
    local center=control.nearestCenter(rows,{center_glicinias=true})
    if center and (not direct or center.n+3<direct) then return center end
  end
  function control.startRaidTrip()
    local r=control.raidTarget
    if not r[control.riftMode] then return end
    local ok,rows=pcall(control.zoneList)
    if ok then
      if r.name=="Itachi" then
        local direct
        for _,row in ipairs(rows) do if row.id==r.zone then direct=row.n break end end
        local center=control.itachiCenter(rows,direct)
        if center then
          control.startTravel({id=center.id,n=center.n,title="Wisteria via "..center.title,transfer=true})
          control.travel.raid=r.name control.travel.transfer=r.zone
          control.paintRaidPage()
          return
        end
      end
      for _,row in ipairs(rows) do
        if row.id==r.zone and row.n then
          local c=getCanvas()
          local m=c and c:FindFirstChild("Menu")
          if row.n==0 and atRift(r.name) and (visible(m and m:FindFirstChild("RaidScreen")) or control.raid(c and c:FindFirstChild("Battle"))) then
            if not enabled then enable(true) end
            control.setRift(true)
          else
            control.startTravel(row)
            control.travel.raid=r.name
            control.paintRaidPage()
          end
          return
        end
      end
    end
    show("No mapped route to "..r.area)
    log("Raid route unavailable / "..r.area)
  end
  local function readPanel(panel,boss)
    local t={expected=boss}
    local pick=control.raidPick
    local wanted=pick and pick.name or (boss=="Itachi" and "luffy" or "rimuru")
    for _,v in ipairs(panel:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) then
        local b=v:FindFirstAncestorWhichIsA("GuiButton")
        if v.Parent.Name=="Texto" then
          local sig=letters(v.Parent)
          local action=b and battleName(sig)
          if action=="chooseanimon" or action=="solo" or action=="begin" then t[action]=b end
          if action=="solo" then t.leader=true end
          if sig==title then t.boss="Ulquiorra"
          elseif sig==itTitle then t.boss="Itachi"
          elseif sig:match("^218:67,1:67,105:67,40:67,322:94,") then
            local name=battleName(sig:match("^218:67,1:67,105:67,40:67,322:94,(.*)$"))
            for _,r in ipairs(control.raids) do if name==r.name:lower() then t.boss=r.name end end
          elseif sig=="53:67,1:67,231:67,309:67" then t.easy=b
          elseif sig=="92:67,1:67,218:67,40:67" then t.hard=b
          elseif battleName(sig)==wanted then
            if b and b.Name:match("^Card_") then t.card=b
            elseif v.Parent.Parent.Name=="Escolhido" then t.selected=true end
          elseif sig=="27:67,92:67,179:67,179:67,231:67,53:67" then t.choose=b
          elseif sig=="218:67,461:67,164:94,127:94,1:67,1:94,164:94,498:67,14:94,1:94" then t.picker=true end
        elseif v.Parent.Name=="TextoPixel" then
          local s=word(v,setmetatable({},{__index=function() return "?" end})) or ""
          if s:match("^yours") then t.hero=s:match("^yours[^%a]*(%a+)lv") or (s:find(wanted.."lv",1,true) and wanted) or "other"
          elseif s=="notready" then t.waiting=true
          elseif s=="leader" then t.leader=true
          elseif s=="solo" or s=="begin" or s=="chooseanimon" then t[s]=b end
        end
      end
    end
    if pick and t.picker then
      local detail=panel:FindFirstChild("Escolhido",true)
      if detail and t.selected then
        local lv,_,cap=matchup.stats(detail)
        if (lv and lv~=pick.level) or (cap and cap~=pick.cap) then t.selected=false end
      end
      t.card=nil
      for _,card in ipairs(panel:GetDescendants()) do
        if card.Name:match("^Card_%d+$") and visible(card) then
          local lv,hp,cap=matchup.stats(card)
          if lv==pick.level and cap==pick.cap then
            for _,v in ipairs(card:GetDescendants()) do
              if v.Name=="Miolo" and battleName(letters(v))==wanted then t.card=card end
            end
          end
        end
      end
      if not t.card then t.selected=false end
    end
    local function blue(b)
      local face=b and b:FindFirstChild("Corpo")
      local img=face and face:FindFirstChild("button")
      return img and img.ImageColor3.G
    end
    local a,h=blue(t.easy),blue(t.hard)
    if t.boss=="Itachi" and t.easy and not t.hard then t.mode="Easy"
    elseif (t.boss=="Yoriichi" or t.boss=="Kokushibo") and t.hard and not t.easy then t.mode="Hard"
    elseif a and h and math.abs(a-h)>.18 then t.mode=a>h and "Easy" or "Hard" end
    return t
  end
  function control.riftChoice(t)
    local boss=t.expected or t.boss
    local hero=control.raidPick and control.raidPick.name or (boss=="Itachi" and "Luffy" or "Rimuru")
    if (boss=="Yoriichi" or boss=="Kokushibo") and control.riftMode~="Hard" then return nil,"Hard only" end
    if boss=="Itachi" and control.riftMode~="Easy" then return nil,"Itachi requires Easy" end
    if t.picker then
      if t.selected then return t.choose,"Confirm "..hero end
      return t.card,t.card and ("Select "..hero) or (hero.." missing from team")

    end
    if not t.boss or t.boss~=boss or not t.mode then return nil,"Waiting for matching raid lobby" end
    local level=control.riftMode
    if t.mode~=level then
      if not t.leader then return nil,"Waiting for raid leader" end
      if level=="Hard" then return t.hard,"Set difficulty to Hard" end
      return t.easy,"Set difficulty to Easy"
    end
    if not t.hero then return nil,"Reading raid hero" end
    if not t.confirmed or t.hero~=hero:lower() then return t.chooseanimon,"Choose raid hero" end
    if t.waiting then return nil,"Waiting for players to ready up" end
    if not t.leader then return nil,"Waiting for raid leader" end
    return t.solo or t.begin,level..(t.solo and (" solo with "..hero) or " with ready party"),true
  end
  function control.setRift(on)
  if on and control.travel then control.stopTravel() end
    if on then
      if questOn then setQuest(false) end
      if control.farm then control.setFarm(false) end
    end
    local boss=on and control.raidTarget.name
    control.raidClock(os.clock(),enabled and on)
    control.rift=on and {count=0,at=0,boss=boss} or nil
    control.raidPaint()
    control.paintRaidPage()
    log(on and control.riftMode.." raid / "..(boss or "Waiting for rift") or "Auto Raid off")
  end
  -- Debounce the same action, but allow a new, verified panel to proceed promptly.
  function control.riftDelay(starting,note)
    if starting then return 4 end
    if note=="Raid reward: Continue" then return .8 end
    if note=="Open Garganta rift" then return 1 end
    return .75
  end
  -- Retry covered buttons without moving the panel or stealing a drag.
  function control.raidHit(b,hits)
    local covered=false
    for _,hit in ipairs(hits) do
      if hit==b or hit:IsDescendantOf(b) then return covered and "panel" or "clear" end
      if hit.Active then
        if hit==frame or hit:IsDescendantOf(frame) then covered=true else return "blocked" end
      end
    end
    return "blocked"
  end
  function control.riftStep(c)
    local r=control.rift
    if not r or not c then return false end
    local battle=c:FindFirstChild("Battle")
    if control.raid(battle) then
      if not r.fighting then
        r.confirmed=nil r.selecting=nil r.fighting=true r.count=r.count+1 r.last=nil r.tries=0
        control.paintRaidPage()
        control.raidPaint()
        log("Raid started #"..r.count)
      end
      return false
    end
    if visible(battle and battle:FindFirstChild("Batalha")) then return false end
    if r.fighting then r.fighting=false r.lastClosed=os.clock() r.at=r.lastClosed+.12 end
    if os.clock()<r.at or chestBusy or control.moving then return true end
    r.at=os.clock()+.12
    local m=c:FindFirstChild("Menu")
    r.boss=r.boss or zoneBoss()
    local party=m and m:FindFirstChild("Equipe")
    local lobby=m and m:FindFirstChild("RaidScreen")
    local b,note,starting,solo
    local dialog=c:FindFirstChild("Dialog")
    local reward=dialog and dialog:FindFirstChild("RaidBau")
    if visible(reward) then
      local run=matchup.history.raidRun
      if run and run.prizeAt and os.clock()-run.prizeAt<2 then
        show("Reading raid reward")
        return true
      end
      note="Waiting for free Continue"
      for _,v in ipairs(reward:GetDescendants()) do
        if v:IsA("GuiButton") and visible(v) and letters(v)=="27:67,179:67,166:67,244:67,105:67,166:67,257:67,53:67" then
          b=v note="Raid reward: Continue"
          break
        end
      end
    elseif not r.boss or zoneBoss()~=r.boss then
      show("Stand at the selected raid rift") return true
    elseif visible(party) then
      if r.selecting or party:FindFirstChild('Escolhido',true) then
        local t=readPanel(party,r.boss)
        b,note=control.riftChoice(t)
        if not t.picker then b=nil note="Waiting for raid picker" end
      end
    elseif visible(lobby) then
      local t=readPanel(lobby,r.boss)
      solo=t.solo~=nil
      t.confirmed=t.hero==(control.raidPick and control.raidPick.name or (r.boss=="Itachi" and "luffy" or "rimuru"))
      b,note,starting=control.riftChoice(t)
      r.selecting=b~=nil and b==t.chooseanimon
    else
      local d=c:FindFirstChild("Dialog")
      local dia=d and d:FindFirstChild("Dialogo")
      if d and (visible(dia and dia:FindFirstChild("Caixa")) or visible(d:FindFirstChild("Confirmar")) or visible(d:FindFirstChild("Escolha"))) then return false end
      local prompt=c:FindFirstChild("AvisoInteracao")
      if atRift(r.boss) and visible(prompt) then r.confirmed=nil r.selecting=nil b=prompt:FindFirstChild("Toque") note="Open Garganta rift" end
    end
    if not note and r.launch and os.clock()-r.launch.at<25 then note="Entering the raid" end
    show(note or "Stand at the Garganta rift")
    if not b or not ready(b) then return true end
    if r.last==note and os.clock()<(r.retry or 0) then return true end
    if r.last~=note then r.last=note r.tries=0 end
    if r.tries>=4 then show("Raid stalled: "..note) r.at=os.clock()+12 r.tries=0 return true end
    local p=b.AbsolutePosition+b.AbsoluteSize*.5
    local function check()
      return control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(p.X,p.Y))
    end
    local hit=check()
    if hit=="panel" and r.tries>=1 and not control.pointerBusy() and frame.Visible then
      frame.Visible=false
      task.delay(.18,function() if alive and frame.Parent then frame.Visible=true end end)
      hit=check()
    end
    if hit=="blocked" then show("Uncover the raid button") return true end
    local covered=hit=="panel"
    p=p+GuiService:GetGuiInset()
    r.tries=r.tries+1
    local now=os.clock()
    r.retry=now+control.riftDelay(starting,note)
    r.at=now+.24
    if note:match("^Confirm ") then r.confirmed=os.clock() end
    if note=="Choose raid hero" then r.confirmed=nil end
    if starting then
      r.launch={at=now,solo=solo,level=control.riftMode}
      r.at=now+4
    end
    log(note)
    if note=="Choose raid hero" and r.tries%2==0 and not covered and not control.pointerBusy() and control.focused() and not control.background() then
      VIM:SendMouseButtonEvent(p.X,p.Y,0,true,game,0)
      task.delay(.07,function() VIM:SendMouseButtonEvent(p.X,p.Y,0,false,game,0) end)
      return true
    end
    if not covered and not control.movePointer(p.X,p.Y,b) then return false end
    local up=control.mouse(p.X,p.Y,false,nil,b,covered)
    task.delay(.08,up)
    return true
  end
end
function control.dismissInvite()
  if not enabled or not (control.farm or questOn) then return false end
  local c=getCanvas()
  local d=c and c:FindFirstChild("Dialog")
  if not visible(d) or not d:FindFirstChild("Confirmar") then return false end
  for _,w in ipairs(d:GetChildren()) do
    local b=control.inviteNo(w)
    if b then
      local center=b.AbsolutePosition+b.AbsoluteSize*.5
      for _,hit in ipairs(PlayerGui:GetGuiObjectsAtPosition(center.X,center.Y)) do
        if hit==b or hit:IsDescendantOf(b) then
          if control.inviteLast==b and os.clock()<(control.inviteAt or 0) then return true end
          control.inviteLast=b control.inviteAt=os.clock()+1
          pending=nil nextTick=os.clock()+.35
          local pos=center+GuiService:GetGuiInset()
          local release=control.mouse(pos.X,pos.Y,true,"invite",b)
          task.wait(.06) release()
          log("Invite: pressed No")
          return true
        end
        if hit.Active then break end
      end
    end
  end
  return false
end

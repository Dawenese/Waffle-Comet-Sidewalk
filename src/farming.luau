function control.returnCenter()
  local lane=control.lane
  if not control.farm or not lane or not workspace then return end
  if control.returning then
    for _,v in ipairs(workspace:GetChildren()) do if v.Name:match("^Mapa3D_center_") then return true end end
  end
  return workspace:FindFirstChild("Mapa3D_center_"..lane.zone)
end
function control.homeStep(maps,zone,target)
  -- Walk known exits only. A matching landing at the edge can mark a missing reverse exit.
  local dirs={up={0,-1,"W"},down={0,1,"S"},left={-1,0,"A"},right={1,0,"D"}}
  local queue,seen={zone},{[zone]=true}
  if zone:match("^center_") and maps[zone] then
    for _,e in ipairs(maps[zone].exits or {}) do
      if e.dir=="down" and e.to==zone:sub(8) and maps[e.to] then return {x=e.x,y=e.y-1,key="S",to=e.to} end
    end
  end
  local head=1
  while head<=#queue do
    local here=queue[head] head=head+1
    local md=maps[here]
    if md then
      for _,e in ipairs(md.exits or {}) do
        local dir=dirs[e.dir]
        if dir and not e.need and maps[e.to] and not seen[e.to] then
          seen[e.to]=here==zone and {to=e.to,x=e.x-dir[1],y=e.y-dir[2],key=dir[3]} or seen[here]
          if e.to==target then return seen[e.to] end
          queue[#queue+1]=e.to
        end
      end
      if here==zone and maps[target] then
        for _,e in ipairs(maps[target].exits or {}) do
          if e.to==here and e.tx and e.ty and md.solid then
            local d=({down="up",up="down",left="right",right="left"})[e.dir]
            local dir=dirs[d]
            if dir then
              local x,y=e.tx+dir[1],e.ty+dir[2]
              local i=y*md.w+x+1
              if (x==0 or y==0 or x==md.w-1 or y==md.h-1) and md.solid:sub(i,i)=="0" then
                return {to=target,x=e.tx,y=e.ty,key=dir[3]}
              end
            end
          end
        end
      end
    end
  end
end
function control.patrol(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross)
  for _,model in ipairs(workspace:GetChildren()) do
    local zone=model.Name:match("^Mapa3D_(.+)")
    if zone and maps[zone] and origins[zone] and onMap(zone) then
      local p=root.Position-origins[zone]
      local x,z=math.floor(p.X/4),math.floor(p.Z/4)
      local lane=control.lane
      if lane and lane.zone~=zone then return "Farm paused: map changed" end
      control.returning=nil
      local md=maps[zone]
      local spot=control.hunt or control.farmSpot
      if control.farmSpot and control.farmSpot.id~=zone then return "Farm paused: map changed" end
      local fresh=control.findLane(md,x,z,spot and spot.area)
      if not fresh then return "Farm paused: stand on a safe grass strip" end
      local along,across=x,z
      if lane and lane.vertical then along,across=z,x end
      if not lane or across~=lane.row or along<lane.left or along>lane.right
        or fresh.vertical~=lane.vertical or fresh.left>lane.left or fresh.right<lane.right then
        lane=fresh lane.zone=zone control.lane=lane
        log(("Farm lane: %s %d, tiles %d to %d"):format(lane.vertical and "column" or "row",lane.row,lane.left,lane.right))
      end
      -- Leave a braking tile at each end on longer strips. Never pathfind off the strip.
      local pad=lane.right-lane.left>=4 and 1 or 0
      local lo,hi=lane.left+pad,lane.right-pad
      local function position()
        local v=root.Position-origins[zone]
        local a,b=v.X/4,v.Z/4
        if lane.vertical then return b,a end
        return a,b
      end
      local start=position()
      if start<lo+1 then lane.goal=lane.right elseif start>=hi then lane.goal=lane.left end
      local forward=lane.goal==lane.right
      local code=lane.vertical and (forward and Enum.KeyCode.S or Enum.KeyCode.W) or (forward and Enum.KeyCode.D or Enum.KeyCode.A)
      local function moving()
        if control.lane~=lane or not onMap(zone) or chestBlocked() then return false end
        local a,b=position()
        if math.floor(b)~=lane.row or a<lane.left or a>=lane.right+1 then return false end
        if forward then return a<hi+.12 end
        return a>lo+.88
      end
      report((md.cave and not (md.grass or ""):find("1",1,true) and "Farming floor" or "Farming grass")..(forward and "  >" or "  <"))
      if not key(code,1,moving) then return "Interrupted" end
      if not allowed() or not onMap(zone) or chestBlocked() then return "Interrupted" end
      local a,b=position()
      if math.floor(b)~=lane.row or a<lane.left or a>=lane.right+1 then return "Farm paused: left grass strip" end
      if math.abs(a-start)<.08 then return "Path obstructed" end
      if not moving() then lane.goal=forward and lane.left or lane.right end
      return
    end
  end
end
function matchup.farmResult(h)
  local e=control.ev
  if e and h.result=="win" then
    e.wins=e.wins+1
    if e.wins>=(e.batch or 1) then e.check=true end
  elseif e then e.check=true end
  if not control.farm or not control.lane then return end
  if h.wild and h.mode=="wild" then control.emptyWalk=0 end
  if h.result~="loss" and (not h.wild or h.mode~="wild") then return end
  local area=control.lane
  if control.hunt and not control.areaPick and h.wild and h.mode=="wild" then
    if h.result=="caught" then control.dryBattles=0
    elseif h.result=="win" then control.dryBattles=(control.dryBattles or 0)+1 end
  end
  if h.result=="loss" then
    area.dry=nil area.checkPP=nil area.ppFails=nil area.confirmedDry=nil area.resetAt=nil area.resetChar=nil area.healPP=nil
    control.returning=true control.capture=nil control.rescue=nil matchup.party=nil matchup.empty={} matchup.boosts={}
    control.retryAt=os.clock()+2
  end
  if h.rareFarm or not h.farmFoe or (h.result~="win" and h.result~="loss") then return end
  area.history=area.history or {}
  table.insert(area.history,{foe=h.farmFoe,level=h.farmLevel})
  if #area.history>12 then table.remove(area.history,1) end
  if not prefs.autoLead then area.review=false area.since=0 return end
  area.since=(area.since or 0)+1
  if area.since>=4 or h.result=="loss" or h.lostHero then
    area.review=true area.since=0
  end
end
function matchup.lead(history,order)
  if not history or #history<3 or not order then return end
  local current,score,best,high
  for slot,key in ipairs(order) do
    local row=matchup.party[key]
    if row and not row.stale and row.hp and row.hp>0 then
      local sum,n=0,0
      for _,entry in ipairs(history) do
        local value,_,_,dur,known=matchup.reserve(row.who,row.hp,entry.foe,matchup.lookup(row.who,row.level,row.cap),
          row.level,entry.level,1,nil,key,row.cap)
        if dur and known~=0 then sum=sum+math.min(500,value) n=n+1 end
      end
      if n==#history then
        local rank=sum/n*(.65+.35*row.hp/row.cap)
        if not current then current=slot score=rank end
        if not high or rank>high then best=slot high=rank end
      elseif not current then return end
    end
  end
  if best and best~=current and high>score*1.22 then return best,high,score end
end
function control.ppOrder(order,party,dry)
  local first,last,healthy
  for i,k in ipairs(order) do
    local r=party[k]
    if not r or not r.hp then return end
    if r.hp>0 then
      if dry[k] then first=first or i else healthy=true end
    end
    if not dry[k] then last=i end
  end
  if not healthy then return nil,nil,"heal" end
  if first and last and first<last then return last,first,"swap" end
  return nil,nil,"done"
end
function control.reviewLead(token,lane)
  local pp=lane.checkPP and lane.dry
  if not prefs.autoLead and not pp then return end
  local c=getCanvas()
  local menu=c and c:FindFirstChild("Menu")
  local touch=c and c:FindFirstChild("Touch")
  local open=touch and touch:FindFirstChild("Toque")
  open=open and open:FindFirstChild("Menu")
  if not menu or not ready(open) or chestBlocked() then return end
  local function valid()
    local b=c:FindFirstChild("Battle")
    return alive and enabled and epoch==token and control.farm and control.lane==lane and not control.capture
      and not visible(b and b:FindFirstChild("Batalha")) and not control.raid(b)
  end
  local function tap(b)
    if not valid() or not ready(b) then return false end
    local point=b.AbsolutePosition+b.AbsoluteSize*.5
    for _,hit in ipairs(PlayerGui:GetGuiObjectsAtPosition(point.X,point.Y)) do
      if hit==b or hit:IsDescendantOf(b) then break end
      if hit.Active then return false end
    end
    local p=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
    if not control.movePointer(p.X,p.Y,b) then return false end task.wait(.08)
    if not valid() or not ready(b) then return false end
    local up=control.mouse(p.X,p.Y,false,nil,b)
    task.wait(.07) up() task.wait(.35)
    return valid()
  end
  local function startItem(name)
    local start=menu:FindFirstChild("MenuStart")
    return visible(start) and start:FindFirstChild(name,true) or nil
  end
  if not tap(open) then return end
  local party=startItem("Op_party")
  if not party or not party:FindFirstChild("menu_team",true) or not tap(party) then tap(startItem("Op_close")) return end
  local function scan()
    local e=menu:FindFirstChild("Equipe")
    if not visible(e) then return end
    local board=e:FindFirstChild("Prancha")
    local list=board and board:FindFirstChild("Equipe")
    local detail=board and board:FindFirstChild("Detalhe")
    if not list or not detail then return end
    local cards=buttons(list)
    local order=matchup.scanGear(e)
    if not order or #order~=#cards or #order<1 then return end
    for i,b in ipairs(cards) do
      if b.Name~="Card_"..i or not matchup.party[order[i]] then return end
    end
    return order,cards,detail:FindFirstChild("Escolhido")
  end
  local function apply()
    if not prefs.autoLead and not pp then return end
    local order,cards=scan()
    if not order then return end
    local slot,high,score,dest,action
    if pp then
      slot,dest,action=control.ppOrder(order,matchup.party,pp)
      if action=="heal" or action=="done" then
        lane.checkPP=nil lane.ppFails=nil lane.healPP=action=="heal" lane.confirmedDry=lane.healPP
        return
      end
    else
      dest=1
      slot,high,score=matchup.lead(lane.history,order)
      if slot and lane.dry and lane.dry[order[slot]] then return end
    end
    matchup.history:event("farm_review",{zone=lane.zone,encounters=#(lane.history or {}),lead=order[1],
      candidate=slot and order[slot],score=high,previous=score})
    if not slot or slot==1 then return end
    local target=order[slot]
    if not tap(cards[slot]) then return end
    local check,_,chosen=scan()
    if not check or check[slot]~=target or not visible(chosen) then return end
    local row=matchup.party[target]
    local lv,hp,cap=matchup.stats(chosen)
    if (lv and lv~=row.level) or hp~=row.hp or cap~=row.cap then return end
    local swap,matched
    for _,v in ipairs(chosen:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and battleName(letters(v))==row.who then matched=true end
    end
    for _,b in ipairs(buttons(chosen)) do if battleName(letters(b))=="swap" then swap=b end end
    if not lv then for key,r in pairs(matchup.party) do if key~=target and r and r.who==row.who and r.hp==hp and r.cap==cap then return end end end
    if not (pp or prefs.autoLead) or not matched or not tap(swap) then return end
    local now,targets=scan()
    if not now or now[slot]~=target or now[dest]~=order[dest] then return end
    local prompt=false
    for _,v in ipairs(menu.Equipe:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and letters(v):find("^231:67,75:94,461:67,211:94,") then prompt=true end
    end
    if not (pp or prefs.autoLead) or not prompt or not tap(targets[dest]) then return end
    local after=scan()
    local verified=after and after[dest]==target and after[slot]==order[dest]
    if pp then
      matchup.history:event('farm_pp_swap',{hero=order[dest],from=dest,to=slot,verified=verified==true})
      if verified then lane.ppFails=0 return true end
      return
    end
    matchup.history:event("farm_lead",{hero=target,prior=order[1],verified=verified==true,score=high,previous=score,zone=lane.zone})
    log(verified and ("Farm lead: "..row.who.." Lv"..row.level) or "Farm lead change unconfirmed")
  end
  local ok=pcall(function() for i=1,7 do if not apply() then break end end end)
  if not ok then log("Team review unavailable") end
  -- A slow Team transition can swallow the first close click.
  for attempt=1,4 do
    if not valid() then return end
    local e=menu:FindFirstChild("Equipe")
    if visible(e) then
      tap(e:FindFirstChild("Fechar",true))
    elseif startItem("Op_close") then
      tap(startItem("Op_close"))
    else
      return
    end
    task.wait(.15)
  end
  if valid() and visible(menu:FindFirstChild("Equipe")) then log("Farm: Team did not close") end
end
do
  function control.paintEV()
    local e=control.ev
    control.evButton.Text=e and "Broly EV training: On" or "Broly EV training: Off"
    control.evButton.TextColor3=e and mint or ink
    local r=e or control.evLast
    control.evLabel.Text=r and r.atk and ("Attack %d/252   Speed %d/252   Other %d"):format(r.atk,r.spe,r.other)
      or (e and "Checking Broly in Advanced Stats" or "Fight all encounters with Broly in slot 1")
  end
  function control.setEV(on)
    if not on then control.setFarm(false) enable(false) return end
    if chestBlocked() then show("Start EV training outside battle with menus closed") return end
    enable(false)
    control.setFarm(true)
    control.ev={check=true,wins=0}
    control.paintEV()
    enable(true)
  end
  function control.evStop(msg)
    enable(false)
    control.setFarm(false)
    gui.Enabled=true
    show(msg) log(msg)
    return nil,msg
  end
  function control.evProgress(e,rows)
    assert(#rows==6,"Expected six EVs")
    table.sort(rows,function(a,b) return a.y<b.y end)
    local sum=0
    for i,r in ipairs(rows) do
      assert(r.n and r.n>=0 and r.n<=252 and math.abs(r.y-(.216+(i-1)*.0925))<.045,"Invalid EV row")
      sum=sum+r.n
    end
    local a,b=rows[2].n,rows[6].n
    e.atk,e.spe,e.other=a,b,sum-a-b
    e.check=false e.wins=0
    e.batch=e.scanned and math.max(1,math.min(8,math.floor(math.max(252-a,252-b)/6))) or 1
    e.scanned=true
    return a==252 and b==252
  end
  function control.readEV(e,allowed)
    local c=getCanvas()
    local m=c.Menu
    local function valid()
      return allowed() and control.ev==e and not visible(c.Battle:FindFirstChild("Batalha"))
    end
    local function tap(b)
      assert(valid() and b and ready(b),"Missing menu button")
      local pos=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
      assert(control.movePointer(pos.X,pos.Y,b))
      task.wait(.08)
      assert(valid() and ready(b))
      local up=control.mouse(pos.X,pos.Y,true,nil,b)
      task.wait(.07) up() task.wait(.46)
      assert(valid())
    end
    local function tabKey()
      assert(valid())
      local up=control.key(Enum.KeyCode.Tab)
      task.wait(.08) up() task.wait(.42)
      assert(valid())
    end
    local function find(root,name,parent)
      for _,v in ipairs(root:GetDescendants()) do
        if v:IsA("GuiButton") and v.Parent.Name==parent and visible(v) and battleName(letters(v))==name then return v end
      end
    end
    tabKey()
    tap(m.MenuStart:FindFirstChild("Op_party",true))
    local card=m.Equipe.Prancha.Equipe.Card_1
    assert(battleName(letters(card:FindFirstChild("Miolo",true)))=="broly","Put Broly first")
    tap(find(m.Equipe,"summary","Escolhido"))
    local board=m.Resumo.Prancha
    local data=board.Conteudo
    tap(find(data,"stats","Conteudo"))
    if not find(data,"basic","Aba") then tap(find(data,"advanced","Aba")) end
    assert(find(data,"basic","Aba"),"Advanced unavailable")
    local broly=false
    for _,v in ipairs(board:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Cartao" and battleName(letters(v))=="broly" then broly=true end
    end
    assert(broly,"Check Broly summary")
    local aba=data.Aba
    local rows={}
    for _,v in ipairs(aba:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent==aba and v.Parent.Name=="TextoPixel" then
        local offset=v.AbsolutePosition-aba.AbsolutePosition
        local y=offset.Y/aba.AbsoluteSize.Y
        if offset.X/aba.AbsoluteSize.X>.88 and y>.17 and y<.73 then
          table.insert(rows,{y=y,n=tonumber(word(v,digits))})
        end
      end
    end
    local done=control.evProgress(e,rows)
    control.evLast=e control.paintEV() log("Broly EVs: "..control.evLabel.Text)
    tap(data.Fechar)
    tap(m.Equipe.Prancha.Detalhe.Fechar)
    if visible(m:FindFirstChild("MenuStart")) then tabKey() end
    assert(not visible(m:FindFirstChild("MenuStart")),"Close menu")
    return done
  end
end
function control.resumeLane(lane)
  if not lane or not lane.zone or not lane.left or not lane.right or not lane.row then return false end
  control.travel={goal=lane.zone,title="saved grass",returnLane=lane,at=0,fail=0,steps=0,skip={}}
  control.travelBtn.Text="Cancel travel"
  control.travelDetail.Text="Returning to "..lane.zone
  log("Farm return / "..lane.zone)
  return true
end
-- Count completed patrol time only. Pauses, travel, menus and combat never
-- advance this timer. A moving avatar alone is not proof of wild encounters.
function control.checkEmptyLane()
  local z=control.hunt
  if not z or not control.farm or control.returning or (control.emptyWalk or 0)<60 then return false end
  control.emptyWalk=0
  local reason="No wild battles in 60s / "..z.title.." "..z.area
  log(reason)
  if control.areaPick or control.batch then
    enable(false) show("No encounters. Choose another lane.") return true
  end
  local skip=control.huntSkip or {}
  skip[z.id.."/"..z.area]=true
  control.beginHunt(true,skip)
  return true
end
function control.runFarm()
  if control.farm and control.returning and control.lane and not control.moving and not control.travel and
    not matchup.history.active and not control.capture and not chestBlocked() and os.clock()>=(control.retryAt or 0) then
    if control.resumeLane(control.lane) then return true end
  end
  if control.hunt and control.farm and not control.moving and not control.capture and not questBusy and not chestBusy and not matchup.history.active and not chestBlocked() then
    if control.justCaught then return false end
    if control.checkEmptyLane() then return true end
    if not control.returning and not control.areaPick and (control.dryBattles or 0)>=32 then
      local z=control.hunt
      local skip=control.huntSkip or {}
      skip[z.id.."/"..z.area]=true
      local ok,nextArea=pcall(control.huntData,skip)
      control.dryBattles=0
      if ok and nextArea then
        log("Rotating after 32 battles without a catch")
        control.beginHunt(true,skip) return true
      end
    end
    if not control.returning and control.huntComplete() then
      if control.batch then
        local ok,rows=pcall(control.zoneList)
        local row=ok and control.nearestCenter(rows)
        local inspect=control.batch.target
        control.setFarm(false)
        if row and row.n>0 then
          control.startTravel(row) control.travel.nearest=true
          control.travel.inspect=inspect control.travel.resume=control.areaPick
          log("Box batch complete / returning to Center")
        else enable(false) show("Batch complete. Check the Box") end
        return true
      end
      if control.areaPick then
        control.setFarm(false) enable(false) show("Selected area complete")
      else control.beginHunt(true,control.huntSkip) end
      return true
    end
  end
  if control.moving then return true end
  if not control.farm or chestBlocked() then return false end
  if os.clock()<(control.retryAt or 0) then return true end
  if questBusy or chestBusy then return true end
  local token,char=epoch,LP.Character
  if not char then return true end
  local function allowed()
    return alive and enabled and control.farm and token==epoch and LP.Character==char
  end
  control.moving=true
  task.spawn(function()
    local lane=control.lane
    local e=control.ev
    if e and e.check then
      show("Checking Broly EVs")
      local was=gui.Enabled
      gui.Enabled=false
      local ok,done=pcall(control.readEV,e,allowed)
      if alive and was then gui.Enabled=true end
      control.moving=false
      if allowed() and control.ev==e then
        if not ok then log(tostring(done)) control.evStop("Check Broly in slot 1 and close menus")
        elseif done then control.evStop("Broly reached 252 Attack and Speed EVs") end
      end
      return
    end
    if not e and lane and lane.healPP and not control.returning then
      control.moving=false
      local hum=char:FindFirstChildOfClass("Humanoid")
      if lane.confirmedDry and not lane.resetAt and hum and hum.Health>0 and allowed() and not matchup.history.active then
        lane.resetAt=os.clock() lane.resetChar=char
        log("All living attackers out of PP / reset and return")
        control.retryAt=os.clock()+6
        hum.Health=0
        return
      end
      if lane.resetAt and char~=lane.resetChar and lane.resetChar then
        lane.dry=nil lane.healPP=nil lane.confirmedDry=nil lane.resetAt=nil lane.resetChar=nil
        matchup.empty={} matchup.party=nil control.returning=true
        return
      end
      local ok,rows=pcall(control.zoneList,true)
      local center=ok and control.nearestCenter(rows)
      if not center then enable(false) show("PP empty / no reachable Center") return end
      control.travel={goal=center.id,title="PP recovery",healLane=lane,at=0,fail=0,steps=0,skip={}}
      log("Attack PP empty / nurse then return to "..lane.zone)
      return
    end
    if not e and lane and (lane.checkPP or (prefs.autoLead and lane.review)) and not control.returning then
      if lane.checkPP then lane.ppFails=(lane.ppFails or 0)+1 end
      lane.review=false
      local fine=pcall(control.reviewLead,token,lane)
      if lane.checkPP and (lane.ppFails or 0)>=3 and allowed() then
        lane.checkPP=nil lane.healPP=nil
        log("PP check uncertain / continuing farm")
      end
      if not fine and allowed() then log("Farm lead review skipped") end
      control.moving=false
      return
    end
    local walkedAt=not control.returning and control.hunt and os.clock()
    local ok,msg=pcall(nurseTrip,allowed,show,control.patrol)
    control.moving=false
    if not allowed() then return end
    if walkedAt and ok and not msg and control.lane and not matchup.history.active then
      control.emptyWalk=(control.emptyWalk or 0)+math.min(1.5,os.clock()-walkedAt)
    end
    if ok and msg=="Interrupted" then control.retryAt=os.clock()+.85 return end
    if ok and (msg=="Path obstructed" or msg=="No clear route" or msg=="Walk timed out") then
      -- The character can freeze before the battle HUD mounts. Defer only walking.
      control.stalls=math.min(5,(control.stalls or 0)+1)
      control.retryAt=os.clock()+control.stalls
      local lane=control.lane
      if lane and control.stalls%2==0 then
        lane.goal=lane.goal==lane.left and lane.right or lane.left
      end
      if control.stalls>=5 and control.hunt and not control.areaPick and not control.batch then
        if chestBlocked() or matchup.history.active or control.capture then return end
        local z=control.hunt
        local skip=control.huntSkip or {}
        skip[z.id.."/"..z.area]=true
        log("Lane blocked / rerouting from "..z.title)
        control.beginHunt(true,skip)
        return
      end
      if control.returning and control.stalls>=5 then
        enable(false) show("Farm paused: return path blocked") return
      end
      if control.stalls>=3 then show("Farm: path blocked, retrying") end
      return
    end
    control.stalls=0
    if ok and control.hunt and not control.areaPick and not control.batch and
       (msg=="Farm paused: left grass strip" or msg=="Farm paused: stand on a safe grass strip" or msg=="Farm paused: map changed") then
      if chestBlocked() or matchup.history.active or control.capture then return end
      local skip=control.huntSkip or {}
      local z=control.hunt
      local name=z.id.."/"..z.area
      control.laneRetries=control.laneRetries or {}
      control.laneRetries[name]=(control.laneRetries[name] or 0)+1
      if control.laneRetries[name]>2 then skip[name]=true end
      log("Replanning hunt / "..msg)
      control.beginHunt(true,skip)
      return
    end
    if ok and control.farmSpot and not control.hunt and not control.travel and not control.capture
      and not matchup.history.active and not chestBlocked() and (msg=="Farm paused: map changed"
      or msg=="Farm paused: left grass strip" or msg=="Farm paused: stand on a safe grass strip") then
      local spot=control.farmSpot
      if os.clock()-(spot.recoveryAt or -100)>60 then spot.recoveries=0 end
      if (spot.recoveries or 0)<3 then
        spot.recoveryAt=os.clock()
        spot.recoveries=(spot.recoveries or 0)+1
        log("Replanning farm / "..spot.label.." / "..msg)
        control.startTravel({id=spot.id,title=spot.label,n=spot.n,farmSpot=spot})
        control.travel.farmSpot=spot
        control.farmButton.Text="Cancel trip  [F6]"
        return
      end
    end
    if not ok or msg then
      enable(false)
      local reason=ok and msg or "Farm route error"
      show(reason) log(reason)
    end
  end)
  return true
end
function control.dialogueKey(b)
  local parts={b.Text}
  for _,x in ipairs(b.Parent:GetDescendants()) do
    if x:IsA("TextLabel") and visible(x) then
      parts[#parts+1]=x.Text
    elseif x:IsA("ImageLabel") and x.Visible and x.Parent.Name=="Miolo" and visible(x.Parent) then
      local offset=x.ImageRectOffset
      parts[#parts+1]=offset.X
      parts[#parts+1]=offset.Y
    end
  end
  return table.concat(parts,"|")
end
function control.inviteNo(w)
  if w.Name~="Confirmar" or not visible(w) then return end
  local invite,no
  for _,v in ipairs(w:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) then
      local label=word(v) or battleName(letters(v))
      if label and (label:match("invite$") or label:match("invitation$")) then invite=true end
    elseif v.Name=="Botao" and v:IsA("TextButton") and ready(v) then
      for _,layer in ipairs(v:GetDescendants()) do
        if layer.Name=="Miolo" and visible(layer) then
          local action=word(layer) or battleName(letters(layer))
          if action=="no" or action=="decline" then no=v end
        end
      end
    end
  end
  if invite then return no end
end
function control.restoreRaidFocus()
  local s=control.raidFocus
  control.raidFocus=nil
  if s and s.cam==workspace.CurrentCamera and s.cam.Focus==s.last then s.cam.Focus=s.saved end
end
function control.updateRaidFocus()
  local cam=workspace and workspace.CurrentCamera
  local s=control.raidFocus
  if not cam or (s and s.cam~=cam) or cam.CameraType~=Enum.CameraType.Scriptable
    or not workspace:FindFirstChild("Mapa3D_itachi_garganta") or not workspace:FindFirstChild("AA_RaidArena") then
    if s then control.restoreRaidFocus() end
    return
  end
  if not s or cam.Focus~=s.last then
    if (cam.Focus.Position-cam.CFrame.Position).Magnitude<1000 then control.raidFocus=nil return end
    s={cam=cam,saved=cam.Focus}
    control.raidFocus=s
  end
  cam.Focus=cam.CFrame*CFrame.new(0,0,-40)
  s.last=cam.Focus
end

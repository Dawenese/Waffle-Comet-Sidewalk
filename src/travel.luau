do
  local dirs={{0,-1,"up",Enum.KeyCode.W},{0,1,"down",Enum.KeyCode.S},{1,0,"right",Enum.KeyCode.D},{-1,0,"left",Enum.KeyCode.A}}
  control.raids={
    {name="Itachi",zone="itachi_garganta",area="Route 11",hero="Luffy",x=4,Easy=true},
    {name="Ulquiorra",zone="r10_garganta",area="Route 10",hero="Rimuru",x=4,Easy=true,Hard=true},
    {name="DIO",zone="dio_garganta",area="DIO Hall",hero="Rimuru",x=4,Easy=true,Hard=true},
    {name="Yoriichi",zone="lua_garganta",area="Natagumo / Sun",hero="Rimuru",x=2,Hard=true},
    {name="Kokushibo",zone="lua_garganta",area="Natagumo / Moon",hero="Rimuru",x=6,Hard=true}
  }
  function control.raidMap(id,name)
    for _,r in ipairs(control.raids) do
      if id==r.zone and (not name or r.name==name) then return r end
    end
  end
  function control.localRaid()
    if not workspace or not workspace.FindFirstChild then return end
    for _,r in ipairs(control.raids) do
      if workspace:FindFirstChild("Mapa3D_"..r.zone) then return r end
    end
  end
  local entrances={
    route11={x=22,y=19,to="itachi_garganta",rift=true,dir="up"},
    dio_hall={x=7,y=4,to="dio_garganta",rift=true,dir="up"},
    natagumo_caverna={x=28,y=1,to="lua_garganta",rift=true,dir="up"}
  }
  local function edges(id,md)
    local out={}
    for _,list in ipairs({md.exits or {},md.warps or {}}) do
      for _,v in ipairs(list) do if v.to and v.to~=id then out[#out+1]=v end end
    end
    for _,v in ipairs(md.signs or {}) do
      if id=="route10" and v.id=="r10_garganta" and v.x==25 and v.y==2 then
        out[#out+1]={x=25,y=2,to="r10_garganta",rift=true,dir="up"}
      end
      if (id=="ua" and v.id=="ua_onibus") or (id=="usj_fora" and v.id=="usj_onibus") then
        out[#out+1]={x=v.x,y=v.y,to=id=="ua" and "usj_fora" or "ua",bus=true,dir=id=="ua" and "right" or "up"}
      end
    end
    -- These north exits are only listed on the return map. Normal walking
    -- still requires the game to have opened the trail.
    if id=="glicinias" then
      for _,v in ipairs(md.signs or {}) do
        if v.id=="trilha_antiga" and v.y==2 then out[#out+1]={x=v.x,y=0,to="route11",dir="up",span=3} end
      end
    elseif id=="route11" then
      for x=15,16 do out[#out+1]={x=x,y=0,to="natagumo",dir="up"} end
    end
    if entrances[id] then out[#out+1]=entrances[id] end
    return out
  end
  control.zoneEdges=edges
  function control.routes(maps,origins,start,skip)
    local dist,first,q={[start]=0},{},{start}
    local i=1
    while i<=#q do
      local id=q[i] i=i+1
      -- Shared crafting room returns to the entering Center. Its static
      -- Konoha exit is not a link between Centers. Allow entry as a goal.
      local outgoing=(id=="sala_crafting" and id~=start) and {} or edges(id,maps[id])
      for _,v in ipairs(outgoing) do
        local to=v.to
        if maps[to] and origins[to] and not dist[to] and not (skip and skip[id.."/"..to]) then
          dist[to]=dist[id]+1 first[to]=first[id] or to q[#q+1]=to
        end
      end
    end
    return dist,first
  end
  local function here(maps,test)
    for _,m in ipairs(workspace:GetChildren()) do
      local id=m.Name:match("^Mapa3D_(.+)")
      if id and maps[id] and test(id) then return id end
    end
  end
  function control.zoneList(allowCenters)
    local a=game.ReplicatedStorage.AventuraAnime
    local maps,origins=require(a.MapData),require(a.Client.Overworld3D).ORIGIN
    local pos=LP.Character.HumanoidRootPart.Position
    local id=here(maps,function(k) return origins[k] and (pos-origins[k]).Magnitude<500 end)
    if not id then return {}, "Waiting for map" end
    return control.zoneCatalog(maps,origins,id,allowCenters==true),maps[id].title or id
  end
  function control.nearestCenter(rows,skip)
    local best
    for _,row in ipairs(rows) do
      if row.n and row.id:match("^center_") and not (skip and skip[row.id]) and
        (not best or row.n<best.n or (row.n==best.n and row.id<best.id)) then best=row end
    end
    return best
  end
  function control.zoneCatalog(maps,origins,id,allowCenters)
    local list={}
    local dist,via
    if allowCenters then dist,via=control.huntRoutes(maps,origins,id,{})
    else dist=control.routes(maps,origins,id) end
    local names={menos_fundo="Depths of the Forest of Menos",menos_1="Forest of Menos / 1",menos_2="Forest of Menos / 2",r10_garganta="Raid Rift / Ulquiorra",itachi_garganta="Garganta / Route 11",dio_garganta="Garganta / Dio Hall",lua_garganta="Garganta / Natagumo"}
    for k,d in pairs(maps) do
      if type(d)=="table" then
        list[#list+1]={id=k,title=names[k] or d.title or k,n=dist[k],via=via and via[k],alias=d.title or ""}
      end
    end
    table.sort(list,function(a,b)
      if a.n~=b.n then return (a.n or math.huge)<(b.n or math.huge) end
      if a.title~=b.title then return a.title<b.title end
      return a.id<b.id
    end)
    return list
  end
  -- Test one directional connection at a time. Only real arrivals mark progress.
  function control.surveyNext(maps,origins,start,survey)
    local back,links={},{}
    for k,d in pairs(maps) do
      links[k]={}
      for _,e in ipairs(edges(k,d)) do
        local j=e.to
        if maps[j] and origins[j] and not e.rift and not survey.skip[k.."/"..j] then
          links[k][j]=true
          back[j]=back[j] or {}
          back[j][k]=true
        end
      end
    end
    local home,queue={[start]=true},{start}
    for _,k in ipairs(queue) do
      for j in pairs(back[k] or {}) do
        if not home[j] then home[j]=true queue[#queue+1]=j end
      end
    end
    -- Exhaust outdoor routes first. An interior can only be a transit step.
    local first,dist,closed={[start]=start},{[start]=0},{}
    local best,cost
    local weight=#queue+1
    while true do
      local k
      for id,d in pairs(dist) do
        if not closed[id] and (not k or d<dist[k] or (d==dist[k] and id<k)) then k=id end
      end
      if not k then break end
      closed[k]=true
      for j in pairs(links[k]) do
        if home[j] then
          local step=k==start and j or first[k]
          local d=dist[k]+1+(maps[j].indoor and weight or 0)
          if not dist[j] or d<dist[j] or (d==dist[j] and step<first[j]) then
            dist[j]=d first[j]=step
          end
          local fresh=j~=start and not survey.seen[j]
          local crossing=not maps[k].indoor and not survey.done[k.."/"..j] and dist[k]<weight
          local target=not maps[j].indoor and (fresh or crossing)
          if survey.centers then target=j~=start and j:match("^center_") and not survey.centers[j] end
          if target then
            local score=d*2+(fresh and 0 or 3)
            if not cost or score<cost or (score==cost and step<best) then best,cost=step,score end
          end
        end
      end
    end
    return best
  end
  function control.beginSurvey(centers)
    if control.travel or control.farm or control.rift or questOn then return false end
    local s={done={},seen={},skip={},attempts={},count=0}
    if centers then
      s.centers={}
      for k in pairs(matchup.history.nurses or {}) do s.centers[k]=true end
    end
    for k in pairs(matchup.history.visited or {}) do s.seen[k]=true end
    for k in pairs(matchup.history.crossings or {}) do
      local pair=k:match("^([^/]+/[^/]+)/")
      if pair then s.done[pair]=true end
    end
    if not enabled then enable(true) end
    control.travel={survey=s,title="Route survey",at=0,fail=0,steps=0,skip=s.skip}
    control.travelBtn.Text="Stop mapping"
    control.travelDetail.Text="Checking routes"
    return true
  end
  function control.stopTravel(msg)
    if not control.travel then return end
    if control.travel.hunt then
      if control.dexDiag then control.dexDiag("travel_stop",msg) end
      control.stopHunt()
    end
    if control.travel.farmSpot then
      control.farmButton.Text="Auto Farm: Off  [F6]"
      control.farmButton.TextColor3=ink
    end
    control.travel=nil
    if control.paintRaidPage then control.paintRaidPage() end
    control.travelBtn.Text="Zone Travel" control.travelBtn.TextColor3=mint
    control.travelDetail.Text=msg or "Travel cancelled"
    if msg then show(msg) log(msg) end
  end
  function control.startTravel(row)
    if row.n==nil or (row.n==0 and not row.vendor and not row.hunt and not row.farmSpot and not row.transfer and not control.raidMap(row.id)) then return end
    if control.travel then control.stopTravel() end
    if questOn then setQuest(false) end
    if control.farm then control.setFarm(false) end
    if control.rift then control.setRift(false) end
    if not enabled then enable(true) end
    control.travel={goal=row.id,title=row.title,at=0,fail=0,steps=0,skip={}}
    if row.via then
      control.travel.goal=row.via.from control.travel.transfer=row.id control.travel.portal=row.via.to
      control.travel.transferTitle=row.title
      log("Via "..row.via.to.." / 5,000 coins")
    end
    control.travelBtn.Text="Cancel travel" control.travelBtn.TextColor3=ink
    control.travelDetail.Text="To "..row.title
    log("Zone Travel: "..row.title.." / "..row.id)
  end
  function control.portalText(box)
    local parts={}
    for _,layer in ipairs(box:GetDescendants()) do
      if layer.Name=="Miolo" and visible(layer) then table.insert(parts,letters(layer)) end
    end
    return table.concat(parts,",")
  end
  function control.busQuestion(dest,msg)
    return (dest=="ua" and msg=="backtoua") or (dest=="usj_fora" and msg=="totheusj")
  end
  local portalNames={
    center_karakura="127:67,461:67,27:94,461:67,169:94,49:94,27:94,461:67,244:67,14:94,75:94,1:94",
    center_glicinias="283:67,164:94,38:94,187:94,485:67,27:94,164:94,461:67,270:67,164:94,180:94,180:94,461:67,198:94,485:67"
  }
  -- Only the two verified Dangai cracks can be crossed with Shunpo.
  function control.dangaiStep(md,z,north)
    if not md or md.w~=12 or md.h~=60 or type(md.solid)~="string" or #md.solid~=720 then return end
    for _,wall in ipairs(north and {33,27} or {27,33}) do
      if ((north and z>wall) or (not north and z<wall)) and md.solid:sub(wall*12+1,wall*12+12)=="111111111111" then
        local x=wall==33 and 8 or 3
        local i=wall*12+x+1
        if md.solid:sub(i-12,i-12)=="0" and md.solid:sub(i+12,i+12)=="0" then
          return x,wall+(north and 1 or -1),wall
        end
      end
    end
  end
  function control.huntGridBlocks(maps,start,blocked)
    -- Only exclude through-travel when the current grid actually separates
    -- the southern entry from the northern exit. Keep manual travel available.
    local gate=maps.dangai
    if start~="dangai" and gate and gate.w==12 and gate.h==60 and type(gate.solid)=="string"
      and #gate.solid==720 and not (blocked and blocked["dangai/rukongai"]) then
      for y=2,56 do
        if gate.solid:sub(y*12+1,y*12+12)=="111111111111" and
          not ((y==27 or y==33) and gate.name=="dangai" and control.dangaiStep(gate,y+1,true)) then
          local copy={}
          for k,v in pairs(blocked or {}) do copy[k]=v end
          copy["dangai/rukongai"]=true
          blocked=copy
          break
        end
      end
    end
    return blocked
  end
  function control.huntRoutes(maps,origins,start,blocked)
    blocked=control.huntGridBlocks(maps,start,blocked)
    local dist=control.routes(maps,origins,start,blocked)
    local via,near={},nil
    for id,n in pairs(dist) do
      if id:match("^center_") and (not near or n<dist[near] or (n==dist[near] and id<near)) then near=id end
    end
    if near then
      for destination in pairs(portalNames) do
        if near~=destination and maps[destination] and origins[destination] and not (blocked and blocked["portal/"..destination]) then
          for id,n in pairs(control.routes(maps,origins,destination,blocked)) do
            local hops=dist[near]+1+n
            if not dist[id] or hops+(via[id] and 0 or 6)<dist[id] then
              via[id]={from=near,to=destination}
              dist[id]=hops
            end
          end
        end
      end
    end
    return dist,via
  end
  function control.wisteriaFare(panel,destination)
    local expected=portalNames[destination or "center_glicinias"]
    if not expected then return end
    local named,pay=false,nil
    for _,v in ipairs(panel:GetDescendants()) do
      if visible(v) then
        if v.Name=="Miolo" and letters(v)==expected then named=true end
        if v:IsA("GuiButton") and ready(v) and letters(v)=="192:67,1:67,309:67,396:67,297:94,335:67,335:67,335:67" then pay=v end
      end
    end
    return named and pay
  end
  function control.itachiTransfer(t,allowed,report,id,md,onMap,walk,tile,key)
    local d=getCanvas().Dialog
    local function valid() return allowed() and t==control.travel and onMap(id) and not control.purchaseHold end
    local function pad() return visible(d:FindFirstChild("FastTravel")) end
    if not pad() then
      local x,y
      for _,v in ipairs(md.triggers or {}) do
        if v.id=="link_portal" and (not y or v.y>y or (v.y==y and v.x>x)) then x,y=v.x,v.y end
      end
      if not x then return "No transfer pad" end
      report("Walking to the Center portal")
      local ok,why=walk(id,tile(id,x,y+1),Enum.KeyCode.W)
      if not ok and not pad() then return why end
      if not pad() then key(Enum.KeyCode.W,.38,function() return valid() and not pad() and not chestBlocked() end) end
      task.wait(.4)
    end
    if not valid() then return "Interrupted" end
    if not pad() then return "Portal not open" end
    local function tap(b)
      if not valid() or not b or not ready(b) or control.pointerBusy() then return false end
      local pos=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
      control.movePointer(pos.X,pos.Y,b) task.wait(.08)
      if not valid() or not ready(b) then return false end
      local up=control.mouse(pos.X,pos.Y,true,nil,b)
      task.wait(.07) up() task.wait(.48)
      return true
    end
    local destination=t.portal or "center_glicinias"
    local function transfer()
      if visible(d:FindFirstChild("Confirmar")) or not tap(d.FastTravel:FindFirstChild(destination,true)) then return "Check Center portal" end
      local panel=d:FindFirstChild("Confirmar")
      if not visible(panel) then return "Check Center destination" end
      local pay=control.wisteriaFare(panel,destination)
      if not pay or t.paid then return "Check Center fare" end
      t.paid=true
      if not tap(pay) then return "Transfer interrupted" end
      for i=1,70 do
        if not allowed() then return "Interrupted" end
        if onMap(destination) then return "transferred" end
        task.wait(.15)
      end
      return "Check transfer arrival"
    end
    local was=gui.Enabled gui.Enabled=false
    local ok,msg=pcall(transfer)
    if was and alive then gui.Enabled=true end
    return ok and msg or "Check transfer menu"
  end
  function control.noteGate(t,need,dialogue,inBattle)
    if not t.hunt or not t.edge or not need or not dialogue or inBattle then return end
    t.gates=t.gates or {}
    t.gates[t.edge]=(t.gates[t.edge] or 0)+1
    if t.gates[t.edge]<2 then return end
    t.skip[t.edge]=true
    control.huntBlocks[t.edge]=true
    log("Quest gate closed / "..t.edge.." / "..tostring(need))
    return true
  end
  function control.travelWalk(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross)
    local t=control.travel
    local id=here(maps,function(k) return origins[k] and onMap(k) end)
    if not id then return "Waiting for map" end
    if t.survey then
      local a=t.survey
      a.seen[id]=true
      if a.centers and id:match("^center_") and not a.centers[id] then
        control.travelDetail.Text="Nurse / "..id
        local ok,why=nurseTrip(allowed,report)
        if not allowed() then return "Interrupted" end
        if not ok then return "Nurse unconfirmed" end
        a.centers[id]=true
        t.goal=nil
        log("Nurse confirmed / "..id)
      end
      if not t.goal or t.source~=id then
        t.source=id
        t.goal=control.surveyNext(maps,origins,id,a)
        if not t.goal then return a.centers and "No reachable nurses left" or "No more round trips" end
        t.title=maps[t.goal].title or t.goal
        t.edge=id.."/"..t.goal
        a.attempts[t.edge]=(a.attempts[t.edge] or 0)+1
        if a.attempts[t.edge]>12 then return "Repeated route" end
        control.travelDetail.Text=(a.centers and "Centers " or "Outdoors ")..a.count.."  /  "..t.title
      end
    end
    if id==t.goal and t.healLane then
      local healed=nurseTrip(allowed,report)
      if not allowed() then return "Interrupted" end
      if not healed then return "Nurse unconfirmed" end
      local lane=t.healLane
      lane.dry=nil lane.checkPP=nil lane.ppFails=nil lane.healPP=nil
      t.healLane=nil t.returnLane=lane t.goal=lane.zone t.skip={} t.fail=0 t.steps=0 t.edge=nil
      control.returning=true
      log("PP restored / returning to "..lane.zone)
      return "Interrupted"
    end
    if id==t.goal and t.returnLane then
      local lane=t.returnLane
      local mid=math.floor((lane.left+lane.right)/2)
      local x,z=lane.vertical and lane.row or mid,lane.vertical and mid or lane.row
      report("Returning to saved grass")
      local ok,why=walk(id,tile(id,x,z))
      return ok and "arrived" or why or "No clear route"
    end
    if id==t.goal and t.vendor then
      local md=maps[id]
      for _,v in ipairs(md.npcs or {}) do
        if v.id=="kiy_orbes" or v.id:match("^vendedor_") or v.id=="tenten" then
          local y=v.y+1
          if md.solid:sub(y*md.w+v.x+1,y*md.w+v.x+1)=="1" then y=y+1 end
          report("Approaching "..t.title.." counter")
          local ok,why=walk(id,tile(id,v.x,y),Enum.KeyCode.W)
          if not ok then return why or "Interrupted" end
          local function idle() return onMap(id) and not chestBlocked() end
          if not key(Enum.KeyCode.W,.07,idle) or not key(Enum.KeyCode.E,.07,idle) then return "Interrupted" end
          t.atCounter=os.clock()
          return "Interrupted"
        end
      end
      return "Vendor unavailable"
    end
    if id==t.goal and t.inspect then
      for _,v in ipairs(maps[id].signs or {}) do
        if v.id=="pc_box" then
          local ok,why=walk(id,tile(id,v.x,v.y+1),Enum.KeyCode.W)
          if ok then
            local function idle() return onMap(id) and not chestBlocked() end
            if not key(Enum.KeyCode.W,.06,idle) or not key(Enum.KeyCode.E,.07,idle) then return "Interrupted" end
            task.wait(.6)
            return "arrived"
          elseif why=="Interrupted" then return why end
        end
      end
      return "No reachable Box PC"
    end
    if id==t.goal and (t.hunt or t.farmSpot) and not t.transfer then
      t.edge=nil
      local pos=root.Position-origins[id]
      report("Approaching grass in "..t.title)
      return control.huntWalk(t,maps[id],math.floor(pos.X/4),math.floor(pos.Z/4),plan,walk,tile,allowed)
    end
    if id==t.goal and t.transfer then
      return control.itachiTransfer(t,allowed,report,id,maps[id],onMap,walk,tile,key)
    end
    if id==t.goal then
      local target=control.raidMap(id,t.raid)
      if target then
        local pos=root.Position-origins[id]
        local x=math.floor(pos.X/4)==target.x+1 and target.x+1 or target.x
        report("Walking to "..target.name.." rift")
        local ok,why=walk(id,tile(id,x,2),Enum.KeyCode.W)
        if not ok then return why or "Interrupted" end
        local c=getCanvas()
        if not visible(c and c:FindFirstChild("AvisoInteracao")) then
          key(Enum.KeyCode.W,.07,function() return onMap(id) and not chestBlocked() end)
          task.wait(.2)
        end
        if not visible(c and c:FindFirstChild("AvisoInteracao")) then return "Rift prompt missing" end
      end
      return "arrived"
    end
    local skip=(t.hunt or t.farmSpot) and control.huntGridBlocks(maps,id,t.skip) or t.skip
    local dist,first=control.routes(maps,origins,id,skip)
    local dest=first[t.goal]
    if not dest then return "No open route" end
    local md=maps[id]
    local pos=root.Position-origins[id]
    local x,y=math.floor(pos.X/4),math.floor(pos.Z/4)
    local best
    t.edge=id.."/"..dest
    if id=="dangai" and (dest=="rukongai" or dest=="campo_treino") then
      local north=dest=="rukongai"
      local dx,dy,wall=control.dangaiStep(md,y,north)
      if wall then
        local dir=north and Enum.KeyCode.W or Enum.KeyCode.S
        local function atGap()
          if not allowed() or not onMap(id) or chestBlocked() then return false end
          local p=root.Position-origins[id]
          return math.floor(p.X/4)==dx and math.floor(p.Z/4)==dy
        end
        report("Dangai / Shunpo at "..wall)
        local ok,why=walk(id,tile(id,dx,dy),dir)
        if not ok then return why or "Interrupted" end
        if not atGap() then return "Interrupted" end
        local up=control.key(dir)
        local worked,pressed=pcall(function()
          task.wait(.12)
          return atGap() and key(Enum.KeyCode.F,.1,atGap)
        end)
        up()
        if not worked or not pressed then return "Interrupted" end
        for _=1,20 do
          if not allowed() or not onMap(id) or chestBlocked() then return "Interrupted" end
          local row=math.floor((root.Position-origins[id]).Z/4)
          if (north and row<wall) or (not north and row>wall) then return "Shunpo crossed" end
          task.wait(.1)
        end
        return "Shunpo unavailable"
      end
    end
    for _,v in ipairs(edges(id,md)) do
      if v.to==dest then
        for _,d in ipairs(dirs) do
          local span=v.span or (id=="ua" and dest=="ua_oficina" and d[3]=="up") and 2 or 1
          local ax,ay=v.x-span*d[1],v.y-span*d[2]
          if (not (v.rift or v.span) or d[3]=="up") and ax>=0 and ay>=0 and ax<md.w and ay<md.h then
            local path=plan(md,x,y,ax,ay,{})
            -- plan already retries with trainers, then grass, before returning nil.
            if path then
              local cost=#path+(d[3]==v.dir and 0 or 1000)-matchup.history:gateBonus(id,dest,v.x,v.y)
              if not best or cost<best.cost then best={x=ax,y=ay,key=d[4],cost=cost,need=v.need,bus=v.bus,rift=v.rift,span=span} end
            end
          end
        end
      end
    end
    if not best then return "Path blocked" end
    if best.rift and id=="route10" and x>=27 and y>=10 and y<=22 then
      local ax,ay=27,17
      if x>=38 then ax=x end
      if (x~=ax or y~=ay) and (x>27 or y>17) and plan(md,x,y,ax,ay,{}) then
        report("Crossing Route 10 bridge")
        local ok,why=walk(id,tile(id,ax,ay))
        if not ok then return why or "Interrupted" end
      end
    end
    report(dist[t.goal].." left / "..(maps[dest].title or dest))
    local ok,why=walk(id,tile(id,best.x,best.y),best.key)
    if not ok or not allowed() or chestBlocked() then return why or "Interrupted" end
    if best.bus or best.rift then
      local function idle() return onMap(id) and not chestBlocked() end
      if not key(best.key,.09,idle) or not key(Enum.KeyCode.E,.08,idle) then return "Interrupted" end
      local intro=0
      for i=1,65 do
        if not allowed() then return "Interrupted" end
        if onMap(dest) then return "entered" end
        local c=getCanvas()
        local d=c and c:FindFirstChild("Dialog")
        local choice=d and d:FindFirstChild("Escolha")
        local menu=choice and choice:FindFirstChild("Menu")
        local dia=d and d:FindFirstChild("Dialogo")
        local box=dia and dia:FindFirstChild("Caixa")
        if best.rift and visible(box) and not visible(menu) and i>=12 and i>=intro then
          local message=matchup.history:raidDecode(control.portalText(box)):lower():gsub("[^a-z]","")
          if message:find("arifttearsthroughtheair",1,true) then
            intro=i+10
            key(Enum.KeyCode.E,.07,function() return onMap(id) and visible(box) and not visible(menu) end)
          end
        elseif visible(menu) and visible(box) then
          local msg=matchup.history:raidDecode(control.portalText(box)):lower():gsub("[^a-z]","")
          local opts=buttons(menu)
          msg=msg:gsub("^edison","")
          local rift=best.rift and control.raidMap(dest) and (msg=="arifttearsthroughtheairstepinside" or msg=="stepinside" or msg=="arifttearsthroughtheairacoldheavychakrapoursoutstepinside") and control.portalText(box):sub(-6)=="309:94"
          if (rift or (best.bus and control.busQuestion(dest,msg))) and #opts==2 and ready(opts[1])
            and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
            local xy=opts[1].AbsolutePosition+opts[1].AbsoluteSize*.5+GuiService:GetGuiInset()
            if allowed() and onMap(id) and ready(opts[1]) then
              local release=control.mouse(xy.X,xy.Y,false,nil,opts[1])
              task.wait(.08) release()
              for i=1,40 do
                if not allowed() then return "Interrupted" end
                if onMap(dest) then return "entered" end
                task.wait(.1)
              end
            end
            return "Interrupted"
          end
        end
        task.wait(.1)
      end
    elseif cross(id,dest,best.key,best.span) then return "entered"
    elseif id=="sala_crafting" and not onMap(id) then
      for name in pairs(maps) do
        if name:match("^center_") and origins[name] and onMap(name) then
          t.edge=id.."/"..name
          return "entered"
        end
      end
      return "Interrupted"
    elseif t.hunt and best.need and allowed() and onMap(id) then
      local c=getCanvas()
      local d=c and c:FindFirstChild("Dialog")
      local dialog=d and d:FindFirstChild("Dialogo")
      local battle=c and c:FindFirstChild("Battle")
      -- Let the normal dialogue handler close the message before replanning.
      control.noteGate(t,best.need,visible(dialog and dialog:FindFirstChild("Caixa")),
        matchup.history.active or visible(battle and battle:FindFirstChild("Batalha")))
    end
    return chestBlocked() and "Interrupted" or "Exit blocked"
  end
  -- The training ground gate can present two destinations after cross() returns.
  -- Match both labels, regardless of button order. Never accept generic choices.
  function control.campOption(edge,signatures)
    if edge~="campo_treino/hm_chegada" or #signatures~=2 then return end
    local camp="257:67,27:94,461:67,151:94,461:67,27:94,461:67,394:94,38:94,474:67,461:67,498:67,211:94"
    local castle="140:67,461:67,38:94,166:67,14:94,474:67,151:94,485:67,38:94,474:67,461:67,38:94,187:94,180:94,485:67"
    if signatures[1]==camp and signatures[2]==castle then return 1 end
    if signatures[2]==camp and signatures[1]==castle then return 2 end
  end
  function control.campStep(t)
    if t.edge~="campo_treino/hm_chegada" or not workspace:FindFirstChild("Mapa3D_campo_treino") then return end
    local c=getCanvas()
    local d=c and c:FindFirstChild("Dialog")
    local choice=d and d:FindFirstChild("Escolha")
    if not visible(choice) then return end
    local opts,sigs={},{}
    for _,v in ipairs(choice:GetDescendants()) do
      if v.Name=="Botao" and v:IsA("GuiButton") and visible(v) then
        opts[#opts+1]=v sigs[#sigs+1]=letters(v)
      end
    end
    local pick=control.campOption(t.edge,sigs)
    if not pick then return end
    local b=opts[pick]
    if control.purchaseHold or control.pointerBusy() or UIS:GetFocusedTextBox() or GuiService.MenuIsOpen
      or not ready(b) or os.clock()<(t.campAt or 0) then return true end
    if (t.campAttempts or 0)>=3 then
      enable(false) show("Check the Garganta destination") return true
    end
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5
    local hit=control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))
    if hit=="panel" and frame.Visible then
      frame.Visible=false task.delay(.5,function() if alive and frame.Parent then frame.Visible=true end end)
      return true
    end
    if hit~="clear" then return true end
    local pt=xy+GuiService:GetGuiInset()
    t.campAt=os.clock()+1.6
    if not control.movePointer(pt.X,pt.Y,b) or not enabled or control.travel~=t or not ready(b)
      or letters(b)~=sigs[pick] then return true end
    t.campAttempts=(t.campAttempts or 0)+1
    local release=control.mouse(pt.X,pt.Y,true,nil,b)
    task.delay(.08,release)
    t.at=os.clock()+1
    log("Garganta / Urahara's camp")
    return true
  end
  function control.runTravel()
    local t=control.travel
    if t and t.vendor and t.atCounter then
      local menu=getCanvas().Menu
      if visible(menu:FindFirstChild("Loja")) then
        control.stopTravel("Vendor reached") enable(false) show("Shop open. Review your order.") return true
      elseif os.clock()-t.atCounter>8 then
        enable(false) show("Check the shop counter") return true
      elseif not chestBlocked() then return true end
    end
    if t and control.campStep(t) then return true end
    if not t or chestBlocked() then return false end
    if chestBusy or os.clock()<t.at then return true end
    local char,token=LP.Character,epoch
    local function allowed()
      return alive and enabled and token==epoch and t==control.travel and char and char==LP.Character and not UIS:GetFocusedTextBox()
    end
    if not allowed() then return true end
    questBusy=true
    task.spawn(function()
      local ok,msg=pcall(nurseTrip,allowed,function(note) if allowed() then show(note) end end,control.travelWalk)
      questBusy=false
      if not allowed() then return end
      t.at=os.clock()+.45
      if t.edge and msg~="Interrupted" then
        matchup.history:event("zone_route",{zoneSchema=1,edge=t.edge,goal=t.goal,result=ok and msg or "error",tries=t.fail+1})
      end
      if not ok then log("Route error: "..tostring(msg)) control.stopTravel("Travel stopped / route error")
      elseif t.survey and msg~="Interrupted" then
        local a=t.survey
        if msg=="entered" then
          a.done[t.edge]=true a.count=a.count+1
          t.goal=nil t.fail=0 t.at=os.clock()+.85
        elseif msg=="Nurse unconfirmed" or msg=="No reachable nurses left" or msg=="No more round trips" or msg=="Repeated route" or not t.edge then
          control.stopTravel("Mapping / "..tostring(msg))
        else
          t.fail=t.fail+1
          if t.fail>=2 then
            log("Mapping skipped "..t.edge.." / "..tostring(msg))
            a.skip[t.edge]=true t.goal=nil t.fail=0
          end
          t.at=os.clock()+1
        end
      elseif msg=="transferred" and t.transfer then
        t.goal=t.transfer t.transfer=nil t.title=t.transferTitle or t.hunt and t.hunt.title or "Itachi"
        t.fail=0 t.edge=nil t.at=os.clock()+1
        control.travelDetail.Text="To "..t.title
        log("Center transfer confirmed / continuing to "..t.title)
      elseif t.transfer and msg and (t.paid or msg:find("^Check ")) then
        control.stopTravel(msg) log(msg)
        if t.hunt or t.farmSpot then enable(false) show(msg) end
      elseif msg=="arrived" then
        local target=t.hunt
        t.hunt=nil
        control.stopTravel("Arrived in "..t.title)
        if t.returnLane then
          control.returning=nil control.lane=t.returnLane control.stalls=0
          log("Back on saved grass / "..t.goal)
        end
        if t.nearest then
          enable(false) show("Arrived in "..t.title)
          if t.inspect then control.requestOrganize(t.inspect,t.resume) end
        end
        if t.farmSpot then
          control.setFarm(true)
          control.farmSpot=t.farmSpot
          show("Farming "..t.farmSpot.label)
        elseif target and control.collection.active and control.collection.ready then
          control.hunt=nil
          control.setFarm(true,true) control.hunt=target control.refreshDex(true)
        elseif target then
          control.stopHunt() enable(false) show("Refresh Caught before hunting")
        end
        if t.raid and control.raidTarget.name==t.raid then control.setRift(true) end
      elseif msg=="Shunpo crossed" then
        t.fail=0 t.at=os.clock()+1.5
      elseif msg=="entered" then
        t.steps=t.steps+1 t.fail=0 t.edge=nil t.campAttempts=nil t.campAt=nil
        if t.steps>80 then
          local hunt=t.hunt
          control.stopTravel("Travel stopped / route loop")
          if hunt then
            local skip=t.huntSkip or {}
            skip[hunt.id.."/"..hunt.area]=true
            control.beginHunt(true,skip)
          end
        end
      elseif msg~="Interrupted" then
        t.fail=t.fail+1
        if t.fail==2 and t.edge then
          t.skip[t.edge]=true
          if t.hunt then control.huntBlocks[t.edge]=true end
        end
        if t.fail>=4 or msg=="No open route" or msg=="No safe grass route" then
          if t.farmSpot then
            control.stopTravel("Farm blocked / "..tostring(msg))
            enable(false) show("Farm blocked / "..tostring(msg))
          elseif t.hunt then
            local skipped=t.huntSkip or {}
            skipped[t.hunt.id.."/"..t.hunt.area]=true
            -- Recompute from the actual position. Other areas behind this edge
            -- may still be reachable through a different entrance or Center.
            if t.edge then control.huntBlocks[t.edge]=true end
            control.stopTravel("Hunt route blocked / "..t.title)
            control.beginHunt(true,skipped)
          elseif t.vendor then enable(false) show("Shop route blocked. Try a closer Center.")
          elseif t.returnLane or t.healLane then enable(false) show("Farm return blocked / "..tostring(msg))
          else control.stopTravel("Travel stopped / "..tostring(msg)) end
        else show("Rechecking route") t.at=os.clock()+1 end
      end
    end)
    return true
  end
end
control.farmButton=button(body,"Farm",188,340,166,32,"Auto Farm: Off  [F6]",rail)
function control.setFarm(on,forDex)
  if control.travel and (control.travel.returnLane or control.travel.healLane) then control.stopTravel() end
  if control.hunt then control.stopHunt() end
  if on and not forDex and control.collection and control.collection.active then
    control.collection.active=false control.beforeHunt=nil
    control.paintCatch()
  end
  if not on and control.ev then control.ev=nil control.paintEV() end
  if on and control.travel then control.stopTravel() end
  if on and control.rift then control.setRift(false) end
  control.stalls,control.retryAt=0,0
  control.emptyWalk=0
  control.farmSpot=nil
  control.farm=on
  control.lane=nil control.returning=nil
  control.farmButton.Text=on and "Auto Farm: On  [F6]" or "Auto Farm: Off  [F6]"
  control.farmButton.TextColor3=on and mint or ink
  if on then
    if questOn then setQuest(false) end
    if enabled then show("Finding a wild encounter lane") end
  end
  log(on and "Farm: wild encounters only" or "Farm off")
end
-- Keep the ordinary farm destination independent of collection progress.
function control.farmAreas()
  local maps=require(game.ReplicatedStorage.AventuraAnime.MapData)
  control.huntCache=control.huntCache or control.huntIndex(maps,Data.Species)
  local routes,out={},{}
  for _,row in ipairs(control.zoneList(true)) do routes[row.id]=row end
  for _,z in ipairs(control.huntCache.zones) do
    local route=routes[z.id]
    if route and route.n and z.id~="hosu" and z.total>0 then
      local label=route.title..(z.area=="0" and "" or " / "..z.area)
      table.insert(out,{id=z.id,area=z.area,title=route.title,label=label,n=route.n,via=route.via,
        low=z.low,high=z.high,key=z.id.."/"..z.area})
    end
  end
  table.sort(out,function(a,b)
    if a.high~=b.high then return (a.high or 0)>(b.high or 0) end
    if a.n~=b.n then return a.n<b.n end
    return a.label<b.label
  end)
  return out
end
function control.toggleFarm()
  if control.travel and control.travel.farmSpot then
    control.stopTravel("Farm travel cancelled") return
  end
  if control.farm or not control.farmPick then control.setFarm(not control.farm) return end
  if control.capture or control.sorting or control.ev or control.purchaseHold or matchup.history.active or chestBlocked() then
    show("Finish the current activity first") return
  end
  local ok,areas=pcall(control.farmAreas)
  local spot
  if ok then
    for _,v in ipairs(areas) do if v.key==control.farmPick.key then spot=v break end end
  end
  if not spot then show("Farm route unavailable. Choose an area.") return end
  if spot.via and not control.farmPick.via then show("Route now costs 5,000. Reselect area.") return end
  if control.hunt then control.stopHunt() end
  control.collection.active=false control.beforeHunt=nil control.paintCatch()
  control.startTravel({id=spot.id,title=spot.label,n=spot.n,via=spot.via,farmSpot=spot})
  control.travel.farmSpot=spot
  control.farmButton.Text="Cancel trip  [F6]"
  control.farmButton.TextColor3=mint
end
control.farmButton.MouseButton1Click:Connect(control.toggleFarm)

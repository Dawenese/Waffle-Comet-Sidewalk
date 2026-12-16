-- Manual PC organizer. Work only with storage cells in Move mode.
function control.boxPlan(slots)
  local sorted,current,moves={},{},{}
  for i,v in pairs(slots) do
    sorted[#sorted+1]=v current[i]=v
  end
  table.sort(sorted,function(a,b)
    if a.group~=b.group then return a.group<b.group end
    return a.index<b.index
  end)
  for i,item in ipairs(sorted) do
    if current[i]~=item then
      local j=item.index
      if current[j]~=item then for pos,v in pairs(current) do if v==item then j=pos break end end end
      assert(j>i and current[j]==item)
      moves[#moves+1]={from=j,to=i,src=item.image,dst=current[i] and current[i].image}
      current[j],current[i]=current[i],current[j]
    end
  end
  return moves
end
function control.pcTools(valid)
  local m=getCanvas().Menu
  local pc=m:FindFirstChild("BoxPC")
  assert(visible(pc),"Open the Center PC first")
  local function get(id) return pc:FindFirstChild(id,true) end
  local function check()
    assert(valid() and not control.purchaseHold and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen,"Cancelled")
  end
  local function tap(b,delay)
    check()
    assert(b and ready(b) and (b:IsDescendantOf(pc) or b:IsDescendantOf(m.Resumo)),"PC control unavailable")
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5
    assert(control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear","PC control covered")
    xy=xy+GuiService:GetGuiInset()
    assert(control.movePointer(xy.X,xy.Y,b))
    task.wait(.06) check()
    assert(ready(b),"PC changed")
    assert(not control.pointerBusy(),"Pointer busy")
    VIM:SendMouseButtonEvent(xy.X,xy.Y,0,true,game,0)
    task.wait(.07) VIM:SendMouseButtonEvent(xy.X,xy.Y,0,false,game,0) task.wait(delay or .32) check()
  end
  local function back()
    check() VIM:SendKeyEvent(true,Enum.KeyCode.X,false,game) task.wait(.07) VIM:SendKeyEvent(false,Enum.KeyCode.X,false,game) task.wait(.35) check()
  end
  local function page()
    local title=letters(get("NomeBox"))
    local digit=tonumber(title:match("^14:67,179:67,296:67,(%d+):67$"))
    local n=digit and (digit==348 and 1 or (digit-331)/13)
    assert(n and n>=1 and n<=8 and n%1==0 and not visible(get("Desbloquear")),"Open a numbered unlocked Box")
    return n
  end
  local function go(n)
    check()
    assert(n>=1 and n<=8)
    for step=1,8 do
      local i=page()
      if i==n then return end
      tap(get(i<n and "SetaDir" or "SetaEsq"),.24)
    end
    error("Box navigation failed")
  end
  local function holding()
    local f=get("Modo").Parent
    for _,v in ipairs(f:GetChildren()) do
      if v.Name=="TextoPixel" and visible(v) then
        local sig=letters(v)
        if sig:find("^175:0,409:0,300:0,332:0,300:0") then return true end
        if sig:find("^25:0,332:0,285:0,440:0") then return false end
      end
    end
    error("Unrecognized Box prompt")
  end
  local function slot(i)
    assert(page()==math.ceil(i/30) and letters(get("Modo"))=="95:0,111:0,167:0,33:0","Use Box Move mode")
    local b=get("Espaco"..i)
    assert(ready(b) and b:FindFirstAncestor("Grade"),"Invalid Box slot")
    local icon=b:FindFirstChild("Criatura",true)
    return b,icon and (icon.Image..":"..tostring(icon.ImageRectOffset))
  end
  local function identify()
    for _,v in ipairs(get("Detalhe"):GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Conteudo" then
        local species=matchup.dex[battleName(letters(v))] or matchup.speciesLabel(v)
        if species then return control.collectID(species) end
      end
    end
  end
  return get,tap,back,page,go,holding,slot,identify
end
function control.pcStats(id,get,tap,back)
  local function find(root,name,parent)
    for _,v in ipairs(root:GetDescendants()) do
      if v:IsA("GuiButton") and v.Parent.Name==parent and visible(v) and battleName(letters(v))==name then return v end
    end
  end
  tap(get("Detalhe"):FindFirstChild("Resumo",true),.5)
  local board=getCanvas().Menu.Resumo.Prancha
  local data=board.Conteudo
  tap(find(data,"stats","Conteudo"))
  if not find(data,"basic","Aba") then tap(find(data,"advanced","Aba")) end
  assert(find(data,"basic","Aba"),"Advanced unavailable")
  local matched=false
  for _,v in ipairs(board:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Cartao" then
      local s=matchup.dex[battleName(letters(v))] or matchup.speciesLabel(v)
      if control.collectID(s)==id then matched=true end
    end
  end
  assert(matched,"Check Summary identity")
  local aba=data.Aba
  local rows={}
  for _,v in ipairs(aba:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) and v.Parent.Parent==aba and v.Parent.Name=="TextoPixel" then
      local offset=v.AbsolutePosition-aba.AbsolutePosition
      local x,y=offset.X/aba.AbsoluteSize.X,offset.Y/aba.AbsoluteSize.Y
      if x>.64 and x<.75 and y>.17 and y<.73 then
        table.insert(rows,{y=y,n=tonumber(word(v,digits))})
      end
    end
  end
  assert(#rows==6,"Expected six IVs, found "..#rows)
  table.sort(rows,function(a,b) return a.y<b.y end)
  local r={foe=id,mode="box",iv={},ivCount=6,maxIVs=0}
  for i,k in ipairs({"hp","atk","def","spa","spd","spe"}) do
    local n=rows[i].n
    assert(n and n>=0 and n<=31 and (i==1 or rows[i].y-rows[i-1].y>.04),"Invalid IV")
    r.iv[k]=n
    if n==31 then r.maxIVs=r.maxIVs+1 end
  end
  r.perfectIV=r.maxIVs==6
  back()
  assert(not visible(getCanvas().Menu:FindFirstChild("Resumo")),"Close Summary")
  return r
end
function control.organizePC(valid,inspect,resume)
  matchup.indexDex()
  local get,tap,back,page,go,holding,slot,identify=control.pcTools(valid)
  local original=page()
  assert(not holding(),"Cancel the current selection first")
  local items={}
  local best,count=nil,0
  for n=1,8 do
    show("Reading Box "..n.." of 8")
    go(n)
    for i=n*30-29,n*30 do
      local b,image=slot(i)
      if image then
        assert(not holding())
        tap(b)
        assert(holding(),"Check Box selection")
        local id=identify()
        if not id then back() error("Unknown species at "..i..". No moves made") end
        items[i]={index=i,group=id,image=image}
        count=count+1
        if inspect==true or inspect==id then
          local r=control.pcStats(id,get,tap,back)
          r.slot=i
          matchup.history:event("box_iv",r)
          log("Box "..n.." / "..id.." / "..r.maxIVs.." perfect IVs")
          if not best or r.maxIVs>best.maxIVs then best=r end
        end
        if holding() then back() end
        assert(not holding())
      end
    end
  end
  if inspect then
    go(original)
    assert(best,"No matching hero in storage")
    control.showIV(best,true)
    if resume and not best.perfectIV and count<240 then
      back()
      assert(not visible(getCanvas().Menu:FindFirstChild("BoxPC")),"Close PC first")
    end
    return best.foe.." / "..best.maxIVs.." of 6 perfect IVs"..(count==240 and " / Box full" or ""),not best.perfectIV and count<240
  end
  local moves=control.boxPlan(items)
  for n,m in ipairs(moves) do
    show("Organizing "..n.." / "..#moves)
    go(math.ceil(m.from/30))
    local a,image=slot(m.from)
    assert(not holding() and image==m.src,"Source changed")
    tap(a)
    assert(holding(),"Source not selected")
    go(math.ceil(m.to/30))
    local b,target=slot(m.to)
    assert(holding() and target==m.dst,"Destination changed")
    tap(b,.65)
    assert(not holding() and select(2,slot(m.to))==m.src,"Check destination")
    go(math.ceil(m.from/30))
    assert(select(2,slot(m.from))==m.dst,"Check source")
  end
  go(original)
  return #moves
end
function control.requestOrganize(inspect,resume)
  if enabled or control.sorting or control.moving or questBusy or busy then show("Pause first and open the PC") return end
  local token=epoch
  control.sorting=true
  task.spawn(function()
    task.wait(.4)
    local was=frame.Visible
    frame.Visible=false
    local ok,n,again=pcall(control.organizePC,function() return alive and not enabled and epoch==token and control.sorting end,inspect,resume)
    control.sorting=nil
    if not alive then return end
    frame.Visible=was
    local msg=ok and (inspect and n or ("Boxes organized / "..n.." moves")) or ("PC stopped / "..tostring(n):sub(-70))
    show(msg) log(msg)
    if ok and again and resume and epoch==token and control.targetPick==inspect and resume==control.areaPick then
      control.beginHunt(false)
    end
  end)
end
-- Exclude NPCs, signs, trainer sightlines, story triggers, doors and exits.
function control.findLane(md,x,z,wantedArea)
  local w=md.w
  local ban={}
  if type(md.grass)~="string" or #md.grass~=w*md.h then return end
  for _,group in ipairs({"npcs","triggers","exits","warps","signs"}) do
    for _,v in ipairs(md[group] or {}) do ban[v.y*w+v.x+1]=true end
  end
  local function open(i,j)
    local k=j*w+i+1
    return i>=0 and i<w and j>=0 and j<md.h and not ban[k] and md.solid:sub(k,k)=="0"
  end
  -- Keep a tile away from NPCs even when their marked sightline faces elsewhere.
  local nearby={}
  for _,npc in ipairs(md.npcs or {}) do
    for _,delta in ipairs({1,-1,w,-w}) do nearby[npc.y*w+npc.x+1+delta]=true end
  end
  local function wild(i,j)
    if not open(i,j) then return false end
    local k=j*w+i+1
    if nearby[k] or md.grass:sub(k,k)~="1" then return false end
    local area=(md.zones or ""):sub(k,k)
    if wantedArea and (area=="" and "0" or area)~=wantedArea then return false end
    if area~="" and area~="0" then return md.tables and md.tables[area]~=nil end
    return #(md.encounters or {})>0
  end
  if not wild(x,z) then return end
  local function strip(vertical)
    local i=vertical and z or x
    local function safe(v)
      if vertical then return wild(x,v) end
      return wild(v,z)
    end
    local left,right=i,i
    while i-left<4 and safe(left-1) do left=left-1 end
    while right-i<4 and safe(right+1) do right=right+1 end
    if left==right then return end
    return {vertical=vertical,left=left,right=right,row=vertical and x or z,goal=i==left and right or left}
  end
  return strip(false) or strip(true)
end
-- Build a local encounter index. A distinct encounter table is a separate farm area.
function control.huntIndex(maps,species)
  local index={zones={},byId={}}
  for id,sp in pairs(species) do index.byId[id]={id=id,name=sp.name or id,locations={}} end
  for zone,md in pairs(maps) do
    if type(md)=="table" and type(md.grass)=="string" and md.grass:find("1",1,true) and md.w and md.h and md.solid then
      local areas={}
      for k=1,#md.grass do
        if md.grass:sub(k,k)=="1" then
          local a=(md.zones or ""):sub(k,k)
          if a=="" then a="0" end
          if areas[a]==nil then
            local entries=a=="0" and md.encounters or (md.tables or {})[a]
            local row={id=zone,area=a,title=md.title or zone,weights={},total=0}
            for _,e in ipairs(entries or {}) do
              local weight=tonumber(e.w) or 0
              if weight>0 and index.byId[e.species] then
                row.weights[e.species]=(row.weights[e.species] or 0)+weight
                row.total=row.total+weight
              end
            end
            for id in pairs(row.weights) do
              local item=index.byId[id]
              item.sighting=item.sighting or row.title
            end
            areas[a]=row
          end
          local row=areas[a]
          if row.total>0 and not row.lane then
            local x,z=(k-1)%md.w,math.floor((k-1)/md.w)
            if control.findLane(md,x,z,a) then
              row.lane=true
              table.insert(index.zones,row)
              for id in pairs(row.weights) do table.insert(index.byId[id].locations,row) end
            end
          end
        end
      end
    end
  end
  return index
end
function control.huntRank(index,owned,dist,skip)
  local best,list=nil,{}
  for _,z in ipairs(index.zones) do
    z.n=dist[z.id]
    local missing=0
    for id,n in pairs(z.weights) do if not owned[id] then missing=missing+n end end
    z.chance=missing/z.total
    z.score=z.n and z.chance/(1+.08*z.n) or 0
    if z.score>0 and not (skip and skip[z.id.."/"..z.area]) and
      (not best or z.score>best.score or (z.score==best.score and z.id..z.area<best.id..best.area)) then best=z end
  end
  for id,item in pairs(index.byId) do
    if not owned[id] then
      local spot
      for _,z in ipairs(item.locations) do
        local rate=z.weights[id]/z.total
        if not spot or (z.n and not spot.n) or ((z.n~=nil)==(spot.n~=nil) and rate>spot.rate) then
          spot={title=z.title,n=z.n,rate=rate,area=z.area}
        end
      end
      table.insert(list,{name=item.name,id=id,spot=spot,sighting=item.sighting})
    end
  end
  table.sort(list,function(a,b) return a.name<b.name or (a.name==b.name and a.id<b.id) end)
  return best,list
end
function control.huntData(skip)
  local a=game.ReplicatedStorage.AventuraAnime
  local maps=require(a.MapData)
  control.huntCache=control.huntCache or control.huntIndex(maps,Data.Species)
  local dist={}
  for _,row in ipairs(control.zoneList()) do dist[row.id]=row.n end
  return control.huntRank(control.huntCache,control.collection.owned,dist,skip)
end
function control.huntWalk(t,md,x,z,plan,walk,tile,allowed)
  local area=t.hunt.area
  local choices={}
  for i=1,#md.grass do
    if md.grass:sub(i,i)=="1" then
      local a=(md.zones or ""):sub(i,i)
      if a==area or (area=="0" and a=="") then
        local u,v=(i-1)%md.w,math.floor((i-1)/md.w)
        choices[#choices+1]={x=u,z=v,d=math.abs(u-x)+math.abs(v-z)}
      end
    end
  end
  table.sort(choices,function(a,b) return a.d<b.d end)
  for i,p in ipairs(choices) do
    if i%12==0 then task.wait() end
    if not allowed() or chestBlocked() then return "Interrupted" end
    if control.findLane(md,p.x,p.z,area) and plan(md,x,z,p.x,p.z,{}) then
      local ok,why=walk(t.goal,tile(t.goal,p.x,p.z))
      return ok and "arrived" or why or "Path blocked"
    end
  end
  return "No safe grass route"
end
function control.onCaught(cap)
  local b=control.batch
  if not b or (b.target and b.target~=cap.unique) or not control.hunt or not control.farm or cap.zone~=control.hunt.id then return end
  local row={species=cap.unique,level=cap.level,rare=cap.rare,orb=cap.orb,zone=cap.zone,throws=cap.throws}
  table.insert(b.catches,row)
  row.sequence=#b.catches
  matchup.history:event("collection_catch",row)
  log(("Box batch %d/%d / %s"):format(#b.catches,b.limit,cap.unique))
end
function control.stopHunt()
  control.hunt=nil
  if control.batch then control.lastBatch=control.batch control.batch=nil end
  if control.beforeHunt~=nil then
    control.collection.active=control.beforeHunt control.beforeHunt=nil
    control.paintCatch()
  end
  if control.refreshDex then control.refreshDex(false) end
end
function control.beginHunt(auto,skipped)
  local u=control.collection
  if not u.ready then show("Sync Dex > Entries > Caught first") return end
  if control.sorting or control.capture or matchup.history.active or control.rift or control.ev or control.moving or questBusy or chestBusy or control.purchaseHold or chestBlocked() then
    show("Wait for idle or stop the active mode") return
  end
  local ok,spot=pcall(control.huntData,skipped)
  if ok and control.areaPick then
    spot=control.areaPick
    if not spot.n or skipped then enable(false) show("Selected area route blocked") return end
    if spot.chance==0 and not control.targetPick and not control.batchLimit then show("All species here already caught") return end
  end
  if not ok or not spot then
    if auto then control.setFarm(false) enable(false) end
    show(ok and "No reachable missing grass species" or "Map unavailable") return
  end
  control.startTravel({id=spot.id,title=spot.title,n=spot.n,hunt=true})
  control.beforeHunt=u.active
  u.active=true control.paintCatch()
  control.hunt=spot control.travel.hunt=spot control.travel.huntSkip=skipped
  if control.areaPick and (control.batchLimit or control.targetPick) then
    control.batch={limit=control.batchLimit or 1,target=control.targetPick,catches={}}
    control.batchLimit=nil
  end
  log(("Hunt %s / area %s / %.1f%% missing"):format(spot.title,spot.area,spot.chance*100))
  control.refreshDex(false)
end
function control.huntComplete()
  local target=control.hunt
  if control.batch then return #control.batch.catches>=control.batch.limit end
  if not target or not control.farm or not control.collection.active or not control.collection.ready then return false end
  for id in pairs(target.weights) do if not control.collection.owned[id] then return false end end
  return true
end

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
function control.stopHunt()
  control.hunt=nil
  if control.beforeHunt~=nil then
    control.collection.active=control.beforeHunt control.beforeHunt=nil
    control.paintCatch()
  end
  if control.refreshDex then control.refreshDex(false) end
end
function control.beginHunt(auto,skipped)
  local u=control.collection
  if not u.ready then show("Sync Dex > Entries > Caught first") return end
  if control.capture or matchup.history.active or control.rift or control.ev or control.moving or questBusy or chestBusy or control.purchaseHold or chestBlocked() then
    show("Wait for idle or stop the active mode") return
  end
  local ok,spot=pcall(control.huntData,skipped)
  if not ok or not spot then
    if auto then control.setFarm(false) enable(false) end
    show(ok and "No reachable missing grass species" or "Map unavailable") return
  end
  control.startTravel({id=spot.id,title=spot.title,n=spot.n,hunt=true})
  control.beforeHunt=u.active
  u.active=true control.paintCatch()
  control.hunt=spot control.travel.hunt=spot control.travel.huntSkip=skipped
  log(("Hunt %s / area %s / %.1f%% missing"):format(spot.title,spot.area,spot.chance*100))
  control.refreshDex(false)
end
function control.huntComplete()
  local target=control.hunt
  if not target or not control.farm or not control.collection.active or not control.collection.ready then return false end
  for id in pairs(target.weights) do if not control.collection.owned[id] then return false end end
  return true
end

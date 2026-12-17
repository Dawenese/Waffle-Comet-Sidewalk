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
function control.boxIconID(image)
  if type(image)~="string" or not Data.Species then return end
  if not control.boxAtlas then
    local icons={}
    for id,s in pairs(Data.Species) do
      local sources={[plain(id)]=true}
      for form in pairs(s.forms or {}) do sources[plain(tostring(form):match("^[^_]+") or "")]=true end
      for key in pairs(sources) do
        if key~="" then
          if icons[key] and icons[key]~=id then icons[key]=false
          elseif icons[key]==nil then icons[key]=id end
        end
      end
    end
    local index={}
    pcall(function()
      for _,mod in ipairs(game.ReplicatedStorage.AventuraAnime.Sprites:GetChildren()) do
        local id=icons[plain(mod.Name)]
        if id and mod:IsA("ModuleScript") then
          local ok,a=pcall(require,mod)
          if ok and type(a)=="table" then
            for stage,entry in pairs(a.stages or {}) do
              if stage==a.base or (Data.Species[id].forms or {})[stage] then
                for _,side in pairs(entry.sides or {}) do
                  local rect=side.icon
                  if rect then
                    local sig=tostring(side.image or a.image)..":"..rect[1]..", "..rect[2]
                    if index[sig]==nil then index[sig]=id elseif index[sig]~=id then index[sig]=false end
                  end
                end
              end
            end
          end
        end
      end
    end)
    control.boxAtlas=index
  end
  if control.boxAtlas[image] then return control.boxAtlas[image] end
  if not Data.Species.swamp_demon then return end
  if image:match("^rbxassetid://85241110043737:10,%s*3$") then return "swamp_demon" end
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
    local summary=b.Name=="Resumo" and b:IsDescendantOf(get("Detalhe"))
    if not summary and control.buttonAction(b) then task.wait(delay or .32) check() return end
    assert(summary or control.focused(),"PC button needs Roblox focus")
    local input=summary and game:GetService("VirtualInputManager") or VIM
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5
    assert(control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear","PC control covered")
    xy=xy+GuiService:GetGuiInset()
    assert(control.movePointer(xy.X,xy.Y,b))
    task.wait(.06) check()
    assert(ready(b),"PC changed")
    assert(not control.pointerBusy(),"Pointer busy")
    input:SendMouseButtonEvent(xy.X,xy.Y,0,true,game,0)
    task.wait(.07) input:SendMouseButtonEvent(xy.X,xy.Y,0,false,game,0) task.wait(delay or .32) check()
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
  local function identify(image)
    local byIcon=control.boxIconID(image)
    for _,v in ipairs(get("Detalhe"):GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Conteudo" then
        local species=matchup.dex[battleName(letters(v))] or matchup.speciesLabel(v)
        local id=control.collectID(species)
        if id then
          if byIcon and id~=byIcon then return nil end
          return id
        end
      end
    end
    return byIcon
  end
  return get,tap,back,page,go,holding,slot,identify
end
function control.pcStats(id,get,tap,back,icon)
  local function find(root,name,parent)
    for _,v in ipairs(root:GetDescendants()) do
      if v:IsA("GuiButton") and v.Parent.Name==parent and visible(v) and battleName(letters(v))==name then return v end
    end
  end
  tap(get("Detalhe"):FindFirstChild("Resumo",true),.5)
  local summary=getCanvas().Menu:WaitForChild("Resumo",2)
  assert(summary and visible(summary),"Summary did not open")
  local board=summary:WaitForChild("Prancha",2)
  assert(board,"Summary panel missing")
  local data=board.Conteudo
  tap(find(data,"stats","Conteudo"))
  if not find(data,"basic","Aba") then tap(find(data,"advanced","Aba")) end
  assert(find(data,"basic","Aba"),"Advanced unavailable")
  local matched=false
  for _,v in ipairs(board:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Cartao" then
      local s=matchup.dex[battleName(letters(v))] or matchup.speciesLabel(v)
      if control.collectID(s)==id then matched=true end
    elseif v:IsA("ImageLabel") and visible(v) and v.ImageRectOffset and v:FindFirstAncestor("Cartao") then
      if control.boxIconID(v.Image..":"..tostring(v.ImageRectOffset))==id then matched=true end
      if icon and control.boxIconID(icon)==id and v.Image==icon:match("^(rbxassetid://%d+):") then matched=true end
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
  local best,count,skipped=nil,0,0
  for n=1,8 do
    show("Reading Box "..n.." of 8")
    go(n)
    for i=n*30-29,n*30 do
      local b,image=slot(i)
      if image then
        assert(not holding())
        tap(b)
        assert(holding(),"Check Box selection")
        local id=identify(image)
        if not id and inspect~=true then back() error("Unknown species at "..i..". No moves made") end
        count=count+1
        if not id then
          skipped=skipped+1
          log("Box IV scan / unidentified slot "..i)
          matchup.history:event("box_unidentified",{slot=i,box=n})
        else
          items[i]={index=i,group=id,image=image}
        end
        if id and (inspect==true or inspect==id) then
          show("Box "..n.." / Slot "..((i-1)%30+1).." / "..id)
          if holding() then back() end
          assert(not holding(),"Cancel the selection before Summary")
          local r=control.pcStats(id,get,tap,back,image)
          r.slot=i
          r.totalIV=0
          for _,value in pairs(r.iv) do r.totalIV=r.totalIV+value end
          matchup.history:event("box_iv",r)
          log("Box "..n.." / "..id.." / "..r.maxIVs.." perfect IVs")
          if not best or r.maxIVs>best.maxIVs or (r.maxIVs==best.maxIVs and r.totalIV>best.totalIV) then best=r end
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
    return best.foe.." / "..best.maxIVs.."/6 perfect / "..best.totalIV.."/186 / B"..math.ceil(best.slot/30).." #"..((best.slot-1)%30+1)..(skipped>0 and (" / "..skipped.." unidentified") or "")..(count==240 and " / Box full" or ""),not best.perfectIV and count<240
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
    local msg=ok and (inspect and n or ("Boxes organized / "..n.." moves")) or ("PC / "..(tostring(n):match(":%d+: (.+)$") or tostring(n)):sub(1,48))
    show(msg) log(msg)
    if ok and again and resume and epoch==token and control.targetPick==inspect and resume==control.areaPick then
      control.beginHunt(false)
    end
  end)
end
-- Exclude NPCs, signs, trainer sightlines, story triggers, doors and exits.
-- Cave metadata can include story-only street encounters. Hosu yielded no wild
-- battles during 37 minutes of patrol. Keep manual selection available.
function control.wildTile(md,i)
  if (md.grass or ""):sub(i,i)=="1" then return true end
  if not md.cave or (md.grass or ""):find("1",1,true) or md.solid:sub(i,i)~="0" then return false end
  local area=(md.zones or ""):sub(i,i)
  if area=="" then return #(md.encounters or {})>0 end
  return area~="0" and md.tables and md.tables[area]~=nil
end
control.sources={
  broly="Alpha / Forest Depths",grimmjow="Alpha / Forest of Menos",hanami="Alpha / Witches' Forest",
  luffy="Research 74 / East Mangrove",naruto="Research 82 / Wisteria Forest",goku="Research 92 / Route 05",
  gojo_shinjuku="Store / paid",sukuna_heian="Store / paid",monet="Holiday bundle",
  -- Wiki leads are display-only. Never use these as wild encounter or ownership evidence.
  michikatsu="Wiki / Arc 5 fossil quest",yoriichi="Wiki / Arc 5 fossil quest",kizaru="Boss / reward unknown",
  rimuru="Wiki / Dagoba gift or Mayuri trade",tomioka="Wiki / Arc 5 story gift Lv70",
  enel="Wiki / Hashira raid after Shinobu"
}
control.unmapped={}
for id in ("allmight android18 aoitodo doflamingo garou jinbe kaido mahoraga mikasa garp ace toshiro choso tokoyami gloxinia gotenks nelliel uraume roblucci juvia gajeel shino page_one frost mimosa"):gmatch("%S+") do
  control.unmapped[id]=true
  control.sources[id]="Wiki pending / watching wild battles"
end
function control.learnWild(v)
  if v.mode~="wild" or v.placeVersion~=game.PlaceVersion or not control.unmapped[v.species]
    or type(v.zone)~="string" or type(v.area)~="string" or v.zone=="hosu" then return end
  local k=v.zone.."/"..v.area
  control.seenWild=control.seenWild or {}
  control.seenWild[k]=control.seenWild[k] or {}
  if control.seenWild[k][v.species] then return end
  control.seenWild[k][v.species]=true
  control.huntCache=nil
  return true
end
function control.bonusWild(zone,area,add)
  for id in pairs(control.seenWild and control.seenWild[zone.."/"..area] or {}) do add(id,"Observed") end
  local fixed={menos_fundo="broly",menos_2="grimmjow",bosque_bruxas="hanami"}
  local research={sab_mangue="luffy",route02="naruto",route05="goku"}
  if fixed[zone] then add(fixed[zone],"Alpha") end
  local starter=research[zone]
  if starter and control.unlocks and control.unlocks[starter] then add(starter,"Research") end
end
function control.findLane(md,x,z,wantedArea)
  local w=md.w
  local ban={}
  if not md.cave and (type(md.grass)~="string" or #md.grass~=w*md.h) then return end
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
    if nearby[k] or not control.wildTile(md,k) then return false end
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
  local index={zones={},byId={},localAreas={}}
  local numbered=false
  for _,sp in pairs(species) do if sp.dexNo then numbered=true break end end
  for id,sp in pairs(species) do
    if sp.dexNo or not numbered then
      index.byId[id]={id=id,name=sp.name or id,locations={},source=control.sources[id]}
    end
  end
  for zone,md in pairs(maps) do
    if type(md)=="table" and md.w and md.h and md.solid and (md.cave or (md.grass or ""):find("1",1,true)) then
      local areas={}
      for k=1,md.w*md.h do
        if control.wildTile(md,k) then
          local a=(md.zones or ""):sub(k,k)
          if a=="" then a="0" end
          if not areas[a] then
            local entries=a=="0" and md.encounters or (md.tables or {})[a]
            local row={id=zone,area=a,title=md.title or zone,weights={},extra={},total=0}
            for _,e in ipairs(entries or {}) do
              local weight=tonumber(e.w) or 0
              if weight>0 and index.byId[e.species] then
                row.weights[e.species]=(row.weights[e.species] or 0)+weight
                row.total=row.total+weight
                if e.min and e.max then
                  row.low=math.min(row.low or e.min,e.min)
                  row.high=math.max(row.high or e.max,e.max)
                end
              end
            end
            local function add(id,method)
              if index.byId[id] and not row.weights[id] then
                row.weights[id]=0 row.extra[id]=method
              end
            end
            if a~="0" then
              for _,e in ipairs(md.encounters or {}) do
                if (e.w or 0)>0 then add(e.species,"Map") end
              end
            end
            control.bonusWild(zone,a,add)
            for id in pairs(row.weights) do
              local item=index.byId[id]
              item.sighting=item.sighting or row.title
            end
            areas[a]=row
            index.localAreas[zone]=index.localAreas[zone] or {}
            table.insert(index.localAreas[zone],row)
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
-- Include all known encounters in this map, even where no safe lane exists.
function control.huntLabel(z,owned,target)
  local names={}
  for id,weight in pairs(z.weights or {}) do
    if (target and target==id) or (not target and not owned[id]) then
      local sp=Data.Species and Data.Species[id]
      local name=sp and matchup.translate(sp.name) or id
      table.insert(names,{name=name,w=weight,method=z.extra and z.extra[id]})
    end
  end
  table.sort(names,function(a,b) return a.w>b.w or a.w==b.w and a.name<b.name end)
  local first=names[1]
  if not first then return "Area complete" end
  local hint=first.method or (z.total and z.total>0 and string.format("%.1f%% listed",100*first.w/z.total)) or ""
  return first.name..(#names>1 and ("  + "..(#names-1).." more") or "").."  /  "..hint
end
function control.dexHere(index,owned,zone)
  local rows,byId={},{}
  local total=0
  for _,z in ipairs(index and index.localAreas and index.localAreas[zone] or {}) do
    for id,w in pairs(z.weights) do
      local method=z.extra[id]
      local rate=z.total>0 and w/z.total or 0
      local prev=byId[id]
      if not prev then total=total+1 end
      if not prev or rate>prev.rate or (rate==prev.rate and z.area<prev.area) then
        local area=z.area~="0" and ("Area "..z.area.."   ") or ""
        local note=method=="Map" and "Map listing" or area..(method or string.format("%.1f%%",rate*100))
        byId[id]={id=id,name=index.byId[id].name,rate=rate,area=z.area,localNote=note}
      end
    end
  end
  for id,item in pairs(byId) do
    if not owned[id] then table.insert(rows,item) end
  end
  table.sort(rows,function(a,b) return a.name<b.name or a.name==b.name and a.id<b.id end)
  return rows,total
end
function control.currentDexMap()
  local a=game.ReplicatedStorage.AventuraAnime
  local maps,origins=require(a.MapData),require(a.Client.Overworld3D).ORIGIN
  local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
  if not root then return end
  for _,model in ipairs(workspace:GetChildren()) do
    local id=model.Name:match("^Mapa3D_(.+)")
    local md=id and maps[id]
    if md and origins[id] then
      local p=root.Position-origins[id]
      if p.X>=0 and p.Z>=0 and p.X<md.w*4 and p.Z<md.h*4 then
        local i=math.floor(p.Z/4)*md.w+math.floor(p.X/4)+1
        local area=(md.zones or ""):sub(i,i)
        return id,(id=="karakura_noite" and "Night Karakura" or md.title or id)..(area~="" and area~="0" and (" / "..area) or "")
      end
    end
  end
end
function control.huntRank(index,owned,dist,skip)
  local best,list=nil,{}
  for _,z in ipairs(index.zones) do
    local excluded=z.id=="hosu" or (skip and skip[z.id.."/"..z.area])
    z.n=not excluded and dist[z.id] or nil
    local missing=0
    z.bonus=false
    for id,n in pairs(z.weights) do
      if not owned[id] then
        missing=missing+n
        if n==0 then z.bonus=true end
      end
    end
    z.chance=missing/z.total
    z.score=z.n and (z.chance>0 and z.chance or z.bonus and .01 or 0)/(1+.08*z.n) or 0
    -- Night Karakura may be available only during the story. Finish its
    -- exclusive target before leaving for a higher-rate daytime species.
    if z.id=="karakura_noite" and z.n==0 and z.weights.kashimo and not owned.kashimo then z.score=2 end
    if z.score>0 and
      (not best or z.score>best.score or (z.score==best.score and z.id..z.area<best.id..best.area)) then best=z end
  end
  for id,item in pairs(index.byId) do
    if not owned[id] then
      local spot
      for _,z in ipairs(item.locations) do
        local rate=z.weights[id]/z.total
        if not spot or (z.n and not spot.n) or ((z.n~=nil)==(spot.n~=nil)
          and (rate>spot.rate or (rate==spot.rate and z.n and z.n<spot.n))) then
          spot={title=z.title,n=z.n,rate=rate,area=z.area,method=z.extra and z.extra[id]}
        end
      end
      if id=="kashimo" and spot and not spot.n then
        spot.title="Night Karakura (story)"
      end
      table.insert(list,{name=item.name,id=id,spot=spot,source=item.source,sighting=item.sighting})
    end
  end
  table.sort(list,function(a,b) return a.name<b.name or (a.name==b.name and a.id<b.id) end)
  return best,list
end
control.huntBlocks={}
function control.huntData(skip)
  local a=game.ReplicatedStorage.AventuraAnime
  local maps=require(a.MapData)
  control.huntCache=control.huntCache or control.huntIndex(maps,Data.Species)
  local dist,via={},{}
  for _,row in ipairs(control.zoneList()) do
    if row.n==0 then
      dist,via=control.huntRoutes(maps,require(a.Client.Overworld3D).ORIGIN,row.id,control.huntBlocks)
      break
    end
  end
  for _,z in ipairs(control.huntCache.zones) do z.via=via[z.id] end
  return control.huntRank(control.huntCache,control.collection.owned,dist,skip)
end
function control.huntWalk(t,md,x,z,plan,walk,tile,allowed)
  local area=(t.farmSpot or t.hunt).area
  local choices={}
  t.attemptedTiles=t.attemptedTiles or {}
  for i=1,md.w*md.h do
    if control.wildTile(md,i) then
      local a=(md.zones or ""):sub(i,i)
      if not t.attemptedTiles[i] and (a==area or (area=="0" and a=="")) then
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
      if not ok and why~="Interrupted" and allowed() and not chestBlocked() then
        t.attemptedTiles[p.z*md.w+p.x+1]=true
      end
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
  if control.hunt and control.dexDiag then control.dexDiag("hunt_stop") end
  control.hunt=nil
  if control.batch then control.lastBatch=control.batch control.batch=nil end
  if control.beforeHunt~=nil then
    control.collection.active=control.beforeHunt control.beforeHunt=nil
    control.paintCatch()
  end
  if control.refreshDex then control.refreshDex(false) end
end
-- Scan the current player's rewards and caught cards before selecting a route.
function control.readUnlocks(menu)
  local ids={["175:0,417:0,428:0,394:0,87:0,346:0,402:0,402:0,464:0"]="luffy",
    ["175:0,417:0,428:0,394:0,103:0,285:0,332:0,346:0,433:0,324:0"]="naruto",
    ["175:0,417:0,428:0,394:0,49:0,324:0,421:0,346:0"]="goku"}
  local result={}
  for _,row in ipairs(menu:GetDescendants()) do
    if row.Name:match("^Recompensa%d+$") and visible(row) then
      local id,open
      for _,layer in ipairs(row:GetDescendants()) do
        if layer.Name=="Miolo" and visible(layer) then
          local sig=letters(layer)
          id=ids[sig] or id
          if sig=="159:0,316:0,428:0,324:0,293:0,421:0,300:0,394:0" then open=true end
          if sig=="87:0,324:0,293:0,421:0,300:0,394:0" then open=false end
        end
      end
      if id then result[id]=open end
    end
  end
  if next(result) then control.unlocks=result control.huntCache=nil end
end
function control.syncAndHunt()
  if control.dexScanning then enable(false) return end
  if control.travel or control.farm or control.rift or control.sorting or control.moving or questBusy or chestBusy or control.capture or matchup.history.active or chestBlocked() then
    if control.dexDiag then control.dexDiag("sync_blocked","active mode, battle or menu") end
    show("Finish the battle or close game menus first") return
  end
  if not enabled then enable(true) end
  local token=epoch
  control.dexScanning=true
  if control.dexDiag then control.dexDiag("sync_start") end
  local function check()
    assert(alive and enabled and token==epoch and not control.purchaseHold and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen,"Scan interrupted")
  end
  local function scan()
    check()
    local menu=getCanvas().Menu
    local function key(k)
      check() local up=control.key(k) task.wait(.08) up() task.wait(.42) check()
    end
    local function tap(name)
      local b
      for i=1,16 do
        check() b=menu:FindFirstChild(name,true)
        if ready(b) then break end
        task.wait(.1)
      end
      assert(ready(b),"Missing "..name)
      local xy=b.AbsolutePosition+b.AbsoluteSize*.5
      local pt=xy+GuiService:GetGuiInset()
      control.movePointer(pt.X,pt.Y,b) task.wait(.08) check()
      assert(ready(b) and control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear","Check "..name)
      local up=control.mouse(pt.X,pt.Y,true,nil,b)
      task.wait(.08) up() task.wait(.65) check()
    end
    show("Reading Dex rewards")
    key(Enum.KeyCode.Tab) tap("Op_dex")
    if visible(menu:FindFirstChild("U5_recompensas",true)) then
      tap("U5_recompensas")
      control.readUnlocks(menu)
      key(Enum.KeyCode.X)
    end
    tap("U5_lista") tap("Filtro_caught")
    local u=control.collection
    u.total=nil u.ready=false
    local back=false
    for i=1,32 do
      local previous=u.scanned
      for attempt=1,5 do
        check()
        control.syncCaught(menu)
        if u.ready or u.scanned>previous then break end
        task.wait(.16)
      end
      if u.ready then break end
      show("Reading Caught "..u.scanned.."/"..(u.total or "?"))
      -- Under load the next button may skip a page. Sweep back from the
      -- final card instead of repeatedly clicking the disabled next arrow.
      if visible(menu:FindFirstChild("Entrada_1",true)) then back=false
      elseif u.total and visible(menu:FindFirstChild("Entrada_"..u.total,true)) then back=true end
      tap(back and "PagAnterior" or "PagSeguinte")
    end
    assert(u.ready,"Incomplete Caught pages")
    for i=1,4 do
      if not visible(menu:FindFirstChild("AnimonDex2")) and not visible(menu:FindFirstChild("U5_close",true)) and not visible(menu:FindFirstChild("Op_party",true)) then break end
      key(Enum.KeyCode.X)
    end
    assert(not chestBlocked(),"Close game menus")
  end
  task.spawn(function()
    task.wait(.35)
    local was=frame.Visible
    frame.Visible=false
    local ok,err=pcall(scan)
    control.dexScanning=nil
    if not alive then return end
    frame.Visible=was
    if epoch~=token or not enabled then return end
    if control.dexDiag then control.dexDiag(ok and "sync_ok" or "sync_failed",not ok and tostring(err):sub(-46) or nil) end
    if not ok then enable(false) show("Dex / "..tostring(err):sub(-46)) log(tostring(err)) return end
    local pick=control.areaPick
    if pick then
      control.huntData()
      for _,z in ipairs(control.huntCache.zones) do
        if z.id==pick.id and z.area==pick.area then control.areaPick=z break end
      end
    end
    control.beginHunt(false)
  end)
end
function control.beginHunt(auto,skipped)
  local u=control.collection
  if not u.ready then control.syncAndHunt() return end
  if control.sorting or control.capture or matchup.history.active or control.rift or control.ev or control.moving or questBusy or chestBusy or control.purchaseHold or chestBlocked() then
    show("Wait for idle or stop the active mode") return
  end
  if not auto then control.huntBlocks={} control.laneRetries={} end
  local ok,spot=pcall(control.huntData,skipped)
  if ok and control.areaPick then
    spot=control.areaPick
    if not spot.n or skipped then
      if control.dexDiag then control.dexDiag("unreachable",spot.id.."/"..spot.area) end
      enable(false) show("Selected area route blocked") return
    end
    if spot.chance==0 and not spot.bonus and not control.targetPick and not control.batchLimit then enable(false) show("Area complete. Choose another or IV hunt.") return end
  end
  if not ok or not spot then
    if auto then control.setFarm(false) end enable(false)
    if control.dexDiag then control.dexDiag("no_target",ok and "no reachable missing species" or "map unavailable") end
    show(ok and "No reachable missing wild species" or "Map unavailable") return
  end
  control.huntSkip=skipped or {}
  control.dryBattles=0
  control.startTravel({id=spot.id,title=spot.title,n=spot.n,hunt=true})
  if control.beforeHunt==nil then control.beforeHunt=u.active end
  u.active=true control.paintCatch()
  control.hunt=spot control.travel.hunt=spot control.travel.huntSkip=control.huntSkip
  for edge in pairs(control.huntBlocks) do control.travel.skip[edge]=true end
  if spot.via then
    control.travel.goal=spot.via.from control.travel.transfer=spot.id control.travel.portal=spot.via.to
    log("Hunt via "..spot.via.from.." to "..spot.via.to.." / 5,000 coins")
  end
  if control.areaPick and (control.batchLimit or control.targetPick) then
    control.batch={limit=control.batchLimit or 1,target=control.targetPick,catches={}}
    control.batchLimit=nil
  end
  if control.dexDiag then control.dexDiag("hunt_start") end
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

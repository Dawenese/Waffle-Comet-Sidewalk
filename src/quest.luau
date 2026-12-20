local function watchBattle()
    if os.clock()<watchAt then return false end
    watchAt=os.clock()+.35
    local c=getCanvas()
    local battle=c and c:FindFirstChild("Battle")
    if not battle then return false end
    if control.training() then inFight=false return false end
    if control.raid(battle) then inFight=false return false end
    if visible(battle:FindFirstChild("Batalha")) then
        inFight=true
    elseif inFight then
        if control.farm then control.retryAt=os.clock()+.85 control.stalls=0 end
        inFight=false
    end
    return false
end

-- Follow only a tracked destination or a physical quest marker.

local questAt,questSerial=0,0
local lastGoal,repeats,questNote=nil,0,"Tracking objective"
local questButton=button(body,"Quest",14,340,166,32,"Auto Quest: Off   [F7]",rail)
local function questReport(text)
  questNote=text
  if alive then show(text) log("Quest: "..text) end
end
local visits,approaches={},{}
local stage,recheck,errors=nil,0,0
local function setQuest(on)
  if on and control.travel then control.stopTravel() end
  if on and control.rift then control.setRift(false) end
  if on and control.farm then control.setFarm(false) end
  questSerial=questSerial+1
  visits,approaches={},{}
  stage,recheck,errors=nil,0,0
  questOn=on
  questAt=0
  lastGoal=nil repeats=0
  questButton.Text=on and "Auto Quest: On   [F7]" or "Auto Quest: Off   [F7]"
  questButton.TextColor3=on and mint or ink
  if not enabled then questNote="Tracking objective" return end
  questReport(on and "Tracking objective" or "Quest stopped")
end
questButton.MouseButton1Click:Connect(function() setQuest(not questOn) end)
glyphMap[520]=":"
local function questCount(signature)
  local chars={}
  for n in signature:gmatch("%d+") do
    chars[#chars+1]=digits[tonumber(n)] or " "
  end
  local a,b=table.concat(chars):match("(%d+)/(%d+)%s*$")
  if a and tonumber(b)>0 then return tonumber(a),tonumber(b) end
end
local lastCount
local function destination(c)
  local menu=c:FindFirstChild("Menu")
  local objective=menu and menu:FindFirstChild("Objetivo")
  if not visible(objective) then return nil end
  local nextName,track
  local signature={}
  for _,v in ipairs(objective:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) then
      local s=word(v,digits)
      -- Decode punctuation and accents on destination lines only.
      if not s then
        local chars={}
        for _,im in ipairs(v:GetChildren()) do
          if im:IsA("ImageLabel") and im.Visible then
            local o=im.ImageRectOffset
            local ch=glyphMap[o.X] or digits[o.X] or ({[568]="'",[660]="é"})[o.X]
            if o.Y~=0 or not ch then chars={} break end
            chars[#chars+1]=ch
          end
        end
        local line=table.concat(chars)
        s=line:match("^next:") and line or ""
      end
      if s=="track:on" then track=true end
      local nextMap=s:match("^next:(.+)")
      if nextMap then nextName=nextMap
      elseif s~="track:on" and s~="objective" then
        for _,im in ipairs(v:GetChildren()) do
          if im:IsA("ImageLabel") and im.Visible and im.ImageRectOffset.Y==0 then
            signature[#signature+1]=im.ImageRectOffset.X
          end
        end
      end
    end
  end
  if track then return nextName or "",table.concat(signature,",") end
end
local function questMarker()
  local folder=workspace:FindFirstChild("AA_Missao")
  local marker=folder and folder:FindFirstChild("Marcador")
  if marker and marker:IsA("BasePart") then return marker end
end
local function routeQuest(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross)
  local zone
  for _,m in ipairs(workspace:GetChildren()) do
    local id=m.Name:match("^Mapa3D_(.+)")
    if id and origins[id] and maps[id] and onMap(id) then zone=id break end
  end
  if not zone then return "Waiting for map" end
  local c=getCanvas()
  if zone=="sab_estaleiro" then
    local entities=workspace:FindFirstChild("Entidades3D")
    local guard=entities and entities:FindFirstChild("SabPacifista")
    local face=guard and guard:FindFirstChild("HumanoidRootPart")
    local function coords()
      local delta=(root.Position-origins[zone])/4
      return math.floor(delta.X),delta.Z
    end
    local x,z=coords()
    local marker=questMarker()
    local south=not marker or marker.Position.Z>=root.Position.Z-4
    if face and south and x>=20 and x<=23 and z>=1 and z<11 then
      local function safe()
        return allowed() and onMap(zone) and face.Parent==guard and guard.Parent==entities
          and not chestBlocked() and not GuiService.MenuIsOpen
      end
      local function crossing()
        local col,row=coords()
        return safe() and col>=20 and col<=23 and row>=1 and row<11 and face.CFrame.LookVector.X>.85
      end
      report("Waiting for Pacifista to look away")
      local deadline=os.clock()+9
      local seen=false
      while safe() and os.clock()<deadline do
        if face.CFrame.LookVector.X<-.85 then seen=true end
        if seen and crossing() then
          task.wait(.18)
          if crossing() then
            report("Crossing Grove 46")
            key(Enum.KeyCode.S,3,crossing,true)
            local _,after=coords()
            matchup.history:event("quest_action",{zone=zone,action="pacifista_cross",from=z,to=after})
            return "Interrupted"
          end
        end
        task.wait(.04)
      end
      return "Checking Pacifista direction"
    end
  end
  local mirrors=zone=="ponte_ondas" and workspace:FindFirstChild("AA_EspelhosGelo")
  if mirrors and #mirrors:GetChildren()==8 then
    local function safe()
      return allowed() and mirrors.Parent==workspace and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen
    end
    while safe() do
      local target
      for _,v in ipairs(mirrors:GetChildren()) do
        if v.Name:match("^Espelho[1-8]$") and v:IsA("BasePart") and v.Transparency<.24 and v.Color.B-v.Color.R>.45 then
          target=v break
        end
      end
      if not target then task.wait(.04)
      else
        if control.lastMirror~=target then
          control.lastMirror=target
          report("Ice mirrors / "..target.Name:sub(8))
          matchup.history:event("quest_action",{zone=zone,action="follow_blue_mirror",mirror=target.Name})
        end
        local delta=target.Position-root.Position
        local horizontal=math.abs(delta.X)>math.abs(delta.Z)
        local distance=horizontal and delta.X or delta.Z
        local direction=horizontal and (distance<0 and Enum.KeyCode.A or Enum.KeyCode.D) or (distance<0 and Enum.KeyCode.W or Enum.KeyCode.S)
        if math.abs(distance)>1.6 then
          key(direction,.38,function()
            if not safe() or target.Parent~=mirrors or target.Transparency>=.28 then return false end
            local d=target.Position-root.Position
            return (horizontal and d.X or d.Z)*math.sign(distance)>1.15
          end,true)
        else task.wait(.04) end
      end
      if #mirrors:GetChildren()~=8 then break end
    end
    control.lastMirror=nil
    return "Interrupted"
  end
  local dest,objective=destination(c)
  local marker=questMarker()
  if dest==nil then return "Waiting for objective tracking" end
  local count,total=questCount(objective)
  local progress=count and (count.."/"..total)
  if progress and progress~=lastCount then report("Objective progress "..progress) end
  lastCount=progress
  local md,origin=maps[zone],origins[zone]
  local function grid(pos)
    return math.floor((pos.X-origin.X)/4),math.floor((pos.Z-origin.Z)/4)
  end
  local sx,sz=grid(root.Position)
  -- The south bridge opens after Jinbe. Static routes still exclude the canal.
  if zone=="dojo_gyojin" and dest=="fish-manisland" and sx==12 and sz>=12 and sz<=22 then
    report("Crossing the dojo bridge to Fish-Man Island")
    local function clear()
      return allowed() and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen
        and select(1,destination(getCanvas()))==dest
    end
    key(Enum.KeyCode.S,3.5,clear,true)
    return onMap(zone) and "Checking dojo exit" or "Entered Fish-Man Island"
  end
  if zone=="dojo_gyojin" and objective and objective:find("143,324,428,354,300,433,409,300,151,417,394,300,119,346,378,378,428,300",1,true) then
    local function clear() return allowed() and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen end
    local function move(k,n)
      local sign=(k=="W" or k=="A") and -1 or 1
      local function distance()
        local p=(root.Position-origin)/4
        return sign*(n-((k=="A" or k=="D") and p.X or p.Z))
      end
      local last,at=distance(),os.clock()
      local function check()
        local d=distance()
        if d<last-.08 then last,at=d,os.clock() end
        return clear() and d>.1 and os.clock()-at<.65
      end
      if check() then key(Enum.KeyCode[k],6,check,true) task.wait(.12) end
      return clear() and math.abs(distance())<.38
    end
    local function align(x,z)
      local p=(root.Position-origin)/4
      return move(p.X>x and "A" or "D",x) and move(p.Z>z and "W" or "S",z)
    end
    local function talk()
      if key(Enum.KeyCode.W,.09,clear) then key(Enum.KeyCode.E,.1,clear) end
    end
    report("Following the dojo tide channels")
    if sz>=18 and sx<14 then
      if sz>20 then move("W",19.5)
      elseif align(13.5,19.5) and not move("D",14.5) and clear() and align(10.5,19.5) then talk() end
    elseif sx==2 or (sz==15 and sx<17) then
      if sz<15 then move("S",15.5) else move("D",19.5) end
    elseif sx>=17 and sz>=15 then
      if align(19.5,15.5) then move("W",5.5) end
    elseif sx==19 and sz>=6 then move("W",5.5)
    elseif sx>=17 and sz<=5 then
      if move("S",5.5) and align(18.5,5.5) then move("S",7.5) end
    elseif sx==18 and sz==6 then move("S",7.5)
    elseif sz==7 and sx>8 then move("A",8.5)
    elseif sx==8 and sz>=7 and sz<10 then move("S",10.5)
    elseif sz==10 and sx>=7 and sx<=8 then move("A",6.5)
    elseif sx>=3 and sx<=6 and sz>=10 and sz<=12 then
      if align(6.5,12.5) and not move("D",10.5) and clear() and move("W",10.5) and align(4.5,10.5) then move("W",9.5) end
    elseif sx>=3 and sx<=6 and sz<=5 then
      if move("A",3.5) and align(3.5,4.5) and not move("A",2.5) and clear() and align(3.5,4.5) then talk() end
    elseif sz==12 and sx>=7 and sx<10 then move("D",10.5)
    elseif sx>=10 and sx<=13 and sz>=10 and sz<=12 then
      if align(11.5,11.5) then talk() end
    else task.wait(.35) end
    return "Interrupted"
  end
  if zone=="sab_estaleiro" and sz>=11 and sz<30 and objective and objective:find("9,332,417,316,440,433,409,300,332,300,339,417,316,433,324,135,285,464,428,300,417,440,409",1,true) then
    report("Taking resin to Rayleigh")
    if sz<28 then
      local reached,why=walk(zone,tile(zone,21,27))
      if not reached then return why or "Interrupted" end
    end
    local function clear() return allowed() and onMap(zone) and not chestBlocked() end
    if clear() then
      matchup.history:event("quest_action",{zone=zone,action="coating_dock"})
      key(Enum.KeyCode.S,1,function() return clear() and (root.Position.Z-origin.Z)/4<29.25 end,true)
      if clear() and (root.Position.Z-origin.Z)/4>=29 then key(Enum.KeyCode.E,.09,clear) end
    end
    return "Interrupted"
  end
  local dirs={{0,-1,"up",Enum.KeyCode.W},{0,1,"down",Enum.KeyCode.S},{1,0,"right",Enum.KeyCode.D},{-1,0,"left",Enum.KeyCode.A}}
  local best
  local function gateAt(x,z)
    for _,v in ipairs(md.triggers or {}) do
      local id=v.id or ""
      if v.x==x and v.y==z and not id:find("portal",1,true)
        and (id:find("porta",1,true) or id:find("entrada",1,true)) then return id end
    end
  end
  local function consider(x,z,dir,link,priority)
    local ax,az=x-dir[1],z-dir[2]
    if ax<0 or ax>=md.w or az<0 or az>=md.h then return end
    local gate=link and gateAt(ax,az)
    if gate then
      while gateAt(ax,az)==gate and (ax~=sx or az~=sz) do
        ax,az=ax-dir[1],az-dir[2]
      end
    elseif link then
      for _,trigger in ipairs(md.triggers or {}) do
        if trigger.x==ax and trigger.y==az then
          ax,az=ax-dir[1],az-dir[2]
          break
        end
      end
    end
    if ax<0 or ax>=md.w or az<0 or az>=md.h then return end
    -- Cutscene actors still occupy the three approach cells in MapData.
    if zone=="ryugu_trono" and link and link.to=="ryugu" and az==16 and sz<16 then az=15 end
    local path=plan(md,sx,sz,ax,az,{})
    if path then
      local side=ax..","..az
      local cost=#path+priority+50000*(approaches[side] or 0)
      if not best or cost<best.cost then
        best={span=math.abs(x-ax)+math.abs(z-az),side=side,x=x,z=z,ax=ax,az=az,key=dir[4],link=link,cost=cost}
      end
    end
  end
  local mx,mz
  if marker then mx,mz=grid(marker.Position) end
  local current=table.concat({zone,dest,objective,mx or "-",mz or "-"},"/")
  if current~=stage or (recheck>0 and os.clock()>=recheck) then
    if current~=stage and matchup.history and matchup.history.event then
      local function describe(sig)
        return (sig:gsub("%d+",function(n)
          local k=tonumber(n)
          return glyphMap[k] or digits[k] or (k==499 and "." or "?")
        end):gsub(",",""))
      end
      local previousZone,prior=(stage or ""):match("^([^/]+)/[^/]*/([^/]+)/")
      if prior and prior~="" and objective~="" and prior~=objective then
        matchup.history:event("quest_objective_changed",{from=describe(prior),to=describe(objective),previousZone=previousZone,zone=zone,x=sx,y=sz})
      end
      matchup.history:event("quest_stage",{zone=zone,goal=dest,objective=objective,description=describe(objective),x=sx,y=sz,markerX=mx,markerY=mz,previous=stage})
    end
    stage,recheck,lastGoal,repeats=current,0,nil,0
    visits,approaches={},{}
  end
  local function unchanged()
    local name,sig=destination(c)
    return name==dest and sig==objective
  end
  local function retryLater(reason)
    if recheck==0 then recheck=os.clock()+20 end
    return reason.." - automatic retry pending"
  end
  -- Work backwards from the tracked title to rank reachable first doors.
  local hops={}
  local westbound=zone:match("^tsukimi_") and objective:find("135,324,346,433,300,207,221,499",1,true)
  if (dest~="" or westbound) and not marker then
    local incoming,queue={},{}
    local goalTitle=dest
    -- A mountain label may omit the floor. Follow the westbound quest through it.
    if westbound then goalTitle="route04"
    elseif dest=="mt.tsukimi" and zone=="route05" then goalTitle="mt.tsukimib2f" end
    for id,m in pairs(maps) do
      if origins[id] and type(m)=="table" then
        if id~=zone and plain(m.title or id)==goalTitle then
          hops[id]=0 queue[#queue+1]=id
        end
        if id~=zone then
          for _,links in ipairs({m.exits or {},m.warps or {}}) do
            for _,edge in ipairs(links) do
              if edge.to and edge.to~=zone then
                incoming[edge.to]=incoming[edge.to] or {}
                incoming[edge.to][id]=true
              end
            end
          end
        end
      end
    end
    local head=1
    while head<=#queue do
      local id=queue[head] head=head+1
      for prev in pairs(incoming[id] or {}) do
        if not hops[prev] then hops[prev]=hops[id]+1 queue[#queue+1]=prev end
      end
    end
  end
  if zone=="route01" and dest=="wisteriavillage" then hops.glicinias=0 end
  -- After a return to town, the U.S.J. trip requires the school bus.
  local transfer
  if (zone=="noah" or not marker) and objective=="17,428,417,308,386,433,409,300,103,324,285,409,568,339,293,409,285,417,316,339,386,300,402,324,332,300,417,433,402,285,428,428,339,508" then
    if zone=="noah" and sz>8 then
      report("Climbing Noah's chains")
      local reached,why=walk(zone,tile(zone,12,9),Enum.KeyCode.W)
      if not reached then return why or "Interrupted" end
      key(Enum.KeyCode.W,.6,function()
        return allowed() and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen
      end)
      return "Checking Noah's deck"
    elseif zone=="gyojin" or zone=="mar_floresta" then
      return "Noah timed out / waiting for climb restart"
    end
  end
  -- The palace rescue has no next-map label or marker.
  if not marker and objective=="151,300,428,428,71,417,316,386,300,285,433,433,409,300,409,417,394,300,324,346,433,433,409,285,433,433,409,300,448,332,417,316,293,300,339,285,332,300,402,332,300,300,499" then
    local nextZone=({ryugu_trono="ryugu",ryugu="ryugu_oeste",ryugu_oeste="ryugu_tunel",ryugu_tunel="gyo_int_coral",gyo_int_coral="gyojin",gyojin="mar_floresta"})[zone]
    if nextZone then hops={[nextZone]=0}
    elseif zone=="mar_floresta" then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="jinbe_floresta" then
          transfer="Jinbe" mx,mz=npc.x,npc.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
        end
      end
    end
  end
  if objective=="119,417,293,421,464,324,346,332,448,285,332,433,316,300,332,285,433,119,332,324,402,499,57,285,316,285,568,339,428,285,386,499" then
    if zone=="quarto" then hops.casa=0
    elseif zone=="casa" then hops.akari=0
    elseif zone=="akari" then hops.lab=0
    elseif zone=="lab" then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="prof" then
          transfer="Prof. Hana" mx,mz=npc.x,npc.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
        end
      end
    end
  end
  if not marker and dest=="" and objective=="49,300,433,433,324,433,409,300,17,300,316,433,332,285,428,119,428,285,378,285,508" then
    if zone=="musutafu" then hops.ua=0
    elseif zone=="usj_fora" then hops.usj_praca=0
    elseif zone=="usj_praca" then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="usj_shigaraki" then
          transfer="Shigaraki" mx,mz=npc.x,npc.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
          break
        end
      end
    elseif zone=="ua" then
      for _,sign in ipairs(md.signs or {}) do
        if sign.id=="ua_onibus" then
          transfer=true mx,mz=sign.x,sign.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
          break
        end
      end
    end
  end
  -- The tracker hides the marker as soon as the player reaches the north road.
  if zone=="hosu" and not marker and sx>=28 and sx<=30 and sz<=7
    and objective:find("135,324,346,433,300,207,277",1,true) then
    hops.route09=0
    if sz>=5 and sx==29 then
      best={here=true,side="north",key=Enum.KeyCode.W,officer=true,cost=math.huge}
      transfer="North road"
    end
  end
  -- Both forest maps have the same display title. Use the forward exit.
  if not marker and objective=="17,332,324,339,339,433,409,300,9,300,285,339,433,41,324,332,300,339,433,285,316,394,332,300,285,293,409,433,409,300,428,324,394,440,300,499" then
    if zone=="mata_sul" then hops={mata_norte=0}
    elseif zone=="mata_norte" then hops={mata_alojamento=0} end
  end
  if zone:match("^center_") and not marker and dest=="" then
    for _,exit in ipairs(md.exits or {}) do
      if exit.dir=="down" and exit.to and maps[exit.to] then hops[exit.to]=0 end
    end
  end
  -- Both gatehouses share a title. The Konoha objective travels north.
  local storyLink
  if objective=="41,417,316,394,285,362,285,464,433,409,332,324,346,440,409,95,433,499,151,339,346,421,417,308,417,499" and not marker then
    storyLink=({tsukimi_1f="tsukimi_b1f",tsukimi_b1f="tsukimi_b2f",tsukimi_b2f="route05"})[zone]
    if storyLink then hops={[storyLink]=0} end
  end
  if objective=="135,300,448,324,332,433,386,285,293,421,433,324,433,409,300,57,324,421,285,440,300,499" then
    storyLink=({ponte_ondas="costa_ondas",costa_ondas="estrada_ondas",estrada_ondas="konoha"})[zone]
    if storyLink then hops={[storyLink]=0} end
  end
  if objective=="17,332,324,339,339,433,409,300,175,417,339,433,300,332,417,285,41,324,332,300,339,433,433,324,79,324,316,324,409,285,499" then
    storyLink=({gate_bosque_s="route02",route02="gate_bosque_n",gate_bosque_n="route02n"})[zone]
    if storyLink then hops={[storyLink]=0} end
  end
  for _,list in ipairs({md.exits or {},md.warps or {}}) do
    for _,link in ipairs(list) do
      local target=maps[link.to]
      if target and origins[link.to] then
        for _,dir in ipairs(dirs) do
          if dir[3]==link.dir then
            local marked=mx==link.x and mz==link.y
            -- A wide exit may have a guard zone on the marked lane.
            if marker and mx and mz and list==md.exits and not marked
              and math.abs(mx-link.x)+math.abs(mz-link.y)==1
              and (mx-link.x)*dir[1]+(mz-link.y)*dir[2]==0 then
              for _,lane in ipairs(list) do
                if lane.x==mx and lane.y==mz and lane.dir==link.dir and lane.to==link.to then
                  marked=true break
                end
              end
            end
            -- A tracker can indicate the walkable landing directly before a doorway.
            if marker and not marked and mx==link.x-dir[1] and mz==link.y-dir[2] then
              local occupied=false
              for _,list2 in ipairs({md.npcs or {},md.signs or {},md.triggers or {}}) do
                for _,v in ipairs(list2) do
                  if v.x==mx and v.y==mz then occupied=true end
                end
              end
              if not occupied then marked=true end
            end
            local gate=marker and gateAt(mx,mz)
            if gate and not marked then
              local x,z=link.x-dir[1],link.y-dir[2]
              while gateAt(x,z)==gate do
                if x==mx and z==mz then marked=true break end
                x,z=x-dir[1],z-dir[2]
              end
            end
            if (marked and not storyLink) or hops[link.to] then
              local priority=(hops[link.to] or 0)*10000
              local ax,az=link.x-dir[1],link.y-dir[2]
              local k=az*md.w+ax+1
              if list==md.warps and md.solid and (ax<0 or az<0 or ax>=md.w or az>=md.h or md.solid:sub(k,k)=="1") then
                -- Warp direction can describe the arrival facing, not the walkable approach.
                for _,other in ipairs(dirs) do
                  if other~=dir then consider(link.x,link.y,other,link,priority) end
                end
              else consider(link.x,link.y,dir,link,priority) end
            end
          end
        end
      end
    end
  end
  if zone=="center_konoha" and objective=="57,300,285,428,464,324,346,332,433,300,285,308,285,433,433,409,300,79,324,316,324,409,285,1,316,417,308,324,316,17,300,316,433,300,332,499" then
    transfer="Konoha nurse" best=nil
    for _,desk in ipairs(md.signs or {}) do
      if desk.id=="heal" then
        for _,dir in ipairs(dirs) do
          if dir[3]=="up" then consider(desk.x,desk.y,dir,nil,desk.x==6 and 0 or 10) end
        end
      end
    end
    if best then mx,mz=best.x,best.z end
  end
  if zone=="center_glicinias" and objective:find("151,285,421,300,433,409,300,417,316,293,300,316,339,300,433,324,103",1,true)==1 then
    for _,npc in ipairs(md.npcs or {}) do
      if npc.id=="enfermeira_glic" then
        transfer="Nurse Aoi" mx,mz=npc.x,npc.y best=nil
        for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="left" and 0 or 100) end
      end
    end
  end
  if count and count>=total and not marker and not best then return "Waiting for next objective" end
  -- The static map retains the police line even after the story opens the road.
  if zone=="hosu" and marker and mz==1 and mx>=28 and mx<=30 and not best then
    for _,exit in ipairs(md.exits or {}) do
      if exit.to=="route09" and exit.dir=="up" and maps[exit.to] and origins[exit.to] then
        consider(exit.x,exit.y,dirs[1],exit,math.abs(exit.x-mx))
      end
    end
    if not best and sx==29 and sz>=5 and sz<=7 then
      best={here=true,side="north",key=Enum.KeyCode.W,officer=true,cost=math.huge}
    end
    if not best then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="hosu_policial2" then
          consider(npc.x,npc.y,dirs[1],nil,0)
          if best then best.officer=true end
          break
        end
      end
    end
  end
  -- Some counter objectives mark the interaction tile next to a character.
  if marker and not best then
    for _,trigger in ipairs(md.triggers or {}) do
      local id=trigger.id or ""
      if trigger.x==mx and trigger.y==mz and (id:find("porta",1,true) or id:find("entrada",1,true)
        or (zone=="ponte_ondas" and id:match("^ond_")))
        and not id:find("portal",1,true) and md.solid and md.solid:sub(mz*md.w+mx+1,mz*md.w+mx+1)=="0" then
        for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,0) end
        if best then best.gate=true end
        break
      end
    end
  end
  if progress and marker and not best then
    local facing
    for _,npc in ipairs(md.npcs or {}) do
      if npc.x==mx and npc.y==mz then facing=false break end
      for _,dir in ipairs(dirs) do
        if npc.x==mx+dir[1] and npc.y==mz+dir[2] then
          if facing==nil then facing=dir else facing=false end
        end
      end
    end
    if facing then consider(mx+facing[1],mz+facing[2],facing,nil,-5) end
  end
  if marker and not best and sx==mx and sz==mz and visible(c:FindFirstChild("AvisoInteracao")) then
    best={x=mx,z=mz,ax=sx,az=sz,side="here",here=true}
  end
  if marker and not best then
    -- A single beast can span several neighboring Read tiles.
    local group
    for _,s in ipairs(md.signs or {}) do
      if s.x==mx and s.y==mz and s.id and s.id:match("^mata_fera%d+$") then group=s.id end
    end
    if group then
      for _,s in ipairs(md.signs) do
        if s.id==group then
          for _,dir in ipairs(dirs) do
            local inside=false
            for _,other in ipairs(md.signs) do
              if other.id==group and other.x==s.x-dir[1] and other.y==s.y-dir[2] then inside=true break end
            end
            if not inside then consider(s.x,s.y,dir,nil,0) end
          end
        end
      end
    else
      for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,0) end
    end
  end
  if not best and not marker then
    local folder=workspace:FindFirstChild("AA_Missao")
    local arrow=folder and folder:FindFirstChild("Seta")
    local face=arrow and arrow:FindFirstChild("SurfaceGui")
    local img=face and face.Enabled and face:FindFirstChild("Img")
    if img and img.Visible then
      local a=math.rad(img.Rotation)
      local dx,dz=-math.cos(a),-math.sin(a)
      local id=zone.."/"..sx..","..sz
      if (visits[id] or 0)>=3 then return retryLater("Arrow route stalled") end
      for _,links in ipairs({md.warps or {},md.exits or {}}) do
        for _,link in ipairs(links) do
          for _,dir in ipairs(dirs) do
            if link.dir==dir[3] and ((sx+dir[1]==link.x and sz+dir[2]==link.y)
              or (sx+2*dir[1]==link.x and sz+2*dir[2]==link.y and links==md.exits))
              and dx*dir[1]+dz*dir[2]>.96 and maps[link.to] and origins[link.to] then
              visits[id]=(visits[id] or 0)+1
              if not allowed() or chestBlocked() or not unchanged() then return "Checking objective" end
              if cross(zone,link.to,dir[4]) then return "Entered "..(maps[link.to].title or link.to) end
              return "Waiting for map transition"
            end
          end
        end
      end
      local score,gx,gz=0
      for n=3,1,-1 do
        local x,z=sx+math.floor(dx*n+.5),sz+math.floor(dz*n+.5)
        if x>=0 and x<md.w and z>=0 and z<md.h then
          local path=plan(md,sx,sz,x,z,{})
          if path and #path<=n+2 then
            local value=(x-sx)*dx+(z-sz)*dz-.2*#path-(visits[zone.."/"..x..","..z] or 0)
            if value>score then score,gx,gz=value,x,z end
          end
        end
      end
      if not gx then
        -- Try a sideways step around a wall instead of walking into it.
        for _,dir in ipairs(dirs) do
          local x,z=sx+dir[1],sz+dir[2]
          local dot=dx*dir[1]+dz*dir[2]
          if x>=0 and x<md.w and z>=0 and z<md.h and dot>-.5 and not visits[zone.."/"..x..","..z] then
            local path=plan(md,sx,sz,x,z,{})
            if path and #path==1 then gx,gz=x,z break end
          end
        end
      end
      if gx then
        visits[id]=(visits[id] or 0)+1
        if questNote~="Following quest arrow" then report("Following quest arrow") end
        local ok,msg=walk(zone,tile(zone,gx,gz))
        return ok and "Following quest arrow" or msg
      end
    end
  end
  if best then visits={} end
  if marker and not best and recheck==0 then recheck=os.clock()+20 end
  if marker and not best then return "Quest marker blocked. Rechecking path" end
  if not best then return dest~="" and ("No mapped route to "..dest) or "Waiting for a quest marker" end
  local goal=stage
  if goal~=lastGoal then lastGoal=goal repeats=0 end
  if repeats>=3 and not (best.here and not approaches.here) then return retryLater("Objective unchanged") end
  repeats=repeats+1
  approaches[best.side]=(approaches[best.side] or 0)+1
  if matchup.history and matchup.history.event then
    matchup.history:event("quest_route",{zone=zone,goal=dest,objective=objective,fromX=sx,fromY=sz,
      x=best.x,y=best.z,approachX=best.ax,approachY=best.az,door=best.link and best.link.to,action=transfer or (best.link and "cross" or "marker")})
  end
  report(best.officer and "Following Hosu north road" or best.link and ("Going to "..(maps[best.link.to].title or best.link.to)) or (transfer=="Shigaraki" and "Approaching Shigaraki" or "Approaching quest marker"))
  local ok,msg=true,nil
  if not best.here then
    local approach=tile(zone,best.ax,best.az)
    if best.officer then
      local path=plan(md,sx,sz,best.ax,best.az,{})
      if path and #path>6 then
        ok,msg=walk(zone,tile(zone,path[6].x,path[6].z))
        repeats=math.max(0,repeats-1)
        return ok and "Approaching Hosu officer" or msg
      end
    end
    ok,msg=walk(zone,approach,(best.link or best.gate) and best.key)
  end
  if not ok then
    if msg=="Interrupted" then repeats=math.max(0,repeats-1) end
    return msg
  end
  local function canAct()
    return allowed() and onMap(zone) and not chestBlocked() and unchanged()
  end
  if not canAct() then return "Checking objective" end
  if best.link then
    if cross(zone,best.link.to,best.key,best.span) then return "Entered "..(maps[best.link.to].title or best.link.to) end
    return "Waiting for map transition"
  end
  local function sameTarget()
    local m=questMarker()
    if transfer then return transfer=='Nurse Aoi' or transfer=='Konoha nurse' or not m end
    if not m then return false end
    local x,z=grid(m.Position)
    return x==mx and z==mz
  end
  if not sameTarget() then return "Objective moved" end
  if best.gate then
    local function entering()
      if not allowed() or not onMap(zone) or chestBlocked() then return false end
      local x,z=grid(root.Position)
      return x~=mx or z~=mz
    end
    key(best.key,.55,entering)
    for i=1,12 do
      if not allowed() or not onMap(zone) or chestBlocked() then return "Checking entrance transition" end
      task.wait(.1)
    end
    if not canAct() or not sameTarget() then return "Checking objective" end
    local x,z=grid(root.Position)
    if x~=mx or z~=mz then return "Rechecking entrance" end
  elseif not best.here then key(best.key,.09,canAct) task.wait(.18) end
  if not canAct() or not sameTarget() then return "Checking objective" end
  local prompt=c:FindFirstChild("AvisoInteracao")
  if visible(prompt) then
    for _,v in ipairs(prompt:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) then
        local s=word(v)
        if (transfer~="Shigaraki" or s=="talk") and (s=="talk" or s=="read" or s=="interact" or s=="open" or (progress and (s=="collect" or s=="rescue" or s=="inspect" or s=="challenge"))) then
          if key(Enum.KeyCode.E,.09,canAct) then
            matchup.history:event("quest_interact",{zone=zone,prompt=s,x=mx,y=mz,objective=objective})
          end
          return "Interacting with quest target"
        end
      end
    end
    return "Unrecognized interaction"
  end
  if best.officer and sameTarget() then
    local function north()
      if not canAct() or not sameTarget() or visible(c:FindFirstChild("AvisoInteracao")) then return false end
      local x,z=grid(root.Position)
      return x==29 and z>3
    end
    if north() then key(Enum.KeyCode.W,1.25,north) end
    return "Checking Hosu north road"
  end
  if transfer=="Shigaraki" then return "Checking for Shigaraki talk prompt" end
  if best.key and not best.gate then
    key(best.key,.22,canAct)
    -- Give the interaction hint time to appear on a walkable target.
    for i=1,6 do
      if not canAct() or not sameTarget() or visible(c:FindFirstChild("AvisoInteracao")) then break end
      task.wait(.08)
    end
  end
  return "Checking quest progress"
end
control.storyRoute=routeQuest
function control.storyTutorial(c)
  if not questOn or not c or not PlayerGui.FindFirstChild then return false end
  local screen=PlayerGui:FindFirstChild("AA_Tutorial")
  local label=screen and screen:FindFirstChild("TextLabel")
  if not label or not screen.Enabled or not label.Visible or not workspace:FindFirstChild("Mapa3D_route01") then return false end
  local prompt=label.Text
  if prompt~="Open the BAG!" and prompt~="Open the Orbe pocket!" and prompt~="Now throw it!" then return false end
  if busy or UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or os.clock()<(control.lessonAt or 0) then return true end
  control.lessonAt=os.clock()+1
  local menu=c:FindFirstChild("Menu")
  local bag=menu and menu:FindFirstChild("Mochila")
  local p=visible(bag) and bag:FindFirstChild("Painel")
  local b
  if prompt=="Open the BAG!" then
    local d=c:FindFirstChild("Dialog")
    for _,v in ipairs(buttons(d and d:FindFirstChild("Acoes"))) do
      if letters(v)=="14:67,1:67,79:67" then b=v break end
    end
  elseif prompt=="Open the Orbe pocket!" then
    b=p and p:FindFirstChild("Bolso_ball")
  else
    local inset=p and p:FindFirstChild("inset")
    local list=inset and inset:FindFirstChild("Lista")
    local item=list and list:FindFirstChild("Item_orbe_suprema")
    if not visible(item) or control.thrownLesson==screen then return true end
    for _,v in ipairs(list:GetChildren()) do
      if v~=item and v.Name:match("^Item_") and visible(v) then return true end
    end
    control.thrownLesson=screen
    task.delay(.08,control.key(Enum.KeyCode.Z))
    matchup.history:event("quest_action",{action="yuki_tutorial_throw",zone="route01"})
    return true
  end
  if b and ready(b) and not control.pointerBusy() then
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
    task.delay(.08,control.press("mouse",function(down) VIM:SendMouseButtonEvent(xy.X,xy.Y,0,down,game,0) end))
    matchup.history:event("quest_action",{action=prompt,zone="route01"})
  end
  return true
end
local function handleQuest()
  if questBusy then return true end
  if not questOn or not enabled or chestBusy or busy or os.clock()<questAt then return false end
  local c=getCanvas()
  local menu=c and c:FindFirstChild("Menu")
  if c and workspace:FindFirstChild("Mapa3D_dojo_gyojin") then
    local d=c:FindFirstChild("Dialog")
    local choice=d and d:FindFirstChild("Escolha")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local line=visible(box) and letters(box)
    local lever=line=="192:67,49:94,180:94,180:94,187:94,151:94,485:67,180:94,485:67,62:94,485:67,27:94,309:94"
    local jinbe=line=="114:67,164:94,1:94,114:94,485:67,218:67,485:67,461:67,127:94,237:94,309:94"
    if visible(choice) and (lever or jinbe) and not control.purchaseHold then
      for _,v in ipairs(buttons(choice:FindFirstChild("Menu"))) do
        if ready(v) and letters(v)=="309:67,53:67,231:67" then
          questAt=os.clock()+1
          if control.buttonAction(v) then matchup.history:event("quest_action",{action=lever and "pull_tide_lever" or "challenge_jinbe"}) end
          return true
        end
      end
    end
  end
  local resin=menu and menu:FindFirstChild("ResinaMinigame")
  if visible(resin) then
    local field=resin:FindFirstChild("Campo",true)
    local gold=field and field:FindFirstChild("Dourada")
    if gold and gold:IsA("ImageButton") and ready(gold) and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen
      and control.resinButton~=gold and control.buttonAction(gold) then
      control.resinButton=gold
      repeats=0 recheck=0
      matchup.history:event("quest_action",{action="tap_gold_resin"})
      show("Catching golden resin bubble")
    end
    return true
  end
  local starter=menu and menu:FindFirstChild("EscolhaInicial")
  if visible(starter) and workspace:FindFirstChild("Mapa3D_lab") then
    if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return true end
    local d=c:FindFirstChild("Dialog")
    local modal=d and d:FindFirstChild("Confirmar")
    if visible(modal) then
      local text=letters(modal)
      if text:find("192:67,1:67,218:67,244:67,166:67,53:67,218:67,140:67,49:94,140:94,140:94,237:94,297:94",1,true)==1 then
        for _,b in ipairs(buttons(modal.Painel)) do
          if ready(b) and letters(b)=="309:67,53:67,231:67" then
            questAt=os.clock()+1
            if control.buttonAction(b) then matchup.history:event("quest_action",{action="confirm_luffy",zone="lab"}) end
            return true
          end
        end
      end
      return false
    end
    local card=starter:FindFirstChild("Cartao_luffy")
    local confirm=starter:FindFirstChild("Confirmar")
    questAt=os.clock()+1
    if card and ready(confirm) and letters(confirm)=="27:67,92:67,179:67,179:67,231:67,53:67,140:67,257:67,66:67,66:67,309:67" then
      if control.buttonAction(confirm) then
        questReport("Choosing Luffy")
        matchup.history:event("quest_action",{action="choose_luffy",zone="lab"})
      end
    elseif card and ready(card:FindFirstChild("Toque")) then control.buttonAction(card.Toque) end
    return true
  end
  if chestBlocked() then return false end
  questBusy=true
  local version,token,char=questSerial,epoch,LP.Character
  local function allowed()
    return alive and enabled and questOn and token==epoch and version==questSerial and char and LP.Character==char and not UIS:GetFocusedTextBox()
  end
  task.spawn(function()
    local ok,msg=pcall(nurseTrip,allowed,function(msg) if allowed() then questReport(msg) end end,routeQuest)
    questBusy=false
    if not allowed() then return end
    local moving=ok and (msg=="Interrupted" or msg=="Following quest arrow" or msg=="Approaching Hosu officer"
      or msg=="Checking objective" or msg=="Objective moved" or (type(msg)=="string" and msg:match("^Entered ")))
    questAt=os.clock()+(moving and 0 or 1.2)
    if moving then nextTick=0 end
    if not ok then
      errors=errors+1
      questAt=os.clock()+math.min(30,2^math.min(errors,5))
      if errors==1 then questReport("Rechecking route: "..tostring(msg)) end
      return
    end
    errors=0
    if msg~=questNote then
      if matchup.history and matchup.history.event then matchup.history:event("quest_result",{message=msg,stage=stage}) end
      questReport(msg)
    end
  end)
  return true
end

function control.hosuTrain(d)
  if not questOn or not workspace:FindFirstChild("Mapa3D_musu_estacao") or UIS:GetFocusedTextBox() then return end
  local _,objective=destination(getCanvas())
  if not objective or not objective:find("135,324,346,433,300,207,277",1,true) then return end
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  local choice=d:FindFirstChild("Escolha")
  local menu=choice and choice:FindFirstChild("Menu")
  if not visible(box) or not visible(menu) then return end
  local question="14:67,14:94,461:67,27:94,127:94,187:94,151:94,485:67,187:94,27:94,461:67,164:94,1:94,187:94,14:94,92:67,14:94,38:94,49:94,309:94"
  if letters(box):sub(-#question)~=question then return end
  local opts=buttons(menu)
  if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then return opts[1] end
end
local function festivalReady(d)
  if questOn and workspace:FindFirstChild("Mapa3D_sab_semlei") and not UIS:GetFocusedTextBox() then
    local _,goal=destination(getCanvas())
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local pick=d:FindFirstChild("Escolha")
    local menu=pick and pick:FindFirstChild("Menu")
    -- Match the stop title and full free ride prompt. Earlier speaker glyphs may remain.
    local ride="14:67,179:67,166:67,27:67,92:67,1:67,218:67,105:67,231:67,244:67,179:67,192:67,218:67,164:94,127:94,485:67,187:94,151:94,485:67,14:67,14:94,1:94,27:67,151:94,461:67,27:94,164:94,461:67,474:67,27:94,14:94,38:94,38:94,187:94,151:94,485:67,75:94,461:67,187:94,485:67,27:94,309:94"
    if goal and goal~=""
      and visible(box) and visible(menu) and letters(box):sub(-#ride)==ride then
      local opts=buttons(menu)
      if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
        matchup.history:event("quest_action",{zone="sab_semlei",action="bon_chari_crossing"})
        return opts[1]
      end
    end
    return
  end
  -- Duval's mirror request at East Mangrove, only during the Flying Fish Riders objective.
  if questOn and workspace:FindFirstChild("Mapa3D_sab_mangue") and not UIS:GetFocusedTextBox() then
    local _,goal=destination(getCanvas())
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local pick=d:FindFirstChild("Escolha")
    local menu=pick and pick:FindFirstChild("Menu")
    if goal=="41,324,428,428,324,362,433,409,300,41,428,464,417,316,440,41,417,339,409,135,417,394,300,332,339,433,324,433,409,300,33,285,339,433,95,285,316,440,332,324,354,300,499"
      and visible(box) and visible(menu) and letters(box)=="40:67,49:94,62:94,461:67,180:94,79:67,485:67,187:94,40:67,49:94,62:94,461:67,180:94,461:67,498:67,164:94,27:94,27:94,14:94,27:94,309:94" then
      local opts=buttons(menu)
      if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
        matchup.history:event("quest_action",{zone="sab_mangue",action="accept_duval_mirror"})
        return opts[1]
      end
    end
    return
  end
  if questOn and workspace:FindFirstChild("Mapa3D_gym_konoha") and not UIS:GetFocusedTextBox() then
    local _,goal=destination(getCanvas())
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local pick=d:FindFirstChild("Escolha")
    local menu=pick and pick:FindFirstChild("Menu")
    if goal=="17,409,285,428,428,300,316,440,300,79,285,421,285,339,409,417,285,433,433,409,300,87,300,285,402,1,332,300,316,285,499"
      and visible(box) and visible(menu) and letters(box)=="127:67,461:67,169:94,461:67,38:94,151:94,164:94,218:67,485:67,461:67,127:94,237:94,309:94" then
      local opts=buttons(menu)
      if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
        matchup.history:event("quest_action",{zone="gym_konoha",action="kakashi_ready"})
        return opts[1]
      end
    end
    return
  end
  if not questOn or not workspace:FindFirstChild("Mapa3D_estadio_fora") or UIS:GetFocusedTextBox() then return end
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  local choice=d:FindFirstChild("Escolha")
  local menu=choice and choice:FindFirstChild("Menu")
  if not visible(box) or not visible(menu) then return end
  -- Once the Festival starts, leaving starts it over. Ready?
  local question="179:67,1:94,474:67,485:67,187:94,151:94,485:67,66:67,485:67,38:94,187:94,164:94,62:94,461:67,180:94,38:94,187:94,461:67,27:94,187:94,38:94,297:94,180:94,485:67,461:67,62:94,164:94,1:94,198:94,38:94,187:94,461:67,27:94,187:94,38:94,164:94,187:94,14:94,62:94,485:67,27:94,292:94,218:67,485:67,461:67,127:94,237:94,309:94"
  if letters(box):sub(-#question)~=question then return end
  local opts=buttons(menu)
  if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
    return opts[1]
  end
end

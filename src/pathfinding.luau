-- Free NPC healing. Map tiles are zero-based and four studs wide.
local function nurseTrip(allowed,report,mission)
local function plan(md,sx,sz,gx,gz,blocked,allowTrainers,allowGrass)
    local road=mission and mission~=control.patrol
    local grass=road and not allowGrass and type(md.grass)=="string" and #md.grass==md.w*md.h and md.grass
    local w=md.w
    local function index(x,z) return z*w+x+1 end
    local start,goal=index(sx,sz),index(gx,gz)
    local bridges={}
    if mission and mission~=control.patrol and md.name=="cor_queda" and workspace then
      local bridgeOrigin=require(game.ReplicatedStorage.AventuraAnime.Client.Overworld3D).ORIGIN.cor_queda
      local ropes=workspace:FindFirstChild("AA_Cordas")
      if ropes then
        for _,piece in ipairs(ropes:GetChildren()) do
          if piece:IsA("BasePart") and piece.Position.Y>.055 then
            local p=piece.Position-bridgeOrigin
            local x,z=math.floor(p.X/4),math.floor(p.Z/4)
            local rx,rz=math.floor(piece.Size.X/8),math.floor(piece.Size.Z/8)
            for i=x-rx,x+rx do for j=z-rz,z+rz do bridges[index(i,j)]=true end end
          end
        end
      end
    end
    local ban={}
    -- A butterfly interaction can remove the two marked bushes. Only attempt
    -- ordinary walking through the marked opening. A bump still bans the tile.
    local gardenGate
    if mission and mission==control.travelWalk and control.travel and control.travel.hunt
      and md.name=="jardim_4div" and allowTrainers and allowGrass then
      for _,v in ipairs(md.signs or {}) do
        if v.id=="jd_moitas" and v.hideIf=="jd_borboleta" and v.x==26 and v.y==7 then
          gardenGate=index(v.x,v.y)
        end
      end
    end
    if mission and mission==control.travelWalk and md.name=="route10" and md.zones then
      for i=1,#md.zones do if md.zones:sub(i,i)=="B" and not allowTrainers then ban[i]=true end end
    end
    if mission and mission==control.travelWalk and md.name=="karakura" and md.zones and not allowTrainers then
      for n=1,#md.zones do if md.zones:sub(n,n)=="A" then ban[n]=true end end
    end
    -- A roaming trainer pair intercepted the return through this intersection.
    if mission and mission==control.patrol and md.name=="karakura" and gx>=40 then
      ban[index(25,22)]=true
    end
    for _,group in ipairs({"npcs","warps","triggers","exits"}) do
        for _,o in ipairs(md[group] or {}) do
            local story=mission and mission~=control.patrol and md.name=="hosu" and group=="triggers"
              and (o.id=="hosu_vis1" or o.id=="hosu_vis2" or o.id=="hosu_vis4" or o.id=="hosu_praca" or o.id=="hosu_beco")
            if mission and mission~=control.patrol and md.name=="akari" and group=="triggers" and o.id=="bloqueio_oeste" and gx<=2 then story=true end
            if mission and mission~=control.patrol and md.name=="route01" and group=="triggers"
              and (o.id=="r01_aprendiz" or o.id=="r01_morador") and gz<25 then story=true end
            -- Completed story strips remain in the static map. Try ordinary walking
            -- across known strips only when the unobstructed road search fails.
            if mission and mission==control.travelWalk and allowTrainers and group=="triggers" and (
              (md.name=="route03" and o.id=="nt_oro_r03")
              or (md.name=="route11" and (o.id=="r11_zenitsu_medo" or o.id=="r11_sope"))
              or (md.name=="konoha" and o.id=="konoha_leste")
              or (md.name=="glicinias" and (o.id=="glic_portao" or o.id=="ondas_portao"))
              or (md.name=="tsukimi_b2f" and o.id=="kabuto_gate")) then story=true end
            -- Tazuna escort: the guards move aside, but both original tiles remain listed.
            if mission and mission==control.storyRoute then
              -- Sabaody's south story trigger spans all four Shipyards approach lanes.
              if md.name=="sabaody" and group=="triggers" and o.id=="barreira_sul"
                and gx>=20 and gx<=23 and (gz==32 or gz==33) then story=true end
              if md.name=="konoha" and ((gx<=1 and (gz==17 or gz==18)) or (sx<=3 and (sz==17 or sz==18)))
                and (o.id=="ondas_portao" or o.id=="izumo" or o.id=="kotetsu") then story=true end
              if md.name=="costa_ondas" and group=="triggers" and gx>=12
                and (o.id=="ond_cabeceira" or o.id=="ond_chegada_costa") then story=true end
              -- Kabuto leaves after the conversation. Only pass his old tile on the outbound leg.
              if md.name=="tsukimi_b2f" and sx>=23 and gx>=30 and gz==20 and o.id=="kabuto_npc" then story=true end
              if md.name=="tsukimi_b2f" and group=="triggers" and o.id=="kabuto_gate" and gx>=23 then story=true end
              if md.name=="ponte_ondas" and group=="triggers" and
                (o.id=="ond_nevoa" or o.id=="ond_espelhos" or o.id=="ond_arena_saida" or o.id=="ond_andaime") then story=true end
              if md.name=="estrada_ondas" and group=="triggers" and
                (o.id=="ond_poca" or o.id=="ond_clareira" or o.id=="ond_saida_norte") then story=true end
            end
            -- Westbound Great Bridge quest crosses the bridgehead story strip.
            if mission and mission~=control.patrol and md.name=="costa_ondas" and group=="triggers"
              and o.id=="ond_cabeceira" and sx>=12 and gx<=1 then story=true end
            -- On the return through B2F the old Kabuto encounter is gone.
            if mission and mission~=control.patrol and md.name=="tsukimi_b2f" and sx>=23 and gx<23
              and (o.id=="kabuto_gate" or o.id=="kabuto_npc") then story=true end
            -- The station story strip spans the road to Route 10.
            if mission and mission~=control.patrol and md.name=="karakura" and group=="triggers"
              and o.id=="k_a1" and ((sx>=12 and gx<12) or (sx<=12 and gx>12)) then story=true end
            -- Farm returns only cross eastbound.
            if mission and mission==control.patrol and md.name=="karakura" and group=="triggers"
              and o.id=="k_a1" and sx<=12 and gx>12 then story=true end
            -- Verified northbound walk from the dock to Sabaody. Keep solid tiles blocked.
            if mission and mission==control.travelWalk and md.name=="sab_estaleiro" and group=="triggers"
              and gz<sz and allowTrainers and (o.id=="cais_coating" or o.id=="sentomaru_bloqueio" or o.id=="pacifista_olho") then story=true end
            -- Static plaza blockers remain in MapData after the cutscene clears.
            if mission and mission==control.travelWalk and md.name=="usj_praca" and allowTrainers
              and (group=="triggers" or group=="npcs") then story=true end
            if mission and mission==control.travelWalk and md.name=="karakura" and group=="triggers"
              and (o.id=="k_a1" or o.id=="k10_ren" or o.id=="k10_gojo") then story=true end
            -- Last resort for Dex travel only. Old actors can disappear after quests.
            -- Never cross solid tiles, disabled exits, or a tile that stopped this walk.
            if mission and mission==control.travelWalk and control.travel and control.travel.hunt
              and allowTrainers and allowGrass and (group=="triggers" or group=="npcs")
              and o.id and o.id~="link_portal" then story=true end
            if mission and (mission==control.trialWalk or (mission==control.travelWalk and md.name=="hashira_campo" and allowTrainers)) and group=="triggers" and o.id=="htc_chegada" then story=true end
            if mission and mission==control.storyRoute and group=="triggers" and allowTrainers and (
              (md.name=="ryugu_trono" and o.id=="gz:carcereiro_trono")
              or (md.name=="ryugu_oeste" and o.id=="gz:pirata_oeste" and gx==10)) then story=true end
            if not story and o.x and o.y and not (mission and mission~=control.patrol and md.name=="cor_minas" and o.id=="cor2_final") and not (o.id=="cor2_queda" and bridges[index(o.x,o.y)]) and not (mission and mission~=control.patrol and group=="triggers" and (tostring(o.id):sub(1,3)=="tr:" or (allowTrainers and (o.id=="mata_pixie" or o.id=="mata_ren")))) then ban[index(o.x,o.y)]=true end
        end
    end
    local q,from,head={start},{[start]=start},1
    while head<=#q and not from[goal] do
        local k=q[head]
        head=head+1
        for _,n in ipairs({k-1,k+1,k-w,k+w}) do
            if n>=1 and n<=w*md.h and not from[n] and not blocked[n] and not ban[n]
              and (not grass or n==goal or grass:sub(n,n)=="0")
              and (math.abs(n-k)==w or math.floor((n-1)/w)==math.floor((k-1)/w))
              -- Hosu's north road opens after the story even though the catalog still shows a barrier.
              and (md.solid:sub(n,n)=="0" or n==gardenGate or (mission and mission==control.travelWalk and md.name=="hosu" and n==index(30,5))
                or (mission and mission==control.travelWalk and md.name=="glicinias" and sz<=1 and (n==index(9,2) or n==index(10,2)))) then
                q[#q+1]=n
                from[n]=k
            end
        end
    end
    if not from[goal] then
        if road and not allowTrainers then return plan(md,sx,sz,gx,gz,blocked,true,allowGrass) end
        if grass then return plan(md,sx,sz,gx,gz,blocked,false,true) end
        -- Floors without a grass mask still need the story-actor fallback.
        if not allowGrass and mission and mission==control.travelWalk and control.travel and control.travel.hunt then
          return plan(md,sx,sz,gx,gz,blocked,true,true)
        end
        return nil
    end
    local path={}
    local k=goal
    while k~=start do
        table.insert(path,1,{x=(k-1)%w,z=math.floor((k-1)/w),id=k})
        k=from[k]
    end
    return path
end
local a=game.ReplicatedStorage.AventuraAnime
local maps=require(a.MapData)
local origins=require(a.Client.Overworld3D).ORIGIN
local root=LP.Character.HumanoidRootPart
local function onMap(name)
    return workspace:FindFirstChild("Mapa3D_"..name) and (root.Position-origins[name]).Magnitude<500
end
local function key(k,time,check,continuous)
    if not allowed() or not check() then return false end
    local release=control.key(k)
    local ok,err=pcall(function()
        local untilTime=os.clock()+time
        repeat task.wait() until os.clock()>=untilTime or not allowed() or not check()
    end)
    release()
    if not ok then error(err) end
    if not continuous then task.wait(mission and mission~=control.patrol and time>=.24 and .045 or .11) end
    return allowed()
end
local function walk(name,target,exitKey)
    local md,origin=maps[name],origins[name]
    local function idle() return onMap(name) and not chestBlocked() end
    local function tile(p) return math.floor((p.X-origin.X)/4),math.floor((p.Z-origin.Z)/4) end
    local tx,tz=tile(target)
    local blocked={}
    local bumps=0
    local questWalk=mission and mission~=control.patrol
    for i=1,60 do
        if not allowed() or not idle() then return false,"Interrupted" end
        local pos=root.Position
        local x,z=tile(pos)
        local trial=mission and mission==control.trialWalk and control.trials
        if trial then trial.tile=x..","..z end
        local path=plan(md,x,z,tx,tz,blocked)
        if not path then return false,"No clear route" end
        local riding=LP and LP.Character and LP.Character.FindFirstChild and LP.Character:FindFirstChild("AA_Montaria")
        local gx,gz=target.X,target.Z
        if #path>0 then
            local v=path[1]
            for j=2,math.min(#path,questWalk and 48 or 4) do
                if path[j].x~=x and path[j].z~=z then break end
                v=path[j]
            end
            gx,gz=origin.X+4*v.x+2,origin.Z+4*v.z+2
        end
        local dx,dz=gx-pos.X,gz-pos.Z
        if #path==0 then
            if mission and mission==control.patrol then return true end
            -- On a doorway approach tile, only the sideways error matters.
            if math.max(math.abs(dx),math.abs(dz))<.85 then return true end
            if (exitKey==Enum.KeyCode.W or exitKey==Enum.KeyCode.S) and math.abs(dx)<.85 then return true end
            if (exitKey==Enum.KeyCode.A or exitKey==Enum.KeyCode.D) and math.abs(dz)<.85 then return true end
        end
        local horiz=math.abs(dx)>math.abs(dz)
        if #path>0 then
            horiz=path[1].x~=x
            if math.abs(horiz and dz or dx)>1.15 then horiz=not horiz end
        end
        local amount=horiz and dx or dz
        local k=horiz and (amount<0 and Enum.KeyCode.A or Enum.KeyCode.D) or (amount<0 and Enum.KeyCode.W or Enum.KeyCode.S)
        if questWalk and #path>0 and math.abs(amount)>2 then
            local sign=amount<0 and -1 or 1
            local progressAt,last=os.clock(),math.abs(amount)
            local function moving()
                if not idle() then return false end
                local here=root.Position
                local remaining=sign*(horiz and (gx-here.X) or (gz-here.Z))
                if remaining<last-.35 then progressAt,last=os.clock(),remaining end
                return remaining>(riding and .88 or .65) and os.clock()-progressAt<.55
            end
            if not key(k,math.min(18,math.abs(amount)/9+.4),moving,true) then return false,"Interrupted" end
        elseif not key(k,math.min(.95,math.abs(amount)/16),idle) then return false,"Stopped" end
        if not allowed() or not idle() then return false,"Interrupted" end
        if trial and (root.Position-pos).Magnitude<.45 and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen then
            trial.flipInput=not trial.flipInput
            trial.stalls=(trial.stalls or 0)+1
            report("No movement / switching from "..(trial.input or "default input"))
            local function probe()
                return idle() and (root.Position-pos).Magnitude<math.min(2,math.abs(amount)*.7)
            end
            if not key(k,.48,probe,true) or not idle() then return false,"Interrupted" end
        end
        if (root.Position-pos).Magnitude<.45 then
            if mission and mission==control.patrol then return false,"Path obstructed" end
            bumps=bumps+1
            if not path[1] or bumps>5 then return false,"Path obstructed" end
            -- Movement is briefly locked while the trial result appears.
            if mission and mission==control.trialWalk and bumps<=2 then
                task.wait(.25)
            else
                blocked[path[1].id]=true
            end
        end
    end
    return false,"Walk timed out"
end
local function cross(from,to,button,span)
    for i=1,2 do
        if not allowed() then return false end
        if onMap(from) and not chestBlocked() then
            key(button,math.min(1.25,.36+.25*((span or 1)-1)),function() return onMap(from) and not chestBlocked() end)
        end
        for j=1,22 do
            if not allowed() then return false end
            if onMap(to) then task.wait(mission and mission~=control.patrol and .22 or .65) return true end
            task.wait(.1)
        end
    end
    return false
end
local function tile(name,x,z)
    return origins[name]+Vector3.new(x*4+2,3,z*4+2)
end
local function leave(center,zone,saved)
    local exit
    for _,v in ipairs(maps[center].exits) do
        if v.to==zone and v.dir=="down" then exit=v end
    end
    if not exit then return false,"No return door" end
    local ok,why=walk(center,tile(center,exit.x,exit.y-1))
    if not ok then return false,why end
    if not cross(center,zone,Enum.KeyCode.S) then return false,"Exit not confirmed" end
    return walk(zone,saved)
end

local function letters(root)
  local t={}
  if not root then return "" end
  for _,x in ipairs(root:GetDescendants()) do
    if x:IsA("ImageLabel") and x.Parent.Name=="Miolo" and x.Visible and x.Parent.Visible then
      table.insert(t,x.ImageRectOffset.X..":"..x.ImageRectOffset.Y)
    end
  end
  return table.concat(t,",")
end

    if mission then return mission(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross) end
    local zone,door
    for _,model in ipairs(workspace:GetChildren()) do
        local id=model.Name:match("^Mapa3D_(.+)$")
        if id and maps[id] and origins[id] and onMap(id) then
            for _,w in ipairs(maps[id].warps or {}) do
                if w.to and w.to:match("^center_") and w.dir=="up" and origins[w.to] and maps[w.to] then
                    zone,door=id,w
                    break
                end
            end
        end
    end
    local inside=false
    if not door then
        for _,model in ipairs(workspace:GetChildren()) do
            local id=model.Name:match("^Mapa3D_(center_.+)$")
            if id and maps[id] and origins[id] and onMap(id) then
                for _,exit in ipairs(maps[id].exits or {}) do
                    if exit.dir=="down" and maps[exit.to] and origins[exit.to] then
                        for _,entry in ipairs(maps[exit.to].warps or {}) do
                            if entry.to==id then
                                inside=true zone=exit.to door=entry
                                break
                            end
                        end
                    end
                    if inside then break end
                end
            end
        end
    end
    local startZone,returnLink,startingPoint
    if not door and onMap("gyo_coral") then
        startZone="gyo_coral"
        startingPoint=root.Position
        local west
        for _,w in ipairs(maps[startZone].exits) do
            if w.to=="gyojin" and w.dir=="up" then west=w break end
        end
        if west then
            for _,w in ipairs(maps.gyojin.exits) do
                if w.to==startZone and w.x==west.tx then returnLink=w end
            end
            for _,w in ipairs(maps.gyojin.warps) do
                if w.to=="center_gyojin" then zone,door="gyojin",w end
            end
            if not returnLink or not door then return false,"No safe nurse route" end
            report("Returning to Fish-Man Island for healing")
            local reached,reason=walk(startZone,tile(startZone,west.x,west.y+1))
            if not reached then return false,reason end
            if not cross(startZone,zone,Enum.KeyCode.W) then return false,"Town entrance not confirmed" end
        end
    end
    if not door then return false,"No local healing center found" end
    local center=door.to
    local desk
    for _,s in ipairs(maps[center].signs or {}) do
        if s.id=="heal" and (not desk or s.x==door.tx) then desk=s end
    end
    if not desk then return false,"No verified healing desk" end
    local saved=root.Position
    local ok,why
    if not inside then
    report("Walking to healing center")
    ok,why=walk(zone,tile(zone,door.x,door.y+1))
    if not ok then return false,why end
    if not cross(zone,center,Enum.KeyCode.W) then return false,"Entrance not confirmed" end
    end
    report("Walking to the nurse")
    ok,why=walk(center,tile(center,desk.x,desk.y+1))
    if not ok then return false,why end
    local function safe()
        return onMap(center) and not chestBlocked()
    end
    key(Enum.KeyCode.W,.065,safe)
    local c=getCanvas()
    local prompt=c:FindFirstChild("AvisoInteracao")
    if not prompt or not prompt.Visible or not safe() then return false,"No interaction at desk" end
    report("Waiting for nurse")
    key(Enum.KeyCode.E,.08,safe)
    local confirmed=false
    local last,quiet=nil,0
    local deadline=os.clock()+30
    while allowed() and onMap(center) and os.clock()<deadline do
        task.wait(.12)
        local d=c:FindFirstChild("Dialog")
        if not d then return false,"Dialog unavailable" end
        for _,n in ipairs({"Escolha","Confirmar","AprenderGolpe"}) do
            local v=d:FindFirstChild(n)
            if v and v.Visible then return false,"Manual choice needed" end
        end
        local dia=d:FindFirstChild("Dialogo")
        local box=dia and dia:FindFirstChild("Caixa")
        if box and dia.Visible and box.Visible then
            quiet=0
            local arrow=box:FindFirstChild("Seta",true)
            if arrow and arrow.Visible then
                local text=letters(box)
                -- English pixel text: "All done! Your team is fully rested."
                if text:find("1:67,180:94,180:94,127:94,14:94,1:94,485:67,304:94,309:67,14:94,49:94,27:94,187:94,485:67,461:67,498:67,164:94,38:94,140:94,49:94,180:94,180:94,237:94,27:94,485:67,38:94,187:94,485:67,127:94",1,true) then
                    confirmed=true
                end
                if text~=last then
                    last=text
                    key(Enum.KeyCode.E,.08,function() return onMap(center) and box.Visible and arrow.Visible end)
                end
            end
        elseif confirmed then
            quiet=quiet+1
            if quiet>=9 and safe() then
                matchup.empty={}
                local rec={event="zone_nurse",zoneSchema=1,confirmed=true,zone=center}
                matchup.history:zoneRecord(matchup.history,rec)
                matchup.history:event("zone_nurse",{zoneSchema=1,confirmed=true,zone=center})
                if inside then return true,"HP and PP restored at center" end
                report("HP and PP restored. Returning")
                local returned,reason=leave(center,zone,saved)
                if not returned then return false,"Healed. Return stopped: "..tostring(reason) end
                if startZone then
                    report("Returning to Coral Hill")
                    local reached,why=walk(zone,tile(zone,returnLink.x,returnLink.y-1))
                    if not reached then return false,why end
                    if not cross(zone,startZone,Enum.KeyCode.S) then return false,"Coral Hill entrance not confirmed" end
                    reached,why=walk(startZone,startingPoint)
                    if not reached then return false,why end
                end
                return true,"Healed and back at start"
            end
        end
    end
    return false,confirmed and "Healed. Check dialogue" or "Heal not confirmed"
end

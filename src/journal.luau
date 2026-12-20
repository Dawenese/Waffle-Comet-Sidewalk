-- Local battle journal. No UI objects, chat or account credentials are serialized.
do
  local h={rows={},finishes={},roots={},samples=0,count=0,serial=0,enabled=true}
  matchup.history=h control.history=h
  function h:status()
    if self.label then
      self.label.Text=(self.failed and "Save error" or self.path and "Logging" or "Session only").."  /  "..self.samples.." samples"
    end
  end
  function h:append(path,record)
    if not self.path then return end
    local ok=pcall(function()
      local line=self.json:JSONEncode(record).."\n"
      if isfile(path) then appendfile(path,line) else writefile(path,line) end
    end)
    if not ok and not self.failed then
      self.failed=true self:status()
      log("Battle history write failed. Check local storage.")
    end
    return ok
  end
  h.catchData={} h.catchCount=0 h.catchScale=1
  function h:catchKey(hero,foe,level,id,eff)
    if hero and foe and level and id and eff then return table.concat({hero,foe,level,id,eff},"/") end
  end
  -- Keep a move tied to the actor who actually used it, including enemy-first turns.
  h.blocks={} h.liveBlocks={} h.resists={} h.proven={} h.enemyMoves={}
  -- Replay explicit enemy actions only. Never attribute the next ally move to the enemy.
  function h:learnThreat(bank,a,event,text)
    local hit=a.enemy
    if not hit or not a.enemyMove then return end
    if event=="enemy_miss" or event=="failed_action" or event=="opponent_ko" then a.enemy=nil return end
    local strong=text=="itssupereffective"
    local weak=text=="itsnotveryeffective"
    local ko=event=="knockout" and text==a.who:gsub("[^%a]","").."fainted"
    if not (strong or weak or ko) then return end
    bank.threats=bank.threats or {}
    local key=a.foe.."/"..a.who
    local data=bank.threats[key] or {}
    bank.threats[key]=data
    local r=data[a.enemyMove] or {strong=0,weak=0,ko=0}
    data[a.enemyMove]=r
    if ko then r.ko=r.ko+1 a.enemy=nil
    elseif not a.rated then
      a.rated=true
      if strong then r.strong=r.strong+1 else r.weak=r.weak+1 end
    end
  end
  function h:threat(foe,who)
    if not self.enabled or not foe or not who then return 1 end
    local worst,label=1,nil
    local function read(bank,name,weight)
      local t=bank and bank.threats and bank.threats[plain(name).."/"..who]
      for move,r in pairs(t or {}) do
        local risk=1+weight*(math.min(.55,math.max(0,r.strong-r.weak)*.32)+math.min(.4,r.ko*.22))
        if risk>worst then worst=risk label=move end
      end
    end
    read(self,foe.name,1)
    if prefs.shared~=false then read(self.shared,foe.name,.65) end
    if foe.origin then
      read(self,foe.origin.name,.5)
      if prefs.shared~=false then read(self.shared,foe.origin.name,.35) end
    end
    return worst,label
  end
  -- Learn categories from actual badges and actor-matched dialogue, never from model predictions.
  function h:typeVote(bank,foe,kind,n,ref)
    if type(foe)~="string" or foe=="" or foe=="?" or #foe>100 or type(kind)~="string"
      or type(n)~="number" or n<=0 or n>16 or not ref then return end
    local key=plain(foe).."/"..kind
    bank.typeVotes=bank.typeVotes or {}
    local row=bank.typeVotes[key] or {n=0}
    bank.typeVotes[key]=row
    local group=n>1 and 2 or n<1 and .5 or 1
    if row.group and row.group~=group then row.conflict=true return end
    row.group=group
    if row.first~=ref and row.n<2 then row.first=row.first or ref row.n=row.n+1 end
  end
  function h:typeHint(foe,kind)
    if not self.enabled or control.capture or not foe or not foe.name or not kind
      or (not foe.formId and next(foe.forms or {})) then return end
    local key=plain(foe.name).."/"..kind
    local a=self.typeVotes and self.typeVotes[key]
    local b=prefs.shared~=false and self.shared and self.shared.typeVotes and self.shared.typeVotes[key]
    if (a and a.conflict) or (b and b.conflict) or (a and b and a.group~=b.group) then return end
    if a and a.n>=2 then return a.group,"observed" end
    if b and b.n>=2 then return b.group,"shared" end
    if a and b and a.first~=b.first then return a.group,"combined" end
  end
  function h:trackResult(bank,v,live)
    if not v.session or not v.battle or not v.turn then return end
    local ev=v.event
    if ev=="move_attempt" then
      bank.pendingMove=nil
      if v.capture or v.target or type(v.hero)~="string" or type(v.foe)~="string"
        or type(v.move)~="string" or not Moves[v.move] then return end
      local who=v.hero:match("^([^|]+)|")
      if not who or v.foe=="" or v.foe=="?" then return end
      local ref=tostring(v.session)..":"..tostring(v.battle)..":"..tostring(v.turn)
      local learn=v.mode~="raid" and not v.targets
      if learn and type(v.formEvidence)=="table" and type(v.options)=="table" then
        for _,o in ipairs(v.options) do
          local m=type(o)=="table" and Moves[o.move]
          if m and m.cat~="sta" and m.type and o.type==m.type and not o.excluded then
            self:typeVote(bank,v.foe,m.type,v.formEvidence[m.type],ref)
          end
        end
      end
      bank.pendingMove={ref=learn and ref,session=v.session,battle=v.battle,turn=v.turn,who=plain(who),
        foe=plain(v.foe),id=v.move,key=plain(v.foe).."/"..v.move}
      return
    end
    local a=bank.pendingMove
    if not a or a.session~=v.session or a.battle~=v.battle or a.turn~=v.turn then return end
    local text=type(v.glyphText)=="string" and plain(v.glyphText):gsub("[^%a]","") or ""
    if ev=="move_message" then
      local actor,move=text:match("^(.-)used(.+)$")
      a.ours=actor and actor==a.who:gsub("[^%a]","")
      a.enemy=nil
      if actor and not a.ours then
        local name=actor:gsub("^thefoes",""):gsub("^thewild",""):gsub("^theopposing",""):gsub("^enemy","")
        if name==(a.foe:match("^[^@]+") or ""):gsub("[^%a]","") and #move>1 then
          a.enemyMove=move a.rated=nil
          a.enemy=a.foe.."/"..move
          if live then self.enemyMoves[a.enemy]=true end
        end
      end
    elseif ev=="failed_action" then
      local target=text:match("^itdoesntaffect(.+)$") or text:match("^ithasnoeffecton(.+)$")
      if not target then return end
      local foe=target:match("^thefoes(.+)$") or target:match("^thewild(.+)$") or target:match("^theopposing(.+)$") or target:match("^enemy(.+)$")
      if a.ours and foe and foe==(a.foe:match("^[^@]+") or ""):gsub("[^%a]","") then
        bank.blocks=bank.blocks or {} bank.blocks[a.key]=true
        if live then
          self.liveBlocks[a.key]=true
          log("Immune: "..a.foe.." / "..(names[a.id] or a.id))
        end
      elseif a.enemy and not foe and target==a.who:gsub("[^%a]","") then
        bank.resists=bank.resists or {} bank.resists[a.enemy.."/"..a.who]=true
      end
    elseif (ev=="sample" or (ev=="full_hp_result" and v.oneShot==true)) and bank==self then
      self.proven[a.key]=true
    end
    if ev=="move_message" then
      a.credit=a.ours and a.ref and Moves[a.id].cat~="sta"
    elseif ev=="dialogue" and a.credit and (text=="itssupereffective" or text=="itsnotveryeffective") then
      self:typeVote(bank,a.foe,Moves[a.id].type,text=="itssupereffective" and 2 or .5,a.ref)
      a.credit=nil
    elseif ev=="failed_action" or ev=="player_miss" or ev=="opponent_ko" or ev=="knockout" then
      a.credit=nil
    end
    if ev~="move_message" then self:learnThreat(bank,a,ev,text) end
  end
  function h:blocked(foe,id,ui)
    if not foe or not foe.name or not id then return false end
    local key=plain(foe.name).."/"..id
    if self.liveBlocks[key] then return true end
    if ui or self.proven[key] or not self.enabled then return false end
    return self.blocks[key] or (prefs.shared~=false and self.shared and self.shared.blocks and self.shared.blocks[key])
  end
  function h:resisted(who,foe)
    if not self.enabled or not foe or not foe.name then return false end
    local prefix=plain(foe.name).."/"
    for move in pairs(self.enemyMoves) do
      if move:sub(1,#prefix)==prefix then
        local key=move.."/"..plain(who)
        if self.resists[key] or (prefs.shared~=false and self.shared and self.shared.resists and self.shared.resists[key]) then return true end
      end
    end
    return false
  end
  function h:observeCatch(v)
    if not v.session or not v.battle or not v.turn then return end
    local k=v.event
    if k=="move_attempt" then
      self.catchPending=nil
      if v.target or v.secondary or v.hits~=1 or not v.expected or v.expected<=0 then return end
      local key=self:catchKey(v.hero,v.foe,v.level,v.move,v.effectiveness)
      if not key then return end
      local g=self.catchData[key] or {n=0,peak=0,low=1}
      self.catchData[key]=g
      self.catchPending={v=v,g=g}
      return
    end
    local p=self.catchPending
    if not p then return end
    local a,g=p.v,p.g
    if a.session~=v.session or a.battle~=v.battle or a.turn~=v.turn then return end
    if k=="opponent_ko" then g.ko=true
    elseif k=="defense_seen" or k=="player_miss" or k=="failed_action" then p.skip=true
    elseif k=="pp_confirmed" then
      self.catchPending=nil
      local n=v.netEnemyLoss
      if not p.skip and not v.excluded and a.move==v.move and a.pp and a.pp-1==v.pp
        and n and n>0 and v.enemyHP and v.enemyHP>0 and a.enemyHP and a.enemyHP<=1
        and math.abs(a.enemyHP-v.enemyHP-n)<.001 then
        self.catchCount=self.catchCount+1
        self.catchScale=math.max(self.catchScale,n/a.expected)
        g.n=g.n+1 g.peak=math.max(g.peak,n) g.low=math.min(g.low,n)
      end
    end
  end
  -- The catalog describes static maps. Only an observed arrival counts as a visit.
  function h:zoneRecord(bank,v)
    if v.zoneSchema~=1 then return end
    local function id(k) return type(k)=="string" and #k<=96 and k:match("^[%w_%-]+$") end
    local k=v.zone
    if not id(k) then return end
    if v.event=="zone_map" then
      local m=v.map
      if type(m)~="table" or m.name~=k or (m.title~=nil and (type(m.title)~="string" or #m.title>180))
        or type(m.w)~="number" or type(m.h)~="number" or m.w%1~=0 or m.h%1~=0
        or m.w<1 or m.h<1 or m.w*m.h>131072 or type(m.solid)~="string" or #m.solid~=m.w*m.h then return end
      bank.zoneMaps=bank.zoneMaps or {}
      local old=bank.zoneMaps[k]
      if not old then
        if (bank.zoneCount or 0)>=1024 then return end
        bank.zoneCount=(bank.zoneCount or 0)+1
      elseif (tonumber(old.time) or 0)>=(tonumber(v.time) or 0) then return end
      bank.zoneMaps[k]=v
    elseif v.event=="zone_nurse" and v.confirmed==true and k:match("^center_") then
      bank.nurses=bank.nurses or {}
      bank.nurses[k]=true
    elseif v.event=="zone_walk" and type(v.points)=="table" and #v.points<=60 and #v.points>0 then
      for _,pt in ipairs(v.points) do
        if type(pt)~="table" then return end
        for i=1,3 do if type(pt[i])~="number" or pt[i]%1~=0 or pt[i]<0 or pt[i]>4096 then return end end
      end
      bank.walks=bank.walks or {}
      local paths=bank.walks[k] or {}
      bank.walks[k]=paths
      if #paths>=64 then table.remove(paths,1) end
      paths[#paths+1]=v.points
    elseif v.event=="zone_visit" then
      bank.visited=bank.visited or {}
      if not bank.visited[k] then bank.visited[k]=true bank.visitCount=(bank.visitCount or 0)+1 end
    elseif v.event=="zone_cross" and id(v.from) and v.from~=k and v.confirmed==true then
      local x,y=v.x,v.y
      if type(x)~="number" or type(y)~="number" or x%1~=0 or y%1~=0 or x<0 or y<0 or x>2048 or y>2048 then return end
      bank.crossings=bank.crossings or {}
      local key=table.concat({v.from,k,x,y},"/")
      if not bank.crossings[key] then bank.crossings[key]=true bank.crossCount=(bank.crossCount or 0)+1 end
    end
  end
  function h:zoneLabel(k)
    if self.nurses and self.nurses[k] then return "Nurse confirmed" end
    if self.walks and self.walks[k] then return "Walk recorded" end
    if self.visited and self.visited[k] then return "Visited" end
    local p=prefs.shared~=false and self.shared
    if p and p.walks and p.walks[k] then return "Friend route" end
    if p and p.visited and p.visited[k] then return "Friend visited" end
    return "Map only"
  end
  function h:gateBonus(from,to,x,y)
    local k=table.concat({from,to,x,y},"/")
    if self.crossings and self.crossings[k] then return 2 end
    local p=prefs.shared~=false and self.shared
    return p and p.crossings and p.crossings[k] and 1 or 0
  end
  function h:zoneLoop()
    if not self.path or not workspace or not game.ReplicatedStorage then return end
    local a=game.ReplicatedStorage.AventuraAnime
    if not a or not a.MapData then return end
    local maps=require(a.MapData)
    local origins=require(a.Client.Overworld3D).ORIGIN
    local craft=require(a.CraftData)
    local drops,ids={},{}
    for key,item in pairs(craft.MAT or {}) do
      if item.reg then
        drops[item.reg]=drops[item.reg] or {}
        table.insert(drops[item.reg],{id=key,name=item.en,kind=item.k})
      end
    end
    for k,m in pairs(maps) do if type(m)=="table" and m.name==k then ids[#ids+1]=k end end
    table.sort(ids)
    local function catalog(day)
      local count=0
      for _,k in ipairs(ids) do
        if not alive or self.failed or day~=os.date("!%Y-%m-%d") then return end
        local region=craft.MAPA_REG[k]
        self:event("zone_map",{zoneSchema=1,zone=k,map=maps[k],region=region,materials=drops[region],
          referenceOnly=true,placeVersion=game.PlaceVersion})
        count=count+1
        if count%8==0 then task.wait(.05) end
      end
      if alive and not self.failed then
        local ok,crossings=pcall(function() return require(a.Client.RedeViagem).TRAVESSIAS end)
        self:event("zone_catalog_end",{zoneSchema=1,count=count,placeVersion=game.PlaceVersion,build=control.build,
          crossings=ok and crossings or nil})
        log("Zone log: "..count.." maps saved")
      end
    end
    local day,last,previous,seen
    local trail,started={},0
    local function flush(reason,to)
      if last and #trail>0 then
        local rec={event="zone_walk",zoneSchema=1,zone=last,points=trail,reason=reason,to=to,placeVersion=game.PlaceVersion}
        self:zoneRecord(self,rec)
        self:event("zone_walk",rec)
      end
      trail={} started=os.clock()
    end
    while alive and self.path and not self.failed do
      local today=os.date("!%Y-%m-%d")
      if day~=today then
        flush('day') day=today last=nil previous=nil seen=nil
        if self.zoneDay~=today then
          self.zoneDay=today
          task.spawn(function()
            local ok=pcall(catalog,today)
            if not ok and alive then log("Zone catalog incomplete") end
          end)
        end
      end
      local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
      local k,x,y
      if root then
        for _,model in ipairs(workspace:GetChildren()) do
          local id=model.Name:match("^Mapa3D_(.+)")
          if id and maps[id] and origins[id] then
            local pos=root.Position-origins[id]
            local tx,ty=math.floor(pos.X/4),math.floor(pos.Z/4)
            if tx>=0 and ty>=0 and tx<maps[id].w and ty<maps[id].h then k,x,y=id,tx,ty break end
          end
        end
      end
      if k and k==seen then
        if k~=last then
          flush('transition',k)
          local visit={zoneSchema=1,zone=k,x=x,y=y,from=last,goal=control.travel and control.travel.goal}
          self:zoneRecord(self,{event="zone_visit",zoneSchema=1,zone=k})
          self.zone=k
          self:event("zone_visit",visit)
          if last and previous and os.clock()-previous.at<5 and previous.char==LP.Character then
            local best,minDist=nil,4
            for _,edge in ipairs(control.zoneEdges(last,maps[last])) do
              if edge.to==k then
                local d=math.abs(previous.x-edge.x)+math.abs(previous.y-edge.y)
                if d<minDist then best,minDist=edge,d end
              end
            end
            if best then
              local rec={event="zone_cross",zoneSchema=1,confirmed=true,zone=k,from=last,
                x=best.x,y=best.y,approachX=previous.x,approachY=previous.y,entryX=x,entryY=y,bus=best.bus,need=best.need}
              self:zoneRecord(self,rec)
              self:event("zone_cross",rec)
            else
              self:event("zone_transition_observed",{zoneSchema=1,zone=k,from=last,approachX=previous.x,approachY=previous.y,entryX=x,entryY=y,confirmed=false})
            end
          end
          last=k
        end
        local prev=trail[#trail]
        if prev and (previous.char~=LP.Character or math.abs(prev[1]-x)+math.abs(prev[2]-y)>7 or os.clock()-previous.at>2) then
          flush("gap") prev=nil
        end
        if not prev or x~=prev[1] or y~=prev[2] then
          if not prev then started=os.clock() end
          trail[#trail+1]={x,y,math.floor((os.clock()-started)*100)}
        end
        if #trail>=60 or (#trail>0 and os.clock()-started>=10) then flush("sample") end
        previous={x=x,y=y,at=os.clock(),char=LP.Character}
      end
      seen=k
      task.wait(.3)
    end
  end
  -- Small, shareable trace. Never include chat, player names or account IDs.
  function control.dexDiag(kind,reason)
    if not h.path or not h.json then return end
    local ok=pcall(function()
      local z,t=control.hunt,control.travel
      local cap=control.capture
      local row={event=kind,reason=reason,time=os.time(),build=control.build,placeVersion=game.PlaceVersion,
        zone=h.zone,goal=t and t.goal,edge=t and t.edge,fail=t and t.fail,transfer=t and t.portal,
        target=z and z.id,area=z and z.area,caught=control.collection and control.collection.count,
        battle=h.active,mode=h.mode,farm=control.farm,returning=not not control.returning,
        species=cap and cap.unique,attempt=cap and cap.throws,orb=cap and cap.orb,
        running=enabled,blocked=control.dexBlocked and control.dexBlocked() or false}
      local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
      local origin=h.zone and require(game.ReplicatedStorage.AventuraAnime.Client.Overworld3D).ORIGIN[h.zone]
      if root and origin then
        local p=root.Position-origin
        local md=require(game.ReplicatedStorage.AventuraAnime.MapData)[h.zone]
        if md and p.X>=0 and p.Z>=0 and p.X<md.w*4 and p.Z<md.h*4 then
          row.x=math.floor(p.X/4) row.y=math.floor(p.Z/4)
        else row.transition=true end
      end
      local path=h.path..os.date("!%Y-%m-%d").."-dex.jsonl"
      local line=h.json:JSONEncode(row).."\n"
      if isfile(path) then appendfile(path,line) else writefile(path,line) end
    end)
    if not ok and not h.diagFailed then h.diagFailed=true log("Dex diagnostic write failed") end
  end
  -- Replay only local single battles. A trial completion identifies its ruleset.
  function h:trialRecord(v)
    if not v.session then return end
    local e=v.event
    -- Store confirmed full-health results separately from cleanup KOs.
    if v.zone~="hashira_campo" then
      if e=="move_attempt" then
        self.soloShot=nil
        if not v.capture and not v.targets and not v.target and v.mode~="raid" and v.enemyHP==1 then
          self.soloShot={session=v.session,battle=v.battle,turn=v.turn,hero=v.hero,foe=v.foe,level=v.level,move=v.move}
        end
      elseif e=="full_hp_result" then
        local a=self.soloShot
        if a and a.session==v.session and a.battle==v.battle and a.turn==v.turn and a.move==v.move then
          self.soloShot=nil
          self:addShot(self,a,v.oneShot)
        end
      end
      return
    end
    if e=="battle_start" then
      self.runLog={session=v.session,battle=v.battle,pairs={},order={}}
      return
    end
    local run=self.runLog
    if not run or v.session~=run.session then return end
    if e=="trial_complete" then
      self.runLog=nil
      if not run.closed or type(v.trial)~="string" or #run.order==0 then return end
      self.trialBooks=self.trialBooks or {}
      local book=self.trialBooks[v.trial] or {rows={},nextFoe={}}
      self.trialBooks[v.trial]=book
      for _,row in pairs(run.pairs) do
        if row.shot~=nil then self:addShot(book,row,row.shot) end
        if row.result then
          local a=book.rows[row.id] or {n=0,wins=0}
          if a.n>=12 then a.n=a.n*.75 a.wins=a.wins*.75 end
          a.n=a.n+1 a.wins=a.wins+(row.result=="win" and 1 or 0)
          book.rows[row.id]=a
        end
      end
      for i=2,#run.order do
        local prev,foe=run.order[i-1],run.order[i]
        local link=book.nextFoe[prev]
        book.nextFoe[prev]={name=foe,n=link and link.name==foe and link.n+1 or 1}
      end
      return
    end
    if v.battle~=run.battle then return end
    if e=="battle_end" then run.closed=true return end
    if e=="move_attempt" then
      run.last=nil
      if v.capture or v.target or v.targets or type(v.hero)~="string" or type(v.foe)~="string" or v.foe=="?" then return end
      if run.order[#run.order]~=v.foe then run.order[#run.order+1]=v.foe end
      local id=v.hero.."/"..v.foe
      run.last={turn=v.turn,id=id,hero=v.hero,foe=v.foe,level=v.level,move=v.move,full=v.enemyHP==1}
      run.pairs[#run.pairs+1]=run.last
    elseif e=="full_hp_result" and run.last and run.last.full and run.last.turn==v.turn and run.last.move==v.move then
      run.last.shot=v.oneShot
    elseif run.last and v.turn==run.last.turn and (e=="opponent_ko" or e=="knockout") then
      run.last.result=e=="opponent_ko" and "win" or "loss"
    end
  end
  function h:addShot(bank,a,won)
    if type(a.hero)~="string" or type(a.foe)~="string" or type(a.move)~="string"
      or type(a.level)~="number" or type(won)~="boolean" then return end
    bank.shots=bank.shots or {}
    local key=a.hero.."/"..a.foe.."/"..a.move
    local levels=bank.shots[key] or {}
    bank.shots[key]=levels
    local r=levels[a.level] or {n=0,w=0}
    levels[a.level]=r
    if r.n>=16 then r.n=r.n*.75 r.w=r.w*.75 end
    r.n=r.n+1 r.w=r.w+(won and 1 or 0)
  end
  function h:knownFoe(foe)
    if not foe or foe:find("@",1,true) then return foe end
    local r=control.trials
    local b=r and self.enabled and self.trialBooks and self.trialBooks[r.target]
    local order=self.runLog and self.runLog.order
    local link=b and order and b.nextFoe[order[#order]]
    if link and link.n>=3 and link.name:match("^[^@]+")==foe then return link.name end
    return foe
  end
  function h:shotProof(hero,foe,id,level)
    if not self.enabled or control.capture or not hero or not foe or not level then return end
    local r=control.trials
    local bank=not r and self or self.trialBooks and self.trialBooks[r.target]
    if not bank or not bank.shots then return end
    local levels=bank.shots[hero.."/"..self:knownFoe(foe).."/"..id]
    if not levels then return end
    local n,w=0,0
    for lv=level-1,level+1 do
      local a=levels[lv]
      if a then n=n+a.n w=w+a.w end
    end
    if n>=3 and w/n>=.8 then return w/n,math.floor(n) end
  end
  function h:reserveFactor(hero,foe)
    foe=self:knownFoe(foe)
    local r=control.trials
    local book=r and self.enabled and self.trialBooks and self.trialBooks[r.target]
    if not book or not hero or not foe or control.capture then return 1,"" end
    local row=book.rows[hero.."/"..foe]
    local f,note=1,""
    if row and row.n>=3 then
      f=1+.30*(2*row.wins-row.n)/(row.n+4)
      note=string.format(" | outcomes %+.0f%%",(f-1)*100)
    end
    local link=book.nextFoe[foe]
    if link and link.n>=3 then
      local nextRow=book.rows[hero.."/"..link.name]
      if nextRow and nextRow.wins>=3 and nextRow.wins/nextRow.n>=.75 then
        f=f*.78
        note=note.." | save for "..link.name
      end
    end
    return f,note
  end
  function h:readCatch()
    local losses={}
    if not self.path or type(listfiles)~="function" then return end
    local files=listfiles(self.path)
    if type(files)~="table" then log("Cannot list saved battles") return end
    table.sort(files)
    for _,file in ipairs(files) do
      if file:match("%d%d%d%d%-%d%d%-%d%d%.jsonl$") and not file:find("Imports",1,true) then
        local readable,contents=pcall(readfile,file)
        if not readable or type(contents)~="string" then
          log("Skipped unreadable battle log")
          contents=""
        end
        for line in contents:gmatch("[^\r\n]+") do
          -- Map snapshots are bulky and unused in local battle replay.
          local ok,v=false,nil
          if not line:find('"event":"zone_map"',1,true) then
            ok,v=pcall(self.json.JSONDecode,self.json,line)
          end
          if ok and type(v)=="table" then
            if v.event=="dex_wild_source" and control.learnWild then control.learnWild(v) end
            if v.zoneSchema==1 then
              if v.event=="zone_catalog_end" and v.crossings and v.build==control.build and v.placeVersion==game.PlaceVersion and file:sub(-16)==os.date("!%Y-%m-%d")..".jsonl" then self.zoneDay=os.date("!%Y-%m-%d") end
              if v.event~="zone_map" then self:zoneRecord(self,v) end
            end
            if v.event=="dex_reference" and v.build==control.build and file:sub(-16)==os.date("!%Y-%m-%d")..".jsonl" then self.catalogDay=os.date("!%Y-%m-%d") end
            self:trialRecord(v) self:trackResult(self,v,false) self:observeCatch(v)
            if v.event=="raid_effectiveness" then self:addRaid(v) end
            if v.session and v.battle and type(v.glyphText)=="string" and v.glyphText:find("outofusableanimon",1,true) then
              losses[v.session.."/"..v.battle]=true
            end
          end
        end
      end
    end
    self.catchPending=nil
    local count=0
    for _ in pairs(losses) do count=count+1 end
    if count>0 then log("History: "..count.." team wipeouts confirmed by dialogue") end
  end
  function h:event(kind,t)
    t=t or {}
    if not t.zoneSchema and self.zone then t.zone=t.zone or self.zone end
    t.event=kind t.time=os.time() t.session=self.session or "live" t.battle=self.active
    if kind=="dex_wild_source" then control.dexDiag(kind,t.species) end
    if kind=="zone_route" or kind=="zone_visit" or kind=="captured" or kind=="capture_failed" or kind=="throw_attempt" then
      if control.hunt or control.dexScanning then control.dexDiag(kind,t.result) end
    end
    self:trialRecord(t) self:trackResult(self,t,true)
    if not self.path then return end
    self.serial=self.serial+1 t.seq=self.serial
    self:observeCatch(t)
    self:append(self.path..os.date("!%Y-%m-%d")..".jsonl",t)
  end
  h.groups={}
  function h:group(key,create)
    if not key then return end
    local hero,band,id,eff=key:match("^([^/]+)/.+/(%d+)/([^/]+)/([^/]+)$")
    if not hero then return end
    local target=key:match("^[^/]+/(.+)/%d+/[^/]+/[^/]+$")
    local k=table.concat({hero,band,id,eff},"/")
    if target and target:find("@",1,true) then k=k.."/"..target end
    local group=self.groups[k]
    if not group and create then
      group={n=0,total=0,wins=0,full=0}
      self.groups[k]=group
    end
    return group
  end
  function h:add(k,r)
    if type(k)~="string" or type(r)~="number" or not (r>=.5 and r<=1.5) then return end
    local g=self:group(k,true)
    if g then g.n=g.n+1 g.total=g.total+r end
    local row=self.rows[k] or {n=0,mean=1}
    row.n=row.n+1
    row.low=math.min(r,(row.low or r)+.01)
    row.mean=row.mean+(r-row.mean)/math.min(24,row.n)
    self.rows[k]=row self.samples=self.samples+1
  end
  function h:countFinish(key,ko)
    if type(key)~="string" or type(ko)~="boolean" then return end
    local g=self:group(key,true)
    if g then g.full=g.full+1 if ko then g.wins=g.wins+1 end end
    local r=self.finishes[key] or {wins=0,n=0}
    self.finishes[key]=r
    r.n=r.n+1
    if ko then r.wins=r.wins+1 self.samples=self.samples+1 end
  end
  function h:recordFinish(t,ko)
    if not self.enabled or not t or not t.memoryKey or t.capture or t.noisy or t.recorded or t.duo
      or t.enemy~=1 or (ko and not t.usedConfirmed) then return end
    t.recorded=true
    self:countFinish(t.memoryKey,ko)
    self:append(self.memory,{key=t.memoryKey,ko=ko,time=os.time(),session=self.session,battle=self.active,turn=t.number})
    self:event("full_hp_result",{turn=t.number,oneShot=ko,move=t.id})
    self:status()
  end
  function h:promote(prior,key)
    local root=self.roots[prior] or prior
    if self.roots[key] and self.roots[key]~=root then return end
    self.roots[key]=root
    self:append(self.memory,{hero=key,root=root})
  end
  -- Read-only imports. Rebuilding from the source files keeps imports reversible.
  h.localSessions={}
  function h:sourceTurn(v)
    if type(v.session)~="string" or #v.session>64 or not v.session:match("^[%w%-]+$")
      or self.localSessions[v.session] then return end
    for _,n in ipairs({v.battle or false,v.turn or false}) do
      if type(n)~="number" or n<1 or n>10000000 or n%1~=0 then return end
    end
    return v.session..":"..v.battle..":"..v.turn
  end
  function h:sharedKey(hero,foe,id,eff)
    local key=type(hero)=="string" and hero:match("^([^|/]+)|%d+|%d+$")
    if not key or #hero>100 or type(foe)~="string" or #foe>100 or foe=="" or foe=="?"
      or type(id)~="string" or not Moves[id] or type(eff)~="number" or not (eff>0 and eff<=16) then return end
    return table.concat({plain(key),plain(foe),id,string.format("%.4g",eff)},"/")
  end
  function h:sharedRecord(v,attempts)
    if type(v)~="table" then return end
    local ref=self:sourceTurn(v)
    if not ref then return end
    if v.event=="move_attempt" then
      attempts[ref]=nil
      if v.capture or v.target or type(v.expected)~="number" or not (v.expected>0)
        or type(v.level)~="number" or not (v.level>=1 and v.level<=10000) then return end
      local factor=v.effectiveness
      if not factor and type(v.decision)=="string" then
        factor=tonumber(v.decision:match(" (%d+%.?%d*)x UI") or v.decision:match(" (%d+%.?%d*)x chart"))
      end
      local key=self:sharedKey(v.hero,v.foe,v.move,factor)
      if key then attempts[ref]={key=key,level=tonumber(v.hero:match("|(%d+)|")),band=math.floor(v.level/5),full=v.enemyHP==1} end
      return
    end
    local a,ratio,ko
    if v.event=="sample" or v.event=="full_hp_result" then
      a=attempts[ref]
      if not a then return end
      if v.event=="sample" then ratio=v.ratio elseif a.full then ko=v.oneShot end
    elseif v.event==nil and type(v.key)=="string" and #v.key<320 then
      local hero,foe,band,id,eff=v.key:match("^([^/]+)/(.+)/(%d+)/([^/]+)/([%d%.]+)$")
      local key=self:sharedKey(hero,foe,id,tonumber(eff))
      if not key then return end
      a={key=key,level=tonumber(hero:match("|(%d+)|")),band=tonumber(band)}
      ratio,ko=v.ratio,v.ko
    else return end
    if not a.level or a.level<1 or a.level>10000 or a.band>2000 then return end
    if type(ratio)=="number" and ratio>=.5 and ratio<=1.5 and ko==nil then return ref,a,ratio end
    if type(ko)=="boolean" and ratio==nil then return ref,a,nil,ko end
  end
  function h:ingest(pool,attempts,v)
    if type(v)=="table" and v.zoneSchema then
      if type(v.session)=="string" and not self.localSessions[v.session] then self:zoneRecord(pool,v) end
      return
    end
    if type(v)=="table" and v.event=="raid_effectiveness" then
      if type(v.session)=="string" and #v.session<=64 and type(v.seq)=="number" and not self.localSessions[v.session] then
        local token="raid:"..v.session..":"..v.seq
        if not pool.seen[token] then
          pool.seen[token]=true
          pool.raidEvidence=pool.raidEvidence or {}
          self:addRaid(v,pool.raidEvidence)
        end
      end
      return
    end
    if type(v)=="table" and self:sourceTurn(v) then self:trackResult(pool,v,false) end
    local ref,a,ratio,ko=self:sharedRecord(v,attempts)
    if not ref then return end
    local token=ref..(ratio and ":damage" or ":finish")
    if pool.seen[token] then pool.duplicates=pool.duplicates+1 return end
    pool.seen[token]=true
    if not pool.seen[ref] then pool.seen[ref]=true pool.count=pool.count+1 end
    local rows=pool.rows[a.key] or {}
    pool.rows[a.key]=rows
    local bucket=a.level..":"..a.band
    local row=rows[bucket] or {level=a.level,band=a.band,total=0,n=0,full=0,ko=0}
    rows[bucket]=row
    if ratio then row.total=row.total+ratio row.n=row.n+1
    else row.full=row.full+1 if ko then row.ko=row.ko+1 end end
  end
  function h:sharedBoost(t,o)
    if prefs.shared==false or not self.shared or not t.foe or not t.level or not t.enemyLevel or t.enemyLevel<1 then return end
    local rows=self.shared.rows[self:sharedKey(t.key,t.foe.name,o.id,o.effective)]
    if not rows then return end
    local total,n,full,ko=0,0,0,0
    local band=math.floor(t.enemyLevel/5)
    for _,r in pairs(rows) do
      -- Ratios are level-normalized. Raw finishes require a similar level advantage.
      local gap=math.abs(r.level-t.level)
      if math.abs(r.level/(r.band*5+2.5)-t.level/t.enemyLevel)<=.3 then
        total=total+r.total n=n+r.n
      end
      if gap<=4 and r.band==band and r.level<=t.level+2 then full=full+r.full ko=ko+r.ko end
    end
    local delta=0
    if n>=3 then delta=(total-n)/(n+10) end
    if t.enemy==1 and full>=3 and ko/full>=.8 then delta=delta+.025
    elseif t.enemy==1 and full>=5 and ko==0 then delta=delta-.025 end
    if delta~=0 then return math.max(-.05,math.min(.05,delta)) end
  end
  function h:paintShared()
    if self.sharedLabel then
      self.sharedLabel.Text=self.loading and "Reading logs..." or ("Shared: "..(prefs.shared==false and "Off" or "On").."  ("..(self.shared and self.shared.count or 0)..")")
      self.sharedLabel.TextColor3=prefs.shared==false and muted or mint
    end
  end
  function h:importLogs(manual)
    if self.loading then return end
    if not self.path or type(listfiles)~="function" then
      if manual then log("Shared logs need local file access.") end
      return
    end
    self.loading=true self:paintShared()
    task.spawn(function()
      local pool={rows={},seen={},count=0,duplicates=0,files=0,bad=0}
      local ok=pcall(function()
        local dir=self.path.."Imports"
        if not isfolder(dir) then makefolder(dir) end
        local files={}
        for _,file in ipairs(listfiles(dir)) do
          local base=file:match("([^/\\]+)$")
          if base and base:lower():match("%.jsonl?$") and not base:find(":",1,true) then
            files[#files+1]=dir.."/"..base
          end
        end
        table.sort(files)
        local lines=0
        for _,file in ipairs(files) do
          if not alive then return end
          if isfile(file) then
            pool.pendingMove=nil
            local attempts={}
            local data=readfile(file)
            pool.files=pool.files+1
            for line in data:gmatch("[^\r\n]+") do
              if #line<262144 then
                local valid,v=pcall(self.json.JSONDecode,self.json,line)
                if valid and type(v)=="table" then self:ingest(pool,attempts,v)
                else pool.bad=pool.bad+1 end
              else pool.bad=pool.bad+1 end
              lines=lines+1
              if lines%250==0 then task.wait() if not alive then return end end
            end
          end
        end
      end)
      if not alive then return end
      self.loading=false
      if ok then
        pool.seen=nil self.shared=pool
        if manual or pool.files>0 then
          log(("Shared: %d turns from %d files, %d duplicates, %d invalid lines."):format(pool.count,pool.files,pool.duplicates,pool.bad))
          if pool.zoneCount or pool.visitCount then
            log(("Shared zones: %d maps, %d visited, %d crossings"):format(pool.zoneCount or 0,pool.visitCount or 0,pool.crossCount or 0))
          elseif pool.count==0 then log("Add friend .jsonl files to "..self.path.."Imports") end
        end
      else log("Shared import failed. Previous data retained.") end
      self:paintShared()
    end)
  end
  function h:catalogSnapshot()
    if not self.path or not matchup.catalog then return end
    local day=os.date("!%Y-%m-%d")
    if self.catalogDay==day then return end
    self.catalogDay=day
    local abilities={}
    for id,a in pairs(Data.Abilities or {}) do
      if type(a)=="table" and type(a.name)=="string" then
        abilities[id]={name=matchup.translate(a.name),description=a.desc and matchup.translate(a.desc),immune=a.immune}
      end
    end
    self:event("dex_reference",{build=control.build,referenceOnly=true,roster=matchup.catalog,abilities=abilities})
  end
  function h:init()
    self.enabled=prefs.adaptive~=false
    if LP and LP.UserId and type(appendfile)=="function" and type(writefile)=="function"
      and type(readfile)=="function" and type(isfile)=="function" then
      local ok=pcall(function()
        self.json=game:GetService("HttpService")
        self.session=self.json:GenerateGUID(false)
        self.localSessions[self.session]=true
        local folder="AnimemonBattles_"..LP.UserId
        if not isfolder(folder) then makefolder(folder) end
        self.path=folder.."/"
        self.memory=self.path.."learning-v1.jsonl"
        if isfile(self.memory) then
          for line in readfile(self.memory):gmatch("[^\r\n]+") do
            local valid,v=pcall(self.json.JSONDecode,self.json,line)
            if valid and type(v)=="table" then
              if type(v.session)=="string" then self.localSessions[v.session]=true end
              if type(v.defense)=="string" and type(v.factor)=="number" and v.factor>=.4 and v.factor<=1 then
                self.defense[v.defense]=self.defense[v.defense] and (.7*self.defense[v.defense]+.3*v.factor) or v.factor
              elseif type(v.hero)=="string" and type(v.root)=="string" then self.roots[v.hero]=v.root
              elseif v.ko~=nil then self:countFinish(v.key,v.ko)
              else self:add(v.key,v.ratio) end
            end
          end
        end
      end)
      if not ok then self.path=nil log("Battle storage unavailable. Session only.") end
    end
    self:status()
    self:event("session_start",{schema=5,damageRules=5,build=control.build,trainerSwitch=prefs.trainerSwitch,emergency=prefs.emergency,autoLearn=prefs.assist,samples=self.samples,adaptive=self.enabled})
    if not pcall(self.readCatch,self) then self.catchData={} self.catchCount=0 self.catchPending=nil end
    self:importLogs(false)
    if self.path and workspace and game.ReplicatedStorage then
      task.spawn(function()
        if not pcall(self.zoneLoop,self) and alive then log("Zone logging unavailable") end
      end)
    end
    if self.path and Data.Species then
      matchup.indexDex()
      self:catalogSnapshot()
    end
  end
  -- Raid observations are separate from ordinary damage learning.
  local raidChars={["343:94"]="+",["535:0"]="+",["578:0"]="%"}
  for i,x in ipairs({335,348,357,370,383,396,409,422,435,448}) do raidChars[x..":67"]=tostring(i-1) end
  for x,digit in pairs(digits or {}) do raidChars[x..":0"]=digit end
  function h:raidDecode(sig)
    local chars={}
    for k in sig:gmatch("[^,]+") do
      local x=tonumber(k:match("^(%d+):0$"))
      chars[#chars+1]=raidChars[k] or battleGlyph[k] or (x and glyphMap[x]) or "?"
    end
    return table.concat(chars)
  end
  function h:raidStatus(r,s,prize)
    s=plain(s)
    if s=="raidcleared!" or s=="raidcleared" or s=="raidvencida!" then
      r.outcome="win" r.evidence="clear"
    elseif s=="raidfailed" or s=="raidfailed!" or s=="raidperdida" or s=="time'sup!theraidisover..." then
      r.outcome="loss" r.evidence="failure"
    end
    local exact=s:match("^yourdamage:?(%d+)$") or s:match("^damagecontributed:?(%d+)$")
    if exact then r.personalDamage=tonumber(exact) end
    if not prize then return end
    local coins=s:match("^%+?(%d+)coins$")
    local item,qty=s:match("^(.+)x(%d+)$")
    if coins then
      local amount=tonumber(coins)
      if r.counting~=amount then r.counting=amount r.changedAt=os.clock() end
    elseif item and #item<80 then r.reward=item r.quantity=tonumber(qty) end
  end
  function h:raidResultScreen(c,r)
    local dialog=c and c:FindFirstChild("Dialog")
    local chest=dialog and dialog:FindFirstChild("RaidBau")
    local prize=visible(chest) and chest:FindFirstChild("Premio",true)
    local function scan(root)
      if not visible(root) then return end
      for _,v in ipairs(root:GetDescendants()) do
        if (v.Name=="Miolo" or v:IsA("TextLabel")) and visible(v) and not v:FindFirstAncestorWhichIsA("GuiButton") then
          local inPrize=prize and v:IsDescendantOf(prize)
          local sig=v.Name=="Miolo" and letters(v) or nil
          local s=sig and self:raidDecode(sig) or v.Text
          if s and #s>0 then
            self:raidStatus(r,s,inPrize)
            if inPrize and sig and s:find("?",1,true) then r.rewardGlyphs=sig:sub(1,512) end
          end
        end
      end
    end
    scan(dialog)
    local menu=c and c:FindFirstChild("Menu")
    scan(menu and menu:FindFirstChild("RaidResult"))
    if visible(prize) and not r.outcome then r.outcome="win" r.evidence="reward_panel" end
    local now=os.clock()
    if visible(prize) then r.prizeAt=r.prizeAt or now end
    if r.counting and r.counting>0 and now-r.changedAt>=.32 then r.coins=r.counting end
    return r.outcome=="loss" or (r.outcome=="win" and r.coins and r.reward)
  end
  function h:raidBar(box)
    if not visible(box) then return end
    local hp=matchup.health(box)
    if hp then return hp end
    local best,width,fill,span
    for _,v in ipairs(box:GetDescendants()) do
      if v:IsA("GuiObject") and visible(v) then
        local parent=v.Parent
        local name=(parent.Name.."/"..v.Name):lower()
        local w=parent.AbsoluteSize.X
        -- Some HUDs use unnamed frames. Only accept a full-width health track
        -- inside Chefe, never the shorter clock or the segmented shields.
        if w>0 and v:IsA("Frame") and parent~=box and w>=box.AbsoluteSize.X*.75
          and parent.AbsoluteSize.Y>0 and parent.AbsoluteSize.Y<w*.14
          and v.BackgroundTransparency<.3 and not name:find("timer") and not name:find("tempo")
          and not name:find("rastro") and not name:find("shield") then
          local color=v.BackgroundColor3
          local green=color.G>color.R+.14 and color.G>color.B+.08
          local yellow=color.R>.75 and color.G>.68 and color.B<.5
          local red=color.R>.7 and color.G<.45 and color.B<.45
          if (green or yellow or red) and (not span or w>span) and v.AbsoluteSize.X<=w then
            fill,span=v.AbsoluteSize.X/w,w
          end
        end
        if w>0 and (name:find("vida") or name:find("hp") or name:find("health")) and
          not (name:find("rastro") or name:find("shield")) and
          (v.Name=="Miolo" or v.Name=="Fill" or v.Name=="Barra" or v.Name=="Preenchimento") then
          local f=v.AbsoluteSize.X/w
          if f>=0 and f<=1 and (not width or w>width) then best,width=f,w end
        end
      end
    end
    return best or fill
  end
  function h:raidSample(r,hp,now)
    if not hp or hp<0 or hp>1 then return end
    local prev=r.hp
    if prev and hp>prev+.001 and r.hit then r.hit.blocked=true end
    if r.hit and now-r.hit.at>4 then self:raidFlush(r) end
    r.hp=hp
    if r.hit and hp<r.hit.low then r.hit.low=hp end
    if not r.logged or math.abs(r.logged-hp)>=.005 and now-r.sampleAt>=.25 or hp==0 and r.logged~=0 then
      self:event("raid_hp",{bossHP=hp,foe=r.boss,elapsed=now-r.started})
      r.logged=hp r.sampleAt=now
      if control.rift then
        control.raidTotals.hp=hp
        control.raidTotals.estimate=r.estimated
        control.raidPaint()
      end
    end
  end
  function h:raidFlush(r)
    local hit=r.hit
    r.hit=nil
    if not hit or hit.blocked or hit.low>=hit.before then return end
    local drop=hit.before-hit.low
    r.estimated=(r.estimated or 0)+drop
    r.measured=(r.measured or 0)+1
    if control.rift then control.raidTotals.estimate=r.estimated control.raidPaint() end
    self:event("raid_contribution",{move=hit.id,actor=hit.actor,turn=hit.turn,foe=r.boss,
      bossBefore=hit.before,bossAfter=hit.low,estimatedMaxHPFraction=drop,method="solo_action_window"})
  end
  function h:raidAction(r,row,now)
    local t=self.current
    if not r or not r.solo or not t or row.side~="self" or not row.move or not r.hp or
      row.actor~=t.raidHero or row.move~=t.id or r.usedTurn==t.number then return end
    r.usedTurn=t.number
    r.hit={actor=row.actor,id=row.move,turn=t.number,before=r.hp,low=r.hp,at=now}
  end
  function h:raidFinish(r,reason)
    self:raidFlush(r)
    local closed=r.closed or os.clock()
    local outcome=r.outcome or "unknown"
    self.result=outcome
    local row={foe=r.boss,difficulty=r.level,solo=r.solo,outcome=outcome,evidence=r.evidence,reason=reason,
      bossHP=r.hp,reward=r.reward,quantity=r.quantity,coins=r.coins,rewardGlyphs=r.rewardGlyphs,
      personalDamage=r.personalDamage,estimatedMaxHPFraction=r.estimated,measuredActions=r.measured,
      durationSec=math.floor(closed-r.started)}
    if control.rift then control.raidRecord(row) end
    self:event("raid_result",row)
    if reason~="paused" then
      log("Raid "..outcome..(r.reward and (" | "..r.reward.." x"..r.quantity) or "")..
        (r.coins and (" | +"..r.coins.." coins") or "")..
        (r.personalDamage and (" | Damage "..r.personalDamage) or r.estimated and (" | Est. %.1f%% boss HP"):format(100*r.estimated) or ""))
    end
    self.raidRun=nil
  end
  function h:finish(reason)
    if self.active then
      if control.ivDisplay then control.showIV(control.ivDisplay,true) end
      local closed=self.raidRun and self.raidRun.closed
      if self.raidRun then self:raidFinish(self.raidRun,reason) end
      if matchup.farmResult then matchup.farmResult(self) end
      self:event("battle_end",{mode=self.mode,durationSec=self.started and math.floor((closed or os.clock())-self.started),
        lastTurn=self.current and self.current.number,lastActionSeen=self.current and self.current.acted==true,
        lastDialogue=self.lastText and self.lastText:sub(1,160),outcome=self.result or "unknown",reason=reason,turns=self.turns})
    end
    if self.active and matchup.lastIntel then
      matchup.pastIntel=true
      if control.paintIntel then control.paintIntel(1) end
    end
    matchup.effects=nil
    if self.active then self.liveBlocks={} self.enemyMoves={} self.pendingMove=nil matchup.boosts={} end
    control.rescued=nil control.rescue=nil control.switchCheck=nil control.declined=nil
    self.active=nil self.scene=nil self.current=nil self.result=nil self.lastText=nil self.wild=nil
  end
  -- Raid feedback is categorical. Never infer personal damage from shared HP changes.
  h.raidEvidence={}
  function h:raidHint(foe,kind)
    if not self.enabled or not foe or not kind then return end
    local k=foe.."/"..kind
    local v=self.raidEvidence[k]
    local b=prefs.shared~=false and self.shared and self.shared.raidEvidence and self.shared.raidEvidence[k]
    if (v and v.conflict) or (b and b.conflict) or (v and b and v.result~=b.result) then return end
    if (v and v.n or 0)+(b and b.n or 0)>=2 then return (v or b).result end
    -- Shared Easy raid logs. Only a category fallback for this exact boss form.
    if prefs.shared~=false and self.raidRun and self.raidRun.level=="Easy" and not v and not b
      and foe=="Itachi@Itachi_Susanoo"
      and (kind=="Fantasma" or kind=="Sombrio") then return "strong" end
  end
  function h:addRaid(v,bank)
    bank=bank or self.raidEvidence
    if type(v.foe)~="string" or type(v.move)~="string" or not Moves[v.move] or not v.kind
      or Moves[v.move].type~=v.kind or (v.result~="strong" and v.result~="resisted") then return end
    local k=v.foe.."/"..v.kind
    local row=bank[k] or {n=0,result=v.result}
    bank[k]=row
    row.n=row.n+1
    if v.result~=row.result then row.conflict=true end
  end
  function h:raidLine(line,boss,now)
    local r=self.raidRun
    if r and line then
      r.boss=boss or r.boss
      self:raidStatus(r,line)
      if line:find("used",1,true) or line:match("^whatwill") then self:raidFlush(r)
      elseif r.hit and (line:find("missed") or line:find("avoided") or line:find("burn") or line:find("poison") or line:find("recoil") or line:find("protected") or line:find("hurtby")) then r.hit.blocked=true end
    end
    if self.raidBoss~=boss then self.raidBoss=boss self.raidPending=nil self.raidSelf=nil end
    if not boss or not line then self.raidPending=nil return end
    local prompt=line:match("^whatwill(.+)do%?$")
    if prompt then self.raidSelf=prompt self.raidPending=nil return end
    local actor,move=line:match("^(.+)used(.+)[!.]$")
    if actor then
      self.raidPending=nil
      if actor:match("^thefoe") or actor:match("^enemy") or actor==plain(boss) then return end
      local sp=matchup.dex and matchup.dex[actor]
      if not sp then return end
      if not next(names) then indexMoves() end
      local id=byName[move]
      if id==nil then
        for key in pairs(Moves) do
          if key:gsub("_","")==move then
            if id then id=false break end
            id=key
          end
        end
      end
      local m=id and Moves[id]
      local row={foe=boss,actor=sp.name,move=id or nil,label=move,kind=m and m.type,
        side=self.raidSelf and (actor==self.raidSelf and "self" or "ally") or "team"}
      row.bossHP=r and r.hp
      self:event("raid_attack",row)
      if m and m.cat~="sta" then self:raidAction(r,row,now) end
      if m and m.cat~="sta" and m.type then
        self.raidPending={foe=boss,actor=sp.name,move=id,kind=m.type,side=row.side,at=now}
      end
      return
    end
    local p=self.raidPending
    if not p then return end
    if now-p.at>6 or line:find("used",1,true) then self.raidPending=nil return end
    local result
    if line:match("^it'?ssupereffective[!.]+$") then result="strong"
    elseif line:match("^it'?snotveryeffective[!.]+$") or line:match("^it'?snotveryeffective%.%.%.$") then result="resisted"
    elseif line:find("criticalhit",1,true) then return end
    self.raidPending=nil
    if not result then return end
    p.result=result p.at=nil
    self:event("raid_effectiveness",p)
    if self.enabled then self:addRaid(p) end
  end
  function h:raidWatch(c,raid)
    local r=self.raidRun
    if r then
      r.closed=nil
      local hp=self:raidBar(raid:FindFirstChild("Chefe"))
      if hp==nil then
        r.hit=nil r.hp=nil
        if not r.missing and os.clock()-r.started>2 then
          r.missing=true
          local boss=raid:FindFirstChild("Chefe")
          local layout={}
          if boss then
            for _,v in ipairs(boss:GetDescendants()) do
              if #layout<32 and v:IsA("Frame") and visible(v) then
                layout[#layout+1]={name=v.Name,parent=v.Parent.Name,width=v.AbsoluteSize.X,height=v.AbsoluteSize.Y}
              end
            end
          end
          self:event("raid_hp_unavailable",{layout=layout})
        end
      else self:raidSample(r,hp,os.clock()) end
    end
    local d=c:FindFirstChild("Dialog")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local layer=box and box:FindFirstChild("Texto")
    local sig=visible(layer) and letters(layer) or ""
    if sig==self.raidSig then return end
    self.raidSig=sig
    if sig=="" then return end
    local line=battleName(sig)
    if not line then
      if r then
        local raw=self:raidDecode(sig)
        self:raidStatus(r,raw)
        if raw:find("used",1,true) then self:raidFlush(r) end
      end
      self.raidPending=nil return
    end
    if not line:match("[!.?]$") then return end
    local _,foe=matchup.read()
    self:raidLine(line,foe and foe.name,os.clock())
  end
  function h:watch()
    local c=getCanvas()
    local b=c and c:FindFirstChild("Battle")
    local scene=control.raid(b) or (b and b:FindFirstChild("Batalha"))
    if not visible(scene) then
      local r=self.raidRun
      if r then
        local now=os.clock()
        r.closed=r.closed or now
        if now<(r.checkAt or 0) then return end
        r.checkAt=now+.09
        if not self:raidResultScreen(c,r) and now-r.closed<12 then return end
      end
      self:finish("closed") return
    end
    if self.scene==scene then
      if self.mode=="raid" then self:raidWatch(c,scene) end
      return
    end
    self.raidSig=nil self.raidPending=nil self.raidSelf=nil self.raidBoss=nil
    self.foeNames={} self.trainerName=nil
    self:finish("changed")
    self.formClue=nil self.farmFoe=nil self.farmLevel=nil self.rareFarm=nil self.lostHero=nil
    self.trial=nil
    self.scene=scene self.count=self.count+1 self.active=self.count self.turns=0
    self.started=os.clock() self.mode=control.raid(b) and "raid" or "unknown" self.switchTo=nil
    if self.mode=="raid" then
      local start=control.rift and control.rift.launch
      if start and self.started-start.at>60 then start=nil end
      self.raidRun={started=self.started,level=start and start.level,solo=start and start.solo}
      if control.rift then
        local s=control.raidTotals
        s.active=true s.hp=nil s.estimate=nil s.damage=nil s.level=self.raidRun.level or control.riftMode
        control.raidPaint()
        local last=control.rift.lastClosed
        control.rift.lastClosed=nil control.rift.launch=nil
        if last then self:event("raid_restart",{elapsedSec=self.started-last,launchSec=start and self.started-start.at}) end
      end
    end
    self:event("battle_start",{farm=control.farm==true,trainerSwitch=prefs.trainerSwitch,
      mode=self.mode,difficulty=self.raidRun and self.raidRun.level})
    if self.mode=="raid" then self:raidWatch(c,scene) end
  end
  function h:key(t,o)
    if not t.key or not t.foe or not t.enemyLevel or not o.id or not o.effective or o.effective<=0 then return end
    return table.concat({self.roots[t.key] or t.key,t.foe.name or "?",tostring(math.floor(t.enemyLevel/5)),o.id,tostring(o.effective)},"/")
  end
  function h:finishRate(t,o)
    if not self.enabled or control.capture or t.duo or t.defense or t.enemy~=1 then return end
    local row=self.finishes[self:key(t,o)]
    if row and row.n>=4 then return row.wins/row.n,row.n end
  end
  function h:adjust(t,options,best)
    if not self.enabled or control.capture or t.duo then return best end
    t.defense=(t.foe and self.defense[t.foe.name]) or t.defense
    local chosen
    for _,o in ipairs(options) do
      if o.rank and o.rank>0 and o.m then
        o.baseRank=o.rank
        local key=self:key(t,o)
        local row=self.rows[key]
        if row and row.n>=3 then
          local factor=1+math.max(-.18,math.min(.18,(row.mean-1)*row.n/(row.n+6)))
          o.rank=o.rank*factor
          o.reason=(o.reason or "")..string.format(" | learned %+.0f%% (%d)",(factor-1)*100,row.n)
        end
        local track=self.finishes[key]
        local g=self:group(key,false)
        local related=0
        if g and (not row or row.n<3) and (not track or track.n<3) then
          if g.n>=3 and (not row or (row.mean-1)*(g.total-g.n)>=0) then
            related=math.max(-.04,math.min(.04,(g.total-g.n)/(g.n+12)))
          elseif t.enemy==1 and g.full>=3 and g.wins/g.full>=.8
            and (not track or track.wins==track.n) then related=.02 end
        end
        if related~=0 then
          o.rank=o.baseRank*(1+related)
          o.reason=(o.reason or "")..string.format(" | similar %+.1f%%",related*100)
        elseif key and not row and not track then
          local delta=self:sharedBoost(t,o)
          if delta then
            o.rank=o.baseRank*(1+delta)
            o.reason=(o.reason or "")..string.format(" | shared %+.1f%%",delta*100)
          end
        end
        local rate,n=self:finishRate(t,o)
        if rate and n>=5 and rate<=.25 then
          o.rank=o.rank*(1-math.min(.14,(.5-rate)*n/(n+14)))
          o.reason=(o.reason or "").." | low KO "..track.wins.."/"..n
        elseif not t.defense and t.enemy==1 and track and track.n>=3 and track.wins/track.n>=.8 then
          o.rank=math.min(o.baseRank*1.18,o.rank*1.045)
          o.reason=(o.reason or "").." | one-shot "..track.wins.."/"..track.n
        end
      end
      if not chosen or o.rank>chosen.rank then chosen=o end
    end
    return chosen or best
  end
  function h:sample(t,actual)
    if not self.enabled or not t.memoryKey or not t.expected or t.expected<=0 or t.noisy or t.capture
      or not actual or actual<=.01 or actual>1 or t.learned then return end
    local ratio=math.max(.5,math.min(1.5,actual/t.expected))
    t.learned=true
    self:add(t.memoryKey,ratio)
    self:append(self.memory,{key=t.memoryKey,ratio=ratio,time=os.time(),session=self.session,battle=self.active,turn=t.number})
    self:status()
    self:event("sample",{turn=t.number,ratio=ratio,observed=actual,expected=t.expected})
  end
  function h:resolve(t,slots)
    local old=self.current
    if not old or old.done or old.duo or not old.key or old.key~=t.key or old.hud~=t.hud
      or old.foe~=t.foe or old.enemyLevel~=t.enemyLevel or not old.pp or not old.id then return end
    for _,o in ipairs(slots) do
      if o.id==old.id and o.pp and old.pp-o.pp==1 and old.enemy and t.enemy and t.enemy>0 then
        old.done=true
        local damage=old.enemy-t.enemy
        local skip=not self.enabled and "learning off" or old.capture and "capture" or not old.damage and "support"
          or old.noisy and (old.noise or "mixed damage") or old.passive and "defense effect"
          or not old.memoryKey and "no estimate" or not old.expected and "no prediction"
          or damage<=.01 and "insufficient damage" or nil
        self:event("pp_confirmed",{turn=old.number,move=old.id,enemyHP=t.enemy,heroHP=t.hp,
          netEnemyLoss=damage,netHeroLoss=old.hp and t.hp and old.hp-t.hp,pp=o.pp,excluded=old.noisy,exclusion=skip})
        if old.damage and old.passive then
          self:learnDefense(old,damage)
          if not old.noisy then self:recordFinish(old,false) end
        elseif old.damage and damage>0 then self:recordFinish(old,false) self:sample(old,damage) end
        return
      end
    end
  end
  function h:move(t,scores,msg)
    if not self.active then return end
    if self.raidRun then
      self:raidFlush(self.raidRun)
      t.raidBossHP=self.raidRun.hp
    end
    self.turns=self.turns+1 t.number=self.turns self.current=t
    t.capture=control.capture~=nil
    local options,targets={},{}
    for i,o in ipairs(t.slots or {}) do
      local m=o.m or {}
      options[i]={slot=o.slot or i,move=o.id,pp=o.pp,excluded=o.excluded,traitFactor=o.passiveFactor,priority=matchup.priority(o),
        type=m.type,category=m.cat,accuracy=m.acc,power=m.power,factorSource=o.factorSource,unknownGlyphs=o.unknownGlyphs,
        effectiveness=not t.duo and (o.effective or o.factor) or nil,
        hitChance=not t.duo and o.m and matchup.connectChance(o) or nil,
        selected=t.id~=nil and o.id==t.id,baseScore=not t.duo and o.baseRank or nil,reason=not t.duo and o.reason or nil,
        score=not t.duo and o.rank or nil}
    end
    if t.duo then
      for i,f in ipairs(t.duo.foes or {}) do
        targets[i]={slot=f.i,name=f.name,hp=f.hp,level=f.level,source=f.source}
      end
    end
    local unknownGlyphs
    if not t.foe and not t.duo and t.hud and t.hud.FindFirstChild then
      local box=t.hud:FindFirstChild("foeBox")
      if box then
        unknownGlyphs={}
        for _,v in ipairs(box:GetDescendants()) do
          if v.Name=="Miolo" and visible(v) and #unknownGlyphs<6 then
            local sig=letters(v)
            if sig~="" then unknownGlyphs[#unknownGlyphs+1]=sig:sub(1,200) end
          end
        end
      end
    end
    if t.capture then self.rareFarm=true end
    if control.farm and not t.duo and t.foe and t.enemyLevel then self.farmFoe=t.foe self.farmLevel=t.enemyLevel end
    self:catalogSnapshot()
    local ok,intel=pcall(matchup.report,t)
    if not ok then
      if not self.intelError then log("Enemy Intel unavailable for this turn") self.intelError=true end
      intel=nil
    end
    self:event("move_attempt",{traits=t.traits,farmZone=control.farm and control.lane and control.lane.zone or nil,enemyIntel=intel,formEvidence=t.evidence,categoryOnly=t.categories,heroIntel=matchup.describe(t.player),raidHero=t.raidHero,unknownFoeGlyphs=unknownGlyphs,options=options,targets=t.duo and targets,actorSlot=t.duo and t.duo.actor,
      secondary=t.secondary or nil,previousSend=self.switchTo,mode=self.mode,adaptive=self.enabled,turn=t.number,hero=t.key,foe=t.foe and t.foe.name,level=t.enemyLevel,
      move=t.id,item=t.item,pp=t.pp,heroHP=t.hp,enemyHP=t.raidBossHP or t.enemy,target=t.duo and t.duo.target,
      expected=t.expected,hits=t.hits,effectiveness=t.effectiveness,scores=scores,decision=msg,capture=t.capture})
    self.switchTo=nil
  end
  function h:prepare(t,o)
    local m=o.m
    t.effectiveness=o.effective
    t.moveLabel=plain(o.label)
    if not m or not t.damage or not t.foe or not t.foe.base or not t.foe.base.hp or not t.level
      or not t.enemyLevel or t.enemyLevel<1 or m.fakeOut or m.fixedDamage or m.charge or m.selfKO
      or m.ohko then return end
    -- A secondary status chance is not evidence of residual damage.
    t.secondary=m.status=="PSN" or m.status=="BRN" or m.status=="TOX"
    local acc=tonumber(m.acc) or 100
    if acc>1 then acc=acc/100 end
    local hp=(2*t.foe.base.hp+30)*t.enemyLevel/100+t.enemyLevel+10
    local _,hits=matchup.strikes(m)
    t.hits=hits
    t.memoryKey=self:key(t,o)
    t.expected=((o.baseRank or o.rank)/math.max(.01,acc*(1-(o.dodge or 0)))*(.4*t.level+2)/50*t.level/t.enemyLevel+2*hits)/hp
  end
  function h:missSide(text,t)
    local avoided=text:find("avoided",1,true)
    local actor=text:match("^(.-)missed") or text:match("^(.-)avoided")
    if not actor then return end
    actor=actor:gsub("^but","")
    local enemy=actor:match("^thefoe") or actor:match("^thewild") or actor:match("^theopposing") or actor:match("^enemy")
    local hero=t and t.key and t.key:match("^([^|]+)")
    if enemy then return avoided and "player" or "enemy" end
    if hero and (actor==hero or actor==hero.."'sattack") then return avoided and "enemy" or "player" end
    return "unknown"
  end
  function h:passive(text,t)
    if not t or not t.foe or not t.foe.name or t.duo or t.capture or t.done then return end
    local enemy=plain((matchup.labels and matchup.labels[t.shown or t.foe]) or t.foe.name)
    local theirs=text:find("thefoe",1,true) or text:find("thewild",1,true) or text:find("theopposing",1,true)
    local kind
    if text:find("softenedtheblow",1,true) or text:find("reducedthedamage",1,true)
      or text:find("ackermanreflexes",1,true) then kind="reduction"
    elseif text:find("shield",1,true) and (text:find("absorbed",1,true) or text:find("blocked",1,true)) then kind="shield"
    elseif text:find("rebuiltitself",1,true) or text:find("regenerated",1,true) or text:find("restoredhp",1,true) then kind="regen" end
    if not kind or not (theirs or (t.usedConfirmed and kind~="regen") or (#enemy>2 and text:find(enemy,1,true))) then return end
    if t.key and text:find(t.key:match("^([^|]+)") or "!",1,true) and not theirs then return end
    t.passive=kind
    self:event("defense_seen",{foe=t.foe.name,turn=t.number,kind=kind})
  end
  h.defense={}
  function h:learnDefense(t,loss)
    if not t.passive or not t.foe or not t.foe.name or not self.enabled or not t.expected or not (t.acted or t.usedConfirmed)
      or t.noisy or t.capture or t.duo or t.expected<=0 then return end
    local factor=math.max(.4,math.min(1,loss/t.expected))
    self.defense[t.foe.name]=self.defense[t.foe.name] and (.7*self.defense[t.foe.name]+.3*factor) or factor
    self:append(self.memory,{defense=t.foe.name,factor=factor,kind=t.passive,time=os.time(),session=self.session})
  end
  -- Opponent-only announcements and attack messages. Keep raw labels until
  -- the HUD has initialized the localized species dictionary.
  function h:rememberFoe(text)
    if not self.active or self.mode=="raid" then return end
    local trainer=text:match("^(.+)wantstobattle[!?]$")
    if trainer then self.trainerName=trainer end
    local owner,sent=text:match("^(.+)sentout(.+)[!.?]$")
    local used=text:match("^thefoe's(.+)used.+[!?]$")
    local ko=text:match("^thefoe's(.+)fainted[!?]$") or text:match("^thefoe's(.+)knockedout[!?]$")
    self.foeNames=self.foeNames or {}
    if ko then
      self.foeNames[ko]=nil
    elseif used or (sent and owner==self.trainerName) then
      self.foeNames[used or sent]=true
    end

  end
  function h:dialogue(b)
    if not self.active then return end
    local raw={}
    for _,x in ipairs(b.Parent:GetDescendants()) do
      if x:IsA("ImageLabel") and x.Parent.Name=="Miolo" and x.Visible and visible(x.Parent) then
        local p=x.ImageRectOffset
        raw[#raw+1]=battleGlyph[p.X..":"..p.Y] or "?"
      elseif x:IsA("TextLabel") and visible(x) then raw[#raw+1]=plain(x.Text) end
    end
    local text=table.concat(raw)
    if text=="" or text==self.lastText then return end
    self.lastText=text
    local function has(s) return text:find(s,1,true) end
    local t=self.current
    local event
    self:rememberFoe(text)
    if t and not t.duo and not t.capture and t.foe and not t.foe.formId then
      local profile,source=matchup.formClue(t.foe,text)
      if profile then
        self.formClue={hud=t.hud,shown=t.foe,profile=profile,source=source}
        self:event("form_clue",{foe=profile.name,source=source,turn=t.number})
      end
    end
    matchup.observeGear(text)
    self:passive(text,t)
    if has("wantstobattle") or has("wouldliketobattle") or has("challengedyou") or has("challengedby") then
      self.mode="trainer" self.wild=nil
    elseif self.mode~="trainer" and (has("awild") or has("thewild")) then self.wild=true self.mode="wild" end
    if t and has("used") then
      t.enemyAction=has("thefoe") or has("thewild") or has("theopposing") or has("enemy")
    end
    if (has("critical") and not (t and t.enemyAction)) or
      (not has("used") and (has("poison") or has("burn"))) or has("weather") or has("sandstorm")
      or (has("restored") and not (t and t.passive=="regen")) or has("healed") or has("recoil") or has("confusion") or has("hurtitself") then
      if t then t.noisy=true t.noise=text:sub(1,96) end
    end
    if has("missed") or has("avoided") or has("failed") or has("noeffect") or has("doesntaffect") or has("hasnoeffecton") or has("doesn?taffect") or has("doesn'taffect") then
      local side=self:missSide(text,t)
      event=side and (side.."_miss") or "failed_action"
      if t and side~="enemy" then t.noisy=true t.noise=event end
      if t and side=="player" then t.missed=true end
    elseif has("fainted") or has("knockedout") then
      local opponent=has("thewild") or has("theopposing") or has("thefoe") or has("enemy")
      event=opponent and "opponent_ko" or "knockout"
      if t and not t.done and opponent and t.foe and has(plain((matchup.labels and matchup.labels[t.shown or t.foe]) or t.foe.name)) then
        self:recordFinish(t,true)
      end
      if t then t.done=true end
      if opponent then matchup.hints=nil self.formClue=nil
      else
        self.lostHero=true
        local r=t and t.key and matchup.party and matchup.party[t.key]
        if r and not t.duo and text:find(r.who.."fainted",1,true) then r.hp=0 end
      end
      if opponent and self.wild then self.result="win" end
    elseif has("wascaught") or has("wascaptured") or has("successfullycaught")
      or (control.capture and control.capture.awaiting and (has("youcaught") or has("gotcha") or has("youcaptured"))) then
      if control.capture and not control.capture.unique then control.justCaught={id=control.capture.rare,at=os.clock()} end
      if control.capture and control.capture.unique then
        control.collectionResult(control.capture,true)
      elseif control.collection.ready then
        -- A manual or rare-only catch changed the Dex outside collection mode.
        control.collection.ready=false control.collection.total=nil
        control.paintCatch()
      end
      self.result="caught" event="captured"
    elseif has("brokefree") or has("escapedfrom") or has("appearedtobecaught") then control.collectionResult(control.capture,false) event="capture_failed"
    elseif (control.trials and control.trials.target=="Obanai" and text=="obanai:...notbad.") or has("coinsforwinning") or has("youwon") or has("youdefeated") or has("youwerevictorious") then self.result="win" event="win"
    elseif has("outofusableanimon") or has("outofusablehero") or has("youlostthebattle") or has("youweredefeated") or has("youblackedout") or has("youwhitedout") then
      self.result="loss" event="loss"
    elseif has("gotawaysafely") then self.result="fled" event="fled"
    elseif has("used") then
      event="move_message"
      if t and t.key and t.moveLabel then
        local actor=t.key:match("^([^|]+)")
        local use=actor and (actor.."used"..t.moveLabel)
        t.usedConfirmed=use and text:sub(1,#use)==use
        if t.usedConfirmed then
          t.acted=true
          if t.pp==1 and t.id and not t.duo then
            matchup.empty[t.key]=matchup.empty[t.key] or {}
            matchup.empty[t.key][t.id]=true
          end
        end
      end
    end
    matchup.readEffect(t,text,event)
    if event or #text>=6 then
      local reason
      if event=="opponent_ko" and control.trials and control.trials.fighting then
        control.trials.kos=control.trials.kos+1
      end
      if event=="opponent_ko" and t then
        reason=t.recorded and "full HP finish" or t.capture and "capture" or t.duo and "double"
          or not self.enabled and "learning off" or not t.foe and "unknown foe"
          or t.noisy and (t.noise or "mixed damage") or t.enemy~=1 and "partial HP finish"
          or not t.memoryKey and "no estimate" or not t.usedConfirmed and "unconfirmed move" or "unmatched KO"
      end
      local detail={turn=self.turns,glyphText=text:sub(1,200),learning=reason}
      local cap=control.capture
      if (event=="captured" or event=="capture_failed") and cap and cap.lastThrow then
        local r=cap.lastThrow
        cap.lastThrow=nil
        detail.orb=r.orb detail.species=r.species detail.rare=r.rare
        detail.attempt=r.attempt detail.enemyHP=r.enemyHP detail.enemyLevel=r.enemyLevel
        detail.elapsedMs=math.floor((os.clock()-r.at)*1000+.5)
      end
      self:event(event or "dialogue",detail)
    end
  end
  function control.recordLog(msg)
    if h.active and not h.failed then h:event("activity",{message=msg}) end
  end
end
function matchup.stages(m,attack)
  local physical=attack.cat=="fis"
  if not physical and attack.cat~="esp" then return 0 end
  local up=physical and "atk" or "spa"
  local down=physical and "def" or "spd"
  local function stage(map,key) return type(map)=="table" and tonumber(map[key]) or 0 end
  local function roll(x,key)
    if type(x)=="table" and x.stat==key then return (tonumber(x.delta) or 0)*(tonumber(x.chance) or 0)/100 end
    return 0
  end
  local gain=stage(m.self,up)+stage(m.selfAlways,up)+roll(m.selfChance,up)
  local drop=stage(m.foe,down)+roll(m.foeChance,down)
  if m.timed and (tonumber(m.timed.turns) or 0)>=3 then gain=gain+stage(m.timed.stages,up) end
  if m.foeTimed and (tonumber(m.foeTimed.turns) or 0)>=3 then drop=drop+stage(m.foeTimed.stages,down) end
  return gain-drop
end

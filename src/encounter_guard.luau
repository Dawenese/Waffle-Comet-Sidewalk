-- Read only opponent panels. The player's Alpha badge and event banners do not count.
function control.badges(panel)
  local shiny,alpha,identified=false,false,false
  local function check(s)
    if type(s)~="string" then return end
    s=s:lower():gsub("[^a-z]","")
    if s:find("shiny",1,true) or s:find("brilhante",1,true) then shiny=true end
    if s:find("alpha",1,true) or s:find("alfa",1,true) then alpha=true end
  end
  local function inspect(v)
    check(v.Name)
    if v.GetAttribute then
      for _,k in ipairs({"Alpha","Shiny","IsAlpha","IsShiny","alpha","shiny"}) do
        if v:GetAttribute(k)==true then check(k) end
      end
    end
  end
  inspect(panel)
  for _,v in ipairs(panel:GetDescendants()) do
    -- Pixel letters are already decoded together by their Miolo layer.
    if not (v:IsA("ImageLabel") and v.Parent.Name=="Miolo") and v:IsA("GuiObject") and visible(v) then
      if v.Name=="Miolo" then
        local sig=letters(v)
        local s=word(v) or battleName(sig)
        check(s)
        if s and #s>=2 and s~="hp" then identified=true end
        if sig:match("^87:0,354:0,%d+:0") then identified=true end
      elseif v:IsA("TextLabel") or v:IsA("TextButton") then
        check(v.Text)
        if (v.Text or ""):match("%a%a") then identified=true end
      end
      if v.Name~="Miolo" and v.Parent.Name~="Miolo" then inspect(v) end
    end
  end
  return shiny,alpha,identified
end
-- Only inspect visible opponent panels. Do not infer individual IVs from HP or base stats.
do
  local aliases={hp="hp",attack="atk",atk="atk",defense="def",def="def",spatk="spa",specialattack="spa",spa="spa",
    spdef="spd",specialdefense="spd",spd="spd",speed="spe",spe="spe"}
  local order={"hp","atk","def","spa","spd","spe"}
  function control.ivSnapshot(box)
    local iv,conflict={},{}
    local function read(label,value)
      local key=label:lower():gsub("[^a-z]","")
      local stat=aliases[key:match("^iv(.+)$") or key:match("^(.+)iv$") or ""]
      if not stat then return end
      local n=tonumber(value)
      if not n or n<0 or n>31 or n%1~=0 then return end
      if iv[stat] and iv[stat]~=n then conflict[stat]=true end
      iv[stat]=n
    end
    local species
    local function inspect(v)
      if v.GetAttributes then
        for k,n in pairs(v:GetAttributes()) do
          if type(n)=="number" or type(n)=="string" then read(k,n) end
        end
      end
      local text
      if v:IsA("TextLabel") or v:IsA("TextButton") then text=v.Text
      elseif v.Name=="Miolo" then
        if not species and matchup.dex then species=matchup.speciesLabel(v) end
        text=matchup.history:raidDecode(letters(v))
      end
      if text then
        local label,n=text:match("^%s*([%a ._-]+)%s*[:=]?%s*(%d+)%s*$")
        if label then read(label,n) end
        read(v.Name,text)
        if v.Parent and v.Parent.Name then read(v.Parent.Name,text) end
      end
    end
    inspect(box)
    for _,v in ipairs(box:GetDescendants()) do
      if v:IsA("GuiObject") and visible(v) and not (v:IsA("ImageLabel") and v.Parent.Name=="Miolo") then inspect(v) end
    end
    local count,full,parts=0,0,{}
    for _,k in ipairs(order) do
      if conflict[k] then iv[k]=nil end
      if iv[k] then count=count+1 if iv[k]==31 then full=full+1 end end
      parts[#parts+1]=tostring(iv[k] or "?")
    end
    local result={ivCount=count,ivStatus=count==6 and "complete" or count>0 and "partial" or "not_observed",
      foe=species and species.name}
    if count>0 then result.iv=iv result.maxIVs=full end
    if count==6 then result.perfectIV=full==6 end
    return result,table.concat(parts,"/")
  end
  function control.logEncounter(scene,rare,known)
    local h=matchup.history
    if not h.active or h.scene~=scene or h.mode=="raid" then return end
    local now=os.clock()
    if h.ivBattle~=h.active then h.ivBattle=h.active h.ivSeen={} h.ivNext=0 h.ivRare=nil end
    if now<h.ivNext and h.ivRare==rare then return end
    h.ivNext=now+.65 h.ivRare=rare
    local hud=scene:FindFirstChild("HUD")
    if not visible(hud) then return end
    for _,box in ipairs(hud:GetChildren()) do
      local id=box.Name:lower()
      if visible(box) and (id:match("^foe") or id:match("^enemy") or id:match("^inimigo")) then
        local shiny,alpha,identified=control.badges(box)
        local r,sig=control.ivSnapshot(box)
        r.level,r.hp,r.maxHP=matchup.stats(box)
        r.enemyHP=matchup.health(box)
        r.mode=control.wildScene==scene and "wild" or h.mode
        r.panel=box.Name r.alpha=alpha r.shiny=shiny r.farm=control.farm==true
        r.badgeReadable=identified or alpha or shiny
        local k=table.concat({id,r.mode or "unknown",r.foe or "?",tostring(r.level),tostring(alpha),tostring(shiny),sig},"|")
        if not h.ivSeen[k] and (identified or known or shiny or alpha or r.ivCount>0 or r.level or r.enemyHP) then
          h.ivSeen[k]=true
          control.showIV(r,false)
          h:event("encounter_stats",r)
          if control.learnWild and r.mode=="wild" and h.mode~="trainer" and control.wildScene==scene
            and control.farm and control.hunt and h.zone==control.hunt.id and not control.returning
            and not alpha and not shiny and r.foe then
            for species in pairs(control.unmapped) do
              if Data.Species[species] and Data.Species[species].name==r.foe then
                local rec={species=species,zone=h.zone,area=control.hunt.area,mode="wild",placeVersion=game.PlaceVersion}
                if control.learnWild(rec) then h:event("dex_wild_source",rec) end
              end
            end
          end
        end
      end
    end
  end
end
function control.scan(scene)
  local hud=scene:FindFirstChild("HUD")
  if not visible(hud) then return nil,false end
  local found,readable=false,true
  for _,box in ipairs(hud:GetChildren()) do
    local id=box.Name:lower()
    if visible(box) and (id:match("^foe") or id:match("^enemy") or id:match("^inimigo")) then
      local shiny,alpha,known=control.badges(box)
      if shiny or alpha then return shiny and alpha and "Shiny Alpha" or shiny and "Shiny" or "Alpha",true end
      if id:find("box",1,true) then found=true readable=readable and known end
    end
  end
  return nil,found and readable
end
-- Shared across compact and expanded views. Never resume on a setting change.
if prefs.stopRare==nil then prefs.stopRare=true end
if prefs.autoCatch==nil then prefs.autoCatch=control.orbAllowed("orbe_haki") end
if prefs.autoCatch then prefs.stopRare=false end
prefs.orb=prefs.orb or "orbe_haki"
prefs.orbs=prefs.orbs or {"orbe","orbe_academia","orbe_haki"}
control.rareButton=button(body,"RareStop",172,130,182,42,"",rail)
function control.refreshRare()
  control.rareButton.Text="Stop on Alpha / Shiny: "..(prefs.stopRare and "On" or "Off")
  control.rareButton.TextColor3=prefs.stopRare and mint or rgb(255,178,115)
  if prefs.autoCatch then control.rareButton.Text="Pause on rare: Off" end
  if control.paintCatch then control.paintCatch() end
end
control.refreshRare()
function control.rareMode(catch,stop)
  if control.capture and control.capture.unique then return end
  prefs.autoCatch=catch
  prefs.stopRare=stop and not catch
  if control.rescue and control.rescue.catch then control.rescue=nil end
  control.capture=nil control.readyAt=nil pending=nil
  control.refreshRare()
  log(catch and "Auto Catch: On" or prefs.stopRare and "Pause on rare: On" or "Normal attacks on Alpha, Shiny and Shiny Alpha")
end
control.rareButton.MouseButton1Click:Connect(function()
  control.rareMode(false,not prefs.stopRare)
end)
-- An already open trainer team picker can hide both the foe and the original Yes/No menu.
function control.recoverTrainer(c,scene)
  if control.capture or control.rescue or control.wildScene==scene or not prefs.trainerSwitch then return end
  local menu=c:FindFirstChild("Menu")
  local team=menu and menu:FindFirstChild("Equipe")
  if not visible(team) then return end
  local hud=scene:FindFirstChild("HUD")
  local foe=hud and hud:FindFirstChild("foeBox")
  if not foe or visible(foe) or not visible(hud:FindFirstChild("playerBox")) then return end
  local d=c:FindFirstChild("Dialog")
  local dia=d and d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  if not box or visible(box) or visible(d:FindFirstChild("Escolha")) then return end
  local text=letters(box)
  local _,last=text:find(intro,1,true)
  if not last or text:sub(-#question)~=question then return end
  local selected=team:FindFirstChild("Escolhido",true)
  if not visible(selected) then return end
  local send=false
  for _,b in ipairs(buttons(selected)) do
    if ready(b) and battleName(letters(b))=="sendout" then send=true break end
  end
  if not send then return end
  matchup.scanGear(team)
  local plan=matchup.trainerPlan(text:sub(last+1,#text-#question),team,nil,true)
  if not plan or plan.hud~=hud then return end
  plan.at=os.clock() plan.opened=true
  control.rescue=plan
  log("Resumed trainer selection vs "..(plan.foe.title or plan.foe.name))
  return true
end
function control.guard()

  local c=getCanvas()
  local battle=c and c:FindFirstChild("Battle")
  local scene=battle and battle:FindFirstChild("Batalha")
  if not visible(scene) then
    local cap=control.capture
    if cap and cap.unique and cap.awaiting and not (control.farm and matchup.history.result=="loss") then
      local u=control.collection
      u.ready=false u.uncertain=true u.total=nil
      control.paintCatch()
      control.captureStop("Throw unconfirmed. Refresh Dex > Caught")
      control.scene=nil control.readyAt=nil control.capture=nil control.wildScene=nil
      return false
    end
    control.scene=nil control.readyAt=nil control.capture=nil control.wildScene=nil
    return true
  end
  if scene~=control.scene then control.noDamage=nil control.scene=scene control.readyAt=nil end
  local ok,rare,known=pcall(control.scan,scene)
  if ok then
    if control.capture and control.capture.scene~=scene then
      if control.capture.unique and control.capture.awaiting then
        control.collection.ready=false control.collection.total=nil
        control.capture=nil control.paintCatch()
        control.captureStop("Throw unconfirmed. Refresh Dex > Caught") return false
      end
      control.capture=nil
    end
    if control.wildScene~=scene then
      local d=c:FindFirstChild("Dialog")
      local dia=d and d:FindFirstChild("Dialogo")
      local box=dia and dia:FindFirstChild("Caixa")
      if visible(box) then
        for _,v in ipairs(box:GetDescendants()) do
          if v.Name=="Miolo" and visible(v) then
            local sig=letters(v)
            if sig:match("^1:67,75:94,164:94,180:94,127:94,") or sig:match("^244:67,151:94,485:67,75:94,164:94,180:94,127:94,") then
              if matchup.history.mode~="trainer" then control.wildScene=scene end
              break
            elseif matchup.history.scene==scene then
              local msg=battleName(sig)
              if msg and (msg:find("wantstobattle",1,true) or msg:find("wouldliketobattle",1,true)
                or msg:find("challengedyou",1,true) or msg:find("challengedby",1,true)) then
                matchup.history.mode="trainer" matchup.history.wild=nil control.wildScene=nil
                break
              end
            end
          end
        end
      end
    end
    if not control.ivBusy then
      control.ivBusy=true
      local token=epoch
      local success,err=pcall(control.logEncounter,scene,rare,known)
      control.ivBusy=false
      if not success and not control.ivError then control.ivError=true log("Encounter log: "..tostring(err)) end
      if epoch~=token or not alive then return false end
    else return false end
    local h=matchup.history
    local collecting=control.collection.active and not control.ev and not control.rift
    if h.scene==scene and h.mode=="trainer" then
      control.wildScene=nil rare=nil
      if control.capture then
        control.capture=nil pending=nil
        if control.rescue and control.rescue.catch then control.rescue=nil end
      end
    elseif h.scene==scene and h.wild then control.wildScene=scene end
    local priority=rare and prefs.autoCatch and not control.rift
    if priority and control.wildScene==scene and control.capture and control.capture.checking then control.capture=nil end
    if (collecting or priority) and control.wildScene==scene then
      if known and not control.capture then
        local _,foe,hud,team=matchup.read()
        if foe and not team and hud==scene:FindFirstChild("HUD") then
          local reason=control.collectWild(scene,foe,rare)
          if reason then control.captureStop(reason) return false end
        else
          local d=c:FindFirstChild("Dialog")
          if d and (visible(d:FindFirstChild("Acoes")) or visible(d:FindFirstChild("Golpes"))) then
            control.captureStop("Cannot identify wild species") return false
          end
        end
      end
      rare=nil
    elseif collecting then
      if rare and h.mode~="trainer" then rare=nil end
    elseif priority and not control.capture then
      control.capture={scene=scene,rare=rare,checking=true}
      pending=nil
      log(rare.." found. Checking for a wild encounter.")
    end
    if control.capture then control.capture.wild=control.wildScene==scene end
    if priority or (not control.ev and (prefs.autoCatch or not prefs.stopRare)) then rare=nil end
  end
  if not ok or rare then
    enable(false)
    gui.Enabled=true
    local msg=ok and (rare.." encounter! Take over manually.") or "Opponent check failed. Paused."
    state.Text=ok and (rare.." found") or "Paused"
    show(msg) log(msg)
    return false
  end
  if not known then
    local menu=c:FindFirstChild("Menu")
    if visible(menu and menu:FindFirstChild("Equipe")) and matchup.fainted(scene:FindFirstChild("HUD")) then return true end
    if control.recoverTrainer(c,scene) then return true end
    if control.rescue and (not control.capture or control.rescue.catch==control.capture) then
      local menu=c:FindFirstChild("Menu")
      if visible(menu and menu:FindFirstChild("Equipe")) then return true end
    end
    control.readyAt=nil
    local d=c:FindFirstChild("Dialog")
    if visible(d) and (trainerPrompt(d) or visible(d:FindFirstChild("AprenderGolpe"))) then return true end
    if visible(d) and not visible(d:FindFirstChild("Escolha")) then
      local dia=d:FindFirstChild("Dialogo")
      local box=dia and dia:FindFirstChild("Caixa")
      if visible(box) and visible(box:FindFirstChild("Seta",true)) then
        if control.capture then return true end
        local _,_,kind=choose(d)
        if kind=="text" then return true end
      end
    end
    show("Waiting for opponent details") return false
  end
  if not control.readyAt then control.readyAt=os.clock()+.55 end
  if os.clock()<control.readyAt then show("Checking for Shiny / Alpha") return false end
  return true
end

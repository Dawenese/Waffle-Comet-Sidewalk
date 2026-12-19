do
  function control.trialWalk(ok,report,maps,origins,root,onMap,plan,walk,tile,key)
    local zone="hashira_campo"
    if not onMap(zone) then return false,"Go to Hashira training field" end
    for _,npc in ipairs(maps[zone].npcs or {}) do
      if npc.id=="ht_goto" then
        local r=control.trials
        local sides={{-1,0,"D"},{0,1,"W"},{1,0,"A"},{0,-1,"S"}}
        local start=(r.attempts-1)%#sides
        local md=maps[zone]
        local function safe() return ok() and onMap(zone) and not chestBlocked() end
        for i=0,#sides-1 do
          if not safe() then return false,"Interrupted" end
          local side=sides[1+(start+i)%#sides]
          local x,z=npc.x+side[1],npc.y+side[2]
          local idx=z*md.w+x+1
          if md.solid:sub(idx,idx)=="0" then
            local target=tile(zone,x,z)
            r.approach=side[3]
            local reached,reason=walk(zone,target)
            if reached and safe() then
              if not key(Enum.KeyCode[side[3]],.12,safe) or not safe() then return false,"Interrupted" end
              local delta=root.Position-target
              if math.abs(delta.X)<2 and math.abs(delta.Z)<2 then
                return key(Enum.KeyCode.E,.09,safe)
              end
            elseif reason~="No clear route" and reason~="Path obstructed" and reason~="Walk timed out" then
              return false,reason
            end
          end
        end
        return false,"Replanning Goto approach"
      end
    end
    return false,"Check Goto"
  end
  function control.trialStep(c)
    local r=control.trials
    if not r or not c then return end
    if control.travel or control.farm or questOn or control.rift then control.setTrials(false) return end
    local battle=c:FindFirstChild("Battle")
    if visible(battle and battle:FindFirstChild("Batalha")) or matchup.history.active then
      r.returnAt=nil
      r.fighting=true r.retry=os.clock()+2 r.attempts=0
      control.paintTrials("In battle")
      return false
    end
    if r.fighting then
      r.entering=nil r.selected=nil r.attempts=0
      r.fighting=false r.runs=r.runs+1 r.best=math.max(r.best,r.kos) r.last=r.kos r.kos=0
      control.paintTrials("Returning to Goto")
      r.returnAt=os.clock() r.traceAt=nil r.walkResult=nil r.approach=nil r.lastLine=nil
      matchup.history:event("trial_complete",{trial=r.target,runs=r.runs,defeated=r.last,best=r.best})
      r.retry=os.clock()+2
    end
    if os.clock()<r.retry then return true end
    r.retry=os.clock()+.35
    local d=c:FindFirstChild("Dialog")
    local choices=d and d:FindFirstChild("Escolha")
    local menu=choices and choices:FindFirstChild("Menu")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local function press(btn,note)
      control.paintTrials(note)
      if btn and ready(btn) and btn.Active then
        r.retry=os.clock()+.85
        r.attempts=0
        if firesignal then firesignal(btn.Activated,nil,1)
        else
          local xy=btn.AbsolutePosition+btn.AbsoluteSize*.5+GuiService:GetGuiInset()
          task.delay(.07,control.mouse(xy.X,xy.Y,false,nil,btn))
        end
      end
      return true
    end
    local trials=d and d:FindFirstChild("ProvasTreino")
    if visible(trials) then
      local row=trials:FindFirstChild("Prova_"..r.target:lower(),true)
      if not row then control.paintTrials(r.target.." unavailable") return true end
      r.selected=true
      return press(row:FindFirstChild("Jogar"),"Starting "..r.target)
    end
    local panel=d and d:FindFirstChild("TREINOHASHIRA")
    if visible(panel) then
      local list=buttons(panel:FindFirstChild("Painel"))
      for _,v in ipairs(list) do
        local prefix={}
        for token in letters(v):gmatch("[^,]+") do
          local ch=battleGlyph[token]
          if not ch or not ch:match("%a") then break end
          prefix[#prefix+1]=ch
        end
        if letters(panel):sub(1,25)=="218:67,1:67,166:67,127:67" and table.concat(prefix)==r.rank:lower() then
          r.entering=os.clock()
          return press(v,r.rank.." / "..r.target)
        end
        if battleName(letters(v))=="trials" then return press(v,"Opening Trials") end
      end
      control.paintTrials(r.rank.." unavailable / stop to change rank")
      return true
    end
    if visible(menu) or visible(box) then
      local text={}
      for token in letters(box):gmatch("[^,]+") do
        text[#text+1]=battleGlyph[token] or (token=="297:94" and "" or "_")
      end
      local line=table.concat(text)
      local speaker=line:find(r.target:lower(),1,true)==1
      if visible(menu) then
        for _,v in ipairs(buttons(menu)) do
          if speaker and (line=="sanemireadyrookie?norunningawayonceitstarts." or
            (r.entering and os.clock()-r.entering<45 and (line:find("ready",1,true) or line:find("startthetrial",1,true))
              and not line:find("cost",1,true) and not line:find("spend",1,true))) and battleName(letters(v))=="yes" then
            r.entering=os.clock()
            return press(v,"Confirm "..r.target)
          end
          if line=="gotolightanotherone?" and battleName(letters(v))=="no" then return press(v,"Skip incense") end
        end
      elseif not control.purchaseHold and not visible(d:FindFirstChild("Confirmar")) and not visible(choices)
        and not visible(d:FindFirstChild("AprenderGolpe")) and workspace:FindFirstChild("Mapa3D_hashira_campo")
        and (speaker or line:sub(1,4)=="goto" or (r.returnAt and visible(box:FindFirstChild("Seta",true)))) then
        local btn=box:FindFirstChildOfClass("TextButton")
        local note=line:sub(1,4)=="goto" and "Talking to Goto" or r.target.." dialogue"
        local repeatLine=r.lastLine==line
        r.lastLine=line
        if not btn or not ready(btn) or not btn.Active or (repeatLine and not r.keyRetry) then
          r.keyRetry=true
          control.paintTrials(note)
          r.retry=os.clock()+.55
          local up=control.key(Enum.KeyCode.E)
          task.delay(.06,up)
          return true
        end
        r.keyRetry=false
        return press(btn,note)
      end
      control.paintTrials("Review prompt / "..(line or ""):sub(-38))
      return true
    end
    if r.entering and os.clock()-r.entering<15 then return true end
    if not workspace:FindFirstChild("Mapa3D_hashira_campo") then control.paintTrials("Go to Hashira training field") return true end
    if control.purchaseHold or visible(choices) or visible(d and d:FindFirstChild("Confirmar")) then return true end
    r.returnAt=r.returnAt or os.clock()
    if r.attempts>=4 then r.attempts=0 r.retry=os.clock()+1.2 control.paintTrials(r.walkResult or "Checking Goto") return true end
    r.selected=nil r.entering=nil
    r.attempts=r.attempts+1
    local token=epoch
    local function ok() return alive and enabled and epoch==token and control.trials==r end
    questBusy=true
    control.paintTrials("Walking to Goto")
    task.spawn(function()
      local success,result,why=pcall(nurseTrip,ok,control.paintTrials,control.trialWalk)
      questBusy=false
      if ok() then
        local note=success and (result and "Speaking to Goto" or why or "Retrying") or tostring(result)
        if note=="Interrupted" or note=="Path obstructed" then
          if UIS:GetFocusedTextBox() then note="Close chat to interact"
          elseif GuiService.MenuIsOpen then note="Close settings to interact"
          elseif control.purchaseHold then note="Waiting for purchase prompt"
          else
            local m=c:FindFirstChild("Menu")
            if visible(m) then
              for _,x in ipairs(m:GetChildren()) do
                if x:IsA("GuiObject") and visible(x) and x.Name~="Objetivo" and not passiveScoreboard(x) then
                  note="Close "..x.Name break
                end
              end
            end
          end
        end
        control.paintTrials(note)
        r.walkResult=note
        r.retry=os.clock()+.7
      end
    end)
    return true
  end
end
do
local focusConn=RunService.RenderStepped and RunService.RenderStepped:Connect(function()
  if alive and enabled then control.updateRaidFocus() end
end)
local loopConn=RunService.Heartbeat:Connect(function()
  if not alive then return end
  if Players.LocalPlayer~=LP or LP.UserId~=control.collection.owner then
    if enabled then enable(false) end
    show("Player changed. Reload to sync the new Dex.")
    return
  end
  -- Daily rewards are independent of travel and battle, including while paused.
  if os.clock()>=(control.dailyAt or 0) then
    control.dailyAt=os.clock()+.5
    local c=getCanvas()
    local menu=c and c:FindFirstChild("Menu")
    local welcome=menu and menu:FindFirstChild("BoasVindas")
    local board=welcome and welcome:FindFirstChild("Prancha")
    local pane=board and board:FindFirstChild("Painel")
    local content=pane and pane:FindFirstChild("Conteudo")
    local daily=content and content:FindFirstChild("PegarDia")
    if visible(welcome) and visible(content) and visible(content:FindFirstChild('Dia1')) then
      if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or control.purchaseHold then return end
      local sig=visible(daily) and letters(daily) or ''
      local claimable=sig=="27:67,140:67,1:67,105:67,153:67"
      local tries=control.welcomeTries or 0
      if claimable and ready(daily) and tries<2 then
        control.welcomeTries=tries+1
        control.dailyAt=os.clock()+2.5
        local v=game:GetService("VirtualInputManager")
        v:SendKeyEvent(true,Enum.KeyCode.Z,false,game)
        task.delay(.075,function() v:SendKeyEvent(false,Enum.KeyCode.Z,false,game) end)
        matchup.history:event("daily_attempt",{source="welcome",attempt=tries+1})
      elseif (tries>0 or enabled) and ready(pane:FindFirstChild("Fechar")) then
        if claimable then log("Daily reward unconfirmed / check Rewards") end
        matchup.history:event("daily_dismiss",{source="welcome",unconfirmed=claimable,glyph=sig})
        control.dailyAt=os.clock()+2
        local v=game:GetService("VirtualInputManager")
        v:SendKeyEvent(true,Enum.KeyCode.X,false,game)
        task.delay(.075,function() v:SendKeyEvent(false,Enum.KeyCode.X,false,game) end)
      end
      return
    elseif not visible(welcome) then control.welcomeTries=nil end
    local bonus=menu and menu:FindFirstChild("BonusDiario")
    local panel=bonus and bonus:FindFirstChild("Painel")
    local claim=panel and panel:FindFirstChild("Botao")
    if visible(bonus) and visible(panel) and ready(claim) then
      local sig=letters(claim)
      local day=sig:match("^27:67,140:67,1:67,105:67,153:67,40:67,1:67,309:67,(%d+):67$")
      if day and control.buttonAction(claim) then
        control.dailyAt=os.clock()+2
        control.dailyPending=day
        log("Daily bonus / claim requested")
        matchup.history:event("daily_claim",{glyph=day})
        return
      end
    elseif control.dailyPending and not visible(bonus) then
      matchup.history:event("daily_closed",{glyph=control.dailyPending})
      control.dailyPending=nil
    end
  end
  if (enabled or control.purchaseHold or control.dexScanning) and control.purchaseStep() then return end
  if control.dexScanning then return end
  if os.clock()>=(control.maintenanceAt or 0) then
    control.maintenanceAt=os.clock()+1
    if prefs.page=="Dex" and gui.Enabled then control.tickDex() end
    if prefs.page=="Store" then control.paintStore() end
    if prefs.page=="Stats" then control.refreshStats() end
    if enabled then
      local ok,err=pcall(control.watchdog,getCanvas(),os.clock())
      if not ok then
        if control.hunt and control.dexDiag then control.dexDiag("watchdog_error",tostring(err):sub(-100)) end
        enable(false) show("Watchdog error. See Activity.") log(tostring(err))
      end
    end
    if LP.UserId and not settings.writing then task.spawn(settings.save) end
  end
  if os.clock()>=(control.inventoryAt or 0) then
    control.inventoryAt=os.clock()+.6
    local c=getCanvas()
    local menu=c and c:FindFirstChild("Menu")
    local bag=menu and menu:FindFirstChild("Mochila")
    if visible(bag) and control.findOrbs(bag) then control.paintCatch() end
    if visible(menu) then control.syncCaught(menu) end
    local party=menu and menu:FindFirstChild("Equipe")
    if visible(party) then matchup.scanGear(party) end
    if enabled and matchup.history.active then
      local battle=c and c:FindFirstChild("Battle")
      local scene=battle and battle:FindFirstChild("Batalha")
      if visible(scene) then matchup.observeHP(scene:FindFirstChild("HUD")) end
    end
  end
  if not enabled then
    local c=getCanvas()
    local battle=c and c:FindFirstChild("Battle")
    local scene=battle and battle:FindFirstChild("Batalha")
    if not visible(scene) then control.observedWild=nil
    elseif control.observedWild~=scene then
      local d=c:FindFirstChild("Dialog")
      local dia=d and d:FindFirstChild("Dialogo")
      local box=dia and dia:FindFirstChild("Caixa")
      if visible(box) then
        local sig=letters(box)
        if sig:match("^1:67,75:94,164:94,180:94,127:94,") or sig:match("^244:67,151:94,485:67,75:94,164:94,180:94,127:94,") then control.observedWild=scene end
      end
    end
    return
  end
  local canvas=getCanvas()
  local trial=control.trials
  if trial and trial.returnAt and os.clock()-trial.returnAt>15 and os.clock()>=(trial.traceAt or 0) then
    trial.traceAt=os.clock()+30
    local info={trial=trial.target,rank=trial.rank,stage=trial.stage,walk=trial.walkResult,
      tile=trial.tile,input=trial.input,stalls=trial.stalls,approach=trial.approach,attempts=trial.attempts,elapsed=math.floor(os.clock()-trial.returnAt),walking=questBusy,
      focused=control.focused(),typing=UIS:GetFocusedTextBox()~=nil,settings=GuiService.MenuIsOpen}
    task.defer(function() pcall(matchup.history.event,matchup.history,"trial_return_wait",info) end)
  end
  if control.pauseAfterCatch and not visible(control.pauseAfterCatch) and not control.justCaught then
    control.pauseAfterCatch=nil enable(false) show("Single encounter finished") return
  end
  if control.storyTutorial(canvas) then return end
  if (control.travel or control.farm or questOn or control.rift or chestOn) and not busy and not questBusy and not control.moving
    and os.clock()>=(control.mountAt or 0) and LP.Character and LP.Character.FindFirstChild and Enum.KeyCode.B
    and not LP.Character:FindFirstChild("AA_Montaria") and not chestBlocked() and not matchup.history.active and not control.capture then
    control.mountAt=os.clock()+2
    local up=control.key(Enum.KeyCode.B)
    task.delay(.08,up)
    return
  end
  if not busy and not control.pointerBusy() then
    local ok,active=pcall(control.pillarStep,canvas and canvas:FindFirstChild("Menu"))
    if not ok then
      local state=control.pillar
      if state and state.up then pcall(state.up) end
      control.pillar=nil
      log("Pillar Guard: "..tostring(active))
      enable(false)
      return
    end
    if active then return end
  end
  if busy or os.clock()<nextTick then return end
  -- Apply the budget even when a guard, farm or quest returns early.
  nextTick=os.clock()+.10
  if matchup.last and not visible(matchup.last.hud) then matchup.last=nil end
  if matchup.submitted then
    local c=getCanvas()
    local d=c and c:FindFirstChild("Dialog")
    if not visible(d and d:FindFirstChild("Golpes")) then
      matchup.last=matchup.submitted
      matchup.submitted=nil matchup.entry=nil
    end
  end
  -- File appends can yield. Do not let the next heartbeat finish the same raid again.
  busy=true
  local watchToken=epoch
  local watchOK,watchError=pcall(matchup.history.watch,matchup.history)
  busy=false
  if not alive or not enabled or watchToken~=epoch then return end
  if not watchOK then log("History error: "..tostring(watchError)) end
  if not control.guard() then return end
  if control.storeCatch(canvas) then return end
  if control.dismissInvite() then return end
  if control.trials and not questBusy then
    local r=control.trials
    busy=true
    local ok,handled=pcall(control.trialStep,canvas)
    busy=false
    if not ok then
      r.retry=os.clock()+3
      control.paintTrials("Retrying / "..tostring(handled):sub(-52))
      return
    end
    if handled or not enabled or control.trials~=r then return end
  end
  if control.rift and not questBusy then
    local ok,handled=pcall(control.riftStep,canvas)
    if not ok then control.setRift(false) log("Raid stopped: "..tostring(handled)) return end
    if handled then return end
  end
  if questBusy or watchBattle() then return end
  if not control.trials and not control.rift and (matchup.history.mode~="raid" or not matchup.history.active) then
    if control.travel and control.runTravel() then return end
    if control.runFarm() then return end
    if handleQuest() then return end
    if chestOn and not control.travel and not questOn and handleChest() then return end
  end
  if advice.Visible then
    local canvas=getCanvas()
    local dialog=canvas and canvas:FindFirstChild("Dialog")
    if not visible(dialog and dialog:FindFirstChild("AprenderGolpe")) then
      advice.Visible=false
      offerKey=nil
    end
  end
  busy=true
  local token=epoch
  control.interval=.25
  local ok,err=pcall(step)
  busy=false
  if token==epoch then nextTick=math.max(nextTick,os.clock()+control.interval) end
  if alive and token==epoch and not ok then
    enable(false)
    log("Stopped: "..tostring(err))
    show("Error. See log.")
  end
end)
local inputConn=UIS.InputBegan:Connect(function(input,processed)
  if processed or UIS:GetFocusedTextBox() then return end
  if input.KeyCode==Enum.KeyCode.F6 then control.toggleFarm() end
  if input.KeyCode==Enum.KeyCode.F7 then setQuest(not questOn) end
  if input.KeyCode==Enum.KeyCode.Home then gui.Enabled=not gui.Enabled end
  if input.KeyCode==Enum.KeyCode.F8 then enable(not enabled) end
end)
local h={}
function h:FarmLane() return control.lane end
function h:UnknownLabels() return matchup.unknown end
function h:Destroy()
  chestDead=true
  alive=false
  enable(false)
  if focusConn then focusConn:Disconnect() end
  loopConn:Disconnect()
  inputConn:Disconnect()
  for _,conn in ipairs(control.pointerConnections or {}) do conn:Disconnect() end
  gui:Destroy()
end
_G.__AnimemonAutoBattle=h
end
enable(false)
matchup.loadBook()
matchup.history:init()
log("Panel ready")
log(control.rareButton.Text)

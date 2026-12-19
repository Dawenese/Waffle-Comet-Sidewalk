local function step()
  local c=getCanvas()
  local d=c and c:FindFirstChild("Dialog")
  local menu=c and c:FindFirstChild("Menu")
  if not visible(d) and not (d and control.capture and menu and visible(menu:FindFirstChild("Mochila")))
    and not (menu and visible(menu:FindFirstChild("Equipe")) and (control.rescue or control.capture or control.farm)) then pending=nil show("Waiting for dialog") return end
  if visible(menu and menu:FindFirstChild("Equipe")) then
    matchup.doublePlan=nil matchup.paired=nil matchup.last=nil matchup.submitted=nil matchup.entry=nil
    if control.capture and not control.rescue then
      local battle=c:FindFirstChild("Battle")
      local scene=battle and battle:FindFirstChild("Batalha")
      local hud=scene and scene:FindFirstChild("HUD")
      if scene==control.capture.scene and matchup.fainted(hud) then
        local cap=control.capture
        cap.awaiting=nil cap.thrown=nil cap.plan=nil cap.lastHP=nil cap.peak=nil
      end
    end
    if control.rescue then control.rescue.opened=true end
    if control.ev then control.evStop("Broly needs attention / check team") return end
    pending=nil show("Checking team")
    pickReserve(c,menu.Equipe)
    return
  end
  if control.rescue then
    if not control.rescue.opened and os.clock()-control.rescue.at<(control.rescue.trainer and 3 or 1.2) then show("Opening team") return end
    control.rescue=nil
  end
  teamPick,teamCount,teamAt=nil,0,0
  local choice=visible(d:FindFirstChild("Escolha"))
  if control.capture and choice then control.captureStop("Capture choice needs review") return end
  if control.capture and visible(d:FindFirstChild("Confirmar")) and not visible(d:FindFirstChild("AprenderGolpe")) then
    control.captureStop("Review capture confirmation") return
  end
  if pending and pending.kind=="trainer" and not choice then
    pending=nil show("Switch prompt closed") return
  end
  local ag=d:FindFirstChild("AprenderGolpe")
  if visible(ag) then pending=nil autoLearn(ag,d:FindFirstChild("Confirmar")) return end
  learnAttempt=nil
  if visible(d:FindFirstChild("Confirmar")) then
    pending=nil show("Waiting for manual confirmation") return
  end

  offerKey=nil
  local battle=c:FindFirstChild("Battle")
  local active=control.raid(battle)~=nil or visible(battle and battle:FindFirstChild("Batalha"))
  local festival=not active and choice and festivalReady(d)
  local train=not active and choice and control.hosuTrain(d)
  if not active and not festival and not train then
    matchup.hints=nil
    matchup.doublePlan=nil matchup.paired=nil matchup.last=nil matchup.entry=nil matchup.submitted=nil
    wasBattle=false
    pending=nil
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local arrow=visible(box) and box:FindFirstChild("Seta",true)
    local fastTalk=(questOn or control.travel) and arrow and not control.purchaseHold and not visible(d:FindFirstChild("Confirmar"))
    if not choice and not visible(d:FindFirstChild('Confirmar')) and visible(box) and (visible(arrow) or (questOn and fastTalk and letters(box)~=''))
      and not UIS:GetFocusedTextBox() and ((control.travel and not control.purchaseHold) or questOn or control.training() or control.returnCenter() or (control.farm and control.lane and visible(box:FindFirstChild("Nome",true))) or rewardButton() or (chestOn and chestInterrupted and visible(box:FindFirstChild("Nome",true)))) then
      if fastTalk then
        control.interval=.04
        if not visible(arrow) and os.clock()<(control.textSkipAt or 0) then return end
        control.textSkipAt=os.clock()+.18
      elseif control.travel then control.interval=.12 end
      show("Advancing dialogue")
      local release=control.key(Enum.KeyCode.E)
      task.wait(fastTalk and .035 or .08)
      release()
      return
    end
    show(questOn and questNote or "Idle")
    return
  end
  chestInterrupted=false
  if active and not wasBattle then
    wasBattle=true battles=battles+1 screens.Text=tostring(battles) log("Battle screen "..battles)
  end
  local b,msg,kind,comparison,delay,turn
  if train then
    b,msg,kind=train,"Board train to Hosu","train"
  elseif festival then
    b,msg,kind=festival,workspace:FindFirstChild("Mapa3D_sab_semlei") and "Ride Bon Chari" or workspace:FindFirstChild("Mapa3D_sab_mangue") and "Accept Duval mirror request" or workspace:FindFirstChild("Mapa3D_gym_konoha") and "Challenge Kakashi" or "Enter Sports Festival","festival"
  elseif choice then
    b,msg,kind,comparison,delay,turn=trainerChoice(c,d)
    if not b then pending=nil show("Waiting for manual choice") return end
  else
    b,msg,kind,comparison,delay,turn=choose(d)
    local e=control.ev
    if e then
      if not b and visible(d:FindFirstChild("Golpes")) then
        e.waiting=e.waiting or os.clock()
        if os.clock()-e.waiting>3 then control.evStop("Check Broly moves and PP") return end
      else e.waiting=nil end
    end
  end
  if not b then
    if active and not choice then control.interval=.045 end
    pending=nil show(msg) return
  end
  local now=os.clock()
  local key=msg
  if comparison then key=msg.."|"..comparison end
  local raidText=kind=="text" and msg=="Advance raid text"
  if kind=="text" then
    control.interval=.035
    key=raidText and matchup.history.raidSig or control.dialogueKey(b)
  end
  if pending and pending.b==b and pending.key==key then
    local retry=kind=="text" and .15 or 1
    if pending.time and now-pending.time<retry then
      if kind~="text" then control.interval=.24 end
      return
    end
    if pending.count>=3 then
      if kind=="text" then
        if not control.trials or raidText or choice or control.purchaseHold or visible(d:FindFirstChild("Confirmar"))
          or not ready(b) or now-pending.time<.9 then show("Waiting for dialogue to change") return end
        pending.count=0
        local up=control.key(Enum.KeyCode.E)
        task.delay(.06,up)
        pending.time=now
        return
      else
        log("Stopped: unchanged controls after 3 attempts. F8 to retry.")
        enable(false) return
      end
    end
  else pending={b=b,key=key,count=0,kind=kind,since=now} end
  if comparison and now-pending.since<delay then show("Comparing moves") return end
  local center=b.AbsolutePosition+b.AbsoluteSize*0.5
  local hits=PlayerGui:GetGuiObjectsAtPosition(center.X,center.Y)
  local top,covered
  for _,hit in ipairs(hits) do
    if hit==b or hit:IsDescendantOf(b) then top=hit break end
    if hit.Active then
      if hit==frame or hit:IsDescendantOf(frame) then covered=true
      else top=hit break end
    end
  end
  if not top or (top~=b and not top:IsDescendantOf(b)) then
    show("Button covered. Move the panel or press Home.") return
  end
  if covered and control.capture and not control.pointerBusy() and frame.Visible then
    frame.Visible=false
    task.delay(.45,function() if alive and frame.Parent then frame.Visible=true end end)
    control.interval=.06
    return
  end
  local inset=GuiService:GetGuiInset()
  local x,y=math.floor(center.X+inset.X),math.floor(center.Y+inset.Y)
  if kind=="catchTeam" then
    if not turn or not control.guard() or not control.validSwitch(turn,turn.hud)
      or control.catchHP(turn.catch.scene)~=turn.enemy or not b:FindFirstChild("menu_team",true) then pending=nil return end
    turn.at=os.clock() control.rescue=turn
  end
  if kind=="catchWeak" or kind=="catchInspect" then
    local cap=control.capture
    if not cap or not prefs.autoCatch or not control.guard() or control.capture~=cap or not cap.wild then pending=nil return end
    local btn,_,action,_,_,check=choose(d)
    if btn~=b or kind~=action or not enabled then pending=nil return end
    if kind=="catchWeak" then
      if not check or check.id~=turn.id or check.key~=turn.key or check.enemy~=turn.enemy
        or check.enemy~=control.catchHP(cap.scene) or not battleOption(b).ready then pending=nil return end
      cap.hitAt=os.clock() cap.lastHP=check.enemy
      cap.hero,cap.enemy,cap.level=check.key,check.foe,check.enemyLevel
      cap.move,cap.pp=check.id,check.pp
    end
  end
  if kind=="move" and not battleOption(b).ready then pending=nil return end
  if kind=="attack" or kind=="move" or kind=="foe" or kind=="rescue" then
    if control.collection.active and not control.ev and not control.rift and control.scene
      and control.wildScene~=control.scene and matchup.history.mode=="unknown" then
      -- A known owned, ordinary foe is safe to battle in either mode.
      local _,foe=matchup.read()
      local id=control.collectID(foe)
      local u=control.collection
      local ok,rare,known=pcall(control.scan,control.scene)
      if not (ok and known and not rare and id and u.ready and u.owned[id] and not control.batch) then
        show("Checking encounter type / protecting catch")
        control.interval=.25
        return
      end
    end
    if not control.guard() or control.capture then pending=nil return end
  end
  if kind=="throw" or kind=="orb" or kind=="pocket" or kind=="bag" then
    local cap=control.capture
    if matchup.history.mode=="trainer" and matchup.history.scene==control.scene then
      control.capture=nil pending=nil return
    end
    local hp=cap and cap.wild and control.catchHP(cap.scene)
    local orb=cap and cap.orb or prefs.orb
    if not hp or hp<=0 or (hp>control.catchLimit and not cap.unique) or (cap.throws or 0)>=control.throwLimit(cap) or not control.orbAllowed(orb) then
      control.captureStop("Recheck HP and orb") return
    end
    if kind=="throw" then
      local bag=menu:FindFirstChild("Mochila")
      if not visible(bag) or cap.thrown or control.throwButton(bag,orb)~=b then
        control.captureStop("Orb verification failed") return
      end
      if cap.unique then
        cap.used=cap.used or {}
        local stock=control.findOrbs(bag)
        if not stock or control.collectionOrb(cap,stock)~=orb then pending=nil return end
        cap.used[orb]=true
      end
      cap.awaiting=true cap.thrown=os.clock() cap.throws=(cap.throws or 0)+1
    end
  end
  if kind=="train" and control.hosuTrain(d)~=b then return end
  if kind=="trainer" then
    local token=epoch
    if not covered and not control.movePointer(x,y,b) then return end
    task.wait(0.12)
    if not alive or not enabled or token~=epoch then return end
      local audit=pending.count==0 and {reason="no yes button"} or nil
    local target,decision,_,_,_,checked=trainerChoice(c,d,audit)
    if turn and (not checked or checked.id~=turn.id or checked.hud~=turn.hud or checked.raw~=turn.raw or checked.choice~=turn.choice) then return end
    if target~=b or decision~=msg or visible(d:FindFirstChild("Confirmar")) or visible(d:FindFirstChild("AprenderGolpe")) then return end
    if audit then
      audit.decision=msg matchup.history.mode="trainer"
      matchup.history:event("trainer_review",audit)
    end
  end
  pending.time=now pending.count=pending.count+1
  attempts=attempts+1
  clickCount.Text=tostring(attempts)
  show(msg)
  -- raidWatch already recorded the visible line before this tick's tap.
  if kind=="text" and not raidText then control.declined=nil matchup.history:dialogue(b) end
  if kind=="throw" then
    local cap=control.capture
    cap.lastThrow={orb=cap.orb or prefs.orb,species=cap.unique,rare=cap.rare,enemyHP=control.catchHP(cap.scene),
      attempt=cap.throws,enemyLevel=cap.level,at=os.clock()}
    local r=cap.lastThrow
    matchup.history:event("throw_attempt",{orb=r.orb,species=r.species,rare=r.rare,enemyHP=r.enemyHP,
      attempt=r.attempt,enemyLevel=r.enemyLevel,cave=cap.cave,water=cap.water,underwater=cap.underwater})
  end
  if comparison and pending.count==1 then
    matchup.history:move(turn,comparison,msg)
    if turn.key then matchup.remember(turn.key,turn.slots) turn.slots=nil end
    matchup.doublePlan=turn.duo
    matchup.submitted=turn
    local function pct(n) return n and string.format("%.0f%%",n*100) or "?" end
    log("HP self "..pct(turn.hp).." / foe "..pct(turn.raidBossHP or turn.enemy).." | Scores: "..comparison)
    for _,btn in ipairs(buttons(b.Parent)) do
      if btn.Name=="Botao" and not btn:FindFirstChild("ui_back",true) and not battleOption(btn).id then
        for _,x in ipairs(btn:GetDescendants()) do
          if x.Name=="Miolo" and x.Parent.Name=="Texto" and visible(x) then
            matchup.unknown=matchup.unknown or {}
            matchup.unknown[letters(x)]=true
          end
        end
      end
    end
  end
  if kind=="trainer" and turn then
    turn.at=os.clock() control.rescue=turn control.declined=turn.choice
  end
  if kind=="checkSwitch" then
    if not turn or (not turn.spent and not prefs.emergency) or not control.guard() or control.capture or not b:FindFirstChild("ui_back",true) then return end
    if turn.spent then
      local seen=control.noDamage
      local opponent=turn.foe.origin or turn.foe
      if not seen or seen.hud~=turn.hud or seen.foe~=opponent then
        seen={hud=turn.hud,foe=opponent,ids={}} control.noDamage=seen
      end
      seen.ids[turn.id]=true
    end
    control.switchCheck=turn
  end
  if kind=="rescue" then
    if not turn or (not turn.spent and not prefs.emergency) or control.capture or not turn.id then return end
    control.switchCheck=nil
    turn.at=os.clock() control.rescue=turn control.rescued=true
  end
  if kind=="foe" then matchup.paired=turn
  elseif kind=="attack" then matchup.doublePlan=nil
  elseif kind=="text" then matchup.paired=nil matchup.doublePlan=nil end
  if kind~="text" then log("Attempt: "..msg) end
  -- Plain text reaches here without yielding since this tick's rare check.
  local release=control.mouse(x,y,kind=="text",kind,b,covered)
  task.wait(kind=="trainer" and 0.1 or 0.04)
  release()
end

function control.cancel()
  control.pauseAfterCatch=nil control.farmFallback=nil
  if control.ev then control.ev.check=true control.ev.waiting=nil end
  control.restoreRaidFocus()
  if control.travel then control.stopTravel() end
  if control.hunt then
    control.stopHunt()
    if control.farm then control.setFarm(false) end
  end
  if control.collection and control.beforeHunt~=nil then control.stopHunt() end
  matchup.history:finish("paused")
  matchup.hints=nil
  matchup.doublePlan=nil matchup.paired=nil matchup.last=nil matchup.entry=nil matchup.submitted=nil
  control.lane=nil control.readyAt=nil control.stalls=0 control.retryAt=0
  inFight,chestInterrupted,wasBattle=false,false,false
  questSerial=questSerial+1
  questAt,watchAt,nextScan=0,0,0
  questNote="Tracking objective"
  visits,approaches={},{}
  stage,recheck,errors,lastGoal,repeats=nil,0,0,nil,0
  learnAttempt,offerKey=nil,nil
  teamPick,teamCount,teamAt=nil,0,0
  advice.Visible=false
end

local function choose(d)
  if control.capture then
    if visible(d:FindFirstChild("Alvos")) then return control.captureStop("Multiple targets") end
    local b,msg,kind,_,_,plan=control.catchAction(d,control.capture)
    if msg then return b,msg,kind,nil,nil,plan end
  end
  local targets=d:FindFirstChild("Alvos")
  if visible(targets) then
    local target,lowest
    local choices={}
    local plan=matchup.doublePlan
    for _,b in ipairs(buttons(targets)) do
      if ready(b) then
        local c={button=b,labels={}}
        for _,v in ipairs(b:GetDescendants()) do
          if v.Name=="Miolo" and visible(v) then
            local sig=letters(v)
            local amount=sig:match("^41:0,324:0,300:0,529:0,57:0,119:0,(.-),578:0$")
            if amount then
              c.hp=decodeHP(amount..",550:0,215:0,207:0,207:0")
            elseif plan then
              local key=word(v,digits) or battleName(sig) or ""
              for _,f in ipairs(plan.foes) do
                local name=plain(f.name)
                if key==name or key:match("^foe(.+)$")==name then c.labels[name]=true end
              end
            end
          end
        end
        if c.hp and c.hp>0 then
          choices[#choices+1]=c
          if not lowest or c.hp<lowest then target,lowest=b,c.hp end
        end
      end
    end
    if plan and target then
      local _,_,hud,team=matchup.read()
      local c=team and plan.hud==hud and team.sig==plan.sig and matchup.target(plan,choices)
      if c then return c.button,"Target foe #"..plan.target.." at "..c.hp.."% HP","foe",nil,nil,plan end
      if #choices>1 and os.clock()-plan.time<1.25 then return nil,"Reading opponent labels" end
    end
    if target then return target,"Fallback foe at "..lowest.."% HP","foe" end
    return nil,"Checking opponent targets"
  end
  local g=d:FindFirstChild("Golpes")
  if visible(g) then
    local player,foe,hud,team=matchup.read()
    if control.ev and player and (player.origin or player)~=Data.Species.broly then return control.evStop("Put Broly first to train") end
    local shown=foe
    local scans,hints,coarse={},{},{}
    for _,b in ipairs(buttons(g)) do
      if b.Name=="Botao" and not b:FindFirstChild("ui_back",true) then
        local o=battleOption(b,player)
        scans[#scans+1]=o
        local m=Moves[o.id]
        if m and m.type and m.cat~="sta" and not o.cursed and (o.factor or o.normal) then
          hints[m.type]=o.factor or 1
          coarse[m.type]=not o.explicit and (o.factor==2 or o.factor==.5)
        end
      end
    end
    local clue=matchup.history.formClue
    if not team and not control.capture then
      foe=matchup.reserveForm(shown,hints,coarse) or shown
      if clue and clue.hud==hud and clue.shown==shown and foe==shown then foe=clue.profile end
    end
    -- A missing badge can borrow the same attack type's visible badge on this screen only.
    if not team and not control.capture and foe and not (hud and hud.Name=="RaidHUD") then
      local byType={}
      for _,o in ipairs(scans) do
        local m=Moves[o.id]
        local f=o.factor or (o.normal and 1)
        if m and m.type and m.cat~="sta" and not m.fixedDamage and not m.ohko and not o.cursed and f then
          local old=byType[m.type]
          if old==nil then byType[m.type]=f elseif old~=f then byType[m.type]=false end
        end
      end
      for _,o in ipairs(scans) do
        local m=Moves[o.id]
        local f=m and byType[m.type]
        if f and f>0 and not o.factor and not o.normal and m.cat~="sta" and not m.fixedDamage and not m.ohko then
          o.factor=f o.sameBadge=true
        end
      end
    end
    local effects,hp
    if not team and player and foe and hud and hud.Name~="RaidHUD" and not control.capture then
      local selfBox=hud:FindFirstChild("playerBox")
      local lv,cur,cap=matchup.stats(selfBox)
      hp=cur and cap and cap>0 and cur/cap or matchup.health(selfBox)
      local key=matchup.identity(plain(matchup.labels[player] or player.name),lv,cap)
      effects=matchup.bindEffects(hud,player,foe,key)
      matchup.settleEffects(effects,hp,matchup.health(hud:FindFirstChild("foeBox")))
    end
    local slots,options={},{}
    local pick,rows,incomplete=nil,{},false
    for _,o in ipairs(scans) do
      do
        local b=o.button
        local m=Moves[o.id]
        o.entry=player and matchup.entry and matchup.entry==plain((matchup.labels and matchup.labels[player]) or player.name)
        o.hp=hp
        if effects then o.actor=effects.us o.targetState=effects.them end
        o.m=m slots[#slots+1]=o
        o.slot=#rows+1
        o.label=names[o.id] or o.id or ("Slot "..o.slot)
        local skip
        if o.cursed then skip="cursed"
        elseif o.pp==0 then skip="empty"
        elseif o.factor==0 then skip="immune"
        elseif not o.ready then skip="disabled" incomplete=true
        elseif not m then
          skip="unreadable" incomplete=true
          if o.ready then
            for _,layer in ipairs(b:GetDescendants()) do
              if layer.Name=="Miolo" and layer.Parent.Name=="Texto" and visible(layer) then
                matchup.unknown=matchup.unknown or {}
                matchup.unknown[letters(layer)]=true
                o.unknownGlyphs=letters(layer):sub(1,450)
              end
            end
          end
        else
          o.raid=hud and hud.Name=="RaidHUD"
          if o.raid and foe and not o.factor and not o.normal then
            local hint=matchup.history:raidHint(foe.name,m.type)
            if hint then o.factor=hint=="strong" and 2 or .5 o.raidHint=true end
          end
          o.rank,o.reason=matchup.rank(o,m,player,foe)
          if not o.rank then skip="immune"
          else
            options[#options+1]=o
            if not pick or o.rank>pick.rank then pick=o end
          end
          if not m or not o.pp or not o.effective then incomplete=true end
        end
        o.excluded=skip
        local eff=o.effective or o.factor
        local value=skip or (o.rank<0 and (m and m.cat=="sta" and "support" or "fallback") or string.format("%.1f",o.rank))
        rows[o.slot]=o.label.." "..(o.pp or "?").."PP "..(eff or "?").."x "..value
      end
    end
    if control.capture and team then return control.captureStop("Multiple targets") end
    if team then
      local btn,msg,kind,scores,delay,turn=matchup.duoPick(team,slots)
      if btn then return btn,msg,kind,scores,delay,turn end
      if pick and pick.m and (pick.m.cat~="sta" or pick.m.fakeOut) then
        pick=nil
        for _,o in ipairs(options) do if o.m and o.m.cat=="sta" then pick=o break end end
      end
    end
    local turn=matchup.context(player,foe,hud,slots)
    if effects then
      turn.submittedEffects=true
      local function summary(a)
        return {charges=a.charge,impulse=a.impulse,flow=a.flow,ash=a.ash,plates=a.plates,passive=a.sp.passive,regen=matchup.trait(a.sp).regen}
      end
      turn.traits={hero=summary(effects.us),foe=summary(effects.them)}
    end
    if foe and foe.portrait then turn.formSource="portrait"
    elseif foe~=shown then turn.formSource=clue and clue.profile==foe and clue.source or "HUD match" turn.shown=shown end
    turn.evidence=hints turn.categories=coarse
    if hud and hud.Name=="RaidHUD" then
      turn.slots=slots turn.raidHero=player and player.name
      -- The raid HUD may omit level and max HP. Never guess between duplicate heroes.
      if player and not control.capture then
        local who=plain((matchup.labels and matchup.labels[player]) or player.name)
        local only
        for id,row in pairs(matchup.party or {}) do
          if id:match("^([^|]+)|")==who then
            if only or not row then only=nil break end
            only=id
          end
        end
        if only and matchup.gear[only] then
          local ctx={key=only,hp=turn.hp}
          pick=matchup.applyGear(ctx,options,pick)
          turn.item=ctx.item
        end
      end
    end
    if foe and hud then
      matchup.hints={hud=hud,foe=shown,types=hints,resolved=foe,coarse=coarse}
    end
    if player and hud and hud.Name~="RaidHUD" then
      local level,liveHP,cap=matchup.stats(hud:FindFirstChild("playerBox"))
      matchup.sync(plain(matchup.labels[player] or player.name),level,liveHP,cap,player)
      turn.key=matchup.identity(plain((matchup.labels and matchup.labels[player]) or player.name),level,cap)
      turn.slots=slots
      turn.level=level turn.cap=cap
      turn.enemyLevel=matchup.stats(hud:FindFirstChild("foeBox"))
      if not team and not control.capture and workspace and workspace.FindFirstChild and workspace:FindFirstChild("Mapa3D_hashira_campo") then
        turn.trial=matchup.trialWave(matchup.history,turn.enemyLevel)
        if turn.trial and control.trials and control.trials.target~="Sanemi" then turn.trial.step=0 end
      end
      if not team then
        pick=matchup.applyGear(turn,options,pick)
        if control.capture and turn.item=="selo_amaldicoado" and matchup.boosts[turn.key]==nil and turn.hp and turn.hp<=1/3 then
          matchup.boosts[turn.key]="both"
        end
      end
      if not team and foe and not control.capture and #slots==4 then
        matchup.history:resolve(turn,slots)
        pick=matchup.history:adjust(turn,options,pick)
      end
    end
    if control.capture then
      if #slots<4 or incomplete then
        control.capture.waitAt=control.capture.waitAt or os.clock()
        if os.clock()-control.capture.waitAt<1.5 then return nil,"Reading rare moves" end
      end
      pick=control.weakPick(turn,options)
      if not pick then
        local cap=control.capture
        if not turn.key or not turn.foe or not turn.enemyLevel or not turn.enemy or cap.switched then
          return control.captureStop("No low-risk hit. Orbs saved.")
        end
        cap.plan={catch=cap,current=turn.light,id=turn.key,foe=turn.foe,hud=hud,level=turn.enemyLevel,enemy=turn.enemy}
        return control.catchAction(d,cap)
      end
    else
      local check=not control.ev and not team and (control.spentPlan(turn,slots) or control.resistedPlan(turn,slots,pick))
      local fallback=control.farm and control.farmFallback
      if fallback and fallback.hud==hud and fallback.id==turn.key and foe and fallback.foe==(foe.origin or foe) then
        check=nil
        if not pick or (pick.rank or 0)<=0 then
          for _,o in ipairs(slots) do
            if o.ready and not o.cursed and o.pp and o.pp>0 and o.m and not o.m.selfKO then
              if not pick or o.m.cat~="sta" then pick=o end
            end
          end
          if pick then
            turn.id,turn.pp,turn.damage=pick.id,pick.pp,false
            return pick.button,"Farm fallback / "..pick.label,"move",table.concat(rows," / "),.3,turn
          end
        end
      end
      if check then
        for _,b in ipairs(buttons(g)) do
          if ready(b) and b:FindFirstChild("ui_back",true) then
            return b,check.blocked and "No damaging move available. Check reserves" or check.spent and "No attack PP. Check reserves" or "All attacks resisted. Check reserves","checkSwitch",nil,nil,check
          end
        end
      end
      if not team and pick and pick.m and pick.m.cat=="sta" and not pick.m.fakeOut then
        local hit
        for _,o in ipairs(options) do
          if o.m and o.rank and o.rank>0 and (not hit or o.rank>hit.rank) then hit=o end
        end
        if not hit then return nil,"No usable damage move / check moves" end
        pick=hit
      end
      local sure,why=matchup.accurateKO(pick,options,turn)
      if sure then
        pick=sure
        pick.reason=(pick.reason or "").." | "..why
      elseif not control.ev then pick=matchup.tactics(pick,options,turn) end
      if not control.ev and not team then
        local spare,why=matchup.saveCoverage(pick,options,turn)
        if spare then
          spare.reason=(spare.reason or "").." | "..why
          pick=spare
        end
        if turn.trial and not sure then pick=matchup.trialMove(pick,options,turn) end
        pick=matchup.checkFinish(pick,options,turn)
        if not sure then pick=matchup.reliableCoverage(pick,options,turn) end
        if pick and turn.enemy==1 and turn.foe and turn.key and not control.capture and not sure and not turn.noisy
          and not turn.defense and not turn.raidBossHP and matchup.history.mode~="raid" then
          local proven,high=nil,0
          for _,o in ipairs(options) do
            if matchup.direct(o) and not o.previewOnly and o.m.cat~="sta" and o.id
              and matchup.priority(o)>=matchup.priority(pick) then
              local rate=matchup.history:shotProof(turn.key,turn.foe.name,o.id,turn.enemyLevel)
              local p=rate and rate*matchup.connectChance(o)
              if p and p>=.80 and o.id~=turn.missed and not o.excluded
                and not (turn.previous==o.id and turn.dealt and turn.dealt<1) then
                local save=proven and p==high and matchup.history.mode=="wild"
                  and matchup.priority(o)==matchup.priority(proven)
                  and math.min(o.pp,proven.pp)<=3 and math.abs(o.pp-proven.pp)>=4
                if p>high or (p==high and ((save and o.pp>proven.pp) or (not save and o==pick))) then
                  proven,high=o,p
                end
              end
            end
          end
          if proven and proven~=pick then
            pick=proven
            pick.reason=(pick.reason or "").." | proven full HP KO"
          end
        end
      end
    end
    if pick then
      turn.id,turn.pp,turn.damage=pick.id,pick.pp,pick.rank>0 and pick.m~=nil
      matchup.history:prepare(turn,pick)
      local msg="Move "..pick.label..(pick.pp and (" ("..pick.pp.." PP)") or "")..(pick.reason and (" | "..pick.reason) or "")
      return pick.button,msg,control.capture and "catchWeak" or "move",table.concat(rows," / "), (incomplete or #rows<4) and .8 or .2,turn
    end
    return nil,"Waiting for a usable move"
  end
  local a=d:FindFirstChild("Acoes")
  if visible(a) then
    if control.raid(d.Parent and d.Parent:FindFirstChild("Battle")) then
      for _,b in ipairs(buttons(a)) do
        if ready(b) and b:FindFirstChild("tab_moves",true) and battleName(letters(b))=="fight" then
          return b,"Raid: Fight","attack"
        end
      end
      return nil,"Waiting for raid fight button"
    end
    local rescue=not control.ev and control.rescuePlan()
    if rescue then
      for _,b in ipairs(buttons(a)) do
        if ready(b) and b:FindFirstChild("menu_team",true) then
          return b,rescue.blocked and "Switch for damage" or rescue.spent and "Out of attack PP. Switch" or rescue.resisted and "Check stronger coverage" or "Emergency: check healthy reserves","rescue",nil,nil,rescue
        end
      end
      if rescue.spent then return nil,"Waiting for Team button" end
      if rescue.resisted then control.switchCheck=nil control.rescued=true end
    end
    for _,b in ipairs(buttons(a)) do
      if b.Name=="Botao" then
        if ready(b) then return b,"Attack","attack" end
        break
      end
    end
    return nil,"Waiting for attack button"
  end
  local raid=control.raid(d.Parent and d.Parent:FindFirstChild("Battle"))
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  local t=buttons(box)
  if raid then
    if control.raidText(d,box,t) then return t[1],"Advance raid text","text" end
    return nil,"Waiting for raid turn"
  end
  if #t==1 and ready(t[1]) then return t[1],"Advance text","text" end
  return nil,"Waiting for battle controls"
end


-- Compare damage against the announced opponent. The visible foe may already be defeated.
if prefs.trainerSwitch==nil then prefs.trainerSwitch=true end
function matchup.announced(raw)
  if not raw or not matchup.dex then return end
  local tokens={}
  for token in raw:gmatch("[^,]+") do tokens[#tokens+1]=token end
  while #tokens>0 and (tokens[#tokens]=="304:94" or tokens[#tokens]=="292:94") do
    table.remove(tokens)
  end
  if #tokens==0 then return end
  local name=battleName(table.concat(tokens,","))
  if name then return matchup.dex[name] end
end
function matchup.trainerHit(who,key,actual,level,hp,foe,active,enemyLevel)
  local player=matchup.member(who,actual or key)
  local book,excluded
  if key then book,excluded=matchup.previewBook(who,key,level,tonumber(key:match("|(%d+)$"))) end
  if not player or not player.base or not foe or not foe.base or not book or not Data.effectiveness then return end
  local peak,label,known=0,nil,0
  for _,id in pairs(book) do
    local m=Moves[id]
    if m then known=known+1 end
    if m and m.type and m.cat~="sta" and not (m.fakeOut or m.selfKO or m.ohko or m.fixedDamage or m.charge or m.recharge
        or (excluded and excluded[id]) or (matchup.empty[key] and matchup.empty[key][id])) then
      local lo,hi=matchup.range(foe,function(form)
        if not form.types or not form.types[1] then return end
        local ok,v=pcall(Data.effectiveness,m.type,form.types)
        if ok and type(v)=="number" then return v end
      end)
      if not lo and active then return end
      -- Give the incumbent the benefit of the doubt on unidentified forms.
      local factor=active and hi or lo
      if factor and factor>0 then
        local state=matchup.effects
        local o={id=id,preview=true,factor=factor,hp=hp,actor=active and state and state.key==actual and state.us or nil}
        local rank=matchup.rank(o,m,player,foe)
        if rank and rank>0 then
          local value=rank*matchup.itemFactor(actual,hp,m,o.effective)*(.4*level+2)*level
          local rate,n=matchup.history:shotProof(actual,foe.name,id,enemyLevel)
          local proof=rate and rate*matchup.connectChance(o,m)
          if proof and proof>=.70 and not (m.recoil or m.hpCost) then
            value=value*(1+.40*proof)
          end
          if value>peak then peak=value label=(names[id] or id).." "..factor.."x" end
        end
      end
    end
  end
  if active and known<4 then return end
  if peak>0 or (active and known==4) then return peak,label end
end
function matchup.trialMove(best,options,t)
  if not best or not best.m or not t.level or not t.enemyLevel or not t.foe or not t.foe.base or not t.enemy or t.enemy<=0 then return best end
  local life=((2*(t.foe.base.hp or 75)+30)*t.enemyLevel/100+t.enemyLevel+10)*t.enemy
  local finish,backup
  for _,o in ipairs(options) do
    if matchup.direct(o) and not o.previewOnly and o.m.cat~="sta" then
      if not backup or o.rank>backup.rank then backup=o end
      local hit=math.min(o.rank,o.baseRank or o.rank)*(.4*t.level+2)/50*t.level/t.enemyLevel
      if hit>=1.25*life and matchup.hitAccuracy(o.m)>=.99 and (o.dodge or 0)==0
        and not (t.previous==o.id and t.dealt and t.dealt<t.enemy)
        and matchup.priority(o)>=math.max(0,matchup.priority(best))
        and (not finish or matchup.priority(o)>matchup.priority(finish)
          or (matchup.priority(o)==matchup.priority(finish) and o.pp>finish.pp)) then finish=o end
    end
  end
  if finish and finish~=best then
    finish.reason=(finish.reason or "").." | Trials projected KO"
    return finish
  end
  if backup and (best.m.selfKO or ((best.m.recoil or best.m.recharge or best.m.hpCost or best.m.charge)
    and backup.rank>=(best.rank or 0)*.85)) then
    backup.reason=(backup.reason or "").." | Trials conserve HP and turns"
    return backup
  end
  return best
end
function matchup.trialWave(h,level)
  if not level or level<=0 or h.mode=="wild" or h.mode=="raid" then h.trial=nil return end
  local last=h.trial
  if not last or last.level~=level then
    h.trial={level=level,step=last and level==last.level+3 and 3 or 0}
  end
  return h.trial
end
function matchup.trainerBetter(plan,who,id,key,level,hp,cap,audit)
  local row
  if audit and id~=plan.id then
    row={hero=id,memory=key,hp=hp,maxHP=cap,reason="missing stats"}
    audit.candidates[#audit.candidates+1]=row
    if hp and cap and cap>0 and hp/cap<.5 then row.reason="low HP" end
  end
  if not id or id==plan.id or not level or not hp or not cap or cap<=0 or hp<=0 or (not plan.trial and hp/cap<.5) then return end
  if matchup.party and matchup.party[id]==false then return end
  if plan.trial then
    local score,reason,_,durability=matchup.reserve(who,hp,plan.foe,key,level,plan.level,1,nil,id,cap,true)
    if durability and plan.score and score>plan.score*1.06 then return score,reason,score end
    return nil,reason,score
  end
  local dmg,label=matchup.trainerHit(who,key,id,level,hp/cap,plan.foe,false,plan.level)
  if row then
    row.estimate=dmg row.move=label row.reason=dmg and "below threshold" or "no usable estimate"
  end
  if not dmg or dmg<=0 then return end
  local rescue=plan.lowHP and hp/cap>=.60
  if not rescue and (not plan.baseline or dmg<plan.baseline*1.25) then return end
  local _,_,_,endurance=matchup.reserve(who,hp,plan.foe,key,level,plan.level,1,nil,id,cap)
  local hero=matchup.member(who,id)
  local _,speed=matchup.range(plan.foe,function(f) return f.base and f.base.spe or 60 end)
  local fast=(hero.base.spe or 60)*level>speed*plan.level
  local life=((2*((plan.foe.base and plan.foe.base.hp) or 75)+30)*plan.level/100+plan.level+10)
  local likelyKO=dmg/(50*plan.level)>=life*1.25
  local safe=endurance and (endurance>1.10 or (fast and likelyKO))
  if row then
    row.faster=fast row.endurance=endurance row.likelyKO=likelyKO
    row.reason=not safe and "unsafe" or rescue and "low HP relief" or "eligible"
  end
  if not safe then return end
  local why=rescue and "low HP relief" or "+"..math.floor((dmg/plan.baseline-1)*100).."% est."
  return dmg*(.85+.15*hp/cap)*(fast and 1.12 or 1)*math.min(1.3,.80+.20*endurance),label.." | "..why
end
function matchup.trainerPlan(raw,choice,audit,opened)
  if audit then
    audit.candidates={} audit.enabled=prefs.trainerSwitch
    audit.reason=not prefs.trainerSwitch and "disabled" or control.capture and "capture" or control.rescue and "switch pending"
      or control.declined==choice and "already checked" or "unreadable matchup"
  end
  if not prefs.trainerSwitch or control.capture or control.rescue or not raw or raw=="" then return end
  if not opened and control.declined==choice then return end
  local player,_,hud,duo=matchup.read()
  local incoming=matchup.announced(raw)
  if audit then audit.opponent=incoming and incoming.name audit.doubles=duo~=nil end
  if duo or not player or not hud or not incoming or not incoming.base then return end
  local level,hp,cap=matchup.stats(hud:FindFirstChild("playerBox"))
  if not hp or hp<=0 or not cap or cap<=0 or not level then return end
  local who=plain((matchup.labels and matchup.labels[player]) or player.name)
  local id=matchup.identity(who,level,cap)
  local key=matchup.lookup(who,level,cap)
  local base,move=matchup.trainerHit(who,key,id,level,hp/cap,incoming,true,matchup.stats(hud:FindFirstChild("foeBox")) or level)
  if audit then
    audit.hero=id audit.hp=hp audit.maxHP=cap audit.move=move audit.baseline=base audit.reason="uncertain active hero"
  end
  local lowHP=hp/cap<=.30
  local wave=matchup.history.trial
  if (not base and not lowHP and not wave) or not id or (matchup.party and matchup.party[id]==false) then return end
  if base then base=math.max(1,base) end
  -- Estimate durability using the trainer's last level only when the new one is not shown.
  local plan={trainer=true,choice=choice,hud=hud,id=id,who=who,foe=incoming,enemy=1,baseline=base,lowHP=lowHP,
    level=matchup.stats(hud:FindFirstChild("foeBox")) or level,raw=raw}
  if wave then
    plan.trial=true
    plan.level=math.max(matchup.stats(hud:FindFirstChild("foeBox")) or 0,wave.level+wave.step)
    if audit then audit.source="Trials live party" audit.projectedLevel=plan.level end
    return plan
  end
  local party=matchup.party
  if audit then
    audit.source=party and party[id] and "party" or "historical book"
    audit.lowHP=lowHP audit.required=not lowHP and base and base*1.25 or nil audit.reason="no eligible reserve"
  end
  if opened then return plan end
  if party and party[id] then
    for candidate,row in pairs(party) do
      if row and matchup.trainerBetter(plan,row.who,candidate,matchup.lookup(row.who,row.level,row.cap),row.level,row.hp,row.cap,audit) then return plan end
    end
  else
    -- Before the first Party scan, the book can justify inspection only, never a send.
    for candidate in pairs(matchup.book) do
      local name,lv,max=candidate:match("^([^|]+)|(%d+)|(%d+)$")
      if name and name~=who and matchup.trainerBetter(plan,name,candidate,candidate,tonumber(lv),tonumber(max),tonumber(max),audit) then return plan end
    end
  end
end
local function trainerChoice(c,d,audit)
  local battle=c:FindFirstChild("Battle")
  local inner=battle and battle:FindFirstChild("Batalha")
  if not visible(inner) then return end
  local no,yes,raw=trainerPrompt(d)
  if no and ready(no) then
    local plan=ready(yes) and matchup.trainerPlan(raw,d:FindFirstChild("Escolha"),audit)
    if audit and plan then audit.reason="inspect party" end
    if plan then return yes,"Check matchup vs "..(plan.foe.title or plan.foe.name),"trainer",nil,nil,plan end
    return no,"No, keep current hero","trainer"
  end
end

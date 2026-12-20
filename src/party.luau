local inFight=false
local questOn,questBusy=false,false
local watchAt=0
-- Compare expected attacks needed with the number of hits a reserve may survive.
-- Only infer a form from multiple distinct move types on the current HUD.
function matchup.reserveForm(foe,hints,coarse)
  if not hints or not foe or not foe.forms or not Data.effectiveness then return end
  local count=0
  for _ in pairs(hints) do count=count+1 end
  if count<2 then return end
  local found,uncertain
  local function check(form)
    local view=matchup.profiles and matchup.profiles[form] or form
    if not view.types or not view.types[1] then uncertain=true return end
    for kind,factor in pairs(hints) do
      local ok,n=pcall(Data.effectiveness,kind,view.types)
      if not ok or type(n)~="number" then uncertain=true return end
      if coarse and coarse[kind] then
        if not ((factor==2 and n>1) or (factor==.5 and n>0 and n<1)) then return end
      elseif n~=factor then return end
    end
    if found then uncertain=true end
    found=form
  end
  check(foe)
  for _,form in pairs(foe.forms) do check(form) end
  if found and not uncertain then
    if matchup.profiles and matchup.profiles[found] then return matchup.profiles[found] end
    return {name=foe.name,types=found.types,base=found.base or foe.base}
  end
end
-- Preview only. Never merge identities, damage history, gear or move books.
function matchup.previewBook(who,key,level,cap)
  if matchup.book[key] then return matchup.book[key] end
  if not who or not level or not cap or key~=matchup.identity(who,level,cap) then return end
  local agreed,empty
  for old,row in pairs(matchup.book) do
    local name,lv,max=old:match("^([^|]+)|(%d+)|(%d+)$")
    if name==who then
      local gap,gain=level-tonumber(lv),cap-tonumber(max)
      if gap>0 and gap<=3 and gain>=0 and gain<=6*gap then
        local current={}
        for _,id in pairs(row) do
          if type(id)~="string" or not Moves[id] then return end
          current[#current+1]=id
        end
        if #current~=4 then return end
        table.sort(current)
        if agreed then
          for i,id in ipairs(current) do if id~=agreed[i] then return end end
        else agreed=current empty={} end
        for id,out in pairs(matchup.empty[old] or {}) do if out then empty[id]=true end end
      end
    end
  end
  return agreed,empty
end
function matchup.reserve(who,hp,foe,key,level,enemyLevel,enemyHP,hints,actual,cap,trial,incumbent)
  local hero=matchup.member(who,actual or key)
  if not hero or not hero.base then return trial and 1 or hp,"HP estimate" end
  if not foe or not foe.base then return hp,"HP estimate" end
  local form=matchup.reserveForm(foe,hints,matchup.hints and matchup.hints.types==hints and matchup.hints.coarse)
  local opponent=form or foe
  local a,b=hero.base,opponent.base
  -- Evaluate both attack categories against the actual reserve, including uncertain forms.
  local function threat(stats)
    return math.max(((stats.atk or 70)+20)/((a.def or 60)+20),
      ((stats.spa or 70)+20)/((a.spd or 60)+20))
  end
  local gearKey=actual or key
  local item=Data.Items and Data.Items[matchup.gear[gearKey]]
  local held=item and item.held
  level=level or enemyLevel or 45
  enemyLevel=enemyLevel or level
  local speed,incoming=0,0
  local function assess(f)
    local stats=f.base or b
    speed=math.max(speed,stats.spe or 60)
    local danger
    for _,kind in ipairs(f.types or opponent.types or {}) do
      local n=matchup.chart(hero,kind)
      if n then
        if held and held.kind=="resist" and held.type==kind then n=n*(tonumber(held.mult) or 1) end
        danger=math.max(danger or 0,n)
      end
    end
    local hit=(.4*enemyLevel+2)*80/50*threat(stats)*enemyLevel/level
    incoming=math.max(incoming,(hit+2)*1.35*math.max(.55,danger or 1))
  end
  assess(opponent)
  for _,f in pairs(opponent.forms or {}) do assess(f) end
  local state=not control.capture and matchup.effects
  local us=state and state.key==gearKey and state.us or nil
  local them=state and state.them and state.them.sp==opponent and state.them or nil
  local ours,theirs=matchup.trait(hero),matchup.trait(opponent)
  local fast=(a.spe or 60)*level>speed*enemyLevel
  local risk,move=matchup.history:threat(opponent,who)
  if not control.capture then
    local guard=matchup.guard(hero)
    if us and us.flow>0 and ours.rmFlow then guard=math.max(guard,ours.rmFlow.reduce) end
    if ours.plates and (not us or us.plates>0) then guard=math.max(guard,ours.plates.reduce) end
    if theirs.lowHPBoost and enemyHP and enemyHP<=theirs.lowHPBoost.below and (b.atk or 0)>=(b.spa or 0) then
      incoming=incoming*(1+theirs.lowHPBoost.bonus)
    end
    if them and them.impulse>=2 then fast=false end
    incoming=incoming*(1-guard)*risk
  end
  local endurance=hp/math.max(1,incoming)
  if not control.capture and ours.regen and cap and hp>incoming then
    endurance=1+(hp-incoming)/math.max(incoming*.25,incoming-cap*ours.regen,1)
  end
  local foeLife=((2*(b.hp or 65)+30)*enemyLevel/100+enemyLevel+10)*(enemyHP or 1)
  local best,opening,label,priority=0,0,nil,0
  local lethalHit,follow=false,0
  local proven,proofLabel=0,nil
  local coverage=0
  local count=0
  local book,excluded=matchup.previewBook(who,key,level,cap)
  for _,id in pairs(book or {}) do
    local m=Moves[id]
    if m then count=count+1 end
    if m and not (trial and (m.selfKO or m.ohko or m.charge or (incumbent and m.fakeOut))) and not (excluded and excluded[id]) and not (matchup.empty[key] and matchup.empty[key][id]) then
      local o={id=id,m=trial and m or nil,preview=true,entry=not incumbent,actor=us,targetState=them,hp=cap and cap>0 and hp/cap or nil,factor=hints and hints[m.type]}
      local rank=matchup.rank(o,m,hero,opponent)
      if rank and rank>0 then
        rank=rank*matchup.itemFactor(gearKey,cap and cap>0 and hp/cap or nil,m,o.effective)
        local h=matchup.history
        if h.enabled and not control.capture and o.effective then
          local turn={key=key,level=level,foe=opponent,enemyLevel=enemyLevel,enemy=enemyHP}
          local ref=h:key(turn,o)
          local rate,n=h:finishRate(turn,o)
          local sample=h.rows[ref]
          if sample and sample.n>=3 and sample.mean then
            rank=rank*(1+math.clamp((sample.mean-1)*sample.n/(sample.n+6),-.18,.18))
          end
          if rate and n>=5 then rank=rank*(1+math.clamp((rate-.5)*.20,-.1,.1))
          elseif not h.rows[ref] and not h.finishes[ref] then
            rank=rank*(1+(h:sharedBoost(turn,o) or 0))
          end
        end
        if o.effective and o.effective>=1 and not (m.fakeOut or m.selfKO or m.hpCost or m.charge or m.recharge or m.ohko or m.fixedDamage) then
          coverage=math.max(coverage,rank*(.4*level+2)*level)
        end
        local dmg=rank*(.4*level+2)/50*level/enemyLevel
        if trial and (m.recoil or m.hpCost or m.recharge) then dmg=dmg*.65 end
        if enemyHP==1 and not (m.fakeOut or m.selfKO or m.charge or m.ohko or m.recharge or m.hpCost or m.recoil or m.fixedDamage) then
          local rate,n=matchup.history:shotProof(gearKey,opponent.name,id,enemyLevel)
          local chance=rate and rate*matchup.connectChance(o,m)
          if chance and chance>=.70 and chance>proven and (fast or endurance>1.10 or matchup.priority(o)>0) then
            proven=chance
            proofLabel=string.format("%s | full HP KOs %.0f%% (%d)",names[id] or id,rate*100,n)
          end
        end
        if m.fakeOut then
          if not us and not o.dodge and matchup.openingAllowed(m,o.effective,opponent,enemyHP) then opening=math.max(opening,dmg) end
        elseif dmg>best then
          best=dmg
          label=(names[id] or id).." "..(o.effective or "?").."x"
        end
        if not m.fakeOut then
          if matchup.priority(o)>0 then priority=math.max(priority,dmg) end
          local acc=matchup.connectChance(o,m)
          if acc>=.85 and o.effective and not (m.selfKO or m.charge or m.recharge or m.fixedDamage or m.ohko) then
            follow=math.max(follow,dmg/acc)
            if acc>=.95 and dmg/acc>=foeLife*1.15 then lethalHit=true end
          end
        end
      end
    end
  end
  if opening>0 and (lethalHit or not (opening>=foeLife*1.15 or
    (follow>0 and (endurance<=1 or speed*enemyLevel>(a.spe or 60)*level or
      (follow<foeLife and opening+follow>=foeLife*1.08))))) then opening=0 end
  if opening>0 and best>0 then label="Opening Strike + "..(label or "follow-up") end
  if not trial and count<4 and best==0 then best=20 label="partial data" end
  if best<=0 and opening<=0 then return hp*.001,"no known damage" end
  if excluded and label then label=label.." | matching movesets" end
  if form and label then label=label.." | form from HUD" end
  if move and label then label=label.." | risk: "..move end
  local first=fast or priority>=foeLife
  local turns=math.max(1,(foeLife-opening)/math.max(best,1))
  if not control.capture and theirs.regen and turns>1 then
    local healing=theirs.regen*((2*(b.hp or 65)+30)*enemyLevel/100+enemyLevel+10)
    turns=1+(foeLife-opening-best)/math.max(1,best-healing)
    label=(label or "opener").." | regen"
  end
  local weight,note=1,""
  if not control.capture then
    weight,note=matchup.history:reserveFactor(gearKey,opponent.name)
    local gap=(enemyLevel-level)/math.max(enemyLevel,1)
    if gap>.15 and priority<foeLife and best+opening<foeLife and (not fast or endurance<1.2) then
      weight=weight*math.max(.35,1-(gap-.15)*2)
      note=note.." | level risk"
    end
  end
  if proven>0 then
    label=proofLabel
    turns=1
    weight=weight*(1+.40*proven)
  end
  label=(label or "opener")..note
  if trial then
    first=fast or priority>=foeLife*1.2
    turns=math.max(2,math.ceil(turns*1.10))
    if proven>0 or best+opening>=foeLife*1.20 then turns=1 end
    local hits=turns-(first and 1 or 0)
    local score=100/turns+math.min(40,endurance*10)+math.min(20,best/foeLife*12)
    if hits==0 then score=score+110
    elseif proven>0 then score=score+65*proven
    elseif endurance<=hits*1.10 then score=score*(not first and endurance<=1.10 and .15 or .55) end
    return score*weight,(label or "opener").." | "..turns.." turn estimate",coverage,endurance,count
  end
  local margin=endurance-turns+(first and 1 or 0)
  local value=(first and 1 or 0)+endurance
  local lethal=endurance<=1.10
  if lethal and not first then value=value*.22
  elseif lethal and best+opening<foeLife*1.15 then value=value*.55
  elseif first and best>=foeLife*1.25 then value=value+1.5 end
  if opening>=foeLife or priority>=foeLife then value=value+3 end
  if not control.capture and matchup.history:resisted(who,foe) then
    value=value*1.08 label=(label or "opener").." | immune to observed move"
  end
  return (100*value/turns+math.min(50,best*.15))*weight, (label or "opener")..(count<4 and " | estimate" or margin>0 and " | favored" or " | at risk"),coverage,endurance,count
end
function matchup.counter(s,level,hp)
  local best,high
  if not s or control.capture then return end
  for id,row in pairs(matchup.party or {}) do
    if row and not row.stale and row.hp and row.hp>0 and row.level and row.cap and matchup.dex[row.who] then
      local key=matchup.lookup(row.who,row.level,row.cap)
      local value,why,_,endurance,known=matchup.reserve(row.who,row.hp,s,key,row.level,level,hp,nil,id,row.cap)
      if known~=0 and endurance and value and (not high or value>high) then
        local hero=matchup.dex[row.who]
        best={id=id,form=row.sp and row.sp.formId,name=matchup.labels[hero] or hero.name,level=row.level,hp=row.hp,maxHP=row.cap,reason=why}
        high=value
      end
    end
  end
  return best
end
function matchup.intel(s,level,hp,source)
  local info=matchup.describe(s)
  if not info then return end
  info.level=level info.hp=hp info.source=(s.portrait and "portrait") or source or (info.uncertain and "form unknown" or "name")
  info.weak={} info.resist={} info.variable={} info.factors={}
  if not matchup.kinds then
    matchup.kinds={}
    for _,m in pairs(Moves) do if m.type then matchup.kinds[m.type]=true end end
  end
  for kind in pairs(matchup.kinds) do
    local lo,hi=matchup.range(s,function(f) return matchup.chart(f==s and s or (matchup.profiles and matchup.profiles[f]) or f,kind) end)
    if lo then
      local label=(matchup.translate or tostring)(kind)
      if lo~=hi then table.insert(info.variable,label)
      else
        info.factors[kind]=lo
        if lo~=1 then table.insert(lo>1 and info.weak or info.resist,label.." "..lo.."x") end
      end
    end
  end
  for _,list in ipairs({info.weak,info.resist,info.variable}) do table.sort(list) end
  info.regen=matchup.trait(s).regen
  info.counter=matchup.counter(s,level,hp)
  info.threats={}
  for id,r in pairs(matchup.party or {}) do
    if r and not r.stale then
      local risk,move=matchup.history:threat(s,r.who)
      if move then info.threats[id]={move=move,risk=risk} end
    end
  end
  return info
end
function matchup.report(t)
  local list={}
  if t.duo then
    for _,f in ipairs(t.duo.foes or {}) do
      local info=matchup.intel(f.sp,f.level,f.hp,f.source)
      if info then
        info.slot=f.i
        if f.i==t.duo.target then table.insert(list,1,info) else table.insert(list,info) end
      end
    end
  else
    list[1]=matchup.intel(t.foe,t.enemyLevel,t.enemy,t.formSource)
  end
  if list[1] and t.traits then list[1].traits=t.traits end
  matchup.lastIntel=list matchup.pastIntel=false
  if control.paintIntel then control.paintIntel(1) end
  return list
end
local teamPick,teamCount,teamAt=nil,0,0
function matchup.fainted(hud)
  if not visible(hud) then return false end
  local box=hud:FindFirstChild("playerBox")
  if not box then
    for _,v in ipairs(hud:GetChildren()) do
      if v.Name:match("^playerBox%d+$") then
        local _,hp=matchup.stats(v)
        if hp==0 then return true end
      end
    end
    return false
  end
  -- The forced team menu hides the fighter panel but retains its numeric HP.
  local panel=box:FindFirstChild("Painel") or box
  for _,v in ipairs(panel:GetDescendants()) do
    if v.Name=="Miolo" and v.Parent.Name=="TextoPixel" then
      local hp=decodeHP(letters(v))
      if hp then return hp==0 end
    end
  end
  return matchup.health(box)==0
end
function control.gentleReserve(who,id,key,level,plan,hints)
  local hero=matchup.dex and matchup.dex[who]
  local row=key and matchup.book[key]
  if not row or not hero then return 0,"Unknown moves" end
  local opts={}
  for _,move in pairs(row) do
    local m=Moves[move]
    if m and not (matchup.empty[key] and matchup.empty[key][move]) then
      local o={id=move,preview=true,m=m,pp=1,ready=true,factor=hints and hints[m.type]}
      o.rank=matchup.rank(o,m,hero,plan.foe)
      if not o.effective then
        o.factor=1 o.previewOnly=true
        o.rank=matchup.rank(o,m,hero,plan.foe)
      end
      o.factor=o.effective
      opts[#opts+1]=o
    end
  end
  local cap=control.capture
  local t={key=id,foe=plan.foe,level=level,enemyLevel=plan.level,enemy=plan.enemy,damage=true,preview=true}
  local o=control.weakPick(t,opts)
  if not o then
    if t.light and t.light<plan.enemy and (not plan.current or t.light<plan.current) then
      return 20/(1+t.light),string.format("Verify %s (~%.0f%%)",t.lightMove,100*t.light)
    end
    return 0,"No low-risk move"
  end
  matchup.history:prepare(t,o)
  return 100/(1+t.expected),o.id.." | "..o.reason
end
function control.validSwitch(plan,hud)
  if plan.hud~=hud then return false end
  if plan.trainer then return prefs.trainerSwitch and not control.capture end
  if not plan.catch then
    if plan.resisted or plan.defensive then
      local _,foe,_,team=matchup.read()
      if team or (foe and foe~=plan.foe and plan.foe.origin~=foe) then return false end
    end
    return (plan.spent or prefs.emergency) and not control.capture
  end
  return prefs.autoCatch and plan.catch==control.capture and plan.catch.wild and not plan.catch.switched
    and plan.catch.scene:FindFirstChild("HUD")==hud and plan.enemy>control.catchLimit
end
local function pickReserve(c,team)
  local battle=c:FindFirstChild("Battle")
  local inner=battle and battle:FindFirstChild("Batalha")
  local hud=inner and inner:FindFirstChild("HUD")
  local pr=team:FindFirstChild("Prancha")
  local detail=pr and pr:FindFirstChild("Detalhe")
  local selected=detail and detail:FindFirstChild("Escolhido")
  local scanned=visible(selected) and matchup.scanGear(team)
  if not hud or not visible(selected) then
    if control.rescue and os.clock()-control.rescue.at>5 then enable(false) show("Review team selection") end
    return
  end
  local rescue=control.rescue
  if rescue and (not control.validSwitch(rescue,hud) or os.clock()-rescue.at>10) then
    control.rescue=nil
    enable(false) show("Review team selection") return
  end
  if not rescue and not matchup.fainted(hud) then return end
  local send
  for _,b in ipairs(buttons(selected)) do
    local action=battleName(letters(b))
    if action=="sendout" or (rescue and (action=="switch" or action=="swap" or (rescue.trainer and action=="choose"))) then send=b end
  end
  local function back()
    if not rescue or os.clock()-rescue.at<.85 then return end
    if rescue.spent then
      if control.farm and control.lane then
        local lane=control.lane
        local cards=buttons(pr:FindFirstChild("Equipe"))
        if scanned and #scanned>0 and #scanned==#cards and lane.dry and lane.dry[rescue.id] and not lane.resetAt then
          local _,_,action=control.ppOrder(scanned,matchup.party,lane.dry)
          if action=="heal" and not rescue.blocked and not control.capture and not control.trials then
            local char=LP.Character
            local hum=char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health>0 then
              lane.resetAt=os.clock() lane.resetChar=char lane.healPP=true
              control.rescue=nil control.switchCheck=nil control.retryAt=os.clock()+6
              log("Team verified out of attack PP / return after reset")
              hum.Health=0
              return
            end
          end
        end
        local close=pr:FindFirstChild("Fechar",true)
        if close and ready(close) then
          control.farmFallback={hud=hud,id=rescue.id,foe=rescue.foe.origin or rescue.foe}
          control.rescue=nil control.switchCheck=nil
          local xy=close.AbsolutePosition+close.AbsoluteSize*.5+GuiService:GetGuiInset()
          task.delay(.06,control.mouse(xy.X,xy.Y,false,nil,close))
          log("No fresh reserve / retry live moves")
          return
        end
      end
      control.rescue=nil enable(false) gui.Enabled=true
      show("No available attacker / check Team") log("No usable damage. Check Team.")
      return
    end
    if rescue.trainer then control.declined=rescue.choice end
    if rescue.catch then
      control.rescue=nil rescue.catch.plan=nil
      return control.captureStop("No gentler healthy reserve. Orbs saved.")
    end
    local close=pr:FindFirstChild("Fechar",true)
    if close and close:IsA("GuiButton") and ready(close) then
      local point=close.AbsolutePosition+close.AbsoluteSize*.5+GuiService:GetGuiInset()
      local release=control.mouse(point.X,point.Y,false,nil,close)
      task.wait(.06) release()
      control.rescue=nil log("No safe reserve. Staying in.")
    else
      enable(false) show("Check team: no safe switch")
    end
  end
  if not send and not rescue then return end
  local active={}
  if rescue then active[rescue.id]=true end
  local seen=control.noDamage
  if rescue and rescue.spent and seen and seen.hud==hud and rescue.foe and seen.foe==(rescue.foe.origin or rescue.foe) then
    for id in pairs(seen.ids) do active[id]=true end
  end
  for _,v in ipairs(hud:GetChildren()) do
    if v.Name:match("^playerBox") then
      local lv,hp,cap=matchup.stats(v)
      for _,layer in ipairs(v:GetDescendants()) do
        if layer.Name=="Miolo" then
          local name=word(layer)
          if name and hp and hp>0 then
            active[matchup.identity(name,lv,cap) or name]=true
          end
        end
      end
    end
  end
  if not next(names) then indexMoves() end
  local _,foe,_,team=matchup.read()
  if rescue and rescue.trainer then
    local row=matchup.party and matchup.party[rescue.id]
    if not row or not row.hp or row.hp<=0 or not row.cap or row.cap<=0 or team then return back() end
    local live=matchup.trainerHit(row.who,matchup.lookup(row.who,row.level,row.cap),rescue.id,row.level,row.hp/row.cap,rescue.foe,true,rescue.level)
    rescue.lowHP=row.hp/row.cap<=.30
    if rescue.trial then
      rescue.score=matchup.reserve(row.who,row.hp,rescue.foe,matchup.lookup(row.who,row.level,row.cap),row.level,rescue.level,1,nil,rescue.id,row.cap,true,true)
    end
    if not live and not rescue.lowHP and not rescue.trial then return back() end
    rescue.baseline=live and math.max(1,live) or nil
  end
  local enemyBox=hud:FindFirstChild("foeBox")
  local foeLevel=matchup.stats(enemyBox)
  local foeHP=matchup.health(enemyBox)
  if rescue then foe,foeLevel,foeHP=rescue.foe,rescue.level,rescue.enemy end
  local hints=matchup.hints and matchup.hints.hud==hud and matchup.hints.foe==foe and matchup.hints.types or nil
  if hints and matchup.hints.resolved then
    foe=matchup.hints.resolved
    if foe.formId then hints=nil end
  end
  local best,high,name,hpSig,merit,why,chosenLevel,chosenId
  local ratings={}
  for _,card in ipairs(buttons(pr:FindFirstChild("Equipe"))) do
    if card.Name:match("^Card_%d+$") and ready(card) then
      local hp,sig,who,out
      for _,layer in ipairs(card:GetDescendants()) do
        if layer.Name=="Miolo" and visible(layer) then
          local s=letters(layer)
          local n=decodeHP(s)
          if n then hp=n sig=s end
          if s:find(":67",1,true) then who=battleName(s) end
          if word(layer)=="fainted" then out=true end
        end
      end
      local level,_,cap=matchup.stats(card)
      local id=matchup.identity(who,level,cap)
      if who and hp and hp>0 and not out and not active[id or who]
        and not (rescue and rescue.spent and control.farm and control.lane and control.lane.dry and control.lane.dry[id])
        and (not rescue or (id and cap and cap>0 and (rescue.spent or rescue.trial or hp/cap>=.5) and not active[who])) then
        local remembered=matchup.lookup(who,level,cap)
        local value,reason,coverage,endurance,rawScore
        if not (rescue and rescue.trainer) then
          value,reason,coverage,endurance=matchup.reserve(who,hp,foe,remembered,level,foeLevel,foeHP,hints,id,cap,not rescue and not team and matchup.history.trial)
        end
        if rescue and not rescue.spent and not rescue.trainer and not rescue.catch and not rescue.resisted and
          (team or not endurance or endurance<1.25 or not coverage or coverage<=0) then
          value=0 reason="Unsafe switch"
        end
        if rescue and rescue.resisted and (team or not coverage or coverage<=rescue.threshold or not endurance or endurance<=1.1) then
          value=0 reason="Insufficient advantage"
        end
        if team then
          local high,low
          local exposure=0
          for _,f in ipairs(team.foes) do
            if f.sp then
              local v,r,_,durability=matchup.reserve(who,hp,f.sp,remembered,level,f.level,f.hp,nil,id,cap)
              if durability and durability>0 then exposure=exposure+1/durability end
              if not high or v>high then high,reason=v,f.name.." "..r end
              low=math.min(low or v,v)
            end
          end
          if high then
            value=(.7*high+.3*low)/math.max(1,math.min(2.5,exposure))
          end
        end
        if rescue and rescue.trainer then
          value,reason,rawScore=matchup.trainerBetter(rescue,who,id,remembered,level,hp,cap)
          if not value or team or not matchup.party or not matchup.party[id] then value=0 end
        elseif rescue and rescue.catch then
          value,reason=control.gentleReserve(who,id,remembered,level,rescue,hints)
        end
        if rescue and rescue.spent and control.farm and (value<=1 or reason=="no known damage") then
          value=1.01+hp*.0001 reason="Verify live moves"
        end
        ratings[#ratings+1]=string.format("%s Lv%s %.0f",who,level or "?",rawScore or value)
          ..(rawScore and (" / "..hp.." HP / "..(reason or "unknown")) or "")
        if (not rescue or (value>1 and reason~="no known damage")) and (not merit or value>merit) then
          chosenId=id
          best,high,name,hpSig,merit,why,chosenLevel=card,hp,who,sig,value,reason,level
        end
      end
    end
  end
  if not best then
    if rescue and rescue.trial and not rescue.logged and os.clock()-rescue.at>=.85 then
      rescue.logged=true
      matchup.history:event("trial_keep",{hero=rescue.id,foe=rescue.foe.name,level=rescue.level,score=rescue.score,ratings=ratings})
    end
    return back()
  end
  local sameName,sameHP=false,false
  for _,layer in ipairs(selected:GetDescendants()) do
    if layer.Name=="Miolo" and visible(layer) then
      local s=letters(layer)
      if s==hpSig then sameHP=true end
      if battleName(s)==name then sameName=true end
    end
  end
  local selectedLevel=matchup.stats(selected)
  local matched=sameHP and sameName and (not selectedLevel or not chosenLevel or selectedLevel==chosenLevel)
  if matched and rescue and rescue.trainer and not selectedLevel then
    local identical=0
    for _,row in pairs(matchup.party or {}) do
      if row and row.who==name and row.hp==high then
        local _,maximum=decodeHP(hpSig)
        if row.cap==maximum then identical=identical+1 end
      end
    end
    if identical~=1 then return back() end
  end
  if rescue and matched and (not send or not ready(send)) then return back() end
  local target=matched and send or best
  if not ready(target) or os.clock()<teamAt then return end
  if teamPick~=target then teamPick=target teamCount=0 end
  if teamCount>=3 then if rescue then back() else show("Team choice unchanged") end return end
  local token=epoch
  local xy=target.AbsolutePosition+target.AbsoluteSize*.5
  if PlayerGui.GetGuiObjectsAtPosition and not control.pointerBusy() then
    local hit=control.raidHit(target,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))
    if hit=="panel" and frame.Visible then
      frame.Visible=false
      task.delay(.45,function() if alive and frame.Parent then frame.Visible=true end end)
    elseif hit=="blocked" then show("Team button covered") return end
  end
  local p=xy+GuiService:GetGuiInset()
  if not control.movePointer(p.X,p.Y,target) then return false end
  task.wait(.1)
  if not alive or not enabled or epoch~=token or not ready(target) then return end
  if rescue then
    if not control.validSwitch(rescue,hud) or rescue~=control.rescue or not visible(selected) then return end
  elseif not matchup.fainted(hud) then return end
  teamCount=teamCount+1 teamAt=os.clock()+.75
  if target==send and matchup.history.active then
    matchup.history.switchTo=chosenId
    matchup.history:event(rescue and rescue.trainer and "trainer_switch_attempt" or rescue and rescue.catch and "capture_switch_attempt" or rescue and "emergency_switch_attempt" or "forced_replacement",{hero=name,identity=chosenId,
        fromHero=rescue and rescue.id,switchReason=rescue and (rescue.trainer and "trainer" or rescue.catch and "capture"
          or rescue.blocked and "blocked" or rescue.spent and "out_of_pp" or rescue.resisted and "resisted"
          or rescue.defensive and "predicted_ko" or "low_hp") or "fainted",
        level=chosenLevel,hp=high,enemyLevel=foeLevel,activeScore=rescue and rescue.score,foe=foe and foe.name,score=merit,reason=why,ratings=ratings})
  end
  if target==send and rescue and rescue.trainer then
    control.declined=rescue.choice
  end
  if target==send and rescue and rescue.catch then
    local cap=rescue.catch
    cap.plan=nil cap.switched=true cap.waitAt=nil cap.lastHP=nil cap.peak=nil
    control.rescue=nil
  end
  if target==send then matchup.entry=name log("Reserve scores: "..table.concat(ratings," / ")) end
  log((target==send and "Send out " or "Select ")..name.." Lv"..(chosenLevel or "?").." ("..high.." HP) | "..why)
  local release=control.mouse(p.X,p.Y,false,nil,target)
  task.wait(.08)
  release()
end

function control.training()
  return workspace and workspace:FindFirstChild("Mapa3D_campo_treino")~=nil
end

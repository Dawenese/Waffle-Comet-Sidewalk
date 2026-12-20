-- Compare damage on a hit, without counting accuracy a second time.
-- Only trust visible party icons and real activation messages. No account-specific presets.
matchup.gear={}
matchup.boosts={}
function matchup.scanGear(team)
  local board=team and team:FindFirstChild("Prancha")
  local list=board and board:FindFirstChild("Equipe")
  if not visible(list) then return end
  local nextSet,party,order={},{},{}
  for _,card in ipairs(buttons(list)) do
    if card.Name:match("^Card_%d+$") then
      local level,hp,cap=matchup.stats(card)
      local who,id
      for _,v in ipairs(card:GetDescendants()) do
        if v.Name=="Miolo" and visible(v) and not who then
          local sig=letters(v)
          if sig:find(":67",1,true) then who=battleName(sig) end
        elseif v.Name:match("^item_") and visible(v) then
          local key=v.Name:sub(6)
          if Data.Items and Data.Items[key] and Data.Items[key].held then id=key end
        end
      end
      local key=matchup.identity(who,level,cap)
      if key then
        order[#order+1]=key
        if nextSet[key]~=nil then nextSet[key]=false party[key]=false
        else nextSet[key]=id or false party[key]={who=who,hp=hp,level=level,cap=cap,sp=matchup.portrait(matchup.dex and matchup.dex[who],card)} end
      end
    end
  end
  if next(nextSet) then
    matchup.gear=nextSet matchup.party=party
    local roster={}
    for i,key in ipairs(order) do
      local row=party[key]
      if row then
        roster[#roster+1]={name=row.who,level=row.level,cap=row.cap,slot=i,key=key}
      end
    end
    if #roster>0 then control.raidRoster=roster end
    return order
  end
end
control.scanRoster=matchup.scanGear
function matchup.observeGear(text)
  local who,stat=text:match("^thetemplemagicstoneglows%?([%a]+)'s(.-)rose")
  if not who and not text:find("cursedseal",1,true) and not text:find("vizardmask",1,true) and not text:find("zabuza'ssword",1,true) then return end
  local player,_,hud,team=matchup.read()
  if team or not player or not hud or text:find("thefoe",1,true) or text:find("thewild",1,true) then return end
  local name=plain((matchup.labels and matchup.labels[player]) or player.name)
  local level,_,cap=matchup.stats(hud:FindFirstChild("playerBox"))
  local key=matchup.identity(name,level,cap)
  if not key then return end
  if who==name then
    local statKey=({["sp?atk"]="esp",["spatk"]="esp",["attack"]="fis",["atk"]="fis",["specialattack"]="esp"})[stat]
    matchup.boosts[key]=statKey
    matchup.gear[key]="pedra_templo"
  elseif text:sub(1,#name)==name and text:find("zabuza'ssword",1,true) then
    matchup.gear[key]="espada_zabuza"
  elseif text:find("vizardmask",1,true) and text:find(name.."'s",1,true) then
    matchup.gear[key]="mascara_vizard" matchup.boosts[key]="both"
  elseif text:find("cursedseal",1,true) and text:find(name.."'s",1,true) and not text:find("thefoe",1,true)
    and not text:find("thewild",1,true) and matchup.gear[key]=="selo_amaldicoado" then
    matchup.boosts[key]="both"
  end
end
function matchup.itemFactor(key,hp,m,effect)
  if not key or not m or m.cat=="sta" or m.fixedDamage or m.ohko then return 1 end
  local item=Data.Items and Data.Items[matchup.gear[key]]
  local held=item and item.held
  if held and held.kind=="superefetivo" and effect and effect>1 then
    return tonumber(held.mult) or 1
  end
  if held and held.kind=="selo" and hp and hp>0 and hp<=(held.at or 1/3) and held.stages then
    local stage=held.stages[m.cat=="fis" and "atk" or "spa"]
    if stage and stage>0 then return 1+stage*.5 end
  end
  if held and held.kind=="espada" and m.cat=="fis" then
    local special=held.species and held.species[key:match("^[^|]+")]
    return tonumber(special and special.atk or held.atk) or 1
  elseif held and held.kind=="berserk" and hp and hp>0 and hp<(held.below or .5) then
    return tonumber(held.mult) or 1
  end
  local boost=matchup.boosts[key]
  if boost and (boost=="both" or boost==m.cat) then return 1.5 end
  return 1
end
function matchup.applyGear(turn,options,best)
  if not turn.key or turn.duo then return best end
  turn.item=matchup.gear[turn.key] or nil
  local picked
  for _,o in ipairs(options) do
    local factor=matchup.itemFactor(turn.key,turn.hp,o.m,o.effective)
    if factor>1 and o.rank>0 then
      o.rank=o.rank*factor
      o.reason=(o.reason or "")..string.format(" | gear +%.0f%%",(factor-1)*100)
    end
    if not picked or o.rank>picked.rank then picked=o end
  end
  return picked or best
end
function matchup.hitAccuracy(m)
  local a=tonumber(m.acc) or 100
  return math.max(0,math.min(1,a>1 and a/100 or a))
end
function matchup.connectChance(o,move)
  local m=move or o.m
  if m.sureHit or m.acc==0 then return 1 end
  return matchup.hitAccuracy(m)*(1-(o.dodge or 0))
end
function matchup.direct(o)
  local m=o.m
  return m and o.ready~=false and not o.cursed and (o.pp or 0)>0 and o.effective and o.effective>0
    and o.rank and o.rank>0 and not (m.fakeOut or m.selfKO or m.recoil or m.hpCost or m.charge
      or m.fixedDamage or m.ohko or m.pivot or m.recharge)
end
function matchup.prefer(a,b)
  if a.acc~=b.acc then return a.acc>b.acc end
  -- Save limited uses for fights where the extra damage matters.
  if a.pp~=b.pp then return a.pp>b.pp end
  return a.hit>b.hit
end
-- A repeatable KO can be safer than a stronger move with a miss chance.
function matchup.saveCoverage(best,options,t)
  local h=matchup.history
  if not best or not matchup.direct(best) or best.pp>3 or not h.enabled or h.mode~="wild"
    or control.capture or t.capture or t.duo or t.defense or t.noisy or t.enemy~=1
    or not t.key or not t.foe or not t.foe.name or not t.enemyLevel or t.enemyLevel<=0
    or not t.hp or t.hp<=.35 or (t.loss and t.loss*1.4>=t.hp) then return end
  local winner
  for _,o in ipairs(options) do
    if o~=best and matchup.direct(o) and o.pp>=6 and o.effective>=1 and not o.previewOnly
      and o.m.cat~="sta" and (o.dodge or 0)==0 and matchup.priority(o)>=matchup.priority(best)
      and matchup.hitAccuracy(o.m)>=matchup.hitAccuracy(best.m) and t.missed~=o.id
      and not (t.previous==o.id and t.dealt and t.dealt<1) then
      local row=h.finishes[h:key(t,o)]
      local proven=row and row.n>=3 and row.wins==row.n
      local huge=t.level and t.foe.base and t.foe.base.hp and t.level>=t.enemyLevel*2
        and math.min(o.rank,o.baseRank or o.rank)*(.4*t.level+2)/50*t.level/t.enemyLevel
          >=3*((2*t.foe.base.hp+30)*t.enemyLevel/100+t.enemyLevel+10)
      if proven or (huge and (not row or row.wins==row.n)) then
        local v={o=o,pp=o.pp,hit=o.rank,acc=matchup.hitAccuracy(o.m),proof=proven and row.n or 0}
        if not winner or (v.proof>0 and winner.proof==0) or
          ((v.proof>0)==(winner.proof>0) and matchup.prefer(v,winner)) then winner=v end
      end
    end
  end
  if winner then
    return winner.o,"save last "..best.pp.." PP | "..(winner.proof>0 and winner.proof.." observed KOs" or "large KO margin")
  end
end
function matchup.accurateKO(best,options,t)
  local h=matchup.history
  if not h.enabled or control.capture or t.capture or t.duo or t.defense or t.noisy
    or t.enemy~=1 or not t.key or not t.foe or not t.foe.name or not t.enemyLevel
    or t.enemyLevel<=0 or not best or not best.m or best.m.fakeOut
    or matchup.connectChance(best)>=1 then return end
  local pick
  for _,o in ipairs(options) do
    if matchup.direct(o) and not o.previewOnly and o.m.cat~="sta" and matchup.connectChance(o)==1 and matchup.priority(o)>=matchup.priority(best)
      and not (t.previous==o.id and t.dealt and t.dealt<1) then
      local row=h.finishes[h:key(t,o)]
      if row and row.n>=3 and row.wins==row.n then
        local v={o=o,n=row.n,pp=o.pp,hit=o.rank,acc=1}
        if not pick or v.n>pick.n or (v.n==pick.n and matchup.prefer(v,pick)) then pick=v end
      end
    end
  end
  if pick then return pick.o,"100% accuracy / "..pick.n.." observed one-shots" end
end
function matchup.provenFinish(best,options,t)
  if not matchup.direct(best) or not t.key or t.enemy~=1 or t.defense then return end
  local h=matchup.history
  local rate=h:finishRate(t,best)
  -- Reserve scarce PP when both options have repeatedly finished this exact matchup.
  if h.mode=="wild" and rate==1 and best.pp<=3 and not control.capture and not t.duo then
    local spare
    for _,o in ipairs(options) do
      if o~=best and matchup.direct(o) and o.pp>=best.pp+4 and o.rank>=best.rank*.7
        and not o.previewOnly and o.m.cat~="sta" and matchup.priority(o)>=matchup.priority(best)
        and matchup.hitAccuracy(o.m)>=matchup.hitAccuracy(best.m) then
        local r,n=h:finishRate(t,o)
        if r==1 and n>=5 and (not spare or o.pp>spare.pp) then spare=o end
      end
    end
    if spare then return spare end
  end
  local score=rate and rate*matchup.hitAccuracy(best.m) or nil
  local winner
  for _,o in ipairs(options) do
    if o~=best and matchup.direct(o) and matchup.priority(o)>=matchup.priority(best) then
      local r,n=h:finishRate(t,o)
      if r and n>=5 and r>=.85 and o.rank>=best.rank*.60 then
        local chance=r*matchup.hitAccuracy(o.m)
        if (score and chance>score+.04) or (not score and chance>=.90 and o.rank>=best.rank*.8
          and matchup.hitAccuracy(o.m)>matchup.hitAccuracy(best.m)) then winner=o score=chance end
      end
    end
  end
  return winner
end
-- Prefer a secure finish over excess damage. Unknown effectiveness can never
-- qualify as a safe alternative. Only compare confirmed, legal direct moves.
-- A theoretical hit is not a lower bound. Only spend damage for accuracy
-- or PP if the weaker option still covers the remaining HP plus bar rounding.
function matchup.finishFloor(o,t)
  if not matchup.direct(o) or o.previewOnly or not t.foe or not t.foe.base or not t.level
    or not t.enemyLevel or t.enemyLevel<=0 then return 0 end
  local chance=matchup.connectChance(o)
  if chance<=0 then return 0 end
  local lv=t.enemyLevel
  local life=(2*(t.foe.base.hp or 75)+30)*lv/100+lv+10
  local raw=(o.baseRank or o.rank)*(.4*t.level+2)/50*t.level/lv/chance
  local h=matchup.history
  local row=h.enabled and h.rows[h:key(t,o)]
  local factor=.50
  if row and row.n>=3 then
    factor=math.clamp(math.min(row.mean*.78,(row.low or row.mean)*.92),.32,.84)
  end
  local estimate=(raw+2)/life*factor*math.min(1,t.defense or 1)
  if t.previous==o.id and t.dealt and t.dealt>0 then estimate=math.min(estimate,t.dealt*.85) end
  return estimate
end
-- Resolve close scores only when the safer move preserves the likely turn count.
function matchup.reliableCoverage(pick,options,t)
  local h=matchup.history
  if not pick or not matchup.direct(pick) or pick.previewOnly or pick.m.cat=="sta"
    or t.duo or t.capture or control.capture or t.noisy or t.raidBossHP or h.mode=="raid"
    or not t.enemy or t.enemy<=0 or not t.foe or not t.key or not t.enemyLevel
    or not pick.effective or pick.effective>=1 then return pick end
  local chance=matchup.connectChance(pick)
  if chance>=1 or chance<=0 then return pick end
  local need=t.enemy+.014
  local safe=matchup.finishFloor(pick,t)>=need
  local best,high=pick,chance
  for _,o in ipairs(options) do
    if o~=pick and matchup.direct(o) and o.id and not o.previewOnly and not o.excluded
      and o.m.cat~="sta" and o.effective>=1 and o.rank>=pick.rank*.97
      and matchup.priority(o)>=matchup.priority(pick) and t.missed~=o.id then
      local p=matchup.connectChance(o)
      local enough=matchup.finishFloor(o,t)>=need
      local previous=t.previous==o.id and t.dealt and t.dealt<t.enemy
      local close=p>0 and o.rank/p>=.91*pick.rank/chance
      if not previous and (enough or (not safe and close and t.enemy==1))
        and (p>high or (p==high and best~=pick and o.rank>best.rank)) then
        best,high=o,p
      end
    end
  end
  if best~=pick then best.reason=(best.reason or "").." | more accurate coverage" end
  return best
end
function matchup.checkFinish(pick,options,t)
  if not pick or not t.enemy or t.enemy>=1 or t.enemy<=0 or t.duo or t.capture or control.capture
    or t.raidBossHP or matchup.history.mode=="raid" or not matchup.direct(pick) then return pick end
  local need=t.enemy+.014
  local safe=matchup.finishFloor(pick,t)>=need
  local chance=matchup.connectChance(pick)
  if safe and chance>=1 then return pick end
  local better,high=nil,0
  for _,o in ipairs(options) do
    if o~=pick and matchup.direct(o) and not o.previewOnly and o.m.cat~="sta" and o.id~=nil
      and matchup.finishFloor(o,t)>=need then
      local p=matchup.connectChance(o)
      -- Never trade a secure priority finish for a slower hit. Retain the
      -- damage fallback when the current move is unlikely to finish.
      local precise=p>chance and matchup.priority(o)>=matchup.priority(pick)
      local stronger=not safe and o.rank>pick.rank and p>=.65
      if (precise or stronger) and (not better or p>high or (p==high and o.rank>better.rank)) then
        better,high=o,p
      end
    end
  end
  if better then
    better.reason=(better.reason or "")..(high>chance and " | more accurate finisher" or " | safer damage margin")
    return better
  end
  return pick
end
function matchup.cleanFinish(best,options,t)
  if control.capture or t.duo or not t.enemy or t.enemy<=0 or not t.foe or not t.foe.base
    or not t.foe.base.hp or not t.level or not t.enemyLevel or t.enemyLevel<1
    or not best.m or best.m.fakeOut or not best.rank or best.rank<=0 then return end
  local risk=not best.effective or best.effective<1
  local acc=matchup.connectChance(best)
  if not risk and acc>=1 then return end
  local lv=t.enemyLevel
  local life=(2*t.foe.base.hp+30)*lv/100+lv+10
  local scale=(.4*t.level+2)/50*t.level/lv
  local pick
  for _,o in ipairs(options) do
    if o~=best and matchup.direct(o) and o.effective>=1 and not o.previewOnly
      and matchup.priority(o)>=matchup.priority(best) then
      local a=matchup.connectChance(o)
      local hit=(math.min(o.rank,o.baseRank or o.rank)*scale/math.max(.01,a)+2)/life*(t.defense or 1)
      if t.previous==o.id and t.dealt and t.dealt>0 then hit=math.min(hit,t.dealt) end
      local rate=matchup.history:finishRate(t,o)
      local safer=a>acc or (risk and a==acc and t.enemy<=.20)
      if safer and a>0 and hit>=t.enemy*1.65 and (not rate or rate>=.75)
        and (not pick or a>pick.acc or (a==pick.acc and hit>pick.hit)) then
        pick={o=o,acc=a,hit=hit}
      end
    end
  end
  if pick then return pick.o,pick.acc>acc and "higher accuracy KO estimate" or "confirmed neutral or better finish" end
end
function matchup.reliable(best,options,t)
  if not t.enemy or t.enemy<=0 or not t.level or not t.enemyLevel or t.enemyLevel<=0 or not t.foe
    or not t.foe.base or not t.foe.base.hp or not matchup.direct(best) then return end
  local level=t.enemyLevel
  local life=(2*t.foe.base.hp+30)*level/100+level+10
  local scale=(.4*t.level+2)/50*t.level/level
  local function assess(o)
    if not matchup.direct(o) then return end
    local acc=matchup.connectChance(o)
    if acc<=0 then return end
    local hit=(math.min(o.rank,o.baseRank or o.rank)*scale/acc+2)/life*(t.defense or 1)
    if t.previous==o.id and t.dealt and t.dealt>0 then hit=math.min(hit,t.dealt) end
    local track=matchup.history:finishRate(t,o)
    if track and track<.65 then return end
    return {o=o,hit=hit,pp=o.pp,acc=acc}
  end
  local base=assess(best)
  local margin=t.missed==best.id and 1.22 or 1.45
  if not base or base.hit<t.enemy*margin then return end
  local winner=base
  for _,o in ipairs(options) do
    local c=assess(o)
    local accurate=c and c.acc>base.acc and t.enemy<=.35 and c.hit>=t.enemy*1.6
    if c and c.hit>=t.enemy*margin and (accurate or (c.hit>=base.hit*(t.missed==best.id and .7 or .82)
      and (c.hit>=base.hit*.94 or c.hit>=t.enemy*2 or (t.missed==best.id and c.acc>base.acc))))
      and matchup.priority(o)>=matchup.priority(best)
      and matchup.prefer(c,winner) then winner=c end
  end
  if winner.o~=best then
    return winner.o,winner.acc>base.acc and "higher accuracy KO estimate" or "save PP"
  end
end
-- Compare a guaranteed entry flinch against damage that can end the fight now.
function matchup.openingAllowed(m,eff,foe,health)
  if not m or not m.fakeOut or m.flinch~=100 or matchup.hitAccuracy(m)<1 or not eff or eff<1 then return false end
  local p=matchup.trait(foe)
  if p.regen or p.serenity or (p.courage and (health or 1)<=p.courage.below) then return false end
  for _,id in ipairs(foe and foe.abilities or {}) do
    local a=Data.Abilities and Data.Abilities[id]
    if id=="corpo_homunculo" or id=="regeneracao_demoniaca" or id=="regeneracao_hollow" or
      (a and (a.regen or a.serenity or (a.waterBody and m.contact and m.cat=="fis"))) then return false end
  end
  return true
end
function matchup.openingReason(t,opening,follow,life)
  if not t.foe or not t.player or not t.level or not t.enemyLevel or life<=0 then return end
  if opening>=life*1.15 then return "priority KO" end
  if follow<=0 then return end
  local a,b=t.player.base or {},t.foe.base or {}
  if t.hp and t.hp>0 then
    local hp=t.cap or (a.hp and ((2*a.hp+30)*t.level/100+t.level+10))
    local incoming=0
    if hp and a.def and a.spd and b.atk and b.spa then
      local ratio=math.max((b.atk+20)/(a.def+20),(b.spa+20)/(a.spd+20))
      local danger=0
      for _,kind in ipairs(t.foe.types or {}) do danger=math.max(danger,matchup.chart(t.player,kind) or 1) end
      local risk=matchup.history:threat(t.foe,t.key and t.key:match("^([^|]+)")) or 1
      incoming=((.4*t.enemyLevel+2)*80/50*ratio*t.enemyLevel/t.level+2)*1.35*math.max(.55,danger)*risk/hp
    end
    if t.hp<=math.max(incoming,t.loss or 0) then return "flinch against KO risk" end
  end
  if a.spe and b.spe and b.spe*t.enemyLevel>a.spe*t.level then return "flinch faster foe" end
  if follow<life and opening+follow>=life*1.08 then return "flinch into two-hit KO" end
end
function matchup.entryChoice(options,t)
  local opener,other,plainOptions=nil,nil,{}
  for _,o in ipairs(options) do
    if o.m and o.m.fakeOut then
      if o.entry and o.ready~=false and not o.cursed and (o.pp or 0)>0 and o.rank and o.rank>0 and
        (not opener or o.rank>opener.rank) then opener=o end
    else
      plainOptions[#plainOptions+1]=o
      if o.rank and o.rank>0 and (not other or o.rank>other.rank) then other=o end
    end
  end
  if not opener or not other or control.capture then return end
  if not t.enemy or t.enemy<=0 or not t.foe or not t.foe.base or not t.foe.base.hp
    or not t.enemyLevel or t.enemyLevel<=0 or not t.level then return other,plainOptions end
  local lv=t.enemyLevel
  local life=((2*t.foe.base.hp+30)*lv/100+lv+10)*t.enemy
  local scale=(.4*t.level+2)/50*t.level/lv
  local function hit(o)
    local _,hits=matchup.strikes(o.m)
    return (math.min(o.rank,o.baseRank or o.rank)*scale/math.max(.01,matchup.hitAccuracy(o.m))+2*hits)*(t.defense or 1)
  end
  local ko,follow=nil,0
  for _,o in ipairs(plainOptions) do
    if matchup.direct(o) then
      local acc=matchup.connectChance(o)
      local damage=hit(o)
      local rate,n=matchup.history:finishRate(t,o)
      if acc>=.85 then follow=math.max(follow,damage) end
      if acc>=.95 and ((rate and n>=5 and rate>=.85) or (damage>=life*1.15 and (not rate or rate>=.75))) then
        local c={o=o,acc=acc,hit=damage,pp=o.pp}
        if not ko or matchup.prefer(c,ko) then ko=c end
      end
    end
  end
  if ko then return ko.o,plainOptions,"direct KO over flinch" end
  if not opener.dodge and matchup.openingAllowed(opener.m,opener.effective,t.foe,t.enemy) then
    local why=matchup.openingReason(t,hit(opener),follow,life)
    if why then return opener,plainOptions,why end
  end
  return other,plainOptions
end
function matchup.tactics(best,options,t)
  if not best or best.rank<=0 or not best.m then return best end
  local function note(o,why)
    o.reason=(o.reason and o.reason.." | " or "")..why
    return o
  end
  local selected,rest,whyEntry=matchup.entryChoice(options,t)
  if whyEntry then return note(selected,whyEntry) end
  if selected then best=selected options=rest end
  local urgent=t.hp and (t.hp<=.35 or (t.loss and t.loss*1.4>=t.hp))
  local finish=t.enemy and (t.enemy<=.30 or (t.previous==best.id and t.dealt and t.dealt>=t.enemy))
  if not control.capture and t.level and t.enemyLevel and t.enemyLevel>0 and t.enemy and t.foe and t.foe.base then
    local life=((2*(t.foe.base.hp or 75)+30)*t.enemyLevel/100+t.enemyLevel+10)*t.enemy
    local quick
    for _,o in ipairs(options) do
      if o.priority and matchup.priority(o)>0 and matchup.direct(o) and matchup.hitAccuracy(o.m)>=.9
        and o.rank*(.4*t.level+2)/50*t.level/t.enemyLevel>=life*1.2
        and (not quick or o.rank>quick.rank) then quick=o end
    end
    if quick and (urgent or matchup.hitAccuracy(quick.m)>=matchup.hitAccuracy(best.m)) then return note(quick,"charged priority finish") end
  end
  if finish and urgent and t.enemy<=.15 then
    local quick
    for _,o in ipairs(options) do
      if o.m and matchup.priority(o)>0 and o.rank>=best.rank*.5 and
        (not quick or o.rank>quick.rank) then quick=o end
    end
    if quick then return note(quick,"priority finish") end
  end
  if t.missed==best.id and t.enemy and t.enemy<=.30 and matchup.direct(best) then
    local retry
    for _,o in ipairs(options) do
      if matchup.direct(o) and o.rank>=best.rank*.9 and matchup.hitAccuracy(o.m)>matchup.hitAccuracy(best.m)
          and matchup.priority(o)>=matchup.priority(best)
          and (not retry or matchup.hitAccuracy(o.m)>matchup.hitAccuracy(retry.m)
            or (matchup.hitAccuracy(o.m)==matchup.hitAccuracy(retry.m) and o.rank>retry.rank)) then retry=o end
    end
    if retry then return note(retry,"accuracy after miss") end
  end
  local clean,whyClean=matchup.cleanFinish(best,options,t)
  if clean then return note(clean,whyClean) end
  local proven=matchup.provenFinish(best,options,t)
  if proven then return note(proven,"reliable matchup KO") end
  local reliable,why=matchup.reliable(best,options,t)
  if reliable and t.enemy==1 then
    local known=matchup.history:finishRate(t,best)
    local other=matchup.history:finishRate(t,reliable)
    if known and known>=.85 and (not other or other<known-.05) then reliable=nil end
  end
  if reliable and not (best.entry and best.m.fakeOut) then
    local priority=false
    for _,o in ipairs(options) do
      if urgent and o.m and matchup.priority(o)>0 and o.rank>=best.rank*.9 then priority=true end
    end
    if not priority then return note(reliable,why) end
  end
  if finish then
    local accuracy=matchup.connectChance
    local pick=best
    if t.previous and t.previous==best.id and t.dealt and t.dealt>0 then
      local base=best.rank/math.max(.01,accuracy(best))
      for _,o in ipairs(options) do
        if o.rank>0 and o.m and o.m.cat==best.m.cat and not (o.m.selfKO or o.m.hpCost or o.m.recoil or o.m.charge or o.m.fakeOut) then
          local acc=accuracy(o)
          local estimate=t.dealt*(o.rank/math.max(.01,acc))/base
          if estimate>=t.enemy*1.5 and (acc>accuracy(pick) or (acc==accuracy(pick) and o.rank>pick.rank)) then pick=o end
        end
      end
    end
    return note(pick,pick==best and "finish" or "higher accuracy finish")
  end
  if urgent then
    local fast
    for _,o in ipairs(options) do
      if o.m and o.rank>=best.rank*.9 and matchup.priority(o)>0 and
        (not fast or o.rank>fast.rank) then fast=o end
    end
    return note(fast or best,fast and "low HP priority" or "low HP damage")
  end
  -- Spend at most one setup turn, and only after observing a slow exchange.
  if not best.regen and not t.used and t.previous and t.previous==best.id and t.hp and t.loss and t.dealt and t.enemy and t.hp>=.75 and t.loss<=.15 and
    t.enemy>=.6 and t.dealt>=.025 and t.dealt<=.22 and best.pp and best.pp>=3 then
    local turns=math.ceil(t.enemy/t.dealt)
    local setup,save,reason=nil,0,nil
    for _,o in ipairs(options) do
      local m=o.m
      local unsafe=m and type(m.self)=="table" and ((tonumber(m.self.def) or 0)<0 or (tonumber(m.self.spd) or 0)<0)
      if m and m.cat=="sta" and o.pp and o.pp>0 and not (unsafe or m.hpCost or m.selfKO or m.pivot) then
        local acc=tonumber(m.acc) or 100
        if acc<=1 then acc=acc*100 end
        local stages=matchup.stages(m,best.m)
        local cost,why
        if stages>=1 then
          cost=1+math.ceil(t.enemy/(t.dealt*(1+stages*.5)))
          why="boost"
          if (m.timed or m.foeTimed) and cost>3 then cost=nil end
        elseif m.status=="PSN" or m.status=="TOX" or m.status=="BRN" then
          cost=1+math.ceil(t.enemy/(t.dealt+.05))
          why=m.status
        elseif m.status=="SLP" or m.stun then
          if t.loss>=.08 then cost=turns-1 why="control" end
        end
        if cost and acc>=90 and (tonumber(m.chance) or 100)>=90 and
          cost-1<=best.pp and turns-cost>save and t.hp>t.loss*cost+.15 then
          setup,save,reason=o,turns-cost,why
        end
      end
    end
    if setup then
      t.plan=best.id
      return note(setup,reason.." then "..best.label)
    end
  end
  if t.follow==best.id then return note(best,"follow-up") end
  -- Ranks already include type and accuracy. Use type only to break close, safe ties.
  if matchup.direct(best) and not control.capture and not t.duo and best.effective<=1 then
    local alt
    for _,o in ipairs(options) do
      if matchup.direct(o) and o.effective>best.effective and o.effective>=1
        and o.rank>=best.rank*.95 and matchup.priority(o)>=matchup.priority(best)
        and matchup.hitAccuracy(o.m)>=matchup.hitAccuracy(best.m)
        and (not alt or o.rank>alt.rank) then alt=o end
    end
    if alt then return note(alt,"type advantage on close scores") end
  end
  -- Only trade a small amount of damage for a useful on-hit effect.
  local pick,value=best,best.rank
  for _,o in ipairs(options) do
    local m=o.m
    if m and o.rank>=.94*best.rank and not m.fakeOut then
      local chance=(tonumber(m.chance) or 100)/100
      local utility=math.max(0,matchup.stages(m,best.m))*.06
      if o.actor and o.actor.sp then
        local p=matchup.trait(o.actor.sp)
        if p.rmImpulse and m.type=="Elétrico" and o.actor.impulse==1 then utility=utility+.05 end
        if p.rmFlow and m.type=="Água" and not m.flowSpend and o.actor.flow==0 then utility=utility+.045 end
        if p.rmAsh and m.type=="Fogo" and not m.ashPower and o.actor.ash<2 then utility=utility+.035 end
        local c=matchup.charges(o.actor.sp)
        if c and c.gainTag and not m.chargeSpend and matchup.hasTag(m,c.gainTag) and o.actor.charge<(c.max or 3) then utility=utility+.04 end
      end
      if m.status then utility=utility+chance*((m.status=="SLP" or m.status=="FRZ") and .09 or .05) end
      utility=utility+(tonumber(m.flinch) or 0)*.0007
      if matchup.priority(o)>0 then utility=utility+.035 end
      if t.hp and t.hp<.8 and m.drain then utility=utility+.03 end
      local total=o.rank*(1+math.min(.08,utility))
      if total>value then pick,value=o,total end
    end
  end
  if pick~=best then return note(pick,"close damage + effect") end
  return best
end

function matchup.recoverDuo(team)
  if not matchup.dex or not matchup.history.active then return end
  local unknown,seen=nil,{}
  for _,v in ipairs(team.heroes) do if v.sp then seen[v.sp]=true end end
  for _,v in ipairs(team.foes) do
    if v.sp then seen[v.sp]=true
    elseif unknown then return
    else unknown=v end
  end
  if not unknown then return end
  local found
  for label in pairs(matchup.history.foeNames or {}) do
    local sp=matchup.dex[label]
    if sp and not seen[sp] then
      if found and found~=sp then return end
      found=sp
    end
  end
  if found then
    unknown.sp=found unknown.name=(matchup.labels and matchup.labels[found]) or found.name
    unknown.source="dialogue"
    team.sig=team.sig.."|foe"..unknown.i..":"..unknown.name
  end
end
function matchup.team(hud,identify)
  local team={heroes={},foes={},hud=hud}
  local parts={}
  for _,side in ipairs({"player","foe"}) do
    for i=1,2 do
      local box=hud:FindFirstChild(side.."Box"..i)
      if visible(box) then
        local sp=identify(box)
        local lv,cur,cap=matchup.stats(box)
        local hp=matchup.health(box)
        if (not cur or cur>0) and (not hp or hp>0) then
          local name=sp and (matchup.labels[sp] or sp.name) or (side.." "..i)
          local list=side=="player" and team.heroes or team.foes
          local key=sp and matchup.lookup(plain(name),lv,cap)
          list[#list+1]={sp=sp,name=name,i=i,level=lv,hp=hp,cap=cap,book=key and matchup.book[key]}
          parts[#parts+1]=box.Name..name..tostring(lv)..string.format("/%.2f",hp or -1)
        end
      end
    end
  end
  team.sig=table.concat(parts,"|")
  matchup.recoverDuo(team)
  return team
end

function matchup.actor(team,slots)
  if #team.heroes==1 then return team.heroes[1] end
  local actor,top=nil,0
  for _,hero in ipairs(team.heroes) do
    local n=0
    for i,o in ipairs(slots) do
      if o.id and hero.book and hero.book[tostring(i)]==o.id then n=n+1 end
    end
    if n>top then actor,top=hero,n elseif n==top then actor=nil end
  end
  if top>=2 and actor then
    for _,h in ipairs(team.heroes) do
      if not h.book and top<3 then return end
    end
    return actor
  end
end

function matchup.duoPick(team,slots)
  local hero=matchup.actor(team,slots)
  local prev=matchup.paired
  if not hero or not prev or prev.hud~=team.hud or prev.sig~=team.sig or prev.actor==hero.i
    or os.clock()-prev.time>25 then prev=nil end
  local best,rows=nil,{}
  for _,f in ipairs(team.foes) do
    local level=hero and hero.level or f.level or 45
    local enemy=f.level or level
    local base=f.sp and f.sp.base or {}
    local life=((2*(base.hp or 75)+30)*enemy/100+enemy+10)*(f.hp or 1)
    local prior=prev and prev.target==f.i and prev.damage or 0
    local left=math.max(1,life-prior)
    local choice,entry,lethal,follow=nil,nil,false,0
    for _,o in ipairs(slots) do
      if o.ready and not o.cursed and o.pp~=0 and o.m then
        local probe={id=o.id,duo=true,hp=hero and hero.hp,entry=hero and matchup.entry==plain(hero.name)}
        if #team.foes==1 then probe.factor,probe.normal=o.factor,o.normal end
        local rank,why=matchup.rank(probe,o.m,hero and hero.sp,f.sp)
        if rank and rank>0 and hero and hero.name then
          local id=matchup.identity(plain(hero.name),hero.level,hero.cap)
          rank=rank*matchup.itemFactor(id,hero.hp,o.m,probe.effective)
        end
        if rank and rank>0 then
          local acc=tonumber(o.m.acc) or 100
          if acc>1 then acc=acc/100 end
          acc=math.min(1,acc)
          local damage=rank*(.4*level+2)/50*level/math.max(1,enemy)
          local ratio=damage/left
          local value=math.min(1,ratio)*100+math.min(2,ratio)*4+acc*8
          if ratio>=1 then value=value+45+acc*55 end
          if prior>=life then value=value*.05 elseif prior>0 then value=value+10 end
          local safe=hero and hero.level and f.level and f.hp and prior==0 and probe.effective
            and matchup.direct({m=o.m,rank=rank,effective=probe.effective,pp=o.pp})
            and acc>0 and ratio/acc>=1.6 and (tonumber(o.m.prio) or 0)==0
          local candidate={value=value,o=o,why=why,f=f,damage=damage,acc=acc,pp=o.pp,
            hit=damage/math.max(.01,acc),safe=safe}
          candidate.confirmed=probe.effective and probe.effective>=1 and not why:find("form estimate",1,true)
          if not o.m.fakeOut and matchup.direct({m=o.m,rank=rank,effective=probe.effective,pp=o.pp}) then
            if acc>=.95 and candidate.hit>=left*1.15 then lethal=true end
            if acc>=.85 then follow=math.max(follow,candidate.hit) end
          end
          if o.m.fakeOut then
            entry=candidate
            entry.allowed=not probe.dodge and matchup.openingAllowed(o.m,probe.effective,f.sp,f.hp)
          elseif choice and safe and choice.safe and candidate.confirmed~=choice.confirmed
            and (f.hp or 1)<=.20 and acc==choice.acc then
            if candidate.confirmed then choice=candidate end
          elseif choice and safe and choice.safe and (acc~=choice.acc or math.min(candidate.hit,choice.hit)>=math.max(candidate.hit,choice.hit)*.82) then
            if matchup.prefer(candidate,choice) then
              candidate.why=(why or f.name)..(acc>choice.acc and " | higher accuracy" or " | save PP")
              choice=candidate
            end
          elseif not choice or value>choice.value then choice=candidate end
        end
      end
    end
    if entry and not choice then choice=entry
    elseif entry and entry.allowed and not lethal and hero and prior<life then
      local why=matchup.openingReason({player=hero.sp,level=hero.level,hp=hero.hp,cap=hero.cap,foe=f.sp,enemyLevel=f.level},entry.hit,follow,left)
      if why then
        entry.why=(entry.why or f.name).." | "..why
        entry.value=math.max(entry.value,math.min(choice.value,140))
        choice=entry
      end
    end
    rows[#rows+1]=f.name.." #"..f.i.." "..(choice and (choice.o.label.." "..math.floor(choice.value)) or "no hit")
    if choice and (not best or choice.value>best.value) then best=choice end
  end
  if not best then return end
  local f,o=best.f,best.o
  local plan={hud=team.hud,sig=team.sig,actor=hero and hero.i,target=f.i,damage=best.damage,foes=team.foes,time=os.clock()}
  local turn={player=hero and hero.sp,hud=team.hud,duo=plan,enemy=f.hp,hp=hero and hero.hp,id=o.id,pp=o.pp,foe=f.sp,enemyLevel=f.level}
  turn.slots=slots
  if hero and hero.sp then
    turn.key=matchup.identity(plain(hero.name),hero.level,hero.cap)
  end
  local msg=(hero and (hero.name.." #"..hero.i) or "Active hero").." > "..o.label.." > "..(best.why or f.name).." #"..f.i
  return o.button,msg,"move",table.concat(rows," / "),.65,turn
end

function matchup.target(plan,choices)
  if not plan or os.clock()-plan.time>15 then return end
  local desired
  for _,f in ipairs(plan.foes) do if f.i==plan.target then desired=f end end
  if not desired then return end
  local best,high=nil,0
  for _,c in ipairs(choices) do
    local label=plain(desired.name)
    local score=0
    if c.labels[label] then score=10
    elseif next(c.labels) then score=-10 end
    if desired.hp then
      local diff=math.abs(desired.hp*100-c.hp)
      if diff<=1.5 then score=score+3-diff end
    end
    if score>high then high,best=score,c elseif score==high then best=nil end
  end
  if best then return best end
  -- Equally labelled opponents at equal HP are interchangeable in the chart.
  if #choices==2 and #plan.foes==2 and plan.foes[1].sp and plan.foes[1].sp==plan.foes[2].sp
     and choices[1].hp==choices[2].hp then return choices[plan.target] end
end

-- Estimate relative move strength from public species data and the active HUD.
local matchup={}
matchup.translate=tostring
-- Store only move identifiers. Current PP and temporary curses are battle state.
matchup.book={}
matchup.empty={}
function matchup.identity(who,level,cap)
  if who and level and cap and level>0 and cap>0 then
    return who.."|"..level.."|"..cap
  end
end
-- A level-up changes both fields. Only reuse a unique nearby earlier record.
function matchup.lookup(who,level,cap)
  local exact=matchup.identity(who,level,cap)
  if not exact or matchup.book[exact] then return exact end
  local found
  for key in pairs(matchup.book) do
    local n,l,h=key:match("^([^|]+)|(%d+)|(%d+)$")
    if n==who then
      local levels=level-tonumber(l)
      local gain=cap-tonumber(h)
      if levels>0 and levels<=3 and gain>=0 and gain<=6*levels then
        if found then return exact end
        found=key
      end
    end
  end
  return found or exact
end
function matchup.stats(box)
  if not box then return end
  local level,hp,cap
  for _,v in ipairs(box:GetDescendants()) do
    if v.Name=="Miolo" and v.Visible then
      local s=letters(v)
      local n,max=decodeHP(s)
      if n then hp,cap=n,max end
      local lv=s:match("^87:0,354:0,(.+)$")
      if lv then level=decodeHP(lv..",550:0,277:0,277:0,277:0") end
    end
  end
  return level,hp,cap
end
function matchup.loadBook()
  if not LP or not LP.UserId then return end
  local path="AnimemonMoves_v1_"..LP.UserId..".json"
  matchup.file=path
  _G.AnimemonMoveBooks=_G.AnimemonMoveBooks or {}
  local cache=_G.AnimemonMoveBooks
  if cache[path] then matchup.book=cache[path] return end
  cache[path]=matchup.book
  if type(isfile)~="function" or type(readfile)~="function" or type(writefile)~="function" then
    matchup.file=nil log("Move memory: session only") return
  end
  local ok=pcall(function()
    if not isfile(path) then return end
    local saved=game:GetService("HttpService"):JSONDecode(readfile(path))
    for key,row in pairs(saved) do
      if type(key)=="string" and type(row)=="table" then
        local clean={}
        for i=1,4 do
          local id=row[tostring(i)]
          if type(id)=="string" and Moves[id] then clean[tostring(i)]=id end
        end
        if next(clean) then matchup.book[key]=clean end
      end
    end
  end)
  if not ok then matchup.file=nil log("Could not read move memory. Using session only.") end
end
function matchup.saveBook()
  if not matchup.file then return end
  local ok=pcall(function()
    writefile(matchup.file,game:GetService("HttpService"):JSONEncode(matchup.book))
  end)
  if not ok then matchup.file=nil log("Could not save move memory. Using session only.") end
end
function matchup.remember(key,slots)
  if not key or #slots~=4 then return end
  local row=matchup.book[key] or {}
  local changed=false
  local who,level,cap=key:match("^([^|]+)|(%d+)|(%d+)$")
  local prior=who and matchup.lookup(who,tonumber(level),tonumber(cap))
  if prior and prior~=key then
    for k,v in pairs(matchup.book[prior]) do row[k]=v end
  end
  for i,o in ipairs(slots) do
    if o.id and Moves[o.id] then
      if row[tostring(i)]~=o.id then row[tostring(i)]=o.id changed=true end
      matchup.empty[key]=matchup.empty[key] or {}
      if o.pp~=nil then matchup.empty[key][o.id]=o.pp==0 end
    end
  end
  if changed or (prior and prior~=key and next(row)) then
    if prior and prior~=key then
      if matchup.history then matchup.history:promote(prior,key) end
      matchup.book[prior]=nil
      matchup.empty[prior]=nil
    end
    matchup.book[key]=row
    matchup.saveBook()
    log("Moves updated: "..key)
  end
end

-- Names use the small atlas, including digits in species such as Android 18.
function matchup.speciesLabel(layer)
  local key=word(layer,digits)
  return matchup.dex[key or ""] or matchup.dex[battleName(letters(layer)) or ""] or nil
end
function control.raid(battle)
  local hud=battle and battle:FindFirstChild("RaidHUD")
  if visible(hud) and visible(hud:FindFirstChild("Chefe")) then return hud end
end
-- Gen 1 expansion 02 preview. Never count preview rows as live catches or spawns.
matchup.preview={
  [202]={"Zoro",{"Aço"},{atk=1}},
  [203]={"Zoro Time Skip",{"Aço","Vento"},{atk=2}},
  [204]={"Zoro King of Hell",{"Aço","Vento"},{atk=2,def=1}},
  [205]={"Tengen Uzui",{"Aço","Fogo"},{atk=1,spe=1}},
  [206]={"Ichigo",{"Fantasma"},{atk=1}},
  [207]={"Ichigo Bankai",{"Fantasma","Aço"},{spe=2}},
  [208]={"Ichigo Vasto Lorde",{"Fantasma","Sombrio"},{hp=3}},
  [209]={"Ichigo Mugetsu",{"Sombrio"},{spa=3}},
  [210]={"Ichigo Fullbring Bankai",{"Aço","Lutador"},{def=3}},
  [211]={"Ichigo True Shikai",{"Fantasma","Vento"},{spe=3}},
  [212]={"Ichigo Horn of Salvation",{"Fantasma","Psíquico"},{spd=3}},
  [213]={"Ichigo Crimson Chains",{"Fantasma","Aço"},{atk=3}},
  [214]={"Tanjiro",{"Água"},{atk=1}},
  [215]={"Tanjiro Hinokami Kagura",{"Água","Fogo"},{atk=2}},
  [216]={"Tanjiro Sun Breathing",{"Fogo","Água"},{atk=3}},
  [217]={"Tanjiro Demon King",{"Sombrio","Veneno"},{hp=3}},
  [218]={"Poseidon",{"Água","Aço"},{spe=2},legendary=true},
  [219]={"Majin Buu",{"Fada"},{hp=1}},
  [220]={"Super Buu",{"Fada","Sombrio"},{atk=2},"Majin Buu Super"},
  [221]={"Pure Majin Buu",{"Sombrio","Fada"},{spa=3},"Majin Buu Pure"},
  [222]={"Piccolo",{"Dragão","Psíquico"},{spa=2}},
  [223]={"Orange Piccolo",{"Dragão","Lutador"},{hp=1,atk=1,def=1},"Piccolo Orange"},
  [224]={"Vegeta",{"Lutador"},{atk=1}},
  [225]={"Super Saiyan Vegeta",{"Lutador","Elétrico"},{atk=1,spa=1},"Vegeta Super Saiyan"},
  [226]={"Majin Vegeta",{"Lutador","Sombrio"},{atk=3},"Vegeta Majin"},
  [227]={"Vegeta Blue Evolution",{"Lutador","Elétrico"},{spa=3}}
}
function matchup.indexDex()
  if matchup.dex or not Data.Species then return end
  local dex,labels,profiles,catalog={},{},{},{}
  local ok,lang=pcall(function() return require(game.ReplicatedStorage.AventuraAnime.Lang) end)
  local function translate(s)
    if ok and lang and lang.t then
      local good,v=pcall(lang.t,s)
      if good and type(v)=="string" then return v end
    end
    return s
  end
  matchup.translate=translate
  local function alias(n,s)
    local k=plain(n)
    if k=="" then return end
    if dex[k]==nil or dex[k]==s then dex[k]=s else dex[k]=false end
  end
  for id,s in pairs(Data.Species) do
    if type(s)=="table" and type(s.name)=="string" then
      local baseName=translate(s.name)
      labels[s]=baseName
      alias(baseName,s) alias(s.name,s)
      if id=="swamp_demon" then alias("Swamp Demon",s) alias("Demonio do Pantano",s) end
      local function add(k,f)
        local name=translate(f.name or s.name)
        local p={name=s.name.."@"..tostring(k),formId=k,origin=s,types=f.types or s.types,
          base=f.base or s.base,ev=f.ev or (f==s and s.ev or nil),passive=f.passive,abilities=f.abilities or s.abilities,dexNo=f.dexNo,title=name}
        local row=matchup.preview[tonumber(p.dexNo)]
        if row and (plain(name)==plain(row[1]) or (row[4] and plain(name)==plain(row[4]))) then
          if not p.ev or (type(p.ev)=='table' and not next(p.ev)) then p.ev=row[3] end
          if not p.types or not p.types[1] then p.types=row[2] end
          if f~=s then
            alias(row[1],p)
            if row[4] then alias(row[4],p) end
          end
        end
        labels[p]=name profiles[f]=p
        if f~=s then alias(name,p) alias(f.name,p) alias(k,p) alias(baseName..name,p) alias(s.name..(f.name or ""),p) end
        catalog[#catalog+1]={species=id,form=k,name=name,dexNo=p.dexNo,types=p.types,ev=p.ev,base=p.base,abilities=p.abilities,passive=p.passive}
      end
      add("base",s)
      for k,f in pairs(s.forms or {}) do add(k,f) end
    end
  end
  for n,row in pairs(matchup.preview) do
    local key=plain(row[1])
    local alt=row[4] and plain(row[4])
    if dex[key]==nil and (not alt or dex[alt]==nil) then
      local p={name=row[1],title=row[1],types=row[2],ev=row[3],dexNo=n,preview=true,legendary=row.legendary}
      labels[p]=row[1]
      alias(row[1],p)
      if alt then alias(row[4],p) end
    end
  end
  matchup.dex=dex matchup.labels=labels matchup.profiles=profiles matchup.catalog=catalog
end
function matchup.ability(s)
  local ids=s and s.abilities
  if ids and #ids==1 and Data.Abilities then return Data.Abilities[ids[1]] end
end
function matchup.immune(s,kind)
  local a=matchup.ability(s)
  for _,v in ipairs(a and a.immune or {}) do if v==kind then return true end end
  return false
end
function matchup.guard(s)
  local a=matchup.ability(s)
  local g=a and a.firstContact
  if type(g)~="table" then return 0 end
  return math.clamp(tonumber(g.byForm and g.byForm[s.formId] or g.reduce) or 0,0,.9)
end
function matchup.chart(s,kind)
  if not s or not kind or not s.types or not Data.effectiveness then return end
  if matchup.immune(s,kind) then return 0 end
  local ok,n=pcall(Data.effectiveness,kind,s.types)
  if ok and type(n)=="number" then return n end
end
-- EVs are base rewards for defeating this specific form, never defensive stats.
function matchup.evText(ev)
  if type(ev)~="table" then return end
  local parts={}
  for _,r in ipairs({{"hp","HP"},{"atk","Atk"},{"def","Def"},{"spa","Sp.Atk"},{"spd","Sp.Def"},{"spe","Speed"}}) do
    local n=tonumber(ev[r[1]])
    if n and n>0 then table.insert(parts,"+"..n.." "..r[2]) end
  end
  if #parts>0 then return table.concat(parts,"  ") end
end
function matchup.describe(s)
  if not s then return end
  return {preview=s.preview,legendary=s.legendary,name=s.title or (matchup.labels and matchup.labels[s]) or s.name,form=s.formId,
    species=s.origin and s.origin.name or s.name,dexNo=s.dexNo,types=s.types,base=s.base,
    ev=(s.formId or not next(s.forms or {})) and s.ev or nil,
    abilities=s.abilities,passive=s.passive,uncertain=not s.formId and next(s.forms or {})~=nil}
end
-- Only compare portraits inside the named species' own atlas.
function matchup.portrait(s,box)
  if not s or s.formId or not box or not matchup.profiles or not next(s.forms or {}) then return s end
  matchup.icons=matchup.icons or {}
  local index=matchup.icons[s]
  if not index then
    index={} matchup.icons[s]=index
    local loaded={}
    for key in pairs(s.forms) do
      local prefix=tostring(key):match("^([^_]+)")
      if prefix=="Luffy" then prefix="LuffyEvo" end
      if prefix and not loaded[prefix] then
        loaded[prefix]=true
        local ok,atlas=pcall(function() return require(game.ReplicatedStorage.AventuraAnime.Sprites[prefix]) end)
        if ok and type(atlas)=="table" then
          for id,stage in pairs(atlas.stages or {}) do
            local p=matchup.profiles[id==atlas.base and s or s.forms[id]]
            if p then
              for _,side in pairs(stage.sides or {}) do
                local rect=side.icon
                if rect and rect[1] and rect[2] then
                  local sig=tostring(side.image or atlas.image)..":"..rect[1]..":"..rect[2]
                  if index[sig]==nil or index[sig]==p then index[sig]=p else index[sig]=false end
                end
              end
            end
          end
        end
      end
    end
  end
  local found
  for _,v in ipairs(box:GetDescendants()) do
    if v:IsA("ImageLabel") and v.ImageRectOffset and visible(v) then
      local pt=v.ImageRectOffset
      local p=index[tostring(v.Image)..":"..pt.X..":"..pt.Y]
      if p then
        if found and found~=p then return s end
        found=p
      end
    end
  end
  if not found then return s end
  if not found.fromIcon then
    local view={}
    for k,v in pairs(found) do view[k]=v end
    view.portrait=true
    matchup.labels[view]=matchup.labels[s]
    found.fromIcon=view
  end
  return found.fromIcon
end
function matchup.formClue(foe,text)
  if not foe or not foe.forms or not matchup.profiles then return end
  local raw=text:match("^thewild(.+)") or text:match("^thefoe's(.+)") or text:match("^theopposing(.+)")
  if not raw then return end
  local actor,action=raw:match("^(.+)used(.+)!$")
  local label=plain(matchup.labels[foe] or foe.name)
  local match,source
  if actor==label and action then
    if not next(names) then indexMoves() end
    local move=Moves[byName[action]]
    if move and move.minForm and foe.forms[move.minForm] and foe.formOrder and foe.formOrder[#foe.formOrder]==move.minForm then
      match=foe.forms[move.minForm] source="exclusive move"
    end
  elseif raw:find(label,1,true) then
    for _,f in pairs(foe.forms) do
      local p=Data.Abilities and Data.Abilities[f.passive]
      if p and p.name and raw:find(plain(matchup.translate(p.name))..":",1,true) then
        if match then return end
        match=f source="passive"
      end
    end
  end
  if match then return matchup.profiles[match],source end
end
function matchup.sync(who,level,hp,cap,sp)
  local key=matchup.identity(who,level,cap)
  if not key or not hp or hp<0 or hp>cap then return end
  local team=matchup.party or {}
  if team[key]==false then return end
  local prior=matchup.lookup(who,level,cap)
  if prior and prior~=key and team[prior] and not team[key] then
    -- A nearby book may belong to a duplicate. Invalidate stale percentages until the next team scan.
    team[prior].stale=true
  end
  local r=team[key] or {who=who,level=level,cap=cap}
  r.hp=hp r.stale=nil
  if sp and sp.formId then r.sp=sp end
  team[key]=r matchup.party=team
end
function matchup.member(who,key)
  local r=key and matchup.party and matchup.party[key]
  return r and r.sp or (matchup.dex and matchup.dex[who])
end
function matchup.observeHP(hud)
  if not hud or not matchup.dex or not hud.FindFirstChild then return end
  for _,slot in ipairs({"playerBox","playerBox1","playerBox2"}) do
    local box=hud:FindFirstChild(slot)
    if visible(box) then
      local level,hp,cap=matchup.stats(box)
      if hp and cap then
        for _,layer in ipairs(box:GetDescendants()) do
          if layer.Name=="Miolo" and visible(layer) then
            local sp=matchup.speciesLabel(layer)
            if sp then
              matchup.sync(plain(matchup.labels[sp] or sp.name),level,hp,cap,matchup.portrait(sp,box))
              break
            end
          end
        end
      end
    end
  end
end
function matchup.read()
  local canvas=getCanvas()
  local battle=canvas and canvas:FindFirstChild("Battle")
  local scene=battle and battle:FindFirstChild("Batalha")
  local raid=control.raid(battle)
  local hud=raid or (scene and scene:FindFirstChild("HUD"))
  if not visible(hud) or not Data.Species then return end
  matchup.indexDex()
  if raid then
    local foe,hero
    for _,layer in ipairs(raid.Chefe:GetDescendants()) do
      if layer.Name=="Miolo" and visible(layer) then
        foe=foe or matchup.dex[battleName(letters(layer)) or ""] or matchup.speciesLabel(layer)
      end
    end
    local dialog=canvas:FindFirstChild("Dialog")
    local box=dialog and dialog:FindFirstChild("Dialogo")
    if visible(box) then
      for _,layer in ipairs(box:GetDescendants()) do
        if layer.Name=="Miolo" and visible(layer) then
          local name=(battleName(letters(layer)) or ""):match("^whatwill(.+)do%?$")
          if name then hero=matchup.dex[name] end
        end
      end
    end
    if control.rift and control.rift.boss=="Itachi" and foe and (foe.origin or foe)==Data.Species.itachi then
      local form=Data.Species.itachi.forms and Data.Species.itachi.forms.Itachi_Susanoo
      if form and matchup.profiles[form] then foe=matchup.profiles[form] end
    end
    return hero or matchup.dex[matchup.history.raidSelf or ""],matchup.portrait(foe,raid.Chefe),hud
  end
  local function identify(box)
    if not visible(box) then return end
    for _,v in ipairs(box:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) then
        local s=matchup.speciesLabel(v)
        if s then return matchup.portrait(s,box) end
      end
    end
  end
  for _,box in ipairs(hud:GetChildren()) do
    if visible(box) and (box.Name:match("^foeBox%d+$") or box.Name:match("^playerBox%d+$")) then
      return nil,nil,hud,matchup.team(hud,identify)
    end
  end
  return identify(hud:FindFirstChild("playerBox")),identify(hud:FindFirstChild("foeBox")),hud
end
function matchup.range(s,fn)
  if not s then return end
  local lo=fn(s)
  if not lo then return end
  local hi=lo
  for _,form in pairs(s.forms or {}) do
    local n=fn(matchup.profiles and matchup.profiles[form] or form)
    if not n then return end
    lo,hi=math.min(lo,n),math.max(hi,n)
  end
  return lo,hi
end
function matchup.strikes(m)
  if type(m.hitPowers)=="table" and #m.hitPowers>0 then
    local sum=0
    for _,p in ipairs(m.hitPowers) do sum=sum+(tonumber(p) or 0) end
    if sum>0 and tonumber(m.power) and m.power>0 then return sum/m.power,#m.hitPowers end
  end
  local n=math.max(1,tonumber(m.hits) or 1)
  return n,n
end
-- Conditional bonuses belong to one actor and one battle. Never mutate shared move definitions.
function matchup.trait(s)
  return (s and s.passive and Data.Abilities and Data.Abilities[s.passive]) or {}
end
function matchup.hasTag(m,tag)
  if not tag then return false end
  if m.tag==tag then return true end
  for _,v in ipairs(m.tags or {}) do if v==tag then return true end end
  return false
end
function matchup.charges(s)
  local base=matchup.ability(s)
  return matchup.trait(s).charges or (base and base.charges)
end
function matchup.newSide(s)
  local p=matchup.trait(s)
  return {sp=s,charge=0,impulse=0,flow=0,ash=0,plates=p.plates and p.plates.start or 0,
    fresh=true,physical=true,shield=true}
end
function matchup.bindEffects(hud,player,foe,key)
  if control.capture or not hud or not player or not foe or not key or hud.Name=="RaidHUD" then return end
  local state=matchup.effects
  if not state or state.hud~=hud then state={hud=hud} matchup.effects=state end
  if not state.us or state.key~=key or state.us.sp~=player then
    if state.them then state.them.ash=0 state.them.ashLife=nil state.them.lastDirect=nil end
    state.us=matchup.newSide(player) state.key=key
  end
  if not state.them or state.them.sp~=foe then
    state.them=matchup.newSide(foe)
    state.us.ash=0 state.us.ashLife=nil
  end
  return state
end
function matchup.readEffect(t,text,event)
  local state=matchup.effects
  if not state or not t or t.capture or control.capture or t.duo or t.hud~=state.hud or t.key~=state.key
      or not state.us or not state.them or state.them.sp~=t.foe then return end
  if event=="knockout" then state.us=nil return end
  if event=="opponent_ko" then state.them=nil return end
  local who=state.key:match("^([^|]+)")
  local enemy=plain(matchup.labels and matchup.labels[t.foe] or t.foe.name)
  local other=text:find("thefoe",1,true) or text:find("thewild",1,true) or text:find("theopposing",1,true)
  local actor=other and enemy or who
  local s=other and state.them or state.us
  local target=other and state.us or state.them
  local p=matchup.trait(s.sp)
  if event=="move_message" and text:find(actor.."used",1,true) then
    local m
    if other then
      if not next(names) then indexMoves() end
      local action=text:match("used(.+)[!?]$")
      m=action and Moves[byName[action]]
    elseif t.usedConfirmed then m=Moves[t.id] end
    if not m then return end
    if not other and t.usedConfirmed and not t.patternCounted then
      t.patternCounted=true
      target.lastDirect=m.cat~="sta" and t.id or nil
      if target.adaptLeft then
        target.adaptLeft=target.adaptLeft-1
        if target.adaptLeft<=0 then target.adaptType=nil target.adaptLeft=nil end
      end
    end
    if target.ashLife then
      target.ashLife=target.ashLife-1
      if target.ashLife<=0 then target.ash=0 target.ashLife=nil end
    end
    if m.cat=="fis" then s.physical=false end
    if m.cat=="sta" then return end
    if s.impulse>=2 and m.type=="Elétrico" then s.impulse=0 end
    if m.flowSpend then s.flow=0 end
    if m.ashPower then s.ash=0 s.ashLife=nil end
    if m.chargeSpend and m.chargeSpend.need and s.charge>=m.chargeSpend.need then s.charge=s.charge-m.chargeSpend.need end
    if other then t.enemyAttack=m else t.ourAttack=m end
    return
  end
  local a=matchup.ability(state.them.sp)
  if a and a.adapt and t.ourAttack and other and text:find("adaptedto",1,true) and text:find("-typemoves",1,true) then
    state.them.adaptType=t.ourAttack.type state.them.adaptLeft=a.adapt.turns
  end
  if event=="enemy_miss" then t.enemyAttack=nil return end
  if event=="player_miss" then t.ourAttack=nil return end
  if not text:find(actor,1,true) then return end
  local function has(v) return text:find(v,1,true) end
  local function once(tag)
    local id=(other and "foe" or "self")..tag
    t.signals=t.signals or {}
    if t.signals[id] then return false end
    t.signals[id]=true return true
  end
  local c=matchup.charges(s.sp)
  if p.rmImpulse and has("builtupboost") and once("impulse") then s.impulse=math.min(2,s.impulse+1)
  elseif p.rmImpulse and has("spent") and has("boost") then s.impulse=0
  elseif p.rmFlow and has("builtupflow") and once("flow") then s.flow=math.min(2,s.flow+1)
  elseif p.rmFlow and has("spent") and has("flow") and once("flowSpent") then s.flow=math.max(0,s.flow-1) t.flowSpent=true
  elseif c and (has("builtupexplosivereserve") or has("builtupmomentum") or has("gained") and has("visualfocus")) and once("charge") then
    s.charge=math.min(c.max or 3,s.charge+1)
  elseif has("waspoisoned") or has("badlypoisoned") then s.poison=true
  elseif has("washealedofpoison") then s.poison=false
  elseif has("fell!") or has("sharplyfell") then s.lowered=true
  end
end
function matchup.damageEffect(source,target,m)
  if not m or not source or not target or m.cat=="sta" then return end
  local p=matchup.trait(source.sp)
  if p.rmAsh and m.type=="Fogo" and not m.ashPower then
    source.ash=math.min(2,source.ash+1) source.ashLife=source.ashLife or 3
  end
  if target.plates>0 then target.plates=target.plates-1 end
  if m.cat=="fis" then target.shield=false end
  target.fresh=false
end
function matchup.settleEffects(state,hp,enemy)
  local t=matchup.history and matchup.history.current
  if not state or not t or t.settled or t.duo or t.capture or t.key~=state.key or t.hud~=state.hud or
      t.foe~=state.them.sp or not t.submittedEffects then return end
  if not (t.ourAttack or t.enemyAttack) then return end
  t.settled=true
  if not t.noisy and t.enemy and enemy and t.enemy>enemy and t.ourAttack and not t.missed then
    matchup.damageEffect(state.us,state.them,t.ourAttack)
    if state.them.flow>0 and not t.flowSpent then state.them.flow=state.them.flow-1 end
  end
  if t.hp and hp and t.hp>hp and t.enemyAttack then
    matchup.damageEffect(state.them,state.us,t.enemyAttack)
    if state.us.flow>0 and not t.flowSpent then state.us.flow=state.us.flow-1 end
  end
end
function matchup.priority(o)
  return o.priority or tonumber(o.m and o.m.prio) or 0
end
function matchup.modifier(o,m,hero,foe,hits)
  local p,q=matchup.trait(hero),matchup.trait(foe)
  local s,r=o.actor or {},o.targetState or {}
  local mult,guard=1,matchup.guard(foe)/hits
  local charge=s.charge or 0
  local boost=matchup.charges(hero)
  local spend=m.chargeSpend
  if spend and spend.need and charge>=spend.need then
    if spend.power then mult=mult*spend.power/m.power
    elseif spend.mult then mult=mult*(1+((spend.byForm and hero and spend.byForm[hero.formId]) or spend.mult)) end
    if spend.prio then o.priority=spend.prio end
  elseif not spend and boost and boost.boost and charge>=boost.boost.min and matchup.hasTag(m,boost.boost.tag) then
    mult=mult*(1+boost.boost.add)
  end
  if p.rmImpulse and (s.impulse or 0)>=2 and m.type=="Elétrico" then o.priority=(tonumber(m.prio) or 0)+1 end
  if p.rmFlow and m.flowSpend then mult=mult*(1+math.min(s.flow or 0,m.flowSpend.max)*m.flowSpend.per/m.power) end
  if p.rmAsh and m.ashPower then mult=mult*(m.ashPower[(s.ash or 0)+1] or m.power)/m.power end
  if p.lowHPBoost and o.hp and o.hp<=p.lowHPBoost.below and m.cat==p.lowHPBoost.cat then mult=mult*(1+p.lowHPBoost.bonus) end
  if p.frost then
    if p.frost.firstPhys and (s.physical or o.entry) and m.cat=="fis" then mult=mult*(1+p.frost.firstPhys) end
    if p.frost.vsPoison and r.poison then mult=mult*(1+p.frost.vsPoison) end
  end
  if p.wolfScent and r.lowered and m.cat=="fis" then mult=mult*(1+p.wolfScent) end
  local ability=matchup.ability(foe) or {}
  if ability.patternRead and r.lastDirect and r.lastDirect==o.id then
    guard=math.max(guard,ability.patternRead.reduce or 0)
  end
  if ability.adapt and r.adaptType and r.adaptType==m.type and (r.adaptLeft or 0)>0 then
    guard=math.max(guard,ability.adapt.reduce or 0)
  end
  local g=q.firstContact
  if g and (not g.cat or g.cat==m.cat) and (not g.once or r.shield) then guard=math.max(guard,(g.reduce or 0)/hits) end
  if q.plates and (r.plates or 0)>0 then guard=math.max(guard,q.plates.reduce) end
  if q.rmFlow and (r.flow or 0)>0 then guard=math.max(guard,q.rmFlow.reduce) end
  if q.futureSight and not m.sureHit and m.acc~=0 then o.dodge=q.futureSight.chance/100 end
  o.regen=q.regen or (not ability.formPassive and ability.regen) or (foe and Data.Species and Data.Species.swamp_demon and (foe.origin or foe)==Data.Species.swamp_demon and ability.regen) or nil
  o.passiveFactor=mult*(1-guard)
  return o.passiveFactor
end
function matchup.rank(o,m,player,foe)
  if matchup.history and matchup.history:blocked(foe,o.id,not o.preview and (o.factor or o.normal)) then
    o.effective=0 o.blocked=true
    return
  end
  local factor=o.factor
  if m and m.type and m.cat~="sta" and foe and not control.capture then
    local exact=matchup.chart(foe,m.type)
    if exact==0 and matchup.immune(foe,m.type) and (not o.explicit or o.factor==0) then
      o.effective=0 o.blocked=true return
    end
    -- A colored badge only indicates a category, not the full multiplier.
    if (foe.formId or not next(foe.forms or {})) and exact and not o.explicit and factor and
      ((factor==2 and exact>1) or (factor==.5 and exact>0 and exact<1)) then
      factor=exact
    end
  end
  if factor==nil and o.normal then factor=1 end
  local source=factor and (o.raidHint and "raid feedback" or o.sameBadge and "same-type UI" or "UI") or nil
  if not factor and m and m.type and Data.effectiveness and foe then
    local lo,hi=matchup.range(foe,function(s)
      if type(s.types)~="table" or not s.types[1] then return end
      local ok,n=pcall(Data.effectiveness,m.type,s.types)
      if ok then return tonumber(n) end
    end)
    if lo and lo==hi then factor=lo source="chart"
    elseif o.duo and lo and hi then
      factor=lo*.75+hi*.25
      source="form estimate"
    end
  end
  if not factor and m and m.cat~="sta" and matchup.history and matchup.history.typeHint and not o.raid then
    factor,source=matchup.history:typeHint(foe,m.type)
  end
  o.effective=factor o.factorSource=source
  if factor==0 then return end
  local power=score(m,factor)
  if not m and factor and factor>1 then return 40*factor,"unreadable move, "..factor.."x "..source.." (estimate)" end
  if not power then return m and -2 or o.normal and -.5 or -1 end
  if m.fakeOut and not o.entry then return -3 end
  local value=power*matchup.strikes(m)
  if not control.capture and not m.fixedDamage and not m.ohko then
    local _,hits=matchup.strikes(m)
    value=value*matchup.modifier(o,m,player,foe,hits)
  end
  local bonus=matchup.range(player,function(s)
    for _,t in ipairs(s.types or {}) do if t==m.type then return 1.5 end end
    return 1
  end)
  value=value*(bonus or 1)
  -- Use a bounded estimate only when physical vs special is known.
  if player and foe and (m.cat=="fis" or m.cat=="esp") then
    local function stat(s,k)
      local lo,hi=matchup.range(s,function(f) return f.base and tonumber(f.base[k]) end)
      if lo then return (lo+hi)/2 end
    end
    local physical=m.cat=="fis"
    local atk=stat(player,physical and "atk" or "spa")
    local def=stat(foe,physical and "def" or "spd")
    if atk and def and def>0 then value=value*math.min(2,math.max(.5,(atk+20)/(def+20))) end
  end
  local reason=(foe and (matchup.labels and matchup.labels[foe] or foe.name) or "Foe").." "..(source and (factor.."x "..source) or "unknown matchup")
  if bonus==1.5 then reason=reason.." + same type" end
  if o.passiveFactor and math.abs(o.passiveFactor-1)>.001 then reason=reason..string.format(" | traits %+.0f%%",(o.passiveFactor-1)*100) end
  if o.priority then reason=reason.." | priority +"..o.priority end
  if o.dodge then value=value*(1-o.dodge) end
  return value,reason
end
-- One record per submitted turn. A PP decrease confirms that a move was spent.
function matchup.health(box)
  if not visible(box) then return end
  local panel=box:FindFirstChild("Painel") or box
  local bar
  for _,v in ipairs(panel:GetDescendants()) do
    if visible(v) then
      if v.Name=="Miolo" then
        if v.Parent:FindFirstChild("Rastro") and v.Parent.AbsoluteSize.X>0 then
          bar=v.AbsoluteSize.X/v.Parent.AbsoluteSize.X
        end
        local sig=letters(v)
        local n,cap=decodeHP(sig)
        if n then return n/cap end
        local pct=sig:match("^(.-),578:0$")
        if pct then
          n=decodeHP(pct..",550:0,215:0,207:0,207:0")
          if n then return n/100 end
        end
      elseif v:IsA("GuiObject") and (v.Name=="hpFill" or v.Name=="HealthFill" or
        (v.Name:lower()=="fill" and v.Parent.Name:lower():find("hp"))) then
        local width=v.Parent.AbsoluteSize.X
        if width>0 then bar=v.AbsoluteSize.X/width end
      end
    end
  end
  if bar and bar>=0 and bar<=1 then return bar end
end

function matchup.context(player,foe,hud,slots)
  local t={player=player,foe=foe,hud=hud}
  if not hud then return t end
  t.hp=matchup.health(hud:FindFirstChild("playerBox"))
  t.enemy=matchup.health(hud:FindFirstChild("foeBox"))
  if not player or not foe then return t end
  local last=matchup.last
  if not last or last.hud~=hud or last.player~=player or last.foe~=foe then return t end
  t.used=last.used
  for _,o in ipairs(slots) do
    if o.id and o.id==last.id and o.pp and last.pp and o.pp<last.pp then
      t.missed=last.missed and last.id or nil
      if last.passive then t.defense=.65 end
      if last.plan then t.used=true t.follow=last.plan end
      if last.damage and last.hp and last.enemy and t.hp and t.enemy then
        t.loss=math.max(0,last.hp-t.hp)
        t.dealt=last.enemy-t.enemy
        t.previous=last.id
      end
      break
    end
  end
  return t
end

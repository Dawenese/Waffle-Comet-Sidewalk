-- Rare wild encounters use a separate path. Only a verified Throw can spend an orb.
function control.orbAllowed(id)
  local item=Data.Items and Data.Items[id]
  if not item or item.kind~="ball" or item.ballRule=="master" or id=="orbe_suprema" then return false end
  local key=(id.." "..(item.name or "").." "..(item.icon or "")):lower()
  return not key:find("suprem",1,true) and not key:find("master",1,true)
end
function control.captureStop(msg)
  if control.hunt and control.dexDiag then control.dexDiag("capture_stop",msg) end
  enable(false)
  gui.Enabled=true
  show(msg) log("Catch paused: "..msg)
  return nil,msg
end
-- A caught form counts for its entire evolution line. Never infer ownership from Seen.
-- Dex ownership comes exclusively from this player's visible Caught entries and confirmed catches.
function control.newDex()
  return {owner=LP.UserId,owned={},cards={},count=0,scanned=0}
end
control.collection=control.newDex()
function control.collectID(foe)
  if not foe then return end
  for id,base in pairs(Data.Species or {}) do
    if base==(foe.origin or foe) then return id end
  end
end
function control.recordOwned(id)
  local u=control.collection
  if not id or u.owned[id] then return end
  u.owned[id]=true u.count=u.count+1
end
function control.syncCaught(menu)
  if control.collection.owner~=LP.UserId then return end
  local dex=menu and menu:FindFirstChild("AnimonDex2")
  if not visible(dex) then return end
  local filter=dex:FindFirstChild("Filtro_caught",true)
  if not visible(filter) then return end
  local panel=filter.Parent
  local u=control.collection
  local total,label
  local numbers={}
  for _,v in ipairs(panel:GetChildren()) do
    if v.Name=="TextoPixel" and visible(v) then
      local sig=letters(v)
      if sig=="17:0,285:0,346:0,440:0,409:0,433:0" then label=v
      else
        local n=decodeHP(sig..",550:0,277:0,277:0,277:0")
        if n then numbers[v]=n end
      end
    end
  end
  if not label then return end
  local nearest=math.huge
  for v,n in pairs(numbers) do
    local dx=v.AbsolutePosition.X-label.AbsolutePosition.X
    if dx>0 and dx<nearest and math.abs(v.AbsolutePosition.Y-label.AbsolutePosition.Y)<3 then
      total=n nearest=dx
    end
  end
  if not total then return end
  if not u.index then
    u.index={}
    for id,base in pairs(Data.Species) do
      if base.dexNo then u.index[base.dexNo]=id end
      for _,form in pairs(base.forms or {}) do
        if form.dexNo then u.index[form.dexNo]=id end
      end
    end
  end
  if u.total~=total then
    u.total=total u.cards={} u.scanned=0 u.ready=false
    u.owned={} u.count=0
  end
  if u.ready and not u.uncertain then return end
  for _,row in ipairs(panel:GetChildren()) do
    if row.Name:match("^Entrada_%d+$") and visible(row) and visible(row:FindFirstChild("ui_orb",true)) then
      for _,v in ipairs(row:GetDescendants()) do
        if v.Name=="Miolo" and visible(v) then
          local sig=letters(v):match("^620:0,(.+)$")
          if sig then
            local no=decodeHP(sig..",550:0,277:0,277:0,277:0")
            local id=u.index[no]
            if id and not u.cards[no] then
              u.cards[no]=id u.scanned=u.scanned+1
            end
            break
          end
        end
      end
    end
  end
  if u.scanned==total then
    u.owned={} u.count=0
    for _,id in pairs(u.cards) do control.recordOwned(id) end
    u.ready=true u.uncertain=nil
    log("Dex verified: "..u.count.." species / "..total.." caught entries")
  end
  if control.refreshDex then control.refreshDex(true) end
  control.paintCatch()
end
function control.collectionResult(cap,success)
  if not cap or not cap.unique or not cap.awaiting then return end
  cap.awaiting=nil
  if success then
    cap.done=true
    control.justCaught={id=cap.unique,at=os.clock()}
    if control.onCaught then control.onCaught(cap) end
    control.recordOwned(cap.unique)
    log("Collected "..cap.unique.." / "..control.collection.count.." species")
    if control.refreshDex then control.refreshDex(true) end
    control.paintCatch()
  end
end
-- Preserve the opening sequence. A failed throw spends one item, not its entire stack.
function control.collectionOrb(cap,rows)
  local n=cap.throws or 0
  local used=cap.used or {}
  local function available(id)
    if id and rows[id] and control.orbAllowed(id) then return id end
  end
  local function fresh(id)
    if id and not used[id] then return available(id) end
  end
  local academy=cap.level and cap.level<=20 and "orbe_academia"
  local marine=(cap.water or cap.underwater) and "orbe_marinha"
  local moon=cap.cave and "orbe_lunar"
  local preferred=cap.priority and not cap.manual and prefs.orb
  if n==0 and available("orbe_relampago") then return "orbe_relampago" end
  local pick=fresh(academy) or fresh(marine) or fresh(moon)
    or (preferred~="orbe_relampago" and preferred~="orbe_paciencia" and fresh(preferred))
    or fresh("orbe_haki") or (n>0 and available("orbe_paciencia"))
  if pick then return pick end
  -- No Patience left: reuse matching bonus orbs, then the strongest general orb.
  pick=available(academy) or available(marine) or available(moon)
    or available("orbe_haki") or available("orbe_ninja") or available("orbe")
    or available("orbe_glicinia") or available("orbe_comemorativa")
  if pick then return pick end
  -- Non-matching special orbs have normal base strength. Save Lightning for last.
  local best,strength
  for id in pairs(rows) do
    if id~="orbe_relampago" and available(id) then
      local power=tonumber(Data.Items[id].ball) or 1
      if not best or power>strength or (power==strength and id<best) then best,strength=id,power end
    end
  end
  return best or available("orbe_relampago")
end
function control.throwLimit(cap)
  return cap.unique and math.huge or 3
end
function control.storageOption(choice)
  if not visible(choice) then return end
  local send,team
  for _,v in ipairs(choice:GetDescendants()) do
    if v:IsA("GuiButton") and visible(v) and v.Name=="Botao" then
      local sig=letters(v)
      if sig=="231:67,53:67,166:67,40:67,244:67,179:67,14:67,179:67,296:67" then send=v
      elseif sig=="1:67,40:67,40:67,244:67,179:67,244:67,53:67,1:67,153:67" then team=true end
    end
  end
  if send and team then return send end
end
function control.storeCatch(c)
  local d=c and c:FindFirstChild("Dialog")
  if not d then return end
  local v=control.justCaught
  if not v then
    if not visible(d:FindFirstChild("Escolha")) or not control.storageOption(d.Escolha) then return end
    v={id="wild catch",at=os.clock()} control.justCaught=v
  end
  if v.sent and not control.capture then
    local dialogue=d:FindFirstChild("Dialogo")
    if not visible(dialogue and dialogue:FindFirstChild("Caixa")) then
      control.justCaught=nil
      if control.farm and control.hunt and not control.returning then
        control.lane=nil control.stalls=0 control.retryAt=os.clock()+.45
      end
      return
    end
  end
  if os.clock()-v.at>22 then
    control.justCaught=nil control.captureStop("Box delivery unverified. Check team.") return true
  end
  if control.pointerBusy() or UIS:GetFocusedTextBox() or os.clock()<(v.next or 0) then return true end
  local choice=d:FindFirstChild("Escolha")
  local b=control.storageOption(choice)
  if b and ready(b) then
    if (v.tries or 0)>=3 then control.captureStop("Check storage prompt") return true end
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5
    local hit=control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))
    if hit=="blocked" then return true end
    if hit=="panel" then
      frame.Visible=false task.delay(.4,function() if alive then frame.Visible=true end end)
      return true
    end
    xy=xy+GuiService:GetGuiInset()
    control.movePointer(xy.X,xy.Y,b)
    local up=control.mouse(xy.X,xy.Y,true,nil,b)
    task.delay(.07,up)
    v.next=os.clock()+.65 v.tries=(v.tries or 0)+1
    log("Send to Box / "..v.id)
    return true
  end
  if visible(choice) or visible(d:FindFirstChild("Confirmar")) then return end
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  if not control.capture and visible(box) and visible(box:FindFirstChild("Seta",true)) then
    local text=""
    for _,layer in ipairs(box:GetDescendants()) do
      if layer.Name=="Miolo" and visible(layer) then text=text..matchup.history:raidDecode(letters(layer)) end
    end
    if letters(box):find("75:94,461:67,38:94,38:94,485:67,1:94,187:94,187:94,14:94,187:94,151:94,485:67,14:67,14:94,88:94",1,true) or text:lower():gsub("[^a-z]",""):find("wassenttothebox",1,true) then
      if not v.sent then
        log("Box confirmed / "..v.id)
        matchup.history:event("box_confirmed",{species=v.id})
        v.sent=true
      end
      local up=control.key(Enum.KeyCode.Z) task.delay(.07,up)
      v.next=os.clock()+.55
      return true
    end
  end
  if not control.capture then return true end
end
function control.catchOnce()
  local c=getCanvas()
  local battle=c and c:FindFirstChild("Battle")
  local scene=battle and battle:FindFirstChild("Batalha")
  local h=matchup.history
  if not visible(scene) or control.rift or control.trials or control.raid(battle) or (h.scene==scene and h.mode=="trainer") then
    show("Catch requires a wild battle") return
  end
  if control.wildScene~=scene and control.observedWild~=scene and not (h.scene==scene and h.wild) then
    show("Wild encounter unconfirmed") return
  end
  local _,foe,hud,team=matchup.read()
  if team or not foe or not hud or hud~=scene:FindFirstChild("HUD") or control.rescue then show("Wait for a single opponent") return end
  if control.capture and control.capture.awaiting then show("Waiting for throw result") return end
  control.wildScene=scene
  local reason=control.collectWild(scene,foe,"Manual",true)
  if reason or not control.capture then show(reason or "Check wild opponent") return end
  if not enabled then control.pauseAfterCatch=scene enable(true) end
  show("Catching this opponent only")
end
function control.collectWild(scene,foe,rare,manual)
  if matchup.history and matchup.history.scene==scene and matchup.history.mode=="trainer" then return end
  local u=control.collection
  local id=control.collectID(foe)
  local priority=manual or rare and prefs.autoCatch and not control.rift
  if not id or (not u.ready and not priority) then return "Check Dex or wild identity" end
  -- Missing-species hunts can encounter their next target on the way.
  -- Keep explicit area selection, IV batches and return trips scoped.
  local transit=control.hunt and control.travel and control.travel.hunt==control.hunt
    and not control.areaPick and not control.batch and not control.returning and not control.targetPick
    and not control.ev and not control.rift and control.wildScene==scene and u.ready and not u.owned[id]
  if not priority then
    if control.travel and control.travel.inspect then
      if rare then return "Rare on Center trip. Review manually." end
      return
    end
    if control.hunt and not transit and (not control.farm or control.returning or
        control.batch and control.batch.target and control.batch.target~=id) then
      if rare then return "Rare outside hunt target. Review manually." end
      return
    end
  end
  local batch=control.batch and control.farm and control.hunt and control.hunt.weights[id]
    and (not control.batch.target or control.batch.target==id) and not control.returning
  if u.owned[id] and not batch and not priority then
    if rare then return "Already owned "..rare..". Review manually." end
    return
  end
  local water=false
  for _,v in pairs(foe.types or {}) do if v=="Agua" or v=="Water" or v=="\195\129gua" then water=true end end
  control.capture={scene=scene,rare=rare or "New species",unique=id,wild=true,water=water}
  local hud=scene and scene.FindFirstChild and scene:FindFirstChild("HUD")
  local cap=control.capture
  cap.manual=manual
  cap.priority=not not priority
  cap.batch=not not batch
  cap.level=hud and matchup.stats(hud:FindFirstChild("foeBox"))
  if workspace and workspace.GetChildren then
    for _,model in ipairs(workspace:GetChildren()) do
      local zone=model.Name:match("^Mapa3D_(.+)")
      if zone then
        local md=require(game.ReplicatedStorage.AventuraAnime.MapData)[zone]
        if md then cap.cave=md.cave cap.underwater=md.underwater cap.zone=zone end
        break
      end
    end
  end
  if transit and control.dexDiag then control.dexDiag("wild_in_transit",id) end
  if not priority and not transit and control.hunt and control.hunt.id and cap.zone~=control.hunt.id then
    control.capture=nil
    return "Outside hunt zone. Check location"
  end
  pending=nil
  log((priority and rare.." catch: " or batch and "Batch catch: " or "Missing species: ")..id.." / orbs only")
end
function control.catchHP(scene)
  local hud=scene and scene:FindFirstChild("HUD")
  if not visible(hud) then return end
  for _,side in ipairs({"playerBox","foeBox"}) do
    for i=1,2 do if visible(hud:FindFirstChild(side..i)) then return end end
  end
  local box=hud:FindFirstChild("foeBox")
  if not visible(box) then return end
  local shiny,alpha=control.badges(box)
  local cap=control.capture
  if cap and cap.unique then
    local _,foe,actual,team=matchup.read()
    if cap.scene~=scene or not cap.wild or team or actual~=hud or control.collectID(foe)~=cap.unique then return end
    if cap.manual then
      if control.wildScene~=scene or (matchup.history.scene==scene and matchup.history.mode=="trainer") then return end
    elseif cap.priority then
      if not prefs.autoCatch or not (shiny or alpha) or control.wildScene~=scene or control.rift
        or (matchup.history.scene==scene and matchup.history.mode=="trainer") then return end
    elseif not control.collection.active or not control.collection.ready or (control.collection.owned[cap.unique] and not cap.batch) then return end
  elseif not shiny and not alpha then return end
  return matchup.health(box)
end
function control.findOrbs(bag)
  local list=bag:FindFirstChild("Lista",true)
  if not visible(list) then return end
  local ids,rows={},{}
  local pocket=false
  for _,b in ipairs(list:GetChildren()) do
    local id=b.Name:match("^Item_(.+)$")
    if id and visible(b) and Data.Items[id] and Data.Items[id].kind=="ball" then
      pocket=true
      if control.orbAllowed(id) and b:FindFirstChild("item_"..id,true) then
        rows[id]=b ids[#ids+1]=id
      end
    end
  end
  if not pocket then return end
  table.sort(ids)
  prefs.orbs=ids
  return rows,list
end
function control.throwButton(bag,id)
  if not control.orbAllowed(id) then return end
  local detail=bag:FindFirstChild("Detalhe")
  if not visible(detail) then return end
  local item,btn,stock
  for _,v in ipairs(detail:GetDescendants()) do
    if visible(v) then
      if v.Name:match("^item_") then
        if v.Name~="item_"..id or item then return end
        item=true
      elseif v.Name=="Miolo" then
        local sig=letters(v)
        local amount=sig:match("^65:0,316:0,386:0,285:0,440:0,520:0,(.+)$")
        if amount then stock=decodeHP(amount..",550:0,215:0,277:0,277:0") end
      elseif v.Name=="Botao" and v:IsA("TextButton") and ready(v) and v:FindFirstChild("ui_check",true) then
        for _,x in ipairs(v:GetDescendants()) do
          if x.Name=="Miolo" and visible(x) and battleName(letters(x))=="throw" then btn=v end
        end
      end
    end
  end
  if item and stock and stock>0 then return btn end
end
-- The pocket can appear before the item icons, especially after a failed throw.
function control.readCollectionOrb(cap,rows,now)
  local n=cap.throws or 0
  if cap.readTurn~=n then cap.readTurn=n cap.readAt=now end
  local id=control.collectionOrb(cap,rows)
  if now-cap.readAt<.45 then return nil,"Reading collection orbs" end
  if id then cap.readAt=now-.5 return id end
  if now-cap.readAt<3 then return nil,"Rechecking collection orbs" end
  cap.readTurn=nil
  if not next(rows) then return nil,nil,"No eligible orbs visible. Check bag." end
  return nil,nil,"No eligible orbs left. Supreme excluded."
end
function control.bagStep(bag,cap)
  local id=prefs.orb
  if not cap.unique and not control.orbAllowed(id) then return control.captureStop("Choose an eligible orb") end
  local rows,list=control.findOrbs(bag)
  if not rows then
    local tab=bag:FindFirstChild("Bolso_ball",true)
    if tab and ready(tab) then return tab,"Open orbs","pocket" end
    return nil,"Reading bag"
  end
  if cap.unique then
    if cap.thrown then
      if os.clock()-cap.thrown>3 then return control.captureStop("Check the last throw") end
      return nil,"Waiting for throw"
    end
    local waiting,reason
    id,waiting,reason=control.readCollectionOrb(cap,rows,os.clock())
    if waiting then return nil,waiting end
    if reason then return control.captureStop(reason) end
    cap.orb=id
  end
  local b=rows[id]
  if not b then return control.captureStop("Out of "..Data.Items[id].name..". Select another.") end
  local throw=control.throwButton(bag,id)
  if throw then
    if cap.thrown then
      if os.clock()-cap.thrown>3 then return control.captureStop("Check the last throw") end
      return nil,"Waiting for throw"
    end
    cap.verifyAt=nil
    return throw,"Throw "..Data.Items[id].name,"throw"
  end
  local detail=bag:FindFirstChild("Detalhe")
  if visible(detail) and visible(detail:FindFirstChild("item_"..id,true)) then
    cap.verifyAt=cap.verifyAt or os.clock()
    if os.clock()-cap.verifyAt>3 then cap.verifyAt=nil return control.captureStop("Check orb stock and Throw button") end
    return nil,"Verifying orb stock"
  end
  cap.verifyAt=nil
  if list:IsA("ScrollingFrame") then
    local y=b.AbsolutePosition.Y-list.AbsolutePosition.Y
    if y<0 or y+b.AbsoluteSize.Y>list.AbsoluteSize.Y then
      list.CanvasPosition=Vector2.new(0,math.max(0,list.CanvasPosition.Y+y-4))
      return nil,"Finding selected orb"
    end
  end
  if ready(b) then return b,"Select "..Data.Items[id].name,"orb" end
  return nil,"Reading orb"
end
control.catchLimit=.38
function control.weakPick(t,options)
  if not t.key or not t.foe or not t.enemy or t.enemy<=control.catchLimit or t.enemy>1 then return end
  local h=matchup.history
  local cap=control.capture
  if t.preview then cap=nil end
  if cap and cap.lastHP then
    if cap.hero~=t.key or cap.enemy~=t.foe or cap.level~=t.enemyLevel or t.enemy>=cap.lastHP then return end
    local verified=false
    for _,slot in ipairs(t.slots or {}) do
      if slot.id==cap.move and slot.pp==cap.pp-1 then verified=true end
    end
    if not verified then return end
    cap.peak=math.max(cap.peak or 0,cap.lastHP-t.enemy)
  end
  local best,least
  for _,o in ipairs(options) do
    local m=o.m
    if matchup.direct(o) and (o.normal or o.factor) and (m.cat=="fis" or m.cat=="esp")
      and not (m.status or m.multiHit or m.hitPowers or m.crit or m.boost or m.variablePower or m.drain)
      and (not m.hits or m.hits==1) then
      local x={damage=true,key=t.key,foe=t.foe,level=t.level,enemyLevel=t.enemyLevel}
      h:prepare(x,o)
      if x.expected and x.expected>0 and x.hits==1 and (not t.light or x.expected<t.light) then
        t.light=x.expected t.lightMove=o.id
      end
      local g=h.catchData[h:catchKey(t.key,t.foe.name,t.enemyLevel,o.id,o.effective)]
      local stable=g and g.n>=3 and g.peak<=2*g.low
      if not o.previewOnly and x.expected and x.expected>0 and x.hits==1 and (stable or h.catchCount>=30)
        and not (g and (g.ko or g.n>=3 and not stable)) then
        local estimate=math.max(g and g.peak or 0,x.expected,cap and cap.peak or 0)
        local bound=math.max(estimate,x.expected*h.catchScale)*2.5+.04
        if t.enemy-estimate>=.26 and t.enemy-bound>=.12 and (not least or estimate<least) then
          best,least=o,estimate
          o.reason=string.format("Rare %.0f%% HP | ~%.0f%% hit, buffered %.0f%% (%d logs)",100*t.enemy,100*estimate,100*bound,h.catchCount)
        end
      end
    end
  end
  return best
end
function control.catchAction(d,cap)
  local bag=getCanvas().Menu:FindFirstChild("Mochila")
  local a=d:FindFirstChild("Acoes")
  local g=d:FindFirstChild("Golpes")
  if not visible(bag) and not visible(a) and not visible(g) then return end
  if cap.done then return nil,"Capture confirmed" end
  if not cap.wild then return control.captureStop("Cannot confirm wild encounter") end
  local hp=control.catchHP(cap.scene)
  if not hp or hp<=0 then return control.captureStop("Cannot verify target HP") end
  if hp>1 then return control.captureStop("Check opponent HP") end
  if (cap.throws or 0)>=control.throwLimit(cap) and not cap.thrown then return control.captureStop("Throw limit reached. Review catch.") end
  if hp>control.catchLimit and not cap.unique then
    if cap.plan then
      if cap.plan.enemy~=hp then return control.captureStop("Rare HP changed before switch") end
      if visible(g) then
        for _,b in ipairs(buttons(g)) do
          if ready(b) and b:FindFirstChild("ui_back",true) then return b,"Check gentler reserves","catchBack" end
        end
      elseif visible(a) then
        for _,b in ipairs(buttons(a)) do
          if ready(b) and b:FindFirstChild("menu_team",true) then return b,"Check reserve damage","catchTeam",nil,nil,cap.plan end
        end
      end
      return nil,"Waiting for team controls"
    end
    if visible(bag) or cap.throws then return control.captureStop("Above 38% HP. Orbs protected.") end
    if cap.lastHP and hp>=cap.lastHP then
      if os.clock()-cap.hitAt<3 then return nil,"Checking rare HP" end
      return control.captureStop("No verified HP drop")
    end
    if visible(g) then return end
    for _,b in ipairs(buttons(a)) do
      if ready(b) and b:FindFirstChild("tab_moves",true) then return b,"Check weak moves","catchInspect" end
    end
    return control.captureStop("Cannot identify attack menu")
  end
  if visible(bag) then return control.bagStep(bag,cap) end
  if visible(g) then
    for _,b in ipairs(buttons(g)) do
      if ready(b) and b:FindFirstChild("ui_back",true) then return b,"Leave moves for capture","catchBack" end
    end
    return control.captureStop("Close moves to throw")
  end
  cap.thrown=nil
  if (cap.throws or 0)>=control.throwLimit(cap) then return control.captureStop("Throw limit reached. Review catch.") end
  for _,b in ipairs(buttons(a)) do
    if ready(b) and b:FindFirstChild("menu_bag",true) then
      return b,cap.priority and cap.rare..". Open bag" or cap.unique and "New species. Open bag" or "Rare in range. Open bag","bag"
    end
  end
  return nil,"Waiting for capture controls"
end
function control.rescueNeeded(hp,enemy)
  return prefs.emergency and not control.capture and not control.rescued and hp and hp>0 and hp<=.15
    and enemy and enemy>.4
end
function control.resistedPlan(t,slots,best)
  if not prefs.emergency or control.capture or control.rescued or t.duo or not t.foe
    or not t.key or not t.level or not t.enemyLevel or not t.hp or t.hp<=0 or not t.enemy or t.enemy<=.4
    or #slots~=4 or (t.dealt and t.dealt>=t.enemy*.8) then return end
  local strongest,attacks=0,0
  for _,o in ipairs(slots) do
    if not o.cursed and o.pp~=0 then
      if not o.m or not o.pp or not o.ready then return end
      if o.m.cat~="sta" and not (o.m.fakeOut and not o.entry) then
        if not o.effective or o.effective>=1 or o.m.fixedDamage then return end
        if o.effective>0 and (not o.rank or o.rank<=0) then return end
        strongest=math.max(strongest,o.rank or 0)
        attacks=attacks+1
      end
    end
  end
  if attacks==0 then return end
  if best and best.m and best.m.fakeOut and best.entry then return end
  if best and best.rank>0 and t.foe.base and t.foe.base.hp then
    local life=((2*t.foe.base.hp+30)*t.enemyLevel/100+t.enemyLevel+10)*t.enemy
    if strongest/math.max(.1,matchup.hitAccuracy(best.m))*(.4*t.level+2)/50*t.level/t.enemyLevel+2>=life*.8 then return end
  end
  return {id=t.key,hud=t.hud,foe=t.foe,level=t.enemyLevel,enemy=t.enemy,at=os.clock(),
    resisted=true,threshold=strongest*(.4*t.level+2)*t.level*1.3}
end
function control.spentPlan(t,slots)
  if control.capture or control.ev or t.duo or not t.hud or t.hud.Name=="RaidHUD" or not t.key
    or not t.enemyLevel or not t.enemy or not t.foe or #slots~=4 then return end
  if control.farm and control.lane and control.lane.dry then
    for _,o in ipairs(slots) do
      if o.m and o.m.cat~="sta" and o.pp and o.pp>0 then control.lane.dry[t.key]=nil break end
    end
  end
  local spent,blocked=false,false
  for _,o in ipairs(slots) do
    if o.pp==0 then spent=true
    elseif o.cursed or o.factor==0 or o.effective==0 or o.excluded=="immune" then blocked=true
    elseif not o.m or o.m.cat~="sta" or o.m.fakeOut then return end
  end
  if spent and not blocked and control.farm and control.lane then
    local damage=false
    for _,o in ipairs(slots) do
      if o.m and (o.m.cat~="sta" or o.m.fakeOut) then
        if o.pp~=0 then return end
        damage=true
      end
    end
    if damage then
      local lane=control.lane
      lane.dry=lane.dry or {}
      lane.dry[t.key]=true lane.checkPP=true
    end
  end
  if spent or blocked then
    return {spent=true,blocked=blocked,id=t.key,hud=t.hud,foe=t.foe,level=t.enemyLevel,enemy=t.enemy,at=os.clock()}
  end
end
function control.rescuePlan()
  local forced=control.switchCheck and control.switchCheck.spent
  if control.capture or (not forced and (not prefs.emergency or control.rescued)) then return end
  local player,foe,hud,team=matchup.read()
  if not player or not foe or not hud or team then return end
  local box=hud:FindFirstChild("playerBox")
  local enemy=hud:FindFirstChild("foeBox")
  local level,hp,cap=matchup.stats(box)
  local ratio=matchup.health(enemy)
  local plan=control.switchCheck
  if plan then
    if forced and plan.hud==hud and os.clock()-plan.at<=5 and level and hp and hp>0 and cap
      and matchup.identity(plain(matchup.labels[player] or player.name),level,cap)==plan.id then
      plan.foe=foe plan.enemy=ratio or plan.enemy
      return plan
    end
    if os.clock()-plan.at<=4 and plan.hud==hud and (plan.foe==foe or plan.foe.origin==foe) and ratio==plan.enemy
      and plan.level==matchup.stats(enemy) and level and hp and hp>0 and cap and
      matchup.identity(plain(matchup.labels[player] or player.name),level,cap)==plan.id then return plan end
    control.switchCheck=nil
    if forced then return end
  end
  if not level or not hp or hp<=0 or not cap or cap<=0 or not ratio then return end
  local low=control.rescueNeeded(hp/cap,ratio)
  if not low and ratio>.4 and hp/cap<=.65 and hud.Name~="RaidHUD" then
    local who=plain(matchup.labels[player] or player.name)
    local id=matchup.identity(who,level,cap)
    local enemyLevel=matchup.stats(enemy)
    local risk,move=matchup.history:threat(foe,who)
    local _,_,_,dur=matchup.reserve(who,hp,foe,matchup.lookup(who,level,cap),level,enemyLevel,ratio,nil,id,cap)
    if dur and dur<=1.08 and (risk>=1.15 or hp/cap<=.35) and
      (not matchup.last or matchup.last.foe~=foe or not matchup.last.dealt or matchup.last.dealt<ratio) then
      return {id=id,who=who,foe=foe,level=enemyLevel,enemy=ratio,hud=hud,defensive=true,threat=move}
    end
  end
  if not low then return end
  local who=plain(matchup.labels[player] or player.name)
  return {id=matchup.identity(who,level,cap),who=who,foe=foe,enemy=ratio,level=matchup.stats(enemy),hud=hud}
end
function control.raidText(d,box,t)
  if #t~=1 or t[1].Name~="TextButton" or not ready(t[1]) then return false end
  for _,name in ipairs({"Acoes","Golpes","Alvos","Confirmar","Escolha","AprenderGolpe","RaidBau"}) do
    if visible(d:FindFirstChild(name)) then return false end
  end
  local layer=box and box:FindFirstChild("Texto")
  return visible(layer) and letters(layer)~=""
end

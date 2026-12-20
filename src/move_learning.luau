-- Map the game's pixel font to localized move names. Never infer a missing slot.
local glyphMap={}
for i,x in ipairs({1,9,17,25,33,41,49,57,65,71,79,87,95,103,111,119,127,135,143,151,159,167,175,183,191,199}) do
  glyphMap[x]=string.char(96+i)
end
for i,x in ipairs({285,386,293,394,300,402,440,409,417,472,421,428,308,316,324,448,456,332,339,433,346,354,362,370,464,378}) do
  glyphMap[x]=string.char(96+i)
end
glyphMap[529]="-"
glyphMap[499]="."
local function word(layer,extra)
  local chars={}
  for _,x in ipairs(layer:GetChildren()) do
    if x:IsA("ImageLabel") and x.Visible then
      local off=x.ImageRectOffset
      local char=glyphMap[off.X] or (extra and extra[off.X])
      if off.Y~=0 or not char then return nil end
      table.insert(chars,char)
    end
  end
  return table.concat(chars)
end
local names,byName={},{}
local function indexMoves()
  local ok,lang=pcall(function() return require(game.ReplicatedStorage.AventuraAnime.Lang) end)
  for id,m in pairs(Moves) do
    if type(m.name)=="string" then
      local name=m.name
      if ok and lang and lang.t then
        local good,result=pcall(lang.t,name)
        if good and type(result)=="string" then name=result end
      end
      names[id]=name
      local key=name:lower():gsub("%s","")
      if byName[key]==nil then byName[key]=id else byName[key]=false end
    end
  end
end
local largeMove,slotPP
local function readSlot(b)
  local id=moveId(b)
  if not Moves[id] then id=nil end
  local new=false
  for _,v in ipairs(b:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) then
      local key=word(v) or largeMove(v)
      if key and byName[key]==false then
        local cap=slotPP(b)
        if cap then
          local match
          for candidate,label in pairs(names) do
            if label:lower():gsub("%s","")==key and Moves[candidate].pp==cap then
              if match then return nil,false end
              match=candidate
            end
          end
          if match then
            if id and id~=match then return nil,false end
            id=match
          end
        end
      end
      if key=="sandattack" and byName[key]==false then
        local pp=slotPP(b)
        if pp==20 then id="areia_nos_olhos" elseif pp==15 then id="areia_olhos" end
      end
      if key=="new" then new=true
      elseif key and byName[key] then
        if id and id~=byName[key] then return nil,false end
        id=byName[key]
      end
    end
  end
  return id,new
end

local function advise(ids)
  local slots={}
  for i=1,5 do
    local id=ids[i]
    if not id or not Moves[id] or slots[id] then
      return nil,"Check slot "..i,"Could not verify all five moves. No change made."
    end
    slots[id]=i
  end
  local offer=ids[5]
  local function suggest(id,why)
    if prefs.keep[id] then return nil,"Protected move",names[id] or id end
    return slots[id],names[offer] or offer,why
  end
  if offer=="golpe_abertura" and slots.chute_simples and slots.collier and slots.mouton_shot then
    return suggest("chute_simples","Use Opening Strike on entry for a flinch, then Mouton Shot. Collier is a stronger reliable kick. Keep Party Table for its three hits and Flying coverage.")
  end
  if offer=="sky_walk" and slots.collier and slots.mouton_shot then
    return suggest("collier","Speed +2 helps Mouton Shot flinch first. Use Sky Walk before the kick chain. At level 21 it also boosts Concasse.")
  end
  if offer=="proteger" and slots.mouton_shot then
    return nil,"Keep current moves","Protect resets Black Leg Rhythm. Keep your kicks for offense unless you need a defensive turn."
  end
  if offer=="concasse" and slots.sky_walk and (slots.collier or slots.party_table_kick_course) then
    return suggest(slots.collier and "collier" or "party_table_kick_course","Sky Walk into Concasse gives +10% power. Use it within two actions. Keep Mouton Shot for Fighter damage.")
  end
  if offer=="rim_relampago_rasgante" and slots.rim_lanca_trovao and slots.rim_faisca_trovao
    and slots.rim_jato_agua and slots.rim_pulso_magico then
    return suggest("rim_lanca_trovao","110 power at the same accuracy and PP. Keep the accurate Electric attack and Water and Fairy coverage.")
  end
  -- Compare complete four-move sets, retaining useful coverage and fast attacks.
  local function setScore(change)
    local reliable,strong,repeatTypes=0,{},{}
    local regular=0
    local value,types,cats,top=0,{},{},0
    for i=1,4 do
      local m=Moves[i==change and offer or ids[i]]
      local power=learnScore(m)
      if power then
        if m.fakeOut then power=power*.55+27 end
        if m.selfKO then power=power*.12 end
        if m.charge==true then power=power*.6 end
        if (tonumber(m.prio) or 0)>0 then power=power+9 end
        if m.drain then power=power+6 end
        if m.foeChance or m.status or m.flinch then power=power+4 end
        if m.recoil or m.hpCost then power=power-6 end
        local kind=m.type or "?"
        if not types[kind] then value=value+27 types[kind]=true end
        if not (m.fakeOut or m.selfKO or m.ohko or m.charge or m.recharge or m.pivot) then
          regular=regular+1
          local accuracy=tonumber(m.acc) or 100
          if accuracy<=1 then accuracy=accuracy*100 end
          if accuracy>=95 and power>=35 then reliable=reliable+1 end
          if kind~="?" and power>=35 then
            if not strong[kind] then value=value+12 strong[kind]=true end
            local role=kind.."/"..(m.cat or "?")
            if not (m.status or m.flinch or m.drain or m.foeChance or (tonumber(m.prio) or 0)>0) then
              if repeatTypes[role] then value=value-12 end
              repeatTypes[role]=true
            end
          end
        end
        if m.cat and not cats[m.cat] then value=value+10 cats[m.cat]=true end
        top=math.max(top,power)
        value=value+power*.55
      else
        local stages=m.self or (m.timed and m.timed.stages) or {}
        local points=9
        if m.heal or m.stun or m.status=="SLP" then points=32 end
        if type(stages)=="table" and (stages.atk or stages.spa or stages.spe) then points=23 end
        if m.chargeOnUse then points=points+7 end
        value=value+points
      end
    end
    if regular<2 then value=value-35 end
    if reliable>0 then value=value+16 end
    return value+top*.45
  end
  local baseline=setScore(0)
  local best,high=nil,baseline+3
  for i=1,4 do
    if not prefs.keep[ids[i]] then
      local value=setScore(i)
      if value>high then best,high=i,value end
    end
  end
  if best then
    return suggest(ids[best],"Improves the four-move set based on power, accuracy, coverage and effects.")
  end
  return nil,"Keep current moves","No clear improvement over the current set."
end
local advice=box(body,"Advice",14,97,340,164,card,10)
advice.ZIndex=4
advice.Visible=false
local heading=label(advice,"Heading",12,7,316,22,"",14,mint,bold)
local swapLabel=label(advice,"Swap",12,31,316,36,"",13,ink,bold)
swapLabel.TextWrapped=true
local reason=label(advice,"Reason",12,69,316,88,"",13,muted)
reason.TextWrapped=true
reason.TextYAlignment=Enum.TextYAlignment.Top
local function learn(ag)
  advice.Visible=prefs.assist
  if not prefs.assist then show("Manual move selection") return end
  if not next(names) then indexMoves() end
  local pr=ag:FindFirstChild("Prancha")
  local slots=buttons(pr and pr:FindFirstChild("GolpeNovo"))
  local ids={}
  local marked=false
  if #slots==5 then
    for i,b in ipairs(slots) do
      local id,isNew=readSlot(b)
      ids[i]=id
      if isNew then
        if i~=5 then ids={} break end
        marked=true
      end
    end
  end
  if not marked then ids[5]=nil end
  local slot,title,why=advise(ids)
  local msg=slot and ("Forget slot %d: %s"):format(slot,names[ids[slot]] or ids[slot]) or (title:find("Check slot") and "Reading moves" or "Keep current moves")
  heading.Text=slot and ("Learn "..title) or title
  swapLabel.Text=msg
  reason.Text=why
  local key=heading.Text.." / "..msg
  if key~=offerKey then log(key) offerKey=key end
  show(key)
  return slot,ids,slots,pr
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
local question="283:67,164:94,180:94,180:94,237:94,14:94,49:94,38:94,75:94,164:94,187:94,474:67,151:94,1:67,1:94,164:94,498:67,14:94,1:94,309:94"
-- Pixel font signatures for "is about to send out" and "Will you switch Animon?"
local intro="164:94,38:94,461:67,114:94,14:94,49:94,187:94,187:94,14:94,38:94,485:67,1:94,127:94,14:94,49:94,187:94"
local function trainerPrompt(d)
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  local choice=d:FindFirstChild("Escolha")
  local menu=choice and choice:FindFirstChild("Menu")
  if not visible(box) or not visible(menu) then return end
  local text=letters(box)
  if text:sub(-#question)~=question or not text:find(intro,1,true) then return end
  local yes,no
  local list=buttons(menu)
  if #list~=2 then return end
  for _,b in ipairs(list) do
    local s=letters(b)
    if s=="309:67,53:67,231:67" then yes=b end
    if s=="166:67,179:67" then no=b end
  end
  if yes and no then
    local _,last=text:find(intro,1,true)
    return no,yes,text:sub(last+1,#text-#question)
  end
end

local digits={[207]="0",[215]="1",[221]="2",[229]="3",[237]="4",
  [245]="5",[253]="6",[261]="7",[269]="8",[277]="9",[550]="/"}
local function decodeHP(s)
  local str=""
  for token in s:gmatch("[^,]+") do
    local digit=digits[tonumber(token:match("^(%d+):0$"))]
    if not digit then return end
    str=str..digit
  end
  local a,b=str:match("^(%d+)/(%d+)$")
  a,b=tonumber(a),tonumber(b)
  if a and b and b>0 and a<=b then return a,b end
end
-- The battle font and the learning font use different glyph atlases.
local battleGlyph={}
for i,x in ipairs({1,14,27,40,53,66,79,92,105,114,127,140,153,166,179,192,205,218,231,244,257,270,283,296,309,322}) do
  battleGlyph[x..":67"]=string.char(96+i)
end
for i,x in ipairs({461,114,474,127,485,140,0,151,164,0,169,180,498,1,14,0,0,27,38,187,49,0,0,0,237,0}) do
  if x>0 then battleGlyph[x..((i==1 or i==3 or i==5 or i==13) and ":67" or ":94")]=string.char(96+i) end
end
local function battleName(signature)
  local chars={}
  for token in signature:gmatch("[^,]+") do
    if not battleGlyph[token] then return nil end
    chars[#chars+1]=battleGlyph[token]
  end
  return table.concat(chars)
end
-- Only authorize confirmations matching the visible five-slot decision.
battleGlyph["250:94"]="j"
battleGlyph["101:94"]="z"
battleGlyph["198:94"]="g"
battleGlyph["62:94"]="v"
battleGlyph["211:94"]="p"
battleGlyph["394:94"]="'"
battleGlyph["309:94"]="?"
battleGlyph["75:94"]="w"
local function plain(s)
  return (s or ""):lower():gsub("%s+","")
end
local function confirmMove(cf,oldName,newName)
  local panel=cf:FindFirstChild("Painel")
  if not visible(panel) then return end
  local message=""
  local yes,no
  for _,x in ipairs(panel:GetDescendants()) do
    if x.Name=="Miolo" and visible(x) then
      local sig=letters(x)
      local s=battleName(sig)
      if s and s~="newmove" and s~="yes" and s~="no" then message=message..s end
    end
  end
  for _,b in ipairs(buttons(panel)) do
    local s=battleName(letters(b))
    if s=="yes" then yes=b elseif s=="no" then no=b end
  end
  if not yes or not no or not ready(yes) then return end
  if oldName and message=="forget"..plain(oldName).."andlearn"..plain(newName).."?" then return yes end
  if not oldName and (message=="giveuponlearning"..plain(newName).."?" or message=="don'tlearn"..plain(newName).."?") then return yes end
end
local learnAttempt
local function autoLearn(ag,cf)
  local slot,ids,slots,pr=learn(ag)
  if not prefs.assist or not enabled or not ids or not ids[5] then return end
  for i=1,5 do if not ids[i] or not names[ids[i]] then return end end
  local offer=names[ids[5]]
  local old=slot and names[ids[slot]]
  local action=old and ("Replace "..old.." with "..offer) or ("Keep moves, skip "..offer)
  local target
  local confirming=visible(cf)
  if confirming then
    target=confirmMove(cf,old,offer)
    if not target then show("Checking confirmation: "..offer) return end
  elseif slot then
    target=slots[slot]
  else
    for _,b in ipairs(buttons(pr)) do
      if battleName(letters(b))=="don'tlearn" then target=b break end
    end
  end
  if not target or not ready(target) or UIS:GetFocusedTextBox() then return end
  local now=os.clock()
  if learnAttempt and learnAttempt.button==target and learnAttempt.action==action then
    if learnAttempt.at and now-learnAttempt.at<1.25 then return end
    if learnAttempt.count>=3 then show("Learning prompt unchanged: "..offer) return end
  else
    learnAttempt={button=target,action=action,count=0}
  end
  local center=target.AbsolutePosition+target.AbsoluteSize*.5
  local hits=PlayerGui:GetGuiObjectsAtPosition(center.X,center.Y)
  local hit,covered=false,false
  for _,x in ipairs(hits) do
    if x==target or x:IsDescendantOf(target) then hit=true break end
    if x==gui or x:IsDescendantOf(gui) then covered=true
    elseif x.Active then break end
  end
  if not hit then show("Learning button covered") return end
  local point=center+GuiService:GetGuiInset()
  local token=epoch
  if not control.movePointer(point.X,point.Y,target) then return end
  task.wait(.12)
  if not alive or not enabled or epoch~=token or not prefs.assist or not ready(target) or not visible(ag) then return end
  if (center-target.AbsolutePosition-target.AbsoluteSize*.5).Magnitude>2 then return end
  local d=ag.Parent
  if visible(d:FindFirstChild("Confirmar"))~=confirming then return end
  for i=1,5 do
    local id,isNew=readSlot(slots[i])
    if id~=ids[i] or isNew~=(i==5) then return end
  end
  if confirming and confirmMove(cf,old,offer)~=target then return end
  if slot and prefs.keep[ids[slot]] then return end
  if control.history then
    control.history:event("learn_attempt",{phase=confirming and "confirm" or "select",moves=ids,
      replacedSlot=slot,action=action,retry=learnAttempt.count})
  end
  learnAttempt.at=now
  learnAttempt.count=learnAttempt.count+1
  show(action)
  log((confirming and "Confirming: " or "Selecting: ")..action)
  local release=control.mouse(point.X,point.Y,false,nil,target,covered)
  task.wait(.08)
  release()
end

largeMove=function(layer) return battleName(letters(layer)) end
slotPP=function(b)
  for _,x in ipairs(b:GetDescendants()) do
    if x.Name=="Miolo" then
      local sig=letters(x)
      if sig:sub(1,12)=="119:0,119:0," then
        local _,cap=decodeHP(sig:sub(13))
        return cap
      end
    end
  end
end
battleGlyph["88:94"]="x"
battleGlyph["75:94"]="w"
battleGlyph["334:94"]="-"
battleGlyph["224:94"]="q"
battleGlyph["304:94"]="!"
battleGlyph["292:94"]="."
battleGlyph["322:94"]=":"
battleGlyph["27:121"]=utf8.char(233)
function control.moveLabel(sig,cap,actor)
  local clipped=sig:sub(-7)==",452:94"
  local raw=clipped and sig:sub(1,-8) or sig
  local exact=battleName(raw)
  if exact and not clipped and byName[exact] then return byName[exact] end
  if exact and not clipped and byName[exact]==false and actor then
    local species=actor.origin or actor
    local found
    for id,label in pairs(names) do
      local m=Moves[id]
      if plain(label)==exact and m and (not cap or m.pp==cap) then
        local match=m.exclusive and Data.Species[m.exclusive]==species
        if not m.exclusive then
          for _,row in ipairs(species.learnset or {}) do if row[2]==id then match=true break end end
        end
        if match then
          if found then return nil end
          found=id
        end
      end
    end
    if found then return found end
  end
  local chars,missing={},0
  for token in raw:gmatch("[^,]+") do
    local ch=battleGlyph[token]
    if not ch then missing=missing+1 ch="." else ch=ch:gsub("(%W)","%%%1") end
    chars[#chars+1]=ch
  end
  if #chars<6 or missing>1 or (missing>0 and (not cap or #chars<8)) then return end
  local pat="^"..table.concat(chars)..(clipped and "" or "$")
  local found
  for label,id in pairs(byName) do
    if label:match(pat) then
      if not id then
        if not cap then return end
        for candidate,name in pairs(names) do
          if plain(name)==label and Moves[candidate] and Moves[candidate].pp==cap then
            if found and found~=candidate then return end
            found=candidate
          end
        end
      elseif not cap or not Moves[id] or not Moves[id].pp or cap==Moves[id].pp then
        if found and found~=id then return end
        found=id
      end
    end
  end
  return found
end
local function battleOption(b,actor)
  local id=moveId(b)
  local pp=tonumber(b:GetAttribute("PP"))
  local factor=tonumber(b:GetAttribute("Effectiveness"))
  local explicit=factor~=nil
  local normal,cursed=false,false
  for _,x in ipairs(b:GetDescendants()) do
    if x.Name=="Miolo" and visible(x) then
      local sig=letters(x)
      -- The curse replaces the PP text while the button remains interactive.
      if x.Parent.Name=="TextoPixel" and word(x)=="cursed" then
        cursed=true
      elseif sig:sub(1,12)=="119:0,119:0," then
        pp=decodeHP(sig:sub(13)) or pp
      elseif not Moves[id] and x.Parent.Name=="Texto" and sig~="" then
        if not next(names) then indexMoves() end
        id=control.moveLabel(sig,slotPP(b),actor) or id
        if not id and battleName(sig)=="waterjet" then
          local cap=slotPP(b)
          if cap==35 then id="rim_jato_agua" elseif cap==30 then id="jato_agua" end
        end
        if not id and battleName(sig)=="sandattack" then
          local cap=slotPP(b)
          if cap==20 then id="areia_nos_olhos" elseif cap==15 then id="areia_olhos" end
        end
      end
    elseif x:IsA("TextLabel") and visible(x) then
      if plain(x.Text)=="cursed" then cursed=true end
      pp=tonumber(x.Text:match("^%s*(%d+)%s*/%s*%d+%s*$") or x.Text:upper():match("PP%s*:?%s*(%d+)")) or pp
    elseif x.Name=="eff_normal" and visible(x) then normal=true
    elseif x.Name=="eff_super" and visible(x) then factor=factor or 2
    elseif x.Name=="eff_weak" and visible(x) then factor=factor or .5
    elseif x.Name=="eff_immune" and visible(x) then factor=0 end
  end
  local bar=b:FindFirstChild("bar",true)
  local filled=visible(bar) and bar.AbsoluteSize.X>0
  local usable=not cursed and ready(b) and (not pp or pp>0) and (not factor or factor>0)
  return {explicit=explicit,button=b,id=id,ready=usable,cursed=cursed,pp=pp,factor=factor,normal=normal,filled=filled}
end

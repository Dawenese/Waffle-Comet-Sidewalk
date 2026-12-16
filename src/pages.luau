do
  local pages={Dex={},Stats={},Home={},Battle={},Explore={},Raids={},Catch={},Intel={},NPC={},Activity={}}
  local tabs={}
  local function put(page,obj,x,y,w,h)
    if x then obj.Position=UDim2.fromOffset(x,y) obj.Size=UDim2.fromOffset(w,h) end
    table.insert(pages[page],obj)
    return obj
  end
  local function line(page,y,title,desc)
    put(page,label(body,page.."Title",16,y,336,23,title,16,ink,bold))
    local hint=put(page,label(body,page.."Tip",16,y+26,336,38,desc,13,muted))
    hint.TextWrapped=true hint.TextYAlignment=Enum.TextYAlignment.Top
  end
  local function tab(page)
    if not pages[page] then page="Home" end
    control.resetHelp()
    prefs.page=page
    for name,items in pairs(pages) do
      for _,v in ipairs(items) do v.Visible=name==page end
      local active=name==page
      tabs[name].TextColor3=active and mint or muted
      tabs[name].BackgroundColor3=active and card or dark
    end
    if control.paintCatch then control.paintCatch() end
    if page=="Dex" and control.refreshDex then control.refreshDex(true) end
    if page=="Stats" and control.refreshStats then control.refreshStats() end
  end
  box(body,"TabRule",4,39,600,1,rail)
  for i,name in ipairs({"Home","Battle","Explore","Raids","Catch","Dex","Intel","NPC","Stats","Activity"}) do
    local x=4+(i-1)*60
    local b=button(body,"Tab"..name,x,0,59,39,name,dark)
    b.TextSize=12
    tabs[name]=b
    put(name,box(body,"Active"..name,x,38,59,3,mint))
    b.MouseButton1Click:Connect(function() tab(name) end)
  end
  do
    local vendors={
      {"Sabaody / Shop", "shop_sabaody", "Marine and Patience 1,000  /  Haki 1,200", "1, 3"},
      {"Kiyashi Mall / Orb counter", "musu_kiyashi", "Haki 1,200  /  Patience and Lightning 1,000", "9, 3"},
      {"Wave Village / Shop", "shop_ondas", "Haki Orb 1,200  /  Full Serum 600", "1, 3"},
      {"Fish-Man Island / Shop", "shop_gyojin", "Lightning Orb 1000 coins", "1, 3"},
      {"Kiyashi Mall / Battle", "musu_kiyashi", "Battle scrolls, Smoke Bomb, Return Kunai", "3, 3"},
      {"Kiyashi Mall / Stones", "musu_kiyashi", "Evolution stones", "15, 3"},
      {"Konoha / Tenten", "shop_konoha", "Tenten supplies, Smoke Bomb, Return Kunai", "1, 3"},
      {"Wisteria / Shop", "shop_glicinias", "General supplies", "1, 3"},
      {"Mountain Center / Okarun", "center_tsukimi", "Okarun 500 coins", "10, 5"},
      {"Konoha / Teuchi", "k_ichiraku", "Ramen", "3, 2"},
      {"Musutafu / Takoyaki", "musutafu", "Hero Takoyaki", "27, 12"},
      {"Hosu / Shop", "shop_hosu", "Stock unverified", "1, 3"},
      {"Karakura / Shop", "shop_karakura", "Stock unverified", "1, 3"},
      {"Musutafu / Shop", "shop_musu", "Stock unverified", "1, 3"},
      {"Urahara", "urahara_loja", "Six types of candy", "3, 4"},
      {"Shakky", "bar_shakky", "Possible vendor / stock unverified", "2, 2"},
      {"Mermaid Cafe / Shyarly", "cafe_sereia", "Possible vendor / stock unverified", "2, 4"},
      {"Mermaid Cafe / Waitress", "cafe_sereia", "Possible vendor / stock unverified", "7, 3"},
      {"Fish-Man Island / Merchant 1", "gyojin", "Possible vendor / stock unverified", "16, 29"},
      {"Fish-Man Island / Merchant 2", "gyojin", "Possible vendor / stock unverified", "16, 29"},
      {"Negal / Merchant", "hm_negal", "Possible vendor / stock unverified", "21, 27"},
      {"Musutafu Station / Tickets", "musu_estacao", "Possible vendor / stock unverified", "1, 10"},
      {"Sabaody / Souvenir shop", "sab_int_parque", "Possible vendor / stock unverified", "2, 2"},
      {"Sabaody Park / Vendor", "sab_parque", "Possible vendor / stock unverified", "11, 14"},
      {"Wave Village / Vendor", "vila_ondas", "Possible vendor / stock unverified", "12, 14"},
    }
    local function npc(v) return put("NPC",v) end
    local title=npc(label(body,"VendorTitle",12,49,222,22,"",14,accent,bold))
    local prev=npc(button(body,"VendorPrev",248,47,49,27,"<",rail))
    local nextPage=npc(button(body,"VendorNext",303,47,49,27,">",rail))
    local note=npc(label(body,"VendorNote",12,330,340,40,"Travel opens the vendor map. Find the NPC at the listed tile and press E.",12,muted))
    note.TextWrapped=true
    local page,rows=1,{}
    for i=1,5 do
      local y=78+(i-1)*50
      local b=npc(button(body,"Vendor"..i,10,y,344,46,"",card))
      local name=label(b,"NameLabel",8,2,263,21,"",13,ink,bold)
      local goods=label(b,"Goods",8,23,328,20,"",12,muted)
      local tile=label(b,"Tile",265,2,70,21,"",12,mint,Enum.Font.Code,Enum.TextXAlignment.Center)
      rows[i]={name,goods,tile}
      b.MouseButton1Click:Connect(function()
        local v=vendors[(page-1)*5+i]
        if not v then return end
        if control.rift or control.travel or chestBlocked() then note.Text="Finish the current activity and close game menus first." return end
        local ok,list=pcall(control.zoneList)
        if ok then
          for _,row in ipairs(list) do
            if row.id==v[2] and row.n then
              note.Text=(row.n==0 and "Already here" or "Travel to "..v[1]).." / NPC tile "..v[4].." / Press E to talk"
              if row.n>0 then control.startTravel(row) end
              return
            end
          end
        end
        note.Text="No walking route to "..v[2]..". Use a Center transfer first."
      end)
    end
    local function paint(n)
      local count=math.ceil(#vendors/5)
      page=(n-1)%count+1
      title.Text="NPC directory   /   "..page.." of "..count
      for i,row in ipairs(rows) do
        local v=vendors[(page-1)*5+i]
        row[1].Text=v and v[1] or ""
        row[2].Text=v and v[3] or ""
        row[3].Text=v and v[4] or ""
      end
    end
    prev.MouseButton1Click:Connect(function() paint(page-1) end)
    nextPage.MouseButton1Click:Connect(function() paint(page+1) end)
    paint(1)
  end
  do
    local function field(n,y,h,size,color)
      local v=put("Intel",label(body,n,10,y,348,h,"",size,color))
      v.TextWrapped=true
      return v
    end
    local title=field("EnemyIntel",48,26,16,mint)
    title.Size=UDim2.fromOffset(280,26)
    local cycle=put("Intel",button(body,"CycleEnemy",294,46,64,28,"1 / 1",rail))
    local sub=field("Typing",76,34,12,muted)
    local weak=field("Weak",111,48,13,ink)
    local resist=field("Resist",160,62,13,ink)
    local trait=field("Trait",224,46,12,muted)
    local stats=field("BaseStats",272,40,12,ink)
    put("Intel",box(body,"IntelRule",10,315,348,1,rail))
    local counter=field("Counter",318,68,13,mint)
    local current=1
    cycle.MouseButton1Click:Connect(function() control.paintIntel(current+1) end)
    function control.paintIntel(i)
      local list=matchup.lastIntel or {}
      current=i<=#list and i or 1
      local v=list[current]
      cycle.Text=#list>1 and (current.."/"..#list.." >") or "1 / 1"
      title.Text=v and ((matchup.pastIntel and "Last  /  " or "")..v.name) or "Enemy Intel"
      for _,f in ipairs({sub,weak,resist,trait,stats,counter}) do f.Text="" end
      if not v then sub.Text="Waiting for an identified opponent and a move decision." return end
      local types,skills={},{}
      for _,kind in ipairs(v.types or {}) do table.insert(types,matchup.translate(kind)) end
      for _,id in ipairs(v.abilities or {}) do
        local a=Data.Abilities and Data.Abilities[id]
        table.insert(skills,a and matchup.translate(a.name) or id)
      end
      local passive=Data.Abilities and Data.Abilities[v.passive]
      if passive and passive.name then table.insert(skills,matchup.translate(passive.name)) end
      sub.Text="Lv "..(v.level or "?").."   /   "..(v.uncertain and "Base: " or "")..table.concat(types," + ").."   /   "..v.source
      weak.Text="Weak to    "..(#v.weak>0 and table.concat(v.weak,", ") or "None confirmed")
      resist.Text="Resists / immune    "..(#v.resist>0 and table.concat(v.resist,", ") or "None confirmed")
      trait.Text="Possible ability    "..(#skills>0 and table.concat(skills," / ") or "Unknown")..
        (#v.variable>0 and ("\nVaries by form    "..table.concat(v.variable,", ")) or "")
      local active={}
      if v.regen then table.insert(active,"Regen "..(v.regen*100).."%") end
      if v.traits then
        for _,side in ipairs({"hero","foe"}) do
          local a=v.traits[side]
          for _,k in ipairs({"charges","impulse","flow","ash","plates"}) do
            if a and (a[k] or 0)>0 then table.insert(active,side.." "..k.." "..a[k]) end
          end
        end
      end
      if #active>0 then trait.Text=table.concat(skills," / ").."\n"..table.concat(active,"  ·  ") end
      local b=v.base or {}
      stats.Text=string.format("%s HP %s    Atk %s    Def %s\nSp. Atk %s    Sp. Def %s    Speed %s",
        v.uncertain and "Base form" or "Base",b.hp or "?",b.atk or "?",b.def or "?",b.spa or "?",b.spd or "?",b.spe or "?")
      local r=v.counter
      counter.Text=r and ("Counter from last team scan    "..r.name.." Lv "..r.level.." ("..r.hp.."/"..r.maxHP..")\n"..r.reason)
        or (control.capture and "Capture mode  /  Attack advice hidden" or "Open Team to scan your heroes. A counter needs a known moveset.")
    end
    control.paintIntel(1)
  end
  do
    local function home(o) return put("Home",o) end
    home(label(body,"Features",8,52,160,18,"FEATURES",12,accent,Enum.Font.Code))
    for i,item in ipairs({
      {"Battle","Move learning and hero switching"},
      {"Explore","Farm, quest, raid or collect chests"},
      {"Catch","Rare encounters and orb selection"},
      {"Activity","Battle logs and shared learning"}
    }) do
      local page=item[1]
      local y=78+(i-1)*40
      local link=home(button(body,"Open"..page,4,y,360,39,"",dark))
      label(link,"NameLabel",4,0,77,39,page,13,ink,bold)
      label(link,"Summary",84,0,254,39,item[2],12,muted)
      label(link,"Go",336,0,20,39,">",16,mint,Enum.Font.Code,Enum.TextXAlignment.Center)
      home(box(body,"Line"..page,4,y+39,360,1,rail))
      link.MouseButton1Click:Connect(function() tab(page) end)
    end
    local notes={
      {"8.1.0","Collection and AFK tools","Explore walks to the nearest Center. Dex hunts missing species. Stats shows drops, hourly earnings and the watchdog. Settings save locally."},
      {"8.0.22","Enemy IVs and raids","Check enemy IVs on the right. Hover for help or click Large to resize. Open Raids to pick a boss and difficulty."},
      {"8.0.21","Battle matchups","Learn type matchups from repeated battle feedback. Close calls favor type advantage at equal or better accuracy. Quincy Cross now boosts super-effective scores."},
      {"8.0.20","U.S.J. travel","Explore > Zone Travel now recognizes the school bus choice and approaches the Development Studio from the walkway."},
      {"8.0.19","Zone Travel","Open Explore to search destinations. Select one to start walking. Travel replaces Farm, Quest or Raid. F8 stops the trip."},
      {"8.0.18","Compact raids","The AFK summary appears only with Auto Raid on and the panel minimized. Expand the panel for the full controls."},
      {"8.0.17","AFK raid summary","See boss HP, results, coins, drops and estimated damage even in compact view. Wait for reward counters to settle."},
      {"8.0.16","Raid results","Track clears, losses, rewards and boss HP. Solo damage estimates stay separate from team damage. Faster lobby transitions."},
      {"8.0.15","Faster Auto Battle","Wild, trainer and double battles now advance text at raid speed. Move and switch decisions keep their existing timing."},
      {"8.0.14","Faster raid dialogue","Advance raid text when the game accepts a tap. Wait during forced animations and leave moves and rewards to their own controls."},
      {"8.0.13","Optional farm lead","Auto Farm keeps your team order by default. Turn on Auto Lead in Explore to review Team for a stronger lead between fights."},
      {"8.0.12","Auto Raid","Choose Easy or Hard in Explore, then turn on Auto Raid at the Garganta rift. Repeat Ulquiorra with Rimuru. F8 pauses."},
      {"8.0.11","Smarter opening turns","Prefer reliable knockouts. Use Opening Strike for speed, survival or a two-hit finish. Check resistance and regeneration first."},
      {"8.0.10","Passive effects","Intel shows observed charges and healing. Move and reserve estimates account for form bonuses, priority and protection."},
      {"8.0.9","Adaptive farming","Checks lead matchups using Team and Swap. Reads portraits, tracks enemy attacks and returns to the grass after a wipeout."},
      {"8.0.8","Enemy Intel","Open Intel for weaknesses, resistances and a team counter. Battle logs now record traits and separate confirmed forms."},
      {"8.0.7","Safer send-outs","Compare speed and survival, rescue weakened leads, favor accurate finishes and recover missing names in doubles."},
      {"8.0.6","Raids and Pillar Guard","Auto Battle handles raids and Pillar Guard. Raid logs track ally attacks. Reserve checks use matching movesets after level-ups."},
      {"8.0.5","Matchups and learning","Read names more accurately, compare reserves using visible type matchups and learn from clean hits even if a move can burn."},
      {"8.0.4","Better battle logs","Review move scores, switch decisions and battle endings in daily logs. Auto Learn now retries interrupted clicks safely."},
      {"8.0.3","Trainer matchups","Compare your team against the announced opponent. Switch for a clear damage advantage or select No. Change this in Battle."},
      {"8.0.2","Battle decisions","More reliable finishers and coverage. Emergency switch can check resisted attacks. Open Party to refresh held items."},
      {"8.0.1","Panel redesign","Home links to all four sections. Flat tabs and square controls replace the rounded layout. Use these arrows to browse updates."},
      {"8.0.0","Shared learning","Battle decisions use imported results and remember ineffective moves. Your own battle history stays local."}
    }
    local panel=home(box(body,"Updates",4,255,360,124,card))
    label(panel,"Title",14,9,126,22,"WHAT'S NEW",12,accent,Enum.Font.Code)
    local build=label(panel,"Version",136,9,122,22,"",12,mint,Enum.Font.Code,Enum.TextXAlignment.Right)
    local newer=button(panel,"Newer",270,7,34,26,"<",rail)
    local older=button(panel,"Older",310,7,34,26,">",rail)
    local title=label(panel,"Change",14,38,325,21,"",15,ink,bold)
    local desc=label(panel,"Notes",14,64,330,55,"",13,muted)
    desc.TextWrapped=true desc.TextYAlignment=Enum.TextYAlignment.Top
    desc.TextTruncate=Enum.TextTruncate.None
    local at=1
    local function read(index)
      at=math.clamp(index,1,#notes)
      local item=notes[at]
      build.Text="v"..item[1].."   "..at.."/"..#notes
      title.Text=item[2] desc.Text=item[3]
      newer.Active=at>1 older.Active=at<#notes
      newer.TextColor3=at>1 and ink or muted
      older.TextColor3=at<#notes and ink or muted
      newer.BackgroundColor3=at>1 and rail or card
      older.BackgroundColor3=at<#notes and rail or card
    end
    newer.MouseButton1Click:Connect(function() read(at-1) end)
    older.MouseButton1Click:Connect(function() read(at+1) end)
    read(1)
  end
  line("Battle",56,"Battle settings","Choose how to learn moves and when to switch heroes.")
  put("Battle",row,14,132,340,52)
  do
  local emergency=put("Battle",button(body,"Emergency",14,206,340,42,"",rail))
  control.emergencyButton=emergency
  local function drawEmergency()
    emergency.Text="Emergency switch: "..(prefs.emergency and "On" or "Off")
    emergency.TextColor3=prefs.emergency and mint or muted
  end
  drawEmergency()
  emergency.MouseButton1Click:Connect(function()
    prefs.emergency=not prefs.emergency control.switchCheck=nil
    drawEmergency() log(emergency.Text)
  end)
  put("Battle",label(body,"EmergencyTip",16,252,338,22,"Low HP, predicted KO or resisted attacks.",12,muted))
  do
    local switch=put("Battle",button(body,"TrainerSwitch",14,292,340,42,"",rail))
    local function paint()
      switch.Text="Trainer switch: "..(prefs.trainerSwitch and "On  /  +25% or low HP" or "Off  /  Always say No")
      switch.TextColor3=prefs.trainerSwitch and mint or muted
    end
    switch.MouseButton1Click:Connect(function()
      prefs.trainerSwitch=not prefs.trainerSwitch
      paint() log(switch.Text)
    end)
    paint()
  end
  end

  function control.mountTravel()
    local open=put("Explore",button(body,"Travel",14,50,164,38,"Zone Travel",rail))
    local center=put("Explore",button(body,"NearestCenter",186,50,168,38,"Nearest Center",rail))
    center.TextColor3=mint
    center.MouseButton1Click:Connect(function()
      if control.capture or matchup.history.active or chestBusy or control.purchaseHold then
        show("Finish the current encounter first") return
      end
      local ok,rows=pcall(control.zoneList)
      local row=ok and control.nearestCenter(rows)
      if not row then control.travelDetail.Text="No mapped Center from here" return end
      if row.n==0 then
        if control.travel then control.stopTravel() end
        control.travelDetail.Text="Already inside a Center" return
      end
      local title="Center / "..row.id:sub(8)
      for _,v in ipairs(rows) do if v.id==row.id:sub(8) then title=v.title.." Center" break end end
      control.startTravel({id=row.id,title=title,n=row.n})
      control.travel.nearest=true
    end)
    open.TextColor3=mint
    control.travelBtn=open
    control.travelDetail=put("Explore",label(body,"TravelDetail",16,91,336,24,"Search maps and routes  /  Replaces active mode",13,muted))
    local holder=put("Explore",box(body,"Destinations",0,40,368,340))
    holder.ZIndex=5
    local panel=box(holder,"Picker",0,0,368,340,dark)
    panel.Visible=false panel.Active=true
    local location=label(panel,"Location",14,6,121,28,"",12,mint,bold)
    local survey=button(panel,"Survey",137,6,71,28,"Outdoors",rail)
    local centers=button(panel,"Centers",211,6,71,28,"Centers",rail)
    centers.TextSize=12
    centers.MouseButton1Click:Connect(function()
      if control.beginSurvey(true) then panel.Visible=false else location.Text="Stop other modes" end
    end)
    survey.TextSize=12
    survey.MouseButton1Click:Connect(function()
      if control.beginSurvey() then panel.Visible=false
      else location.Text="Stop other modes first" end
    end)
    local close=button(panel,"Back",286,6,68,28,"Back",rail)
    local search=box(panel,"Search",14,42,340,34,card,nil,"TextBox")
    search.Text="" search.PlaceholderText="Search zone, route or map ID" search.ClearTextOnFocus=false
    search.TextColor3=ink search.PlaceholderColor3=muted search.TextSize=14 search.Font=bold
    local prev=button(panel,"Prev",14,302,70,30,"Prev",rail)
    local more=button(panel,"Next",284,302,70,30,"Next",rail)
    local count=label(panel,"Count",88,302,192,30,"",13,muted,nil,Enum.TextXAlignment.Center)
    local rows,list,filtered,page={},{},{},1
    local function paint()
      local pagesN=math.max(1,math.ceil(#filtered/5))
      page=math.max(1,math.min(pagesN,page))
      count.Text=#filtered==0 and "No matching maps" or page.." / "..pagesN.."    •    "..#filtered.." maps"
      prev.Visible=page>1 more.Visible=page<pagesN
      for i,b in ipairs(rows) do
        local row=filtered[(page-1)*5+i]
        b.Visible=row~=nil
        if row then
          local usable=row.n~=nil and (row.n>0 or control.raidMap(row.id)~=nil)
          b.AutoButtonColor=usable
          b.TextColor3=usable and ink or muted
          local state=not row.n and "No auto route" or row.n==0 and (usable and "Walk to portal" or "Here") or row.n..(row.n==1 and " hop" or " hops")
          b.Text=row.title.."   /   "..state.."\n"..row.id.."   /   "..matchup.history:zoneLabel(row.id)
        end
      end
    end
    local function filter()
      filtered={} page=1
      local query=search.Text:lower():gsub("[^%w]",""):gsub("route0+","route")
      for _,v in ipairs(list) do
        if (v.title.." "..v.id.." "..(v.alias or "")):lower():gsub("[^%w]",""):gsub("route0+","route"):find(query,1,true) then filtered[#filtered+1]=v end
      end
      paint()
    end
    for i=1,5 do
      local b=button(panel,"Zone"..i,14,82+(i-1)*44,340,40,"",card)
      b.TextSize=12 b.TextTruncate=Enum.TextTruncate.AtEnd
      rows[i]=b
      b.MouseButton1Click:Connect(function()
        local row=filtered[(page-1)*5+i]
        if row and row.n and (row.n>0 or control.raidMap(row.id)~=nil) then panel.Visible=false control.startTravel(row) end
      end)
    end
    search:GetPropertyChangedSignal("Text"):Connect(filter)
    prev.MouseButton1Click:Connect(function() page=page-1 paint() end)
    more.MouseButton1Click:Connect(function() page=page+1 paint() end)
    close.MouseButton1Click:Connect(function() panel.Visible=false end)
    open.MouseButton1Click:Connect(function()
      if control.travel then control.stopTravel("Travel cancelled") return end
      local ok,data,name=pcall(control.zoneList)
      if not ok or #data==0 then control.travelDetail.Text=name or "Open in the overworld" return end
      list=data location.Text="From "..name search.Text="" filter() panel.Visible=true
    end)
  end
  control.mountTravel() control.mountTravel=nil
  put("Explore",control.farmButton,14,126,176,44)
  control.leadButton=put("Explore",button(body,"AutoLead",198,126,156,44,"Auto Lead: Off",rail))
  local function paintLead()
    control.leadButton.Text=prefs.autoLead and "Auto Lead: On" or "Auto Lead: Off"
    control.leadButton.TextColor3=prefs.autoLead and mint or ink
  end
  paintLead()
  control.leadButton.MouseButton1Click:Connect(function()
    prefs.autoLead=not prefs.autoLead
    if control.lane then control.lane.review=false control.lane.since=0 end
    paintLead()
    log(prefs.autoLead and "Farm: review Team for a stronger lead" or "Farm: keep team order")
  end)
  put("Explore",questButton,14,185,340,44)
  put("Explore",chestBtn,14,244,340,44)
  control.evButton=put("Explore",button(body,"EVBroly",14,300,340,40,"Broly EV training: Off",rail))
  control.evLabel=put("Explore",label(body,"EVStatus",14,344,340,22,"Fight all encounters with Broly in slot 1",13,muted))
  control.evButton.MouseButton1Click:Connect(function() control.setEV(not control.ev) end)
  do
    local current=control.localRaid()
    control.raidTarget=current or control.raids[2]
    control.riftMode="Easy"
    for _,r in ipairs(control.raids) do
      if r.name==prefs.boss then
        control.raidTarget=r
        if prefs.level and r[prefs.level] then control.riftMode=prefs.level end
      end
    end
    local bossButtons,levels={},{}
    put("Raids",label(body,"RaidTitle",14,48,340,26,"Auto Raid",18,ink,bold))
    put("Raids",label(body,"RaidSelect",14,81,340,18,"DESTINATION",12,accent,Enum.Font.Code))
    for i,r in ipairs(control.raids) do
      local x=i<=3 and 14+(i-1)*115 or 14+(i-4)*173
      local btn=put("Raids",button(body,"Boss"..r.name,x,i<=3 and 103 or 144,i<=3 and 110 or 167,36,r.name,rail))
      bossButtons[r]=btn
      btn.MouseButton1Click:Connect(function()
        if control.rift or (control.travel and control.travel.raid) then show("Stop Auto Raid before changing raids") return end
        control.raidTarget=r control.riftMode=r.Easy and "Easy" or "Hard"
        prefs.boss=r.name prefs.level=control.riftMode
        control.paintRaidPage()
      end)
    end
    put("Raids",label(body,"Difficulty",14,193,340,18,"DIFFICULTY",12,accent,Enum.Font.Code))
    for i,level in ipairs({"Easy","Hard"}) do
      local btn=put("Raids",button(body,"Raid"..level,14+(i-1)*173,215,167,37,level,rail))
      levels[level]=btn
      btn.MouseButton1Click:Connect(function()
        if not control.raidTarget[level] or control.rift or (control.travel and control.travel.raid) then return end
        prefs.boss=control.raidTarget.name prefs.level=level control.riftMode=level control.paintRaidPage() control.raidPaint()
      end)
    end
    local hero=put("Raids",label(body,"RaidHero",14,259,340,23,"",14,ink,bold))
    local hint=put("Raids",label(body,"RaidTip",14,284,340,38,"",12,muted))
    hint.TextWrapped=true
    control.riftButton=put("Raids",button(body,"AutoRaid",14,327,340,44,"Walk & start raid",rail))
    function control.paintRaidPage()
      local r=control.raidTarget
      local function paint(btn,on)
        btn.BackgroundColor3=on and mint or rail
        btn.TextColor3=on and dark or ink
      end
      for k,b in pairs(bossButtons) do paint(b,k==r) end
      for k,b in pairs(levels) do
        paint(b,k==control.riftMode and r[k])
        b.Text=r[k] and k or k.." unavailable"
        if not r[k] then b.TextColor3=muted end
      end
      hero.Text=r.area.."   /   "..r.hero.."   /   "..control.riftMode
      local moving=control.travel and control.travel.raid
      hint.Text=moving and "Walking to "..r.name.."  /  F8 stops travel" or control.rift and (enabled and "Repeat active   /   Free rewards only   /   F8 pauses" or "Paused   /   F8 resumes the raid loop") or "Walk to the portal, choose your hero and repeat."
      local b=control.riftButton
      b.Text=moving and "Cancel raid travel" or control.rift and ("Auto Raid: "..(enabled and "On" or "Paused").."  /  #"..control.rift.count.."  /  Stop") or ("Walk & start "..r.name)
      paint(b,not (moving or control.rift))
    end
    if not control.raidTarget.Easy then control.riftMode="Hard" end
    control.paintRaidPage()
    control.riftButton.MouseButton1Click:Connect(function()
      if control.travel and control.travel.raid then control.stopTravel("Raid travel cancelled") return end
      if control.rift then control.setRift(false) return end
      control.startRaidTrip()
    end)
  end
  line("Catch",56,"Shiny & Alpha encounters","Auto Catch may knock out a target. It throws up to 3 orbs at 38% HP or below.")
  local auto=put("Catch",button(body,"CatchMode",14,130,148,44,"",rail))
  put("Catch",control.rareButton,174,130,180,44)
  local heading=put("Catch",label(body,"Selected",16,186,336,22,"",14,ink,bold))
  local grid=put("Catch",box(body,"OrbList",14,216,340,85,nil,nil,"ScrollingFrame"))
  grid.ScrollBarThickness=3 grid.ScrollBarImageColor3=accent
  local note=put("Catch",label(body,"CatchNote",16,307,336,36,"Open Bag > Orbs to refresh. Supreme Orbs are always excluded.",12,muted))
  note.TextWrapped=true
  local unique=put("Catch",button(body,"Unique",14,346,340,34,"",rail))
  local info=put("Catch",label(body,"CollectionInfo",16,130,336,166,"",14,ink))
  info.TextWrapped=true
  local u=control.collection
  local function paintUnique()
    for _,v in ipairs({auto,control.rareButton,heading,grid}) do v.Visible=unique.Visible and not u.active end
    for _,v in ipairs(pages.Catch) do
      if v.Name=="CatchTitle" or v.Name=="CatchTip" then v.Visible=unique.Visible and not u.active end
    end
    info.Position=UDim2.fromOffset(16,56)
    info.Size=UDim2.fromOffset(336,242)
    info.Visible=unique.Visible and u.active
    info.Text="One of each species\n\nFirst throw: Lightning Orb\nWater: Marine Orb\nFallback: Haki, Patience, Marine\n\nOwned species battle normally. Owned Shinies and Alphas pause for review. Evolutions count as the same species."
    unique.Text="Collect missing: "..(u.active and "On" or "Off").."  /  "..(u.ready and (u.count.." owned species") or (u.scanned.."/"..(u.total or "?").." Dex entries"))
    unique.TextColor3=u.active and mint or ink
    if not u.ready then note.Text="Sync first: Menu > Dex > Entries > Caught. View every page."
    elseif u.active then note.Text="Up to 3 throws at full HP. No attacks on new species. Never releases a hero." end
  end
  unique.MouseButton1Click:Connect(function()
    if control.capture then show("Finish this encounter first") return end
    if not u.active and not u.ready then show("Open Dex > Entries > Caught") return end
    if control.hunt then show("Stop the collection trip in Dex first") return end
    u.active=not u.active pending=nil
    control.paintCatch()
    log("Collect missing: "..(u.active and "On" or "Off"))
  end)
  local orbButtons={}
  function control.paintCatch()
    note.Text=(not prefs.autoCatch and not prefs.stopRare) and "Both off. Normal attacks can KO Alphas, Shinies and Shiny Alphas." or "Open Bag > Orbs to refresh. Supreme Orbs are always excluded."
    note.TextColor3=(not prefs.autoCatch and not prefs.stopRare) and rgb(255,178,115) or muted
    paintUnique()
    auto.Text=prefs.autoCatch and "Auto Catch: On" or "Auto Catch: Off"
    auto.BackgroundColor3=prefs.autoCatch and mint or rail
    auto.TextColor3=prefs.autoCatch and dark or ink
    if not prefs.autoCatch then control.rareButton.Text="Pause on rare: "..(prefs.stopRare and "On" or "Off") end
    control.rareButton.TextColor3=not prefs.autoCatch and prefs.stopRare and mint or muted
    heading.Text="Selected orb    "..(control.orbAllowed(prefs.orb) and Data.Items[prefs.orb].name or "Choose an orb")
    local n=0
    for _,btn in pairs(orbButtons) do btn.Visible=false end
    for _,id in ipairs(prefs.orbs) do
      if control.orbAllowed(id) then
        local btn=orbButtons[id]
        if not btn then
          btn=button(grid,"Pick_"..id,0,0,162,36,"",rail)
          if control.helpBound then control.bindHelp(btn) end
          orbButtons[id]=btn
          btn.MouseButton1Click:Connect(function()
            if not control.orbAllowed(id) then return end
            prefs.orb=id
            log("Capture orb: "..Data.Items[id].name)
            control.paintCatch()
          end)
        end
        btn.Position=UDim2.fromOffset((n%2)*170,math.floor(n/2)*43)
        btn.Visible=true
        btn.Text=Data.Items[id].name
        btn.BackgroundColor3=id==prefs.orb and rgb(27,63,62) or card
        btn.TextColor3=id==prefs.orb and mint or ink
        n=n+1
      end
    end
    grid.CanvasSize=UDim2.fromOffset(0,math.max(0,math.ceil(n/2)*43-6))
  end
  auto.MouseButton1Click:Connect(function()
    control.rareMode(not prefs.autoCatch,false)
  end)
  do
    local summary=put("Dex",label(body,"DexSummary",14,52,340,26,"",16,ink,bold))
    local tip=put("Dex",label(body,"DexTip",14,80,340,44,"",13,muted))
    tip.TextWrapped=true
    local slots={}
    for i=1,6 do
      local y=130+(i-1)*29
      slots[i]={put("Dex",label(body,"Missing"..i,14,y,115,28,"",13,ink,bold)),
        put("Dex",label(body,"Spot"..i,130,y,224,28,"",12,accent))}
    end
    local prev=put("Dex",button(body,"DexPrev",14,308,64,30,"Prev",rail))
    local page=put("Dex",label(body,"DexPage",90,308,180,30,"",13,muted))
    local nextPage=put("Dex",button(body,"DexNext",290,308,64,30,"Next",rail))
    local hunt=put("Dex",button(body,"Hunt",14,346,340,36,"",rail))
    local start=1
    local list,best={},nil
    function control.refreshDex(rebuild)
      if prefs.page~="Dex" then return end
      local u=control.collection
      if rebuild then
        local ok,z,l=pcall(control.huntData)
        best=ok and z or nil list=ok and l or {}
        control.dexError=not ok
      end
      if start>#list then start=1 end
      summary.Text=u.ready and (u.count.." owned   /   "..#list.." missing") or "Sync your caught species"
      tip.Text=not u.ready and "Open Menu > Dex > Entries > Caught. View each page. Seen alone does not count." or
        control.dexError and "Map data unavailable. Reopen Dex to retry." or control.hunt and ("Hunting in "..control.hunt.title.."  /  area "..control.hunt.area) or
        best and ("Best grass: "..best.title.."  /  "..math.floor(best.chance*100+.5).."% missing by weight") or "No reachable grass targets. Other sources may exist."
      for i,pair in ipairs(slots) do
        local item=u.ready and list[start+i-1]
        local spot=item and item.spot
        pair[1].Text=item and item.name or ""
        pair[2].Text=spot and (spot.title..(spot.area~="0" and " "..spot.area or "")..(spot.n and ("  "..string.format("%.1f%%",spot.rate*100)) or "  /  No route")) or item and (item.sighting and (item.sighting.." / No lane") or "No mapped grass") or ""
        if Enum.TextTruncate then pair[1].TextTruncate=Enum.TextTruncate.AtEnd pair[2].TextTruncate=Enum.TextTruncate.AtEnd end
      end
      page.Text=u.ready and #list>0 and ("Page "..math.ceil(start/6).." of "..math.ceil(#list/6)) or "Grass locations"
      hunt.Text=control.hunt and "Stop collection trip" or "Auto hunt missing species"
      hunt.TextColor3=control.hunt and ink or mint
    end
    prev.MouseButton1Click:Connect(function() start=math.max(1,start-6) control.refreshDex(false) end)
    nextPage.MouseButton1Click:Connect(function() if start+6<=#list then start=start+6 end control.refreshDex(false) end)
    hunt.MouseButton1Click:Connect(function()
      if control.hunt then
        if control.travel then control.stopTravel() end
        if control.farm then control.setFarm(false) end
        control.stopHunt() enable(false)
      else control.beginHunt(false) end
    end)
  end
  do
    put("Stats",label(body,"RatesHeading",14,52,340,26,"Raid session",17,ink,bold))
    local rates=put("Stats",label(body,"Rates",14,82,340,54,"",13,mint))
    rates.TextWrapped=true
    local scroll=put("Stats",box(body,"Drops",14,144,340,142,card,nil,"ScrollingFrame"))
    scroll.ScrollBarThickness=4
    local drops=label(scroll,"Loot",10,6,310,138,"",14,ink)
    drops.TextYAlignment=Enum.TextYAlignment.Top
    local watch=put("Stats",button(body,"Watchdog",14,298,340,38,"",rail))
    local save=put("Stats",label(body,"SettingsState",14,342,340,38,"",13,muted))
    save.TextWrapped=true
    function control.refreshStats()
      local counts,loot=control.rateText(os.clock())
      rates.Text=counts drops.Text=loot
      local _,n=loot:gsub("\n","")
      local h=math.max(138,22*(n+1))
      drops.Size=UDim2.fromOffset(310,h) scroll.CanvasSize=UDim2.fromOffset(0,h+12)
      watch.Text="AFK watchdog: "..(prefs.watchdog==false and "Off" or "On")
      watch.TextColor3=prefs.watchdog==false and ink or mint
      save.Text=(settings.error or "Settings saved locally").."  /  Starts paused. Rates exclude pauses and travel."
    end
    watch.MouseButton1Click:Connect(function()
      prefs.watchdog=prefs.watchdog==false control.stall=nil control.refreshStats()
    end)
  end
  put("Activity",clear,286,55,66,32)
  put("Activity",logsFrame,14,95,340,163)
  local adaptive=put("Activity",button(body,"Adaptive",14,265,156,34,"",rail))
  local history=matchup.history
  history.label=put("Activity",label(body,"Storage",178,265,178,34,"",12,muted))
  local importButton=put("Activity",button(body,"ImportLogs",14,306,156,34,"Import logs",rail))
  history.sharedLabel=put("Activity",button(body,"Shared",178,306,176,34,"",rail))
  importButton.MouseButton1Click:Connect(function() history:importLogs(true) end)
  history.sharedLabel.MouseButton1Click:Connect(function()
    prefs.shared=prefs.shared==false
    history:paintShared()
    log(prefs.shared and "Shared hints enabled when learning is on" or "Shared hints off. Local history kept.")
  end)
  history:paintShared()
  local function drawLearning()
    adaptive.Text=prefs.adaptive==false and "Learning: Off" or "Learning: On"
    adaptive.TextColor3=prefs.adaptive==false and muted or mint
  end
  drawLearning()
  adaptive.MouseButton1Click:Connect(function()
    prefs.adaptive=prefs.adaptive==false
    history.enabled=prefs.adaptive
    drawLearning()
    history:event("adaptive_mode",{enabled=history.enabled})
    log("Damage "..adaptive.Text)
  end)
  for _,obj in ipairs(body:GetChildren()) do
    if obj.Name=="Activity" then put("Activity",obj,16,56,210,28)
    elseif obj.Name=="Rule" then obj.Visible=false
    elseif obj.Name=="Divider" or obj.Name:find("Battle screens") or obj.Name:find("Click attempts") then
      put("Activity",obj)
      obj.Position=UDim2.fromOffset(obj.Position.X.Offset,350)
    end
  end
  for _,v in ipairs(frame:GetDescendants()) do
    if v:IsA("TextButton") or v:IsA("TextBox") or v==control.side or v.Name=="Storage" or v.Parent==header then control.bindHelp(v) end
  end
  control.helpBound=true
  tab("Home")
end

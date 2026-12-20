do
  local pages={Store={},Dex={},Stats={},Home={},Battle={},Explore={},Trials={},Raids={},Catch={},Intel={},NPC={},Activity={}}
  local tabs={}
  local dropdown,closeList
  local function put(page,obj,x,y,w,h)
    if x then obj.Position=UDim2.fromOffset(x,y) obj.Size=UDim2.fromOffset(w,h) end
    table.insert(pages[page],obj)
    return obj
  end
  do
    control.trialTarget="Sanemi"
    control.trialRank="Mizunoto"
    local ranks={{nome="Mizunoto",nv=82},{nome="Mizunoe",nv=85}}
    pcall(function()
      local data=require(game.ReplicatedStorage.AventuraAnime.TreinoHashiraData)
      if type(data.RANKS)=="table" and #data.RANKS>0 then ranks=data.RANKS end
    end)
    local rank=put("Trials",button(body,"RankSelector",14,91,340,35,"",rail))
    local choices={}
    local hints={Sanemi="Endless opponents, no items",Obanai="Six opponents, weekly rule",Gyomei="Team challenge",Uzui="Three battles with borrowed heroes"}
    local selector=put("Trials",button(body,"TrialSelector",14,49,340,36,"",rail))
    -- Sibling ordering uses the selector's layer for its entire subtree.
    selector.ZIndex=10
    local tip,stats,detail
    local function expand(on)
      rank.Visible=prefs.page=="Trials" and not on
      local showInfo=prefs.page=="Trials" and not on
      tip.Visible=showInfo stats.Visible=showInfo detail.Visible=showInfo
      for name,v in pairs(choices) do v.Visible=on and prefs.page=="Trials" end
    end
    control.closeTrials=function() expand(false) end
    selector.MouseButton1Click:Connect(function()
      if not control.trials then closeList() expand(not choices.Sanemi.Visible) end
    end)
    for i,name in ipairs({"Sanemi","Obanai","Gyomei","Uzui"}) do
      local v=button(selector,"Choose"..name,0,36+(i-1)*39,340,39,name.."   /   "..hints[name],rail)
      v.TextSize=12 v.Visible=false v.ZIndex=20
      choices[name]=v
      v.MouseButton1Click:Connect(function()
        if not control.trials then
          control.trialTarget=name control.lastTrial=nil
          expand(false) control.paintTrials("Ready")
        end
      end)
    end
    rank.MouseButton1Click:Connect(function()
      if control.trials then return end
      local rows={}
      for _,r in ipairs(ranks) do
        rows[#rows+1]={r.nome.."   /   Lv "..r.nv,r.nome,r.nome==control.trialRank}
      end
      dropdown(rank,rows,function(name)
        control.trialRank=name control.lastTrial=nil control.paintTrials("Only unlocked ranks can start.")
      end)
    end)
    tip=put("Trials",label(body,"TrialTip",14,130,340,48,"Hashira training field  /  Mizunoto. Walk to Goto and repeat after each defeat. No items.",13,muted))
    tip.TextWrapped=true
    stats=put("Trials",label(body,"TrialStats",14,180,340,56,"",15,ink,bold))
    detail=put("Trials",label(body,"TrialDetail",14,237,340,54,"Ready",14,accent))
    detail.TextWrapped=true
    local start=put("Trials",button(body,"AutoTrials",14,300,340,44,"Start Trials",mint))
    function control.paintTrials(note)
      local r=control.trials or control.lastTrial or {}
      rank.Text="Rank   /   "..control.trialRank..(control.trials and "" or "      v")
      selector.Text=control.trialTarget..(control.trials and "   /   Running" or "      v")
      tip.Text=hints[control.trialTarget]..". Return to Goto after battle. Stop repeating to change trials."
      if control.trials then expand(false) end
      stats.Text=string.format("Runs   %d      /      Defeated this run   %d\nLast run   %d      /      Best   %d",r.runs or 0,r.kos or 0,r.last or 0,r.best or 0)
      if note then
        detail.Text=tostring(note)
        if control.trials and enabled and note~="In battle" then
          show("Trials / "..detail.Text)
          r.stage=detail.Text
        end
      end
      start.Text=control.trials and "Stop repeating Trials" or "Start Trials"
      start.TextColor3=control.trials and ink or dark
      start.BackgroundColor3=control.trials and rail or mint
    end
    function control.setTrials(on)
      if on then
        if control.travel then control.stopTravel() end
        if control.rift then control.setRift(false) end
        if control.farm then control.setFarm(false) end
        if questOn then setQuest(false) end
        closeList()
        control.trials={rank=control.trialRank,target=control.trialTarget,runs=0,best=0,kos=0,retry=0,attempts=0}
        if not enabled then enable(true) end
      else
        control.lastTrial=control.trials control.trials=nil
      end
      control.paintTrials(on and "Finding Goto" or "Repeat off")
    end
    start.MouseButton1Click:Connect(function() control.setTrials(not control.trials) end)
    control.paintTrials()
  end
  local function line(page,y,title,desc)
    put(page,label(body,page.."Title",16,y,336,23,title,16,ink,bold))
    local hint=put(page,label(body,page.."Tip",16,y+26,336,38,desc,13,muted))
    hint.TextWrapped=true hint.TextYAlignment=Enum.TextYAlignment.Top
  end
  local popup
  closeList=function()
    if popup then popup:Destroy() popup=nil end
  end
  dropdown=function(anchor,choices,onPick)
    if popup then closeList() return end
    if #choices==0 then show("No options available") return end
    local h=math.min(224,#choices*37+4)
    local y=anchor.Position.Y.Offset+anchor.Size.Y.Offset+3
    if y+h>385 then y=math.max(42,anchor.Position.Y.Offset-h-3) end
    popup=box(body,"Options",14,y,340,h,dark,nil,"ScrollingFrame")
    popup.ZIndex=25 popup.Active=true popup.ScrollBarThickness=5
    popup.CanvasSize=UDim2.fromOffset(0,#choices*37+4)
    for i,row in ipairs(choices) do
      local b=button(popup,"Option"..i,2,2+(i-1)*37,328,35,row[1],row[3] and rail or card)
      b.TextSize=14 b.TextWrapped=true b.TextColor3=row[3] and mint or ink
      b.MouseButton1Click:Connect(function()
        closeList()
        onPick(row[2])
      end)
    end
  end
  local tab=(function()
  local groups={
    {"Home","Overview",{"Home"}},
    {"Combat","Battle",{"Battle","Raids","Trials","Intel"}},
    {"Explore","Explore",{"Explore"}},
    {"Collection","Collection",{"Catch","Dex"}},
    {"Shops","Shops",{"Store","NPC"}},
    {"Reports","Reports",{"Stats","Activity"}}
  }
  local section,nav={},{}
  local function tab(page)
    control.closeTrials()
    closeList()
    if not pages[page] then page="Home" end
    control.resetHelp()
    prefs.page=page
    for _,group in ipairs(groups) do
      local selected=section[page]==group
      local item=nav[group]
      item.button.BackgroundColor3=selected and rgb(65,57,99) or card
      item.caption.TextColor3=selected and ink or muted
      item.mark.Visible=selected
      if selected then group.last=page end
    end
    for name,items in pairs(pages) do
      for _,v in ipairs(items) do v.Visible=name==page end
      local active=name==page
      tabs[name].Visible=section[name]==section[page]
      tabs[name].TextColor3=active and ink or muted
      tabs[name].BackgroundColor3=active and card or dark
    end
    if control.paintCatch then control.paintCatch() end
    if page=="Store" then control.paintStore() end
    if page=="Dex" and control.refreshDex then control.refreshDex(true) end
    if page=="Stats" and control.refreshStats then control.refreshStats() end
  end
  do
    local sidebar=box(body,"Navigation",-146,0,143,432,card)
    label(sidebar,"Caption",16,12,110,20,"WORKSPACE",11,muted,Enum.Font.Code)
    box(body,"TabRule",14,39,340,1,rail)
    local names={Intel="Intel",Catch="Catching",Dex="Dex Hunter",NPC="Vendors",Stats="Overview",Activity="Activity",Store="Orb store",Home="Dashboard",Explore="Travel & farming"}
    for i,group in ipairs(groups) do
      local y=42+(i-1)*49
      local b=button(sidebar,"Section"..i,8,y,127,41,"",card)
      local mark=box(b,"Mark",0,12,3,17,mint)
      local caption=label(b,"Caption",35,0,92,41,group[1],14,muted,Enum.Font.GothamMedium)
      local function lineIcon(x,y,w,h,angle)
        local shape=box(b,"Icon",x+10,y+12,w,h,muted)
        shape.Rotation=angle or 0
      end
      if i==1 then
        for _,x in ipairs({1,9}) do for _,y in ipairs({1,9}) do lineIcon(x,y,6,6) end end
      elseif i==2 then
        lineIcon(0,7,17,2,45) lineIcon(0,7,17,2,-45) lineIcon(1,11,6,2,45) lineIcon(10,11,6,2,-45)
      elseif i==3 then
        lineIcon(1,7,15,2,-45) lineIcon(8,3,7,2) lineIcon(13,3,2,7)
      elseif i==4 then
        for _,x in ipairs({1,5,10}) do lineIcon(x,2,2,13,x==10 and -15 or 0) end
      elseif i==5 then
        lineIcon(2,5,13,2) lineIcon(2,6,2,9) lineIcon(13,6,2,9) lineIcon(2,14,13,2)
        lineIcon(6,1,2,5) lineIcon(10,1,2,5) lineIcon(6,1,6,2)
      else
        lineIcon(1,8,3,7) lineIcon(7,2,3,13) lineIcon(13,5,3,10)
      end
      nav[group]={button=b,caption=caption,mark=mark}
      b.MouseButton1Click:Connect(function() tab(group.last or group[3][1]) end)
      local width=math.floor(340/#group[3])
      for j,name in ipairs(group[3]) do
        section[name]=group
        local x=14+(j-1)*width
        local single=#group[3]==1
        local item=button(body,"Tab"..name,x,0,width-3,35,names[name] or name,dark)
        item.TextSize=single and 18 or 13
        if single then item.TextXAlignment=Enum.TextXAlignment.Left item.BackgroundTransparency=1 end
        tabs[name]=item
        put(name,box(body,"Active"..name,x,38,single and 32 or width-3,2,mint))
        item.MouseButton1Click:Connect(function() tab(name) end)
      end
    end
    box(sidebar,"Rule",16,349,111,1,rail)
    label(sidebar,"Shortcut",16,364,118,22,"F8    Start / pause",12,muted)
    label(sidebar,"Visibility",16,390,118,22,"HOME  Hide",12,muted)
    label(body,"Insights",378,0,210,35,"Encounter",17,ink,bold)
    box(body,"InsightRule",378,39,222,1,rail)
  end
  return tab
  end)()
  do
    local function add(v) return put("Store",v) end
    line("Store",52,"Orb Store","Pick an orb to visit its shop. Max fills to 199 within your balance. Purchases require confirmation.")
    local name=add(button(body,"StoreOrb",14,122,340,38,"Open Buy",rail))
    name.TextColor3=mint
    local price=add(label(body,"StorePrice",14,166,340,26,"",14,ink))
    local qty=add(box(body,"StoreAmount",14,201,164,38,card,nil,"TextBox"))
    qty.Text="1" qty.PlaceholderText="Quantity" qty.TextSize=16 qty.TextColor3=ink qty.Font=bold
    local max=add(button(body,"StoreMax",186,201,168,38,"Max",rail))
    local total=add(label(body,"StoreTotal",14,249,340,25,"",15,ink,bold))
    local buy=add(button(body,"StoreBuy",14,283,340,42,"Review order",rail))
    local note=add(label(body,"StoreNote",14,332,340,49,"",13,muted))
    note.TextWrapped=true
    local chosen,review,working,shop
    local function number(sig)
      local n=0
      if not sig or sig=="" then return end
      for part in sig:gmatch("[^,]+") do
        local x=tonumber(part:match("^(%d+):67$"))
        if not x then return end
        local d=x==335 and 0 or x==348 and 1 or (x-331)/13
        if d<0 or d>9 or d%1~=0 then return end
        n=n*10+d
      end
      return n
    end
    function control.storeOrder(balance,unit,raw,stock)
      if not balance or not unit or unit<=0 or not stock or stock<0 or stock>199 then return 0 end
      local limit=math.min(199-stock,math.floor(balance/unit))
      local n=raw:match("^%d+$") and tonumber(raw)
      if n and n>=1 and n<=limit then return limit,n*unit end
      return limit
    end
    function control.storeConfirm(panel,id,count,cost)
      if not visible(panel) or not control.orbAllowed(id) then return end
      local text=panel:FindFirstChild("Texto")
      if not visible(text) then return end
      local sig=letters(text)
      if not sig:match(",309:94$") then return end
      local tokens={}
      for token in sig:sub(1,-8):gmatch("[^,]+") do
        local ch=number(token) or battleName(token)
        if not ch then return end
        table.insert(tokens,tostring(ch))
      end
      local expected="buy"..Data.Items[id].name:lower():gsub(" ","").."x"..count.."for"..cost.."coins"
      if table.concat(tokens)~=expected then return end
      for _,b in ipairs(panel:GetChildren()) do
        if b:IsA("GuiButton") and ready(b) and letters(b)=="14:67,257:67,309:67" then return b end
      end
    end
    local function read()
      local c=getCanvas()
      local m=c and c:FindFirstChild("Menu")
      local s=m and m:FindFirstChild("Loja")
      if not visible(s) then return end
      local dt=s:FindFirstChild("Detalhe")
      local list=s:FindFirstChild("Lista",true)
      if not visible(dt) or not visible(list) then return end
      local ok=dt:FindFirstChild("Botao",true)
      if not ready(ok) or letters(ok)~="14:67,257:67,309:67" then return end
      local r={shop=s,dt=dt,list=list,button=ok,ids={},rows={}}
      for _,v in ipairs(dt:GetDescendants()) do
        if visible(v) then
          if v.Name=="Miolo" then
            local sig=letters(v)
            local group=v.Parent.Parent.Name
            local stock=sig:match("^65:0,316:0,386:0,285:0,440:0,520:0,(.+)$")
            if stock then r.stock=decodeHP(stock..",550:0,215:0,277:0,277:0")
            elseif group=="Valor" then r.coins=number(sig)
            elseif group=="inset" then r.n=number(sig:match("^88:94,(.+)$"))
            elseif group=="Frame" and number(sig) then
              if not r.totalY or v.AbsolutePosition.Y>r.totalY then r.total=number(sig) r.totalY=v.AbsolutePosition.Y end
            end
          elseif v.Name:match("^item_") then r.selected=v.Name:sub(6) end
        end
      end
      for _,b in ipairs(list:GetChildren()) do
        local id=b.Name:match("^Item_(.+)$")
        if id and visible(b) and control.orbAllowed(id) and b:FindFirstChild("item_"..id,true) then
          for _,v in ipairs(b:GetDescendants()) do
            if v.Name=="Miolo" and number(letters(v)) then
              r.rows[id]={b=b,unit=number(letters(v))}
              table.insert(r.ids,id) break
            end
          end
        end
      end
      table.sort(r.ids)
      if r.coins and #r.ids>0 then return r end
    end
    local vendors={
      orbe={"shop_glicinias","shop_ondas","shop_sabaody","shop_gyojin","musu_kiyashi"},
      orbe_ninja={"shop_glicinias","musu_kiyashi"},orbe_glicinia={"shop_glicinias"},
      orbe_haki={"shop_glicinias","shop_ondas","shop_sabaody","musu_kiyashi"},
      orbe_marinha={"shop_sabaody"},orbe_paciencia={"shop_sabaody","musu_kiyashi"},
      orbe_relampago={"musu_kiyashi","shop_gyojin"}
    }
    local titles={shop_glicinias="Wisteria",shop_ondas="Wave Village",shop_sabaody="Sabaody",shop_gyojin="Fish-Man Island",musu_kiyashi="Kiyashi Mall"}
    function control.leaveShop(token)
      if not alive or token~=epoch or GuiService.MenuIsOpen or control.purchaseHold then return end
        if read() then
          if not UIS:GetFocusedTextBox() and not visible(getCanvas().Dialog:FindFirstChild("Confirmar")) then
            VIM:SendKeyEvent(true,Enum.KeyCode.X,false,game) task.wait(.07) VIM:SendKeyEvent(false,Enum.KeyCode.X,false,game) task.wait(.5)
            for i=1,20 do
              if not alive or epoch~=token or UIS:GetFocusedTextBox() or control.purchaseHold then break end
              local d=getCanvas().Dialog
              local dia=d:FindFirstChild("Dialogo")
              local box=dia and dia:FindFirstChild("Caixa")
              if visible(d:FindFirstChild("Confirmar")) or visible(d:FindFirstChild("Escolha")) or not visible(box) then break end
              if visible(box:FindFirstChild("Seta",true)) then
                VIM:SendKeyEvent(true,Enum.KeyCode.Z,false,game) task.wait(.06) VIM:SendKeyEvent(false,Enum.KeyCode.Z,false,game)
              end
              task.wait(.18)
            end
          end
        end
    end
    local exit=add(button(body,"LeaveShop",238,49,116,27,"Close shop",rail))
    exit.TextSize=12
    exit.MouseButton1Click:Connect(function()
      if working or enabled or not read() then return end
      working=true review=nil
      control.leaveShop(epoch)
      working=false control.paintStore()
    end)
    local function visit(id)
      if not control.orbAllowed(id) or not vendors[id] or working then return end
      if control.rift or control.farm or control.hunt or control.travel or control.capture or questOn or control.sorting or matchup.history.active then
        show("Stop the current activity before shopping") return
      end
      local ok,list=pcall(control.zoneList)
      local nearest
      if ok then
        for _,row in ipairs(list) do
          if row.n and table.find(vendors[id],row.id) and (not nearest or row.n<nearest.n) then nearest=row end
        end
      end
      if not nearest then show("No mapped route to an orb vendor") return end
      local token=epoch
      working=true
      task.spawn(function()
        control.leaveShop(token)
        working=false
        if not alive or token~=epoch or id~=chosen or control.travel or chestBlocked() then show("Close game menus before travel") return end
        control.startTravel({id=nearest.id,n=nearest.n,title=titles[nearest.id],vendor=id})
        if control.travel then control.travel.vendor=id end
      end)
    end
    function control.paintStore()
      if working then return end
      if prefs.page~="Store" then review=nil return end
      local r=read()
      if not chosen and r then chosen=r.rows[r.selected] and r.selected or r.ids[1] end
      if not r or not r.rows[chosen] then
        shop=nil review=nil max.Text="Max" total.Text=""
        name.Text=chosen and (Data.Items[chosen].name.."   v") or "Choose orb   v"
        local route=chosen and vendors[chosen]
        local trip=control.travel and control.travel.vendor
        price.Text=trip and ("Travel to "..control.travel.title) or route and ("Vendor  /  "..titles[route[1]]) or ""
        buy.Text=trip and "Cancel trip" or route and "Walk to vendor" or "Choose orb"
        note.Text=trip and "Walking to the counter. No automatic purchases." or not chosen and "Select an orb to see available vendors." or not route and "No verified coin vendor. Available if stocked by an open shop." or "Open the vendor to check current price and stock."
        return
      end
      if shop~=r.shop then shop=r.shop review=nil note.Text="" end
      local unit=r.rows[chosen].unit
      local limit,cost=control.storeOrder(r.coins,unit,qty.Text,r.selected==chosen and r.stock)
      name.Text=Data.Items[chosen].name.."   v"
      price.Text=unit.." each   /   "..r.coins.." coins   /   "..(r.selected==chosen and r.stock or "?").."/199"
      if r.selected~=chosen or not r.stock then
        review=nil max.Text="Max" buy.Text="Load stock" total.Text="Select an orb to read stock"
        return r
      end
      max.Text="Max  "..limit
      total.Text=cost and ("Total   "..cost.." coins") or (r.stock==199 and "Bag full  /  199 of 199" or "Choose a valid quantity")
      if review and (review.stock~=r.stock or review.cost~=cost or review.coins~=r.coins or review.id~=chosen or os.clock()>review.untilTime) then review=nil end
      buy.Text=review and ("Confirm buy   "..qty.Text.." x "..Data.Items[chosen].name) or "Review order"
      return r,limit,cost
    end
    local function selectOrb(id,fill)
      local r=read()
      if working or enabled or not r or visible(getCanvas().Dialog:FindFirstChild("Confirmar")) or not r.rows[id] or control.sorting then note.Text="Pause and open Buy first." return end
      local token=epoch
      chosen=id review=nil working=true
      task.spawn(function()
        task.wait(.3)
        local was=frame.Visible frame.Visible=false
        local ok=pcall(function()
          if r.selected~=id then
            local b=r.rows[id].b
            local y=b.AbsolutePosition.Y-r.list.AbsolutePosition.Y
            r.list.CanvasPosition=Vector2.new(0,math.max(0,r.list.CanvasPosition.Y+y-5))
            task.wait(.24)
            local xy=b.AbsolutePosition+b.AbsoluteSize*.5
            local pos=xy+GuiService:GetGuiInset()
            VIM:SendMouseMoveEvent(pos.X,pos.Y,game) task.wait(.06)
            local a=read()
            assert(alive and epoch==token and not enabled and not control.purchaseHold and a and a.shop==r.shop and a.rows[id].b==b and a.selected~=id)
            assert(ready(b) and control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear")
            VIM:SendMouseButtonEvent(pos.X,pos.Y,0,true,game,0)
            task.wait(.06) VIM:SendMouseButtonEvent(pos.X,pos.Y,0,false,game,0) task.wait(.35)
          end
          local a=read()
          assert(a and a.selected==id and a.stock)
          if fill then qty.Text=tostring((control.storeOrder(a.coins,a.rows[id].unit,"",a.stock))) end
        end)
        working=false
        if alive then frame.Visible=was note.Text=ok and "" or "Could not verify stock. Check shop." control.paintStore() end
      end)
    end
    name.MouseButton1Click:Connect(function()
      if working or (control.travel and control.travel.vendor) then return end
      review=nil
      local choices={}
      local r=read()
      for id,item in pairs(Data.Items) do
        if control.orbAllowed(id) then
          local here=r and r.rows[id]
          local where=here and (here.unit.." coins here") or vendors[id] and (titles[vendors[id][1]]) or "Vendor unknown"
          table.insert(choices,{item.name.."  /  "..where,id,id==chosen})
        end
      end
      table.sort(choices,function(a,b) return a[1]<b[1] end)
      dropdown(name,choices,function(id)
        chosen=id review=nil qty.Text="1"
        local current=read()
        if current and current.rows[id] then selectOrb(id,false) else visit(id) end
        control.paintStore()
      end)
    end)
    max.MouseButton1Click:Connect(function()
      local r,limit=control.paintStore()
      if not r then return end
      if not limit then selectOrb(chosen,true) return end
      qty.Text=tostring(limit) review=nil control.paintStore()
    end)
    buy.MouseButton1Click:Connect(function()
      if working then return end
      if control.travel and control.travel.vendor then enable(false) return end
      local r,limit,cost=control.paintStore()
      if not r then visit(chosen) return end
      if r and not limit then selectOrb(chosen,false) return end
      if not r or not cost or working then return end
      if enabled or control.sorting then note.Text="Pause automation first." return end
      if visible(getCanvas().Dialog:FindFirstChild("Confirmar")) then note.Text="Finish the open confirmation first." return end
      if not review then
        review={stock=r.stock,coins=r.coins,id=chosen,cost=cost,untilTime=os.clock()+15}
        note.Text="Check the total. Confirm within 15 seconds to spend coins."
        control.paintStore() return
      end
      local id,amount,unit,token=chosen,tonumber(qty.Text),r.rows[chosen].unit,epoch
      review=nil working=true
      local spent,stock,batch=0,r.stock,math.min(99,amount)
      local function check()
        assert(alive and epoch==token and not enabled and not control.purchaseHold and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen)
        local a=read()
        assert(a and a.shop==r.shop and a.coins==r.coins-spent and a.stock==stock and a.selected==id and a.rows[id] and a.rows[id].unit==unit and control.orbAllowed(id))
        return a
      end
      local function tap(b,final)
        assert(ready(b) and (final=="confirm" or b:IsDescendantOf(r.shop)))
        local xy=b.AbsolutePosition+b.AbsoluteSize*.5
        local pos=xy+GuiService:GetGuiInset()
        VIM:SendMouseMoveEvent(pos.X,pos.Y,game)
        task.wait(.05)
        local a=check()
        assert(ready(b) and (b.AbsolutePosition+b.AbsoluteSize*.5-xy).Magnitude<1)
        assert(control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear")
        if final then
          assert(a.selected==id and a.n==batch and a.total==batch*unit)
          local confirm=getCanvas().Dialog:FindFirstChild("Confirmar")
          if final=="confirm" then
            assert(visible(confirm) and control.storeConfirm(confirm:FindFirstChild("Painel"),id,batch,batch*unit)==b)
          else assert(not visible(confirm) and b==a.button) end
        else
          assert(b==a.rows[id].b or (a.selected==id and (b.Name=="Mais" or b.Name=="Dez" or b.Name=="Menos")))
        end
        VIM:SendMouseButtonEvent(pos.X,pos.Y,0,true,game,0)
        task.wait(.06) VIM:SendMouseButtonEvent(pos.X,pos.Y,0,false,game,0) task.wait(.16)
      end
      task.spawn(function()
        task.wait(.3)
        local was=frame.Visible frame.Visible=false
        local ok,result=pcall(function()
          for i=1,350 do
            local a=check()
            assert(a.n and a.total==unit*a.n and stock+batch<=199)
            local diff=batch-a.n
            if diff==0 then
              tap(a.button,true)
              local verified,confirmed=false,false
              for j=1,28 do
                task.wait(.18)
                local confirm=getCanvas().Dialog:FindFirstChild("Confirmar")
                if visible(confirm) and not confirmed then
                  local b=control.storeConfirm(confirm:FindFirstChild("Painel"),id,batch,batch*unit)
                  if not b then return "Review shop prompt. Order does not match." end
                  confirmed=true tap(b,"confirm")
                end
                local after=read()
                if after and after.selected==id and after.coins==r.coins-spent-unit*batch and after.stock==stock+batch then
                  r.shop=after.shop verified=true break
                end
              end
              if not verified then return "Order sent once. Check confirmation and stock. No retry." end
              spent=spent+batch*unit stock=stock+batch
              if spent==cost then control.leaveShop(token) return "Purchase verified." end
              batch=math.min(99,amount-(stock-r.stock))
            else
              tap(a.dt:FindFirstChild(diff<0 and "Menos" or diff>=10 and "Dez" or "Mais",true))
              assert(check().n~=a.n)
            end
          end
          error("Quantity did not settle")
        end)
        working=false
        if alive then
          frame.Visible=was control.paintStore()
          note.Text=ok and result or "Store stopped. Check the shop and balance before retrying."
          log(name.Text.." x"..amount.." / "..note.Text)
        end
      end)
    end)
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
      local yield=matchup.evText(v.ev)
      if yield and not v.uncertain then sub.Text=sub.Text.."\nBase EVs   "..yield end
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
    home(label(body,"Features",8,52,160,18,"QUICK ACCESS",12,accent,Enum.Font.Code))
    for i,item in ipairs({
      {"Battle","Move learning and hero switching"},
      {"Explore","Travel, farm and follow quests"},
      {"Catch","Rare encounters and orb selection"},
      {"Activity","Battle logs and shared learning"}
    }) do
      local page=item[1]
      local y=78+(i-1)*40
      local link=home(button(body,"Open"..page,4,y,360,36,"",card))
      label(link,"NameLabel",12,0,75,36,page,13,ink,bold)
      label(link,"Summary",87,0,248,36,item[2],12,muted)
      label(link,"Go",336,0,20,39,">",16,mint,Enum.Font.Code,Enum.TextXAlignment.Center)

      link.MouseButton1Click:Connect(function() tab(page) end)
    end
    local notes={
      {"8.2.23","Battle and travel","Improved move accuracy, PP use and learning. Choose a raid hero, recover farm routes and follow new Fish-Man Island paths."},
      {"8.2.22","Trials and tide puzzle","Retry missed walking inputs on the way to Goto and follow the dojo currents."},
      {"8.2.21","Grove 46","Auto Quest watches the Pacifista and crosses the causeway while he faces away."},
      {"8.2.20","Accurate finishers","Compare hit chances across moves that can finish safely. Keep priority when the existing attack already covers the remaining HP."},
      {"8.2.19","Finishing hits and Trials","Check damage margins before using weaker finishers. Retry stalled text and approach Goto from alternate directions."},
      {"8.2.18","Proven counters","Prefer safe one-hit matchups learned from full-health opponents. Repeated trial order helps identify incoming forms."},
      {"8.2.17","Trial matchups","Use recorded damage, matchup outcomes and repeated opponent order to choose reserves. Account for dodge chances when finishing."},
      {"8.2.16","Trials return to Goto","Select a rank. Check return status after wins and losses. Share the dated log if movement stalls."},
      {"8.2.15","Shared walking routes","Walk with the script loaded, even while paused. Share the dated JSONL file. Added single catch, farm input and PP recovery changes."},
      {"8.2.14","AFK Trials","Choose a trial under Combat. Repeat from Goto at Mizunoto rank and track knockouts. Sanemi tested live."},
      {"8.2.13","Trials and story progress","Compare live reserves and predict rising enemy levels in Trials. Improved quest movement and dialogue."},
      {"8.2.12","Farm PP and story routes","Move spent attackers back and return from the Center. Follow the north forest gate to Konoha."},
      {"8.2.11","New sidebar and farm areas","Explore now lists wild areas by level. Pick a destination and press F6 to travel and farm, or keep Current grass."},
      {"8.2.10","Background travel and Box IVs","Walk with Roblox unfocused. Route 03 crossing, portrait matching, Summary checks and IV ranking improved."},
      {"8.2.9","Area targets and controls","Dex shows map and target. Center travel, Box fixes, PP savings and preview types and EVs for #202-227."},
      {"8.2.8","Dex travel and diagnostics","Dex avoids crafting loops and tries Shunpo in Dangai. Share the dated -dex.jsonl file from your battle folder."},
      {"8.2.7","Dex routing and logs","Dex checks blocked crossings. Catch results include orb, HP and attempt number. History skips map snapshots on startup."},
      {"8.2.6","Dex and travel","Dex adds five wiki leads. Garganta travel selects Urahara's camp on the camp route."},
      {"8.2.5","Orb fallback","Auto Catch rechecks the bag and reuses suitable orbs when Patience runs out. Supreme remains excluded."},
      {"8.2.4","Quest gates","Dex skips repeated locked exits and retries cave paths past cleared story events."},
      {"8.2.3","Dex and battle fixes","Auto Catch includes owned rares. Dex retries stalled lanes and can use 5,000-coin Centers. Intel shows EVs. Battle saves scarce PP."},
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
    control.travelDetail=put("Explore",label(body,"TravelDetail",16,91,336,24,"Choose a destination or farm where you stand.",13,muted))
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
          local state=not row.n and "No verified path" or row.n==0 and (usable and "Walk to portal" or "Here") or row.n..(row.n==1 and " hop" or " hops")
          if row.via then state=state.." via Center (5,000)" end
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
      local ok,data,name=pcall(control.zoneList,true)
      if not ok or #data==0 then control.travelDetail.Text=name or "Open in the overworld" return end
      list=data location.Text="From "..name search.Text="" filter() panel.Visible=true
    end)
  end
  control.mountTravel() control.mountTravel=nil
  put("Explore",control.farmButton,14,166,340,47)
  control.leadButton=put("Explore",button(body,"AutoLead",14,218,340,36,"Auto Lead: Off",rail))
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
  do
    local pick=put("Explore",button(body,"FarmArea",14,120,340,39,"Farm area: Current grass  v",rail))
    pick.TextSize=14 pick.TextWrapped=true
    pick.MouseButton1Click:Connect(function()
      if control.farm or (control.travel and control.travel.farmSpot) then show("Stop Auto Farm to change areas") return end
      local rows={{"Current grass / no travel",false,not control.farmPick}}
      local ok,areas=pcall(control.farmAreas)
      if not ok then show("Area list unavailable. Try in overworld.") end
      for _,v in ipairs(ok and areas or {}) do
        local level=v.high and ("Lv "..v.low.."-"..v.high.."   ") or ""
        local suffix=v.via and " / 5,000 coins" or v.n==0 and " / Here" or ""
        table.insert(rows,{level..v.label..suffix,v,control.farmPick and control.farmPick.key==v.key})
      end
      dropdown(pick,rows,function(v)
        control.farmPick=v or nil
        pick.Text="Farm area: "..(v and v.label or "Current grass").."  v"
        control.travelDetail.Text=v and ("F6 to travel and farm"..(v.via and " / 5,000 coins" or "")) or "Stand in grass and press F6"
      end)
    end)
  end
  put("Explore",questButton,14,259,340,36)
  put("Explore",chestBtn,14,300,340,36)
  control.evButton=put("Explore",button(body,"EVBroly",14,341,340,42,"Broly EV training: Off",rail))
  control.evLabel=put("Explore",label(body,"EVStatus",133,341,170,42,"Fight all encounters with Broly in slot 1",13,muted))
  control.evLabel.TextWrapped=true control.evLabel.TextSize=11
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
    local hero=put("Raids",button(body,"RaidHero",14,256,340,30,"",rail))
    hero.MouseButton1Click:Connect(function()
      if control.rift or control.readingRoster then return end
      local function choose()
        local rows={}
        for _,v in ipairs(control.raidRoster or {}) do
          rows[#rows+1]={v.slot.."   "..v.name.."   Lv "..v.level.."   /   "..v.cap.." HP",v,control.raidPick and v.key==control.raidPick.key}
        end
        if #rows==0 then show("Open Menu > Team to read raid heroes") return end
        dropdown(hero,rows,function(v) control.raidPick=v control.paintRaidPage() end)
      end
      local c=getCanvas()
      local m=c and c:FindFirstChild("Menu")
      if not m or enabled or visible(m:FindFirstChild("Equipe")) or visible(m:FindFirstChild("RaidScreen")) then choose() return end
      control.readingRoster=true
      task.spawn(function()
        pcall(function()
          local touch=c:FindFirstChild("Touch")
          local open=touch and touch:FindFirstChild("Toque")
          if not open or chestBlocked() or not control.buttonAction(open:FindFirstChild("Menu")) then return end
          task.wait(.35)
          local start=m:FindFirstChild("MenuStart")
          if not visible(start) or not control.buttonAction(start:FindFirstChild("Op_party",true)) then return end
          task.wait(.6)
          local e=m:FindFirstChild("Equipe")
          if visible(e) then
            if control.scanRoster then control.scanRoster(e) end
            control.buttonAction(e:FindFirstChild("Fechar",true))
            task.wait(.3)
            local root=m:FindFirstChild("MenuStart")
            if visible(root) then control.buttonAction(root:FindFirstChild("Op_close",true)) end
          end
        end)
        control.readingRoster=nil
        if alive and prefs.page=="Raids" then choose() end
      end)
    end)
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
      hero.Text="Hero   /   "..(control.raidPick and (control.raidPick.name.."  Lv "..control.raidPick.level) or "Select from team").."      v"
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
      if not control.raidPick then show("Select a raid hero first") return end
      control.startRaidTrip()
    end)
  end
  line("Catch",56,"Shiny & Alpha encounters","Auto Catch uses orbs only, even for owned rares and encounters during travel.")
  local auto=put("Catch",button(body,"CatchMode",14,130,148,44,"",rail))
  put("Catch",control.rareButton,174,130,180,44)
  local heading=put("Catch",label(body,"Selected",16,186,336,22,"",14,ink,bold))
  local grid=put("Catch",button(body,"OrbList",14,216,340,42,"Choose orb  v",rail))
  grid.MouseButton1Click:Connect(function()
    local rows={}
    for _,id in ipairs(prefs.orbs) do
      if control.orbAllowed(id) then table.insert(rows,{Data.Items[id].name,id,id==prefs.orb}) end
    end
    dropdown(grid,rows,function(id)
      if control.orbAllowed(id) then prefs.orb=id control.paintCatch() log("Capture orb: "..Data.Items[id].name) end
    end)
  end)
  local note=put("Catch",label(body,"CatchNote",16,307,336,36,"Open Bag > Orbs to refresh. Supreme Orbs are always excluded.",12,muted))
  note.TextWrapped=true
  local once=put("Catch",button(body,"CatchOnce",14,264,340,38,"Catch this wild opponent",mint))
  once.TextColor3=dark
  once.MouseButton1Click:Connect(function() control.catchOnce() end)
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
    info.Size=UDim2.fromOffset(336,202)
    info.Visible=unique.Visible and u.active
    info.Text="One of each species\n\nFirst throw: Lightning Orb\nLow levels: Academy Orb\nWater: Marine  /  Caves: Moon\nThen Haki and Patience\n\n"..(prefs.autoCatch and "Auto Catch includes owned Alphas, Shinies and Shiny Alphas, even during travel." or "Owned rares pause for review. Enable Auto Catch before hunting to catch them.")
    unique.Text="Collect missing: "..(u.active and "On" or "Off").."  /  "..(u.ready and (u.count.." caught species") or (u.scanned.."/"..(u.total or "?").." Dex entries"))
    unique.TextColor3=u.active and mint or ink
    if not u.ready then note.Text="Sync first: Menu > Dex > Entries > Caught. View every page."
    elseif u.active then note.Text="Out of Patience? Reuses matching orbs, then Haki, Ninja and other stock. Never Supreme." end
  end
  unique.MouseButton1Click:Connect(function()
    if control.capture then show("Finish this encounter first") return end
    if not u.active and not u.ready then show("Open Dex > Entries > Caught") return end
    if control.hunt then show("Stop the collection trip in Dex first") return end
    u.active=not u.active pending=nil
    control.paintCatch()
    log("Collect missing: "..(u.active and "On" or "Off"))
  end)
  function control.paintCatch()
    note.Text=(not prefs.autoCatch and not prefs.stopRare) and "Both off. Normal attacks can KO Alphas, Shinies and Shiny Alphas." or "Open Bag > Orbs to refresh. Supreme Orbs are always excluded."
    note.TextColor3=(not prefs.autoCatch and not prefs.stopRare) and rgb(255,178,115) or muted
    paintUnique()
    auto.Text=prefs.autoCatch and "Auto Catch: On" or "Auto Catch: Off"
    auto.BackgroundColor3=prefs.autoCatch and mint or rail
    auto.TextColor3=prefs.autoCatch and dark or ink
    if not prefs.autoCatch then control.rareButton.Text="Pause on rare: "..(prefs.stopRare and "On" or "Off") end
    control.rareButton.TextColor3=not prefs.autoCatch and prefs.stopRare and mint or muted
    heading.Text="Preferred orb after situational throws"
    grid.Text=(control.orbAllowed(prefs.orb) and Data.Items[prefs.orb].name or "Choose orb").."   v"
  end
  auto.MouseButton1Click:Connect(function()
    control.rareMode(not prefs.autoCatch,false)
  end)
  ;(function()
    local summary=put("Dex",label(body,"DexSummary",14,52,340,26,"",16,ink,bold))
    local tip=put("Dex",label(body,"DexTip",14,80,340,44,"",13,muted))
    tip.TextWrapped=true
    local here=put("Dex",label(body,"CurrentZone",14,124,225,36,"",14,mint,bold))
    here.TextWrapped=true
    local scope=put("Dex",button(body,"DexScope",242,126,112,31,"All missing",rail))
    scope.TextSize=12
    local heading=put("Dex",label(body,"LocalCount",14,162,340,22,"",13,muted))
    local slots={}
    local perPage=4
    local localOnly,zone,title,shown=true,nil,nil,0
    for i=1,perPage do
      local y=185+(i-1)*30
      slots[i]={put("Dex",label(body,"Missing"..i,14,y,146,28,"",13,ink,bold)),
        put("Dex",label(body,"Spot"..i,162,y,192,28,"",12,accent))}
    end
    local prev=put("Dex",button(body,"DexPrev",14,308,64,30,"Prev",rail))
    local page=put("Dex",label(body,"DexPage",90,308,180,30,"",13,muted))
    local nextPage=put("Dex",button(body,"DexNext",290,308,64,30,"Next",rail))
    local areaButton=put("Dex",button(body,"AreaSelect",14,346,141,36,"Choose area",rail))
    local hunt=put("Dex",button(body,"Hunt",162,346,192,36,"",rail))
    local batch=put("Dex",button(body,"Batch",222,51,132,29,"Missing only",rail))
    batch.TextSize=12
    batch.MouseButton1Click:Connect(function()
      if control.hunt then return end
      local rows={{"Missing only","missing",not control.targetPick and not control.batchLimit}}
      local ids={}
      for id in pairs(control.areaPick.weights) do table.insert(ids,id) end
      table.sort(ids)
      for _,id in ipairs(ids) do table.insert(rows,{"IV hunt  /  "..Data.Species[id].name,id,control.targetPick==id}) end
      for _,n in ipairs({1,5,10,15,20,22,25,30}) do table.insert(rows,{"Catch any  /  "..n,n,control.batchLimit==n}) end
      dropdown(batch,rows,function(v)
        if control.hunt then return end
        control.targetPick=type(v)=="string" and v~="missing" and v or nil
        control.batchLimit=type(v)=="number" and v or nil
        control.refreshDex(false)
      end)
    end)
    local start=1
    local list,best={},nil
    local areas={}
    function control.tickDex()
      if prefs.page~="Dex" then return end
      local ok,k,label=pcall(control.currentDexMap)
      if ok and (zone~=k or title~=label) then control.refreshDex(zone~=k and k~=nil) end
    end
    scope.MouseButton1Click:Connect(function()
      localOnly=not localOnly start=1 control.refreshDex(false)
    end)
    function control.refreshDex(rebuild)
      if prefs.page~="Dex" then return end
      local okMap,k,name=pcall(control.currentDexMap)
      if not okMap then k=nil name=nil end
      if localOnly and k~=zone then start=1 end
      zone,title=k,name
      local u=control.collection
      if rebuild then
        local ok,z,l=pcall(control.huntData)
        best=ok and z or nil list=ok and l or {}
        control.dexError=not ok
        areas={}
        for _,row in ipairs(control.huntCache and control.huntCache.zones or {}) do table.insert(areas,row) end
        table.sort(areas,function(a,b)
          if a.n~=b.n then return (a.n or math.huge)<(b.n or math.huge) end
          return a.title..a.area<b.title..b.area
        end)
      end
      batch.Visible=control.areaPick~=nil
      batch.TextScaled=true
      batch.Text=control.targetPick and ("IV: "..control.targetPick) or control.batch and ("Caught "..#control.batch.catches.."/"..control.batch.limit) or control.batchLimit and ("All x"..control.batchLimit) or "Missing only"
      batch.Text=batch.Text.."  v"
      summary.TextSize=batch.Visible and 13 or 16
      summary.Size=UDim2.fromOffset(batch.Visible and 205 or 340,26)
      local nearby,total=control.dexHere(control.huntCache,u.owned,zone)
      local items=localOnly and nearby or list
      local size=u.ready and #items or 0
      shown=size
      if start>size then start=1 end
      here.Text=title and ("Here  /  "..title) or "Locating current area..."
      scope.Text=localOnly and "All missing" or "This area"
      heading.Text=not u.ready and "Sync Caught to see what is missing." or
        not localOnly and "Missing across all areas" or
        not zone and "Waiting for map" or not control.huntCache and "Waiting for encounter data" or
        total==0 and "No known wild encounters here" or
        size==0 and ("All "..total.." known species caught here") or
        ("Still to catch here   /   "..size.." of "..total)
      summary.Text=u.ready and (u.count.." caught   /   "..#list.." missing") or ("Caught entries "..u.scanned.." / "..(u.total or "?"))
      local pick=control.hunt or control.areaPick
      tip.Text=
        not u.ready and "Select Hunt to sync your Caught pages automatically." or
        control.dexError and "Map data unavailable. Reopen Dex to retry." or pick and
        ((control.hunt and "Hunting " or "Selected ")..pick.title..(pick.area~="0" and " / "..pick.area or "").."\n"..control.huntLabel(pick,u.owned,control.targetPick)) or
        best and ("Best area: "..best.title.."  /  "..math.floor(best.chance*100+.5).."% missing by weight") or "No reachable wild targets."
      if control.targetPick and not control.hunt then tip.Text="Keep all. Check at Center after each catch until 6/6." end
      if control.hunt and control.batchLimit and not control.targetPick then tip.Text="Hunting "..control.hunt.title.."\nAll species, including duplicates"
      elseif control.batchLimit and batch.Visible then tip.Text="Includes duplicates. Verify free Box slots first. Stops after "..control.batchLimit.." catches." end
      for i,pair in ipairs(slots) do
        pair[1].Visible=true pair[2].Visible=true
        local item=u.ready and items[start+i-1]
        local spot=item and item.spot
        pair[1].Text=item and item.name or ""
        pair[2].Text=item and item.localNote or spot and (spot.title..(spot.area~="0" and " "..spot.area or "")..(spot.n and ("  "..(spot.method or string.format("%.1f%%",spot.rate*100))) or "  /  No route")) or item and (item.source or item.sighting and (item.sighting.." / No lane") or "Source unverified") or ""
        if Enum.TextTruncate then pair[1].TextTruncate=Enum.TextTruncate.AtEnd pair[2].TextTruncate=Enum.TextTruncate.AtEnd end
      end
      page.Text=size>0 and ("Page "..math.ceil(start/perPage).." of "..math.ceil(size/perPage)) or ""
      areaButton.Text=control.areaPick and "Change area  v" or "Choose area  v"
      hunt.Text=control.hunt and "Stop hunt" or control.areaPick and "Hunt this area" or "Auto hunt missing"
      hunt.TextColor3=control.hunt and ink or mint
    end
    areaButton.MouseButton1Click:Connect(function()
      if control.hunt then show("Stop the hunt first") return end
      local rows={{"Auto select",false,not control.areaPick}}
      for _,z in ipairs(areas) do
        if z.n then table.insert(rows,{z.title.." / "..z.area..(z.high and ("  Lv "..z.low.."-"..z.high) or "").."  ("..z.n.." hops)",z,control.areaPick==z}) end
      end
      dropdown(areaButton,rows,function(z)
        if control.hunt then return end
        control.areaPick=z or nil control.targetPick=nil control.batchLimit=nil
        start=1 control.refreshDex(true)
      end)
    end)
    prev.MouseButton1Click:Connect(function() start=math.max(1,start-perPage) control.refreshDex(false) end)
    nextPage.MouseButton1Click:Connect(function() if start+perPage<=shown then start=start+perPage end control.refreshDex(false) end)
    hunt.MouseButton1Click:Connect(function()
      if control.hunt then
        if control.travel then control.stopTravel() end
        if control.farm then control.setFarm(false) end
        control.stopHunt() enable(false)
      else control.beginHunt(false) end
    end)
  end)()
  do
    put("Stats",label(body,"RatesHeading",14,52,340,26,"Raid session",17,ink,bold))
    local rates=put("Stats",label(body,"Rates",14,82,340,54,"",13,mint))
    rates.TextWrapped=true
    local scroll=put("Stats",box(body,"Drops",14,144,340,142,card,nil,"ScrollingFrame"))
    scroll.ScrollBarThickness=4
    local drops=label(scroll,"Loot",10,6,310,138,"",14,ink)
    drops.TextYAlignment=Enum.TextYAlignment.Top
    local watch=put("Stats",button(body,"Watchdog",14,298,170,38,"",rail))
    watch.TextSize=13
    local sort=put("Stats",button(body,"Organize",190,298,164,38,"Box Organize",rail))
    sort.TextColor3=mint
    sort.MouseButton1Click:Connect(function() control.requestOrganize() end)
    local scan=put("Stats",button(body,"ScanIV",190,342,164,38,"Check Box IVs",rail))
    scan.MouseButton1Click:Connect(function() control.requestOrganize(true) end)
    local save=put("Stats",label(body,"SettingsState",14,342,170,38,"",13,muted))
    save.TextWrapped=true
    function control.refreshStats()
      local counts,loot=control.rateText(os.clock())
      rates.Text=counts drops.Text=loot
      local _,n=loot:gsub("\n","")
      local h=math.max(138,22*(n+1))
      drops.Size=UDim2.fromOffset(310,h) scroll.CanvasSize=UDim2.fromOffset(0,h+12)
      watch.Text="AFK watchdog: "..(prefs.watchdog==false and "Off" or "On")
      watch.TextColor3=prefs.watchdog==false and ink or mint
      save.Text=(settings.error or "Settings saved locally")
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
  control.styleSwitches(body)
  for _,v in ipairs(frame:GetDescendants()) do
    if v:IsA("TextButton") or v:IsA("TextBox") or v==control.side or v.Name=="Storage" or v.Parent==header then control.bindHelp(v) end
  end
  control.helpBound=true
  tab("Home")
end

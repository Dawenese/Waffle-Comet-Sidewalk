if prefs.emergency==nil then prefs.emergency=true end
_G.AnimemonPreferences=prefs
prefs.keep=prefs.keep or {}
local enabled,alive,busy=false,true,false
local epoch,attempts,battles=0,0,0
local pending,lastState,wasBattle,offerKey
local rgb=Color3.fromRGB
local ink,muted,accent,mint=rgb(242,240,255),rgb(177,174,203),rgb(179,158,255),rgb(198,181,255)
local dark,card,rail=rgb(16,16,29),rgb(26,25,44),rgb(43,41,65)
local bold=Enum.Font.GothamBold
local gui=Instance.new("ScreenGui",PlayerGui)
gui.Name="AnimemonAutoBattle"
gui.ResetOnSpawn=false
gui.DisplayOrder=15
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
local function box(parent,name,x,y,w,h,color,r,kind)
  local o=Instance.new(kind or "Frame",parent)
  o.Name=name
  o.Position=UDim2.fromOffset(x,y)
  o.Size=UDim2.fromOffset(w,h)
  o.BorderSizePixel=0
  o.BackgroundColor3=color or dark
  o.BackgroundTransparency=color and 0 or 1
  if color and w>=16 and h>=16 and kind~="ScrollingFrame" then
    local corner=Instance.new("UICorner",o)
    corner.CornerRadius=UDim.new(0,r or (kind=="TextButton" and 7 or 10))
  end

  return o
end
local function label(p,name,x,y,w,h,text,size,c,font,align)
  local l=box(p,name,x,y,w,h,nil,nil,"TextLabel")
  l.Text=text
  l.Font=font or Enum.Font.GothamMedium
  l.TextSize=size
  l.TextColor3=c or ink
  l.TextXAlignment=align or Enum.TextXAlignment.Left
  l.TextTruncate=Enum.TextTruncate.AtEnd
  return l
end
local function button(p,name,x,y,w,h,text,c)
  local b=box(p,name,x,y,w,h,c,nil,"TextButton")
  b.Text=text
  b.TextSize=14
  b.TextColor3=ink
  b.Font=bold
  return b
end
local frame=box(gui,"Panel",0,0,400,536,dark)
frame.Active=true
frame.Draggable=false
local scale=Instance.new("UIScale",frame)
local border=Instance.new("UIStroke",frame)
border.Color=rgb(85,78,117)
border.Transparency=0
local header=box(frame,"Header",0,0,400,64,dark)
box(header,"Brand",22,29,4,14,mint)
box(header,"Brand",29,23,4,20,mint)
box(header,"Brand",36,17,4,26,mint)
label(header,"Title",54,9,210,26,"Auto Battle",20,ink,bold)
do
  local version="8.2.23"
  local subtitle=label(header,"Subtitle",54,34,158,18,"ANIMEMON    /    v"..version,12,muted,Enum.Font.Code)
  if header.SetAttribute then header:SetAttribute("Build",version) end
  local function checkVersion()
    if not alive then return end
    local ok,data=pcall(function()
      return game:HttpGet("https://raw.githubusercontent.com/Dawenese/Waffle-Comet-Sidewalk/main/version.txt",true)
    end)
    if not alive then return end
    if ok and type(data)=="string" and #data<40 then
      local latest=data:match("^(%d+%.%d+%.%d+)%s*$")
      if latest then
        local function number(v)
          local a,b,c=v:match("^(%d+)%.(%d+)%.(%d+)$")
          return tonumber(a)*1000000+tonumber(b)*1000+tonumber(c)
        end
        if number(latest)>number(version) then
          subtitle.Text="v"..version.."  /  Update v"..latest
          subtitle.TextColor3=mint
          return
        end
      end
    end
    task.delay(900,checkVersion)
  end
  if type(task.delay)=="function" and type(game.JobId)=="string" then task.delay(15,checkVersion) end
end
local fold=button(header,"Compact",307,14,34,34,"-",dark)
fold.TextSize=20
local hide=button(header,"Hide",349,14,34,34,"×",dark)
hide.TextSize=20
hide.MouseButton1Click:Connect(function() gui.Enabled=false end)
local strip=box(frame,"Control",0,64,400,74,card)
local dot=box(strip,"Light",0,0,3,74,muted)
Instance.new("UICorner",dot).CornerRadius=UDim.new(1,0)
local state=label(strip,"State",22,10,236,21,"Paused",15,ink,bold)
local status=label(strip,"Detail",22,30,241,36,"",12,muted)
status.TextWrapped=true
local toggle=button(strip,"Run",278,17,100,40,"Start",mint)
local body=box(frame,"Details",158,92,368,433)
box(body,"FooterRule",4,391,360,1,rail)
label(body,"Shortcuts",4,396,360,30,"F6   Auto Farm      /      F7   Auto Quest",12,muted,Enum.Font.Code,Enum.TextXAlignment.Center)
local row=box(body,"Learning",14,0,340,52,card,10)
label(row,"Heading",14,5,192,21,"Move learning",14,ink,bold)
label(row,"Hint",14,25,202,19,"Choose new abilities",12,muted)
local mode=button(row,"Mode",222,9,105,34,"",rail)
mode.TextColor3=mint
local function showMode()
  mode.Text=prefs.assist and "Auto" or "Manual"
  mode.TextColor3=prefs.assist and mint or ink
end
showMode()
local function counter(x,name)
  label(body,name,x,63,104,22,name,12,muted)
  return label(body,name.."Count",x+92,62,54,24,"0",17,ink,bold,Enum.TextXAlignment.Right)
end
local screens=counter(22,"Battle screens")
local clickCount=counter(198,"Click attempts")
box(body,"Divider",183,64,1,20,rail)
box(body,"Rule",16,95,336,1,rail)
label(body,"Activity",20,100,176,28,"Activity",14,ink,bold)
local clear=button(body,"Clear",291,101,58,25,"Clear",nil)
clear.TextColor3=accent
local logsFrame=box(body,"History",15,132,338,126,rgb(10,15,19),9,"ScrollingFrame")
logsFrame.CanvasSize=UDim2.fromOffset(0,0)
logsFrame.AutomaticCanvasSize=Enum.AutomaticSize.Y
logsFrame.ScrollBarThickness=3
logsFrame.ScrollBarImageColor3=accent
local layout=Instance.new("UIListLayout",logsFrame)
layout.SortOrder=Enum.SortOrder.LayoutOrder
layout.Padding=UDim.new(0,3)
local compact=prefs.homeSeen and prefs.compact==true or false
prefs.homeSeen=true
local control={held={},build=header.GetAttribute and header:GetAttribute("Build") or nil}
function control.styleSwitches(root)
  local styles={
    Farm={"Auto Farm","F6   Walk back and forth in grass"},
    AutoLead={"Auto Lead"},Quest={"Auto Quest     F7"},Chest={"Auto Chest"},
    EVBroly={"Broly EVs"},Emergency={"Emergency switch"},TrainerSwitch={"Trainer switch"},
    Watchdog={"Watchdog"},Adaptive={"Learning"},CatchMode={"Auto catch"},RareStop={"Pause on rare"}
  }
  for _,b in ipairs(root:GetChildren()) do
    local style=styles[b.Name]
    if style and b:IsA("TextButton") then
      local w,h=b.Size.X.Offset,b.Size.Y.Offset
      b.TextTransparency=1
      b.BackgroundColor3=card
      local title=label(b,"SwitchName",11,0,w-59,style[2] and 25 or h,style[1],w<190 and 12 or 14,ink,Enum.Font.GothamMedium)
      local hint=style[2] and label(b,"Hint",11,22,w-68,20,style[2],12,muted)
      local track=box(b,"SwitchTrack",w-47,math.floor(h/2)-10,36,20,rail,10)
      local knob=box(track,"Knob",3,3,14,14,ink)
      Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)
      local function paint()
        local trip=b.Text:find("Cancel trip",1,true)
        local on=trip or b.Text:find(": On",1,true)
        track.BackgroundColor3=on and rgb(141,111,224) or rgb(70,68,95)
        knob.BackgroundColor3=on and ink or rgb(193,189,214)
        knob.Position=UDim2.fromOffset(on and 19 or 3,3)
        if hint then hint.Text=trip and "F6   Cancel travel" or style[2] end
        if b.Name=="TrainerSwitch" then title.Text=on and "Trainer switch    +25% or low HP" or "Trainer switch    Always stay" end
      end
      b:GetPropertyChangedSignal("Text"):Connect(paint)
      paint()
    end
  end
end
control.raidPanel=box(frame,"RaidSummary",0,138,400,108,dark)
control.raidPanel.Visible=false
toggle.TextColor3=dark
local function resize()
  control.raidPanel.Visible=compact and control.rift~=nil
  local extra=control.raidPanel.Visible and 108 or 0
  local h=(compact and 138 or 536)+extra
  body.Visible=not compact
  fold.Text=compact and "+" or "-"
  local width=compact and 400 or 774
  frame.Size=UDim2.fromOffset(width,h)
  header.Size=UDim2.fromOffset(width,64)
  strip.Position=compact and UDim2.fromOffset(0,64) or UDim2.fromOffset(207,9)
  strip.Size=UDim2.fromOffset(compact and 400 or 365,64)
  dot.Position=UDim2.fromOffset(12,14)
  dot.Size=UDim2.fromOffset(8,8)

  state.Position=UDim2.fromOffset(28,7)
  status.Position=UDim2.fromOffset(12,26)
  status.Size=UDim2.fromOffset(compact and 268 or 248,33)
  state.Size=UDim2.fromOffset(230,21)
  toggle.Position=UDim2.fromOffset(compact and 288 or 268,13)
  toggle.Size=UDim2.fromOffset(86,38)
  fold.Position=UDim2.fromOffset(width-93,22)
  hide.Position=UDim2.fromOffset(width-51,22)
  if control.side then
    control.side.Visible=not compact control.help.Visible=not compact
    control.zoom.Position=UDim2.fromOffset(width-185,22)
    control.zoom.Text=({"Medium","Large","Fit"})[prefs.zoom or 2]
    control.resetHelp()
  end
  local size=gui.AbsoluteSize
  local cap=({1.32,1.58,3})[prefs.zoom or 2]
  local s=math.min(cap,(size.X-18)/width,(size.Y-18)/h)
  if s<=0 then return end
  scale.Scale=s
  local pos=frame.Position
  local x=pos.X.Offset+pos.X.Scale*size.X
  local y=pos.Y.Offset+pos.Y.Scale*size.Y
  frame.Position=UDim2.fromOffset(math.clamp(x,8,size.X-width*s-8),math.clamp(y,8,size.Y-h*s-8))
end
frame.Position=UDim2.new(0,20,0.5,compact and -102 or -292)
resize()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
fold.MouseButton1Click:Connect(function()
  compact=not compact
  prefs.compact=compact
  resize()
end)
-- Keep opponent evidence beside the controls on every full-size page.
do
  local side=box(frame,"Encounter",536,142,222,292,card)
  control.side=side
  local function field(n,x,y,w,h,str,size,color,font)
    return label(side,n,x,y,w,h,str,size,color,font)
  end
  local phase=field("Phase",14,10,190,18,"ENEMY IVs",13,accent,bold)
  local name=field("Opponent",14,34,194,24,"No encounter yet",16,ink,bold)
  local detail=field("Details",14,60,194,21,"Waiting for an opponent",13,muted)
  local values={}
  for i,item in ipairs({{"hp","HP"},{"atk","Attack"},{"def","Defense"},{"spa","Sp. Atk"},{"spd","Sp. Def"},{"spe","Speed"}}) do
    local y=84+(i-1)*26
    local row=box(side,item[1],13,y,196,28,nil)
    label(row,"Stat",0,0,68,26,item[2],13,ink)
    local track=box(row,"Track",73,11,70,5,rail)
    local fill=box(track,"Value",0,0,0,5,mint)
    local n=label(row,"Number",144,0,52,26,"-- / 31",13,muted,Enum.Font.Code,Enum.TextXAlignment.Right)
    values[item[1]]={fill=fill,n=n}
  end
  box(side,"Rule",14,241,194,1,rail)
  local note=field("Reading",14,245,194,42,"IVs appear only when the game shows them.",12,muted)
  note.TextWrapped=true
  function control.showIV(r,last)
    control.ivDisplay=r
    phase.Text=r.mode=="box" and "BOX IVs" or last and "LAST ENEMY IVs" or "ENEMY IVs"
    name.Text=r.foe or "Unknown opponent"
    local rarity=r.shiny and r.alpha and "Shiny Alpha" or r.shiny and "Shiny" or r.alpha and "Alpha"
    detail.Text=(r.level and "Lv "..r.level or "Lv --").."   /   "..(rarity or (r.mode=="wild" and "Wild" or r.mode=="trainer" and "Trainer" or "Encounter"))
    detail.TextColor3=rarity and rgb(255,200,98) or muted
    for key,v in pairs(values) do
      local n=r.iv and r.iv[key]
      v.n.Text=(n and tostring(n) or "--").." / 31"
      v.n.TextColor3=n==31 and mint or n and ink or muted
      v.fill.Size=UDim2.fromOffset(n and math.floor(70*n/31+.5) or 0,5)
    end
    note.TextColor3=r.perfectIV and mint or muted
    note.Text=r.perfectIV and "Perfect IVs   /   6 of 6" or r.ivCount==0 and "No IVs visible. Dashes mean unknown, not zero." or r.ivCount<6 and (r.ivCount.." of 6 visible. Others unknown.") or (r.maxIVs.." of 6 at the maximum of 31.")
  end
  local help=box(frame,"Help",536,445,222,80,card)
  control.help=help
  local heading=label(help,"Title",14,7,196,19,"QUICK HELP",12,accent,bold)
  local desc=label(help,"Description",14,27,194,52,"",12,ink)
  desc.TextWrapped=true desc.TextYAlignment=Enum.TextYAlignment.Top
  local tips={
    Compact="Minimize to the status bar. Expand again to see IVs and controls.",
    Hide="Hide this panel without stopping. Press Home to bring it back.",
    Run="Start or pause automation. F8 also stops movement and cancels travel.",
    Zoom="Change the panel size. The largest setting fits your screen.",
    Mode="Auto evaluates new moves and replaces a move when useful. Manual leaves it to you.",
    Emergency="Switch if your hero risks a knockout or has poor attack options.",
    TrainerSwitch="Consider a better matchup before a trainer sends in their next hero.",
    Travel="Search maps and walk to a destination. This replaces the active travel or farm mode.",
    Farm="Start on a continuous grass strip. F6 starts or stops farming. Leaving grass pauses farming, including after a wipe.",
    EVBroly="Train the lead Broly against all opponents. Recheck Advanced after the first win and every eight wins. Pause on rares or at both targets.",
    AutoLead="Allow farming to open Team and reorder the lead hero between fights.",
    Quest="Follow the tracked quest marker. Press F7 to toggle.",
    Chest="Try to collect nearby chests when the overworld is clear.",
    Survey="Explore outdoor connections and record which crossings work.",
    Centers="Visit reachable healing centers and speak to their nurses.",
    Search="Filter by map name or zone ID. Map only means the route is unverified.",
    Prev="See the previous destinations.",Next="See more destinations.",Back="Return to Explore without picking a new destination.",
    RaidEasy="Choose Easy if available. Stop repeats before changing difficulty.",
    RaidHard="Choose Hard if available. Stop repeats before changing difficulty.",
    AutoRaid="Walk to the selected rift and repeat raids. Click again to stop.",
    NearestCenter="Walk to the healing Center with the fewest mapped crossings. Pause inside without healing or paying a fare.",
    Organize="At a Center PC in Move mode, pause and click to group boxed species alphabetically. Only moves storage slots. F8 cancels.",
    Batch="Click to cycle catch limits. All includes duplicates. Check Box capacity first. No automatic releases.",
    Hunt="Sync Caught first. Picks reachable grass by missing encounter weight and distance. Uses up to four eligible orbs per missing wild species. F8 pauses.",
    Watchdog="After a minute without progress, recheck twice. Pause after three minutes. Never answers prompts or starts a paused job.",
    Unique="Collect missing wild species. Lightning first, then Marine for Water or Haki. Never releases heroes or uses Supreme Orbs.",
    CatchMode="Use orbs only on wild Alphas, Shinies and Shiny Alphas, including duplicates. Never use Supreme.",
    RareStop="Pause on Alpha, Shiny or both. Auto Catch must be off for manual takeover.",
    CycleEnemy="Switch the opponent shown in Intel during multi-enemy battles.",
    Clear="Clear the on-screen activity list. Saved battle logs stay on disk.",
    Adaptive="Use past battle results to adjust future move choices.",
    Shared="Include imported battle evidence alongside your own observations.",
    ImportLogs="Read compatible shared logs and merge them without replacing your own history.",
    Newer="Read the next newer update.",Older="Read an earlier update.",
    Encounter="IVs range from 0 to 31. All six must read 31 to confirm a perfect opponent.",
    Storage="Daily logs include encounter checks. Samples count usable learning records."
  }
  local pages={Store="Buy eligible orbs with coins at an open shop. Review the total before confirming.",Stats="View raid earnings and manage the stall watchdog.",Dex="See missing species, grass locations and collection trips.",Home="Browse features and read the update history.",Battle="Manage move learning and hero switching.",Explore="Travel, farm, follow quests and collect chests.",Raids="Choose a raid, difficulty and destination.",Catch="Set rare pauses, Auto Catch and the orb to use.",Intel="Review typing, traits, weaknesses and counters.",NPC="Browse shops and vendors. Travel to their map and use the displayed coordinates to find the counter.",Activity="View recent decisions and manage shared learning."}
  local owner
  function control.resetHelp()
    owner=nil heading.Text="QUICK HELP"
    desc.Text="Point to a control for details and shortcuts."
  end
  control.resetHelp()
  function control.bindHelp(v)
    if v.ClassName=="UICorner" or v.ClassName=="UIGradient" or v.ClassName=="UIStroke" then return end
    if not v.MouseEnter or not v.MouseLeave then return end
    local n=v.Name
    local page=n:match("^Tab(.+)") or n:match("^Open(.+)")
    local tip=tips[n] or pages[page]
    if n:match("^Boss") then tip="Select "..n:sub(5)..". Available difficulties and the suggested hero appear below." end
    if n:match("^Zone%d") then tip="Walk to this map if a route is available. F8 cancels travel." end
    if n:match("^Pick_") then tip="Use this orb for rare encounters. Supreme Orbs are excluded." end
    if not tip then return end
    v.MouseEnter:Connect(function()
      owner=v heading.Text="QUICK HELP" desc.Text=tip
    end)
    v.MouseLeave:Connect(function() if owner==v then control.resetHelp() end end)
  end
  tips.Title="Drag the header to move the panel. Walking and battle controls stay active."
  tips.FarmArea="Choose a wild area. F6 starts travel and farming. Routes marked 5,000 use a Center."
  control.zoom=button(header,"Zoom",215,14,80,34,"",rail)
  control.zoom.MouseButton1Click:Connect(function()
    prefs.zoom=(prefs.zoom or 2)%3+1 resize()
  end)
  resize()
end
local lines,seq={},0
clear.MouseButton1Click:Connect(function()
  for _,line in ipairs(lines) do line:Destroy() end
  lines={}
end)

do
  box(control.raidPanel,"TopRule",0,0,400,1,rail)
  local title=label(control.raidPanel,"Raid",22,7,244,20,"",12,mint,bold)
  local hp=label(control.raidPanel,"Boss",270,7,108,20,"",12,ink,bold,Enum.TextXAlignment.Right)
  local track=box(control.raidPanel,"Track",22,32,356,4,rail)
  local fill=box(track,"Health",0,0,0,4,mint)
  local score=label(control.raidPanel,"Record",22,41,222,25,"",15,ink,bold)
  local money=label(control.raidPanel,"Coins",244,41,134,25,"",14,rgb(251,207,112),bold,Enum.TextXAlignment.Right)
  local drop=label(control.raidPanel,"Drop",22,70,208,25,"",12,muted)
  local damage=label(control.raidPanel,"Damage",230,70,148,25,"",12,accent,nil,Enum.TextXAlignment.Right)
  box(control.raidPanel,"BottomRule",22,106,356,1,rail)
  local rewards={totsukablade="Totsuka Blade",["shisui'scrow"]="Shisui's Crow",mediumxp="Medium XP",bigxp="Big XP",hugexp="Huge XP",hogyokushard="Hogyoku Shard",
    alphaincense="Alpha Incense",hyperpotion="Hyper Potion",moonorb="Moon Orb",["chopper'smedicine"]="Chopper's Medicine"}
  local s={wins=0,losses=0,coins=0}
  control.raidTotals=s
  s.drops={}
  function control.raidClock(now,running)
    if s.since then s.seconds=(s.seconds or 0)+math.max(0,now-s.since) end
    s.since=running and now or nil
  end
  function control.rateText(now)
    local elapsed=(s.seconds or 0)+(s.since and math.max(0,now-s.since) or 0)
    local rows={}
    for key,n in pairs(s.drops) do table.insert(rows,(rewards[key] or key).."  x"..n) end
    table.sort(rows)
    local rate=elapsed>=60 and string.format("%.1f wins/h    %d coins/h",s.wins*3600/elapsed,math.floor(s.coins*3600/elapsed+.5)) or "Rates after 1 active minute"
    return string.format("%02d:%02d:%02d active   /   %d wins   /   %d losses\n%d coins    /    %s",math.floor(elapsed/3600),math.floor(elapsed/60)%60,math.floor(elapsed)%60,s.wins,s.losses,s.coins,rate),
      #rows>0 and table.concat(rows,"\n") or "Waiting for your first drop"
  end
  function control.raidPaint()
    local r=control.rift
    if control.raidPanel.Visible~=(compact and r~=nil) then resize() end
    if not r then return end
    local level=s.active and s.level or control.riftMode
    title.Text=(enabled and "AFK RAID" or "PAUSED").."    /    "..string.upper(level or "Raid").."    /    #"..tostring(r.count)
    hp.Text=s.hp and ("Boss HP  %.0f%%"):format(100*s.hp) or (s.active and "Reading HP" or "Between raids")
    fill.Size=UDim2.fromOffset(math.floor(356*(s.hp or 0)+.5),4)
    score.Text=("%d %s   /   %d %s"):format(s.wins,s.wins==1 and "win" or "wins",s.losses,s.losses==1 and "loss" or "losses")
    money.Text=("%s coins"):format(s.coins>0 and ("+"..s.coins) or "0")
    drop.Text=s.reward and ("Last: "..(rewards[s.reward] or s.reward).." x"..(s.qty or 1)) or "Awaiting first drop"
    damage.Text=s.damage and ("Damage  "..s.damage) or s.estimate and ("Est. dmg  %.1f%%"):format(100*s.estimate) or "Damage  --"
  end
  function control.raidRecord(row)
    if row.reward then s.drops[row.reward]=(s.drops[row.reward] or 0)+(tonumber(row.quantity) or 1) end
    if row.outcome=="win" then s.wins=s.wins+1
    elseif row.outcome=="loss" then s.losses=s.losses+1 end
    s.coins=s.coins+(row.coins or 0)
    if row.reward then s.reward=row.reward s.qty=row.quantity end
    s.active=false s.hp=nil s.damage=row.personalDamage s.estimate=row.estimatedMaxHPFraction
    control.raidPaint()
  end
end
local function log(msg,stamp)
  if not stamp and control.recordLog then control.recordLog(msg) end
  seq=seq+1
  local c=msg:find("Stopped") and rgb(255,151,129) or msg:find("Attempt") and mint or accent
  local line=box(logsFrame,"Event",0,0,330,25,nil)
  line.LayoutOrder=seq
  line.AutomaticSize=Enum.AutomaticSize.Y
  label(line,"Time",10,5,64,17,stamp or os.date("%H:%M:%S"),12,muted,Enum.Font.Code)
  box(line,"EventRule",78,7,2,13,c)
  local detail=label(line,"Message",91,5,234,17,msg,12,ink)
  detail.TextTruncate=Enum.TextTruncate.None
  detail.TextWrapped=true
  detail.AutomaticSize=Enum.AutomaticSize.Y
  table.insert(lines,line)
  if #lines>80 then table.remove(lines,1):Destroy() end
end
layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
  logsFrame.CanvasPosition=Vector2.new(0,layout.AbsoluteContentSize.Y)
end)
local function show(msg)
  if lastState==msg then return end
  lastState=msg
  status.Text=msg=="Idle" and "Waiting for a battle" or msg=="Stopped" and "Press F8 or select Start" or msg
end
local nextTick=0

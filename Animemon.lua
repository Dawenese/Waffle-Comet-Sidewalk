-- Animemon Auto Battle v8.2.23
-- Home shows/hides the panel. F8 starts/stops. Always starts stopped.
local function score(m, factor)
  if not m or m.cat=="sta" or not tonumber(m.power) or tonumber(m.power)<=0 then return nil end
  local acc=tonumber(m.acc) or 100
  if m.sureHit or acc==0 then acc=1 elseif acc>1 then acc=acc/100 end
  return tonumber(m.power)*math.min(1,math.max(0,acc))*(factor or 1)
end

local function bestAttack(options, moves)
  local best, value=nil,0
  for _,o in ipairs(options) do
    local s=score(moves[o.id],o.factor)
    if o.ready and s and s>value then best,value=o,s end
  end
  return best,value
end

local function learnScore(m)
  local value=score(m)
  if value then return value*math.max(1,tonumber(m.hits) or 1) end
end
local function replacement(ids, moves, keep)
  local offer=ids[5]
  local new=learnScore(moves[offer])
  if not new then return nil,"Review status or unknown offer" end
  local worst, low
  for i=1,4 do
    local id=ids[i]
    if not id or not moves[id] then return nil,"Unreadable slot "..i end
    if id==offer then return nil,"Duplicate offer" end
    local m=moves[id]
    local s=learnScore(m)
    local covered=m.type==nil or m.type==moves[offer].type
    for j=1,4 do
      if j~=i and moves[ids[j]] and moves[ids[j]].type==m.type and score(moves[ids[j]]) then covered=true end
    end
    if s and not keep[id] and covered and (not low or s<low) then worst,low=i,s end
  end
  if not worst or new<=low then return nil,"No upgrade respecting protected moves and coverage" end
  return worst,("Slot %d: %s (%.1f) -> %s (%.1f)"):format(worst,ids[worst],low,offer,new)
end

if _G.__AnimemonAutoBattle then _G.__AnimemonAutoBattle:Destroy() _G.__AnimemonAutoBattle=nil end

local Players=game:GetService("Players")
local UIS=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local VIM=game:GetService("VirtualInputManager")
local GuiService=game:GetService("GuiService")
local LP=Players.LocalPlayer
local PlayerGui=LP:WaitForChild("PlayerGui")
local Data=require(game.ReplicatedStorage.AventuraAnime.Data)
local Moves=Data.Moves
local function getCanvas() local g=PlayerGui:FindFirstChild("AventuraAnime"); return g and g:FindFirstChild("Canvas") end

---------------- GUI ----------------
local prefs=_G.AnimemonPreferences or {keep={},assist=true}
-- Store preferences per player. Never persist active jobs, live targets or a running state.
local settings={}
do
  local keys={"assist","emergency","autoLead","trainerSwitch","stopRare","autoCatch","shared","adaptive","watchdog","compact"}
  local file=LP.UserId and ("AnimemonSettings_"..tostring(LP.UserId)..".json")
  function settings.filtered(source)
    local out={schema=1}
    for _,k in ipairs(keys) do if type(source[k])=="boolean" then out[k]=source[k] end end
    if source.zoom==1 or source.zoom==2 or source.zoom==3 then out.zoom=source.zoom end
    local orb=source.orb
    local item=type(orb)=="string" and Data.Items and Data.Items[orb]
    if item and item.kind=="ball" and item.ballRule~="master" and not orb:find("suprem") and not (item.name or ""):lower():find("suprem") then out.orb=orb end
    if type(source.boss)=="string" then out.boss=source.boss end
    if source.level=="Easy" or source.level=="Hard" then out.level=source.level end
    return out
  end
  local previous
  if file and type(isfile)=="function" and type(readfile)=="function" then
    local ok=pcall(function()
      if not isfile(file) then return end
      local saved=game:GetService("HttpService"):JSONDecode(readfile(file))
      assert(saved.schema==1)
      for k,v in pairs(settings.filtered(saved)) do
        if not _G.AnimemonPreferences or prefs[k]==nil then prefs[k]=v end
      end
      if prefs.compact~=nil then prefs.homeSeen=true end
    end)
    if not ok then settings.error="Settings unreadable" file=nil end
  end
  function settings.save()
    if not file or type(writefile)~="function" or type(readfile)~="function" or type(isfile)~="function" then settings.error=settings.error or "Session only" return end
    if settings.writing then return end
    local clean=settings.filtered(prefs)
    local token={}
    for _,k in ipairs(keys) do table.insert(token,tostring(clean[k])) end
    for _,k in ipairs({"zoom","orb","boss","level"}) do table.insert(token,tostring(clean[k])) end
    local key=table.concat(token,"/")
    if key==previous then return end
    settings.writing=true
    local ok=pcall(function() writefile(file,game:GetService("HttpService"):JSONEncode(clean)) end)
    settings.writing=false
    if ok then previous=key settings.error=nil else settings.error="Save failed" end
  end
end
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
-- Own only inputs sent by this script. Releasing twice is harmless.

-- Do not inject a new virtual key or mouse event into an unfocused window.
-- A held input must still be released if focus changes mid-press.
control.windowActive=true
function control.background()
  return UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or not control.focused()
end
function control.focused()
  local check=isrbxactive or isgameactive
  if type(check)=="function" then
    local ok,active=pcall(check)
    if ok and type(active)=="boolean" then return active end
  end
  return control.windowActive
end
do
  local raw=VIM
  local keys,buttons={},{}
  VIM={
    SendKeyEvent=function(_,down,key,...)
      if down and not control.focused() and not tostring(key.Name):match('^DPad') then
        if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return end
        local name=key.Name
        if not ({W=true,A=true,S=true,D=true,E=true,B=true,F=true,X=true})[name] then return end
      end
      if not down and not keys[key] then return end
      keys[key]=down or nil
      raw:SendKeyEvent(down,key,...)
    end,
    SendMouseButtonEvent=function(_,x,y,button,down,...)
      if down and not control.focused() or not down and not buttons[button] then return end
      buttons[button]=down or nil
      raw:SendMouseButtonEvent(x,y,button,down,...)
    end,
    SendMouseMoveEvent=function(_,...)
      if control.focused() then raw:SendMouseMoveEvent(...) end
    end
  }
end
-- Dispatch only a verified game button. Never replay a click on another signal.
function control.buttonAction(b)
  if type(getconnections)~="function" or not b or not b:IsA("GuiButton") or not b.Active
    or not b:IsDescendantOf(PlayerGui) or b:IsDescendantOf(frame) then return false end
  local obj=b
  while obj and obj~=PlayerGui do
    if obj:IsA("GuiObject") and not obj.Visible or obj:IsA("ScreenGui") and not obj.Enabled then return false end
    obj=obj.Parent
  end
  if obj~=PlayerGui then return false end
  for _,signal in ipairs({b.Activated,b.MouseButton1Click}) do
    local ok,handlers=pcall(getconnections,signal)
    if ok and type(handlers)=="table" and #handlers>0 then
      local fired=false
      for _,conn in ipairs(handlers) do
        if conn.Enabled~=false and type(conn.Fire)=="function" then
          if pcall(function() conn:Fire(nil,1) end) then fired=true end
        end
      end
      if fired then return true end
    end
  end
  return false
end

-- One shared pointer. A panel press owns it until release, even outside the frame.
function control.pointerBusy()
  return control.panelPress~=nil or os.clock()<(control.pointerUntil or 0)
end
function control.movePointer(x,y,target)
  if target then return true end
  if not control.focused() or control.pointerBusy() then return false end
  VIM:SendMouseMoveEvent(x,y,game)
  return true
end
function control.dropPanel()
  if not control.panelPress then return end
  control.panelPress=nil
  control.pointerUntil=os.clock()+.12
end
do
  local function begin(input)
    local kind=input.UserInputType
    if kind~=Enum.UserInputType.MouseButton1 and kind~=Enum.UserInputType.Touch then return end
    if not gui.Enabled or not frame.Visible or control.panelPress then return end
    local pos=input.Position
    local top=frame.AbsolutePosition
    local w=frame.AbsoluteSize
    if pos.X<top.X or pos.Y<top.Y or pos.X>=top.X+w.X or pos.Y>=top.Y+w.Y then return end
    local drag=true
    for _,v in ipairs(PlayerGui:GetGuiObjectsAtPosition(pos.X,pos.Y)) do
      if v==frame then break end
      if v:IsDescendantOf(frame) then
        if v:IsA("GuiButton") or v:IsA("TextBox") or v:IsA("ScrollingFrame") then drag=false break end
      elseif v.Active then return end
    end
    control.panelPress={input=input,touch=kind==Enum.UserInputType.Touch,drag=drag,
      x=pos.X,y=pos.Y,left=frame.Position.X.Offset,top=frame.Position.Y.Offset}
  end
  local function move(input)
    local hold=control.panelPress
    if not hold or not hold.drag then return end
    if hold.touch then
      if input~=hold.input then return end
    elseif input.UserInputType~=Enum.UserInputType.MouseMovement then return end
    local size,extent=gui.AbsoluteSize,frame.AbsoluteSize
    local x=math.clamp(hold.left+input.Position.X-hold.x,8,math.max(8,size.X-extent.X-8))
    local y=math.clamp(hold.top+input.Position.Y-hold.y,8,math.max(8,size.Y-extent.Y-8))
    frame.Position=UDim2.fromOffset(x,y)
  end
  local function finish(input)
    local hold=control.panelPress
    if hold and (hold.input==input or (not hold.touch and input.UserInputType==Enum.UserInputType.MouseButton1)) then
      control.dropPanel()
    end
  end
  if UIS.InputChanged and UIS.InputEnded then
    control.pointerConnections={
      UIS.InputBegan:Connect(begin),UIS.InputChanged:Connect(move),UIS.InputEnded:Connect(finish),
      UIS.WindowFocusReleased:Connect(function()
        control.windowActive=false control.dropPanel()
        for _,release in pairs(control.held) do pcall(release) end
      end),
      gui:GetPropertyChangedSignal("Enabled"):Connect(control.dropPanel)
    }
    if UIS.WindowFocused then table.insert(control.pointerConnections,UIS.WindowFocused:Connect(function() control.windowActive=true end)) end
  end
end
function control.press(id,send)
  if (id=="mouse" or id=="purchaseClose") and control.pointerBusy() then return function() end end
  if control.purchaseHold and id~="purchaseClose" then return function() end end
  if not alive or (not enabled and id~="purchaseClose") then return function() end end
  local function release()
    if control.held[id]~=release then return end
    control.held[id]=nil
    send(false)
  end
  control.held[id]=release
  send(true)
  return release
end
function control.key(code)
  local dir=({W="DPadUp",A="DPadLeft",S="DPadDown",D="DPadRight"})[code.Name]
  local trial=dir and control.trials
  local padMode=dir and control.background()
  if trial and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen then
    if trial.flipInput then padMode=not padMode end
    trial.input=padMode and "DPad" or "WASD"
  end
  if dir and padMode and Enum.KeyCode[dir] then
    local pad=Enum.KeyCode[dir]
    return control.press(code,function(down) VIM:SendKeyEvent(down,pad,false,game) end)
  end
  if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return function() end end
  return control.press(code,function(down) VIM:SendKeyEvent(down,code,false,game) end)
end
-- While the panel owns the pointer, use the game's keyboard activation path.
-- Keep the selection until the input has been delivered, and never replay a stale tap.
function control.keyboardTap(b)
  local idle=function() end
  if not alive or not enabled or control.purchaseHold or control.held.panelKey or not b or
    UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or not b:IsA("GuiButton") or not b.Active or
    not b.Selectable or not b:IsDescendantOf(PlayerGui) or b:IsDescendantOf(frame) then return idle end
  local old=GuiService.SelectedObject
  local function restore()
    if GuiService.SelectedObject==b then GuiService.SelectedObject=old and old.Parent and old or nil end
  end
  local ok=pcall(function()
    GuiService.SelectedObject=b
    if GuiService.SelectedObject~=b then return end
    VIM:SendKeyEvent(true,Enum.KeyCode.Return,false,game)
    VIM:SendKeyEvent(false,Enum.KeyCode.Return,false,game)
  end)
  if not ok then pcall(restore) return idle end
  local function release()
    if control.held.panelKey~=release then return end
    control.held.panelKey=nil
    pcall(restore)
  end
  control.held.panelKey=release
  return release
end
function control.mouse(x,y,checkedText,kind,b,covered)
  if control.pointerBusy() and not b then return function() end end
  if not checkedText and control.guard and not control.guard() then return function() end end
  if control.capture and (kind=="attack" or kind=="move" or kind=="foe" or kind=="rescue") then
    pending=nil
    return function() end
  end
  if b and control.buttonAction(b) then return function() end end
  if control.background() then return function() end end
  if control.pointerBusy() or covered then return control.keyboardTap(b) end
  return control.press("mouse",function(down) VIM:SendMouseButtonEvent(x,y,0,down,game,0) end)
end
local function enable(v)
  if control.sorting and v then epoch=epoch+1 return end
  epoch=epoch+1
  control.stall=nil control.raidClock(os.clock(),v and control.rift~=nil)
  enabled=v
  if not v then
    for _,release in pairs(control.held) do pcall(release) end
    if control.cancel then control.cancel() end
  end
  pending=nil
  nextTick=0
  state.Text=v and "Running" or "Paused"
  toggle.Text=v and "Pause" or "Start"
  toggle.TextColor3=v and ink or dark
  toggle.BackgroundColor3=v and rgb(75,63,112) or mint
  dot.BackgroundColor3=v and mint or muted
  if control.rift then control.paintRaidPage() control.raidPaint() end
  show(v and "Watching battle" or "Stopped")
end
toggle.MouseButton1Click:Connect(function() enable(not enabled) end)
mode.MouseButton1Click:Connect(function()
  prefs.assist=not prefs.assist
  offerKey=nil
  showMode()
  log(prefs.assist and "Automatic move learning on" or "Manual move selection")
end)

local function visible(x)
  if not x then return false end
  while x and x~=PlayerGui do
    if x:IsA("ScreenGui") and not x.Enabled then return false end
    if x:IsA("GuiObject") and not x.Visible then return false end
    x=x.Parent
  end
  return x==PlayerGui
end
local function ready(b)
  return visible(b) and b.Active and b.Interactable and b.AbsoluteSize.X>0 and b.AbsoluteSize.Y>0
end
local function buttons(parent)
  local t={}
  if parent then
    for _,b in ipairs(parent:GetChildren()) do
      if b:IsA("TextButton") and visible(b) then table.insert(t,b) end
    end
  end
  table.sort(t,function(a,b)
    local p,q=a.AbsolutePosition,b.AbsolutePosition
    if p.Y==q.Y then return p.X<q.X end
    return p.Y<q.Y
  end)
  return t
end
local function moveId(b)
  local id
  for _,x in ipairs(b:GetDescendants()) do
    if x:IsA("ImageLabel") and x.Name:sub(1,3)=="mv_" and visible(x) then
      local key=x.Name:sub(4)
      if id and id~=key then return nil end
      id=key
    end
  end
  return id
end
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
-- Local battle journal. No UI objects, chat or account credentials are serialized.
do
  local h={rows={},finishes={},roots={},samples=0,count=0,serial=0,enabled=true}
  matchup.history=h control.history=h
  function h:status()
    if self.label then
      self.label.Text=(self.failed and "Save error" or self.path and "Logging" or "Session only").."  /  "..self.samples.." samples"
    end
  end
  function h:append(path,record)
    if not self.path then return end
    local ok=pcall(function()
      local line=self.json:JSONEncode(record).."\n"
      if isfile(path) then appendfile(path,line) else writefile(path,line) end
    end)
    if not ok and not self.failed then
      self.failed=true self:status()
      log("Battle history write failed. Check local storage.")
    end
    return ok
  end
  h.catchData={} h.catchCount=0 h.catchScale=1
  function h:catchKey(hero,foe,level,id,eff)
    if hero and foe and level and id and eff then return table.concat({hero,foe,level,id,eff},"/") end
  end
  -- Keep a move tied to the actor who actually used it, including enemy-first turns.
  h.blocks={} h.liveBlocks={} h.resists={} h.proven={} h.enemyMoves={}
  -- Replay explicit enemy actions only. Never attribute the next ally move to the enemy.
  function h:learnThreat(bank,a,event,text)
    local hit=a.enemy
    if not hit or not a.enemyMove then return end
    if event=="enemy_miss" or event=="failed_action" or event=="opponent_ko" then a.enemy=nil return end
    local strong=text=="itssupereffective"
    local weak=text=="itsnotveryeffective"
    local ko=event=="knockout" and text==a.who:gsub("[^%a]","").."fainted"
    if not (strong or weak or ko) then return end
    bank.threats=bank.threats or {}
    local key=a.foe.."/"..a.who
    local data=bank.threats[key] or {}
    bank.threats[key]=data
    local r=data[a.enemyMove] or {strong=0,weak=0,ko=0}
    data[a.enemyMove]=r
    if ko then r.ko=r.ko+1 a.enemy=nil
    elseif not a.rated then
      a.rated=true
      if strong then r.strong=r.strong+1 else r.weak=r.weak+1 end
    end
  end
  function h:threat(foe,who)
    if not self.enabled or not foe or not who then return 1 end
    local worst,label=1,nil
    local function read(bank,name,weight)
      local t=bank and bank.threats and bank.threats[plain(name).."/"..who]
      for move,r in pairs(t or {}) do
        local risk=1+weight*(math.min(.55,math.max(0,r.strong-r.weak)*.32)+math.min(.4,r.ko*.22))
        if risk>worst then worst=risk label=move end
      end
    end
    read(self,foe.name,1)
    if prefs.shared~=false then read(self.shared,foe.name,.65) end
    if foe.origin then
      read(self,foe.origin.name,.5)
      if prefs.shared~=false then read(self.shared,foe.origin.name,.35) end
    end
    return worst,label
  end
  -- Learn categories from actual badges and actor-matched dialogue, never from model predictions.
  function h:typeVote(bank,foe,kind,n,ref)
    if type(foe)~="string" or foe=="" or foe=="?" or #foe>100 or type(kind)~="string"
      or type(n)~="number" or n<=0 or n>16 or not ref then return end
    local key=plain(foe).."/"..kind
    bank.typeVotes=bank.typeVotes or {}
    local row=bank.typeVotes[key] or {n=0}
    bank.typeVotes[key]=row
    local group=n>1 and 2 or n<1 and .5 or 1
    if row.group and row.group~=group then row.conflict=true return end
    row.group=group
    if row.first~=ref and row.n<2 then row.first=row.first or ref row.n=row.n+1 end
  end
  function h:typeHint(foe,kind)
    if not self.enabled or control.capture or not foe or not foe.name or not kind
      or (not foe.formId and next(foe.forms or {})) then return end
    local key=plain(foe.name).."/"..kind
    local a=self.typeVotes and self.typeVotes[key]
    local b=prefs.shared~=false and self.shared and self.shared.typeVotes and self.shared.typeVotes[key]
    if (a and a.conflict) or (b and b.conflict) or (a and b and a.group~=b.group) then return end
    if a and a.n>=2 then return a.group,"observed" end
    if b and b.n>=2 then return b.group,"shared" end
    if a and b and a.first~=b.first then return a.group,"combined" end
  end
  function h:trackResult(bank,v,live)
    if not v.session or not v.battle or not v.turn then return end
    local ev=v.event
    if ev=="move_attempt" then
      bank.pendingMove=nil
      if v.capture or v.target or type(v.hero)~="string" or type(v.foe)~="string"
        or type(v.move)~="string" or not Moves[v.move] then return end
      local who=v.hero:match("^([^|]+)|")
      if not who or v.foe=="" or v.foe=="?" then return end
      local ref=tostring(v.session)..":"..tostring(v.battle)..":"..tostring(v.turn)
      local learn=v.mode~="raid" and not v.targets
      if learn and type(v.formEvidence)=="table" and type(v.options)=="table" then
        for _,o in ipairs(v.options) do
          local m=type(o)=="table" and Moves[o.move]
          if m and m.cat~="sta" and m.type and o.type==m.type and not o.excluded then
            self:typeVote(bank,v.foe,m.type,v.formEvidence[m.type],ref)
          end
        end
      end
      bank.pendingMove={ref=learn and ref,session=v.session,battle=v.battle,turn=v.turn,who=plain(who),
        foe=plain(v.foe),id=v.move,key=plain(v.foe).."/"..v.move}
      return
    end
    local a=bank.pendingMove
    if not a or a.session~=v.session or a.battle~=v.battle or a.turn~=v.turn then return end
    local text=type(v.glyphText)=="string" and plain(v.glyphText):gsub("[^%a]","") or ""
    if ev=="move_message" then
      local actor,move=text:match("^(.-)used(.+)$")
      a.ours=actor and actor==a.who:gsub("[^%a]","")
      a.enemy=nil
      if actor and not a.ours then
        local name=actor:gsub("^thefoes",""):gsub("^thewild",""):gsub("^theopposing",""):gsub("^enemy","")
        if name==(a.foe:match("^[^@]+") or ""):gsub("[^%a]","") and #move>1 then
          a.enemyMove=move a.rated=nil
          a.enemy=a.foe.."/"..move
          if live then self.enemyMoves[a.enemy]=true end
        end
      end
    elseif ev=="failed_action" then
      local target=text:match("^itdoesntaffect(.+)$") or text:match("^ithasnoeffecton(.+)$")
      if not target then return end
      local foe=target:match("^thefoes(.+)$") or target:match("^thewild(.+)$") or target:match("^theopposing(.+)$") or target:match("^enemy(.+)$")
      if a.ours and foe and foe==(a.foe:match("^[^@]+") or ""):gsub("[^%a]","") then
        bank.blocks=bank.blocks or {} bank.blocks[a.key]=true
        if live then
          self.liveBlocks[a.key]=true
          log("Immune: "..a.foe.." / "..(names[a.id] or a.id))
        end
      elseif a.enemy and not foe and target==a.who:gsub("[^%a]","") then
        bank.resists=bank.resists or {} bank.resists[a.enemy.."/"..a.who]=true
      end
    elseif (ev=="sample" or (ev=="full_hp_result" and v.oneShot==true)) and bank==self then
      self.proven[a.key]=true
    end
    if ev=="move_message" then
      a.credit=a.ours and a.ref and Moves[a.id].cat~="sta"
    elseif ev=="dialogue" and a.credit and (text=="itssupereffective" or text=="itsnotveryeffective") then
      self:typeVote(bank,a.foe,Moves[a.id].type,text=="itssupereffective" and 2 or .5,a.ref)
      a.credit=nil
    elseif ev=="failed_action" or ev=="player_miss" or ev=="opponent_ko" or ev=="knockout" then
      a.credit=nil
    end
    if ev~="move_message" then self:learnThreat(bank,a,ev,text) end
  end
  function h:blocked(foe,id,ui)
    if not foe or not foe.name or not id then return false end
    local key=plain(foe.name).."/"..id
    if self.liveBlocks[key] then return true end
    if ui or self.proven[key] or not self.enabled then return false end
    return self.blocks[key] or (prefs.shared~=false and self.shared and self.shared.blocks and self.shared.blocks[key])
  end
  function h:resisted(who,foe)
    if not self.enabled or not foe or not foe.name then return false end
    local prefix=plain(foe.name).."/"
    for move in pairs(self.enemyMoves) do
      if move:sub(1,#prefix)==prefix then
        local key=move.."/"..plain(who)
        if self.resists[key] or (prefs.shared~=false and self.shared and self.shared.resists and self.shared.resists[key]) then return true end
      end
    end
    return false
  end
  function h:observeCatch(v)
    if not v.session or not v.battle or not v.turn then return end
    local k=v.event
    if k=="move_attempt" then
      self.catchPending=nil
      if v.target or v.secondary or v.hits~=1 or not v.expected or v.expected<=0 then return end
      local key=self:catchKey(v.hero,v.foe,v.level,v.move,v.effectiveness)
      if not key then return end
      local g=self.catchData[key] or {n=0,peak=0,low=1}
      self.catchData[key]=g
      self.catchPending={v=v,g=g}
      return
    end
    local p=self.catchPending
    if not p then return end
    local a,g=p.v,p.g
    if a.session~=v.session or a.battle~=v.battle or a.turn~=v.turn then return end
    if k=="opponent_ko" then g.ko=true
    elseif k=="defense_seen" or k=="player_miss" or k=="failed_action" then p.skip=true
    elseif k=="pp_confirmed" then
      self.catchPending=nil
      local n=v.netEnemyLoss
      if not p.skip and not v.excluded and a.move==v.move and a.pp and a.pp-1==v.pp
        and n and n>0 and v.enemyHP and v.enemyHP>0 and a.enemyHP and a.enemyHP<=1
        and math.abs(a.enemyHP-v.enemyHP-n)<.001 then
        self.catchCount=self.catchCount+1
        self.catchScale=math.max(self.catchScale,n/a.expected)
        g.n=g.n+1 g.peak=math.max(g.peak,n) g.low=math.min(g.low,n)
      end
    end
  end
  -- The catalog describes static maps. Only an observed arrival counts as a visit.
  function h:zoneRecord(bank,v)
    if v.zoneSchema~=1 then return end
    local function id(k) return type(k)=="string" and #k<=96 and k:match("^[%w_%-]+$") end
    local k=v.zone
    if not id(k) then return end
    if v.event=="zone_map" then
      local m=v.map
      if type(m)~="table" or m.name~=k or (m.title~=nil and (type(m.title)~="string" or #m.title>180))
        or type(m.w)~="number" or type(m.h)~="number" or m.w%1~=0 or m.h%1~=0
        or m.w<1 or m.h<1 or m.w*m.h>131072 or type(m.solid)~="string" or #m.solid~=m.w*m.h then return end
      bank.zoneMaps=bank.zoneMaps or {}
      local old=bank.zoneMaps[k]
      if not old then
        if (bank.zoneCount or 0)>=1024 then return end
        bank.zoneCount=(bank.zoneCount or 0)+1
      elseif (tonumber(old.time) or 0)>=(tonumber(v.time) or 0) then return end
      bank.zoneMaps[k]=v
    elseif v.event=="zone_nurse" and v.confirmed==true and k:match("^center_") then
      bank.nurses=bank.nurses or {}
      bank.nurses[k]=true
    elseif v.event=="zone_walk" and type(v.points)=="table" and #v.points<=60 and #v.points>0 then
      for _,pt in ipairs(v.points) do
        if type(pt)~="table" then return end
        for i=1,3 do if type(pt[i])~="number" or pt[i]%1~=0 or pt[i]<0 or pt[i]>4096 then return end end
      end
      bank.walks=bank.walks or {}
      local paths=bank.walks[k] or {}
      bank.walks[k]=paths
      if #paths>=64 then table.remove(paths,1) end
      paths[#paths+1]=v.points
    elseif v.event=="zone_visit" then
      bank.visited=bank.visited or {}
      if not bank.visited[k] then bank.visited[k]=true bank.visitCount=(bank.visitCount or 0)+1 end
    elseif v.event=="zone_cross" and id(v.from) and v.from~=k and v.confirmed==true then
      local x,y=v.x,v.y
      if type(x)~="number" or type(y)~="number" or x%1~=0 or y%1~=0 or x<0 or y<0 or x>2048 or y>2048 then return end
      bank.crossings=bank.crossings or {}
      local key=table.concat({v.from,k,x,y},"/")
      if not bank.crossings[key] then bank.crossings[key]=true bank.crossCount=(bank.crossCount or 0)+1 end
    end
  end
  function h:zoneLabel(k)
    if self.nurses and self.nurses[k] then return "Nurse confirmed" end
    if self.walks and self.walks[k] then return "Walk recorded" end
    if self.visited and self.visited[k] then return "Visited" end
    local p=prefs.shared~=false and self.shared
    if p and p.walks and p.walks[k] then return "Friend route" end
    if p and p.visited and p.visited[k] then return "Friend visited" end
    return "Map only"
  end
  function h:gateBonus(from,to,x,y)
    local k=table.concat({from,to,x,y},"/")
    if self.crossings and self.crossings[k] then return 2 end
    local p=prefs.shared~=false and self.shared
    return p and p.crossings and p.crossings[k] and 1 or 0
  end
  function h:zoneLoop()
    if not self.path or not workspace or not game.ReplicatedStorage then return end
    local a=game.ReplicatedStorage.AventuraAnime
    if not a or not a.MapData then return end
    local maps=require(a.MapData)
    local origins=require(a.Client.Overworld3D).ORIGIN
    local craft=require(a.CraftData)
    local drops,ids={},{}
    for key,item in pairs(craft.MAT or {}) do
      if item.reg then
        drops[item.reg]=drops[item.reg] or {}
        table.insert(drops[item.reg],{id=key,name=item.en,kind=item.k})
      end
    end
    for k,m in pairs(maps) do if type(m)=="table" and m.name==k then ids[#ids+1]=k end end
    table.sort(ids)
    local function catalog(day)
      local count=0
      for _,k in ipairs(ids) do
        if not alive or self.failed or day~=os.date("!%Y-%m-%d") then return end
        local region=craft.MAPA_REG[k]
        self:event("zone_map",{zoneSchema=1,zone=k,map=maps[k],region=region,materials=drops[region],
          referenceOnly=true,placeVersion=game.PlaceVersion})
        count=count+1
        if count%8==0 then task.wait(.05) end
      end
      if alive and not self.failed then
        local ok,crossings=pcall(function() return require(a.Client.RedeViagem).TRAVESSIAS end)
        self:event("zone_catalog_end",{zoneSchema=1,count=count,placeVersion=game.PlaceVersion,build=control.build,
          crossings=ok and crossings or nil})
        log("Zone log: "..count.." maps saved")
      end
    end
    local day,last,previous,seen
    local trail,started={},0
    local function flush(reason,to)
      if last and #trail>0 then
        local rec={event="zone_walk",zoneSchema=1,zone=last,points=trail,reason=reason,to=to,placeVersion=game.PlaceVersion}
        self:zoneRecord(self,rec)
        self:event("zone_walk",rec)
      end
      trail={} started=os.clock()
    end
    while alive and self.path and not self.failed do
      local today=os.date("!%Y-%m-%d")
      if day~=today then
        flush('day') day=today last=nil previous=nil seen=nil
        if self.zoneDay~=today then
          self.zoneDay=today
          task.spawn(function()
            local ok=pcall(catalog,today)
            if not ok and alive then log("Zone catalog incomplete") end
          end)
        end
      end
      local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
      local k,x,y
      if root then
        for _,model in ipairs(workspace:GetChildren()) do
          local id=model.Name:match("^Mapa3D_(.+)")
          if id and maps[id] and origins[id] then
            local pos=root.Position-origins[id]
            local tx,ty=math.floor(pos.X/4),math.floor(pos.Z/4)
            if tx>=0 and ty>=0 and tx<maps[id].w and ty<maps[id].h then k,x,y=id,tx,ty break end
          end
        end
      end
      if k and k==seen then
        if k~=last then
          flush('transition',k)
          local visit={zoneSchema=1,zone=k,x=x,y=y,from=last,goal=control.travel and control.travel.goal}
          self:zoneRecord(self,{event="zone_visit",zoneSchema=1,zone=k})
          self.zone=k
          self:event("zone_visit",visit)
          if last and previous and os.clock()-previous.at<5 and previous.char==LP.Character then
            local best,minDist=nil,4
            for _,edge in ipairs(control.zoneEdges(last,maps[last])) do
              if edge.to==k then
                local d=math.abs(previous.x-edge.x)+math.abs(previous.y-edge.y)
                if d<minDist then best,minDist=edge,d end
              end
            end
            if best then
              local rec={event="zone_cross",zoneSchema=1,confirmed=true,zone=k,from=last,
                x=best.x,y=best.y,approachX=previous.x,approachY=previous.y,entryX=x,entryY=y,bus=best.bus,need=best.need}
              self:zoneRecord(self,rec)
              self:event("zone_cross",rec)
            else
              self:event("zone_transition_observed",{zoneSchema=1,zone=k,from=last,approachX=previous.x,approachY=previous.y,entryX=x,entryY=y,confirmed=false})
            end
          end
          last=k
        end
        local prev=trail[#trail]
        if prev and (previous.char~=LP.Character or math.abs(prev[1]-x)+math.abs(prev[2]-y)>7 or os.clock()-previous.at>2) then
          flush("gap") prev=nil
        end
        if not prev or x~=prev[1] or y~=prev[2] then
          if not prev then started=os.clock() end
          trail[#trail+1]={x,y,math.floor((os.clock()-started)*100)}
        end
        if #trail>=60 or (#trail>0 and os.clock()-started>=10) then flush("sample") end
        previous={x=x,y=y,at=os.clock(),char=LP.Character}
      end
      seen=k
      task.wait(.3)
    end
  end
  -- Small, shareable trace. Never include chat, player names or account IDs.
  function control.dexDiag(kind,reason)
    if not h.path or not h.json then return end
    local ok=pcall(function()
      local z,t=control.hunt,control.travel
      local cap=control.capture
      local row={event=kind,reason=reason,time=os.time(),build=control.build,placeVersion=game.PlaceVersion,
        zone=h.zone,goal=t and t.goal,edge=t and t.edge,fail=t and t.fail,transfer=t and t.portal,
        target=z and z.id,area=z and z.area,caught=control.collection and control.collection.count,
        battle=h.active,mode=h.mode,farm=control.farm,returning=not not control.returning,
        species=cap and cap.unique,attempt=cap and cap.throws,orb=cap and cap.orb,
        running=enabled,blocked=control.dexBlocked and control.dexBlocked() or false}
      local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
      local origin=h.zone and require(game.ReplicatedStorage.AventuraAnime.Client.Overworld3D).ORIGIN[h.zone]
      if root and origin then
        local p=root.Position-origin
        local md=require(game.ReplicatedStorage.AventuraAnime.MapData)[h.zone]
        if md and p.X>=0 and p.Z>=0 and p.X<md.w*4 and p.Z<md.h*4 then
          row.x=math.floor(p.X/4) row.y=math.floor(p.Z/4)
        else row.transition=true end
      end
      local path=h.path..os.date("!%Y-%m-%d").."-dex.jsonl"
      local line=h.json:JSONEncode(row).."\n"
      if isfile(path) then appendfile(path,line) else writefile(path,line) end
    end)
    if not ok and not h.diagFailed then h.diagFailed=true log("Dex diagnostic write failed") end
  end
  -- Replay only local single battles. A trial completion identifies its ruleset.
  function h:trialRecord(v)
    if not v.session then return end
    local e=v.event
    -- Store confirmed full-health results separately from cleanup KOs.
    if v.zone~="hashira_campo" then
      if e=="move_attempt" then
        self.soloShot=nil
        if not v.capture and not v.targets and not v.target and v.mode~="raid" and v.enemyHP==1 then
          self.soloShot={session=v.session,battle=v.battle,turn=v.turn,hero=v.hero,foe=v.foe,level=v.level,move=v.move}
        end
      elseif e=="full_hp_result" then
        local a=self.soloShot
        if a and a.session==v.session and a.battle==v.battle and a.turn==v.turn and a.move==v.move then
          self.soloShot=nil
          self:addShot(self,a,v.oneShot)
        end
      end
      return
    end
    if e=="battle_start" then
      self.runLog={session=v.session,battle=v.battle,pairs={},order={}}
      return
    end
    local run=self.runLog
    if not run or v.session~=run.session then return end
    if e=="trial_complete" then
      self.runLog=nil
      if not run.closed or type(v.trial)~="string" or #run.order==0 then return end
      self.trialBooks=self.trialBooks or {}
      local book=self.trialBooks[v.trial] or {rows={},nextFoe={}}
      self.trialBooks[v.trial]=book
      for _,row in pairs(run.pairs) do
        if row.shot~=nil then self:addShot(book,row,row.shot) end
        if row.result then
          local a=book.rows[row.id] or {n=0,wins=0}
          if a.n>=12 then a.n=a.n*.75 a.wins=a.wins*.75 end
          a.n=a.n+1 a.wins=a.wins+(row.result=="win" and 1 or 0)
          book.rows[row.id]=a
        end
      end
      for i=2,#run.order do
        local prev,foe=run.order[i-1],run.order[i]
        local link=book.nextFoe[prev]
        book.nextFoe[prev]={name=foe,n=link and link.name==foe and link.n+1 or 1}
      end
      return
    end
    if v.battle~=run.battle then return end
    if e=="battle_end" then run.closed=true return end
    if e=="move_attempt" then
      run.last=nil
      if v.capture or v.target or v.targets or type(v.hero)~="string" or type(v.foe)~="string" or v.foe=="?" then return end
      if run.order[#run.order]~=v.foe then run.order[#run.order+1]=v.foe end
      local id=v.hero.."/"..v.foe
      run.last={turn=v.turn,id=id,hero=v.hero,foe=v.foe,level=v.level,move=v.move,full=v.enemyHP==1}
      run.pairs[#run.pairs+1]=run.last
    elseif e=="full_hp_result" and run.last and run.last.full and run.last.turn==v.turn and run.last.move==v.move then
      run.last.shot=v.oneShot
    elseif run.last and v.turn==run.last.turn and (e=="opponent_ko" or e=="knockout") then
      run.last.result=e=="opponent_ko" and "win" or "loss"
    end
  end
  function h:addShot(bank,a,won)
    if type(a.hero)~="string" or type(a.foe)~="string" or type(a.move)~="string"
      or type(a.level)~="number" or type(won)~="boolean" then return end
    bank.shots=bank.shots or {}
    local key=a.hero.."/"..a.foe.."/"..a.move
    local levels=bank.shots[key] or {}
    bank.shots[key]=levels
    local r=levels[a.level] or {n=0,w=0}
    levels[a.level]=r
    if r.n>=16 then r.n=r.n*.75 r.w=r.w*.75 end
    r.n=r.n+1 r.w=r.w+(won and 1 or 0)
  end
  function h:knownFoe(foe)
    if not foe or foe:find("@",1,true) then return foe end
    local r=control.trials
    local b=r and self.enabled and self.trialBooks and self.trialBooks[r.target]
    local order=self.runLog and self.runLog.order
    local link=b and order and b.nextFoe[order[#order]]
    if link and link.n>=3 and link.name:match("^[^@]+")==foe then return link.name end
    return foe
  end
  function h:shotProof(hero,foe,id,level)
    if not self.enabled or control.capture or not hero or not foe or not level then return end
    local r=control.trials
    local bank=not r and self or self.trialBooks and self.trialBooks[r.target]
    if not bank or not bank.shots then return end
    local levels=bank.shots[hero.."/"..self:knownFoe(foe).."/"..id]
    if not levels then return end
    local n,w=0,0
    for lv=level-1,level+1 do
      local a=levels[lv]
      if a then n=n+a.n w=w+a.w end
    end
    if n>=3 and w/n>=.8 then return w/n,math.floor(n) end
  end
  function h:reserveFactor(hero,foe)
    foe=self:knownFoe(foe)
    local r=control.trials
    local book=r and self.enabled and self.trialBooks and self.trialBooks[r.target]
    if not book or not hero or not foe or control.capture then return 1,"" end
    local row=book.rows[hero.."/"..foe]
    local f,note=1,""
    if row and row.n>=3 then
      f=1+.30*(2*row.wins-row.n)/(row.n+4)
      note=string.format(" | outcomes %+.0f%%",(f-1)*100)
    end
    local link=book.nextFoe[foe]
    if link and link.n>=3 then
      local nextRow=book.rows[hero.."/"..link.name]
      if nextRow and nextRow.wins>=3 and nextRow.wins/nextRow.n>=.75 then
        f=f*.78
        note=note.." | save for "..link.name
      end
    end
    return f,note
  end
  function h:readCatch()
    local losses={}
    if not self.path or type(listfiles)~="function" then return end
    local files=listfiles(self.path)
    if type(files)~="table" then log("Cannot list saved battles") return end
    table.sort(files)
    for _,file in ipairs(files) do
      if file:match("%d%d%d%d%-%d%d%-%d%d%.jsonl$") and not file:find("Imports",1,true) then
        local readable,contents=pcall(readfile,file)
        if not readable or type(contents)~="string" then
          log("Skipped unreadable battle log")
          contents=""
        end
        for line in contents:gmatch("[^\r\n]+") do
          -- Map snapshots are bulky and unused in local battle replay.
          local ok,v=false,nil
          if not line:find('"event":"zone_map"',1,true) then
            ok,v=pcall(self.json.JSONDecode,self.json,line)
          end
          if ok and type(v)=="table" then
            if v.event=="dex_wild_source" and control.learnWild then control.learnWild(v) end
            if v.zoneSchema==1 then
              if v.event=="zone_catalog_end" and v.crossings and v.build==control.build and v.placeVersion==game.PlaceVersion and file:sub(-16)==os.date("!%Y-%m-%d")..".jsonl" then self.zoneDay=os.date("!%Y-%m-%d") end
              if v.event~="zone_map" then self:zoneRecord(self,v) end
            end
            if v.event=="dex_reference" and v.build==control.build and file:sub(-16)==os.date("!%Y-%m-%d")..".jsonl" then self.catalogDay=os.date("!%Y-%m-%d") end
            self:trialRecord(v) self:trackResult(self,v,false) self:observeCatch(v)
            if v.event=="raid_effectiveness" then self:addRaid(v) end
            if v.session and v.battle and type(v.glyphText)=="string" and v.glyphText:find("outofusableanimon",1,true) then
              losses[v.session.."/"..v.battle]=true
            end
          end
        end
      end
    end
    self.catchPending=nil
    local count=0
    for _ in pairs(losses) do count=count+1 end
    if count>0 then log("History: "..count.." team wipeouts confirmed by dialogue") end
  end
  function h:event(kind,t)
    t=t or {}
    if not t.zoneSchema and self.zone then t.zone=t.zone or self.zone end
    t.event=kind t.time=os.time() t.session=self.session or "live" t.battle=self.active
    if kind=="dex_wild_source" then control.dexDiag(kind,t.species) end
    if kind=="zone_route" or kind=="zone_visit" or kind=="captured" or kind=="capture_failed" or kind=="throw_attempt" then
      if control.hunt or control.dexScanning then control.dexDiag(kind,t.result) end
    end
    self:trialRecord(t) self:trackResult(self,t,true)
    if not self.path then return end
    self.serial=self.serial+1 t.seq=self.serial
    self:observeCatch(t)
    self:append(self.path..os.date("!%Y-%m-%d")..".jsonl",t)
  end
  h.groups={}
  function h:group(key,create)
    if not key then return end
    local hero,band,id,eff=key:match("^([^/]+)/.+/(%d+)/([^/]+)/([^/]+)$")
    if not hero then return end
    local target=key:match("^[^/]+/(.+)/%d+/[^/]+/[^/]+$")
    local k=table.concat({hero,band,id,eff},"/")
    if target and target:find("@",1,true) then k=k.."/"..target end
    local group=self.groups[k]
    if not group and create then
      group={n=0,total=0,wins=0,full=0}
      self.groups[k]=group
    end
    return group
  end
  function h:add(k,r)
    if type(k)~="string" or type(r)~="number" or not (r>=.5 and r<=1.5) then return end
    local g=self:group(k,true)
    if g then g.n=g.n+1 g.total=g.total+r end
    local row=self.rows[k] or {n=0,mean=1}
    row.n=row.n+1
    row.low=math.min(r,(row.low or r)+.01)
    row.mean=row.mean+(r-row.mean)/math.min(24,row.n)
    self.rows[k]=row self.samples=self.samples+1
  end
  function h:countFinish(key,ko)
    if type(key)~="string" or type(ko)~="boolean" then return end
    local g=self:group(key,true)
    if g then g.full=g.full+1 if ko then g.wins=g.wins+1 end end
    local r=self.finishes[key] or {wins=0,n=0}
    self.finishes[key]=r
    r.n=r.n+1
    if ko then r.wins=r.wins+1 self.samples=self.samples+1 end
  end
  function h:recordFinish(t,ko)
    if not self.enabled or not t or not t.memoryKey or t.capture or t.noisy or t.recorded or t.duo
      or t.enemy~=1 or (ko and not t.usedConfirmed) then return end
    t.recorded=true
    self:countFinish(t.memoryKey,ko)
    self:append(self.memory,{key=t.memoryKey,ko=ko,time=os.time(),session=self.session,battle=self.active,turn=t.number})
    self:event("full_hp_result",{turn=t.number,oneShot=ko,move=t.id})
    self:status()
  end
  function h:promote(prior,key)
    local root=self.roots[prior] or prior
    if self.roots[key] and self.roots[key]~=root then return end
    self.roots[key]=root
    self:append(self.memory,{hero=key,root=root})
  end
  -- Read-only imports. Rebuilding from the source files keeps imports reversible.
  h.localSessions={}
  function h:sourceTurn(v)
    if type(v.session)~="string" or #v.session>64 or not v.session:match("^[%w%-]+$")
      or self.localSessions[v.session] then return end
    for _,n in ipairs({v.battle or false,v.turn or false}) do
      if type(n)~="number" or n<1 or n>10000000 or n%1~=0 then return end
    end
    return v.session..":"..v.battle..":"..v.turn
  end
  function h:sharedKey(hero,foe,id,eff)
    local key=type(hero)=="string" and hero:match("^([^|/]+)|%d+|%d+$")
    if not key or #hero>100 or type(foe)~="string" or #foe>100 or foe=="" or foe=="?"
      or type(id)~="string" or not Moves[id] or type(eff)~="number" or not (eff>0 and eff<=16) then return end
    return table.concat({plain(key),plain(foe),id,string.format("%.4g",eff)},"/")
  end
  function h:sharedRecord(v,attempts)
    if type(v)~="table" then return end
    local ref=self:sourceTurn(v)
    if not ref then return end
    if v.event=="move_attempt" then
      attempts[ref]=nil
      if v.capture or v.target or type(v.expected)~="number" or not (v.expected>0)
        or type(v.level)~="number" or not (v.level>=1 and v.level<=10000) then return end
      local factor=v.effectiveness
      if not factor and type(v.decision)=="string" then
        factor=tonumber(v.decision:match(" (%d+%.?%d*)x UI") or v.decision:match(" (%d+%.?%d*)x chart"))
      end
      local key=self:sharedKey(v.hero,v.foe,v.move,factor)
      if key then attempts[ref]={key=key,level=tonumber(v.hero:match("|(%d+)|")),band=math.floor(v.level/5),full=v.enemyHP==1} end
      return
    end
    local a,ratio,ko
    if v.event=="sample" or v.event=="full_hp_result" then
      a=attempts[ref]
      if not a then return end
      if v.event=="sample" then ratio=v.ratio elseif a.full then ko=v.oneShot end
    elseif v.event==nil and type(v.key)=="string" and #v.key<320 then
      local hero,foe,band,id,eff=v.key:match("^([^/]+)/(.+)/(%d+)/([^/]+)/([%d%.]+)$")
      local key=self:sharedKey(hero,foe,id,tonumber(eff))
      if not key then return end
      a={key=key,level=tonumber(hero:match("|(%d+)|")),band=tonumber(band)}
      ratio,ko=v.ratio,v.ko
    else return end
    if not a.level or a.level<1 or a.level>10000 or a.band>2000 then return end
    if type(ratio)=="number" and ratio>=.5 and ratio<=1.5 and ko==nil then return ref,a,ratio end
    if type(ko)=="boolean" and ratio==nil then return ref,a,nil,ko end
  end
  function h:ingest(pool,attempts,v)
    if type(v)=="table" and v.zoneSchema then
      if type(v.session)=="string" and not self.localSessions[v.session] then self:zoneRecord(pool,v) end
      return
    end
    if type(v)=="table" and v.event=="raid_effectiveness" then
      if type(v.session)=="string" and #v.session<=64 and type(v.seq)=="number" and not self.localSessions[v.session] then
        local token="raid:"..v.session..":"..v.seq
        if not pool.seen[token] then
          pool.seen[token]=true
          pool.raidEvidence=pool.raidEvidence or {}
          self:addRaid(v,pool.raidEvidence)
        end
      end
      return
    end
    if type(v)=="table" and self:sourceTurn(v) then self:trackResult(pool,v,false) end
    local ref,a,ratio,ko=self:sharedRecord(v,attempts)
    if not ref then return end
    local token=ref..(ratio and ":damage" or ":finish")
    if pool.seen[token] then pool.duplicates=pool.duplicates+1 return end
    pool.seen[token]=true
    if not pool.seen[ref] then pool.seen[ref]=true pool.count=pool.count+1 end
    local rows=pool.rows[a.key] or {}
    pool.rows[a.key]=rows
    local bucket=a.level..":"..a.band
    local row=rows[bucket] or {level=a.level,band=a.band,total=0,n=0,full=0,ko=0}
    rows[bucket]=row
    if ratio then row.total=row.total+ratio row.n=row.n+1
    else row.full=row.full+1 if ko then row.ko=row.ko+1 end end
  end
  function h:sharedBoost(t,o)
    if prefs.shared==false or not self.shared or not t.foe or not t.level or not t.enemyLevel or t.enemyLevel<1 then return end
    local rows=self.shared.rows[self:sharedKey(t.key,t.foe.name,o.id,o.effective)]
    if not rows then return end
    local total,n,full,ko=0,0,0,0
    local band=math.floor(t.enemyLevel/5)
    for _,r in pairs(rows) do
      -- Ratios are level-normalized. Raw finishes require a similar level advantage.
      local gap=math.abs(r.level-t.level)
      if math.abs(r.level/(r.band*5+2.5)-t.level/t.enemyLevel)<=.3 then
        total=total+r.total n=n+r.n
      end
      if gap<=4 and r.band==band and r.level<=t.level+2 then full=full+r.full ko=ko+r.ko end
    end
    local delta=0
    if n>=3 then delta=(total-n)/(n+10) end
    if t.enemy==1 and full>=3 and ko/full>=.8 then delta=delta+.025
    elseif t.enemy==1 and full>=5 and ko==0 then delta=delta-.025 end
    if delta~=0 then return math.max(-.05,math.min(.05,delta)) end
  end
  function h:paintShared()
    if self.sharedLabel then
      self.sharedLabel.Text=self.loading and "Reading logs..." or ("Shared: "..(prefs.shared==false and "Off" or "On").."  ("..(self.shared and self.shared.count or 0)..")")
      self.sharedLabel.TextColor3=prefs.shared==false and muted or mint
    end
  end
  function h:importLogs(manual)
    if self.loading then return end
    if not self.path or type(listfiles)~="function" then
      if manual then log("Shared logs need local file access.") end
      return
    end
    self.loading=true self:paintShared()
    task.spawn(function()
      local pool={rows={},seen={},count=0,duplicates=0,files=0,bad=0}
      local ok=pcall(function()
        local dir=self.path.."Imports"
        if not isfolder(dir) then makefolder(dir) end
        local files={}
        for _,file in ipairs(listfiles(dir)) do
          local base=file:match("([^/\\]+)$")
          if base and base:lower():match("%.jsonl?$") and not base:find(":",1,true) then
            files[#files+1]=dir.."/"..base
          end
        end
        table.sort(files)
        local lines=0
        for _,file in ipairs(files) do
          if not alive then return end
          if isfile(file) then
            pool.pendingMove=nil
            local attempts={}
            local data=readfile(file)
            pool.files=pool.files+1
            for line in data:gmatch("[^\r\n]+") do
              if #line<262144 then
                local valid,v=pcall(self.json.JSONDecode,self.json,line)
                if valid and type(v)=="table" then self:ingest(pool,attempts,v)
                else pool.bad=pool.bad+1 end
              else pool.bad=pool.bad+1 end
              lines=lines+1
              if lines%250==0 then task.wait() if not alive then return end end
            end
          end
        end
      end)
      if not alive then return end
      self.loading=false
      if ok then
        pool.seen=nil self.shared=pool
        if manual or pool.files>0 then
          log(("Shared: %d turns from %d files, %d duplicates, %d invalid lines."):format(pool.count,pool.files,pool.duplicates,pool.bad))
          if pool.zoneCount or pool.visitCount then
            log(("Shared zones: %d maps, %d visited, %d crossings"):format(pool.zoneCount or 0,pool.visitCount or 0,pool.crossCount or 0))
          elseif pool.count==0 then log("Add friend .jsonl files to "..self.path.."Imports") end
        end
      else log("Shared import failed. Previous data retained.") end
      self:paintShared()
    end)
  end
  function h:catalogSnapshot()
    if not self.path or not matchup.catalog then return end
    local day=os.date("!%Y-%m-%d")
    if self.catalogDay==day then return end
    self.catalogDay=day
    local abilities={}
    for id,a in pairs(Data.Abilities or {}) do
      if type(a)=="table" and type(a.name)=="string" then
        abilities[id]={name=matchup.translate(a.name),description=a.desc and matchup.translate(a.desc),immune=a.immune}
      end
    end
    self:event("dex_reference",{build=control.build,referenceOnly=true,roster=matchup.catalog,abilities=abilities})
  end
  function h:init()
    self.enabled=prefs.adaptive~=false
    if LP and LP.UserId and type(appendfile)=="function" and type(writefile)=="function"
      and type(readfile)=="function" and type(isfile)=="function" then
      local ok=pcall(function()
        self.json=game:GetService("HttpService")
        self.session=self.json:GenerateGUID(false)
        self.localSessions[self.session]=true
        local folder="AnimemonBattles_"..LP.UserId
        if not isfolder(folder) then makefolder(folder) end
        self.path=folder.."/"
        self.memory=self.path.."learning-v1.jsonl"
        if isfile(self.memory) then
          for line in readfile(self.memory):gmatch("[^\r\n]+") do
            local valid,v=pcall(self.json.JSONDecode,self.json,line)
            if valid and type(v)=="table" then
              if type(v.session)=="string" then self.localSessions[v.session]=true end
              if type(v.defense)=="string" and type(v.factor)=="number" and v.factor>=.4 and v.factor<=1 then
                self.defense[v.defense]=self.defense[v.defense] and (.7*self.defense[v.defense]+.3*v.factor) or v.factor
              elseif type(v.hero)=="string" and type(v.root)=="string" then self.roots[v.hero]=v.root
              elseif v.ko~=nil then self:countFinish(v.key,v.ko)
              else self:add(v.key,v.ratio) end
            end
          end
        end
      end)
      if not ok then self.path=nil log("Battle storage unavailable. Session only.") end
    end
    self:status()
    self:event("session_start",{schema=5,damageRules=5,build=control.build,trainerSwitch=prefs.trainerSwitch,emergency=prefs.emergency,autoLearn=prefs.assist,samples=self.samples,adaptive=self.enabled})
    if not pcall(self.readCatch,self) then self.catchData={} self.catchCount=0 self.catchPending=nil end
    self:importLogs(false)
    if self.path and workspace and game.ReplicatedStorage then
      task.spawn(function()
        if not pcall(self.zoneLoop,self) and alive then log("Zone logging unavailable") end
      end)
    end
    if self.path and Data.Species then
      matchup.indexDex()
      self:catalogSnapshot()
    end
  end
  -- Raid observations are separate from ordinary damage learning.
  local raidChars={["343:94"]="+",["535:0"]="+",["578:0"]="%"}
  for i,x in ipairs({335,348,357,370,383,396,409,422,435,448}) do raidChars[x..":67"]=tostring(i-1) end
  for x,digit in pairs(digits or {}) do raidChars[x..":0"]=digit end
  function h:raidDecode(sig)
    local chars={}
    for k in sig:gmatch("[^,]+") do
      local x=tonumber(k:match("^(%d+):0$"))
      chars[#chars+1]=raidChars[k] or battleGlyph[k] or (x and glyphMap[x]) or "?"
    end
    return table.concat(chars)
  end
  function h:raidStatus(r,s,prize)
    s=plain(s)
    if s=="raidcleared!" or s=="raidcleared" or s=="raidvencida!" then
      r.outcome="win" r.evidence="clear"
    elseif s=="raidfailed" or s=="raidfailed!" or s=="raidperdida" or s=="time'sup!theraidisover..." then
      r.outcome="loss" r.evidence="failure"
    end
    local exact=s:match("^yourdamage:?(%d+)$") or s:match("^damagecontributed:?(%d+)$")
    if exact then r.personalDamage=tonumber(exact) end
    if not prize then return end
    local coins=s:match("^%+?(%d+)coins$")
    local item,qty=s:match("^(.+)x(%d+)$")
    if coins then
      local amount=tonumber(coins)
      if r.counting~=amount then r.counting=amount r.changedAt=os.clock() end
    elseif item and #item<80 then r.reward=item r.quantity=tonumber(qty) end
  end
  function h:raidResultScreen(c,r)
    local dialog=c and c:FindFirstChild("Dialog")
    local chest=dialog and dialog:FindFirstChild("RaidBau")
    local prize=visible(chest) and chest:FindFirstChild("Premio",true)
    local function scan(root)
      if not visible(root) then return end
      for _,v in ipairs(root:GetDescendants()) do
        if (v.Name=="Miolo" or v:IsA("TextLabel")) and visible(v) and not v:FindFirstAncestorWhichIsA("GuiButton") then
          local inPrize=prize and v:IsDescendantOf(prize)
          local sig=v.Name=="Miolo" and letters(v) or nil
          local s=sig and self:raidDecode(sig) or v.Text
          if s and #s>0 then
            self:raidStatus(r,s,inPrize)
            if inPrize and sig and s:find("?",1,true) then r.rewardGlyphs=sig:sub(1,512) end
          end
        end
      end
    end
    scan(dialog)
    local menu=c and c:FindFirstChild("Menu")
    scan(menu and menu:FindFirstChild("RaidResult"))
    if visible(prize) and not r.outcome then r.outcome="win" r.evidence="reward_panel" end
    local now=os.clock()
    if visible(prize) then r.prizeAt=r.prizeAt or now end
    if r.counting and r.counting>0 and now-r.changedAt>=.32 then r.coins=r.counting end
    return r.outcome=="loss" or (r.outcome=="win" and r.coins and r.reward)
  end
  function h:raidBar(box)
    if not visible(box) then return end
    local hp=matchup.health(box)
    if hp then return hp end
    local best,width,fill,span
    for _,v in ipairs(box:GetDescendants()) do
      if v:IsA("GuiObject") and visible(v) then
        local parent=v.Parent
        local name=(parent.Name.."/"..v.Name):lower()
        local w=parent.AbsoluteSize.X
        -- Some HUDs use unnamed frames. Only accept a full-width health track
        -- inside Chefe, never the shorter clock or the segmented shields.
        if w>0 and v:IsA("Frame") and parent~=box and w>=box.AbsoluteSize.X*.75
          and parent.AbsoluteSize.Y>0 and parent.AbsoluteSize.Y<w*.14
          and v.BackgroundTransparency<.3 and not name:find("timer") and not name:find("tempo")
          and not name:find("rastro") and not name:find("shield") then
          local color=v.BackgroundColor3
          local green=color.G>color.R+.14 and color.G>color.B+.08
          local yellow=color.R>.75 and color.G>.68 and color.B<.5
          local red=color.R>.7 and color.G<.45 and color.B<.45
          if (green or yellow or red) and (not span or w>span) and v.AbsoluteSize.X<=w then
            fill,span=v.AbsoluteSize.X/w,w
          end
        end
        if w>0 and (name:find("vida") or name:find("hp") or name:find("health")) and
          not (name:find("rastro") or name:find("shield")) and
          (v.Name=="Miolo" or v.Name=="Fill" or v.Name=="Barra" or v.Name=="Preenchimento") then
          local f=v.AbsoluteSize.X/w
          if f>=0 and f<=1 and (not width or w>width) then best,width=f,w end
        end
      end
    end
    return best or fill
  end
  function h:raidSample(r,hp,now)
    if not hp or hp<0 or hp>1 then return end
    local prev=r.hp
    if prev and hp>prev+.001 and r.hit then r.hit.blocked=true end
    if r.hit and now-r.hit.at>4 then self:raidFlush(r) end
    r.hp=hp
    if r.hit and hp<r.hit.low then r.hit.low=hp end
    if not r.logged or math.abs(r.logged-hp)>=.005 and now-r.sampleAt>=.25 or hp==0 and r.logged~=0 then
      self:event("raid_hp",{bossHP=hp,foe=r.boss,elapsed=now-r.started})
      r.logged=hp r.sampleAt=now
      if control.rift then
        control.raidTotals.hp=hp
        control.raidTotals.estimate=r.estimated
        control.raidPaint()
      end
    end
  end
  function h:raidFlush(r)
    local hit=r.hit
    r.hit=nil
    if not hit or hit.blocked or hit.low>=hit.before then return end
    local drop=hit.before-hit.low
    r.estimated=(r.estimated or 0)+drop
    r.measured=(r.measured or 0)+1
    if control.rift then control.raidTotals.estimate=r.estimated control.raidPaint() end
    self:event("raid_contribution",{move=hit.id,actor=hit.actor,turn=hit.turn,foe=r.boss,
      bossBefore=hit.before,bossAfter=hit.low,estimatedMaxHPFraction=drop,method="solo_action_window"})
  end
  function h:raidAction(r,row,now)
    local t=self.current
    if not r or not r.solo or not t or row.side~="self" or not row.move or not r.hp or
      row.actor~=t.raidHero or row.move~=t.id or r.usedTurn==t.number then return end
    r.usedTurn=t.number
    r.hit={actor=row.actor,id=row.move,turn=t.number,before=r.hp,low=r.hp,at=now}
  end
  function h:raidFinish(r,reason)
    self:raidFlush(r)
    local closed=r.closed or os.clock()
    local outcome=r.outcome or "unknown"
    self.result=outcome
    local row={foe=r.boss,difficulty=r.level,solo=r.solo,outcome=outcome,evidence=r.evidence,reason=reason,
      bossHP=r.hp,reward=r.reward,quantity=r.quantity,coins=r.coins,rewardGlyphs=r.rewardGlyphs,
      personalDamage=r.personalDamage,estimatedMaxHPFraction=r.estimated,measuredActions=r.measured,
      durationSec=math.floor(closed-r.started)}
    if control.rift then control.raidRecord(row) end
    self:event("raid_result",row)
    if reason~="paused" then
      log("Raid "..outcome..(r.reward and (" | "..r.reward.." x"..r.quantity) or "")..
        (r.coins and (" | +"..r.coins.." coins") or "")..
        (r.personalDamage and (" | Damage "..r.personalDamage) or r.estimated and (" | Est. %.1f%% boss HP"):format(100*r.estimated) or ""))
    end
    self.raidRun=nil
  end
  function h:finish(reason)
    if self.active then
      if control.ivDisplay then control.showIV(control.ivDisplay,true) end
      local closed=self.raidRun and self.raidRun.closed
      if self.raidRun then self:raidFinish(self.raidRun,reason) end
      if matchup.farmResult then matchup.farmResult(self) end
      self:event("battle_end",{mode=self.mode,durationSec=self.started and math.floor((closed or os.clock())-self.started),
        lastTurn=self.current and self.current.number,lastActionSeen=self.current and self.current.acted==true,
        lastDialogue=self.lastText and self.lastText:sub(1,160),outcome=self.result or "unknown",reason=reason,turns=self.turns})
    end
    if self.active and matchup.lastIntel then
      matchup.pastIntel=true
      if control.paintIntel then control.paintIntel(1) end
    end
    matchup.effects=nil
    if self.active then self.liveBlocks={} self.enemyMoves={} self.pendingMove=nil matchup.boosts={} end
    control.rescued=nil control.rescue=nil control.switchCheck=nil control.declined=nil
    self.active=nil self.scene=nil self.current=nil self.result=nil self.lastText=nil self.wild=nil
  end
  -- Raid feedback is categorical. Never infer personal damage from shared HP changes.
  h.raidEvidence={}
  function h:raidHint(foe,kind)
    if not self.enabled or not foe or not kind then return end
    local k=foe.."/"..kind
    local v=self.raidEvidence[k]
    local b=prefs.shared~=false and self.shared and self.shared.raidEvidence and self.shared.raidEvidence[k]
    if (v and v.conflict) or (b and b.conflict) or (v and b and v.result~=b.result) then return end
    if (v and v.n or 0)+(b and b.n or 0)>=2 then return (v or b).result end
    -- Shared Easy raid logs. Only a category fallback for this exact boss form.
    if prefs.shared~=false and self.raidRun and self.raidRun.level=="Easy" and not v and not b
      and foe=="Itachi@Itachi_Susanoo"
      and (kind=="Fantasma" or kind=="Sombrio") then return "strong" end
  end
  function h:addRaid(v,bank)
    bank=bank or self.raidEvidence
    if type(v.foe)~="string" or type(v.move)~="string" or not Moves[v.move] or not v.kind
      or Moves[v.move].type~=v.kind or (v.result~="strong" and v.result~="resisted") then return end
    local k=v.foe.."/"..v.kind
    local row=bank[k] or {n=0,result=v.result}
    bank[k]=row
    row.n=row.n+1
    if v.result~=row.result then row.conflict=true end
  end
  function h:raidLine(line,boss,now)
    local r=self.raidRun
    if r and line then
      r.boss=boss or r.boss
      self:raidStatus(r,line)
      if line:find("used",1,true) or line:match("^whatwill") then self:raidFlush(r)
      elseif r.hit and (line:find("missed") or line:find("avoided") or line:find("burn") or line:find("poison") or line:find("recoil") or line:find("protected") or line:find("hurtby")) then r.hit.blocked=true end
    end
    if self.raidBoss~=boss then self.raidBoss=boss self.raidPending=nil self.raidSelf=nil end
    if not boss or not line then self.raidPending=nil return end
    local prompt=line:match("^whatwill(.+)do%?$")
    if prompt then self.raidSelf=prompt self.raidPending=nil return end
    local actor,move=line:match("^(.+)used(.+)[!.]$")
    if actor then
      self.raidPending=nil
      if actor:match("^thefoe") or actor:match("^enemy") or actor==plain(boss) then return end
      local sp=matchup.dex and matchup.dex[actor]
      if not sp then return end
      if not next(names) then indexMoves() end
      local id=byName[move]
      if id==nil then
        for key in pairs(Moves) do
          if key:gsub("_","")==move then
            if id then id=false break end
            id=key
          end
        end
      end
      local m=id and Moves[id]
      local row={foe=boss,actor=sp.name,move=id or nil,label=move,kind=m and m.type,
        side=self.raidSelf and (actor==self.raidSelf and "self" or "ally") or "team"}
      row.bossHP=r and r.hp
      self:event("raid_attack",row)
      if m and m.cat~="sta" then self:raidAction(r,row,now) end
      if m and m.cat~="sta" and m.type then
        self.raidPending={foe=boss,actor=sp.name,move=id,kind=m.type,side=row.side,at=now}
      end
      return
    end
    local p=self.raidPending
    if not p then return end
    if now-p.at>6 or line:find("used",1,true) then self.raidPending=nil return end
    local result
    if line:match("^it'?ssupereffective[!.]+$") then result="strong"
    elseif line:match("^it'?snotveryeffective[!.]+$") or line:match("^it'?snotveryeffective%.%.%.$") then result="resisted"
    elseif line:find("criticalhit",1,true) then return end
    self.raidPending=nil
    if not result then return end
    p.result=result p.at=nil
    self:event("raid_effectiveness",p)
    if self.enabled then self:addRaid(p) end
  end
  function h:raidWatch(c,raid)
    local r=self.raidRun
    if r then
      r.closed=nil
      local hp=self:raidBar(raid:FindFirstChild("Chefe"))
      if hp==nil then
        r.hit=nil r.hp=nil
        if not r.missing and os.clock()-r.started>2 then
          r.missing=true
          local boss=raid:FindFirstChild("Chefe")
          local layout={}
          if boss then
            for _,v in ipairs(boss:GetDescendants()) do
              if #layout<32 and v:IsA("Frame") and visible(v) then
                layout[#layout+1]={name=v.Name,parent=v.Parent.Name,width=v.AbsoluteSize.X,height=v.AbsoluteSize.Y}
              end
            end
          end
          self:event("raid_hp_unavailable",{layout=layout})
        end
      else self:raidSample(r,hp,os.clock()) end
    end
    local d=c:FindFirstChild("Dialog")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local layer=box and box:FindFirstChild("Texto")
    local sig=visible(layer) and letters(layer) or ""
    if sig==self.raidSig then return end
    self.raidSig=sig
    if sig=="" then return end
    local line=battleName(sig)
    if not line then
      if r then
        local raw=self:raidDecode(sig)
        self:raidStatus(r,raw)
        if raw:find("used",1,true) then self:raidFlush(r) end
      end
      self.raidPending=nil return
    end
    if not line:match("[!.?]$") then return end
    local _,foe=matchup.read()
    self:raidLine(line,foe and foe.name,os.clock())
  end
  function h:watch()
    local c=getCanvas()
    local b=c and c:FindFirstChild("Battle")
    local scene=control.raid(b) or (b and b:FindFirstChild("Batalha"))
    if not visible(scene) then
      local r=self.raidRun
      if r then
        local now=os.clock()
        r.closed=r.closed or now
        if now<(r.checkAt or 0) then return end
        r.checkAt=now+.09
        if not self:raidResultScreen(c,r) and now-r.closed<12 then return end
      end
      self:finish("closed") return
    end
    if self.scene==scene then
      if self.mode=="raid" then self:raidWatch(c,scene) end
      return
    end
    self.raidSig=nil self.raidPending=nil self.raidSelf=nil self.raidBoss=nil
    self.foeNames={} self.trainerName=nil
    self:finish("changed")
    self.formClue=nil self.farmFoe=nil self.farmLevel=nil self.rareFarm=nil self.lostHero=nil
    self.trial=nil
    self.scene=scene self.count=self.count+1 self.active=self.count self.turns=0
    self.started=os.clock() self.mode=control.raid(b) and "raid" or "unknown" self.switchTo=nil
    if self.mode=="raid" then
      local start=control.rift and control.rift.launch
      if start and self.started-start.at>60 then start=nil end
      self.raidRun={started=self.started,level=start and start.level,solo=start and start.solo}
      if control.rift then
        local s=control.raidTotals
        s.active=true s.hp=nil s.estimate=nil s.damage=nil s.level=self.raidRun.level or control.riftMode
        control.raidPaint()
        local last=control.rift.lastClosed
        control.rift.lastClosed=nil control.rift.launch=nil
        if last then self:event("raid_restart",{elapsedSec=self.started-last,launchSec=start and self.started-start.at}) end
      end
    end
    self:event("battle_start",{farm=control.farm==true,trainerSwitch=prefs.trainerSwitch,
      mode=self.mode,difficulty=self.raidRun and self.raidRun.level})
    if self.mode=="raid" then self:raidWatch(c,scene) end
  end
  function h:key(t,o)
    if not t.key or not t.foe or not t.enemyLevel or not o.id or not o.effective or o.effective<=0 then return end
    return table.concat({self.roots[t.key] or t.key,t.foe.name or "?",tostring(math.floor(t.enemyLevel/5)),o.id,tostring(o.effective)},"/")
  end
  function h:finishRate(t,o)
    if not self.enabled or control.capture or t.duo or t.defense or t.enemy~=1 then return end
    local row=self.finishes[self:key(t,o)]
    if row and row.n>=4 then return row.wins/row.n,row.n end
  end
  function h:adjust(t,options,best)
    if not self.enabled or control.capture or t.duo then return best end
    t.defense=(t.foe and self.defense[t.foe.name]) or t.defense
    local chosen
    for _,o in ipairs(options) do
      if o.rank and o.rank>0 and o.m then
        o.baseRank=o.rank
        local key=self:key(t,o)
        local row=self.rows[key]
        if row and row.n>=3 then
          local factor=1+math.max(-.18,math.min(.18,(row.mean-1)*row.n/(row.n+6)))
          o.rank=o.rank*factor
          o.reason=(o.reason or "")..string.format(" | learned %+.0f%% (%d)",(factor-1)*100,row.n)
        end
        local track=self.finishes[key]
        local g=self:group(key,false)
        local related=0
        if g and (not row or row.n<3) and (not track or track.n<3) then
          if g.n>=3 and (not row or (row.mean-1)*(g.total-g.n)>=0) then
            related=math.max(-.04,math.min(.04,(g.total-g.n)/(g.n+12)))
          elseif t.enemy==1 and g.full>=3 and g.wins/g.full>=.8
            and (not track or track.wins==track.n) then related=.02 end
        end
        if related~=0 then
          o.rank=o.baseRank*(1+related)
          o.reason=(o.reason or "")..string.format(" | similar %+.1f%%",related*100)
        elseif key and not row and not track then
          local delta=self:sharedBoost(t,o)
          if delta then
            o.rank=o.baseRank*(1+delta)
            o.reason=(o.reason or "")..string.format(" | shared %+.1f%%",delta*100)
          end
        end
        local rate,n=self:finishRate(t,o)
        if rate and n>=5 and rate<=.25 then
          o.rank=o.rank*(1-math.min(.14,(.5-rate)*n/(n+14)))
          o.reason=(o.reason or "").." | low KO "..track.wins.."/"..n
        elseif not t.defense and t.enemy==1 and track and track.n>=3 and track.wins/track.n>=.8 then
          o.rank=math.min(o.baseRank*1.18,o.rank*1.045)
          o.reason=(o.reason or "").." | one-shot "..track.wins.."/"..track.n
        end
      end
      if not chosen or o.rank>chosen.rank then chosen=o end
    end
    return chosen or best
  end
  function h:sample(t,actual)
    if not self.enabled or not t.memoryKey or not t.expected or t.expected<=0 or t.noisy or t.capture
      or not actual or actual<=.01 or actual>1 or t.learned then return end
    local ratio=math.max(.5,math.min(1.5,actual/t.expected))
    t.learned=true
    self:add(t.memoryKey,ratio)
    self:append(self.memory,{key=t.memoryKey,ratio=ratio,time=os.time(),session=self.session,battle=self.active,turn=t.number})
    self:status()
    self:event("sample",{turn=t.number,ratio=ratio,observed=actual,expected=t.expected})
  end
  function h:resolve(t,slots)
    local old=self.current
    if not old or old.done or old.duo or not old.key or old.key~=t.key or old.hud~=t.hud
      or old.foe~=t.foe or old.enemyLevel~=t.enemyLevel or not old.pp or not old.id then return end
    for _,o in ipairs(slots) do
      if o.id==old.id and o.pp and old.pp-o.pp==1 and old.enemy and t.enemy and t.enemy>0 then
        old.done=true
        local damage=old.enemy-t.enemy
        local skip=not self.enabled and "learning off" or old.capture and "capture" or not old.damage and "support"
          or old.noisy and (old.noise or "mixed damage") or old.passive and "defense effect"
          or not old.memoryKey and "no estimate" or not old.expected and "no prediction"
          or damage<=.01 and "insufficient damage" or nil
        self:event("pp_confirmed",{turn=old.number,move=old.id,enemyHP=t.enemy,heroHP=t.hp,
          netEnemyLoss=damage,netHeroLoss=old.hp and t.hp and old.hp-t.hp,pp=o.pp,excluded=old.noisy,exclusion=skip})
        if old.damage and old.passive then
          self:learnDefense(old,damage)
          if not old.noisy then self:recordFinish(old,false) end
        elseif old.damage and damage>0 then self:recordFinish(old,false) self:sample(old,damage) end
        return
      end
    end
  end
  function h:move(t,scores,msg)
    if not self.active then return end
    if self.raidRun then
      self:raidFlush(self.raidRun)
      t.raidBossHP=self.raidRun.hp
    end
    self.turns=self.turns+1 t.number=self.turns self.current=t
    t.capture=control.capture~=nil
    local options,targets={},{}
    for i,o in ipairs(t.slots or {}) do
      local m=o.m or {}
      options[i]={slot=o.slot or i,move=o.id,pp=o.pp,excluded=o.excluded,traitFactor=o.passiveFactor,priority=matchup.priority(o),
        type=m.type,category=m.cat,accuracy=m.acc,power=m.power,factorSource=o.factorSource,unknownGlyphs=o.unknownGlyphs,
        effectiveness=not t.duo and (o.effective or o.factor) or nil,
        hitChance=not t.duo and o.m and matchup.connectChance(o) or nil,
        selected=t.id~=nil and o.id==t.id,baseScore=not t.duo and o.baseRank or nil,reason=not t.duo and o.reason or nil,
        score=not t.duo and o.rank or nil}
    end
    if t.duo then
      for i,f in ipairs(t.duo.foes or {}) do
        targets[i]={slot=f.i,name=f.name,hp=f.hp,level=f.level,source=f.source}
      end
    end
    local unknownGlyphs
    if not t.foe and not t.duo and t.hud and t.hud.FindFirstChild then
      local box=t.hud:FindFirstChild("foeBox")
      if box then
        unknownGlyphs={}
        for _,v in ipairs(box:GetDescendants()) do
          if v.Name=="Miolo" and visible(v) and #unknownGlyphs<6 then
            local sig=letters(v)
            if sig~="" then unknownGlyphs[#unknownGlyphs+1]=sig:sub(1,200) end
          end
        end
      end
    end
    if t.capture then self.rareFarm=true end
    if control.farm and not t.duo and t.foe and t.enemyLevel then self.farmFoe=t.foe self.farmLevel=t.enemyLevel end
    self:catalogSnapshot()
    local ok,intel=pcall(matchup.report,t)
    if not ok then
      if not self.intelError then log("Enemy Intel unavailable for this turn") self.intelError=true end
      intel=nil
    end
    self:event("move_attempt",{traits=t.traits,farmZone=control.farm and control.lane and control.lane.zone or nil,enemyIntel=intel,formEvidence=t.evidence,categoryOnly=t.categories,heroIntel=matchup.describe(t.player),raidHero=t.raidHero,unknownFoeGlyphs=unknownGlyphs,options=options,targets=t.duo and targets,actorSlot=t.duo and t.duo.actor,
      secondary=t.secondary or nil,previousSend=self.switchTo,mode=self.mode,adaptive=self.enabled,turn=t.number,hero=t.key,foe=t.foe and t.foe.name,level=t.enemyLevel,
      move=t.id,item=t.item,pp=t.pp,heroHP=t.hp,enemyHP=t.raidBossHP or t.enemy,target=t.duo and t.duo.target,
      expected=t.expected,hits=t.hits,effectiveness=t.effectiveness,scores=scores,decision=msg,capture=t.capture})
    self.switchTo=nil
  end
  function h:prepare(t,o)
    local m=o.m
    t.effectiveness=o.effective
    t.moveLabel=plain(o.label)
    if not m or not t.damage or not t.foe or not t.foe.base or not t.foe.base.hp or not t.level
      or not t.enemyLevel or t.enemyLevel<1 or m.fakeOut or m.fixedDamage or m.charge or m.selfKO
      or m.ohko then return end
    -- A secondary status chance is not evidence of residual damage.
    t.secondary=m.status=="PSN" or m.status=="BRN" or m.status=="TOX"
    local acc=tonumber(m.acc) or 100
    if acc>1 then acc=acc/100 end
    local hp=(2*t.foe.base.hp+30)*t.enemyLevel/100+t.enemyLevel+10
    local _,hits=matchup.strikes(m)
    t.hits=hits
    t.memoryKey=self:key(t,o)
    t.expected=((o.baseRank or o.rank)/math.max(.01,acc*(1-(o.dodge or 0)))*(.4*t.level+2)/50*t.level/t.enemyLevel+2*hits)/hp
  end
  function h:missSide(text,t)
    local avoided=text:find("avoided",1,true)
    local actor=text:match("^(.-)missed") or text:match("^(.-)avoided")
    if not actor then return end
    actor=actor:gsub("^but","")
    local enemy=actor:match("^thefoe") or actor:match("^thewild") or actor:match("^theopposing") or actor:match("^enemy")
    local hero=t and t.key and t.key:match("^([^|]+)")
    if enemy then return avoided and "player" or "enemy" end
    if hero and (actor==hero or actor==hero.."'sattack") then return avoided and "enemy" or "player" end
    return "unknown"
  end
  function h:passive(text,t)
    if not t or not t.foe or not t.foe.name or t.duo or t.capture or t.done then return end
    local enemy=plain((matchup.labels and matchup.labels[t.shown or t.foe]) or t.foe.name)
    local theirs=text:find("thefoe",1,true) or text:find("thewild",1,true) or text:find("theopposing",1,true)
    local kind
    if text:find("softenedtheblow",1,true) or text:find("reducedthedamage",1,true)
      or text:find("ackermanreflexes",1,true) then kind="reduction"
    elseif text:find("shield",1,true) and (text:find("absorbed",1,true) or text:find("blocked",1,true)) then kind="shield"
    elseif text:find("rebuiltitself",1,true) or text:find("regenerated",1,true) or text:find("restoredhp",1,true) then kind="regen" end
    if not kind or not (theirs or (t.usedConfirmed and kind~="regen") or (#enemy>2 and text:find(enemy,1,true))) then return end
    if t.key and text:find(t.key:match("^([^|]+)") or "!",1,true) and not theirs then return end
    t.passive=kind
    self:event("defense_seen",{foe=t.foe.name,turn=t.number,kind=kind})
  end
  h.defense={}
  function h:learnDefense(t,loss)
    if not t.passive or not t.foe or not t.foe.name or not self.enabled or not t.expected or not (t.acted or t.usedConfirmed)
      or t.noisy or t.capture or t.duo or t.expected<=0 then return end
    local factor=math.max(.4,math.min(1,loss/t.expected))
    self.defense[t.foe.name]=self.defense[t.foe.name] and (.7*self.defense[t.foe.name]+.3*factor) or factor
    self:append(self.memory,{defense=t.foe.name,factor=factor,kind=t.passive,time=os.time(),session=self.session})
  end
  -- Opponent-only announcements and attack messages. Keep raw labels until
  -- the HUD has initialized the localized species dictionary.
  function h:rememberFoe(text)
    if not self.active or self.mode=="raid" then return end
    local trainer=text:match("^(.+)wantstobattle[!?]$")
    if trainer then self.trainerName=trainer end
    local owner,sent=text:match("^(.+)sentout(.+)[!.?]$")
    local used=text:match("^thefoe's(.+)used.+[!?]$")
    local ko=text:match("^thefoe's(.+)fainted[!?]$") or text:match("^thefoe's(.+)knockedout[!?]$")
    self.foeNames=self.foeNames or {}
    if ko then
      self.foeNames[ko]=nil
    elseif used or (sent and owner==self.trainerName) then
      self.foeNames[used or sent]=true
    end

  end
  function h:dialogue(b)
    if not self.active then return end
    local raw={}
    for _,x in ipairs(b.Parent:GetDescendants()) do
      if x:IsA("ImageLabel") and x.Parent.Name=="Miolo" and x.Visible and visible(x.Parent) then
        local p=x.ImageRectOffset
        raw[#raw+1]=battleGlyph[p.X..":"..p.Y] or "?"
      elseif x:IsA("TextLabel") and visible(x) then raw[#raw+1]=plain(x.Text) end
    end
    local text=table.concat(raw)
    if text=="" or text==self.lastText then return end
    self.lastText=text
    local function has(s) return text:find(s,1,true) end
    local t=self.current
    local event
    self:rememberFoe(text)
    if t and not t.duo and not t.capture and t.foe and not t.foe.formId then
      local profile,source=matchup.formClue(t.foe,text)
      if profile then
        self.formClue={hud=t.hud,shown=t.foe,profile=profile,source=source}
        self:event("form_clue",{foe=profile.name,source=source,turn=t.number})
      end
    end
    matchup.observeGear(text)
    self:passive(text,t)
    if has("wantstobattle") or has("wouldliketobattle") or has("challengedyou") or has("challengedby") then
      self.mode="trainer" self.wild=nil
    elseif self.mode~="trainer" and (has("awild") or has("thewild")) then self.wild=true self.mode="wild" end
    if t and has("used") then
      t.enemyAction=has("thefoe") or has("thewild") or has("theopposing") or has("enemy")
    end
    if (has("critical") and not (t and t.enemyAction)) or
      (not has("used") and (has("poison") or has("burn"))) or has("weather") or has("sandstorm")
      or (has("restored") and not (t and t.passive=="regen")) or has("healed") or has("recoil") or has("confusion") or has("hurtitself") then
      if t then t.noisy=true t.noise=text:sub(1,96) end
    end
    if has("missed") or has("avoided") or has("failed") or has("noeffect") or has("doesntaffect") or has("hasnoeffecton") or has("doesn?taffect") or has("doesn'taffect") then
      local side=self:missSide(text,t)
      event=side and (side.."_miss") or "failed_action"
      if t and side~="enemy" then t.noisy=true t.noise=event end
      if t and side=="player" then t.missed=true end
    elseif has("fainted") or has("knockedout") then
      local opponent=has("thewild") or has("theopposing") or has("thefoe") or has("enemy")
      event=opponent and "opponent_ko" or "knockout"
      if t and not t.done and opponent and t.foe and has(plain((matchup.labels and matchup.labels[t.shown or t.foe]) or t.foe.name)) then
        self:recordFinish(t,true)
      end
      if t then t.done=true end
      if opponent then matchup.hints=nil self.formClue=nil
      else
        self.lostHero=true
        local r=t and t.key and matchup.party and matchup.party[t.key]
        if r and not t.duo and text:find(r.who.."fainted",1,true) then r.hp=0 end
      end
      if opponent and self.wild then self.result="win" end
    elseif has("wascaught") or has("wascaptured") or has("successfullycaught")
      or (control.capture and control.capture.awaiting and (has("youcaught") or has("gotcha") or has("youcaptured"))) then
      if control.capture and not control.capture.unique then control.justCaught={id=control.capture.rare,at=os.clock()} end
      if control.capture and control.capture.unique then
        control.collectionResult(control.capture,true)
      elseif control.collection.ready then
        -- A manual or rare-only catch changed the Dex outside collection mode.
        control.collection.ready=false control.collection.total=nil
        control.paintCatch()
      end
      self.result="caught" event="captured"
    elseif has("brokefree") or has("escapedfrom") or has("appearedtobecaught") then control.collectionResult(control.capture,false) event="capture_failed"
    elseif (control.trials and control.trials.target=="Obanai" and text=="obanai:...notbad.") or has("coinsforwinning") or has("youwon") or has("youdefeated") or has("youwerevictorious") then self.result="win" event="win"
    elseif has("outofusableanimon") or has("outofusablehero") or has("youlostthebattle") or has("youweredefeated") or has("youblackedout") or has("youwhitedout") then
      self.result="loss" event="loss"
    elseif has("gotawaysafely") then self.result="fled" event="fled"
    elseif has("used") then
      event="move_message"
      if t and t.key and t.moveLabel then
        local actor=t.key:match("^([^|]+)")
        local use=actor and (actor.."used"..t.moveLabel)
        t.usedConfirmed=use and text:sub(1,#use)==use
        if t.usedConfirmed then
          t.acted=true
          if t.pp==1 and t.id and not t.duo then
            matchup.empty[t.key]=matchup.empty[t.key] or {}
            matchup.empty[t.key][t.id]=true
          end
        end
      end
    end
    matchup.readEffect(t,text,event)
    if event or #text>=6 then
      local reason
      if event=="opponent_ko" and control.trials and control.trials.fighting then
        control.trials.kos=control.trials.kos+1
      end
      if event=="opponent_ko" and t then
        reason=t.recorded and "full HP finish" or t.capture and "capture" or t.duo and "double"
          or not self.enabled and "learning off" or not t.foe and "unknown foe"
          or t.noisy and (t.noise or "mixed damage") or t.enemy~=1 and "partial HP finish"
          or not t.memoryKey and "no estimate" or not t.usedConfirmed and "unconfirmed move" or "unmatched KO"
      end
      local detail={turn=self.turns,glyphText=text:sub(1,200),learning=reason}
      local cap=control.capture
      if (event=="captured" or event=="capture_failed") and cap and cap.lastThrow then
        local r=cap.lastThrow
        cap.lastThrow=nil
        detail.orb=r.orb detail.species=r.species detail.rare=r.rare
        detail.attempt=r.attempt detail.enemyHP=r.enemyHP detail.enemyLevel=r.enemyLevel
        detail.elapsedMs=math.floor((os.clock()-r.at)*1000+.5)
      end
      self:event(event or "dialogue",detail)
    end
  end
  function control.recordLog(msg)
    if h.active and not h.failed then h:event("activity",{message=msg}) end
  end
end
function matchup.stages(m,attack)
  local physical=attack.cat=="fis"
  if not physical and attack.cat~="esp" then return 0 end
  local up=physical and "atk" or "spa"
  local down=physical and "def" or "spd"
  local function stage(map,key) return type(map)=="table" and tonumber(map[key]) or 0 end
  local function roll(x,key)
    if type(x)=="table" and x.stat==key then return (tonumber(x.delta) or 0)*(tonumber(x.chance) or 0)/100 end
    return 0
  end
  local gain=stage(m.self,up)+stage(m.selfAlways,up)+roll(m.selfChance,up)
  local drop=stage(m.foe,down)+roll(m.foeChance,down)
  if m.timed and (tonumber(m.timed.turns) or 0)>=3 then gain=gain+stage(m.timed.stages,up) end
  if m.foeTimed and (tonumber(m.foeTimed.turns) or 0)>=3 then drop=drop+stage(m.foeTimed.stages,down) end
  return gain-drop
end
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
local chestOn,reportedEmpty=false,false
local function chestEnabled() return enabled and chestOn and alive and not control.farm end
local function chestLog(msg) log("Chest: "..msg) end
local function displayed(m)
    local part=m and m:FindFirstChildWhichIsA("BasePart",true)
    return part and part.Transparency<0.95 and part.LocalTransparencyModifier<0.95
end
local function chestOpened(map,point)
    for _,m in ipairs(map:GetChildren()) do
        if (m.Name=="chest_open" or m.Name=="chest_body_open") and m:IsA("Model") and (m:GetPivot().Position-point).Magnitude<1 and displayed(m) then return true end
    end
    return false
end
local function nearestClosed(root,skip)
    local best,dist
    for _,map in ipairs(workspace:GetChildren()) do
        if map.Name:match("^Mapa3D_") then
            for _,m in ipairs(map:GetChildren()) do
                if m.Name=="chest_closed" and m:IsA("Model") and displayed(m) and not skip[m] then
                    local p=m:GetPivot().Position
                    local d=(root.Position-p).Magnitude
                    if (not dist or d<dist) and not chestOpened(map,p) then best,dist=m,d end
                end
            end
        end
    end
    return best
end
local function walkToChest(root,model,canMove)
    local p=model:GetPivot().Position
    local function move(key,duration)
        if not canMove() then return false end
        local release=control.key(key)
        local ok,allowed=pcall(function()
            local finish=os.clock()+duration
            repeat task.wait() until os.clock()>=finish or not canMove()
            return canMove()
        end)
        release()
        task.wait(.10)
        return ok and allowed
    end
    local function approach(goal)
        for i=1,7 do
            local d=goal-root.Position
            local horizontal=math.abs(d.X)>math.abs(d.Z)
            local gap=math.abs(horizontal and d.X or d.Z)
            if gap<1.35 then return true end
            local k=horizontal and (d.X<0 and Enum.KeyCode.A or Enum.KeyCode.D) or (d.Z<0 and Enum.KeyCode.W or Enum.KeyCode.S)
            local before=root.Position
            if not move(k,math.min(.62,gap/16)) or (before-root.Position).Magnitude<.35 then return false end
        end
        return false
    end
    for _,side in ipairs({Vector3.new(0,0,4),Vector3.new(4,0,0),Vector3.new(-4,0,0),Vector3.new(0,0,-4)}) do
        if not canMove() then return "Paused" end
        local goal=p+side+Vector3.new(0,3,0)
        local path=game:GetService("PathfindingService"):CreatePath({AgentRadius=2,AgentHeight=4,AgentCanJump=false,WaypointSpacing=9})
        path:ComputeAsync(root.Position,goal)
        if path.Status==Enum.PathStatus.Success then
            local reached=true
            for _,wp in ipairs(path:GetWaypoints()) do
                if not approach(wp.Position) then reached=false break end
            end
            if reached and canMove() then
                local key=side.Z>0 and Enum.KeyCode.W or side.Z<0 and Enum.KeyCode.S or side.X>0 and Enum.KeyCode.A or Enum.KeyCode.D
                if not move(key,.08) then return "Paused" end
                local d=root.Position-p
                if Vector3.new(d.X,0,d.Z).Magnitude<=5 then return "Arrived" end
            end
        end
    end
    return "Route blocked"
end

local chestBusy,chestDead,nextScan=false,false,0
local tried=setmetatable({},{__mode="k"})
local function passiveScoreboard(x)
    local name=x.Name:lower()
    if name=="dicareserva" and control.trials then return true end
    local scene=name=="aa_cena" and workspace:FindFirstChild("Mapa3D_hosu") and workspace:FindFirstChild("AA_Missao")
    if not (scene or name=="shinyweekend" or name=="a3corrida" or name:match("placar$") or name:match("scoreboard$") or name:match("questcounter$")) or x.Active then return false end
    for _,item in ipairs(x:GetDescendants()) do
        local badge=name=="shinyweekend" and item.Name=="Toque" and item:IsA("GuiButton") and item.AbsoluteSize.Y<=60 and item.AbsoluteSize.X<=350
        if not badge and item:IsA("GuiObject") and item.Visible and (item:IsA("GuiButton") or item:IsA("TextBox") or item.Active) then return false end
    end
    return true
end
local function chestBlocked()
    if control.purchaseHold then return true end
    local c=getCanvas()
    if not c or (UIS:GetFocusedTextBox() and not control.farm and not control.trials) then return true end
    local d=c:FindFirstChild("Dialog")
    local battle=c:FindFirstChild("Battle")
    if control.raid(battle) then return true end
    if battle and battle.Visible and battle:FindFirstChild("Batalha") and battle.Batalha.Visible then return true end
    if not d then return true end
    for _,name in ipairs({"Escolha","AprenderGolpe","Confirmar"}) do
        local x=d:FindFirstChild(name)
        if x and x.Visible then return true end
    end
    local dia=d:FindFirstChild("Dialogo")
    if dia and dia.Visible and dia:FindFirstChild("Caixa") and dia.Caixa.Visible then return true end
    local menu=c:FindFirstChild("Menu")
    if menu and menu.Visible then
        for _,x in ipairs(menu:GetChildren()) do
            if x:IsA("GuiObject") and x.Visible and x.Name~="Objetivo" and not passiveScoreboard(x) then return true end
        end
    end
    return false
end
control.dexBlocked=chestBlocked
local function rewardButton()
    local c=getCanvas()
    local d=c and c:FindFirstChild("Dialog")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    if not box or not box.Visible or not dia.Visible or d:FindFirstChild("Escolha") then return end
    for _,x in ipairs(box:GetDescendants()) do
        if x:IsA("ImageLabel") and x.Visible and x.Name:match("^item_") then
            local b=box:FindFirstChildWhichIsA("TextButton")
            if b and b.Visible and b.Active then return b,x.Name end
        end
    end
end
local function chestRun(root,m,token)
    local map=m.Parent
    local point=m:GetPivot().Position
    local function current()
        return token==epoch and not chestDead and chestEnabled() and root.Parent==LP.Character and map.Parent==workspace
    end
    local function canMove()
        return current() and m.Parent==map and displayed(m) and not chestBlocked()
    end
    local result=walkToChest(root,m,canMove)
    if result~="Arrived" or not canMove() then return result end
    local prompt=getCanvas():FindFirstChild("AvisoInteracao")
    if not prompt or not prompt.Visible then return "No interaction prompt" end
    local release=control.key(Enum.KeyCode.E)
    task.wait(.10)
    release()
    for i=1,40 do
        task.wait(.15)
        if not current() then return "Paused" end
        if chestOpened(map,point) then
            local b,item=rewardButton()
            if b and visible(getCanvas().Dialog.Dialogo.Caixa:FindFirstChild("Seta",true)) then
                local pos=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
                local release=control.mouse(pos.X,pos.Y,false,nil,b)
                task.wait(.06)
                release()
                return "Opened: "..item
            end
        end
    end
    return chestOpened(map,point) and "Opened" or "Opening unconfirmed"
end
local chestInterrupted=false
local function handleChest()
    if chestBusy then return true end
    if chestDead or not chestEnabled() or os.clock()<nextScan then return false end
    nextScan=os.clock()+2
    if chestBlocked() then return false end
    local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    local m=nearestClosed(root,tried)
    if not m then
        if not reportedEmpty then chestLog("No untried closed chests on this map") reportedEmpty=true end
        return false
    end
    reportedEmpty=false
    local token=epoch
    chestBusy=true
    tried[m]=true
    chestLog("Walking to chest")
    task.spawn(function()
        local ok,msg=pcall(chestRun,root,m,token)
        chestBusy=false
        if chestDead or token~=epoch or not enabled then tried[m]=nil return end
        nextScan=os.clock()+2
        chestInterrupted=ok and msg=="Paused"
        if chestInterrupted then tried[m]=nil end
        chestLog(ok and msg or ("Stopped: "..tostring(msg)))
    end)
    return true
end

local chestBtn=button(body,"Chest",155,101,127,25,"Auto Chest: Off",rail)
chestBtn.MouseButton1Click:Connect(function()
    chestOn=not chestOn
    reportedEmpty=false
    chestBtn.Text=chestOn and "Auto Chest: On" or "Auto Chest: Off"
    chestBtn.TextColor3=chestOn and mint or ink
    if chestOn then
        tried=setmetatable({},{__mode="k"})
        nextScan=0
    end
    chestLog(chestOn and (enabled and "Scanning loaded map" or "On (paused)") or "Off")
end)
-- Free NPC healing. Map tiles are zero-based and four studs wide.
local function nurseTrip(allowed,report,mission)
local function plan(md,sx,sz,gx,gz,blocked,allowTrainers,allowGrass)
    local road=mission and mission~=control.patrol
    local grass=road and not allowGrass and type(md.grass)=="string" and #md.grass==md.w*md.h and md.grass
    local w=md.w
    local function index(x,z) return z*w+x+1 end
    local start,goal=index(sx,sz),index(gx,gz)
    local bridges={}
    if mission and mission~=control.patrol and md.name=="cor_queda" and workspace then
      local bridgeOrigin=require(game.ReplicatedStorage.AventuraAnime.Client.Overworld3D).ORIGIN.cor_queda
      local ropes=workspace:FindFirstChild("AA_Cordas")
      if ropes then
        for _,piece in ipairs(ropes:GetChildren()) do
          if piece:IsA("BasePart") and piece.Position.Y>.055 then
            local p=piece.Position-bridgeOrigin
            local x,z=math.floor(p.X/4),math.floor(p.Z/4)
            local rx,rz=math.floor(piece.Size.X/8),math.floor(piece.Size.Z/8)
            for i=x-rx,x+rx do for j=z-rz,z+rz do bridges[index(i,j)]=true end end
          end
        end
      end
    end
    local ban={}
    -- A butterfly interaction can remove the two marked bushes. Only attempt
    -- ordinary walking through the marked opening. A bump still bans the tile.
    local gardenGate
    if mission and mission==control.travelWalk and control.travel and control.travel.hunt
      and md.name=="jardim_4div" and allowTrainers and allowGrass then
      for _,v in ipairs(md.signs or {}) do
        if v.id=="jd_moitas" and v.hideIf=="jd_borboleta" and v.x==26 and v.y==7 then
          gardenGate=index(v.x,v.y)
        end
      end
    end
    if mission and mission==control.travelWalk and md.name=="route10" and md.zones then
      for i=1,#md.zones do if md.zones:sub(i,i)=="B" and not allowTrainers then ban[i]=true end end
    end
    if mission and mission==control.travelWalk and md.name=="karakura" and md.zones and not allowTrainers then
      for n=1,#md.zones do if md.zones:sub(n,n)=="A" then ban[n]=true end end
    end
    -- A roaming trainer pair intercepted the return through this intersection.
    if mission and mission==control.patrol and md.name=="karakura" and gx>=40 then
      ban[index(25,22)]=true
    end
    for _,group in ipairs({"npcs","warps","triggers","exits"}) do
        for _,o in ipairs(md[group] or {}) do
            local story=mission and mission~=control.patrol and md.name=="hosu" and group=="triggers"
              and (o.id=="hosu_vis1" or o.id=="hosu_vis2" or o.id=="hosu_vis4" or o.id=="hosu_praca" or o.id=="hosu_beco")
            if mission and mission~=control.patrol and md.name=="akari" and group=="triggers" and o.id=="bloqueio_oeste" and gx<=2 then story=true end
            if mission and mission~=control.patrol and md.name=="route01" and group=="triggers"
              and (o.id=="r01_aprendiz" or o.id=="r01_morador") and gz<25 then story=true end
            -- Completed story strips remain in the static map. Try ordinary walking
            -- across known strips only when the unobstructed road search fails.
            if mission and mission==control.travelWalk and allowTrainers and group=="triggers" and (
              (md.name=="route03" and o.id=="nt_oro_r03")
              or (md.name=="route11" and (o.id=="r11_zenitsu_medo" or o.id=="r11_sope"))
              or (md.name=="konoha" and o.id=="konoha_leste")
              or (md.name=="glicinias" and (o.id=="glic_portao" or o.id=="ondas_portao"))
              or (md.name=="tsukimi_b2f" and o.id=="kabuto_gate")) then story=true end
            -- Tazuna escort: the guards move aside, but both original tiles remain listed.
            if mission and mission==control.storyRoute then
              -- Sabaody's south story trigger spans all four Shipyards approach lanes.
              if md.name=="sabaody" and group=="triggers" and o.id=="barreira_sul"
                and gx>=20 and gx<=23 and (gz==32 or gz==33) then story=true end
              if md.name=="konoha" and ((gx<=1 and (gz==17 or gz==18)) or (sx<=3 and (sz==17 or sz==18)))
                and (o.id=="ondas_portao" or o.id=="izumo" or o.id=="kotetsu") then story=true end
              if md.name=="costa_ondas" and group=="triggers" and gx>=12
                and (o.id=="ond_cabeceira" or o.id=="ond_chegada_costa") then story=true end
              -- Kabuto leaves after the conversation. Only pass his old tile on the outbound leg.
              if md.name=="tsukimi_b2f" and sx>=23 and gx>=30 and gz==20 and o.id=="kabuto_npc" then story=true end
              if md.name=="tsukimi_b2f" and group=="triggers" and o.id=="kabuto_gate" and gx>=23 then story=true end
              if md.name=="ponte_ondas" and group=="triggers" and
                (o.id=="ond_nevoa" or o.id=="ond_espelhos" or o.id=="ond_arena_saida" or o.id=="ond_andaime") then story=true end
              if md.name=="estrada_ondas" and group=="triggers" and
                (o.id=="ond_poca" or o.id=="ond_clareira" or o.id=="ond_saida_norte") then story=true end
            end
            -- Westbound Great Bridge quest crosses the bridgehead story strip.
            if mission and mission~=control.patrol and md.name=="costa_ondas" and group=="triggers"
              and o.id=="ond_cabeceira" and sx>=12 and gx<=1 then story=true end
            -- On the return through B2F the old Kabuto encounter is gone.
            if mission and mission~=control.patrol and md.name=="tsukimi_b2f" and sx>=23 and gx<23
              and (o.id=="kabuto_gate" or o.id=="kabuto_npc") then story=true end
            -- The station story strip spans the road to Route 10.
            if mission and mission~=control.patrol and md.name=="karakura" and group=="triggers"
              and o.id=="k_a1" and ((sx>=12 and gx<12) or (sx<=12 and gx>12)) then story=true end
            -- Farm returns only cross eastbound.
            if mission and mission==control.patrol and md.name=="karakura" and group=="triggers"
              and o.id=="k_a1" and sx<=12 and gx>12 then story=true end
            -- Verified northbound walk from the dock to Sabaody. Keep solid tiles blocked.
            if mission and mission==control.travelWalk and md.name=="sab_estaleiro" and group=="triggers"
              and gz<sz and allowTrainers and (o.id=="cais_coating" or o.id=="sentomaru_bloqueio" or o.id=="pacifista_olho") then story=true end
            -- Static plaza blockers remain in MapData after the cutscene clears.
            if mission and mission==control.travelWalk and md.name=="usj_praca" and allowTrainers
              and (group=="triggers" or group=="npcs") then story=true end
            if mission and mission==control.travelWalk and md.name=="karakura" and group=="triggers"
              and (o.id=="k_a1" or o.id=="k10_ren" or o.id=="k10_gojo") then story=true end
            -- Last resort for Dex travel only. Old actors can disappear after quests.
            -- Never cross solid tiles, disabled exits, or a tile that stopped this walk.
            if mission and mission==control.travelWalk and control.travel and control.travel.hunt
              and allowTrainers and allowGrass and (group=="triggers" or group=="npcs")
              and o.id and o.id~="link_portal" then story=true end
            if mission and (mission==control.trialWalk or (mission==control.travelWalk and md.name=="hashira_campo" and allowTrainers)) and group=="triggers" and o.id=="htc_chegada" then story=true end
            if mission and mission==control.storyRoute and group=="triggers" and allowTrainers and (
              (md.name=="ryugu_trono" and o.id=="gz:carcereiro_trono")
              or (md.name=="ryugu_oeste" and o.id=="gz:pirata_oeste" and gx==10)) then story=true end
            if not story and o.x and o.y and not (mission and mission~=control.patrol and md.name=="cor_minas" and o.id=="cor2_final") and not (o.id=="cor2_queda" and bridges[index(o.x,o.y)]) and not (mission and mission~=control.patrol and group=="triggers" and (tostring(o.id):sub(1,3)=="tr:" or (allowTrainers and (o.id=="mata_pixie" or o.id=="mata_ren")))) then ban[index(o.x,o.y)]=true end
        end
    end
    local q,from,head={start},{[start]=start},1
    while head<=#q and not from[goal] do
        local k=q[head]
        head=head+1
        for _,n in ipairs({k-1,k+1,k-w,k+w}) do
            if n>=1 and n<=w*md.h and not from[n] and not blocked[n] and not ban[n]
              and (not grass or n==goal or grass:sub(n,n)=="0")
              and (math.abs(n-k)==w or math.floor((n-1)/w)==math.floor((k-1)/w))
              -- Hosu's north road opens after the story even though the catalog still shows a barrier.
              and (md.solid:sub(n,n)=="0" or n==gardenGate or (mission and mission==control.travelWalk and md.name=="hosu" and n==index(30,5))
                or (mission and mission==control.travelWalk and md.name=="glicinias" and sz<=1 and (n==index(9,2) or n==index(10,2)))) then
                q[#q+1]=n
                from[n]=k
            end
        end
    end
    if not from[goal] then
        if road and not allowTrainers then return plan(md,sx,sz,gx,gz,blocked,true,allowGrass) end
        if grass then return plan(md,sx,sz,gx,gz,blocked,false,true) end
        -- Floors without a grass mask still need the story-actor fallback.
        if not allowGrass and mission and mission==control.travelWalk and control.travel and control.travel.hunt then
          return plan(md,sx,sz,gx,gz,blocked,true,true)
        end
        return nil
    end
    local path={}
    local k=goal
    while k~=start do
        table.insert(path,1,{x=(k-1)%w,z=math.floor((k-1)/w),id=k})
        k=from[k]
    end
    return path
end
local a=game.ReplicatedStorage.AventuraAnime
local maps=require(a.MapData)
local origins=require(a.Client.Overworld3D).ORIGIN
local root=LP.Character.HumanoidRootPart
local function onMap(name)
    return workspace:FindFirstChild("Mapa3D_"..name) and (root.Position-origins[name]).Magnitude<500
end
local function key(k,time,check,continuous)
    if not allowed() or not check() then return false end
    local release=control.key(k)
    local ok,err=pcall(function()
        local untilTime=os.clock()+time
        repeat task.wait() until os.clock()>=untilTime or not allowed() or not check()
    end)
    release()
    if not ok then error(err) end
    if not continuous then task.wait(mission and mission~=control.patrol and time>=.24 and .045 or .11) end
    return allowed()
end
local function walk(name,target,exitKey)
    local md,origin=maps[name],origins[name]
    local function idle() return onMap(name) and not chestBlocked() end
    local function tile(p) return math.floor((p.X-origin.X)/4),math.floor((p.Z-origin.Z)/4) end
    local tx,tz=tile(target)
    local blocked={}
    local bumps=0
    local questWalk=mission and mission~=control.patrol
    for i=1,60 do
        if not allowed() or not idle() then return false,"Interrupted" end
        local pos=root.Position
        local x,z=tile(pos)
        local trial=mission and mission==control.trialWalk and control.trials
        if trial then trial.tile=x..","..z end
        local path=plan(md,x,z,tx,tz,blocked)
        if not path then return false,"No clear route" end
        local riding=LP and LP.Character and LP.Character.FindFirstChild and LP.Character:FindFirstChild("AA_Montaria")
        local gx,gz=target.X,target.Z
        if #path>0 then
            local v=path[1]
            for j=2,math.min(#path,questWalk and 48 or 4) do
                if path[j].x~=x and path[j].z~=z then break end
                v=path[j]
            end
            gx,gz=origin.X+4*v.x+2,origin.Z+4*v.z+2
        end
        local dx,dz=gx-pos.X,gz-pos.Z
        if #path==0 then
            if mission and mission==control.patrol then return true end
            -- On a doorway approach tile, only the sideways error matters.
            if math.max(math.abs(dx),math.abs(dz))<.85 then return true end
            if (exitKey==Enum.KeyCode.W or exitKey==Enum.KeyCode.S) and math.abs(dx)<.85 then return true end
            if (exitKey==Enum.KeyCode.A or exitKey==Enum.KeyCode.D) and math.abs(dz)<.85 then return true end
        end
        local horiz=math.abs(dx)>math.abs(dz)
        if #path>0 then
            horiz=path[1].x~=x
            if math.abs(horiz and dz or dx)>1.15 then horiz=not horiz end
        end
        local amount=horiz and dx or dz
        local k=horiz and (amount<0 and Enum.KeyCode.A or Enum.KeyCode.D) or (amount<0 and Enum.KeyCode.W or Enum.KeyCode.S)
        if questWalk and #path>0 and math.abs(amount)>2 then
            local sign=amount<0 and -1 or 1
            local progressAt,last=os.clock(),math.abs(amount)
            local function moving()
                if not idle() then return false end
                local here=root.Position
                local remaining=sign*(horiz and (gx-here.X) or (gz-here.Z))
                if remaining<last-.35 then progressAt,last=os.clock(),remaining end
                return remaining>(riding and .88 or .65) and os.clock()-progressAt<.55
            end
            if not key(k,math.min(18,math.abs(amount)/9+.4),moving,true) then return false,"Interrupted" end
        elseif not key(k,math.min(.95,math.abs(amount)/16),idle) then return false,"Stopped" end
        if not allowed() or not idle() then return false,"Interrupted" end
        if trial and (root.Position-pos).Magnitude<.45 and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen then
            trial.flipInput=not trial.flipInput
            trial.stalls=(trial.stalls or 0)+1
            report("No movement / switching from "..(trial.input or "default input"))
            local function probe()
                return idle() and (root.Position-pos).Magnitude<math.min(2,math.abs(amount)*.7)
            end
            if not key(k,.48,probe,true) or not idle() then return false,"Interrupted" end
        end
        if (root.Position-pos).Magnitude<.45 then
            if mission and mission==control.patrol then return false,"Path obstructed" end
            bumps=bumps+1
            if not path[1] or bumps>5 then return false,"Path obstructed" end
            -- Movement is briefly locked while the trial result appears.
            if mission and mission==control.trialWalk and bumps<=2 then
                task.wait(.25)
            else
                blocked[path[1].id]=true
            end
        end
    end
    return false,"Walk timed out"
end
local function cross(from,to,button,span)
    for i=1,2 do
        if not allowed() then return false end
        if onMap(from) and not chestBlocked() then
            key(button,math.min(1.25,.36+.25*((span or 1)-1)),function() return onMap(from) and not chestBlocked() end)
        end
        for j=1,22 do
            if not allowed() then return false end
            if onMap(to) then task.wait(mission and mission~=control.patrol and .22 or .65) return true end
            task.wait(.1)
        end
    end
    return false
end
local function tile(name,x,z)
    return origins[name]+Vector3.new(x*4+2,3,z*4+2)
end
local function leave(center,zone,saved)
    local exit
    for _,v in ipairs(maps[center].exits) do
        if v.to==zone and v.dir=="down" then exit=v end
    end
    if not exit then return false,"No return door" end
    local ok,why=walk(center,tile(center,exit.x,exit.y-1))
    if not ok then return false,why end
    if not cross(center,zone,Enum.KeyCode.S) then return false,"Exit not confirmed" end
    return walk(zone,saved)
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

    if mission then return mission(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross) end
    local zone,door
    for _,model in ipairs(workspace:GetChildren()) do
        local id=model.Name:match("^Mapa3D_(.+)$")
        if id and maps[id] and origins[id] and onMap(id) then
            for _,w in ipairs(maps[id].warps or {}) do
                if w.to and w.to:match("^center_") and w.dir=="up" and origins[w.to] and maps[w.to] then
                    zone,door=id,w
                    break
                end
            end
        end
    end
    local inside=false
    if not door then
        for _,model in ipairs(workspace:GetChildren()) do
            local id=model.Name:match("^Mapa3D_(center_.+)$")
            if id and maps[id] and origins[id] and onMap(id) then
                for _,exit in ipairs(maps[id].exits or {}) do
                    if exit.dir=="down" and maps[exit.to] and origins[exit.to] then
                        for _,entry in ipairs(maps[exit.to].warps or {}) do
                            if entry.to==id then
                                inside=true zone=exit.to door=entry
                                break
                            end
                        end
                    end
                    if inside then break end
                end
            end
        end
    end
    local startZone,returnLink,startingPoint
    if not door and onMap("gyo_coral") then
        startZone="gyo_coral"
        startingPoint=root.Position
        local west
        for _,w in ipairs(maps[startZone].exits) do
            if w.to=="gyojin" and w.dir=="up" then west=w break end
        end
        if west then
            for _,w in ipairs(maps.gyojin.exits) do
                if w.to==startZone and w.x==west.tx then returnLink=w end
            end
            for _,w in ipairs(maps.gyojin.warps) do
                if w.to=="center_gyojin" then zone,door="gyojin",w end
            end
            if not returnLink or not door then return false,"No safe nurse route" end
            report("Returning to Fish-Man Island for healing")
            local reached,reason=walk(startZone,tile(startZone,west.x,west.y+1))
            if not reached then return false,reason end
            if not cross(startZone,zone,Enum.KeyCode.W) then return false,"Town entrance not confirmed" end
        end
    end
    if not door then return false,"No local healing center found" end
    local center=door.to
    local desk
    for _,s in ipairs(maps[center].signs or {}) do
        if s.id=="heal" and (not desk or s.x==door.tx) then desk=s end
    end
    if not desk then return false,"No verified healing desk" end
    local saved=root.Position
    local ok,why
    if not inside then
    report("Walking to healing center")
    ok,why=walk(zone,tile(zone,door.x,door.y+1))
    if not ok then return false,why end
    if not cross(zone,center,Enum.KeyCode.W) then return false,"Entrance not confirmed" end
    end
    report("Walking to the nurse")
    ok,why=walk(center,tile(center,desk.x,desk.y+1))
    if not ok then return false,why end
    local function safe()
        return onMap(center) and not chestBlocked()
    end
    key(Enum.KeyCode.W,.065,safe)
    local c=getCanvas()
    local prompt=c:FindFirstChild("AvisoInteracao")
    if not prompt or not prompt.Visible or not safe() then return false,"No interaction at desk" end
    report("Waiting for nurse")
    key(Enum.KeyCode.E,.08,safe)
    local confirmed=false
    local last,quiet=nil,0
    local deadline=os.clock()+30
    while allowed() and onMap(center) and os.clock()<deadline do
        task.wait(.12)
        local d=c:FindFirstChild("Dialog")
        if not d then return false,"Dialog unavailable" end
        for _,n in ipairs({"Escolha","Confirmar","AprenderGolpe"}) do
            local v=d:FindFirstChild(n)
            if v and v.Visible then return false,"Manual choice needed" end
        end
        local dia=d:FindFirstChild("Dialogo")
        local box=dia and dia:FindFirstChild("Caixa")
        if box and dia.Visible and box.Visible then
            quiet=0
            local arrow=box:FindFirstChild("Seta",true)
            if arrow and arrow.Visible then
                local text=letters(box)
                -- English pixel text: "All done! Your team is fully rested."
                if text:find("1:67,180:94,180:94,127:94,14:94,1:94,485:67,304:94,309:67,14:94,49:94,27:94,187:94,485:67,461:67,498:67,164:94,38:94,140:94,49:94,180:94,180:94,237:94,27:94,485:67,38:94,187:94,485:67,127:94",1,true) then
                    confirmed=true
                end
                if text~=last then
                    last=text
                    key(Enum.KeyCode.E,.08,function() return onMap(center) and box.Visible and arrow.Visible end)
                end
            end
        elseif confirmed then
            quiet=quiet+1
            if quiet>=9 and safe() then
                matchup.empty={}
                local rec={event="zone_nurse",zoneSchema=1,confirmed=true,zone=center}
                matchup.history:zoneRecord(matchup.history,rec)
                matchup.history:event("zone_nurse",{zoneSchema=1,confirmed=true,zone=center})
                if inside then return true,"HP and PP restored at center" end
                report("HP and PP restored. Returning")
                local returned,reason=leave(center,zone,saved)
                if not returned then return false,"Healed. Return stopped: "..tostring(reason) end
                if startZone then
                    report("Returning to Coral Hill")
                    local reached,why=walk(zone,tile(zone,returnLink.x,returnLink.y-1))
                    if not reached then return false,why end
                    if not cross(zone,startZone,Enum.KeyCode.S) then return false,"Coral Hill entrance not confirmed" end
                    reached,why=walk(startZone,startingPoint)
                    if not reached then return false,why end
                end
                return true,"Healed and back at start"
            end
        end
    end
    return false,confirmed and "Healed. Check dialogue" or "Heal not confirmed"
end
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
local function watchBattle()
    if os.clock()<watchAt then return false end
    watchAt=os.clock()+.35
    local c=getCanvas()
    local battle=c and c:FindFirstChild("Battle")
    if not battle then return false end
    if control.training() then inFight=false return false end
    if control.raid(battle) then inFight=false return false end
    if visible(battle:FindFirstChild("Batalha")) then
        inFight=true
    elseif inFight then
        if control.farm then control.retryAt=os.clock()+.85 control.stalls=0 end
        inFight=false
    end
    return false
end

-- Follow only a tracked destination or a physical quest marker.

local questAt,questSerial=0,0
local lastGoal,repeats,questNote=nil,0,"Tracking objective"
local questButton=button(body,"Quest",14,340,166,32,"Auto Quest: Off   [F7]",rail)
local function questReport(text)
  questNote=text
  if alive then show(text) log("Quest: "..text) end
end
local visits,approaches={},{}
local stage,recheck,errors=nil,0,0
local function setQuest(on)
  if on and control.travel then control.stopTravel() end
  if on and control.rift then control.setRift(false) end
  if on and control.farm then control.setFarm(false) end
  questSerial=questSerial+1
  visits,approaches={},{}
  stage,recheck,errors=nil,0,0
  questOn=on
  questAt=0
  lastGoal=nil repeats=0
  questButton.Text=on and "Auto Quest: On   [F7]" or "Auto Quest: Off   [F7]"
  questButton.TextColor3=on and mint or ink
  if not enabled then questNote="Tracking objective" return end
  questReport(on and "Tracking objective" or "Quest stopped")
end
questButton.MouseButton1Click:Connect(function() setQuest(not questOn) end)
glyphMap[520]=":"
local function questCount(signature)
  local chars={}
  for n in signature:gmatch("%d+") do
    chars[#chars+1]=digits[tonumber(n)] or " "
  end
  local a,b=table.concat(chars):match("(%d+)/(%d+)%s*$")
  if a and tonumber(b)>0 then return tonumber(a),tonumber(b) end
end
local lastCount
local function destination(c)
  local menu=c:FindFirstChild("Menu")
  local objective=menu and menu:FindFirstChild("Objetivo")
  if not visible(objective) then return nil end
  local nextName,track
  local signature={}
  for _,v in ipairs(objective:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) then
      local s=word(v,digits)
      -- Decode punctuation and accents on destination lines only.
      if not s then
        local chars={}
        for _,im in ipairs(v:GetChildren()) do
          if im:IsA("ImageLabel") and im.Visible then
            local o=im.ImageRectOffset
            local ch=glyphMap[o.X] or digits[o.X] or ({[568]="'",[660]="é"})[o.X]
            if o.Y~=0 or not ch then chars={} break end
            chars[#chars+1]=ch
          end
        end
        local line=table.concat(chars)
        s=line:match("^next:") and line or ""
      end
      if s=="track:on" then track=true end
      local nextMap=s:match("^next:(.+)")
      if nextMap then nextName=nextMap
      elseif s~="track:on" and s~="objective" then
        for _,im in ipairs(v:GetChildren()) do
          if im:IsA("ImageLabel") and im.Visible and im.ImageRectOffset.Y==0 then
            signature[#signature+1]=im.ImageRectOffset.X
          end
        end
      end
    end
  end
  if track then return nextName or "",table.concat(signature,",") end
end
local function questMarker()
  local folder=workspace:FindFirstChild("AA_Missao")
  local marker=folder and folder:FindFirstChild("Marcador")
  if marker and marker:IsA("BasePart") then return marker end
end
local function routeQuest(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross)
  local zone
  for _,m in ipairs(workspace:GetChildren()) do
    local id=m.Name:match("^Mapa3D_(.+)")
    if id and origins[id] and maps[id] and onMap(id) then zone=id break end
  end
  if not zone then return "Waiting for map" end
  local c=getCanvas()
  if zone=="sab_estaleiro" then
    local entities=workspace:FindFirstChild("Entidades3D")
    local guard=entities and entities:FindFirstChild("SabPacifista")
    local face=guard and guard:FindFirstChild("HumanoidRootPart")
    local function coords()
      local delta=(root.Position-origins[zone])/4
      return math.floor(delta.X),delta.Z
    end
    local x,z=coords()
    local marker=questMarker()
    local south=not marker or marker.Position.Z>=root.Position.Z-4
    if face and south and x>=20 and x<=23 and z>=1 and z<11 then
      local function safe()
        return allowed() and onMap(zone) and face.Parent==guard and guard.Parent==entities
          and not chestBlocked() and not GuiService.MenuIsOpen
      end
      local function crossing()
        local col,row=coords()
        return safe() and col>=20 and col<=23 and row>=1 and row<11 and face.CFrame.LookVector.X>.85
      end
      report("Waiting for Pacifista to look away")
      local deadline=os.clock()+9
      local seen=false
      while safe() and os.clock()<deadline do
        if face.CFrame.LookVector.X<-.85 then seen=true end
        if seen and crossing() then
          task.wait(.18)
          if crossing() then
            report("Crossing Grove 46")
            key(Enum.KeyCode.S,3,crossing,true)
            local _,after=coords()
            matchup.history:event("quest_action",{zone=zone,action="pacifista_cross",from=z,to=after})
            return "Interrupted"
          end
        end
        task.wait(.04)
      end
      return "Checking Pacifista direction"
    end
  end
  local mirrors=zone=="ponte_ondas" and workspace:FindFirstChild("AA_EspelhosGelo")
  if mirrors and #mirrors:GetChildren()==8 then
    local function safe()
      return allowed() and mirrors.Parent==workspace and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen
    end
    while safe() do
      local target
      for _,v in ipairs(mirrors:GetChildren()) do
        if v.Name:match("^Espelho[1-8]$") and v:IsA("BasePart") and v.Transparency<.24 and v.Color.B-v.Color.R>.45 then
          target=v break
        end
      end
      if not target then task.wait(.04)
      else
        if control.lastMirror~=target then
          control.lastMirror=target
          report("Ice mirrors / "..target.Name:sub(8))
          matchup.history:event("quest_action",{zone=zone,action="follow_blue_mirror",mirror=target.Name})
        end
        local delta=target.Position-root.Position
        local horizontal=math.abs(delta.X)>math.abs(delta.Z)
        local distance=horizontal and delta.X or delta.Z
        local direction=horizontal and (distance<0 and Enum.KeyCode.A or Enum.KeyCode.D) or (distance<0 and Enum.KeyCode.W or Enum.KeyCode.S)
        if math.abs(distance)>1.6 then
          key(direction,.38,function()
            if not safe() or target.Parent~=mirrors or target.Transparency>=.28 then return false end
            local d=target.Position-root.Position
            return (horizontal and d.X or d.Z)*math.sign(distance)>1.15
          end,true)
        else task.wait(.04) end
      end
      if #mirrors:GetChildren()~=8 then break end
    end
    control.lastMirror=nil
    return "Interrupted"
  end
  local dest,objective=destination(c)
  local marker=questMarker()
  if dest==nil then return "Waiting for objective tracking" end
  local count,total=questCount(objective)
  local progress=count and (count.."/"..total)
  if progress and progress~=lastCount then report("Objective progress "..progress) end
  lastCount=progress
  local md,origin=maps[zone],origins[zone]
  local function grid(pos)
    return math.floor((pos.X-origin.X)/4),math.floor((pos.Z-origin.Z)/4)
  end
  local sx,sz=grid(root.Position)
  -- The south bridge opens after Jinbe. Static routes still exclude the canal.
  if zone=="dojo_gyojin" and dest=="fish-manisland" and sx==12 and sz>=12 and sz<=22 then
    report("Crossing the dojo bridge to Fish-Man Island")
    local function clear()
      return allowed() and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen
        and select(1,destination(getCanvas()))==dest
    end
    key(Enum.KeyCode.S,3.5,clear,true)
    return onMap(zone) and "Checking dojo exit" or "Entered Fish-Man Island"
  end
  if zone=="dojo_gyojin" and objective and objective:find("143,324,428,354,300,433,409,300,151,417,394,300,119,346,378,378,428,300",1,true) then
    local function clear() return allowed() and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen end
    local function move(k,n)
      local sign=(k=="W" or k=="A") and -1 or 1
      local function distance()
        local p=(root.Position-origin)/4
        return sign*(n-((k=="A" or k=="D") and p.X or p.Z))
      end
      local last,at=distance(),os.clock()
      local function check()
        local d=distance()
        if d<last-.08 then last,at=d,os.clock() end
        return clear() and d>.1 and os.clock()-at<.65
      end
      if check() then key(Enum.KeyCode[k],6,check,true) task.wait(.12) end
      return clear() and math.abs(distance())<.38
    end
    local function align(x,z)
      local p=(root.Position-origin)/4
      return move(p.X>x and "A" or "D",x) and move(p.Z>z and "W" or "S",z)
    end
    local function talk()
      if key(Enum.KeyCode.W,.09,clear) then key(Enum.KeyCode.E,.1,clear) end
    end
    report("Following the dojo tide channels")
    if sz>=18 and sx<14 then
      if sz>20 then move("W",19.5)
      elseif align(13.5,19.5) and not move("D",14.5) and clear() and align(10.5,19.5) then talk() end
    elseif sx==2 or (sz==15 and sx<17) then
      if sz<15 then move("S",15.5) else move("D",19.5) end
    elseif sx>=17 and sz>=15 then
      if align(19.5,15.5) then move("W",5.5) end
    elseif sx==19 and sz>=6 then move("W",5.5)
    elseif sx>=17 and sz<=5 then
      if move("S",5.5) and align(18.5,5.5) then move("S",7.5) end
    elseif sx==18 and sz==6 then move("S",7.5)
    elseif sz==7 and sx>8 then move("A",8.5)
    elseif sx==8 and sz>=7 and sz<10 then move("S",10.5)
    elseif sz==10 and sx>=7 and sx<=8 then move("A",6.5)
    elseif sx>=3 and sx<=6 and sz>=10 and sz<=12 then
      if align(6.5,12.5) and not move("D",10.5) and clear() and move("W",10.5) and align(4.5,10.5) then move("W",9.5) end
    elseif sx>=3 and sx<=6 and sz<=5 then
      if move("A",3.5) and align(3.5,4.5) and not move("A",2.5) and clear() and align(3.5,4.5) then talk() end
    elseif sz==12 and sx>=7 and sx<10 then move("D",10.5)
    elseif sx>=10 and sx<=13 and sz>=10 and sz<=12 then
      if align(11.5,11.5) then talk() end
    else task.wait(.35) end
    return "Interrupted"
  end
  if zone=="sab_estaleiro" and sz>=11 and sz<30 and objective and objective:find("9,332,417,316,440,433,409,300,332,300,339,417,316,433,324,135,285,464,428,300,417,440,409",1,true) then
    report("Taking resin to Rayleigh")
    if sz<28 then
      local reached,why=walk(zone,tile(zone,21,27))
      if not reached then return why or "Interrupted" end
    end
    local function clear() return allowed() and onMap(zone) and not chestBlocked() end
    if clear() then
      matchup.history:event("quest_action",{zone=zone,action="coating_dock"})
      key(Enum.KeyCode.S,1,function() return clear() and (root.Position.Z-origin.Z)/4<29.25 end,true)
      if clear() and (root.Position.Z-origin.Z)/4>=29 then key(Enum.KeyCode.E,.09,clear) end
    end
    return "Interrupted"
  end
  local dirs={{0,-1,"up",Enum.KeyCode.W},{0,1,"down",Enum.KeyCode.S},{1,0,"right",Enum.KeyCode.D},{-1,0,"left",Enum.KeyCode.A}}
  local best
  local function gateAt(x,z)
    for _,v in ipairs(md.triggers or {}) do
      local id=v.id or ""
      if v.x==x and v.y==z and not id:find("portal",1,true)
        and (id:find("porta",1,true) or id:find("entrada",1,true)) then return id end
    end
  end
  local function consider(x,z,dir,link,priority)
    local ax,az=x-dir[1],z-dir[2]
    if ax<0 or ax>=md.w or az<0 or az>=md.h then return end
    local gate=link and gateAt(ax,az)
    if gate then
      while gateAt(ax,az)==gate and (ax~=sx or az~=sz) do
        ax,az=ax-dir[1],az-dir[2]
      end
    elseif link then
      for _,trigger in ipairs(md.triggers or {}) do
        if trigger.x==ax and trigger.y==az then
          ax,az=ax-dir[1],az-dir[2]
          break
        end
      end
    end
    if ax<0 or ax>=md.w or az<0 or az>=md.h then return end
    -- Cutscene actors still occupy the three approach cells in MapData.
    if zone=="ryugu_trono" and link and link.to=="ryugu" and az==16 and sz<16 then az=15 end
    local path=plan(md,sx,sz,ax,az,{})
    if path then
      local side=ax..","..az
      local cost=#path+priority+50000*(approaches[side] or 0)
      if not best or cost<best.cost then
        best={span=math.abs(x-ax)+math.abs(z-az),side=side,x=x,z=z,ax=ax,az=az,key=dir[4],link=link,cost=cost}
      end
    end
  end
  local mx,mz
  if marker then mx,mz=grid(marker.Position) end
  local current=table.concat({zone,dest,objective,mx or "-",mz or "-"},"/")
  if current~=stage or (recheck>0 and os.clock()>=recheck) then
    if current~=stage and matchup.history and matchup.history.event then
      local function describe(sig)
        return (sig:gsub("%d+",function(n)
          local k=tonumber(n)
          return glyphMap[k] or digits[k] or (k==499 and "." or "?")
        end):gsub(",",""))
      end
      local previousZone,prior=(stage or ""):match("^([^/]+)/[^/]*/([^/]+)/")
      if prior and prior~="" and objective~="" and prior~=objective then
        matchup.history:event("quest_objective_changed",{from=describe(prior),to=describe(objective),previousZone=previousZone,zone=zone,x=sx,y=sz})
      end
      matchup.history:event("quest_stage",{zone=zone,goal=dest,objective=objective,description=describe(objective),x=sx,y=sz,markerX=mx,markerY=mz,previous=stage})
    end
    stage,recheck,lastGoal,repeats=current,0,nil,0
    visits,approaches={},{}
  end
  local function unchanged()
    local name,sig=destination(c)
    return name==dest and sig==objective
  end
  local function retryLater(reason)
    if recheck==0 then recheck=os.clock()+20 end
    return reason.." - automatic retry pending"
  end
  -- Work backwards from the tracked title to rank reachable first doors.
  local hops={}
  local westbound=zone:match("^tsukimi_") and objective:find("135,324,346,433,300,207,221,499",1,true)
  if (dest~="" or westbound) and not marker then
    local incoming,queue={},{}
    local goalTitle=dest
    -- A mountain label may omit the floor. Follow the westbound quest through it.
    if westbound then goalTitle="route04"
    elseif dest=="mt.tsukimi" and zone=="route05" then goalTitle="mt.tsukimib2f" end
    for id,m in pairs(maps) do
      if origins[id] and type(m)=="table" then
        if id~=zone and plain(m.title or id)==goalTitle then
          hops[id]=0 queue[#queue+1]=id
        end
        if id~=zone then
          for _,links in ipairs({m.exits or {},m.warps or {}}) do
            for _,edge in ipairs(links) do
              if edge.to and edge.to~=zone then
                incoming[edge.to]=incoming[edge.to] or {}
                incoming[edge.to][id]=true
              end
            end
          end
        end
      end
    end
    local head=1
    while head<=#queue do
      local id=queue[head] head=head+1
      for prev in pairs(incoming[id] or {}) do
        if not hops[prev] then hops[prev]=hops[id]+1 queue[#queue+1]=prev end
      end
    end
  end
  if zone=="route01" and dest=="wisteriavillage" then hops.glicinias=0 end
  -- After a return to town, the U.S.J. trip requires the school bus.
  local transfer
  if (zone=="noah" or not marker) and objective=="17,428,417,308,386,433,409,300,103,324,285,409,568,339,293,409,285,417,316,339,386,300,402,324,332,300,417,433,402,285,428,428,339,508" then
    if zone=="noah" and sz>8 then
      report("Climbing Noah's chains")
      local reached,why=walk(zone,tile(zone,12,9),Enum.KeyCode.W)
      if not reached then return why or "Interrupted" end
      key(Enum.KeyCode.W,.6,function()
        return allowed() and onMap(zone) and not chestBlocked() and not GuiService.MenuIsOpen
      end)
      return "Checking Noah's deck"
    elseif zone=="gyojin" or zone=="mar_floresta" then
      return "Noah timed out / waiting for climb restart"
    end
  end
  -- The palace rescue has no next-map label or marker.
  if not marker and objective=="151,300,428,428,71,417,316,386,300,285,433,433,409,300,409,417,394,300,324,346,433,433,409,285,433,433,409,300,448,332,417,316,293,300,339,285,332,300,402,332,300,300,499" then
    local nextZone=({ryugu_trono="ryugu",ryugu="ryugu_oeste",ryugu_oeste="ryugu_tunel",ryugu_tunel="gyo_int_coral",gyo_int_coral="gyojin",gyojin="mar_floresta"})[zone]
    if nextZone then hops={[nextZone]=0}
    elseif zone=="mar_floresta" then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="jinbe_floresta" then
          transfer="Jinbe" mx,mz=npc.x,npc.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
        end
      end
    end
  end
  if objective=="119,417,293,421,464,324,346,332,448,285,332,433,316,300,332,285,433,119,332,324,402,499,57,285,316,285,568,339,428,285,386,499" then
    if zone=="quarto" then hops.casa=0
    elseif zone=="casa" then hops.akari=0
    elseif zone=="akari" then hops.lab=0
    elseif zone=="lab" then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="prof" then
          transfer="Prof. Hana" mx,mz=npc.x,npc.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
        end
      end
    end
  end
  if not marker and dest=="" and objective=="49,300,433,433,324,433,409,300,17,300,316,433,332,285,428,119,428,285,378,285,508" then
    if zone=="musutafu" then hops.ua=0
    elseif zone=="usj_fora" then hops.usj_praca=0
    elseif zone=="usj_praca" then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="usj_shigaraki" then
          transfer="Shigaraki" mx,mz=npc.x,npc.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
          break
        end
      end
    elseif zone=="ua" then
      for _,sign in ipairs(md.signs or {}) do
        if sign.id=="ua_onibus" then
          transfer=true mx,mz=sign.x,sign.y
          for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="up" and 0 or 100) end
          break
        end
      end
    end
  end
  -- The tracker hides the marker as soon as the player reaches the north road.
  if zone=="hosu" and not marker and sx>=28 and sx<=30 and sz<=7
    and objective:find("135,324,346,433,300,207,277",1,true) then
    hops.route09=0
    if sz>=5 and sx==29 then
      best={here=true,side="north",key=Enum.KeyCode.W,officer=true,cost=math.huge}
      transfer="North road"
    end
  end
  -- Both forest maps have the same display title. Use the forward exit.
  if not marker and objective=="17,332,324,339,339,433,409,300,9,300,285,339,433,41,324,332,300,339,433,285,316,394,332,300,285,293,409,433,409,300,428,324,394,440,300,499" then
    if zone=="mata_sul" then hops={mata_norte=0}
    elseif zone=="mata_norte" then hops={mata_alojamento=0} end
  end
  if zone:match("^center_") and not marker and dest=="" then
    for _,exit in ipairs(md.exits or {}) do
      if exit.dir=="down" and exit.to and maps[exit.to] then hops[exit.to]=0 end
    end
  end
  -- Both gatehouses share a title. The Konoha objective travels north.
  local storyLink
  if objective=="41,417,316,394,285,362,285,464,433,409,332,324,346,440,409,95,433,499,151,339,346,421,417,308,417,499" and not marker then
    storyLink=({tsukimi_1f="tsukimi_b1f",tsukimi_b1f="tsukimi_b2f",tsukimi_b2f="route05"})[zone]
    if storyLink then hops={[storyLink]=0} end
  end
  if objective=="135,300,448,324,332,433,386,285,293,421,433,324,433,409,300,57,324,421,285,440,300,499" then
    storyLink=({ponte_ondas="costa_ondas",costa_ondas="estrada_ondas",estrada_ondas="konoha"})[zone]
    if storyLink then hops={[storyLink]=0} end
  end
  if objective=="17,332,324,339,339,433,409,300,175,417,339,433,300,332,417,285,41,324,332,300,339,433,433,324,79,324,316,324,409,285,499" then
    storyLink=({gate_bosque_s="route02",route02="gate_bosque_n",gate_bosque_n="route02n"})[zone]
    if storyLink then hops={[storyLink]=0} end
  end
  for _,list in ipairs({md.exits or {},md.warps or {}}) do
    for _,link in ipairs(list) do
      local target=maps[link.to]
      if target and origins[link.to] then
        for _,dir in ipairs(dirs) do
          if dir[3]==link.dir then
            local marked=mx==link.x and mz==link.y
            -- A wide exit may have a guard zone on the marked lane.
            if marker and mx and mz and list==md.exits and not marked
              and math.abs(mx-link.x)+math.abs(mz-link.y)==1
              and (mx-link.x)*dir[1]+(mz-link.y)*dir[2]==0 then
              for _,lane in ipairs(list) do
                if lane.x==mx and lane.y==mz and lane.dir==link.dir and lane.to==link.to then
                  marked=true break
                end
              end
            end
            -- A tracker can indicate the walkable landing directly before a doorway.
            if marker and not marked and mx==link.x-dir[1] and mz==link.y-dir[2] then
              local occupied=false
              for _,list2 in ipairs({md.npcs or {},md.signs or {},md.triggers or {}}) do
                for _,v in ipairs(list2) do
                  if v.x==mx and v.y==mz then occupied=true end
                end
              end
              if not occupied then marked=true end
            end
            local gate=marker and gateAt(mx,mz)
            if gate and not marked then
              local x,z=link.x-dir[1],link.y-dir[2]
              while gateAt(x,z)==gate do
                if x==mx and z==mz then marked=true break end
                x,z=x-dir[1],z-dir[2]
              end
            end
            if (marked and not storyLink) or hops[link.to] then
              local priority=(hops[link.to] or 0)*10000
              local ax,az=link.x-dir[1],link.y-dir[2]
              local k=az*md.w+ax+1
              if list==md.warps and md.solid and (ax<0 or az<0 or ax>=md.w or az>=md.h or md.solid:sub(k,k)=="1") then
                -- Warp direction can describe the arrival facing, not the walkable approach.
                for _,other in ipairs(dirs) do
                  if other~=dir then consider(link.x,link.y,other,link,priority) end
                end
              else consider(link.x,link.y,dir,link,priority) end
            end
          end
        end
      end
    end
  end
  if zone=="center_konoha" and objective=="57,300,285,428,464,324,346,332,433,300,285,308,285,433,433,409,300,79,324,316,324,409,285,1,316,417,308,324,316,17,300,316,433,300,332,499" then
    transfer="Konoha nurse" best=nil
    for _,desk in ipairs(md.signs or {}) do
      if desk.id=="heal" then
        for _,dir in ipairs(dirs) do
          if dir[3]=="up" then consider(desk.x,desk.y,dir,nil,desk.x==6 and 0 or 10) end
        end
      end
    end
    if best then mx,mz=best.x,best.z end
  end
  if zone=="center_glicinias" and objective:find("151,285,421,300,433,409,300,417,316,293,300,316,339,300,433,324,103",1,true)==1 then
    for _,npc in ipairs(md.npcs or {}) do
      if npc.id=="enfermeira_glic" then
        transfer="Nurse Aoi" mx,mz=npc.x,npc.y best=nil
        for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,dir[3]=="left" and 0 or 100) end
      end
    end
  end
  if count and count>=total and not marker and not best then return "Waiting for next objective" end
  -- The static map retains the police line even after the story opens the road.
  if zone=="hosu" and marker and mz==1 and mx>=28 and mx<=30 and not best then
    for _,exit in ipairs(md.exits or {}) do
      if exit.to=="route09" and exit.dir=="up" and maps[exit.to] and origins[exit.to] then
        consider(exit.x,exit.y,dirs[1],exit,math.abs(exit.x-mx))
      end
    end
    if not best and sx==29 and sz>=5 and sz<=7 then
      best={here=true,side="north",key=Enum.KeyCode.W,officer=true,cost=math.huge}
    end
    if not best then
      for _,npc in ipairs(md.npcs or {}) do
        if npc.id=="hosu_policial2" then
          consider(npc.x,npc.y,dirs[1],nil,0)
          if best then best.officer=true end
          break
        end
      end
    end
  end
  -- Some counter objectives mark the interaction tile next to a character.
  if marker and not best then
    for _,trigger in ipairs(md.triggers or {}) do
      local id=trigger.id or ""
      if trigger.x==mx and trigger.y==mz and (id:find("porta",1,true) or id:find("entrada",1,true)
        or (zone=="ponte_ondas" and id:match("^ond_")))
        and not id:find("portal",1,true) and md.solid and md.solid:sub(mz*md.w+mx+1,mz*md.w+mx+1)=="0" then
        for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,0) end
        if best then best.gate=true end
        break
      end
    end
  end
  if progress and marker and not best then
    local facing
    for _,npc in ipairs(md.npcs or {}) do
      if npc.x==mx and npc.y==mz then facing=false break end
      for _,dir in ipairs(dirs) do
        if npc.x==mx+dir[1] and npc.y==mz+dir[2] then
          if facing==nil then facing=dir else facing=false end
        end
      end
    end
    if facing then consider(mx+facing[1],mz+facing[2],facing,nil,-5) end
  end
  if marker and not best and sx==mx and sz==mz and visible(c:FindFirstChild("AvisoInteracao")) then
    best={x=mx,z=mz,ax=sx,az=sz,side="here",here=true}
  end
  if marker and not best then
    -- A single beast can span several neighboring Read tiles.
    local group
    for _,s in ipairs(md.signs or {}) do
      if s.x==mx and s.y==mz and s.id and s.id:match("^mata_fera%d+$") then group=s.id end
    end
    if group then
      for _,s in ipairs(md.signs) do
        if s.id==group then
          for _,dir in ipairs(dirs) do
            local inside=false
            for _,other in ipairs(md.signs) do
              if other.id==group and other.x==s.x-dir[1] and other.y==s.y-dir[2] then inside=true break end
            end
            if not inside then consider(s.x,s.y,dir,nil,0) end
          end
        end
      end
    else
      for _,dir in ipairs(dirs) do consider(mx,mz,dir,nil,0) end
    end
  end
  if not best and not marker then
    local folder=workspace:FindFirstChild("AA_Missao")
    local arrow=folder and folder:FindFirstChild("Seta")
    local face=arrow and arrow:FindFirstChild("SurfaceGui")
    local img=face and face.Enabled and face:FindFirstChild("Img")
    if img and img.Visible then
      local a=math.rad(img.Rotation)
      local dx,dz=-math.cos(a),-math.sin(a)
      local id=zone.."/"..sx..","..sz
      if (visits[id] or 0)>=3 then return retryLater("Arrow route stalled") end
      for _,links in ipairs({md.warps or {},md.exits or {}}) do
        for _,link in ipairs(links) do
          for _,dir in ipairs(dirs) do
            if link.dir==dir[3] and ((sx+dir[1]==link.x and sz+dir[2]==link.y)
              or (sx+2*dir[1]==link.x and sz+2*dir[2]==link.y and links==md.exits))
              and dx*dir[1]+dz*dir[2]>.96 and maps[link.to] and origins[link.to] then
              visits[id]=(visits[id] or 0)+1
              if not allowed() or chestBlocked() or not unchanged() then return "Checking objective" end
              if cross(zone,link.to,dir[4]) then return "Entered "..(maps[link.to].title or link.to) end
              return "Waiting for map transition"
            end
          end
        end
      end
      local score,gx,gz=0
      for n=3,1,-1 do
        local x,z=sx+math.floor(dx*n+.5),sz+math.floor(dz*n+.5)
        if x>=0 and x<md.w and z>=0 and z<md.h then
          local path=plan(md,sx,sz,x,z,{})
          if path and #path<=n+2 then
            local value=(x-sx)*dx+(z-sz)*dz-.2*#path-(visits[zone.."/"..x..","..z] or 0)
            if value>score then score,gx,gz=value,x,z end
          end
        end
      end
      if not gx then
        -- Try a sideways step around a wall instead of walking into it.
        for _,dir in ipairs(dirs) do
          local x,z=sx+dir[1],sz+dir[2]
          local dot=dx*dir[1]+dz*dir[2]
          if x>=0 and x<md.w and z>=0 and z<md.h and dot>-.5 and not visits[zone.."/"..x..","..z] then
            local path=plan(md,sx,sz,x,z,{})
            if path and #path==1 then gx,gz=x,z break end
          end
        end
      end
      if gx then
        visits[id]=(visits[id] or 0)+1
        if questNote~="Following quest arrow" then report("Following quest arrow") end
        local ok,msg=walk(zone,tile(zone,gx,gz))
        return ok and "Following quest arrow" or msg
      end
    end
  end
  if best then visits={} end
  if marker and not best and recheck==0 then recheck=os.clock()+20 end
  if marker and not best then return "Quest marker blocked. Rechecking path" end
  if not best then return dest~="" and ("No mapped route to "..dest) or "Waiting for a quest marker" end
  local goal=stage
  if goal~=lastGoal then lastGoal=goal repeats=0 end
  if repeats>=3 and not (best.here and not approaches.here) then return retryLater("Objective unchanged") end
  repeats=repeats+1
  approaches[best.side]=(approaches[best.side] or 0)+1
  if matchup.history and matchup.history.event then
    matchup.history:event("quest_route",{zone=zone,goal=dest,objective=objective,fromX=sx,fromY=sz,
      x=best.x,y=best.z,approachX=best.ax,approachY=best.az,door=best.link and best.link.to,action=transfer or (best.link and "cross" or "marker")})
  end
  report(best.officer and "Following Hosu north road" or best.link and ("Going to "..(maps[best.link.to].title or best.link.to)) or (transfer=="Shigaraki" and "Approaching Shigaraki" or "Approaching quest marker"))
  local ok,msg=true,nil
  if not best.here then
    local approach=tile(zone,best.ax,best.az)
    if best.officer then
      local path=plan(md,sx,sz,best.ax,best.az,{})
      if path and #path>6 then
        ok,msg=walk(zone,tile(zone,path[6].x,path[6].z))
        repeats=math.max(0,repeats-1)
        return ok and "Approaching Hosu officer" or msg
      end
    end
    ok,msg=walk(zone,approach,(best.link or best.gate) and best.key)
  end
  if not ok then
    if msg=="Interrupted" then repeats=math.max(0,repeats-1) end
    return msg
  end
  local function canAct()
    return allowed() and onMap(zone) and not chestBlocked() and unchanged()
  end
  if not canAct() then return "Checking objective" end
  if best.link then
    if cross(zone,best.link.to,best.key,best.span) then return "Entered "..(maps[best.link.to].title or best.link.to) end
    return "Waiting for map transition"
  end
  local function sameTarget()
    local m=questMarker()
    if transfer then return transfer=='Nurse Aoi' or transfer=='Konoha nurse' or not m end
    if not m then return false end
    local x,z=grid(m.Position)
    return x==mx and z==mz
  end
  if not sameTarget() then return "Objective moved" end
  if best.gate then
    local function entering()
      if not allowed() or not onMap(zone) or chestBlocked() then return false end
      local x,z=grid(root.Position)
      return x~=mx or z~=mz
    end
    key(best.key,.55,entering)
    for i=1,12 do
      if not allowed() or not onMap(zone) or chestBlocked() then return "Checking entrance transition" end
      task.wait(.1)
    end
    if not canAct() or not sameTarget() then return "Checking objective" end
    local x,z=grid(root.Position)
    if x~=mx or z~=mz then return "Rechecking entrance" end
  elseif not best.here then key(best.key,.09,canAct) task.wait(.18) end
  if not canAct() or not sameTarget() then return "Checking objective" end
  local prompt=c:FindFirstChild("AvisoInteracao")
  if visible(prompt) then
    for _,v in ipairs(prompt:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) then
        local s=word(v)
        if (transfer~="Shigaraki" or s=="talk") and (s=="talk" or s=="read" or s=="interact" or s=="open" or (progress and (s=="collect" or s=="rescue" or s=="inspect" or s=="challenge"))) then
          if key(Enum.KeyCode.E,.09,canAct) then
            matchup.history:event("quest_interact",{zone=zone,prompt=s,x=mx,y=mz,objective=objective})
          end
          return "Interacting with quest target"
        end
      end
    end
    return "Unrecognized interaction"
  end
  if best.officer and sameTarget() then
    local function north()
      if not canAct() or not sameTarget() or visible(c:FindFirstChild("AvisoInteracao")) then return false end
      local x,z=grid(root.Position)
      return x==29 and z>3
    end
    if north() then key(Enum.KeyCode.W,1.25,north) end
    return "Checking Hosu north road"
  end
  if transfer=="Shigaraki" then return "Checking for Shigaraki talk prompt" end
  if best.key and not best.gate then
    key(best.key,.22,canAct)
    -- Give the interaction hint time to appear on a walkable target.
    for i=1,6 do
      if not canAct() or not sameTarget() or visible(c:FindFirstChild("AvisoInteracao")) then break end
      task.wait(.08)
    end
  end
  return "Checking quest progress"
end
control.storyRoute=routeQuest
function control.storyTutorial(c)
  if not questOn or not c or not PlayerGui.FindFirstChild then return false end
  local screen=PlayerGui:FindFirstChild("AA_Tutorial")
  local label=screen and screen:FindFirstChild("TextLabel")
  if not label or not screen.Enabled or not label.Visible or not workspace:FindFirstChild("Mapa3D_route01") then return false end
  local prompt=label.Text
  if prompt~="Open the BAG!" and prompt~="Open the Orbe pocket!" and prompt~="Now throw it!" then return false end
  if busy or UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or os.clock()<(control.lessonAt or 0) then return true end
  control.lessonAt=os.clock()+1
  local menu=c:FindFirstChild("Menu")
  local bag=menu and menu:FindFirstChild("Mochila")
  local p=visible(bag) and bag:FindFirstChild("Painel")
  local b
  if prompt=="Open the BAG!" then
    local d=c:FindFirstChild("Dialog")
    for _,v in ipairs(buttons(d and d:FindFirstChild("Acoes"))) do
      if letters(v)=="14:67,1:67,79:67" then b=v break end
    end
  elseif prompt=="Open the Orbe pocket!" then
    b=p and p:FindFirstChild("Bolso_ball")
  else
    local inset=p and p:FindFirstChild("inset")
    local list=inset and inset:FindFirstChild("Lista")
    local item=list and list:FindFirstChild("Item_orbe_suprema")
    if not visible(item) or control.thrownLesson==screen then return true end
    for _,v in ipairs(list:GetChildren()) do
      if v~=item and v.Name:match("^Item_") and visible(v) then return true end
    end
    control.thrownLesson=screen
    task.delay(.08,control.key(Enum.KeyCode.Z))
    matchup.history:event("quest_action",{action="yuki_tutorial_throw",zone="route01"})
    return true
  end
  if b and ready(b) and not control.pointerBusy() then
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
    task.delay(.08,control.press("mouse",function(down) VIM:SendMouseButtonEvent(xy.X,xy.Y,0,down,game,0) end))
    matchup.history:event("quest_action",{action=prompt,zone="route01"})
  end
  return true
end
local function handleQuest()
  if questBusy then return true end
  if not questOn or not enabled or chestBusy or busy or os.clock()<questAt then return false end
  local c=getCanvas()
  local menu=c and c:FindFirstChild("Menu")
  if c and workspace:FindFirstChild("Mapa3D_dojo_gyojin") then
    local d=c:FindFirstChild("Dialog")
    local choice=d and d:FindFirstChild("Escolha")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local line=visible(box) and letters(box)
    local lever=line=="192:67,49:94,180:94,180:94,187:94,151:94,485:67,180:94,485:67,62:94,485:67,27:94,309:94"
    local jinbe=line=="114:67,164:94,1:94,114:94,485:67,218:67,485:67,461:67,127:94,237:94,309:94"
    if visible(choice) and (lever or jinbe) and not control.purchaseHold then
      for _,v in ipairs(buttons(choice:FindFirstChild("Menu"))) do
        if ready(v) and letters(v)=="309:67,53:67,231:67" then
          questAt=os.clock()+1
          if control.buttonAction(v) then matchup.history:event("quest_action",{action=lever and "pull_tide_lever" or "challenge_jinbe"}) end
          return true
        end
      end
    end
  end
  local resin=menu and menu:FindFirstChild("ResinaMinigame")
  if visible(resin) then
    local field=resin:FindFirstChild("Campo",true)
    local gold=field and field:FindFirstChild("Dourada")
    if gold and gold:IsA("ImageButton") and ready(gold) and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen
      and control.resinButton~=gold and control.buttonAction(gold) then
      control.resinButton=gold
      repeats=0 recheck=0
      matchup.history:event("quest_action",{action="tap_gold_resin"})
      show("Catching golden resin bubble")
    end
    return true
  end
  local starter=menu and menu:FindFirstChild("EscolhaInicial")
  if visible(starter) and workspace:FindFirstChild("Mapa3D_lab") then
    if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return true end
    local d=c:FindFirstChild("Dialog")
    local modal=d and d:FindFirstChild("Confirmar")
    if visible(modal) then
      local text=letters(modal)
      if text:find("192:67,1:67,218:67,244:67,166:67,53:67,218:67,140:67,49:94,140:94,140:94,237:94,297:94",1,true)==1 then
        for _,b in ipairs(buttons(modal.Painel)) do
          if ready(b) and letters(b)=="309:67,53:67,231:67" then
            questAt=os.clock()+1
            if control.buttonAction(b) then matchup.history:event("quest_action",{action="confirm_luffy",zone="lab"}) end
            return true
          end
        end
      end
      return false
    end
    local card=starter:FindFirstChild("Cartao_luffy")
    local confirm=starter:FindFirstChild("Confirmar")
    questAt=os.clock()+1
    if card and ready(confirm) and letters(confirm)=="27:67,92:67,179:67,179:67,231:67,53:67,140:67,257:67,66:67,66:67,309:67" then
      if control.buttonAction(confirm) then
        questReport("Choosing Luffy")
        matchup.history:event("quest_action",{action="choose_luffy",zone="lab"})
      end
    elseif card and ready(card:FindFirstChild("Toque")) then control.buttonAction(card.Toque) end
    return true
  end
  if chestBlocked() then return false end
  questBusy=true
  local version,token,char=questSerial,epoch,LP.Character
  local function allowed()
    return alive and enabled and questOn and token==epoch and version==questSerial and char and LP.Character==char and not UIS:GetFocusedTextBox()
  end
  task.spawn(function()
    local ok,msg=pcall(nurseTrip,allowed,function(msg) if allowed() then questReport(msg) end end,routeQuest)
    questBusy=false
    if not allowed() then return end
    local moving=ok and (msg=="Interrupted" or msg=="Following quest arrow" or msg=="Approaching Hosu officer"
      or msg=="Checking objective" or msg=="Objective moved" or (type(msg)=="string" and msg:match("^Entered ")))
    questAt=os.clock()+(moving and 0 or 1.2)
    if moving then nextTick=0 end
    if not ok then
      errors=errors+1
      questAt=os.clock()+math.min(30,2^math.min(errors,5))
      if errors==1 then questReport("Rechecking route: "..tostring(msg)) end
      return
    end
    errors=0
    if msg~=questNote then
      if matchup.history and matchup.history.event then matchup.history:event("quest_result",{message=msg,stage=stage}) end
      questReport(msg)
    end
  end)
  return true
end

function control.hosuTrain(d)
  if not questOn or not workspace:FindFirstChild("Mapa3D_musu_estacao") or UIS:GetFocusedTextBox() then return end
  local _,objective=destination(getCanvas())
  if not objective or not objective:find("135,324,346,433,300,207,277",1,true) then return end
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  local choice=d:FindFirstChild("Escolha")
  local menu=choice and choice:FindFirstChild("Menu")
  if not visible(box) or not visible(menu) then return end
  local question="14:67,14:94,461:67,27:94,127:94,187:94,151:94,485:67,187:94,27:94,461:67,164:94,1:94,187:94,14:94,92:67,14:94,38:94,49:94,309:94"
  if letters(box):sub(-#question)~=question then return end
  local opts=buttons(menu)
  if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then return opts[1] end
end
local function festivalReady(d)
  if questOn and workspace:FindFirstChild("Mapa3D_sab_semlei") and not UIS:GetFocusedTextBox() then
    local _,goal=destination(getCanvas())
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local pick=d:FindFirstChild("Escolha")
    local menu=pick and pick:FindFirstChild("Menu")
    -- Match the stop title and full free ride prompt. Earlier speaker glyphs may remain.
    local ride="14:67,179:67,166:67,27:67,92:67,1:67,218:67,105:67,231:67,244:67,179:67,192:67,218:67,164:94,127:94,485:67,187:94,151:94,485:67,14:67,14:94,1:94,27:67,151:94,461:67,27:94,164:94,461:67,474:67,27:94,14:94,38:94,38:94,187:94,151:94,485:67,75:94,461:67,187:94,485:67,27:94,309:94"
    if goal and goal~=""
      and visible(box) and visible(menu) and letters(box):sub(-#ride)==ride then
      local opts=buttons(menu)
      if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
        matchup.history:event("quest_action",{zone="sab_semlei",action="bon_chari_crossing"})
        return opts[1]
      end
    end
    return
  end
  -- Duval's mirror request at East Mangrove, only during the Flying Fish Riders objective.
  if questOn and workspace:FindFirstChild("Mapa3D_sab_mangue") and not UIS:GetFocusedTextBox() then
    local _,goal=destination(getCanvas())
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local pick=d:FindFirstChild("Escolha")
    local menu=pick and pick:FindFirstChild("Menu")
    if goal=="41,324,428,428,324,362,433,409,300,41,428,464,417,316,440,41,417,339,409,135,417,394,300,332,339,433,324,433,409,300,33,285,339,433,95,285,316,440,332,324,354,300,499"
      and visible(box) and visible(menu) and letters(box)=="40:67,49:94,62:94,461:67,180:94,79:67,485:67,187:94,40:67,49:94,62:94,461:67,180:94,461:67,498:67,164:94,27:94,27:94,14:94,27:94,309:94" then
      local opts=buttons(menu)
      if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
        matchup.history:event("quest_action",{zone="sab_mangue",action="accept_duval_mirror"})
        return opts[1]
      end
    end
    return
  end
  if questOn and workspace:FindFirstChild("Mapa3D_gym_konoha") and not UIS:GetFocusedTextBox() then
    local _,goal=destination(getCanvas())
    local dia=d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local pick=d:FindFirstChild("Escolha")
    local menu=pick and pick:FindFirstChild("Menu")
    if goal=="17,409,285,428,428,300,316,440,300,79,285,421,285,339,409,417,285,433,433,409,300,87,300,285,402,1,332,300,316,285,499"
      and visible(box) and visible(menu) and letters(box)=="127:67,461:67,169:94,461:67,38:94,151:94,164:94,218:67,485:67,461:67,127:94,237:94,309:94" then
      local opts=buttons(menu)
      if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
        matchup.history:event("quest_action",{zone="gym_konoha",action="kakashi_ready"})
        return opts[1]
      end
    end
    return
  end
  if not questOn or not workspace:FindFirstChild("Mapa3D_estadio_fora") or UIS:GetFocusedTextBox() then return end
  local dia=d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  local choice=d:FindFirstChild("Escolha")
  local menu=choice and choice:FindFirstChild("Menu")
  if not visible(box) or not visible(menu) then return end
  -- Once the Festival starts, leaving starts it over. Ready?
  local question="179:67,1:94,474:67,485:67,187:94,151:94,485:67,66:67,485:67,38:94,187:94,164:94,62:94,461:67,180:94,38:94,187:94,461:67,27:94,187:94,38:94,297:94,180:94,485:67,461:67,62:94,164:94,1:94,198:94,38:94,187:94,461:67,27:94,187:94,38:94,164:94,187:94,14:94,62:94,485:67,27:94,292:94,218:67,485:67,461:67,127:94,237:94,309:94"
  if letters(box):sub(-#question)~=question then return end
  local opts=buttons(menu)
  if #opts==2 and ready(opts[1]) and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
    return opts[1]
  end
end
-- Read only opponent panels. The player's Alpha badge and event banners do not count.
function control.badges(panel)
  local shiny,alpha,identified=false,false,false
  local function check(s)
    if type(s)~="string" then return end
    s=s:lower():gsub("[^a-z]","")
    if s:find("shiny",1,true) or s:find("brilhante",1,true) then shiny=true end
    if s:find("alpha",1,true) or s:find("alfa",1,true) then alpha=true end
  end
  local function inspect(v)
    check(v.Name)
    if v.GetAttribute then
      for _,k in ipairs({"Alpha","Shiny","IsAlpha","IsShiny","alpha","shiny"}) do
        if v:GetAttribute(k)==true then check(k) end
      end
    end
  end
  inspect(panel)
  for _,v in ipairs(panel:GetDescendants()) do
    -- Pixel letters are already decoded together by their Miolo layer.
    if not (v:IsA("ImageLabel") and v.Parent.Name=="Miolo") and v:IsA("GuiObject") and visible(v) then
      if v.Name=="Miolo" then
        local sig=letters(v)
        local s=word(v) or battleName(sig)
        check(s)
        if s and #s>=2 and s~="hp" then identified=true end
        if sig:match("^87:0,354:0,%d+:0") then identified=true end
      elseif v:IsA("TextLabel") or v:IsA("TextButton") then
        check(v.Text)
        if (v.Text or ""):match("%a%a") then identified=true end
      end
      if v.Name~="Miolo" and v.Parent.Name~="Miolo" then inspect(v) end
    end
  end
  return shiny,alpha,identified
end
-- Only inspect visible opponent panels. Do not infer individual IVs from HP or base stats.
do
  local aliases={hp="hp",attack="atk",atk="atk",defense="def",def="def",spatk="spa",specialattack="spa",spa="spa",
    spdef="spd",specialdefense="spd",spd="spd",speed="spe",spe="spe"}
  local order={"hp","atk","def","spa","spd","spe"}
  function control.ivSnapshot(box)
    local iv,conflict={},{}
    local function read(label,value)
      local key=label:lower():gsub("[^a-z]","")
      local stat=aliases[key:match("^iv(.+)$") or key:match("^(.+)iv$") or ""]
      if not stat then return end
      local n=tonumber(value)
      if not n or n<0 or n>31 or n%1~=0 then return end
      if iv[stat] and iv[stat]~=n then conflict[stat]=true end
      iv[stat]=n
    end
    local species
    local function inspect(v)
      if v.GetAttributes then
        for k,n in pairs(v:GetAttributes()) do
          if type(n)=="number" or type(n)=="string" then read(k,n) end
        end
      end
      local text
      if v:IsA("TextLabel") or v:IsA("TextButton") then text=v.Text
      elseif v.Name=="Miolo" then
        if not species and matchup.dex then species=matchup.speciesLabel(v) end
        text=matchup.history:raidDecode(letters(v))
      end
      if text then
        local label,n=text:match("^%s*([%a ._-]+)%s*[:=]?%s*(%d+)%s*$")
        if label then read(label,n) end
        read(v.Name,text)
        if v.Parent and v.Parent.Name then read(v.Parent.Name,text) end
      end
    end
    inspect(box)
    for _,v in ipairs(box:GetDescendants()) do
      if v:IsA("GuiObject") and visible(v) and not (v:IsA("ImageLabel") and v.Parent.Name=="Miolo") then inspect(v) end
    end
    local count,full,parts=0,0,{}
    for _,k in ipairs(order) do
      if conflict[k] then iv[k]=nil end
      if iv[k] then count=count+1 if iv[k]==31 then full=full+1 end end
      parts[#parts+1]=tostring(iv[k] or "?")
    end
    local result={ivCount=count,ivStatus=count==6 and "complete" or count>0 and "partial" or "not_observed",
      foe=species and species.name}
    if count>0 then result.iv=iv result.maxIVs=full end
    if count==6 then result.perfectIV=full==6 end
    return result,table.concat(parts,"/")
  end
  function control.logEncounter(scene,rare,known)
    local h=matchup.history
    if not h.active or h.scene~=scene or h.mode=="raid" then return end
    local now=os.clock()
    if h.ivBattle~=h.active then h.ivBattle=h.active h.ivSeen={} h.ivNext=0 h.ivRare=nil end
    if now<h.ivNext and h.ivRare==rare then return end
    h.ivNext=now+.65 h.ivRare=rare
    local hud=scene:FindFirstChild("HUD")
    if not visible(hud) then return end
    for _,box in ipairs(hud:GetChildren()) do
      local id=box.Name:lower()
      if visible(box) and (id:match("^foe") or id:match("^enemy") or id:match("^inimigo")) then
        local shiny,alpha,identified=control.badges(box)
        local r,sig=control.ivSnapshot(box)
        r.level,r.hp,r.maxHP=matchup.stats(box)
        r.enemyHP=matchup.health(box)
        r.mode=control.wildScene==scene and "wild" or h.mode
        r.panel=box.Name r.alpha=alpha r.shiny=shiny r.farm=control.farm==true
        r.badgeReadable=identified or alpha or shiny
        local k=table.concat({id,r.mode or "unknown",r.foe or "?",tostring(r.level),tostring(alpha),tostring(shiny),sig},"|")
        if not h.ivSeen[k] and (identified or known or shiny or alpha or r.ivCount>0 or r.level or r.enemyHP) then
          h.ivSeen[k]=true
          control.showIV(r,false)
          h:event("encounter_stats",r)
          if control.learnWild and r.mode=="wild" and h.mode~="trainer" and control.wildScene==scene
            and control.farm and control.hunt and h.zone==control.hunt.id and not control.returning
            and not alpha and not shiny and r.foe then
            for species in pairs(control.unmapped) do
              if Data.Species[species] and Data.Species[species].name==r.foe then
                local rec={species=species,zone=h.zone,area=control.hunt.area,mode="wild",placeVersion=game.PlaceVersion}
                if control.learnWild(rec) then h:event("dex_wild_source",rec) end
              end
            end
          end
        end
      end
    end
  end
end
function control.scan(scene)
  local hud=scene:FindFirstChild("HUD")
  if not visible(hud) then return nil,false end
  local found,readable=false,true
  for _,box in ipairs(hud:GetChildren()) do
    local id=box.Name:lower()
    if visible(box) and (id:match("^foe") or id:match("^enemy") or id:match("^inimigo")) then
      local shiny,alpha,known=control.badges(box)
      if shiny or alpha then return shiny and alpha and "Shiny Alpha" or shiny and "Shiny" or "Alpha",true end
      if id:find("box",1,true) then found=true readable=readable and known end
    end
  end
  return nil,found and readable
end
-- Shared across compact and expanded views. Never resume on a setting change.
if prefs.stopRare==nil then prefs.stopRare=true end
if prefs.autoCatch==nil then prefs.autoCatch=control.orbAllowed("orbe_haki") end
if prefs.autoCatch then prefs.stopRare=false end
prefs.orb=prefs.orb or "orbe_haki"
prefs.orbs=prefs.orbs or {"orbe","orbe_academia","orbe_haki"}
control.rareButton=button(body,"RareStop",172,130,182,42,"",rail)
function control.refreshRare()
  control.rareButton.Text="Stop on Alpha / Shiny: "..(prefs.stopRare and "On" or "Off")
  control.rareButton.TextColor3=prefs.stopRare and mint or rgb(255,178,115)
  if prefs.autoCatch then control.rareButton.Text="Pause on rare: Off" end
  if control.paintCatch then control.paintCatch() end
end
control.refreshRare()
function control.rareMode(catch,stop)
  if control.capture and control.capture.unique then return end
  prefs.autoCatch=catch
  prefs.stopRare=stop and not catch
  if control.rescue and control.rescue.catch then control.rescue=nil end
  control.capture=nil control.readyAt=nil pending=nil
  control.refreshRare()
  log(catch and "Auto Catch: On" or prefs.stopRare and "Pause on rare: On" or "Normal attacks on Alpha, Shiny and Shiny Alpha")
end
control.rareButton.MouseButton1Click:Connect(function()
  control.rareMode(false,not prefs.stopRare)
end)
-- An already open trainer team picker can hide both the foe and the original Yes/No menu.
function control.recoverTrainer(c,scene)
  if control.capture or control.rescue or control.wildScene==scene or not prefs.trainerSwitch then return end
  local menu=c:FindFirstChild("Menu")
  local team=menu and menu:FindFirstChild("Equipe")
  if not visible(team) then return end
  local hud=scene:FindFirstChild("HUD")
  local foe=hud and hud:FindFirstChild("foeBox")
  if not foe or visible(foe) or not visible(hud:FindFirstChild("playerBox")) then return end
  local d=c:FindFirstChild("Dialog")
  local dia=d and d:FindFirstChild("Dialogo")
  local box=dia and dia:FindFirstChild("Caixa")
  if not box or visible(box) or visible(d:FindFirstChild("Escolha")) then return end
  local text=letters(box)
  local _,last=text:find(intro,1,true)
  if not last or text:sub(-#question)~=question then return end
  local selected=team:FindFirstChild("Escolhido",true)
  if not visible(selected) then return end
  local send=false
  for _,b in ipairs(buttons(selected)) do
    if ready(b) and battleName(letters(b))=="sendout" then send=true break end
  end
  if not send then return end
  matchup.scanGear(team)
  local plan=matchup.trainerPlan(text:sub(last+1,#text-#question),team,nil,true)
  if not plan or plan.hud~=hud then return end
  plan.at=os.clock() plan.opened=true
  control.rescue=plan
  log("Resumed trainer selection vs "..(plan.foe.title or plan.foe.name))
  return true
end
function control.guard()

  local c=getCanvas()
  local battle=c and c:FindFirstChild("Battle")
  local scene=battle and battle:FindFirstChild("Batalha")
  if not visible(scene) then
    local cap=control.capture
    if cap and cap.unique and cap.awaiting and not (control.farm and matchup.history.result=="loss") then
      local u=control.collection
      u.ready=false u.uncertain=true u.total=nil
      control.paintCatch()
      control.captureStop("Throw unconfirmed. Refresh Dex > Caught")
      control.scene=nil control.readyAt=nil control.capture=nil control.wildScene=nil
      return false
    end
    control.scene=nil control.readyAt=nil control.capture=nil control.wildScene=nil
    return true
  end
  if scene~=control.scene then control.noDamage=nil control.scene=scene control.readyAt=nil end
  local ok,rare,known=pcall(control.scan,scene)
  if ok then
    if control.capture and control.capture.scene~=scene then
      if control.capture.unique and control.capture.awaiting then
        control.collection.ready=false control.collection.total=nil
        control.capture=nil control.paintCatch()
        control.captureStop("Throw unconfirmed. Refresh Dex > Caught") return false
      end
      control.capture=nil
    end
    if control.wildScene~=scene then
      local d=c:FindFirstChild("Dialog")
      local dia=d and d:FindFirstChild("Dialogo")
      local box=dia and dia:FindFirstChild("Caixa")
      if visible(box) then
        for _,v in ipairs(box:GetDescendants()) do
          if v.Name=="Miolo" and visible(v) then
            local sig=letters(v)
            if sig:match("^1:67,75:94,164:94,180:94,127:94,") or sig:match("^244:67,151:94,485:67,75:94,164:94,180:94,127:94,") then
              if matchup.history.mode~="trainer" then control.wildScene=scene end
              break
            elseif matchup.history.scene==scene then
              local msg=battleName(sig)
              if msg and (msg:find("wantstobattle",1,true) or msg:find("wouldliketobattle",1,true)
                or msg:find("challengedyou",1,true) or msg:find("challengedby",1,true)) then
                matchup.history.mode="trainer" matchup.history.wild=nil control.wildScene=nil
                break
              end
            end
          end
        end
      end
    end
    if not control.ivBusy then
      control.ivBusy=true
      local token=epoch
      local success,err=pcall(control.logEncounter,scene,rare,known)
      control.ivBusy=false
      if not success and not control.ivError then control.ivError=true log("Encounter log: "..tostring(err)) end
      if epoch~=token or not alive then return false end
    else return false end
    local h=matchup.history
    local collecting=control.collection.active and not control.ev and not control.rift
    if h.scene==scene and h.mode=="trainer" then
      control.wildScene=nil rare=nil
      if control.capture then
        control.capture=nil pending=nil
        if control.rescue and control.rescue.catch then control.rescue=nil end
      end
    elseif h.scene==scene and h.wild then control.wildScene=scene end
    local priority=rare and prefs.autoCatch and not control.rift
    if priority and control.wildScene==scene and control.capture and control.capture.checking then control.capture=nil end
    if (collecting or priority) and control.wildScene==scene then
      if known and not control.capture then
        local _,foe,hud,team=matchup.read()
        if foe and not team and hud==scene:FindFirstChild("HUD") then
          local reason=control.collectWild(scene,foe,rare)
          if reason then control.captureStop(reason) return false end
        else
          local d=c:FindFirstChild("Dialog")
          if d and (visible(d:FindFirstChild("Acoes")) or visible(d:FindFirstChild("Golpes"))) then
            control.captureStop("Cannot identify wild species") return false
          end
        end
      end
      rare=nil
    elseif collecting then
      if rare and h.mode~="trainer" then rare=nil end
    elseif priority and not control.capture then
      control.capture={scene=scene,rare=rare,checking=true}
      pending=nil
      log(rare.." found. Checking for a wild encounter.")
    end
    if control.capture then control.capture.wild=control.wildScene==scene end
    if priority or (not control.ev and (prefs.autoCatch or not prefs.stopRare)) then rare=nil end
  end
  if not ok or rare then
    enable(false)
    gui.Enabled=true
    local msg=ok and (rare.." encounter! Take over manually.") or "Opponent check failed. Paused."
    state.Text=ok and (rare.." found") or "Paused"
    show(msg) log(msg)
    return false
  end
  if not known then
    local menu=c:FindFirstChild("Menu")
    if visible(menu and menu:FindFirstChild("Equipe")) and matchup.fainted(scene:FindFirstChild("HUD")) then return true end
    if control.recoverTrainer(c,scene) then return true end
    if control.rescue and (not control.capture or control.rescue.catch==control.capture) then
      local menu=c:FindFirstChild("Menu")
      if visible(menu and menu:FindFirstChild("Equipe")) then return true end
    end
    control.readyAt=nil
    local d=c:FindFirstChild("Dialog")
    if visible(d) and (trainerPrompt(d) or visible(d:FindFirstChild("AprenderGolpe"))) then return true end
    if visible(d) and not visible(d:FindFirstChild("Escolha")) then
      local dia=d:FindFirstChild("Dialogo")
      local box=dia and dia:FindFirstChild("Caixa")
      if visible(box) and visible(box:FindFirstChild("Seta",true)) then
        if control.capture then return true end
        local _,_,kind=choose(d)
        if kind=="text" then return true end
      end
    end
    show("Waiting for opponent details") return false
  end
  if not control.readyAt then control.readyAt=os.clock()+.55 end
  if os.clock()<control.readyAt then show("Checking for Shiny / Alpha") return false end
  return true
end
do
  local dirs={{0,-1,"up",Enum.KeyCode.W},{0,1,"down",Enum.KeyCode.S},{1,0,"right",Enum.KeyCode.D},{-1,0,"left",Enum.KeyCode.A}}
  control.raids={
    {name="Itachi",zone="itachi_garganta",area="Route 11",hero="Luffy",x=4,Easy=true},
    {name="Ulquiorra",zone="r10_garganta",area="Route 10",hero="Rimuru",x=4,Easy=true,Hard=true},
    {name="DIO",zone="dio_garganta",area="DIO Hall",hero="Rimuru",x=4,Easy=true,Hard=true},
    {name="Yoriichi",zone="lua_garganta",area="Natagumo / Sun",hero="Rimuru",x=2,Hard=true},
    {name="Kokushibo",zone="lua_garganta",area="Natagumo / Moon",hero="Rimuru",x=6,Hard=true}
  }
  function control.raidMap(id,name)
    for _,r in ipairs(control.raids) do
      if id==r.zone and (not name or r.name==name) then return r end
    end
  end
  function control.localRaid()
    if not workspace or not workspace.FindFirstChild then return end
    for _,r in ipairs(control.raids) do
      if workspace:FindFirstChild("Mapa3D_"..r.zone) then return r end
    end
  end
  local entrances={
    route11={x=22,y=19,to="itachi_garganta",rift=true,dir="up"},
    dio_hall={x=7,y=4,to="dio_garganta",rift=true,dir="up"},
    natagumo_caverna={x=28,y=1,to="lua_garganta",rift=true,dir="up"}
  }
  local function edges(id,md)
    local out={}
    for _,list in ipairs({md.exits or {},md.warps or {}}) do
      for _,v in ipairs(list) do if v.to and v.to~=id then out[#out+1]=v end end
    end
    for _,v in ipairs(md.signs or {}) do
      if id=="route10" and v.id=="r10_garganta" and v.x==25 and v.y==2 then
        out[#out+1]={x=25,y=2,to="r10_garganta",rift=true,dir="up"}
      end
      if (id=="ua" and v.id=="ua_onibus") or (id=="usj_fora" and v.id=="usj_onibus") then
        out[#out+1]={x=v.x,y=v.y,to=id=="ua" and "usj_fora" or "ua",bus=true,dir=id=="ua" and "right" or "up"}
      end
    end
    -- These north exits are only listed on the return map. Normal walking
    -- still requires the game to have opened the trail.
    if id=="glicinias" then
      for _,v in ipairs(md.signs or {}) do
        if v.id=="trilha_antiga" and v.y==2 then out[#out+1]={x=v.x,y=0,to="route11",dir="up",span=3} end
      end
    elseif id=="route11" then
      for x=15,16 do out[#out+1]={x=x,y=0,to="natagumo",dir="up"} end
    end
    if entrances[id] then out[#out+1]=entrances[id] end
    return out
  end
  control.zoneEdges=edges
  function control.routes(maps,origins,start,skip)
    local dist,first,q={[start]=0},{},{start}
    local i=1
    while i<=#q do
      local id=q[i] i=i+1
      -- Shared crafting room returns to the entering Center. Its static
      -- Konoha exit is not a link between Centers. Allow entry as a goal.
      local outgoing=(id=="sala_crafting" and id~=start) and {} or edges(id,maps[id])
      for _,v in ipairs(outgoing) do
        local to=v.to
        if maps[to] and origins[to] and not dist[to] and not (skip and skip[id.."/"..to]) then
          dist[to]=dist[id]+1 first[to]=first[id] or to q[#q+1]=to
        end
      end
    end
    return dist,first
  end
  local function here(maps,test)
    for _,m in ipairs(workspace:GetChildren()) do
      local id=m.Name:match("^Mapa3D_(.+)")
      if id and maps[id] and test(id) then return id end
    end
  end
  function control.zoneList(allowCenters)
    local a=game.ReplicatedStorage.AventuraAnime
    local maps,origins=require(a.MapData),require(a.Client.Overworld3D).ORIGIN
    local pos=LP.Character.HumanoidRootPart.Position
    local id=here(maps,function(k) return origins[k] and (pos-origins[k]).Magnitude<500 end)
    if not id then return {}, "Waiting for map" end
    return control.zoneCatalog(maps,origins,id,allowCenters==true),maps[id].title or id
  end
  function control.nearestCenter(rows,skip)
    local best
    for _,row in ipairs(rows) do
      if row.n and row.id:match("^center_") and not (skip and skip[row.id]) and
        (not best or row.n<best.n or (row.n==best.n and row.id<best.id)) then best=row end
    end
    return best
  end
  function control.zoneCatalog(maps,origins,id,allowCenters)
    local list={}
    local dist,via
    if allowCenters then dist,via=control.huntRoutes(maps,origins,id,{})
    else dist=control.routes(maps,origins,id) end
    local names={menos_fundo="Depths of the Forest of Menos",menos_1="Forest of Menos / 1",menos_2="Forest of Menos / 2",r10_garganta="Raid Rift / Ulquiorra",itachi_garganta="Garganta / Route 11",dio_garganta="Garganta / Dio Hall",lua_garganta="Garganta / Natagumo"}
    for k,d in pairs(maps) do
      if type(d)=="table" then
        list[#list+1]={id=k,title=names[k] or d.title or k,n=dist[k],via=via and via[k],alias=d.title or ""}
      end
    end
    table.sort(list,function(a,b)
      if a.n~=b.n then return (a.n or math.huge)<(b.n or math.huge) end
      if a.title~=b.title then return a.title<b.title end
      return a.id<b.id
    end)
    return list
  end
  -- Test one directional connection at a time. Only real arrivals mark progress.
  function control.surveyNext(maps,origins,start,survey)
    local back,links={},{}
    for k,d in pairs(maps) do
      links[k]={}
      for _,e in ipairs(edges(k,d)) do
        local j=e.to
        if maps[j] and origins[j] and not e.rift and not survey.skip[k.."/"..j] then
          links[k][j]=true
          back[j]=back[j] or {}
          back[j][k]=true
        end
      end
    end
    local home,queue={[start]=true},{start}
    for _,k in ipairs(queue) do
      for j in pairs(back[k] or {}) do
        if not home[j] then home[j]=true queue[#queue+1]=j end
      end
    end
    -- Exhaust outdoor routes first. An interior can only be a transit step.
    local first,dist,closed={[start]=start},{[start]=0},{}
    local best,cost
    local weight=#queue+1
    while true do
      local k
      for id,d in pairs(dist) do
        if not closed[id] and (not k or d<dist[k] or (d==dist[k] and id<k)) then k=id end
      end
      if not k then break end
      closed[k]=true
      for j in pairs(links[k]) do
        if home[j] then
          local step=k==start and j or first[k]
          local d=dist[k]+1+(maps[j].indoor and weight or 0)
          if not dist[j] or d<dist[j] or (d==dist[j] and step<first[j]) then
            dist[j]=d first[j]=step
          end
          local fresh=j~=start and not survey.seen[j]
          local crossing=not maps[k].indoor and not survey.done[k.."/"..j] and dist[k]<weight
          local target=not maps[j].indoor and (fresh or crossing)
          if survey.centers then target=j~=start and j:match("^center_") and not survey.centers[j] end
          if target then
            local score=d*2+(fresh and 0 or 3)
            if not cost or score<cost or (score==cost and step<best) then best,cost=step,score end
          end
        end
      end
    end
    return best
  end
  function control.beginSurvey(centers)
    if control.travel or control.farm or control.rift or questOn then return false end
    local s={done={},seen={},skip={},attempts={},count=0}
    if centers then
      s.centers={}
      for k in pairs(matchup.history.nurses or {}) do s.centers[k]=true end
    end
    for k in pairs(matchup.history.visited or {}) do s.seen[k]=true end
    for k in pairs(matchup.history.crossings or {}) do
      local pair=k:match("^([^/]+/[^/]+)/")
      if pair then s.done[pair]=true end
    end
    if not enabled then enable(true) end
    control.travel={survey=s,title="Route survey",at=0,fail=0,steps=0,skip=s.skip}
    control.travelBtn.Text="Stop mapping"
    control.travelDetail.Text="Checking routes"
    return true
  end
  function control.stopTravel(msg)
    if not control.travel then return end
    if control.travel.hunt then
      if control.dexDiag then control.dexDiag("travel_stop",msg) end
      control.stopHunt()
    end
    if control.travel.farmSpot then
      control.farmButton.Text="Auto Farm: Off  [F6]"
      control.farmButton.TextColor3=ink
    end
    control.travel=nil
    if control.paintRaidPage then control.paintRaidPage() end
    control.travelBtn.Text="Zone Travel" control.travelBtn.TextColor3=mint
    control.travelDetail.Text=msg or "Travel cancelled"
    if msg then show(msg) log(msg) end
  end
  function control.startTravel(row)
    if row.n==nil or (row.n==0 and not row.vendor and not row.hunt and not row.farmSpot and not row.transfer and not control.raidMap(row.id)) then return end
    if control.travel then control.stopTravel() end
    if questOn then setQuest(false) end
    if control.farm then control.setFarm(false) end
    if control.rift then control.setRift(false) end
    if not enabled then enable(true) end
    control.travel={goal=row.id,title=row.title,at=0,fail=0,steps=0,skip={}}
    if row.via then
      control.travel.goal=row.via.from control.travel.transfer=row.id control.travel.portal=row.via.to
      control.travel.transferTitle=row.title
      log("Via "..row.via.to.." / 5,000 coins")
    end
    control.travelBtn.Text="Cancel travel" control.travelBtn.TextColor3=ink
    control.travelDetail.Text="To "..row.title
    log("Zone Travel: "..row.title.." / "..row.id)
  end
  function control.portalText(box)
    local parts={}
    for _,layer in ipairs(box:GetDescendants()) do
      if layer.Name=="Miolo" and visible(layer) then table.insert(parts,letters(layer)) end
    end
    return table.concat(parts,",")
  end
  function control.busQuestion(dest,msg)
    return (dest=="ua" and msg=="backtoua") or (dest=="usj_fora" and msg=="totheusj")
  end
  local portalNames={
    center_karakura="127:67,461:67,27:94,461:67,169:94,49:94,27:94,461:67,244:67,14:94,75:94,1:94",
    center_glicinias="283:67,164:94,38:94,187:94,485:67,27:94,164:94,461:67,270:67,164:94,180:94,180:94,461:67,198:94,485:67"
  }
  -- Only the two verified Dangai cracks can be crossed with Shunpo.
  function control.dangaiStep(md,z,north)
    if not md or md.w~=12 or md.h~=60 or type(md.solid)~="string" or #md.solid~=720 then return end
    for _,wall in ipairs(north and {33,27} or {27,33}) do
      if ((north and z>wall) or (not north and z<wall)) and md.solid:sub(wall*12+1,wall*12+12)=="111111111111" then
        local x=wall==33 and 8 or 3
        local i=wall*12+x+1
        if md.solid:sub(i-12,i-12)=="0" and md.solid:sub(i+12,i+12)=="0" then
          return x,wall+(north and 1 or -1),wall
        end
      end
    end
  end
  function control.huntGridBlocks(maps,start,blocked)
    -- Only exclude through-travel when the current grid actually separates
    -- the southern entry from the northern exit. Keep manual travel available.
    local gate=maps.dangai
    if start~="dangai" and gate and gate.w==12 and gate.h==60 and type(gate.solid)=="string"
      and #gate.solid==720 and not (blocked and blocked["dangai/rukongai"]) then
      for y=2,56 do
        if gate.solid:sub(y*12+1,y*12+12)=="111111111111" and
          not ((y==27 or y==33) and gate.name=="dangai" and control.dangaiStep(gate,y+1,true)) then
          local copy={}
          for k,v in pairs(blocked or {}) do copy[k]=v end
          copy["dangai/rukongai"]=true
          blocked=copy
          break
        end
      end
    end
    return blocked
  end
  function control.huntRoutes(maps,origins,start,blocked)
    blocked=control.huntGridBlocks(maps,start,blocked)
    local dist=control.routes(maps,origins,start,blocked)
    local via,near={},nil
    for id,n in pairs(dist) do
      if id:match("^center_") and (not near or n<dist[near] or (n==dist[near] and id<near)) then near=id end
    end
    if near then
      for destination in pairs(portalNames) do
        if near~=destination and maps[destination] and origins[destination] and not (blocked and blocked["portal/"..destination]) then
          for id,n in pairs(control.routes(maps,origins,destination,blocked)) do
            local hops=dist[near]+1+n
            if not dist[id] or hops+(via[id] and 0 or 6)<dist[id] then
              via[id]={from=near,to=destination}
              dist[id]=hops
            end
          end
        end
      end
    end
    return dist,via
  end
  function control.wisteriaFare(panel,destination)
    local expected=portalNames[destination or "center_glicinias"]
    if not expected then return end
    local named,pay=false,nil
    for _,v in ipairs(panel:GetDescendants()) do
      if visible(v) then
        if v.Name=="Miolo" and letters(v)==expected then named=true end
        if v:IsA("GuiButton") and ready(v) and letters(v)=="192:67,1:67,309:67,396:67,297:94,335:67,335:67,335:67" then pay=v end
      end
    end
    return named and pay
  end
  function control.itachiTransfer(t,allowed,report,id,md,onMap,walk,tile,key)
    local d=getCanvas().Dialog
    local function valid() return allowed() and t==control.travel and onMap(id) and not control.purchaseHold end
    local function pad() return visible(d:FindFirstChild("FastTravel")) end
    if not pad() then
      local x,y
      for _,v in ipairs(md.triggers or {}) do
        if v.id=="link_portal" and (not y or v.y>y or (v.y==y and v.x>x)) then x,y=v.x,v.y end
      end
      if not x then return "No transfer pad" end
      report("Walking to the Center portal")
      local ok,why=walk(id,tile(id,x,y+1),Enum.KeyCode.W)
      if not ok and not pad() then return why end
      if not pad() then key(Enum.KeyCode.W,.38,function() return valid() and not pad() and not chestBlocked() end) end
      task.wait(.4)
    end
    if not valid() then return "Interrupted" end
    if not pad() then return "Portal not open" end
    local function tap(b)
      if not valid() or not b or not ready(b) or control.pointerBusy() then return false end
      local pos=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
      control.movePointer(pos.X,pos.Y,b) task.wait(.08)
      if not valid() or not ready(b) then return false end
      local up=control.mouse(pos.X,pos.Y,true,nil,b)
      task.wait(.07) up() task.wait(.48)
      return true
    end
    local destination=t.portal or "center_glicinias"
    local function transfer()
      if visible(d:FindFirstChild("Confirmar")) or not tap(d.FastTravel:FindFirstChild(destination,true)) then return "Check Center portal" end
      local panel=d:FindFirstChild("Confirmar")
      if not visible(panel) then return "Check Center destination" end
      local pay=control.wisteriaFare(panel,destination)
      if not pay or t.paid then return "Check Center fare" end
      t.paid=true
      if not tap(pay) then return "Transfer interrupted" end
      for i=1,70 do
        if not allowed() then return "Interrupted" end
        if onMap(destination) then return "transferred" end
        task.wait(.15)
      end
      return "Check transfer arrival"
    end
    local was=gui.Enabled gui.Enabled=false
    local ok,msg=pcall(transfer)
    if was and alive then gui.Enabled=true end
    return ok and msg or "Check transfer menu"
  end
  function control.noteGate(t,need,dialogue,inBattle)
    if not t.hunt or not t.edge or not need or not dialogue or inBattle then return end
    t.gates=t.gates or {}
    t.gates[t.edge]=(t.gates[t.edge] or 0)+1
    if t.gates[t.edge]<2 then return end
    t.skip[t.edge]=true
    control.huntBlocks[t.edge]=true
    log("Quest gate closed / "..t.edge.." / "..tostring(need))
    return true
  end
  function control.travelWalk(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross)
    local t=control.travel
    local id=here(maps,function(k) return origins[k] and onMap(k) end)
    if not id then return "Waiting for map" end
    if t.survey then
      local a=t.survey
      a.seen[id]=true
      if a.centers and id:match("^center_") and not a.centers[id] then
        control.travelDetail.Text="Nurse / "..id
        local ok,why=nurseTrip(allowed,report)
        if not allowed() then return "Interrupted" end
        if not ok then return "Nurse unconfirmed" end
        a.centers[id]=true
        t.goal=nil
        log("Nurse confirmed / "..id)
      end
      if not t.goal or t.source~=id then
        t.source=id
        t.goal=control.surveyNext(maps,origins,id,a)
        if not t.goal then return a.centers and "No reachable nurses left" or "No more round trips" end
        t.title=maps[t.goal].title or t.goal
        t.edge=id.."/"..t.goal
        a.attempts[t.edge]=(a.attempts[t.edge] or 0)+1
        if a.attempts[t.edge]>12 then return "Repeated route" end
        control.travelDetail.Text=(a.centers and "Centers " or "Outdoors ")..a.count.."  /  "..t.title
      end
    end
    if id==t.goal and t.healLane then
      local healed=nurseTrip(allowed,report)
      if not allowed() then return "Interrupted" end
      if not healed then return "Nurse unconfirmed" end
      local lane=t.healLane
      lane.dry=nil lane.checkPP=nil lane.ppFails=nil lane.healPP=nil
      t.healLane=nil t.returnLane=lane t.goal=lane.zone t.skip={} t.fail=0 t.steps=0 t.edge=nil
      control.returning=true
      log("PP restored / returning to "..lane.zone)
      return "Interrupted"
    end
    if id==t.goal and t.returnLane then
      local lane=t.returnLane
      local mid=math.floor((lane.left+lane.right)/2)
      local x,z=lane.vertical and lane.row or mid,lane.vertical and mid or lane.row
      report("Returning to saved grass")
      local ok,why=walk(id,tile(id,x,z))
      return ok and "arrived" or why or "No clear route"
    end
    if id==t.goal and t.vendor then
      local md=maps[id]
      for _,v in ipairs(md.npcs or {}) do
        if v.id=="kiy_orbes" or v.id:match("^vendedor_") or v.id=="tenten" then
          local y=v.y+1
          if md.solid:sub(y*md.w+v.x+1,y*md.w+v.x+1)=="1" then y=y+1 end
          report("Approaching "..t.title.." counter")
          local ok,why=walk(id,tile(id,v.x,y),Enum.KeyCode.W)
          if not ok then return why or "Interrupted" end
          local function idle() return onMap(id) and not chestBlocked() end
          if not key(Enum.KeyCode.W,.07,idle) or not key(Enum.KeyCode.E,.07,idle) then return "Interrupted" end
          t.atCounter=os.clock()
          return "Interrupted"
        end
      end
      return "Vendor unavailable"
    end
    if id==t.goal and t.inspect then
      for _,v in ipairs(maps[id].signs or {}) do
        if v.id=="pc_box" then
          local ok,why=walk(id,tile(id,v.x,v.y+1),Enum.KeyCode.W)
          if ok then
            local function idle() return onMap(id) and not chestBlocked() end
            if not key(Enum.KeyCode.W,.06,idle) or not key(Enum.KeyCode.E,.07,idle) then return "Interrupted" end
            task.wait(.6)
            return "arrived"
          elseif why=="Interrupted" then return why end
        end
      end
      return "No reachable Box PC"
    end
    if id==t.goal and (t.hunt or t.farmSpot) and not t.transfer then
      t.edge=nil
      local pos=root.Position-origins[id]
      report("Approaching grass in "..t.title)
      return control.huntWalk(t,maps[id],math.floor(pos.X/4),math.floor(pos.Z/4),plan,walk,tile,allowed)
    end
    if id==t.goal and t.transfer then
      return control.itachiTransfer(t,allowed,report,id,maps[id],onMap,walk,tile,key)
    end
    if id==t.goal then
      local target=control.raidMap(id,t.raid)
      if target then
        local pos=root.Position-origins[id]
        local x=math.floor(pos.X/4)==target.x+1 and target.x+1 or target.x
        report("Walking to "..target.name.." rift")
        local ok,why=walk(id,tile(id,x,2),Enum.KeyCode.W)
        if not ok then return why or "Interrupted" end
        local c=getCanvas()
        if not visible(c and c:FindFirstChild("AvisoInteracao")) then
          key(Enum.KeyCode.W,.07,function() return onMap(id) and not chestBlocked() end)
          task.wait(.2)
        end
        if not visible(c and c:FindFirstChild("AvisoInteracao")) then return "Rift prompt missing" end
      end
      return "arrived"
    end
    local skip=(t.hunt or t.farmSpot) and control.huntGridBlocks(maps,id,t.skip) or t.skip
    local dist,first=control.routes(maps,origins,id,skip)
    local dest=first[t.goal]
    if not dest then return "No open route" end
    local md=maps[id]
    local pos=root.Position-origins[id]
    local x,y=math.floor(pos.X/4),math.floor(pos.Z/4)
    local best
    t.edge=id.."/"..dest
    if id=="dangai" and (dest=="rukongai" or dest=="campo_treino") then
      local north=dest=="rukongai"
      local dx,dy,wall=control.dangaiStep(md,y,north)
      if wall then
        local dir=north and Enum.KeyCode.W or Enum.KeyCode.S
        local function atGap()
          if not allowed() or not onMap(id) or chestBlocked() then return false end
          local p=root.Position-origins[id]
          return math.floor(p.X/4)==dx and math.floor(p.Z/4)==dy
        end
        report("Dangai / Shunpo at "..wall)
        local ok,why=walk(id,tile(id,dx,dy),dir)
        if not ok then return why or "Interrupted" end
        if not atGap() then return "Interrupted" end
        local up=control.key(dir)
        local worked,pressed=pcall(function()
          task.wait(.12)
          return atGap() and key(Enum.KeyCode.F,.1,atGap)
        end)
        up()
        if not worked or not pressed then return "Interrupted" end
        for _=1,20 do
          if not allowed() or not onMap(id) or chestBlocked() then return "Interrupted" end
          local row=math.floor((root.Position-origins[id]).Z/4)
          if (north and row<wall) or (not north and row>wall) then return "Shunpo crossed" end
          task.wait(.1)
        end
        return "Shunpo unavailable"
      end
    end
    for _,v in ipairs(edges(id,md)) do
      if v.to==dest then
        for _,d in ipairs(dirs) do
          local span=v.span or (id=="ua" and dest=="ua_oficina" and d[3]=="up") and 2 or 1
          local ax,ay=v.x-span*d[1],v.y-span*d[2]
          if (not (v.rift or v.span) or d[3]=="up") and ax>=0 and ay>=0 and ax<md.w and ay<md.h then
            local path=plan(md,x,y,ax,ay,{})
            -- plan already retries with trainers, then grass, before returning nil.
            if path then
              local cost=#path+(d[3]==v.dir and 0 or 1000)-matchup.history:gateBonus(id,dest,v.x,v.y)
              if not best or cost<best.cost then best={x=ax,y=ay,key=d[4],cost=cost,need=v.need,bus=v.bus,rift=v.rift,span=span} end
            end
          end
        end
      end
    end
    if not best then return "Path blocked" end
    if best.rift and id=="route10" and x>=27 and y>=10 and y<=22 then
      local ax,ay=27,17
      if x>=38 then ax=x end
      if (x~=ax or y~=ay) and (x>27 or y>17) and plan(md,x,y,ax,ay,{}) then
        report("Crossing Route 10 bridge")
        local ok,why=walk(id,tile(id,ax,ay))
        if not ok then return why or "Interrupted" end
      end
    end
    report(dist[t.goal].." left / "..(maps[dest].title or dest))
    local ok,why=walk(id,tile(id,best.x,best.y),best.key)
    if not ok or not allowed() or chestBlocked() then return why or "Interrupted" end
    if best.bus or best.rift then
      local function idle() return onMap(id) and not chestBlocked() end
      if not key(best.key,.09,idle) or not key(Enum.KeyCode.E,.08,idle) then return "Interrupted" end
      local intro=0
      for i=1,65 do
        if not allowed() then return "Interrupted" end
        if onMap(dest) then return "entered" end
        local c=getCanvas()
        local d=c and c:FindFirstChild("Dialog")
        local choice=d and d:FindFirstChild("Escolha")
        local menu=choice and choice:FindFirstChild("Menu")
        local dia=d and d:FindFirstChild("Dialogo")
        local box=dia and dia:FindFirstChild("Caixa")
        if best.rift and visible(box) and not visible(menu) and i>=12 and i>=intro then
          local message=matchup.history:raidDecode(control.portalText(box)):lower():gsub("[^a-z]","")
          if message:find("arifttearsthroughtheair",1,true) then
            intro=i+10
            key(Enum.KeyCode.E,.07,function() return onMap(id) and visible(box) and not visible(menu) end)
          end
        elseif visible(menu) and visible(box) then
          local msg=matchup.history:raidDecode(control.portalText(box)):lower():gsub("[^a-z]","")
          local opts=buttons(menu)
          msg=msg:gsub("^edison","")
          local rift=best.rift and control.raidMap(dest) and (msg=="arifttearsthroughtheairstepinside" or msg=="stepinside" or msg=="arifttearsthroughtheairacoldheavychakrapoursoutstepinside") and control.portalText(box):sub(-6)=="309:94"
          if (rift or (best.bus and control.busQuestion(dest,msg))) and #opts==2 and ready(opts[1])
            and letters(opts[1])=="309:67,53:67,231:67" and letters(opts[2])=="166:67,179:67" then
            local xy=opts[1].AbsolutePosition+opts[1].AbsoluteSize*.5+GuiService:GetGuiInset()
            if allowed() and onMap(id) and ready(opts[1]) then
              local release=control.mouse(xy.X,xy.Y,false,nil,opts[1])
              task.wait(.08) release()
              for i=1,40 do
                if not allowed() then return "Interrupted" end
                if onMap(dest) then return "entered" end
                task.wait(.1)
              end
            end
            return "Interrupted"
          end
        end
        task.wait(.1)
      end
    elseif cross(id,dest,best.key,best.span) then return "entered"
    elseif id=="sala_crafting" and not onMap(id) then
      for name in pairs(maps) do
        if name:match("^center_") and origins[name] and onMap(name) then
          t.edge=id.."/"..name
          return "entered"
        end
      end
      return "Interrupted"
    elseif t.hunt and best.need and allowed() and onMap(id) then
      local c=getCanvas()
      local d=c and c:FindFirstChild("Dialog")
      local dialog=d and d:FindFirstChild("Dialogo")
      local battle=c and c:FindFirstChild("Battle")
      -- Let the normal dialogue handler close the message before replanning.
      control.noteGate(t,best.need,visible(dialog and dialog:FindFirstChild("Caixa")),
        matchup.history.active or visible(battle and battle:FindFirstChild("Batalha")))
    end
    return chestBlocked() and "Interrupted" or "Exit blocked"
  end
  -- The training ground gate can present two destinations after cross() returns.
  -- Match both labels, regardless of button order. Never accept generic choices.
  function control.campOption(edge,signatures)
    if edge~="campo_treino/hm_chegada" or #signatures~=2 then return end
    local camp="257:67,27:94,461:67,151:94,461:67,27:94,461:67,394:94,38:94,474:67,461:67,498:67,211:94"
    local castle="140:67,461:67,38:94,166:67,14:94,474:67,151:94,485:67,38:94,474:67,461:67,38:94,187:94,180:94,485:67"
    if signatures[1]==camp and signatures[2]==castle then return 1 end
    if signatures[2]==camp and signatures[1]==castle then return 2 end
  end
  function control.campStep(t)
    if t.edge~="campo_treino/hm_chegada" or not workspace:FindFirstChild("Mapa3D_campo_treino") then return end
    local c=getCanvas()
    local d=c and c:FindFirstChild("Dialog")
    local choice=d and d:FindFirstChild("Escolha")
    if not visible(choice) then return end
    local opts,sigs={},{}
    for _,v in ipairs(choice:GetDescendants()) do
      if v.Name=="Botao" and v:IsA("GuiButton") and visible(v) then
        opts[#opts+1]=v sigs[#sigs+1]=letters(v)
      end
    end
    local pick=control.campOption(t.edge,sigs)
    if not pick then return end
    local b=opts[pick]
    if control.purchaseHold or control.pointerBusy() or UIS:GetFocusedTextBox() or GuiService.MenuIsOpen
      or not ready(b) or os.clock()<(t.campAt or 0) then return true end
    if (t.campAttempts or 0)>=3 then
      enable(false) show("Check the Garganta destination") return true
    end
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5
    local hit=control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))
    if hit=="panel" and frame.Visible then
      frame.Visible=false task.delay(.5,function() if alive and frame.Parent then frame.Visible=true end end)
      return true
    end
    if hit~="clear" then return true end
    local pt=xy+GuiService:GetGuiInset()
    t.campAt=os.clock()+1.6
    if not control.movePointer(pt.X,pt.Y,b) or not enabled or control.travel~=t or not ready(b)
      or letters(b)~=sigs[pick] then return true end
    t.campAttempts=(t.campAttempts or 0)+1
    local release=control.mouse(pt.X,pt.Y,true,nil,b)
    task.delay(.08,release)
    t.at=os.clock()+1
    log("Garganta / Urahara's camp")
    return true
  end
  function control.runTravel()
    local t=control.travel
    if t and t.vendor and t.atCounter then
      local menu=getCanvas().Menu
      if visible(menu:FindFirstChild("Loja")) then
        control.stopTravel("Vendor reached") enable(false) show("Shop open. Review your order.") return true
      elseif os.clock()-t.atCounter>8 then
        enable(false) show("Check the shop counter") return true
      elseif not chestBlocked() then return true end
    end
    if t and control.campStep(t) then return true end
    if not t or chestBlocked() then return false end
    if chestBusy or os.clock()<t.at then return true end
    local char,token=LP.Character,epoch
    local function allowed()
      return alive and enabled and token==epoch and t==control.travel and char and char==LP.Character and not UIS:GetFocusedTextBox()
    end
    if not allowed() then return true end
    questBusy=true
    task.spawn(function()
      local ok,msg=pcall(nurseTrip,allowed,function(note) if allowed() then show(note) end end,control.travelWalk)
      questBusy=false
      if not allowed() then return end
      t.at=os.clock()+.45
      if t.edge and msg~="Interrupted" then
        matchup.history:event("zone_route",{zoneSchema=1,edge=t.edge,goal=t.goal,result=ok and msg or "error",tries=t.fail+1})
      end
      if not ok then log("Route error: "..tostring(msg)) control.stopTravel("Travel stopped / route error")
      elseif t.survey and msg~="Interrupted" then
        local a=t.survey
        if msg=="entered" then
          a.done[t.edge]=true a.count=a.count+1
          t.goal=nil t.fail=0 t.at=os.clock()+.85
        elseif msg=="Nurse unconfirmed" or msg=="No reachable nurses left" or msg=="No more round trips" or msg=="Repeated route" or not t.edge then
          control.stopTravel("Mapping / "..tostring(msg))
        else
          t.fail=t.fail+1
          if t.fail>=2 then
            log("Mapping skipped "..t.edge.." / "..tostring(msg))
            a.skip[t.edge]=true t.goal=nil t.fail=0
          end
          t.at=os.clock()+1
        end
      elseif msg=="transferred" and t.transfer then
        t.goal=t.transfer t.transfer=nil t.title=t.transferTitle or t.hunt and t.hunt.title or "Itachi"
        t.fail=0 t.edge=nil t.at=os.clock()+1
        control.travelDetail.Text="To "..t.title
        log("Center transfer confirmed / continuing to "..t.title)
      elseif t.transfer and msg and (t.paid or msg:find("^Check ")) then
        control.stopTravel(msg) log(msg)
        if t.hunt or t.farmSpot then enable(false) show(msg) end
      elseif msg=="arrived" then
        local target=t.hunt
        t.hunt=nil
        control.stopTravel("Arrived in "..t.title)
        if t.returnLane then
          control.returning=nil control.lane=t.returnLane control.stalls=0
          log("Back on saved grass / "..t.goal)
        end
        if t.nearest then
          enable(false) show("Arrived in "..t.title)
          if t.inspect then control.requestOrganize(t.inspect,t.resume) end
        end
        if t.farmSpot then
          control.setFarm(true)
          control.farmSpot=t.farmSpot
          show("Farming "..t.farmSpot.label)
        elseif target and control.collection.active and control.collection.ready then
          control.hunt=nil
          control.setFarm(true,true) control.hunt=target control.refreshDex(true)
        elseif target then
          control.stopHunt() enable(false) show("Refresh Caught before hunting")
        end
        if t.raid and control.raidTarget.name==t.raid then control.setRift(true) end
      elseif msg=="Shunpo crossed" then
        t.fail=0 t.at=os.clock()+1.5
      elseif msg=="entered" then
        t.steps=t.steps+1 t.fail=0 t.edge=nil t.campAttempts=nil t.campAt=nil
        if t.steps>80 then
          local hunt=t.hunt
          control.stopTravel("Travel stopped / route loop")
          if hunt then
            local skip=t.huntSkip or {}
            skip[hunt.id.."/"..hunt.area]=true
            control.beginHunt(true,skip)
          end
        end
      elseif msg~="Interrupted" then
        t.fail=t.fail+1
        if t.fail==2 and t.edge then
          t.skip[t.edge]=true
          if t.hunt then control.huntBlocks[t.edge]=true end
        end
        if t.fail>=4 or msg=="No open route" or msg=="No safe grass route" then
          if t.farmSpot then
            control.stopTravel("Farm blocked / "..tostring(msg))
            enable(false) show("Farm blocked / "..tostring(msg))
          elseif t.hunt then
            local skipped=t.huntSkip or {}
            skipped[t.hunt.id.."/"..t.hunt.area]=true
            -- Recompute from the actual position. Other areas behind this edge
            -- may still be reachable through a different entrance or Center.
            if t.edge then control.huntBlocks[t.edge]=true end
            control.stopTravel("Hunt route blocked / "..t.title)
            control.beginHunt(true,skipped)
          elseif t.vendor then enable(false) show("Shop route blocked. Try a closer Center.")
          elseif t.returnLane or t.healLane then enable(false) show("Farm return blocked / "..tostring(msg))
          else control.stopTravel("Travel stopped / "..tostring(msg)) end
        else show("Rechecking route") t.at=os.clock()+1 end
      end
    end)
    return true
  end
end
control.farmButton=button(body,"Farm",188,340,166,32,"Auto Farm: Off  [F6]",rail)
function control.setFarm(on,forDex)
  if control.travel and (control.travel.returnLane or control.travel.healLane) then control.stopTravel() end
  if control.hunt then control.stopHunt() end
  if on and not forDex and control.collection and control.collection.active then
    control.collection.active=false control.beforeHunt=nil
    control.paintCatch()
  end
  if not on and control.ev then control.ev=nil control.paintEV() end
  if on and control.travel then control.stopTravel() end
  if on and control.rift then control.setRift(false) end
  control.stalls,control.retryAt=0,0
  control.emptyWalk=0
  control.farmSpot=nil
  control.farm=on
  control.lane=nil control.returning=nil
  control.farmButton.Text=on and "Auto Farm: On  [F6]" or "Auto Farm: Off  [F6]"
  control.farmButton.TextColor3=on and mint or ink
  if on then
    if questOn then setQuest(false) end
    if enabled then show("Finding a wild encounter lane") end
  end
  log(on and "Farm: wild encounters only" or "Farm off")
end
-- Keep the ordinary farm destination independent of collection progress.
function control.farmAreas()
  local maps=require(game.ReplicatedStorage.AventuraAnime.MapData)
  control.huntCache=control.huntCache or control.huntIndex(maps,Data.Species)
  local routes,out={},{}
  for _,row in ipairs(control.zoneList(true)) do routes[row.id]=row end
  for _,z in ipairs(control.huntCache.zones) do
    local route=routes[z.id]
    if route and route.n and z.id~="hosu" and z.total>0 then
      local label=route.title..(z.area=="0" and "" or " / "..z.area)
      table.insert(out,{id=z.id,area=z.area,title=route.title,label=label,n=route.n,via=route.via,
        low=z.low,high=z.high,key=z.id.."/"..z.area})
    end
  end
  table.sort(out,function(a,b)
    if a.high~=b.high then return (a.high or 0)>(b.high or 0) end
    if a.n~=b.n then return a.n<b.n end
    return a.label<b.label
  end)
  return out
end
function control.toggleFarm()
  if control.travel and control.travel.farmSpot then
    control.stopTravel("Farm travel cancelled") return
  end
  if control.farm or not control.farmPick then control.setFarm(not control.farm) return end
  if control.capture or control.sorting or control.ev or control.purchaseHold or matchup.history.active or chestBlocked() then
    show("Finish the current activity first") return
  end
  local ok,areas=pcall(control.farmAreas)
  local spot
  if ok then
    for _,v in ipairs(areas) do if v.key==control.farmPick.key then spot=v break end end
  end
  if not spot then show("Farm route unavailable. Choose an area.") return end
  if spot.via and not control.farmPick.via then show("Route now costs 5,000. Reselect area.") return end
  if control.hunt then control.stopHunt() end
  control.collection.active=false control.beforeHunt=nil control.paintCatch()
  control.startTravel({id=spot.id,title=spot.label,n=spot.n,via=spot.via,farmSpot=spot})
  control.travel.farmSpot=spot
  control.farmButton.Text="Cancel trip  [F6]"
  control.farmButton.TextColor3=mint
end
control.farmButton.MouseButton1Click:Connect(control.toggleFarm)
-- Manual PC organizer. Work only with storage cells in Move mode.
function control.boxPlan(slots)
  local sorted,current,moves={},{},{}
  for i,v in pairs(slots) do
    sorted[#sorted+1]=v current[i]=v
  end
  table.sort(sorted,function(a,b)
    if a.group~=b.group then return a.group<b.group end
    return a.index<b.index
  end)
  for i,item in ipairs(sorted) do
    if current[i]~=item then
      local j=item.index
      if current[j]~=item then for pos,v in pairs(current) do if v==item then j=pos break end end end
      assert(j>i and current[j]==item)
      moves[#moves+1]={from=j,to=i,src=item.image,dst=current[i] and current[i].image}
      current[j],current[i]=current[i],current[j]
    end
  end
  return moves
end
function control.boxIconID(image)
  if type(image)~="string" or not Data.Species then return end
  if not control.boxAtlas then
    local icons={}
    for id,s in pairs(Data.Species) do
      local sources={[plain(id)]=true}
      for form in pairs(s.forms or {}) do sources[plain(tostring(form):match("^[^_]+") or "")]=true end
      for key in pairs(sources) do
        if key~="" then
          if icons[key] and icons[key]~=id then icons[key]=false
          elseif icons[key]==nil then icons[key]=id end
        end
      end
    end
    local index={}
    pcall(function()
      for _,mod in ipairs(game.ReplicatedStorage.AventuraAnime.Sprites:GetChildren()) do
        local id=icons[plain(mod.Name)]
        if id and mod:IsA("ModuleScript") then
          local ok,a=pcall(require,mod)
          if ok and type(a)=="table" then
            for stage,entry in pairs(a.stages or {}) do
              if stage==a.base or (Data.Species[id].forms or {})[stage] then
                for _,side in pairs(entry.sides or {}) do
                  local rect=side.icon
                  if rect then
                    local sig=tostring(side.image or a.image)..":"..rect[1]..", "..rect[2]
                    if index[sig]==nil then index[sig]=id elseif index[sig]~=id then index[sig]=false end
                  end
                end
              end
            end
          end
        end
      end
    end)
    control.boxAtlas=index
  end
  if control.boxAtlas[image] then return control.boxAtlas[image] end
  if not Data.Species.swamp_demon then return end
  if image:match("^rbxassetid://85241110043737:10,%s*3$") then return "swamp_demon" end
end
function control.pcTools(valid)
  local m=getCanvas().Menu
  local pc=m:FindFirstChild("BoxPC")
  assert(visible(pc),"Open the Center PC first")
  local function get(id) return pc:FindFirstChild(id,true) end
  local function check()
    assert(valid() and not control.purchaseHold and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen,"Cancelled")
  end
  local function tap(b,delay)
    check()
    assert(b and ready(b) and (b:IsDescendantOf(pc) or b:IsDescendantOf(m.Resumo)),"PC control unavailable")
    local summary=b.Name=="Resumo" and b:IsDescendantOf(get("Detalhe"))
    if not summary and control.buttonAction(b) then task.wait(delay or .32) check() return end
    assert(summary or control.focused(),"PC button needs Roblox focus")
    local input=summary and game:GetService("VirtualInputManager") or VIM
    local xy=b.AbsolutePosition+b.AbsoluteSize*.5
    assert(control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear","PC control covered")
    xy=xy+GuiService:GetGuiInset()
    assert(control.movePointer(xy.X,xy.Y,b))
    task.wait(.06) check()
    assert(ready(b),"PC changed")
    assert(not control.pointerBusy(),"Pointer busy")
    input:SendMouseButtonEvent(xy.X,xy.Y,0,true,game,0)
    task.wait(.07) input:SendMouseButtonEvent(xy.X,xy.Y,0,false,game,0) task.wait(delay or .32) check()
  end
  local function back()
    check() VIM:SendKeyEvent(true,Enum.KeyCode.X,false,game) task.wait(.07) VIM:SendKeyEvent(false,Enum.KeyCode.X,false,game) task.wait(.35) check()
  end
  local function page()
    local title=letters(get("NomeBox"))
    local digit=tonumber(title:match("^14:67,179:67,296:67,(%d+):67$"))
    local n=digit and (digit==348 and 1 or (digit-331)/13)
    assert(n and n>=1 and n<=8 and n%1==0 and not visible(get("Desbloquear")),"Open a numbered unlocked Box")
    return n
  end
  local function go(n)
    check()
    assert(n>=1 and n<=8)
    for step=1,8 do
      local i=page()
      if i==n then return end
      tap(get(i<n and "SetaDir" or "SetaEsq"),.24)
    end
    error("Box navigation failed")
  end
  local function holding()
    local f=get("Modo").Parent
    for _,v in ipairs(f:GetChildren()) do
      if v.Name=="TextoPixel" and visible(v) then
        local sig=letters(v)
        if sig:find("^175:0,409:0,300:0,332:0,300:0") then return true end
        if sig:find("^25:0,332:0,285:0,440:0") then return false end
      end
    end
    error("Unrecognized Box prompt")
  end
  local function slot(i)
    assert(page()==math.ceil(i/30) and letters(get("Modo"))=="95:0,111:0,167:0,33:0","Use Box Move mode")
    local b=get("Espaco"..i)
    assert(ready(b) and b:FindFirstAncestor("Grade"),"Invalid Box slot")
    local icon=b:FindFirstChild("Criatura",true)
    return b,icon and (icon.Image..":"..tostring(icon.ImageRectOffset))
  end
  local function identify(image)
    local byIcon=control.boxIconID(image)
    for _,v in ipairs(get("Detalhe"):GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Conteudo" then
        local species=matchup.dex[battleName(letters(v))] or matchup.speciesLabel(v)
        local id=control.collectID(species)
        if id then
          if byIcon and id~=byIcon then return nil end
          return id
        end
      end
    end
    return byIcon
  end
  return get,tap,back,page,go,holding,slot,identify
end
function control.pcStats(id,get,tap,back,icon)
  local function find(root,name,parent)
    for _,v in ipairs(root:GetDescendants()) do
      if v:IsA("GuiButton") and v.Parent.Name==parent and visible(v) and battleName(letters(v))==name then return v end
    end
  end
  tap(get("Detalhe"):FindFirstChild("Resumo",true),.5)
  local summary=getCanvas().Menu:WaitForChild("Resumo",2)
  assert(summary and visible(summary),"Summary did not open")
  local board=summary:WaitForChild("Prancha",2)
  assert(board,"Summary panel missing")
  local data=board.Conteudo
  tap(find(data,"stats","Conteudo"))
  if not find(data,"basic","Aba") then tap(find(data,"advanced","Aba")) end
  assert(find(data,"basic","Aba"),"Advanced unavailable")
  local matched=false
  for _,v in ipairs(board:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Cartao" then
      local s=matchup.dex[battleName(letters(v))] or matchup.speciesLabel(v)
      if control.collectID(s)==id then matched=true end
    elseif v:IsA("ImageLabel") and visible(v) and v.ImageRectOffset and v:FindFirstAncestor("Cartao") then
      if control.boxIconID(v.Image..":"..tostring(v.ImageRectOffset))==id then matched=true end
      if icon and control.boxIconID(icon)==id and v.Image==icon:match("^(rbxassetid://%d+):") then matched=true end
    end
  end
  assert(matched,"Check Summary identity")
  local aba=data.Aba
  local rows={}
  for _,v in ipairs(aba:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) and v.Parent.Parent==aba and v.Parent.Name=="TextoPixel" then
      local offset=v.AbsolutePosition-aba.AbsolutePosition
      local x,y=offset.X/aba.AbsoluteSize.X,offset.Y/aba.AbsoluteSize.Y
      if x>.64 and x<.75 and y>.17 and y<.73 then
        table.insert(rows,{y=y,n=tonumber(word(v,digits))})
      end
    end
  end
  assert(#rows==6,"Expected six IVs, found "..#rows)
  table.sort(rows,function(a,b) return a.y<b.y end)
  local r={foe=id,mode="box",iv={},ivCount=6,maxIVs=0}
  for i,k in ipairs({"hp","atk","def","spa","spd","spe"}) do
    local n=rows[i].n
    assert(n and n>=0 and n<=31 and (i==1 or rows[i].y-rows[i-1].y>.04),"Invalid IV")
    r.iv[k]=n
    if n==31 then r.maxIVs=r.maxIVs+1 end
  end
  r.perfectIV=r.maxIVs==6
  back()
  assert(not visible(getCanvas().Menu:FindFirstChild("Resumo")),"Close Summary")
  return r
end
function control.organizePC(valid,inspect,resume)
  matchup.indexDex()
  local get,tap,back,page,go,holding,slot,identify=control.pcTools(valid)
  local original=page()
  assert(not holding(),"Cancel the current selection first")
  local items={}
  local best,count,skipped=nil,0,0
  for n=1,8 do
    show("Reading Box "..n.." of 8")
    go(n)
    for i=n*30-29,n*30 do
      local b,image=slot(i)
      if image then
        assert(not holding())
        tap(b)
        assert(holding(),"Check Box selection")
        local id=identify(image)
        if not id and inspect~=true then back() error("Unknown species at "..i..". No moves made") end
        count=count+1
        if not id then
          skipped=skipped+1
          log("Box IV scan / unidentified slot "..i)
          matchup.history:event("box_unidentified",{slot=i,box=n})
        else
          items[i]={index=i,group=id,image=image}
        end
        if id and (inspect==true or inspect==id) then
          show("Box "..n.." / Slot "..((i-1)%30+1).." / "..id)
          if holding() then back() end
          assert(not holding(),"Cancel the selection before Summary")
          local r=control.pcStats(id,get,tap,back,image)
          r.slot=i
          r.totalIV=0
          for _,value in pairs(r.iv) do r.totalIV=r.totalIV+value end
          matchup.history:event("box_iv",r)
          log("Box "..n.." / "..id.." / "..r.maxIVs.." perfect IVs")
          if not best or r.maxIVs>best.maxIVs or (r.maxIVs==best.maxIVs and r.totalIV>best.totalIV) then best=r end
        end
        if holding() then back() end
        assert(not holding())
      end
    end
  end
  if inspect then
    go(original)
    assert(best,"No matching hero in storage")
    control.showIV(best,true)
    if resume and not best.perfectIV and count<240 then
      back()
      assert(not visible(getCanvas().Menu:FindFirstChild("BoxPC")),"Close PC first")
    end
    return best.foe.." / "..best.maxIVs.."/6 perfect / "..best.totalIV.."/186 / B"..math.ceil(best.slot/30).." #"..((best.slot-1)%30+1)..(skipped>0 and (" / "..skipped.." unidentified") or "")..(count==240 and " / Box full" or ""),not best.perfectIV and count<240
  end
  local moves=control.boxPlan(items)
  for n,m in ipairs(moves) do
    show("Organizing "..n.." / "..#moves)
    go(math.ceil(m.from/30))
    local a,image=slot(m.from)
    assert(not holding() and image==m.src,"Source changed")
    tap(a)
    assert(holding(),"Source not selected")
    go(math.ceil(m.to/30))
    local b,target=slot(m.to)
    assert(holding() and target==m.dst,"Destination changed")
    tap(b,.65)
    assert(not holding() and select(2,slot(m.to))==m.src,"Check destination")
    go(math.ceil(m.from/30))
    assert(select(2,slot(m.from))==m.dst,"Check source")
  end
  go(original)
  return #moves
end
function control.requestOrganize(inspect,resume)
  if enabled or control.sorting or control.moving or questBusy or busy then show("Pause first and open the PC") return end
  local token=epoch
  control.sorting=true
  task.spawn(function()
    task.wait(.4)
    local was=frame.Visible
    frame.Visible=false
    local ok,n,again=pcall(control.organizePC,function() return alive and not enabled and epoch==token and control.sorting end,inspect,resume)
    control.sorting=nil
    if not alive then return end
    frame.Visible=was
    local msg=ok and (inspect and n or ("Boxes organized / "..n.." moves")) or ("PC / "..(tostring(n):match(":%d+: (.+)$") or tostring(n)):sub(1,48))
    show(msg) log(msg)
    if ok and again and resume and epoch==token and control.targetPick==inspect and resume==control.areaPick then
      control.beginHunt(false)
    end
  end)
end
-- Exclude NPCs, signs, trainer sightlines, story triggers, doors and exits.
-- Cave metadata can include story-only street encounters. Hosu yielded no wild
-- battles during 37 minutes of patrol. Keep manual selection available.
function control.wildTile(md,i)
  if (md.grass or ""):sub(i,i)=="1" then return true end
  if not md.cave or (md.grass or ""):find("1",1,true) or md.solid:sub(i,i)~="0" then return false end
  local area=(md.zones or ""):sub(i,i)
  if area=="" then return #(md.encounters or {})>0 end
  return area~="0" and md.tables and md.tables[area]~=nil
end
control.sources={
  broly="Alpha / Forest Depths",grimmjow="Alpha / Forest of Menos",hanami="Alpha / Witches' Forest",
  luffy="Research 74 / East Mangrove",naruto="Research 82 / Wisteria Forest",goku="Research 92 / Route 05",
  gojo_shinjuku="Store / paid",sukuna_heian="Store / paid",monet="Holiday bundle",
  -- Wiki leads are display-only. Never use these as wild encounter or ownership evidence.
  michikatsu="Wiki / Arc 5 fossil quest",yoriichi="Wiki / Arc 5 fossil quest",kizaru="Boss / reward unknown",
  rimuru="Wiki / Dagoba gift or Mayuri trade",tomioka="Wiki / Arc 5 story gift Lv70",
  enel="Wiki / Hashira raid after Shinobu"
}
control.unmapped={}
for id in ("allmight android18 aoitodo doflamingo garou jinbe kaido mahoraga mikasa garp ace toshiro choso tokoyami gloxinia gotenks nelliel uraume roblucci juvia gajeel shino page_one frost mimosa"):gmatch("%S+") do
  control.unmapped[id]=true
  control.sources[id]="Wiki pending / watching wild battles"
end
function control.learnWild(v)
  if v.mode~="wild" or v.placeVersion~=game.PlaceVersion or not control.unmapped[v.species]
    or type(v.zone)~="string" or type(v.area)~="string" or v.zone=="hosu" then return end
  local k=v.zone.."/"..v.area
  control.seenWild=control.seenWild or {}
  control.seenWild[k]=control.seenWild[k] or {}
  if control.seenWild[k][v.species] then return end
  control.seenWild[k][v.species]=true
  control.huntCache=nil
  return true
end
function control.bonusWild(zone,area,add)
  for id in pairs(control.seenWild and control.seenWild[zone.."/"..area] or {}) do add(id,"Observed") end
  local fixed={menos_fundo="broly",menos_2="grimmjow",bosque_bruxas="hanami"}
  local research={sab_mangue="luffy",route02="naruto",route05="goku"}
  if fixed[zone] then add(fixed[zone],"Alpha") end
  local starter=research[zone]
  if starter and control.unlocks and control.unlocks[starter] then add(starter,"Research") end
end
function control.findLane(md,x,z,wantedArea)
  local w=md.w
  local ban={}
  if not md.cave and (type(md.grass)~="string" or #md.grass~=w*md.h) then return end
  for _,group in ipairs({"npcs","triggers","exits","warps","signs"}) do
    for _,v in ipairs(md[group] or {}) do ban[v.y*w+v.x+1]=true end
  end
  local function open(i,j)
    local k=j*w+i+1
    return i>=0 and i<w and j>=0 and j<md.h and not ban[k] and md.solid:sub(k,k)=="0"
  end
  -- Keep a tile away from NPCs even when their marked sightline faces elsewhere.
  local nearby={}
  for _,npc in ipairs(md.npcs or {}) do
    for _,delta in ipairs({1,-1,w,-w}) do nearby[npc.y*w+npc.x+1+delta]=true end
  end
  local function wild(i,j)
    if not open(i,j) then return false end
    local k=j*w+i+1
    if nearby[k] or not control.wildTile(md,k) then return false end
    local area=(md.zones or ""):sub(k,k)
    if wantedArea and (area=="" and "0" or area)~=wantedArea then return false end
    if area~="" and area~="0" then return md.tables and md.tables[area]~=nil end
    return #(md.encounters or {})>0
  end
  if not wild(x,z) then return end
  local function strip(vertical)
    local i=vertical and z or x
    local function safe(v)
      if vertical then return wild(x,v) end
      return wild(v,z)
    end
    local left,right=i,i
    while i-left<4 and safe(left-1) do left=left-1 end
    while right-i<4 and safe(right+1) do right=right+1 end
    if left==right then return end
    return {vertical=vertical,left=left,right=right,row=vertical and x or z,goal=i==left and right or left}
  end
  return strip(false) or strip(true)
end
-- Build a local encounter index. A distinct encounter table is a separate farm area.
function control.huntIndex(maps,species)
  local index={zones={},byId={},localAreas={}}
  local numbered=false
  for _,sp in pairs(species) do if sp.dexNo then numbered=true break end end
  for id,sp in pairs(species) do
    if sp.dexNo or not numbered then
      index.byId[id]={id=id,name=sp.name or id,locations={},source=control.sources[id]}
    end
  end
  for zone,md in pairs(maps) do
    if type(md)=="table" and md.w and md.h and md.solid and (md.cave or (md.grass or ""):find("1",1,true)) then
      local areas={}
      for k=1,md.w*md.h do
        if control.wildTile(md,k) then
          local a=(md.zones or ""):sub(k,k)
          if a=="" then a="0" end
          if not areas[a] then
            local entries=a=="0" and md.encounters or (md.tables or {})[a]
            local row={id=zone,area=a,title=md.title or zone,weights={},extra={},total=0}
            for _,e in ipairs(entries or {}) do
              local weight=tonumber(e.w) or 0
              if weight>0 and index.byId[e.species] then
                row.weights[e.species]=(row.weights[e.species] or 0)+weight
                row.total=row.total+weight
                if e.min and e.max then
                  row.low=math.min(row.low or e.min,e.min)
                  row.high=math.max(row.high or e.max,e.max)
                end
              end
            end
            local function add(id,method)
              if index.byId[id] and not row.weights[id] then
                row.weights[id]=0 row.extra[id]=method
              end
            end
            if a~="0" then
              for _,e in ipairs(md.encounters or {}) do
                if (e.w or 0)>0 then add(e.species,"Map") end
              end
            end
            control.bonusWild(zone,a,add)
            for id in pairs(row.weights) do
              local item=index.byId[id]
              item.sighting=item.sighting or row.title
            end
            areas[a]=row
            index.localAreas[zone]=index.localAreas[zone] or {}
            table.insert(index.localAreas[zone],row)
          end
          local row=areas[a]
          if row.total>0 and not row.lane then
            local x,z=(k-1)%md.w,math.floor((k-1)/md.w)
            if control.findLane(md,x,z,a) then
              row.lane=true
              table.insert(index.zones,row)
              for id in pairs(row.weights) do table.insert(index.byId[id].locations,row) end
            end
          end
        end
      end
    end
  end
  return index
end
-- Include all known encounters in this map, even where no safe lane exists.
function control.huntLabel(z,owned,target)
  local names={}
  for id,weight in pairs(z.weights or {}) do
    if (target and target==id) or (not target and not owned[id]) then
      local sp=Data.Species and Data.Species[id]
      local name=sp and matchup.translate(sp.name) or id
      table.insert(names,{name=name,w=weight,method=z.extra and z.extra[id]})
    end
  end
  table.sort(names,function(a,b) return a.w>b.w or a.w==b.w and a.name<b.name end)
  local first=names[1]
  if not first then return "Area complete" end
  local hint=first.method or (z.total and z.total>0 and string.format("%.1f%% listed",100*first.w/z.total)) or ""
  return first.name..(#names>1 and ("  + "..(#names-1).." more") or "").."  /  "..hint
end
function control.dexHere(index,owned,zone)
  local rows,byId={},{}
  local total=0
  for _,z in ipairs(index and index.localAreas and index.localAreas[zone] or {}) do
    for id,w in pairs(z.weights) do
      local method=z.extra[id]
      local rate=z.total>0 and w/z.total or 0
      local prev=byId[id]
      if not prev then total=total+1 end
      if not prev or rate>prev.rate or (rate==prev.rate and z.area<prev.area) then
        local area=z.area~="0" and ("Area "..z.area.."   ") or ""
        local note=method=="Map" and "Map listing" or area..(method or string.format("%.1f%%",rate*100))
        byId[id]={id=id,name=index.byId[id].name,rate=rate,area=z.area,localNote=note}
      end
    end
  end
  for id,item in pairs(byId) do
    if not owned[id] then table.insert(rows,item) end
  end
  table.sort(rows,function(a,b) return a.name<b.name or a.name==b.name and a.id<b.id end)
  return rows,total
end
function control.currentDexMap()
  local a=game.ReplicatedStorage.AventuraAnime
  local maps,origins=require(a.MapData),require(a.Client.Overworld3D).ORIGIN
  local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
  if not root then return end
  for _,model in ipairs(workspace:GetChildren()) do
    local id=model.Name:match("^Mapa3D_(.+)")
    local md=id and maps[id]
    if md and origins[id] then
      local p=root.Position-origins[id]
      if p.X>=0 and p.Z>=0 and p.X<md.w*4 and p.Z<md.h*4 then
        local i=math.floor(p.Z/4)*md.w+math.floor(p.X/4)+1
        local area=(md.zones or ""):sub(i,i)
        return id,(id=="karakura_noite" and "Night Karakura" or md.title or id)..(area~="" and area~="0" and (" / "..area) or "")
      end
    end
  end
end
function control.huntRank(index,owned,dist,skip)
  local best,list=nil,{}
  for _,z in ipairs(index.zones) do
    local excluded=z.id=="hosu" or (skip and skip[z.id.."/"..z.area])
    z.n=not excluded and dist[z.id] or nil
    local missing=0
    z.bonus=false
    for id,n in pairs(z.weights) do
      if not owned[id] then
        missing=missing+n
        if n==0 then z.bonus=true end
      end
    end
    z.chance=missing/z.total
    z.score=z.n and (z.chance>0 and z.chance or z.bonus and .01 or 0)/(1+.08*z.n) or 0
    -- Night Karakura may be available only during the story. Finish its
    -- exclusive target before leaving for a higher-rate daytime species.
    if z.id=="karakura_noite" and z.n==0 and z.weights.kashimo and not owned.kashimo then z.score=2 end
    if z.score>0 and
      (not best or z.score>best.score or (z.score==best.score and z.id..z.area<best.id..best.area)) then best=z end
  end
  for id,item in pairs(index.byId) do
    if not owned[id] then
      local spot
      for _,z in ipairs(item.locations) do
        local rate=z.weights[id]/z.total
        if not spot or (z.n and not spot.n) or ((z.n~=nil)==(spot.n~=nil)
          and (rate>spot.rate or (rate==spot.rate and z.n and z.n<spot.n))) then
          spot={title=z.title,n=z.n,rate=rate,area=z.area,method=z.extra and z.extra[id]}
        end
      end
      if id=="kashimo" and spot and not spot.n then
        spot.title="Night Karakura (story)"
      end
      table.insert(list,{name=item.name,id=id,spot=spot,source=item.source,sighting=item.sighting})
    end
  end
  table.sort(list,function(a,b) return a.name<b.name or (a.name==b.name and a.id<b.id) end)
  return best,list
end
control.huntBlocks={}
function control.huntData(skip)
  local a=game.ReplicatedStorage.AventuraAnime
  local maps=require(a.MapData)
  control.huntCache=control.huntCache or control.huntIndex(maps,Data.Species)
  local dist,via={},{}
  for _,row in ipairs(control.zoneList()) do
    if row.n==0 then
      dist,via=control.huntRoutes(maps,require(a.Client.Overworld3D).ORIGIN,row.id,control.huntBlocks)
      break
    end
  end
  for _,z in ipairs(control.huntCache.zones) do z.via=via[z.id] end
  return control.huntRank(control.huntCache,control.collection.owned,dist,skip)
end
function control.huntWalk(t,md,x,z,plan,walk,tile,allowed)
  local area=(t.farmSpot or t.hunt).area
  local choices={}
  t.attemptedTiles=t.attemptedTiles or {}
  for i=1,md.w*md.h do
    if control.wildTile(md,i) then
      local a=(md.zones or ""):sub(i,i)
      if not t.attemptedTiles[i] and (a==area or (area=="0" and a=="")) then
        local u,v=(i-1)%md.w,math.floor((i-1)/md.w)
        choices[#choices+1]={x=u,z=v,d=math.abs(u-x)+math.abs(v-z)}
      end
    end
  end
  table.sort(choices,function(a,b) return a.d<b.d end)
  for i,p in ipairs(choices) do
    if i%12==0 then task.wait() end
    if not allowed() or chestBlocked() then return "Interrupted" end
    if control.findLane(md,p.x,p.z,area) and plan(md,x,z,p.x,p.z,{}) then
      local ok,why=walk(t.goal,tile(t.goal,p.x,p.z))
      if not ok and why~="Interrupted" and allowed() and not chestBlocked() then
        t.attemptedTiles[p.z*md.w+p.x+1]=true
      end
      return ok and "arrived" or why or "Path blocked"
    end
  end
  return "No safe grass route"
end
function control.onCaught(cap)
  local b=control.batch
  if not b or (b.target and b.target~=cap.unique) or not control.hunt or not control.farm or cap.zone~=control.hunt.id then return end
  local row={species=cap.unique,level=cap.level,rare=cap.rare,orb=cap.orb,zone=cap.zone,throws=cap.throws}
  table.insert(b.catches,row)
  row.sequence=#b.catches
  matchup.history:event("collection_catch",row)
  log(("Box batch %d/%d / %s"):format(#b.catches,b.limit,cap.unique))
end
function control.stopHunt()
  if control.hunt and control.dexDiag then control.dexDiag("hunt_stop") end
  control.hunt=nil
  if control.batch then control.lastBatch=control.batch control.batch=nil end
  if control.beforeHunt~=nil then
    control.collection.active=control.beforeHunt control.beforeHunt=nil
    control.paintCatch()
  end
  if control.refreshDex then control.refreshDex(false) end
end
-- Scan the current player's rewards and caught cards before selecting a route.
function control.readUnlocks(menu)
  local ids={["175:0,417:0,428:0,394:0,87:0,346:0,402:0,402:0,464:0"]="luffy",
    ["175:0,417:0,428:0,394:0,103:0,285:0,332:0,346:0,433:0,324:0"]="naruto",
    ["175:0,417:0,428:0,394:0,49:0,324:0,421:0,346:0"]="goku"}
  local result={}
  for _,row in ipairs(menu:GetDescendants()) do
    if row.Name:match("^Recompensa%d+$") and visible(row) then
      local id,open
      for _,layer in ipairs(row:GetDescendants()) do
        if layer.Name=="Miolo" and visible(layer) then
          local sig=letters(layer)
          id=ids[sig] or id
          if sig=="159:0,316:0,428:0,324:0,293:0,421:0,300:0,394:0" then open=true end
          if sig=="87:0,324:0,293:0,421:0,300:0,394:0" then open=false end
        end
      end
      if id then result[id]=open end
    end
  end
  if next(result) then control.unlocks=result control.huntCache=nil end
end
function control.syncAndHunt()
  if control.dexScanning then enable(false) return end
  if control.travel or control.farm or control.rift or control.sorting or control.moving or questBusy or chestBusy or control.capture or matchup.history.active or chestBlocked() then
    if control.dexDiag then control.dexDiag("sync_blocked","active mode, battle or menu") end
    show("Finish the battle or close game menus first") return
  end
  if not enabled then enable(true) end
  local token=epoch
  control.dexScanning=true
  if control.dexDiag then control.dexDiag("sync_start") end
  local function check()
    assert(alive and enabled and token==epoch and not control.purchaseHold and not UIS:GetFocusedTextBox() and not GuiService.MenuIsOpen,"Scan interrupted")
  end
  local function scan()
    check()
    local menu=getCanvas().Menu
    local function key(k)
      check() local up=control.key(k) task.wait(.08) up() task.wait(.42) check()
    end
    local function tap(name)
      local b
      for i=1,16 do
        check() b=menu:FindFirstChild(name,true)
        if ready(b) then break end
        task.wait(.1)
      end
      assert(ready(b),"Missing "..name)
      local xy=b.AbsolutePosition+b.AbsoluteSize*.5
      local pt=xy+GuiService:GetGuiInset()
      control.movePointer(pt.X,pt.Y,b) task.wait(.08) check()
      assert(ready(b) and control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(xy.X,xy.Y))=="clear","Check "..name)
      local up=control.mouse(pt.X,pt.Y,true,nil,b)
      task.wait(.08) up() task.wait(.65) check()
    end
    show("Reading Dex rewards")
    key(Enum.KeyCode.Tab) tap("Op_dex")
    if visible(menu:FindFirstChild("U5_recompensas",true)) then
      tap("U5_recompensas")
      control.readUnlocks(menu)
      key(Enum.KeyCode.X)
    end
    tap("U5_lista") tap("Filtro_caught")
    local u=control.collection
    u.total=nil u.ready=false
    local back=false
    for i=1,32 do
      local previous=u.scanned
      for attempt=1,5 do
        check()
        control.syncCaught(menu)
        if u.ready or u.scanned>previous then break end
        task.wait(.16)
      end
      if u.ready then break end
      show("Reading Caught "..u.scanned.."/"..(u.total or "?"))
      -- Under load the next button may skip a page. Sweep back from the
      -- final card instead of repeatedly clicking the disabled next arrow.
      if visible(menu:FindFirstChild("Entrada_1",true)) then back=false
      elseif u.total and visible(menu:FindFirstChild("Entrada_"..u.total,true)) then back=true end
      tap(back and "PagAnterior" or "PagSeguinte")
    end
    assert(u.ready,"Incomplete Caught pages")
    for i=1,4 do
      if not visible(menu:FindFirstChild("AnimonDex2")) and not visible(menu:FindFirstChild("U5_close",true)) and not visible(menu:FindFirstChild("Op_party",true)) then break end
      key(Enum.KeyCode.X)
    end
    assert(not chestBlocked(),"Close game menus")
  end
  task.spawn(function()
    task.wait(.35)
    local was=frame.Visible
    frame.Visible=false
    local ok,err=pcall(scan)
    control.dexScanning=nil
    if not alive then return end
    frame.Visible=was
    if epoch~=token or not enabled then return end
    if control.dexDiag then control.dexDiag(ok and "sync_ok" or "sync_failed",not ok and tostring(err):sub(-46) or nil) end
    if not ok then enable(false) show("Dex / "..tostring(err):sub(-46)) log(tostring(err)) return end
    local pick=control.areaPick
    if pick then
      control.huntData()
      for _,z in ipairs(control.huntCache.zones) do
        if z.id==pick.id and z.area==pick.area then control.areaPick=z break end
      end
    end
    control.beginHunt(false)
  end)
end
function control.beginHunt(auto,skipped)
  local u=control.collection
  if not u.ready then control.syncAndHunt() return end
  if control.sorting or control.capture or matchup.history.active or control.rift or control.ev or control.moving or questBusy or chestBusy or control.purchaseHold or chestBlocked() then
    show("Wait for idle or stop the active mode") return
  end
  if not auto then control.huntBlocks={} control.laneRetries={} end
  local ok,spot=pcall(control.huntData,skipped)
  if ok and control.areaPick then
    spot=control.areaPick
    if not spot.n or skipped then
      if control.dexDiag then control.dexDiag("unreachable",spot.id.."/"..spot.area) end
      enable(false) show("Selected area route blocked") return
    end
    if spot.chance==0 and not spot.bonus and not control.targetPick and not control.batchLimit then enable(false) show("Area complete. Choose another or IV hunt.") return end
  end
  if not ok or not spot then
    if auto then control.setFarm(false) end enable(false)
    if control.dexDiag then control.dexDiag("no_target",ok and "no reachable missing species" or "map unavailable") end
    show(ok and "No reachable missing wild species" or "Map unavailable") return
  end
  control.huntSkip=skipped or {}
  control.dryBattles=0
  control.startTravel({id=spot.id,title=spot.title,n=spot.n,hunt=true})
  if control.beforeHunt==nil then control.beforeHunt=u.active end
  u.active=true control.paintCatch()
  control.hunt=spot control.travel.hunt=spot control.travel.huntSkip=control.huntSkip
  for edge in pairs(control.huntBlocks) do control.travel.skip[edge]=true end
  if spot.via then
    control.travel.goal=spot.via.from control.travel.transfer=spot.id control.travel.portal=spot.via.to
    log("Hunt via "..spot.via.from.." to "..spot.via.to.." / 5,000 coins")
  end
  if control.areaPick and (control.batchLimit or control.targetPick) then
    control.batch={limit=control.batchLimit or 1,target=control.targetPick,catches={}}
    control.batchLimit=nil
  end
  if control.dexDiag then control.dexDiag("hunt_start") end
  log(("Hunt %s / area %s / %.1f%% missing"):format(spot.title,spot.area,spot.chance*100))
  control.refreshDex(false)
end
function control.huntComplete()
  local target=control.hunt
  if control.batch then return #control.batch.catches>=control.batch.limit end
  if not target or not control.farm or not control.collection.active or not control.collection.ready then return false end
  for id in pairs(target.weights) do if not control.collection.owned[id] then return false end end
  return true
end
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
function control.returnCenter()
  local lane=control.lane
  if not control.farm or not lane or not workspace then return end
  if control.returning then
    for _,v in ipairs(workspace:GetChildren()) do if v.Name:match("^Mapa3D_center_") then return true end end
  end
  return workspace:FindFirstChild("Mapa3D_center_"..lane.zone)
end
function control.homeStep(maps,zone,target)
  -- Walk known exits only. A matching landing at the edge can mark a missing reverse exit.
  local dirs={up={0,-1,"W"},down={0,1,"S"},left={-1,0,"A"},right={1,0,"D"}}
  local queue,seen={zone},{[zone]=true}
  if zone:match("^center_") and maps[zone] then
    for _,e in ipairs(maps[zone].exits or {}) do
      if e.dir=="down" and e.to==zone:sub(8) and maps[e.to] then return {x=e.x,y=e.y-1,key="S",to=e.to} end
    end
  end
  local head=1
  while head<=#queue do
    local here=queue[head] head=head+1
    local md=maps[here]
    if md then
      for _,e in ipairs(md.exits or {}) do
        local dir=dirs[e.dir]
        if dir and not e.need and maps[e.to] and not seen[e.to] then
          seen[e.to]=here==zone and {to=e.to,x=e.x-dir[1],y=e.y-dir[2],key=dir[3]} or seen[here]
          if e.to==target then return seen[e.to] end
          queue[#queue+1]=e.to
        end
      end
      if here==zone and maps[target] then
        for _,e in ipairs(maps[target].exits or {}) do
          if e.to==here and e.tx and e.ty and md.solid then
            local d=({down="up",up="down",left="right",right="left"})[e.dir]
            local dir=dirs[d]
            if dir then
              local x,y=e.tx+dir[1],e.ty+dir[2]
              local i=y*md.w+x+1
              if (x==0 or y==0 or x==md.w-1 or y==md.h-1) and md.solid:sub(i,i)=="0" then
                return {to=target,x=e.tx,y=e.ty,key=dir[3]}
              end
            end
          end
        end
      end
    end
  end
end
function control.patrol(allowed,report,maps,origins,root,onMap,plan,walk,tile,key,cross)
  for _,model in ipairs(workspace:GetChildren()) do
    local zone=model.Name:match("^Mapa3D_(.+)")
    if zone and maps[zone] and origins[zone] and onMap(zone) then
      local p=root.Position-origins[zone]
      local x,z=math.floor(p.X/4),math.floor(p.Z/4)
      local lane=control.lane
      if lane and lane.zone~=zone then return "Farm paused: map changed" end
      control.returning=nil
      local md=maps[zone]
      local spot=control.hunt or control.farmSpot
      if control.farmSpot and control.farmSpot.id~=zone then return "Farm paused: map changed" end
      local fresh=control.findLane(md,x,z,spot and spot.area)
      if not fresh then return "Farm paused: stand on a safe grass strip" end
      local along,across=x,z
      if lane and lane.vertical then along,across=z,x end
      if not lane or across~=lane.row or along<lane.left or along>lane.right
        or fresh.vertical~=lane.vertical or fresh.left>lane.left or fresh.right<lane.right then
        lane=fresh lane.zone=zone control.lane=lane
        log(("Farm lane: %s %d, tiles %d to %d"):format(lane.vertical and "column" or "row",lane.row,lane.left,lane.right))
      end
      -- Leave a braking tile at each end on longer strips. Never pathfind off the strip.
      local pad=lane.right-lane.left>=4 and 1 or 0
      local lo,hi=lane.left+pad,lane.right-pad
      local function position()
        local v=root.Position-origins[zone]
        local a,b=v.X/4,v.Z/4
        if lane.vertical then return b,a end
        return a,b
      end
      local start=position()
      if start<lo+1 then lane.goal=lane.right elseif start>=hi then lane.goal=lane.left end
      local forward=lane.goal==lane.right
      local code=lane.vertical and (forward and Enum.KeyCode.S or Enum.KeyCode.W) or (forward and Enum.KeyCode.D or Enum.KeyCode.A)
      local function moving()
        if control.lane~=lane or not onMap(zone) or chestBlocked() then return false end
        local a,b=position()
        if math.floor(b)~=lane.row or a<lane.left or a>=lane.right+1 then return false end
        if forward then return a<hi+.12 end
        return a>lo+.88
      end
      report((md.cave and not (md.grass or ""):find("1",1,true) and "Farming floor" or "Farming grass")..(forward and "  >" or "  <"))
      if not key(code,1,moving) then return "Interrupted" end
      if not allowed() or not onMap(zone) or chestBlocked() then return "Interrupted" end
      local a,b=position()
      if math.floor(b)~=lane.row or a<lane.left or a>=lane.right+1 then return "Farm paused: left grass strip" end
      if math.abs(a-start)<.08 then return "Path obstructed" end
      if not moving() then lane.goal=forward and lane.left or lane.right end
      return
    end
  end
end
function matchup.farmResult(h)
  local e=control.ev
  if e and h.result=="win" then
    e.wins=e.wins+1
    if e.wins>=(e.batch or 1) then e.check=true end
  elseif e then e.check=true end
  if not control.farm or not control.lane then return end
  if h.wild and h.mode=="wild" then control.emptyWalk=0 end
  if h.result~="loss" and (not h.wild or h.mode~="wild") then return end
  local area=control.lane
  if control.hunt and not control.areaPick and h.wild and h.mode=="wild" then
    if h.result=="caught" then control.dryBattles=0
    elseif h.result=="win" then control.dryBattles=(control.dryBattles or 0)+1 end
  end
  if h.result=="loss" then
    area.dry=nil area.checkPP=nil area.ppFails=nil area.confirmedDry=nil area.resetAt=nil area.resetChar=nil area.healPP=nil
    control.returning=true control.capture=nil control.rescue=nil matchup.party=nil matchup.empty={} matchup.boosts={}
    control.retryAt=os.clock()+2
  end
  if h.rareFarm or not h.farmFoe or (h.result~="win" and h.result~="loss") then return end
  area.history=area.history or {}
  table.insert(area.history,{foe=h.farmFoe,level=h.farmLevel})
  if #area.history>12 then table.remove(area.history,1) end
  if not prefs.autoLead then area.review=false area.since=0 return end
  area.since=(area.since or 0)+1
  if area.since>=4 or h.result=="loss" or h.lostHero then
    area.review=true area.since=0
  end
end
function matchup.lead(history,order)
  if not history or #history<3 or not order then return end
  local current,score,best,high
  for slot,key in ipairs(order) do
    local row=matchup.party[key]
    if row and not row.stale and row.hp and row.hp>0 then
      local sum,n=0,0
      for _,entry in ipairs(history) do
        local value,_,_,dur,known=matchup.reserve(row.who,row.hp,entry.foe,matchup.lookup(row.who,row.level,row.cap),
          row.level,entry.level,1,nil,key,row.cap)
        if dur and known~=0 then sum=sum+math.min(500,value) n=n+1 end
      end
      if n==#history then
        local rank=sum/n*(.65+.35*row.hp/row.cap)
        if not current then current=slot score=rank end
        if not high or rank>high then best=slot high=rank end
      elseif not current then return end
    end
  end
  if best and best~=current and high>score*1.22 then return best,high,score end
end
function control.ppOrder(order,party,dry)
  local first,last,healthy
  for i,k in ipairs(order) do
    local r=party[k]
    if not r or not r.hp then return end
    if r.hp>0 then
      if dry[k] then first=first or i else healthy=true end
    end
    if not dry[k] then last=i end
  end
  if not healthy then return nil,nil,"heal" end
  if first and last and first<last then return last,first,"swap" end
  return nil,nil,"done"
end
function control.reviewLead(token,lane)
  local pp=lane.checkPP and lane.dry
  if not prefs.autoLead and not pp then return end
  local c=getCanvas()
  local menu=c and c:FindFirstChild("Menu")
  local touch=c and c:FindFirstChild("Touch")
  local open=touch and touch:FindFirstChild("Toque")
  open=open and open:FindFirstChild("Menu")
  if not menu or not ready(open) or chestBlocked() then return end
  local function valid()
    local b=c:FindFirstChild("Battle")
    return alive and enabled and epoch==token and control.farm and control.lane==lane and not control.capture
      and not visible(b and b:FindFirstChild("Batalha")) and not control.raid(b)
  end
  local function tap(b)
    if not valid() or not ready(b) then return false end
    local point=b.AbsolutePosition+b.AbsoluteSize*.5
    for _,hit in ipairs(PlayerGui:GetGuiObjectsAtPosition(point.X,point.Y)) do
      if hit==b or hit:IsDescendantOf(b) then break end
      if hit.Active then return false end
    end
    local p=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
    if not control.movePointer(p.X,p.Y,b) then return false end task.wait(.08)
    if not valid() or not ready(b) then return false end
    local up=control.mouse(p.X,p.Y,false,nil,b)
    task.wait(.07) up() task.wait(.35)
    return valid()
  end
  local function startItem(name)
    local start=menu:FindFirstChild("MenuStart")
    return visible(start) and start:FindFirstChild(name,true) or nil
  end
  if not tap(open) then return end
  local party=startItem("Op_party")
  if not party or not party:FindFirstChild("menu_team",true) or not tap(party) then tap(startItem("Op_close")) return end
  local function scan()
    local e=menu:FindFirstChild("Equipe")
    if not visible(e) then return end
    local board=e:FindFirstChild("Prancha")
    local list=board and board:FindFirstChild("Equipe")
    local detail=board and board:FindFirstChild("Detalhe")
    if not list or not detail then return end
    local cards=buttons(list)
    local order=matchup.scanGear(e)
    if not order or #order~=#cards or #order<1 then return end
    for i,b in ipairs(cards) do
      if b.Name~="Card_"..i or not matchup.party[order[i]] then return end
    end
    return order,cards,detail:FindFirstChild("Escolhido")
  end
  local function apply()
    if not prefs.autoLead and not pp then return end
    local order,cards=scan()
    if not order then return end
    local slot,high,score,dest,action
    if pp then
      slot,dest,action=control.ppOrder(order,matchup.party,pp)
      if action=="heal" or action=="done" then
        lane.checkPP=nil lane.ppFails=nil lane.healPP=action=="heal" lane.confirmedDry=lane.healPP
        return
      end
    else
      dest=1
      slot,high,score=matchup.lead(lane.history,order)
      if slot and lane.dry and lane.dry[order[slot]] then return end
    end
    matchup.history:event("farm_review",{zone=lane.zone,encounters=#(lane.history or {}),lead=order[1],
      candidate=slot and order[slot],score=high,previous=score})
    if not slot or slot==1 then return end
    local target=order[slot]
    if not tap(cards[slot]) then return end
    local check,_,chosen=scan()
    if not check or check[slot]~=target or not visible(chosen) then return end
    local row=matchup.party[target]
    local lv,hp,cap=matchup.stats(chosen)
    if (lv and lv~=row.level) or hp~=row.hp or cap~=row.cap then return end
    local swap,matched
    for _,v in ipairs(chosen:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and battleName(letters(v))==row.who then matched=true end
    end
    for _,b in ipairs(buttons(chosen)) do if battleName(letters(b))=="swap" then swap=b end end
    if not lv then for key,r in pairs(matchup.party) do if key~=target and r and r.who==row.who and r.hp==hp and r.cap==cap then return end end end
    if not (pp or prefs.autoLead) or not matched or not tap(swap) then return end
    local now,targets=scan()
    if not now or now[slot]~=target or now[dest]~=order[dest] then return end
    local prompt=false
    for _,v in ipairs(menu.Equipe:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and letters(v):find("^231:67,75:94,461:67,211:94,") then prompt=true end
    end
    if not (pp or prefs.autoLead) or not prompt or not tap(targets[dest]) then return end
    local after=scan()
    local verified=after and after[dest]==target and after[slot]==order[dest]
    if pp then
      matchup.history:event('farm_pp_swap',{hero=order[dest],from=dest,to=slot,verified=verified==true})
      if verified then lane.ppFails=0 return true end
      return
    end
    matchup.history:event("farm_lead",{hero=target,prior=order[1],verified=verified==true,score=high,previous=score,zone=lane.zone})
    log(verified and ("Farm lead: "..row.who.." Lv"..row.level) or "Farm lead change unconfirmed")
  end
  local ok=pcall(function() for i=1,7 do if not apply() then break end end end)
  if not ok then log("Team review unavailable") end
  -- A slow Team transition can swallow the first close click.
  for attempt=1,4 do
    if not valid() then return end
    local e=menu:FindFirstChild("Equipe")
    if visible(e) then
      tap(e:FindFirstChild("Fechar",true))
    elseif startItem("Op_close") then
      tap(startItem("Op_close"))
    else
      return
    end
    task.wait(.15)
  end
  if valid() and visible(menu:FindFirstChild("Equipe")) then log("Farm: Team did not close") end
end
do
  function control.paintEV()
    local e=control.ev
    control.evButton.Text=e and "Broly EV training: On" or "Broly EV training: Off"
    control.evButton.TextColor3=e and mint or ink
    local r=e or control.evLast
    control.evLabel.Text=r and r.atk and ("Attack %d/252   Speed %d/252   Other %d"):format(r.atk,r.spe,r.other)
      or (e and "Checking Broly in Advanced Stats" or "Fight all encounters with Broly in slot 1")
  end
  function control.setEV(on)
    if not on then control.setFarm(false) enable(false) return end
    if chestBlocked() then show("Start EV training outside battle with menus closed") return end
    enable(false)
    control.setFarm(true)
    control.ev={check=true,wins=0}
    control.paintEV()
    enable(true)
  end
  function control.evStop(msg)
    enable(false)
    control.setFarm(false)
    gui.Enabled=true
    show(msg) log(msg)
    return nil,msg
  end
  function control.evProgress(e,rows)
    assert(#rows==6,"Expected six EVs")
    table.sort(rows,function(a,b) return a.y<b.y end)
    local sum=0
    for i,r in ipairs(rows) do
      assert(r.n and r.n>=0 and r.n<=252 and math.abs(r.y-(.216+(i-1)*.0925))<.045,"Invalid EV row")
      sum=sum+r.n
    end
    local a,b=rows[2].n,rows[6].n
    e.atk,e.spe,e.other=a,b,sum-a-b
    e.check=false e.wins=0
    e.batch=e.scanned and math.max(1,math.min(8,math.floor(math.max(252-a,252-b)/6))) or 1
    e.scanned=true
    return a==252 and b==252
  end
  function control.readEV(e,allowed)
    local c=getCanvas()
    local m=c.Menu
    local function valid()
      return allowed() and control.ev==e and not visible(c.Battle:FindFirstChild("Batalha"))
    end
    local function tap(b)
      assert(valid() and b and ready(b),"Missing menu button")
      local pos=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
      assert(control.movePointer(pos.X,pos.Y,b))
      task.wait(.08)
      assert(valid() and ready(b))
      local up=control.mouse(pos.X,pos.Y,true,nil,b)
      task.wait(.07) up() task.wait(.46)
      assert(valid())
    end
    local function tabKey()
      assert(valid())
      local up=control.key(Enum.KeyCode.Tab)
      task.wait(.08) up() task.wait(.42)
      assert(valid())
    end
    local function find(root,name,parent)
      for _,v in ipairs(root:GetDescendants()) do
        if v:IsA("GuiButton") and v.Parent.Name==parent and visible(v) and battleName(letters(v))==name then return v end
      end
    end
    tabKey()
    tap(m.MenuStart:FindFirstChild("Op_party",true))
    local card=m.Equipe.Prancha.Equipe.Card_1
    assert(battleName(letters(card:FindFirstChild("Miolo",true)))=="broly","Put Broly first")
    tap(find(m.Equipe,"summary","Escolhido"))
    local board=m.Resumo.Prancha
    local data=board.Conteudo
    tap(find(data,"stats","Conteudo"))
    if not find(data,"basic","Aba") then tap(find(data,"advanced","Aba")) end
    assert(find(data,"basic","Aba"),"Advanced unavailable")
    local broly=false
    for _,v in ipairs(board:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent.Name=="Cartao" and battleName(letters(v))=="broly" then broly=true end
    end
    assert(broly,"Check Broly summary")
    local aba=data.Aba
    local rows={}
    for _,v in ipairs(aba:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) and v.Parent.Parent==aba and v.Parent.Name=="TextoPixel" then
        local offset=v.AbsolutePosition-aba.AbsolutePosition
        local y=offset.Y/aba.AbsoluteSize.Y
        if offset.X/aba.AbsoluteSize.X>.88 and y>.17 and y<.73 then
          table.insert(rows,{y=y,n=tonumber(word(v,digits))})
        end
      end
    end
    local done=control.evProgress(e,rows)
    control.evLast=e control.paintEV() log("Broly EVs: "..control.evLabel.Text)
    tap(data.Fechar)
    tap(m.Equipe.Prancha.Detalhe.Fechar)
    if visible(m:FindFirstChild("MenuStart")) then tabKey() end
    assert(not visible(m:FindFirstChild("MenuStart")),"Close menu")
    return done
  end
end
function control.resumeLane(lane)
  if not lane or not lane.zone or not lane.left or not lane.right or not lane.row then return false end
  control.travel={goal=lane.zone,title="saved grass",returnLane=lane,at=0,fail=0,steps=0,skip={}}
  control.travelBtn.Text="Cancel travel"
  control.travelDetail.Text="Returning to "..lane.zone
  log("Farm return / "..lane.zone)
  return true
end
-- Count completed patrol time only. Pauses, travel, menus and combat never
-- advance this timer. A moving avatar alone is not proof of wild encounters.
function control.checkEmptyLane()
  local z=control.hunt
  if not z or not control.farm or control.returning or (control.emptyWalk or 0)<60 then return false end
  control.emptyWalk=0
  local reason="No wild battles in 60s / "..z.title.." "..z.area
  log(reason)
  if control.areaPick or control.batch then
    enable(false) show("No encounters. Choose another lane.") return true
  end
  local skip=control.huntSkip or {}
  skip[z.id.."/"..z.area]=true
  control.beginHunt(true,skip)
  return true
end
function control.runFarm()
  if control.farm and control.returning and control.lane and not control.moving and not control.travel and
    not matchup.history.active and not control.capture and not chestBlocked() and os.clock()>=(control.retryAt or 0) then
    if control.resumeLane(control.lane) then return true end
  end
  if control.hunt and control.farm and not control.moving and not control.capture and not questBusy and not chestBusy and not matchup.history.active and not chestBlocked() then
    if control.justCaught then return false end
    if control.checkEmptyLane() then return true end
    if not control.returning and not control.areaPick and (control.dryBattles or 0)>=32 then
      local z=control.hunt
      local skip=control.huntSkip or {}
      skip[z.id.."/"..z.area]=true
      local ok,nextArea=pcall(control.huntData,skip)
      control.dryBattles=0
      if ok and nextArea then
        log("Rotating after 32 battles without a catch")
        control.beginHunt(true,skip) return true
      end
    end
    if not control.returning and control.huntComplete() then
      if control.batch then
        local ok,rows=pcall(control.zoneList)
        local row=ok and control.nearestCenter(rows)
        local inspect=control.batch.target
        control.setFarm(false)
        if row and row.n>0 then
          control.startTravel(row) control.travel.nearest=true
          control.travel.inspect=inspect control.travel.resume=control.areaPick
          log("Box batch complete / returning to Center")
        else enable(false) show("Batch complete. Check the Box") end
        return true
      end
      if control.areaPick then
        control.setFarm(false) enable(false) show("Selected area complete")
      else control.beginHunt(true,control.huntSkip) end
      return true
    end
  end
  if control.moving then return true end
  if not control.farm or chestBlocked() then return false end
  if os.clock()<(control.retryAt or 0) then return true end
  if questBusy or chestBusy then return true end
  local token,char=epoch,LP.Character
  if not char then return true end
  local function allowed()
    return alive and enabled and control.farm and token==epoch and LP.Character==char
  end
  control.moving=true
  task.spawn(function()
    local lane=control.lane
    local e=control.ev
    if e and e.check then
      show("Checking Broly EVs")
      local was=gui.Enabled
      gui.Enabled=false
      local ok,done=pcall(control.readEV,e,allowed)
      if alive and was then gui.Enabled=true end
      control.moving=false
      if allowed() and control.ev==e then
        if not ok then log(tostring(done)) control.evStop("Check Broly in slot 1 and close menus")
        elseif done then control.evStop("Broly reached 252 Attack and Speed EVs") end
      end
      return
    end
    if not e and lane and lane.healPP and not control.returning then
      control.moving=false
      local hum=char:FindFirstChildOfClass("Humanoid")
      if lane.confirmedDry and not lane.resetAt and hum and hum.Health>0 and allowed() and not matchup.history.active then
        lane.resetAt=os.clock() lane.resetChar=char
        log("All living attackers out of PP / reset and return")
        control.retryAt=os.clock()+6
        hum.Health=0
        return
      end
      if lane.resetAt and char~=lane.resetChar and lane.resetChar then
        lane.dry=nil lane.healPP=nil lane.confirmedDry=nil lane.resetAt=nil lane.resetChar=nil
        matchup.empty={} matchup.party=nil control.returning=true
        return
      end
      local ok,rows=pcall(control.zoneList,true)
      local center=ok and control.nearestCenter(rows)
      if not center then enable(false) show("PP empty / no reachable Center") return end
      control.travel={goal=center.id,title="PP recovery",healLane=lane,at=0,fail=0,steps=0,skip={}}
      log("Attack PP empty / nurse then return to "..lane.zone)
      return
    end
    if not e and lane and (lane.checkPP or (prefs.autoLead and lane.review)) and not control.returning then
      if lane.checkPP then lane.ppFails=(lane.ppFails or 0)+1 end
      lane.review=false
      local fine=pcall(control.reviewLead,token,lane)
      if lane.checkPP and (lane.ppFails or 0)>=3 and allowed() then
        lane.checkPP=nil lane.healPP=nil
        log("PP check uncertain / continuing farm")
      end
      if not fine and allowed() then log("Farm lead review skipped") end
      control.moving=false
      return
    end
    local walkedAt=not control.returning and control.hunt and os.clock()
    local ok,msg=pcall(nurseTrip,allowed,show,control.patrol)
    control.moving=false
    if not allowed() then return end
    if walkedAt and ok and not msg and control.lane and not matchup.history.active then
      control.emptyWalk=(control.emptyWalk or 0)+math.min(1.5,os.clock()-walkedAt)
    end
    if ok and msg=="Interrupted" then control.retryAt=os.clock()+.85 return end
    if ok and (msg=="Path obstructed" or msg=="No clear route" or msg=="Walk timed out") then
      -- The character can freeze before the battle HUD mounts. Defer only walking.
      control.stalls=math.min(5,(control.stalls or 0)+1)
      control.retryAt=os.clock()+control.stalls
      local lane=control.lane
      if lane and control.stalls%2==0 then
        lane.goal=lane.goal==lane.left and lane.right or lane.left
      end
      if control.stalls>=5 and control.hunt and not control.areaPick and not control.batch then
        if chestBlocked() or matchup.history.active or control.capture then return end
        local z=control.hunt
        local skip=control.huntSkip or {}
        skip[z.id.."/"..z.area]=true
        log("Lane blocked / rerouting from "..z.title)
        control.beginHunt(true,skip)
        return
      end
      if control.returning and control.stalls>=5 then
        enable(false) show("Farm paused: return path blocked") return
      end
      if control.stalls>=3 then show("Farm: path blocked, retrying") end
      return
    end
    control.stalls=0
    if ok and control.hunt and not control.areaPick and not control.batch and
       (msg=="Farm paused: left grass strip" or msg=="Farm paused: stand on a safe grass strip" or msg=="Farm paused: map changed") then
      if chestBlocked() or matchup.history.active or control.capture then return end
      local skip=control.huntSkip or {}
      local z=control.hunt
      local name=z.id.."/"..z.area
      control.laneRetries=control.laneRetries or {}
      control.laneRetries[name]=(control.laneRetries[name] or 0)+1
      if control.laneRetries[name]>2 then skip[name]=true end
      log("Replanning hunt / "..msg)
      control.beginHunt(true,skip)
      return
    end
    if ok and control.farmSpot and not control.hunt and not control.travel and not control.capture
      and not matchup.history.active and not chestBlocked() and (msg=="Farm paused: map changed"
      or msg=="Farm paused: left grass strip" or msg=="Farm paused: stand on a safe grass strip") then
      local spot=control.farmSpot
      if os.clock()-(spot.recoveryAt or -100)>60 then spot.recoveries=0 end
      if (spot.recoveries or 0)<3 then
        spot.recoveryAt=os.clock()
        spot.recoveries=(spot.recoveries or 0)+1
        log("Replanning farm / "..spot.label.." / "..msg)
        control.startTravel({id=spot.id,title=spot.label,n=spot.n,farmSpot=spot})
        control.travel.farmSpot=spot
        control.farmButton.Text="Cancel trip  [F6]"
        return
      end
    end
    if not ok or msg then
      enable(false)
      local reason=ok and msg or "Farm route error"
      show(reason) log(reason)
    end
  end)
  return true
end
function control.dialogueKey(b)
  local parts={b.Text}
  for _,x in ipairs(b.Parent:GetDescendants()) do
    if x:IsA("TextLabel") and visible(x) then
      parts[#parts+1]=x.Text
    elseif x:IsA("ImageLabel") and x.Visible and x.Parent.Name=="Miolo" and visible(x.Parent) then
      local offset=x.ImageRectOffset
      parts[#parts+1]=offset.X
      parts[#parts+1]=offset.Y
    end
  end
  return table.concat(parts,"|")
end
function control.inviteNo(w)
  if w.Name~="Confirmar" or not visible(w) then return end
  local invite,no
  for _,v in ipairs(w:GetDescendants()) do
    if v.Name=="Miolo" and visible(v) then
      local label=word(v) or battleName(letters(v))
      if label and (label:match("invite$") or label:match("invitation$")) then invite=true end
    elseif v.Name=="Botao" and v:IsA("TextButton") and ready(v) then
      for _,layer in ipairs(v:GetDescendants()) do
        if layer.Name=="Miolo" and visible(layer) then
          local action=word(layer) or battleName(letters(layer))
          if action=="no" or action=="decline" then no=v end
        end
      end
    end
  end
  if invite then return no end
end
function control.restoreRaidFocus()
  local s=control.raidFocus
  control.raidFocus=nil
  if s and s.cam==workspace.CurrentCamera and s.cam.Focus==s.last then s.cam.Focus=s.saved end
end
function control.updateRaidFocus()
  local cam=workspace and workspace.CurrentCamera
  local s=control.raidFocus
  if not cam or (s and s.cam~=cam) or cam.CameraType~=Enum.CameraType.Scriptable
    or not workspace:FindFirstChild("Mapa3D_itachi_garganta") or not workspace:FindFirstChild("AA_RaidArena") then
    if s then control.restoreRaidFocus() end
    return
  end
  if not s or cam.Focus~=s.last then
    if (cam.Focus.Position-cam.CFrame.Position).Magnitude<1000 then control.raidFocus=nil return end
    s={cam=cam,saved=cam.Focus}
    control.raidFocus=s
  end
  cam.Focus=cam.CFrame*CFrame.new(0,0,-40)
  s.last=cam.Focus
end
-- Bind each loop to the current rift and verify its title before every launch.
do
  local title="218:67,1:67,105:67,40:67,322:94,257:67,140:67,205:67,257:67,105:67,179:67,218:67,218:67,1:67"
  local rim="218:67,164:94,498:67,49:94,27:94,49:94"
  local itTitle="218:67,1:67,105:67,40:67,322:94,105:67,244:67,1:67,27:67,92:67,105:67"
  local luffy="140:67,49:94,140:94,140:94,237:94"
  local function zoneBoss()
    local r=control.localRaid()
    if r and r.zone==control.raidTarget.zone then return control.raidTarget.name end
  end
  local function atRift(boss)
    if not boss or zoneBoss()~=boss then return false end
    local id=control.raidTarget.zone
    local root=LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
    local origin=require(game.ReplicatedStorage.AventuraAnime.Client.Overworld3D).ORIGIN[id]
    if not root or not origin then return false end
    local p=root.Position-origin
    local x,y=math.floor(p.X/4),math.floor(p.Z/4)
    return (x==control.raidTarget.x or x==control.raidTarget.x+1) and y==2
  end
  -- Compare walking distance with the nearest Center plus the three Wisteria crossings.
  function control.itachiCenter(rows,direct)
    for _,row in ipairs(rows) do if row.id=="center_glicinias" and row.n==0 then return end end
    local center=control.nearestCenter(rows,{center_glicinias=true})
    if center and (not direct or center.n+3<direct) then return center end
  end
  function control.startRaidTrip()
    local r=control.raidTarget
    if not r[control.riftMode] then return end
    local ok,rows=pcall(control.zoneList)
    if ok then
      if r.name=="Itachi" then
        local direct
        for _,row in ipairs(rows) do if row.id==r.zone then direct=row.n break end end
        local center=control.itachiCenter(rows,direct)
        if center then
          control.startTravel({id=center.id,n=center.n,title="Wisteria via "..center.title,transfer=true})
          control.travel.raid=r.name control.travel.transfer=r.zone
          control.paintRaidPage()
          return
        end
      end
      for _,row in ipairs(rows) do
        if row.id==r.zone and row.n then
          local c=getCanvas()
          local m=c and c:FindFirstChild("Menu")
          if row.n==0 and atRift(r.name) and (visible(m and m:FindFirstChild("RaidScreen")) or control.raid(c and c:FindFirstChild("Battle"))) then
            if not enabled then enable(true) end
            control.setRift(true)
          else
            control.startTravel(row)
            control.travel.raid=r.name
            control.paintRaidPage()
          end
          return
        end
      end
    end
    show("No mapped route to "..r.area)
    log("Raid route unavailable / "..r.area)
  end
  local function readPanel(panel,boss)
    local t={expected=boss}
    local pick=control.raidPick
    local wanted=pick and pick.name or (boss=="Itachi" and "luffy" or "rimuru")
    for _,v in ipairs(panel:GetDescendants()) do
      if v.Name=="Miolo" and visible(v) then
        local b=v:FindFirstAncestorWhichIsA("GuiButton")
        if v.Parent.Name=="Texto" then
          local sig=letters(v.Parent)
          local action=b and battleName(sig)
          if action=="chooseanimon" or action=="solo" or action=="begin" then t[action]=b end
          if action=="solo" then t.leader=true end
          if sig==title then t.boss="Ulquiorra"
          elseif sig==itTitle then t.boss="Itachi"
          elseif sig:match("^218:67,1:67,105:67,40:67,322:94,") then
            local name=battleName(sig:match("^218:67,1:67,105:67,40:67,322:94,(.*)$"))
            for _,r in ipairs(control.raids) do if name==r.name:lower() then t.boss=r.name end end
          elseif sig=="53:67,1:67,231:67,309:67" then t.easy=b
          elseif sig=="92:67,1:67,218:67,40:67" then t.hard=b
          elseif battleName(sig)==wanted then
            if b and b.Name:match("^Card_") then t.card=b
            elseif v.Parent.Parent.Name=="Escolhido" then t.selected=true end
          elseif sig=="27:67,92:67,179:67,179:67,231:67,53:67" then t.choose=b
          elseif sig=="218:67,461:67,164:94,127:94,1:67,1:94,164:94,498:67,14:94,1:94" then t.picker=true end
        elseif v.Parent.Name=="TextoPixel" then
          local s=word(v,setmetatable({},{__index=function() return "?" end})) or ""
          if s:match("^yours") then t.hero=s:match("^yours[^%a]*(%a+)lv") or (s:find(wanted.."lv",1,true) and wanted) or "other"
          elseif s=="notready" then t.waiting=true
          elseif s=="leader" then t.leader=true
          elseif s=="solo" or s=="begin" or s=="chooseanimon" then t[s]=b end
        end
      end
    end
    if pick and t.picker then
      local detail=panel:FindFirstChild("Escolhido",true)
      if detail and t.selected then
        local lv,_,cap=matchup.stats(detail)
        if (lv and lv~=pick.level) or (cap and cap~=pick.cap) then t.selected=false end
      end
      t.card=nil
      for _,card in ipairs(panel:GetDescendants()) do
        if card.Name:match("^Card_%d+$") and visible(card) then
          local lv,hp,cap=matchup.stats(card)
          if lv==pick.level and cap==pick.cap then
            for _,v in ipairs(card:GetDescendants()) do
              if v.Name=="Miolo" and battleName(letters(v))==wanted then t.card=card end
            end
          end
        end
      end
      if not t.card then t.selected=false end
    end
    local function blue(b)
      local face=b and b:FindFirstChild("Corpo")
      local img=face and face:FindFirstChild("button")
      return img and img.ImageColor3.G
    end
    local a,h=blue(t.easy),blue(t.hard)
    if t.boss=="Itachi" and t.easy and not t.hard then t.mode="Easy"
    elseif (t.boss=="Yoriichi" or t.boss=="Kokushibo") and t.hard and not t.easy then t.mode="Hard"
    elseif a and h and math.abs(a-h)>.18 then t.mode=a>h and "Easy" or "Hard" end
    return t
  end
  function control.riftChoice(t)
    local boss=t.expected or t.boss
    local hero=control.raidPick and control.raidPick.name or (boss=="Itachi" and "Luffy" or "Rimuru")
    if (boss=="Yoriichi" or boss=="Kokushibo") and control.riftMode~="Hard" then return nil,"Hard only" end
    if boss=="Itachi" and control.riftMode~="Easy" then return nil,"Itachi requires Easy" end
    if t.picker then
      if t.selected then return t.choose,"Confirm "..hero end
      return t.card,t.card and ("Select "..hero) or (hero.." missing from team")

    end
    if not t.boss or t.boss~=boss or not t.mode then return nil,"Waiting for matching raid lobby" end
    local level=control.riftMode
    if t.mode~=level then
      if not t.leader then return nil,"Waiting for raid leader" end
      if level=="Hard" then return t.hard,"Set difficulty to Hard" end
      return t.easy,"Set difficulty to Easy"
    end
    if not t.hero then return nil,"Reading raid hero" end
    if not t.confirmed or t.hero~=hero:lower() then return t.chooseanimon,"Choose raid hero" end
    if t.waiting then return nil,"Waiting for players to ready up" end
    if not t.leader then return nil,"Waiting for raid leader" end
    return t.solo or t.begin,level..(t.solo and (" solo with "..hero) or " with ready party"),true
  end
  function control.setRift(on)
  if on and control.travel then control.stopTravel() end
    if on then
      if questOn then setQuest(false) end
      if control.farm then control.setFarm(false) end
    end
    local boss=on and control.raidTarget.name
    control.raidClock(os.clock(),enabled and on)
    control.rift=on and {count=0,at=0,boss=boss} or nil
    control.raidPaint()
    control.paintRaidPage()
    log(on and control.riftMode.." raid / "..(boss or "Waiting for rift") or "Auto Raid off")
  end
  -- Debounce the same action, but allow a new, verified panel to proceed promptly.
  function control.riftDelay(starting,note)
    if starting then return 4 end
    if note=="Raid reward: Continue" then return .8 end
    if note=="Open Garganta rift" then return 1 end
    return .75
  end
  -- Retry covered buttons without moving the panel or stealing a drag.
  function control.raidHit(b,hits)
    local covered=false
    for _,hit in ipairs(hits) do
      if hit==b or hit:IsDescendantOf(b) then return covered and "panel" or "clear" end
      if hit.Active then
        if hit==frame or hit:IsDescendantOf(frame) then covered=true else return "blocked" end
      end
    end
    return "blocked"
  end
  function control.riftStep(c)
    local r=control.rift
    if not r or not c then return false end
    local battle=c:FindFirstChild("Battle")
    if control.raid(battle) then
      if not r.fighting then
        r.confirmed=nil r.selecting=nil r.fighting=true r.count=r.count+1 r.last=nil r.tries=0
        control.paintRaidPage()
        control.raidPaint()
        log("Raid started #"..r.count)
      end
      return false
    end
    if visible(battle and battle:FindFirstChild("Batalha")) then return false end
    if r.fighting then r.fighting=false r.lastClosed=os.clock() r.at=r.lastClosed+.12 end
    if os.clock()<r.at or chestBusy or control.moving then return true end
    r.at=os.clock()+.12
    local m=c:FindFirstChild("Menu")
    r.boss=r.boss or zoneBoss()
    local party=m and m:FindFirstChild("Equipe")
    local lobby=m and m:FindFirstChild("RaidScreen")
    local b,note,starting,solo
    local dialog=c:FindFirstChild("Dialog")
    local reward=dialog and dialog:FindFirstChild("RaidBau")
    if visible(reward) then
      local run=matchup.history.raidRun
      if run and run.prizeAt and os.clock()-run.prizeAt<2 then
        show("Reading raid reward")
        return true
      end
      note="Waiting for free Continue"
      for _,v in ipairs(reward:GetDescendants()) do
        if v:IsA("GuiButton") and visible(v) and letters(v)=="27:67,179:67,166:67,244:67,105:67,166:67,257:67,53:67" then
          b=v note="Raid reward: Continue"
          break
        end
      end
    elseif not r.boss or zoneBoss()~=r.boss then
      show("Stand at the selected raid rift") return true
    elseif visible(party) then
      if r.selecting or party:FindFirstChild('Escolhido',true) then
        local t=readPanel(party,r.boss)
        b,note=control.riftChoice(t)
        if not t.picker then b=nil note="Waiting for raid picker" end
      end
    elseif visible(lobby) then
      local t=readPanel(lobby,r.boss)
      solo=t.solo~=nil
      t.confirmed=t.hero==(control.raidPick and control.raidPick.name or (r.boss=="Itachi" and "luffy" or "rimuru"))
      b,note,starting=control.riftChoice(t)
      r.selecting=b~=nil and b==t.chooseanimon
    else
      local d=c:FindFirstChild("Dialog")
      local dia=d and d:FindFirstChild("Dialogo")
      if d and (visible(dia and dia:FindFirstChild("Caixa")) or visible(d:FindFirstChild("Confirmar")) or visible(d:FindFirstChild("Escolha"))) then return false end
      local prompt=c:FindFirstChild("AvisoInteracao")
      if atRift(r.boss) and visible(prompt) then r.confirmed=nil r.selecting=nil b=prompt:FindFirstChild("Toque") note="Open Garganta rift" end
    end
    if not note and r.launch and os.clock()-r.launch.at<25 then note="Entering the raid" end
    show(note or "Stand at the Garganta rift")
    if not b or not ready(b) then return true end
    if r.last==note and os.clock()<(r.retry or 0) then return true end
    if r.last~=note then r.last=note r.tries=0 end
    if r.tries>=4 then show("Raid stalled: "..note) r.at=os.clock()+12 r.tries=0 return true end
    local p=b.AbsolutePosition+b.AbsoluteSize*.5
    local function check()
      return control.raidHit(b,PlayerGui:GetGuiObjectsAtPosition(p.X,p.Y))
    end
    local hit=check()
    if hit=="panel" and r.tries>=1 and not control.pointerBusy() and frame.Visible then
      frame.Visible=false
      task.delay(.18,function() if alive and frame.Parent then frame.Visible=true end end)
      hit=check()
    end
    if hit=="blocked" then show("Uncover the raid button") return true end
    local covered=hit=="panel"
    p=p+GuiService:GetGuiInset()
    r.tries=r.tries+1
    local now=os.clock()
    r.retry=now+control.riftDelay(starting,note)
    r.at=now+.24
    if note:match("^Confirm ") then r.confirmed=os.clock() end
    if note=="Choose raid hero" then r.confirmed=nil end
    if starting then
      r.launch={at=now,solo=solo,level=control.riftMode}
      r.at=now+4
    end
    log(note)
    if note=="Choose raid hero" and r.tries%2==0 and not covered and not control.pointerBusy() and control.focused() and not control.background() then
      VIM:SendMouseButtonEvent(p.X,p.Y,0,true,game,0)
      task.delay(.07,function() VIM:SendMouseButtonEvent(p.X,p.Y,0,false,game,0) end)
      return true
    end
    if not covered and not control.movePointer(p.X,p.Y,b) then return false end
    local up=control.mouse(p.X,p.Y,false,nil,b,covered)
    task.delay(.08,up)
    return true
  end
end
function control.dismissInvite()
  if not enabled or not (control.farm or questOn) then return false end
  local c=getCanvas()
  local d=c and c:FindFirstChild("Dialog")
  if not visible(d) or not d:FindFirstChild("Confirmar") then return false end
  for _,w in ipairs(d:GetChildren()) do
    local b=control.inviteNo(w)
    if b then
      local center=b.AbsolutePosition+b.AbsoluteSize*.5
      for _,hit in ipairs(PlayerGui:GetGuiObjectsAtPosition(center.X,center.Y)) do
        if hit==b or hit:IsDescendantOf(b) then
          if control.inviteLast==b and os.clock()<(control.inviteAt or 0) then return true end
          control.inviteLast=b control.inviteAt=os.clock()+1
          pending=nil nextTick=os.clock()+.35
          local pos=center+GuiService:GetGuiInset()
          local release=control.mouse(pos.X,pos.Y,true,"invite",b)
          task.wait(.06) release()
          log("Invite: pressed No")
          return true
        end
        if hit.Active then break end
      end
    end
  end
  return false
end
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
-- Never interact with purchase choices. Only the observed platform sheet's header X is eligible.
function control.purchaseX(header)
  local amount=header:FindFirstChild("RobuxAmount",true)
  if not amount or not amount:IsA("TextLabel") or not amount.Visible then return end
  local title=amount.Text:lower()
  if title~="buy robux and item" and title~="buy robux" and title~="buy item" then return end
  local c=header:FindFirstChild("Content")
  local x=c and c:FindFirstChild("CloseAffordance")
  local icon=x and x:FindFirstChild("Icon")
  if not (x and x:IsA("ImageButton") and x.Visible and x.Active and x.Interactable and icon
    and icon:IsA("TextLabel") and icon.Visible and icon.Text=="x") then return false end
  return x
end
function control.checkPurchase()
  local core=game:GetService("CoreGui")
  for _,gui in ipairs(core:GetChildren()) do
    if gui.Name=="FoundationOverlay" and gui:IsA("ScreenGui") and gui.Enabled then
      for _,safe in ipairs(gui:GetChildren()) do
        local content=safe.Name=='SafeAreaFrame' and safe
        for _,name in ipairs({"OverlayPortal","SheetContainer","Frame","Sheet","Content","Header"}) do
          if not content or (content:IsA("GuiObject") and not content.Visible) then content=nil break end
          if name=="SheetContainer" then content=content:FindFirstChild("ShadowHost") or content end
          content=content:FindFirstChild(name)
        end
        if content and content.Visible then
          local x=control.purchaseX(content)
          if x~=nil then
            if not x or x.AbsoluteSize.X<8 or x.AbsoluteSize.Y<8 then return false end
            local point=x.AbsolutePosition+x.AbsoluteSize*.5
            for _,obj in ipairs(core:GetGuiObjectsAtPosition(point.X,point.Y)) do
              if obj==x or obj:IsDescendantOf(x) then return x end
              if obj:IsA("GuiButton") and obj.Active then return false end
            end
            return false
          end
        end
      end
    end
  end
end
function control.purchaseStep()
  local now=os.clock()
  if now<(control.purchaseAt or 0) then return control.purchaseHold end
  control.purchaseAt=now+.2
  local ok,x=pcall(control.checkPurchase)
  if not ok and control.purchaseHold then ok=true x=false end
  if not ok or x==nil then
    if control.purchaseHold and ok then log("Robux offer dismissed") end
    control.purchaseHold=nil control.purchaseSince=nil
    return false
  end
  if not control.purchaseHold then
    control.purchaseHold=true control.purchaseSince=now
    for _,release in pairs(control.held) do pcall(release) end
  end
  if now-control.purchaseSince>4 then
    enable(false) control.purchaseHold=nil control.purchaseSince=nil
    show("Check purchase window") log("Paused / unable to close Robux offer")
  elseif x and now-control.purchaseSince>.25 and now>=(control.nextClose or 0) then
    control.nextClose=now+1
    local point=x.AbsolutePosition+x.AbsoluteSize*.5+GuiService:GetGuiInset()
    if control.pointerBusy() then return end
    local valid,current=pcall(control.checkPurchase)
    if not valid or current~=x then return true end
    local release=control.press("purchaseClose",function(down)
      game:GetService("VirtualInputManager"):SendMouseButtonEvent(point.X,point.Y,0,down,game,0)
    end)
    task.delay(.06,release)
  end
  return true
end
function control.pillarStep(menu)
  local window
  if menu then
    for _,v in ipairs(menu:GetChildren()) do
      if v.Name:match("^PillarGuard%d*$") and visible(v) then window=v break end
    end
  end
  local s=control.pillar
  if s and (s.window~=window or s.epoch~=epoch or not visible(window) or UIS:GetFocusedTextBox()) then
    if s.up then s.up() end
    control.pillar=nil s=nil
  end
  if not visible(window) then return false end
  if UIS:GetFocusedTextBox() then return true end
  if not s then
    local board=window:FindFirstChild("Prancha")
    local panel=board and board:FindFirstChild("Painel")
    local field=panel and panel:FindFirstChild("Campo")
    if not visible(field) then return true end
    local keys={}
    for _,b in ipairs(panel:GetChildren()) do
      if b:IsA("ImageButton") and b.Visible then keys[#keys+1]=b end
    end
    if #keys~=3 then return true end
    table.sort(keys,function(a,b) return a.AbsolutePosition.X<b.AbsolutePosition.X end)
    s={window=window,field=field,keys=keys,seen={},epoch=epoch}
    control.pillar=s
    show("Pillar Guard")
  end
  local now=os.clock()
  local beam,orb,dist
  for _,v in ipairs(s.field:GetChildren()) do
    if v:IsA("ImageLabel") and v.Visible then
      local w,h=v.Size.X.Offset,v.Size.Y.Offset
      if w>=31 and v.ImageRectOffset.X==78 then beam=v
      elseif ((w==30 and v.ImageRectOffset.X==34) or (w==22 and v.ImageRectOffset.X==0)) and not s.seen[v] then
        local x,y=v.Position.X.Offset,v.Position.Y.Offset
        local gap=math.abs(x-198)<3 and 86-y or math.abs(x-198)-34
        if gap>=-2 and gap<=(w==30 and 9 or 5) and (not dist or gap<dist) then orb=v dist=gap end
      end
    end
  end
  if s.up then
    if s.beam and beam==s.beam then return true end
    if not beam and not s.beam and now<s.untilAt and not orb then return true end
    s.up() s.up=nil s.beam=nil
  end
  local v=beam or orb
  if not v or control.held.mouse then return true end
  local x=v.Position.X.Offset
  local i=x<180 and 1 or x>216 and 3 or 2
  local b=s.keys[i]
  if not ready(b) then return true end
  local q=b.AbsolutePosition+b.AbsoluteSize*.5+GuiService:GetGuiInset()
  if not control.movePointer(q.X,q.Y) then return true end
  s.up=control.mouse(q.X,q.Y,true)
  s.beam=beam s.untilAt=now+.075
  if orb and not beam then s.seen[orb]=true end
  show("Pillar Guard | "..(beam and "Hold " or "Block ")..({"left","up","right"})[i])
  return true
end
-- Observe actual progress rather than retries or attempted clicks.
function control.checkStall(w,key,now,interval)
  if w.key~=key then w.key=key w.at=now w.tries=0 return end
  if now-w.at<(interval or 60) then return end
  w.at=now w.tries=w.tries+1
  return w.tries
end
function control.recoverHunt(n)
  local z=control.hunt
  if not enabled or not z or not control.farm or control.travel or control.returning or control.capture
    or matchup.history.active or control.purchaseHold or control.moving or busy or chestBusy or questBusy
    or chestBlocked() or GuiService.MenuIsOpen or (control.justCaught and not control.justCaught.sent) then return false end
  control.justCaught=nil
  pending=nil nextTick=0
  control.stalls=0 control.retryAt=0
  if n==1 then
    control.lane=nil
    log("Dex idle / rebuilding lane in "..z.title)
    return true
  end
  if not control.areaPick and not control.batch then
    local skip=control.huntSkip or {}
    skip[z.id.."/"..z.area]=true
    log("Dex idle / leaving "..z.title.." "..z.area)
    control.beginHunt(true,skip)
    return true
  end
  return false
end
function control.watchdog(c,now)
  if control.hunt and control.dexDiag and now>=(control.nextDexTrace or 0) then
    control.nextDexTrace=now+15
    control.dexDiag("heartbeat",status.Text:sub(1,100))
  end
  if not enabled or prefs.watchdog==false or not c or control.purchaseHold or control.pointerBusy()
    or UIS:GetFocusedTextBox() or control.pillar or control.capture or control.ev or advice.Visible then
    control.stall=nil return
  end
  local h=matchup.history
  local mode=control.rift and "raid" or control.travel and "travel" or control.farm and "grass" or questOn and "quest" or h.active and "battle"
  if not mode then control.stall=nil return end
  local root=LP.Character and LP.Character.FindFirstChild and LP.Character:FindFirstChild("HumanoidRootPart")
  local d=c:FindFirstChild("Dialog")
  local menu=c:FindFirstChild("Menu")
  local pos=root and root.Position
  local key=mode.."/"..tostring(h.active).."/"..tostring(h.lastText).."/"..tostring(control.raidTotals.hp)
  if not h.active and pos then key=key.."/"..math.floor(pos.X/2).."/"..math.floor(pos.Z/2) end
  for _,v in ipairs({"Acoes","Golpes","Dialogo","RaidBau","Confirmar","Escolha","AprenderGolpe"}) do
    if visible(d and d:FindFirstChild(v)) then key=key.."/"..v end
  end
  for _,v in ipairs({"RaidScreen","Equipe","Mochila"}) do
    if visible(menu and menu:FindFirstChild(v)) then key=key.."/"..v end
  end
  local w=control.stall or {}
  control.stall=w
  local idleHunt=mode=="grass" and control.hunt and not h.active and not control.returning
    and not control.justCaught and not chestBlocked() and not GuiService.MenuIsOpen
  if idleHunt then key=key.."/patrol" end
  local n=control.checkStall(w,key,now,idleHunt and 12 or 60)
  if not n then return end
  if control.hunt and control.dexDiag then control.dexDiag("stalled",mode) end
  if idleHunt and control.recoverHunt(n) then return end
  local reason=mode.." / "..tostring(status.Text)
  if mode=="grass" and control.hunt then
    reason=reason..(" / battle=%s blocked=%s moving=%s box=%s"):format(tostring(h.active),tostring(chestBlocked()),tostring(control.moving),tostring(control.justCaught~=nil))
  end
  if n>=3 then
    enable(false) gui.Enabled=true
    show("Stalled: "..reason) log("Watchdog paused / "..reason)
    return
  end
  if not busy and not questBusy and not control.moving and not chestBusy then
    for _,release in pairs(control.held) do pcall(release) end
    nextTick=0
    if control.rift and not h.active then
      local r=control.rift
      r.retry=0 r.at=0 r.tries=0
      if visible(menu and menu:FindFirstChild("RaidScreen")) then r.confirmed=nil end
    elseif control.travel then control.travel.at=0
    elseif control.farm and control.lane then
      local l=control.lane
      l.goal=l.goal==l.left and l.right or l.left
      control.retryAt=0
    elseif questOn then questAt=0 end
    if not h.active then pending=nil end
  end
  log("Watchdog recheck "..n.." / "..reason)
end
do
  function control.trialWalk(ok,report,maps,origins,root,onMap,plan,walk,tile,key)
    local zone="hashira_campo"
    if not onMap(zone) then return false,"Go to Hashira training field" end
    for _,npc in ipairs(maps[zone].npcs or {}) do
      if npc.id=="ht_goto" then
        local r=control.trials
        local sides={{-1,0,"D"},{0,1,"W"},{1,0,"A"},{0,-1,"S"}}
        local start=(r.attempts-1)%#sides
        local md=maps[zone]
        local function safe() return ok() and onMap(zone) and not chestBlocked() end
        for i=0,#sides-1 do
          if not safe() then return false,"Interrupted" end
          local side=sides[1+(start+i)%#sides]
          local x,z=npc.x+side[1],npc.y+side[2]
          local idx=z*md.w+x+1
          if md.solid:sub(idx,idx)=="0" then
            local target=tile(zone,x,z)
            r.approach=side[3]
            local reached,reason=walk(zone,target)
            if reached and safe() then
              if not key(Enum.KeyCode[side[3]],.12,safe) or not safe() then return false,"Interrupted" end
              local delta=root.Position-target
              if math.abs(delta.X)<2 and math.abs(delta.Z)<2 then
                return key(Enum.KeyCode.E,.09,safe)
              end
            elseif reason~="No clear route" and reason~="Path obstructed" and reason~="Walk timed out" then
              return false,reason
            end
          end
        end
        return false,"Replanning Goto approach"
      end
    end
    return false,"Check Goto"
  end
  function control.trialStep(c)
    local r=control.trials
    if not r or not c then return end
    if control.travel or control.farm or questOn or control.rift then control.setTrials(false) return end
    local battle=c:FindFirstChild("Battle")
    if visible(battle and battle:FindFirstChild("Batalha")) or matchup.history.active then
      r.returnAt=nil
      r.fighting=true r.retry=os.clock()+2 r.attempts=0
      control.paintTrials("In battle")
      return false
    end
    if r.fighting then
      r.entering=nil r.selected=nil r.attempts=0
      r.fighting=false r.runs=r.runs+1 r.best=math.max(r.best,r.kos) r.last=r.kos r.kos=0
      control.paintTrials("Returning to Goto")
      r.returnAt=os.clock() r.traceAt=nil r.walkResult=nil r.approach=nil r.lastLine=nil
      matchup.history:event("trial_complete",{trial=r.target,runs=r.runs,defeated=r.last,best=r.best})
      r.retry=os.clock()+2
    end
    if os.clock()<r.retry then return true end
    r.retry=os.clock()+.35
    local d=c:FindFirstChild("Dialog")
    local choices=d and d:FindFirstChild("Escolha")
    local menu=choices and choices:FindFirstChild("Menu")
    local dia=d and d:FindFirstChild("Dialogo")
    local box=dia and dia:FindFirstChild("Caixa")
    local function press(btn,note)
      control.paintTrials(note)
      if btn and ready(btn) and btn.Active then
        r.retry=os.clock()+.85
        r.attempts=0
        if firesignal then firesignal(btn.Activated,nil,1)
        else
          local xy=btn.AbsolutePosition+btn.AbsoluteSize*.5+GuiService:GetGuiInset()
          task.delay(.07,control.mouse(xy.X,xy.Y,false,nil,btn))
        end
      end
      return true
    end
    local trials=d and d:FindFirstChild("ProvasTreino")
    if visible(trials) then
      local row=trials:FindFirstChild("Prova_"..r.target:lower(),true)
      if not row then control.paintTrials(r.target.." unavailable") return true end
      r.selected=true
      return press(row:FindFirstChild("Jogar"),"Starting "..r.target)
    end
    local panel=d and d:FindFirstChild("TREINOHASHIRA")
    if visible(panel) then
      local list=buttons(panel:FindFirstChild("Painel"))
      for _,v in ipairs(list) do
        local prefix={}
        for token in letters(v):gmatch("[^,]+") do
          local ch=battleGlyph[token]
          if not ch or not ch:match("%a") then break end
          prefix[#prefix+1]=ch
        end
        if letters(panel):sub(1,25)=="218:67,1:67,166:67,127:67" and table.concat(prefix)==r.rank:lower() then
          r.entering=os.clock()
          return press(v,r.rank.." / "..r.target)
        end
        if battleName(letters(v))=="trials" then return press(v,"Opening Trials") end
      end
      control.paintTrials(r.rank.." unavailable / stop to change rank")
      return true
    end
    if visible(menu) or visible(box) then
      local text={}
      for token in letters(box):gmatch("[^,]+") do
        text[#text+1]=battleGlyph[token] or (token=="297:94" and "" or "_")
      end
      local line=table.concat(text)
      local speaker=line:find(r.target:lower(),1,true)==1
      if visible(menu) then
        for _,v in ipairs(buttons(menu)) do
          if speaker and (line=="sanemireadyrookie?norunningawayonceitstarts." or
            (r.entering and os.clock()-r.entering<45 and (line:find("ready",1,true) or line:find("startthetrial",1,true))
              and not line:find("cost",1,true) and not line:find("spend",1,true))) and battleName(letters(v))=="yes" then
            r.entering=os.clock()
            return press(v,"Confirm "..r.target)
          end
          if line=="gotolightanotherone?" and battleName(letters(v))=="no" then return press(v,"Skip incense") end
        end
      elseif not control.purchaseHold and not visible(d:FindFirstChild("Confirmar")) and not visible(choices)
        and not visible(d:FindFirstChild("AprenderGolpe")) and workspace:FindFirstChild("Mapa3D_hashira_campo")
        and (speaker or line:sub(1,4)=="goto" or (r.returnAt and visible(box:FindFirstChild("Seta",true)))) then
        local btn=box:FindFirstChildOfClass("TextButton")
        local note=line:sub(1,4)=="goto" and "Talking to Goto" or r.target.." dialogue"
        local repeatLine=r.lastLine==line
        r.lastLine=line
        if not btn or not ready(btn) or not btn.Active or (repeatLine and not r.keyRetry) then
          r.keyRetry=true
          control.paintTrials(note)
          r.retry=os.clock()+.55
          local up=control.key(Enum.KeyCode.E)
          task.delay(.06,up)
          return true
        end
        r.keyRetry=false
        return press(btn,note)
      end
      control.paintTrials("Review prompt / "..(line or ""):sub(-38))
      return true
    end
    if r.entering and os.clock()-r.entering<15 then return true end
    if not workspace:FindFirstChild("Mapa3D_hashira_campo") then control.paintTrials("Go to Hashira training field") return true end
    if control.purchaseHold or visible(choices) or visible(d and d:FindFirstChild("Confirmar")) then return true end
    r.returnAt=r.returnAt or os.clock()
    if r.attempts>=4 then r.attempts=0 r.retry=os.clock()+1.2 control.paintTrials(r.walkResult or "Checking Goto") return true end
    r.selected=nil r.entering=nil
    r.attempts=r.attempts+1
    local token=epoch
    local function ok() return alive and enabled and epoch==token and control.trials==r end
    questBusy=true
    control.paintTrials("Walking to Goto")
    task.spawn(function()
      local success,result,why=pcall(nurseTrip,ok,control.paintTrials,control.trialWalk)
      questBusy=false
      if ok() then
        local note=success and (result and "Speaking to Goto" or why or "Retrying") or tostring(result)
        if note=="Interrupted" or note=="Path obstructed" then
          if UIS:GetFocusedTextBox() then note="Close chat to interact"
          elseif GuiService.MenuIsOpen then note="Close settings to interact"
          elseif control.purchaseHold then note="Waiting for purchase prompt"
          else
            local m=c:FindFirstChild("Menu")
            if visible(m) then
              for _,x in ipairs(m:GetChildren()) do
                if x:IsA("GuiObject") and visible(x) and x.Name~="Objetivo" and not passiveScoreboard(x) then
                  note="Close "..x.Name break
                end
              end
            end
          end
        end
        control.paintTrials(note)
        r.walkResult=note
        r.retry=os.clock()+.7
      end
    end)
    return true
  end
end
do
local focusConn=RunService.RenderStepped and RunService.RenderStepped:Connect(function()
  if alive and enabled then control.updateRaidFocus() end
end)
local loopConn=RunService.Heartbeat:Connect(function()
  if not alive then return end
  if Players.LocalPlayer~=LP or LP.UserId~=control.collection.owner then
    if enabled then enable(false) end
    show("Player changed. Reload to sync the new Dex.")
    return
  end
  -- Daily rewards are independent of travel and battle, including while paused.
  if os.clock()>=(control.dailyAt or 0) then
    control.dailyAt=os.clock()+.5
    local c=getCanvas()
    local menu=c and c:FindFirstChild("Menu")
    local welcome=menu and menu:FindFirstChild("BoasVindas")
    local board=welcome and welcome:FindFirstChild("Prancha")
    local pane=board and board:FindFirstChild("Painel")
    local content=pane and pane:FindFirstChild("Conteudo")
    local daily=content and content:FindFirstChild("PegarDia")
    if visible(welcome) and visible(content) and visible(content:FindFirstChild('Dia1')) then
      if UIS:GetFocusedTextBox() or GuiService.MenuIsOpen or control.purchaseHold then return end
      local sig=visible(daily) and letters(daily) or ''
      local claimable=sig=="27:67,140:67,1:67,105:67,153:67"
      local tries=control.welcomeTries or 0
      if claimable and ready(daily) and tries<2 then
        control.welcomeTries=tries+1
        control.dailyAt=os.clock()+2.5
        local v=game:GetService("VirtualInputManager")
        v:SendKeyEvent(true,Enum.KeyCode.Z,false,game)
        task.delay(.075,function() v:SendKeyEvent(false,Enum.KeyCode.Z,false,game) end)
        matchup.history:event("daily_attempt",{source="welcome",attempt=tries+1})
      elseif (tries>0 or enabled) and ready(pane:FindFirstChild("Fechar")) then
        if claimable then log("Daily reward unconfirmed / check Rewards") end
        matchup.history:event("daily_dismiss",{source="welcome",unconfirmed=claimable,glyph=sig})
        control.dailyAt=os.clock()+2
        local v=game:GetService("VirtualInputManager")
        v:SendKeyEvent(true,Enum.KeyCode.X,false,game)
        task.delay(.075,function() v:SendKeyEvent(false,Enum.KeyCode.X,false,game) end)
      end
      return
    elseif not visible(welcome) then control.welcomeTries=nil end
    local bonus=menu and menu:FindFirstChild("BonusDiario")
    local panel=bonus and bonus:FindFirstChild("Painel")
    local claim=panel and panel:FindFirstChild("Botao")
    if visible(bonus) and visible(panel) and ready(claim) then
      local sig=letters(claim)
      local day=sig:match("^27:67,140:67,1:67,105:67,153:67,40:67,1:67,309:67,(%d+):67$")
      if day and control.buttonAction(claim) then
        control.dailyAt=os.clock()+2
        control.dailyPending=day
        log("Daily bonus / claim requested")
        matchup.history:event("daily_claim",{glyph=day})
        return
      end
    elseif control.dailyPending and not visible(bonus) then
      matchup.history:event("daily_closed",{glyph=control.dailyPending})
      control.dailyPending=nil
    end
  end
  if (enabled or control.purchaseHold or control.dexScanning) and control.purchaseStep() then return end
  if control.dexScanning then return end
  if os.clock()>=(control.maintenanceAt or 0) then
    control.maintenanceAt=os.clock()+1
    if prefs.page=="Dex" and gui.Enabled then control.tickDex() end
    if prefs.page=="Store" then control.paintStore() end
    if prefs.page=="Stats" then control.refreshStats() end
    if enabled then
      local ok,err=pcall(control.watchdog,getCanvas(),os.clock())
      if not ok then
        if control.hunt and control.dexDiag then control.dexDiag("watchdog_error",tostring(err):sub(-100)) end
        enable(false) show("Watchdog error. See Activity.") log(tostring(err))
      end
    end
    if LP.UserId and not settings.writing then task.spawn(settings.save) end
  end
  if os.clock()>=(control.inventoryAt or 0) then
    control.inventoryAt=os.clock()+.6
    local c=getCanvas()
    local menu=c and c:FindFirstChild("Menu")
    local bag=menu and menu:FindFirstChild("Mochila")
    if visible(bag) and control.findOrbs(bag) then control.paintCatch() end
    if visible(menu) then control.syncCaught(menu) end
    local party=menu and menu:FindFirstChild("Equipe")
    if visible(party) then matchup.scanGear(party) end
    if enabled and matchup.history.active then
      local battle=c and c:FindFirstChild("Battle")
      local scene=battle and battle:FindFirstChild("Batalha")
      if visible(scene) then matchup.observeHP(scene:FindFirstChild("HUD")) end
    end
  end
  if not enabled then
    local c=getCanvas()
    local battle=c and c:FindFirstChild("Battle")
    local scene=battle and battle:FindFirstChild("Batalha")
    if not visible(scene) then control.observedWild=nil
    elseif control.observedWild~=scene then
      local d=c:FindFirstChild("Dialog")
      local dia=d and d:FindFirstChild("Dialogo")
      local box=dia and dia:FindFirstChild("Caixa")
      if visible(box) then
        local sig=letters(box)
        if sig:match("^1:67,75:94,164:94,180:94,127:94,") or sig:match("^244:67,151:94,485:67,75:94,164:94,180:94,127:94,") then control.observedWild=scene end
      end
    end
    return
  end
  local canvas=getCanvas()
  local trial=control.trials
  if trial and trial.returnAt and os.clock()-trial.returnAt>15 and os.clock()>=(trial.traceAt or 0) then
    trial.traceAt=os.clock()+30
    local info={trial=trial.target,rank=trial.rank,stage=trial.stage,walk=trial.walkResult,
      tile=trial.tile,input=trial.input,stalls=trial.stalls,approach=trial.approach,attempts=trial.attempts,elapsed=math.floor(os.clock()-trial.returnAt),walking=questBusy,
      focused=control.focused(),typing=UIS:GetFocusedTextBox()~=nil,settings=GuiService.MenuIsOpen}
    task.defer(function() pcall(matchup.history.event,matchup.history,"trial_return_wait",info) end)
  end
  if control.pauseAfterCatch and not visible(control.pauseAfterCatch) and not control.justCaught then
    control.pauseAfterCatch=nil enable(false) show("Single encounter finished") return
  end
  if control.storyTutorial(canvas) then return end
  if (control.travel or control.farm or questOn or control.rift or chestOn) and not busy and not questBusy and not control.moving
    and os.clock()>=(control.mountAt or 0) and LP.Character and LP.Character.FindFirstChild and Enum.KeyCode.B
    and not LP.Character:FindFirstChild("AA_Montaria") and not chestBlocked() and not matchup.history.active and not control.capture then
    control.mountAt=os.clock()+2
    local up=control.key(Enum.KeyCode.B)
    task.delay(.08,up)
    return
  end
  if not busy and not control.pointerBusy() then
    local ok,active=pcall(control.pillarStep,canvas and canvas:FindFirstChild("Menu"))
    if not ok then
      local state=control.pillar
      if state and state.up then pcall(state.up) end
      control.pillar=nil
      log("Pillar Guard: "..tostring(active))
      enable(false)
      return
    end
    if active then return end
  end
  if busy or os.clock()<nextTick then return end
  -- Apply the budget even when a guard, farm or quest returns early.
  nextTick=os.clock()+.10
  if matchup.last and not visible(matchup.last.hud) then matchup.last=nil end
  if matchup.submitted then
    local c=getCanvas()
    local d=c and c:FindFirstChild("Dialog")
    if not visible(d and d:FindFirstChild("Golpes")) then
      matchup.last=matchup.submitted
      matchup.submitted=nil matchup.entry=nil
    end
  end
  -- File appends can yield. Do not let the next heartbeat finish the same raid again.
  busy=true
  local watchToken=epoch
  local watchOK,watchError=pcall(matchup.history.watch,matchup.history)
  busy=false
  if not alive or not enabled or watchToken~=epoch then return end
  if not watchOK then log("History error: "..tostring(watchError)) end
  if not control.guard() then return end
  if control.storeCatch(canvas) then return end
  if control.dismissInvite() then return end
  if control.trials and not questBusy then
    local r=control.trials
    busy=true
    local ok,handled=pcall(control.trialStep,canvas)
    busy=false
    if not ok then
      r.retry=os.clock()+3
      control.paintTrials("Retrying / "..tostring(handled):sub(-52))
      return
    end
    if handled or not enabled or control.trials~=r then return end
  end
  if control.rift and not questBusy then
    local ok,handled=pcall(control.riftStep,canvas)
    if not ok then control.setRift(false) log("Raid stopped: "..tostring(handled)) return end
    if handled then return end
  end
  if questBusy or watchBattle() then return end
  if not control.trials and not control.rift and (matchup.history.mode~="raid" or not matchup.history.active) then
    if control.travel and control.runTravel() then return end
    if control.runFarm() then return end
    if handleQuest() then return end
    if chestOn and not control.travel and not questOn and handleChest() then return end
  end
  if advice.Visible then
    local canvas=getCanvas()
    local dialog=canvas and canvas:FindFirstChild("Dialog")
    if not visible(dialog and dialog:FindFirstChild("AprenderGolpe")) then
      advice.Visible=false
      offerKey=nil
    end
  end
  busy=true
  local token=epoch
  control.interval=.25
  local ok,err=pcall(step)
  busy=false
  if token==epoch then nextTick=math.max(nextTick,os.clock()+control.interval) end
  if alive and token==epoch and not ok then
    enable(false)
    log("Stopped: "..tostring(err))
    show("Error. See log.")
  end
end)
local inputConn=UIS.InputBegan:Connect(function(input,processed)
  if processed or UIS:GetFocusedTextBox() then return end
  if input.KeyCode==Enum.KeyCode.F6 then control.toggleFarm() end
  if input.KeyCode==Enum.KeyCode.F7 then setQuest(not questOn) end
  if input.KeyCode==Enum.KeyCode.Home then gui.Enabled=not gui.Enabled end
  if input.KeyCode==Enum.KeyCode.F8 then enable(not enabled) end
end)
local h={}
function h:FarmLane() return control.lane end
function h:UnknownLabels() return matchup.unknown end
function h:Destroy()
  chestDead=true
  alive=false
  enable(false)
  if focusConn then focusConn:Disconnect() end
  loopConn:Disconnect()
  inputConn:Disconnect()
  for _,conn in ipairs(control.pointerConnections or {}) do conn:Disconnect() end
  gui:Destroy()
end
_G.__AnimemonAutoBattle=h
end
enable(false)
matchup.loadBook()
matchup.history:init()
log("Panel ready")
log(control.rareButton.Text)

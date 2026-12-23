-- Pixel Heroes farming controller. Run with the connected executor.
-- For teleport persistence, keep this file in the executor workspace as PixelHeroesFarm.lua.
local E = getgenv()
if E.PixelHeroesFarm then E.PixelHeroesFarm.stop() end
if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local modules = player:WaitForChild("PlayerScripts"):WaitForChild("ClientModules", 40)
local shared = RS:WaitForChild("Shared", 40)
assert(modules and shared, "Pixel Heroes modules not found")
local Config = require(shared:WaitForChild("Config"))
local Guns = require(shared:WaitForChild("Guns"))
local Input = require(modules:WaitForChild("InputController"))
local Renderer = require(modules:WaitForChild("WorldRenderer"))
local Settings = require(modules:WaitForChild("Settings"))
local cfg = {mode="Solo", act=1, difficulty="Normal", enabled=false, combat=true, movement=true, cards=true, card="Damage", portal="Delve deeper"}
local configFile = "PixelHeroesFarm.settings.json"
pcall(function()
    local saved = Http:JSONDecode(readfile(configFile))
    for k,v in pairs(cfg) do if k~="enabled" and type(saved[k]) == type(v) then cfg[k] = saved[k] end end
end)
cfg.enabled=false
if not table.find({"Solo","Infinite","BossRush"},cfg.mode) then cfg.mode="Solo" end
if not table.find({"Normal","Hard"},cfg.difficulty) then cfg.difficulty="Normal" end
if not table.find({"Damage","Survival","Crowd","First"},cfg.card) then cfg.card="Damage" end
if not table.find({"Delve deeper","End run"},cfg.portal) then cfg.portal="Delve deeper" end
local alive, connections, original = true, {}, nil
local state = {config=cfg, runs=0, status="Ready when you are. Choose settings, then Start.",storage="Checking local storage",version="1.1.0"}
E.PixelHeroesFarm = state
local function save()
    local preferences={schemaVersion=2}
    for k,v in pairs(cfg) do if k~="enabled" then preferences[k]=v end end
    local ok=pcall(function() writefile(configFile,Http:JSONEncode(preferences)) end)
    state.storage=ok and "Settings saved locally" or "Local storage unavailable — settings will not persist"
    state.saved=ok
    return ok
end
save()
local function connect(signal, callback)
    local c = signal:Connect(callback); table.insert(connections,c); return c
end
local function restore()
    if original then
        Input.usingMouse, Input.touchMode = original.mouse, original.touch
        Settings.values.autoAim = original.aim
        Input.touchAttack.held = original.held
        original = nil
    end
    local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if h then h:Move(Vector3.zero) end
end
local gui = Instance.new("ScreenGui")
gui.Name="PixelHeroesFarm"; gui.ResetOnSpawn=false; gui.DisplayOrder=1000; gui.Parent=pg
local panel=Instance.new("Frame",gui)
panel.Name="Dashboard"; panel.Size=UDim2.fromOffset(700,610); panel.AnchorPoint=Vector2.new(0.5,0.5); panel.Position=UDim2.fromScale(0.5,0.5)
panel.BackgroundColor3=Color3.fromRGB(15,20,31); panel.BorderSizePixel=0
Instance.new("UICorner",panel).CornerRadius=UDim.new(0,16)
local border=Instance.new("UIStroke",panel); border.Color=Color3.fromRGB(57,72,95); border.Transparency=0.25
local scale=Instance.new("UIScale",panel)
local function fit()
    local camera=workspace.CurrentCamera
    if camera then local v=camera.ViewportSize; scale.Scale=math.min(1.5,(v.X-40)/700,(v.Y-64)/610) end
end
fit()
if workspace.CurrentCamera then connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"),fit) end
local function label(text,y,height,x,width)
    local t=Instance.new("TextLabel",panel); t.Position=UDim2.fromOffset(x or 24,y)
    t.Size=UDim2.fromOffset(width or 652,height or 28); t.BackgroundTransparency=1
    t.Text=text; t.Font=Enum.Font.Gotham; t.TextSize=14; t.TextColor3=Color3.fromRGB(232,237,250)
    t.TextXAlignment=Enum.TextXAlignment.Left; t.TextWrapped=true; return t
end
local eyebrow=label("PIXEL HEROES  /  AUTOMATION",18,20); eyebrow.TextSize=11; eyebrow.TextColor3=Color3.fromRGB(93,205,196); eyebrow.Font=Enum.Font.GothamBold
local title=label("Your next run, configured.",43,36); title.TextSize=26; title.Font=Enum.Font.GothamBold
label("Drag this header to move  •  Right Ctrl to hide",82,20).TextColor3=Color3.fromRGB(142,156,180)
local badge=label("PAUSED",23,26,558,118); badge.TextXAlignment=Enum.TextXAlignment.Center; badge.Font=Enum.Font.GothamBold; badge.TextSize=11
badge.BackgroundTransparency=0; badge.BackgroundColor3=Color3.fromRGB(34,43,60); Instance.new("UICorner",badge).CornerRadius=UDim.new(1,0)
local function line(y)
    local f=Instance.new("Frame",panel); f.Position=UDim2.fromOffset(24,y); f.Size=UDim2.fromOffset(652,1); f.BackgroundColor3=Color3.fromRGB(39,49,68); f.BorderSizePixel=0
end
line(116)
local leftHeading=label("RUN SETUP",129,22,24,312); leftHeading.Font=Enum.Font.GothamBold; leftHeading.TextSize=11; leftHeading.TextColor3=Color3.fromRGB(142,156,180)
local rightHeading=label("AUTOMATION",129,22,364,312); rightHeading.Font=leftHeading.Font; rightHeading.TextSize=11; rightHeading.TextColor3=leftHeading.TextColor3
local function button(y,x,width)
    local b=Instance.new("TextButton",panel); b.Position=UDim2.fromOffset(x or 24,y)
    b.Size=UDim2.fromOffset(width or 312,42); b.BackgroundColor3=Color3.fromRGB(30,39,56)
    b.TextColor3=Color3.fromRGB(229,237,250); b.Font=Enum.Font.GothamMedium; b.TextSize=14
    b.BorderSizePixel=0; b.AutoButtonColor=false; Instance.new("UICorner",b).CornerRadius=UDim.new(0,8)
    local stroke=Instance.new("UIStroke",b); stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border; stroke.Color=Color3.fromRGB(60,77,104); stroke.Transparency=0.55
    connect(b.MouseEnter,function() TweenService:Create(stroke,TweenInfo.new(0.15),{Transparency=0,Color=Color3.fromRGB(93,205,196)}):Play() end)
    connect(b.MouseLeave,function() TweenService:Create(stroke,TweenInfo.new(0.15),{Transparency=0.55,Color=Color3.fromRGB(60,77,104)}):Play() end)
    return b
end
local function field(caption,y,x)
    local t=label(caption,y-25,20,x,312); t.TextSize=12; t.TextColor3=Color3.fromRGB(157,172,194)
    return button(y,x)
end
local modeB,actB,diffB=field("Game mode",182,24),field("Act selection",259,24),field("Difficulty",336,24)
local combatB,moveB,cardsB=field("Combat assistance",182,364),field("Movement",259,364),field("Level-up preference",336,364)
local portalB=field("Checkpoint action",413,24)
modeB.Name="Mode"; actB.Name="Act"; diffB.Name="Difficulty"; combatB.Name="Combat"; moveB.Name="Movement"; cardsB.Name="Cards"; portalB.Name="Portal"
local hint=label("Starts paused on every load.\nYour selections are saved automatically.",400,52,364,312); hint.TextSize=12; hint.TextColor3=Color3.fromRGB(142,156,180)
line(473)
local status=label("Ready",484,34,24,505); status.TextSize=12
local runCount=label("0 runs",489,24,558,118); runCount.TextXAlignment=Enum.TextXAlignment.Right; runCount.TextColor3=Color3.fromRGB(142,156,180)
local startB=button(529,24,466); startB.Size=UDim2.fromOffset(466,44); startB.Font=Enum.Font.GothamBold
startB.Name="StartStop"
local unload=button(529,506,170); unload.Size=UDim2.fromOffset(170,44); unload.Text="Unload"
local storageLabel=label("",580,18); storageLabel.TextSize=10
local function actDef()
    for _,a in ipairs(Config.ACTS) do if a.id==cfg.act then return a end end
    cfg.act=Config.ACTS[1].id; return Config.ACTS[1]
end
local function locked() return Config.actLocked(actDef(),player:GetAttribute("BestWave") or 0,player) end
local function refresh()
    local a=actDef(); local hard=Config.hardUnlocked(player,a.id)
    if cfg.difficulty=="Hard" and not hard then cfg.difficulty="Normal" end
    modeB.Text=cfg.mode.."  ›"
    actB.Text=(a.name or "ACT "..a.id)..(locked() and "  [LOCKED]" or "  ›")
    diffB.Text=cfg.difficulty..(hard and "  ›" or "  ·  Hard locked")
    combatB.Text=cfg.combat and "Auto aim & attack     ON" or "Auto aim & attack     OFF"
    moveB.Text=cfg.movement and "Auto movement     ON" or "Auto movement     OFF"
    cardsB.Text=cfg.cards and cfg.card.." priority  ›" or "Manual selection  ›"
    portalB.Text=cfg.portal.."  ›"
    startB.Text=cfg.enabled and "STOP FARMING" or "START FARMING"
    startB.BackgroundColor3=cfg.enabled and Color3.fromRGB(161,62,76) or Color3.fromRGB(40,132,126)
    status.Text=state.status; runCount.Text=state.runs.." completed"
    badge.Text=cfg.enabled and "RUNNING" or "PAUSED"; badge.TextColor3=cfg.enabled and Color3.fromRGB(114,232,193) or Color3.fromRGB(182,194,214)
    combatB.TextColor3=cfg.combat and Color3.fromRGB(114,232,193) or Color3.fromRGB(157,172,194)
    moveB.TextColor3=cfg.movement and Color3.fromRGB(114,232,193) or Color3.fromRGB(157,172,194)
    storageLabel.Text=state.storage.."  •  v"..state.version
    storageLabel.TextColor3=state.saved and Color3.fromRGB(142,156,180) or Color3.fromRGB(245,174,115)
end
local function pauseForEdit() cfg.enabled=false; restore(); state.status="Selection changed — press Start" end
connect(modeB.Activated,function()
    pauseForEdit(); local modes={"Solo"}; local pads=workspace:FindFirstChild("Hub") and workspace.Hub:FindFirstChild("Pads")
    if pads then for _,p in ipairs(pads:GetChildren()) do local m=p:GetAttribute("Mode"); if (m=="BossRush" or m=="Infinite") and not table.find(modes,m) then table.insert(modes,m) end end end
    cfg.mode=modes[((table.find(modes,cfg.mode) or 0)%#modes)+1]; refresh(); save()
end)
connect(actB.Activated,function()
    pauseForEdit(); local i=table.find(Config.ACTS,actDef()) or 1; cfg.act=Config.ACTS[i%#Config.ACTS+1].id; refresh(); save()
end)
connect(diffB.Activated,function() pauseForEdit(); cfg.difficulty=cfg.difficulty=="Normal" and "Hard" or "Normal"; refresh(); save() end)
connect(combatB.Activated,function() cfg.combat=not cfg.combat; if not cfg.combat then restore() end; refresh(); save() end)
connect(moveB.Activated,function() cfg.movement=not cfg.movement; if not cfg.movement then restore() end; refresh(); save() end)
connect(cardsB.Activated,function()
    if not cfg.cards then cfg.cards=true; cfg.card="Damage"
    elseif cfg.card=="Damage" then cfg.card="Survival"
    elseif cfg.card=="Survival" then cfg.card="Crowd"
    elseif cfg.card=="Crowd" then cfg.card="First"
    else cfg.cards=false end
    refresh(); save()
end)
connect(portalB.Activated,function() cfg.portal=cfg.portal=="Delve deeper" and "End run" or "Delve deeper"; refresh(); save() end)
connect(startB.Activated,function()
    if not cfg.enabled and cfg.mode~="BossRush" and locked() then state.status="That act is locked"; refresh(); return end
    cfg.enabled=not cfg.enabled; if not cfg.enabled then restore() end
    state.status=cfg.enabled and "Starting selected run" or "Stopped"; refresh(); save()
end)
function state.stop()
    alive=false; cfg.enabled=false; save(); restore()
    for _,c in ipairs(connections) do c:Disconnect() end
    gui:Destroy(); if E.PixelHeroesFarm==state then E.PixelHeroesFarm=nil end
end
connect(unload.Activated,state.stop)
local drag,dragStart,panelStart
connect(title.InputBegan,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=true; dragStart=i.Position; panelStart=panel.Position end end)
connect(UIS.InputEnded,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end end)
connect(UIS.InputChanged,function(i) if drag and i.UserInputType==Enum.UserInputType.MouseMovement then local d=i.Position-dragStart; panel.Position=panelStart+UDim2.fromOffset(d.X,d.Y) end end)
connect(UIS.InputBegan,function(i,processed) if not processed and i.KeyCode==Enum.KeyCode.RightControl then panel.Visible=not panel.Visible end end)
local function visible(b)
    local p=b
    while p and p~=pg do
        if p:IsA("GuiObject") and not p.Visible then return false end
        if p:IsA("ScreenGui") and not p.Enabled then return false end
        p=p.Parent
    end
    return p==pg
end
local function buttonText(b)
    local t=b:IsA("TextButton") and b.Text or ""
    for _,v in ipairs(b:GetDescendants()) do if v:IsA("TextLabel") and v.Visible then t=t.." "..v.Text end end
    return t:upper()
end
local function findButton(name,text)
    local g=pg:FindFirstChild(name); if not g or not g.Enabled then return end
    for _,v in ipairs(g:GetDescendants()) do if v:IsA("GuiButton") and visible(v) and buttonText(v):find(text:upper(),1,true) then return v end end
end
local function click(b) if b and b.Active then firesignal(b.Activated); return true end end
local lastAction,wasRun,runSelection=0,false,nil
local function actInMenu(g)
    for _,v in ipairs(g:GetDescendants()) do if v:IsA("TextLabel") and v.Text:upper()==(actDef().name or "ACT "..cfg.act):upper() then return true end end
    return false
end
local function chooseCard()
    local g=pg:FindFirstChild("Cards"); if not g or not g.Enabled or not cfg.cards then return false end
    local candidates={}
    for _,b in ipairs(g:GetDescendants()) do if b:IsA("GuiButton") and visible(b) and b.Active then
        local t=buttonText(b)
        if not t:find("REROLL",1,true) and not t:find("SKIP",1,true) then table.insert(candidates,b) end
    end end
    table.sort(candidates,function(a,b) return a.AbsolutePosition.X<b.AbsolutePosition.X end)
    local best,bestScore=nil,-1
    for _,b in ipairs(candidates) do
        local t=buttonText(b); local score=0
        local words=cfg.card=="Crowd" and {"MULTISHOT","PIERCING ROUNDS","PROJECTILE","PIERCE"} or (cfg.card=="Survival" and {"HEALTH","REGEN","ARMOR","DODGE","LIFESTEAL"} or {"DAMAGE","ATTACK","CRIT","SPEED","MULTISHOT"})
        if cfg.card~="First" then for i,w in ipairs(words) do if t:find(w,1,true) then score=score+10-i end end end
        if score>bestScore then best=b; bestScore=score end
    end
    return click(best) or false
end
local function stepMenu()
    if not cfg.enabled then return end
    local inRun=player:GetAttribute("InRun")==true or Input.enabled
    if inRun and not wasRun then runSelection=cfg.mode..":"..cfg.act..":"..cfg.difficulty end
    wasRun=inRun
    if os.clock()-lastAction<1.5 then return end
    if click(findButton("ReviveOffer","No thanks")) then lastAction=os.clock(); state.status="Skipping revive"; return end
    if chooseCard() then lastAction=os.clock(); state.status="Choosing "..cfg.card:lower().." card"; return end
    if click(findButton("PortalChoice",cfg.portal)) then lastAction=os.clock(); state.status="Portal: "..cfg.portal; return end
    local results=pg:FindFirstChild("Results")
    if results and results.Enabled then
        local same=runSelection==cfg.mode..":"..cfg.act..":"..cfg.difficulty
        local b=same and findButton("Results","PLAY AGAIN") or nil
        b=b or findButton("Results","HUB")
        if click(b) then lastAction=os.clock()+3; state.runs=state.runs+1; state.status="Restarting run" end
        return
    end
    if inRun then state.status="Farming • "..cfg.mode.." / Act "..cfg.act; return end
    if workspace:GetAttribute("IsMatchServer")==true then state.status="Waiting for run / hub"; return end
    if cfg.mode~="BossRush" and locked() then cfg.enabled=false; state.status="Selected act is locked"; save(); restore(); return end
    local setup=pg:FindFirstChild("RunSetup")
    if cfg.mode~="BossRush" and setup and setup.Enabled then
        if not actInMenu(setup) then click(findButton("RunSetup",">")); lastAction=os.clock(); return end
        click(findButton("RunSetup",cfg.difficulty))
        if click(findButton("RunSetup","START")) then lastAction=os.clock()+4; state.status="Starting selected run" end
        return
    end
    local hub=workspace:FindFirstChild("Hub"); local pads=hub and hub:FindFirstChild("Pads")
    local h=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if pads and h then
        for _,p in ipairs(pads:GetChildren()) do if p:IsA("BasePart") and p:GetAttribute("Mode")==cfg.mode then
            h:MoveTo(p.Position); state.status="Walking to "..cfg.mode.." pad"; return
        end end
    end
    state.status="Waiting for "..cfg.mode.." pad"
end
local moveClock=0
connect(RunService.Heartbeat,function(dt)
    if not alive or not cfg.enabled then return end
    if not Input.enabled or player:GetAttribute("Dead")==true then return end
    if cfg.combat then
        if not original then original={mouse=Input.usingMouse,touch=Input.touchMode,aim=Settings.values.autoAim,held=Input.touchAttack.held} end
        Input.usingMouse=false; Input.touchMode=false; Settings.values.autoAim=true
    end
    moveClock=moveClock+dt; if moveClock<0.15 then return end; moveClock=0
    local char=player.Character; local root=char and char:FindFirstChild("HumanoidRootPart"); local h=char and char:FindFirstChildOfClass("Humanoid")
    if not root or not h or not cfg.movement then return end
    if Input.cardsOpen or Input.menuOpen or not Input.waveActive then h:Move(Vector3.zero); return end
    local x,z=Renderer.nearestEnemy(root.Position.X,root.Position.Z,1000)
    if x then
        local delta=Vector3.new(x-root.Position.X,0,z-root.Position.Z); local d=delta.Magnitude
        if d>0.1 then
            local toward=delta.Unit; local tangent=Vector3.new(-toward.Z,0,toward.X)
            local weapon=Input.weapons[1]
            local stats=weapon and Input.stats and Guns.stats(weapon.id,weapon.accountLevel,Input.stats,weapon.runLevel)
            local distance=stats and math.clamp(stats.range*0.65,3,16) or 12
            local desired=d>distance+2 and toward or (d<distance*0.5 and -toward or tangent)
            local repel=Vector3.zero
            local avoid=math.min(7,distance*0.6)
            for _,s in ipairs(Renderer.enemySpots()) do local off=Vector3.new(root.Position.X-s.X,0,root.Position.Z-s.Y); local m=off.Magnitude; if m>0.05 and m<avoid then repel=repel+off.Unit*(avoid-m)/3 end end
            desired=desired+repel; h:Move(desired.Magnitude>0 and desired.Unit or Vector3.zero,false)
        end
    else h:Move(Vector3.zero) end
end)
local function queueResume()
    local queue=queue_on_teleport or (syn and syn.queue_on_teleport)
    if queue then
        local ok,err=pcall(function()
            local source=E.PixelHeroesFarmSource or readfile("PixelHeroesFarm.lua")
            queue("getgenv().PixelHeroesFarmSource="..string.format("%q",source).."; loadstring(getgenv().PixelHeroesFarmSource)()")
        end)
        if not ok then warn("[PixelHeroesFarm] Teleport resume unavailable: "..tostring(err)) end
    end
end
-- Register before teleport begins; some executors process their queue before Started fires.
queueResume()
connect(player.OnTeleport,function(s)
    if s==Enum.TeleportState.Started then save() end
end)
refresh()
task.spawn(function()
    while alive do
        local ok,err=pcall(stepMenu)
        if not ok then state.status="Paused: "..tostring(err):sub(1,100); cfg.enabled=false; restore(); save(); warn("[PixelHeroesFarm] "..tostring(err)) end
        if alive then refresh() end
        task.wait(0.4)
    end
end)
print("[PixelHeroesFarm] Loaded. Choose options, then START FARMING. Right Ctrl toggles GUI.")

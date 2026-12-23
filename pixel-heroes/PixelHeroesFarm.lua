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
    for k,v in pairs(cfg) do if type(saved[k]) == type(v) then cfg[k] = saved[k] end end
end)
local alive, connections, original = true, {}, nil
local state = {config=cfg, runs=0, status="Ready"}
E.PixelHeroesFarm = state
local function save() pcall(function() writefile(configFile, Http:JSONEncode(cfg)) end) end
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
panel.Size=UDim2.fromOffset(300,430); panel.Position=UDim2.new(1,-315,0,95)
panel.BackgroundColor3=Color3.fromRGB(19,22,34); panel.BorderSizePixel=0
Instance.new("UICorner",panel).CornerRadius=UDim.new(0,10)
local function label(text,y,height)
    local t=Instance.new("TextLabel",panel); t.Position=UDim2.fromOffset(14,y)
    t.Size=UDim2.new(1,-28,0,height or 28); t.BackgroundTransparency=1
    t.Text=text; t.Font=Enum.Font.Gotham; t.TextSize=13; t.TextColor3=Color3.fromRGB(232,237,250)
    t.TextXAlignment=Enum.TextXAlignment.Left; t.TextWrapped=true; return t
end
local title=label("PIXEL HEROES • AUTO FARM",9,30); title.Font=Enum.Font.GothamBold
label("Drag header • Right Ctrl hides panel",38,20).TextColor3=Color3.fromRGB(150,161,185)
local function button(y)
    local b=Instance.new("TextButton",panel); b.Position=UDim2.fromOffset(14,y)
    b.Size=UDim2.new(1,-28,0,30); b.BackgroundColor3=Color3.fromRGB(41,48,68)
    b.TextColor3=Color3.new(1,1,1); b.Font=Enum.Font.GothamMedium; b.TextSize=13
    b.BorderSizePixel=0; Instance.new("UICorner",b).CornerRadius=UDim.new(0,5); return b
end
local modeB,actB,diffB=button(66),button(102),button(138)
local combatB,moveB,cardsB=button(174),button(210),button(246)
local portalB,startB=button(282),button(320)
local status=label("Ready",356,42)
local unload=button(400); unload.Size=UDim2.new(1,-28,0,22); unload.Text="Unload / stop"
local function actDef()
    for _,a in ipairs(Config.ACTS) do if a.id==cfg.act then return a end end
    cfg.act=Config.ACTS[1].id; return Config.ACTS[1]
end
local function locked() return Config.actLocked(actDef(),player:GetAttribute("BestWave") or 0,player) end
local function refresh()
    local a=actDef(); local hard=Config.hardUnlocked(player,a.id)
    if cfg.difficulty=="Hard" and not hard then cfg.difficulty="Normal" end
    modeB.Text="Mode: "..cfg.mode
    actB.Text=(a.name or "ACT "..a.id)..(locked() and "  [LOCKED]" or "  ›")
    diffB.Text="Difficulty: "..cfg.difficulty..(hard and "  ›" or "  (Hard locked)")
    combatB.Text="Auto aim / attack: "..(cfg.combat and "ON" or "OFF")
    moveB.Text="Auto movement: "..(cfg.movement and "ON" or "OFF")
    cardsB.Text="Auto cards: "..(cfg.cards and cfg.card or "OFF")
    portalB.Text="Portal: "..cfg.portal
    startB.Text=cfg.enabled and "STOP FARMING" or "START FARMING"
    startB.BackgroundColor3=cfg.enabled and Color3.fromRGB(166,57,64) or Color3.fromRGB(44,137,91)
    status.Text=state.status.."\nCompleted runs: "..state.runs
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
    elseif cfg.card=="Survival" then cfg.card="First"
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
        local words=cfg.card=="Survival" and {"HEALTH","REGEN","ARMOR","DODGE","LIFESTEAL"} or {"DAMAGE","ATTACK","CRIT","SPEED","MULTISHOT"}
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
            local gate="local ok,c=pcall(function() return game:GetService('HttpService'):JSONDecode(readfile('PixelHeroesFarm.settings.json')) end); if ok and c.enabled then "
            queue(gate.."getgenv().PixelHeroesFarmSource="..string.format("%q",source).."; loadstring(getgenv().PixelHeroesFarmSource)() end")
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

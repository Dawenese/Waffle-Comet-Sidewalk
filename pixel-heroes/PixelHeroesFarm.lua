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
local cfg = {mode="Solo", act=1, difficulty="Normal", enabled=false, combat=true, movement=true, cards=true, card="Damage", portal="Delve deeper", dodge=true, annihilator=false, zoom=1}
local configFile = "PixelHeroesFarm.settings.json"
pcall(function()
    local saved = Http:JSONDecode(readfile(configFile))
    for k,v in pairs(cfg) do if k~="enabled" and type(saved[k]) == type(v) then cfg[k] = saved[k] end end
end)
cfg.enabled=false
if not table.find({"Solo","Infinite","BossRush"},cfg.mode) then cfg.mode="Solo" end
if not table.find({"Normal","Hard"},cfg.difficulty) then cfg.difficulty="Normal" end
if not table.find({"Damage","Survival","Crowd","Size","First"},cfg.card) then cfg.card="Damage" end
if not table.find({"Delve deeper","End run"},cfg.portal) then cfg.portal="Delve deeper" end
local alive, connections, original = true, {}, nil
local Net = require(shared:WaitForChild("Net"))
local ShootRemote = Net.get("Shoot")
local ZOOM_LEVELS = {1, 1.5, 2, 2.5, 3}
if not table.find(ZOOM_LEVELS, cfg.zoom) then cfg.zoom = 1 end
local BASE_CAM_HEIGHT = Config.CAMERA.height
local BASE_CAM_FOV = Config.CAMERA.fov
local state = {config=cfg, runs=0, status="Ready when you are. Choose settings, then Start.",storage="Checking local storage",version="1.3.0",dodges=0,visibleTargets=0,hazards=0,annihilatorShots=0}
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
local movementVector=Vector3.zero
local movementBinding="PixelHeroesFarmMovement"
local function restore()
    movementVector=Vector3.zero
    if original then
        Input.usingMouse, Input.touchMode = original.mouse, original.touch
        Settings.values.autoAim = original.aim
        Input.touchAttack.held = original.held
        Input.touchAttack.aim = original.attackAim
        original = nil
    end
    local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if h then h:Move(Vector3.zero) end
end
local gui = Instance.new("ScreenGui")
gui.Name="PixelHeroesFarm"; gui.ResetOnSpawn=false; gui.DisplayOrder=1000; gui.Parent=pg
local panel=Instance.new("Frame",gui)
panel.Name="Dashboard"; panel.Size=UDim2.fromOffset(700,782); panel.AnchorPoint=Vector2.new(0.5,0.5); panel.Position=UDim2.fromScale(0.5,0.5)
panel.BackgroundColor3=Color3.fromRGB(15,20,31); panel.BorderSizePixel=0
Instance.new("UICorner",panel).CornerRadius=UDim.new(0,16)
local border=Instance.new("UIStroke",panel); border.Color=Color3.fromRGB(57,72,95); border.Transparency=0.25
local scale=Instance.new("UIScale",panel)
local function fit()
    local camera=workspace.CurrentCamera
    if camera then local v=camera.ViewportSize; scale.Scale=math.min(1.5,(v.X-40)/700,(v.Y-64)/782) end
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
label("Drag this header to move  •  Home to hide",82,20).TextColor3=Color3.fromRGB(142,156,180)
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
local dodgeB=field("Avoid visible AoE warnings",413,364); dodgeB.Name="Dodge"
local sizeB=field("Real size upgrades",490,24); sizeB.Name="SizePriority"
modeB.Name="Mode"; actB.Name="Act"; diffB.Name="Difficulty"; combatB.Name="Combat"; moveB.Name="Movement"; cardsB.Name="Cards"; portalB.Name="Portal"
local annihilatorB=field("Rapid-fire annihilator",490,364); annihilatorB.Name="Annihilator"
local zoomB=field("Camera zoom",567,24); zoomB.Name="Zoom"
local annihStats=label("",580,20,364,312); annihStats.TextSize=11; annihStats.TextColor3=Color3.fromRGB(142,156,180)
local metrics=label("",621,20); metrics.TextSize=11; metrics.TextColor3=Color3.fromRGB(142,156,180)
line(645)
local status=label("Ready",656,34,24,505); status.TextSize=12
local runCount=label("0 runs",661,24,558,118); runCount.TextXAlignment=Enum.TextXAlignment.Right; runCount.TextColor3=Color3.fromRGB(142,156,180)
local startB=button(701,24,466); startB.Size=UDim2.fromOffset(466,44); startB.Font=Enum.Font.GothamBold
startB.Name="StartStop"
local unload=button(701,506,170); unload.Size=UDim2.fromOffset(170,44); unload.Text="Unload"
local storageLabel=label("",752,18); storageLabel.TextSize=10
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
    dodgeB.Text=cfg.dodge and "AoE dodge     ON" or "AoE dodge     OFF"
    dodgeB.TextColor3=cfg.dodge and Color3.fromRGB(114,232,193) or Color3.fromRGB(157,172,194)
    sizeB.Text=cfg.cards and cfg.card=="Size" and "Size cards prioritized" or "Prioritize Size cards"
    annihilatorB.Text=cfg.annihilator and "Rapid-fire     ON" or "Rapid-fire     OFF"
    annihilatorB.TextColor3=cfg.annihilator and Color3.fromRGB(114,232,193) or Color3.fromRGB(157,172,194)
    zoomB.Text=string.format("Camera zoom  %gx  ›",cfg.zoom)
    annihStats.Text=cfg.annihilator and string.format("Annihilator: %d shots",state.annihilatorShots) or ""
    metrics.Text=string.format("Visible targets: %d   •   Warnings: %d   •   Dodge responses: %d",state.visibleTargets,state.hazards,state.dodges)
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
    elseif cfg.card=="Crowd" then cfg.card="Size"
    elseif cfg.card=="Size" then cfg.card="First"
    else cfg.cards=false end
    refresh(); save()
end)
connect(portalB.Activated,function() cfg.portal=cfg.portal=="Delve deeper" and "End run" or "Delve deeper"; refresh(); save() end)
connect(dodgeB.Activated,function() cfg.dodge=not cfg.dodge; movementVector=Vector3.zero; refresh(); save() end)
connect(sizeB.Activated,function() cfg.cards=true; cfg.card="Size"; refresh(); save() end)
local function applyZoom() Config.CAMERA.height=BASE_CAM_HEIGHT*cfg.zoom; Config.CAMERA.fov=BASE_CAM_FOV*cfg.zoom end
connect(annihilatorB.Activated,function() cfg.annihilator=not cfg.annihilator; refresh(); save() end)
connect(zoomB.Activated,function()
    local idx=table.find(ZOOM_LEVELS,cfg.zoom) or 1
    cfg.zoom=ZOOM_LEVELS[idx%#ZOOM_LEVELS+1]; applyZoom(); refresh(); save()
end)
applyZoom()
connect(startB.Activated,function()
    if not cfg.enabled and cfg.mode~="BossRush" and locked() then state.status="That act is locked"; refresh(); return end
    cfg.enabled=not cfg.enabled; if not cfg.enabled then restore() end
    state.status=cfg.enabled and "Starting selected run" or "Stopped"; refresh(); save()
end)
function state.stop()
    alive=false; cfg.enabled=false; cfg.annihilator=false; save(); restore()
    Config.CAMERA.height=BASE_CAM_HEIGHT; Config.CAMERA.fov=BASE_CAM_FOV
    RunService:UnbindFromRenderStep(movementBinding)
    for _,c in ipairs(connections) do c:Disconnect() end
    gui:Destroy(); if E.PixelHeroesFarm==state then E.PixelHeroesFarm=nil end
end
connect(unload.Activated,state.stop)
local drag,dragStart,panelStart
connect(title.InputBegan,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=true; dragStart=i.Position; panelStart=panel.Position end end)
connect(UIS.InputEnded,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end end)
connect(UIS.InputChanged,function(i) if drag and i.UserInputType==Enum.UserInputType.MouseMovement then local d=i.Position-dragStart; panel.Position=panelStart+UDim2.fromOffset(d.X,d.Y) end end)
connect(UIS.InputBegan,function(i,processed) if not processed and i.KeyCode==Enum.KeyCode.Home then panel.Visible=not panel.Visible end end)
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
        local words=cfg.card=="Size" and {"SIZE","EXPLOSION","PROJECTILE"} or (cfg.card=="Crowd" and {"MULTISHOT","PIERCING ROUNDS","PROJECTILE","PIERCE"} or (cfg.card=="Survival" and {"HEALTH","REGEN","ARMOR","DODGE","LIFESTEAL"} or {"DAMAGE","ATTACK","CRIT","SPEED","MULTISHOT"}))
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
-- Use actual rendered warning geometry, not projectile or damage remotes.
local hazards={}
local hazardNames={WarnCircle=true,WarnLane=true,AcidPuddle=true,BossShot=true,Shockwave=true}
local function trackHazard(part)
    if part:IsA("BasePart") and hazardNames[part.Name] then hazards[part]=true end
end
local world=workspace:WaitForChild("ClientWorld",10)
if world then
    for _,part in ipairs(world:GetDescendants()) do trackHazard(part) end
    connect(world.DescendantAdded,trackHazard)
    connect(world.DescendantRemoving,function(part) hazards[part]=nil end)
end
local function clearance(part,pos,margin)
    local offset=Vector3.new(pos.X-part.Position.X,0,pos.Z-part.Position.Z)
    if part.Name=="WarnLane" then
        local q=part.CFrame:PointToObjectSpace(Vector3.new(pos.X,part.Position.Y,pos.Z))
        local dx=math.abs(q.X)-part.Size.X/2-margin
        local dz=math.abs(q.Z)-part.Size.Z/2-margin
        return math.sqrt(math.max(dx,0)^2+math.max(dz,0)^2)+math.min(math.max(dx,dz),0)
    end
    local radius=math.max(part.Size.X,part.Size.Z)/2
    if part.Name=="Shockwave" then return math.abs(offset.Magnitude-radius)-margin-2 end
    return offset.Magnitude-radius-margin
end
local targetAim=nil
local dodging=false
local lastDash=0
local function combatActive()
    return alive and cfg.enabled and Input.enabled and Input.waveActive and not Input.cardsOpen and not Input.menuOpen and player:GetAttribute("Dead")~=true
end
local function updateCombat()
    movementVector=Vector3.zero; targetAim=nil
    if not combatActive() then dodging=false; state.dodging=false; state.visibleTargets=0; state.hazards=0; return end
    local char=player.Character; local root=char and char:FindFirstChild("HumanoidRootPart")
    local h=char and char:FindFirstChildOfClass("Humanoid"); local camera=workspace.CurrentCamera
    if not root or not h or not camera then return end
    local pos=root.Position
    local enemies=Renderer.enemySpots()
    local nearest,nearestD,visibleD=nil,math.huge,math.huge
    local visibleTarget,visibleCount=nil,0
    for _,spot in ipairs(enemies) do
        local distance=(Vector2.new(pos.X,pos.Z)-spot).Magnitude
        if distance<nearestD then nearest=spot; nearestD=distance end
        local screen,onScreen=camera:WorldToViewportPoint(Vector3.new(spot.X,pos.Y,spot.Y))
        if onScreen and screen.Z>0 then
            visibleCount=visibleCount+1
            if distance<visibleD then visibleTarget=spot; visibleD=distance end
        end
    end
    state.visibleTargets=visibleCount
    if visibleTarget then
        targetAim=math.atan2(visibleTarget.Y-(pos.Z-Renderer.BODY_OFFSET+0.4),visibleTarget.X-pos.X)
    end
    local desired=Vector3.zero
    if cfg.movement and nearest and nearestD>0.05 then
        local toward=Vector3.new(nearest.X-pos.X,0,nearest.Y-pos.Z).Unit
        local weapon=Input.weapons[1]
        local stats=weapon and Input.stats and Guns.stats(weapon.id,weapon.accountLevel,Input.stats,weapon.runLevel)
        local distance=stats and math.clamp(stats.range*0.65,3,20) or 12
        desired=nearestD>distance+2 and toward or (nearestD<distance*0.5 and -toward or Vector3.new(-toward.Z,0,toward.X))
        for _,spot in ipairs(enemies) do
            local off=Vector3.new(pos.X-spot.X,0,pos.Z-spot.Y); local d=off.Magnitude
            local avoid=math.min(7,distance*0.6)
            if d>0.05 and d<avoid then desired=desired+off.Unit*(avoid-d)/3 end
        end
        if desired.Magnitude>0 then desired=desired.Unit end
    end
    local nearby={}
    if cfg.dodge then
        for part in pairs(hazards) do
            if not part.Parent then hazards[part]=nil
            elseif (Vector3.new(part.Position.X-pos.X,0,part.Position.Z-pos.Z)).Magnitude<math.max(part.Size.X,part.Size.Z)/2+35 then
                table.insert(nearby,part)
            end
        end
    end
    state.hazards=#nearby
    local shouldDodge=false
    local horizon=math.clamp(h.WalkSpeed*0.45,5,14)
    for _,part in ipairs(nearby) do
        if clearance(part,pos,2.5)<2 or clearance(part,pos+desired*horizon,2.5)<0 then shouldDodge=true; break end
    end
    if shouldDodge then
        local best,bestScore=Vector3.zero,-math.huge
        for i=0,15 do
            local angle=i*math.pi/8
            local direction=Vector3.new(math.cos(angle),0,math.sin(angle))
            local score=direction:Dot(desired)*2
            for _,part in ipairs(nearby) do
                -- Earlier path samples allow escaping an existing warning while
                -- strongly penalizing directions that move deeper into danger.
                for _,fraction in ipairs({0.3,0.6,1}) do
                    local gap=clearance(part,pos+direction*horizon*fraction,2.5)
                    score=score+math.clamp(gap,-30,8)*(fraction==1 and 6 or 2)
                end
            end
            for _,spot in ipairs(enemies) do
                local endPos=pos+direction*horizon
                local d=(Vector2.new(endPos.X,endPos.Z)-spot).Magnitude
                if d<5 then score=score-(5-d)*4 end
            end
            if score>bestScore then best=direction; bestScore=score end
        end
        desired=best
        if not dodging then state.dodges=state.dodges+1 end
    end
    dodging=shouldDodge; state.dodging=dodging
    movementVector=desired
end
local combatClock=0
connect(RunService.Heartbeat,function(dt)
    combatClock=combatClock+dt; if combatClock<0.06 then return end; combatClock=0
    local ok,err=pcall(updateCombat)
    if not ok then cfg.enabled=false; restore(); state.status="Paused: combat update failed"; save(); warn("[PixelHeroesFarm] "..tostring(err)) end
end)
-- Apply movement after Roblox's default controller, which otherwise clears it.
RunService:BindToRenderStep(movementBinding,Enum.RenderPriority.Input.Value+1,function()
    if not alive or not cfg.enabled then return end
    if not combatActive() then
        if original then Input.touchAttack.held=false end
        return
    end
    if cfg.combat then
        if not original then original={mouse=Input.usingMouse,touch=Input.touchMode,aim=Settings.values.autoAim,held=Input.touchAttack.held,attackAim=Input.touchAttack.aim} end
        Input.usingMouse=false; Input.touchMode=true
        Input.touchAttack.held=targetAim~=nil; Input.touchAttack.aim=targetAim
    end
    local h=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if h and (cfg.movement or (cfg.dodge and dodging)) then
        h:Move(movementVector,false)
        if dodging and movementVector.Magnitude>0 and os.clock()-lastDash>math.max(1,Config.DASH.cooldown) then
            lastDash=os.clock(); Input.dash()
        end
    end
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
local annShotId=0
local annFrameSkip=0
local function anyMenuOpen()
    for _,name in ipairs({"Cards","ReviveOffer","PortalChoice","Results","RunSetup"}) do
        local g=pg:FindFirstChild(name); if g and g.Enabled then return true end
    end
    return false
end
connect(RunService.Heartbeat,function()
    if not cfg.annihilator then return end
    annFrameSkip=annFrameSkip+1; if annFrameSkip<3 then return end; annFrameSkip=0
    if not alive or not Input.enabled or not Input.waveActive or Input.cardsOpen or Input.menuOpen or anyMenuOpen() or player:GetAttribute("Dead")==true then return end
    local char=player.Character; local root=char and char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    local pos=root.Position
    local enemies=Renderer.enemySpots()
    for slot=1,#Input.weapons do if Input.weapons[slot] then
        for _,spot in ipairs(enemies) do
            local angle=math.atan2(spot.Y-(pos.Z-Renderer.BODY_OFFSET+0.4),spot.X-pos.X)
            for s=1,2 do annShotId=(annShotId+1)%32; ShootRemote:FireServer(annShotId,angle+(s*2-3)*0.03,slot); state.annihilatorShots=state.annihilatorShots+1 end
        end
        for i=0,7 do annShotId=(annShotId+1)%32; ShootRemote:FireServer(annShotId,i*math.pi/4,slot); state.annihilatorShots=state.annihilatorShots+1 end
    end end
end)
print("[PixelHeroesFarm] v1.3.0 Loaded. Choose options, then START FARMING. Home toggles GUI.")

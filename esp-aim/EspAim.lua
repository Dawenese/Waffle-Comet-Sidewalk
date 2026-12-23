-- Universal ESP & Aim suite. Home to toggle GUI, End to unload.
local E = getgenv()
if E.EspAimSuite then E.EspAimSuite() end
if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local me = Players.LocalPlayer
local mouse = me:GetMouse()
local pg = me:WaitForChild("PlayerGui")
local cfg = {esp=true, aimbot=false, silentAim=true, teamCheck=true, wallCheck=true, radius=150, smoothness=14, fovCircle=true}
local alive, connections, highlights = true, {}, {}
local silentTarget, currentTarget, currentDist = nil, nil, 0
local inWallCheck = false
local RADII = {80, 120, 150, 200, 250, 300, 400}
local SMOOTHS = {6, 10, 14, 20, 28}
local function connect(signal, callback) local c = signal:Connect(callback); table.insert(connections, c); return c end
local function isEnemy(p)
    return p ~= me and p.Character and (not cfg.teamCheck or me.Neutral or p.Neutral or p.Team ~= me.Team)
end
local function isAlive(p)
    local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
    return h and h.Health > 0
end
local function canSee(origin, head, character)
    if not cfg.wallCheck then return true end
    inWallCheck = true
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {me.Character or Instance.new("Folder"), workspace.CurrentCamera}
    local result = workspace:Raycast(origin, head.Position - origin, params)
    inWallCheck = false
    return not result or result.Instance:IsDescendantOf(character)
end
-- FOV circle (Drawing API)
local fovCircle = nil
pcall(function()
    fovCircle = Drawing.new("Circle")
    fovCircle.Color = Color3.fromRGB(93, 205, 196)
    fovCircle.Thickness = 1.5
    fovCircle.NumSides = 64
    fovCircle.Filled = false
    fovCircle.Transparency = 0.4
    fovCircle.Visible = false
end)
-- GUI
local gui = Instance.new("ScreenGui"); gui.Name="EspAimSuite"; gui.ResetOnSpawn=false; gui.DisplayOrder=999; gui.Parent=pg
local panel = Instance.new("Frame", gui)
panel.Name="Dashboard"; panel.Size=UDim2.fromOffset(650,560); panel.AnchorPoint=Vector2.new(0.5,0.5); panel.Position=UDim2.fromScale(0.5,0.5)
panel.BackgroundColor3=Color3.fromRGB(15,20,31); panel.BorderSizePixel=0
Instance.new("UICorner",panel).CornerRadius=UDim.new(0,16)
local border=Instance.new("UIStroke",panel); border.Color=Color3.fromRGB(57,72,95); border.Transparency=0.25
local scale=Instance.new("UIScale",panel)
local function fit()
    local cam=workspace.CurrentCamera
    if cam then local v=cam.ViewportSize; scale.Scale=math.min(1.5,(v.X-40)/650,(v.Y-64)/560) end
end
fit()
if workspace.CurrentCamera then connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"),fit) end
local function label(text,y,height,x,width)
    local t=Instance.new("TextLabel",panel); t.Position=UDim2.fromOffset(x or 24,y)
    t.Size=UDim2.fromOffset(width or 602,height or 28); t.BackgroundTransparency=1
    t.Text=text; t.Font=Enum.Font.Gotham; t.TextSize=14; t.TextColor3=Color3.fromRGB(232,237,250)
    t.TextXAlignment=Enum.TextXAlignment.Left; t.TextWrapped=true; return t
end
local eyebrow=label("ESP & AIM  /  SUITE",18,20); eyebrow.TextSize=11; eyebrow.TextColor3=Color3.fromRGB(93,205,196); eyebrow.Font=Enum.Font.GothamBold
local title=label("Target assist, configured.",43,36); title.TextSize=26; title.Font=Enum.Font.GothamBold
label("Drag header to move  •  Home to hide  •  End to unload",82,20).TextColor3=Color3.fromRGB(142,156,180)
local badge=label("ACTIVE",23,26,508,118); badge.TextXAlignment=Enum.TextXAlignment.Center; badge.Font=Enum.Font.GothamBold; badge.TextSize=11
badge.BackgroundTransparency=0; badge.BackgroundColor3=Color3.fromRGB(34,43,60); Instance.new("UICorner",badge).CornerRadius=UDim.new(1,0)
local function line(y) local f=Instance.new("Frame",panel); f.Position=UDim2.fromOffset(24,y); f.Size=UDim2.fromOffset(602,1); f.BackgroundColor3=Color3.fromRGB(39,49,68); f.BorderSizePixel=0 end
line(116)
local leftH=label("VISUALS",129,22,24,287); leftH.Font=Enum.Font.GothamBold; leftH.TextSize=11; leftH.TextColor3=Color3.fromRGB(142,156,180)
local rightH=label("TARGETING",129,22,339,287); rightH.Font=Enum.Font.GothamBold; rightH.TextSize=11; rightH.TextColor3=Color3.fromRGB(142,156,180)
local function button(y,x,width)
    local b=Instance.new("TextButton",panel); b.Position=UDim2.fromOffset(x or 24,y)
    b.Size=UDim2.fromOffset(width or 287,42); b.BackgroundColor3=Color3.fromRGB(30,39,56)
    b.TextColor3=Color3.fromRGB(229,237,250); b.Font=Enum.Font.GothamMedium; b.TextSize=14
    b.BorderSizePixel=0; b.AutoButtonColor=false; Instance.new("UICorner",b).CornerRadius=UDim.new(0,8)
    local stroke=Instance.new("UIStroke",b); stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border; stroke.Color=Color3.fromRGB(60,77,104); stroke.Transparency=0.55
    connect(b.MouseEnter,function() TweenService:Create(stroke,TweenInfo.new(0.15),{Transparency=0,Color=Color3.fromRGB(93,205,196)}):Play() end)
    connect(b.MouseLeave,function() TweenService:Create(stroke,TweenInfo.new(0.15),{Transparency=0.55,Color=Color3.fromRGB(60,77,104)}):Play() end)
    return b
end
local function field(caption,y,x)
    local t=label(caption,y-25,20,x,287); t.TextSize=12; t.TextColor3=Color3.fromRGB(157,172,194)
    return button(y,x)
end
local espB=field("Enemy highlights",182,24)
local aimbotB=field("Camera aimbot (hold RMB)",182,339)
local silentB=field("Silent aim (auto-redirect shots)",259,24)
local fovB=field("FOV circle on screen",259,339)
local teamB=field("Skip teammates",336,24)
local wallB=field("Require line of sight",336,339)
local radiusB=field("FOV radius (pixels)",413,24)
local smoothB=field("Aim smoothness",413,339)
local metrics=label("",472,20); metrics.TextSize=11; metrics.TextColor3=Color3.fromRGB(142,156,180)
line(496)
local keybinds=label("F: ESP  •  G: Aim  •  H: Silent  •  RMB hold: Lock  •  End: Unload",507,18,24,452)
keybinds.TextSize=10; keybinds.TextColor3=Color3.fromRGB(142,156,180)
local unloadB=button(502,480,146); unloadB.Size=UDim2.fromOffset(146,36); unloadB.Text="Unload"; unloadB.Font=Enum.Font.GothamBold
local ON=Color3.fromRGB(114,232,193)
local OFF=Color3.fromRGB(157,172,194)
local function refresh()
    espB.Text=cfg.esp and "ESP     ON" or "ESP     OFF"; espB.TextColor3=cfg.esp and ON or OFF
    aimbotB.Text=cfg.aimbot and "Aimbot     ON" or "Aimbot     OFF"; aimbotB.TextColor3=cfg.aimbot and ON or OFF
    silentB.Text=cfg.silentAim and "Silent aim     ON" or "Silent aim     OFF"; silentB.TextColor3=cfg.silentAim and ON or OFF
    fovB.Text=cfg.fovCircle and "FOV circle     ON" or "FOV circle     OFF"; fovB.TextColor3=cfg.fovCircle and ON or OFF
    teamB.Text=cfg.teamCheck and "Team check     ON" or "Team check     OFF"; teamB.TextColor3=cfg.teamCheck and ON or OFF
    wallB.Text=cfg.wallCheck and "Wall check     ON" or "Wall check     OFF"; wallB.TextColor3=cfg.wallCheck and ON or OFF
    radiusB.Text=cfg.radius.."px  ›"
    smoothB.Text="Speed "..cfg.smoothness.."  ›"
    badge.TextColor3=ON
end
connect(espB.Activated,function() cfg.esp=not cfg.esp; refresh() end)
connect(aimbotB.Activated,function() cfg.aimbot=not cfg.aimbot; refresh() end)
connect(silentB.Activated,function() cfg.silentAim=not cfg.silentAim; refresh() end)
connect(fovB.Activated,function() cfg.fovCircle=not cfg.fovCircle; refresh() end)
connect(teamB.Activated,function() cfg.teamCheck=not cfg.teamCheck; refresh() end)
connect(wallB.Activated,function() cfg.wallCheck=not cfg.wallCheck; refresh() end)
connect(radiusB.Activated,function()
    local idx=table.find(RADII,cfg.radius) or 3; cfg.radius=RADII[idx%#RADII+1]; refresh()
end)
connect(smoothB.Activated,function()
    local idx=table.find(SMOOTHS,cfg.smoothness) or 3; cfg.smoothness=SMOOTHS[idx%#SMOOTHS+1]; refresh()
end)
-- Cleanup
local function cleanup()
    alive=false; cfg.silentAim=false; cfg.aimbot=false; cfg.esp=false; silentTarget=nil
    for _,c in ipairs(connections) do c:Disconnect() end
    for _,hl in pairs(highlights) do hl:Destroy() end
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    gui:Destroy(); E.EspAimSuite=nil
end
E.EspAimSuite = cleanup
connect(unloadB.Activated,cleanup)
-- Drag
local drag,dragStart,panelStart
connect(title.InputBegan,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=true; dragStart=i.Position; panelStart=panel.Position end end)
connect(UIS.InputEnded,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end end)
connect(UIS.InputChanged,function(i) if drag and i.UserInputType==Enum.UserInputType.MouseMovement then local d=i.Position-dragStart; panel.Position=panelStart+UDim2.fromOffset(d.X,d.Y) end end)
-- Keybinds
connect(UIS.InputBegan,function(input,processed)
    if processed then return end
    if input.KeyCode==Enum.KeyCode.Home then panel.Visible=not panel.Visible end
    if input.KeyCode==Enum.KeyCode.F then cfg.esp=not cfg.esp; refresh() end
    if input.KeyCode==Enum.KeyCode.G then cfg.aimbot=not cfg.aimbot; refresh() end
    if input.KeyCode==Enum.KeyCode.H then cfg.silentAim=not cfg.silentAim; refresh() end
    if input.KeyCode==Enum.KeyCode.End then cleanup() end
end)
connect(Players.PlayerRemoving,function(p) if highlights[p] then highlights[p]:Destroy(); highlights[p]=nil end end)
-- Main render loop: ESP + aimbot + target selection
connect(RunService.RenderStepped,function(dt)
    local cam=workspace.CurrentCamera; if not cam then return end
    local cursor=UIS:GetMouseLocation()
    if fovCircle then fovCircle.Position=cursor; fovCircle.Radius=cfg.radius; fovCircle.Visible=cfg.fovCircle and alive end
    local ownChar=me.Character; local ownH=ownChar and ownChar:FindFirstChildOfClass("Humanoid")
    local aimHeld=UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) and ownH and ownH.Health>0 and not UIS:GetFocusedTextBox()
    local best,bestDist=nil,cfg.radius
    local enemyCount=0
    for _,player in ipairs(Players:GetPlayers()) do
        if player==me then continue end
        local char=player.Character; local humanoid=char and char:FindFirstChildOfClass("Humanoid")
        local head=char and char:FindFirstChild("Head")
        local valid=isEnemy(player) and humanoid and humanoid.Health>0
        local hl=highlights[player]
        if not hl then
            hl=Instance.new("Highlight"); hl.FillColor=Color3.fromRGB(255,80,90); hl.OutlineColor=Color3.new(1,1,1)
            hl.FillTransparency=0.7; hl.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop; hl.Parent=gui; highlights[player]=hl
        end
        hl.Adornee=char; hl.Enabled=cfg.esp and valid==true
        if valid then enemyCount=enemyCount+1 end
        if valid and head and head:IsA("BasePart") then
            local screen,visible=cam:WorldToViewportPoint(head.Position)
            if visible then
                local dist=(Vector2.new(screen.X,screen.Y)-cursor).Magnitude
                if dist<bestDist and canSee(cam.CFrame.Position,head,char) then
                    best=head; bestDist=dist
                end
            end
        end
    end
    currentTarget=best; currentDist=bestDist
    silentTarget=(cfg.silentAim and best) or nil
    if cfg.aimbot and aimHeld and best then
        local desired=CFrame.lookAt(cam.CFrame.Position,best.Position)
        cam.CFrame=cam.CFrame:Lerp(desired,1-math.exp(-cfg.smoothness*dt))
    end
end)
-- Metrics update
task.spawn(function()
    while alive do
        local name=currentTarget and currentTarget.Parent and currentTarget.Parent.Name or "None"
        metrics.Text=string.format("Target: %s   •   Distance: %s   •   Silent: %s",
            name, currentTarget and string.format("%.0fpx",currentDist) or "—",
            cfg.silentAim and silentTarget and "LOCKED" or "off")
        task.wait(0.2)
    end
end)
-- Silent aim hooks
local hooked=false
pcall(function()
    if not hookmetamethod or not checkcaller or not newcclosure then return end
    local oldIndex
    oldIndex=hookmetamethod(game,"__index",newcclosure(function(self,key)
        if not checkcaller() and cfg.silentAim and silentTarget and silentTarget.Parent then
            if self==mouse then
                if key=="Hit" then return CFrame.new(silentTarget.Position) end
                if key=="Target" then return silentTarget end
                if key=="X" then local s=workspace.CurrentCamera:WorldToViewportPoint(silentTarget.Position); return s.X end
                if key=="Y" then local s=workspace.CurrentCamera:WorldToViewportPoint(silentTarget.Position); return s.Y end
            end
        end
        return oldIndex(self,key)
    end))
    local oldNamecall
    oldNamecall=hookmetamethod(game,"__namecall",newcclosure(function(self,...)
        local method=getnamecallmethod()
        if not checkcaller() and not inWallCheck and cfg.silentAim and silentTarget and silentTarget.Parent then
            if method=="Raycast" and self==workspace then
                local args={...}
                if typeof(args[1])=="Vector3" and typeof(args[2])=="Vector3" then
                    local origin=args[1]
                    local newDir=(silentTarget.Position-origin).Unit*args[2].Magnitude
                    return oldNamecall(self,origin,newDir,select(3,...))
                end
            end
            if method=="ViewportPointToRay" and self==workspace.CurrentCamera then
                local screen=workspace.CurrentCamera:WorldToViewportPoint(silentTarget.Position)
                return oldNamecall(self,screen.X,screen.Y,select(3,...))
            end
        end
        return oldNamecall(self,...)
    end))
    hooked=true
end)
refresh()
print("[EspAim] Loaded" .. (hooked and " with silent aim hooks" or " (silent aim hooks unavailable)") .. ". Home toggles GUI, End unloads.")

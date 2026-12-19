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

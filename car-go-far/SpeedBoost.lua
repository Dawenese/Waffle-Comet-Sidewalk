-- Build a Car to Go Far: speed boost + indestructible + auto-farm
-- G: toggle | Alt+Scroll: adjust speed | End: unload
local E = getgenv and getgenv() or _G
if E.CarSpeedBoost then E.CarSpeedBoost() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local me = Players.LocalPlayer
local active = true
local boosting = true
local speed = 500
local connections = {}
local welded = false
local startY = nil
local forwardDir = nil
local framesSinceSeated = 0

local function cleanup()
    if not active then return end
    active = false
    for _, c in ipairs(connections) do c:Disconnect() end
    E.CarSpeedBoost = nil
    print("[SpeedBoost] Unloaded")
end
E.CarSpeedBoost = cleanup

local function weldCar(seat)
    if welded then return end
    local model = seat.Parent
    while model and not model:IsA("Model") do model = model.Parent end
    if not model then return end
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") and part ~= seat then
            local w = Instance.new("WeldConstraint")
            w.Part0 = seat
            w.Part1 = part
            w.Name = "SpeedWeld"
            w.Parent = seat
        end
    end
    welded = true
end

local function tryRestart()
    local gui = me.PlayerGui:FindFirstChild("CarGameGui")
    if not gui then return end
    local desktop = gui:FindFirstChild("Desktop")
    if not desktop then return end
    local windows = desktop:FindFirstChild("Windows")
    if not windows then return end
    local results = windows:FindFirstChild("Results")
    if not results or not results.Visible then return end
    local btn = results:FindFirstChild("DriveAgain")
    if btn then
        welded = false
        startY = nil
        forwardDir = nil
        framesSinceSeated = 0
        pcall(function() firesignal(btn.Activated) end)
        pcall(function() firesignal(btn.MouseButton1Click) end)
        print("[SpeedBoost] Auto-restart")
    end
end

table.insert(connections, UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.G then
        boosting = not boosting
        print("[SpeedBoost] " .. (boosting and "ON" or "OFF"))
    end
    if input.KeyCode == Enum.KeyCode.End then cleanup() end
end))

table.insert(connections, UIS.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseWheel and UIS:IsKeyDown(Enum.KeyCode.LeftAlt) then
        speed = math.clamp(speed + input.Position.Z * 50, 100, 1000)
        print("[SpeedBoost] Speed: " .. speed)
    end
end))

local frameCount = 0
table.insert(connections, RunService.Heartbeat:Connect(function()
    if not active or not boosting then return end
    frameCount = frameCount + 1

    if frameCount % 60 == 0 then tryRestart() end

    local char = me.Character
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    local seat = humanoid and humanoid.SeatPart
    if not seat then
        framesSinceSeated = 0
        return
    end

    framesSinceSeated = framesSinceSeated + 1
    weldCar(seat)

    if not forwardDir then
        if framesSinceSeated < 30 then return end
        forwardDir = seat.CFrame.LookVector
        startY = seat.Position.Y + 200
    end

    if frameCount % 10 == 0 then
        local model = seat.Parent
        while model and not model:IsA("Model") do model = model.Parent end
        if model then
            for _, part in ipairs(model:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = false
                end
            end
        end
    end

    local yCorrect = (startY - seat.Position.Y) * 5
    seat.Velocity = Vector3.new(forwardDir.X * speed, yCorrect, forwardDir.Z * speed)
end))

setfpscap(60)
print("[SpeedBoost] FARM MODE | speed " .. speed .. " | noclip + welds + auto-restart | G: toggle | Alt+Scroll: adjust | End: unload")

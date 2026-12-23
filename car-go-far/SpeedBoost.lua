-- Build a Car to Go Far: speed boost
-- G: toggle boost | Alt+Scroll: adjust speed | End: unload
local E = getgenv and getgenv() or _G
if E.CarSpeedBoost then E.CarSpeedBoost() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local me = Players.LocalPlayer
local active = true
local boosting = true
local speed = 300
local connections = {}

local function cleanup()
    if not active then return end
    active = false
    for _, c in ipairs(connections) do c:Disconnect() end
    E.CarSpeedBoost = nil
    print("[SpeedBoost] Unloaded")
end
E.CarSpeedBoost = cleanup

table.insert(connections, UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.G then
        boosting = not boosting
        print("[SpeedBoost] " .. (boosting and "ON — speed " .. speed or "OFF"))
    end
    if input.KeyCode == Enum.KeyCode.End then cleanup() end
end))

table.insert(connections, UIS.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseWheel and UIS:IsKeyDown(Enum.KeyCode.LeftAlt) then
        speed = math.clamp(speed + input.Position.Z * 50, 100, 2000)
        print("[SpeedBoost] Speed: " .. speed)
    end
end))

table.insert(connections, RunService.Heartbeat:Connect(function()
    if not active or not boosting then return end
    local char = me.Character
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    local seat = humanoid and humanoid.SeatPart
    if not seat then return end
    local vehicle = seat:FindFirstAncestorWhichIsA("Model")
    if not vehicle then return end
    local dir = seat.CFrame.LookVector
    local boost = dir * speed
    for _, part in ipairs(vehicle:GetDescendants()) do
        if part:IsA("BasePart") and not part.Anchored then
            part.Velocity = Vector3.new(boost.X, math.max(part.Velocity.Y, 0), boost.Z)
        end
    end
end))

print("[SpeedBoost] Loaded — speed " .. speed .. " | G: toggle | Alt+Scroll: adjust | End: unload")

-- AEGIS ESP + Aimlock
-- Home: toggle ESP | RMB hold: aimlock | End: unload
local E = getgenv and getgenv() or _G
if E.AegisEspAim then E.AegisEspAim() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Camera = workspace.CurrentCamera
local me = Players.LocalPlayer

local active = true
local espOn = true
local aiming = false
local connections = {}
local espObjects = {}

local function cleanup()
    if not active then return end
    active = false
    for _, c in ipairs(connections) do c:Disconnect() end
    for _, objs in pairs(espObjects) do
        if objs.highlight then objs.highlight:Destroy() end
        if objs.billboard then objs.billboard:Destroy() end
    end
    espObjects = {}
    E.AegisEspAim = nil
end
E.AegisEspAim = cleanup

local function isAlive(player)
    local char = player.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

local function createESP(player)
    if espObjects[player] then return end
    local char = player.Character
    if not char then return end

    local highlight = Instance.new("Highlight")
    highlight.FillColor = Color3.fromRGB(255, 0, 0)
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 0.7
    highlight.OutlineTransparency = 0
    highlight.Adornee = char
    highlight.Parent = char

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "EspInfo"
    billboard.Size = UDim2.new(0, 200, 0, 50)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Adornee = char:FindFirstChild("Head")
    billboard.Parent = char

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
    nameLabel.BackgroundTransparency = 1
    nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    nameLabel.TextStrokeTransparency = 0
    nameLabel.TextScaled = true
    nameLabel.Font = Enum.Font.GothamBold
    nameLabel.Text = player.Name
    nameLabel.Parent = billboard

    local healthLabel = Instance.new("TextLabel")
    healthLabel.Name = "Health"
    healthLabel.Size = UDim2.new(1, 0, 0.5, 0)
    healthLabel.Position = UDim2.new(0, 0, 0.5, 0)
    healthLabel.BackgroundTransparency = 1
    healthLabel.TextColor3 = Color3.fromRGB(0, 255, 0)
    healthLabel.TextStrokeTransparency = 0
    healthLabel.TextScaled = true
    healthLabel.Font = Enum.Font.GothamBold
    healthLabel.Parent = billboard

    espObjects[player] = {highlight = highlight, billboard = billboard, healthLabel = healthLabel}
end

local function removeESP(player)
    local objs = espObjects[player]
    if objs then
        if objs.highlight then objs.highlight:Destroy() end
        if objs.billboard then objs.billboard:Destroy() end
        espObjects[player] = nil
    end
end

local function getClosestTarget()
    local closest, minDist = nil, math.huge
    local screenCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= me and isAlive(player) then
            local head = player.Character and player.Character:FindFirstChild("Head")
            if head then
                local screenPos, onScreen = Camera:WorldToViewportPoint(head.Position)
                if onScreen then
                    local dist = (Vector2.new(screenPos.X, screenPos.Y) - screenCenter).Magnitude
                    if dist < minDist then
                        closest = head
                        minDist = dist
                    end
                end
            end
        end
    end
    return closest
end

-- Toggle ESP
table.insert(connections, UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.Home then
        espOn = not espOn
        if not espOn then
            for player in pairs(espObjects) do removeESP(player) end
        end
    end
    if input.KeyCode == Enum.KeyCode.End then cleanup() end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aiming = true
    end
end))

table.insert(connections, UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aiming = false
    end
end))

-- Main loop
table.insert(connections, RunService.Heartbeat:Connect(function()
    if not active then return end

    -- ESP update
    if espOn then
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= me then
                if isAlive(player) then
                    if not espObjects[player] then createESP(player) end
                    local objs = espObjects[player]
                    if objs and objs.healthLabel then
                        local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
                        if hum then
                            local pct = math.floor(hum.Health / hum.MaxHealth * 100)
                            objs.healthLabel.Text = hum.Health .. " / " .. hum.MaxHealth
                            objs.healthLabel.TextColor3 = Color3.fromRGB(255 * (1 - pct/100), 255 * (pct/100), 0)
                        end
                    end
                else
                    removeESP(player)
                end
            end
        end
    end

    -- Aimlock
    if aiming then
        local head = getClosestTarget()
        if head then
            Camera.CFrame = CFrame.new(Camera.CFrame.Position, head.Position)
        end
    end
end))

-- Clean up on player leaving
table.insert(connections, Players.PlayerRemoving:Connect(function(player)
    removeESP(player)
end))

print("[AEGIS ESP+Aim] Home: ESP toggle | RMB: aimlock | End: unload")

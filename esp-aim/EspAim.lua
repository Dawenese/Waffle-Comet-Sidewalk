-- F: ESP | G: aim | H: silent aim | Hold RMB: lock | End: unload
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local me = Players.LocalPlayer
local mouse = me:GetMouse()
local env = getgenv and getgenv() or _G
if env.SimpleEspAim then env.SimpleEspAim() end

local config = {
    ESP = true,
    Aim = true,
    SilentAim = true,
    TeamCheck = true,
    WallCheck = false,
    Radius = 150,
    Smoothness = 14,
    FOVCircle = true,
}
local connections, highlights = {}, {}
local active = true
local silentTarget = nil
local currentTarget = nil
local inWallCheck = false

local function enemy(player)
    return player ~= me and (not config.TeamCheck or me.Neutral
        or player.Neutral or player.Team ~= me.Team)
end

-- FOV circle
local fovCircle = nil
pcall(function()
    fovCircle = Drawing.new("Circle")
    fovCircle.Color = Color3.fromRGB(0, 255, 180)
    fovCircle.Thickness = 1.5
    fovCircle.NumSides = 64
    fovCircle.Filled = false
    fovCircle.Transparency = 0.5
    fovCircle.Visible = false
end)

local function cleanup()
    if not active then return end
    active = false
    config.SilentAim = false
    silentTarget = nil
    for _, c in ipairs(connections) do c:Disconnect() end
    for _, hl in pairs(highlights) do hl:Destroy() end
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    env.SimpleEspAim = nil
end
env.SimpleEspAim = cleanup

table.insert(connections, Players.PlayerRemoving:Connect(function(player)
    if highlights[player] then highlights[player]:Destroy() end
    highlights[player] = nil
end))

table.insert(connections, UIS.InputBegan:Connect(function(input, processed)
    if processed or UIS:GetFocusedTextBox() then return end
    if input.KeyCode == Enum.KeyCode.F then config.ESP = not config.ESP; print("[ESP] " .. (config.ESP and "ON" or "OFF")) end
    if input.KeyCode == Enum.KeyCode.G then config.Aim = not config.Aim; print("[Aim] " .. (config.Aim and "ON" or "OFF")) end
    if input.KeyCode == Enum.KeyCode.H then config.SilentAim = not config.SilentAim; print("[Silent] " .. (config.SilentAim and "ON" or "OFF")) end
    if input.KeyCode == Enum.KeyCode.End then cleanup() end
end))

-- Scroll to change FOV radius
table.insert(connections, UIS.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseWheel and UIS:IsKeyDown(Enum.KeyCode.LeftAlt) then
        config.Radius = math.clamp(config.Radius + input.Position.Z * 20, 50, 500)
    end
end))

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local frameSkip = 0

table.insert(connections, RunService.RenderStepped:Connect(function(dt)
    local camera = workspace.CurrentCamera
    if not camera then return end
    local cursor = UIS:GetMouseLocation()
    frameSkip = frameSkip + 1

    -- FOV circle
    if fovCircle then
        fovCircle.Position = cursor
        fovCircle.Radius = config.Radius
        fovCircle.Visible = config.FOVCircle and active
    end

    -- Heavy targeting scan every 3 frames
    if frameSkip >= 3 then
        frameSkip = 0
        local ownChar = me.Character
        local ownHumanoid = ownChar and ownChar:FindFirstChildOfClass("Humanoid")
        if not ownHumanoid or ownHumanoid.Health <= 0 then silentTarget = nil; return end
        rayParams.FilterDescendantsInstances = ownChar and {ownChar, camera} or {camera}
        local best, bestDist = nil, config.Radius
        for _, player in ipairs(Players:GetPlayers()) do
            if player == me then continue end
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local head = character and character:FindFirstChild("Head")
            local valid = enemy(player) and humanoid and humanoid.Health > 0
            local hl = highlights[player]
            if not hl then
                hl = Instance.new("Highlight"); hl.FillColor = Color3.fromRGB(255,80,90); hl.OutlineColor = Color3.new(1,1,1)
                hl.FillTransparency = 0.7; hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; hl.Parent = camera; highlights[player] = hl
            end
            hl.Adornee = character; hl.Enabled = config.ESP and valid == true
            if valid and head and head:IsA("BasePart") then
                local screen, visible = camera:WorldToViewportPoint(head.Position)
                if visible then
                    local dist = (Vector2.new(screen.X, screen.Y) - cursor).Magnitude
                    if dist < bestDist then
                        if config.WallCheck then
                            inWallCheck = true
                            local hit = workspace:Raycast(camera.CFrame.Position, head.Position - camera.CFrame.Position, rayParams)
                            inWallCheck = false
                            if hit and not hit.Instance:IsDescendantOf(character) then continue end
                        end
                        best, bestDist = head, dist
                    end
                end
            end
        end
        silentTarget = config.SilentAim and best or nil
        currentTarget = best
    end
    -- Camera aimbot runs every frame for smooth tracking
    if config.Aim and currentTarget and currentTarget.Parent and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) and not UIS:GetFocusedTextBox() then
        local desired = CFrame.lookAt(camera.CFrame.Position, currentTarget.Position)
        camera.CFrame = camera.CFrame:Lerp(desired, 1 - math.exp(-config.Smoothness * dt))
    end
end))

-- Silent aim hooks
local hooked = false
pcall(function()
    if not hookmetamethod or not checkcaller or not newcclosure then return end
    local oldIndex
    oldIndex = hookmetamethod(game, "__index", newcclosure(function(self, key)
        if not checkcaller() and config.SilentAim and silentTarget and silentTarget.Parent then
            if self == mouse then
                if key == "Hit" then return CFrame.new(silentTarget.Position) end
                if key == "Target" then return silentTarget end
                if key == "X" then return (workspace.CurrentCamera:WorldToViewportPoint(silentTarget.Position)).X end
                if key == "Y" then return (workspace.CurrentCamera:WorldToViewportPoint(silentTarget.Position)).Y end
            end
        end
        return oldIndex(self, key)
    end))
    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if not checkcaller() and not inWallCheck and config.SilentAim and silentTarget and silentTarget.Parent then
            if method == "Raycast" and self == workspace then
                local args = {...}
                if typeof(args[1]) == "Vector3" and typeof(args[2]) == "Vector3" then
                    local newDir = (silentTarget.Position - args[1]).Unit * args[2].Magnitude
                    return oldNamecall(self, args[1], newDir, select(3, ...))
                end
            end
            if method == "ViewportPointToRay" and self == workspace.CurrentCamera then
                local s = workspace.CurrentCamera:WorldToViewportPoint(silentTarget.Position)
                return oldNamecall(self, s.X, s.Y, select(3, ...))
            end
        end
        return oldNamecall(self, ...)
    end))
    hooked = true
end)

print("[EspAim] Loaded" .. (hooked and " + silent aim" or "") .. " | F:ESP G:Aim H:Silent Alt+Scroll:FOV End:Unload")

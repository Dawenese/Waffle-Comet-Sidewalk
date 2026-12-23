-- G: aim toggle | Hold RMB: lock | Alt+Scroll: FOV size | End: unload
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local me = Players.LocalPlayer
local env = getgenv and getgenv() or _G
if env.SimpleEspAim then env.SimpleEspAim() end

local config = {
    Aim = true,
    TeamCheck = true,
    WallCheck = false,
    Radius = 150,
    Smoothness = 14,
    FOVCircle = true,
}
local connections = {}
local active = true
local currentTarget = nil
local lockedTarget = nil
local bindingName = "EspAimLock"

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
    currentTarget = nil; lockedTarget = nil
    pcall(function() RunService:UnbindFromRenderStep(bindingName) end)
    for _, c in ipairs(connections) do c:Disconnect() end
    if fovCircle then pcall(function() fovCircle:Remove() end) end
    env.SimpleEspAim = nil
end
env.SimpleEspAim = cleanup

table.insert(connections, UIS.InputBegan:Connect(function(input, processed)
    if processed or UIS:GetFocusedTextBox() then return end
    if input.KeyCode == Enum.KeyCode.G then config.Aim = not config.Aim; print("[Aim] " .. (config.Aim and "ON" or "OFF")) end
    if input.KeyCode == Enum.KeyCode.End then cleanup() end
end))

-- Scroll to change FOV radius
table.insert(connections, UIS.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseWheel and UIS:IsKeyDown(Enum.KeyCode.LeftAlt) then
        config.Radius = math.clamp(config.Radius + input.Position.Z * 20, 50, 500)
    end
end))

local frameSkip = 0

local function findTarget(camera, cursor)
    local ownChar = me.Character
    local ownHumanoid = ownChar and ownChar:FindFirstChildOfClass("Humanoid")
    if not ownHumanoid or ownHumanoid.Health <= 0 then return nil end
    local best, bestDist = nil, config.Radius
    for _, player in ipairs(Players:GetPlayers()) do
        if player == me then continue end
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local head = character and character:FindFirstChild("Head")
        if enemy(player) and humanoid and humanoid.Health > 0 and head and head:IsA("BasePart") then
            local screen, visible = camera:WorldToViewportPoint(head.Position)
            if visible then
                local dist = (Vector2.new(screen.X, screen.Y) - cursor).Magnitude
                if dist < bestDist then best, bestDist = head, dist end
            end
        end
    end
    return best
end

local function isTargetValid(target)
    if not target or not target.Parent then return false end
    local humanoid = target.Parent:FindFirstChildOfClass("Humanoid")
    return humanoid and humanoid.Health > 0
end

-- Runs AFTER the game's camera script so our CFrame sticks
RunService:BindToRenderStep(bindingName, Enum.RenderPriority.Camera.Value + 1, function()
    if not active then return end
    local camera = workspace.CurrentCamera
    if not camera then return end
    local cursor = UIS:GetMouseLocation()

    if fovCircle then
        fovCircle.Position = cursor
        fovCircle.Radius = config.Radius
        fovCircle.Visible = config.FOVCircle
    end

    local rmb = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) and not UIS:GetFocusedTextBox()

    if rmb and config.Aim then
        -- Sticky lock: keep current target if still alive, otherwise find new one
        if not isTargetValid(lockedTarget) then
            lockedTarget = findTarget(camera, cursor)
        end
        if lockedTarget then
            camera.CFrame = CFrame.lookAt(camera.CFrame.Position, lockedTarget.Position)
        end
    else
        lockedTarget = nil
        -- Update candidate every few frames for next lock
        frameSkip = frameSkip + 1
        if frameSkip >= 10 then frameSkip = 0; currentTarget = findTarget(camera, cursor) end
    end
end)

print("[EspAim] Loaded | G:Aim Alt+Scroll:FOV End:Unload")

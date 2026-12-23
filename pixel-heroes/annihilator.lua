-- Pixel Heroes Dungeon Annihilator v1
-- Rapid-fires Shoot at every visible enemy each frame.
-- Toggle: getgenv().__Annihilator.toggle()
-- Stop:   getgenv().__Annihilator.stop()

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local modules = player.PlayerScripts:WaitForChild("ClientModules", 10)
assert(modules, "ClientModules not found — are you in a Pixel Heroes match?")

local Input = require(modules:WaitForChild("InputController"))
local Renderer = require(modules:WaitForChild("WorldRenderer"))
local Net = require(RS.Shared.Net)
local Config = require(RS.Shared.Config)
local Guns = require(RS.Shared.Guns)

local Shoot = Net.get("Shoot")
local Aim = Net.get("Aim")

local E = getgenv()
if E.__Annihilator then pcall(E.__Annihilator.stop) end

local shotId = math.random(100000, 999999)
local state = {
    active = true,
    enabled = true,
    shotsPerFrame = 30,
    spreadShots = 12,
    burstEvery = 1,
    _frame = 0,
    _kills = 0,
    _shotsFired = 0,
}
E.__Annihilator = state

function state.stop()
    state.active = false
    state.enabled = false
    if state._conn then state._conn:Disconnect(); state._conn = nil end
    if E.__Annihilator == state then E.__Annihilator = nil end
    print("[Annihilator] Stopped")
end

function state.toggle()
    state.enabled = not state.enabled
    print("[Annihilator]", state.enabled and "ON" or "OFF")
end

local function alive()
    return state.active and state.enabled
        and Input.enabled and Input.waveActive
        and player:GetAttribute("Dead") ~= true
end

local function getRootXZ()
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local p = root.Position
    return p.X, p.Z - Renderer.BODY_OFFSET + 0.4
end

local function fireAt(angle, slot)
    shotId = shotId + 1
    Shoot:FireServer(shotId, angle, slot or 1)
    state._shotsFired = state._shotsFired + 1
end

state._conn = RunService.Heartbeat:Connect(function()
    if not alive() then return end

    state._frame = state._frame + 1
    if state._frame % state.burstEvery ~= 0 then return end

    local px, pz = getRootXZ()
    if not px then return end

    local enemies = Renderer.enemySpots()
    if #enemies == 0 then return end

    -- Fire targeted shots at each visible enemy
    local count = math.min(#enemies, state.shotsPerFrame)
    for i = 1, count do
        local spot = enemies[i]
        -- enemySpots returns Vector2(worldX, worldZ)
        local angle = math.atan2(spot.Y - pz, spot.X - px)
        fireAt(angle, 1)
    end

    -- Fire again at the closest enemies for extra damage
    for i = 1, math.min(3, #enemies) do
        local spot = enemies[i]
        local angle = math.atan2(spot.Y - pz, spot.X - px)
        fireAt(angle, 1)
        -- Slight offset shots to cover area
        fireAt(angle + 0.05, 1)
        fireAt(angle - 0.05, 1)
    end

    -- Radial spread to catch enemies entering screen
    for i = 1, state.spreadShots do
        local angle = (i / state.spreadShots) * math.pi * 2
        fireAt(angle, 1)
    end
end)

print("[Annihilator] Loaded — firing", state.shotsPerFrame, "targeted +", state.spreadShots, "spread shots/frame")
print("[Annihilator] Toggle: getgenv().__Annihilator.toggle()  |  Stop: getgenv().__Annihilator.stop()")

-- AEGIS ESP + Aimlock (Chickynoid engine)
-- Home: toggle ESP | RMB hold: aimlock | End: unload
-- Uses GC scanning to find Chickynoid entity positions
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
local drawings = {}

local function cleanup()
    if not active then return end
    active = false
    for _, c in ipairs(connections) do c:Disconnect() end
    for _, d in pairs(drawings) do
        if d.name then pcall(function() d.name:Remove() end) end
        if d.box then pcall(function() d.box:Remove() end) end
        if d.line then pcall(function() d.line:Remove() end) end
    end
    drawings = {}
    E.AegisEspAim = nil
end
E.AegisEspAim = cleanup

local function getPlayerNames()
    local map = {}
    for _, p in ipairs(Players:GetPlayers()) do
        map[p.UserId] = p.Name
    end
    return map
end

local function findEntityTable()
    local gc = getgc(true)
    local playerIds = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= me then playerIds[p.UserId] = true end
    end
    local best, bestCount = nil, 0
    for _, v in ipairs(gc) do
        if type(v) == "table" then
            local count = 0
            for id in pairs(playerIds) do
                local sub = rawget(v, id)
                if type(sub) == "table" and typeof(rawget(sub, "pos")) == "Vector3" then
                    count = count + 1
                end
            end
            if count > bestCount then best, bestCount = v, count end
        end
    end
    return best
end

local entityTable = findEntityTable()
local refreshCounter = 0

local function getOrCreate(id)
    if drawings[id] then return drawings[id] end
    local d = {}
    d.name = Drawing.new("Text")
    d.name.Size = 16
    d.name.Font = 2
    d.name.Center = true
    d.name.Outline = true
    d.name.Color = Color3.fromRGB(255, 255, 255)
    d.name.Visible = false

    d.box = Drawing.new("Square")
    d.box.Thickness = 1.5
    d.box.Color = Color3.fromRGB(255, 0, 0)
    d.box.Filled = false
    d.box.Visible = false

    d.line = Drawing.new("Line")
    d.line.Thickness = 1
    d.line.Color = Color3.fromRGB(0, 255, 0)
    d.line.Visible = false

    drawings[id] = d
    return d
end

table.insert(connections, UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.Home then
        espOn = not espOn
        if not espOn then
            for _, d in pairs(drawings) do
                d.name.Visible = false
                d.box.Visible = false
                d.line.Visible = false
            end
        end
    end
    if input.KeyCode == Enum.KeyCode.End then cleanup() end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aiming = true end
end))

table.insert(connections, UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aiming = false end
end))

table.insert(connections, RunService.Heartbeat:Connect(function()
    if not active then return end
    Camera = workspace.CurrentCamera
    refreshCounter = refreshCounter + 1
    if refreshCounter % 600 == 0 then entityTable = findEntityTable() end
    if not entityTable then return end

    local camPos = Camera.CFrame.Position
    local screenCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local bottomCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
    local closestHead, closestDist = nil, math.huge
    local nameMap = getPlayerNames()
    local activeIds = {}

    for id, sub in pairs(entityTable) do
        if type(sub) == "table" and typeof(rawget(sub, "pos")) == "Vector3" then
            local pos = sub.pos
            local numId = tonumber(id) or id
            if numId ~= me.UserId and pos.X > -19000 and (pos - camPos).Magnitude < 400 then
                activeIds[id] = true
                local headPos = pos + Vector3.new(0, 1.6, 0)
                local feetPos = pos - Vector3.new(0, 2, 0)
                local headScreen, headOnScreen = Camera:WorldToViewportPoint(headPos)
                local feetScreen = Camera:WorldToViewportPoint(feetPos)
                local d = getOrCreate(id)

                if headOnScreen and espOn then
                    local height = math.abs(feetScreen.Y - headScreen.Y)
                    local width = height * 0.6
                    if height < 5 then
                        d.box.Visible = false
                        d.name.Visible = false
                        d.line.Visible = false
                    else
                        d.box.Size = Vector2.new(width, height)
                        d.box.Position = Vector2.new(headScreen.X - width/2, headScreen.Y)
                        d.box.Visible = true

                        d.name.Position = Vector2.new(headScreen.X, headScreen.Y - 18)
                        d.name.Text = nameMap[numId] or "Bot"
                        d.name.Visible = true

                        d.line.From = bottomCenter
                        d.line.To = Vector2.new(feetScreen.X, feetScreen.Y)
                        d.line.Visible = true
                    end
                else
                    d.name.Visible = false
                    d.box.Visible = false
                    d.line.Visible = false
                end

                if headOnScreen then
                    local dist = (Vector2.new(headScreen.X, headScreen.Y) - screenCenter).Magnitude
                    if dist < closestDist then
                        closestHead = headPos
                        closestDist = dist
                    end
                end
            end
        end
    end

    for id, d in pairs(drawings) do
        if not activeIds[id] then
            d.name.Visible = false
            d.box.Visible = false
            d.line.Visible = false
        end
    end

    if aiming and closestHead then
        Camera.CFrame = CFrame.new(Camera.CFrame.Position, closestHead)
    end
end))

print("[AEGIS ESP+Aim] Chickynoid | Home: ESP | RMB: aimlock | End: unload")

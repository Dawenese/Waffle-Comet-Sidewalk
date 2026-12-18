-- Animemon Auto Battle v8.2.18
-- Home shows/hides the panel. F8 starts/stops. Always starts stopped.
local function score(m, factor)
  if not m or m.cat=="sta" or not tonumber(m.power) or tonumber(m.power)<=0 then return nil end
  local acc=tonumber(m.acc) or 100
  if m.sureHit or acc==0 then acc=1 elseif acc>1 then acc=acc/100 end
  return tonumber(m.power)*math.min(1,math.max(0,acc))*(factor or 1)
end

local function bestAttack(options, moves)
  local best, value=nil,0
  for _,o in ipairs(options) do
    local s=score(moves[o.id],o.factor)
    if o.ready and s and s>value then best,value=o,s end
  end
  return best,value
end

local function learnScore(m)
  local value=score(m)
  if value then return value*math.max(1,tonumber(m.hits) or 1) end
end
local function replacement(ids, moves, keep)
  local offer=ids[5]
  local new=learnScore(moves[offer])
  if not new then return nil,"Review status or unknown offer" end
  local worst, low
  for i=1,4 do
    local id=ids[i]
    if not id or not moves[id] then return nil,"Unreadable slot "..i end
    if id==offer then return nil,"Duplicate offer" end
    local m=moves[id]
    local s=learnScore(m)
    local covered=m.type==nil or m.type==moves[offer].type
    for j=1,4 do
      if j~=i and moves[ids[j]] and moves[ids[j]].type==m.type and score(moves[ids[j]]) then covered=true end
    end
    if s and not keep[id] and covered and (not low or s<low) then worst,low=i,s end
  end
  if not worst or new<=low then return nil,"No upgrade respecting protected moves and coverage" end
  return worst,("Slot %d: %s (%.1f) -> %s (%.1f)"):format(worst,ids[worst],low,offer,new)
end

if _G.__AnimemonAutoBattle then _G.__AnimemonAutoBattle:Destroy() _G.__AnimemonAutoBattle=nil end

local Players=game:GetService("Players")
local UIS=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local VIM=game:GetService("VirtualInputManager")
local GuiService=game:GetService("GuiService")
local LP=Players.LocalPlayer
local PlayerGui=LP:WaitForChild("PlayerGui")
local Data=require(game.ReplicatedStorage.AventuraAnime.Data)
local Moves=Data.Moves
local function getCanvas() local g=PlayerGui:FindFirstChild("AventuraAnime"); return g and g:FindFirstChild("Canvas") end

---------------- GUI ----------------
local prefs=_G.AnimemonPreferences or {keep={},assist=true}

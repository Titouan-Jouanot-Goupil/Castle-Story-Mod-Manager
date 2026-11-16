-- Corruptron Loot - client side (visuals only).
-- v0.12: EXPERIMENTS to find a way to draw the loot range circle.
-- Load time stays minimal (rawget of Hooks / hk_ globals only): anything
-- risky runs from hooks, one risky engine call per tick, because an engine
-- (C#) error is not caught by pcall and aborts the rest of that call.
--
-- v0.11 result: this file loads fine, but hk_Update does not exist yet at
-- load time, so nothing ran. Now: look hooks up again once the level is
-- loaded, and also advance the steps on each enemy kill (if kills reach
-- the client).
local VERSION = "0.12"
local TAG = "[corruptronloot " .. VERSION .. " client] "
local RADIUS = 30 -- experiment only; the real feature will use MAX_DISTANCE

local function warn(msg) print(TAG .. msg) end
local function G(name) return rawget(_G, name) end
local function isnil(x) return rawequal(x, nil) end

warn("loaded")

local circle, beacons, center = nil, {}, nil
local placementLogs, lastSig = 0, nil

local function ringPos(i)
  local a = (i - 1) * math.pi / 4
  local V = G("Vector3")
  return V.New(center.x + RADIUS * math.cos(a), center.y, center.z + RADIUS * math.sin(a))
end

-- Ordered steps; `at` = frames after level load when driven by hk_Update.
-- When driven by kills, each kill runs the next step. Each step logs BEFORE
-- its engine call so a failure shows exactly which call threw.
local STEPS = {
  { at = 600, run = function()
      local cam = G("MainCamera")
      pcall(function() center = cam.targetLocation end)
      warn("EXP center (camera target) = " .. tostring(center))
    end },
  { at = 610, run = function()
      warn("EXP trying fy_CircleZone:New(nil, center)")
      circle = G("fy_CircleZone"):New(nil, center)
      warn("EXP circle created: " .. tostring(circle))
    end },
  { at = 620, run = function()
      warn("EXP trying circle:SetRadius(" .. RADIUS .. ")")
      circle:SetRadius(RADIUS)
      warn("EXP SetRadius ok")
    end },
  { at = 630, run = function()
      warn("EXP trying circle:Appear() -> look for a circle now")
      circle:Appear()
      warn("EXP Appear ok")
    end },
  { at = 4200, run = function()
      warn("EXP trying circle:Destroy()")
      if not isnil(circle) then circle:Destroy() end
      circle = nil
      warn("EXP circle destroyed")
    end },
}
for i = 1, 8 do
  STEPS[#STEPS + 1] = { at = 4200 + i * 10, run = function()
    local pos = ringPos(i)
    warn("EXP trying fy_FlagBeacon:New(nil, " .. tostring(pos) .. ") [" .. i .. "/8]")
    beacons[#beacons + 1] = G("fy_FlagBeacon"):New(nil, pos)
    warn("EXP beacon " .. i .. " ok" .. (i == 8 and " -> look for a ring of beacons now" or ""))
  end }
end
STEPS[#STEPS + 1] = { at = 7800, run = function()
  warn("EXP removing beacons")
  for _, b in ipairs(beacons) do pcall(function() b:Destroy() end) end
  beacons = {}
  warn("EXP experiments done")
end }

local nextStep = 1
local function runNextStep(driver)
  local s = STEPS[nextStep]
  if s == nil then return end
  nextStep = nextStep + 1
  local ok, err = pcall(s.run)
  if not ok then warn("EXP step " .. (nextStep - 1) .. " (" .. driver .. ") failed: " .. tostring(err)) end
end

-- Placement watch: is a stockpile being placed? (logged when it changes)
local function placementWatch()
  if placementLogs >= 200 then return end
  local P = G("Project")
  local parts = {}
  for _, name in ipairs({ "fy_StockpileBlueprint", "fy_Stockpile" }) do
    local fy = G(name)
    local total, placing, where = 0, 0, nil
    if not isnil(fy) then
      local ok, list = pcall(function() return fy:GetAll() end)
      if ok and not isnil(list) then
        for _, item in ipairs(list) do
          total = total + 1
          local okB, b = pcall(function() return P.IsBeingPlaced(item) end)
          if okB and b then
            placing = placing + 1
            if isnil(where) then pcall(function() where = item.position end) end
          end
        end
      end
    end
    parts[#parts + 1] = name .. "=" .. total .. "(placing " .. placing
      .. (isnil(where) and "" or (" at " .. tostring(where))) .. ")"
  end
  local sig = table.concat(parts, " | ")
  if sig ~= lastSig then
    lastSig = sig
    placementLogs = placementLogs + 1
    warn("EXP watch: " .. sig)
  end
end

local frame = 0
local function onUpdate()
  frame = frame + 1
  local s = STEPS[nextStep]
  if s ~= nil and frame >= s.at then runNextStep("frame " .. frame) end
  if frame % 30 == 0 then pcall(placementWatch) end
end

local started = false
local function onLevel(name)
  if started then return end
  started = true
  -- 1. which hooks exist now? (names only, values not read)
  local hooks = {}
  pcall(function()
    for k in pairs(_G) do
      local s = tostring(k)
      if string.sub(s, 1, 3) == "hk_" then hooks[#hooks + 1] = s end
    end
  end)
  table.sort(hooks)
  warn("EXP " .. name .. ": client hk_ globals: " .. table.concat(hooks, ", "))
  local env = {}
  for _, n in ipairs({ "hk_Update", "Picking", "UIGame", "MainCamera", "fy_CircleZone",
                       "fy_FlagBeacon", "Project", "Vector3" }) do
    env[#env + 1] = n .. "=" .. type(G(n))
  end
  warn("EXP env: " .. table.concat(env, ", "))
  -- 2. frame driver, if hk_Update exists now
  local upd = G("hk_Update")
  if not isnil(upd) then
    G("Hooks").Connect(upd, onUpdate)
    warn("EXP frame driver on: circle in ~10 s, beacons in ~70 s")
  else
    warn("EXP hk_Update still missing")
  end
  -- 3. kill driver (only does something if kills reach the client)
  local fyC = G("fy_Corruptron")
  local okH, hook = pcall(function() return fyC.hk_OnKilled end)
  if okH and not isnil(hook) then
    G("Hooks").Connect(hook, function()
      warn("EXP kill seen on client")
      if isnil(upd) then runNextStep("kill") end
    end)
    warn("EXP kill driver connected")
  end
end

local Hooks = G("Hooks")
if isnil(Hooks) then
  warn("Hooks missing: client experiments off")
else
  for _, name in ipairs({ "hk_OnLevelLoaded", "hk_OnLevelReady" }) do
    local h = G(name)
    if not isnil(h) then
      Hooks.Connect(h, function()
        local ok, err = pcall(onLevel, name)
        if not ok then warn("EXP setup failed: " .. tostring(err)) end
      end)
    end
  end
end
warn("init done")

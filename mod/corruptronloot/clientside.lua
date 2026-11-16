-- Corruptron Loot - client side (visuals only).
-- v0.11: EXPERIMENTS to find a way to draw the loot range circle.
-- Load time stays minimal (rawget of Hooks / hk_ globals only): anything
-- risky runs from hooks, one risky engine call per tick, because an engine
-- (C#) error is not caught by pcall and aborts the rest of that call.
local VERSION = "0.11"
local TAG = "[corruptronloot " .. VERSION .. " client] "
local RADIUS = 30 -- experiment only; the real feature will use MAX_DISTANCE

local function warn(msg) print(TAG .. msg) end
local function G(name) return rawget(_G, name) end
local function isnil(x) return rawequal(x, nil) end

warn("loaded")

local frame, started = 0, false
local circle, beacons, center = nil, {}, nil
local placementLogs, lastSig = 0, nil

-- One risky step per frame number. Each step logs BEFORE the engine call, so
-- if the game throws, the log shows exactly which call failed.
local STEPS = {}
STEPS[600] = function() -- ~10 s after the level is ready
  local env = {}
  for _, n in ipairs({ "hk_Update", "hk_SlowUpdate", "Picking", "UIGame", "MainCamera",
                       "fy_CircleZone", "fy_FlagBeacon", "fy_Marker", "Project" }) do
    env[#env + 1] = n .. "=" .. type(G(n))
  end
  warn("EXP env: " .. table.concat(env, ", "))
  local cam = G("MainCamera")
  pcall(function() center = cam.targetLocation end)
  warn("EXP center (camera target) = " .. tostring(center))
end
STEPS[610] = function()
  warn("EXP trying fy_CircleZone:New(nil, center)")
  circle = G("fy_CircleZone"):New(nil, center)
  warn("EXP circle created: " .. tostring(circle))
end
STEPS[620] = function()
  warn("EXP trying circle:SetRadius(" .. RADIUS .. ")")
  circle:SetRadius(RADIUS)
  warn("EXP SetRadius ok")
end
STEPS[630] = function()
  warn("EXP trying circle:Appear()  -> look for a circle now (60 s)")
  circle:Appear()
  warn("EXP Appear ok")
end
STEPS[4200] = function() -- ~60 s later
  warn("EXP trying circle:Destroy()")
  if not isnil(circle) then circle:Destroy() end
  circle = nil
  warn("EXP circle destroyed; beacon ring next")
end
for i = 1, 8 do
  STEPS[4200 + i * 10] = function()
    local a = (i - 1) * math.pi / 4
    local p = center
    local okP, pos = pcall(function()
      local V = G("Vector3")
      return V.New(p.x + RADIUS * math.cos(a), p.y, p.z + RADIUS * math.sin(a))
    end)
    warn("EXP trying fy_FlagBeacon:New(nil, " .. tostring(pos) .. ") [" .. i .. "/8]")
    if okP then beacons[#beacons + 1] = G("fy_FlagBeacon"):New(nil, pos) end
    warn("EXP beacon " .. i .. " ok")
  end
end
STEPS[4300] = function() warn("EXP beacon ring placed -> look around the camera target (60 s)") end
STEPS[7800] = function()
  warn("EXP removing beacons")
  for _, b in ipairs(beacons) do pcall(function() b:Destroy() end) end
  beacons = {}
  warn("EXP experiments done")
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
  local Pk = G("Picking")
  if not isnil(Pk) then
    local okC, r = pcall(function() return Pk.IsCommandMode() end)
    parts[#parts + 1] = "Picking.IsCommandMode=" .. (okC and tostring(r) or "err")
  end
  local sig = table.concat(parts, " | ")
  if sig ~= lastSig then
    lastSig = sig
    placementLogs = placementLogs + 1
    warn("EXP watch: " .. sig)
  end
end

local function onUpdate()
  if not started then return end
  frame = frame + 1
  local step = STEPS[frame]
  if step then
    local ok, err = pcall(step)
    if not ok then warn("EXP step " .. frame .. " failed: " .. tostring(err)) end
  end
  if frame % 30 == 0 then pcall(placementWatch) end
end

local Hooks = G("Hooks")
if isnil(Hooks) then
  warn("Hooks missing: client experiments off")
else
  local upd = G("hk_Update")
  if isnil(upd) then
    warn("EXP hk_Update missing on client: experiments off")
  else
    Hooks.Connect(upd, onUpdate)
  end
  for _, name in ipairs({ "hk_OnLevelLoaded", "hk_OnLevelReady" }) do
    local h = G(name)
    if not isnil(h) then
      Hooks.Connect(h, function()
        if not started then started = true warn("EXP " .. name .. ": experiments start in ~10 s") end
      end)
    end
  end
end
warn("init done")

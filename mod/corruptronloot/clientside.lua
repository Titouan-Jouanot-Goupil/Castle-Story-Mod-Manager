-- Corruptron Loot - client side (visuals only).
-- v0.14: EXPERIMENTS to find a way to draw the loot range circle.
--
-- What we know (v0.10-v0.12):
--  * creating a circle on the SERVER throws in the engine (networking)
--  * the client has NO per-frame hook (no hk_Update / hk_SlowUpdate), only
--    events; enemy kills DO reach the client (fy_Corruptron.hk_OnKilled)
--  * fy_CircleZone:New / fy_FlagBeacon:New refuse a nil faction
-- So now: one step per enemy kill, using the killer's faction, centred on
-- the kill spot; plus a log of the events fired while placing stockpiles.
--
-- Load time stays minimal; one risky engine call per step, with a log line
-- before it (an engine error is not caught by pcall).
local VERSION = "0.14"
local TAG = "[corruptronloot " .. VERSION .. " client] "
local RADIUS = 30 -- experiment only; the real feature will use MAX_DISTANCE

local function warn(msg) print(TAG .. msg) end
local function G(name) return rawget(_G, name) end
local function isnil(x) return rawequal(x, nil) end

warn("loaded")

local circle, beacons = nil, {}
local center, faction = nil, nil

local function ringPos(i)
  local a = (i - 1) * math.pi / 4
  return G("Vector3").New(center.x + RADIUS * math.cos(a), center.y, center.z + RADIUS * math.sin(a))
end

-- Several concentric test circles: the radius unit is unknown (RTTT uses
-- SetRadius(1.0)), so one of these sizes should be visible.
local SIZES = { 0.5, 1, 3, 10, 30 }
local circles = {}

-- One step per kill. Each step receives (ld, attacker) of the current kill.
local STEPS = {
  function(ld, attacker)
    pcall(function() center = ld.position end)
    pcall(function() faction = attacker.faction end)
    if isnil(faction) then -- fallback: owner of any stockpile
      pcall(function() faction = G("fy_Stockpile"):GetAll()[1].faction end)
    end
    warn("EXP center = " .. tostring(center) .. ", faction = " .. tostring(faction))
    for i, r in ipairs(SIZES) do
      warn("EXP trying fy_CircleZone:New(faction, center) for size " .. r)
      circles[i] = G("fy_CircleZone"):New(faction, center)
      warn("EXP circle " .. i .. " created: " .. tostring(circles[i]))
    end
    warn("EXP all circles created -> maybe visible already?")
  end,
  function()
    for i, r in ipairs(SIZES) do
      warn("EXP trying circle " .. i .. ":SetRadius(" .. r .. ")")
      circles[i]:SetRadius(r)
    end
    warn("EXP SetRadius ok for all sizes " .. table.concat(SIZES, ", "))
  end,
  function()
    for i, r in ipairs(SIZES) do
      warn("EXP trying circle " .. i .. " (size " .. r .. "):Appear()")
      circles[i]:Appear()
    end
    warn("EXP Appear ok -> LOOK for circles (sizes " .. table.concat(SIZES, ", ") .. ") around the first kill spot")
  end,
  function() warn("EXP circles should still be visible (kill 4)") end,
  function() warn("EXP circles should still be visible (kill 5)") end,
  function() warn("EXP circles should still be visible (kill 6)") end,
  function() warn("EXP circles should still be visible (kill 7)") end,
  function()
    warn("EXP removing circles")
    for _, c in ipairs(circles) do pcall(function() c:Destroy() end) end
    circles = {}
    warn("EXP circles destroyed; next kills place a beacon ring around THIS kill spot")
  end,
}
for i = 1, 8 do
  STEPS[#STEPS + 1] = function(ld)
    if i == 1 then pcall(function() center = ld.position end) end
    local pos = ringPos(i)
    warn("EXP trying fy_FlagBeacon:New(faction, " .. tostring(pos) .. ") [" .. i .. "/8]")
    beacons[#beacons + 1] = G("fy_FlagBeacon"):New(faction, pos)
    warn("EXP beacon " .. i .. " ok" .. (i == 8 and " -> LOOK for a ring of beacons" or ""))
  end
end
STEPS[#STEPS + 1] = function() warn("EXP beacons should be visible (1 more kill removes them)") end
STEPS[#STEPS + 1] = function()
  warn("EXP removing beacons")
  for _, b in ipairs(beacons) do pcall(function() b:Destroy() end) end
  beacons = {}
  warn("EXP experiments done")
end

local nextStep = 1
local function onKill(ld, attacker)
  local s = STEPS[nextStep]
  if s == nil then return end
  local n = nextStep
  nextStep = nextStep + 1
  local ok, err = pcall(s, ld, attacker)
  if not ok then warn("EXP step " .. n .. " failed: " .. tostring(err)) end
end

-- Placement events: which hooks fire while placing a stockpile?
local eventLogs = {} -- per-label cap, so a chatty hook can't hide the others
local function describe(obj)
  local parts = { tostring(obj) }
  pcall(function() parts[#parts + 1] = "pos " .. tostring(obj.position) end)
  pcall(function() parts[#parts + 1] = "beingPlaced " .. tostring(G("Project").IsBeingPlaced(obj)) end)
  return table.concat(parts, ", ")
end
local function watchEvent(label, hook)
  if isnil(hook) then warn("EXP no hook for " .. label) return end
  G("Hooks").Connect(hook, function(a, b)
    local n = (eventLogs[label] or 0) + 1
    if n > 25 then return end
    eventLogs[label] = n
    local ok, d = pcall(describe, a)
    warn("EXP event " .. label .. ": " .. (ok and d or tostring(a)) .. (isnil(b) and "" or (" | arg2 " .. tostring(b))))
  end)
end

local started = false
local function onLevel(name)
  if started then return end
  started = true
  local Hooks = G("Hooks")
  local fyC = G("fy_Corruptron")
  local okH, hook = pcall(function() return fyC.hk_OnKilled end)
  if okH and not isnil(hook) then
    Hooks.Connect(hook, onKill)
    warn("EXP " .. name .. ": kill-driven steps ready (watch your FIRST kill spot)")
  end
  for _, fyName in ipairs({ "fy_StockpileBlueprint", "fy_Stockpile" }) do
    local fy = G(fyName)
    if not isnil(fy) then
      for _, h in ipairs({ "hk_OnNew", "hk_OnTypeDestroy" }) do
        local okE, e = pcall(function() return fy[h] end)
        if okE then watchEvent(fyName .. "." .. h, e) end
      end
    end
  end
  local P = G("Project")
  for _, h in ipairs({ "hk_OnProjectStarted", "hk_OnProjectSelected", "hk_OnProjectUnselected",
                       "hk_OnProjectDeleted" }) do
    local okE, e = pcall(function() return P[h] end)
    if okE then watchEvent("Project." .. h, e) end
  end
  watchEvent("hk_OnFactoryInstantiated", G("hk_OnFactoryInstantiated"))
  warn("EXP placement event log on")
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

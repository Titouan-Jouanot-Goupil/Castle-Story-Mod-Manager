-- Corruptron Loot: every defeated enemy (Corruptron, Minitron, Biftron,
-- Magitron...) gives a little iron and brimstone, on top of the vanilla stones.
-- Turn on/off with the .bat files in the project folder (see README.md).
--
-- How the loot is delivered: Lua cannot spawn loose items or ore blocks
-- (checked in v0.5-v0.7), but stockpiles have FillWithRessource(name), the
-- call the game's Creative sidebar uses. So the loot goes into the nearest
-- EMPTY stockpile tile of the killer's faction. One tile = one "fill".
local VERSION = "0.8"

------------------------------------------------------------------
-- Settings: stockpile tiles filled per defeated enemy (random in [min, max])
------------------------------------------------------------------
local IRON_MIN, IRON_MAX = 0, 1
local BRIM_MIN, BRIM_MAX = 0, 1
local MAX_DISTANCE = 200 -- ignore stockpiles farther than this from the kill
local DEBUG = true       -- log lines in Castle Story_Data\output_log.txt
------------------------------------------------------------------

-- Resource names as used by the Creative sidebar's fill buttons
local RES_NAME = { iron = "RawIron", brimstone = "OrangeCrystal" }

local TAG = "[corruptronloot " .. VERSION .. "] "
print(TAG .. "loaded")

local function log(msg) if DEBUG then print(TAG .. msg) end end

-- Read a global without the engine's "undefined global" handler.
local function G(name) return rawget(_G, name) end

-- `x == nil` can throw on game objects (Vector3.__eq), so test with rawequal.
local function isnil(x) return rawequal(x, nil) end

local function roll(lo, hi)
  if hi <= lo then return lo end
  -- Random.RangeInt is max-exclusive (see halloween2016 mod)
  local R = G("Random")
  if not isnil(R) then
    local ok, n = pcall(function() return R.RangeInt(lo, hi + 1) end)
    if ok and n then return n end
  end
  return math.random(lo, hi)
end

-- Vector3/Faction __eq throws on mismatched types, so compare safely.
local function same(a, b)
  if isnil(a) or isnil(b) then return false end
  if rawequal(a, b) then return true end
  local ok, r = pcall(function() return a == b end)
  if ok then return r end
  return tostring(a) == tostring(b)
end

local function dist2(a, b)
  local ok, d = pcall(function()
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return dx * dx + dy * dy + dz * dz
  end)
  if ok then return d end
  return math.huge
end

local function isEmptyTile(sp)
  local ok, r = pcall(function() return sp:GetContainedResource() end)
  if not ok then return false end
  local name = tostring(r)
  return isnil(r) or name == "None" or name == "Empty"
end

-- Empty stockpile tiles of `faction` (any faction if nil), nearest first.
local function emptyTilesNear(pos, faction)
  local fyS = G("fy_Stockpile")
  local ok, list = pcall(function() return fyS:GetAll() end)
  if not ok or isnil(list) then return {} end
  local tiles = {}
  for _, sp in ipairs(list) do
    local okF, spFaction = pcall(function() return sp.faction end)
    if (isnil(faction) or (okF and same(spFaction, faction))) and isEmptyTile(sp) then
      local okP, spPos = pcall(function() return sp.position end)
      local d = (okP and not isnil(pos)) and dist2(spPos, pos) or 0
      if d <= MAX_DISTANCE * MAX_DISTANCE then tiles[#tiles + 1] = { sp = sp, d = d } end
    end
  end
  table.sort(tiles, function(a, b) return a.d < b.d end)
  return tiles
end

local fillWarned = false
local function fillTile(sp, resName)
  local ok, err = pcall(function() sp:FillWithRessource(resName) end)
  if ok then return true end
  -- fall back to the Resource enum value in case strings are refused
  local R = G("Resource")
  if not isnil(R) then
    local ok2 = pcall(function() sp:FillWithRessource(R[resName]) end)
    if ok2 then return true end
  end
  if not fillWarned then fillWarned = true log("FillWithRessource failed: " .. tostring(err)) end
  return false
end

local function giveLoot(pos, faction)
  local wanted = {}
  for _ = 1, roll(IRON_MIN, IRON_MAX) do wanted[#wanted + 1] = "iron" end
  for _ = 1, roll(BRIM_MIN, BRIM_MAX) do wanted[#wanted + 1] = "brimstone" end
  if #wanted == 0 then log("no loot this time") return end

  local tiles = emptyTilesNear(pos, faction)
  local given = {}
  for i, kind in ipairs(wanted) do
    local t = tiles[i]
    if isnil(t) then
      log("no empty stockpile tile left for " .. kind .. " (build more stockpiles)")
    elseif fillTile(t.sp, RES_NAME[kind]) then
      given[#given + 1] = kind
    end
  end
  if #given > 0 then log("loot added to stockpile: " .. table.concat(given, ", ")) end
end

local function enemyKind(ld)
  local okOcc, occ = pcall(function() return ld:GetOccupation() end)
  if not okOcc then return "unknown" end
  return tostring(occ)
end

-- fy_Corruptron.hk_OnKilled fires once for every corrupted unit type.
local function onEnemyKilled(ld, attacker)
  local okPos, pos = pcall(function() return ld.position end)
  if not okPos then pos = nil end
  local faction = nil
  if not isnil(attacker) then pcall(function() faction = attacker.faction end) end
  log("enemy killed: " .. enemyKind(ld) .. " at " .. tostring(pos)
    .. ((not isnil(faction)) and "" or " (no attacker: any faction's stockpile)"))
  giveLoot(pos, faction)
end

-- Hook enemy deaths only once the level is loaded (the type does not exist
-- yet when mods load). Never pass nil to Hooks.Connect.
local connected = false
local function connectKillHook(when)
  if connected then return end
  local fyC = G("fy_Corruptron")
  if isnil(fyC) then log(when .. ": fy_Corruptron not defined yet") return end
  local okHook, hook = pcall(function() return fyC.hk_OnKilled end)
  if not okHook or isnil(hook) then log(when .. ": fy_Corruptron.hk_OnKilled not available") return end
  G("Hooks").Connect(hook, function(ld, attacker)
    local ok, err = pcall(onEnemyKilled, ld, attacker)
    if not ok then print(TAG .. "error: " .. tostring(err)) end
  end)
  connected = true
  log(when .. ": kill hook connected")
end

local Hooks = G("Hooks")
if not isnil(Hooks) then
  for _, name in ipairs({ "hk_OnLevelLoaded", "hk_OnLevelReady" }) do
    local hook = G(name)
    if not isnil(hook) then Hooks.Connect(hook, function() connectKillHook(name) end) end
  end
else
  log("Hooks missing: mod inactive")
end
log("init done")

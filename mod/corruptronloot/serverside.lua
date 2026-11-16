-- Corruptron Loot: every defeated enemy (Corruptron, Minitron, Biftron,
-- Magitron...) gives a little iron and brimstone, on top of the vanilla stones.
-- Turn on/off with the .bat files in the project folder (see README.md).
--
-- How the loot is delivered: Lua cannot spawn loose items or ore blocks
-- (checked in v0.5-v0.7), but stockpiles have FillWithRessource(name), the
-- call the game's Creative sidebar uses. So the loot goes into the nearest
-- EMPTY stockpile tile near the kill. One tile = one "fill".
local VERSION = "0.10"

------------------------------------------------------------------
-- Settings. Players edit settings.lua in the project folder, NOT this file:
-- "Enable mod.bat" pastes it into the line below. These are the defaults
-- used for anything missing or broken in settings.lua.
------------------------------------------------------------------
local S = {
  IRON_CHANCE = 15,
  BRIMSTONE_CHANCE = 10,
  ENEMY_MULTIPLIER = { Minitron = 50, Corruptron = 100, Biftron = 200, Magitron = 200 },
  MAX_DISTANCE = 30,
  KILLER_FACTION_ONLY = true,
  DEBUG = true,
}
local SETTINGS_SOURCE = nil --@@SETTINGS@@
------------------------------------------------------------------

-- Resource names as used by the Creative sidebar's fill buttons
local RES_NAME = { iron = "RawIron", brimstone = "OrangeCrystal" }

local TAG = "[corruptronloot " .. VERSION .. "] "
print(TAG .. "loaded")

local function log(msg) if S.DEBUG then print(TAG .. msg) end end
local function warn(msg) print(TAG .. msg) end -- always printed

-- Read a global without the engine's "undefined global" handler.
local function G(name) return rawget(_G, name) end

-- `x == nil` can throw on game objects (Vector3.__eq), so test with rawequal.
local function isnil(x) return rawequal(x, nil) end

-- Apply settings.lua over the defaults. Any error -> keep the defaults and
-- say why in the log; a player's typo must never break the game.
local function loadSettings()
  if SETTINGS_SOURCE == nil then warn("no settings.lua baked in, using defaults") return end
  local loadFn = G("load")
  if isnil(loadFn) then warn("load() unavailable, using default settings") return end
  local chunk, err = loadFn(SETTINGS_SOURCE, "settings.lua")
  if not chunk then warn("settings.lua has an error, using defaults: " .. tostring(err)) return end
  local ok, t = pcall(chunk)
  if not ok or type(t) ~= "table" then
    warn("settings.lua did not return a table, using defaults: " .. tostring(t))
    return
  end
  for k, v in pairs(t) do
    if S[k] == nil then
      warn("settings.lua: unknown setting '" .. tostring(k) .. "' ignored")
    elseif type(v) ~= type(S[k]) then
      warn("settings.lua: " .. tostring(k) .. " should be a " .. type(S[k]) .. ", default kept")
    else
      S[k] = v
    end
  end
  local mult = {}
  for k, v in pairs(S.ENEMY_MULTIPLIER) do mult[#mult + 1] = tostring(k) .. "=" .. tostring(v) end
  table.sort(mult)
  warn("settings: iron " .. tostring(S.IRON_CHANCE) .. "%, brimstone " .. tostring(S.BRIMSTONE_CHANCE)
    .. "%, multipliers {" .. table.concat(mult, ", ") .. "}, max distance " .. tostring(S.MAX_DISTANCE)
    .. ", killer faction only " .. tostring(S.KILLER_FACTION_ONLY))
end

-- true with probability `percent` (0-100; above 100 = always).
local function chance(percent)
  if percent <= 0 then return false end
  if percent >= 100 then return true end
  local R = G("Random")
  if not isnil(R) then
    -- Random.RangeInt is max-exclusive (see halloween2016 mod): 0..99
    local ok, n = pcall(function() return R.RangeInt(0, 100) end)
    if ok and type(n) == "number" then return n < percent end
  end
  return math.random(0, 99) < percent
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

-- Empty stockpile tiles of `faction` (any faction if nil) within
-- MAX_DISTANCE of `pos`, nearest first. Unknown position -> none.
local function emptyTilesNear(pos, faction)
  if isnil(pos) then return {} end
  local maxD2 = S.MAX_DISTANCE * S.MAX_DISTANCE
  local fyS = G("fy_Stockpile")
  local ok, list = pcall(function() return fyS:GetAll() end)
  if not ok or isnil(list) then return {} end
  local tiles = {}
  for _, sp in ipairs(list) do
    local okF, spFaction = pcall(function() return sp.faction end)
    if (isnil(faction) or (okF and same(spFaction, faction))) and isEmptyTile(sp) then
      local okP, spPos = pcall(function() return sp.position end)
      local d = okP and dist2(spPos, pos) or math.huge
      if d <= maxD2 then tiles[#tiles + 1] = { sp = sp, d = d } end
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

local function giveLoot(kind, pos, faction)
  local mult = S.ENEMY_MULTIPLIER[kind]
  if type(mult) ~= "number" then mult = 100 end
  local wanted = {}
  if chance(S.IRON_CHANCE * mult / 100) then wanted[#wanted + 1] = "iron" end
  if chance(S.BRIMSTONE_CHANCE * mult / 100) then wanted[#wanted + 1] = "brimstone" end
  if #wanted == 0 then log("  no loot this time") return end

  local tiles = emptyTilesNear(pos, faction)
  if #tiles == 0 then
    log("  rolled " .. table.concat(wanted, " + ") .. " but no empty stockpile tile within "
      .. tostring(S.MAX_DISTANCE) .. " blocks: no loot")
    return
  end
  local given = {}
  for i, res in ipairs(wanted) do
    local t = tiles[i]
    if isnil(t) then
      log("  only " .. tostring(#tiles) .. " empty tile(s) nearby: " .. res .. " lost")
    elseif fillTile(t.sp, RES_NAME[res]) then
      given[#given + 1] = res .. " (" .. tostring(math.floor(math.sqrt(t.d) + 0.5)) .. " blocks away)"
    end
  end
  if #given > 0 then log("  loot added to stockpile: " .. table.concat(given, ", ")) end
end

local function enemyKind(ld)
  local okOcc, occ = pcall(function() return ld:GetOccupation() end)
  if not okOcc then return "unknown" end
  return tostring(occ)
end

------------------------------------------------------------------
-- EXPERIMENTS (v0.10, temporary) for the "show loot range while placing a
-- stockpile" feature. Lines start with "EXP".
--  A. circle test: first kill spawns a fy_CircleZone of radius MAX_DISTANCE
--     at the kill spot; the next kill removes it.
--  B. placement watch: on hk_SlowUpdate, log stockpile blueprints / "being
--     placed" state / Picking modes whenever they change.
------------------------------------------------------------------
local EXPERIMENTS = true
local testCircle = nil
local circleTests = 0

local function circleTest(pos, attacker)
  circleTests = circleTests + 1
  if circleTests == 1 then
    local fyZ = G("fy_CircleZone")
    if isnil(fyZ) then warn("EXP circle: fy_CircleZone missing") return end
    local faction = nil
    if not isnil(attacker) then pcall(function() faction = attacker.faction end) end
    local ok, z = pcall(function() return fyZ:New(faction, pos) end)
    warn("EXP circle: New ok=" .. tostring(ok) .. " -> " .. tostring(z))
    if not ok or isnil(z) then return end
    testCircle = z
    local okR, eR = pcall(function() z:SetRadius(S.MAX_DISTANCE) end)
    local okA, eA = pcall(function() z:Appear() end)
    warn("EXP circle: SetRadius(" .. tostring(S.MAX_DISTANCE) .. ") ok=" .. tostring(okR) .. " " .. tostring(eR or "")
      .. " | Appear ok=" .. tostring(okA) .. " " .. tostring(eA or "") .. " | at " .. tostring(pos))
  elseif circleTests == 2 and not isnil(testCircle) then
    local ok, e = pcall(function() testCircle:Destroy() end)
    warn("EXP circle: Destroy ok=" .. tostring(ok) .. " " .. tostring(e or ""))
    testCircle = nil
  end
end

local PICKING_FUNCS = { "IsCommandMode", "IsBuildMode", "IsBuildingMode", "IsConstructionMode",
  "IsPlacingMode", "IsPlacementMode", "IsPlacing", "IsBlueprintMode", "IsStockpileMode",
  "IsSelectionMode", "GetMode", "GetCurrentMode", "GetTool", "GetCurrentTool" }

local lastSig, watchLogs, pickingDumped = nil, 0, false
local function countPlacing(fyName)
  local fy = G(fyName)
  if isnil(fy) then return "n/a" end
  local ok, list = pcall(function() return fy:GetAll() end)
  if not ok or isnil(list) then return "err" end
  local P = G("Project")
  local total, placing, firstPos = 0, 0, nil
  for _, item in ipairs(list) do
    total = total + 1
    local okB, b = pcall(function() return P.IsBeingPlaced(item) end)
    if okB and b then
      placing = placing + 1
      if isnil(firstPos) then pcall(function() firstPos = item.position end) end
    end
  end
  return total .. " (placing " .. placing .. ")", firstPos
end

local function placementWatch()
  if watchLogs >= 300 then return end
  local Pk = G("Picking")
  if not pickingDumped then
    pickingDumped = true
    warn("EXP Picking type = " .. type(Pk))
    if type(Pk) == "table" then
      local keys = {}
      pcall(function() for k in pairs(Pk) do keys[#keys + 1] = tostring(k) end end)
      table.sort(keys)
      warn("EXP Picking keys: " .. table.concat(keys, ", "))
    end
  end
  local parts = {}
  local bp, bpPos = countPlacing("fy_StockpileBlueprint")
  local sp, spPos = countPlacing("fy_Stockpile")
  parts[#parts + 1] = "StockpileBlueprint=" .. bp
  parts[#parts + 1] = "Stockpile=" .. sp
  if not isnil(Pk) then
    for _, f in ipairs(PICKING_FUNCS) do
      local okF, fn = pcall(function() return Pk[f] end)
      if okF and type(fn) == "function" then
        local okC, r = pcall(fn)
        parts[#parts + 1] = f .. "=" .. (okC and tostring(r) or "err")
      end
    end
  end
  local sig = table.concat(parts, " | ")
  if sig ~= lastSig then
    lastSig = sig
    watchLogs = watchLogs + 1
    warn("EXP watch: " .. sig .. (isnil(bpPos) and "" or (" | placing blueprint at " .. tostring(bpPos)))
      .. (isnil(spPos) and "" or (" | placing stockpile at " .. tostring(spPos))))
  end
end
------------------------------------------------------------------

-- fy_Corruptron.hk_OnKilled fires once for every corrupted unit type.
local function onEnemyKilled(ld, attacker)
  local okPos, pos = pcall(function() return ld.position end)
  if not okPos then pos = nil end
  local faction = nil
  if S.KILLER_FACTION_ONLY and not isnil(attacker) then
    pcall(function() faction = attacker.faction end)
  end
  local kind = enemyKind(ld)
  log("enemy killed: " .. kind .. " at " .. tostring(pos))
  giveLoot(kind, pos, faction)
  if EXPERIMENTS then
    local ok, err = pcall(circleTest, pos, attacker)
    if not ok then warn("EXP circle error: " .. tostring(err)) end
  end
end

-- Hook enemy deaths only once the level is loaded (the type does not exist
-- yet when mods load). Never pass nil to Hooks.Connect.
local connected = false
local settingsLoaded = false
local function connectKillHook(when)
  if connected then return end
  if not settingsLoaded then
    settingsLoaded = true
    local ok, err = pcall(loadSettings)
    if not ok then warn("reading settings failed, using defaults: " .. tostring(err)) end
  end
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
  if EXPERIMENTS then
    local slow = G("hk_SlowUpdate")
    if isnil(slow) then
      warn("EXP hk_SlowUpdate missing: no placement watch")
    else
      local watchErrors = 0
      G("Hooks").Connect(slow, function()
        local ok, err = pcall(placementWatch)
        if not ok and watchErrors < 3 then
          watchErrors = watchErrors + 1
          warn("EXP watch error: " .. tostring(err))
        end
      end)
      warn("EXP placement watch on")
    end
  end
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

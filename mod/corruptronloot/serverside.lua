-- Corruptron Loot: every defeated enemy (Corruptron, Minitron, Biftron,
-- Magitron...) drops a little iron and brimstone, on top of the vanilla stones.
-- Turn on/off with the .bat files in the project folder (see README.md).
local VERSION = "0.7"

------------------------------------------------------------------
-- Settings: amounts dropped per defeated enemy (random in [min, max])
------------------------------------------------------------------
local IRON_MIN, IRON_MAX = 0, 2
local BRIM_MIN, BRIM_MAX = 0, 1
local DEBUG = true -- log lines in Castle Story_Data\output_log.txt
------------------------------------------------------------------

local TAG = "[corruptronloot " .. VERSION .. "] "
print(TAG .. "loaded")

local function log(msg) if DEBUG then print(TAG .. msg) end end

-- Read a global without triggering the engine's "undefined global" handler:
-- in the mod environment, even reading an unknown global can abort the load.
local function G(name) return rawget(_G, name) end

local function roll(lo, hi)
  if hi <= lo then return lo end
  -- Random.RangeInt is max-exclusive (see halloween2016 mod)
  local R = G("Random")
  if R ~= nil then
    local ok, n = pcall(function() return R.RangeInt(lo, hi + 1) end)
    if ok and n then return n end
  end
  return math.random(lo, hi)
end

-- Spawn `count` units of a resource near `pos`.
-- The real engine call is filled in after the discovery probe has run;
-- until then this only logs what would have dropped.
local function spawnResource(kind, count, pos, faction)
  if count <= 0 then return end
  -- (this game's string.format uses C# "{0}" placeholders, so concatenate)
  log("would drop " .. tostring(count) .. " " .. kind .. " at " .. tostring(pos) .. " (spawn API not wired yet)")
end

-- Name of the killed unit's type (Corruptron, Minitron, ...), for the log.
-- fy_Corruptron.hk_OnKilled fires for every corrupted unit type, so every
-- enemy kill reaches this mod exactly once; no filtering needed.
local function enemyKind(ld)
  local okOcc, occ = pcall(function() return ld:GetOccupation() end)
  if not okOcc then return "unknown (" .. tostring(occ) .. ")" end
  return tostring(occ)
end

------------------------------------------------------------------
-- Discovery (temporary): logs the Lua API around the first 2 kills so the
-- real spawn call can be found. Lines start with "[corruptronloot x] PROBE".
-- The separate probe mod crashed the game on load; this runs only during play.
------------------------------------------------------------------
local PROBE = true

local function sortedKeys(t)
  local keys = {}
  local ok = pcall(function() for k in pairs(t) do keys[#keys + 1] = tostring(k) end end)
  if not ok then return nil end
  table.sort(keys)
  return keys
end

local function logList(label, list)
  local chunk = {}
  for i, s in ipairs(list) do
    chunk[#chunk + 1] = s
    if #chunk == 40 or i == #list then
      log("PROBE " .. label .. ": " .. table.concat(chunk, ", "))
      chunk = {}
    end
  end
  if #list == 0 then log("PROBE " .. label .. ": (none)") end
end

local function probeMembers(label, obj, candidates)
  local found = {}
  for _, m in ipairs(candidates) do
    local ok, v = pcall(function() return obj[m] end)
    if ok and v ~= nil then found[#found + 1] = m .. "=" .. type(v) end
  end
  logList(label .. " members", found)
end

local UNIT_CANDIDATES = { "GetPosition", "position", "Position", "GetVoxelPosition", "voxelPosition",
  "GetFaction", "faction", "Faction", "GetOccupation", "Drop", "DropAll", "DropInventory",
  "DropTool", "DropAllTools", "GetLuggage", "luggage", "Luggage", "inventory", "Inventory",
  "GetInventory", "EquipTool", "Kill", "Destroy", "transform", "GetTransform", "IsDead",
  "Carry", "PickUp", "GiveLuggage", "SetLuggage", "AddLuggage", "__Factory", "GetType" }

local STOCK_CANDIDATES = { "position", "GetPosition", "faction", "GetFaction",
  "Add", "AddResource", "AddResources", "Store", "StoreResource", "Insert", "Deposit", "Put",
  "SetResource", "SetResourceCount", "GetResourceCount", "GetStockpiledResourceCount",
  "GetStockpiledResourceTypes", "GetContainedResource", "resourceType", "inventory",
  "Inventory", "Spawn", "SpawnResource", "Fill", "Give", "GetCapacity", "capacity" }

-- v0.5 found: unit has position/faction; stockpile has GetContainedResource;
-- no fy_ type for loose iron/brimstone. Next lead: the Voxel global
-- (engine has AddTerrainResources / SetVoxelType on voxel handles).
local VOXEL_CANDIDATES = { "GetVoxelHandle", "GetHandle", "AddTerrainResources", "AddTerrainResource",
  "GetTerrainResources", "SetVoxelType", "GetVoxelType", "SetVoxelData", "SetVoxel", "AddVoxel",
  "AddorSetVoxel", "RemoveVoxel", "IsVoxelEmpty", "IsEmpty", "GetClosestNonEmptyVoxel", "Set", "Add",
  "Place", "Create", "New", "Spawn", "Paint", "Grow", "GrowIron", "GrowPyrite", "SetNature",
  "AddNature", "SetOrAddResource", "AddResource", "hk_OnTerrainRemoved", "hk_OnTerrainAdded",
  "Engine", "engine", "Instance", "instance" }

local POS_CANDIDATES = { "x", "y", "z", "ToScalaire", "ToVoxel", "ToXYZ", "Floor", "Round", "normalized" }

local ENGINE_GLOBALS = { "Voxel", "VoxelEngine", "VoxelEngineImpl", "Engine", "Terrain", "TerrainType",
  "Monde", "World", "Map", "Nature", "NatureType", "Resource", "Resources", "Project", "Stockpile",
  "Diggables", "Mergeback", "Luggage", "XYZ", "Vector3", "Random", "Faction" }

local DEATH_CANDIDATES = { "SpawnGarnotte", "SpawnGarnottes", "spawnGarnottesOnDeath",
  "_spawnGarnottesOnDeath", "GarnottesPerUnit", "garnottesPerUnit", "SpillContentOnDeath",
  "spillContentOnDeath", "SpawnDebris", "Corpse", "corpse", "IsCorpse", "OnDeath", "OnDeathSignal",
  "hk_OnKilled", "hk_OnDeath", "explodeOnDeath", "ExplodeOnDeath", "occupationOnDeath",
  "TransferToCorpseAndDrop", "DropAll", "health", "GetHealth", "SetOccupation" }

local GARNOTTE_GLOBALS = { "Garnotte", "Garnottes", "GarnotteData", "Boulder", "Boulders",
  "BoulderRegistry", "Debris", "Corpse", "Loot" }

local probeKills = 0
local function probe(ld, attacker)
  probeKills = probeKills + 1
  if probeKills == 1 then
    log("PROBE kill 1: vanilla stone drop + Voxel + position + stockpile content")
    -- Vanilla enemies spawn stones ("garnottes") on death (engine-side
    -- _spawnGarnottesOnDeath / SpawnGarnottes). Is any of it reachable?
    probeMembers("unit (death/drop)", ld, DEATH_CANDIDATES)
    for _, n in ipairs(GARNOTTE_GLOBALS) do
      local v = G(n)
      if v ~= nil then
        log("PROBE global " .. n .. " = " .. type(v))
        if type(v) == "table" then logList(n .. " keys", sortedKeys(v) or {}) end
      end
    end
    local V = G("Voxel")
    log("PROBE Voxel type = " .. type(V))
    if type(V) == "table" then logList("Voxel keys", sortedKeys(V) or {}) end
    if V ~= nil then probeMembers("Voxel", V, VOXEL_CANDIDATES) end
    local okP, pos = pcall(function() return ld.position end)
    if okP and pos ~= nil then probeMembers("position", pos, POS_CANDIDATES) end
    local fyS = G("fy_Stockpile")
    local ok, list = pcall(function() return fyS:GetAll() end)
    if ok and list and list[1] then
      local sp = list[1]
      local okR, r = pcall(function() return sp:GetContainedResource() end)
      log("PROBE stockpile:GetContainedResource() ok=" .. tostring(okR) .. " -> " .. tostring(r) .. " (" .. type(r) .. ")")
      probeMembers("stockpile", sp, STOCK_CANDIDATES)
    else
      log("PROBE no stockpile found")
    end
  elseif probeKills == 2 then
    log("PROBE kill 2: engine globals")
    for _, n in ipairs(ENGINE_GLOBALS) do
      local v = G(n)
      if v ~= nil then
        log("PROBE global " .. n .. " = " .. type(v))
        if type(v) == "table" then logList(n .. " keys", sortedKeys(v) or {}) end
      end
    end
    log("PROBE other global names")
    local other = {}
    for _, k in ipairs(sortedKeys(_G) or {}) do
      if string.sub(k, 1, 3) ~= "fy_" then other[#other + 1] = k end
    end
    logList("globals", other)
    local okMt, mt = pcall(getmetatable, _G)
    log("PROBE _G metatable = " .. type(mt))
    if okMt and type(mt) == "table" then logList("_G metatable keys", sortedKeys(mt) or {}) end
    log("PROBE done")
  end
end
------------------------------------------------------------------

local function onCorruptedKilled(ld, attacker)
  log("enemy killed: " .. enemyKind(ld))
  if PROBE then
    local ok, err = pcall(probe, ld, attacker)
    if not ok then log("PROBE error: " .. tostring(err)) end
  end
  local okPos, pos = pcall(function() return ld.position end)
  if not okPos then log("ld.position failed: " .. tostring(pos)) pos = nil end
  local faction = nil
  if attacker ~= nil then pcall(function() faction = attacker.faction end) end
  spawnResource("iron", roll(IRON_MIN, IRON_MAX), pos, faction)
  spawnResource("brimstone", roll(BRIM_MIN, BRIM_MAX), pos, faction)
end

-- Hook Corruptron deaths only once the level is loaded (the type does not
-- exist yet when mods load). Never pass nil to Hooks.Connect.
local connected = false
local function connectKillHook(when)
  if connected then return end
  local fyC = G("fy_Corruptron")
  if fyC == nil then log(when .. ": fy_Corruptron not defined yet") return end
  local okHook, hook = pcall(function() return fyC.hk_OnKilled end)
  if not okHook or hook == nil then log(when .. ": fy_Corruptron.hk_OnKilled not available") return end
  G("Hooks").Connect(hook, function(ld, attacker)
    local ok, err = pcall(onCorruptedKilled, ld, attacker)
    if not ok then print(TAG .. "error: " .. tostring(err)) end
  end)
  connected = true
  log(when .. ": kill hook connected")
end

local Hooks = G("Hooks")
log("Hooks=" .. type(Hooks) .. " hk_OnLevelLoaded=" .. type(G("hk_OnLevelLoaded"))
  .. " hk_OnLevelReady=" .. type(G("hk_OnLevelReady")))

if Hooks ~= nil then
  for _, name in ipairs({ "hk_OnLevelLoaded", "hk_OnLevelReady" }) do
    local hook = G(name)
    if hook ~= nil then
      Hooks.Connect(hook, function() connectKillHook(name) end)
      log("waiting on " .. name)
    end
  end
end
log("init done")

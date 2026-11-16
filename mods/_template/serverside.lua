-- My New Mod (template). Copy mods\_template to mods\<yourmodname>, then set
-- "__CODENAME" in meta.json to exactly <yourmodname>. See README.md.
--
-- Rules learned the hard way (breaking them aborts or crashes the level load):
--  * At load time, only touch Hooks and hk_* hooks. Everything else (fy_*
--    types, factions, positions...) only from inside a hook, after the
--    level has loaded.
--  * Read globals with rawget(_G, name) (the G() helper below).
--  * Test game objects for nil with rawequal(x, nil) (isnil below):
--    `x == nil` can throw on Vector3 and other engine objects.
--  * pcall does NOT catch engine (C#) errors; they abort the current hook
--    call. Log before risky engine calls so the log shows what failed.
--  * string.format uses C# "{0}" placeholders here: build text with "..".
--  * No per-frame hook exists for mods (no hk_Update / hk_SlowUpdate).
local VERSION = "0.1"

-- Defaults; settings.lua (pasted below by the Mod Manager) overrides them.
local S = {
  MESSAGE = "hello from my mod",
}
local SETTINGS_SOURCE = nil --@@SETTINGS@@

local TAG = "[_template " .. VERSION .. "] " -- change to your mod's name
local function log(msg) print(TAG .. msg) end -- shows in Castle Story_Data\output_log.txt
local function G(name) return rawget(_G, name) end
local function isnil(x) return rawequal(x, nil) end

log("loaded")

local function loadSettings()
  if SETTINGS_SOURCE == nil then return end
  local loadFn = G("load")
  if isnil(loadFn) then log("load() unavailable, using default settings") return end
  local chunk, err = loadFn(SETTINGS_SOURCE, "settings.lua")
  if not chunk then log("settings.lua has an error, using defaults: " .. tostring(err)) return end
  local ok, t = pcall(chunk)
  if not ok or type(t) ~= "table" then log("settings.lua did not return a table, using defaults") return end
  for k, v in pairs(t) do
    if S[k] == nil then log("settings.lua: unknown setting '" .. tostring(k) .. "' ignored")
    elseif type(v) ~= type(S[k]) then log("settings.lua: " .. tostring(k) .. " should be a " .. type(S[k]))
    else S[k] = v end
  end
end

-- Runs once the level is loaded: safe place to use fy_* types and connect
-- gameplay hooks, e.g. G("Hooks").Connect(G("fy_Corruptron").hk_OnKilled, fn).
local started = false
local function onLevel(when)
  if started then return end
  started = true
  pcall(loadSettings)
  log(when .. ": " .. S.MESSAGE)
end

local Hooks = G("Hooks")
if not isnil(Hooks) then
  for _, name in ipairs({ "hk_OnLevelLoaded", "hk_OnLevelReady" }) do
    local hook = G(name)
    if not isnil(hook) then
      Hooks.Connect(hook, function()
        local ok, err = pcall(onLevel, name)
        if not ok then log("error: " .. tostring(err)) end
      end)
    end
  end
end
log("init done")

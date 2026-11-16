# Modding Castle Story: what works and what doesn't

A notebook of facts learned by testing, to save new modders the dozens of game launches it took to find them. Every point below was checked in the real game (Steam build, Windows) unless marked *unverified*. Add to it when you learn something new, and say how you checked.

**Status key:** ✅ works · ❌ doesn't work · ⚠️ works with a catch · ❓ unverified

---

## 1. How the game loads mods

- ✅ **The game is the mod loader.** At startup it runs every folder in `<game>\Info\Lua\Mods\` that contains a `meta.json` and a `serverside.lua` (and `clientside.lua` if present). No registration step.
- ✅ **meta.json** fields used by the built-in mods (copy them):
  ```json
  { "__CODENAME": "mymod", "__DISPLAYNAME": "My Mod", "__ASSETVERSION": 1, "__PLAYABLECONTEXT": 7 }
  ```
  Keep `__CODENAME` equal to the folder name (this project's manager relies on it).
- ✅ **Turning a mod off:** remove its folder, or rename its scripts (the shipped `halloween2016` mod uses `serverside.lua.off`).
- ✅ **Mods don't touch game files.** Steam updates and "Verify integrity of game files" leave `Info\Lua\Mods\<yourmod>` alone in our tests.
- ✅ **The game's own Lua is plain text** in `<game>\Info\Lua\` (gamemodes in `Gamemodes\`, UI in `LUI\`). It's the best API reference: grep it.
- ⚠️ `Info\Checksum\gamemodes.json` hashes the gamemode folders. Editing a gamemode file will probably break multiplayer with unmodded players. Mods in `Mods\` aren't in that list.

## 2. Logging and debugging

- ✅ `print("...")` goes to `<game>\Castle Story_Data\output_log.txt`. The file is **overwritten at each launch**.
- ✅ Prefix every line with your mod name and version (e.g. `[mymod 0.3] ...`), so you can tell which build you're running.
- ⚠️ When the game **crashes** (`Crash!!!` in the log), the last lines before the crash are often missing, so the log can stop earlier than the real crash point.
- ✅ Lua errors raised inside `pcall` are returned normally and can be logged.
- ❌ **`pcall` does not catch engine (C#) errors.** They abort the whole current hook call and print a C# stack trace in the log (for example `NullReferenceException ... at Brix...`). The game itself survives.
  → Write a log line **before** each risky engine call, and do one risky call per hook invocation when experimenting.
- ❌ Loading the game's DLLs with .NET reflection to read the API was blocked by Windows application control on our machine. Grepping strings in the DLLs works for finding names.

## 3. Rules for load time (when your script first runs)

Breaking these gave `##loading_abort` or crashes during "loading a new party":

- ❌ **Don't touch `fy_*` types at load time**, not even to read them (`fy_Corruptron.hk_OnKilled` at load → loading abort).
- ✅ Safe at load time: `Hooks` (table), `hk_OnLevelLoaded` and `hk_OnLevelReady` (userdata), plain Lua.
- ✅ **Read globals with `rawget(_G, name)`**, and do everything else from `hk_OnLevelLoaded` / `hk_OnLevelReady`.
- ❌ A second mod that dumped all globals when the level became ready crashed the game on load every time. Keep heavy inspection inside gameplay events (e.g. on an enemy kill).

## 4. Lua environment quirks

- ❌ `string.format("%d", n)` returns the format string unchanged: the game's `string.format` uses C# placeholders (`string.format("{0}/{1}", a, b)`). Build text with `..` instead.
- ❌ `x == nil` / `x ~= nil` can **throw** on engine objects (`bad argument #1 to 'Vector3.__eq'`). Use `rawequal(x, nil)`.
- ❌ `OccupationType`, `Occupations` and similar engine enums are **not raw globals in mods** (`rawget` → nil), even though gamemode scripts use them. Compare `tostring(unit:GetOccupation())` with `"Corruptron"`, `"Minitron"`, etc.
- ✅ `load(string, name)` works, which makes runtime-parsed settings possible (see the template's `settings.lua` handling).
- ✅ `Random.RangeInt(min, max)` works; `max` is exclusive.
- ✅ `math`, `table`, `string.find/sub/lower`, `pairs`, `ipairs`, `pcall`, `rawget`, `rawequal`, `getmetatable` are available.

## 5. Hooks (events)

- ✅ `Hooks.Connect(hook, fn)` connects a function to an event.
- ❌ **Never pass `nil` as the hook**: it throws on the C# side, past `pcall`. Check with `rawequal(hook, nil)` first.
- ✅ **`fy_Corruptron.hk_OnKilled` → `fn(unit, attacker)`** fires **once per killed enemy of any type** (Corruptron, Minitron, Biftron, Magitron), on the server and on the client. Connect it from `hk_OnLevelLoaded`.
- ❌ **No per-frame hook for mods**: `hk_Update` and `hk_SlowUpdate` don't exist in the mod environment (client or server), even after the level loads.
- ✅ Hooks present on the client after level load: `hk_CallEndGame, hk_DisclaimerAcknowledged, hk_NewWave, hk_OnAdditiveMapLoaded, hk_OnBeforeTerrainLoaded, hk_OnDefeat, hk_OnFactoriesReady, hk_OnFactoryInstantiated, hk_OnGameModeTimersStarted, hk_OnGameObjectsLoaded, hk_OnLaborCreated, hk_OnLaborDeleted, hk_OnLeaveGame, hk_OnLevelLoaded, hk_OnLevelReady, hk_OnLoadUI, hk_OnNewLevelLoaded, hk_OnNewLevelReady, hk_OnPlayerLost, hk_OnSaveLevelLoaded, hk_OnSaveLevelReady, hk_OnSceneChanged, hk_OnScriptKilled, hk_OnTerrainReady, hk_OnVictory`.
- ✅ `Project.hk_OnProjectStarted / hk_OnProjectSelected / hk_OnProjectUnselected` fire when you switch tools (Construction, Idle, Repair...). The project's position is `(0,0,0)`, so you can't tell where a stockpile is being placed.
- ❓ `fy_Stockpile.hk_OnNew` / `fy_StockpileBlueprint.hk_OnNew` were connected but never logged anything in our test.

## 6. Units (killed enemy, attacker)

- ✅ `unit.position` → Vector3 with `.x .y .z` and `:ToScalaire()`.
- ✅ `unit.faction`, `unit:GetOccupation()`, `unit:EquipTool(tool)`, `unit:Kill()`, `unit:Destroy()`, `unit:SetOccupation(...)`.
- ❌ The engine's death drops (`_spawnGarnottesOnDeath`, `SpawnGarnottes`, `SpillContentOnDeath`) are **not reachable from Lua**.

## 7. Resources and stockpiles

- ✅ `fy_Stockpile:GetAll()` → every stockpile **tile**, one entry per tile.
- ✅ `tile.position`, `tile.faction`.
- ✅ `tile:GetContainedResource()` → what the tile holds (e.g. `Glass`). An empty tile reports `None`/`Empty`.
- ✅ **`tile:FillWithRessource("RawIron")`** (French spelling: "Ressource") fills the tile completely. It's what the Creative sidebar's fill buttons call. It works in a normal Invasion game, and it's the only way we found to create resources from Lua.
- ✅ Resource names (from the `Resource` table): `RawIron` (iron), `OrangeCrystal` (brimstone), `BlueCrystal`, `Stones`, `StoneBlock`, `WoodBlock`, `PlankBlock`, `Plant`, `Rope`, `Fabric`, `Glass`, `Cog`, `Bomb`, `Iron`, `TronStone`, plus tools and wards.
- ❓ `tile:WipeAll()` should empty a tile (the Creative sidebar's "wipe" button calls it). Not tested by us.
- ❌ **No Lua call to spawn a loose resource item** that Bricktrons pick up. No `fy_` type exists for loose iron/brimstone; `fy_IngotProp`, `fy_LogProp` and similar are the visuals Bricktrons hold.
- ✅ Other tables: `TerrainType` (Iron, IronCrust, OrangeCrystal, Stone, Grass...), `NatureType` (boulder, iron, pyrite, tree, plant), `Diggables`, `Project` (`GetAll`, `IsBeingPlaced`, `GetStockpiledResourceCount`...).

## 8. Terrain

- ❌ The `Voxel` global (userdata) only exposes `hk_OnTerrainRemoved`. There's **no Lua call to place blocks or add ore**, even though the engine has `AddTerrainResources` and `SetVoxelType` internally.
- ✅ `Voxel.hk_OnTerrainRemoved → fn(voxelPosition)` is used by the Credit Island gamemode.

## 9. Spawning objects

- ✅ `fy_<Type>:New(faction, position)` is the general constructor (`fy_Bricktron`, `fy_Corruptron`, `fy_Crystal`, `fy_Firefly` in the game's own scripts).
- ❌ `New` refuses a `nil` faction (`userdata expected, got nil`).
- ❌ **`fy_CircleZone:New(faction, pos)` throws in the engine** ("There is no NetworkIdentity on this object"). In single player your game is both client and server, so the network sync step always runs and fails. RTTT gets its circles from a pre-made map piece (`LoadMapAdditive`), not from `New`.
- ⚠️ `fy_FlagBeacon:New(faction, pos)` succeeds but **shows nothing in the world** (it seems to be a multiplayer UI marker).
- ➡️ Drawing custom visuals (circles, range indicators) from Lua looks impossible; it would need C# patching (BepInEx/Harmony).

## 10. A workflow that worked

1. Grep the game's Lua for a feature the game already has (e.g. the Creative sidebar's fill buttons). Its calls are the API.
2. Put experiments **inside your working mod**, behind a flag, triggered by a gameplay event (e.g. the first kill), with one risky call per event and a log line before it.
3. Bump the `VERSION` in your script each time, so the log proves which build ran.
4. After each test session, read `output_log.txt` and search for your tag and for `Exception`.

## 11. Ideas not tested yet

- ❓ Replacing an object's visuals with `Mesh.LoadOBJ` / `Material.New` / `Mesh.SetOnAssetKey` (the halloween mods do this for hats). Might give a custom-looking stockpile.
- ❓ `UIGame` functions for on-screen messages.
- ❓ Writing your own data with `SetSaveData` / `GetSaveData` (used by gamemodes).

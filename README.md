# Castle Story Mod Manager

Turn Castle Story Lua mods on and off with one click, keep each mod's player settings in an easy-to-edit file, and start new mods from a template that already follows the rules of the game's mod environment.

## Use it

Quit the game, then double-click **`Mod Manager.bat`**:

```
=== Castle Story Mod Manager ===
[1] Corruptron Loot              ON        v0.15

Type a number to turn that mod ON/OFF, U to update outdated mods, R to refresh, Q to quit.
```

| State | Meaning |
|---|---|
| `ON` | Installed in the game, same as the project (mod and `settings.lua`) |
| `OFF` | Not installed |
| `OUTDATED` | Installed, but the mod or its `settings.lua` changed since: press `U` |
| `BROKEN` | Something is wrong in the mod's folder (the reason is shown) |
| `CONFLICT` | The game has a different folder with this name; the manager won't touch it |

The manager finds the game through Steam by itself. It never edits the game's own files, and it only deletes folders whose `meta.json` matches one of its mods. Folders it doesn't manage (like the built-in `halloween2016`) are listed but never touched.

From a terminal:

```bash
powershell -ExecutionPolicy Bypass -File ModManager.ps1 -Action List
```
```bash
powershell -ExecutionPolicy Bypass -File ModManager.ps1 -Action Enable -Name corruptronloot
```
```bash
powershell -ExecutionPolicy Bypass -File ModManager.ps1 -Action Disable -Name corruptronloot
```
```bash
powershell -ExecutionPolicy Bypass -File ModManager.ps1 -Action Update
```

## Mods included

| Mod | What it does |
|---|---|
| [Corruptron Loot](mods/corruptronloot/README.md) | Defeated enemies can fill a nearby empty stockpile tile with iron or brimstone |

## Change a mod's settings

Each mod with options has a **`settings.lua`** in its folder (e.g. `mods\corruptronloot\settings.lua`). Edit it in any text editor, save, then press `U` in the Mod Manager. A typo never breaks the game: the mod logs the problem and uses its defaults.

## Make a new mod

1. Copy `mods\_template` to `mods\<yourmod>` (lowercase, no spaces).
2. In `meta.json`, set `"__CODENAME"` to exactly `<yourmod>`, and pick a `"__DISPLAYNAME"`.
3. Write your code in `serverside.lua`, keeping the rules at the top of the template, and put player options in `settings.lua`.
4. Bump `local VERSION = "..."` whenever you change the mod; the manager and the log show it.
5. Open the Mod Manager and turn it on. Your `print` lines go to `<game>\Castle Story_Data\output_log.txt`.

Before writing code, read **[docs/modding-castle-story.md](docs/modding-castle-story.md)**: what works and what doesn't in Castle Story modding (load-time rules, hooks, stockpile and resource API, dead ends), all learned by testing.

## Layout

```
Mod Manager.bat          the menu
ModManager.ps1           the script behind it
mods\<name>\             one folder per mod: meta.json, serverside.lua, [clientside.lua], [settings.lua], [README.md]
mods\_template\          starter mod (ignored by the manager: names starting with _ are skipped)
docs\                    modding notes
```

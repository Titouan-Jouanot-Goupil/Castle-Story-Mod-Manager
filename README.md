# Corruptron Loot (Castle Story mod)

Every defeated enemy (Corruptron, Minitron, Biftron, Magitron...) drops a little iron and brimstone for your Bricktrons, on top of the stones they already drop in vanilla.

> Status: the mod loads and catches every enemy death. The drop itself is not wired up yet: for now it only logs what it *would* drop, plus some discovery info (see below) to find the game's spawn call.

## Turn it on / off

Quit the game first, then double-click one of these:

| File | What it does |
|---|---|
| `Enable mod.bat` | Copies `mod\corruptronloot` into `<game>\Info\Lua\Mods\` (also updates it after you change the mod) |
| `Disable mod.bat` | Removes that folder |
| `Mod status.bat` | Shows ON / OFF / ON but outdated, with the installed and project versions |

The script finds the game through Steam on its own. It never edits an original game file, so Steam updates and "Verify integrity of game files" can't conflict with it.

The version is the `local VERSION = "..."` line at the top of `mod\corruptronloot\serverside.lua`.

## Change the amounts

Edit the top of `mod\corruptronloot\serverside.lua` (`IRON_MIN/MAX`, `BRIM_MIN/MAX`), then run `Enable mod.bat` again.

## Logs

The game writes Lua output to `<game>\Castle Story_Data\output_log.txt`. Mod lines start with `[corruptronloot <version>]`.

## Discovery (temporary)

With `PROBE = true` in `serverside.lua`, the first 2 enemy kills log `PROBE` lines describing the game's Lua API. Have a stockpile built before the first kill. The separate probe mod used earlier was removed: it crashed the game on load.

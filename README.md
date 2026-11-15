# Corruptron Loot (Castle Story mod)

Every defeated enemy (Corruptron, Minitron, Biftron, Magitron...) gives a little iron and brimstone to your Bricktrons, on top of the stones they already drop in vanilla.

## How the loot arrives

The game's Lua can't spawn loose items or ore blocks (checked in v0.5–v0.7). It can fill a stockpile tile (`FillWithRessource`, the call behind the Creative sidebar's fill buttons). So on each kill, the loot goes into the **nearest empty stockpile tile** of the faction that made the kill:

- **Iron** arrives as raw iron (`RawIron`), **brimstone** as `OrangeCrystal`.
- Keep a few empty stockpile tiles around. With no empty tile, that loot is lost (the log says so).
- Stockpiles farther than `MAX_DISTANCE` from the kill are ignored.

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

Edit the top of `mod\corruptronloot\serverside.lua`, then run `Enable mod.bat` again:

- `IRON_MIN/MAX`, `BRIM_MIN/MAX`: stockpile tiles filled per enemy, rolled at random in [min, max]
- `MAX_DISTANCE`: how far from the kill a stockpile can be

## Logs

The game writes Lua output to `<game>\Castle Story_Data\output_log.txt`. Mod lines start with `[corruptronloot <version>]`: each kill, what was added, and any problem.

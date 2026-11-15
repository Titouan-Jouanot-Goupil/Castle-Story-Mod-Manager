# Corruptron Loot (Castle Story mod)

Every defeated enemy (Corruptron, Minitron, Biftron, Magitron...) gives a little iron and brimstone to your Bricktrons, on top of the stones they already drop in vanilla.

## How the loot arrives

The game's Lua can't spawn loose items or ore blocks (checked in v0.5–v0.7). It can fill a stockpile tile (`FillWithRessource`, the call behind the Creative sidebar's fill buttons). So when an enemy dies:

1. It has a chance to give iron and a chance to give brimstone (see settings).
2. Each one won fills the **nearest empty stockpile tile** within `MAX_DISTANCE` blocks of the kill (by default, only stockpiles of the faction that made the kill).
3. No empty stockpile tile close enough means **no loot**.

**Iron** arrives as raw iron (`RawIron`), **brimstone** as `OrangeCrystal`. One win = one full tile.

## Settings (for players)

Open **`settings.lua`** in this folder with any text editor (Notepad works). Change the numbers, save, then double-click `Enable mod.bat` with the game closed.

| Setting | Default | Meaning |
|---|---|---|
| `IRON_CHANCE` | 15 | % chance per enemy to get one tile of iron |
| `BRIMSTONE_CHANCE` | 10 | % chance per enemy to get one tile of brimstone |
| `ENEMY_MULTIPLIER` | Minitron 50, Corruptron 100, Biftron 200, Magitron 200 | Scales both chances per enemy type (100 = normal, 0 = never) |
| `MAX_DISTANCE` | 30 | Max blocks between the kill and the stockpile |
| `KILLER_FACTION_ONLY` | true | Only the killer's faction's stockpiles get loot |
| `DEBUG` | true | Log every kill and roll in `output_log.txt` |

A mistake in `settings.lua` never breaks the game: the mod logs what's wrong and uses the defaults. `Mod status.bat` shows "OUTDATED" until you run `Enable mod.bat` after an edit.

## Turn it on / off

Quit the game first, then double-click one of these:

| File | What it does |
|---|---|
| `Enable mod.bat` | Installs `mod\corruptronloot` with your `settings.lua` into `<game>\Info\Lua\Mods\` (run it again after any change) |
| `Disable mod.bat` | Removes that folder |
| `Mod status.bat` | Shows ON / OFF / ON but outdated, with the installed and project versions |

The script finds the game through Steam on its own. It never edits an original game file, so Steam updates and "Verify integrity of game files" can't conflict with it.

The version is the `local VERSION = "..."` line at the top of `mod\corruptronloot\serverside.lua`.

## Logs

The game writes Lua output to `<game>\Castle Story_Data\output_log.txt`. Mod lines start with `[corruptronloot <version>]`: each kill, what was added, and any problem.

# Corruptron Loot

Every defeated enemy (Corruptron, Minitron, Biftron, Magitron) has a chance to give iron and brimstone to your Bricktrons, on top of the stones they already drop in vanilla.

## How the loot arrives

Castle Story's Lua can't spawn loose items or ore blocks, but it can fill a stockpile tile (the call behind the Creative sidebar's fill buttons). So when an enemy dies:

1. It rolls a chance to give iron and a chance to give brimstone.
2. Each win fills the **nearest empty stockpile tile** within `MAX_DISTANCE` blocks of the kill (by default only stockpiles of the faction that made the kill).
3. No empty tile close enough means **no loot**. A closer tile that isn't empty is skipped.

Iron arrives as raw iron (`RawIron`), brimstone as `OrangeCrystal`. One win = one full tile.

## Settings

Edit [`settings.lua`](settings.lua), save, then press `U` in the Mod Manager (game closed).

| Setting | Default | Meaning |
|---|---|---|
| `IRON_CHANCE` | 15 | % chance per enemy to get one tile of iron |
| `BRIMSTONE_CHANCE` | 10 | % chance per enemy to get one tile of brimstone |
| `ENEMY_MULTIPLIER` | Minitron 50, Corruptron 100, Biftron 200, Magitron 200 | Scales both chances per enemy type (100 = normal, 0 = never) |
| `MAX_DISTANCE` | 30 | Max blocks between the kill and the stockpile |
| `KILLER_FACTION_ONLY` | true | Only the killer's faction's stockpiles get loot |
| `DEBUG` | true | Log every kill and roll |

With the defaults, about one kill in five gives something.

## Log

Lines start with `[corruptronloot <version>]` in `<game>\Castle Story_Data\output_log.txt`: the settings in use, each kill, what was added and how far away, or why nothing was given.

## Not possible

A circle showing the loot range while placing a stockpile was tried (v0.10–v0.14) and can't be drawn from Lua; see the circle and hook sections in [the modding notes](../../docs/modding-castle-story.md).

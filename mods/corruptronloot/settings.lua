-- ============================================================
--  Corruptron Loot - player settings
-- ============================================================
--  Edit the numbers below, save, then open "Mod Manager.bat" (game closed)
--  and enable the mod again (or choose "update") to apply them.
--
--  If you make a mistake here, the game still loads: the mod writes
--  the problem to Castle Story_Data\output_log.txt and uses its defaults.
-- ============================================================

return {

  -- Chance (in %) that a defeated enemy gives one stockpile tile of iron.
  IRON_CHANCE = 10,

  -- Chance (in %) that a defeated enemy gives one stockpile tile of brimstone.
  BRIMSTONE_CHANCE = 15,

  -- Multiplier (in %) applied to both chances above, per enemy type.
  -- 100 = normal, 50 = half as likely, 200 = twice as likely, 0 = never.
  -- Enemy types not listed here use 100.
  ENEMY_MULTIPLIER = {
    Minitron   = 50,
    Corruptron = 100,
    Biftron    = 200,
    Magitron   = 200,
  },

  -- Only stockpiles at most this many blocks away from the kill get loot.
  -- If no empty stockpile tile is that close, there is no loot.
  MAX_DISTANCE = 30,

  -- true  = only stockpiles of the faction that made the kill get loot
  -- false = any stockpile close enough
  KILLER_FACTION_ONLY = true,

  -- true = write a line for every kill in output_log.txt (useful for tuning)
  DEBUG = true,
}

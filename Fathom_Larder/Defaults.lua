-- Larder's settings and their defaults, shared by the Fathom module and the
-- standalone build (both hosts read them from ns.DEFAULTS).

local _, ns = ...

ns.DEFAULTS = {
    enabled = true,
    order = "stone",       -- "stone": healthstone/mana gem before potion; "potion": the reverse
    buffFood = false,      -- allow any "Well Fed" food
    xpFood = true,         -- while levelling, prefer Well Fed food that boosts XP
    bandage = true,        -- Larder HP falls back to a bandage when nothing else is left
    perCharacter = true,   -- create character-specific macros (falls back to account)
    ignore = {},           -- [itemID] = true
    buffMacro = true,      -- keep a "Larder Buff" macro on the best buff food for the spec
    spec = "auto",         -- spec used for buff food weights, or "auto" to detect
    weights = {},          -- ["CLASS:spec"] = { stat = weight } edits over the defaults
    xpReminder = true,     -- show the missing-XP-buff reminder while levelling
    groupBuffs = false,    -- out of combat, list buffs I can cast that the group is missing
    xpBySpec = true,       -- between XP foods, HP/MP pick by spec stats (false: most health)
    minimap = {},          -- { hide = true, angle = degrees } for the minimap button
}

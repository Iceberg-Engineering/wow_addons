-- Fathom_Units: player, target, target-of-target, focus and pet frames
-- (roadmap 2.1, 2.2). Settings follow the active profile; positions follow
-- the Edit Mode layout (core bridge).

local _, ns = ...

-- Per frame: size, which bars and texts show. Health text: "none",
-- "percent", "current" (abbreviated) or "both".
-- hideGame: hide the game's own frame for this unit. Off by default for
-- the player and target frames: the game's player frame carries the totem
-- bar, death knight runes and stagger, which Fathom doesn't replace yet; the
-- target frame stays until its buffs and debuffs on Fathom's frame (2.14)
-- are confirmed in game.
local function frameDefaults(width, healthText, hideGame, height, small)
    return {
        enabled = true, width = width, height = height or 40, powerHeight = small and 4 or 8,
        showPower = true, showName = true, showLevel = not small, healthText = healthText,
        hideGame = hideGame,
    }
end

ns.DEFAULTS = {
    player = frameDefaults(220, "percent", false),
    target = frameDefaults(220, "both", false),
    targettarget = frameDefaults(120, "percent", false, 24, true), -- the game's goes with its target frame
    focus = frameDefaults(160, "percent", true, 32),
    pet = frameDefaults(120, "none", true, 24, true),
    -- Cast bars (own frames, moved in Edit Mode). hideGame: hide the game's
    -- cast bar for this unit.
    cast = {
        player = { enabled = true, width = 240, height = 20, showIcon = true, showTime = true, hideGame = true },
        target = { enabled = true, width = 220, height = 18, showIcon = true, showTime = true, hideGame = true },
        focus = { enabled = true, width = 160, height = 16, showIcon = true, showTime = false, hideGame = true },
    },
    -- Class power (combo points, holy power, ...) under the player frame.
    -- hideGame: hide the game's own class power bar on the player frame.
    classPower = { enabled = true, width = 220, height = 10, hideGame = true },
    -- The shot timer (ShotBar.lua): a bar for repeating ranged attacks.
    -- clipMark: the Auto Shot clip window; showTime: seconds left.
    shot = { enabled = true, width = 96, height = 12, clipMark = true, showTime = false },
    -- The personal resource bar (roadmap 5.8): your own health and power,
    -- apart from the player frame. Off by default. show: "always",
    -- "combat" (in combat only) or "target" (with a target or in combat).
    -- hideGame: hide the game's Personal Resource Display (its CVar
    -- nameplateShowSelf, turned off and given back; Personal.lua).
    personal = { enabled = false, hideGame = false, show = "always", width = 160, height = 10,
        showPower = true, powerHeight = 6 },
    classColours = true,    -- health in class colour (players) or reaction colour (NPCs)
    -- Heal prediction and absorbs (roadmap 3.3) on the player, target and
    -- focus frames, one set for all three: incoming heals (splitHeals:
    -- yours apart from others'), absorb shields with the over-absorb glow,
    -- heal absorbs.
    heals = true, splitHeals = false, absorbs = true, healAbsorbs = true,
}
-- Range to the target as text left of the target frame (roadmap 5.7, Range.lua).
ns.DEFAULTS.target.range = false
-- Buffs and debuffs under the target and focus frames (roadmap 2.14,
-- Auras.lua): your debuffs in a row of larger icons (size), others'
-- debuffs (unless onlyMine) and buffs in rows of smaller ones (smallSize),
-- at most count of each. growth: "right" (below, left to right), "left"
-- (below, right to left) or "up" (above, left to right). time: the time
-- left under each icon.
ns.DEFAULTS.target.auras = { buffs = true, debuffs = true, onlyMine = false, size = 24, smallSize = 18,
    count = 8, growth = "right", time = true }
ns.DEFAULTS.focus.auras = { buffs = false, debuffs = true, onlyMine = true, size = 22, smallSize = 18,
    count = 6, growth = "right", time = true }

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the first frame is drawn (roadmap R3.1).
ns.LIMITS = {
    ["classPower.width"] = { 60, 400 }, ["classPower.height"] = { 4, 30 },
    ["shot.width"] = { 80, 400 }, ["shot.height"] = { 4, 30 },
    ["personal.width"] = { 60, 400 }, ["personal.height"] = { 4, 40 }, ["personal.powerHeight"] = { 2, 20 },
}
for _, key in ipairs({ "player", "target", "targettarget", "focus", "pet" }) do
    ns.LIMITS[key .. ".width"] = { 100, 400 }
    ns.LIMITS[key .. ".height"] = { 20, 100 }
    ns.LIMITS[key .. ".powerHeight"] = { 2, 30 }
end
for _, key in ipairs({ "target", "focus" }) do
    -- At most 10 a row: the game's container makes its buttons 10 at a
    -- time, so no more are ever made in combat (Fathom/AuraRow.lua).
    ns.LIMITS[key .. ".auras.count"] = { 1, 10 }
    ns.LIMITS[key .. ".auras.size"] = { 12, 48 }
    ns.LIMITS[key .. ".auras.smallSize"] = { 12, 40 }
end
for _, key in ipairs({ "player", "target", "focus" }) do
    ns.LIMITS["cast." .. key .. ".width"] = { 80, 400 }
    ns.LIMITS["cast." .. key .. ".height"] = { 8, 40 }
end

ns.host = Fathom.NewHost("Units", { defaults = ns.DEFAULTS, limits = ns.LIMITS })

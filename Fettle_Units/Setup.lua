-- Fettle_Units: player and target frames (roadmap 2.1). Settings follow the
-- active profile; positions follow the Edit Mode layout (core bridge).

local _, ns = ...

-- Per frame: size, which bars and texts show. Health text: "none",
-- "percent", "current" (abbreviated) or "both".
-- hideGame: hide the game's own frame for this unit. Off by default for
-- the player and target frames: the game's player frame carries the class
-- resource, totem and pet bars and its target frame the target's buffs and
-- debuffs, which Fettle doesn't replace yet (ROADMAP 2.4 and 2.14).
local function frameDefaults(width, healthText, hideGame)
    return {
        enabled = true, width = width, height = 40, powerHeight = 8,
        showPower = true, showName = true, showLevel = true, healthText = healthText,
        hideGame = hideGame,
    }
end

ns.DEFAULTS = {
    player = frameDefaults(220, "percent", false),
    target = frameDefaults(220, "both", false),
    classColours = true,    -- health in class colour (players) or reaction colour (NPCs)
}

ns.host = Fettle.NewHost("Units", { defaults = ns.DEFAULTS })

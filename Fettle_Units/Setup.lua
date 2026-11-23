-- Fettle_Units: player and target frames (roadmap 2.1). Settings follow the
-- active profile; positions follow the Edit Mode layout (core bridge).

local _, ns = ...

-- Per frame: size, which bars and texts show. Health text: "none",
-- "percent", "current" (abbreviated) or "both".
local function frameDefaults(width, healthText)
    return {
        enabled = true, width = width, height = 40, powerHeight = 8,
        showPower = true, showName = true, showLevel = true, healthText = healthText,
    }
end

ns.DEFAULTS = {
    player = frameDefaults(220, "percent"),
    target = frameDefaults(220, "both"),
    classColours = true,    -- health in class colour (players) or reaction colour (NPCs)
    hideBlizzard = true,    -- hide the game's own player and target frames
}

ns.host = Fettle.NewHost("Units", { defaults = ns.DEFAULTS })

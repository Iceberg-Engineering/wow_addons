-- Fettle_Group: party frames on the game's secure group header (roadmap
-- 3.1). Raid frames (3.2), healer tools (3.3 to 3.5) and full
-- click-casting support (3.6) come later. Settings follow the active
-- profile; the party frames' place follows the Edit Mode layout (core
-- bridge).

local _, ns = ...

-- party: Fettle's party frames.
--   enabled, hideGame  which shows (DESIGN.md, "Hiding the Blizzard frames
--                      Fettle replaces"): Fettle's by default, so the
--                      game's party frames (and its raid-style party
--                      frames) are hidden
--   showPlayer         you in your own party frames
--   showSolo           your frame while not in a group, for setting up
--   sortByRole         tanks, then healers, then damage; otherwise party order
--   growth             which way the frames line up: down, up, right, left
-- raid: the game's raid frames and raid tools. Fettle has no raid frames
-- until 3.2, so they stay the game's unless the player hides them.
ns.DEFAULTS = {
    party = {
        enabled = true, hideGame = true,
        showPlayer = true, showSolo = false, sortByRole = true,
        growth = "down", spacing = 4,
        width = 120, height = 44, showPower = true, powerHeight = 6,
        showName = true, showRole = true, showRaidIcon = true,
    },
    raid = { enabled = false, hideGame = false },
    classColours = true, -- health in class colour
}

ns.host = Fettle.NewHost("Group", { defaults = ns.DEFAULTS })

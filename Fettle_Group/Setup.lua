-- Fettle_Group: party frames (roadmap 3.1) and raid frames (3.2) on the
-- game's secure group headers, with heal prediction and absorbs (3.3)
-- and click-casting (3.6, the core's ClickCast). More healer tools (3.4,
-- 3.5) come later. Settings follow the active profile; the frames' places
-- follow the Edit Mode layout (core bridge).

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
-- raid: Fettle's raid frames (1 to 40), eight headers of up to five each.
--   enabled, hideGame  which shows: Fettle's by default, so the game's raid
--                      frames (CompactRaidFrameContainer) are hidden while
--                      this module is on (the module itself is opt-in)
--   sortBy             "group" (each header is one raid group) or "role"
--                      (tanks, then healers, then damage, in blocks of five)
--   growth             which way the frames in a group line up
--   groupsPerLine      groups in one row (or column, for frames that line
--                      up sideways) before the next line of groups starts
--   nameLength         letters of the name shown (0: as many as fit)
-- Heal prediction and absorbs (3.3), one set for party and raid
-- (DESIGN.md, "Heal prediction and absorbs"):
--   heals              incoming heals after the health
--   splitHeals         yours and others' in two colours (off: one colour)
--   absorbs            absorb shields after the heals, and a glow at the
--                      bar's end when they don't fit
--   healAbsorbs        heal absorbs over the end of the health
-- raidTools: the game's raid tools panel (CompactRaidFrameManager: raid
-- markers, ready check, role check). Fettle has no panel of its own, so it
-- stays the game's unless the player hides it.
ns.DEFAULTS = {
    party = {
        enabled = true, hideGame = true,
        showPlayer = true, showSolo = false, sortByRole = true,
        growth = "down", spacing = 4,
        width = 120, height = 44, showPower = true, powerHeight = 6,
        showName = true, showRole = true, showRaidIcon = true,
    },
    raid = {
        enabled = true, hideGame = true,
        sortBy = "group", growth = "down", groupsPerLine = 4, spacing = 2, groupSpacing = 6,
        width = 72, height = 36, showPower = false, powerHeight = 4,
        showName = true, nameLength = 6, showRole = true, showRaidIcon = true, showLeader = true,
    },
    raidTools = { enabled = false, hideGame = false },
    classColours = true, -- health in class colour
    heals = true, splitHeals = false, absorbs = true, healAbsorbs = true, -- 3.3, party and raid
}

ns.host = Fettle.NewHost("Group", { defaults = ns.DEFAULTS })

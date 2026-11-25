-- Fathom_Group: party frames (roadmap 3.1) and raid frames (3.2) on the
-- game's secure group headers, with heal prediction and absorbs (3.3)
-- click-casting (3.6, the core's ClickCast), and range fading and status
-- icons (3.5), and buffs, debuffs and the dispel highlight (3.4, through
-- the game's aura container for addons). Settings follow the active
-- profile; the frames' places follow the Edit Mode layout (core bridge).

local _, ns = ...

-- party: Fathom's party frames.
--   enabled, hideGame  which shows (DESIGN.md, "Hiding the Blizzard frames
--                      Fathom replaces"): Fathom's by default, so the
--                      game's party frames (and its raid-style party
--                      frames) are hidden
--   showPlayer         you in your own party frames
--   showSolo           your frame while not in a group, for setting up
--   sortByRole         tanks, then healers, then damage; otherwise party order
--   growth             which way the frames line up: down, up, right, left
-- raid: Fathom's raid frames (1 to 40), eight headers of up to five each.
--   enabled, hideGame  which shows: Fathom's by default, so the game's raid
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
-- Range and status (3.5), one set for party and raid (DESIGN.md, "Range
-- fading and status icons"):
--   rangeFade          members out of range fade
--   rangeAlpha         how visible they stay, in percent
--   readyCheck         each member's ready check answer in the middle
--   statusIcons        summon, resurrection and phasing icons there too
-- party.showLeader, raid.showLeader: the leader's crown (and a raid
-- assistant's flag).
-- party.auras, raid.auras: buffs, debuffs and the dispel highlight (3.4,
-- Auras.lua; AURAS-PLAN.md's defaults):
--   buffs, buffCount                  your buffs on them (heals over time,
--                                     shields, long buffs)
--   debuffs, debuffCount              the debuffs the game's raid frames
--                                     would show
--   dispel, dispelCount               debuffs that can be dispelled
--   size                              the debuff icons (buffs about 85%)
--   highlight                         the frame edged in the dispel colour
--   tooltips                          icons take the pointer and show the
--                                     aura's tooltip (off: no tooltips;
--                                     @mouseover macros work either way
--                                     on party frames)
--   dispelBy                          "me" (your spells) or "anyone" in the
--                                     group, for the dispel row and highlight
-- raidTools: the game's raid tools panel (CompactRaidFrameManager: raid
-- markers, ready check, role check). Fathom has no panel of its own, so it
-- stays the game's unless the player hides it.
ns.DEFAULTS = {
    party = {
        enabled = true, hideGame = true,
        showPlayer = true, showSolo = false, sortByRole = true,
        growth = "down", spacing = 4,
        width = 120, height = 44, showPower = true, powerHeight = 6,
        showName = true, showRole = true, showRaidIcon = true, showLeader = true,
        auras = { buffs = true, buffCount = 3, debuffs = true, debuffCount = 3, dispel = true, dispelCount = 2,
            size = 20, highlight = true, dispelBy = "me", tooltips = true },
    },
    raid = {
        enabled = true, hideGame = true,
        sortBy = "group", growth = "down", groupsPerLine = 4, spacing = 2, groupSpacing = 6,
        width = 72, height = 36, showPower = false, powerHeight = 4,
        showName = true, nameLength = 6, showRole = true, showRaidIcon = true, showLeader = true,
        auras = { buffs = true, buffCount = 2, debuffs = true, debuffCount = 2, dispel = true, dispelCount = 1,
            size = 14, highlight = true, dispelBy = "me", tooltips = true },
    },
    raidTools = { enabled = false, hideGame = false },
    classColours = true, -- health in class colour
    heals = true, splitHeals = false, absorbs = true, healAbsorbs = true, -- 3.3, party and raid
    rangeFade = true, rangeAlpha = 40, readyCheck = true, statusIcons = true, -- 3.5, party and raid
}

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the first frame is drawn (roadmap R3.1). A
-- third value true: a count, held to whole numbers.
ns.LIMITS = {
    ["party.spacing"] = { 0, 20 }, ["party.width"] = { 60, 300 }, ["party.height"] = { 20, 100 },
    ["party.powerHeight"] = { 2, 20 },
    ["raid.groupsPerLine"] = { 1, 8, true }, ["raid.spacing"] = { 0, 20 }, ["raid.groupSpacing"] = { 0, 40 },
    ["raid.width"] = { 30, 200 }, ["raid.height"] = { 16, 80 }, ["raid.powerHeight"] = { 2, 12 },
    ["raid.nameLength"] = { 0, 12, true },
    rangeAlpha = { 10, 90, true },
    -- Buffs and debuffs (3.4): at most 10 a row, as the game's container
    -- makes its buttons 10 at a time, so none is ever made in combat
    -- (Fathom/AuraRow.lua).
    ["party.auras.size"] = { 10, 36 }, ["raid.auras.size"] = { 8, 28 },
}
for _, kind in ipairs({ "party", "raid" }) do
    for _, k in ipairs({ "buffCount", "debuffCount", "dispelCount" }) do
        ns.LIMITS[kind .. ".auras." .. k] = { 1, 10, true }
    end
end

ns.host = Fathom.NewHost("Group", { defaults = ns.DEFAULTS, limits = ns.LIMITS })

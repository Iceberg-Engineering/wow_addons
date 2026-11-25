-- Fathom_DataBars: XP and reputation bars (roadmap 4.3), the micro menu
-- and the bag bar (4.4), an honor bar (5.9). Three bars of Fathom's own,
-- each moved in Edit Mode, updated only on the game's XP, reputation and
-- honor events (no polling).
-- The game's status bars (the ones at the bottom of the screen) can be
-- Fathom's, the game's, both or hidden, one choice for all three (DESIGN.md,
-- "Hiding the Blizzard frames Fathom replaces"). The micro menu and bag
-- bar are the game's own buttons moved into bars of Fathom's (Buttons.lua,
-- MicroBags.lua). Settings follow the active profile.

local _, ns = ...

-- Text on a bar:
--   percent    27%
--   value      12,345 / 45,000
--   remaining  32,655 to go
--   full       12,345 / 45,000 (27%)
--   none       nothing
local function bar(width, text)
    return { show = true, width = width, height = 10, text = text }
end

-- enabled (Fathom's bars show) and hideGame (the game's status bars are
-- hidden): the four-way choice (Fathom/Which.lua). With the module on,
-- both show by default (roadmap R4.3): the game's bars also carry
-- artifact, azerite and house favor, which Fathom doesn't draw (and honor,
-- Fathom's off by default), so hiding them is the player's choice. A saved "hidden" from before keeps hiding
-- them (Fathom/DB.lua, migration 3).
ns.DEFAULTS = {
    enabled = true, hideGame = false,
    xp = bar(236, "percent"),
    rep = bar(236, "percent"),
    honor = bar(236, "percent"),
}
ns.DEFAULTS.xp.rested = true     -- rested XP as a lighter part past the fill
ns.DEFAULTS.xp.hideAtMax = true  -- no bar at the highest level, or while XP gain is off
ns.DEFAULTS.xp.quest = "off"     -- quest XP past the fill (5.10): "off", "done" (ready to turn in) or "all"
ns.DEFAULTS.rep.showName = true  -- the faction's name before the text
-- Honor (roadmap 5.9): off until ticked. The game shows its honor bar only
-- in battlegrounds and world PvP (or with honor watched), so a new bar of
-- Fathom's is the player's pick, not a default.
ns.DEFAULTS.honor.show = false

-- The micro menu and the bag bar: the game's own buttons, moved into a bar
-- of Fathom's (enabled), left to the game, or hidden (hideGame without
-- enabled); there is no "both" (Which.NO_BOTH). perRow buttons to a row
-- (1 makes a column), scale in percent, spacing in pixels, fade: faint
-- until the mouse is over a button.
local function buttons(perRow, spacing)
    return { enabled = true, hideGame = true, perRow = perRow, scale = 100, spacing = spacing, fade = false }
end
ns.DEFAULTS.micro = buttons(14, 0) -- one row (the game has 9 to 13 micro buttons)
ns.DEFAULTS.bags = buttons(8, 4)

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the first bar is drawn (roadmap R3.1). The
-- micro menu has 9 to 13 buttons on a client, the bag bar up to 8.
ns.LIMITS = {}
for _, key in ipairs({ "xp", "rep", "honor" }) do
    ns.LIMITS[key .. ".width"] = { 80, 1200 }
    ns.LIMITS[key .. ".height"] = { 4, 30 }
end
for key, most in pairs({ micro = 14, bags = 8 }) do
    ns.LIMITS[key .. ".perRow"] = { 1, most, true } -- true: a count, whole numbers
    ns.LIMITS[key .. ".scale"] = { 50, 200 }
    ns.LIMITS[key .. ".spacing"] = { 0, 12 }
end

ns.host = Fathom.NewHost("DataBars", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
ns.L = ns.host.L

-- Not secret, and not nil. XP and reputation are not secret today; they
-- are still read through this check, so a value the game one day hides is
-- never compared or used in maths.
ns.readable = Fathom.Secret.Readable

-- A readable number, or nil.
ns.number = Fathom.Secret.Number

-- Call a game function that may be missing on this client, or may error:
-- its results, or nothing.
local function after(ok, ...)
    if ok then return ... end
end
function ns.call(fn, ...)
    if type(fn) ~= "function" then return end
    return after(pcall(fn, ...))
end

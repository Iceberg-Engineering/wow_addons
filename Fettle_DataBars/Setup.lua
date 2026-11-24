-- Fettle_DataBars: XP and reputation bars (roadmap 4.3). Two bars of
-- Fettle's own, each moved in Edit Mode, updated only on the game's XP and
-- reputation events (no polling). The game's status bars (the ones at the
-- bottom of the screen) can be Fettle's, the game's, both or hidden, one
-- choice for both (DESIGN.md, "Hiding the Blizzard frames Fettle
-- replaces"). Settings follow the active profile. The micro menu and bag
-- bar are roadmap 4.4.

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

-- enabled (Fettle's bars show) and hideGame (the game's status bars are
-- hidden): the four-way choice (Fettle/Which.lua). With the module on,
-- Fettle's bars show in place of the game's.
ns.DEFAULTS = {
    enabled = true, hideGame = true,
    xp = bar(236, "percent"),
    rep = bar(236, "percent"),
}
ns.DEFAULTS.xp.rested = true     -- rested XP as a lighter part past the fill
ns.DEFAULTS.xp.hideAtMax = true  -- no bar at the highest level, or while XP gain is off
ns.DEFAULTS.rep.showName = true  -- the faction's name before the text

ns.host = Fettle.NewHost("DataBars", { defaults = ns.DEFAULTS })
ns.L = ns.host.L

-- Not secret, and not nil. XP and reputation are not secret today; they
-- are still read through this check, so a value the game one day hides is
-- never compared or used in maths.
function ns.readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v)) -- secret-ok
end

-- A readable number, or nil.
function ns.number(v)
    if ns.readable(v) and type(v) == "number" then return v end
    return nil
end

-- Call a game function that may be missing on this client, or may error:
-- its results, or nothing.
local function after(ok, ...)
    if ok then return ... end
end
function ns.call(fn, ...)
    if type(fn) ~= "function" then return end
    return after(pcall(fn, ...))
end

-- Fathom_Skins: gives the game's own panels Fathom's theme (roadmap 4.5 to
-- 4.11). A skin never replaces, moves or scales a game frame: it restyles
-- it in place, and switching it off brings the game's look back without a
-- /reload (DESIGN.md, "Skins"). Each skin is on or off on its own;
-- settings follow the active profile.
--
-- Files:
--   Setup.lua    the host, the settings, small helpers
--   Style.lua    the restyling kit every skin uses (fonts, colours, dimmed
--                textures, backdrops, bars); it remembers what it changed,
--                so the game's look can come back
--   Skins.lua    the skin registry: on and off, load-on-demand targets,
--                theme and profile changes, hooks
--   Tracker.lua  the quest tracker skin (4.5)
--   Talents.lua  the talent window skin (4.8): outer chrome only
--   MapFocus.lua one quest on the world map: other icons fade while a
--                quest is highlighted in the map's quest log (R4.11)
--   WorldMap.lua the world map skin, coordinates and windowed map (4.6)
--   Character.lua the character panel skin (4.7)
--   Spellbook.lua the spellbook skin (4.9): inside the spellbook page only
--   Loot.lua     the loot window and roll frames skin (4.10)
--   Alerts.lua   the error and alert text skin (4.11)
--   Auras.lua    your buffs and debuffs: the game's icons restyled (2.9)
--   DamageMeter.lua the game's damage meter: windows, header and bars (5.5)
--   Page.lua     the settings page and the first refresh

local _, ns = ...

-- One table per skin, keyed by its id. A new skin adds its line here.
ns.DEFAULTS = {
    -- The tracker's one choice: Fathom's look, the game's or hidden (Tracker.lua).
    tracker = { enabled = true, hideGame = false },
    talents = { enabled = true },
    -- coords, windowed and questFocus work whether the theme is on or off
    -- (WorldMap.lua, MapFocus.lua).
    worldmap = { enabled = true, coords = true, windowed = false, questFocus = true },
    character = { enabled = true, quality = true },
    spellbook = { enabled = true },
    loot = { enabled = true },
    -- Each frame's choice (Fathom's, the game's or hidden: enabled and
    -- hideGame); enabled follows them (Alerts.lua). errorsY: px up.
    alerts = {
        enabled = true, errorsY = 0,
        errors = { enabled = true, hideGame = false },
        raid = { enabled = true, hideGame = false },
        toasts = { enabled = true, hideGame = false },
    },
    -- Each frame's choice as for alerts (Auras.lua).
    auras = {
        enabled = true,
        buffs = { enabled = true, hideGame = false },
        debuffs = { enabled = true, hideGame = false },
    },
    damagemeter = { enabled = true },
}

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the first skin draws (roadmap R3.1).
-- alerts.errorsY: how far the error text may move, down to well past the
-- middle of the smallest screen (768 high), up to 12 px under the top
-- edge (it is 60 high and anchored by its top); whole pixels.
ns.LIMITS = { ["alerts.errorsY"] = { -400, 110, true } }

ns.host = Fathom.NewHost("Skins", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
ns.L = ns.host.L

-- Not secret, and not nil.
ns.readable = Fathom.Secret.Readable

-- Run fn(...) protected: an error goes to the error handler and nothing
-- else stops. A skin's hooks run right after the game's own code, which
-- must never see an error of ours.
function ns.safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler()
        if handler then handler(err) end
    end
    return ok
end

-- Fettle_Minimap: the minimap (roadmap 4.1). Fettle keeps the game's own
-- Minimap frame (nothing else can draw the map) and gives it a home: a
-- frame of its own that moves in Edit Mode, a square or round shape, a
-- themed border, and its own clock, coordinates, zone text and indicators.
-- Every piece of the game's minimap (zone text, clock, calendar, tracking,
-- mail and the rest) can be Fettle's, the game's, both or hidden (DESIGN.md,
-- "Hiding the Blizzard frames Fettle replaces"). Addon buttons
-- (LibDBIcon) gather in a drawer. Settings follow the active profile.

local _, ns = ...

-- The game's minimap pieces. game: where the game keeps each one, as
-- global names or paths from a global ("MinimapCluster.ZoneTextButton");
-- whichever exist on this client are used (modern and classic-style
-- clients name them differently). Read only: Fettle never writes a field
-- on these frames.
--   fettle   Fettle has its own version of the piece
--   move     Fettle's version is the game's frame, moved (the map itself,
--            the addon menu): there is no "both", and Fettle's never hides it
--   (every piece has a Fettle version, so each is Fettle's, the game's,
--   both or hidden, or with move Fettle's, the game's or hidden)
--   noun     for the reload note (Fettle.Which); plural: the noun is plural
--   veil     the game's frame is hidden where it is (the core's Veil:
--            alpha 0, no mouse), never moved: its own code calls methods
--            on its parent (the mail icon's OnEvent runs
--            self:GetParent():Layout() on MinimapCluster.IndicatorFrame,
--            Blizzard_Minimap/Mainline/Minimap.lua), which Fettle's hidden
--            frame does not have
ns.PIECES = {
    { key = "map", label = "Minimap shown", fettle = true, move = true, noun = "minimap",
        game = { "MinimapCluster" },
        tip = "{name}'s: the game's map in {name}'s frame, which moves in Edit Mode, with its shape and size. The game's: the minimap as the game has it. Neither hides the minimap and everything on it, {name}'s button and the addon menu too: then /fettle, or Esc, then Options, AddOns, {name}, opens these settings." },
    { key = "border", label = "Border", fettle = true, noun = "border",
        game = { "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture", "MinimapNorthTag", "MinimapCluster.BorderTop" },
        tip = "{name}'s border follows your theme and shows on {name}'s minimap. The game's is its round frame and compass." },
    { key = "zoom", label = "Zoom", fettle = true, noun = "zoom buttons", plural = true,
        game = { "Minimap.ZoomIn", "Minimap.ZoomOut", "MinimapZoomIn", "MinimapZoomOut" },
        tip = "{name}'s zooms with the mouse wheel over the map. The game's are its plus and minus buttons." },
    { key = "zone", label = "Zone name", fettle = true, noun = "zone name",
        game = { "MinimapCluster.ZoneTextButton", "MinimapZoneTextButton" },
        tip = "{name}'s sits at the top of the map, coloured by whether the zone is friendly, contested or hostile." },
    { key = "difficulty", label = "Instance difficulty", fettle = true, noun = "difficulty flag",
        game = { "MinimapCluster.InstanceDifficulty", "MiniMapInstanceDifficulty", "GuildInstanceDifficulty", "MiniMapChallengeMode" },
        tip = "{name}'s names the difficulty in words at the top left of the map while you are in an instance." },
    { key = "clock", label = "Clock", fettle = true, noun = "clock",
        game = { "TimeManagerClockButton" },
        tip = "{name}'s sits at the bottom of the map. Click it for the game's clock and alarm settings." },
    { key = "calendar", label = "Calendar", fettle = true, noun = "calendar button",
        game = { "GameTimeFrame" },
        tip = "{name}'s shows today's date and lights up when you have an invitation. Click it to open the calendar." },
    { key = "tracking", label = "Tracking", fettle = true, noun = "tracking button",
        game = { "MinimapCluster.Tracking", "MiniMapTracking", "MiniMapTrackingFrame", "MiniMapTrackingButton" },
        tip = "{name}'s is a small button on the map that lists what you can track." },
    { key = "mail", label = "New mail", fettle = true, noun = "mail icon", veil = true,
        game = { "MinimapCluster.IndicatorFrame.MailFrame", "MiniMapMailFrame" },
        tip = "{name}'s shows a letter on the map when mail is waiting. Point at it to see who sent it." },
    { key = "compartment", label = "Addon menu", fettle = true, move = true, noun = "addon menu",
        game = { "AddonCompartmentFrame" },
        tip = "{name}'s: the game's addon menu moves next to {name}'s addon drawer. The game's: it stays where the game puts it. Neither hides it, and {name}'s entry in it: /fettle still opens these settings." },
    { key = "landing", label = "Expansion button", fettle = true, noun = "expansion button",
        game = { "ExpansionLandingPageMinimapButton" },
        tip = "{name}'s is a small button on the map that shows when the game's would and does what the game's does." },
    -- Only on classic-style clients; skipped where the game has none.
    { key = "worldmap", label = "World map button", fettle = true, noun = "world map button",
        game = { "MiniMapWorldMapButton" },
        tip = "{name}'s is a small button on the map that does what the game's does." },
}
ns.PIECE = {}
for _, p in ipairs(ns.PIECES) do ns.PIECE[p.key] = p end

-- enabled: Fettle's version shows; hideGame: the game's is hidden (the
-- four-way choice, Fettle.Which). With the module on, Fettle's map and
-- pieces show in place of the game's.
local function piece(fettle)
    return { enabled = fettle, hideGame = fettle }
end

ns.DEFAULTS = {
    map = piece(true), border = piece(true), zoom = piece(true), zone = piece(true), difficulty = piece(true),
    clock = piece(true), calendar = piece(true), tracking = piece(true), mail = piece(true),
    compartment = piece(true), landing = piece(true), worldmap = piece(true),
    shape = "square", -- "square" or "round"
    size = 180,       -- Fettle's map, in pixels before its Edit Mode scale
    clock24 = true,   -- 14:05 rather than 2:05 PM
    realmTime = false, -- the server's time rather than your computer's
    coords = { enabled = true, decimals = 1 },
    drawer = {
        enabled = true, -- gather addon buttons into Fettle's drawer
        perRow = 4,
        keep = { ["*"] = false }, -- [button name] = true: stays on the minimap
    },
}

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the map is first drawn (roadmap R3.1).
-- A third value true: a count, held to whole numbers.
ns.LIMITS = { size = { 120, 300 }, ["coords.decimals"] = { 0, 2, true }, ["drawer.perRow"] = { 1, 8, true } }

ns.host = Fettle.NewHost("Minimap", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
ns.L = ns.host.L

-- Not secret, and not nil. Some minimap calls (position in an instance)
-- can be restricted.
ns.readable = Fettle.Secret.Readable

-- A game piece by path: "MinimapCluster.IndicatorFrame.MailFrame". Only
-- reads. Returns a frame or texture, or nil.
function ns.Resolve(path)
    local obj
    for part in path:gmatch("[^%.]+") do
        if obj == nil then
            obj = _G[part]
        else
            local ok, v = pcall(function() return obj[part] end)
            obj = ok and v or nil
        end
        if type(obj) ~= "table" then return nil end
    end
    if type(obj) == "table" and type(obj.SetParent) == "function" then return obj end
    return nil
end

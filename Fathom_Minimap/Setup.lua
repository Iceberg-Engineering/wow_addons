-- Fathom_Minimap: the minimap (roadmap 4.1). Fathom keeps the game's own
-- Minimap frame (nothing else can draw the map) and gives it a home: a
-- frame of its own that moves in Edit Mode, a square or round shape, a
-- themed border, and its own clock, coordinates, zone text and indicators.
-- Every piece of the game's minimap (zone text, clock, calendar, tracking,
-- mail and the rest) can be Fathom's, the game's, both or hidden (DESIGN.md,
-- "Hiding the Blizzard frames Fathom replaces"). Addon buttons
-- (LibDBIcon) gather in a drawer. Settings follow the active profile.

local _, ns = ...

-- The game's minimap pieces. game: where the game keeps each one, as
-- global names or paths from a global ("MinimapCluster.ZoneTextButton");
-- whichever exist on this client are used (modern and classic-style
-- clients name them differently). Read only: Fathom never writes a field
-- on these frames.
--   fathom   Fathom has its own version of the piece
--   move     Fathom's version is the game's frame, moved (the map itself,
--            the addon menu): there is no "both", and Fathom's never hides it
--   (every piece has a Fathom version, so each is Fathom's, the game's,
--   both or hidden, or with move Fathom's, the game's or hidden)
--   noun     for the reload note (Fathom.Which); plural: the noun is plural
--   veil     the game's frame is hidden where it is (the core's Veil:
--            alpha 0, no mouse), never moved: its own code calls methods
--            on its parent (the mail icon's OnEvent runs
--            self:GetParent():Layout() on MinimapCluster.IndicatorFrame,
--            Blizzard_Minimap/Mainline/Minimap.lua), which Fathom's hidden
--            frame does not have
ns.PIECES = {
    { key = "map", label = "Minimap shown", fathom = true, move = true, noun = "minimap",
        game = { "MinimapCluster" },
        tip = "{name}'s: the game's map in {name}'s frame, which moves in Edit Mode, with its shape and size. The game's: the minimap as the game has it. Neither hides the minimap and everything on it, {name}'s button and the addon menu too: then /fathom, or Esc, then Options, AddOns, {name}, opens these settings." },
    { key = "border", label = "Border", fathom = true, noun = "border",
        game = { "MinimapBorder", "MinimapBorderTop", "MinimapCompassTexture", "MinimapNorthTag", "MinimapCluster.BorderTop" },
        tip = "{name}'s border follows your theme and shows on {name}'s minimap. The game's is its round frame and compass." },
    { key = "zoom", label = "Zoom", fathom = true, noun = "zoom buttons", plural = true,
        game = { "Minimap.ZoomIn", "Minimap.ZoomOut", "MinimapZoomIn", "MinimapZoomOut" },
        tip = "{name}'s zooms with the mouse wheel over the map. The game's are its plus and minus buttons." },
    { key = "zone", label = "Zone name", fathom = true, noun = "zone name",
        game = { "MinimapCluster.ZoneTextButton", "MinimapZoneTextButton" },
        tip = "{name}'s sits at the top of the map, coloured by whether the zone is friendly, contested or hostile." },
    { key = "difficulty", label = "Instance difficulty", fathom = true, noun = "difficulty flag",
        game = { "MinimapCluster.InstanceDifficulty", "MiniMapInstanceDifficulty", "GuildInstanceDifficulty", "MiniMapChallengeMode" },
        tip = "{name}'s names the difficulty in words at the top left of the map while you are in an instance." },
    -- The game's own coordinates under the map (modern clients: the
    -- map coordinates checkbox in Options > Interface, cvar
    -- minimapShowPlayerCoords; not an Edit Mode setting;
    -- Blizzard_Minimap/Mainline/Minimap.xml, PlayerCoords in
    -- MinimapCluster.MinimapContainer, anchored under the Minimap). Its key
    -- is the coordinates' own settings (coords: enabled, decimals).
    { key = "coords", label = "Coordinates", fathom = true, noun = "coordinates", plural = true,
        game = { "MinimapCluster.MinimapContainer.PlayerCoords" },
        tip = "Where you are on the zone map. {name}'s sit above the clock; many instances don't give a position, and then none show. The game's sit under the map while the game's own option is on (Esc, Options, Interface, map coordinates)." },
    { key = "clock", label = "Clock", fathom = true, noun = "clock",
        game = { "TimeManagerClockButton" },
        tip = "{name}'s sits at the bottom of the map. Click it for the game's clock and alarm settings." },
    { key = "calendar", label = "Calendar", fathom = true, noun = "calendar button",
        game = { "GameTimeFrame" },
        tip = "{name}'s shows today's date and lights up when you have an invitation. Click it to open the calendar." },
    { key = "tracking", label = "Tracking", fathom = true, noun = "tracking button",
        game = { "MinimapCluster.Tracking", "MiniMapTracking", "MiniMapTrackingFrame", "MiniMapTrackingButton" },
        tip = "{name}'s is a small button on the map that lists what you can track." },
    { key = "mail", label = "New mail", fathom = true, noun = "mail icon", veil = true,
        game = { "MinimapCluster.IndicatorFrame.MailFrame", "MiniMapMailFrame" },
        tip = "{name}'s shows a letter on the map when mail is waiting. Point at it to see who sent it." },
    { key = "compartment", label = "Addon menu", fathom = true, move = true, noun = "addon menu",
        game = { "AddonCompartmentFrame" },
        tip = "{name}'s: the game's addon menu moves next to {name}'s addon drawer. The game's: it stays where the game puts it. Neither hides it, and {name}'s entry in it: /fathom still opens these settings." },
    { key = "landing", label = "Expansion button", fathom = true, noun = "expansion button",
        game = { "ExpansionLandingPageMinimapButton" },
        tip = "{name}'s is a small button on the map that shows when the game's would and does what the game's does." },
    -- Only on classic-style clients; skipped where the game has none.
    { key = "worldmap", label = "World map button", fathom = true, noun = "world map button",
        game = { "MiniMapWorldMapButton" },
        tip = "{name}'s is a small button on the map that does what the game's does." },
}
ns.PIECE = {}
for _, p in ipairs(ns.PIECES) do ns.PIECE[p.key] = p end

-- enabled: Fathom's version shows; hideGame: the game's is hidden (the
-- four-way choice, Fathom.Which). With the module on, Fathom's map and
-- pieces show in place of the game's.
local function piece(fathom)
    return { enabled = fathom, hideGame = fathom }
end

ns.DEFAULTS = {
    map = piece(true), border = piece(true), zoom = piece(true), zone = piece(true), difficulty = piece(true),
    clock = piece(true), calendar = piece(true), tracking = piece(true), mail = piece(true),
    compartment = piece(true), landing = piece(true), worldmap = piece(true),
    shape = "square", -- "square" or "round"
    size = 180,       -- Fathom's map, in pixels before its Edit Mode scale
    clock24 = true,   -- 14:05 rather than 2:05 PM
    realmTime = false, -- the server's time rather than your computer's
    coords = { enabled = true, hideGame = true, decimals = 1 },
    -- Frame rate, latency and the lowest durability of your gear, down the
    -- top left of the map (or where position says). Each off until the
    -- player turns it on.
    stats = {
        fps = false,
        latency = false,
        latencyShow = "world", -- "world", "home" or "both"
        durability = false,
        warn = 20, -- durability blinks below this percent
        -- "topleft", "topright", "bottomleft", "bottomright" or "below"
        -- (under the map); anything else is the top left (Info.lua).
        position = "topleft",
    },
    drawer = {
        enabled = true, -- gather addon buttons into Fathom's drawer
        perRow = 4,
        keep = { ["*"] = false }, -- [button name] = true: stays on the minimap
    },
}

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the map is first drawn (roadmap R3.1).
-- A third value true: a count, held to whole numbers.
ns.LIMITS = { size = { 120, 300 }, ["coords.decimals"] = { 0, 2, true }, ["drawer.perRow"] = { 1, 8, true },
    ["stats.warn"] = { 5, 50, true } }

ns.host = Fathom.NewHost("Minimap", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
ns.L = ns.host.L

-- Not secret, and not nil. Some minimap calls (position in an instance)
-- can be restricted.
ns.readable = Fathom.Secret.Readable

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

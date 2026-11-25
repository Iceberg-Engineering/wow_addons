-- Fathom_Minimap: puts it together. Applies the settings (now, and on
-- profile and theme changes), registers the map with Edit Mode, follows the
-- game's load-on-demand minimap parts and other addons' buttons, and
-- registers the settings page.

local _, ns = ...
local host = ns.host
local L = ns.L

local Map, Info, Drawer, Hide = ns.Map, ns.Info, ns.Drawer, ns.Hide

-- Hide a game piece? Its own choice, except where Fathom's version is the
-- game's frame moved (the map, the addon menu): Fathom's never hides it.
local function hideGame(db, p)
    local s = db[p.key]
    if p.move then return s.hideGame and not s.enabled end
    return s.hideGame and true or false
end

local function hidePieces(db)
    local hide = {}
    for _, p in ipairs(ns.PIECES) do hide[p.key] = hideGame(db, p) end
    Hide.Apply(hide)
end

local function apply()
    local db = host:GetDB()
    Map.Apply(db)
    Map.SetWheel(db.zoom.enabled)
    Info.Apply(db)
    Drawer.Apply(db)
    Info.LayoutStats() -- after the drawer button takes its size
    hidePieces(db)
end
ns.Apply = apply

host:AddMovable(Map.holder, "map", { label = L["Minimap"], point = "TOPRIGHT", x = -24, y = -24 })

apply()
host:On("PROFILE_CHANGED", apply)
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:On("THEME_CHANGED", function()
    Info.Style()
    Info.UpdateAll()
    Drawer.Style()
    Info.LayoutStats()
end)
-- The game's colour-blind mode adds the zone's state in words.
host:On("COLOURBLIND_CHANGED", function() Info.UpdateZone() end)

-- Parts of the game's minimap that load later (its clock, the map some
-- zones use) and addons that make buttons as they load.
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == "Blizzard_TimeManager" then
            hidePieces(host:GetDB())
        elseif name == "Blizzard_HybridMinimap" then
            Map.HybridLoaded()
        end
    end
    Drawer.ScanSoon()
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local Which = Fathom.Which

-- Fathom's button sits on the map, and Fathom's entry in the addon menu:
-- the core asks whether either is hidden, and after a change to either
-- says how to reach Fathom when that change took the last way away
-- (roadmap R4.3): the ways are read before the setting changes.
local Button = Fathom.MinimapButton
Button.SetCover(function()
    local db = host:GetDB()
    return hideGame(db, ns.PIECE.map), hideGame(db, ns.PIECE.compartment)
end)
local WAY = { map = true, compartment = true }
local function change(key, fn)
    if not WAY[key] then return fn() end
    local had = Button.AnyWayBack()
    fn()
    Button.SayWayBack(had)
end

-- A piece's choice, as Which.Entry and Which.Needs take it.
local function piece(key)
    local p = ns.PIECE[key]
    return {
        label = L[p.label], tip = L[p.tip], noun = L[p.noun], plural = p.plural, host = host, apply = apply,
        settings = function() return host:GetDB()[key] end,
        -- Fathom puts the game's pieces back without a reload.
        wasHidden = function() return false end,
        noBoth = p.move,
    }
end
local function which(key)
    local e = Which.Entry(piece(key))
    local set = e.set
    e.set = function(v) change(key, function() set(v) end) end
    return e
end
function ns.Which(key) return Which.Get(host:GetDB()[key]) end
function ns.SetWhich(key, v)
    local p = ns.PIECE[key]
    change(key, function()
        Which.Change({ settings = function() return host:GetDB()[key] end, apply = apply, host = host, noun = p.noun, plural = p.plural,
            wasHidden = function() return false end }, v)
    end)
end

local PICK = { value = "", text = L["Pick a button"] }

-- A setting that matters only while one of the stats lines is on: greyed
-- out, saying so, while it is off.
local function statNeeds(key, label, e)
    e.enabledWhen = function() return host:GetDB().stats[key] == true end
    e.whyNot = L["Only while \"%s\" is on."]:format(label)
    return e
end
-- One that matters while any of them is on.
local function anyStat(e)
    e.enabledWhen = function()
        local s = host:GetDB().stats
        return s.fps == true or s.latency == true or s.durability == true
    end
    e.whyNot = L["Only while frame rate, latency or durability is on."]
    return e
end

-- The sliders' ranges are ns.LIMITS (Setup.lua).
local options = {
    { type = "text", text = L["Move the minimap in Edit Mode (Esc, then Edit Mode). The minimap itself and the addon menu can be {name}'s, the game's or hidden: there is only one of each, so not both. Every other piece can be {name}'s, the game's, both or hidden. Settings follow your profile."] },
    { type = "tab", text = L["Map"] },
    which("map"),
    -- Greyed out with the game's minimap or hidden (Which.Needs).
    Which.Needs(piece("map"), { type = "dropdown", label = L["Shape"], key = "shape",
        choices = { { value = "square", text = L["Square"] }, { value = "round", text = L["Round"] } },
        tip = L["The shape of {name}'s minimap. Other addons' minimap buttons follow it."] }),
    Which.Needs(piece("map"), { type = "slider", label = L["Size"], key = "size", step = 5 }),
    which("border"),
    which("zoom"),
    { type = "tab", text = L["Text"] },
    which("zone"),
    which("difficulty"),
    which("clock"),
    Which.Needs(piece("clock"), { type = "toggle", label = L["24-hour clock"], key = "clock24" }),
    Which.Needs(piece("clock"), { type = "toggle", label = L["Realm time instead of your computer's"], key = "realmTime" }),
    { type = "toggle", label = L["Coordinates"], key = "coords.enabled",
        tip = L["Where you are on the zone map. Many instances don't give a position, and then none shows."] },
    -- Greyed out while coordinates are off.
    Which.Needs({ label = L["Coordinates"], toggle = true, settings = function() return host:GetDB().coords end },
        { type = "slider", label = L["Coordinate decimals"], key = "coords.decimals", step = 1 }),
    -- Frame rate, latency and durability (roadmap 5.1), down the top left
    -- of the map or where Position puts them; each off until turned on.
    { type = "tab", text = L["Status"] },
    { type = "toggle", label = L["Frame rate"], key = "stats.fps",
        tip = L["Frames per second, on the map (Position below says where). It updates once a second while the map shows."] },
    { type = "toggle", label = L["Latency"], key = "stats.latency",
        tip = L["How long the game server takes to answer you, in milliseconds (ms). It updates once a second while the map shows."] },
    statNeeds("latency", L["Latency"], { type = "dropdown", label = L["Latency shown"], key = "stats.latencyShow",
        choices = {
            { value = "world", text = L["World (fighting, other players)"] },
            { value = "home", text = L["Home (chat, auction house, friends)"] },
            { value = "both", text = L["Both: home / world"] },
        },
        tip = L["The game keeps two connections. World is the one that matters in a fight."] }),
    { type = "toggle", label = L["Durability"], key = "stats.durability",
        tip = L["How worn your most damaged piece of gear is, as a percent, with a repair icon. Nothing shows when none of your gear can wear out."] },
    statNeeds("durability", L["Durability"], { type = "slider", label = L["Blink below this durability (%)"], key = "stats.warn", step = 1,
        tip = L["Below this, the durability turns red and blinks, so you know to repair soon."] }),
    anyStat({ type = "dropdown", label = L["Position"], key = "stats.position",
        choices = {
            { value = "topleft", text = L["Top left"] },
            { value = "topright", text = L["Top right"] },
            { value = "bottomleft", text = L["Bottom left"] },
            { value = "bottomright", text = L["Bottom right"] },
            { value = "below", text = L["Below the minimap"] },
        },
        tip = L["Where frame rate, latency and durability show: a corner of the map, beside the buttons there, or in a row under the map."] }),
    { type = "tab", text = L["Icons"] },
    which("calendar"),
    which("tracking"),
    which("mail"),
    which("landing"),
    { type = "tab", text = L["Addon buttons"] },
    { type = "toggle", label = L["Gather addon buttons into a drawer"], key = "drawer.enabled",
        tip = L["Buttons other addons put on the minimap move into a drawer that opens from a small button on the map. They move after combat if you are fighting."] },
    { type = "slider", label = L["Buttons per row"], key = "drawer.perRow", step = 1 },
    which("compartment"),
    { type = "dropdown", label = L["Keep a button on the minimap"],
        tip = L["The button leaves the drawer and goes back on the minimap."],
        choices = function()
            local out = { PICK }
            for _, name in ipairs(Drawer.InDrawer()) do out[#out + 1] = { value = name, text = Drawer.Pretty(name) } end
            return out
        end,
        get = function() return "" end,
        set = function(v) Drawer.Keep(v, true) end },
    { type = "dropdown", label = L["Put a kept button back in the drawer"],
        choices = function()
            local out = { PICK }
            for _, name in ipairs(Drawer.Kept()) do out[#out + 1] = { value = name, text = Drawer.Pretty(name) } end
            return out
        end,
        get = function() return "" end,
        set = function(v) Drawer.Keep(v, false) end },
}

-- The world map button: only on clients that have the game's (classic-style).
if #Hide.Frames("worldmap") > 0 then
    for i, e in ipairs(options) do
        if e.label == L[ns.PIECE.landing.label] then
            table.insert(options, i + 1, which("worldmap"))
            break
        end
    end
end

host:AddSettingsPage({
    title = L["Minimap"],
    options = options,
    onChange = function() apply() end,
})

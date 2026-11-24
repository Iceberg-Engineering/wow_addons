-- Fettle_Minimap: puts it together. Applies the settings (now, and on
-- profile and theme changes), registers the map with Edit Mode, follows the
-- game's load-on-demand minimap parts and other addons' buttons, and
-- registers the settings page.

local _, ns = ...
local host = ns.host
local L = ns.L

local Map, Info, Drawer, Hide = ns.Map, ns.Info, ns.Drawer, ns.Hide

-- Hide a game piece? Its own choice, except where Fettle's version is the
-- game's frame moved (the map, the addon menu): Fettle's never hides it.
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

local Which = Fettle.Which

-- Fettle's button sits on the map, and Fettle's entry in the addon menu:
-- the core asks whether either is hidden, and after a change to either
-- says how to reach Fettle when that change took the last way away
-- (roadmap R4.3): the ways are read before the setting changes.
local Button = Fettle.MinimapButton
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
        -- Fettle puts the game's pieces back without a reload.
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

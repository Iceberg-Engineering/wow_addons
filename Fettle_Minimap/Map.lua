-- Fettle_Minimap: Fettle's map. The game's Minimap frame stays the game's
-- (same parent, same events); Fettle anchors it into a frame of its own
-- that moves in Edit Mode (host:AddMovable), sizes it and masks it square
-- or round. Everything that changes the Minimap frame runs out of combat
-- (the combat queue) and only through its own methods; letting go puts
-- back its anchors, size and round mask.
--
-- Other addons ask GetMinimapShape() where to put their buttons; Fettle
-- answers "SQUARE" while its map is square, and whatever answered before
-- otherwise. A GetMinimapShape the game itself defines is never replaced.

local _, ns = ...
local host = ns.host

local Map = {}
ns.Map = Map

Map.SQUARE_MASK = "Interface\\ChatFrame\\ChatFrameBackground"
Map.ROUND_MASK = "Textures\\MinimapMask"
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local WHITE = "Interface\\Buttons\\WHITE8x8"

local Kit = host:Kit()

-- The frame the map sits in. Hidden unless the map is Fettle's.
local holder = CreateFrame("Frame", "FettleMinimapHolder", UIParent)
holder:SetFrameStrata("BACKGROUND")
holder:SetSize(ns.DEFAULTS.size, ns.DEFAULTS.size)
holder:Hide()
Map.holder = holder
-- Square: a background and a 1px border. Round: a disc a pixel larger,
-- behind the map, as its edge.
holder.bg = Kit.Fill(holder, "bg", "BACKGROUND")
holder.bg:SetAllPoints()
holder.edge = Kit.Border(holder, "line2")
holder.ring = Kit.dot(holder, DISC, ns.DEFAULTS.size + 2, "line2", "BACKGROUND", 1)
holder.ring:SetPoint("CENTER")
holder.disc = Kit.dot(holder, DISC, ns.DEFAULTS.size, "bg", "BACKGROUND", 2)
holder.disc:SetPoint("CENTER")
holder.square = { holder.bg, holder.edge[1], holder.edge[2], holder.edge[3], holder.edge[4] }

Map.state = { taken = false, square = false, gameSize = nil, masked = false }
local state = Map.state

-- The map's size in its own units: the holder's size in screen space,
-- whatever the scales of the holder (Edit Mode) and the game's frames
-- around the map (the game's own Edit Mode minimap size).
local function mapSize(size)
    local ok, ratio = pcall(function()
        local mine = holder:GetEffectiveScale()
        local theirs = Minimap:GetEffectiveScale()
        if type(mine) ~= "number" or type(theirs) ~= "number" or theirs <= 0 or mine <= 0 then return 1 end
        return mine / theirs
    end)
    return size * ((ok and ratio) or 1)
end
Map.Size = mapSize

local function place(f)
    local size = host:GetDB().size
    f:ClearAllPoints()
    f:SetPoint("CENTER", holder, "CENTER", 0, 0)
    local s = mapSize(size)
    f:SetSize(s, s)
end

-- Other addons' buttons (and Fettle's own) follow the new shape: Fettle's
-- button is placed again, and LibDBIcon places the buttons kept on the
-- minimap (Drawer.ShapeChanged).
local function shapeChanged()
    local button = Fettle.MinimapButton
    if button and button.Refresh then pcall(button.Refresh) end
    if ns.Drawer and ns.Drawer.ShapeChanged then ns.Drawer.ShapeChanged() end
end

local function setMask(square)
    Minimap:SetMaskTexture(square and Map.SQUARE_MASK or Map.ROUND_MASK)
    -- The map some zones draw instead (Blizzard_HybridMinimap).
    local hybrid = _G.HybridMinimap
    if type(hybrid) == "table" then
        pcall(function()
            hybrid.MapCanvas:SetUseMaskTexture(false)
            hybrid.CircleMask:SetTexture(square and WHITE or Map.ROUND_MASK)
            hybrid.MapCanvas:SetUseMaskTexture(true)
        end)
    end
end

local function style(db)
    local square = db.shape ~= "round"
    for _, t in ipairs(holder.square) do t:SetShown(square and db.border.enabled) end
    holder.bg:SetShown(square)
    holder.ring:SetShown(not square and db.border.enabled)
    holder.disc:SetShown(not square)
    holder.ring:SetSize(db.size + 2, db.size + 2)
    holder.disc:SetSize(db.size, db.size)
end

-- Map: Fettle's frame (true) or the game's (false). Runs out of combat:
-- Fettle's secure expansion and world map buttons sit on the map, which
-- sits in the holder, so in combat sizing or anchoring that chain is
-- blocked. Only the textures change at once.
function Map.Apply(db)
    style(db)
    local fettle = db.map.enabled
    host:RunOutOfCombat(function()
        holder:SetSize(db.size, db.size)
        holder:SetShown(fettle)
        local square = fettle and db.shape ~= "round"
        local cluster = ns.Resolve("MinimapCluster")
        if fettle then
            if not state.taken then
                state.gameSize = { Minimap:GetSize() }
                -- The game's minimap area, empty now, must not take clicks
                -- at the top right of the screen.
                if cluster then
                    state.clusterMouse = cluster:IsMouseEnabled()
                    cluster:EnableMouse(false)
                end
            end
            state.taken = true
            ns.Anchor.Take(Minimap, "map", place)
            setMask(square)
            state.masked = true
        elseif state.taken then
            state.taken = false
            ns.Anchor.Give(Minimap)
            local s = state.gameSize
            if s and s[1] and s[2] then Minimap:SetSize(s[1], s[2]) end
            if state.masked then setMask(false) end
            state.masked = false
            if cluster and state.clusterMouse ~= nil then cluster:EnableMouse(state.clusterMouse) end
            state.clusterMouse = nil
        end
        if square ~= state.square then
            state.square = square
            shapeChanged()
        end
    end, "map")
end

-- A scale changed: the holder's (Fettle's Edit Mode) or one of the game's
-- frames the map sits in (the game's Edit Mode minimap size, on
-- MinimapCluster.MinimapContainer and the cluster): size the map to match.
local function rescaled()
    if state.taken then ns.Anchor.Refresh(Minimap) end
end
hooksecurefunc(holder, "SetScale", rescaled)
do
    local f, n = Minimap:GetParent(), 0
    while f and f ~= UIParent and n < 4 do
        hooksecurefunc(f, "SetScale", rescaled)
        f, n = f:GetParent(), n + 1
    end
end

-- The Blizzard map some zones use loads on demand: mask it too.
function Map.HybridLoaded()
    if state.masked then
        host:RunOutOfCombat(function() setMask(state.square) end, "hybrid")
    end
end

---------------------------------------------------------------------------
-- Shape for other addons
---------------------------------------------------------------------------

local function gameOwned(name)
    return issecurevariable ~= nil and _G[name] ~= nil and (issecurevariable(name)) == true
end

local previousShape = _G.GetMinimapShape
if not gameOwned("GetMinimapShape") then
    function GetMinimapShape()
        if state.square then return "SQUARE" end
        if previousShape then return previousShape() end
        return "ROUND"
    end
end

---------------------------------------------------------------------------
-- Zoom with the mouse wheel (Fettle's zoom)
---------------------------------------------------------------------------

-- A client whose map already zooms on the wheel keeps its own; Fettle's
-- zoom is then the wheel the game gives.
local gameWheel = Minimap:GetScript("OnMouseWheel") ~= nil
Map.gameWheel = gameWheel
local wheelOn = false

function Map.Zoom(delta)
    local z = Minimap:GetZoom() or 0
    local levels = Minimap:GetZoomLevels() or 1
    if delta > 0 then
        z = math.min(z + 1, levels - 1)
    else
        z = math.max(z - 1, 0)
    end
    Minimap:SetZoom(z)
end

if not gameWheel then
    Minimap:HookScript("OnMouseWheel", function(_, delta)
        if wheelOn then Map.Zoom(delta) end
    end)
end

function Map.SetWheel(on)
    if gameWheel then return end
    on = on and true or false
    -- The game's own setting stays as it was until Fettle first turns it on.
    if on == wheelOn then return end
    host:RunOutOfCombat(function()
        wheelOn = on
        Minimap:EnableMouseWheel(on)
    end, "wheel")
end

-- Fathom_Skins: the world map skin (roadmap 4.6), a coordinates readout
-- and a preference for the windowed map. Built from the live 12.x source
-- (Blizzard_WorldMap and Blizzard_MapCanvas, Gethe/wow-ui-source).
--
-- The game's map: WorldMapFrame (WorldMapFrameTemplate, a MapCanvas frame
-- and a UI panel the game places and sizes itself) holds the map canvas
-- (ScrollContainer, its Child holding the pins, some of them secure) and
-- BorderFrame (PortraitFrameTemplateMinimizable, HIGH strata, over the
-- whole map): its NineSlice border, the rock background Bg (which the
-- map's SetupTitle reparents to WorldMapFrame), InsetBorderTop under the
-- navigation bar, the round portrait, and TitleContainer.TitleText,
-- which follows the shared GameFontNormal. Minimize and Maximize call
-- BorderFrame:SetBorder, which sets new atlases on the NineSlice pieces
-- but never the NineSlice's own alpha, and SetTitle, which sets text but
-- never a font: what the skin changes stays changed through every resize,
-- so the skin needs no hook on the game's map at all.
--
-- What changes (theme on): the NineSlice border, the rock background,
-- the line under the navigation bar and the portrait fade out
-- (SetAlpha(0); faded back to the template's alpha 1 on restore); a
-- backdrop of Fathom's in the theme's background colour with a 1 px edge
-- goes behind the map (a child of WorldMapFrame at its frame level, so
-- under the canvas and under BorderFrame); the title takes the theme's
-- heading face and the accent colour, and the game's own coordinates
-- panel (WorldMapCoordsPanelTemplate, shown by the game's own settings)
-- the body face. The map has no font objects of its own (its strings
-- follow GameFontNormal and GameFontHighlightSmall, which the whole
-- interface shares), so the face goes on each string and its font object
-- comes back on restore.
--
-- What never changes: where the map is, its size and scale (the game's UI
-- panel manager owns them, and the map holds secure pins), the canvas and
-- its pins, the navigation bar, the quest log, the buttons, the blackout
-- behind the maximized map, and the map's fading while you move. (The
-- quest focus, MapFocus.lua, fades other pins while a quest is
-- highlighted in the quest log; it is its own setting on this tab.)
--
-- Coordinates (on or off whether the theme is on or not): a readout of
-- Fathom's at the bottom of the map canvas, below the game's zone timer,
-- with the player's position and the cursor's, both on the map shown (as
-- the game's own coordinates panel, WorldMapCoordsPanelMixin:OnUpdate,
-- works: when the player isn't on the map shown, their position on the
-- best map for them, with that map's name), the cursor's while it is over
-- the canvas. Its holder is a frame of Fathom's parented
-- to WorldMapFrame, so it shows and hides with the map (its own OnShow
-- and OnHide; nothing is hooked on the game's frames), and its OnUpdate is
-- set only while it is shown, throttled to ten updates a second; it is
-- cleared when the map closes. Positions are read in pcall and checked
-- for nil and secret values; where the game keeps the player's position
-- from addons (dungeons, raids, battlegrounds: an instance with no
-- readable position) the readout hides.
--
-- Windowed map: the map key (ToggleWorldMap) goes through
-- QuestLogOwnerMixin:HandleUserActionToggleSelf: opening the map, it asks
-- GetOpenDisplayState, which reads the game's own setting, the
-- miniWorldMap CVar (ShouldBeMinimized), and SetDisplayState minimizes or
-- maximizes the map to match. The map's maximize and minimize button
-- writes that CVar (HandleUserActionMinimizeSelf and
-- HandleUserActionMaximizeSelf). WorldMapMixin:OnShow tests it too, but
-- only re-applies a state that already matches; it never corrects one.
-- OpenWorldMap(mapID) (a map link, a quest, an event) goes through
-- HandleUserActionOpenSelf, a plain ShowUIPanel, as does another addon's
-- ShowUIPanel(WorldMapFrame): those keep the size the map had last,
-- whatever the CVar says. With "open the map windowed" ticked, Fathom
-- sets the CVar to 1 out of combat, at once and each time the map closes,
-- so the map key opens it windowed even after you maximized it once. The
-- value the game had is kept with the character's data (never in a
-- profile, so it doesn't travel with an export or a profile switch) and
-- given back whenever the active profile has the box unticked: unticking
-- it, switching to a profile without it, deleting or resetting the
-- profile. Fathom never calls the map's Minimize, Maximize, SetSize or
-- the UI panel functions itself, from any code path: those run the game's
-- secure panel layout, and calling them from addon code would taint it.
-- So a change applies the next time the map key opens the map. With
-- Fathom_Skins switched off (or Fathom removed) nothing gives the value
-- back: the CVar stays as Fathom left it, which the map's own maximize
-- button changes again.

local _, ns = ...
local host = ns.host
local L = ns.L
local Skins = ns.Skins
local Kit = host:Kit()

-- The template's own alpha for the art the skin fades out.
local ART_ALPHA = 1
-- The art faded while the theme is on, by BorderFrame parentKey.
local ART = { "NineSlice", "Bg", "InsetBorderTop", "PortraitContainer" }
-- Updates a second while the map is shown.
local EVERY = 0.1

local function theMap()
    local map = _G.WorldMapFrame
    if type(map) == "table" and type(map.BorderFrame) == "table" then return map end
end

local skin

---------------------------------------------------------------------------
-- The theme
---------------------------------------------------------------------------

-- The game's own coordinates panel, among the map's overlay frames (read
-- only).
local function coordsPanel(map)
    if type(map.overlayFrames) ~= "table" then return end
    for _, f in ipairs(map.overlayFrames) do
        if type(f) == "table" and type(f.CursorCoords) == "table" and type(f.PlayerCoords) == "table" then return f end
    end
end

local function restyle(style)
    local map = theMap()
    if not map or not ns.Plain(map) then return end
    local border = map.BorderFrame
    if not ns.Plain(border) then return end
    for _, key in ipairs(ART) do style:Dim(border[key], ART_ALPHA) end
    style:Backdrop(border, map, 1, "bg", "line2")
    local title = border.TitleContainer and border.TitleContainer.TitleText
    if title then
        style:Font(title, "head")
        style:TextColour(title, "accent")
    end
    local panel = coordsPanel(map)
    if panel and ns.Plain(panel) then
        for _, key in ipairs({ "CursorCoords", "PlayerCoords" }) do
            local line = panel[key]
            if ns.Plain(line) and line.Label then style:Font(line.Label, "body") end
        end
    end
end

---------------------------------------------------------------------------
-- Coordinates
---------------------------------------------------------------------------

local readable = ns.readable
local Coords = {}
ns.WorldMapCoords = Coords -- (tests)

-- A number we may do maths on, or nil.
local number = Fathom.Secret.Number

-- The player's position on one map (0..1), or nil when there is none to
-- show: no position, a secret one, or an error (a failed GetXY gives no
-- numbers).
local function positionOn(mapID)
    local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPos or not readable(pos) or type(pos) ~= "table" then return nil end
    local _, x, y = pcall(pos.GetXY, pos)
    x, y = number(x), number(y)
    if not x or not y then return nil end
    if x == 0 and y == 0 then return nil end -- the game's "nowhere"
    return x, y
end

-- The map shown, or nil.
local function shownMap()
    local map = theMap()
    if not (map and type(map.GetMapID) == "function") then return nil end
    local ok, mapID = pcall(map.GetMapID, map)
    return ok and number(mapID) or nil
end

-- Map names by map ID, while the map is open: GetMapInfo makes a table on
-- each call, and the readout asks ten times a second while the player is
-- on another map than the one shown. Only readable names are kept;
-- emptied when the map closes.
local mapNames = {}

local function mapName(mapID)
    local name = mapNames[mapID]
    if name then return name end
    local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
    name = okInfo and readable(info) and type(info) == "table" and info.name
    if not (readable(name) and type(name) == "string" and name ~= "") then return nil end
    mapNames[mapID] = name
    return name
end

-- The player's position, as the game's coordinates panel finds it: on the
-- map shown; else on the best map for them, with that map's name (nil
-- when the name can't be read, as the position then can't be told apart
-- from the cursor's on the map shown). shown and best: the map shown and
-- the best map for the player (nil for none), as the caller read them.
-- Returns x, y[, name].
local function playerNow(shown, best)
    if shown then
        local x, y = positionOn(shown)
        if x then return x, y end
    end
    if not best or best == shown then return nil end
    local x, y = positionOn(best)
    if not x then return nil end
    if shown == nil then return x, y end
    local name = mapName(best)
    if not name then return nil end
    return x, y, name
end

-- The player's world position (UnitPosition: plain numbers, no table), or
-- nil when the game gives none (instances), errors or keeps it secret.
local function worldPosition()
    if not UnitPosition then return nil end
    local ok, wy, wx, _, instance = pcall(UnitPosition, "player")
    if not ok then return nil end
    wx, wy, instance = number(wx), number(wy), number(instance)
    if not wx or not wy or not instance then return nil end
    return wx, wy, instance
end

-- The player's position (playerNow), worked out again only when the player
-- moved, the map shown changed or the best map for them did:
-- GetPlayerMapPosition makes a new table on every call, ten (or twenty)
-- times a second while the map is open, so standing still with the map
-- open made garbage all the time, for the collector to sweep up. The
-- world position (UnitPosition) is plain numbers, so it is the cheap
-- check that the player hasn't moved. Without a readable world position
-- it is read every time, as before. Forgotten when the map opens and
-- closes. Only a read that gave a position is kept: an empty one
-- (restricted, secret, a loading gap) is asked again next tick, so the
-- readout comes back without moving. Standing still while the position
-- turns restricted keeps the last good one (still right).
local last = {} -- valid, wx, wy, instance, shown, best, x, y, name
function Coords.Player()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local wx, wy, instance = worldPosition()
    local shown = shownMap()
    local ok, best = pcall(C_Map.GetBestMapForUnit, "player")
    best = ok and number(best) or nil
    if not wx then
        last.valid = nil
        return playerNow(shown, best)
    end
    if last.valid and last.wx == wx and last.wy == wy and last.instance == instance and last.shown == shown
        and last.best == best then
        return last.x, last.y, last.name
    end
    local x, y, name = playerNow(shown, best)
    if x then
        last.valid, last.wx, last.wy, last.instance, last.shown, last.best = true, wx, wy, instance, shown, best
        last.x, last.y, last.name = x, y, name
    else
        last.valid = nil
    end
    return x, y, name
end

-- The cursor on the map shown (0..1), while it is over the canvas: from
-- the canvas's child (the frame the map is drawn on, scaled by the zoom)
-- with widget methods only, as MapCanvasScrollControllerMixin's
-- GetNormalizedCursorPosition works it out; none of the game's Lua is
-- called.
function Coords.Cursor()
    local map = theMap()
    local canvas = map and map.ScrollContainer
    local child = canvas and canvas.Child
    if not (ns.Usable(canvas) and ns.Usable(child) and GetCursorPosition) then return nil end
    if not canvas:IsMouseOver() then return nil end
    local cx, cy = GetCursorPosition()
    local scale = child:GetEffectiveScale()
    local left, top = child:GetLeft(), child:GetTop()
    local width, height = child:GetWidth(), child:GetHeight()
    cx, cy, scale = number(cx), number(cy), number(scale)
    left, top, width, height = number(left), number(top), number(width), number(height)
    if not (cx and cy and scale and left and top and width and height) then return nil end
    if scale <= 0 or width <= 0 or height <= 0 then return nil end
    local x = (cx / scale - left) / width
    local y = (top - cy / scale) / height
    if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

-- In an instance, where the game keeps the player's position from addons.
local function instanced()
    if not IsInInstance then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and readable(inside) and inside == true
end

local holder, box -- Fathom's frames on the map

-- A position (0..1) in tenths of a percent, as the readout shows it.
local function tenths(v)
    return v and math.floor(v * 1000 + 0.5)
end

-- The numbers the last words were made from: the same ones give the same
-- words, with nothing formatted (most ticks, standing still).
local lastPX, lastPY, lastCX, lastCY, lastWhere, lastWords

-- What the readout says now: "" for nothing.
function Coords.Words()
    local px, py, elsewhere = Coords.Player()
    if not px and instanced() then return "" end
    local cx, cy = Coords.Cursor()
    px, py, cx, cy = tenths(px), tenths(py), tenths(cx), tenths(cy)
    if lastWords and px == lastPX and py == lastPY and cx == lastCX and cy == lastCY and elsewhere == lastWhere then
        return lastWords
    end
    local player
    if elsewhere then
        player = L["Player %.1f, %.1f (%s)"]:format(px / 10, py / 10, elsewhere)
    elseif px then
        player = L["Player %.1f, %.1f"]:format(px / 10, py / 10)
    end
    local cursor = cx and L["Cursor %.1f, %.1f"]:format(cx / 10, cy / 10)
    local words
    if player and cursor then
        words = player .. "    " .. cursor
    else
        words = player or cursor or ""
    end
    lastPX, lastPY, lastCX, lastCY, lastWhere, lastWords = px, py, cx, cy, elsewhere, words
    return words
end

function Coords.Update()
    if not box then return end
    local words = Coords.Words()
    if words == "" then
        box:Hide()
    else
        -- Ten times a second, mostly standing still: set only what changed.
        if words ~= Coords.text then
            Coords.text = words
            box.text:SetText(words)
            box:SetWidth(math.floor(box.text:GetStringWidth() + 16))
        end
        box:Show()
    end
end

local waited = 0
local function onUpdate(_, elapsed)
    waited = waited + (number(elapsed) or 0)
    if waited < EVERY then return end
    waited = 0
    Coords.Update()
end

local function start()
    local s = Skins.Settings(skin)
    if not (holder and holder:IsVisible() and type(s) == "table" and s.coords) then return end
    waited = 0
    wipe(last)
    Coords.Update()
    holder:SetScript("OnUpdate", onUpdate)
end

local function stop()
    if holder then holder:SetScript("OnUpdate", nil) end
    mapNames = {}
    wipe(last)
end
Coords.Running = function() return holder ~= nil and holder:GetScript("OnUpdate") ~= nil end

---------------------------------------------------------------------------
-- The windowed map
---------------------------------------------------------------------------

local CVAR = "miniWorldMap"

-- Does this client's map have the maximize and minimize button (and so the
-- CVar it follows)?
local function canWindow(map)
    local border = map and map.BorderFrame
    return border ~= nil and border.MaximizeMinimizeFrame ~= nil and GetCVar ~= nil and SetCVar ~= nil
        and GetCVar(CVAR) ~= nil
end

-- Out of combat only (the registry's refresh, or RunOutOfCombat below).
-- The game's value is kept with the character's data, never in a profile:
-- whatever profile is active, a kept value goes back once it has the box
-- unticked.
local function windowed()
    if not canWindow(theMap()) then return end
    local s = Skins.Settings(skin)
    local kept = host:GetCharDB()
    if type(s) == "table" and s.windowed then
        if not GetCVarBool(CVAR) then
            kept.windowedWas = tostring(GetCVar(CVAR))
            SetCVar(CVAR, "1")
        end
    elseif kept.windowedWas ~= nil then
        SetCVar(CVAR, kept.windowedWas)
        kept.windowedWas = nil
    end
end
Coords.Windowed = windowed -- (tests)

-- The map closed: the next opening is windowed again, even after the
-- player maximized it this time.
local function closed()
    local s = Skins.Settings(skin)
    if type(s) == "table" and s.windowed then host:RunOutOfCombat(windowed, "skin.worldmap.windowed") end
end

---------------------------------------------------------------------------
-- Fathom's frames on the map
---------------------------------------------------------------------------

-- Made once, from Sync (which runs out of combat only), the first time
-- coordinates or the windowed map need it: never inside an explicitly
-- protected map.
local function makeHolder(map)
    if holder then return holder end
    if not ns.Plain(map) then return nil end
    holder = CreateFrame("Frame", nil, map)
    -- Over the canvas, in the map border's strata.
    local strata = map.BorderFrame:GetFrameStrata()
    holder:SetFrameStrata(readable(strata) and type(strata) == "string" and strata or "HIGH")
    holder:SetSize(1, 1)
    -- Low enough to stay clear of the game's zone timer (BOTTOM, 0, 20).
    local canvas = map.ScrollContainer
    holder:SetPoint("BOTTOM", ns.Plain(canvas) and canvas or map, "BOTTOM", 0, 2)
    box = CreateFrame("Frame", nil, holder)
    box:SetPoint("BOTTOM", holder, "BOTTOM")
    box:SetSize(120, 16)
    box.fill = Kit.Fill(box, "bg", "BACKGROUND", 0.85)
    box.fill:SetAllPoints(box)
    box.edge = Kit.Border(box, "line2")
    box.text = box:CreateFontString(nil, "OVERLAY")
    box.text:SetPoint("CENTER", box, "CENTER")
    box:Hide()
    holder:SetScript("OnShow", start)
    holder:SetScript("OnHide", function()
        stop()
        closed()
    end)
    Coords.holder, Coords.box = holder, box
    return holder
end

local function sync(self)
    local s = Skins.Settings(self)
    local map = theMap()
    if not (map and type(s) == "table") then return end
    if (s.coords or s.windowed) and makeHolder(map) then
        box.text:SetTextColor(host:Color("text"))
        host:SetFont(box.text, "mono", 11, "")
        Coords.text = nil
        -- The holder shows and hides with the map (for the windowed map's
        -- closing too); the readout and its OnUpdate only with
        -- coordinates on, while the map is open.
        holder:Show()
        stop()
        box:Hide()
        start()
    elseif holder then
        stop()
        box:Hide()
        holder:Hide()
    end
    windowed()
    ns.MapFocus.Sync(s)
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

skin = Skins.Register({
    id = "worldmap",
    tab = L["World map"],
    label = L["World map in your theme"],
    tip = L["The map's border, background and title take your theme's colours and fonts. Untick it for the game's look, with no reload."],
    notes = {
        L["The map stays where the game puts it, at the size the game gives it. {name} never moves or scales it."],
    },
    options = {
        { type = "toggle", label = L["Coordinates on the map"], key = "worldmap.coords",
            tip = L["Your position and the cursor's, at the bottom of the map. They update only while the map is open, and hide in dungeons and raids, where the game keeps your position hidden."] },
        { type = "toggle", label = L["Show only the highlighted quest's icons"], key = "worldmap.questFocus",
            tip = L["While you point at a quest in the map's quest log, or open its details, the map shows only that quest's icons (Questie's too), with the player arrow. Every other icon fades out, and comes back as it was when you move off the quest or close its details."] },
        { type = "toggle", label = L["Open the map windowed"], key = "worldmap.windowed",
            tip = L["The map key opens the map in a window instead of the full screen, even after you maximize it once. A map opened from a link, a quest or another addon keeps the size it had last. This uses the game's own setting, and {name} gives it back when you untick the box; with {name}'s skins switched off, the setting stays as it was left."] },
        { type = "text", text = L["A change to the window setting applies the next time you open the map with the map key."] },
    },
    -- Loaded with the game's interface on live; load on demand on some
    -- clients.
    addon = "Blizzard_WorldMap",
    IsLoaded = function() return theMap() ~= nil end,
    Apply = function(self) restyle(self.style) end,
    Sync = sync,
})

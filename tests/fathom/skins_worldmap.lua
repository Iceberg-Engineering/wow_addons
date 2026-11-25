-- Skins (roadmap 4.6): the world map skin, its coordinates readout and the
-- windowed map. The mock map follows the live 12.x source
-- (T.installWorldMap). Themed border, background and title; nothing
-- moved, scaled or written on the game's frames and no hook on them
-- (but the quest focus's, R4.11); nothing protected called in combat;
-- the game's look back without a reload; coordinates secret-safe,
-- throttled, and stopped while the map is closed; the windowed map
-- through the game's own setting; a load-on-demand map; and the
-- settings tab at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
local W, F, ns, skin, style, host, Themes, Coords, map, page

local GAME_FONT = "Fonts\\FRIZQT__.TTF"

local settingsStub = T.settingsStub

-- Secure hooks may add to the game's tables; nothing else may. The hooks
-- run as addon code (T.trackHooks), so their protected calls in combat count.
local hooked, hookCount

local function fieldsWritten() return T.fieldsWritten(T.worldmap.frames, T.worldmap.keys, hooked) end
-- Script hooks on the game's frames.
local function scriptHooks()
    local n = 0
    for _, f in ipairs(T.worldmap.frames) do
        for _, list in pairs(rawget(f, "hooks") or {}) do n = n + #list end
    end
    return n
end

-- A fresh world: the map installed before Fathom loads (opts as for
-- T.installWorldMap; opts.late installs it after; opts.settings: the
-- worldmap settings to start with).
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    -- Like the client: the map's secure pins make the canvas and the map
    -- implicitly protected.
    T.implicitProtection = true
    W.mapID, W.mapPos = 1429, { 0.4231, 0.6512 }
    if opts.sv then W.sv = opts.sv end
    if opts.settings then
        W.sv.FathomDB = { profiles = { Default = { Skins = { worldmap = opts.settings } } } }
    end
    if opts.cvar then W.cvars.miniWorldMap = opts.cvar end
    if not opts.late then map = T.installWorldMap(opts) end
    T.addon("Fathom_Options")
    T.addon("Fathom_Skins")
    F = T.loadAddon("Fathom", { modulesOn = true })
    Themes = F.Themes
    ns = W.addons.Fathom_Skins.ns
    host = ns.host
    T.login()
    T.strictFrames = true
    skin = ns.Skins.byId.worldmap
    style = skin.style
    Coords = ns.WorldMapCoords
    page = F.settingsPages.Skins
end

local function set(key, value)
    host:GetDB().worldmap[key] = value
    page.onChange(host, "worldmap." .. key, value)
end
local function font(fs) return (fs:GetFont()) end
local rgb = T.rgb
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function tick(seconds) Coords.holder.scripts.OnUpdate(Coords.holder, seconds or 0.2) end
local function readout() return Coords.box:IsShown() and Coords.box.text.text or "" end

world()
local border = map.BorderFrame
local title = border.TitleContainer.TitleText
local panel = T.worldmap.coordsPanel
T.check(skin ~= nil and skin.active, "the world map skin is on by default and active")
T.eq(skin.addon, "Blizzard_WorldMap", "it waits for Blizzard_WorldMap")
local any, explicit = map:IsProtected()
T.check(any and not explicit, "the map is implicitly protected by its secure pins, and themed all the same")

---------------------------------------------------------------------------
-- The theme
---------------------------------------------------------------------------
local pointsBefore, sizeBefore = #map.points, map.width .. "x" .. map.height
for _, key in ipairs({ "NineSlice", "Bg", "InsetBorderTop", "PortraitContainer" }) do
    T.eq(border[key].alpha, 0, "the game's " .. key .. " fades out")
end
T.eq(border.TopTileStreaks.alpha, 1, "art the game hides is left alone")
T.eq(map.BlackoutFrame.Blackout.alpha, 1, "and so is the blackout behind the maximized map")
local bd = style.backdrops[border]
T.check(bd and bd:IsShown(), "a themed backdrop behind the map")
T.eq(bd:GetParent(), map, "a child of the map")
T.eq(bd:GetFrameLevel(), map:GetFrameLevel(), "at the map's own level, under the canvas")
T.eq(bd.points[1][2], border, "anchored around the border frame")
T.eq(rgb(bd.fill.color), theme("bg"), "in the theme's background colour")
T.eq(font(title), Themes.Font("head"), "the title in the theme's heading face")
T.eq(select(2, title:GetFont()), 12, "at the game's size")
T.eq(rgb(title.textColor), theme("accent"), "in the accent colour")
T.eq(font(_G.GameFontNormal), GAME_FONT, "the shared font object is never changed")
T.eq(font(panel.CursorCoords.Label), Themes.Font("body"), "the game's coordinates panel in the body face")
T.eq(font(_G.GameFontHighlightSmall), GAME_FONT, "its shared font object left alone")
T.eq(#map.points, pointsBefore, "the map isn't moved")
T.eq(map.width .. "x" .. map.height, sizeBefore, "or sized")
T.eq(map.scale, nil, "or scaled")
T.eq(map:GetParent(), UIParent, "or reparented")
T.eq(map:GetFrameStrata(), "MEDIUM", "and keeps its strata")

-- The game resizes the map with its own button: what the skin changed stays.
ToggleWorldMap()
T.check(map:IsShown() and map:IsMaximized(), "the map opens full screen, as the game's setting says")
T.eq(T.worldmap.layout, "ButtonFrameTemplateNoPortraitMinimizable", "with its other border layout")
T.eq(border.NineSlice.alpha, 0, "the border stays faded (SetBorder sets atlases, not the NineSlice's alpha)")
T.eq(title.text, "World Map", "the game's title")
T.eq(font(title), Themes.Font("head"), "in the theme's face still (SetTitle sets text, not a font)")
border.MaximizeMinimizeFrame:Minimize()
T.check(not map:IsMaximized(), "the game minimizes it")
T.eq(border.NineSlice.alpha .. border.PortraitContainer.alpha, "00", "and the art stays faded")
T.eq(title.text, "Map & Quest Log", "the game's other title")
border.MaximizeMinimizeFrame:Maximize()
T.check(bd:IsShown(), "the backdrop follows the map")
ToggleWorldMap()
-- No hook on the game's map for the theme: the only ones are the quest
-- focus's (R4.11, tests/fathom/skins_mapfocus.lua), secure post-hooks.
local mapHooks = {}
for method in pairs(hookCount[map] or {}) do mapHooks[#mapHooks + 1] = method end
table.sort(mapHooks)
T.eq(table.concat(mapHooks, ","), "AcquirePin,ClearFocusedQuestID,ClearHighlightedQuestID,OnCanvasScaleChanged,"
    .. "OnMapChanged,RefreshAllDataProviders,SetFocusedQuestID,SetHighlightedQuestID",
    "no secure hook on the map but the quest focus's")
T.eq(hookCount[border], nil, "or its border")
T.eq(scriptHooks(), 0, "no script hooked on any of the game's frames")

---------------------------------------------------------------------------
-- Coordinates: only while the map is open
---------------------------------------------------------------------------
T.check(Coords.holder ~= nil and Coords.holder:GetParent() == map, "the readout is Fathom's own frame on the map")
T.eq(Coords.holder.points[1][2], map.ScrollContainer, "at the bottom of the canvas")
T.check(not Coords.Running(), "closed map: no OnUpdate")
T.eq(Coords.holder.scripts.OnUpdate, nil, "none set at all")
ToggleWorldMap()
T.check(Coords.Running(), "the map opens: the readout updates")
T.eq(readout(), "Player 42.3, 65.1", "the player's position on the best map")
-- The cursor over the canvas: its position on the map shown.
map.ScrollContainer.mouseOver = true
W.cursorPos = { 350, 125 }
tick()
T.eq(readout(), "Player 42.3, 65.1    Cursor 50.0, 75.0", "and the cursor's while it is over the canvas")
-- A zoomed canvas (its child scaled and moved).
local child = T.worldmap.child
child.scale, child.left, child.bottom, child.width, child.height = 2, -100, -200, 700, 500
W.cursorPos = { 500, 0 } -- (250, 0) in the child's units
tick()
T.eq(readout(), "Player 42.3, 65.1    Cursor 50.0, 60.0", "worked out through the canvas's zoom")
child.scale, child.left, child.bottom = nil, 0, 0
W.cursorPos = { 900, 125 }
tick()
T.eq(readout(), "Player 42.3, 65.1", "a cursor off the map shows nothing")
map.ScrollContainer.mouseOver = false

-- Throttled: ten updates a second at most, and a text set only when it
-- changes.
W.mapPos = { 0.5, 0.5 }
tick(0.04)
T.eq(readout(), "Player 42.3, 65.1", "not before a tenth of a second")
tick(0.04)
T.eq(readout(), "Player 42.3, 65.1", "still not")
tick(0.04)
T.eq(readout(), "Player 50.0, 50.0", "then updated")
local sets = 0
local realSetText = Coords.box.text.SetText
Coords.box.text.SetText = function(self, ...) sets = sets + 1 return realSetText(self, ...) end
for _ = 1, 10 do tick() end
T.eq(sets, 0, "standing still sets no text")
Coords.box.text.SetText = nil

-- Secret and restricted positions: nothing shown, nothing raised.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
W.mapSecret = true
tick()
T.eq(readout(), "", "a secret position isn't shown")
W.mapSecret = false
W.mapID = T.Secret.new(1429)
tick()
T.eq(readout(), "", "nor is one on a secret map")
W.mapID = 1429
W.mapRestricted = true
tick()
T.eq(readout(), "", "nor one the game refuses")
W.mapRestricted = false
local realPosition = C_Map.GetPlayerMapPosition
C_Map.GetPlayerMapPosition = function() return { GetXY = function() error("no position for addons") end } end
tick()
T.eq(readout(), "", "nor one whose GetXY raises")
C_Map.GetPlayerMapPosition = realPosition
local realCursor = _G.GetCursorPosition
_G.GetCursorPosition = function() return T.Secret.new(350), T.Secret.new(125) end
map.ScrollContainer.mouseOver = true
tick()
T.eq(readout(), "Player 50.0, 50.0", "a secret cursor position isn't shown")
_G.GetCursorPosition = realCursor
-- In a dungeon: no position for addons, and the readout hides, cursor
-- and all.
W.instance, W.mapPos = "party", nil
W.cursorPos = { 350, 250 }
tick()
T.check(not Coords.box:IsShown(), "in an instance with no position, the readout hides")
W.instance = nil
tick()
T.eq(readout(), "Cursor 50.0, 50.0", "outside one, a place with no position still shows the cursor")
map.ScrollContainer.mouseOver = false
W.mapPos = { 0.4231, 0.6512 }
tick()
T.eq(#errors, 0, "without an error")
T.eq(Coords.Player(), 0.4231, "a plain position is read")
_G.geterrorhandler = realHandler

-- The player on another map than the one shown: as the game's own
-- coordinates panel, both positions on the map shown.
map:SetMapID(1415) -- the continent
W.mapPositions = { [1415] = { 0.45, 0.82 } }
tick()
T.eq(readout(), "Player 45.0, 82.0", "the player's position on the map shown, when they are on it")
W.mapPositions = nil
W.mapNames = { [1429] = "Elwynn Forest" }
tick()
T.eq(readout(), "Player 42.3, 65.1 (Elwynn Forest)", "else on the best map for them, named")
-- Ten times a second (R4-P5): the name is asked for once while the map is
-- open, and standing still formats nothing.
do
    local asked, formats = 0, 0
    local realInfo, realFormat = C_Map.GetMapInfo, string.format
    C_Map.GetMapInfo = function(...) asked = asked + 1 return realInfo(...) end
    string.format = function(...) formats = formats + 1 return realFormat(...) end
    for _ = 1, 10 do tick() end
    string.format = realFormat
    C_Map.GetMapInfo = realInfo
    T.eq(readout(), "Player 42.3, 65.1 (Elwynn Forest)", "still named")
    T.eq(asked, 0, "the map's name is asked for once while the map is open")
    T.eq(formats, 0, "standing still formats no words")
end
-- Standing still with a world position (UnitPosition, plain numbers):
-- the map positions aren't asked for again. GetPlayerMapPosition makes a
-- new table on every call, ten times a second while the map is open, so
-- standing still with the map open made garbage all the time. Here the
-- player is on another map than the one shown: two reads a tick before.
do
    local realPos = C_Map.GetPlayerMapPosition
    local reads = 0
    C_Map.GetPlayerMapPosition = function(...) reads = reads + 1 return realPos(...) end
    W.worldPos = { -9000.5, 120.25 }
    tick()
    T.eq(readout(), "Player 42.3, 65.1 (Elwynn Forest)", "the same words with a world position")
    local before = reads
    for _ = 1, 50 do tick() end
    T.eq(reads, before, "standing still: no map position read")
    -- (Measured on the player's position, the part read ten times a
    -- second; the mock's frames make garbage of their own on each tick.)
    collectgarbage("collect")
    collectgarbage("stop")
    local kb = collectgarbage("count")
    for _ = 1, 100 do Coords.Player() end
    kb = collectgarbage("count") - kb
    collectgarbage("restart")
    T.check(kb < 1, ("ten seconds standing still make next to no garbage (%.2f KB)"):format(kb))
    W.mapPos, W.worldPos = { 0.5, 0.25 }, { -9001, 120.25 }
    tick()
    T.eq(readout(), "Player 50.0, 25.0 (Elwynn Forest)", "moving: read again")
    T.eq(reads, before + 2, "once (on the map shown, then the best map)")
    -- Another map shown, standing still: read again on that map.
    map:SetMapID(1429)
    tick()
    T.eq(readout(), "Player 50.0, 25.0", "the map shown changed: read on it")
    map:SetMapID(1415)
    tick()
    T.eq(readout(), "Player 50.0, 25.0 (Elwynn Forest)", "and back")
    -- Restricted while moving, then lifted standing still: the readout
    -- comes back without moving (an empty read is never kept).
    W.mapRestricted, W.worldPos = true, { -9002, 120.25 }
    tick()
    T.eq(readout(), "", "restricted while moving: nothing shown")
    W.mapRestricted = false
    tick()
    T.eq(readout(), "Player 50.0, 25.0 (Elwynn Forest)", "lifted, standing still: back at once")
    -- Restricted while standing still: the last good position stays.
    W.mapRestricted = true
    tick()
    T.eq(readout(), "Player 50.0, 25.0 (Elwynn Forest)", "turned restricted standing still: the last good one stays")
    W.mapRestricted = false
    -- No world position, or a secret one: every tick, as before.
    W.worldPos = nil
    before = reads
    for _ = 1, 5 do tick() end
    T.eq(reads, before + 10, "no world position: read every tick")
    W.worldPos, W.worldPosSecret = { -9001, 120.25 }, true
    before = reads
    for _ = 1, 5 do tick() end
    T.eq(reads, before + 10, "a secret world position: the same")
    W.worldPos, W.worldPosSecret = nil, nil
    W.mapPos = { 0.4231, 0.6512 }
    tick()
    C_Map.GetPlayerMapPosition = realPos
end
-- Each part of the cache's key, changed alone with the player standing
-- still (the map positions moved underneath, where the test needs them
-- to): the readout follows at once, never the kept position.
do
    W.worldPos, W.mapPos = { -9000.5, 120.25 }, { 0.4231, 0.6512 }
    tick()
    T.eq(readout(), "Player 42.3, 65.1 (Elwynn Forest)", "kept: on the best map, named")
    -- The best map changes (into Duskwood across a border, say).
    W.mapID, W.mapNames[1431] = 1431, "Duskwood"
    tick()
    T.eq(readout(), "Player 42.3, 65.1 (Duskwood)", "the best map changed standing still: read again")
    W.mapID = 1429
    tick()
    T.eq(readout(), "Player 42.3, 65.1 (Elwynn Forest)", "and back")
    -- Another instance at the same x and y (a portal to a phase or a
    -- continent with the same world coordinates).
    W.worldInstance, W.mapPos = 1, { 0.3, 0.2 }
    tick()
    T.eq(readout(), "Player 30.0, 20.0 (Elwynn Forest)", "another instance, same x and y: read again")
    -- Only y changes.
    W.worldPos, W.mapPos = { -9000.5, 130.25 }, { 0.31, 0.2 }
    tick()
    T.eq(readout(), "Player 31.0, 20.0 (Elwynn Forest)", "only y changed: read again")
    -- The world position turns unreadable, the player moves, and it reads
    -- the same again: the kept position is not trusted after a gap.
    W.worldPos, W.mapPos = nil, { 0.6, 0.7 }
    tick()
    T.eq(readout(), "Player 60.0, 70.0 (Elwynn Forest)", "unreadable: read every tick")
    W.worldPos = { -9000.5, 130.25 }
    tick()
    T.eq(readout(), "Player 60.0, 70.0 (Elwynn Forest)", "readable again at the same spot: still the new position")
    -- Forgotten when the map closes and when it opens, standing still on
    -- the map it opens on (the key is the same each time). A read with the
    -- map closed (Coords has no other caller, but nothing stops one) is
    -- fresh.
    map:SetMapID(1429)
    tick()
    T.eq(readout(), "Player 60.0, 70.0", "kept on the player's map")
    ToggleWorldMap()
    T.check(not Coords.Running(), "the map closed")
    W.mapPos = { 0.65, 0.7 }
    T.eq(map:GetMapID(), 1429, "still on the player's map")
    T.eq(Coords.Player(), 0.65, "the map closed: forgotten")
    -- And when it opens: what was kept while it was closed isn't used.
    W.mapPos = { 0.66, 0.7 }
    ToggleWorldMap()
    T.check(Coords.Running(), "the map open again")
    T.eq(map:GetMapID(), 1429, "on the player's map")
    T.eq(readout(), "Player 66.0, 70.0", "the map opens: read afresh")
    W.worldPos, W.worldInstance = nil, nil
    W.mapNames[1431] = nil
    map:SetMapID(1415)
    W.mapPos = { 0.4231, 0.6512 }
    tick()
    T.eq(readout(), "Player 42.3, 65.1 (Elwynn Forest)", "where the tests below start")
end
-- A name that can't be read (on another best map; a name read once is
-- kept until the map closes).
W.mapID = 1430
W.mapNames = { [1430] = T.Secret.new("Westfall") }
tick()
T.eq(readout(), "", "and not shown when that map's name can't be read")
map.ScrollContainer.mouseOver = true
W.cursorPos = { 350, 250 }
tick()
T.eq(readout(), "Cursor 50.0, 50.0", "while the cursor is on the map shown")
map.ScrollContainer.mouseOver = false
W.mapID = 1429
W.mapNames = nil
map:SetMapID(1429)
W.mapPos = { 0, 0 }
tick()
T.eq(readout(), "", "the game's (0, 0) is nowhere")
W.mapPos = { 0.4231, 0.6512 }
tick()
T.eq(readout(), "Player 42.3, 65.1", "back on the player's map")
-- In the map border's strata, low enough to clear the game's zone timer
-- (BOTTOM, 0, 20).
T.eq(Coords.holder:GetFrameStrata(), border:GetFrameStrata(), "the readout in the map border's strata")
T.check(Coords.holder.points[1][5] + Coords.box:GetHeight() <= 20, "below the game's zone timer")

-- The map closes: the OnUpdate goes with it.
ToggleWorldMap()
T.check(not Coords.Running(), "the map closes: no more OnUpdate")
T.eq(Coords.holder.scripts.OnUpdate, nil, "cleared, not just idle")
W.mapPos = { 0.1, 0.1 }
T.eq(readout(), "Player 42.3, 65.1", "nothing updates while it is closed")
ToggleWorldMap()
T.eq(readout(), "Player 10.0, 10.0", "and it is up to date the moment the map opens")
-- A map name kept while the map was open is asked for again next time.
map:SetMapID(1415)
W.mapNames = { [1429] = "Elwynn Forest" }
tick()
T.eq(readout(), "Player 10.0, 10.0 (Elwynn Forest)", "named while open")
ToggleWorldMap()
W.mapNames = { [1429] = T.Secret.new("Elwynn Forest") }
ToggleWorldMap()
map:SetMapID(1415)
tick()
T.eq(readout(), "", "names are forgotten when the map closes")
map:SetMapID(1429)
W.mapNames = nil
tick()
T.eq(readout(), "Player 10.0, 10.0", "back on the player's map")
ToggleWorldMap()

---------------------------------------------------------------------------
-- In combat: the game opens, resizes and closes the map; nothing of ours
-- is protected or made inside the protected map
---------------------------------------------------------------------------
T.enterCombat()
ToggleWorldMap()
tick()
border.MaximizeMinimizeFrame:Minimize()
tick()
border.MaximizeMinimizeFrame:Maximize()
ToggleWorldMap()
Themes.Set("neutral") -- (THEME_CHANGED waits for the end of combat in the registry)
set("coords", false)
T.check(Coords.holder:IsShown(), "a setting changed in combat waits")
T.eq(#W.secureCalls, 0, "no protected calls in combat: " .. table.concat(W.secureCalls, ", "))
T.leaveCombat()
T.check(not Coords.holder:IsShown(), "and applies when combat ends")
T.eq(rgb(style.backdrops[border].fill.color), theme("bg"), "the theme change too")
Themes.Set("raidsage")
set("coords", true)

---------------------------------------------------------------------------
-- The game's look, with no reload; coordinates on their own
---------------------------------------------------------------------------
set("enabled", false)
T.check(not skin.active, "the theme switched off")
for _, key in ipairs({ "NineSlice", "Bg", "InsetBorderTop", "PortraitContainer" }) do
    T.eq(border[key].alpha, 1, "the game's " .. key .. " is back at the template's alpha")
end
T.check(not style.backdrops[border]:IsShown(), "Fathom's backdrop hidden")
T.eq(title:GetFontObject(), _G.GameFontNormal, "the title follows its font object again")
T.eq(font(title), GAME_FONT, "in the game's font")
T.eq(rgb(title.textColor), "1,0.82,0", "and colour")
T.eq(font(panel.PlayerCoords.Label), GAME_FONT, "the game's coordinates panel too")
T.check(style:IsEmpty(), "nothing left restyled")
-- Coordinates don't need the theme.
ToggleWorldMap()
T.check(Coords.Running(), "coordinates work with the theme off")
-- Coordinates off, with the map open: gone at once.
set("coords", false)
T.check(not Coords.Running() and not Coords.box:IsShown(), "coordinates off: no readout, no OnUpdate")
ToggleWorldMap()
ToggleWorldMap()
T.check(not Coords.Running(), "and none when the map opens again")
set("coords", true)
T.check(Coords.Running() and Coords.box:IsShown(), "on again, with the map open: at once")
ToggleWorldMap()
set("enabled", true)
T.eq(border.NineSlice.alpha, 0, "the theme on again")
T.check(style.backdrops[border]:IsShown(), "the backdrop reused")
-- Art caught half faded (the map fades while you move): the alpha given
-- back is the template's.
set("enabled", false)
border.Bg:SetAlpha(0.5)
set("enabled", true)
set("enabled", false)
T.eq(border.Bg.alpha, 1, "the template's alpha comes back, not one read mid-fade")
set("enabled", true)

-- An error in the skin goes to the error handler, never to the game.
errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realFont = Themes.Font
Themes.Font = function() error("skin trouble") end
local ok = pcall(Themes.Set, "neutral")
Themes.Font = realFont
T.check(ok and #errors >= 1 and errors[1]:find("skin trouble"), "an error in the skin goes to the error handler")
_G.geterrorhandler = realHandler
Themes.Set("raidsage")

T.eq(fieldsWritten(), "", "no fields written on the game's frames")
T.eq(#W.secureCalls, 0, "no protected calls")

---------------------------------------------------------------------------
-- The windowed map: through the game's own setting
---------------------------------------------------------------------------
T.eq(W.cvars.miniWorldMap, "0", "the game's setting: maximized")
ToggleWorldMap()
T.check(map:IsMaximized(), "so the map opens full screen")
local sizeOpen = map.width .. "x" .. map.height
set("windowed", true)
T.eq(W.cvars.miniWorldMap, "1", "ticked: the game's setting says windowed")
T.check(map:IsMaximized(), "the open map isn't resized by Fathom")
T.eq(map.width .. "x" .. map.height, sizeOpen, "not at all")
ToggleWorldMap()
ToggleWorldMap()
T.check(not map:IsMaximized(), "it opens windowed next time (the game minimizes it)")
border.MaximizeMinimizeFrame:Maximize()
T.eq(W.cvars.miniWorldMap, "0", "the player maximizes it: the game's setting follows")
ToggleWorldMap()
T.eq(W.cvars.miniWorldMap, "1", "closed: windowed again for next time")
ToggleWorldMap()
T.check(not map:IsMaximized(), "and so it opens")
-- A map link, a quest or another addon open the map with a plain
-- ShowUIPanel (HandleUserActionOpenSelf): it keeps the size it had last,
-- whatever the setting says. Only the map key follows it.
border.MaximizeMinimizeFrame:Maximize()
ToggleWorldMap()
T.eq(W.cvars.miniWorldMap, "1", "closed maximized: windowed again for the map key")
OpenWorldMap(1415)
T.check(map:IsShown() and map:IsMaximized(), "OpenWorldMap keeps the last size (the game's limit)")
T.eq(map:GetMapID(), 1415, "on the map it was asked for")
ToggleWorldMap()
T.check(not map:IsShown(), "the map key closes it")
ShowUIPanel(map)
T.check(map:IsShown() and map:IsMaximized(), "another addon's ShowUIPanel keeps the last size too")
ToggleWorldMap()
ToggleWorldMap()
T.check(not map:IsMaximized(), "the map key opens it windowed")
-- Closed in combat: the setting waits for the end of combat.
border.MaximizeMinimizeFrame:Maximize()
T.enterCombat()
ToggleWorldMap()
T.eq(W.cvars.miniWorldMap, "0", "nothing changed in combat")
T.eq(#W.secureCalls, 0, "no protected calls")
T.leaveCombat()
T.eq(W.cvars.miniWorldMap, "1", "set when combat ends")
-- Unticked: the game's own value back.
set("windowed", false)
T.eq(W.cvars.miniWorldMap, "0", "unticked: the value the game had is back")
T.eq(host:GetCharDB().windowedWas, nil, "and forgotten")
ToggleWorldMap()
T.check(map:IsMaximized(), "the map opens full screen again")
ToggleWorldMap()
T.eq(W.cvars.miniWorldMap, "0", "and Fathom leaves the setting alone")
-- Windowed on, coordinates off: Fathom's frame watches the map close,
-- but runs no OnUpdate.
set("coords", false)
set("windowed", true)
ToggleWorldMap()
T.check(not Coords.Running() and not Coords.box:IsShown(), "coordinates off: no OnUpdate, even with Fathom's frame on the map")
ToggleWorldMap()
set("windowed", false)
set("coords", true)
-- Already windowed: nothing to remember, nothing to give back.
W.cvars.miniWorldMap = "1"
set("windowed", true)
set("windowed", false)
T.eq(W.cvars.miniWorldMap, "1", "a windowed map stays windowed when unticked")

-- The game's value is kept with the character's data, never in a profile,
-- and goes back whenever the active profile has the box unticked.
W.cvars.miniWorldMap = "0"
set("windowed", true)
T.eq(host:GetCharDB().windowedWas, "0", "the game's value kept with the character's data")
T.eq(rawget(host:GetDB().worldmap, "windowedWas"), nil, "not in the profile, so not in an export")
F.DB.CreateProfile("Plain")
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.eq(W.cvars.miniWorldMap, "0", "a switch to a profile without the box gives the game's value back")
T.eq(host:GetCharDB().windowedWas, nil, "and forgets it")
F.DB.char.override = nil
F.SetProfileChanged()
T.eq(W.cvars.miniWorldMap, "1", "back to the profile with it: windowed again")
-- The profile in use deleted.
set("windowed", false)
F.DB.CreateProfile("Win")
F.DB.GetProfile("Win").Skins = { worldmap = { windowed = true } }
F.DB.char.override = "Win"
F.SetProfileChanged()
T.eq(W.cvars.miniWorldMap, "1", "a profile with the box: windowed")
T.check(F.Profiles.Delete("Win"), "the profile in use deleted")
T.eq(W.cvars.miniWorldMap, "0", "the game's value back with the profile that takes over")
-- The profile's settings reset (wiped), then the next refresh.
set("windowed", true)
F.DB.GetProfile("Default").Skins = nil
Themes.Set("neutral")
T.eq(W.cvars.miniWorldMap, "0", "settings reset: the game's value back at the next refresh")
Themes.Set("raidsage")
T.eq(fieldsWritten(), "", "no fields written on the game's frames")

---------------------------------------------------------------------------
-- The settings tab
---------------------------------------------------------------------------
local tabs, keys = {}, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.key then keys[#keys + 1] = e.key end
    if e.tip then T.check(e.tip:find("^%u") and e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
end
T.check(table.concat(tabs, ","):find("World map", 1, true), "a World map tab")
T.check(table.concat(keys, ","):find("worldmap.enabled,worldmap.coords,worldmap.questFocus,worldmap.windowed", 1, true),
    "with the theme switch, coordinates, the quest focus and the windowed map")
local function opensAll(label)
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fathom/page_budget.lua
    -- checks that each fits).
    local found = false
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "World map" then found = true end
    end
    T.check(found, label .. ": the World map tab is shown")
end
opensAll("100% text")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
T.eq(W.sv.FathomDB.profiles.Default.Skins, nil, "defaults aren't saved")

world({ sv = { FathomDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
opensAll("130% text")

---------------------------------------------------------------------------
-- A load-on-demand map: the skin waits for its ADDON_LOADED.
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no map yet: the skin waits")
T.eq(Coords.holder, nil, "and makes nothing")
T.strictFrames = false
map = T.installWorldMap()
T.strictFrames = true
T.fire("ADDON_LOADED", "Blizzard_WorldMap")
T.check(skin.active, "applied when the map's addon loads")
T.eq(map.BorderFrame.NineSlice.alpha, 0, "themed")
T.check(Coords.holder ~= nil, "with its readout")
T.fire("ADDON_LOADED", "Blizzard_WorldMap")
T.eq(fieldsWritten(), "", "loading twice changes nothing")
-- Arriving in combat: the readout's frames wait (they go inside the
-- protected map).
world({ late = true })
T.enterCombat()
T.strictFrames = false
map = T.installWorldMap()
T.strictFrames = true
T.fire("ADDON_LOADED", "Blizzard_WorldMap")
T.check(not skin.active and Coords.holder == nil, "a map that loads in combat waits")
T.eq(#W.secureCalls, 0, "nothing made inside it in combat")
T.leaveCombat()
T.check(skin.active and Coords.holder ~= nil, "and is styled after combat")

-- Coordinates off at login: no frame of Fathom's on the map, until asked.
world({ settings = { coords = false } })
T.eq(Coords.holder, nil, "coordinates and the windowed map off: nothing of Fathom's on the map")
T.enterCombat()
set("coords", true)
T.eq(Coords.holder, nil, "switched on in combat: made only when combat ends")
T.leaveCombat()
T.check(Coords.holder ~= nil, "made then")
T.eq(#W.secureCalls, 0, "no protected calls")

-- A kept value with the box unticked at login (settings reset or lost
-- since): given back.
world({ cvar = "1", sv = { FathomCharDB = { data = { Skins = { windowedWas = "0" } } } } })
T.eq(W.cvars.miniWorldMap, "0", "a value kept from before goes back at login when the box is unticked")
T.eq(host:GetCharDB().windowedWas, nil, "and is forgotten")

-- An explicitly protected map is left alone.
world({ explicit = true })
T.eq(map.BorderFrame.NineSlice.alpha, 1, "an explicitly protected map isn't themed")
T.eq(Coords.holder, nil, "and nothing is put inside it")
T.eq(W.cvars.miniWorldMap, "0", "its window setting untouched while unticked")

-- A map with no maximize button (and no CVar): the windowed setting does
-- nothing, without an error.
world({ classic = true, settings = { windowed = true } })
T.eq(W.cvars.miniWorldMap, nil, "no window setting to change")
T.check(skin.active, "the theme still works")
ToggleWorldMap()
ToggleWorldMap()
T.eq(W.cvars.miniWorldMap, nil, "nor after the map closes")

-- A map with no coordinates panel of the game's.
world({ noCoords = true })
T.check(skin.active and map.BorderFrame.NineSlice.alpha == 0, "themed without the game's coordinates panel")

T.done("skins_worldmap")

-- Fathom_Minimap: what Fathom shows on the map, on a frame of its own on
-- top of the game's Minimap (wherever that is: Fathom's frame or the
-- game's). Zone name and instance difficulty at the top, calendar and
-- tracking buttons on the right, the clock, coordinates and mail at the
-- bottom. Each part is Fathom's version of a game piece and shows only
-- while that piece is Fathom's (or both).
--
-- Cost: event-driven, except three timers that run only while the map shows:
-- the clock wakes once a minute, the coordinates five times a second, and
-- frame rate and latency once a second (each only while it is on).

local _, ns = ...
local host = ns.host
local L = ns.L
local Kit = host:Kit()

local Info = {}
ns.Info = Info

local readable = ns.readable

-- On the Minimap, so it moves, scales and hides with it.
local overlay = CreateFrame("Frame", nil, Minimap)
overlay:SetAllPoints(Minimap)
overlay:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
Info.overlay = overlay

local function text(point, x, y, justify)
    local fs = overlay:CreateFontString(nil, "OVERLAY")
    fs:SetPoint(point, overlay, point, x, y)
    fs:SetJustifyH(justify or "CENTER")
    return fs
end

local function smallButton(point, x, y, icon)
    local b = CreateFrame("Button", nil, overlay)
    b:SetSize(18, 18)
    b:SetPoint(point, overlay, point, x, y)
    b.bg = Kit.Fill(b, "bg", "BACKGROUND", 0.8)
    b.bg:SetAllPoints()
    b.edge = Kit.Border(b, "line2")
    if icon then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetTexture(icon)
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

Info.zone = text("TOP", 0, -4)
-- One line, cut with "..." at its width: a long name (or one with its
-- state after it) never wraps onto the difficulty line or the buttons.
Info.zone:SetWordWrap(false)
Info.zone:SetMaxLines(1)
Info.difficulty = text("TOPLEFT", 4, -20, "LEFT")
Info.clock = CreateFrame("Button", nil, overlay)
Info.clock:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 2)
Info.clock:SetSize(60, 16)
Info.clock.text = Info.clock:CreateFontString(nil, "OVERLAY")
Info.clock.text:SetPoint("CENTER")
Info.coords = text("BOTTOM", 0, 18)
Info.calendar = smallButton("TOPRIGHT", -4, -20)
Info.calendar.text = Info.calendar:CreateFontString(nil, "OVERLAY")
Info.calendar.text:SetPoint("CENTER", 0, 0)
Info.tracking = smallButton("TOPRIGHT", -4, -42, "Interface\\Minimap\\Tracking\\None")
Info.mail = smallButton("BOTTOMRIGHT", -4, 4, "Interface\\Icons\\INV_Letter_15")

local on = {} -- [piece key] = Fathom's version shows

local function shown(key) return on[key] == true end

---------------------------------------------------------------------------
-- Zone and difficulty
---------------------------------------------------------------------------

local PVP_COLOUR = { friendly = "good", sanctuary = "accentHi", contested = "warn", hostile = "bad", combat = "bad", arena = "bad" }
-- The same in words, after the name while the game's colour-blind mode is
-- on (R4.4): on a small map a word on every zone name crowds it, and the
-- players who need it have the mode on, as the game's own frames expect.
-- Where the game has its own words (live ZoneText.lua, translated, with
-- their brackets) they are used: SANCTUARY_TERRITORY, CONTESTED_TERRITORY,
-- FREE_FOR_ALL_TERRITORY (arenas) and COMBAT_ZONE. For friendly and
-- hostile zones the game says whose territory it is
-- (FACTION_CONTROLLED_TERRITORY, "(Horde Territory)"), which doesn't say
-- whether it is dangerous to you, so Fathom says "Friendly" or "Hostile",
-- in the game's own translated reaction words (FACTION_STANDING_LABEL5
-- and 2, through Fathom.ColourBlind.StandingWord).
local PVP_GAME = { sanctuary = "SANCTUARY_TERRITORY", contested = "CONTESTED_TERRITORY", arena = "FREE_FOR_ALL_TERRITORY",
    combat = "COMBAT_ZONE" }
local PVP_STANDING = { friendly = 5, hostile = 2 }
local PVP_WORDS = { sanctuary = "Sanctuary", contested = "Contested", combat = "Combat zone", arena = "Arena" }
local ColourBlind = Fathom.ColourBlind

-- "(Contested Territory)", or nil for a zone with no state.
local function pvpWords(kind)
    local game = PVP_GAME[kind] and _G[PVP_GAME[kind]]
    if type(game) == "string" and game ~= "" then return game end
    local standing = PVP_STANDING[kind] and ColourBlind.StandingWord(PVP_STANDING[kind])
    if standing and standing ~= "" then return L["(%s)"]:format(standing) end
    return PVP_WORDS[kind] and L["(%s)"]:format(L[PVP_WORDS[kind]])
end
Info.PvpWords = pvpWords

local function zonePvp()
    local ok, kind
    if C_PvP and C_PvP.GetZonePVPInfo then
        ok, kind = pcall(C_PvP.GetZonePVPInfo)
    elseif GetZonePVPInfo then
        ok, kind = pcall(GetZonePVPInfo)
    end
    if ok and readable(kind) and type(kind) == "string" then return kind end
end

function Info.UpdateZone()
    local fs = Info.zone
    if not shown("zone") then fs:Hide() return end
    local ok, name = pcall(GetMinimapZoneText)
    name = ok and readable(name) and type(name) == "string" and name or ""
    local kind = zonePvp() or ""
    local words = name ~= "" and ColourBlind.On() and pvpWords(kind)
    if words then name = L["%s %s"]:format(name, words) end
    fs:SetText(name)
    fs:SetTextColor(host:Color(PVP_COLOUR[kind] or "text"))
    fs:Show()
end

function Info.UpdateDifficulty()
    local fs = Info.difficulty
    if not shown("difficulty") then fs:Hide() return end
    local ok, _, kind, _, difficultyName = pcall(GetInstanceInfo)
    local inside = ok and readable(kind) and kind ~= "none"
    if inside and readable(difficultyName) and difficultyName ~= "" then
        fs:SetText(difficultyName)
        fs:Show()
    else
        fs:SetText("")
        fs:Hide()
    end
end

---------------------------------------------------------------------------
-- Clock
---------------------------------------------------------------------------

local clockTimer

local function clockText(db)
    local h, m
    if db.realmTime and GetGameTime then
        h, m = GetGameTime()
    else
        h, m = tonumber(date("%H")), tonumber(date("%M"))
    end
    if not (h and m) then return "" end
    if db.clock24 then return ("%02d:%02d"):format(h, m) end
    local suffix = h < 12 and L["AM"] or L["PM"]
    h = h % 12
    if h == 0 then h = 12 end
    return ("%d:%02d %s"):format(h, m, suffix)
end
Info.ClockText = clockText

local function stopClock()
    if clockTimer then clockTimer:Cancel() end
    clockTimer = nil
end

-- Draw the time, then wake at the start of the next minute (the
-- calendar's date changes at midnight too).
local function tickClock()
    Info.clock.text:SetText(clockText(host:GetDB()))
    if Info.UpdateCalendar then Info.UpdateCalendar() end
    stopClock()
    local sec = tonumber(date("%S")) or 0
    clockTimer = C_Timer.NewTimer(60 - sec + 0.05, tickClock)
end

function Info.UpdateClock()
    local running = shown("clock") and overlay:IsVisible()
    Info.clock:SetShown(shown("clock"))
    if running then tickClock() else stopClock() end
end
Info.ClockRunning = function() return clockTimer ~= nil end

Info.clock:RegisterForClicks("LeftButtonUp")
Info.clock:SetScript("OnClick", function()
    -- The game's clock settings (alarm, local or realm time), as its own
    -- clock button opens them.
    if not TimeManager_Toggle then pcall(C_AddOns.LoadAddOn, "Blizzard_TimeManager") end
    if TimeManager_Toggle then TimeManager_Toggle() end
end)
Info.clock:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L["Clock"])
    local db = host:GetDB()
    local localTime = clockText({ clock24 = db.clock24, realmTime = false })
    GameTooltip:AddLine(L["Your time: %s"]:format(localTime), 1, 1, 1)
    if GetGameTime then
        GameTooltip:AddLine(L["Realm time: %s"]:format(clockText({ clock24 = db.clock24, realmTime = true })), 1, 1, 1)
    end
    GameTooltip:AddLine(L["Click for the game's clock and alarm settings."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
Info.clock:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Coordinates
---------------------------------------------------------------------------

local coordTicker

-- The player's position on the best map for them, as 0..1 numbers, or nil
-- when there is none to show (in many instances, on a loading screen, or
-- when the game keeps it from addons).
function Info.Position()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not readable(mapID) then return nil end
    local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not okPos or not readable(pos) or type(pos) ~= "table" then return nil end
    local okXY, x, y = pcall(pos.GetXY, pos)
    if not okXY or not readable(x) or not readable(y) then return nil end
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    if x == 0 and y == 0 then return nil end -- the game's "nowhere"
    return x, y
end

-- The player's world position (UnitPosition: plain numbers, no table), or
-- nil when the game gives none (instances) or keeps it from addons.
local function worldPosition()
    if not UnitPosition then return nil end
    local ok, wy, wx, _, instance = pcall(UnitPosition, "player")
    if not ok or not readable(wx) or not readable(wy) or not readable(instance) then return nil end
    if type(wx) ~= "number" or type(wy) ~= "number" then return nil end
    return wx, wy, instance
end

-- Info.Position, read again only when the player moved or the map changed.
-- GetPlayerMapPosition makes a new table on every call, so five calls a
-- second standing still were garbage (in game, Fathom's
-- minimap memory 0.6 to 2.4 MB in 50 minutes). Without a readable world
-- position, read it every time, as before.
-- Only a read that gave a position is kept: an empty one (restricted,
-- secret, a loading gap) is asked again next tick, so the text comes back
-- without moving. Standing still while the map position turns restricted
-- keeps showing the last good one (the player hasn't moved, so it is right).
local last = {} -- mapID, wx, wy, instance, x, y
local function position()
    local wx, wy, instance = worldPosition()
    local mapID
    if wx and C_Map and C_Map.GetBestMapForUnit then
        local okMap
        okMap, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if not okMap or not readable(mapID) then wx = nil end
    end
    if wx and last.wx == wx and last.wy == wy and last.mapID == mapID and last.instance == instance then
        return last.x, last.y
    end
    local x, y = Info.Position()
    if x then
        last.mapID, last.wx, last.wy, last.instance, last.x, last.y = mapID, wx, wy, instance, x, y
    else
        last.wx = nil
    end
    return x, y
end

local FORMATS = { [0] = "%.0f, %.0f", "%.1f, %.1f", "%.2f, %.2f" }

function Info.UpdateCoords()
    local x, y = position()
    local words = ""
    if x then
        local fmt = FORMATS[host:GetDB().coords.decimals] or FORMATS[1]
        words = fmt:format(x * 100, y * 100)
    end
    -- Five times a second, mostly standing still: set only what changed.
    if words ~= Info.coordsText then
        Info.coordsText = words
        Info.coords:SetText(words)
    end
end

local function stopCoords()
    if coordTicker then coordTicker:Cancel() end
    coordTicker = nil
end

function Info.StartCoords()
    local want = host:GetDB().coords.enabled and overlay:IsVisible()
    Info.coords:SetShown(host:GetDB().coords.enabled)
    if not want then return stopCoords() end
    wipe(last) -- read afresh when the map shows again
    Info.UpdateCoords()
    if not coordTicker then coordTicker = C_Timer.NewTicker(0.2, Info.UpdateCoords) end
end
Info.CoordsRunning = function() return coordTicker ~= nil end

---------------------------------------------------------------------------
-- Frame rate, latency and durability (roadmap 5.1)
---------------------------------------------------------------------------

-- Three lines down the top left of the map (or another corner, or under
-- it: stats.position), each its own setting (all off by default),
-- stacked with no gap for one that is off.
-- Frame rate and latency have no events: one ticker reads both once a
-- second, only while the map shows and one of them is on. Durability is
-- read on UPDATE_INVENTORY_DURABILITY (and when gear changes), only while
-- it is on and the map shows; below the warning percent it turns the "bad" colour and
-- blinks with an animation group (the client runs it, no Lua per frame),
-- and the number is always there, so it never says it by colour alone.
-- This is a display on Fathom's map, not a warning: the game's own
-- durability figure (and OneForAll's warning) are untouched.
Info.fps = text("TOPLEFT", 4, -36, "LEFT")
Info.latency = text("TOPLEFT", 4, -48, "LEFT")
Info.durability = CreateFrame("Frame", nil, overlay)
Info.durability:SetSize(40, 12)
Info.durability.icon = Info.durability:CreateTexture(nil, "ARTWORK")
Info.durability.icon:SetPoint("LEFT")
Info.durability.text = Info.durability:CreateFontString(nil, "OVERLAY")
Info.durability.text:SetPoint("LEFT", Info.durability.icon, "RIGHT", 2, 0)
Info.durability.text:SetJustifyH("LEFT")

-- The game's repair icon: the atlas the forever client's merchant frame
-- uses (Blizzard_UIPanels_Game/Mainline/MerchantFrame.xml,
-- "SpellIcon-256x256-Repair"), else the file its vanilla merchant frame
-- uses, the single-item half of the sheet (Vanilla/MerchantFrame.xml).
Info.REPAIR_ATLAS = "SpellIcon-256x256-Repair"
Info.REPAIR_FILE = "Interface\\MerchantFrame\\UI-Merchant-RepairIcons"
function Info.SetRepairIcon()
    local icon, C = Info.durability.icon, _G.C_Texture
    if C and C.GetAtlasInfo and C.GetAtlasInfo(Info.REPAIR_ATLAS) then
        -- The atlas sets its own region of the sheet: nothing after it.
        icon:SetTexCoord(0, 1, 0, 1)
        icon:SetAtlas(Info.REPAIR_ATLAS)
    else
        icon:SetTexture(Info.REPAIR_FILE)
        icon:SetTexCoord(0, 0.28125, 0, 0.5625)
    end
end
Info.SetRepairIcon()

-- The blink: alpha down and back, looping, played only below the warning.
local blink = Info.durability:CreateAnimationGroup()
blink:SetLooping("BOUNCE")
local fade = blink:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(0.25)
fade:SetDuration(0.6)
fade:SetSmoothing("IN_OUT")
Info.blink = blink

local statsTicker

local function stats() return host:GetDB().stats end

-- A number the game gave, or nil (secret, missing or not a number).
local function number(v)
    if v ~= nil and readable(v) and type(v) == "number" then return v end
end

-- Set a font string's text only when it changed (once a second, mostly
-- the same).
local function setText(fs, words)
    if fs.shownText ~= words then
        fs.shownText = words
        fs:SetText(words)
    end
end

function Info.FpsText()
    local ok, fps = pcall(GetFramerate)
    fps = ok and number(fps)
    return fps and L["%d fps"]:format(math.floor(fps + 0.5)) or ""
end

function Info.LatencyText()
    local ok, _, _, home, world = pcall(GetNetStats)
    if not ok then return "" end
    home, world = number(home), number(world)
    local show = stats().latencyShow
    if show == "both" then
        if not (home and world) then return "" end
        return L["%d / %d ms"]:format(home, world)
    end
    local ms = (show == "home") and home or world
    return ms and L["%d ms"]:format(ms) or ""
end

-- The lowest durability of the equipped items that have one, as a whole
-- percent, or nil when none has.
function Info.LowestDurability()
    local lowest
    for slot = 1, 19 do
        local ok, cur, max = pcall(GetInventoryItemDurability, slot)
        cur, max = ok and number(cur), ok and number(max)
        if cur and max and max > 0 then
            local pct = cur / max * 100
            if not lowest or pct < lowest then lowest = pct end
        end
    end
    return lowest and math.floor(lowest)
end

-- What the map keeps for the bottom left corner: the drawer button (shown,
-- or holding Fathom's addon menu) and the addon menu 4 px above it
-- (Drawer.lua), in the overlay's units. Read only.
-- A size the game gives for its addon menu, or 0 (nil or secret).
local function menuSize(v)
    if v ~= nil and readable(v) and type(v) == "number" then return v end
    return 0
end
function Info.BottomReserved()
    local Drawer, db = ns.Drawer, host:GetDB()
    if not Drawer then return 0 end
    local toggle = Drawer.toggle
    local menu = db.compartment.enabled and ns.Resolve("AddonCompartmentFrame")
    if menu and not menu:IsShown() then menu = nil end
    if not (toggle:IsShown() or menu) then return 0 end
    local top = 4 + (toggle:GetHeight() or 0)
    if menu then top = top + 4 + menuSize(menu:GetHeight()) end
    return top
end

-- Which lines are wanted: frame rate and latency while on, durability
-- while on and some gear has durability (Info.durabilityPct).
local function wanted(f)
    local s = stats()
    if f == Info.fps then return s.fps end
    if f == Info.latency then return s.latency end
    return s.durability and Info.durabilityPct ~= nil
end

-- Where the lines go (stats.position): a corner of the map or under it.
-- Lines run down from a top corner and up from a bottom one, in the same
-- order (frame rate on top); on the right they are right-justified, the
-- durability icon after its number.
--   topleft      the default: down the left, under the difficulty line
--                (which keeps its place even when it is empty, so the
--                lines don't jump on entering an instance).
--   topright     beside the calendar and tracking buttons, under the
--                difficulty line (a wide line runs left across the map),
--                down to above the clock, coordinates, drawer button and
--                addon menu.
--   bottomleft   beside the drawer button and addon menu, above the
--                clock and coordinates (centred, they would meet a wide
--                line on a small map), clear of Fathom's minimap button on
--                the left edge.
--   bottomright  beside the mail and expansion buttons, above the clock
--                and coordinates and the drawer button and addon menu.
--   below        centred under the map, outside it.
-- The offsets don't depend on whether the clock, coordinates, difficulty,
-- calendar, tracking, mail or expansion button show, so the lines don't
-- jump when one of them comes or goes. They do follow the calendar
-- button's width (the date, a "!") and the drawer button and addon menu's
-- sizes and whether those show (laid out again when they change). Under
-- Fathom's map at the bottom of the screen, where they would be cut off,
-- the "below" lines go above the map instead.
Info.STAT_POSITIONS = { topleft = true, topright = true, bottomleft = true, bottomright = true, below = true }
local function statsPosition()
    local p = stats().position
    return Info.STAT_POSITIONS[p] and p or "topleft"
end
Info.StatsPosition = statsPosition

-- The width of the column of buttons in a corner, in the overlay's units.
-- Left: the drawer button, and the addon menu above it while shown.
-- Right: the calendar (it widens with the date), tracking, mail and the
-- expansion button, 18 wide.
local function leftColumn()
    local Drawer, w = ns.Drawer, 18
    if Drawer then w = math.max(w, Drawer.toggle:GetWidth() or 0) end
    local menu = host:GetDB().compartment.enabled and ns.Resolve("AddonCompartmentFrame")
    if menu and menu:IsShown() then w = math.max(w, menuSize(menu:GetWidth())) end
    return w
end
local function rightColumn() return math.max(18, Info.calendar:GetWidth() or 0) end

-- The places, each as: the anchor point (on the overlay), x, the first
-- line's distance in from the map's top or bottom edge (or below it), the
-- room the lines have from there (nil: no limit), whether they grow up,
-- and the side they are justified to.
local function place(where, scale, height)
    -- Under the zone name and the difficulty line, as Info.Style places it.
    local underDifficulty = 13 + math.floor(11 * scale + 0.5) + math.ceil(10 * scale)
    local clockBand = 4 + math.ceil(16 * scale) + math.ceil(12 * scale) -- clock and coordinates
    -- A wide line runs across the map: on the right too, clear of the
    -- clock and coordinates and of the drawer button and addon menu.
    local bottomBand = math.max(clockBand, Info.BottomReserved() + 2)
    if where == "topright" then
        return "TOPRIGHT", -(8 + rightColumn()), underDifficulty, height - bottomBand - underDifficulty, false, "RIGHT"
    elseif where == "bottomleft" then
        return "BOTTOMLEFT", 8 + leftColumn(), clockBand, height - underDifficulty - clockBand, true, "LEFT"
    elseif where == "bottomright" then
        return "BOTTOMRIGHT", -(8 + 18), bottomBand, height - underDifficulty - bottomBand, true, "RIGHT"
    elseif where == "below" then
        return "TOP", 0, 4, nil, false, "CENTER"
    end
    -- Top left: down to the drawer button and addon menu in the corner.
    return "TOPLEFT", 4, underDifficulty, height - Info.BottomReserved() - 2 - underDifficulty, false, "LEFT"
end

-- The durability icon on the side the line reads from: before the number
-- on the left and in the middle, after it on the right.
local durabilitySide
local function sideDurability(justify)
    local side = justify == "RIGHT" and "RIGHT" or "LEFT"
    if side == durabilitySide then return end
    durabilitySide = side
    local d = Info.durability
    d.icon:ClearAllPoints()
    d.text:ClearAllPoints()
    d.icon:SetPoint(side)
    if side == "RIGHT" then
        d.text:SetPoint("RIGHT", d.icon, "LEFT", -2, 0)
    else
        d.text:SetPoint("LEFT", d.icon, "RIGHT", 2, 0)
    end
    d.text:SetJustifyH(side)
end

-- Stack the wanted lines at the chosen place with no gap for one that is
-- off. Lines that don't fit the room there (a small map with big text:
-- at the top left, the drawer button or addon menu in the bottom left
-- corner) are left out, the last first (durability, then latency): the
-- buttons are the player's own. Durability blinks only while it shows.
-- Runs on a change (settings, size, text size, durability), never on the
-- once-a-second ticker.
local LINES = { Info.fps, Info.latency, Info.durability }

-- Under Fathom's map, would n lines of step reach past the bottom of the
-- screen? Then they go above the map. Only for Fathom's own map (the
-- game's sits in its cluster at the top right); a frame with no place yet
-- counts as clear.
local function offScreenBelow(n, step)
    if not host:GetDB().map.enabled then return false end
    -- The overlay's bottom in its own units, as the lines are: the
    -- screen's bottom is 0.
    local ok, bottom = pcall(overlay.GetBottom, overlay)
    if not ok or bottom == nil or not readable(bottom) or type(bottom) ~= "number" then return false end
    return bottom < 4 + n * step
end
Info.OffScreenBelow = offScreenBelow

-- The addon menu showing or hiding changes the bottom left corner: laid
-- out again. A script hook on the game's frame (no field written on it),
-- once; the set of hooked frames is Fathom's own.
local layoutStats
local menuHooked = setmetatable({}, { __mode = "k" })
local function watchMenu()
    local menu = ns.Resolve("AddonCompartmentFrame")
    if not menu or menuHooked[menu] or not menu.HookScript then return end
    menuHooked[menu] = true
    local function again() layoutStats() end
    pcall(menu.HookScript, menu, "OnShow", again)
    pcall(menu.HookScript, menu, "OnHide", again)
end

function layoutStats()
    watchMenu()
    local scale = host:FrameTextScale()
    local step = math.ceil(12 * scale)
    local height = overlay:GetHeight() or 0
    local point, x, from, room, up, justify = place(statsPosition(), scale, height)
    if height <= 0 then room = nil end -- (no size yet: no limit)
    local n = 0
    for _, f in ipairs(LINES) do
        local show = wanted(f) and (not room or (n + 1) * step <= room)
        f:SetShown(show)
        if show then n = n + 1 end
    end
    local flip = point == "TOP" and offScreenBelow(n, step)
    sideDurability(justify)
    Info.fps:SetJustifyH(justify)
    Info.latency:SetJustifyH(justify)
    local i = 0
    for _, f in ipairs(LINES) do
        if f:IsShown() then
            f:ClearAllPoints()
            if point == "TOP" and flip then
                f:SetPoint("BOTTOM", overlay, "TOP", x, from + (n - 1 - i) * step)
            elseif point == "TOP" then
                f:SetPoint("TOP", overlay, "BOTTOM", x, -(from + i * step))
            elseif up then
                f:SetPoint(point, overlay, point, x, from + (n - 1 - i) * step)
            else
                f:SetPoint(point, overlay, point, x, -(from + i * step))
            end
            i = i + 1
        end
    end
    local low = Info.durability:IsShown() and Info.durabilityPct < stats().warn
    if low and not blink:IsPlaying() then
        blink:Play()
    elseif not low and blink:IsPlaying() then
        blink:Stop()
    end
end
Info.LayoutStats = layoutStats

-- Laid out again when the map changes size outside a settings change (its
-- Edit Mode scale, a resize the game made after combat), and, under the
-- map, when Fathom's map is moved or scaled in Edit Mode. Fathom's own
-- frames: the overlay and the map's holder.
overlay:SetScript("OnSizeChanged", function() layoutStats() end)
local function moved()
    if statsPosition() == "below" then layoutStats() end
end
hooksecurefunc(ns.Map.holder, "SetPoint", moved)
hooksecurefunc(ns.Map.holder, "SetScale", moved)

function Info.UpdateStats()
    local s = stats()
    if s.fps then setText(Info.fps, Info.FpsText()) end
    if s.latency then setText(Info.latency, Info.LatencyText()) end
end

function Info.UpdateDurability()
    local s, d = stats(), Info.durability
    local pct = s.durability and Info.LowestDurability() or nil
    Info.durabilityPct = pct
    if pct then
        local low = pct < s.warn
        setText(d.text, L["%d%%"]:format(pct))
        d.text:SetTextColor(host:Color(low and "bad" or "text"))
        if low then d.icon:SetVertexColor(host:Color("bad")) else d.icon:SetVertexColor(1, 1, 1) end
        d:SetWidth(math.ceil(d.icon:GetWidth() + 2 + (d.text:GetStringWidth() or 0)))
    end
    layoutStats()
end
Info.Blinking = function() return blink:IsPlaying() end

local function stopStats()
    if statsTicker then statsTicker:Cancel() end
    statsTicker = nil
end

-- The durability events: registered only while durability is on and the
-- map shows (showing it reads durability again).
local gear = CreateFrame("Frame")
gear:SetScript("OnEvent", function() Info.UpdateDurability() end)
local GEAR_EVENTS = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" }
local function watchGear(want)
    for _, e in ipairs(GEAR_EVENTS) do
        if want then pcall(gear.RegisterEvent, gear, e) else gear:UnregisterEvent(e) end
    end
end
Info.gearEvents = gear

-- Show the lines that are on and run the once-a-second ticker only while
-- the map shows and frame rate or latency is on.
function Info.StartStats()
    local s = stats()
    local visible = overlay:IsVisible()
    if not s.fps then setText(Info.fps, "") end
    if not s.latency then setText(Info.latency, "") end
    watchGear(s.durability and visible)
    Info.UpdateDurability()
    if not ((s.fps or s.latency) and visible) then return stopStats() end
    Info.UpdateStats()
    if not statsTicker then statsTicker = C_Timer.NewTicker(1, Info.UpdateStats) end
end
Info.StatsRunning = function() return statsTicker ~= nil end

-- Everything off while the map is hidden.
function Info.StopStats()
    stopStats()
    watchGear(false)
end

---------------------------------------------------------------------------
-- Calendar
---------------------------------------------------------------------------

function Info.UpdateCalendar()
    local b = Info.calendar
    if not shown("calendar") then b:Hide() return end
    local invites = 0
    if C_Calendar and C_Calendar.GetNumPendingInvites then
        local ok, n = pcall(C_Calendar.GetNumPendingInvites)
        if ok and readable(n) and type(n) == "number" then invites = n end
    end
    b.invites = invites
    -- An invitation also marks the date with "!", always: the accent
    -- colour alone doesn't say it to everyone (R4.4), and the mark is one
    -- character on a button that shows only the date.
    local day = tostring(tonumber(date("%d")) or "")
    b.text:SetText(invites > 0 and L["%s!"]:format(day) or day)
    Kit.SetBorder(b.edge, invites > 0 and "accent" or "line2")
    b.text:SetTextColor(host:Color(invites > 0 and "accent" or "text"))
    -- As wide as the date at the frame text size; it grows to the left,
    -- away from the map's edge, and keeps its height (the tracking button
    -- sits under it).
    local w = math.max(18, math.ceil((b.text:GetStringWidth() or 0) + 6))
    local was = b:GetWidth()
    b:SetWidth(w)
    b:Show()
    -- Lines beside it (top right) move over when it widens or narrows.
    if w ~= was and statsPosition() == "topright" then Info.LayoutStats() end
end

Info.calendar:SetScript("OnClick", function()
    if ToggleCalendar then ToggleCalendar() end
end)
Info.calendar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L["Calendar"])
    if (self.invites or 0) > 0 then
        GameTooltip:AddLine(L["You have an invitation waiting."], 1, 1, 1, true)
    end
    GameTooltip:AddLine(L["Click to open the calendar."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)

---------------------------------------------------------------------------
-- Tracking
---------------------------------------------------------------------------

-- The tracking calls: C_Minimap on newer clients, globals on older ones.
local function trackingApi()
    if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo and C_Minimap.SetTracking then
        return C_Minimap.GetNumTrackingTypes, C_Minimap.GetTrackingInfo, C_Minimap.SetTracking
    end
    if GetNumTrackingTypes and GetTrackingInfo and SetTracking then
        return GetNumTrackingTypes, GetTrackingInfo, SetTracking
    end
end

-- Each kind of tracking as { index, name, texture, active }.
function Info.TrackingList()
    local count, info = trackingApi()
    local out = {}
    if not count then return out end
    local ok, n = pcall(count)
    if not ok or type(n) ~= "number" then return out end
    for i = 1, n do
        local okInfo, a, b, c = pcall(info, i)
        if okInfo then
            local name, texture, active
            if type(a) == "table" then
                name, texture, active = a.name, a.texture, a.active
            else
                name, texture, active = a, b, c
            end
            if readable(name) and type(name) == "string" then
                if not readable(texture) then texture = nil end
                out[#out + 1] = { index = i, name = name, texture = texture, active = readable(active) and (active == true or active == 1) }
            end
        end
    end
    return out
end

function Info.SetTracking(index, active)
    local _, _, set = trackingApi()
    if set then pcall(set, index, active) end
end

function Info.UpdateTracking()
    local b = Info.tracking
    local usable = trackingApi() ~= nil and MenuUtil ~= nil
    if not (shown("tracking") and usable) then b:Hide() return end
    local icon = "Interface\\Minimap\\Tracking\\None"
    for _, t in ipairs(Info.TrackingList()) do
        if t.active and t.texture then icon = t.texture break end
    end
    b.icon:SetTexture(icon)
    b:Show()
end

Info.tracking:SetScript("OnClick", function(self)
    if not MenuUtil then return end
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle(L["Tracking"])
        for _, t in ipairs(Info.TrackingList()) do
            root:CreateCheckbox(t.name,
                function()
                    for _, now in ipairs(Info.TrackingList()) do
                        if now.index == t.index then return now.active end
                    end
                    return false
                end,
                function()
                    local active = false
                    for _, now in ipairs(Info.TrackingList()) do
                        if now.index == t.index then active = now.active end
                    end
                    Info.SetTracking(t.index, not active)
                end)
        end
    end)
end)
Info.tracking:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L["Tracking"])
    GameTooltip:AddLine(L["Click to choose what the minimap shows."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)

---------------------------------------------------------------------------
-- Mail
---------------------------------------------------------------------------

function Info.UpdateMail()
    local b = Info.mail
    local ok, has = pcall(HasNewMail)
    b:SetShown(shown("mail") and ok and readable(has) and has == true)
end

Info.mail:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L["New mail"])
    local senders = { pcall(GetLatestThreeSenders) }
    local any = false
    if table.remove(senders, 1) then
        for _, name in ipairs(senders) do
            if readable(name) and type(name) == "string" then
                GameTooltip:AddLine(L["From %s"]:format(name), 1, 1, 1)
                any = true
            end
        end
    end
    if not any then GameTooltip:AddLine(L["A letter is waiting at a mailbox."], 1, 1, 1, true) end
    GameTooltip:Show()
end)

---------------------------------------------------------------------------
-- Expansion and world map buttons
---------------------------------------------------------------------------

-- Fathom's versions are secure buttons that click the game's own button
-- (type "click", clickbutton), which stays where Fathom hides it. So the
-- game's button does what it always does, from the game's own code: Fathom
-- never opens the expansion summary or the world map itself. Attributes
-- and showing or hiding these buttons happen out of combat. A piece whose
-- game button this client doesn't have (the world map button exists only
-- on classic-style clients) gets no button.
local PROXIES = {
    { key = "landing", point = "BOTTOMRIGHT", x = -4, y = 26, icon = "Interface\\Icons\\INV_Misc_Book_09",
        title = "Expansion summary", follow = true },
    { key = "worldmap", point = "TOPRIGHT", x = -4, y = -64, icon = "Interface\\Icons\\INV_Misc_Map_01",
        title = "World map" },
}
Info.proxies = {}

local function makeProxy(def)
    local game = ns.Hide.Frames(def.key)[1]
    if not game then return end
    local b = CreateFrame("Button", "FathomMinimap_" .. def.key, overlay, "SecureActionButtonTemplate")
    b:SetSize(18, 18)
    b:SetPoint(def.point, overlay, def.point, def.x, def.y)
    b.bg = Kit.Fill(b, "bg", "BACKGROUND", 0.8)
    b.bg:SetAllPoints()
    b.edge = Kit.Border(b, "line2")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexture(def.icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Down and up, as the game's own buttons: the secure template acts on
    -- the down click when "cast on key down" is on.
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:Hide()
    local p = { def = def, button = b, game = game, gameShown = game:IsShown() and true or false }
    Info.proxies[def.key] = p
    host:RunOutOfCombat(function()
        b:SetAttribute("type", "click")
        b:SetAttribute("clickbutton", game)
    end, "proxy." .. def.key)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L[def.title])
        GameTooltip:AddLine(L["Click to open it."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- The expansion button shows only while the game's would (the game
    -- shows it once the expansion's summary is open to you).
    if def.follow then
        local function follow()
            p.gameShown = game:IsShown() and true or false
            Info.UpdateProxies()
        end
        hooksecurefunc(game, "Show", follow)
        hooksecurefunc(game, "Hide", follow)
        hooksecurefunc(game, "SetShown", follow)
    end
end

function Info.UpdateProxies()
    for key, p in pairs(Info.proxies) do
        local want = shown(key) and (not p.def.follow or p.gameShown)
        host:RunOutOfCombat(function() p.button:SetShown(want) end, "proxyShown." .. key)
    end
end

for _, def in ipairs(PROXIES) do makeProxy(def) end

---------------------------------------------------------------------------
-- Look, settings and events
---------------------------------------------------------------------------

-- Every text follows the account's frame text size all the way (R4.4);
-- what holds it grows with it: the difficulty line moves down under a
-- taller zone name, the clock's click area and the calendar button grow,
-- and the coordinates sit over the taller clock.
function Info.Style()
    local scale = host:FrameTextScale()
    host:SetFont(Info.zone, "bodyBold", 11, "OUTLINE")
    host:SetFont(Info.difficulty, "body", 10, "OUTLINE")
    host:SetFont(Info.clock.text, "mono", 11, "OUTLINE")
    host:SetFont(Info.coords, "mono", 10, "OUTLINE")
    host:SetFont(Info.calendar.text, "bodyBold", 9, "")
    host:SetFont(Info.fps, "mono", 10, "OUTLINE")
    host:SetFont(Info.latency, "mono", 10, "OUTLINE")
    host:SetFont(Info.durability.text, "mono", 10, "OUTLINE")
    Info.fps:SetTextColor(host:Color("muted"))
    Info.latency:SetTextColor(host:Color("muted"))
    local icon = math.ceil(11 * scale)
    Info.durability.icon:SetSize(icon, icon)
    Info.durability:SetHeight(icon)
    Info.difficulty:SetTextColor(host:Color("warn"))
    Info.clock.text:SetTextColor(host:Color("text"))
    Info.coords:SetTextColor(host:Color("muted"))
    local db = host:GetDB()
    local w = math.max(40, (db.size or 180) - 56)
    Info.zone:SetWidth(w)
    Info.difficulty:ClearAllPoints()
    Info.difficulty:SetPoint("TOPLEFT", overlay, "TOPLEFT", 4, -(9 + math.floor(11 * scale + 0.5)))
    -- The clock's click area grows with the frame text size (Kit.px is for
    -- windows; these are frames in the world).
    Info.clock:SetSize(math.ceil(60 * scale), math.ceil(16 * scale))
    Info.coords:ClearAllPoints()
    Info.coords:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 2 + math.ceil(16 * scale))
end

function Info.UpdateAll()
    Info.UpdateZone()
    Info.UpdateDifficulty()
    Info.UpdateClock()
    Info.StartCoords()
    Info.StartStats()
    Info.UpdateCalendar()
    Info.UpdateTracking()
    Info.UpdateMail()
    Info.UpdateProxies()
end

-- db: the module's settings.
function Info.Apply(db)
    for _, p in ipairs(ns.PIECES) do on[p.key] = db[p.key].enabled and not p.move end
    Info.Style()
    Info.UpdateAll()
end

overlay:SetScript("OnShow", function()
    Info.UpdateClock()
    Info.StartCoords()
    Info.StartStats()
end)
overlay:SetScript("OnHide", function()
    stopClock()
    stopCoords()
    Info.StopStats()
end)

local events = CreateFrame("Frame")
local HANDLERS = {
    ZONE_CHANGED = { Info.UpdateZone }, ZONE_CHANGED_INDOORS = { Info.UpdateZone },
    ZONE_CHANGED_NEW_AREA = { Info.UpdateZone, Info.UpdateDifficulty },
    PLAYER_DIFFICULTY_CHANGED = { Info.UpdateDifficulty }, UPDATE_INSTANCE_INFO = { Info.UpdateDifficulty },
    UPDATE_PENDING_MAIL = { Info.UpdateMail }, MAIL_INBOX_UPDATE = { Info.UpdateMail }, MAIL_CLOSED = { Info.UpdateMail },
    CALENDAR_UPDATE_PENDING_INVITES = { Info.UpdateCalendar },
    MINIMAP_UPDATE_TRACKING = { Info.UpdateTracking },
    PLAYER_ENTERING_WORLD = { Info.UpdateAll },
}
for event in pairs(HANDLERS) do pcall(events.RegisterEvent, events, event) end
events:SetScript("OnEvent", function(_, event)
    for _, fn in ipairs(HANDLERS[event] or {}) do fn() end
end)

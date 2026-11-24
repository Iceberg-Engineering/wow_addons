-- Fettle_Minimap: what Fettle shows on the map, on a frame of its own on
-- top of the game's Minimap (wherever that is: Fettle's frame or the
-- game's). Zone name and instance difficulty at the top, calendar and
-- tracking buttons on the right, the clock, coordinates and mail at the
-- bottom. Each part is Fettle's version of a game piece and shows only
-- while that piece is Fettle's (or both).
--
-- Cost: event-driven, except two timers that run only while the map shows:
-- the clock wakes once a minute, the coordinates five times a second (and
-- only while they are on).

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

local on = {} -- [piece key] = Fettle's version shows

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
-- whether it is dangerous to you, so Fettle says "Friendly" or "Hostile",
-- in the game's own translated reaction words (FACTION_STANDING_LABEL5
-- and 2, through Fettle.ColourBlind.StandingWord).
local PVP_GAME = { sanctuary = "SANCTUARY_TERRITORY", contested = "CONTESTED_TERRITORY", arena = "FREE_FOR_ALL_TERRITORY",
    combat = "COMBAT_ZONE" }
local PVP_STANDING = { friendly = 5, hostile = 2 }
local PVP_WORDS = { sanctuary = "Sanctuary", contested = "Contested", combat = "Combat zone", arena = "Arena" }
local ColourBlind = Fettle.ColourBlind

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

local FORMATS = { [0] = "%.0f, %.0f", "%.1f, %.1f", "%.2f, %.2f" }

function Info.UpdateCoords()
    local x, y = Info.Position()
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
    Info.UpdateCoords()
    if not coordTicker then coordTicker = C_Timer.NewTicker(0.2, Info.UpdateCoords) end
end
Info.CoordsRunning = function() return coordTicker ~= nil end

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
    b:SetWidth(math.max(18, math.ceil((b.text:GetStringWidth() or 0) + 6)))
    b:Show()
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

-- Fettle's versions are secure buttons that click the game's own button
-- (type "click", clickbutton), which stays where Fettle hides it. So the
-- game's button does what it always does, from the game's own code: Fettle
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
    local b = CreateFrame("Button", "FettleMinimap_" .. def.key, overlay, "SecureActionButtonTemplate")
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
end)
overlay:SetScript("OnHide", function()
    stopClock()
    stopCoords()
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

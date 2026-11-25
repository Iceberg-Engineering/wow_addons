-- Chinwag core: settings (account-wide, or this character's own), the list of
-- message types, and which tab shows which message. No frames here, so it can
-- be tested on its own.

local _, ns = ...

local Core = {}
ns.Core = Core

Core.VERSION = 1 -- settings layout version

---------------------------------------------------------------------------
-- Message types
---------------------------------------------------------------------------

-- What a tab can show, in the order the settings list them. `key` is the
-- game's chat type group (ChatTypeGroup), so a tab filter means the same as
-- the game's own chat settings. ADDON is Chinwag's: lines that addons and
-- slash commands print straight to the chat window.
Core.SECTIONS = {
    { title = "Chat", types = {
        { key = "SAY", label = "Say" },
        { key = "EMOTE", label = "Emote" },
        { key = "YELL", label = "Yell" },
        { key = "WHISPER", label = "Whisper" },
        { key = "BN_WHISPER", label = "Battle.net whisper" },
        { key = "PARTY", label = "Party" },
        { key = "PARTY_LEADER", label = "Party leader" },
        { key = "RAID", label = "Raid" },
        { key = "RAID_LEADER", label = "Raid leader" },
        { key = "RAID_WARNING", label = "Raid warning" },
        { key = "INSTANCE_CHAT", label = "Instance" },
        { key = "INSTANCE_CHAT_LEADER", label = "Instance leader" },
        { key = "GUILD", label = "Guild" },
        { key = "OFFICER", label = "Officer" },
        { key = "GUILD_ACHIEVEMENT", label = "Guild news" },
        { key = "COMMUNITIES_CHANNEL", label = "Communities" },
    } },
    { title = "Creatures", types = {
        { key = "MONSTER_SAY", label = "Say" },
        { key = "MONSTER_EMOTE", label = "Emote" },
        { key = "MONSTER_YELL", label = "Yell" },
        { key = "MONSTER_WHISPER", label = "Whisper" },
        { key = "MONSTER_BOSS_EMOTE", label = "Boss emote" },
        { key = "MONSTER_BOSS_WHISPER", label = "Boss whisper" },
    } },
    { title = "Rewards", types = {
        { key = "COMBAT_XP_GAIN", label = "Experience" },
        { key = "COMBAT_HONOR_GAIN", label = "Honor" },
        { key = "COMBAT_FACTION_CHANGE", label = "Reputation" },
        { key = "SKILL", label = "Skill-ups" },
        { key = "LOOT", label = "Loot" },
        { key = "MONEY", label = "Money" },
        { key = "CURRENCY", label = "Currency" },
        { key = "TRADESKILLS", label = "Crafting" },
        { key = "OPENING", label = "Opening" },
        { key = "PET_INFO", label = "Pet info" },
        { key = "COMBAT_MISC_INFO", label = "Durability" },
        { key = "ACHIEVEMENT", label = "Achievements" },
    } },
    { title = "System", types = {
        { key = "SYSTEM", label = "System" },
        { key = "ADDON", label = "Addon messages" },
        { key = "ERRORS", label = "Errors" },
        { key = "CHANNEL", label = "Channel notices" },
        { key = "AFK", label = "Away" },
        { key = "DND", label = "Busy" },
        { key = "IGNORED", label = "Ignored" },
        { key = "BG_NEUTRAL", label = "Battleground" },
        { key = "BG_ALLIANCE", label = "Battleground Alliance" },
        { key = "BG_HORDE", label = "Battleground Horde" },
        { key = "TARGETICONS", label = "Target icons" },
        { key = "BN_INLINE_TOAST_ALERT", label = "Battle.net alerts" },
        { key = "PING", label = "Pings" },
    } },
}

-- The game's default "General" tab: everything except creature chatter in
-- other tabs, plus every channel.
local GENERAL = {
    "SAY", "EMOTE", "YELL", "WHISPER", "BN_WHISPER", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER",
    "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "GUILD", "OFFICER", "GUILD_ACHIEVEMENT",
    "COMMUNITIES_CHANNEL", "MONSTER_SAY", "MONSTER_EMOTE", "MONSTER_YELL", "MONSTER_WHISPER",
    "MONSTER_BOSS_EMOTE", "MONSTER_BOSS_WHISPER", "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN",
    "COMBAT_FACTION_CHANGE", "SKILL", "LOOT", "MONEY", "CURRENCY", "TRADESKILLS", "OPENING", "PET_INFO",
    "COMBAT_MISC_INFO", "ACHIEVEMENT", "SYSTEM", "ADDON", "ERRORS", "CHANNEL", "AFK", "DND", "IGNORED",
    "BG_NEUTRAL", "BG_ALLIANCE", "BG_HORDE", "TARGETICONS", "BN_INLINE_TOAST_ALERT", "PING",
}

local function set(list)
    local s = {}
    for _, k in ipairs(list) do s[k] = true end
    return s
end

function Core.NewTab(name, types, allChannels)
    return { name = name or "New tab", types = set(types or {}), channels = {}, allChannels = allChannels and true or false }
end

function Core.DefaultWindows()
    return {
        {
            point = { "BOTTOMLEFT", "BOTTOMLEFT", 32, 95 },
            width = 440, height = 190, selected = 1,
            tabs = {
                Core.NewTab("General", GENERAL, true),
                Core.NewTab("Loot", { "LOOT", "MONEY", "CURRENCY", "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN",
                    "COMBAT_FACTION_CHANGE", "SKILL", "TRADESKILLS", "OPENING" }),
            },
        },
    }
end

function Core.DefaultProfile()
    return {
        version = Core.VERSION,
        windows = Core.DefaultWindows(),
        fontSize = 13,
        themeFont = true, -- in Fathom: lines in the Text font from Fathom's Fonts and text page (Windows.LineFont)
        bgAlpha = 0.55,
        timestamps = "none", -- "none", "%H:%M" or "%H:%M:%S"
        editBox = "below", -- where the input box goes: "below", "above" or "inside" window 1
        gameButtons = true, -- show the game's chat menu / channel / voice buttons
        whisperWindows = "off", -- "off", "each" (a window per person) or "combined"
        whispersOnlyInWindow = false, -- with whisper windows on: keep whispers out of the other tabs
        keepHistory = true, -- keep chat lines between sessions (per character)
        historyHours = 24, -- ... for this long
        fade = false,
        fadeAfter = 120,
        locked = false,
        autoJoin = true,
        badChannels = {}, -- [channel key] = true: names the server turned down; never tried again
        channelStrikes = {}, -- [channel key] = logins on which a nameless "Invalid channel name" followed its join
        colors = {}, -- [chat type] = { r, g, b }, applied on every character
        needsImport = true, -- take the tabs from the game's chat on first login
    }
end

-- The anchor points a saved position may name.
local POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}
local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A number held to { min, max, whole } (whole: a count, rounded down).
local function clampTo(v, lim)
    local c = math.min(math.max(v, lim[1]), lim[2])
    if lim[3] then c = math.max(math.floor(c), lim[1]) end
    return c
end
Core.ClampTo = clampTo

-- A saved window size is kept when it is a number from the resize grip's
-- least (220 by 90) up to 8192, the most any screen gives in UI units;
-- anything else goes back to the default. Windows.lua draws it no bigger
-- than the screen (UIParent), and the grip stops there too.
Core.MIN_SIZE, Core.MAX_SIZE = { 220, 90 }, { 8192, 8192 }
local function windowSize(v, default, i)
    v = tonumber(v)
    if not finite(v) or v < Core.MIN_SIZE[i] or v > Core.MAX_SIZE[i] then return default end
    return v
end

-- A remembered whisper window place { point, width, height }, or nil.
local function sanePlace(v, width, height)
    if type(v) ~= "table" then return nil end
    local pt = v.point
    if not (type(pt) == "table" and POINTS[pt[1]] and POINTS[pt[2]] and finite(pt[3]) and finite(pt[4])) then
        return nil
    end
    return { point = { pt[1], pt[2], pt[3], pt[4] }, width = windowSize(v.width, width, 1),
        height = windowSize(v.height, height, 2) }
end

-- At most this many windows, and tabs in one window (the game has 10
-- chat windows; whisper windows add to them).
Core.MAX_WINDOWS, Core.MAX_TABS = 20, 50
-- Fading: lines fade after 5 seconds to an hour.
Core.FADE_AFTER = { 5, 3600, true }

-- Fills in anything missing (new settings in a later version, or a damaged
-- saved file), so the rest of the code can trust the shape.
function Core.Sanitize(p)
    if type(p) ~= "table" then p = {} end
    local d = Core.DefaultProfile()
    for k, v in pairs(d) do
        if p[k] == nil or type(p[k]) ~= type(v) or (type(v) == "number" and not finite(p[k])) then p[k] = v end
    end
    for key, v in pairs(p.badChannels) do
        if type(key) ~= "string" or v ~= true then p.badChannels[key] = nil end
    end
    for key, v in pairs(p.channelStrikes) do
        if type(key) ~= "string" or not finite(v) or v < 1 then p.channelStrikes[key] = nil end
    end
    local windows = {}
    for _, w in ipairs(p.windows) do
        if #windows < Core.MAX_WINDOWS and type(w) == "table" and type(w.tabs) == "table" then
            local tabs = {}
            for _, t in ipairs(w.tabs) do
                if #tabs < Core.MAX_TABS and type(t) == "table" then
                    if type(t.name) ~= "string" or t.name == "" then t.name = "Tab" end
                    if type(t.types) ~= "table" then t.types = {} end
                    if type(t.channels) ~= "table" then t.channels = {} end
                    for key in pairs(t.channels) do
                        if type(key) ~= "string" or Core.HiddenChannel(key) then t.channels[key] = nil end
                    end
                    t.allChannels = t.allChannels and true or false
                    if type(t.whisper) ~= "string" then t.whisper = nil end
                    tabs[#tabs + 1] = t
                end
            end
            if #tabs > 0 then
                w.tabs = tabs
                local pt = w.point
                if not (type(pt) == "table" and POINTS[pt[1]] and POINTS[pt[2]] and finite(pt[3]) and finite(pt[4])) then
                    w.point = { "CENTER", "CENTER", 0, 0 }
                end
                w.width = windowSize(w.width, 440, 1)
                w.height = windowSize(w.height, 190, 2)
                w.whispers = w.whispers == true or nil -- the "One window" whisper window
                local selected = tonumber(w.selected)
                w.selected = clampTo(finite(selected) and selected or 1, { 1, #tabs, true })
                windows[#windows + 1] = w
            end
        end
    end
    if #windows == 0 then windows = Core.DefaultWindows() end
    p.windows = windows
    p.fontSize = clampTo(p.fontSize, { 8, 24 })
    p.bgAlpha = clampTo(p.bgAlpha, { 0, 1 })
    p.fadeAfter = clampTo(p.fadeAfter, Core.FADE_AFTER)
    if p.timestamps ~= "none" and p.timestamps ~= "%H:%M" and p.timestamps ~= "%H:%M:%S" then p.timestamps = "none" end
    p.historyHours = Core.HistoryStep(p.historyHours, 0)
    if p.whisperWindows ~= "each" and p.whisperWindows ~= "combined" then p.whisperWindows = "off" end
    p.whispersOnlyInWindow = p.whispersOnlyInWindow == true
    -- Where the whisper windows were last (Core.RememberWhisperWindow):
    -- "One window"'s, and the last per-person one's. Nil until there is one.
    p.whisperPlace = sanePlace(p.whisperPlace, 320, 160)
    p.whisperSize = sanePlace(p.whisperSize, 320, 160)
    if p.editBox ~= "below" and p.editBox ~= "above" and p.editBox ~= "inside" then p.editBox = "below" end
    p.version = Core.VERSION
    return p
end

-- How long chat history is kept: 1 hour to 7 days.
Core.HISTORY_STEPS = { 1, 3, 6, 12, 24, 72, 168 }

-- The step nearest `hours`, moved `dir` steps (-1, 0, 1).
function Core.HistoryStep(hours, dir)
    local steps, at = Core.HISTORY_STEPS, 1
    hours = tonumber(hours) or 24
    for i, h in ipairs(steps) do
        if math.abs(h - hours) < math.abs(steps[at] - hours) then at = i end
    end
    at = math.min(math.max(at + (dir or 0), 1), #steps)
    return steps[at]
end

function Core.HistoryLabel(hours)
    if hours < 24 then return hours .. " h" end
    local days = math.floor(hours / 24 + 0.5)
    return days == 1 and "1 day" or (days .. " days")
end

function Core.CopyTable(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Core.CopyTable(v) end
    return c
end

---------------------------------------------------------------------------
-- Profiles: account-wide by default, or this character's own
---------------------------------------------------------------------------

-- db = ChinwagDB (account), char = ChinwagCharDB (this character).
function Core.InitDB(db, char)
    db = type(db) == "table" and db or {}
    char = type(char) == "table" and char or {}
    if db.enabled == nil then db.enabled = true end
    -- Which chat shows inside Fathom (Chinwag.lua, ns.ApplyShow): nil is on.
    for _, k in ipairs({ "showWindows", "hideGame" }) do
        if db[k] ~= nil and type(db[k]) ~= "boolean" then db[k] = nil end
    end
    db.profile = Core.Sanitize(db.profile)
    if char.useOwn then
        char.profile = Core.Sanitize(char.profile or Core.CopyTable(db.profile))
    end
    return db, char
end

function Core.Active(db, char)
    if char.useOwn and char.profile then return char.profile end
    return db.profile
end

-- Turns "this character uses its own settings" on or off. Turning it on
-- starts from a copy of the shared settings.
function Core.SetUseOwn(db, char, on)
    if on then
        char.profile = Core.Sanitize(Core.CopyTable(db.profile))
        char.useOwn = true
    else
        char.useOwn = false
    end
    return Core.Active(db, char)
end

-- Makes this character's own settings the shared ones; the character then
-- uses the shared settings again.
function Core.ShareOwn(db, char)
    if char.useOwn and char.profile then
        db.profile = Core.Sanitize(Core.CopyTable(char.profile))
        char.useOwn = false
        char.profile = nil
    end
end

---------------------------------------------------------------------------
-- Channels
---------------------------------------------------------------------------

-- "General - Elwynn Forest" and "general" both give "general": tabs keep
-- zone channels by their plain name, so they follow you between zones.
function Core.ChannelKey(name)
    if type(name) ~= "string" or name == "" then return nil end
    local base = name:match("^(.-)%s+%-%s+.+$") or name
    base = base:gsub("^%d+%.%s*", "")
    if base == "" then return nil end
    return base:lower(), base
end

---------------------------------------------------------------------------
-- Routing
---------------------------------------------------------------------------

-- From the game's ChatTypeGroup: event -> list of group keys.
function Core.BuildEventGroups(chatTypeGroup)
    local map = {}
    for group, events in pairs(chatTypeGroup or {}) do
        for _, ev in pairs(events) do
            map[ev] = map[ev] or {}
            table.insert(map[ev], group)
        end
    end
    for _, list in pairs(map) do table.sort(list) end
    return map
end

-- True when whispers show only in the whisper windows: the setting is on
-- and whisper windows are ("each" or "combined"). Off, it changes nothing.
function Core.WhispersOnlyInWindow(profile)
    return type(profile) == "table" and profile.whispersOnlyInWindow == true
        and (profile.whisperWindows == "each" or profile.whisperWindows == "combined")
end

-- True when some whisper tab would show this whisper line. A line kept out
-- of the other tabs must still show somewhere: whispers from before the
-- whisper windows were on, or from someone whose window was closed, stay
-- in the other tabs until that person has a whisper tab again.
-- Only whisper events are marked (Capture.TagWhisper: whispers, your
-- replies, away and busy replies); CHAT_MSG_IGNORED and the game's "No
-- player named X" (a system line) still go to General.
function Core.HasWhisperTab(profile, rec)
    for _, w in ipairs(profile.windows or {}) do
        for _, t in ipairs(w.tabs) do
            if t.whisper and (t.whisper == "*" or t.whisper == Core.WhisperTabKey(rec)) then return true end
        end
    end
    return false
end

-- A record is { groups = { ... } } or { channel = key } (key false when the
-- channel name could not be read). rec.whisper (set by Capture, never chat
-- text) marks a whisper line, either way. profile: when given and
-- Core.WhispersOnlyInWindow(profile), whisper lines match only whisper
-- windows. This is a filter at display time: the tabs' own lists of what
-- they show are never changed, so turning it off brings every line back.
function Core.Matches(tab, rec, profile)
    if tab.whisper then
        -- A whisper tab: one person ("?": someone whose name can't be
        -- read). "*" (the old combined tab, before it was split) takes all.
        return rec.whisper ~= nil and (tab.whisper == "*" or tab.whisper == Core.WhisperTabKey(rec))
    end
    if rec.whisper ~= nil and Core.WhispersOnlyInWindow(profile) and Core.HasWhisperTab(profile, rec) then
        return false
    end
    if rec.channel ~= nil then
        if tab.allChannels then return not (rec.channel and Core.HiddenChannel(rec.channel)) end
        if rec.channel == false then return next(tab.channels) ~= nil end
        return tab.channels[rec.channel] ~= nil
    end
    for _, g in ipairs(rec.groups or {}) do
        if tab.types[g] then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Duplicate lines from the game's own (hidden) chat windows
---------------------------------------------------------------------------

-- The game prints some lines (level-up, guild message of the day, /played) in
-- every chat window that is set to show them. Chinwag listens to all of them,
-- so it keeps the first copy and drops copies from other windows that arrive
-- at the same moment. Lines that repeat in the same window are kept.
function Core.NewDeduper()
    local seen, stamp = {}, nil
    local isSecret = ns.host:Secret().IsSecret
    return function(now, source, text, id)
        if type(text) ~= "string" or isSecret(text) then return false end
        if stamp ~= now then seen, stamp = {}, now end
        local key = tostring(id) .. "\1" .. text
        local first = seen[key]
        if first == nil then
            seen[key] = source
            return false
        end
        return first ~= source
    end
end

---------------------------------------------------------------------------
-- Import from the game's chat settings
---------------------------------------------------------------------------

-- api: { windowInfo(i) -> name, fontSize, r, g, b, a, shown, locked, docked;
--        messages(i) -> group keys...; channels(i) -> name, zoneID, name, zoneID ... ;
--        count = number of windows; combatLog = index to skip }
-- Returns a window list (all imported tabs in one window) and the font size,
-- or nil when nothing usable was found.
function Core.ImportFromGame(api)
    local tabs, fontSize = {}, nil
    for i = 1, api.count do
        if i ~= api.combatLog then
            local name, size, _, _, _, _, shown, _, docked = api.windowInfo(i)
            if name and (shown or docked) then
                local types = { api.messages(i) }
                local chans = { api.channels(i) }
                if #types > 0 or #chans > 0 then
                    local tab = Core.NewTab(name ~= "" and name or ("Tab " .. i), types)
                    if i == 1 then tab.types.ADDON = true end
                    for c = 1, #chans, 2 do
                        local key, display = Core.ChannelKey(chans[c])
                        if key and not Core.HiddenChannel(key) then tab.channels[key] = display end
                    end
                    tabs[#tabs + 1] = tab
                    if i == 1 and size and size > 0 then fontSize = size end
                end
            end
        end
    end
    if #tabs == 0 then return nil end
    local windows = Core.DefaultWindows()
    windows[1].tabs = tabs
    return windows, fontSize
end

---------------------------------------------------------------------------
-- Tabs and windows
---------------------------------------------------------------------------

-- Moves tab `ti` of window `wi` to window `to` (a new window when `to` is
-- nil). Empty windows other than the first are removed. Returns the window
-- index the tab ended up in.
function Core.MoveTab(profile, wi, ti, to)
    local from = profile.windows[wi]
    if not from or not from.tabs[ti] then return nil end
    if wi == 1 and #from.tabs == 1 then return nil end -- the first window keeps a tab
    local tab = table.remove(from.tabs, ti)
    if ti < from.selected then from.selected = from.selected - 1 end
    local target
    if to == nil then
        local p = from.point
        target = {
            point = { p[1], p[2], (p[3] or 0) + 40, (p[4] or 0) + 40 },
            width = from.width, height = from.height, selected = 1, tabs = {},
        }
        table.insert(profile.windows, target)
        to = #profile.windows
    else
        target = profile.windows[to]
    end
    table.insert(target.tabs, tab)
    target.selected = #target.tabs
    from.selected = math.min(math.max(from.selected, 1), math.max(#from.tabs, 1))
    if #from.tabs == 0 and wi ~= 1 then
        table.remove(profile.windows, wi)
        if to > wi then to = to - 1 end
    end
    return to
end

-- Closes a window (not the first): its tabs move to the first window.
function Core.CloseWindow(profile, wi)
    if wi == 1 or not profile.windows[wi] then return end
    Core.RememberWhisperWindow(profile, wi)
    local w = table.remove(profile.windows, wi)
    for _, tab in ipairs(w.tabs) do
        -- Whisper tabs just close; they come back with the next whisper.
        if not tab.whisper then table.insert(profile.windows[1].tabs, tab) end
    end
end

---------------------------------------------------------------------------
-- Whisper windows
---------------------------------------------------------------------------

-- "Name-Realm" -> key "name-realm", display "Name".
function Core.WhisperKey(name)
    if type(name) ~= "string" or name == "" then return nil end
    return name:lower(), (name:match("^([^%-]+)%-.+$") or name)
end

-- The tab key for a whisper line: the person's key, or Core.UNKNOWN_WHISPER
-- when their name couldn't be read (rec.whisper false). nil: not a whisper.
Core.UNKNOWN_WHISPER = "?"
function Core.WhisperTabKey(rec)
    if rec == nil or rec.whisper == nil then return nil end
    if rec.whisper == false then return Core.UNKNOWN_WHISPER end
    return rec.whisper
end

local function copyPlace(w)
    return { point = { w.point[1], w.point[2], w.point[3], w.point[4] }, width = w.width, height = w.height }
end

-- What kind of whisper window window `wi` is: "combined" ("One window"),
-- "each" (one person's own window) or nil (not a whisper window).
function Core.WhisperWindowKind(profile, wi)
    local w = profile.windows[wi]
    if not w or wi == 1 or #w.tabs == 0 then return nil end
    if w.whispers then return "combined" end
    local all = true
    for _, t in ipairs(w.tabs) do
        if t.whisper == "*" then return "combined" end -- the old combined tab
        if not t.whisper then all = false end
    end
    return all and "each" or nil
end

-- Keeps a whisper window's place and size in the profile, so the next one
-- opens there. "One window" has its own, kept whenever it moves, resizes
-- or closes. Per-person windows share one, kept only when the player
-- moves or resizes one (moved: from Windows' savePosition), so the steps
-- between them never add up.
function Core.RememberWhisperWindow(profile, wi, moved)
    local w = profile.windows[wi]
    if not (w and type(w.point) == "table" and w.width and w.height) then return end
    local kind = Core.WhisperWindowKind(profile, wi)
    if kind == "combined" then
        profile.whisperPlace = copyPlace(w)
    elseif kind == "each" and moved then
        profile.whisperSize = copyPlace(w)
    end
end

local function combinedWindow(profile)
    for wi = 2, #profile.windows do
        if profile.windows[wi].whispers then return wi, profile.windows[wi] end
    end
end

-- The screen's size in UI units, set by Windows (nil in plain tests).
Core.ScreenSize = nil

-- How far across a point is: 0 (left / bottom), 0.5 (middle) or 1.
local function across(point)
    local h = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5
    local v = point:find("BOTTOM") and 0 or point:find("TOP") and 1 or 0.5
    return h, v
end

-- Per-person windows step this far apart, towards the screen's middle,
-- starting over after this many.
Core.WHISPER_STEP, Core.WHISPER_STEPS = 30, 4

-- A new whisper window from a remembered place, `step` steps along. The
-- place is turned into the window's bottom-left corner on the screen
-- (whatever corners it was saved with), stepped towards the middle of
-- the screen from where the window actually is, and held so all of it is
-- on the screen. Without the screen's size (Core.ScreenSize, set by
-- Windows), a 1365 by 768 screen is assumed.
local function newWindow(profile, place, step, tab)
    place = place or { point = { "BOTTOMLEFT", "BOTTOMLEFT", 500, 95 }, width = 320, height = 160 }
    local sw, sh = 1365, 768
    if Core.ScreenSize then sw, sh = Core.ScreenSize() end
    local width, height = place.width, place.height
    local ph, pv = across(place.point[1])
    local rh, rv = across(place.point[2])
    local left = rh * sw + place.point[3] - ph * width
    local bottom = rv * sh + place.point[4] - pv * height
    local dx = (left + width / 2 < sw / 2) and 1 or -1
    local dy = (bottom + height / 2 < sh / 2) and 1 or -1
    local off = (step % Core.WHISPER_STEPS) * Core.WHISPER_STEP
    left = math.min(math.max(left + dx * off, 0), math.max(0, sw - width))
    bottom = math.min(math.max(bottom + dy * off, 0), math.max(0, sh - height))
    local w = {
        point = { "BOTTOMLEFT", "BOTTOMLEFT", math.floor(left + 0.5), math.floor(bottom + 0.5) },
        width = width, height = height, selected = 1, tabs = { tab },
    }
    table.insert(profile.windows, w)
    return w
end

-- The tab that should take a whisper line, as (wi, ti, made, added),
-- creating it when needed: made, a new window; added, a new tab in the
-- "One window" window. mode: "each" (a window per person) or "combined"
-- (one window, a tab per person). key: Core.WhisperTabKey (nil: unknown).
-- Returns nil when whisper windows are off, or when there's no room (the
-- most windows, or tabs in "One window"): the line then shows in the
-- other tabs (Core.HasWhisperTab).
function Core.WhisperTarget(profile, mode, key, display)
    if mode ~= "each" and mode ~= "combined" then return nil end
    key = key or Core.UNKNOWN_WHISPER
    local cwi, cw = combinedWindow(profile)
    if mode == "combined" and cw then
        for ti, t in ipairs(cw.tabs) do
            if t.whisper == key then return cwi, ti, false, false end
        end
    end
    for wi, w in ipairs(profile.windows) do
        for ti, t in ipairs(w.tabs) do
            if t.whisper == key then return wi, ti, false, false end
        end
    end
    local tab = Core.NewTab(key == Core.UNKNOWN_WHISPER and "Whispers" or (display or key), {})
    tab.whisper = key
    if mode == "combined" and cw then
        if #cw.tabs >= Core.MAX_TABS then return nil end
        table.insert(cw.tabs, tab)
        return cwi, #cw.tabs, false, true
    end
    if #profile.windows >= Core.MAX_WINDOWS then return nil end
    if mode == "combined" then
        newWindow(profile, profile.whisperPlace, 0, tab).whispers = true
        return #profile.windows, 1, true, false
    end
    -- A window per person: the last place and size the player gave one,
    -- stepped for each one already open.
    local n = 0
    for wi = 2, #profile.windows do
        if Core.WhisperWindowKind(profile, wi) == "each" then n = n + 1 end
    end
    newWindow(profile, profile.whisperSize, n, tab)
    return #profile.windows, 1, true, false
end

-- Removes whisper tabs that `keep(t.whisper)` doesn't want, and any window
-- left empty. Window 1 always stays, with a General tab if it lost them all.
function Core.DropWhisperTabs(profile, keep)
    for wi = 2, #profile.windows do Core.RememberWhisperWindow(profile, wi) end
    for wi = #profile.windows, 1, -1 do
        local w = profile.windows[wi]
        for ti = #w.tabs, 1, -1 do
            local t = w.tabs[ti]
            if t.whisper and not keep(t.whisper) then table.remove(w.tabs, ti) end
        end
        if #w.tabs == 0 then
            if wi == 1 then
                w.tabs[1] = Core.DefaultWindows()[1].tabs[1]
            else
                table.remove(profile.windows, wi)
            end
        end
        w.selected = math.min(math.max(w.selected or 1, 1), math.max(#w.tabs, 1))
    end
end

-- At login every window opens on its General tab (by name), else its first.
function Core.SelectGeneral(profile)
    for _, w in ipairs(profile.windows) do
        w.selected = 1
        for ti, t in ipairs(w.tabs) do
            if type(t.name) == "string" and t.name:lower() == "general" then w.selected = ti; break end
        end
    end
end

-- How many conversations from the chat history get a whisper window when
-- whisper windows come on: a few windows, or more tabs in one window.
Core.RECENT_WHISPERS = { each = 4, combined = 10 }

-- At login (after the saved lines are back): per-person windows don't
-- outlive the session. "One window", if it was open at logout, comes back
-- where it was with a tab for each of the latest conversations in those
-- lines. recent(limit): Windows.Conversations.
function Core.DropPersonWhisperTabs(profile, recent)
    local wasOpen = false
    for wi = 2, #profile.windows do
        if Core.WhisperWindowKind(profile, wi) == "combined" then wasOpen = true end
    end
    Core.DropWhisperTabs(profile, function() return false end)
    if profile.whisperWindows == "combined" and wasOpen and recent then
        Core.ArrangeWhispers(profile, recent(Core.RECENT_WHISPERS.combined))
    end
end

-- The latest conversations in a list of chat lines (each { rec = ... }),
-- by their last line, newest first, at most `limit`:
-- { { key = ..., name = ... }, ... }.
function Core.Conversations(lines, limit)
    local last, names, list = {}, {}, {}
    for i, e in ipairs(lines or {}) do
        local key = Core.WhisperTabKey(e.rec)
        if key then
            if not last[key] then list[#list + 1] = key end
            last[key] = i
            names[key] = e.rec.whisperName or names[key]
        end
    end
    table.sort(list, function(a, b) return last[a] > last[b] end)
    local out = {}
    for i = 1, math.min(#list, limit or #list) do
        out[i] = { key = list[i], name = names[list[i]] }
    end
    return out
end

-- Puts the conversations where profile.whisperWindows wants them: a
-- window each, or a tab each in one window, or (off) back in the tabs
-- only. The conversations are the whisper tabs open now plus `convos`;
-- closed ones stay closed (their lines show in the other tabs). A tab's
-- lines follow it, since tabs draw them from the history by person.
-- Places are remembered. An old combined "*" tab is split by person
-- here, its window's place kept for "One window".
-- only: just `convos`, in that order (the open tabs give their names).
function Core.ArrangeWhispers(profile, convos, only)
    local mode = profile.whisperWindows
    local order, names, selected, tabNames = {}, {}, nil, {}
    local function add(key, name)
        if type(key) == "string" and key ~= "*" and not names[key] then
            names[key] = tabNames[key] or name or key
            order[#order + 1] = key
        end
    end
    for wi, w in ipairs(profile.windows) do
        for ti, t in ipairs(w.tabs) do
            if t.whisper then
                tabNames[t.whisper] = tabNames[t.whisper] or t.name
                if not only then add(t.whisper, t.name) end
                if Core.WhisperWindowKind(profile, wi) == "combined" and ti == w.selected then selected = t.whisper end
            end
        end
    end
    for _, c in ipairs(convos or {}) do add(c.key, c.name) end
    Core.DropWhisperTabs(profile, function() return false end)
    if mode ~= "each" and mode ~= "combined" then return end
    for _, key in ipairs(order) do
        local wi, ti = Core.WhisperTarget(profile, mode, key, names[key])
        if not wi then break end -- no room for more
        local w = profile.windows[wi]
        w.tabs[ti].name = names[key]
        if key == selected then w.selected = ti end
    end
end

-- The whisper setting changed to `mode` (also "off"). From "off", the
-- latest few conversations in the chat history get windows at once
-- (recent(limit): Windows.Conversations, newest first). From "One window"
-- to "Own windows", its tabs become windows, at most RECENT_WHISPERS.each:
-- the tab it showed first, then the newest; the others stay closed (their
-- lines show in the other tabs). Otherwise every open conversation moves.
function Core.SetWhisperMode(profile, mode, recent)
    local was = profile.whisperWindows
    profile.whisperWindows = mode
    if was == "off" then
        local n = Core.RECENT_WHISPERS[mode]
        Core.ArrangeWhispers(profile, n and recent and recent(n) or nil)
        return
    end
    if was == "combined" and mode == "each" then
        local open, shown = {}, nil
        for wi, w in ipairs(profile.windows) do
            for ti, t in ipairs(w.tabs) do
                if t.whisper and t.whisper ~= "*" then
                    open[t.whisper] = true
                    if Core.WhisperWindowKind(profile, wi) == "combined" and ti == w.selected then shown = t.whisper end
                end
            end
        end
        local list, seen = {}, {}
        local function take(key)
            if key and open[key] and not seen[key] and #list < Core.RECENT_WHISPERS.each then
                seen[key] = true
                list[#list + 1] = { key = key }
            end
        end
        take(shown)
        for _, c in ipairs(recent and recent() or {}) do take(c.key) end
        for _, w in ipairs(profile.windows) do
            for _, t in ipairs(w.tabs) do take(t.whisper) end
        end
        Core.ArrangeWhispers(profile, list, true)
        return
    end
    Core.ArrangeWhispers(profile)
end

function Core.DeleteTab(profile, wi, ti)
    local w = profile.windows[wi]
    if not w or not w.tabs[ti] then return false end
    if wi == 1 and #w.tabs == 1 then return false end
    table.remove(w.tabs, ti)
    if ti < w.selected then w.selected = w.selected - 1 end
    if #w.tabs == 0 then
        table.remove(profile.windows, wi)
    else
        w.selected = math.min(w.selected, #w.tabs)
    end
    return true
end

-- The game's own channels, by key, for when the client's list
-- (EnumerateServerChannels) leaves one out: the zone and world channels
-- of an English client. Other languages' names come from the client list;
-- a one-word game channel that list leaves out on such a client would
-- still be tried (one notice from the server, as before).
local SERVER_CHANNELS = {
    general = true, trade = true, localdefense = true, worlddefense = true,
    lookingforgroup = true, guildrecruitment = true, services = true,
    newcomerchat = true, tradelocal = true,
}

-- The game channels Forever has, the only ones a tab offers (Linus,
-- 2026-11-25: "only general, localdefense, services, trade, Tradelocal
-- should be available"). "trade (services)" is the Services channel under
-- the name the game uses for it in chat lines (Capture keys lines by the
-- channel's base name), so it counts as Services. The client's channel
-- lists on Forever still carry retail's other server channels (ChromieTime,
-- OOC, NewcomerChat, the beta and PTR discussion channels...):
-- Core.HiddenChannel names those, and they are never offered, never shown
-- by "All channels", taken out of saved tabs (Core.Sanitize) and never
-- joined. The client gives no language-independent way to tell the game's
-- channels apart (only names; zone channel IDs aren't documented), so that
-- list is English names: on other clients retail's channels keep their
-- own names and still show. The five below are never hidden, and their
-- names in other languages are on no list, so they never are either.
Core.GAME_CHANNELS = {
    general = true, localdefense = true, services = true, ["trade (services)"] = true,
    trade = true, tradelocal = true,
}

local RETAIL_CHANNELS = {
    worlddefense = true, lookingforgroup = true, guildrecruitment = true, newcomerchat = true,
    chromietime = true, ooc = true,
}

-- Is this channel key (lower case, Core.ChannelKey) a retail server
-- channel that Forever doesn't have? (English names; see above.) A
-- channel of the player's own with one of these names is hidden too.
function Core.HiddenChannel(key)
    if type(key) ~= "string" or Core.GAME_CHANNELS[key] then return false end
    if RETAIL_CHANNELS[key] then return true end
    -- The beta, PTR and test discussion channels (ShadowlandsBetaDiscussion,
    -- ShadowlandsPTRDiscussion, WarWithinTestDiscussion, ...).
    return (key:find("^%a+betadiscussion$") or key:find("^%a+ptrdiscussion$")
        or key:find("^%a+testdiscussion$") or key:find("^%a+alphadiscussion$")) and true or false
end

-- Can a tab's channel be joined by name (JoinPermanentChannel) as a
-- custom channel? Only a name as /join takes one: a single word, so never
-- a zone channel's "General - Zone" or "Trade (Services)", no ":" (the
-- game's community channels, "Community:<club>:<stream>", which the game
-- joins itself through the club), not only digits (a channel number), and
-- not one of the game's own channels (Forever's or retail's). The server
-- answers anything else with "Invalid channel name". The game's /join and
-- Create Channel box check nothing more than this on the client side (the
-- box only holds 31 letters), so the rest is left to the server's notice
-- (Chinwag.lua remembers a name it turns down).
-- The 31 is the game's own Create Channel box (letters="31"), which counts
-- letters, not bytes: a Cyrillic letter is two bytes, a Chinese one three.
local function letters(s)
    return select(2, s:gsub("[^\128-\191]", ""))
end

function Core.JoinableChannel(name, server)
    if type(name) ~= "string" or name == "" or letters(name) > 31 then return false end
    if name:find("[%s:|]") or name:find("^%d+$") then return false end
    local key = name:lower()
    return not SERVER_CHANNELS[key] and not Core.HiddenChannel(key) and not (server and server[key])
end

-- Custom channels (not the game's own channels) the tabs ask for and
-- that can be joined by name, as { key = display name }.
function Core.WantedChannels(profile, serverChannels)
    local server = {}
    for _, name in ipairs(serverChannels or {}) do
        local key = Core.ChannelKey(name)
        if key then server[key] = true end
    end
    local wanted = {}
    for _, w in ipairs(profile.windows) do
        for _, t in ipairs(w.tabs) do
            for key, display in pairs(t.channels) do
                if not server[key] and not (profile.badChannels and profile.badChannels[key])
                    and Core.JoinableChannel(display, server) then
                    wanted[key] = display
                end
            end
        end
    end
    return wanted
end

---------------------------------------------------------------------------
-- Web addresses and plain text
---------------------------------------------------------------------------

Core.URL_LINK = "addon:chinwag:url:"
Core.LINE_LINK = "addon:chinwag:line:"

local function wrapUrl(before, url)
    local trail = url:match("[%.,;:!%?%)]+$") or ""
    if #trail > 0 then url = url:sub(1, #url - #trail) end
    if url == "" or url:lower() == "www" then return before .. trail end
    return before .. "|cff66bbff|H" .. Core.URL_LINK .. url .. "|h" .. url .. "|h|r" .. trail
end

-- Turns web addresses typed in chat (http://, https://, www.) into links
-- Chinwag can open in a copy box (the game can't open a browser).
function Core.Linkify(text)
    if type(text) ~= "string" or not (text:find("://", 1, true) or text:find("www.", 1, true)) then return text end
    local out = (" " .. text):gsub("(%s)(https?://[^%s|]+)", wrapUrl)
    out = out:gsub("(%s)([wW][wW][wW]%.[^%s|]+)", wrapUrl)
    return out:sub(2)
end

-- Chat text without colours, icons and link codes, for copying.
function Core.PlainText(text)
    if type(text) ~= "string" then return "" end
    local t = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
    t = t:gsub("|H.-|h(.-)|h", "%1")
    t = t:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", "?")
    t = t:gsub("|n", " "):gsub("||", "|")
    return t
end


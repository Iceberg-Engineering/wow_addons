-- Chinwag tests with a mocked WoW API. Run from the repo root:
--   lua5.1 tests/chinwag.lua

local failures, passes = 0, 0

local function check(cond, msg)
    if cond then
        passes = passes + 1
    else
        failures = failures + 1
        io.write("FAIL: " .. msg .. "\n" .. debug.traceback("", 2) .. "\n")
    end
end

local function eq(a, b, msg)
    check(a == b, ("%s (expected %s, got %s)"):format(msg, tostring(b), tostring(a)))
end

---------------------------------------------------------------------------
-- Mock world
---------------------------------------------------------------------------

local raises, topLevel = 0, 1
local function mockObject(extra)
    local o = { shown = false, text = "", scripts = {}, hooks = {}, events = {}, lines = {}, alpha = 1 }
    local methods = {
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, on) self.shown = on and true or false end,
        IsShown = function(self) return self.shown end,
        SetText = function(self, t) self.text = t end,
        GetText = function(self) return self.text end,
        GetStringWidth = function() return 40 end,
        GetStringHeight = function() return 14 end,
        GetWidth = function(self) return rawget(self, "width") or 80 end,
        SetWidth = function(self, w) self.width = w end,
        GetHeight = function(self) return rawget(self, "height") or 20 end,
        SetHeight = function(self, h) self.height = h end,
        SetSize = function(self, w, h) self.width, self.height = w, h end,
        SetResizeBounds = function(self, ...) self.resizeBounds = { ... } end,
        GetFrameLevel = function(self) return rawget(self, "level") or 1 end,
        SetFrameLevel = function(self, l)
            self.level = l
            topLevel = math.max(topLevel, l)
        end,
        SetToplevel = function(self, on) self.toplevel = on end,
        -- The client puts a raised frame above the others in its strata.
        Raise = function(self)
            raises = raises + 1
            self.raisedAt = raises
            topLevel = topLevel + 1
            self.level = topLevel
        end,
        GetFont = function() return "font" end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        GetScript = function(self, name) return self.scripts[name] end,
        HookScript = function(self, name, fn)
            self.hooks[name] = self.hooks[name] or {}
            table.insert(self.hooks[name], fn)
        end,
        RegisterEvent = function(self, e) self.events[e] = true end,
        UnregisterEvent = function(self, e) self.events[e] = nil end,
        IsEventRegistered = function(self, e) return self.events[e] == true end,
        SetParent = function(self, p) self.parent = p end,
        GetParent = function(self) return self.parent end,
        SetPoint = function(self, ...)
            self.point = { ... }
            local pts = rawget(self, "points") or {}
            self.points = pts
            local at = #pts + 1 -- the same point is replaced, as in the game
            for i, pt in ipairs(pts) do if pt[1] == self.point[1] then at = i end end
            pts[at] = self.point
        end,
        ClearAllPoints = function(self)
            self.points = {}
            self.cleared = (rawget(self, "cleared") or 0) + 1
        end,
        GetNumPoints = function(self) return #(rawget(self, "points") or {}) end,
        GetPoint = function(self) return unpack(rawget(self, "point") or { "CENTER", nil, "CENTER", 0, 0 }) end,
        GetName = function(self) return self.name end,
        IsEnabled = function(self) return self.enabled ~= false end,
        SetEnabled = function(self, on) self.enabled = on end,
        AddMessage = function(self, text, r, g, b, id) table.insert(self.lines, { text = text, r = r, g = g, b = b, id = id }) end,
        Clear = function(self) self.lines = {} end,
        GetNumMessages = function(self) return #self.lines end,
        GetMessageInfo = function(self, i)
            local l = self.lines[i]
            return l.text, l.r, l.g, l.b, l.id
        end,
        AtBottom = function() return true end,
        GetVerticalScroll = function() return 0 end,
        HasFocus = function() return false end,
        -- Regions show from the start, as in the game.
        CreateFontString = function() local fs = mockObject(); fs.shown = true; return fs end,
        CreateTexture = function() local t = mockObject(); t.shown = true; return t end,
    }
    for k, v in pairs(extra or {}) do methods[k] = v end
    return setmetatable(o, {
        __index = function(_, k)
            if methods[k] then return methods[k] end
            -- Any other method (they start with a capital, as the game's
            -- do); a plain field that was never set reads nil.
            if type(k) == "string" and k:find("^%u") then return function() return mockObject() end end
        end,
    })
end

local created = {}
CreateFrame = function(kind)
    local f = mockObject()
    f.kind = kind
    f.shown = true -- new frames show, as in the game
    created[#created + 1] = f
    return f
end
UIParent = mockObject()
UISpecialFrames = {}
GameTooltip = mockObject()
STANDARD_TEXT_FONT = "font"
SlashCmdList = {}
C_Timer = { After = function(_, fn) fn() end }
-- For the shared standalone host and kit (Shared/Host.lua, Shared/Kit.lua).
local loggedIn = false
GetLocale = function() return "enUS" end
IsLoggedIn = function() return loggedIn end
geterrorhandler = geterrorhandler or function() return function(e) error(e, 0) end end
InCombatLockdown = InCombatLockdown or function() return false end
local now = 100
function GetTime() return now end
time, date = os.time, os.date
-- A real secret is still a string; this one is a marked string.
local SECRET = "<secret text>"
-- A string joined from a secret is secret too, as in the game. HARD is a
-- secret the game won't let addon code join into a string.
local HARD = setmetatable({}, { __concat = function() error("attempt to concatenate a secret value") end })
function issecretvalue(v)
    return v == HARD or (type(v) == "string" and v:find(SECRET, 1, true) ~= nil)
end
local cvars = { whisperMode = "popout_and_inline" }
function GetCVar(k) return cvars[k] end
function SetCVar(k, v) cvars[k] = v end
function GetDefaultLanguage() return "Common" end
function GetAlternativeDefaultLanguage() return nil end

-- hooksecurefunc(obj, method, fn) / hooksecurefunc(globalName, fn)
function hooksecurefunc(a, b, c)
    if type(a) == "string" then
        local orig = _G[a]
        _G[a] = function(...) local r = { orig(...) }; b(...); return unpack(r) end
    else
        local orig = a[b]
        rawset(a, b, function(...) local r = { orig(...) }; c(...); return unpack(r) end)
    end
end

ChatTypeInfo = {
    SAY = { r = 1, g = 1, b = 1, id = 1 },
    SYSTEM = { r = 1, g = 1, b = 0, id = 2 },
    GUILD = { r = 0.2, g = 1, b = 0.2, id = 3 },
    CHANNEL = { r = 1, g = 0.75, b = 0.75, id = 4 },
    LOOT = { r = 0, g = 0.66, b = 0, id = 5 },
    WHISPER = { r = 1, g = 0.5, b = 1, id = 6 },
    BN_INLINE_TOAST_ALERT = { r = 0, g = 0.7, b = 1, id = 7 },
}
ChatTypeGroup = {
    SAY = { "CHAT_MSG_SAY" },
    SYSTEM = { "CHAT_MSG_SYSTEM", "PLAYER_LEVEL_UP" },
    GUILD = { "CHAT_MSG_GUILD", "GUILD_MOTD" },
    LOOT = { "CHAT_MSG_LOOT" },
    WHISPER = { "CHAT_MSG_WHISPER", "CHAT_MSG_AFK" },
    AFK = { "CHAT_MSG_AFK" },
    CHANNEL = { "CHAT_MSG_CHANNEL_NOTICE" },
    BN_INLINE_TOAST_ALERT = { "CHAT_MSG_BN_INLINE_TOAST_ALERT" },
}

-- The game's formatter: "[sender]: text", or errors on demand.
local formatterFails = false
local lateMessage
ChatFrameMixin = {
    MessageEventHandler = function(self, event, text, sender, _, _, _, _, _, _, channelName)
        if formatterFails then error("secret!") end
        local chatType = event:sub(10)
        if chatType == "CHANNEL_NOTICE" and text == "YOU_LEFT" then
            self.editBox:UpdateNewcomerEditBoxHint(8) -- as the game does
            self:AddMessage("Left Channel: [" .. channelName .. "]", 1, 0.75, 0.75, 4)
            return true
        end
        if chatType == "BN_INLINE_TOAST_ALERT" then
            -- The game formats this one later, after loading an icon.
            local frame = self
            lateMessage = function() frame:AddMessage("Friend online", 0, 0.7, 1, 7) end
            return true
        end
        if chatType == "CHANNEL" then
            -- Like the game: only channels this window listens to.
            local found = false
            for _, v in pairs(self.channelList) do
                if v:upper() == channelName:upper() then found = true end
            end
            if not found then return true end
        end
        local info = ChatTypeInfo[chatType] or ChatTypeInfo.SYSTEM
        self:AddMessage("[" .. sender .. "]: " .. text, info.r, info.g, info.b, info.id)
        return true
    end,
}

-- Two game chat windows plus the combat log, and their input boxes.
local function gameFrame(name, id)
    local f = mockObject()
    f.name, f.id = name, id
    for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_GUILD", "GUILD_MOTD", "CHAT_MSG_CHANNEL", "UPDATE_CHAT_WINDOWS" }) do
        f.events[e] = true
    end
    rawset(f, "RegisterForMessages", function(self) self.events.CHAT_MSG_SAY = true end)
    rawset(f, "RemoveMessageGroup", function() end)
    local box = mockObject()
    box.name = name .. "EditBox"
    _G[name .. "EditBox"] = box
    f.editBox = box
    _G[name .. "Tab"] = mockObject()
    _G[name] = f
    return f
end
local cf1, cf2, cf3 = gameFrame("ChatFrame1", 1), gameFrame("ChatFrame2", 2), gameFrame("ChatFrame3", 3)
COMBATLOG = cf2
DEFAULT_CHAT_FRAME = cf1
CHAT_FRAMES = { "ChatFrame1", "ChatFrame2", "ChatFrame3" }
NUM_CHAT_WINDOWS = 3
GeneralDockManager = mockObject()
-- The menu button lives inside the game's chat window (hidden by Chinwag).
ChatFrame1ButtonFrame = mockObject()
ChatFrame1ButtonFrame.parent = cf1
ChatFrameMenuButton = mockObject()
ChatFrameMenuButton.parent = ChatFrame1ButtonFrame
ChatFrameChannelButton = mockObject()
ChatFrameChannelButton.parent = ChatFrame1ButtonFrame
local opened = 0
function FCF_OpenTemporaryWindow() opened = opened + 1 end
cf1:AddMessage("Welcome to the game", 1, 1, 0, 2) -- printed before Chinwag loaded

---------------------------------------------------------------------------
-- Load the addon
---------------------------------------------------------------------------

local ns = {}
-- The standalone build's load order (Chinwag/Chinwag.toc).
for _, file in ipairs({ "Fathom/Kit.lua", "Fathom/Secret.lua", "Standalone/Host.lua", "Fathom_Chat/Defaults.lua", "Chinwag/Setup.lua",
    "Fathom_Chat/UI.lua", "Fathom_Chat/Core.lua", "Fathom_Chat/Copy.lua", "Fathom_Chat/Capture.lua",
    "Fathom_Chat/Windows.lua", "Fathom_Chat/Options.lua", "Fathom_Chat/Chinwag.lua" }) do
    assert(loadfile(file))("Chinwag", ns)
end
local Core, Capture, Windows = ns.Core, ns.Capture, ns.Windows

---------------------------------------------------------------------------
-- Core
---------------------------------------------------------------------------

do
    local a, b = Core.ChannelKey("General - Elwynn Forest")
    eq(a, "general", "zone channel key")
    eq(b, "General", "zone channel display name")
    eq(Core.ChannelKey("2. Trade - City"), "trade", "numbered channel key")
    eq(Core.ChannelKey("MyGuildAlts"), "myguildalts", "custom channel key")
    eq(Core.ChannelKey(""), nil, "empty channel name")
    eq(Core.ChannelKey(nil), nil, "missing channel name")
end

do
    local p = Core.Sanitize({ windows = { { tabs = { { name = "", types = "bad" } } } }, fontSize = 99, timestamps = "x" })
    eq(p.windows[1].tabs[1].name, "Tab", "blank tab name filled in")
    eq(type(p.windows[1].tabs[1].types), "table", "broken types table replaced")
    eq(p.fontSize, 24, "font size clamped")
    eq(p.timestamps, "none", "unknown timestamp format reset")
    eq(Core.Sanitize("junk").windows[1].tabs[1].name, "General", "junk settings give the defaults")
    eq(#Core.Sanitize({ windows = { { tabs = {} } } }).windows, 1, "windows without tabs dropped, default kept")
end

do -- account-wide by default, per-character on request
    local db, char = Core.InitDB(nil, nil)
    eq(db.enabled, true, "enabled by default")
    check(Core.Active(db, char) == db.profile, "shared profile by default")
    Core.SetUseOwn(db, char, true)
    check(Core.Active(db, char) == char.profile, "own profile when asked")
    check(char.profile ~= db.profile, "own profile is a copy")
    char.profile.windows[1].tabs[1].name = "Mine"
    eq(db.profile.windows[1].tabs[1].name, "General", "own changes don't touch the shared settings")
    Core.ShareOwn(db, char)
    eq(db.profile.windows[1].tabs[1].name, "Mine", "share copies own settings to the account")
    check(db.profile ~= char.profile, "shared copy is separate")
    eq(char.useOwn, false, "sharing puts the character back on the shared settings")
    check(Core.Active(db, char) == db.profile, "back to shared")
    db.profile.windows[1].tabs[1].name = "Shared"
    Core.SetUseOwn(db, char, true)
    eq(Core.Active(db, char).windows[1].tabs[1].name, "Shared", "own settings start from the shared ones again")
    Core.SetUseOwn(db, char, false)
    -- A second character with nothing saved yet gets the shared settings.
    local _, char2 = Core.InitDB(db, nil)
    eq(Core.Active(db, char2).windows[1].tabs[1].name, "Shared", "another character sees the shared tabs")
end

do -- routing
    local tab = Core.NewTab("T", { "SAY", "AFK" })
    check(Core.Matches(tab, { groups = { "SAY" } }), "type match")
    check(not Core.Matches(tab, { groups = { "GUILD" } }), "type mismatch")
    check(Core.Matches(tab, { groups = { "AFK", "WHISPER" } }), "any of several groups")
    check(not Core.Matches(tab, { channel = "trade" }), "channel not picked")
    tab.channels.trade = "Trade"
    check(Core.Matches(tab, { channel = "trade" }), "channel picked")
    check(Core.Matches(tab, { channel = false }), "unreadable channel goes to tabs with channels")
    check(not Core.Matches(Core.NewTab("x", {}), { channel = false }), "unreadable channel skips tabs without channels")
    check(Core.Matches(Core.NewTab("x", {}, true), { channel = "anything" }), "all channels")
    local map = Core.BuildEventGroups(ChatTypeGroup)
    eq(#map.CHAT_MSG_AFK, 2, "AFK is in two groups")
end

do -- dedupe
    local d = Core.NewDeduper()
    eq(d(1, "a", "hello", 2), false, "first copy kept")
    eq(d(1, "b", "hello", 2), true, "copy from another window dropped")
    eq(d(1, "a", "hello", 2), false, "repeat in the same window kept")
    eq(d(2, "b", "hello", 2), false, "same text later kept")
    eq(d(2, "a", SECRET, 2), false, "secret text never compared")
    eq(d(2, "b", SECRET, 2), false, "secret text never deduped")
end

do -- import
    local windows, size = Core.ImportFromGame({
        count = 4, combatLog = 2,
        windowInfo = function(i)
            if i == 1 then return "General", 14, 0, 0, 0, 1, true, false, true end
            if i == 2 then return "Combat Log", 14, 0, 0, 0, 1, true, false, true end
            if i == 3 then return "Trade", 0, 0, 0, 0, 1, false, false, true end
            return "", 0, 0, 0, 0, 1, false, false, false
        end,
        messages = function(i)
            if i == 1 then return "SAY", "GUILD" end
            if i == 2 then return "COMBAT_XP_GAIN" end
        end,
        channels = function(i)
            if i == 3 then return "Trade - City", 2, "RaidTeam", 26, "LookingForGroup", 27, "ChromieTime", 28 end
        end,
    })
    eq(#windows[1].tabs, 2, "combat log and unused windows skipped")
    eq(windows[1].tabs[1].name, "General", "tab name kept")
    check(windows[1].tabs[1].types.GUILD and windows[1].tabs[1].types.ADDON, "types kept, addon lines in the first tab")
    eq(windows[1].tabs[2].channels.trade, "Trade", "channel kept by plain name")
    eq(windows[1].tabs[2].channels.raidteam, "RaidTeam", "custom channel kept")
    eq(windows[1].tabs[2].channels.lookingforgroup, nil, "retail's server channels Forever lacks are left out")
    eq(windows[1].tabs[2].channels.chromietime, nil, "ChromieTime too")
    eq(size, 14, "font size from the first window")
    eq(Core.ImportFromGame({ count = 1, windowInfo = function() return nil end,
        messages = function() end, channels = function() end }), nil, "nothing to import")
end

do -- tabs and windows
    local p = Core.DefaultProfile()
    eq(Core.MoveTab(p, 1, 2, nil), 2, "tab moved to a new window")
    eq(#p.windows, 2, "new window made")
    eq(#p.windows[1].tabs, 1, "tab left window 1")
    eq(Core.MoveTab(p, 1, 1, 2), nil, "window 1 keeps its last tab")
    eq(Core.MoveTab(p, 2, 1, 1), 1, "tab moved back")
    eq(#p.windows, 1, "empty window removed")
    eq(p.windows[1].selected, 2, "moved tab selected")
    p.windows[1].selected = 2
    Core.MoveTab(p, 1, 1, nil)
    eq(p.windows[1].selected, 1, "selected tab stays selected when an earlier tab moves away")
    Core.MoveTab(p, 2, 1, 1)
    p.windows[1].selected = 2
    Core.MoveTab(p, 1, 2, nil)
    Core.CloseWindow(p, 2)
    eq(#p.windows, 1, "window closed")
    eq(#p.windows[1].tabs, 2, "its tabs went to window 1")
    eq(Core.DeleteTab(p, 1, 2), true, "tab deleted")
    eq(Core.DeleteTab(p, 1, 1), false, "last tab of window 1 can't be deleted")
    p.windows[1].tabs[1].channels = { trade = "Trade", myalts = "MyAlts" }
    local wanted = Core.WantedChannels(p, { "General", "Trade", "LocalDefense" })
    eq(wanted.myalts, "MyAlts", "custom channel wanted")
    eq(wanted.trade, nil, "zone channel not joined by hand")
    p.windows[1].tabs[1].channels = {
        myalts = "MyAlts", ["trade (services)"] = "Trade (Services)", ["community:12345:1"] = "Community:12345:1",
        services = "Services", lookingforgroup = "LookingForGroup", ["4"] = "4", ["my raid"] = "My Raid",
        newcomerchat = "NewcomerChat", ["general - riverglades"] = "General - Riverglades", worlddefense = "worlddefense",
    }
    wanted = Core.WantedChannels(p, { "General", "Trade", "LocalDefense" })
    local keys = {}
    for k in pairs(wanted) do keys[#keys + 1] = k end
    table.sort(keys)
    eq(table.concat(keys, ","), "myalts", "only a custom channel's name is joined: no community, zone, server, numbered or spaced names")
    eq(Core.JoinableChannel("Raiders_2"), true, "a plain custom name can be joined")
    eq(Core.JoinableChannel(("x"):rep(32)), false, "a name longer than the game takes can't")
    eq(Core.JoinableChannel(("x"):rep(31)), true, "31 letters is the game's limit and joins")
    eq(Core.JoinableChannel(("\208\175"):rep(24)), true, "a 24-letter Cyrillic name (48 bytes) joins: letters, not bytes")
    eq(Core.JoinableChannel(("\208\175"):rep(32)), false, "a 32-letter Cyrillic name can't")
    eq(Core.JoinableChannel(("\228\184\173"):rep(12)), true, "a 12-character Chinese name joins")
    eq(Core.JoinableChannel("Allgemein", { allgemein = true }), false, "the client's own channel names in its language are left to the game")
    -- Forever has only General, LocalDefense, Services, Trade and TradeLocal
    -- of the game's channels; retail's others are dropped from saved tabs.
    for _, k in ipairs({ "general", "localdefense", "services", "trade", "tradelocal", "myalts", "bookdiscussion" }) do
        eq(Core.HiddenChannel(k), false, k .. " is offered")
    end
    for _, k in ipairs({ "chromietime", "ooc", "newcomerchat", "shadowlandsbetadiscussion", "shadowlandsptrdiscussion",
        "warwithintestdiscussion", "lookingforgroup" }) do
        eq(Core.HiddenChannel(k), true, k .. " is hidden")
    end
    local saved = Core.DefaultProfile()
    saved.windows[1].tabs[1].channels = { general = "General", tradelocal = "TradeLocal", ooc = "OOC",
        chromietime = "ChromieTime", warwithintestdiscussion = "WarWithinTestDiscussion", myalts = "MyAlts" }
    saved = Core.Sanitize(saved)
    local kept = {}
    for k in pairs(saved.windows[1].tabs[1].channels) do kept[#kept + 1] = k end
    table.sort(kept)
    eq(table.concat(kept, ","), "general,myalts,tradelocal", "saved tabs lose retail's server channels on load")
    eq(Core.HiddenChannel("trade (services)"), false, "Trade (Services) is the Services channel: never hidden")
    saved.windows[1].tabs[1].channels["trade (services)"] = "Trade (Services)"
    saved = Core.Sanitize(saved)
    eq(saved.windows[1].tabs[1].channels["trade (services)"], "Trade (Services)", "and kept on saved tabs")
    eq(Core.Matches(Core.NewTab("All", {}, true), { channel = "trade (services)" }, saved), true, "and shown by All channels")
    eq(Core.HiddenChannel("allgemein"), false, "a General in another language is never hidden")
    -- A profile from before these settings (no badChannels, no strikes).
    local old = Core.DefaultProfile()
    old.badChannels, old.channelStrikes = nil, nil
    old = Core.Sanitize(old)
    eq(type(old.badChannels) .. type(old.channelStrikes), "tabletable", "an old profile gets them")
    old.badChannels = { x = true, y = "yes", [3] = true }
    old.channelStrikes = { x = 1, y = "two", z = 0 }
    old = Core.Sanitize(old)
    eq(old.badChannels.x, true, "a good entry kept")
    eq(old.badChannels.y, nil, "a damaged one dropped")
    eq(old.channelStrikes.x, 1, "a strike count kept")
    eq((old.channelStrikes.y or 0) + (old.channelStrikes.z or 0), 0, "damaged counts dropped")
    eq(Core.JoinableChannel("TradeLocal"), false, "TradeLocal is the game's, never joined by name")
    eq(Core.JoinableChannel("ChromieTime"), false, "nor ChromieTime")
    local all = Core.NewTab("All", {}, true)
    eq(Core.Matches(all, { channel = "chromietime" }, saved), false, "All channels doesn't show ChromieTime")
    eq(Core.Matches(all, { channel = "tradelocal" }, saved), true, "but does show TradeLocal")
end

---------------------------------------------------------------------------
-- Capture and windows (loaded via ADDON_LOADED)
---------------------------------------------------------------------------

local eventFrame
for _, f in ipairs(created) do
    if f.events.ADDON_LOADED then eventFrame = f end
end
eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Chinwag")
local profile = Core.Active(ChinwagDB, ChinwagCharDB)
check(ChinwagDB.profile ~= nil, "account settings created")
eq(cvars.whisperMode, "inline", "whispers shown inline")
eq(ChinwagDB.oldWhisperMode, "popout_and_inline", "old whisper setting kept")

-- The game's windows are hidden and no longer listen to chat lines.
check(cf1.parent == Capture.hidden and cf3.parent == Capture.hidden, "game chat windows hidden")
check(ChatFrame1Tab.parent == Capture.hidden, "game tabs hidden")
check(GeneralDockManager.parent == Capture.hidden, "dock hidden")
eq(cf1.events.CHAT_MSG_SAY, nil, "game window stops listening to say")
eq(cf1.events.CHAT_MSG_CHANNEL, nil, "game window stops listening to channels")
eq(cf1.events.GUILD_MOTD, true, "game window still gets the guild message of the day")
eq(cf1.events.CHAT_MSG_WHISPER, true, "main game window keeps whispers (reply target, sound)")
eq(cf3.events.CHAT_MSG_WHISPER, nil, "other game windows don't")
cf1:RegisterForMessages("SAY")
eq(cf1.events.CHAT_MSG_SAY, nil, "silenced again after the game registers")
check(ChatFrame1EditBox.parent ~= nil and ChatFrame1EditBox.parent ~= Capture.hidden, "input box moved to Chinwag")

local capture = Capture._capture()
check(capture.events.CHAT_MSG_SAY and capture.events.CHAT_MSG_CHANNEL, "capture frame listens to chat")
eq(capture.events.CHAT_MSG_WHISPER, nil, "capture frame leaves whispers to the game")

local general = Windows.Frame(1).views[1]
local loot = Windows.Frame(1).views[2]
local function last(view) return view.lines[#view.lines] and view.lines[#view.lines].text end
-- A standalone Chinwag keeps the game's chat font: Fathom's Text font is
-- only inside Fathom.
eq((Windows.LineFont({ themeFont = true })), STANDARD_TEXT_FONT, "standalone: lines in the game's font")

eq(general.lines[1] and general.lines[1].text, "Welcome to the game", "lines from before Chinwag loaded")

capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", "hi", "Bob")
eq(last(general), "[Bob]: hi", "say in General, formatted by the game's formatter")
local lootBefore = #loot.lines
capture.scripts.OnEvent(capture, "CHAT_MSG_LOOT", "You receive loot", "")
eq(#loot.lines, lootBefore + 1, "loot in the Loot tab")
check(Windows.Frame(1).unread[2], "unread mark on the Loot tab")
Windows.Select(1, 2)
check(not Windows.Frame(1).unread[2], "unread mark cleared on select")
Windows.Select(1, 1)

capture.scripts.OnEvent(capture, "CHAT_MSG_CHANNEL", "WTS stuff", "Al", "", "2. Trade - City", "", "", 2, 2, "Trade - City")
eq(last(general), "[Al]: WTS stuff", "channel line shown (General shows all channels)")
eq(#loot.lines, lootBefore + 1, "channel line not in Loot")

formatterFails = true
capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", "plain", "Cy")
eq(last(general), "[Cy]: plain", "fallback line when the formatter fails")
capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", SECRET, SECRET)
eq(last(general), "[" .. SECRET .. "]: " .. SECRET, "secret sender and text: still who wrote it, never read")
CHAT_MSG_GUILD = "Guild"
capture.scripts.OnEvent(capture, "CHAT_MSG_GUILD", SECRET, SECRET)
eq(last(general), "[Guild] [" .. SECRET .. "]: " .. SECRET, "a secret guild line keeps its channel tag")
capture.scripts.OnEvent(capture, "CHAT_MSG_GUILD", SECRET, "Bo")
eq(last(general), "[Guild] [Bo]: " .. SECRET, "a secret text with a readable sender")
CHAT_GUILD_GET = "|Hchannel:GUILD|h[Guild]|h %s: "
CHAT_SAY_GET = "%s says: "
capture.scripts.OnEvent(capture, "CHAT_MSG_GUILD", SECRET, SECRET)
eq(last(general), "|Hchannel:GUILD|h[Guild]|h [" .. SECRET .. "]: " .. SECRET, "the game's own line format when it has one")
capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", "hello", SECRET)
eq(last(general), "[" .. SECRET .. "] says: hello", "a secret sender with readable text")
Ambiguate = function(name, ctx) return ctx == "guild" and (name:gsub("%-.*", "")) or name end
capture.scripts.OnEvent(capture, "CHAT_MSG_GUILD", SECRET, "Bo-Realm")
eq(last(general), "|Hchannel:GUILD|h[Guild]|h [Bo]: " .. SECRET, "guild names without their realm, as the game shows them")
CHAT_EMOTE_GET = "%s "
capture.scripts.OnEvent(capture, "CHAT_MSG_EMOTE", SECRET, "Bo")
eq(last(general), "Bo " .. SECRET, "an emote names its sender without brackets")
capture.scripts.OnEvent(capture, "CHAT_MSG_TEXT_EMOTE", SECRET, "Bo")
eq(last(general), SECRET, "a text emote already names its sender")
Ambiguate, CHAT_GUILD_GET, CHAT_SAY_GET, CHAT_MSG_GUILD, CHAT_EMOTE_GET = nil, nil, nil, nil, nil
capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", HARD, HARD)
check(last(general) == HARD, "a secret the game won't join: shown as is, no error")
formatterFails = false

-- Channel notices use the formatter's input box: a stand-in, not the game's.
capture.scripts.OnEvent(capture, "CHAT_MSG_CHANNEL_NOTICE", "YOU_LEFT", "", "", "5. Trade - City", "", "", 2, 5, "Trade - City")
eq(last(general), "Left Channel: [Trade - City]", "left-channel notice formatted, not a raw token")
formatterFails = true
local n0 = #general.lines
capture.scripts.OnEvent(capture, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "5. Trade - City", "", "", 2, 5, "Trade - City")
eq(#general.lines, n0, "no raw token line when a notice can't be formatted")
formatterFails = false

-- A line the formatter adds after the event.
capture.scripts.OnEvent(capture, "CHAT_MSG_BN_INLINE_TOAST_ALERT", "FRIEND_ONLINE", "Pal")
lateMessage()
eq(last(general), "Friend online", "late line routed by its chat type")

-- Whispers come from the game's main window.
cf1:AddMessage("[Zed] whispers: hey", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER")
eq(last(general), "[Zed] whispers: hey", "whisper from the game's main window shown")
cf3:AddMessage("[Zed] whispers: dup", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER")
check(last(general) ~= "[Zed] whispers: dup", "whisper from another game window ignored")

-- Lines the game windows print themselves.
cf1:AddMessage("Interface action failed", 1, 0, 0, nil)
eq(last(general), "Interface action failed", "addon print captured")
cf1:AddMessage("Guild MOTD", 0.2, 1, 0.2, 3)
cf3:AddMessage("Guild MOTD", 0.2, 1, 0.2, 3)
local count = 0
for _, l in ipairs(general.lines) do if l.text == "Guild MOTD" then count = count + 1 end end
eq(count, 1, "same line from two game windows shown once")
local before = #general.lines
cf2:AddMessage("Bob hits you for 5", 1, 1, 1)
eq(#general.lines, before, "combat log not captured")
cf1:AddMessage("dup from event", 1, 1, 1, 1, nil, nil, "CHAT_MSG_SAY")
eq(#general.lines, before, "game window chat-event line ignored (Chinwag has it already)")

-- Changing a tab's filter rebuilds it from history.
profile.windows[1].tabs[2].types.SAY = true
Windows.RefreshTab(1, 2)
local found = false
for _, l in ipairs(loot.lines) do if l.text == "[Bob]: hi" then found = true end end
check(found, "older say line appears in Loot after adding Say")

-- A window is drawn no bigger than the screen (UIParent), its saved size
-- kept; a new UI scale or screen size fits it again.
UIParent.width, UIParent.height = 1365, 768
local savedW, savedH = profile.windows[1].width, profile.windows[1].height
profile.windows[1].width, profile.windows[1].height = 4000, 3000
Windows.Build(profile)
eq(Windows.Frame(1).width, 1365, "a window wider than the screen is drawn at the screen's width")
eq(Windows.Frame(1).height, 768, "and height")
eq(profile.windows[1].width, 4000, "its saved size is kept")
-- Moving the clamped window keeps its saved size; resizing saves the new one.
local fw = Windows.Frame(1)
fw:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 50, 60)
fw.bar.scripts.OnDragStop(fw.bar)
eq(profile.windows[1].point[3], 50, "a move saves the new place")
eq(profile.windows[1].width, 4000, "but not the size drawn on this screen")
eq(profile.windows[1].height, 3000, "nor its height")
fw:SetSize(700, 300)
fw.grip.scripts.OnMouseUp(fw.grip)
eq(profile.windows[1].width, 700, "resizing saves the new width")
eq(profile.windows[1].height, 300, "and height")
profile.windows[1].width, profile.windows[1].height = 4000, 3000
Windows.Build(profile)
local screenEvents
for _, f in ipairs(created) do if f.events.UI_SCALE_CHANGED and f.events.DISPLAY_SIZE_CHANGED then screenEvents = f end end
check(screenEvents ~= nil, "chat windows follow the UI scale and screen size")
UIParent.width, UIParent.height = 4267, 1200
screenEvents.scripts.OnEvent(screenEvents, "UI_SCALE_CHANGED")
eq(Windows.Frame(1).width, 4000, "on a bigger screen the saved width comes back")
eq(Windows.Frame(1).height, 1200, "the height still held to the screen")
local rb = Windows.Frame(1).resizeBounds or {}
check(rb[1] == 220 and rb[2] == 90 and rb[3] == 4267 and rb[4] == 1200, "the resize grip stops at the screen's edges")
profile.windows[1].width, profile.windows[1].height = savedW, savedH
Windows.Build(profile)
eq(Windows.Frame(1).width, savedW, "an ordinary size is drawn as saved")

-- Moving a tab to its own window.
Core.MoveTab(profile, 1, 2, nil)
Windows.Build(profile)
check(Windows.Frame(2) and Windows.Frame(2).shown, "second window shown")
capture.scripts.OnEvent(capture, "CHAT_MSG_LOOT", "More loot", "")
eq(last(Windows.Frame(2).views[1]), "[]: More loot", "loot goes to the moved tab")

-- Timestamps.
profile.timestamps = "%H:%M"
Windows.Build(profile)
local stamped = last(general)
check(type(stamped) == "string" and stamped:find("|r ", 1, true) ~= nil, "timestamp prefix added")
formatterFails = true
capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", SECRET, SECRET)
local sl = last(general)
check(issecretvalue(sl) and sl:find("|r [" .. SECRET .. "]", 1, true) ~= nil, "a secret line gets its time too")
check(not sl:find("|H", 1, true), "with no copy link")
local failures = Windows.displayFailures or 0
capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", HARD, HARD)
check(last(general) == HARD, "a secret the game won't join: no time")
eq(Windows.displayFailures or 0, failures, "and drawn without a failed first try")
formatterFails = false

-- Temporary whisper windows get the same treatment.
local cf4 = gameFrame("ChatFrame4", 4)
table.insert(CHAT_FRAMES, "ChatFrame4")
FCF_OpenTemporaryWindow()
check(cf4.parent == Capture.hidden, "new game window hidden")
eq(cf4.events.CHAT_MSG_SAY, nil, "new game window silenced")

-- Input box position setting.
eq(Core.Sanitize({ editBox = "sideways" }).editBox, "below", "unknown input box spot reset")
profile.editBox = "inside"
Windows.ApplyLook()
eq(ChatFrame1EditBox.point[2], Windows.Frame(1), "input box inside window 1")
eq(ChatFrame1EditBox.point[1], "BOTTOMRIGHT", "input box at the bottom inside")
eq(ChatFrame1EditBox.point[4], -14, "inside: input box stops short of the resize grip")
ChatFrame1EditBox:Show()
ChatFrame1EditBox:Deactivate()
eq(ChatFrame1EditBox:IsShown(), false, "input box hidden when the game closes it")
profile.editBox = "above"
Windows.ApplyLook()
eq(ChatFrame1EditBox.point[1], "BOTTOMRIGHT", "input box above: anchored by its bottom")
eq(ChatFrame1EditBox.point[3], "TOPRIGHT", "input box above: to the window's top")
profile.editBox = "below"
Windows.ApplyLook()
eq(ChatFrame1EditBox.point[3], "BOTTOMRIGHT", "input box below the window")
ChatFrame1EditBox:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0) -- something else moves it
eq(ChatFrame1EditBox.point[3], "BOTTOMRIGHT", "input box put back when moved by someone else")
ChatFrame1EditBox:Hide(); ChatFrame1EditBox:Show()

-- The game's chat buttons.
check(ChatFrameMenuButton.parent == UIParent, "chat menu button shown by default")
eq(ChatFrameMenuButton.point[2], Windows.Frame(1), "chat menu button beside window 1")
eq(ChatFrameChannelButton.point[2], ChatFrameMenuButton, "channel button under the menu button")
profile.gameButtons = false
ns.Options.lookChanged()
check(ChatFrameMenuButton.parent == Capture.hidden, "chat menu button hidden when turned off")
profile.gameButtons = true
ns.Options.lookChanged()
check(ChatFrameMenuButton.parent == UIParent, "chat menu button back on screen")
-- Already in place: a SetPoint that leaves it there isn't fought over.
do
    local box = ChatFrame1EditBox
    local first, cleared = box.points[1], box.cleared
    box:SetPoint(first[1], Windows.Frame(1), first[3], first[4], first[5])
    eq(box.cleared, cleared, "box left alone when its anchor already matches")
    box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    check(box.points[1][2] == Windows.Frame(1) and #box.points == 2, "box put back when moved elsewhere")
end

-- Chat history between sessions.
eq(Core.HistoryStep(24, 1), 72, "history step up")
eq(Core.HistoryStep(1, -1), 1, "history step floor")
eq(Core.HistoryStep(500, 0), 168, "history step ceiling")
eq(Core.HistoryStep(20, 0), 24, "nearest step")
eq(Core.HistoryLabel(6), "6 h", "hours label")
eq(Core.HistoryLabel(24), "1 day", "one day label")
eq(Core.HistoryLabel(168), "7 days", "days label")
do
    local nowT = time()
    local saved = Windows.ExportHistory(3600, nowT)
    check(#saved > 0, "history exported")
    local hasSecret = false
    for _, l in ipairs(saved) do if l[1] == SECRET then hasSecret = true end end
    check(not hasSecret, "secret lines never saved")
    Windows.Add("|Hplayer:Zed-Firemaw:42:SAY|h[Zed]|h says: hi", 1, 1, 1, { groups = { "SAY" } })
    Windows.Add("|HBNplayer:|Kq12|k:1:2|h[|Kq12|k]|h whispers: yo", 1, 1, 1, { groups = { "BN_WHISPER" } })
    local more = Windows.ExportHistory(3600, nowT)
    local ids, bn = nil, false
    for _, l in ipairs(more) do
        if l[1]:find("says: hi", 1, true) then ids = l[1] end
        if l[1]:find("|K", 1, true) then bn = true end
    end
    eq(ids, "|Hplayer:Zed-Firemaw:0:SAY|h[Zed]|h says: hi", "line id dropped from saved player links")
    check(not bn, "Battle.net names never saved")
    Windows.ClearHistory()
    saved[#saved + 1] = { "ancient line", 1, 1, 1, nowT - 7200, { "SAY" } }
    saved[#saved + 1] = { "old channel line", 1, 1, 1, nowT - 10, nil, "trade" }
    saved[#saved + 1] = "junk"
    local n = Windows.ImportHistory(saved, 3600, nowT)
    eq(n, #saved - 2, "too-old and broken lines skipped on import")
    Windows.Build(profile)
    local seen = false
    for _, l in ipairs(general.lines) do if l.text:find("old channel line", 1, true) then seen = true end end
    check(seen, "restored channel line shown in a tab with that channel")
    -- Saved through the host's logout hook.
    ns.hostFrame.scripts.OnEvent(ns.hostFrame, "PLAYER_LOGOUT")
    check(type(ChinwagCharDB.history) == "table" and #ChinwagCharDB.history > 0, "history saved per character on logout")
    profile.keepHistory = false
    ns.hostFrame.scripts.OnEvent(ns.hostFrame, "PLAYER_LOGOUT")
    eq(ChinwagCharDB.history, nil, "nothing saved when history is off")
    profile.keepHistory = true
end

-- Blank lines (empty, spaces, colour codes only) are dropped, even with timestamps on.
do
    profile.timestamps = "%H:%M"
    local before = #general.lines
    Windows.Add("", 1, 1, 1, { groups = { "SAY" } })
    Windows.Add("   ", 1, 1, 1, { groups = { "SAY" } })
    Windows.Add("|cffffffff|r", 1, 1, 1, { groups = { "SAY" } })
    cf1:AddMessage("")
    eq(#general.lines, before, "blank lines not shown")
    Windows.Add("|cffffffffhi|r", 1, 1, 1, { groups = { "SAY" } })
    eq(#general.lines, before + 1, "coloured text still shown")
    check(not Windows.IsBlank(SECRET), "secret text never treated as blank")
end

-- Web addresses, copying and link clicks.
do
    eq(Core.Linkify("see https://wowhead.com/item=1, ok"),
        "see |cff66bbff|Haddon:chinwag:url:https://wowhead.com/item=1|hhttps://wowhead.com/item=1|h|r, ok", "https link")
    eq(Core.Linkify("www.example.org."),
        "|cff66bbff|Haddon:chinwag:url:www.example.org|hwww.example.org|h|r.", "www link at line start, dot left out")
    eq(Core.Linkify("no links here"), "no links here", "plain text untouched")
    local item = "|cff9d9d9d|Hitem:1:0|h[Rag]|h|r"
    eq(Core.Linkify(item), item, "game links untouched")
    eq(Core.PlainText("|cff40ff40[Guild] |Hplayer:Zin-X:3:GUILD|h[Zin]|h: hi|r |TInterface\\x:0|t"),
        "[Guild] [Zin]: hi ", "plain text for copying")
    eq(Core.PlainText("a || b"), "a | b", "escaped bar")

    local view = Windows.Frame(1).views[1]
    local refs = {}
    SetItemRef = function(link, text, button, frame) refs[#refs + 1] = { link = link, button = button, frame = frame } end
    view.scripts.OnHyperlinkClick(view, "addon:chinwag:url:https://x.org", "x", "LeftButton")
    eq(#refs, 0, "web link not sent to the game")
    eq(ns.Copy.Frame().box.text, "https://x.org", "web link opens in the copy box")
    view.scripts.OnHyperlinkClick(view, "player:Zed:1:SAY", "[Zed]", "LeftButton")
    eq(refs[1].frame, DEFAULT_CHAT_FRAME, "left-click: as in the game's main window")
    view.scripts.OnHyperlinkClick(view, "player:Zed:1:SAY", "[Zed]", "RightButton")
    eq(refs[2].frame, view, "right-click menu goes on the visible view")
    eq(view.editBox, DEFAULT_CHAT_FRAME.editBox, "view lends the game's input box for Whisper")
    view.scripts.OnHyperlinkClick(view, "channel:CHANNEL:2", "[2. Trade]", "RightButton")
    eq(#refs, 2, "channel right-click: no game menu (it only makes hidden game windows)")
    check(pcall(view.ExcludePrivateMessageTarget, view, "Zed"), "view takes the game's whisper-window call")
    local nWin = #profile.windows
    Windows.PopOutWhisper("WHISPER", "Zed-Firemaw", view)
    eq(#profile.windows, nWin + 1, "Move to whisper window: a Chinwag window")
    eq(profile.windows[#profile.windows].tabs[1].whisper, "zed-firemaw", "for that person")
    Windows.PopOutWhisper("WHISPER", "Amy", cf1)
    eq(#profile.windows, nWin + 1, "game windows' pop-outs left alone")
    Core.CloseWindow(profile, #profile.windows)
    Windows.Build(profile)

    profile.timestamps = "%H:%M"
    Windows.Build(profile)
    Windows.Add("|Hplayer:Amy:9:SAY|h[Amy]|h says: copy me", 1, 1, 1, { groups = { "SAY" } })
    local shown = last(Windows.Frame(1).views[1])
    local n = shown:match("|Haddon:chinwag:line:(%d+)|h")
    check(n ~= nil, "timestamp is a link")
    view.scripts.OnHyperlinkClick(view, "addon:chinwag:line:" .. tostring(n), "", "LeftButton")
    eq(ns.Copy.Frame().box.text, "[Amy] says: copy me", "clicking a timestamp copies the line")
    local all = Windows.TabText(1, 1)
    check(all:find("[Amy] says: copy me", 1, true) ~= nil, "tab text has the line")
    check(not all:find(SECRET, 1, true), "tab text leaves secret lines out")
    check(not all:find("|H", 1, true), "tab text has no link codes")
    SlashCmdList.CHINWAG("copy")
    check(ns.Copy.Frame().title.text:find("General", 1, true) ~= nil, "/chinwag copy opens the selected tab")
end

-- Whisper windows.
profile.timestamps = "none"
do
    eq(Core.WhisperKey("Zed-Firemaw"), "zed-firemaw", "whisper key")
    eq(select(2, Core.WhisperKey("Zed-Firemaw")), "Zed", "whisper display name")
    local nWin = #profile.windows
    cf1:AddMessage("[Zed] whispers: off mode", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "off mode", "Zed-Firemaw" })
    eq(#profile.windows, nWin, "no whisper window while it's off")
    profile.whisperWindows = "each"
    cf1:AddMessage("[Zed] whispers: yo", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "yo", "Zed-Firemaw" })
    eq(#profile.windows, nWin + 1, "a window for Zed")
    local zw = profile.windows[#profile.windows]
    eq(zw.tabs[1].name, "Zed", "named after the person")
    local zv = Windows.Frame(#profile.windows).views[1]
    eq(last(zv), "[Zed] whispers: yo", "Zed's whisper in his window")
    eq(last(general), "[Zed] whispers: yo", "first whisper from someone new also in General")
    capture.scripts.OnEvent(capture, "CHAT_MSG_WHISPER_INFORM", "sup", "Zed-Firemaw")
    eq(last(zv), "[Zed-Firemaw]: sup", "my reply in Zed's window too")
    cf1:AddMessage("[Amy] whispers: hi", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "hi", "Amy" })
    eq(#profile.windows, nWin + 2, "another window for Amy")
    -- Stacking: each window above the ones before it, with room for its
    -- children, whatever order the game would otherwise pick.
    local main, zf, af = Windows.Frame(1), Windows.Frame(nWin + 1), Windows.Frame(nWin + 2)
    eq(main:GetFrameLevel(), 1, "the main window lowest")
    check(zf:GetFrameLevel() > main.grip:GetFrameLevel() and zf:GetFrameLevel() > main.toEnd:GetFrameLevel(),
        "a whisper window above the main window and its buttons")
    check(af:GetFrameLevel() > zf:GetFrameLevel() + 10, "the next above that, with room for its children")
    check(main.toplevel and zf.toplevel, "clicking a window raises it (top-level)")
    check(af.raisedAt ~= nil, "a new whisper window comes to the front")
    cf1:AddMessage("[Zed] whispers: again", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "again", "Zed-Firemaw" })
    check(zf.raisedAt and zf.raisedAt > af.raisedAt, "a whisper in Zed's window brings it to the front")
    cf1:AddMessage("[Amy] whispers: me too", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "me too", "Amy" })
    check(af.raisedAt > zf.raisedAt, "and one in Amy's brings hers")
    local amyLevel, n = af:GetFrameLevel(), raises
    cf1:AddMessage("[Amy] whispers: still here", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "still here", "Amy" })
    eq(raises, n, "a window already in front isn't raised again")
    eq(af:GetFrameLevel(), amyLevel, "so its level doesn't keep climbing")
    main.bar.scripts.OnMouseDown(main.bar)
    cf1:AddMessage("[Amy] whispers: hello?", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "hello?", "Amy" })
    eq(raises, n + 1, "after a click on another window's bar, a whisper raises Amy's again")
    zf.tabs[1].scripts.OnMouseDown(zf.tabs[1])
    cf1:AddMessage("[Amy] whispers: ok", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "ok", "Amy" })
    eq(raises, n + 2, "and after a click on another window's tab")
    local before = raises
    cf1:AddMessage("[Amy] says: hello", 1, 1, 1, 1, nil, nil, "CHAT_MSG_SAY", { "hello", "Amy" })
    eq(raises, before, "other chat raises nothing")
    check(af:GetFrameLevel() > Windows.Level(nWin + 2), "raises lifted Amy's level")
    Windows.Build(profile)
    eq(af:GetFrameLevel(), Windows.Level(nWin + 2), "a rebuild puts raised windows back at their own level")
    eq(main:GetFrameLevel(), 1, "a rebuild keeps the order: main")
    check(zf:GetFrameLevel() < af:GetFrameLevel() and zf:GetFrameLevel() > main:GetFrameLevel(), "and the whisper windows above it")
    eq(Windows.Level(nWin + 1), zf:GetFrameLevel(), "levels come from the window's place, as after a /reload")
    -- The game's input box can sit at a high level of its own.
    local box = ChatFrame1EditBox
    box:SetFrameLevel(500)
    Windows.PlaceEditBoxes()
    eq(box:GetFrameLevel(), main:GetFrameLevel() + 2, "the input box just above the main window's lines")
    check(Windows._boxBackground(box):GetFrameLevel() < box:GetFrameLevel(), "its background behind it")
    local setLevel = box.SetFrameLevel
    box.SetFrameLevel = function() end -- one that stays high anyway
    box.level = 500
    Windows.PlaceEditBoxes()
    box.SetFrameLevel = setLevel
    check(main.grip:GetFrameLevel() < zf:GetFrameLevel(), "the main window's grip never above a whisper window")
    check(main.grip:GetFrameLevel() >= main:GetFrameLevel() + 10, "but still above the window's own parts")
    Windows.PlaceEditBoxes()
    check(last(zv) ~= "[Amy] whispers: hi", "Amy's whisper not in Zed's window")
    local f1 = Windows.Frame(1)
    f1.unread[2] = true
    cf1:AddMessage("[Di] whispers: hi", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "hi", "Di" })
    eq(f1.unread[2], true, "a new whisper window keeps other tabs' unread marks")
    f1.unread[2] = nil
    profile.whisperWindows = "combined"
    cf1:AddMessage("[Bo] whispers: hey", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "hey", "Bo" })
    local cw = profile.windows[#profile.windows]
    check(cw.whispers, "combined whisper window made")
    eq(cw.tabs[1].whisper, "bo", "with a tab for Bo")
    cf1:AddMessage("[Cy] whispers: yo", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "yo", "Cy" })
    eq(profile.windows[#profile.windows], cw, "same combined window for the next person")
    eq(cw.tabs[2].whisper, "cy", "in a tab of Cy's own")
    eq(last(Windows.Frame(#profile.windows).views[2]), "[Cy] whispers: yo", "whisper in Cy's tab")
    check(last(Windows.Frame(#profile.windows).views[1]) ~= "[Cy] whispers: yo", "not in Bo's")
    check(not Core.Matches(cw.tabs[1], { groups = { "SAY" } }), "combined window takes only whispers")
    -- Settings window: switching to "In tabs" removes the whisper windows.
    do
        local copy = { whisperWindows = "off", windows = {} }
        for i, w in ipairs(profile.windows) do
            copy.windows[i] = { selected = 1, tabs = { unpack(w.tabs) } }
        end
        Core.SetWhisperMode(copy, "off")
        eq(#copy.windows, nWin, "whisper windows go when whispers go back to tabs")
    end
    do
        local pg = { windows = { { selected = 2, tabs = { { name = "Loot" }, { name = "Trade" }, { name = "general" } } },
            { selected = 2, tabs = { { name = "A" }, { name = "B" } } } } }
        Core.SelectGeneral(pg)
        eq(pg.windows[1].selected, 3, "login opens the General tab")
        eq(pg.windows[2].selected, 1, "no General tab: the first one")
    end
    -- Window 1 left with only a per-person whisper tab.
    do
        local p1 = { windows = { { selected = 2, tabs = { { name = "Zed", whisper = "zed", types = {}, channels = {} } } } } }
        Core.DropPersonWhisperTabs(p1)
        eq(#p1.windows[1].tabs, 1, "window 1 never left without tabs")
        eq(p1.windows[1].tabs[1].name, "General", "window 1 gets a General tab back")
        eq(p1.windows[1].selected, 1, "window 1 selection fixed")
    end
    Core.DropPersonWhisperTabs(profile, Windows.Conversations)
    eq(#profile.windows, nWin + 1, "login: per-person windows dropped, combined kept")
    local names = {}
    for _, t in ipairs(profile.windows[nWin + 1].tabs) do names[#names + 1] = t.whisper end
    eq(table.concat(names, ","), "cy,bo,di,amy,zed-firemaw,?", "with a tab for each conversation in the history, latest first")
    Core.CloseWindow(profile, #profile.windows)
    eq(#profile.windows, nWin, "closing a whisper window doesn't move its tab")
    for _, t in ipairs(profile.windows[1].tabs) do check(not t.whisper, "no whisper tab moved into window 1") end
    profile.whisperWindows = "off"
    Windows.Build(profile)
end

-- "Show whispers only in the whisper window": a filter when lines are
-- shown, so General's own list of types is never changed. A whisper line
-- with no whisper tab to show it stays in General.
local function inGeneral(text)
    for _, l in ipairs(general.lines) do if l.text == text then return true end end
    return false
end
do
    eq(Core.DefaultProfile().whispersOnlyInWindow, false, "whispers only in the window: off by default")
    eq(Core.Sanitize({ whispersOnlyInWindow = "yes" }).whispersOnlyInWindow, false, "whispers only: junk reset to off")
    eq(Core.Sanitize({ whispersOnlyInWindow = true }).whispersOnlyInWindow, true, "whispers only: on kept")
    -- General's types, keys and values.
    local function typesOf(tab)
        local list = {}
        for k, v in pairs(tab.types) do list[#list + 1] = tostring(k) .. "=" .. tostring(v) end
        table.sort(list)
        return table.concat(list, ",")
    end
    local typesBefore = typesOf(profile.windows[1].tabs[1])
    local nWin = #profile.windows
    local function whisper(who, text, event)
        cf1:AddMessage("[" .. who .. "] whispers: " .. text, 1, 0.5, 1, 6, nil, nil, event or "CHAT_MSG_WHISPER", { text, who })
    end
    profile.whispersOnlyInWindow = true

    -- Whisper windows off: the setting does nothing.
    profile.whisperWindows = "off"
    Windows.Build(profile)
    whisper("Ann", "w0")
    check(inGeneral("[Ann] whispers: w0"), "whispers only, windows off: whisper still in General")
    eq(#profile.windows, nWin, "and no whisper window")

    -- Windows switched on: a whisper from before, with no window for Ann
    -- yet, stays in General.
    profile.whisperWindows = "each"
    Windows.Build(profile)
    check(inGeneral("[Ann] whispers: w0"), "each: older whisper with no window for Ann stays in General")

    -- One window per person.
    whisper("Ann", "w1")
    eq(#profile.windows, nWin + 1, "each: a window for Ann")
    local annView = Windows.Frame(#profile.windows).views[1]
    eq(last(annView), "[Ann] whispers: w1", "each: whisper in Ann's window")
    check(not inGeneral("[Ann] whispers: w1"), "each: whisper not in General")
    Windows.Build(profile)
    check(not inGeneral("[Ann] whispers: w0"), "each: the older one hidden on redraw once Ann has a window")
    -- My own outgoing whisper (WHISPER_INFORM), and away / busy replies.
    capture.scripts.OnEvent(capture, "CHAT_MSG_WHISPER_INFORM", "re", "Ann")
    eq(last(annView), "[Ann]: re", "each: my reply in Ann's window")
    check(not inGeneral("[Ann]: re"), "each: my reply not in General")
    capture.scripts.OnEvent(capture, "CHAT_MSG_AFK", "away", "Ann")
    eq(last(annView), "[Ann]: away", "each: Ann's away reply in her window")
    check(not inGeneral("[Ann]: away"), "each: away reply not in General")
    capture.scripts.OnEvent(capture, "CHAT_MSG_DND", "busy", "Ann")
    eq(last(annView), "[Ann]: busy", "each: Ann's busy reply in her window")
    check(not inGeneral("[Ann]: busy"), "each: busy reply not in General")
    -- A Battle.net whisper.
    whisper("Cat", "bn", "CHAT_MSG_BN_WHISPER")
    eq(last(Windows.Frame(#profile.windows).views[1]), "[Cat] whispers: bn", "each: Battle.net whisper in Cat's window")
    check(not inGeneral("[Cat] whispers: bn"), "each: Battle.net whisper not in General")
    capture.scripts.OnEvent(capture, "CHAT_MSG_SAY", "plain", "Bob")
    check(inGeneral("[Bob]: plain"), "each: other lines still in General")
    check(not Windows.TabText(1, 1):find("w1", 1, true), "each: copying General leaves the whisper out")

    -- Closing a whisper window: that conversation shows in General again.
    Core.CloseWindow(profile, #profile.windows) -- Cat's
    Windows.Build(profile)
    check(inGeneral("[Cat] whispers: bn"), "closed window: Cat's whisper back in General")
    check(Windows.TabText(1, 1):find("bn", 1, true) ~= nil, "closed window: and in its copied text")
    check(not inGeneral("[Ann] whispers: w1"), "closed window: Ann's still only in hers")

    -- Unticked: every whisper back in General, from its stored lines.
    profile.whispersOnlyInWindow = false
    Windows.Build(profile)
    check(inGeneral("[Ann] whispers: w0") and inGeneral("[Ann] whispers: w1") and inGeneral("[Ann]: re")
        and inGeneral("[Ann]: away"), "unticked: whispers shown in General again")
    eq(last(annView), "[Ann]: busy", "unticked: Ann's window still has them")
    eq(typesOf(profile.windows[1].tabs[1]), typesBefore, "General's list of types never changed")

    -- Switching to one window: Ann's conversation moves into it at once,
    -- in a tab of her own, still kept out of General.
    profile.whispersOnlyInWindow = true
    Core.SetWhisperMode(profile, "combined", Windows.Conversations)
    Windows.Build(profile)
    local cw = profile.windows[#profile.windows]
    check(cw.whispers, "combined: the one whisper window, straight away")
    local annTab
    for ti, t in ipairs(cw.tabs) do if t.whisper == "ann" then annTab = ti end end
    check(annTab ~= nil, "combined: with Ann's tab")
    local cf = Windows.Frame(#profile.windows)
    eq(last(cf.views[annTab]), "[Ann]: busy", "combined: Ann's lines moved with her")
    check(not inGeneral("[Ann] whispers: w1"), "combined: Ann's whisper not in General")

    -- A new person: a tab of their own in the same window.
    local before = #cw.tabs
    whisper("Bea", "w2")
    eq(#cw.tabs, before + 1, "combined: a tab for Bea")
    eq(last(cf.views[#cw.tabs]), "[Bea] whispers: w2", "combined: whisper in Bea's tab")
    check(not inGeneral("[Bea] whispers: w2"), "combined: whisper not in General")
    capture.scripts.OnEvent(capture, "CHAT_MSG_WHISPER_INFORM", "hey", "Bea")
    eq(last(cf.views[#cw.tabs]), "[Bea]: hey", "combined: my reply in Bea's tab")
    check(not inGeneral("[Bea]: hey"), "combined: my reply not in General")
    profile.whispersOnlyInWindow = false
    Windows.Build(profile)
    check(inGeneral("[Bea] whispers: w2") and inGeneral("[Bea]: hey"), "combined, unticked: back in General")

    Core.SetWhisperMode(profile, "off")
    Windows.Build(profile)
    eq(#profile.windows, nWin, "whisper windows gone again")
end

-- Switching between "Own windows" and "One window" keeps the open
-- conversations, and their windows appear straight away. "One window" has
-- a tab per person. Whisper windows keep their place and size.
do
    local nWin = #profile.windows
    local function whisper(who, text)
        cf1:AddMessage("[" .. who .. "] whispers: " .. text, 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { text, who })
    end
    local function whisperTabs()
        local list = {}
        for wi = 2, #profile.windows do
            for _, t in ipairs(profile.windows[wi].tabs) do
                if t.whisper then list[#list + 1] = wi .. ":" .. t.whisper end
            end
        end
        return table.concat(list, ",")
    end
    local function viewOf(key)
        for wi, w in ipairs(profile.windows) do
            for ti, t in ipairs(w.tabs) do
                if t.whisper == key then return Windows.Frame(wi).views[ti], wi end
            end
        end
    end
    local function pick(mode) -- as the settings window does
        Core.SetWhisperMode(profile, mode, Windows.Conversations)
        Windows.Build(profile)
    end
    profile.whisperWindows = "off"
    profile.whisperSize, profile.whisperPlace = nil, nil
    Windows.ClearHistory()
    Windows.Build(profile)

    -- The latest conversations, by their last line.
    local lines = {}
    for _, k in ipairs({ "a", "b", "c", "a", "d", "e", "f" }) do lines[#lines + 1] = { rec = { whisper = k } } end
    lines[#lines + 1] = { rec = { groups = { "SAY" } } }
    local keys = {}
    for _, c in ipairs(Core.Conversations(lines, 4)) do keys[#keys + 1] = c.key end
    eq(table.concat(keys, ","), "f,e,d,a", "latest conversations first, at most the limit")

    -- From "In tabs": the latest few conversations get windows at once.
    for i = 1, 6 do whisper("Old" .. i, "o") end
    whisper("Eve", "e1")
    whisper("Fay", "f1")
    pick("each")
    eq(#profile.windows, nWin + Core.RECENT_WHISPERS.each, "each: windows for the latest few conversations only")
    eq(profile.windows[nWin + 1].tabs[1].whisper, "fay", "each: the latest first")
    eq(last(viewOf("eve")), "[Eve] whispers: e1", "each: Eve's lines in hers")
    check(viewOf("old1") == nil, "each: older conversations stay closed")
    check(inGeneral("[Old1] whispers: o"), "and their lines stay in General")
    -- Close all but Fay and Eve.
    while #profile.windows > nWin + 2 do Core.CloseWindow(profile, #profile.windows) end
    Windows.Build(profile)
    eq(whisperTabs(), (nWin + 1) .. ":fay," .. (nWin + 2) .. ":eve", "each: Fay and Eve open")
    -- Resize Fay's window: the next person's window starts at that size.
    local _, fwi = viewOf("fay")
    local ff = Windows.Frame(fwi)
    ff:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 600, 200)
    ff:SetSize(400, 250)
    ff.grip.scripts.OnMouseUp(ff.grip)
    eq(profile.whisperSize.width, 400, "each: the size used is remembered")
    eq(profile.whisperSize.point[3], 600, "with the place")
    whisper("Gus", "g1")
    local gw = profile.windows[#profile.windows]
    eq(gw.tabs[1].whisper, "gus", "each: a window for Gus")
    eq(gw.width .. "x" .. gw.height, "400x250", "each: a new window starts at the last size used")
    -- Closing and reopening: back at the last size.
    Core.CloseWindow(profile, #profile.windows)
    Windows.Build(profile)
    whisper("Gus", "g2")
    eq(profile.windows[#profile.windows].width, 400, "each: reopened at the last size")

    -- To "One window": one window, a tab for each open conversation, lines kept.
    pick("combined")
    eq(whisperTabs(), (nWin + 1) .. ":fay," .. (nWin + 1) .. ":eve," .. (nWin + 1) .. ":gus",
        "combined: one window, a tab for each open conversation")
    local cw = profile.windows[nWin + 1]
    check(cw.whispers, "combined: marked as the one window")
    eq(last(viewOf("eve")), "[Eve] whispers: e1", "combined: Eve's lines moved with her")
    eq(last(viewOf("gus")), "[Gus] whispers: g2", "combined: Gus's too")
    check(viewOf("old1") == nil, "combined: closed conversations stay closed")
    -- Move and resize it; the place is kept.
    local cf = Windows.Frame(nWin + 1)
    cf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 70, -80)
    cf:SetSize(500, 300)
    cf.grip.scripts.OnMouseUp(cf.grip)
    eq(profile.whisperPlace.width, 500, "combined: its size is remembered")
    eq(profile.whisperPlace.point[1] .. profile.whisperPlace.point[3], "TOPLEFT70", "and its place")

    -- Back and forth: per-person windows open in the same places every
    -- time (no drift), and "One window" keeps its own.
    local function places()
        local list = {}
        for wi = nWin + 1, #profile.windows do
            local w = profile.windows[wi]
            list[#list + 1] = table.concat(w.point, ",") .. "/" .. w.width .. "x" .. w.height
        end
        return table.concat(list, " ")
    end
    pick("each")
    -- The tab "One window" showed first (Fay's), then the newest.
    eq(whisperTabs(), (nWin + 1) .. ":fay," .. (nWin + 2) .. ":gus," .. (nWin + 3) .. ":eve", "each again: a window each")
    local first = places()
    eq(first, "BOTTOMLEFT,BOTTOMLEFT,600,200/400x250 BOTTOMLEFT,BOTTOMLEFT,630,230/400x250 BOTTOMLEFT,BOTTOMLEFT,660,260/400x250",
        "each again: from the last place used, stepped towards the middle")
    eq(last(viewOf("fay")), "[Fay] whispers: f1", "each again: Fay's lines kept")
    -- (New windows are placed by their bottom-left corner.)
    local sw, sh = Core.ScreenSize()
    local combinedAt = "500x300 BOTTOMLEFT,BOTTOMLEFT,70," .. (sh - 80 - 300)
    for round = 1, 3 do
        pick("combined")
        cw = profile.windows[nWin + 1]
        eq(cw.width .. "x" .. cw.height .. " " .. table.concat(cw.point, ","), combinedAt,
            "combined, round " .. round .. ": its own place and size")
        pick("each")
        eq(places(), first, "each, round " .. round .. ": the same places, no drift")
    end
    -- The steps start over after a few windows.
    for i = 1, 3 do whisper("Step" .. i, "s") end
    local w5, w4 = profile.windows[nWin + 5], profile.windows[nWin + 4]
    eq(w4.point[3] .. "," .. w5.point[3], "690,600", "the fifth window starts the steps over")
    for i = 1, 3 do Core.CloseWindow(profile, #profile.windows) end
    -- A remembered place off the screen is brought back on it, whatever
    -- corners it was saved with.
    local keep = profile.whisperSize
    local function fits(w)
        return w.point[1] == "BOTTOMLEFT" and w.point[2] == "BOTTOMLEFT" and w.point[3] >= 0 and w.point[4] >= 0
            and w.point[3] + w.width <= sw and w.point[4] + w.height <= sh
    end
    profile.whisperSize = { point = { "TOPRIGHT", "TOPRIGHT", 300, 40 }, width = 400, height = 250 }
    whisper("Ivy", "i1")
    local iw = profile.windows[#profile.windows]
    check(fits(iw), "off-screen place: pulled back on the screen")
    -- (40 above the top, then the fourth window's step of 90 down.)
    eq(iw.point[3] .. "," .. iw.point[4], (sw - 400) .. "," .. (sh - 210 - 90), "at the top right")
    profile.whisperSize = { point = { "BOTTOMLEFT", "BOTTOMLEFT", 5000, 5000 }, width = 400, height = 250 }
    whisper("Jo", "j1")
    check(fits(profile.windows[#profile.windows]), "far-off place: the whole window on the screen")
    profile.whisperSize = { point = { "TOPLEFT", "BOTTOMRIGHT", 200, -9000 }, width = 400, height = 250 }
    whisper("Kim", "k1")
    check(fits(profile.windows[#profile.windows]), "mismatched corners: the whole window on the screen")
    -- Near the right and top edges, steps go left and down, so windows
    -- don't pile up in the corner.
    for i = 1, 3 do Core.CloseWindow(profile, #profile.windows) end
    local n0 = #profile.windows - nWin
    profile.whisperSize = { point = { "BOTTOMLEFT", "BOTTOMLEFT", sw - 400, sh - 250 }, width = 400, height = 250 }
    whisper("Lu", "l1")
    local lw = profile.windows[#profile.windows]
    eq(lw.point[3] .. "," .. lw.point[4], (sw - 400 - n0 * 30) .. "," .. (sh - 250 - n0 * 30),
        "near the far corner: stepped left and down")
    profile.whisperSize = keep
    Core.CloseWindow(profile, #profile.windows)

    pick("combined")
    cw = profile.windows[nWin + 1]
    eq(cw.width .. "x" .. cw.height, "500x300", "combined again: its size kept across the switch")
    eq(table.concat(cw.point, ","), "BOTTOMLEFT,BOTTOMLEFT,70," .. (sh - 80 - 300), "and its place")
    -- Closed and reopened by the next whisper: same place, only that person.
    Core.CloseWindow(profile, nWin + 1)
    Windows.Build(profile)
    eq(#profile.windows, nWin, "combined: closed")
    whisper("Hal", "h1")
    cw = profile.windows[#profile.windows]
    eq(cw.width .. "x" .. cw.height .. cw.point[3], "500x30070", "combined: reopened where it was")
    eq(#cw.tabs .. cw.tabs[1].whisper, "1hal", "with only Hal's tab")

    -- /reload: the settings round-trip, then the login step.
    local saved = Core.Sanitize(Core.CopyTable(profile))
    eq(saved.whisperPlace.width, 500, "reload: the combined place is saved")
    eq(saved.whisperSize.width, 400, "reload: the per-person size is saved")
    Core.DropPersonWhisperTabs(saved, Windows.Conversations)
    local sw2 = saved.windows[#saved.windows]
    check(sw2.whispers, "reload, combined: the window open at logout comes back")
    local keys2 = {}
    for _, t in ipairs(sw2.tabs) do keys2[#keys2 + 1] = t.whisper end
    eq(table.concat(keys2, ","), "hal,lu,kim,jo,ivy,step3,step2,step1,gus,fay",
        "reload, combined: a tab for each of the latest conversations (at most 10)")
    eq(sw2.width .. "x" .. sw2.height, "500x300", "reload, combined: its size")
    -- Closed at logout: stays closed.
    local closed = Core.Sanitize(Core.CopyTable(profile))
    Core.CloseWindow(closed, #closed.windows)
    Core.DropPersonWhisperTabs(closed, Windows.Conversations)
    eq(#closed.windows, nWin, "reload, combined: closed at logout, stays closed")
    eq(closed.whisperPlace.width, 500, "but its place is remembered")
    saved.whisperWindows = "each"
    Core.DropPersonWhisperTabs(saved, Windows.Conversations)
    eq(#saved.windows, nWin, "reload, each: per-person windows start closed")
    eq(saved.whisperSize.width, 400, "reload, each: the size is still remembered")
    eq(Core.Sanitize({ whisperPlace = { point = { "NOWHERE" } } }).whisperPlace, nil, "a broken place is dropped")

    -- An old combined "*" tab is split by person, keeping its place.
    local old = Core.Sanitize({ whisperWindows = "combined", windows = {
        { tabs = { Core.NewTab("General", { "SAY" }) } },
        { point = { "LEFT", "LEFT", 11, 22 }, width = 333, height = 222, selected = 1,
            tabs = { { name = "Whispers", whisper = "*", types = {}, channels = {} } } },
    } })
    Core.DropPersonWhisperTabs(old, function() return { { key = "eve", name = "Eve" }, { key = "fay", name = "Fay" } } end)
    eq(#old.windows, 2, "old \"*\" tab: still one whisper window")
    local ow = old.windows[2]
    check(ow.whispers, "old \"*\" tab: now the one window")
    eq(ow.tabs[1].whisper .. "," .. ow.tabs[2].whisper, "eve,fay", "old \"*\" tab: split by person")
    eq(ow.tabs[1].name, "Eve", "with their names")
    eq(ow.point[3] .. "," .. ow.width .. "x" .. ow.height, "11,333x222", "old \"*\" tab: its place and size kept")

    -- Limits: "One window" holds at most MAX_TABS, and isn't stopped by
    -- the window limit.
    do
        local many = {}
        for i = 1, 60 do many[i] = { key = "m" .. i } end
        local lp = Core.Sanitize({ whisperWindows = "combined" })
        for i = 2, Core.MAX_WINDOWS - 1 do lp.windows[i] = { point = { "CENTER", "CENTER", 0, 0 }, width = 300, height = 200,
            selected = 1, tabs = { Core.NewTab("T" .. i, {}) } } end
        Core.ArrangeWhispers(lp, many)
        eq(#lp.windows, Core.MAX_WINDOWS, "combined: its window made as the last one allowed")
        eq(#lp.windows[#lp.windows].tabs, Core.MAX_TABS, "combined: at most MAX_TABS tabs")
        local wi = Core.WhisperTarget(lp, "combined", "another")
        eq(wi, nil, "combined, full: no tab for one more (the line stays in the other tabs)")
    end

    -- "One window" with many tabs to "Own windows": only a few windows,
    -- the tab it showed first, then the newest.
    do
        local mp = Core.Sanitize({ whisperWindows = "combined" })
        local hist = {}
        for i = 1, 28 do
            Core.WhisperTarget(mp, "combined", "q" .. i, "Q" .. i)
            hist[#hist + 1] = { rec = { whisper = "q" .. i } }
        end
        local mw = mp.windows[#mp.windows]
        eq(#mw.tabs, 28, "28 tabs in one window")
        mw.selected = 5
        Core.SetWhisperMode(mp, "each", function(n) return Core.Conversations(hist, n) end)
        local got = {}
        for wi = 2, #mp.windows do got[#got + 1] = mp.windows[wi].tabs[1].whisper end
        eq(table.concat(got, ","), "q5,q28,q27,q26", "to own windows: 4 windows, the shown tab then the newest")
        Core.SetWhisperMode(mp, "combined", function(n) return Core.Conversations(hist, n) end)
        eq(#mp.windows[#mp.windows].tabs, 4, "and back: those 4 as tabs")
    end

    -- The filter in both modes, after a switch.
    profile.whispersOnlyInWindow = true
    pick("each")
    check(not inGeneral("[Hal] whispers: h1"), "each, after switching: whispers only in their windows")
    check(inGeneral("[Eve] whispers: e1"), "each: a closed conversation still shows in General")
    pick("combined")
    check(not inGeneral("[Hal] whispers: h1"), "combined, after switching: whispers only in the window")
    profile.whispersOnlyInWindow = false
    pick("off")
    eq(#profile.windows, nWin, "off: whisper windows gone")
    check(inGeneral("[Hal] whispers: h1"), "off: whispers in General")
end

-- Settings window builds and lists every message type as a row.
function GetChannelList() return 1, "General", false, 2, "Trade", false end
ns.Options.Open(1, 1) -- builds and shows (the mock runs no OnShow)
local okOpen, errOpen = pcall(ns.Options.Open, 1, 1) -- refreshes the lists
check(okOpen, "settings window opens: " .. tostring(errOpen))

-- R2.3: the settings come in tabs, each short enough for the window to fit
-- the screen at the largest UI scale and 125% window size, and every
-- setting is on one.
do
    local rows = dofile("tests/lib/chinwag_settings.lua")
    local f = ns.Options.Frame()
    local bar = f.bar
    local names = {}
    for _, b in ipairs(bar.buttons) do names[#names + 1] = b.label:GetText() end
    eq(table.concat(names, ","), "Chat tabs,Look,Whispers and history,Shared settings", "settings tabs")
    eq(bar.selected, 1, "the gear opens on the Chat tabs page")
    local function labelOf(w) return w.label and w.label:GetText() or w:GetText() end
    local found = {}
    for n, b in ipairs(bar.buttons) do
        b.scripts.OnClick(b)
        for i, panel in ipairs(f.panels) do
            eq(panel:IsShown(), i == n, ("tab %d shows only its own page (page %d)"):format(n, i))
        end
        local panel = f.panels[n]
        rows.check(f, n, check, names[n])
        for _, item in ipairs(panel.items or {}) do found[labelOf(item.widget) or ""] = n end
    end
    local h = f:GetHeight()
    check(h <= 560, ("the window is at most 560 tall at 100%% (%d)"):format(h))
    check(h * 1.25 <= rows.SCREEN, ("and fits the screen at the largest UI scale at 125%% (%d of %d)"):format(h * 1.25, rows.SCREEN))
    for _, label in ipairs({ "Text size", "Background", "Time", "Input box", "Fade old lines after 2 minutes",
        "Lock windows", "Show the game's chat buttons", "Reset window positions" }) do
        eq(found[label], 2, label .. " on the Look page")
    end
    for _, label in ipairs({ "Whispers", "Show whispers only in the whisper window",
        "Keep chat history between sessions", "Keep it for", "Join my channels on every character" }) do
        eq(found[label], 3, label .. " on the Whispers and history page")
    end
    for label in pairs(found) do
        check(not label:find("Text font", 1, true), "standalone: no Text font switch (" .. label .. ")")
    end
    -- Greyed out while whispers stay in tabs; clicks do nothing then.
    do
        local p = ns.Options.profile()
        local only = f.whispersOnly
        p.whisperWindows = "off"
        only.refresh()
        check(only.off, "whispers only: greyed out with whisper windows off")
        only.scripts.OnClick(only)
        eq(p.whispersOnlyInWindow, false, "whispers only: a click while greyed does nothing")
        p.whisperWindows = "each"
        only.refresh()
        check(not only.off, "whispers only: usable with whisper windows on")
        cf1:AddMessage("[Dot] whispers: opt", 1, 0.5, 1, 6, nil, nil, "CHAT_MSG_WHISPER", { "opt", "Dot" })
        Windows.Build(p)
        check(inGeneral("[Dot] whispers: opt"), "whispers only off: Dot's whisper in General")
        only.scripts.OnClick(only)
        eq(p.whispersOnlyInWindow, true, "whispers only: switches on")
        check(not inGeneral("[Dot] whispers: opt"), "switching it on redraws: Dot's whisper gone from General")
        only.scripts.OnClick(only)
        eq(p.whispersOnlyInWindow, false, "and off")
        check(inGeneral("[Dot] whispers: opt"), "switching it off redraws: back in General")
        Core.SetWhisperMode(p, "off")
        Windows.Build(p)
        only.refresh()
    end
    for _, label in ipairs({ "Own settings for this character", "Share these with all characters",
        "Take tabs from the game's chat" }) do
        eq(found[label], 4, label .. " on the Shared settings page")
    end
    for _, section in ipairs(Core.SECTIONS) do
        for _, def in ipairs(section.types) do
            check(f.typeRows[def.key] ~= nil, def.key .. " listed on the Chat tabs page")
        end
    end
    eq(f.allChannels.label:GetText(), "All channels", "channels on the Chat tabs page")
    eq(f.newTab.label:GetText() .. "|" .. f.deleteTab.label:GetText(), "New tab|Delete tab", "tab buttons there too")
    -- The settings still work from their page.
    local p = ns.Options.profile()
    local locked = p.locked
    for _, item in ipairs(f.panels[2].items) do
        if labelOf(item.widget) == "Lock windows" then item.widget.scripts.OnClick(item.widget) end
    end
    eq(p.locked, not locked, "Lock windows still switches")
    p.locked = locked
    -- More chat tabs wrap the chips and the window grows to hold them.
    local before = f:GetHeight()
    local w1 = p.windows[1]
    local n0 = #w1.tabs
    for i = 1, 30 do w1.tabs[#w1.tabs + 1] = Core.NewTab("Extra " .. i, { "SAY" }) end
    ns.Options.Open(1, 1)
    check(f:GetHeight() > before, "many chat tabs: the window grows")
    check(f.scroll:GetHeight() >= 180, "and the list keeps its room")
    for n = 1, #f.panels do rows.check(f, n, check, names[n] .. " with many chat tabs") end
    for i = #w1.tabs, n0 + 1, -1 do w1.tabs[i] = nil end
    ns.Options.Open(1, 1)
    eq(f:GetHeight(), before, "and shrinks back")
    -- The picked page is kept; Open from a gear goes back to Chat tabs.
    bar.buttons[3].scripts.OnClick(bar.buttons[3])
    f:Hide()
    ns.Options.Open()
    eq(bar.selected, 3, "the picked page stays")
    ns.Options.Open(1, 1)
    eq(bar.selected, 1, "a tab's gear opens its page")
end

-- At login, only custom channels are joined by name (the game's community
-- and zone channels never are: "Invalid channel name").
do
    local joined = {}
    JoinPermanentChannel = function(name) joined[#joined + 1] = name end
    GetChannelName = function() return 0 end
    EnumerateServerChannels = function() return "General", "Trade", "LocalDefense", "LookingForGroup" end
    local p = Core.Active(ChinwagDB, ChinwagCharDB)
    local before = p.windows[1].tabs[1].channels
    p.autoJoin = true
    p.windows[1].tabs[1].channels = { myalts = "MyAlts", ["community:12345:1"] = "Community:12345:1",
        ["trade (services)"] = "Trade (Services)", general = "General", services = "Services" }
    eventFrame.scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD", true, false)
    eq(table.concat(joined, ","), "MyAlts", "login joins only the custom channel")
    p.windows[1].tabs[1].channels = before
    JoinPermanentChannel, GetChannelName, EnumerateServerChannels = nil, nil, nil
end

-- A name the server turns down ("Invalid channel name", CHAT_MSG_CHANNEL_NOTICE
-- INVALID_NAME) is remembered and never tried again. Joins go one at a time.
do
    local joined, timers, said = {}, {}, {}
    now = now + 10 -- well after the joins above
    local oldAfter, oldChat = C_Timer.After, DEFAULT_CHAT_FRAME
    C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
    local function runTimers()
        local list = timers
        timers = {}
        for _, fn in ipairs(list) do fn() end
    end
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
    local inChannel, works = {}, { Alpha = true, Gamma = true }
    JoinPermanentChannel = function(name)
        joined[#joined + 1] = name
        if works[name] then inChannel[name] = 9 end
    end
    GetChannelName = function(name) return inChannel[name] or 0 end
    EnumerateServerChannels = function() return "General", "Trade" end
    local p = Core.Active(ChinwagDB, ChinwagCharDB)
    local before = p.windows[1].tabs[1].channels
    p.autoJoin = true
    p.badChannels, p.channelStrikes = {}, {}
    p.windows[1].tabs[1].channels = { alpha = "Alpha", beta = "Beta", gamma = "Gamma", delta = "Delta",
        chromietime = "ChromieTime", ooc = "OOC", shadowlandsbetadiscussion = "ShadowlandsBetaDiscussion" }
    local function notice(kind, channelName, baseName)
        eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_CHANNEL_NOTICE", kind, "", "", channelName or "", "", "", 0, 0,
            baseName)
    end
    local function login()
        ns.ResetJoinSession()
        joined = {}
        eventFrame.scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD", true, false)
        runTimers() -- the 5 s login timer: the first join
    end
    ns.ResetJoinSession()
    -- Outside any join of ours: ignored.
    notice("INVALID_NAME")
    eq(next(p.channelStrikes), nil, "a notice with no join of ours pending is ignored")
    login()
    eq(table.concat(joined, ","), "Alpha", "one channel at a time, and never retail's server channels")
    -- Called again mid-chain (the login steps twice): the queue is swapped, no second chain.
    eventFrame.scripts.OnEvent(eventFrame, "PLAYER_ENTERING_WORLD", false, true)
    runTimers()
    eq(table.concat(joined, ","), "Alpha,Beta", "a second call doesn't start a second chain")
    eq(#timers, 1, "one timer running")
    -- Secret text, and a notice about another channel: left alone.
    notice(SECRET)
    notice("INVALID_NAME", "Other")
    eq(next(p.channelStrikes), nil, "secret text or another channel's name: nothing")
    notice("INVALID_NAME", SECRET, SECRET)
    eq(p.channelStrikes.beta, 1, "a nameless notice (unreadable names) right after a join: one strike")
    eq(p.badChannels.beta, nil, "but not turned down on one login")
    notice("INVALID_NAME")
    eq(p.channelStrikes.beta, 1, "one strike a session")
    eq(#said, 0, "nothing said yet")
    runTimers() -- Delta
    now = now + 2
    notice("INVALID_NAME")
    eq(p.channelStrikes.delta, nil, "a nameless notice after the short window is ignored")
    runTimers() -- Gamma: a late answer to Delta's join, after Gamma's started
    notice("INVALID_NAME")
    eq(p.badChannels.gamma, nil, "a stray nameless notice marks nothing on its own")
    runTimers()
    eq(#timers, 0, "the chain ends")
    eq(table.concat(joined, ","), "Alpha,Beta,Delta,Gamma", "every channel tried once")
    -- Next login: Beta's second strike turns it down; Gamma (in it now) loses its strike.
    now = now + 10
    login()
    eq(joined[1], "Beta", "next login: only the ones not joined")
    notice("INVALID_NAME")
    eq(p.badChannels.beta, true, "a second login's strike turns Beta down")
    eq(#said, 1, "one line in chat")
    check(said[1] and said[1]:find("Chinwag|r: The server won't let you join the channel \"Beta\"", 1, true) ~= nil,
        "naming the channel: " .. tostring(said[1]))
    check(said[1]:find("tick it again on a tab", 1, true) ~= nil, "and how to try again")
    notice("INVALID_NAME")
    eq(#said, 1, "a second notice says nothing more")
    -- A notice naming a channel we tried: that name, at once.
    runTimers() -- Delta
    notice("INVALID_NAME", "Delta")
    eq(p.badChannels.delta, true, "a notice naming the channel tried turns it down at once")
    eq(#said, 2, "with its own line")
    runTimers()
    eq(p.channelStrikes.gamma, nil, "in the channel: its strike goes")
    now = now + 10
    login()
    runTimers()
    eq(table.concat(joined, ","), "", "bad names and joined channels aren't tried")
    -- A secret channel id: left alone.
    inChannel = {}
    GetChannelName = function() return SECRET end
    login()
    eq(#joined, 0, "a secret channel id: no join")
    GetChannelName = function(name) return inChannel[name] or 0 end
    local wanted = Core.WantedChannels(p, { "General" })
    eq(wanted.beta, nil, "a turned-down name is no longer wanted")
    eq(wanted.alpha, "Alpha", "the others still are")
    -- Ticking the channel again on a tab tries it again; unticking doesn't.
    local tab = p.windows[1].tabs[1]
    local all = tab.allChannels
    tab.allChannels = false
    ns.Options.Open(1, 1)
    local o, shown, row = ns.Options.Frame(), {}, nil
    for _, r in ipairs(o.channelRows) do
        if r:IsShown() then
            shown[#shown + 1] = r.label:GetText()
            if r.label:GetText() == "Beta" then row = r end
        end
    end
    local listed = table.concat(shown, ",")
    check(listed:find("Beta", 1, true) and not listed:find("ChromieTime", 1, true) and not listed:find("OOC", 1, true)
        and not listed:find("Discussion", 1, true), "the tab's channels leave out retail's server channels: " .. listed)
    row.toggle()
    eq(tab.channels.beta, nil, "unticked")
    eq(p.badChannels.beta, true, "unticking keeps it turned down")
    row.toggle()
    eq(tab.channels.beta, "Beta", "ticked again")
    eq(p.badChannels.beta, nil, "ticking it again clears it")
    tab.allChannels = all
    p.windows[1].tabs[1].channels = before
    p.badChannels, p.channelStrikes = {}, {}
    ns.ResetJoinSession()
    C_Timer.After, DEFAULT_CHAT_FRAME = oldAfter, oldChat
    JoinPermanentChannel, GetChannelName, EnumerateServerChannels = nil, nil, nil
end

-- Slash command.
-- Another addon removing the whisper group from the main game window.
cf1:UnregisterEvent("CHAT_MSG_WHISPER")
cf1:RemoveMessageGroup("WHISPER")
eq(cf1.events.CHAT_MSG_WHISPER, true, "whispers re-registered on the main game window")

SlashCmdList.CHINWAG("off")
eq(ChinwagDB.enabled, false, "/chinwag off")
eq(cvars.whisperMode, "inline", "whisper setting unchanged until the reload")
eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Chinwag") -- as after /reload
eq(cvars.whisperMode, "popout_and_inline", "whisper setting given back once Chinwag is off")
SlashCmdList.CHINWAG("on")
eq(ChinwagDB.enabled, true, "/chinwag on")

io.write(("%d passed, %d failed\n"):format(passes, failures))
if failures > 0 then os.exit(1) end

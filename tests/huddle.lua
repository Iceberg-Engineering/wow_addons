-- Huddle tests with a mocked WoW API. Run from the repo root:
--   lua5.1 tests/huddle.lua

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

local W

local function mockObject()
    local o = { shown = false, text = "", scripts = {}, hooks = {}, events = {}, enabled = true, alpha = 1 }
    local methods = {
        Show = function(self)
            local was = self.shown
            self.shown = true
            if not was then
                if self.scripts.OnShow then self.scripts.OnShow(self) end
                for _, h in ipairs(self.hooks.OnShow or {}) do h(self) end
            end
        end,
        Hide = function(self)
            local was = self.shown
            self.shown = false
            if was then
                if self.scripts.OnHide then self.scripts.OnHide(self) end
                for _, h in ipairs(self.hooks.OnHide or {}) do h(self) end
            end
        end,
        SetShown = function(self, on) if on then self:Show() else self:Hide() end end,
        IsShown = function(self) return self.shown end,
        SetText = function(self, t) self.text = t end,
        GetText = function(self) return self.text end,
        GetStringWidth = function() return 40 end,
        GetWidth = function(self) return rawget(self, "width") or 80 end,
        SetWidth = function(self, w) self.width = w end,
        GetHeight = function(self) return rawget(self, "height") or 20 end,
        SetHeight = function(self, h) self.height = h end,
        GetFrameLevel = function() return 1 end,
        GetNumPoints = function(self) return rawget(self, "point") and 1 or 0 end,
        GetFont = function(self) return rawget(self, "font") or "font" end,
        SetFont = function(self, f) self.font = f end,
        HasFocus = function() return false end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        GetScript = function(self, name) return self.scripts[name] end,
        HookScript = function(self, name, fn)
            self.hooks[name] = self.hooks[name] or {}
            table.insert(self.hooks[name], fn)
        end,
        RegisterEvent = function(self, e) self.events[e] = true end,
        UnregisterEvent = function(self, e) self.events[e] = nil end,
        SetEnabled = function(self, on) self.enabled = on end,
        IsEnabled = function(self) return self.enabled end,
        SetAlpha = function(self, a) self.alpha = a end,
        SetPoint = function(self, ...) self.point = { ... } end,
        GetPoint = function(self) return unpack(rawget(self, "point") or { "CENTER", nil, "CENTER", 0, 0 }) end,
        SetAtlas = function(self, a) self.atlas = a end,
        SetMinMaxValues = function(self, lo, hi) self.min, self.max = lo, hi end,
        SetValue = function(self, v) self.value = v end,
    }
    return setmetatable(o, {
        __index = function(_, k)
            if methods[k] then return methods[k] end
            return function() return mockObject() end
        end,
    })
end

local frames = {}

local Core -- set once the addon is loaded
local function resetWorld()
    if Core then Core.ClearCache(); Core.Invalidate() end
    W = {
        results = {},       -- [id] = { info = {...}, players = { ... }, counts = {...} }
        order = {},         -- result ids in the order the game returns them
        locked = false,
        inGroup = false,
        leader = false,
        combat = false,
        searches = {},
        invites = {},
        requests = {},
        tells = {},
        printed = {},
        timers = {},
        hidPanels = 0,
        level = 30,
        cvars = {},
    }
end
resetWorld()

CreateFrame = function()
    local f = mockObject()
    frames[#frames + 1] = f
    return f
end
UIParent = mockObject()
UISpecialFrames = {}
GameTooltip = mockObject()
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
GetLocale = GetLocale or function() return "enUS" end
local loggedIn = false -- set by a delivered PLAYER_LOGIN
IsLoggedIn = function() return loggedIn end
geterrorhandler = geterrorhandler or function() return function(e) error(e, 0) end end
SlashCmdList = {}
RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
LOCALIZED_CLASS_NAMES_MALE = { PRIEST = "Priest", WARRIOR = "Warrior", MAGE = "Mage", HUNTER = "Hunter" }
GROUP_FINDER_GENERAL_PLAYSTYLE2 = "Relaxed"

function print(msg) W.printed[#W.printed + 1] = msg end
-- Opaque secrets, as in the Fettle suites: maths, comparison, concatenation
-- and indexing on one error like the client.
local Secret = dofile("tests/lib/secret.lua")
issecretvalue = Secret.is
local SECRET = Secret.new("secret")
function InCombatLockdown() return W.combat end
function IsInGroup() return W.inGroup end
function UnitIsGroupLeader() return W.leader end
function UnitIsGroupAssistant() return false end
function UnitLevel() return W.level end
function GetCVarBool(name) return W.cvars[name] == "1" end
function SetCVar(name, v) W.cvars[name] = tostring(v) end
function HideUIPanel(f) W.hidPanels = W.hidPanels + 1; f:Hide() end

C_Timer = {
    After = function(_, fn) W.timers[#W.timers + 1] = fn end,
    NewTicker = function(_, fn)
        local t = { fn = fn, Cancel = function(self) self.cancelled = true end }
        W.tickers = W.tickers or {}
        W.tickers[#W.tickers + 1] = t
        return t
    end,
}

function GetTime() return W.clock or 1000 end
local function runTimers()
    local t = W.timers
    W.timers = {}
    for _, fn in ipairs(t) do fn() end
end

C_ChatInfo = { InChatMessagingLockdown = function() return W.locked end }
C_PartyInfo = {
    InviteUnit = function(name) W.invites[#W.invites + 1] = name end,
    RequestInviteFromUnit = function(name) W.requests[#W.requests + 1] = name end,
}
ChatFrameUtil = { SendTell = function(name) W.tells[#W.tells + 1] = name end }

local ACTIVITIES = {
    [10] = { fullName = "The Deadmines", shortName = "Deadmines", categoryID = 2, orderIndex = 2, maxNumPlayers = 5 },
    [11] = { fullName = "The Drowned City", shortName = "", categoryID = 2, orderIndex = 1, maxNumPlayers = 5 },
    [12] = { fullName = "Wailing Caverns", shortName = "WC", categoryID = 2, orderIndex = 3, maxNumPlayers = 5 },
    [20] = { fullName = "Molten Core", shortName = "MC", categoryID = 114, orderIndex = 1, maxNumPlayers = 40 },
}

-- Like the client (SecretInChatMessagingLockdown): while chat messaging is
-- locked down, every plain field of a search result comes back secret.
local function lockdown(t)
    if not W.locked or type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do
        if type(v) == "table" then out[k] = lockdown(v) else out[k] = Secret.new(v) end
    end
    return out
end

C_LFGList = {
    GetAvailableCategories = function() return { 114, 2 } end,
    GetLfgCategoryInfo = function(id) return { name = id == 2 and "Dungeons" or "Raids" } end,
    GetAvailableActivities = function(cat)
        local out = {}
        for id, a in pairs(ACTIVITIES) do
            if a.categoryID == cat then out[#out + 1] = id end
        end
        table.sort(out)
        return out
    end,
    GetActivityInfoTable = function(id) return ACTIVITIES[id] end,
    Search = function(cat, filter, pref, lang, cross, adv, ids)
        W.searches[#W.searches + 1] = { cat = cat, ids = ids }
    end,
    GetFilteredSearchResults = function()
        return #W.order, W.order
    end,
    GetSearchResultInfo = function(id)
        W.reads = (W.reads or 0) + 1
        return lockdown(W.results[id] and W.results[id].info)
    end,
    GetSearchResultPlayerInfo = function(id, i) return lockdown(W.results[id] and W.results[id].players[i]) end,
    GetSearchResultLeaderInfo = function(id)
        local r = W.results[id]
        if not r then return nil end
        for _, p in ipairs(r.players) do
            if p.isLeader then return lockdown(p) end
        end
    end,
    GetSearchResultMemberCounts = function(id) return W.results[id] and W.results[id].counts end,
}

-- A solo player listing.
local function addPlayer(id, o)
    W.results[id] = {
        info = {
            searchResultID = id, leaderName = o.name, numMembers = 1, activityIDs = o.activities or { 11 },
            generalPlaystyle = o.mood or 2, comment = o.comment or "", age = o.age or 60,
            isDelisted = o.delisted or false, hasSelf = o.self or false, newPlayerFriendly = false,
        },
        players = { {
            name = o.name, level = o.level or 36, classFilename = o.class or "WARRIOR", isLeader = true,
            lfgRoles = { tank = o.tank or false, healer = o.healer or false, dps = o.dps ~= false },
            assignedRole = "DAMAGER",
        } },
        counts = { TANK = 0, HEALER = 0, DAMAGER = 1, NOROLE = 0, TANK_REMAINING = 1, HEALER_REMAINING = 1, DAMAGER_REMAINING = 2 },
    }
    W.order[#W.order + 1] = id
end

-- A group listing; members = { {name, level, class, role}, ... }, the first leads.
local function addGroup(id, o)
    local players = {}
    for i, m in ipairs(o.members) do
        players[i] = { name = m[1], level = m[2], classFilename = m[3], assignedRole = m[4], isLeader = i == 1,
            lfgRoles = { tank = false, healer = false, dps = true } }
    end
    W.results[id] = {
        info = {
            searchResultID = id, leaderName = o.members[1][1], numMembers = #o.members, activityIDs = o.activities or { 10 },
            generalPlaystyle = o.mood, comment = o.comment or "", age = o.age or 120, isDelisted = false, hasSelf = false,
        },
        players = players,
        counts = o.counts,
    }
    W.order[#W.order + 1] = id
end

---------------------------------------------------------------------------
-- Load the addon
---------------------------------------------------------------------------

local ns = {}
-- The standalone build's load order (Huddle/Huddle.toc).
for _, file in ipairs({ "Fettle/Kit.lua", "Standalone/Host.lua", "Fettle_LFG/Defaults.lua", "Huddle/Setup.lua", "Fettle_LFG/UI.lua",
    "Fettle_LFG/Core.lua", "Fettle_LFG/Huddle.lua", "Fettle_LFG/Browser.lua", "Fettle_LFG/Listing.lua" }) do
    local chunk = assert(loadfile(file))
    chunk("Huddle", ns)
end
Core = ns.Core
local events = ns.events
events.scripts.OnEvent(events, "ADDON_LOADED", "Huddle")

-- Like the client: an event goes to every frame registered for it,
-- including the shared host's (OnReady callbacks, the combat queue).
local function deliver(event, ...)
    if event == "PLAYER_LOGIN" then loggedIn = true end
    for _, f in ipairs(frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

local function baseFilters()
    return ns.DefaultFilters()
end

---------------------------------------------------------------------------
-- Reading results
---------------------------------------------------------------------------

do
    resetWorld()
    addPlayer(1, { name = "Kelword", level = 36, class = "PRIEST", healer = true, dps = true, mood = 2, comment = "need DC" })
    local r = Core.ReadResult(1)
    eq(r.name, "Kelword", "solo name")
    eq(r.level, 36, "solo level")
    eq(r.class, "PRIEST", "solo class")
    eq(r.solo, true, "solo flag")
    eq(r.roles.healer, true, "solo healer role")
    eq(r.roles.tank, false, "solo no tank role")
    eq(r.activity, "The Drowned City", "falls back to the full name when there's no short name")
    eq(Core.MoodName(r.mood), "Relaxed", "mood from the game's string")
    eq(Core.MoodName(4), "Carry Offered", "mood fallback text")
    eq(Core.MoodName(0), nil, "no mood")
    eq(r.max, 5, "dungeon size")

    addGroup(2, { members = { { "Lead", 40, "WARRIOR", "TANK" }, { "Zap", 38, "MAGE", "DAMAGER" } }, mood = 3,
        counts = { TANK = 1, HEALER = 0, DAMAGER = 1, NOROLE = 0, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 2 } })
    local g = Core.ReadResult(2)
    eq(g.solo, false, "group flag")
    eq(g.size, 2, "group size")
    eq(g.level, 40, "group level is the leader's")
    eq(g.roles.tank, false, "group has its tank")
    eq(g.roles.healer, true, "group needs a healer")
    check(g.classes.MAGE and g.classes.WARRIOR, "group classes from every member")
    eq(#Core.Members(2, 2), 2, "members for the tooltip")

    -- Secrets and lockdown.
    W.results[1].info.leaderName = SECRET
    eq(Core.ReadResult(1), nil, "secret leader name: row skipped")
    W.results[1].info.leaderName = "Kelword"
    W.results[1].players[1].level = SECRET
    local s = Core.ReadResult(1)
    eq(s.level, nil, "secret level is left out")
    W.locked = true
    local rows, why = Core.Collect()
    eq(rows, nil, "nothing read during chat lockdown")
    eq(why, "locked", "and says why")
    eq(#Core.Members(2, 2), 0, "no members read during lockdown")
    W.locked = SECRET
    eq(Core.Locked(), true, "a secret lockdown answer counts as locked")
    W.locked = false
    eq(Core.ReadResult(99), nil, "unknown result")
    eq(#Core.Collect(), 2, "collects every readable result")
end

---------------------------------------------------------------------------
-- Filters
---------------------------------------------------------------------------

do
    resetWorld()
    addPlayer(1, { name = "Tanky", level = 30, class = "WARRIOR", tank = true, dps = false, mood = 1 })
    addPlayer(2, { name = "Healy", level = 40, class = "PRIEST", healer = true, dps = false, mood = 2, comment = "LF Deadmines" })
    addPlayer(3, { name = "Gone", level = 35, delisted = true })
    addPlayer(4, { name = "Me", level = 10, self = true, mood = 4 })
    addGroup(5, { members = { { "Lead", 33, "MAGE", "DAMAGER" } , { "B", 33, "MAGE", "DAMAGER" } }, activities = { 12 }, mood = 2,
        counts = { TANK_REMAINING = 1, HEALER_REMAINING = 0, DAMAGER_REMAINING = 1 } })
    local rows = Core.Collect()
    local function names(f)
        local out = {}
        for _, r in ipairs(Core.Sort(Core.Filter(rows, f), "name", false)) do out[#out + 1] = r.name end
        return table.concat(out, ",")
    end
    local f = baseFilters()
    eq(names(f), "Me,Healy,Lead,Tanky", "default hides delisted, shows own listing first")
    f.hideDelisted = false
    eq(names(f), "Me,Healy,Lead,Tanky,Gone", "delisted shown last when not hidden")
    f = baseFilters()
    f.show = "players"
    eq(names(f), "Me,Healy,Tanky", "players only")
    f.show = "groups"
    eq(names(f), "Me,Lead", "groups only")
    f = baseFilters()
    f.minLevel, f.maxLevel = 31, 39
    eq(names(f), "Me,Lead", "level range (own listing always shows)")
    f = baseFilters()
    f.roles = { tank = true }
    eq(names(f), "Me,Lead,Tanky", "tank: players who tank and groups needing one")
    f.roles = { healer = true, tank = true }
    eq(names(f), "Me,Healy,Lead,Tanky", "roles are any-of")
    f = baseFilters()
    f.moods = { [2] = true }
    eq(names(f), "Me,Healy,Lead", "mood")
    f = baseFilters()
    f.classes = { MAGE = true }
    eq(names(f), "Me,Lead", "class matches any group member")
    f = baseFilters()
    f.activities = { [12] = true }
    eq(names(f), "Me,Lead", "dungeon")
    f = baseFilters()
    f.text = "  deadmines "
    eq(names(f), "Me,Healy", "text matches the note")
    f.text = "wailing"
    eq(names(f), "Me,Lead", "text matches the full dungeon name")
    f.text = "TANK"
    eq(names(f), "Me,Tanky", "text matches names, any case")
end

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------

do
    resetWorld()
    addPlayer(1, { name = "bob", level = 30, age = 300, mood = 3, class = "WARRIOR" })
    addPlayer(2, { name = "Al", level = 40, age = 30, healer = true, dps = false, class = "PRIEST", mood = 0 })
    addPlayer(3, { name = "Cy", level = 35, age = 100, tank = true, mood = 1, class = "MAGE" })
    W.results[1].players[1].level = SECRET -- unknown level sorts last
    local rows = Core.Collect()
    local function order(key, desc)
        local out = {}
        for _, r in ipairs(Core.Sort(rows, key, desc)) do out[#out + 1] = r.name end
        return table.concat(out, ",")
    end
    eq(order("level", false), "Cy,Al,bob", "level up, unknown last")
    eq(order("level", true), "Al,Cy,bob", "level down, unknown still last")
    eq(order("name", false), "Al,bob,Cy", "name ignores case")
    eq(order("name", true), "Cy,bob,Al", "name descending")
    eq(order("age", false), "Al,Cy,bob", "newest first")
    eq(order("role", false), "Cy,Al,bob", "tanks, then healers, then damage")
    eq(order("mood", false), "Cy,bob,Al", "mood, none last")
    eq(order("class", false), "Cy,Al,bob", "class name")
    eq(order("nonsense", false), "Al,Cy,bob", "unknown key sorts by age")
end

---------------------------------------------------------------------------
-- Searching and actions
---------------------------------------------------------------------------

do
    resetWorld()
    eq(Core.DefaultCategory(), 2, "Dungeons is the default category")
    local acts = Core.Activities(2)
    eq(table.concat(acts, ","), "11,10,12", "activities in the game's order")
    check(Core.Search(2, {}), "search runs")
    eq(table.concat(W.searches[1].ids, ","), "11,10,12", "no pick searches every dungeon")
    Core.Search(2, { [12] = true, [20] = true })
    eq(table.concat(W.searches[2].ids, ","), "12", "only picked dungeons of this category")
    local ok, why = Core.Search(nil, {})
    eq(ok, false, "no category, no search")
    check(why ~= nil, "and says why")
    W.locked = true
    eq(Core.Search(2, {}), false, "no search during lockdown")
    eq(#W.searches, 2, "lockdown sent nothing")
    W.locked = false

    -- LFGUtil's level-filtered list wins when the game's panel is loaded.
    LFGUtil_GetFilteredActivities = function() return { 12 } end
    Core.ClearCache()
    eq(table.concat(Core.Activities(2), ","), "12", "uses the game's level filter")
    LFGUtil_GetFilteredActivities = function() error("boom") end
    Core.ClearCache()
    eq(#Core.Activities(2), 3, "falls back if it errors")
    LFGUtil_GetFilteredActivities = nil
    Core.ClearCache()

    -- Without the game's panel loaded, Huddle applies the level rule itself.
    ACTIVITIES[12].minLevelSuggestion = 40
    eq(table.concat(Core.Activities(2), ","), "11,10", "too-high dungeon hidden at level 30")
    W.cvars.disableSuggestedLevelActivityFilter = "1"
    Core.ClearCache()
    eq(#Core.Activities(2), 3, "every level when the setting says so")
    W.cvars.disableSuggestedLevelActivityFilter = nil
    Core.ClearCache()

    -- A picked dungeon that drops out of the list is forgotten.
    local picks = { [12] = true, [10] = true }
    Core.PrunePicks(picks, 2)
    check(picks[10] and not picks[12], "unavailable pick pruned")
    ACTIVITIES[12].minLevelSuggestion = nil
    Core.ClearCache()

    addPlayer(1, { name = "Solo" })
    addGroup(2, { members = { { "Lead", 40, "WARRIOR", "TANK" }, { "Zap", 38, "MAGE", "DAMAGER" } },
        counts = { TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 2 } })
    addPlayer(3, { name = "Me", self = true })
    local solo, group, me = Core.ReadResult(1), Core.ReadResult(2), Core.ReadResult(3)
    eq(Core.CanInvite(solo), true, "can invite a solo player")
    eq(Core.CanInvite(group), false, "can't invite a group")
    eq(Core.CanInvite(me), false, "can't invite yourself")
    eq(Core.CanInvite(nil), false, "nothing selected")
    W.inGroup = true
    eq(Core.CanInvite(solo), false, "can't invite unless leading")
    W.leader = true
    eq(Core.CanInvite(solo), true, "leader can invite")
    eq(Core.CanAskToJoin(group), false, "no asking to join while in a group")
    W.inGroup, W.leader = false, false
    eq(Core.CanAskToJoin(group), true, "ask a group to join")
    eq(Core.CanAskToJoin(solo), false, "not a solo player")
    Core.Invite(solo)
    eq(W.invites[1], "Solo", "invite sent")
    Core.AskToJoin(group)
    eq(W.requests[1], "Lead", "request sent to the leader")
    Core.Whisper(group)
    eq(W.tells[1], "Lead", "whisper opens a tell to the leader")
    eq(Core.Whisper(me), false, "no whisper to yourself")

    eq(Core.FormatAge(20), "<1m", "age seconds")
    eq(Core.FormatAge(600), "10m", "age minutes")
    eq(Core.FormatAge(3900), "1h 05m", "age hours")
    eq(Core.FormatAge(nil), "", "no age")
end

---------------------------------------------------------------------------
-- Settings and /huddle
---------------------------------------------------------------------------

do
    -- Broken saved values are repaired.
    HuddleDB = { mode = "weird", sortKey = "nope", categoryID = "x", point = { "CENTER" },
        filters = { minLevel = "abc", show = 7, text = 5, roles = "tank" } }
    local saved = HuddleDB
    ns.GetDB = nil
    -- reload Huddle.lua's settings by rerunning the file
    assert(loadfile("Fettle_LFG/Huddle.lua"))("Huddle", ns)
    local db = ns.GetDB()
    eq(db, saved, "keeps the saved table")
    eq(db.mode, "replace", "bad mode repaired")
    eq(db.sortKey, "age", "bad sort key repaired")
    eq(db.categoryID, nil, "bad category dropped")
    eq(db.point, nil, "bad position dropped")
    eq(db.filters.minLevel, nil, "bad level dropped")
    eq(db.filters.show, "all", "bad show repaired")
    eq(db.filters.text, "", "bad text repaired")
    eq(type(db.filters.roles), "table", "bad roles repaired")
    events = ns.events
    events.scripts.OnEvent(events, "ADDON_LOADED", "Huddle")
    eq(db.mode, "replace", "replaces the panel by default")
    eq(db.sortKey, "age", "sorted by listing age by default")
    eq(db.filters.hideDelisted, true, "delisted hidden by default")
    SlashCmdList.HUDDLE("mode beside")
    eq(db.mode, "beside", "/huddle mode beside")
    SlashCmdList.HUDDLE("mode bogus")
    eq(db.mode, "beside", "unknown mode ignored")
    SlashCmdList.HUDDLE("mode replace")
    db.filters.roles.tank = true
    SlashCmdList.HUDDLE("clear")
    eq(ns.GetDB().filters.roles.tank, nil, "/huddle clear resets filters")
    local n = #W.printed
    SlashCmdList.HUDDLE("help")
    check(#W.printed > n + 3, "/huddle help lists commands")
    SlashCmdList.HUDDLE("whatever")
    check(W.printed[#W.printed]:find("Unknown"), "unknown command")
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

do
    resetWorld()
    addPlayer(1, { name = "Tanky", level = 30, class = "WARRIOR", tank = true, dps = false })
    addPlayer(2, { name = "Healy", level = 40, class = "PRIEST", healer = true, dps = false })
    addGroup(3, { members = { { "Lead", 33, "MAGE", "DAMAGER" }, { "B", 33, "MAGE", "DAMAGER" } },
        counts = { TANK_REMAINING = 1, HEALER_REMAINING = 0, DAMAGER_REMAINING = 1 } })
    SlashCmdList.HUDDLE("")
    local B = ns.Browser
    eq(B.IsShown(), true, "/huddle opens the window")
    local f = B.GetFrame()
    eq(#B.GetShown(), 3, "all three listed")
    eq(f.count:GetText(), "3 shown", "count text")
    eq(f.invite.enabled, false, "invite disabled with nothing selected")
    eq(f.whisper.enabled, false, "whisper disabled with nothing selected")
    eq(rawget(f.invite, "tip"), "Pick someone in the list first.", "greyed-out invite says why")
    eq(rawget(f.whisper, "tip"), "Pick someone in the list first.", "greyed-out whisper says why")

    -- Sort by clicking the Level header twice.
    local levelHeader
    for _, h in ipairs(f.headers) do if h.key == "level" then levelHeader = h end end
    levelHeader.scripts.OnClick(levelHeader)
    eq(B.GetShown()[1].name, "Healy", "level header sorts highest first")
    levelHeader.scripts.OnClick(levelHeader)
    eq(B.GetShown()[1].name, "Tanky", "click again: lowest first")
    eq(ns.GetDB().sortKey, "level", "sort saved")

    -- Pick a row and invite.
    local row1 = nil
    -- rows are children created in order; find the one showing Tanky
    for _, fr in ipairs(frames) do
        if rawget(fr, "row") and fr.row.name == "Tanky" then row1 = fr end
    end
    check(row1 ~= nil, "a row shows Tanky")
    row1.scripts.OnClick(row1, "LeftButton")
    eq(f.invite.enabled, true, "invite enabled for a solo player")
    eq(rawget(f.invite, "tip"), nil, "and has no reason to show")
    f.invite.scripts.OnClick(f.invite)
    eq(W.invites[1], "Tanky", "Group Invite invites the selected player")
    f.whisper.scripts.OnClick(f.whisper)
    eq(W.tells[1], "Tanky", "Send Message whispers them")
    row1.scripts.OnDoubleClick(row1)
    eq(W.tells[2], "Tanky", "double-click whispers")

    -- Groups: the invite button asks to join.
    local grow
    for _, fr in ipairs(frames) do
        if rawget(fr, "row") and fr.row.name == "Lead" then grow = fr end
    end
    grow.scripts.OnClick(grow, "LeftButton")
    eq(f.invite.label:GetText(), "Ask to join", "button says Ask to join for a group")
    f.invite.scripts.OnClick(f.invite)
    eq(W.requests[1], "Lead", "asks the group's leader")

    -- Each greyed-out reason matches the rule it explains.
    local cases = {
        { solo = true, name = "A" }, { solo = true, name = "A", self = true },
        { solo = true, name = "A", delisted = true }, { solo = false, name = "B" },
        { solo = false, name = "B", delisted = true }, { solo = true },
    }
    for _, grouped in ipairs({ false, true }) do
        W.inGroup, W.leader = grouped, false
        for i, r in ipairs(cases) do
            eq(Core.WhyNot("invite", r) == nil, Core.CanInvite(r), "invite reason agrees, case " .. i)
            eq(Core.WhyNot("join", r) == nil, Core.CanAskToJoin(r), "join reason agrees, case " .. i)
            eq(Core.WhyNot("whisper", r) == nil, Core.CanWhisper(r), "whisper reason agrees, case " .. i)
        end
    end
    W.inGroup, W.leader = false, false

    -- Role chip filters.
    local tankChip
    for _, c in ipairs(f.chips) do if c.label:GetText() == "Tank" then tankChip = c end end
    tankChip.scripts.OnClick(tankChip)
    eq(#B.GetShown(), 2, "tank chip: Tanky and the group that needs a tank")
    eq(ns.GetDB().filters.roles.tank, true, "role filter saved")
    tankChip.scripts.OnClick(tankChip)
    eq(#B.GetShown(), 3, "tank chip off again")

    -- Level boxes.
    f.minLevel.text = "35"
    f.minLevel.scripts.OnTextChanged(f.minLevel, true)
    eq(#B.GetShown(), 1, "min level 35 leaves Healy")
    check(f.count:GetText():find("2 hidden by filters"), "count says how many are hidden")
    f.minLevel.text = ""
    f.minLevel.scripts.OnTextChanged(f.minLevel, true)
    eq(#B.GetShown(), 3, "cleared")

    -- Search button.
    f.searchButton.scripts.OnClick(f.searchButton)
    eq(#W.searches, 1, "Search button searches")
    eq(W.searches[1].cat, 2, "in Dungeons")
    eq(f.searchButton.enabled, false, "disabled while searching")
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    runTimers()
    eq(f.searchButton.enabled, true, "enabled once results arrive")

    -- PERF-01: results are read once; scrolling, selecting and the clock
    -- repaint from the cache. A result update re-reads only that result.
    B.Render()
    W.reads = 0
    B.Render()
    eq(W.reads, 0, "a second render reads nothing")
    local body
    for _, fr in ipairs(frames) do if fr.scripts.OnMouseWheel then body = fr end end
    body.scripts.OnMouseWheel(body, -1)
    row1.scripts.OnClick(row1, "LeftButton")
    eq(W.reads, 0, "scrolling and selecting read nothing")
    W.results[1].info.comment = "changed"
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
    runTimers()
    eq(W.reads, 1, "an updated result is read again on its own")
    eq(B.GetShown()[1] ~= nil, true, "list still there")
    W.reads = 0
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULTS_RECEIVED")
    runTimers()
    eq(W.reads, 3, "new results: every result read again")
    -- The "Listed" clock: a 15 s ticker while open, no per-frame OnUpdate.
    check(f.scripts.OnUpdate == nil, "no OnUpdate on the window")
    check(W.tickers and #W.tickers >= 1 and not W.tickers[#W.tickers].cancelled, "ticker runs while open")
    W.results[2].info.age = 60
    Core.Invalidate()
    B.Render()
    W.clock = (W.clock or 1000) + 120
    local healyRow
    for _, fr in ipairs(frames) do if rawget(fr, "row") and fr.row.name == "Healy" then healyRow = fr end end
    W.tickers[#W.tickers].fn()
    eq(healyRow.age.text, Core.FormatAge(180), "age counts on from when it was read")
    -- A lockdown that starts and ends with no event is noticed by the tick.
    W.locked = true
    W.tickers[#W.tickers].fn()
    eq(#B.GetShown(), 0, "lockdown noticed by the clock tick")
    W.locked = false
    W.tickers[#W.tickers].fn()
    eq(#B.GetShown() > 0, true, "and its end")
    -- Ages read at different times still compare: one result updates later.
    W.results[1].info.age, W.results[2].info.age = 100, 100
    Core.Invalidate()
    B.Render()
    W.clock = W.clock + 600
    W.results[1].info.age = 700 -- the same listing, read 10 minutes on
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
    runTimers()
    local rowsNow = Core.Collect()
    local byId = {}
    for _, r in ipairs(rowsNow) do byId[r.id] = r end
    eq(Core.Age(byId[1]), Core.Age(byId[2]), "same listing time after a single update")
    -- A secret result ID from an event drops the cache instead of erroring.
    local okSecret = pcall(Core.Invalidate, SECRET)
    eq(okSecret, true, "secret result id handled")
    -- UX-09: names and the search box use the game's font (every script).
    eq(healyRow.name.font, STANDARD_TEXT_FONT, "player names in the game's font")
    eq(f.search.font, STANDARD_TEXT_FONT, "search box in the game's font")

    -- During lockdown every search-result field is secret (opaque here, as
    -- in the client): reading a result directly must not error.
    W.locked = true
    local okRead, row = pcall(Core.ReadResult, 1)
    check(okRead, "reading a result during lockdown doesn't error: " .. tostring(row))
    eq(row, nil, "and gives no row")
    -- Collecting during lockdown reads nothing at all.
    local readsBefore = W.reads
    local okCollect = pcall(Core.Collect)
    check(okCollect and W.reads == readsBefore, "collecting during lockdown reads no result")
    W.locked = false

    -- Lockdown empties the list and says why.
    W.locked = true
    B.Render()
    eq(#B.GetShown(), 0, "nothing shown during lockdown")
    check(f.empty:GetText():find("boss fights"), "says why")
    W.locked = false
    B.Render()
    B.Hide()
    eq(B.IsShown(), false, "closes")
    check(W.tickers[#W.tickers].cancelled, "ticker stops when closed")
    W.reads = 0
    events.scripts.OnEvent(events, "LFG_LIST_SEARCH_RESULT_UPDATED", 1)
    runTimers()
    eq(W.reads, 0, "nothing read while the window is closed")
end

---------------------------------------------------------------------------
-- Menus and tooltips (Q14): a MenuUtil that records entries so tests can
-- click them, and a GameTooltip that records its lines.
---------------------------------------------------------------------------

local lastMenu
local function recordingMenu()
    MenuUtil = { CreateContextMenu = function(owner, build)
        local entries = {}
        local root = {}
        local function add(kind, label, a, b)
            local e = { kind = kind, label = label, enabled = true }
            if kind == "button" then e.click = a end
            if kind == "checkbox" or kind == "radio" then e.isOn, e.click = a, b end
            function e.SetEnabled(self, on) self.enabled = on end
            entries[#entries + 1] = e
            return e
        end
        function root.CreateTitle(_, label) return add("title", label) end
        function root.CreateButton(_, label, fn) return add("button", label, fn) end
        function root.CreateCheckbox(_, label, isOn, fn) return add("checkbox", label, isOn, fn) end
        function root.CreateRadio(_, label, isOn, fn) return add("radio", label, isOn, fn) end
        function root.CreateDivider() return add("divider") end
        build(owner, root)
        lastMenu = entries
    end }
end
-- An entry by its text (colour codes ignored).
local function entry(label)
    for _, e in ipairs(lastMenu or {}) do
        local plain = e.label and e.label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        if plain == label then return e end
    end
end

do
    resetWorld()
    recordingMenu()
    addPlayer(1, { name = "Tanky", level = 30, class = "WARRIOR", tank = true, dps = false, activities = { 10 } })
    addGroup(3, { members = { { "Lead", 33, "MAGE", "DAMAGER" }, { "Zap", 34, "PRIEST", "HEALER" } }, mood = 3,
        comment = "chill run", counts = { TANK_REMAINING = 1, HEALER_REMAINING = 0, DAMAGER_REMAINING = 1 } })
    SlashCmdList.HUDDLE("")
    local B = ns.Browser
    local f = B.GetFrame()

    -- Category menu: one radio per category; picking one saves it.
    f.category.scripts.OnClick(f.category)
    check(entry("Dungeons") and entry("Raids"), "category menu lists the categories")
    eq(entry("Dungeons").kind, "radio", "as radio choices")
    eq(entry("Dungeons").isOn(), true, "Dungeons is the current one")
    -- A Raids pick, so only the category switch (not the pruning) clears it.
    ns.GetDB().filters.activities = { [20] = true }
    local searchesBefore = #W.searches
    entry("Raids").click()
    eq(ns.GetDB().categoryID, 114, "picking Raids saves it")
    eq(next(ns.GetDB().filters.activities), nil, "and clears the dungeon picks")
    check(#W.searches > searchesBefore, "and searches the new category")
    f.category.scripts.OnClick(f.category)
    entry("Dungeons").click()
    eq(ns.GetDB().categoryID, 2, "and back to Dungeons")

    -- Activity menu: Any, then a checkbox per dungeon.
    f.activity.scripts.OnClick(f.activity)
    eq(lastMenu[1].label, "Any", "activity menu starts with Any")
    local dm = entry("Deadmines") or entry("The Deadmines")
    check(dm and dm.kind == "checkbox", "a checkbox per dungeon")
    dm.click()
    eq(ns.GetDB().filters.activities[10], true, "ticking a dungeon filters by it")
    check(dm.isOn(), "and shows it ticked")
    dm.click()
    eq(ns.GetDB().filters.activities[10], nil, "ticking it again unpicks it")
    dm.click()
    f.activity.scripts.OnClick(f.activity)
    entry("Any").click()
    eq(next(ns.GetDB().filters.activities), nil, "Any clears the dungeon picks")

    -- Class menu.
    f.classes.scripts.OnClick(f.classes)
    local mage = entry("Mage")
    check(mage and mage.kind == "checkbox", "class menu has a checkbox per class")
    mage.click()
    eq(ns.GetDB().filters.classes.MAGE, true, "ticking a class filters by it")
    mage.click()
    eq(ns.GetDB().filters.classes.MAGE, nil, "ticking it again unpicks it")
    mage.click()
    f.classes.scripts.OnClick(f.classes)
    entry("Any class").click()
    eq(next(ns.GetDB().filters.classes), nil, "Any class clears it")

    -- Options menu: the panel mode radios and the buttons.
    local gear
    for _, fr in ipairs(frames) do
        if rawget(fr, "label") and fr.label.text == "Options" and fr.scripts.OnClick then gear = fr end
    end
    check(gear ~= nil, "found the Options button")
    gear.scripts.OnClick(gear)
    eq(lastMenu[1].kind, "title", "options menu opens with a title")
    local radios = {}
    for _, e in ipairs(lastMenu) do if e.kind == "radio" then radios[#radios + 1] = e end end
    check(#radios >= 2, "panel modes offered")
    local before = ns.GetDB().mode
    local other
    for _, r in ipairs(radios) do if not r.isOn() then other = r end end
    other.click()
    check(ns.GetDB().mode ~= before, "picking a mode saves it")
    gear.scripts.OnClick(gear)
    check(entry("Clear all filters") and entry("Open the game's panel"), "options buttons offered")
    local everyLevel = entry("Show dungeons for every level")
    local cvarBefore = GetCVarBool("disableSuggestedLevelActivityFilter")
    everyLevel.click()
    eq(GetCVarBool("disableSuggestedLevelActivityFilter"), not cvarBefore, "the every-level switch flips the game's setting")
    check(everyLevel.isOn() == not cvarBefore, "and shows it")
    local printedBefore = #W.printed
    entry("Open the game's panel").click()
    check(#W.printed > printedBefore and W.printed[#W.printed]:find("isn't loaded", 1, true), "Open the game's panel tries to open it")
    ns.GetDB().filters.roles.tank = true
    entry("Clear all filters").click()
    check(not ns.GetDB().filters.roles.tank, "Clear all filters clears them")

    -- Row menu: right-click a solo player, then a group.
    local tankRow, groupRow
    for _, fr in ipairs(frames) do
        if rawget(fr, "row") and fr.row.name == "Tanky" then tankRow = fr end
        if rawget(fr, "row") and fr.row.name == "Lead" then groupRow = fr end
    end
    tankRow.scripts.OnClick(tankRow, "RightButton")
    eq(lastMenu[1].label, "Tanky", "row menu titled with the name")
    check(entry("Send Message") and entry("Group Invite"), "solo row: message and invite")
    entry("Group Invite").click()
    eq(W.invites[#W.invites], "Tanky", "Group Invite from the menu invites")
    entry("Send Message").click()
    eq(W.tells[#W.tells], "Tanky", "Send Message from the menu whispers")
    local realCanWhisper = ns.Core.CanWhisper
    ns.Core.CanWhisper = function() return false end
    tankRow.scripts.OnClick(tankRow, "RightButton")
    eq(entry("Send Message").enabled, false, "Send Message greyed out when you can't whisper them")
    ns.Core.CanWhisper = realCanWhisper
    tankRow.scripts.OnClick(tankRow, "RightButton")
    eq(entry("Group Invite").enabled, true, "invite offered when you can invite")
    -- In a group you don't lead: invite greyed out.
    W.inGroup, W.leader = true, false
    tankRow.scripts.OnClick(tankRow, "RightButton")
    eq(entry("Group Invite").enabled, false, "invite greyed out when you can't invite")
    W.inGroup = false
    groupRow.scripts.OnClick(groupRow, "RightButton")
    check(entry("Ask to join") and not entry("Group Invite"), "group row: ask to join")
    eq(entry("Ask to join").enabled, true, "ask to join offered when not in a group")
    W.inGroup = true
    groupRow.scripts.OnClick(groupRow, "RightButton")
    eq(entry("Ask to join").enabled, false, "ask to join greyed out while in a group")
    W.inGroup = false
    groupRow.scripts.OnClick(groupRow, "RightButton")
    entry("Ask to join").click()
    eq(W.requests[#W.requests], "Lead", "asks the leader")

    -- Tooltip: hovering a group row lists what it is and who is in it.
    local lines, shown = {}, false
    local saved = { GameTooltip.AddLine, GameTooltip.AddDoubleLine, GameTooltip.SetOwner, GameTooltip.Show }
    GameTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
    GameTooltip.AddDoubleLine = function(_, l, r) lines[#lines + 1] = l .. " | " .. r end
    GameTooltip.SetOwner = function() end
    GameTooltip.Show = function() shown = true end
    groupRow.scripts.OnEnter(groupRow)
    local all = table.concat(lines, "\n")
    check(all:find("Lead | Level 33", 1, true), "tooltip names the leader and level")
    check(all:find("Group of 2", 1, true), "tooltip gives the group size")
    check(all:find("chill run", 1, true), "tooltip quotes the note")
    check(all:find("* Lead", 1, true) and all:find("Zap", 1, true), "tooltip lists the members, leader marked")
    check(all:find("Looking for: Tank", 1, true), "tooltip says which roles the group wants")
    check(all:find("The Deadmines", 1, true), "tooltip names the dungeon")
    check(all:find("Listed ", 1, true), "tooltip says how long it has been listed")
    check(all:find(ns.Core.MoodName(3), 1, true), "tooltip gives the group's mood")
    check(shown, "and the tooltip shows")
    lines = {}
    tankRow.scripts.OnEnter(tankRow)
    all = table.concat(lines, "\n")
    check(all:find("Can play: Tank", 1, true), "solo tooltip lists the roles")
    check(all:find("Double-click to whisper", 1, true), "and how to whisper")
    lines = {}
    tankRow.row.self = true
    tankRow.scripts.OnEnter(tankRow)
    tankRow.row.self = nil
    check(not table.concat(lines, "\n"):find("Double-click", 1, true), "no whisper hint on your own row")
    GameTooltip.AddLine, GameTooltip.AddDoubleLine, GameTooltip.SetOwner, GameTooltip.Show = saved[1], saved[2], saved[3], saved[4]

    -- A search that never answers lets the button work again after 6 s; a
    -- newer search's own timer decides, not the older one's.
    local delays = {}
    local realAfter = C_Timer.After
    C_Timer.After = function(delay, fn) delays[#delays + 1] = delay; realAfter(delay, fn) end
    f.searchButton.scripts.OnClick(f.searchButton)
    eq(f.searchButton.enabled, false, "searching")
    eq(delays[#delays], 6, "gives the answer six seconds")
    local firstTimers = W.timers
    W.timers = {}
    f.searchButton.scripts.OnClick(f.searchButton) -- a newer search
    local secondTimers = W.timers
    W.timers = firstTimers
    runTimers()
    eq(f.searchButton.enabled, false, "the older search's timer leaves the newer one alone")
    W.timers = secondTimers
    runTimers()
    eq(f.searchButton.enabled, true, "the button works again when no answer comes")
    C_Timer.After = realAfter
    B.Hide()
    MenuUtil = nil
end

---------------------------------------------------------------------------
-- Meeting the game's panel
---------------------------------------------------------------------------

do
    resetWorld()
    LFGParentFrame = mockObject()
    LFGBrowseFrame = mockObject()
    LFGBrowseFrame.SendMessageButton = mockObject()
    LFGListingFrame = mockObject()
    local shownTab
    function LFGVanilla_ShowFrame(tab)
        shownTab = tab
        LFGParentFrame:Show()
        if tab == 2 then LFGBrowseFrame:Show() end
    end
    events.scripts.OnEvent(events, "ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    check(ns.blizzardButton ~= nil, "a Huddle button on the game's panel")
    local B = ns.Browser
    local db = ns.GetDB()

    -- replace
    db.mode = "replace"
    LFGParentFrame:Show(); LFGBrowseFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), false, "replace: the game's panel closes")
    eq(B.IsShown(), true, "replace: Huddle opens")
    -- Opening the panel again while Huddle is open closes both (a toggle).
    LFGBrowseFrame:Hide()
    LFGParentFrame:Show(); LFGBrowseFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), false, "toggle: panel closed")
    eq(B.IsShown(), false, "toggle: Huddle closed")

    -- Any tab: the panel opening on its listing tab opens Huddle's listing page.
    LFGBrowseFrame:Hide()
    LFGParentFrame.selectedTab = 1
    LFGParentFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), false, "listing tab: the game's panel closes")
    eq(B.IsShown(), true, "listing tab: Huddle opens")
    eq(ns.Listing.IsOpen(), false, "on its list")
    B.Hide()

    -- The Who tab (/who results) is left alone.
    LFGParentFrame.selectedTab = 3
    LFGParentFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), true, "who tab: the game's panel stays")
    eq(B.IsShown(), false, "who tab: Huddle stays closed")
    LFGParentFrame:Hide()
    db.mode = "beside"
    LFGParentFrame:Show()
    runTimers()
    eq(B.IsShown(), false, "who tab: no docking beside it either")
    LFGParentFrame:Hide()
    db.mode = "replace"
    LFGParentFrame.selectedTab = 2

    -- In combat the game's panel is left alone.
    LFGBrowseFrame:Hide()
    W.combat = true
    LFGParentFrame:Show(); LFGBrowseFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), true, "combat: panel stays")
    eq(B.IsShown(), false, "combat: Huddle not opened")
    W.combat = false
    LFGParentFrame:Hide(); LFGBrowseFrame:Hide()

    -- "Open the game's panel" keeps Huddle out of the way until it closes.
    B.Show()
    ns.OpenBlizzardPanel(2)
    runTimers()
    eq(shownTab, 2, "browse tab opened")
    eq(LFGParentFrame:IsShown(), true, "game's panel stays open")
    eq(B.IsShown(), false, "Huddle hides")
    LFGParentFrame:Hide()
    eq(ns.showBlizzard, false, "closing the panel ends that")
    LFGBrowseFrame:Hide()

    -- The Huddle button on the game's panel.
    ns.OpenBlizzardPanel(2)
    ns.blizzardButton.scripts.OnClick(ns.blizzardButton)
    eq(B.IsShown(), true, "the panel's Huddle button opens Huddle")
    eq(LFGParentFrame:IsShown(), false, "and closes the panel")
    B.Hide()
    LFGBrowseFrame:Hide()

    -- beside
    db.mode = "beside"
    LFGParentFrame:Show(); LFGBrowseFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), true, "beside: panel stays")
    eq(B.IsDocked(), true, "beside: Huddle docked next to it")
    LFGBrowseFrame:Hide()
    eq(B.IsShown(), true, "beside: stays while switching tabs")
    LFGParentFrame:Hide()
    eq(B.IsShown(), false, "beside: closes with the panel")
    -- An already-open window stays where it is.
    B.Show()
    LFGParentFrame:Show(); LFGBrowseFrame:Show()
    eq(B.IsDocked(), false, "beside: an open window isn't moved")
    LFGParentFrame:Hide()
    eq(B.IsShown(), true, "and doesn't close with the panel")
    B.Hide(); LFGBrowseFrame:Hide()

    -- Before the game sends its lists, saved picks and category survive.
    local getCats = C_LFGList.GetAvailableCategories
    C_LFGList.GetAvailableCategories = function() return {} end
    Core.ClearCache()
    db.categoryID = 2
    db.filters.activities = { [12] = true }
    B.Show()
    eq(db.categoryID, 2, "category kept while the lists are empty")
    eq(db.filters.activities[12], true, "dungeon pick kept while the lists are empty")
    B.Hide()
    C_LFGList.GetAvailableCategories = getCats
    Core.ClearCache()
    db.filters.activities = {}

    -- A saved category that's gone falls back to Dungeons.
    db.categoryID = 999
    B.Show()
    eq(db.categoryID, 2, "stale category replaced")
    B.Hide()

    -- off
    db.mode = "off"
    LFGParentFrame:Show(); LFGBrowseFrame:Show()
    runTimers()
    eq(LFGParentFrame:IsShown(), true, "off: panel stays")
    eq(B.IsShown(), false, "off: Huddle stays closed")
    LFGParentFrame:Hide(); LFGBrowseFrame:Hide()

    -- Hooked only once.
    local hooks = #LFGParentFrame.hooks.OnShow
    local framesBefore = #frames
    deliver("PLAYER_LOGIN")
    check(#frames > framesBefore, "the host runs queued OnReady callbacks at login (font warm-up)")
    eq(#LFGParentFrame.hooks.OnShow, hooks, "hooks the panel only once")
end

---------------------------------------------------------------------------
-- Listing yourself
---------------------------------------------------------------------------

do
    resetWorld()
    W.entry = nil
    W.created, W.updated, W.removed, W.roles = {}, {}, 0, nil
    W.groupSize = 1
    C_LFGList.HasActiveEntryInfo = function() return W.entry ~= nil end
    C_LFGList.GetActiveEntryInfo = function() return W.entry end
    C_LFGList.CreateListing = function(data)
        W.created[#W.created + 1] = data
        return true
    end
    C_LFGList.UpdateListing = function(data)
        W.updated[#W.updated + 1] = data
        return true
    end
    C_LFGList.RemoveListing = function() W.removed = W.removed + 1 end
    C_LFGList.CopyActiveEntryInfoToCreationFields = function() W.copied = true end
    C_LFGListRoles = {
        GetRoles = function() return W.roles or { tank = false, healer = true, dps = false } end,
        SetRoles = function(r) W.roles = r; return true end,
    }
    function GetNumGroupMembers() return W.groupSize end
    LFGListingComment = mockObject()
    LFGListingComment.EditBox = mockObject()
    local commentHome = mockObject()
    LFGListingComment.GetParent = function() return commentHome end
    LFGListingComment.SetParent = function(self, p) self.parentFrame = p end
    LFGListingComment:SetPoint("BOTTOM", commentHome, "BOTTOM", 0, 19)
    LFGListingComment:SetHeight(47)
    LFGListingFrame.IsVisible = function(self) return self.shown end

    local B, L = ns.Browser, ns.Listing
    local db = ns.GetDB()
    db.mode = "replace"
    L.ResetDraft()
    db.categoryID = 2
    db.filters.activities = { [12] = true }
    db.listMood = nil
    B.Show()
    local f = B.GetFrame()
    eq(f.listButton.label:GetText(), "List yourself", "header button says List yourself")

    -- Open the page: the list hides, the draft starts from your search.
    f.listButton.scripts.OnClick(f.listButton)
    local page = L.GetPage()
    eq(L.IsOpen(), true, "List yourself opens the listing page")
    eq(f.browse:IsShown(), false, "the list page hides")
    eq(page:IsShown(), true, "the listing page shows")
    eq(f.listButton.label:GetText(), "Back to list", "header button says Back to list")
    local draft = L.GetDraft()
    eq(draft.picks[12], true, "dungeons picked for the search are picked to list")
    eq(draft.roles.healer, true, "roles start from the game's saved roles")
    eq(LFGListingComment.parentFrame, page.noteHolder, "the game's note box moves into the page")
    eq(page.post.enabled, false, "can't list without a mood")
    check(page.status:GetText():find("mood"), "says a mood is missing")

    -- Pick a mood and a second dungeon, then list.
    local relaxed
    for _, c in ipairs(page.chips) do if c.label:GetText() == "Relaxed" then relaxed = c end end
    relaxed.scripts.OnClick(relaxed)
    eq(draft.mood, 2, "mood chip picks the mood")
    local deadmines
    for _, r in ipairs(L.GetRows()) do if r.id == 10 then deadmines = r end end
    check(deadmines ~= nil, "a row for Deadmines")
    deadmines.scripts.OnClick(deadmines)
    eq(draft.picks[10], true, "clicking a dungeon picks it")
    eq(page.post.enabled, true, "ready to list")
    page.post.scripts.OnClick(page.post)
    eq(#W.created, 1, "creates the listing")
    local data = W.created[1]
    eq(#data.activityIDs, 2, "with both dungeons")
    eq(data.activityIDs[1], 10, "sorted ids")
    eq(data.generalPlaystyle, 2, "with the mood")
    eq(data.newPlayerFriendly, false, "not new player friendly")
    eq(W.roles.healer, true, "roles saved before listing")
    eq(db.listMood, 2, "mood remembered")
    eq(page.post.enabled, false, "button waits for the game")

    -- The game confirms: back to the list.
    W.entry = { activityIDs = { 10, 12 }, generalPlaystyle = 2, newPlayerFriendly = false, voiceMode = 0, duration = 1800 }
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
    eq(L.IsOpen(), false, "listed: back to the list")
    eq(f.browse:IsShown(), true, "list page shows again")
    eq(LFGListingComment.parentFrame, commentHome, "note box handed back")
    eq(f.listButton.label:GetText(), "Your listing", "header button says Your listing")

    -- Reopen: the draft comes from your listing; update it.
    L.Open()
    eq(W.copied, true, "your note is loaded into the box")
    eq(page.post.label:GetText(), "Update listing", "button says Update listing")
    eq(page.remove:IsShown(), true, "Remove listing shows")
    for _, r in ipairs(L.GetRows()) do if r.id == 12 then r.scripts.OnClick(r) end end
    eq(draft.picks[12], nil, "unpick a dungeon")
    page.newPlayer.scripts.OnClick(page.newPlayer)
    page.post.scripts.OnClick(page.post)
    eq(#W.updated, 1, "updates the listing")
    eq(#W.updated[1].activityIDs, 1, "with one dungeon")
    eq(W.updated[1].newPlayerFriendly, true, "now new player friendly")
    eq(W.cvars.lfgNewPlayerFriendly, "1", "remembered like the game does")
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", false)

    -- Remove it.
    L.Open()
    page.remove.scripts.OnClick(page.remove)
    eq(W.removed, 1, "removes the listing")
    W.entry = nil
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    eq(L.IsOpen(), true, "page stays open after removing")
    eq(page.remove:IsShown(), false, "Remove listing hides")

    -- Solo players need a role.
    draft.roles = {}
    ns.Refresh()
    eq(page.post.enabled, false, "no role, can't list")
    check(page.status:GetText():find("role"), "says a role is missing")
    draft.roles = { dps = true }

    -- Too many dungeons.
    Constants = { LFGConstsExposed = { GROUP_FINDER_MAX_ACTIVITY_CAPACITY = 1 } }
    draft.picks = { [10] = true, [11] = true }
    ns.Refresh()
    eq(page.post.enabled, false, "over the limit, can't list")
    check(page.status:GetText():find("at most 1"), "says the limit")
    Constants = nil

    -- In a group: only the leader lists, and not for a full group.
    draft.picks = { [10] = true }
    W.inGroup, W.leader = true, false
    ns.Refresh()
    eq(page.post.enabled, false, "not the leader, can't list")
    check(page.status:GetText():find("leader"), "says only the leader can")
    eq(page.roleChips[1]:IsShown(), false, "no role chips in a group")
    eq(f.listButton.label:GetText(), "Back to list", "header button while open")
    W.leader = true
    W.groupSize = 5
    ns.Refresh()
    eq(page.post.enabled, false, "group full for a 5-player dungeon")
    check(page.status:GetText():find("full"), "says the group is full")
    W.groupSize = 3
    ns.Refresh()
    eq(page.post.enabled, true, "leader of three can list")
    eq(page.post.label:GetText(), "List your group", "button says List your group")
    W.inGroup, W.leader, W.groupSize = false, false, 1

    -- Lockdown: nothing changes.
    W.locked = true
    ns.Refresh()
    eq(page.post.enabled, false, "can't list during lockdown")
    W.locked = false

    -- A refused call says so instead of erroring.
    C_LFGList.CreateListing = function() error("blocked") end
    ns.Refresh()
    page.post.scripts.OnClick(page.post)
    check(W.printed[#W.printed]:find("game's panel"), "blocked call points to the game's panel")
    eq(L.IsOpen(), true, "page stays open")

    -- The game's own listing tab opening takes the note box back.
    L.Open()
    eq(LFGListingComment.parentFrame, page.noteHolder, "box borrowed")
    eq(LFGListingComment:GetHeight(), 50, "box keeps its width, fits the holder's height")
    local onShow = LFGListingFrame.hooks.OnShow and LFGListingFrame.hooks.OnShow[1]
    check(onShow ~= nil, "the game's listing tab is hooked")
    LFGListingFrame:Show()
    eq(L.IsOpen(), false, "the game's listing tab closes Huddle's page")
    eq(LFGListingComment.parentFrame, commentHome, "box handed back to the game")
    eq(LFGListingComment.point[1], "BOTTOM", "box anchors restored")
    eq(LFGListingComment:GetHeight(), 47, "box height restored")
    -- Opening Huddle's page while the game's listing tab shows closes the
    -- game's panel and takes the box.
    LFGParentFrame:Show()
    runTimers()
    LFGParentFrame.shown = true -- the game's panel open behind Huddle
    L.Open()
    eq(LFGParentFrame:IsShown(), false, "the game's panel closes")
    LFGListingFrame:Hide()
    ns.Refresh()
    eq(LFGListingComment.parentFrame, page.noteHolder, "and the box comes to Huddle")
    L.Close()
    -- Beside mode: the docked window closes with the game's panel, and
    -- comes back undocked on the listing page.
    db.mode = "beside"
    B.Hide()
    LFGParentFrame:Hide()
    LFGParentFrame:Show()
    runTimers()
    eq(B.IsDocked(), true, "docked beside the game's panel")
    LFGListingFrame:Show()
    LFGListingFrame.IsVisible = function(self) return self.shown and LFGParentFrame.shown end
    L.Open()
    eq(B.IsShown(), true, "Huddle still open")
    eq(B.IsDocked(), false, "no longer docked")
    eq(LFGListingComment.parentFrame, page.noteHolder, "box borrowed")
    L.Close()
    LFGListingFrame:Hide()
    LFGListingFrame.IsVisible = function(self) return self.shown end
    db.mode = "replace"
    -- In combat the game's tab keeps it.
    W.combat = true
    LFGListingFrame:Show()
    L.Open()
    eq(LFGListingComment.parentFrame, commentHome, "not borrowed while the game shows it")
    check(page.noteMissing:GetText():find("combat"), "says it comes back after combat")
    L.Close()
    LFGListingFrame:Hide()
    W.combat = false
    -- In combat it isn't borrowed either.
    W.combat = true
    L.Open()
    eq(LFGListingComment.parentFrame, commentHome, "not borrowed in combat")
    L.Close()
    W.combat = false

    -- Changing category clears the dungeon picks.
    L.Open()
    draft.picks = { [10] = true }
    local raidsPicked
    local oldMenu = MenuUtil
    MenuUtil = { CreateContextMenu = function(owner, build)
        local root = {}
        function root.CreateTitle() end
        function root.CreateRadio(_, label, _, set) if label == "Raids" then raidsPicked = set end end
        build(nil, root)
    end }
    page.category.scripts.OnClick(page.category)
    check(raidsPicked ~= nil, "Raids offered")
    raidsPicked()
    eq(draft.categoryID, 114, "category changed")
    eq(next(draft.picks), nil, "picks cleared")
    MenuUtil = oldMenu
    draft.categoryID, draft.picks = 2, { [10] = true }

    -- Categories where the game wants a note and picks the activities itself
    -- are left to the game's panel.
    local catInfo = C_LFGList.GetLfgCategoryInfo
    C_LFGList.GetLfgCategoryInfo = function(id) local i = catInfo(id); if id == 114 then i.autoChooseActivity = true end; return i end
    eq(#Core.ListingCategories(), 1, "auto-choose category not offered")
    eq(Core.CanListInCategory(114), false, "can't list in it")
    C_LFGList.GetLfgCategoryInfo = catInfo

    -- A leader's change (not ours) leaves the page open; a stale give-up timer
    -- doesn't end a newer post.
    runTimers()
    C_LFGList.CreateListing = function(data) W.created[#W.created + 1] = data; return true end
    draft.mood, draft.roles = 2, { dps = true }
    ns.Refresh()
    page.post.scripts.OnClick(page.post)
    local first = W.timers
    W.timers = {}
    W.entry = { activityIDs = { 10 }, generalPlaystyle = 2, newPlayerFriendly = false, voiceMode = 0 }
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
    L.Open()
    page.post.scripts.OnClick(page.post)
    for _, fn in ipairs(first) do fn() end
    eq(page.post.enabled, false, "old timer doesn't re-enable the button mid-post")
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    L.Open()
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    eq(L.IsOpen(), true, "someone else's update leaves the page open")
    W.entry = nil
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    runTimers()

    -- The box comes back after combat without reopening.
    L.Close()
    W.combat = true
    L.Open()
    eq(LFGListingComment.parentFrame, commentHome, "combat: not borrowed")
    W.combat = false
    deliver("PLAYER_REGEN_ENABLED")
    runTimers()
    eq(LFGListingComment.parentFrame, page.noteHolder, "borrowed once combat ends")
    L.Close()

    -- Listed from the game's panel in a category Huddle leaves to it.
    C_LFGList.GetLfgCategoryInfo = function(id) local i = catInfo(id); if id == 114 then i.autoChooseActivity = true end; return i end
    W.entry = { activityIDs = { 20 }, generalPlaystyle = 2, newPlayerFriendly = false, voiceMode = 0 }
    L.Open()
    eq(page.post.enabled, false, "can't update a listing in a category Huddle leaves to the game")
    check(page.status:GetText():find("game's panel"), "points to the game's panel")
    eq(draft.picks[20], true, "its picks aren't wiped")
    W.entry = nil
    C_LFGList.GetLfgCategoryInfo = catInfo
    events.scripts.OnEvent(events, "LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    L.Close()
    draft.categoryID, draft.picks = 2, { [10] = true }

    -- Closing the window hands the note box back and resets the page.
    B.Hide()
    eq(L.IsOpen(), false, "closing the window closes the page")
    eq(LFGListingComment.parentFrame, commentHome, "note box handed back on close")
    B.Show()
    eq(f.browse:IsShown(), true, "reopens on the list")
    B.Hide()

    -- /huddle list
    SlashCmdList.HUDDLE("list")
    eq(B.IsShown(), true, "/huddle list opens Huddle")
    eq(L.IsOpen(), true, "on the listing page")
    B.Hide()

    -- No note box (the game's panel can't load): the page still works.
    LFGListingComment = nil
    L.Open()
    eq(page.noteMissing:IsShown(), true, "says the note box is missing")
    L.Close()
    B.Hide()

    -- A broken saved mood is dropped when the settings load.
    eq(type(db.listMood), "number", "mood saved as a number")
end

io.write(("%d passed, %d failed\n"):format(passes, failures))
os.exit(failures == 0 and 0 or 1)

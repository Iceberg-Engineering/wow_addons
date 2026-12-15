-- Huddle's tests on the shared mock client (tests/lib/wow.lua). Run from
-- the repo root:
--   lua5.1 tests/huddle.lua
-- Every case runs twice: against the standalone build (Huddle/Huddle.toc:
-- the module code with Standalone/Host.lua) and against the Fathom module
-- (Fathom_LFG under Fathom). Fathom-only behaviour (loading when first
-- opened, where the settings are saved, the theme) is in tests/fathom/lfg.lua.

local T = dofile("tests/lib/wow.lua")
-- Only real widget methods exist: a misspelt or made-up one errors.
T.strictFrames = true
local Secret = T.Secret
-- Opaque secrets: maths, comparison, concatenation and indexing on one
-- error like the client.
local SECRET = Secret.new("secret")

local BUILDS = {
    {
        name = "standalone", addon = "Huddle", savedVar = "HuddleDB",
        -- saved: the settings table as the saved variables file holds it.
        load = function(saved)
            T.world.sv.HuddleDB = saved
            return T.loadStandalone("Huddle")
        end,
        saved = function() return HuddleDB end,
    },
    {
        name = "Fathom", addon = "Fathom_LFG", isFathom = true,
        load = function(saved)
            if saved then T.world.sv.FathomDB = { global = { LFG = saved } } end
            T.addon("Fathom_LFG")
            local F = T.loadAddon("Fathom", { modulesOn = true })
            -- It waits to be opened; load it as opening it would.
            assert(F.Modules.Load("LFG"), "Huddle module didn't load")
            return T.world.addons.Fathom_LFG.ns
        end,
        saved = function() return rawget(FathomDB.global, "LFG") end,
    },
}

local function suite(build)
    local W, ns, Core

    local function check(cond, msg) T.check(cond, "[" .. build.name .. "] " .. msg) end
    local function eq(a, b, msg) T.eq(a, b, "[" .. build.name .. "] " .. msg) end

    -- A fresh world with this build loaded (before login, as at a /reload).
    -- saved: the settings to load with (nil: a first start).
    local function start(saved)
        T.reset()
        W = T.world
        W.player.level = 30
        W.inGroup, W.leader = false, false
        T.installTooltip()
        ns = build.load(saved)
        Core = ns.Core
    end

    local fire = T.fire
    -- Due timers: the list's batched refresh (0.1 s) and the panel checks a
    -- frame later. The six-second give-up timers need T.advance(6).
    local function runTimers() T.advance(0.5) end
    -- The window's repeating clock (the last ticker started).
    local function ticker()
        local last
        for _, t in ipairs(W.timers) do if t.every then last = t end end
        return last
    end
    local function slash(msg) SlashCmdList[ns.host.prefix:upper()](msg) end
    local function rowFor(name)
        for _, fr in ipairs(T.frames) do
            if rawget(fr, "row") and fr.row.name == name then return fr end
        end
    end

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
                assignedRole = "DAMAGER", areaName = o.area,
            } },
            counts = { TANK = 0, HEALER = 0, DAMAGER = 1, NOROLE = 0, TANK_REMAINING = 1, HEALER_REMAINING = 1, DAMAGER_REMAINING = 2 },
        }
        W.order[#W.order + 1] = id
    end

    -- A group listing; members = { {name, level, class, role}, ... }, the first leads.
    local function addGroup(id, o)
        local players = {}
        for i, m in ipairs(o.members) do
            players[i] = { name = m[1], level = m[2], classFilename = m[3], assignedRole = m[4], isLeader = i == 1, areaName = i == 1 and o.area or nil,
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

    local function baseFilters()
        return ns.DefaultFilters()
    end

    -- The game's Looking For Group panel (Blizzard_GroupFinder_VanillaStyle),
    -- closed, with its browse and listing tabs. withGear: the browse tab
    -- has its options button (the gear) at the top.
    local function gamePanel(withGear)
        local function closed(name, parent)
            local f = T.newObject("Frame", name, parent or UIParent)
            f.shown = false
            return f
        end
        closed("LFGParentFrame")
        closed("LFGBrowseFrame")
        LFGBrowseFrame.SendMessageButton = closed()
        if withGear then LFGBrowseFrame.OptionsButton = T.newObject("Button", nil, LFGBrowseFrame) end
        closed("LFGListingFrame")
        local tab = {}
        function LFGVanilla_ShowFrame(n)
            tab.shown = n
            LFGParentFrame:Show()
            if n == 2 then LFGBrowseFrame:Show() end
        end
        fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
        return tab
    end

    ---------------------------------------------------------------------------
    -- Reading results
    ---------------------------------------------------------------------------

    do
        start()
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
        W.lockdown = true
        local rows, why = Core.Collect()
        eq(rows, nil, "nothing read during chat lockdown")
        eq(why, "locked", "and says why")
        eq(#Core.Members(2, 2), 0, "no members read during lockdown")
        W.lockdown = SECRET
        eq(Core.Locked(), true, "a secret lockdown answer counts as locked")
        W.lockdown = false
        eq(Core.ReadResult(99), nil, "unknown result")
        eq(#Core.Collect(), 2, "collects every readable result")
    end

    ---------------------------------------------------------------------------
    -- The leader's zone, near the dungeon, near me
    ---------------------------------------------------------------------------

    do
        start()
        W.zone = "Durotar"
        W.activities[10].mapID, W.activities[12].mapID = 36, 43 -- Deadmines, Wailing Caverns
        W.mapNames = { [1436] = "Westfall", [1429] = "Elwynn Forest", [1431] = "Duskwood", [1413] = "The Barrens",
            [1411] = "Durotar", [1412] = "Mulgore", [1440] = "Ashenvale", [1442] = "Stonetalon Mountains",
            [1441] = "Thousand Needles", [1445] = "Dustwallow Marsh" }
        local counts = { TANK_REMAINING = 1, HEALER_REMAINING = 1, DAMAGER_REMAINING = 1 }
        -- Deadmines (10): the entrance is in Westfall.
        addPlayer(1, { name = "Atwest", area = "Westfall", activities = { 10 } })
        addPlayer(2, { name = "Nextdoor", area = "Duskwood", activities = { 10 } })
        addPlayer(3, { name = "Faraway", area = "The Barrens", activities = { 10 } })
        addPlayer(4, { name = "Local", area = "Durotar", activities = { 10 } })
        addPlayer(5, { name = "Nowhere", activities = { 10 } })
        addGroup(6, { members = { { "Grplead", 30, "MAGE", "DAMAGER" }, { "B", 30, "MAGE", "DAMAGER" } },
            activities = { 12 }, mood = 2, area = "The Barrens", counts = counts })
        -- A dungeon the table doesn't have (id 11 has no map ID).
        addPlayer(7, { name = "Unknown", area = "Westfall", activities = { 11 } })
        addPlayer(8, { name = "Unkhere", area = "Durotar", activities = { 11 } })
        local function row(id) return Core.ReadResult(id) end
        local function near(id) return Core.Near(row(id), GetRealZoneText()) end
        eq(row(1).area, "Westfall", "the leader's zone is read")
        eq(near(1), "dungeon", "in the entrance zone")
        eq(near(2), "dungeon", "in a zone next to the entrance")
        eq(near(3), nil, "far from the dungeon")
        eq(near(4), "here", "in my zone")
        eq(near(5), nil, "no zone: unknown")
        eq(row(5).area, nil, "no zone text")
        eq(near(6), "dungeon", "a group, with its leader's zone (Wailing Caverns, Barrens)")
        eq(near(7), nil, "unknown dungeon: no tag")
        eq(row(7).area, "Westfall", "unknown dungeon: zone still read")
        eq(near(8), "here", "unknown dungeon, but my zone")
        W.zone = "Westfall"
        eq(near(1), "dungeon", "near the dungeon wins over near me")
        W.zone = "Elwynn Forest"
        eq(near(1), "dungeon", "next to the dungeon, and in my zone")
        W.zone = "Durotar"
        W.mapNames = nil
        ns.Zones.Reset()
        eq(near(1), nil, "no map names yet: unknown, no error")
        W.mapNames = { [1436] = "Westfall", [1429] = "Elwynn Forest", [1431] = "Duskwood", [1413] = "The Barrens",
            [1411] = "Durotar" }
        eq(near(1), nil, "a name that was missing is not asked for again at once")
        Core.Invalidate()
        eq(near(1), "dungeon", "but is looked up again with the next search")

        -- Hostile or odd zone text.
        local lead = W.results[4].players[1]
        lead.areaName = "Dur|cffff0000otar\n|r"
        eq(row(4).area, "Dur" .. "cffff0000otar" .. "r", "pipes and control characters are removed")
        lead.areaName = "\194\160 Durotar\194\160\194\160"
        eq(row(4).area, "Durotar", "no-break spaces are trimmed")
        lead.areaName = ("x"):rep(500)
        eq(#row(4).area, 64, "long text is cut")
        lead.areaName = ("\226\130\172"):rep(30)
        local cut = row(4).area
        check(#cut <= 64 and #cut % 3 == 0, "a cut never leaves half a character")
        for _, bad in ipairs({ "", "   ", 12, true, {}, "|\n" }) do
            lead.areaName = bad
            eq(row(4).area, nil, "unknown zone: " .. type(bad) .. " " .. tostring(type(bad) == "string" and #bad or bad))
        end
        lead.areaName = SECRET
        eq(row(4).area, nil, "a secret zone is unknown")
        check(row(4) ~= nil, "a secret zone leaves the row")
        lead.areaName = "Durotar"
        W.lockdown = true
        eq(Core.Collect(), nil, "nothing read while locked")
        W.lockdown = false

        -- Sorting: near the dungeon, near me, the rest, no zone last.
        ns.Zones.Reset()
        W.mapNames = { [1436] = "Westfall", [1429] = "Elwynn Forest", [1431] = "Duskwood", [1413] = "The Barrens",
            [1411] = "Durotar" }
        Core.Invalidate()
        local rows = Core.Collect()
        local function order(f, desc)
            Core.Annotate(rows)
            local out = {}
            for _, r in ipairs(Core.Sort(Core.Filter(rows, f), "zone", desc)) do out[#out + 1] = r.name end
            return table.concat(out, ",")
        end
        local f = baseFilters()
        eq(order(f, false), "Nextdoor,Grplead,Atwest,Local,Unkhere,Faraway,Unknown,Nowhere",
            "dungeon, me, rest by zone name, no zone last")
        eq(order(f, true), "Unknown,Faraway,Local,Unkhere,Atwest,Grplead,Nextdoor,Nowhere",
            "descending reverses it, no zone still last")
        check(Core.SORT_KEYS.zone, "zone is a sort key")

        -- The filter.
        f.nearDungeon = true
        eq(order(f, false), "Nextdoor,Grplead,Atwest", "only groups near their dungeon")
        W.results[5].info.hasSelf = true
        Core.Invalidate()
        rows = Core.Collect()
        eq(order(f, false), "Nowhere,Nextdoor,Grplead,Atwest", "your own listing always shows")
    end

    do
        -- The filter is saved with the others, and old files load.
        start({ filters = { show = "all", hideDelisted = true } })
        eq(ns.GetDB().filters.nearDungeon, false, "an old saved file: filter off")
        start({ filters = { nearDungeon = "yes" } })
        eq(ns.GetDB().filters.nearDungeon, false, "a bad saved value: off")
        start({ filters = { nearDungeon = true } })
        eq(ns.GetDB().filters.nearDungeon, true, "a saved filter is kept")
        eq(build.saved().filters.nearDungeon, true, "and lives in the saved variables")
        ns.ResetFilters()
        eq(ns.GetDB().filters.nearDungeon, false, "Clear filters turns it off")
        eq(ns.DefaultFilters().nearDungeon, false, "off by default")
    end

    ---------------------------------------------------------------------------
    -- Filters
    ---------------------------------------------------------------------------

    do
        start()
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
        start()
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
        start()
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
        W.lockdown = true
        eq(Core.Search(2, {}), false, "no search during lockdown")
        eq(#W.searches, 2, "lockdown sent nothing")
        W.lockdown = false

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
        W.activities[12].minLevelSuggestion = 40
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
        W.activities[12].minLevelSuggestion = nil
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
        -- Broken saved values are repaired when the settings load.
        start({ mode = "weird", sortKey = "nope", categoryID = "x", point = { "CENTER" },
            filters = { minLevel = "abc", show = 7, text = 5, roles = "tank" } })
        local db = ns.GetDB()
        check(rawequal(db, build.saved()), "keeps the saved table")
        eq(db.mode, "replace", "bad mode repaired")
        eq(db.sortKey, "age", "bad sort key repaired")
        eq(db.categoryID, nil, "bad category dropped")
        eq(db.point, nil, "bad position dropped")
        eq(db.filters.minLevel, nil, "bad level dropped")
        eq(db.filters.show, "all", "bad show repaired")
        eq(db.filters.text, "", "bad text repaired")
        eq(type(db.filters.roles), "table", "bad roles repaired")
        eq(db.mode, "replace", "replaces the panel by default")
        eq(db.sortKey, "age", "sorted by listing age by default")
        eq(db.filters.hideDelisted, true, "delisted hidden by default")
        slash("mode beside")
        eq(db.mode, "beside", "/huddle mode beside")
        slash("mode bogus")
        eq(db.mode, "beside", "unknown mode ignored")
        slash("mode replace")
        db.filters.roles.tank = true
        slash("clear")
        eq(ns.GetDB().filters.roles.tank, nil, "/huddle clear resets filters")
        local n = #W.printed
        slash("help")
        check(#W.printed > n + 3, "/huddle help lists commands")
        slash("whatever")
        check(W.printed[#W.printed]:find("Unknown"), "unknown command")
    end

    ---------------------------------------------------------------------------
    -- The window
    ---------------------------------------------------------------------------

    -- The zone sort and filter in use: fresh searches, lockdown, a zone change,
    -- a reload, the Forever client, secrets, GetMapInfo calls, the [in] tag.
    local ZONE_NAMES = { [1436] = "Westfall", [1429] = "Elwynn Forest", [1431] = "Duskwood", [1413] = "The Barrens",
        [1411] = "Durotar", [1412] = "Mulgore", [1440] = "Ashenvale", [1442] = "Stonetalon Mountains",
        [1441] = "Thousand Needles", [1445] = "Dustwallow Marsh", [1434] = "Stranglethorn Vale" }
    local function zoneWorld()
        W.zone = "Durotar"
        W.activities[10].mapID, W.activities[12].mapID = 36, 43 -- Deadmines, Wailing Caverns
        W.mapNames = {}
        for k, v in pairs(ZONE_NAMES) do W.mapNames[k] = v end
        addPlayer(1, { name = "Atwest", area = "Westfall", activities = { 10 } })
        addPlayer(2, { name = "Local", area = "Durotar", activities = { 10 } })
        addPlayer(3, { name = "Elsewhere", area = "Ashenvale", activities = { 10 } })
        addPlayer(4, { name = "Nozone", activities = { 10 } })
    end
    local function shownNames(B)
        local out = {}
        for _, r in ipairs(B.GetShown()) do out[#out + 1] = r.name end
        return table.concat(out, ",")
    end
    local function tagFor(name)
        for _, fr in ipairs(T.frames) do
            if rawget(fr, "row") and fr.row.name == name and fr:IsShown() then return fr.tag:GetText() end
        end
    end

    for _, forever in ipairs({ false, true }) do
        local mode = forever and "Forever client: " or ""
        start()
        if forever then T.installForever() end
        zoneWorld()
        slash("")
        local B, f = ns.Browser, ns.Browser.GetFrame()
        local zh
        for _, h in ipairs(f.headers) do if h.key == "zone" then zh = h end end
        zh.scripts.OnClick(zh)
        eq(shownNames(B), "Atwest,Local,Elsewhere,Nozone", mode .. "sorted by zone")
        -- A fresh search keeps the sort and the filter.
        f.searchButton.scripts.OnClick(f.searchButton)
        W.results, W.order = {}, {}
        addPlayer(5, { name = "Far2", area = "Mulgore", activities = { 10 } })
        addPlayer(6, { name = "Near2", area = "Duskwood", activities = { 10 } })
        addPlayer(7, { name = "Me2", area = "Durotar", activities = { 10 } })
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED"); runTimers()
        eq(shownNames(B), "Near2,Me2,Far2", mode .. "sort after a fresh search")
        f.nearDungeon.scripts.OnClick(f.nearDungeon)
        eq(shownNames(B), "Near2", mode .. "filter after a fresh search")
        f.searchButton.scripts.OnClick(f.searchButton)
        addPlayer(8, { name = "Near3", area = "Elwynn Forest", activities = { 10 } })
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED"); runTimers()
        eq(shownNames(B), "Near2,Near3", mode .. "filter after another search")
        -- Lockdown, then combat ends.
        W.lockdown, W.combat = true, true
        fire("PLAYER_REGEN_DISABLED"); B.Render()
        eq(#B.GetShown(), 0, mode .. "nothing shown while locked")
        W.lockdown, W.combat = false, false
        fire("PLAYER_REGEN_ENABLED"); runTimers(); B.Render()
        eq(shownNames(B), "Near2,Near3", mode .. "sort and filter back after lockdown")
        eq(ns.GetDB().sortKey, "zone", mode .. "sort kept")
        eq(ns.GetDB().filters.nearDungeon, true, mode .. "filter kept")
        -- Moving to another zone re-renders: the tag, sort and filter follow.
        f.nearDungeon.scripts.OnClick(f.nearDungeon)
        eq(tagFor("Me2"), "[here]", mode .. "in my zone")
        W.zone = "Mulgore"
        fire("ZONE_CHANGED_NEW_AREA"); runTimers()
        eq(tagFor("Me2"), "", mode .. "after moving: no longer in my zone")
        eq(tagFor("Far2"), "[here]", mode .. "after moving: the new zone is tagged")
        eq(shownNames(B), "Near2,Near3,Far2,Me2", mode .. "after moving: re-sorted")
        W.lockdown = true
        fire("ZONE_CHANGED_NEW_AREA"); runTimers()
        eq(#B.GetShown(), 0, mode .. "a zone change in lockdown reads nothing")
        W.lockdown = false
    end

    for _, forever in ipairs({ false, true }) do
        -- A reload with the zone sort and the filter saved.
        start({ sortKey = "zone", filters = { nearDungeon = true } })
        if forever then T.installForever() end
        zoneWorld()
        W.results[4].info.activityIDs = { 10 }
        addPlayer(9, { name = "Nextdoor", area = "Duskwood", activities = { 10 } })
        slash("")
        eq(shownNames(ns.Browser), "Nextdoor,Atwest", (forever and "Forever client: " or "") .. "a saved filter and sort apply after a reload")
    end

    do
        -- One zone name the game doesn't give: GetMapInfo is not asked on every call.
        start()
        zoneWorld()
        W.mapNames[1445] = nil
        for i = 10, 109 do addPlayer(i, { name = "P" .. i, area = (i % 2 == 0) and "Mulgore" or "Ashenvale", activities = { 12 } }) end
        Core.Invalidate()
        local rows = Core.Collect()
        local calls, orig = 0, C_Map.GetMapInfo
        C_Map.GetMapInfo = function(...) calls = calls + 1; return orig(...) end
        Core.Annotate(rows)
        Core.Sort(Core.Filter(rows, baseFilters()), "zone", false)
        Core.Annotate(rows)
        Core.Sort(Core.Filter(rows, baseFilters()), "zone", true)
        C_Map.GetMapInfo = orig
        check(calls <= 12, "GetMapInfo asked a handful of times, not per row (" .. calls .. ")")
        local zc, oz = 0, GetRealZoneText
        GetRealZoneText = function() zc = zc + 1; return oz() end
        Core.Annotate(rows)
        Core.Sort(Core.Filter(rows, baseFilters()), "zone", false)
        GetRealZoneText = oz
        eq(zc, 1, "GetRealZoneText read once per render")
    end

    do
        -- Secret values.
        start()
        zoneWorld()
        W.activities[10].mapID = SECRET
        Core.ClearCache()
        local ok, res = pcall(function() local r = Core.ReadResult(1); Core.Annotate({ r }); return r.near end)
        check(ok, "a secret mapID doesn't error: " .. tostring(res))
        eq(res, nil, "a secret mapID: unknown")
        W.activities[10].mapID = 36
        Core.ClearCache()
        local oz = GetRealZoneText
        GetRealZoneText = function() return SECRET end
        local r2
        ok, res = pcall(function() r2 = Core.ReadResult(2); Core.Annotate({ r2 }); return r2.near end)
        GetRealZoneText = oz
        check(ok, "a secret own zone doesn't error: " .. tostring(res))
        eq(res, nil, "a secret own zone: not near me")
        W.results[1].players[1].areaName = SECRET
        W.results[1].players[1].name = SECRET
        ok, res = pcall(Core.ReadResult, 1)
        check(ok, "a secret zone and a secret name don't error")
        check(ok and res and res.area == nil, "a secret zone and name: row kept (the name is the result's), zone unknown")
        W.activities[10].fullName = SECRET
        Core.ClearCache()
        W.results[1].players[1].areaName = "Westfall"
        ok, res = pcall(function() local r = Core.ReadResult(1); Core.Annotate({ r }); return r.near end)
        check(ok, "a secret activity name doesn't error")
        W.activities[10].fullName = "The Deadmines"
        W.lockdown, W.lockdownTables = true, true
        check(pcall(Core.Collect), "collecting while everything is secret doesn't error")
        W.lockdown, W.lockdownTables = false, false
    end

    do
        -- In the dungeon itself.
        start()
        zoneWorld()
        W.mapNames[1431] = "Duskwood"
        local function nearOf(area, acts)
            addPlayer(50, { name = "Inside", area = area, activities = acts or { 10 } })
            local r = Core.ReadResult(50)
            Core.Annotate({ r })
            return r.near
        end
        eq(nearOf("The Deadmines"), "in", "the dungeon's full name")
        eq(nearOf("the deadmines"), "in", "any case")
        eq(nearOf("Deadmines"), "in", "the short name")
        eq(nearOf("The Deadmines (Heroic)"), "in", "a difficulty note")
        eq(nearOf("Deadmines - Heroic"), "in", "a dash tail")
        eq(nearOf("Wailing Caverns"), nil, "another dungeon's name: not in")
        eq(nearOf("Wailing Caverns", { 12 }), "in", "the listing's own dungeon")
        eq(nearOf("The Deadmines", { 10, 12 }), "in", "one of several dungeons")
        W.activities[11].shortName = ""
        Core.ClearCache()
        eq(nearOf("", { 11 }), nil, "no zone text: unknown")
        -- A missing fullName must not hide the shortName.
        W.activities[11].fullName = nil
        W.activities[11].shortName = "Drowned"
        Core.ClearCache()
        eq(nearOf("Drowned", { 11 }), "in", "the short name counts when there is no full name")
        W.activities[11].fullName, W.activities[11].shortName = "The Drowned City", ""
        Core.ClearCache()
        -- The instance's own zone name, via GetRealZoneText(mapID).
        W.activities[10].mapID = 229
        W.instanceZones = { [229] = "Upper Blackrock Spire" }
        Core.ClearCache()
        eq(nearOf("Upper Blackrock Spire"), "in", "the instance's zone name")
        W.instanceZones = { [229] = "" }
        Core.ClearCache()
        eq(nearOf("Upper Blackrock Spire"), nil, "an empty instance zone changes nothing")
        W.instanceZones = { [229] = SECRET }
        Core.ClearCache()
        eq(nearOf("Upper Blackrock Spire"), nil, "a secret instance zone changes nothing")
        W.instanceZones = nil
        W.instanceZoneError = true
        Core.ClearCache()
        eq(nearOf("The Deadmines"), "in", "a raising GetRealZoneText changes nothing")
        W.instanceZoneError = nil
        W.activities[10].mapID = 36
        Core.ClearCache()
        -- A client that ignores the argument answers with your own zone: no
        -- false [in] for a leader standing in it.
        W.instanceZoneIgnoresArg = true
        W.zone = "Durotar"
        Core.ClearCache()
        local here = Core.Near((function() addPlayer(52, { name = "Samezone", area = "Durotar", activities = { 10 } }); return Core.ReadResult(52) end)(), "Durotar")
        eq(here, "here", "a client that ignores the argument: your zone stays [here], not [in]")
        W.zone = "durotar"
        Core.ClearCache()
        eq(Core.Near(Core.ReadResult(52), "durotar"), "here", "the same, whatever the case")
        W.instanceZoneIgnoresArg = nil
        W.zone = "Durotar"
        Core.ClearCache()
        -- No zone text, and a note-only name, are never "in".
        W.activities[11].fullName = "(Heroic)"
        Core.ClearCache()
        eq(nearOf("(Heroic)", { 11 }), nil, "a name that is only a note is skipped")
        W.activities[11].fullName = "The Drowned City"
        Core.ClearCache()
        -- A secret name or size never reaches a comparison.
        W.activities[11].shortName = SECRET
        Core.ClearCache()
        eq(Core.ActivityName(11), "The Drowned City", "a secret short name falls back to the full name")
        W.activities[11].fullName = SECRET
        eq(Core.ActivityName(11), "?", "both names secret: the placeholder")
        W.activities[11].fullName, W.activities[11].shortName = "The Drowned City", ""
        W.activities[11].maxNumPlayers = SECRET
        W.activities[11].orderIndex = SECRET
        Core.ClearCache()
        eq(Core.ActivityNumber(11, "maxNumPlayers"), 0, "a secret size counts as unknown")
        addPlayer(53, { name = "Sized", area = "Westfall", activities = { 11 } })
        local okSize, sized = pcall(Core.ReadResult, 53)
        check(okSize and sized and sized.max == nil, "a secret size: the row is read without one")
        check(pcall(Core.Activities, 2), "a secret order index doesn't break the dungeon list")
        W.activities[11].maxNumPlayers, W.activities[11].orderIndex = 5, 1
        -- Both activity names secret: the row is still read.
        W.activities[11].fullName, W.activities[11].shortName = SECRET, SECRET
        Core.ClearCache()
        addPlayer(51, { name = "Secretive", area = "Westfall", activities = { 11 } })
        local okRead, secretive = pcall(Core.ReadResult, 51)
        check(okRead and secretive and secretive.activity == "?", "both names secret: the row is read, with the placeholder")
        W.activities[11].fullName, W.activities[11].shortName = "The Drowned City", ""
        Core.ClearCache()
        -- Sort and filter: in, near, here, the rest.
        W.results, W.order = {}, {}
        addPlayer(1, { name = "Atwest", area = "Westfall", activities = { 10 } })
        addPlayer(2, { name = "Inside", area = "The Deadmines", activities = { 10 } })
        addPlayer(3, { name = "Local", area = "Durotar", activities = { 10 } })
        addPlayer(4, { name = "Elsewhere", area = "Ashenvale", activities = { 10 } })
        Core.Invalidate()
        local rows = Core.Collect()
        Core.Annotate(rows)
        local f = baseFilters()
        local out = {}
        for _, r in ipairs(Core.Sort(Core.Filter(rows, f), "zone", false)) do out[#out + 1] = r.name end
        eq(table.concat(out, ","), "Inside,Atwest,Local,Elsewhere", "in the dungeon sorts above near it")
        f.nearDungeon = true
        out = {}
        for _, r in ipairs(Core.Sort(Core.Filter(rows, f), "zone", false)) do out[#out + 1] = r.name end
        eq(table.concat(out, ","), "Inside,Atwest", "Near the dungeon only keeps [in]")
        slash("")
        eq(tagFor("Inside"), "[in]", "the [in] tag")
    end

    do
        -- The Zone column, its tags, the sort and the filter checkbox.
        start()
        W.zone = "Durotar"
        W.activities[10].mapID, W.activities[12].mapID = 36, 43 -- Deadmines, Wailing Caverns
        W.mapNames = { [1436] = "Westfall", [1429] = "Elwynn Forest", [1431] = "Duskwood", [1411] = "Durotar" }
        addPlayer(1, { name = "Atwest", area = "Westfall", activities = { 10 } })
        addPlayer(2, { name = "Local", area = "Durotar", activities = { 10 } })
        addPlayer(3, { name = "Elsewhere", area = "Ashenvale", activities = { 10 } })
        addPlayer(4, { name = "Nozone", activities = { 10 } })
        slash("")
        local B = ns.Browser
        local f = B.GetFrame()
        local function tagOf(name) local fr = rowFor(name); return fr.tag:GetText(), fr.zone:GetText() end
        local tag, zone = tagOf("Atwest")
        eq(tag, "[D]", "near the dungeon: tag")
        eq(zone, "Westfall", "and the zone")
        tag, zone = tagOf("Local")
        eq(tag, "[here]", "in my zone: tag")
        tag, zone = tagOf("Elsewhere")
        eq(tag, "", "far: no tag")
        eq(zone, "Ashenvale", "far: the zone")
        tag, zone = tagOf("Nozone")
        eq(tag .. zone, "", "unknown zone: empty")
        local zoneHeader
        for _, h in ipairs(f.headers) do if h.key == "zone" then zoneHeader = h end end
        check(zoneHeader ~= nil, "a Zone column header")
        zoneHeader.scripts.OnClick(zoneHeader)
        local names = {}
        for _, r in ipairs(B.GetShown()) do names[#names + 1] = r.name end
        eq(table.concat(names, ","), "Atwest,Local,Elsewhere,Nozone", "Zone header: dungeon, me, rest, unknown last")
        eq(ns.GetDB().sortKey, "zone", "the sort is saved")
        f.nearDungeon.scripts.OnClick(f.nearDungeon)
        eq(#B.GetShown(), 1, "Near the dungeon only hides the rest")
        eq(ns.GetDB().filters.nearDungeon, true, "and is saved")
        eq(f.count:GetText(), "1 shown (3 hidden by filters)", "the count says so")
        slash("clear")
        eq(#B.GetShown(), 4, "Clear filters shows them again")
    end

    do
        start()
        addPlayer(1, { name = "Tanky", level = 30, class = "WARRIOR", tank = true, dps = false })
        addPlayer(2, { name = "Healy", level = 40, class = "PRIEST", healer = true, dps = false })
        addGroup(3, { members = { { "Lead", 33, "MAGE", "DAMAGER" }, { "B", 33, "MAGE", "DAMAGER" } },
            counts = { TANK_REMAINING = 1, HEALER_REMAINING = 0, DAMAGER_REMAINING = 1 } })
        slash("")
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
        for _, fr in ipairs(T.frames) do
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
        for _, fr in ipairs(T.frames) do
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

        -- The window stays under the game's popups (the role check popup is
        -- DIALOG).
        eq(f:GetFrameStrata(), "HIGH", "Huddle's window sits under the game's popups")

        -- Role Check: shown in a group, usable by the leader or an assistant.
        ns.Refresh()
        eq(f.roleCheck:IsShown(), false, "no Role Check when solo")
        eq(Core.RoleCheck(), false, "no role check when solo")
        W.inGroup = true
        ns.Refresh()
        eq(f.roleCheck:IsShown(), true, "Role Check shows in a group")
        eq(f.roleCheck.enabled, false, "greyed out unless leading")
        eq(rawget(f.roleCheck, "tip"), "Only the group leader or an assistant can start a role check.", "and says why")
        f.roleCheck.scripts.OnClick(f.roleCheck)
        eq(W.rolePolls, nil, "a greyed-out Role Check starts nothing")
        W.assistant = true
        ns.Refresh()
        eq(f.roleCheck.enabled, true, "an assistant can start one")
        W.assistant, W.leader = false, true
        ns.Refresh()
        eq(f.roleCheck.enabled, true, "the leader can start one")
        eq(rawget(f.roleCheck, "tip"), "Ask everyone in your group to pick their role.", "and it says what it does")
        f.roleCheck.scripts.OnClick(f.roleCheck)
        eq(W.rolePolls, 1, "Role Check starts the game's role check")
        for _, grouped in ipairs({ false, true }) do
            for _, lead in ipairs({ false, true }) do
                for _, assist in ipairs({ false, true }) do
                    W.inGroup, W.leader, W.assistant = grouped, lead, assist
                    eq(Core.RoleCheckWhyNot() == nil, Core.CanRoleCheck(), "role check reason agrees")
                end
            end
        end
        -- A new leader: the button follows without anything else happening.
        W.inGroup, W.leader, W.assistant = true, false, false
        ns.Refresh()
        eq(f.roleCheck.enabled, false, "not leading: greyed out")
        W.leader = true
        fire("PARTY_LEADER_CHANGED")
        runTimers()
        eq(f.roleCheck.enabled, true, "made leader: Role Check lights up")
        W.inGroup, W.leader, W.rolePolls = false, false, nil
        ns.Refresh()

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
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        runTimers()
        eq(f.searchButton.enabled, true, "enabled once results arrive")

        -- PERF-01: results are read once; scrolling, selecting and the clock
        -- repaint from the cache. A result update re-reads only that result.
        B.Render()
        W.resultReads = 0
        B.Render()
        eq(W.resultReads, 0, "a second render reads nothing")
        local body
        for _, fr in ipairs(T.frames) do if fr.scripts.OnMouseWheel then body = fr end end
        body.scripts.OnMouseWheel(body, -1)
        row1.scripts.OnClick(row1, "LeftButton")
        eq(W.resultReads, 0, "scrolling and selecting read nothing")
        W.results[1].info.comment = "changed"
        fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
        runTimers()
        eq(W.resultReads, 1, "an updated result is read again on its own")
        eq(B.GetShown()[1] ~= nil, true, "list still there")
        W.resultReads = 0
        fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        runTimers()
        eq(W.resultReads, 3, "new results: every result read again")
        -- The "Listed" clock: a 15 s ticker while open, no per-frame OnUpdate.
        check(f.scripts.OnUpdate == nil, "no OnUpdate on the window")
        check(ticker() ~= nil and not ticker().cancelled and ticker().every == 15, "ticker runs while open")
        W.results[2].info.age = 60
        Core.Invalidate()
        B.Render()
        W.now = W.now + 120
        local healyRow
        for _, fr in ipairs(T.frames) do if rawget(fr, "row") and fr.row.name == "Healy" then healyRow = fr end end
        ticker().fn()
        eq(healyRow.age.text, Core.FormatAge(180), "age counts on from when it was read")
        -- A lockdown that starts and ends with no event is noticed by the tick.
        W.lockdown = true
        ticker().fn()
        eq(#B.GetShown(), 0, "lockdown noticed by the clock tick")
        W.lockdown = false
        ticker().fn()
        eq(#B.GetShown() > 0, true, "and its end")
        -- Ages read at different times still compare: one result updates later.
        W.results[1].info.age, W.results[2].info.age = 100, 100
        Core.Invalidate()
        B.Render()
        W.now = W.now + 600
        W.results[1].info.age = 700 -- the same listing, read 10 minutes on
        fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
        runTimers()
        local rowsNow = Core.Collect()
        local byId = {}
        for _, r in ipairs(rowsNow) do byId[r.id] = r end
        eq(Core.Age(byId[1]), Core.Age(byId[2]), "same listing time after a single update")
        -- A secret result ID from an event drops the cache instead of erroring.
        local okSecret = pcall(Core.Invalidate, SECRET)
        eq(okSecret, true, "secret result id handled")
        -- UX-09: names and the search box use the game's font (every script).
        eq((healyRow.name:GetFont()), STANDARD_TEXT_FONT, "player names in the game's font")
        eq((f.search:GetFont()), STANDARD_TEXT_FONT, "search box in the game's font")

        -- During lockdown every search-result field is secret (opaque here, as
        -- in the client): reading a result directly must not error.
        W.lockdown = true
        local okRead, row = pcall(Core.ReadResult, 1)
        check(okRead, "reading a result during lockdown doesn't error: " .. tostring(row))
        eq(row, nil, "and gives no row")
        -- Collecting during lockdown reads nothing at all.
        local readsBefore = W.resultReads
        local okCollect = pcall(Core.Collect)
        check(okCollect and W.resultReads == readsBefore, "collecting during lockdown reads no result")
        W.lockdown = false

        -- Lockdown empties the list and says why.
        W.lockdown = true
        B.Render()
        eq(#B.GetShown(), 0, "nothing shown during lockdown")
        check(f.empty:GetText():find("boss fights"), "says why")
        W.lockdown = false
        B.Render()
        B.Hide()
        eq(B.IsShown(), false, "closes")
        check(ticker().cancelled, "ticker stops when closed")
        W.resultReads = 0
        fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
        runTimers()
        eq(W.resultReads, 0, "nothing read while the window is closed")
    end

    ---------------------------------------------------------------------------
    -- Menus and tooltips (Q14): the shared mock's recording MenuUtil (so
    -- tests can click entries) and GameTooltip (which keeps its lines).
    ---------------------------------------------------------------------------

    local entry = function(label) return T.menuEntry(label) end

    do
        start()
        T.recordMenus()
        addPlayer(1, { name = "Tanky", level = 30, class = "WARRIOR", tank = true, dps = false, activities = { 10 } })
        addGroup(3, { members = { { "Lead", 33, "MAGE", "DAMAGER" }, { "Zap", 34, "PRIEST", "HEALER" } }, mood = 3,
            comment = "chill run", counts = { TANK_REMAINING = 1, HEALER_REMAINING = 0, DAMAGER_REMAINING = 1 } })
        slash("")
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
        eq(T.menu()[1].label, "Any", "activity menu starts with Any")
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
        for _, fr in ipairs(T.frames) do
            if rawget(fr, "label") and fr.label.text == "Options" and fr.scripts.OnClick then gear = fr end
        end
        check(gear ~= nil, "found the Options button")
        gear.scripts.OnClick(gear)
        eq(T.menu()[1].kind, "title", "options menu opens with a title")
        local radios = {}
        for _, e in ipairs(T.menu()) do if e.kind == "radio" then radios[#radios + 1] = e end end
        check(#radios >= 2, "panel modes offered")
        -- R2.4: the hide mode is offered in Huddle's own window too.
        local hideRadio = entry("Close it and open nothing")
        check(hideRadio ~= nil and hideRadio.kind == "radio", "the hide mode offered in the Options menu")
        local mode = ns.GetDB().mode
        hideRadio.click()
        eq(ns.GetDB().mode, "hide", "picking it sets the hide mode")
        check(hideRadio.isOn(), "and shows as picked")
        ns.GetDB().mode = mode
        gear.scripts.OnClick(gear)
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
        for _, fr in ipairs(T.frames) do
            if rawget(fr, "row") and fr.row.name == "Tanky" then tankRow = fr end
            if rawget(fr, "row") and fr.row.name == "Lead" then groupRow = fr end
        end
        tankRow.scripts.OnClick(tankRow, "RightButton")
        eq(T.menu()[1].label, "Tanky", "row menu titled with the name")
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
        local tip = T.tooltip
        groupRow.scripts.OnEnter(groupRow)
        local all = tip:Text()
        check(all:find("Lead | Level 33", 1, true), "tooltip names the leader and level")
        check(all:find("Group of 2", 1, true), "tooltip gives the group size")
        check(all:find("chill run", 1, true), "tooltip quotes the note")
        check(all:find("* Lead", 1, true) and all:find("Zap", 1, true), "tooltip lists the members, leader marked")
        check(all:find("Looking for: Tank", 1, true), "tooltip says which roles the group wants")
        check(all:find("The Deadmines", 1, true), "tooltip names the dungeon")
        -- A secret full name: the dungeon line falls back to the short name.
        W.activities[10].fullName = SECRET
        local okTip = pcall(groupRow.scripts.OnEnter, groupRow)
        check(okTip, "a secret dungeon full name doesn't break the tooltip")
        local secretTip = tip:Text()
        check(secretTip:find("Deadmines", 1, true) and not secretTip:find("The Deadmines", 1, true),
            "a secret dungeon full name: the tooltip shows the short name")
        W.activities[10].fullName = "The Deadmines"
        groupRow.scripts.OnEnter(groupRow)
        check(all:find("Listed ", 1, true), "tooltip says how long it has been listed")
        check(all:find(ns.Core.MoodName(3), 1, true), "tooltip gives the group's mood")
        check(tip:IsShown() and tip.owner == groupRow, "and the tooltip shows, on the row")
        tankRow.scripts.OnEnter(tankRow)
        all = tip:Text()
        check(all:find("Can play: Tank", 1, true), "solo tooltip lists the roles")
        check(all:find("Double-click to whisper", 1, true), "and how to whisper")
        tankRow.row.self = true
        tankRow.scripts.OnEnter(tankRow)
        tankRow.row.self = nil
        check(not tip:Text():find("Double-click", 1, true), "no whisper hint on your own row")
        tankRow.scripts.OnLeave(tankRow)
        eq(tip:IsShown(), false, "the tooltip hides when the pointer leaves")

        -- A search that never answers lets the button work again after 6 s; a
        -- newer search's own timer decides, not the older one's.
        local delays = {}
        local realAfter = C_Timer.After
        C_Timer.After = function(delay, fn) delays[#delays + 1] = delay; realAfter(delay, fn) end
        f.searchButton.scripts.OnClick(f.searchButton)
        eq(f.searchButton.enabled, false, "searching")
        eq(delays[#delays], 6, "gives the answer six seconds")
        T.advance(3)
        f.searchButton.scripts.OnClick(f.searchButton) -- a newer search
        T.advance(3.5) -- the older search's six seconds are up
        eq(f.searchButton.enabled, false, "the older search's timer leaves the newer one alone")
        T.advance(3) -- and the newer one's
        eq(f.searchButton.enabled, true, "the button works again when no answer comes")
        C_Timer.After = realAfter
        B.Hide()
    end

    ---------------------------------------------------------------------------
    -- Meeting the game's panel
    ---------------------------------------------------------------------------

    do
        start()
        local tab = gamePanel()
        check(ns.blizzardButton ~= nil, "a Huddle button on the game's panel")
        local B = ns.Browser
        local db = ns.GetDB()

        -- replace
        db.mode = "replace"
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        eq(LFGParentFrame:GetAlpha(), 0, "replace: the game's panel is see-through until its tab is known (no flash)")
        runTimers()
        eq(LFGParentFrame:IsShown(), false, "replace: the game's panel closes")
        eq(LFGParentFrame:GetAlpha(), 1, "and is solid again for next time")
        eq(B.IsShown(), true, "replace: Huddle opens")
        -- Combat starting before the look a frame later: the panel stays,
        -- drawn (never open, see-through and taking clicks).
        B.Hide()
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        W.combat = true
        runTimers()
        eq(LFGParentFrame:IsShown(), true, "combat began: the panel stays open")
        eq(LFGParentFrame:GetAlpha(), 1, "combat began: and is drawn")
        W.combat = false
        LFGParentFrame:Hide(); LFGBrowseFrame:Hide()
        -- The game's panel wanted (its own button) before the look: drawn.
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        ns.showBlizzard = true
        runTimers()
        eq(LFGParentFrame:GetAlpha(), 1, "the game's panel asked for: drawn")
        LFGParentFrame:Hide(); LFGBrowseFrame:Hide()
        -- Another addon's alpha on the panel is kept.
        LFGParentFrame:SetAlpha(0.8)
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        runTimers()
        eq(LFGParentFrame:GetAlpha(), 0.8, "another addon's alpha is put back")
        LFGParentFrame:SetAlpha(1)
        B.Hide()
        LFGBrowseFrame:Hide()
        -- Open as before for the toggle below.
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        runTimers()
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
        eq(LFGParentFrame:GetAlpha(), 1, "who tab: and is drawn")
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
        eq(tab.shown, 2, "browse tab opened")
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

        -- hide (R2.4): the panel closes and nothing opens; Huddle still
        -- opens on its own, and "the game's panel" still opens it.
        ns.SetMode("hide")
        eq(db.mode, "hide", "hide: saved")
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        runTimers()
        eq(LFGParentFrame:IsShown(), false, "hide: the game's panel closes")
        eq(B.IsShown(), false, "hide: Huddle stays closed")
        LFGBrowseFrame:Hide()
        ns.Toggle()
        eq(B.IsShown(), true, "hide: the key binding still opens Huddle")
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        runTimers()
        eq(B.IsShown(), true, "hide: an open Huddle is left open")
        B.Hide()
        LFGBrowseFrame:Hide()
        ns.OpenBlizzardPanel(2)
        runTimers()
        eq(LFGParentFrame:IsShown(), true, "hide: the game's panel opens when asked for by name")
        LFGParentFrame:Hide(); LFGBrowseFrame:Hide()
        LFGParentFrame.selectedTab = 3
        LFGParentFrame:Show()
        runTimers()
        eq(LFGParentFrame:IsShown(), true, "hide: the Who tab is left alone")
        LFGParentFrame:Hide()
        LFGParentFrame.selectedTab = 2
        W.combat = true
        LFGParentFrame:Show(); LFGBrowseFrame:Show()
        runTimers()
        eq(LFGParentFrame:IsShown(), true, "hide: left alone in combat")
        W.combat = false
        LFGParentFrame:Hide(); LFGBrowseFrame:Hide()
        slash("mode hide")
        eq(db.mode, "hide", "/huddle mode hide")
        db.mode = "off"

        -- Hooked only once.
        local hooks = #LFGParentFrame.hooks.OnShow
        local framesBefore = #T.frames
        local ran = false
        ns.host:OnReady(function() ran = true end)
        T.login()
        check(ran, "the host runs queued OnReady callbacks at login")
        if not build.isFathom then
            check(#T.frames > framesBefore, "the standalone host warms up its fonts at login")
        end
        eq(#LFGParentFrame.hooks.OnShow, hooks, "hooks the panel only once")
    end

    ---------------------------------------------------------------------------
    -- Listing yourself
    ---------------------------------------------------------------------------

    do
        start()
        gamePanel()
        T.login()
        W.groupSize = 1
        -- The game's note box, on its listing tab.
        local commentHome = T.newObject("Frame", nil, LFGListingFrame)
        T.newObject("Frame", "LFGListingComment", commentHome)
        LFGListingComment.EditBox = T.newObject("EditBox", nil, LFGListingComment)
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
        eq(LFGListingComment:GetParent(), page.noteHolder, "the game's note box moves into the page")

        -- Level suggestions: a plain range shows; a secret one counts as none.
        local function wcRow()
            for _, r in ipairs(L.GetRows()) do if r.id == 12 then return r end end
        end
        W.activities[12].minLevelSuggestion, W.activities[12].maxLevelSuggestion = 20, 35
        L.Render()
        eq(wcRow().levels:GetText(), "20-35", "a dungeon row shows its level range")
        W.activities[12].minLevelSuggestion = SECRET
        local okLv = pcall(L.Render)
        check(okLv, "a secret minimum level doesn't break the page")
        eq(wcRow() and wcRow().levels:GetText(), "", "a secret minimum level: no range")
        W.activities[12].minLevelSuggestion, W.activities[12].maxLevelSuggestion = 20, SECRET
        okLv = pcall(L.Render)
        check(okLv, "a secret maximum level doesn't break the page")
        eq(wcRow() and wcRow().levels:GetText(), "20+", "a secret maximum level counts as none: the minimum only")
        W.activities[12].minLevelSuggestion = SECRET
        okLv = pcall(L.Render)
        check(okLv, "both levels secret don't break the page")
        eq(wcRow() and wcRow().levels:GetText(), "", "both levels secret: no range")
        W.activities[12].minLevelSuggestion, W.activities[12].maxLevelSuggestion = nil, nil
        L.Render()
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
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
        eq(L.IsOpen(), false, "listed: back to the list")
        eq(f.browse:IsShown(), true, "list page shows again")
        eq(LFGListingComment:GetParent(), commentHome, "note box handed back")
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
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)

        -- Remove it.
        L.Open()
        page.remove.scripts.OnClick(page.remove)
        eq(W.removed, 1, "removes the listing")
        W.entry = nil
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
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
        eq(f.roleCheck:IsShown(), true, "Role Check shows on the listing page in a group")
        local _, _, _, statusX = page.status:GetPoint(1)
        eq(statusX, ns.Browser.kit.PAD + f.roleCheck:GetWidth() + 10, "the status line moves over for Role Check")
        local _, rightOf = page.status:GetPoint(2)
        eq(rightOf, page.post, "and stops at the List button")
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
        ns.Refresh()
        local _, _, _, soloX = page.status:GetPoint(1)
        eq(soloX, ns.Browser.kit.PAD, "solo: the status line is back at the edge")

        -- Lockdown: nothing changes.
        W.lockdown = true
        ns.Refresh()
        eq(page.post.enabled, false, "can't list during lockdown")
        W.lockdown = false

        -- A refused call says so instead of erroring.
        C_LFGList.CreateListing = function() error("blocked") end
        ns.Refresh()
        page.post.scripts.OnClick(page.post)
        check(W.printed[#W.printed]:find("game's panel"), "blocked call points to the game's panel")
        eq(L.IsOpen(), true, "page stays open")

        -- The game's own listing tab opening takes the note box back.
        L.Open()
        eq(LFGListingComment:GetParent(), page.noteHolder, "box borrowed")
        eq(LFGListingComment:GetHeight(), 50, "box keeps its width, fits the holder's height")
        local onShow = LFGListingFrame.hooks.OnShow and LFGListingFrame.hooks.OnShow[1]
        check(onShow ~= nil, "the game's listing tab is hooked")
        LFGListingFrame:Show()
        eq(L.IsOpen(), false, "the game's listing tab closes Huddle's page")
        eq(LFGListingComment:GetParent(), commentHome, "box handed back to the game")
        eq(LFGListingComment:GetPoint(1), "BOTTOM", "box anchors restored")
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
        eq(LFGListingComment:GetParent(), page.noteHolder, "and the box comes to Huddle")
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
        eq(LFGListingComment:GetParent(), page.noteHolder, "box borrowed")
        L.Close()
        LFGListingFrame:Hide()
        LFGListingFrame.IsVisible = function(self) return self.shown end
        db.mode = "replace"
        -- In combat the game's tab keeps it.
        W.combat = true
        LFGListingFrame:Show()
        L.Open()
        eq(LFGListingComment:GetParent(), commentHome, "not borrowed while the game shows it")
        check(page.noteMissing:GetText():find("combat"), "says it comes back after combat")
        L.Close()
        LFGListingFrame:Hide()
        W.combat = false
        -- In combat it isn't borrowed either.
        W.combat = true
        L.Open()
        eq(LFGListingComment:GetParent(), commentHome, "not borrowed in combat")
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
        T.advance(7) -- earlier posts' give-up timers
        C_LFGList.CreateListing = function(data) W.created[#W.created + 1] = data; return true end
        draft.mood, draft.roles = 2, { dps = true }
        ns.Refresh()
        page.post.scripts.OnClick(page.post)
        T.advance(3)
        W.entry = { activityIDs = { 10 }, generalPlaystyle = 2, newPlayerFriendly = false, voiceMode = 0 }
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
        L.Open()
        page.post.scripts.OnClick(page.post)
        T.advance(3.5) -- the first post's six seconds are up
        eq(page.post.enabled, false, "old timer doesn't re-enable the button mid-post")
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        L.Open()
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        eq(L.IsOpen(), true, "someone else's update leaves the page open")
        W.entry = nil
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        T.advance(7)

        -- The box comes back after combat without reopening.
        L.Close()
        W.combat = true
        L.Open()
        eq(LFGListingComment:GetParent(), commentHome, "combat: not borrowed")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED")
        runTimers()
        eq(LFGListingComment:GetParent(), page.noteHolder, "borrowed once combat ends")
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
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        L.Close()
        draft.categoryID, draft.picks = 2, { [10] = true }

        -- Closing the window hands the note box back and resets the page.
        B.Hide()
        eq(L.IsOpen(), false, "closing the window closes the page")
        eq(LFGListingComment:GetParent(), commentHome, "note box handed back on close")
        B.Show()
        eq(f.browse:IsShown(), true, "reopens on the list")
        B.Hide()

        -- /huddle list
        slash("list")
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

    ---------------------------------------------------------------------------
    -- Your listing and applicants during chat lockdown (Q8): the game hands
    -- out GetActiveEntryInfo, GetApplicantInfo and the applicants' member
    -- info as secrets then (SecretInChatMessagingLockdown).
    ---------------------------------------------------------------------------

    do
        start()
        gamePanel()
        T.login()
        W.groupSize = 1
        W.entry = { activityIDs = { 10, 12 }, generalPlaystyle = 3, newPlayerFriendly = true, voiceMode = 0, duration = 1800 }
        W.applicants[1] = { info = { applicantID = 1, applicationStatus = "applied", numMembers = 1, comment = "hi", isNew = true },
            members = { { name = "Asker", class = "MAGE", level = 30, dps = true } } }
        W.applicantOrder = { 1 }
        W.lockdown = true

        -- What the game hands out.
        local e = C_LFGList.GetActiveEntryInfo()
        check(Secret.is(e.generalPlaystyle) and Secret.is(e.activityIDs[1]), "the active entry is secret in lockdown")
        check(Secret.is(C_LFGList.GetApplicantInfo(1).comment), "an applicant is secret in lockdown")
        check(Secret.is((C_LFGList.GetApplicantMemberInfo(1, 1))), "an applicant's member info is secret in lockdown")

        -- Your listing reads as "listed, details hidden", without an error.
        local ok, listing = pcall(Core.ActiveListing)
        check(ok, "reading your listing in lockdown doesn't error: " .. T.show(listing))
        eq(ok and listing and listing.locked, true, "your listing reads as locked")
        -- The level filter reads the active entry without asking about
        -- lockdown first: a listed dungeon it can't read isn't kept.
        W.activities[12].minLevelSuggestion = 40 -- too high at level 30
        Core.ClearCache()
        local okActs, acts = pcall(Core.Activities, 2)
        check(okActs, "the level filter copes with a secret active entry: " .. T.show(acts))
        eq(okActs and table.concat(acts, ","), "11,10", "a listed dungeon it can't read follows the level rule")
        W.lockdownTables = true -- the activity list secret as a whole
        Core.ClearCache()
        okActs, acts = pcall(Core.Activities, 2)
        eq(okActs and table.concat(acts, ","), "11,10", "a wholly secret activity list is skipped too")
        W.lockdownTables = false
        W.lockdown = false
        Core.ClearCache()
        eq(table.concat(Core.Activities(2), ","), "11,10,12", "out of lockdown your listed dungeon stays")

        -- Secret fields with no lockdown reported (as the game may do at the
        -- edges of one): read as missing, never compared.
        W.entry = { activityIDs = { Secret.new(10) }, generalPlaystyle = Secret.new(2),
            newPlayerFriendly = Secret.new(true), voiceMode = Secret.new(0), duration = Secret.new(1800) }
        ok, listing = pcall(Core.ActiveListing)
        check(ok, "secret entry fields don't error: " .. T.show(listing))
        check(ok and listing and #listing.activities == 0 and listing.mood == nil and listing.newPlayer == false,
            "and read as unknown")
        W.entry = { activityIDs = { 10, 12 }, generalPlaystyle = 3, newPlayerFriendly = true, voiceMode = 0, duration = 1800 }
        W.activities[12].minLevelSuggestion = nil
        Core.ClearCache()

        -- The window and the listing page in lockdown.
        local B, L = ns.Browser, ns.Listing
        local db = ns.GetDB()
        db.categoryID = 2
        db.filters.activities = { [11] = true }
        addPlayer(5, { name = "Solo" })
        W.lockdown = true
        local okEvents = pcall(function()
            fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
            fire("LFG_LIST_APPLICANT_LIST_UPDATED")
            fire("LFG_LIST_APPLICANT_UPDATED", 1)
            runTimers()
        end)
        check(okEvents, "listing and applicant events in lockdown don't error")
        check(pcall(B.Show), "the window opens in lockdown")
        local f = B.GetFrame()
        eq(f.listButton.label:GetText(), "Your listing", "the header still says you're listed")
        eq(#B.GetShown(), 0, "no results shown in lockdown")
        check(f.empty:GetText():find("boss fights", 1, true), "and says why")
        check(pcall(L.Open), "the listing page opens in lockdown")
        local page, draft = L.GetPage(), L.GetDraft()
        eq(page.post.enabled, false, "can't change your listing in lockdown")
        check(page.status:GetText():find("boss fights", 1, true), "and the page says why")
        eq(page.post.label:GetText(), "Update listing", "the button still knows you're listed")
        eq(draft.picks[11], true, "the draft isn't filled from hidden values")
        eq(draft.picks[10], nil, "nothing read from the secret entry")

        -- Lockdown ends: the listing reads again.
        W.lockdown = false
        L.Close()
        fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        runTimers()
        L.Open()
        check(draft.picks[10] and draft.picks[12], "the draft comes from your listing again")
        eq(draft.mood, 3, "with its mood")
        eq(page.status:GetText(), "Listed for Deadmines and 1 more.", "the page says what you're listed for")
        L.Close()
        B.Hide()
    end

    ---------------------------------------------------------------------------
    -- The Huddle flag on the game's browse tab (Q14)
    ---------------------------------------------------------------------------

    do
        start()
        gamePanel(true)
        local flag = ns.blizzardButton
        check(flag ~= nil and flag:GetParent() == LFGBrowseFrame, "a flag on the game's browse tab")
        local anchor = flag.points[#flag.points]
        check(anchor[1] == "RIGHT" and anchor[2] == LFGBrowseFrame.OptionsButton and anchor[3] == "LEFT",
            "just left of the tab's gear")
        local icon = flag.children[1]
        eq(icon.texture, ns.UI.LOGO, "showing Huddle's logo")
        eq(icon.alpha, 0.8, "a little faded")

        -- Hovering it: a tooltip that says what it opens.
        local tip = T.tooltip
        T.hover(flag)
        eq(tip.owner, flag, "the tooltip is the flag's")
        eq(tip.anchor, "ANCHOR_LEFT", "to its left")
        eq(tip.lines[1], "Huddle", "titled Huddle")
        eq(tip.lines[2], "Open the Looking For Group list with filters and sorting.", "says what it opens")
        eq(#tip.lines, 2, "and nothing else")
        eq(tip:IsShown(), true, "and shows")
        eq(icon.alpha, 1, "the flag lights up")
        flag.scripts.OnLeave(flag)
        eq(tip:IsShown(), false, "leaving it hides the tooltip")
        eq(icon.alpha, 0.8, "and the flag fades again")

        -- Clicking it opens Huddle; in combat the game's panel stays.
        ns.GetDB().mode = "off"
        LFGVanilla_ShowFrame(2)
        runTimers()
        W.combat = true
        local hid = W.hidPanels or 0
        flag:Click()
        eq(ns.Browser.IsShown(), true, "the flag opens Huddle in combat")
        eq(W.hidPanels or 0, hid, "and leaves the game's panel alone")
        W.combat = false
        ns.Browser.Hide()
        flag:Click()
        eq(ns.Browser.IsShown(), true, "and out of combat")
        eq(LFGParentFrame:IsShown(), false, "closing the game's panel")
        ns.Browser.Hide()

        -- A browse tab without the gear: the flag sits in its top corner.
        start()
        gamePanel(false)
        anchor = ns.blizzardButton.points[#ns.blizzardButton.points]
        check(anchor[1] == "TOPRIGHT" and anchor[2] == LFGBrowseFrame and anchor[3] == "TOPRIGHT",
            "no gear: in the tab's top right corner")
    end
end

for _, build in ipairs(BUILDS) do suite(build) end
T.done("huddle")

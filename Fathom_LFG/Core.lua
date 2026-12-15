-- Huddle core: reads the Looking For Group search results that the game
-- already has (C_LFGList), turns each into a plain row, and filters and sorts
-- the rows. No frames here, so it can be tested on its own.
--
-- Safety on the modern client:
-- * Search results are secret while chat messaging is locked down (boss
--   fights, rated content). We don't read them then, and we drop any row whose
--   fields come back secret.
-- * C_LFGList.Search wants a hardware event, so it is only ever called from a
--   click (the Search button or a pick in the Category / Dungeon menus).
-- * Invites and whispers use the same calls as the game's own panel
--   (C_PartyInfo.InviteUnit, ChatFrameUtil.SendTell). "Ask to join" for a
--   group is Huddle's own, via C_PartyInfo.RequestInviteFromUnit.

local _, ns = ...

local Core = {}
ns.Core = Core

local ROLE_ORDER = { "tank", "healer", "dps" }
Core.ROLE_ORDER = ROLE_ORDER

-- The game's "mood" of a listing (Enum.LFGEntryGeneralPlaystyle).
Core.MOODS = {
    { value = 1, fallback = "Learning" },
    { value = 2, fallback = "Relaxed" },
    { value = 3, fallback = "Competitive" },
    { value = 4, fallback = "Carry Offered" },
}

function Core.MoodName(value)
    if not value or value == 0 then return nil end
    local text = _G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. value]
    if type(text) == "string" and text ~= "" then return text end
    for _, m in ipairs(Core.MOODS) do
        if m.value == value then return m.fallback end
    end
    return nil
end

-- The nine classes of the original game, shown in the class filter even when
-- nobody of that class is listed right now.
Core.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function Core.ClassName(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    if names and names[class] then return names[class] end
    return class and (class:sub(1, 1) .. class:sub(2):lower()) or "?"
end

local isSecret = ns.host:Secret().IsSecret
Core.IsSecret = isSecret

-- True while the game hides search results from addons.
function Core.Locked()
    local chat = C_ChatInfo
    if chat and chat.InChatMessagingLockdown then
        local ok, locked = pcall(chat.InChatMessagingLockdown)
        if ok and isSecret(locked) then return true end
        if ok and locked then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Activities (dungeons, raids, quests ...)
---------------------------------------------------------------------------

local activityCache = {}
local activityNames = {} -- plain dungeon names for Core.Near (below)

function Core.ActivityInfo(id)
    if activityCache[id] == nil then
        local info = C_LFGList.GetActivityInfoTable(id)
        activityCache[id] = info or false
    end
    return activityCache[id] or nil
end

-- A text or number field of an activity as plain, or nil: a secret value,
-- or one of the wrong kind or empty, is no value at all.
local function plainText(v)
    if isSecret(v) or type(v) ~= "string" or v == "" then return nil end -- secret-ok: checked first
    return v
end
local function plainNumber(v)
    if isSecret(v) or type(v) ~= "number" then return 0 end -- secret-ok: checked first
    return v
end
function Core.ActivityNumber(id, field)
    local info = Core.ActivityInfo(id)
    return info and plainNumber(info[field]) or 0
end
function Core.ActivityText(id, field)
    local info = Core.ActivityInfo(id)
    return info and plainText(info[field]) or nil
end

function Core.ActivityName(id)
    local info = Core.ActivityInfo(id)
    if not info then return "?" end
    return plainText(info.shortName) or plainText(info.fullName) or "?"
end

-- Lists of categories and activities change only when the game says so
-- (availability update, level up, the suggested-level setting), so they are
-- kept until Core.ClearCache().
local cache = {}

function Core.ClearCache()
    cache = {}
    activityNames = {}
end

-- Categories that have at least one activity: { {id=, name=}, ... }.
function Core.Categories()
    if cache.categories then return cache.categories end
    local out = {}
    local ids = C_LFGList.GetAvailableCategories and C_LFGList.GetAvailableCategories() or {}
    for _, id in ipairs(ids) do
        if #Core.Activities(id) > 0 then
            local info = C_LFGList.GetLfgCategoryInfo(id)
            out[#out + 1] = { id = id, name = info and info.name or ("Category " .. id) }
        end
    end
    cache.categories = out
    return out
end

function Core.HasCategory(id)
    for _, c in ipairs(Core.Categories()) do
        if c.id == id then return true end
    end
    return false
end

local function orderedActivities(list)
    local copy = {}
    for i, id in ipairs(list) do copy[i] = id end
    table.sort(copy, function(a, b)
        local oa, ob = Core.ActivityNumber(a, "orderIndex"), Core.ActivityNumber(b, "orderIndex")
        if oa ~= ob then return oa < ob end
        local na, nb = Core.ActivityName(a), Core.ActivityName(b)
        if na ~= nb then return na < nb end
        return a < b
    end)
    return copy
end

-- Activities in a category the way the game's panel lists them (it hides
-- dungeons far from your level unless "ignore suggested level" is set).
-- Same rule as LFGUtil_GetFilteredActivities, for when the game's panel
-- (load on demand) isn't loaded yet.
local function levelFiltered(list)
    if GetCVarBool and GetCVarBool("disableSuggestedLevelActivityFilter") then return list end
    local level = UnitLevel("player") or 0
    local active = C_LFGList.GetActiveEntryInfo and C_LFGList.GetActiveEntryInfo()
    local listed = {}
    -- Secret while chat is locked down: then nothing counts as listed.
    local activeIDs = active and not isSecret(active.activityIDs) and active.activityIDs -- secret-ok: checked first
    if type(activeIDs) == "table" then
        for _, id in ipairs(activeIDs) do
            if not isSecret(id) then listed[id] = true end
        end
    end
    local out = {}
    for _, id in ipairs(list) do
        local info = Core.ActivityInfo(id)
        local minL, maxL = Core.ActivityNumber(id, "minLevelSuggestion"), Core.ActivityNumber(id, "maxLevelSuggestion")
        local tooLow = info and minL > 0 and minL > level
        local tooHigh = info and maxL > 0 and maxL < level
        if listed[id] or not (tooLow or tooHigh) then out[#out + 1] = id end
    end
    return out
end

function Core.Activities(categoryID)
    if not categoryID or categoryID == 0 then return {} end
    cache.activities = cache.activities or {}
    if cache.activities[categoryID] then return cache.activities[categoryID] end
    local list
    if LFGUtil_GetFilteredActivities then
        local ok, res = pcall(LFGUtil_GetFilteredActivities, categoryID)
        if ok and type(res) == "table" then list = res end
    end
    if not list then
        list = levelFiltered((C_LFGList.GetAvailableActivities and C_LFGList.GetAvailableActivities(categoryID)) or {})
    end
    list = orderedActivities(list)
    cache.activities[categoryID] = list
    return list
end

-- Drops picked activities that aren't offered in the category any more (out
-- of level range, or another category), so they can't hide every row.
function Core.PrunePicks(picked, categoryID)
    -- An empty list means the game hasn't sent it yet; keep the picks.
    if #Core.Activities(categoryID) == 0 then return end
    local keep = {}
    for _, id in ipairs(Core.Activities(categoryID)) do keep[id] = true end
    for id in pairs(picked) do
        if not keep[id] then picked[id] = nil end
    end
end

-- The category to search when none has been picked yet: Dungeons if there.
function Core.DefaultCategory()
    local cats = Core.Categories()
    for _, c in ipairs(cats) do
        if c.id == 2 then return 2 end
    end
    return cats[1] and cats[1].id or nil
end

---------------------------------------------------------------------------
-- Search
---------------------------------------------------------------------------

-- Asks the server for listings. Call only from a click (hardware event).
-- `picked` is a set {activityID = true}; empty means every activity in the
-- category, as the game's panel does.
function Core.Search(categoryID, picked)
    if not categoryID or categoryID == 0 then return false, "Pick a category first." end
    if Core.Locked() then return false, "Looking For Group is locked right now (boss fight or rated content)." end
    local ids = {}
    for _, id in ipairs(Core.Activities(categoryID)) do
        if picked and picked[id] then ids[#ids + 1] = id end
    end
    if #ids == 0 then ids = Core.Activities(categoryID) end
    Core.Invalidate() -- the old results go
    C_LFGList.Search(categoryID, 0, 0, nil, false, nil, ids)
    return true
end

---------------------------------------------------------------------------
-- Reading results
---------------------------------------------------------------------------

-- Fields below the first secret check are read only outside chat lockdown
-- (Core.Collect / Core.Members check Core.Locked first), but each is still
-- checked with isSecret so a stray secret can't reach a boolean test.
local function bool(v)
    if isSecret(v) then return false end
    return v and true or false
end

local AREA_MAX = 64
local NBSP = "\194\160" -- a no-break space (UTF-8)

-- Spaces and no-break spaces off both ends.
local function trimSpace(s)
    local changed = true
    while changed do
        changed = false
        local t = s:gsub("^%s+", ""):gsub("%s+$", "")
        if t:sub(1, 2) == NBSP then t = t:sub(3) end
        if t:sub(-2) == NBSP then t = t:sub(1, -3) end
        if t ~= s then s, changed = t, true end
    end
    return s
end

-- The leader's zone text, from another player's client: text only, no
-- control characters or "|" (game markup), at most AREA_MAX bytes (cut at a
-- character boundary), or nil when it is missing, empty or not text.
local function cleanArea(v)
    if isSecret(v) or type(v) ~= "string" then return nil end -- secret-ok: checked first
    local s = trimSpace(v:gsub("[%c|]", ""))
    if #s > AREA_MAX then
        s = s:sub(1, AREA_MAX)
        -- Drop a UTF-8 character that the cut left half there.
        local i = #s
        while i > 1 and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
        local lead = s:byte(i)
        local need = lead >= 0xF0 and 4 or lead >= 0xE0 and 3 or lead >= 0xC0 and 2 or 1
        if i + need - 1 > #s then s = s:sub(1, i - 1) end
        s = trimSpace(s)
    end
    if s == "" then return nil end
    return s
end
Core.CleanArea = cleanArea

-- One search result as a plain table, or nil if it can't be read.
function Core.ReadResult(id)
    local result = C_LFGList.GetSearchResultInfo(id)
    if not result then return nil end
    if isSecret(result.leaderName) or isSecret(result.numMembers) or isSecret(result.isDelisted)
        or isSecret(result.activityIDs) or isSecret(result.hasSelf) then -- secret-ok: checked first
        return nil
    end
    local size = result.numMembers or 1 -- secret-ok: checked first
    local solo = size <= 1
    local who
    if solo then
        who = C_LFGList.GetSearchResultPlayerInfo(id, 1)
    else
        who = C_LFGList.GetSearchResultLeaderInfo(id)
    end
    local area = who and cleanArea(who.areaName)
    if who and (isSecret(who.level) or isSecret(who.classFilename) or isSecret(who.name)) then who = nil end -- secret-ok: checked first

    local row = {
        id = id,
        name = result.leaderName or (who and who.name) or nil, -- secret-ok: checked first
        level = who and who.level or nil, -- secret-ok: checked first
        class = who and who.classFilename or nil, -- secret-ok: checked first
        area = area, -- the leader's zone, or nil when unknown
        areaLower = area and area:lower() or nil,
        solo = solo,
        size = size,
        mood = (not isSecret(result.generalPlaystyle)) and result.generalPlaystyle or nil, -- secret-ok: checked first
        comment = (not isSecret(result.comment)) and result.comment or "", -- secret-ok: checked first
        age = (not isSecret(result.age)) and result.age or nil, -- secret-ok: checked first
        delisted = bool(result.isDelisted),
        self = bool(result.hasSelf),
        newPlayer = bool(result.newPlayerFriendly),
        activities = result.activityIDs or {}, -- secret-ok: checked first
        roles = { tank = false, healer = false, dps = false },
        classes = {},
    }
    if row.mood == 0 then row.mood = nil end
    if not row.name or row.name == "" then return nil end
    -- When it was listed, on our clock: ages read at different times compare.
    if row.age then row.listedAt = GetTime() - row.age end
    row.nameLower = row.name:lower()

    if solo then
        local r = who and who.lfgRoles -- secret-ok: checked first
        if not isSecret(r) and r then
            row.roles.tank, row.roles.healer, row.roles.dps = bool(r.tank), bool(r.healer), bool(r.dps)
        end
        if row.class then row.classes[row.class] = true end
    else
        -- For a group, "roles" are the open spots.
        local counts = C_LFGList.GetSearchResultMemberCounts(id)
        if counts and not (isSecret(counts.TANK_REMAINING) or isSecret(counts.HEALER_REMAINING)
            or isSecret(counts.DAMAGER_REMAINING)) then -- secret-ok: checked first
            row.roles.tank = (counts.TANK_REMAINING or 0) > 0 -- secret-ok: checked first
            row.roles.healer = (counts.HEALER_REMAINING or 0) > 0 -- secret-ok: checked first
            row.roles.dps = (counts.DAMAGER_REMAINING or 0) > 0 -- secret-ok: checked first
            row.counts = counts
        end
        for i = 1, math.min(size, 40) do
            local member = C_LFGList.GetSearchResultPlayerInfo(id, i)
            if member and not isSecret(member.classFilename) and member.classFilename then -- secret-ok: checked first
                row.classes[member.classFilename] = true -- secret-ok: checked first
            end
        end
        if row.class then row.classes[row.class] = true end
    end

    -- Keep only readable activity IDs (they become cache keys).
    local acts = {}
    for _, a in ipairs(row.activities) do
        if not isSecret(a) then acts[#acts + 1] = a end
    end
    row.activities = acts
    local max = 0
    for _, a in ipairs(acts) do
        local ainfo = Core.ActivityInfo(a)
        local players = ainfo and Core.ActivityNumber(a, "maxNumPlayers") or 0
        if players > max then max = players end
    end
    row.max = max > 0 and max or nil
    if #acts == 1 then
        row.activity = Core.ActivityName(acts[1])
    elseif #acts > 1 then
        row.activity = ("%d activities"):format(#acts)
    else
        row.activity = ""
    end
    -- (Both names secret: the text is unusable, so it is left empty.)
    if type(row.activity) ~= "string" or isSecret(row.activity) then row.activity = "" end -- secret-ok: checked first
    row.activityLower = row.activity:lower()
    return row
end

-- A dungeon's name as a zone name may spell it: lower case, without a
-- "(Heroic)" style note or a " - ..." tail, and without a leading "the".
local function plainName(text)
    local t = text:lower():gsub("%b()", ""):gsub("%s+%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return (t:gsub("^the%s+", ""))
end

-- The plain names of an activity (full and short), or an empty list.
local function namesOf(id)
    local info = Core.ActivityInfo(id)
    local kept = activityNames[id]
    if kept and kept.info == info then return kept.set end
    local set = {}
    if info then
        -- A plain loop: a missing fullName must not hide the shortName.
        local function add(v)
            if type(v) == "string" and not isSecret(v) and v ~= "" then -- secret-ok: checked first
                local n = plainName(v)
                if n ~= "" then set[n] = true end
            end
        end
        add(info.fullName)
        add(info.shortName)
        -- On the Classic clients the game also names the instance's zone
        -- ("Upper Blackrock Spire", "Temple of Ahn'Qiraj").
        local map = info.mapID
        if GetRealZoneText and type(map) == "number" and not isSecret(map) then -- secret-ok: checked first
            local ok, zone = pcall(GetRealZoneText, map)
            -- A client that ignores the argument answers with your own zone:
            -- that is no dungeon name.
            local own = GetRealZoneText()
            if ok and plainText(zone) and not (plainText(own) and plainName(own) == plainName(zone)) then add(zone) end
        end
    end
    activityNames[id] = { info = info, set = set }
    return set
end

-- How near the leader is, from zone names only (the game gives no position):
-- "in" when the zone is the dungeon itself (the zone text is the dungeon's
-- name, maybe with a note such as "(Heroic)"), "dungeon" when it is the zone
-- of one of the listing's dungeon entrances or next to it, "here" when it is
-- the zone you are in, nil when none or unknown. In beats near, near beats
-- here. `here` is GetRealZoneText(), read once by the caller. The only place
-- that decides; if areaName turns out to be a subzone, change it here.
function Core.Near(row, here)
    local zone = row.areaLower
    if not zone then return nil end
    local plain = plainName(zone)
    local near
    for _, a in ipairs(row.activities) do
        if plain ~= "" and namesOf(a)[plain] then return "in" end
        local info = Core.ActivityInfo(a)
        local map = info and info.mapID
        if not near and type(map) == "number" and not isSecret(map) then -- secret-ok: checked first
            local set = ns.Zones.NearDungeon(map)
            if set and set[zone] then near = "dungeon" end
        end
    end
    if near then return near end
    if type(here) == "string" and not isSecret(here) and here ~= "" and here:lower() == zone then -- secret-ok: checked first
        return "here"
    end
    return nil
end

local NEAR_RANK = { ["in"] = "1", dungeon = "2", here = "3" }

-- Works out row.near (and the key the Zone sort uses) for every row, once.
-- Call before Filter and Sort whenever the rows or your zone may have changed.
function Core.Annotate(rows)
    local here = GetRealZoneText and GetRealZoneText()
    if isSecret(here) then here = nil end
    for _, row in ipairs(rows) do
        local near = Core.Near(row, here)
        row.near = near
        row.zoneKey = row.areaLower and ((near and NEAR_RANK[near] or "4") .. row.areaLower) or nil
    end
end

-- The people in a listing (for the tooltip): { {name, level, class, role}, ... }.
function Core.Members(id, size)
    local out = {}
    if Core.Locked() then return out end
    for i = 1, math.min(size or 1, 40) do
        local member = C_LFGList.GetSearchResultPlayerInfo(id, i)
        if member and not (isSecret(member.name) or isSecret(member.level) or isSecret(member.classFilename)) and member.name then -- secret-ok: checked first
            out[#out + 1] = { name = member.name, level = member.level, class = member.classFilename,
                role = (not isSecret(member.assignedRole)) and member.assignedRole or nil, leader = bool(member.isLeader) } -- secret-ok: checked first
        end
    end
    return out
end

-- Every result we can read: rows, total found (or nil and why).
-- Rows are read once and kept until the results change: Core.Invalidate()
-- on a new search or results, Core.Invalidate(id) when one result updates.
-- Callers must not change the returned list (Filter makes a new one).
local cachedRows, cachedTotal
function Core.Collect()
    if Core.Locked() then
        cachedRows = nil
        return nil, "locked"
    end
    if cachedRows then return cachedRows, cachedTotal end
    local get = C_LFGList.GetFilteredSearchResults or C_LFGList.GetSearchResults
    local total, results = get()
    local rows = {}
    for _, id in ipairs(results or {}) do
        local row = Core.ReadResult(id)
        if row then rows[#rows + 1] = row end
    end
    cachedRows, cachedTotal = rows, total or #rows
    return cachedRows, cachedTotal
end

-- Forget the read rows (all, or just result id, which is read again now).
function Core.Invalidate(id)
    if isSecret(id) then id = nil end -- an event argument; drop everything
    if not id then ns.Zones.Reset() end -- new results: look the zone names up again
    if id and cachedRows then
        for i, row in ipairs(cachedRows) do
            if row.id == id then
                local fresh = not Core.Locked() and Core.ReadResult(id)
                if fresh then cachedRows[i] = fresh else table.remove(cachedRows, i) end
                return
            end
        end
        -- Not in the list (the game's filter may have left it out, or it
        -- couldn't be read): read everything again next time, which is rare.
    end
    cachedRows = nil
end

-- How long a row has been listed, counted on from when it was read.
function Core.Age(row)
    if not row.listedAt then return nil end
    return GetTime() - row.listedAt
end

---------------------------------------------------------------------------
-- Filters
---------------------------------------------------------------------------

local function anyTrue(set)
    if not set then return false end
    for _, on in pairs(set) do
        if on then return true end
    end
    return false
end
Core.AnyTrue = anyTrue

-- Does a row pass the filters? f = {show, minLevel, maxLevel, roles, moods,
-- classes, activities, text, hideDelisted, nearDungeon}. Your own listing always shows.
function Core.Matches(row, f, text)
    if row.self then return true end
    if f.hideDelisted and row.delisted then return false end
    if f.show == "players" and not row.solo then return false end
    if f.show == "groups" and row.solo then return false end

    if f.minLevel or f.maxLevel then
        if not row.level then return false end
        if f.minLevel and row.level < f.minLevel then return false end
        if f.maxLevel and row.level > f.maxLevel then return false end
    end

    if anyTrue(f.roles) then
        local ok = false
        for _, r in ipairs(ROLE_ORDER) do
            if f.roles[r] and row.roles[r] then ok = true end
        end
        if not ok then return false end
    end

    if anyTrue(f.moods) and not (row.mood and f.moods[row.mood]) then return false end

    if anyTrue(f.classes) then
        local ok = false
        for class in pairs(row.classes) do
            if f.classes[class] then ok = true end
        end
        if not ok then return false end
    end

    if anyTrue(f.activities) then
        local ok = false
        for _, id in ipairs(row.activities) do
            if f.activities[id] then ok = true end
        end
        if not ok then return false end
    end

    if f.nearDungeon and row.near ~= "dungeon" and row.near ~= "in" then return false end

    text = text or Core.FilterText(f)
    if text ~= "" then
        local hay = row.hay
        if not hay then
            -- Built once per row, the first time a text filter needs it.
            hay = (row.name .. "\n" .. (row.comment or "") .. "\n" .. (row.activity or "")):lower()
            for _, id in ipairs(row.activities) do
                hay = hay .. "\n" .. Core.ActivityName(id):lower()
                local info = Core.ActivityInfo(id)
                local full = info and plainText(info.fullName)
                if full then hay = hay .. "\n" .. full:lower() end
            end
            row.hay = hay
        end
        if not hay:find(text, 1, true) then return false end
    end
    return true
end

-- The search text as matched: lower case, trimmed.
function Core.FilterText(f)
    return f.text and f.text:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
end

function Core.Filter(rows, f)
    local out = {}
    local text = Core.FilterText(f)
    for _, row in ipairs(rows) do
        if Core.Matches(row, f, text) then out[#out + 1] = row end
    end
    return out
end

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------

local function roleRank(row)
    for i, r in ipairs(ROLE_ORDER) do
        if row.roles[r] then return i end
    end
    return 4
end

-- Sort keys and how to read each from a row (nil sorts last either way).
Core.SORT_KEYS = {
    name = function(r) return r.nameLower end,
    level = function(r) return r.level end,
    class = function(r) return r.class and Core.ClassName(r.class):lower() or nil end,
    role = function(r) local k = roleRank(r); return k < 4 and k or nil end,
    dungeon = function(r) return r.activity ~= "" and r.activityLower or nil end,
    -- In the dungeon, near it, in my zone, the rest, then by zone name; no
    -- zone sorts last. Needs Core.Annotate first.
    zone = function(r) return r.zoneKey end,
    mood = function(r) return r.mood end,
    size = function(r) return r.size end,
    age = function(r) return r.listedAt and -r.listedAt end, -- older = larger
}

-- Sorts in place. Your own listing first, delisted ones last, then by key;
-- ties go by name.
function Core.Sort(rows, key, desc)
    local get = Core.SORT_KEYS[key] or Core.SORT_KEYS.age
    table.sort(rows, function(a, b)
        if a.self ~= b.self then return a.self end
        if a.delisted ~= b.delisted then return b.delisted end
        local va, vb = get(a), get(b)
        if va ~= vb then
            if va == nil then return false end
            if vb == nil then return true end
            if desc then return va > vb end
            return va < vb
        end
        local na, nb = a.nameLower, b.nameLower
        if na ~= nb then return na < nb end
        return a.id < b.id
    end)
    return rows
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

-- You lead your group or assist in it (a secret answer counts as no).
local function leadsOrAssists()
    local l, a = UnitIsGroupLeader("player"), UnitIsGroupAssistant("player")
    if not isSecret(l) and l then return true end
    return not isSecret(a) and a and true or false
end

local function canLead()
    return not IsInGroup() or leadsOrAssists()
end

-- Invite a solo player (like the game's Group Invite button).
function Core.CanInvite(row)
    return row ~= nil and row.solo and not row.self and not row.delisted and canLead() and true or false
end

-- Ask a group's leader for an invite (we're not in a group).
function Core.CanAskToJoin(row)
    return row ~= nil and not row.solo and not row.self and not row.delisted and not IsInGroup()
        and C_PartyInfo ~= nil and C_PartyInfo.RequestInviteFromUnit ~= nil
end

function Core.CanWhisper(row)
    return row ~= nil and not row.self and row.name ~= nil
end

-- Why a greyed-out action can't be used ("whisper", "invite" or "join"),
-- for its tooltip; nil when it can.
function Core.WhyNot(kind, row)
    if not row then return "Pick someone in the list first." end
    if row.self then return "That's you." end
    if kind == "whisper" then
        if not row.name then return "Their name isn't known yet." end
        return nil
    end
    if row.delisted then return "They're no longer listed." end
    if kind == "invite" then
        if not row.solo then return "That's a group: use Ask to join." end
        if not canLead() then return "Only the group leader or an assistant can invite." end
        return nil
    end
    if row.solo then return "That's a player: use Group Invite." end
    if IsInGroup() then return "Leave your group first to ask to join another." end
    if not (C_PartyInfo and C_PartyInfo.RequestInviteFromUnit) then return "This game version can't ask to join." end
    return nil
end

-- Role check (the game's Role Check button on its own listing tab): asks
-- everyone in your group to pick their role. Like the game's, only the
-- leader or an assistant can start one.
function Core.CanRoleCheck()
    return IsInGroup() and leadsOrAssists() and InitiateRolePoll ~= nil and true or false
end

-- Why the role check button is greyed out, for its tooltip; nil when it
-- can be used.
function Core.RoleCheckWhyNot()
    if not IsInGroup() then return "Join or start a group first." end
    if not InitiateRolePoll then return "This game version can't start a role check." end
    if not leadsOrAssists() then
        return "Only the group leader or an assistant can start a role check."
    end
    return nil
end

function Core.RoleCheck()
    if not Core.CanRoleCheck() then return false end
    InitiateRolePoll()
    return true
end

function Core.Invite(row)
    if not Core.CanInvite(row) then return false end
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(row.name)
    else
        InviteUnit(row.name)
    end
    return true
end

function Core.AskToJoin(row)
    if not Core.CanAskToJoin(row) then return false end
    C_PartyInfo.RequestInviteFromUnit(row.name)
    return true
end

function Core.Whisper(row)
    if not Core.CanWhisper(row) then return false end
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(row.name)
    elseif ChatFrame_SendTell then
        ChatFrame_SendTell(row.name)
    else
        return false
    end
    return true
end

---------------------------------------------------------------------------
-- Your own listing (list yourself or your group)
--
-- Same calls as the game's "List yourself" tab: C_LFGList.CreateListing,
-- UpdateListing and RemoveListing, and C_LFGListRoles.SetRoles for a solo
-- player's roles. They want a hardware event, so they are only called from a
-- click. The note isn't ours to set: the game reads it from its own note box
-- (see Listing.lua), never from addon code.
---------------------------------------------------------------------------

local function maxActivities()
    local c = Constants and Constants.LFGConstsExposed
    return c and c.GROUP_FINDER_MAX_ACTIVITY_CAPACITY or 16
end
Core.MaxActivities = maxActivities

-- Your own party or raid (not an instance group from a queue).
function Core.InHomeGroup()
    return IsInGroup(LE_PARTY_CATEGORY_HOME) and true or false
end

-- Solo players list themselves; in a group only the leader lists it.
function Core.CanEditListing()
    return not Core.InHomeGroup() or UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME) and true or false
end

-- Categories you can list in. Categories where the game picks the activities
-- itself and wants a note (autoChooseActivity) are left to the game's panel.
function Core.CanListInCategory(id)
    if not id or not Core.HasCategory(id) then return false end
    local info = C_LFGList.GetLfgCategoryInfo(id)
    return not (info and info.autoChooseActivity)
end

function Core.ListingCategories()
    local out = {}
    for _, c in ipairs(Core.Categories()) do
        if Core.CanListInCategory(c.id) then out[#out + 1] = c end
    end
    return out
end

function Core.DefaultListingCategory()
    local def = Core.DefaultCategory()
    if Core.CanListInCategory(def) then return def end
    local cats = Core.ListingCategories()
    return cats[1] and cats[1].id or nil
end

function Core.HasListing()
    return C_LFGList.HasActiveEntryInfo ~= nil and C_LFGList.HasActiveEntryInfo() and true or false
end

local function plain(v)
    if isSecret(v) then return nil end
    return v
end

-- Your current listing: { activities = {id, ...}, mood =, newPlayer =,
-- voiceMode =, duration = }, { locked = true } while the game hides it, or nil.
function Core.ActiveListing()
    if not Core.HasListing() then return nil end
    if Core.Locked() then return { locked = true, activities = {} } end
    local ok, e = pcall(C_LFGList.GetActiveEntryInfo)
    if not ok or type(e) ~= "table" then return nil end
    local out = { activities = {} }
    for _, id in ipairs(plain(e.activityIDs) or {}) do
        if not isSecret(id) then out.activities[#out.activities + 1] = id end
    end
    out.mood = plain(e.generalPlaystyle)
    if out.mood == 0 then out.mood = nil end
    out.newPlayer = plain(e.newPlayerFriendly) and true or false
    out.voiceMode = plain(e.voiceMode)
    out.duration = plain(e.duration)
    return out
end

-- Picked activities as a sorted list.
function Core.PickedList(picks)
    local out = {}
    for id, on in pairs(picks or {}) do
        if on then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

local function groupSize()
    if not Core.InHomeGroup() then return 1 end
    return GetNumGroupMembers and GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) or 1
end

-- Can this draft be listed? draft = { picks = {id = true}, mood =, roles =
-- {tank=, healer=, dps=}, newPlayer = }. Returns true, or false and why.
function Core.CheckListing(draft)
    if Core.Locked() then return false, "You can't change your listing during boss fights or rated content." end
    local listed = Core.HasListing()
    if not Core.CanEditListing() then
        return false, listed and "Only your group's leader can change the listing."
            or "Only your group's leader can list the group."
    end
    local ids = Core.PickedList(draft.picks)
    if #ids == 0 then return false, "Pick at least one dungeon." end
    if #ids > maxActivities() then return false, ("Pick at most %d dungeons."):format(maxActivities()) end
    if not draft.mood then return false, "Pick a mood." end
    if Core.InHomeGroup() then
        local size = groupSize()
        for _, id in ipairs(ids) do
            local max = Core.ActivityNumber(id, "maxNumPlayers")
            if max > 0 and max <= size then
                return false, ("Your group is already full for %s."):format(Core.ActivityName(id))
            end
        end
    else
        local r = draft.roles or {}
        if not (r.tank or r.healer or r.dps) then return false, "Pick at least one role." end
    end
    return true
end

local function voiceNone()
    return Enum and Enum.LFGEntryVoiceMode and Enum.LFGEntryVoiceMode.None or 0
end

-- Creates your listing, or updates the one you have. Call only from a click.
function Core.PostListing(draft)
    local ok, why = Core.CheckListing(draft)
    if not ok then return false, why end
    if not Core.InHomeGroup() and C_LFGListRoles and C_LFGListRoles.SetRoles then
        local r = draft.roles
        C_LFGListRoles.SetRoles({ tank = r.tank and true or false, healer = r.healer and true or false,
            dps = r.dps and true or false })
    end
    if SetCVar then SetCVar("lfgNewPlayerFriendly", draft.newPlayer and "1" or "0") end
    local listing = Core.ActiveListing()
    local data = {
        activityIDs = Core.PickedList(draft.picks),
        newPlayerFriendly = draft.newPlayer and true or false,
        generalPlaystyle = draft.mood,
        voiceMode = listing and listing.voiceMode or voiceNone(),
    }
    local call = listing and C_LFGList.UpdateListing or C_LFGList.CreateListing
    local done, res = pcall(call, data)
    if not done then return false, "The game didn't let Huddle list you. Use the game's panel instead (Options)." end
    if res == false then return false, "The game didn't accept the listing. Try again in a moment." end
    return true
end

function Core.RemoveListing()
    if not Core.HasListing() or not Core.CanEditListing() then return false end
    C_LFGList.RemoveListing()
    return true
end

-- "3m", "1h 05m"
function Core.FormatAge(seconds)
    if not seconds then return "" end
    if seconds < 60 then return "<1m" end
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. "m" end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

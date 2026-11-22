-- Rallypoint core: reads the Looking For Group search results that the game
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
--   group is Rallypoint's own, via C_PartyInfo.RequestInviteFromUnit.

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

local function isSecret(v)
    return issecretvalue ~= nil and v ~= nil and issecretvalue(v) and true or false
end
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

function Core.ActivityInfo(id)
    if activityCache[id] == nil then
        local info = C_LFGList.GetActivityInfoTable(id)
        activityCache[id] = info or false
    end
    return activityCache[id] or nil
end

function Core.ActivityName(id)
    local info = Core.ActivityInfo(id)
    if not info then return "?" end
    if info.shortName and info.shortName ~= "" then return info.shortName end
    return info.fullName or "?"
end

-- Lists of categories and activities change only when the game says so
-- (availability update, level up, the suggested-level setting), so they are
-- kept until Core.ClearCache().
local cache = {}

function Core.ClearCache()
    cache = {}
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
        local ia, ib = Core.ActivityInfo(a), Core.ActivityInfo(b)
        local oa, ob = ia and ia.orderIndex or 0, ib and ib.orderIndex or 0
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
    for _, id in ipairs(active and active.activityIDs or {}) do listed[id] = true end
    local out = {}
    for _, id in ipairs(list) do
        local info = Core.ActivityInfo(id)
        local tooLow = info and (info.minLevelSuggestion or 0) > 0 and info.minLevelSuggestion > level
        local tooHigh = info and (info.maxLevelSuggestion or 0) > 0 and info.maxLevelSuggestion < level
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
    if Core.Locked() then return false, "Group finder is locked right now (boss fight or rated content)." end
    local ids = {}
    for _, id in ipairs(Core.Activities(categoryID)) do
        if picked and picked[id] then ids[#ids + 1] = id end
    end
    if #ids == 0 then ids = Core.Activities(categoryID) end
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

-- One search result as a plain table, or nil if it can't be read.
function Core.ReadResult(id)
    local info = C_LFGList.GetSearchResultInfo(id)
    if not info then return nil end
    if isSecret(info.leaderName) or isSecret(info.numMembers) or isSecret(info.isDelisted)
        or isSecret(info.activityIDs) or isSecret(info.hasSelf) then
        return nil
    end
    local size = info.numMembers or 1
    local solo = size <= 1
    local who
    if solo then
        who = C_LFGList.GetSearchResultPlayerInfo(id, 1)
    else
        who = C_LFGList.GetSearchResultLeaderInfo(id)
    end
    if who and (isSecret(who.level) or isSecret(who.classFilename) or isSecret(who.name)) then who = nil end

    local row = {
        id = id,
        name = info.leaderName or (who and who.name) or nil,
        level = who and who.level or nil,
        class = who and who.classFilename or nil,
        solo = solo,
        size = size,
        mood = (not isSecret(info.generalPlaystyle)) and info.generalPlaystyle or nil,
        comment = (not isSecret(info.comment)) and info.comment or "",
        age = (not isSecret(info.age)) and info.age or nil,
        delisted = bool(info.isDelisted),
        self = bool(info.hasSelf),
        newPlayer = bool(info.newPlayerFriendly),
        activities = info.activityIDs or {},
        roles = { tank = false, healer = false, dps = false },
        classes = {},
    }
    if row.mood == 0 then row.mood = nil end
    if not row.name or row.name == "" then return nil end

    if solo then
        local r = who and who.lfgRoles
        if r then
            row.roles.tank, row.roles.healer, row.roles.dps = bool(r.tank), bool(r.healer), bool(r.dps)
        end
        if row.class then row.classes[row.class] = true end
    else
        -- For a group, "roles" are the open spots.
        local counts = C_LFGList.GetSearchResultMemberCounts(id)
        if counts and not isSecret(counts.TANK_REMAINING) then
            row.roles.tank = (counts.TANK_REMAINING or 0) > 0
            row.roles.healer = (counts.HEALER_REMAINING or 0) > 0
            row.roles.dps = (counts.DAMAGER_REMAINING or 0) > 0
            row.counts = counts
        end
        for i = 1, math.min(size, 40) do
            local m = C_LFGList.GetSearchResultPlayerInfo(id, i)
            if m and m.classFilename and not isSecret(m.classFilename) then
                row.classes[m.classFilename] = true
            end
        end
        if row.class then row.classes[row.class] = true end
    end

    local acts = row.activities
    local max = 0
    for _, a in ipairs(acts) do
        local ainfo = Core.ActivityInfo(a)
        if ainfo and (ainfo.maxNumPlayers or 0) > max then max = ainfo.maxNumPlayers end
    end
    row.max = max > 0 and max or nil
    if #acts == 1 then
        row.activity = Core.ActivityName(acts[1])
    elseif #acts > 1 then
        row.activity = ("%d activities"):format(#acts)
    else
        row.activity = ""
    end
    return row
end

-- The people in a listing (for the tooltip): { {name, level, class, role}, ... }.
function Core.Members(id, size)
    local out = {}
    if Core.Locked() then return out end
    for i = 1, math.min(size or 1, 40) do
        local m = C_LFGList.GetSearchResultPlayerInfo(id, i)
        if m and m.name and not (isSecret(m.name) or isSecret(m.level) or isSecret(m.classFilename)) then
            out[#out + 1] = { name = m.name, level = m.level, class = m.classFilename,
                role = (not isSecret(m.assignedRole)) and m.assignedRole or nil, leader = m.isLeader and true or false }
        end
    end
    return out
end

-- Every result we can read: rows, total found (or nil and why).
function Core.Collect()
    if Core.Locked() then return nil, "locked" end
    local get = C_LFGList.GetFilteredSearchResults or C_LFGList.GetSearchResults
    local total, results = get()
    local rows = {}
    for _, id in ipairs(results or {}) do
        local row = Core.ReadResult(id)
        if row then rows[#rows + 1] = row end
    end
    return rows, total or #rows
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
-- classes, activities, text, hideDelisted}. Your own listing always shows.
function Core.Matches(row, f)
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

    local text = f.text and f.text:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    if text ~= "" then
        local hay = (row.name .. "\n" .. (row.comment or "") .. "\n" .. (row.activity or "")):lower()
        for _, id in ipairs(row.activities) do
            hay = hay .. "\n" .. Core.ActivityName(id):lower()
            local info = Core.ActivityInfo(id)
            if info and info.fullName then hay = hay .. "\n" .. info.fullName:lower() end
        end
        if not hay:find(text, 1, true) then return false end
    end
    return true
end

function Core.Filter(rows, f)
    local out = {}
    for _, row in ipairs(rows) do
        if Core.Matches(row, f) then out[#out + 1] = row end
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
    name = function(r) return r.name:lower() end,
    level = function(r) return r.level end,
    class = function(r) return r.class and Core.ClassName(r.class):lower() or nil end,
    role = function(r) local k = roleRank(r); return k < 4 and k or nil end,
    dungeon = function(r) return r.activity ~= "" and r.activity:lower() or nil end,
    mood = function(r) return r.mood end,
    size = function(r) return r.size end,
    age = function(r) return r.age end,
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
        local na, nb = a.name:lower(), b.name:lower()
        if na ~= nb then return na < nb end
        return a.id < b.id
    end)
    return rows
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

local function canLead()
    return not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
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

-- "3m", "1h 05m"
function Core.FormatAge(seconds)
    if not seconds then return "" end
    if seconds < 60 then return "<1m" end
    local m = math.floor(seconds / 60)
    if m < 60 then return m .. "m" end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

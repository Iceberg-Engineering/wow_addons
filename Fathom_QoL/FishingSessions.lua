-- Fathom_QoL: catch sessions for the fishing helper (roadmap 5.13). A
-- session starts at the first Fishing cast while a pole is equipped and
-- ends when the pole comes off (Fishing.lua tells this file both); each
-- keeps its casts and its catches, with where and when.
--
-- Kept in the module's account-wide settings (FathomDB.global.QoL.fishLog),
-- one list per character keyed "Name-Realm", oldest first, so the list
-- window can show every character's sessions. A session:
--   { start = t, last = t, stop = t (nil while open), casts = n,
--     places = { { mapID, zone, subzone }, ... },
--     catches = { { itemID, count, time, place, x, y }, ... } }
-- Times are time() seconds; place is an index into places; x and y are
-- the map position rounded to 3 decimals, left out where the game gives
-- none (instances). Item IDs, not links: names come from the item cache
-- when shown. Caps for the whole account: MAX_SESSIONS sessions and
-- MAX_CATCHES catches, the oldest sessions dropped first. Saved variables
-- are written only at reload and logout, so a crash loses what came after
-- the last one.

local _, ns = ...
local host = ns.host
local Secret = Fathom.Secret

local Log = {}
ns.FishLog = Log

Log.MAX_SESSIONS = 100
Log.MAX_CATCHES = 10000
-- After a reload or a logout a session carries on only if its last cast
-- or catch is this recent (and the pole is still on); otherwise it ends at
-- that last time, so a pole left on overnight makes no day-long session.
Log.CARRY_ON = 30 * 60

local current      -- this character's open session, or nil
local total        -- catches kept on the account, counted at first use

local function db() return host:GetDB() end

-- Every character's lists, made on first write.
function Log.Store()
    local d = db()
    local t = rawget(d, "fishLog")
    if type(t) ~= "table" then
        t = {}
        d.fishLog = t
    end
    return t
end

-- This character as "Name-Realm", or nil while the game won't say.
function Log.Me()
    local name = Secret.Plain((UnitFullName("player")))
    local realm = Secret.Plain(select(2, UnitFullName("player")))
    if type(realm) ~= "string" or realm == "" then
        realm = Secret.Plain(GetNormalizedRealmName and GetNormalizedRealmName() or nil)
    end
    if type(name) ~= "string" or name == "" then return nil end
    return name .. "-" .. (type(realm) == "string" and realm ~= "" and realm or "?")
end

local function mine(make)
    local me = Log.Me()
    if not me then return nil end
    local store = Log.Store()
    local list = store[me]
    if type(list) ~= "table" and make then
        list = {}
        store[me] = list
    end
    return type(list) == "table" and list or nil
end

local function catchesOf(s) return type(s) == "table" and type(s.catches) == "table" and s.catches or nil end

local function count()
    local n = 0
    for _, list in pairs(Log.Store()) do
        if type(list) == "table" then
            for _, s in ipairs(list) do
                local c = catchesOf(s)
                if c then n = n + #c end
            end
        end
    end
    return n
end

function Log.Total()
    if not total then total = count() end
    return total
end

-- Every session on the account: { char, list, index, session } each.
local function every()
    local out = {}
    for char, list in pairs(Log.Store()) do
        if type(list) == "table" then
            for i, s in ipairs(list) do
                if type(s) == "table" then out[#out + 1] = { char = char, list = list, index = i, session = s } end
            end
        end
    end
    return out
end

-- Drop the oldest session that isn't the open one. Returns false when
-- there is none.
local function dropOldest()
    local oldest
    for _, e in ipairs(every()) do
        if e.session ~= current and (not oldest or (e.session.start or 0) < (oldest.session.start or 0)) then
            oldest = e
        end
    end
    if not oldest then return false end
    local c = catchesOf(oldest.session)
    total = Log.Total() - (c and #c or 0)
    table.remove(oldest.list, oldest.index)
    if #oldest.list == 0 then Log.Store()[oldest.char] = nil end
    return true
end

-- How many sessions the account keeps (no tables built).
local function sessionCount()
    local n = 0
    for _, list in pairs(Log.Store()) do
        if type(list) == "table" then n = n + #list end
    end
    return n
end

-- The list of every session is built only when one has to go.
local function enforceCaps()
    while sessionCount() > Log.MAX_SESSIONS do
        if not dropOldest() then break end
    end
    while Log.Total() > Log.MAX_CATCHES do
        if not dropOldest() then
            -- Only the open session is left: its oldest catches go.
            local c = catchesOf(current)
            if not c or #c == 0 then break end
            table.remove(c, 1)
            total = total - 1
        end
    end
end

function Log.Current() return current end

-- At load, after login: this character's open session carries on when the
-- pole is still on and it was used within CARRY_ON; otherwise it ends at
-- its last time. poleOn: the same test as the key's.
function Log.Resume(poleOn)
    current = nil
    local list = mine(false)
    if not list then return nil end
    local now = time()
    for _, s in ipairs(list) do
        if type(s) == "table" and s.stop == nil then
            local last = tonumber(s.last) or tonumber(s.start) or now
            if poleOn and now - last < Log.CARRY_ON and not current then
                current = s
            else
                s.stop = last
            end
        end
    end
    return current
end

-- A Fishing cast with the pole on: a new session when none is open.
function Log.Cast()
    local now = time()
    if not current then
        local list = mine(true)
        if not list then return nil end
        current = { start = now, last = now, casts = 0, places = {}, catches = {} }
        list[#list + 1] = current
        enforceCaps()
    end
    current.casts = (current.casts or 0) + 1
    current.last = now
    return current
end

-- The pole came off: the open session ends now.
function Log.Stop()
    if not current then return end
    current.stop = time()
    current = nil
end

-- Where the player is now, as an index into the session's place list.
local function placeOf(s)
    local mapID = Secret.Number(C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local zone = Secret.Plain(GetRealZoneText and GetRealZoneText() or nil)
    local sub = Secret.Plain(GetSubZoneText and GetSubZoneText() or nil)
    if type(zone) ~= "string" then zone = "" end
    if type(sub) ~= "string" then sub = "" end
    s.places = type(s.places) == "table" and s.places or {}
    for i, p in ipairs(s.places) do
        if p[1] == mapID and p[2] == zone and p[3] == sub then return i, mapID end
    end
    s.places[#s.places + 1] = { mapID, zone, sub }
    return #s.places, mapID
end

local function round3(v) return math.floor(v * 1000 + 0.5) / 1000 end

-- The player's position on the map, or nil (instances give none; the
-- call can also be refused there).
local function position(mapID)
    if not (mapID and C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    pos = ok and Secret.Plain(pos) or nil
    if type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
    local x, y = pos:GetXY()
    x, y = Secret.Number(x), Secret.Number(y)
    if not x or not y or (x == 0 and y == 0) then return nil end
    return round3(x), round3(y)
end

-- One item looted from fishing (its loot slot cleared) while a session is
-- open.
function Log.Catch(itemID, quantity)
    if not current or type(itemID) ~= "number" then return nil end
    local now = time()
    local place, mapID = placeOf(current)
    local x, y = position(mapID)
    current.catches = catchesOf(current) or {}
    current.catches[#current.catches + 1] = { itemID, quantity or 1, now, place, x, y }
    current.last = now
    total = Log.Total() + 1
    enforceCaps()
    return current
end

---------------------------------------------------------------------------
-- For the list window
---------------------------------------------------------------------------

-- Sessions newest first, { char, session } each; char limits to one.
function Log.List(char)
    local out = {}
    for _, e in ipairs(every()) do
        if not char or e.char == char then out[#out + 1] = { char = e.char, session = e.session } end
    end
    table.sort(out, function(a, b) return (a.session.start or 0) > (b.session.start or 0) end)
    return out
end

function Log.Delete(session)
    for _, e in ipairs(every()) do
        if e.session == session then
            local c = catchesOf(session)
            total = Log.Total() - (c and #c or 0)
            table.remove(e.list, e.index)
            if #e.list == 0 then Log.Store()[e.char] = nil end
            if session == current then current = nil end
            return true
        end
    end
    return false
end

-- How long a session ran, in seconds (an open one: until now).
function Log.Length(s)
    local stop = s.stop or (s == current and time()) or s.last or s.start or 0
    return math.max(0, stop - (s.start or stop))
end

function Log.CatchCount(s)
    local c = catchesOf(s)
    return c and #c or 0
end

-- Fish per hour, or nil for a session under a minute.
function Log.PerHour(s)
    local secs = Log.Length(s)
    if secs < 60 then return nil end
    return Log.CatchCount(s) * 3600 / secs
end

-- The place with the most catches (the first on a tie), or the first place.
function Log.MainPlace(s)
    local places = type(s.places) == "table" and s.places or {}
    local seen, best, bestN = {}, nil, -1
    for _, c in ipairs(catchesOf(s) or {}) do
        local p = c[4]
        if p then seen[p] = (seen[p] or 0) + 1 end
    end
    for i in ipairs(places) do
        if (seen[i] or 0) > bestN then best, bestN = i, seen[i] or 0 end
    end
    return best and places[best] or nil
end

-- Each item caught and how many in all, most first.
function Log.Totals(s)
    local by, out = {}, {}
    for _, c in ipairs(catchesOf(s) or {}) do
        local id = c[1]
        if not by[id] then
            by[id] = { itemID = id, count = 0 }
            out[#out + 1] = by[id]
        end
        by[id].count = by[id].count + (c[2] or 1)
    end
    table.sort(out, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.itemID < b.itemID
    end)
    return out
end

-- For the tests: forget the counted total and the open session (a reload).
function Log.Forget()
    total, current = nil, nil
end

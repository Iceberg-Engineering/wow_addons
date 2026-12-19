-- A read-only view of PallyPower's blessing assignments for the group buff
-- reminder (Group.lua). PallyPower is another addon: Larder only reads what
-- it exposes (the PallyPower table and its two saved assignment tables),
-- never writes to it, calls nothing but its read-only GetSpellID, and sends
-- no addon messages. Nothing is read in combat. Anything unexpected (the
-- addon missing, a field of the wrong type, an error raised by a call, a
-- blessing number Larder doesn't know) answers "no assignment", and the
-- reminder falls back to its own rule.
--
-- PallyPower's numbers for blessings (Larder's own list in Group.lua says
-- which of them it can cast): 1 Wisdom, 2 Might, 3 Kings, 4 Salvation,
-- 5 Light, 6 Sanctuary, 7 Sacrifice, 8 Horn of Lordaeron.

local _, ns = ...

local PP = {}
ns.PallyPowerReader = PP

local LOWEST, HIGHEST = 1, 8

local function number(v)
    if type(v) ~= "number" or v ~= v then return nil end
    if v < LOWEST or v > HIGHEST or v % 1 ~= 0 then return nil end
    return v
end

-- pcall that gives back the results, or nothing on an error.
local function try(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

-- t[k] for a table that may be hostile (a metatable that errors).
local function get(t, k)
    if type(t) ~= "table" then return nil end
    return try(function() return t[k] end)
end

-- Is PallyPower there to read right now?
function PP.Present()
    return not InCombatLockdown() and type(_G.PallyPower) == "table"
end

-- The blessing PallyPower has this paladin cast on a member of this class
-- (the class file name, such as "WARRIOR") with this name, as the name form
-- PallyPower uses: GetUnitName(unit, true), a full name ("First Last") on
-- WoW Forever. A nil name asks for the class assignment only.
-- Returns the blessing's number (1 to 8), and true when it is a per-player
-- assignment (it wins over the class one); nil when there is none or
-- anything can't be trusted.
function PP.Assignment(classFile, name)
    if not PP.Present() then return nil end
    local pp = _G.PallyPower
    if type(classFile) ~= "string" then return nil end
    local classId = get(get(pp, "ClassToID"), classFile)
    if type(classId) ~= "number" or classId ~= classId then return nil end
    if name ~= nil and type(name) ~= "string" then name = nil end

    local me = get(pp, "player") -- this paladin's key in PallyPower's tables
    local normal, greater
    local getSpellID = get(pp, "GetSpellID")
    if type(getSpellID) == "function" then
        normal, greater = try(getSpellID, pp, classId, name)
    else
        -- The same two tables PallyPower reads, with this paladin's key.
        if type(me) ~= "string" then return nil end
        greater = get(get(get(_G, "PallyPower_Assignments"), me), classId)
        normal = get(get(get(get(_G, "PallyPower_NormalAssignments"), me), classId), name or false)
        if number(normal) == nil then normal = greater end
    end
    local blessing = number(normal)
    if not blessing then return nil end
    -- Per player: an entry for this name in the per-player table (it may
    -- hold the same blessing as the class), else a blessing that differs
    -- from the class one.
    local own = type(me) == "string" and name
        and get(get(get(get(_G, "PallyPower_NormalAssignments"), me), classId), name)
    return blessing, number(own) ~= nil or number(greater) ~= blessing
end

-- Has PallyPower given this paladin any assignment at all (a class or a
-- player, any blessing number from 1 to 8)? Found only through the same
-- reads as Assignment, so anything that can't be read answers false and the
-- reminder uses its own rule. The class numbers come from ClassToID; the
-- names of per-player assignments from the per-player table (bounded).
function PP.Managed()
    if not PP.Present() then return false end
    local pp = _G.PallyPower
    local map = get(pp, "ClassToID")
    if type(map) ~= "table" then return false end
    local files, n = {}, 0
    local ok = pcall(function()
        for file, id in pairs(map) do
            n = n + 1
            if n > 64 then return end
            if type(file) == "string" and type(id) == "number" then files[id] = file end
        end
    end)
    if not ok then return false end
    for _, file in pairs(files) do
        if PP.Assignment(file, nil) then return true end
    end
    local me = get(pp, "player")
    if type(me) ~= "string" then return false end
    local byClass = get(get(_G, "PallyPower_NormalAssignments"), me)
    if type(byClass) ~= "table" then return false end
    local found, seen = false, 0
    pcall(function()
        for id, names in pairs(byClass) do
            if type(names) == "table" and files[id] then
                for name in pairs(names) do
                    seen = seen + 1
                    if seen > 512 then return end
                    if type(name) == "string" and PP.Assignment(files[id], name) then
                        found = true
                        return
                    end
                end
            end
        end
    end)
    return found
end

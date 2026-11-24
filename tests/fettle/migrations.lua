-- Schema migrations and newer-file safety (roadmap R1.17, review SR-6).
local T = dofile("tests/lib/wow.lua")

-- Load Fettle as if it were at schema 3, with steps 2 and 3 registered
-- (they must be in place before ADDON_LOADED, as real steps are in DB.lua).
local function loadAt(schema, steps)
    local a = T.addon("Fettle")
    local load = a.load
    a.load = function()
        load()
        a.ns.DB.SCHEMA = schema
        for n, step in pairs(steps or {}) do a.ns.DB.MIGRATIONS[n] = step end
    end
    assert(T.doLoad("Fettle"))
    return a.ns
end
local function said(words)
    for _, line in ipairs(T.world.printed) do
        if line:find(words, 1, true) then return true end
    end
    return false
end

-- Steps run in order, once, on both files, before anything reads them.
local order = {}
T.world.sv.FettleDB = { version = 1, oldName = "x", profiles = { Default = {} } }
T.world.sv.FettleCharDB = { override = false, oldChar = 5 } -- from before character files had versions
local ns = loadAt(3, {
    [2] = {
        account = function(db) order[#order + 1] = "a2"; db.newName = db.oldName; db.oldName = nil end,
        char = function(db) order[#order + 1] = "c2"; db.newChar = db.oldChar; db.oldChar = nil end,
    },
    [3] = {
        account = function(db) order[#order + 1] = "a3:" .. tostring(db.newName) end,
        char = function(db) order[#order + 1] = "c3:" .. tostring(db.newChar) end,
    },
})
T.eq(table.concat(order, ","), "a2,a3:x,c2,c3:5", "steps run in order on each file")
T.eq(rawget(FettleDB, "version"), 3, "account file stamped")
T.eq(rawget(FettleCharDB, "version"), 3, "character file stamped")
T.eq(rawget(FettleDB, "newName"), "x", "account data migrated")
T.check(ns.DB.account == FettleDB, "the core reads the migrated file")
T.fire("PLAYER_LOGOUT")
T.eq(FettleDB.version, 3, "version kept at logout")
T.eq(FettleCharDB.version, 3, "character version kept at logout")
T.saveVariables("FettleDB", "FettleCharDB")

-- The next load runs nothing again.
T.reset()
local again = 0
loadAt(3, { [2] = { account = function() again = again + 1 end, char = function() again = again + 1 end },
    [3] = { account = function() again = again + 1 end } })
T.eq(again, 0, "an up-to-date file runs no steps")

-- A new install starts at the current schema and runs no steps.
T.reset()
T.world.sv.FettleDB, T.world.sv.FettleCharDB = nil, nil
local ran = 0
loadAt(3, { [2] = { account = function() ran = ran + 1 end, char = function() ran = ran + 1 end } })
T.eq(ran, 0, "nothing to migrate on a new install")
T.eq(rawget(FettleDB, "version"), 3, "new file at the current schema")

-- A step that errors is reported; loading carries on.
T.reset()
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
T.world.sv.FettleDB = { version = 1, profiles = { Default = {} } }
local after = false
loadAt(3, { [2] = { account = function() error("bad step") end }, [3] = { account = function() after = true end } })
T.eq(#errors, 1, "failing step reported")
T.check(said("couldn't update some saved settings to version 2"), "player told")
T.check(after, "later steps still run")
T.eq(rawget(FettleDB, "version"), 3, "file stamped anyway")

-- A file from a newer version: read, never migrated, pruned or re-stamped,
-- so settings this version doesn't know survive a downgrade.
T.reset()
T.world.sv.FettleDB = { version = 9, future = { keep = true }, modules = { LFG = true },
    profiles = { Default = { Units = { scale = 1 } } } }
T.world.sv.FettleCharDB = { version = 9, futureChar = {} }
local touched = false
ns = loadAt(3, { [2] = { account = function() touched = true end } })
T.check(not touched, "no steps on a newer file")
T.check(said("from a newer version"), "player warned")
T.check(ns.Modules.IsEnabled("LFG"), "settings still read")
T.fire("PLAYER_LOGOUT")
T.eq(FettleDB.version, 9, "newer version kept")
T.eq(FettleCharDB.version, 9, "newer character version kept")
T.check(FettleDB.future and FettleDB.future.keep, "unknown section kept")
T.check(FettleCharDB.futureChar ~= nil, "empty unknown character section kept")
T.eq(FettleDB.profiles.Default.Units.scale, 1, "a value equal to this version's default is kept")
T.eq(getmetatable(FettleDB.profiles), nil, "metatables stripped")

T.done("migrations")

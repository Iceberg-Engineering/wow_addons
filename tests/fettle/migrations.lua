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
-- The next load runs nothing again.
local relog = function()
    T.saveVariables("FettleDB", "FettleCharDB")
    local sv = T.world.sv
    T.reset()
    T.world.sv.FettleDB, T.world.sv.FettleCharDB = sv.FettleDB, sv.FettleCharDB
end
relog()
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

local function deepEq(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not deepEq(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function snapshot(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = snapshot(x) end
    return out
end

-- A step that errors: reported, the file is held exactly as loaded (no
-- partial step, no later steps, not stamped, not saved), so a fixed build
-- can try again.
T.reset()
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
T.world.sv.FettleDB = { version = 1, half = "old", profiles = { Default = {} }, modules = { LFG = true } }
local before = snapshot(T.world.sv.FettleDB)
local after = false
ns = loadAt(3, { [2] = { account = function(db) db.half = "changed"; error("bad step") end },
    [3] = { account = function() after = true end } })
T.eq(#errors, 1, "failing step reported")
T.check(said("Couldn't update saved settings to version 2"), "player told")
T.check(said("won't be saved"), "player told changes won't be saved")
T.check(not after, "later steps don't run")
T.check(ns.DB.heldAccount and not ns.DB.heldChar, "only the failing file is held")
T.check(ns.DB.account ~= FettleDB, "the session uses a copy")
T.check(ns.Modules.IsEnabled("LFG"), "settings still read")
ns.DB.account.modules.Chat = false
T.fire("PLAYER_LOGOUT")
T.check(deepEq(FettleDB, before), "the saved file is exactly as loaded")
T.eq(rawget(FettleCharDB, "version"), 3, "the other file is still migrated and saved")

-- The next build fixes the step: it runs again on the untouched file.
relog()
local seen
ns = loadAt(3, { [2] = { account = function(db) seen = db.half; db.half = "new" end } })
T.eq(seen, "old", "the fixed step sees the original data")
T.eq(rawget(FettleDB, "version"), 3, "now stamped")
T.eq(rawget(FettleDB, "half"), "new", "and migrated")

-- A step can fix a section's shape before Repair would reset it.
T.reset()
T.world.sv.FettleDB = { version = 1, modules = "LFG", profiles = { Default = {} } }
ns = loadAt(2, { [2] = { account = function(db)
    if type(db.modules) == "string" then db.modules = { [db.modules] = true } end
end } })
T.check(ns.Modules.IsEnabled("LFG"), "the reshaped section survives Repair")
T.check(not said("damaged"), "nothing reported as damaged")

-- Versions must be whole numbers of 1 or more; anything else counts as 1.
T.reset()
T.world.sv.FettleDB = { version = 2.5, profiles = { Default = {} } }
local ranFrom
loadAt(3, { [2] = { account = function() ranFrom = 2 end } })
T.eq(ranFrom, 2, "a fractional version migrates from 1")
T.reset()
T.world.sv.FettleDB = { version = "3", profiles = { Default = {} } }
ranFrom = nil
loadAt(3, { [2] = { account = function() ranFrom = 2 end } })
T.eq(ranFrom, 2, "a text version migrates from 1")

-- A new character on an account that is already versioned: the empty
-- character file starts at the current schema.
T.reset()
T.world.sv.FettleDB = { version = 3, profiles = { Default = {} } }
T.world.sv.FettleCharDB = nil
local charRan = false
loadAt(3, { [2] = { char = function() charRan = true end } })
T.check(not charRan, "no character steps for a new character")
T.eq(rawget(FettleCharDB, "version"), 3, "new character file at the current schema")

-- A file from a newer version: used from a copy, never migrated, pruned or
-- saved, so a downgrade can't change it, even with settings changed or a
-- section this version would reset.
T.reset()
T.world.sv.FettleDB = { version = 9, future = { keep = true }, modules = { LFG = true },
    global = "a shape this version doesn't know",
    profiles = { Default = { Units = { scale = 1 } } } }
T.world.sv.FettleCharDB = { version = 9, futureChar = {} }
local beforeA, beforeC = snapshot(T.world.sv.FettleDB), snapshot(T.world.sv.FettleCharDB)
local touched = false
ns = loadAt(3, { [2] = { account = function() touched = true end } })
T.check(not touched, "no steps on a newer file")
T.check(said("from a newer version"), "player warned")
T.check(said("won't be saved"), "player told changes won't be saved")
T.check(ns.Modules.IsEnabled("LFG"), "settings still read")
ns.DB.account.modules.LFG = false
T.fire("PLAYER_LOGOUT")
T.check(deepEq(FettleDB, beforeA), "newer account file exactly as loaded")
T.check(deepEq(FettleCharDB, beforeC), "newer character file exactly as loaded")
T.eq(getmetatable(FettleDB.profiles), nil, "no metatables in the saved file")

-- Mixed: a newer account file with a current character file. Only the
-- newer one is held.
T.reset()
T.world.sv.FettleDB = { version = 9, profiles = { Default = {} } }
T.world.sv.FettleCharDB = { version = 3 }
ns = loadAt(3)
T.check(ns.DB.heldAccount and not ns.DB.heldChar, "only the newer file is held")
T.check(ns.DB.char == FettleCharDB, "the current file is used directly")
T.fire("PLAYER_LOGOUT")
T.eq(FettleCharDB.version, 3, "the current file is saved")

-- While a file is held, no takeover (it would switch the standalone off
-- for good and lose the copied settings) and no welcome.
T.reset()
T.world.sv.FettleDB = { version = 9, profiles = { Default = {} } }
ns = loadAt(3)
T.check(ns.DB.Held(), "held")
local disabled = false
_G.C_AddOns.DisableAddOn = function() disabled = true end
ns.Takeover.ReadyModule = function() return true end -- as if Huddle could be taken over
ns.Takeover.Copy = function() return true end
T.eq(ns.Takeover.Run({ ns.Modules.byKey.LFG }), 0, "no takeover while held")
T.check(not disabled, "no standalone switched off")
T.check(ns.Takeover.Offer(true), "the takeover command answers")
T.check(said("Can't take over this session"), "and says why")
T.check(not ns.Takeover.Offer(false), "no automatic offer")

-- The real step 3 (roadmap R4.3): the data bars' default became "both".
-- A schema 2 file saved only what differed from the old default (Fettle's
-- bars on, the game's hidden), so "hidden" was enabled = false alone.
T.reset()
T.world.sv.FettleDB = { version = 2, profiles = {
    Hidden = { DataBars = { enabled = false } },                     -- neither
    Game = { DataBars = { enabled = false, hideGame = false } },     -- the game's
    Both = { DataBars = { hideGame = false } },                      -- both
    Sized = { DataBars = { xp = { width = 300 } } },                 -- Fettle's (the old default)
    None = { theme = "neutral" },                                    -- never touched
    Odd = { DataBars = "junk" },                                     -- left for Repair
} }
T.addon("Fettle_DataBars")
ns = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(ns.DB.SCHEMA, 3, "schema 3")
T.eq(rawget(FettleDB, "version"), 3, "stamped")
local P = FettleDB.profiles
T.eq(P.Hidden.DataBars.hideGame, true, "hidden stays hidden")
T.eq(P.Game.DataBars.hideGame, false, "the game's stays the game's")
T.eq(rawget(P.Both.DataBars, "enabled"), nil, "both stays both")
T.eq(rawget(P.Sized.DataBars, "hideGame"), nil, "the old default takes the new one")
T.eq(rawget(P.None, "DataBars"), nil, "nothing added to a profile without data bar settings")
local W = ns.Which
T.eq(ns.Modules.state.DataBars.status, "loaded", "the data bars loaded, so their defaults apply")
local DEF = ns.DB.ACCOUNT.profiles["?"].DataBars
local function which(name) return W.Get(ns.DB.attach(ns.DB.GetProfile(name).DataBars, DEF)) end
T.eq(which("Hidden") .. "," .. which("Game") .. "," .. which("Both") .. "," .. which("Sized") .. "," .. which("None"),
    "none,game,both,both,both", "each profile's choice read with the new defaults")
-- A profile string exported before schema 3 carries no schema: the same
-- step runs on it. One with the schema runs nothing.
local hiddenOld = { DataBars = { enabled = false } }
ns.DB.MigrateProfile(hiddenOld, nil)
T.eq(hiddenOld.DataBars.hideGame, true, "an old string's hidden stays hidden")
local gameNew = { DataBars = { enabled = false } }
ns.DB.MigrateProfile(gameNew, 3)
T.eq(gameNew.DataBars.hideGame, nil, "a current string is left alone (the game's)")
ns.DB.MigrateProfile({ DataBars = 5 }, "x")
T.check(true, "a damaged profile or schema doesn't error")
T.eq(ns.DB.DATABARS_CHOICE.hideGame, ns.DB.ACCOUNT.profiles["?"].DataBars.hideGame, "the exported choice is the module's default (hideGame)")
T.eq(ns.DB.DATABARS_CHOICE.enabled, ns.DB.ACCOUNT.profiles["?"].DataBars.enabled, "and enabled")
-- An unmarked string may be schema 1 or 2: it counts as 2, so only steps
-- from 3 on run (a profile step 2 would wrongly run on schema 2 strings).
local ranSteps = {}
local real2, real3 = ns.DB.MIGRATIONS[2], ns.DB.MIGRATIONS[3]
ns.DB.MIGRATIONS[2] = { profile = function() ranSteps[#ranSteps + 1] = 2 end }
ns.DB.MIGRATIONS[3] = { profile = function() ranSteps[#ranSteps + 1] = 3 end }
ns.DB.MigrateProfile({}, nil)
T.eq(table.concat(ranSteps, ","), "3", "an unmarked string runs step 3, not 2")
-- A step that throws is skipped: the next step still runs, nothing raised.
ranSteps = {}
ns.DB.SCHEMA = 4
ns.DB.MIGRATIONS[3] = { profile = function() error("bad profile step") end }
ns.DB.MIGRATIONS[4] = { profile = function(p) ranSteps[#ranSteps + 1] = 4; p.after = true end }
local thrown = { }
local ok = pcall(ns.DB.MigrateProfile, thrown, 2)
T.check(ok, "a throwing step doesn't escape MigrateProfile")
T.check(thrown.after == true and ranSteps[1] == 4, "and the steps after it still run")
ns.DB.SCHEMA, ns.DB.MIGRATIONS[2], ns.DB.MIGRATIONS[3], ns.DB.MIGRATIONS[4] = 3, real2, real3, nil

-- After a rename (tools/rename.lua; DESIGN, "Renaming") the core TOC still
-- declares the old saved variables and DB.FORMER_NAMES names the old name:
-- the first login moves the old tables into the new names, once.
local function loadRenamed(former, sv)
    T.reset()
    for k, v in pairs(sv) do T.world.sv[k] = v end
    local a = T.addon("Fettle")
    a.meta.SavedVariables = a.meta.SavedVariables .. ", OldnameDB"
    a.meta.SavedVariablesPerCharacter = a.meta.SavedVariablesPerCharacter .. ", OldnameCharDB"
    local load = a.load
    a.load = function()
        load()
        a.ns.DB.FORMER_NAMES = former
    end
    assert(T.doLoad("Fettle"))
    return a.ns
end
local oldAccount = { version = 3, profiles = { Default = {} }, windowScale = 1.25 }
local oldChar = { version = 3, override = false }
local renamed = loadRenamed({ "Newer", "Oldname" }, { OldnameDB = oldAccount, OldnameCharDB = oldChar })
T.check(FettleDB == oldAccount, "the old account table becomes the new one")
T.check(FettleCharDB == oldChar, "and the old character table")
T.eq(rawget(_G, "OldnameDB"), nil, "the old account variable is cleared (moved, not copied)")
T.eq(rawget(_G, "OldnameCharDB"), nil, "and the old character variable")
T.eq(renamed.DB.account.windowScale, 1.25, "the core reads the moved settings")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "OldnameDB")
T.eq(T.world.sv.OldnameDB, nil, "the old variable isn't saved again")
T.eq(T.world.sv.FettleDB.windowScale, 1.25, "the settings are saved under the new name")

-- Never overwritten: with a new table already there, the old one is left alone.
local kept = { version = 3, windowScale = 1.5 }
renamed = loadRenamed({ "Oldname" }, { FettleDB = { version = 3, windowScale = 0.9 }, OldnameDB = kept })
T.eq(renamed.DB.account.windowScale, 0.9, "an existing new table wins")
T.check(rawget(_G, "OldnameDB") == kept and kept.windowScale == 1.5, "and the old one is left as it is")
-- Only tables move.
renamed = loadRenamed({ "Missing", "Oldname" }, { OldnameDB = "damaged" })
T.eq(type(FettleDB), "table", "a damaged old value isn't taken: a fresh table")
T.eq(rawget(_G, "OldnameDB"), "damaged", "and the damaged value is left alone")

T.done("migrations")

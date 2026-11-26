-- Tests for the Fathom core: saved variables, defaults, profiles, module loading.
local T = dofile("tests/lib/wow.lua")

local tmp = os.tmpname(); os.remove(tmp)
local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local h = assert(io.open(path, "w")); h:write(text); h:close()
end
-- A fake module addon that records it loaded and registers defaults.
local function fakeModule(key, scope)
    local folder = tmp .. "/Fathom_" .. key
    write(folder .. "/Fathom_" .. key .. ".toc", "## LoadOnDemand: 1\n## Dependencies: Fathom\nM.lua\n")
    write(folder .. "/M.lua", ([[
local _, ns = ...
FathomTestLoaded = FathomTestLoaded or {}
FathomTestLoaded[#FathomTestLoaded + 1] = "%s"
Fathom.DB.RegisterDefaults("%s", "%s", { size = 10, colours = { r = 1 } })
]]):format(key, key, scope))
    return folder
end

local function boot(opts)
    opts = opts or {}
    T.reset()
    T.world.sv = opts.sv or {}
    -- Chat (the fake module these tests use) is opt-in for real: on here.
    T.world.sv.FathomDB = T.world.sv.FathomDB or {}
    T.world.sv.FathomDB.modules = T.world.sv.FathomDB.modules or {}
    if T.world.sv.FathomDB.modules.Chat == nil then T.world.sv.FathomDB.modules.Chat = true end
    if opts.spec then T.world.player.spec = opts.spec end
    for _, m in ipairs(opts.modules or {}) do
        T.addon("Fathom_" .. m[1], { folder = fakeModule(m[1], m[2]), enabled = m.enabled })
    end
    for _, name in ipairs(opts.standalones or {}) do
        T.world.addons[name] = { meta = {}, enabled = true }
    end
    local ns = T.loadAddon("Fathom")
    return ns
end

-- Fresh install: defaults, Default profile, modules load.
-- (Units is opt-in, so it is switched on here.)
local ns = boot({ modules = { { "Chat", "global" }, { "Units", "profile" } }, sv = { FathomDB = { modules = { Units = true } } } })
T.check(Fathom == ns, "Fathom global is the namespace")
T.eq(ns.VERSION, "0.1.1", "version from the TOC")
T.eq(FathomDB.assign.account, "Default", "account profile defaults to Default")
T.check(rawget(FathomDB.profiles, "Default") ~= nil, "Default profile exists")
T.eq(ns.Modules.state.Chat.status, "loaded", "Chat loaded")
T.eq(ns.Modules.state.Units.status, "loaded", "Units loaded")
T.eq(ns.Modules.state.Auras.status, "missing", "Auras not installed")
T.eq(ns.Modules.state.Auras.reason, "not installed", "missing reason in words")
T.eq(FathomTestLoaded[1], "Chat", "modules load in list order")

-- Module settings by scope, with defaults and writes kept.
local chat = ns.DB.ModuleDB("Chat", "global")
T.eq(chat.size, 10, "global module default")
chat.size = 12
chat.colours.r = 0.5
T.eq(rawget(FathomDB.global, "Chat").size, 12, "global write stored under global")
local units = ns.DB.ModuleDB("Units", "profile")
T.eq(units.colours.r, 1, "profile module nested default")
units.size = 10 -- equal to default: pruned at logout

-- Logout prunes defaults and keeps changes.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local saved = T.world.sv.FathomDB
T.eq(saved.global.Chat.size, 12, "changed value saved")
T.eq(saved.global.Chat.colours.r, 0.5, "changed nested value saved")
T.check(saved.profiles.Default.Units == nil, "default-equal values pruned")
T.check(saved.assign == nil, "untouched assign table pruned")
T.check(saved.profiles.Default ~= nil, "Default profile kept")
T.eq(saved.version, ns.DB.SCHEMA, "schema version saved")

-- Reload with the saved data: values come back, defaults still apply.
ns = boot({ sv = T.world.sv, modules = { { "Chat", "global" } } })
chat = ns.DB.ModuleDB("Chat", "global")
T.eq(chat.size, 12, "saved value restored")
T.eq(chat.colours.r, 0.5, "saved nested value restored")

-- Saved values loaded before the module registered defaults still get them.
T.world.sv = { FathomDB = { global = { Chat = { other = true } } } }
ns = boot({ sv = T.world.sv, modules = { { "Chat", "global" } } })
T.eq(ns.DB.ModuleDB("Chat", "global").size, 10, "defaults attach to tables saved earlier")

-- Profiles: character override > spec > role > account.
ns = boot({ spec = 3 })
local db = ns.DB
db.CreateProfile("Shadow")
db.CreateProfile("Dps")
db.CreateProfile("Mine")
T.eq(db.ActiveProfileName(), "Default", "account default")
FathomDB.assign.role.DAMAGER = "Dps"
T.eq(db.ActiveProfileName(), "Dps", "role profile")
FathomDB.assign.spec["PRIEST:3"] = "Shadow"
T.eq(db.ActiveProfileName(), "Shadow", "spec beats role")
FathomCharDB.override = "Mine"
T.eq(db.ActiveProfileName(), "Mine", "character override beats spec")
FathomCharDB.override = "Gone"
T.eq(db.ActiveProfileName(), "Shadow", "missing override profile ignored")
T.world.player.spec = nil
FathomCharDB.override = false
T.eq(db.ActiveProfileName(), "Default", "spec not known yet (login): role unknown, account default")

-- Enabled state: account, then character override.
ns = boot({ modules = { { "Chat", "global" }, { "Units", "profile" } }, sv = { FathomDB = { modules = { Units = false } } } })
T.eq(ns.Modules.state.Units.status, "off", "module switched off account-wide is not loaded")
T.check(not (FathomTestLoaded and FathomTestLoaded[2] == "Units"), "off module never loaded")
T.eq(ns.Modules.SetEnabled("Units", true), "loaded", "switching on loads at once")
T.eq(ns.Modules.SetEnabled("Units", false), "reload", "switching a loaded module off needs a reload")
T.eq(ns.Modules.SetEnabled("Units", true, true), "unchanged", "already loaded")
T.eq(FathomCharDB.modules.Units, true, "character override stored")
T.check(ns.Modules.IsEnabled("Units"), "character override wins")

-- A standalone that does the same job keeps its module off.
ns = boot({ modules = { { "Chat", "global" } }, standalones = { "Chinwag" } })
T.eq(ns.Modules.state.Chat.status, "standalone", "Chinwag enabled keeps Chat off")
T.check(not FathomTestLoaded, "Chat module not loaded alongside Chinwag")

-- Load failures are reported in words, never as errors.
ns = boot({ modules = { { "Chat", "global", enabled = false } } })
T.eq(ns.Modules.state.Chat.status, "failed", "disabled in the AddOns list")
T.eq(ns.Modules.state.Chat.reason, "switched off in the game's AddOns list", "reason in words")

-- Switching on in combat loads when combat ends.
ns = boot({ modules = { { "Units", "profile" } }, sv = { FathomDB = { modules = { Units = false } } } })
T.world.combat = true
T.eq(ns.Modules.SetEnabled("Units", true), "after combat", "no loading in combat")
T.eq(ns.Modules.state.Units.status, "pending", "pending until combat ends")
T.leaveCombat()
T.check(ns.Modules.IsLoaded("Units"), "loads when combat ends")

-- Modules see PLAYER_LOGIN because they load before it.
ns = boot({ modules = { { "Chat", "global" } } })
T.check(ns.Modules.IsLoaded("Chat") and not T.world.loggedIn, "modules load before login")

-- Review fixes (#17).
-- An empty profile the player created survives logout, and so does its
-- assignment.
ns = boot()
ns.DB.CreateProfile("Healer")
FathomDB.assign.role.HEALER = "Healer"
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.check(T.world.sv.FathomDB.profiles.Healer ~= nil, "empty profile kept at logout")
ns = boot({ sv = T.world.sv })
T.check(ns.DB.ProfileExists("Healer"), "empty profile exists after reload")

-- Reading a profile that does not exist never creates it.
T.check(FathomDB.profiles.Typo == nil, "plain read gives nil")
T.check(not ns.DB.ProfileExists("Typo"), "plain read creates nothing")
T.check(ns.DB.GetProfile("Typo") == nil, "GetProfile never creates")

-- Lists in defaults are one value.
ns = boot()
ns.DB.RegisterDefaults("ListMod", "global", { channels = { "General", "Trade" } })
local lm = ns.DB.ModuleDB("ListMod", "global")
T.eq(#lm.channels, 2, "list default readable with #")
lm.channels[2] = "LFG"
local emptied = ns.DB.ModuleDB("ListMod", "global")
T.eq(emptied.channels[1], "General", "list default copied, not shared")
ns.DB.RegisterDefaults("ListMod2", "global", { channels = { "General" } })
ns.DB.ModuleDB("ListMod2", "global").channels = {}
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.eq(#T.world.sv.FathomDB.global.ListMod.channels, 2, "changed list saved whole")
T.eq(T.world.sv.FathomDB.global.ListMod.channels[2], "LFG", "changed list entry saved")
T.check(T.world.sv.FathomDB.global.ListMod2.channels ~= nil and #T.world.sv.FathomDB.global.ListMod2.channels == 0,
    "emptied list kept")
ns = boot({ sv = T.world.sv })
ns.DB.RegisterDefaults("ListMod", "global", { channels = { "General", "Trade" } })
local reloaded = ns.DB.ModuleDB("ListMod", "global").channels
local seen = {}
for _, c in ipairs(reloaded) do seen[#seen + 1] = c end
T.eq(table.concat(seen, ","), "General,LFG", "list iterates after reload")

-- Modules save at logout through OnShutdown, before the prune.
ns = boot()
ns.DB.RegisterDefaults("Pos", "global", { x = 0 })
ns.DB.OnShutdown(function() ns.DB.ModuleDB("Pos", "global").x = 42 end)
ns.DB.OnShutdown(function() error("boom") end)
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.eq(T.world.sv.FathomDB.global.Pos.x, 42, "shutdown write saved")

-- A module that never registered defaults still gets a table.
ns = boot()
local none = ns.DB.ModuleDB("Unregistered", "profile")
none.a = 1
T.eq(ns.DB.ModuleDB("Unregistered", "profile").a, 1, "unregistered module table kept")
T.check(ns.DB.ModuleDB("Unregistered2", "global") ~= nil, "unregistered global module table")
T.check(ns.DB.ModuleData("Anything") ~= nil, "module data table")

-- Spec 0 (not chosen yet) is unknown.
ns = boot()
T.world.player.spec = 0
T.check(ns.DB.SpecKey() == nil, "spec 0 is unknown")

-- A newer saved version warns every time and is not overwritten.
T.reset()
ns = boot({ sv = { FathomDB = { version = 99 } } })
T.eq(rawget(FathomDB, "version"), 99, "newer version kept")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.eq(T.world.sv.FathomDB.version, 99, "newer version kept at logout")
ns = boot({ sv = { FathomDB = { version = "junk" } } })
T.eq(FathomDB.version, ns.DB.SCHEMA, "junk version replaced")

-- Group role, when opted in, beats the spec's role.
ns = boot({ spec = 3 })
ns.DB.CreateProfile("Tanky")
FathomDB.assign.role.TANK = "Tanky"
FathomDB.assign.useGroupRole = true
T.world.groupSize = 5
T.world.player.groupRole = "TANK"
_G.UnitGroupRolesAssigned = function() return T.world.player.groupRole end
T.eq(ns.DB.ActiveProfileName(), "Tanky", "assigned group role used when opted in")

-- A standalone that is enabled but cannot load doesn't block the module.
ns = boot({ modules = { { "Chat", "global" } }, standalones = { "Chinwag" } })
T.world.addons.Chinwag.loadable = false
ns.Modules.state.Chat = nil
T.check(not ns.Modules.IsStandaloneEnabled(ns.Modules.byKey.Chat), "unloadable standalone doesn't count")
T.eq(ns.Modules.SetEnabled("Chat", true), "loaded", "module loads instead")

-- A standalone switched off on this character only (on for the others)
-- doesn't count here.
ns = boot({ modules = { { "Chat", "global" } }, standalones = { "Chinwag" } })
C_AddOns.EnableAddOn("Chinwag")
C_AddOns.DisableAddOn("Chinwag", "Player-1-Tester")
T.check(not ns.Modules.IsStandaloneEnabled(ns.Modules.byKey.Chat), "standalone off on this character doesn't count")
C_AddOns.EnableAddOn("Chinwag", "Player-1-Tester")
C_AddOns.DisableAddOn("Chinwag", "Player-1-Other")
T.check(ns.Modules.IsStandaloneEnabled(ns.Modules.byKey.Chat), "on here but off elsewhere counts")
ns = boot({ modules = { { "Chat", "global" } }, standalones = { "Chinwag" } })
T.eq(ns.Modules.SetEnabled("Chat", true), "standalone", "SetEnabled says why it didn't load")

os.execute("rm -rf '" .. tmp .. "'")
T.done("core")

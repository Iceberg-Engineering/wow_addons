-- Tests for the Fettle core: saved variables, defaults, profiles, module loading.
local T = dofile("tests/lib/wow.lua")

local tmp = os.tmpname(); os.remove(tmp)
local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local h = assert(io.open(path, "w")); h:write(text); h:close()
end
-- A fake module addon that records it loaded and registers defaults.
local function fakeModule(key, scope)
    local folder = tmp .. "/Fettle_" .. key
    write(folder .. "/Fettle_" .. key .. ".toc", "## LoadOnDemand: 1\n## Dependencies: Fettle\nM.lua\n")
    write(folder .. "/M.lua", ([[
local _, ns = ...
FettleTestLoaded = FettleTestLoaded or {}
FettleTestLoaded[#FettleTestLoaded + 1] = "%s"
Fettle.DB.RegisterDefaults("%s", "%s", { size = 10, colours = { r = 1 } })
]]):format(key, key, scope))
    return folder
end

local function boot(opts)
    opts = opts or {}
    T.reset()
    T.world.sv = opts.sv or {}
    if opts.spec then T.world.player.spec = opts.spec end
    for _, m in ipairs(opts.modules or {}) do
        T.addon("Fettle_" .. m[1], { folder = fakeModule(m[1], m[2]), enabled = m.enabled })
    end
    for _, name in ipairs(opts.standalones or {}) do
        T.world.addons[name] = { meta = {}, enabled = true }
    end
    local ns = T.loadAddon("Fettle")
    return ns
end

-- Fresh install: defaults, Default profile, modules load.
local ns = boot({ modules = { { "Chat", "global" }, { "Units", "profile" } } })
T.check(Fettle == ns, "Fettle global is the namespace")
T.eq(ns.VERSION, "0.1.0", "version from the TOC")
T.eq(FettleDB.assign.account, "Default", "account profile defaults to Default")
T.check(rawget(FettleDB.profiles, "Default") ~= nil, "Default profile exists")
T.eq(ns.Modules.state.Chat.status, "loaded", "Chat loaded")
T.eq(ns.Modules.state.Units.status, "loaded", "Units loaded")
T.eq(ns.Modules.state.Bags.status, "missing", "Bags not installed")
T.eq(ns.Modules.state.Bags.reason, "not installed", "missing reason in words")
T.eq(FettleTestLoaded[1], "Chat", "modules load in list order")

-- Module settings by scope, with defaults and writes kept.
local chat = ns.DB.ModuleDB("Chat", "global")
T.eq(chat.size, 10, "global module default")
chat.size = 12
chat.colours.r = 0.5
T.eq(rawget(FettleDB.global, "Chat").size, 12, "global write stored under global")
local units = ns.DB.ModuleDB("Units", "profile")
T.eq(units.colours.r, 1, "profile module nested default")
units.size = 10 -- equal to default: pruned at logout

-- Logout prunes defaults and keeps changes.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local saved = T.world.sv.FettleDB
T.eq(saved.global.Chat.size, 12, "changed value saved")
T.eq(saved.global.Chat.colours.r, 0.5, "changed nested value saved")
T.check(saved.profiles.Default.Units == nil, "default-equal values pruned")
T.check(saved.assign == nil, "untouched assign table pruned")
T.check(saved.profiles.Default ~= nil, "Default profile kept")
T.eq(saved.version, 1, "schema version saved")

-- Reload with the saved data: values come back, defaults still apply.
ns = boot({ sv = T.world.sv, modules = { { "Chat", "global" } } })
chat = ns.DB.ModuleDB("Chat", "global")
T.eq(chat.size, 12, "saved value restored")
T.eq(chat.colours.r, 0.5, "saved nested value restored")

-- Saved values loaded before the module registered defaults still get them.
T.world.sv = { FettleDB = { global = { Chat = { other = true } } } }
ns = boot({ sv = T.world.sv, modules = { { "Chat", "global" } } })
T.eq(ns.DB.ModuleDB("Chat", "global").size, 10, "defaults attach to tables saved earlier")

-- Profiles: character override > spec > role > account.
ns = boot({ spec = 3 })
local db = ns.DB
rawset(FettleDB.profiles, "Shadow", {})
rawset(FettleDB.profiles, "Dps", {})
rawset(FettleDB.profiles, "Mine", {})
T.eq(db.ActiveProfileName(), "Default", "account default")
FettleDB.assign.role.DAMAGER = "Dps"
T.eq(db.ActiveProfileName(), "Dps", "role profile")
FettleDB.assign.spec["PRIEST:3"] = "Shadow"
T.eq(db.ActiveProfileName(), "Shadow", "spec beats role")
FettleCharDB.override = "Mine"
T.eq(db.ActiveProfileName(), "Mine", "character override beats spec")
FettleCharDB.override = "Gone"
T.eq(db.ActiveProfileName(), "Shadow", "missing override profile ignored")
T.world.player.spec = nil
FettleCharDB.override = false
T.eq(db.ActiveProfileName(), "Default", "spec not known yet (login): role unknown, account default")

-- Enabled state: account, then character override.
ns = boot({ modules = { { "Chat", "global" }, { "Units", "profile" } }, sv = { FettleDB = { modules = { Units = false } } } })
T.eq(ns.Modules.state.Units.status, "off", "module switched off account-wide is not loaded")
T.check(not (FettleTestLoaded and FettleTestLoaded[2] == "Units"), "off module never loaded")
T.eq(ns.Modules.SetEnabled("Units", true), "loaded", "switching on loads at once")
T.eq(ns.Modules.SetEnabled("Units", false), "reload", "switching a loaded module off needs a reload")
T.eq(ns.Modules.SetEnabled("Units", true, true), "unchanged", "already loaded")
T.eq(FettleCharDB.modules.Units, true, "character override stored")
T.check(ns.Modules.IsEnabled("Units"), "character override wins")

-- A standalone that does the same job keeps its module off.
ns = boot({ modules = { { "Chat", "global" } }, standalones = { "Chinwag" } })
T.eq(ns.Modules.state.Chat.status, "standalone", "Chinwag enabled keeps Chat off")
T.check(not FettleTestLoaded, "Chat module not loaded alongside Chinwag")

-- Load failures are reported in words, never as errors.
ns = boot({ modules = { { "Chat", "global", enabled = false } } })
T.eq(ns.Modules.state.Chat.status, "failed", "disabled in the AddOns list")
T.eq(ns.Modules.state.Chat.reason, "switched off in the game's AddOns list", "reason in words")

-- Switching on in combat waits for a reload.
ns = boot({ modules = { { "Units", "profile" } }, sv = { FettleDB = { modules = { Units = false } } } })
T.world.combat = true
T.eq(ns.Modules.SetEnabled("Units", true), "reload", "no loading in combat")

-- Modules see PLAYER_LOGIN because they load before it.
ns = boot({ modules = { { "Chat", "global" } } })
T.check(ns.Modules.IsLoaded("Chat") and not T.world.loggedIn, "modules load before login")

os.execute("rm -rf '" .. tmp .. "'")
T.done("core")

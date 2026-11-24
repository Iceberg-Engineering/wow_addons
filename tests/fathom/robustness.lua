-- Core robustness (round 1 follow-up R1.1): damaged saved settings, a
-- failing core handler, settings of modules that didn't load, and the spec
-- being unknown at login.
local T = dofile("tests/lib/wow.lua")

local function boot(sv)
    T.reset()
    T.world.sv = sv or {}
    return T.loadAddon("Fathom")
end

local function printedMatching(pattern)
    for _, line in ipairs(T.world.printed) do
        if line:find(pattern) then return line end
    end
end

-- SR-1: wrong-typed sections are reset with a notice, and Fathom loads.
local ns = boot({
    FathomDB = { profiles = "x", assign = { spec = 3, account = 7 }, modules = "x", layouts = 1, themes = { bad = 2, ok = {} } },
    FathomCharDB = { modules = 1, data = "y", override = 5 },
})
T.check(ns.DB.account ~= nil, "Fathom loaded with damaged settings")
T.eq(type(rawget(ns.DB.account, "profiles")), "table", "profiles repaired")
T.check(ns.DB.GetProfile("Default") ~= nil, "Default profile exists after repair")
T.eq(type(ns.DB.account.assign.spec), "table", "assign.spec repaired")
T.eq(ns.DB.account.assign.account, "Default", "assign.account back to its default")
T.eq(type(ns.DB.account.modules), "table", "account modules repaired")
T.eq(type(ns.DB.char.modules), "table", "character modules repaired")
T.eq(type(ns.DB.char.data), "table", "character data repaired")
T.check(rawget(ns.DB.account.themes, "bad") == nil, "non-table theme dropped")
T.check(rawget(ns.DB.account.themes, "ok") ~= nil, "good theme kept")
T.eq(ns.DB.char.override, false, "override back to its default")
T.check(ns.Modules.IsEnabled("LFG") ~= nil, "module checks work after repair")
local notice = printedMatching("damaged")
T.check(notice ~= nil, "one notice says what was reset")
T.check(notice and notice:find("profiles") and notice:find("assign.spec"), "notice names the sections")
T.login()
T.check(ns.DB.ActiveProfileName() == "Default", "profile resolves after repair")

-- A clean file prints no notice.
ns = boot({})
T.check(printedMatching("damaged") == nil, "no notice for a clean file")

-- SR-2: a failing core handler doesn't stop the others for that event.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
local ran = false
ns.On("TEST_EVENT", function() error("boom") end)
ns.On("TEST_EVENT", function() ran = true end)
T.fire("TEST_EVENT")
T.check(ran, "the next handler still runs")
T.eq(#errors, 1, "the error goes to the error handler")
T.check(errors[1] and errors[1]:find("boom"), "with its message")
_G.geterrorhandler = realHandler

-- SR-3: settings of a module that didn't load this session survive logout,
-- emptied lists included.
ns = boot({ FathomDB = {
    global = { Chat = { channels = {}, size = 12, nested = { list = {} } }, Gone = {} },
    profiles = { Default = { Units = { player = { width = 300 }, emptied = {} } } },
} })
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local saved = T.world.sv.FathomDB
T.check(saved.global.Chat ~= nil, "unloaded global module kept")
T.check(type(saved.global.Chat.channels) == "table" and next(saved.global.Chat.channels) == nil, "emptied list kept")
T.check(type(saved.global.Chat.nested.list) == "table", "nested emptied list kept")
T.eq(saved.global.Chat.size, 12, "values kept")
T.check(saved.global.Gone == nil, "a wholly empty module table goes")
T.eq(saved.profiles.Default.Units.player.width, 300, "unloaded profile module kept")
T.check(saved.profiles.Default.Units.emptied ~= nil, "its emptied list kept")
T.check(getmetatable(saved.global.Chat) == nil, "metatables stripped")

-- SR-7: spec unknown at login, known by the time the world is entered.
local sv = { FathomDB = { profiles = { Default = {}, Shadow = {} }, assign = { spec = { ["PRIEST:3"] = "Shadow" } } } }
T.reset()
T.world.sv = sv
T.world.player.spec = nil
ns = T.loadAddon("Fathom")
T.world.loggedIn = true
T.fire("PLAYER_LOGIN")
T.eq(ns.DB.activeName, "Default", "no spec at login: account profile")
T.world.player.spec = 3
T.fire("PLAYER_ENTERING_WORLD", true, false)
T.eq(ns.DB.activeName, "Shadow", "spec profile once the world is entered")
-- Only the first entering-world event re-resolves.
T.world.player.spec = nil
T.fire("PLAYER_ENTERING_WORLD", false, false)
T.eq(ns.DB.activeName, "Shadow", "later loading screens don't re-resolve")

-- Damaged positions, layout entries and module switches.
ns = boot({
    FathomDB = { layouts = { Mine = { ["Units.player"] = 5, ["Units.target"] = { "CENTER", 1, 2, 1 } } }, modules = { LFG = "x" } },
})
T.check(rawget(ns.DB.account.layouts.Mine, "Units.player") == nil, "non-table position dropped")
T.check(rawget(ns.DB.account.layouts.Mine, "Units.target") ~= nil, "good position kept")
T.eq(ns.Modules.IsEnabled("LFG"), false, "a non-boolean switch reads as the default (off: LFG is opt-in)")

-- SR-3, the real case: a module with a list default empties it, then a
-- session where it doesn't load, then the list is still empty.
local tmp = os.tmpname(); os.remove(tmp)
local function write(path, text)
    os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'")
    local h = assert(io.open(path, "w")); h:write(text); h:close()
end
local folder = tmp .. "/Fathom_Chat"
write(folder .. "/Fathom_Chat.toc", "## LoadOnDemand: 1\n## Dependencies: Fathom\nM.lua\n")
write(folder .. "/M.lua", [[Fathom.DB.RegisterDefaults("Chat", "global", { channels = { "General", "Trade" }, extra = {} })]])
local function session(sv, loadChat)
    T.reset()
    T.world.sv = sv
    sv.FathomDB = sv.FathomDB or {}
    sv.FathomDB.modules = sv.FathomDB.modules or {}
    sv.FathomDB.modules.Chat = true -- opt-in for real
    T.addon("Fathom_Chat", { folder = folder, enabled = loadChat })
    return T.loadAddon("Fathom")
end
ns = session({}, true)
T.eq(#ns.DB.ModuleDB("Chat", "global").channels, 2, "session 1: default list")
ns.DB.ModuleDB("Chat", "global").channels = {}
ns.DB.ModuleDB("Chat", "global").extra.a = { b = {} } -- nested empties under a loaded module
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.check(T.world.sv.FathomDB.global.Chat.extra == nil, "a loaded module's nested empty tables are still pruned")
ns = session(T.world.sv, false)
T.check(ns.Modules.state.Chat.status ~= "loaded", "session 2: Chat didn't load")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
ns = session(T.world.sv, true)
T.eq(#ns.DB.ModuleDB("Chat", "global").channels, 0, "session 3: the emptied list is still empty")
os.execute("rm -rf '" .. tmp .. "'")

-- SR-7 in combat (a /reload in combat): the switch waits for combat to end.
T.reset()
T.world.sv = { FathomDB = { profiles = { Default = {}, Shadow = {} }, assign = { spec = { ["PRIEST:3"] = "Shadow" } } } }
T.world.player.spec = nil
ns = T.loadAddon("Fathom")
T.world.loggedIn = true
T.fire("PLAYER_LOGIN")
T.world.player.spec = 3
T.enterCombat()
T.fire("PLAYER_ENTERING_WORLD", false, true)
T.eq(ns.DB.activeName, "Default", "no switch in combat")
T.leaveCombat()
T.eq(ns.DB.activeName, "Shadow", "switched once combat ends")

T.done("robustness")

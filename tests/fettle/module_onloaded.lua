-- Modules loaded by the core during its own ADDON_LOADED start even when
-- the client doesn't pass them their own ADDON_LOADED (seen in game,
-- Linus 2026-11-24: Larder.lua:199 "attempt to index upvalue 'db'", and
-- Chinwag's settings window empty with no chat windows). The core calls
-- each module's Host:OnLoaded right after LoadAddOn returns.
local T = dofile("tests/lib/wow.lua")
T.world.nestedLoadedLost = true
T.addon("Fettle_Chat")
T.addon("Fettle_Larder")
T.addon("Fettle_LFG")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.eq(F.Modules.state.Chat.status, "loaded", "Chat loads")
T.eq(F.Modules.state.Larder.status, "loaded", "Larder loads")

-- Larder: its settings are there, so an update after login doesn't error.
T.fire("PLAYER_LOGIN")
T.fire("PLAYER_ENTERING_WORLD")
T.fire("UPDATE_MACROS")
local ok, err = pcall(T.advance, 10)
T.check(ok, "Larder updates after login without an error: " .. tostring(err))
T.check(GetMacroIndexByName("Larder HP") > 0, "Larder made its macros")

-- Chinwag: set up, so its windows are built.
local chat = T.world.addons.Fettle_Chat.ns
T.check(chat.Windows.Frame(1) ~= nil, "Chinwag built its windows")

-- Huddle loads on open, and can be loaded inside another addon's
-- ADDON_LOADED (the core's hook on the game's group finder panel): set up
-- once, by the core's call.
local lfg = T.world.addons.Fettle_LFG.ns
T.eq(lfg.setups, nil, "Huddle not set up before it is opened")
T.world.addons.Dummy = { load = function() end }
local nester = CreateFrame("Frame")
nester:RegisterEvent("ADDON_LOADED")
nester:SetScript("OnEvent", function(_, _, name)
    if name == "Dummy" then F.Modules.Load("LFG") end
end)
T.doLoad("Dummy")
T.eq(F.Modules.state.LFG.status, "loaded", "Huddle loads inside another's ADDON_LOADED")
T.eq(lfg.setups, 1, "Huddle set up once")
-- A late ADDON_LOADED of its own (a client that queues it) does nothing more.
T.fire("ADDON_LOADED", "Fettle_LFG")
T.fire("ADDON_LOADED", "Fettle_Chat")
T.fire("ADDON_LOADED", "Fettle_Larder")
T.eq(lfg.setups, 1, "Huddle: a late event doesn't set up again")
T.eq(chat.setups, 1, "Chinwag set up once")
T.eq(T.world.addons.Fettle_Larder.ns.setups, 1, "Larder set up once")
T.done("module_onloaded")

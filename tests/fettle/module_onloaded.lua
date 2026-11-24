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

-- Huddle loads on open: the core's load of it is not inside ADDON_LOADED,
-- but OnLoaded runs too, once.
local lfg = T.world.addons.Fettle_LFG.ns
T.check(F.Modules.Load("LFG"), "Huddle loads on demand")
T.check(lfg.GetDB ~= nil, "Huddle set up")

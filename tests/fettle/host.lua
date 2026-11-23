-- Tests for the core's bus, combat queue, host interface and /fettle.
local T = dofile("tests/lib/wow.lua")
local ns = T.loadAddon("Fettle")

-- Bus: subscribers run in order; one error doesn't stop the rest.
local got = {}
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
ns.bus.On("PING", function(_, v) got[#got + 1] = "a" .. v end)
ns.bus.On("PING", function() error("boom") end)
local owner = {}
ns.bus.On("PING", function(self, v) got[#got + 1] = (self == owner and "b" or "?") .. v end, owner)
ns.bus.Fire("PING", 1)
T.eq(table.concat(got, ","), "a1,b1", "subscribers run, owner passed as self")
T.eq(#errors, 1, "error reported, not thrown")
ns.bus.Off("PING", owner)
got = {}
ns.bus.Fire("PING", 2)
T.eq(table.concat(got, ","), "a2", "Off removes the owner's subscriptions")

-- Combat queue.
local ran = {}
T.check(ns.combat.Run(function() ran[#ran + 1] = "now" end), "runs at once out of combat")
T.enterCombat()
T.check(not ns.combat.Run(function() ran[#ran + 1] = "q1" end), "queued in combat")
ns.combat.Run(function() ran[#ran + 1] = "k-old" end, "k")
ns.combat.Run(function() ran[#ran + 1] = "k-new" end, "k")
T.eq(ns.combat.Pending(), 2, "keyed calls replace each other")
T.leaveCombat()
T.eq(table.concat(ran, ","), "now,q1,k-new", "queue flushes in order after combat")
T.eq(ns.combat.Pending(), 0, "queue empty after flush")

-- Host: settings by scope, per-character data, defaults, OnReady.
local chat = ns.NewHost("Chat", { defaults = { tabs = 3 }, dataDefaults = { history = {} } })
T.eq(chat.prefix, "Fettle_Chat", "prefix for global names")
T.eq(chat:GetDB().tabs, 3, "global defaults")
chat:GetDB().tabs = 4
T.eq(rawget(FettleDB.global, "Chat").tabs, 4, "global settings stored account-wide")
chat:GetCharDB().history[1] = "hi"
T.eq(rawget(FettleCharDB.data, "Chat").history[1], "hi", "per-character data stored per character")
local larder = ns.NewHost("Larder", { defaults = { stoneFirst = true } })
larder:GetDB().stoneFirst = false
T.eq(rawget(FettleCharDB.char, "Larder").stoneFirst, false, "character-scope settings stored per character")
local units = ns.NewHost("Units", { defaults = { scale = 1 } })
units:GetDB().scale = 1.2
T.eq(rawget(FettleDB.profiles.Default, "Units").scale, 1.2, "profile settings stored in the active profile")
T.check(units:Theme().accent ~= nil, "theme available")
local r, g, b, a = units:Color("accent")
T.check(r == 1 and g == 0.5 and b == 0 and a == 1, "theme colour as r, g, b, a")

local readyCount = 0
chat:OnReady(function() readyCount = readyCount + 1 end)
T.eq(readyCount, 0, "OnReady waits for login")
T.login()
T.eq(readyCount, 1, "OnReady runs at login")
chat:OnReady(function() readyCount = readyCount + 1 end)
T.eq(readyCount, 2, "OnReady after login runs at once")

-- Settings pages are collected for Fettle_Options.
chat:AddSettingsPage({ build = function() end })
T.eq(ns.settingsPages.Chat.title, "Chat", "page title defaults to the module title")

-- /fettle profile switches this character and tells modules (after combat).
rawset(FettleDB.profiles, "Raid", {})
local changed
units:On("PROFILE_CHANGED", function(_, name) changed = name end)
T.enterCombat()
SlashCmdList.FETTLE("profile Raid")
T.eq(changed, nil, "no profile change in combat")
T.leaveCombat()
T.eq(changed, "Raid", "PROFILE_CHANGED after combat")
T.eq(units:GetDB().scale, 1, "profile settings follow the new profile")
SlashCmdList.FETTLE("profile Nope")
T.check(T.world.printed[#T.world.printed]:find("no profile called Nope", 1, true), "unknown profile reported")
SlashCmdList.FETTLE("profile -")
T.eq(changed, "Default", "clearing the override goes back")

-- /fettle modules lists every module; /fettle with no Options says so.
local before = #T.world.printed
SlashCmdList.FETTLE("modules")
T.eq(#T.world.printed - before, #ns.Modules.list, "one line per module")
SlashCmdList.FETTLE("")
T.check(T.world.printed[#T.world.printed]:find("settings window isn't installed", 1, true), "missing options window reported")

T.done("host")

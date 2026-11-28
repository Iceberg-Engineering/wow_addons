-- Tests for the core's bus, combat queue, host interface and /fathom.
local T = dofile("tests/lib/wow.lua")
local ns = T.loadAddon("Fathom")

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
T.eq(chat.prefix, "Fathom_Chat", "prefix for global names")
T.eq(chat:GetDB().tabs, 3, "global defaults")
chat:GetDB().tabs = 4
T.eq(rawget(FathomDB.global, "Chat").tabs, 4, "global settings stored account-wide")
chat:GetCharDB().history[1] = "hi"
T.eq(rawget(FathomCharDB.data, "Chat").history[1], "hi", "per-character data stored per character")
local larder = ns.NewHost("Larder", { defaults = { stoneFirst = true } })
larder:GetDB().stoneFirst = false
T.eq(rawget(FathomCharDB.char, "Larder").stoneFirst, false, "character-scope settings stored per character")
local units = ns.NewHost("Units", { defaults = { scale = 1 } })
units:GetDB().scale = 1.2
T.eq(rawget(FathomDB.profiles.Default, "Units").scale, 1.2, "profile settings stored in the active profile")
T.check(units:Theme().accent ~= nil, "theme available")
local r, g, b, a = units:Color("accent")
T.check(r == 1 and math.abs(g - 128 / 255) < 1e-9 and b == 0 and a == 1, "theme colour as r, g, b, a")

local readyCount = 0
chat:OnReady(function() readyCount = readyCount + 1 end)
T.eq(readyCount, 0, "OnReady waits for login")
T.login()
T.eq(readyCount, 1, "OnReady runs at login")
chat:OnReady(function() readyCount = readyCount + 1 end)
T.eq(readyCount, 2, "OnReady after login runs at once")

-- Settings pages are collected for Fathom_Options.
chat:AddSettingsPage({ build = function() end })
T.eq(ns.settingsPages.Chat.title, "Chat (Hubbub)", "page title defaults to the module title")

-- /fathom profile switches this character and tells modules (after combat).
ns.DB.CreateProfile("Raid")
local changed
units:On("PROFILE_CHANGED", function(_, name) changed = name end)
T.enterCombat()
SlashCmdList.FATHOM("profile Raid")
T.eq(changed, nil, "no profile change in combat")
T.eq(units:GetDB().scale, 1.2, "modules keep reading the old profile in combat")
T.check(T.world.printed[#T.world.printed]:find("(Raid after combat)", 1, true), "switch in combat says after combat")
T.leaveCombat()
T.eq(changed, "Raid", "PROFILE_CHANGED after combat")
T.eq(units:GetDB().scale, 1, "profile settings follow the new profile")
SlashCmdList.FATHOM("profile Nope")
T.check(T.world.printed[#T.world.printed]:find("No profile called Nope", 1, true), "unknown profile reported")
SlashCmdList.FATHOM("profile -")
T.eq(changed, "Default", "clearing the override goes back")

-- /fathom modules: one line per installed module, then one line naming the
-- modules still to come; /fathom with no Options says so.
local installed = 0
for _, m in ipairs(ns.Modules.list) do
    if ns.Modules.IsInstalled(m) then installed = installed + 1 end
end
local before = #T.world.printed
SlashCmdList.FATHOM("modules")
T.eq(#T.world.printed - before, installed + 1, "one line per installed module and one for the rest")
T.check(T.world.printed[#T.world.printed]:find("Coming in a later version: Chat (Hubbub),", 1, true), "modules to come named on one line")
SlashCmdList.FATHOM("")
T.check(T.world.printed[#T.world.printed]:find("isn't installed", 1, true), "missing options window reported")

-- One voice (2.17): unknown commands, help, usage, sentence case.
SlashCmdList.FATHOM("xyz")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Unknown command 'xyz'. Type /fathom help.", "unknown command")
before = #T.world.printed
SlashCmdList.FATHOM("help")
local helpLines = {}
for i = before + 1, #T.world.printed do helpLines[#helpLines + 1] = T.world.printed[i] end
T.eq(#helpLines, #ns.HelpLines(), "one help line per command")
T.check(helpLines[1]:find("/fathom - open the settings", 1, true), "help starts with /fathom itself")
local named = {}
for _, line in ipairs(helpLines) do
    T.check(line:find("/fathom [%w]* ?.* %- %l") or line:find("/fathom %- "), "help line says what it does: " .. line)
    named[line:match("/fathom (%l+)") or "fathom"] = true
end
for _, cmd in ipairs({ "modules", "profile", "theme", "scale", "minimap", "perf", "takeover", "welcome" }) do
    T.check(named[cmd], "help lists /fathom " .. cmd)
end
local order = {}
for _, line in ipairs(helpLines) do order[#order + 1] = line:match("/fathom (%l+) ") or line:match("/fathom (%l+)$") or "-" end
T.eq(table.concat(order, ","), "-,modules,profile,theme,scale,minimap,perf,takeover,wizard,welcome,fishing", "in a fixed order")
for _, line in ipairs(ns.HelpLines()) do T.check(not line:find("|", 1, true), "no | in help (the game reads it as a code): " .. line) end
SlashCmdList.FATHOM("perf now")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Usage: /fathom perf.", "a command that takes nothing, given something: usage")
SlashCmdList.FATHOM("theme Neutral")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Theme set to Neutral.", "theme set, as a sentence")
before = #T.world.printed
SlashCmdList.FATHOM("theme copy Neutral")
T.eq(#T.world.printed, before + 1, "theme copy with a word missing: one line")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Usage: /fathom theme copy <from> <name>.", "its usage")
ns.AddCommand("perf", "/fathom perf", "show how much memory and CPU each part uses", ns.commands.perf)
T.eq(#ns.HelpLines(), #helpLines, "adding a command again replaces it")
ns.Print()
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r:", "an empty print is just the name")
SlashCmdList.FATHOM("scale huge")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Usage: /fathom scale [percent].", "a bad value prints only the usage")
ns.Print("lower case start.")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Lower case start.", "messages start with a capital")
ns.Print("/fathom help")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: /fathom help", "a command line is left as typed")
T.eq(ns.L["Some text"], "Some text", "string table gives the English")

-- Review fixes (#18).
-- Off during Fire doesn't skip the next subscriber.
got = {}
local selfOff = {}
ns.bus.On("OFF", function() got[#got + 1] = "a"; ns.bus.Off("OFF", selfOff) end, selfOff)
ns.bus.On("OFF", function() got[#got + 1] = "b" end)
ns.bus.Fire("OFF")
T.eq(table.concat(got, ","), "a,b", "Off during Fire skips nobody")
got = {}
ns.bus.Fire("OFF")
T.eq(table.concat(got, ","), "b", "removed subscriber gone next time")
T.check(not pcall(ns.bus.Off, "OFF", nil), "Off without an owner refused")

-- A key run out of combat drops a stale queued call.
ran = {}
T.enterCombat()
ns.combat.Run(function() ran[#ran + 1] = "old" end, "stale")
T.world.combat = false -- lockdown lifted, flush not run yet
ns.combat.Run(function() ran[#ran + 1] = "new" end, "stale")
T.leaveCombat()
T.eq(table.concat(ran, ","), "new", "stale keyed call dropped")

-- A queued call that errors doesn't stop the rest; combat mid-flush keeps
-- the rest queued.
ran, errors = {}, {}
T.enterCombat()
ns.combat.Run(function() error("bad") end)
ns.combat.Run(function() ran[#ran + 1] = "after" end)
ns.combat.Run(function() T.world.combat = true end)
ns.combat.Run(function() ran[#ran + 1] = "later" end)
T.leaveCombat()
T.eq(#errors, 1, "queued error reported")
T.eq(table.concat(ran, ","), "after", "combat mid-flush stops the flush")
T.eq(ns.combat.Pending(), 1, "rest stays queued")
T.leaveCombat()
T.eq(table.concat(ran, ","), "after,later", "rest runs after the next combat")

-- OnReady errors are reported, not thrown; host:Off.
errors = {}
chat:OnReady(function() error("ready boom") end)
T.eq(#errors, 1, "OnReady error reported")
local hits = 0
chat:On("PROFILE_CHANGED", function() hits = hits + 1 end)
chat:Off("PROFILE_CHANGED")
ns.SetProfileChanged()
ns.DB.CreateProfile("Other")
SlashCmdList.FATHOM("profile Other")
T.eq(hits, 0, "host:Off unsubscribes")

-- Spec change switches profile and fires PROFILE_CHANGED.
SlashCmdList.FATHOM("profile -")
ns.DB.CreateProfile("Shadow")
FathomDB.assign.spec["PRIEST:3"] = "Shadow"
T.world.player.spec = 3
changed = nil
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.eq(changed, "Shadow", "spec change fires PROFILE_CHANGED")
T.eq(ns.DB.ActiveProfile(), ns.DB.GetProfile("Shadow"), "active profile follows spec")

-- Profile names with spaces; no name prints the active one.
ns.DB.CreateProfile("My Raid")
SlashCmdList.FATHOM("profile My Raid")
T.eq(changed, "My Raid", "profile name with spaces")
SlashCmdList.FATHOM("profile")
T.check(T.world.printed[#T.world.printed]:find("Active profile: My Raid", 1, true), "no name prints the active profile")

-- Settings page spec is copied, not changed.
local spec = { build = function() end }
chat:AddSettingsPage(spec)
T.check(spec.key == nil, "caller's page table untouched")

T.done("host")

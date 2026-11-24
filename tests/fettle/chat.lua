-- Chinwag as Fettle's Chat module (roadmap 1.12): loads through the core,
-- keeps its settings in FettleDB.global.Chat and the character's in
-- FettleCharDB.data.Chat, and uses per-build global names. The standalone
-- build's behaviour is covered by tests/chinwag.lua, which loads the same
-- module code through Standalone/Host.lua.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.ChatFrame1 = _G.DEFAULT_CHAT_FRAME
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" } }
_G.ChatFrameMixin = {}
T.addon("Fettle_Chat")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Chat.status, "loaded", "Chat module loaded")
local ns = T.world.addons.Fettle_Chat.ns
T.check(ns.host.isFettle, "Fettle host in use")
T.eq(_G.SLASH_FETTLE_CHAT1, "/chinwag", "/chinwag under the Fettle prefix")
T.check(SlashCmdList.FETTLE_CHAT ~= nil and SlashCmdList.CHINWAG == nil, "no standalone slash global")
T.check(rawget(FettleDB.global, "Chat") and rawget(FettleDB.global, "Chat").profile ~= nil, "settings stored account-wide in FettleDB")
T.eq(rawget(FettleDB.global, "Chat").enabled, true, "on inside Fettle")
T.check(ChinwagDB == nil and ChinwagCharDB == nil, "standalone saved variables untouched")
T.check(ns.UI.LOGO:find("Fettle_Chat\\media", 1, true), "logo from the module folder")
T.eq(ns.UI.hex("accent"), "ff8000", "colour codes from the theme")
T.check(F.settingsPages.Chat ~= nil, "a page in Fettle's settings")

-- A theme change builds the windows again with the new colours.
local builds = 0
local realBuild = ns.Windows.Build
ns.Windows.Build = function(...) builds = builds + 1 return realBuild(...) end
F.Themes.Set("neutral")
T.check(builds > 0, "theme change redraws the chat windows")
ns.Windows.Build = realBuild

-- /chinwag off switches the module off (Fettle's switch), not a flag of its own.
SlashCmdList.FETTLE_CHAT("off")
T.check(not F.Modules.IsEnabled("Chat"), "/chinwag off switches the Chat module off")
T.eq(rawget(FettleDB.global, "Chat").enabled, true, "its own flag left alone")
-- /chinwag on switches it back on.
SlashCmdList.FETTLE_CHAT("on")
T.check(F.Modules.IsEnabled("Chat"), "/chinwag on switches the Chat module on")
SlashCmdList.FETTLE_CHAT("off")

-- Logout: history is saved before Fettle saves and prunes, and with Chat
-- switched off the player's own whisper setting comes back.
local chatDB = ns.host:GetDB()
chatDB.oldWhisperMode = "popout"
T.world.cvars.whisperMode = "inline"
ns.Windows.ExportHistory = function() return { { "hello", 1, 1, 1, 0, { "SAY" } } } end
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleCharDB")
local savedChar = T.world.sv.FettleCharDB
T.check(savedChar.data and savedChar.data.Chat and savedChar.data.Chat.history
    and savedChar.data.Chat.history[1][1] == "hello", "history survives logout in FettleCharDB")
T.eq(T.world.cvars.whisperMode, "popout", "whisper setting given back when Chat is off")
T.eq(chatDB.oldWhisperMode, nil, "and forgotten")

-- Taking over from standalone Chinwag copies both its tables.
T.reset()
T.world.sv = { ChinwagDB = { enabled = true, profile = { fontSize = 15 } }, ChinwagCharDB = { useOwn = true, profile = { fontSize = 11 }, history = { "hi" } } }
T.addon("Fettle_Chat", { enabled = false })
T.world.addons.Chinwag = { meta = {}, enabled = true, loaded = true }
_G.ChinwagDB, _G.ChinwagCharDB = T.world.sv.ChinwagDB, T.world.sv.ChinwagCharDB
F = T.loadAddon("Fettle")
local m = F.Modules.byKey.Chat
T.check(F.Takeover.Copy(m), "copied")
T.eq(rawget(F.DB.account.global, "Chat").profile.fontSize, 15, "account settings copied")
T.eq(rawget(F.DB.char.data, "Chat").profile.fontSize, 11, "this character's own settings copied")
T.eq(rawget(F.DB.char.data, "Chat").history[1], "hi", "and its history")
-- Taken over again: what Fettle has for the character stays.
_G.ChinwagCharDB.history = { "newer standalone" }
F.Takeover.Copy(m)
T.eq(rawget(F.DB.char.data, "Chat").history[1], "hi", "character data Fettle has is kept")

-- A standalone the player had switched off: settings come along, the
-- module stays off.
T.reset()
T.world.sv = { ChinwagDB = { enabled = false, profile = { fontSize = 15 } } }
T.addon("Fettle_Chat", { enabled = false })
T.world.addons.Chinwag = { meta = {}, enabled = true, loaded = true }
_G.ChinwagDB = T.world.sv.ChinwagDB
F = T.loadAddon("Fettle")
T.login()
T.eq(F.Takeover.Run({ F.Modules.byKey.Chat }), 1, "taken over")
T.check(not F.Modules.IsEnabled("Chat"), "switched-off Chinwag: the module stays off")
T.eq(rawget(F.DB.account.global, "Chat").profile.fontSize, 15, "its settings copied anyway")
-- With Chat on, logout leaves Chinwag's whisper setting alone.
T.reset()
T.addon("Fettle_Chat")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local on = T.world.addons.Fettle_Chat.ns.host:GetDB()
on.oldWhisperMode = "popout"
T.world.cvars.whisperMode = "inline"
T.fire("PLAYER_LOGOUT")
T.eq(T.world.cvars.whisperMode, "inline", "Chat on: whisper setting stays inline at logout")
local lines = {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = text end }
-- One slash pattern (2.17): an unknown command says so and points at help.
SlashCmdList["FETTLE_CHAT"]("xyz")
T.check(lines[#lines]:find("Chinwag|r: Unknown command 'xyz'. Type /chinwag help.", 1, true), "/chinwag unknown command, in Chinwag's name")
SlashCmdList["FETTLE_CHAT"]("help")
T.check(lines[#lines]:find("/chinwag on", 1, true), "/chinwag help lists the commands")
T.done("chat")

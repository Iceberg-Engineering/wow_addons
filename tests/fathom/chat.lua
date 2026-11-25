-- Chinwag as Fathom's Chat module (roadmap 1.12): loads through the core,
-- keeps its settings in FathomDB.global.Chat and the character's in
-- FathomCharDB.data.Chat, and uses per-build global names. The standalone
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
-- The game's chat font object, with an outline (another addon's, or the
-- game's own outline setting).
_G.ChatFontNormal = T.newObject("Font", "ChatFontNormal")
_G.ChatFontNormal.font = { "Fonts\\ARIALN.TTF", 14, "OUTLINE" }
T.addon("Fathom_Chat")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Chat.status, "loaded", "Chat module loaded")
local ns = T.world.addons.Fathom_Chat.ns
T.check(ns.host.isFathom, "Fathom host in use")
T.eq(_G.SLASH_FATHOM_CHAT1, "/chinwag", "/chinwag under the Fathom prefix")
T.check(SlashCmdList.FATHOM_CHAT ~= nil and SlashCmdList.CHINWAG == nil, "no standalone slash global")
T.check(rawget(FathomDB.global, "Chat") and rawget(FathomDB.global, "Chat").profile ~= nil, "settings stored account-wide in FathomDB")
T.eq(rawget(FathomDB.global, "Chat").enabled, true, "on inside Fathom")
T.check(ChinwagDB == nil and ChinwagCharDB == nil, "standalone saved variables untouched")
T.check(ns.UI.LOGO:find("Fathom_Chat\\media", 1, true), "logo from the module folder")
T.eq(ns.UI.hex("accent"), "ff8000", "colour codes from the theme")
T.check(F.settingsPages.Chat ~= nil, "a page in Fathom's settings")

-- A theme change builds the windows again with the new colours.
local builds = 0
local realBuild = ns.Windows.Build
ns.Windows.Build = function(...) builds = builds + 1 return realBuild(...) end
F.Themes.Set("neutral")
T.check(builds > 0, "theme change redraws the chat windows")
ns.Windows.Build = realBuild

-- Chat lines in Fathom's Text font (the Fonts and text page), at the
-- player's chat text size, keeping the game chat font's outline: a font
-- family whose roman member is the Text font and whose other alphabets
-- are the game chat font's, so Cyrillic and CJK names still show.
local profile = ns.Options.profile()
local view = ns.Windows.Frame(1).views[1]
local ARIALN = "Fonts\\ARIALN.TTF"
local function face(v) return (v:GetFont()) end
local function family(v) return v:GetFontObject() end
local function member(fam, alphabet)
    for _, m in ipairs(fam and fam.members or {}) do
        if m.alphabet == alphabet then return m end
    end
end
T.eq(profile.themeFont, true, "on by default")
T.check(family(view) ~= nil, "lines follow a font family")
T.eq(face(view), F.Themes.Font("body"), "chat lines in the Text font in use")
T.eq(select(2, view:GetFont()), profile.fontSize, "at the chat text size")
T.eq(select(3, view:GetFont()), "OUTLINE", "keeping the chat font's outline")
for _, alphabet in ipairs({ "russian", "korean", "simplifiedchinese", "traditionalchinese" }) do
    local m = member(family(view), alphabet)
    T.check(m and m.file:find("^Fonts\\") and m.height == profile.fontSize and m.flags == "OUTLINE",
        alphabet .. " letters in the game's chat font for them, at the chat size and outline")
end
T.check(family(view) ~= _G.ChatFontNormal, "the game's chat font object itself untouched")
T.eq(_G.ChatFontNormal.font[1], ARIALN, "and its file")
F.Themes.SetChosenFont("body", F.Themes.FONTS.mono)
T.eq(face(view), F.Themes.FONTS.mono, "a font picked on Fonts and text reaches chat")
T.eq(select(2, view:GetFont()), profile.fontSize, "the size unchanged")
local monoFamily = family(view)
ns.Options.lookChanged()
T.eq(family(view), monoFamily, "the same family reused, not a new one per redraw")
profile.fontSize = 17
ns.Options.lookChanged()
T.eq(face(view), F.Themes.FONTS.mono, "a new chat text size keeps the font")
T.eq(select(2, view:GetFont()), 17, "at the new size")
-- Off: the game's chat font (as a family too, at the chat size).
profile.themeFont = false
ns.Options.lookChanged()
T.eq(face(view), ARIALN, "off: the game's chat font")
T.eq(select(2, view:GetFont()), 17, "at the chat text size")
T.eq(member(family(view), "korean").file, "Fonts\\2002.TTF", "with every alphabet")
-- Off while the game's text is in Fathom's fonts: still the game's chat
-- font (the game text switch leaves the chat fonts alone).
F.GameFonts.Set(true)
T.eq(face(view), ARIALN, "game's text on, chat switch off: the game's chat font")
T.eq(_G.ChatFontNormal.font[1], ARIALN, "the chat font object untouched by the game text switch")
profile.themeFont = true
ns.Options.lookChanged()
T.eq(face(view), F.Themes.FONTS.mono, "chat switch on again")
-- The game text switch redraws chat (everything restyles).
local builds2 = 0
local realBuild2 = ns.Windows.Build
ns.Windows.Build = function(...) builds2 = builds2 + 1 return realBuild2(...) end
F.GameFonts.Set(false)
T.check(builds2 > 0, "flipping the game text switch redraws the chat windows")
ns.Windows.Build = realBuild2
profile.fontSize = 13
F.Themes.SetChosenFont("body", "")
ns.Options.lookChanged()
-- Russian, Korean and Chinese clients keep the game's chat font.
local realLocale = GetLocale
_G.GetLocale = function() return "ruRU" end
T.eq((ns.Windows.LineFont(profile)), ARIALN, "a Russian client: the game's chat font")
_G.GetLocale = realLocale
-- No CreateFontFamily (an old client): the file itself.
local realCFF = _G.CreateFontFamily
_G.CreateFontFamily = nil
T.eq(ns.Windows.LineFamily("x", 13, ""), nil, "no family without CreateFontFamily")
_G.CreateFontFamily = realCFF
-- A file the client refuses (not loaded yet): tried on a hidden font
-- string of Chinwag's own first, then the game chat font's file as the
-- roman member.
T.world.refusedFonts[F.Themes.FONTS.mono] = true
F.Themes.SetChosenFont("body", F.Themes.FONTS.mono)
T.eq(face(view), ARIALN, "a refused file falls back to the game's chat font")
T.eq(member(family(view), "roman").file, ARIALN, "as the family's roman member")
T.world.refusedFonts[F.Themes.FONTS.mono] = nil
ns.Options.lookChanged()
T.eq(face(view), F.Themes.FONTS.mono, "the file once the client takes it")
F.Themes.SetChosenFont("body", "")
ns.Options.lookChanged()
-- The other alphabets read from the game chat font's own family where it
-- has one (GetFontObjectForAlphabet), the built-in list otherwise.
local function alphabetFont(file)
    local o = T.newObject("Font")
    o.font = { file, 14, "OUTLINE" }
    return o
end
_G.ChatFontNormal.alphabets = { korean = alphabetFont("Fonts\\K_Pagetext.TTF"), russian = alphabetFont("Fonts\\FRIZQT___CYR.TTF") }
local fam = ns.Windows.LineFamily("Fonts\\Probe.ttf", 15, "OUTLINE")
T.eq(member(fam, "korean").file, "Fonts\\K_Pagetext.TTF", "korean member read from the game")
T.eq(member(fam, "russian").file, "Fonts\\FRIZQT___CYR.TTF", "russian member read from the game")
T.eq(member(fam, "simplifiedchinese").file, "Fonts\\ARHei.ttf", "an alphabet the game doesn't report: the list's file")
_G.ChatFontNormal.alphabets = nil
fam = ns.Windows.LineFamily("Fonts\\Probe.ttf", 16, "OUTLINE")
T.eq(member(fam, "korean").file, "Fonts\\2002.TTF", "no game member: the list's file")
rawset(_G.ChatFontNormal, "GetFontObjectForAlphabet", false)
fam = ns.Windows.LineFamily("Fonts\\Probe.ttf", 17, "OUTLINE")
T.eq(member(fam, "korean").file, "Fonts\\2002.TTF", "a client without the method: the list's file")
rawset(_G.ChatFontNormal, "GetFontObjectForAlphabet", nil)
-- A damaged value is repaired to the default.
T.eq(ns.Core.Sanitize({ themeFont = "yes" }).themeFont, true, "a damaged value back to on")

-- /chinwag off switches the module off (Fathom's switch), not a flag of its own.
SlashCmdList.FATHOM_CHAT("off")
T.check(not F.Modules.IsEnabled("Chat"), "/chinwag off switches the Chat module off")
T.eq(rawget(FathomDB.global, "Chat").enabled, true, "its own flag left alone")
-- /chinwag on switches it back on.
SlashCmdList.FATHOM_CHAT("on")
T.check(F.Modules.IsEnabled("Chat"), "/chinwag on switches the Chat module on")
SlashCmdList.FATHOM_CHAT("off")

-- A channel name the server turns down: inside Fathom the line is in Chat's name.
do
    local joined, said = {}, {}
    local oldChat = _G.DEFAULT_CHAT_FRAME
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
    _G.JoinPermanentChannel = function(name) joined[#joined + 1] = name end
    _G.GetChannelName = function() return 0 end
    local p = ns.Options.profile()
    p.autoJoin = true
    p.windows[1].tabs[1].channels = { mybad = "MyBad" }
    p.channelStrikes = { mybad = 1 }
    ns.ResetJoinSession()
    T.fire("PLAYER_ENTERING_WORLD", true, false)
    T.advance(5)
    T.eq(joined[1], "MyBad", "joined after login")
    T.fire("CHAT_MSG_CHANNEL_NOTICE", "INVALID_NAME", "", "", "", "", "", 0, 0, "")
    T.eq(p.badChannels.mybad, true, "turned down on the second login")
    T.check(said[#said]:find("Chat|r: The server won't let you join the channel \"MyBad\", so Chat has stopped", 1, true),
        "said in Chat's name: " .. tostring(said[#said]))
    _G.JoinPermanentChannel, _G.GetChannelName = nil, nil
    _G.DEFAULT_CHAT_FRAME = oldChat
    p.windows[1].tabs[1].channels = {}
end

-- Logout: history is saved before Fathom saves and prunes, and with Chat
-- switched off the player's own whisper setting comes back.
local chatDB = ns.host:GetDB()
chatDB.oldWhisperMode = "popout"
T.world.cvars.whisperMode = "inline"
ns.Windows.ExportHistory = function() return { { "hello", 1, 1, 1, 0, { "SAY" } } } end
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomCharDB")
local savedChar = T.world.sv.FathomCharDB
T.check(savedChar.data and savedChar.data.Chat and savedChar.data.Chat.history
    and savedChar.data.Chat.history[1][1] == "hello", "history survives logout in FathomCharDB")
T.eq(T.world.cvars.whisperMode, "popout", "whisper setting given back when Chat is off")
T.eq(chatDB.oldWhisperMode, nil, "and forgotten")

-- Taking over from standalone Chinwag copies both its tables.
T.reset()
T.world.sv = { ChinwagDB = { enabled = true, profile = { fontSize = 15 } }, ChinwagCharDB = { useOwn = true, profile = { fontSize = 11 }, history = { "hi" } } }
T.addon("Fathom_Chat", { enabled = false })
T.world.addons.Chinwag = { meta = {}, enabled = true, loaded = true }
_G.ChinwagDB, _G.ChinwagCharDB = T.world.sv.ChinwagDB, T.world.sv.ChinwagCharDB
F = T.loadAddon("Fathom")
local m = F.Modules.byKey.Chat
T.check(F.Takeover.Copy(m), "copied")
T.eq(rawget(F.DB.account.global, "Chat").profile.fontSize, 15, "account settings copied")
T.eq(rawget(F.DB.char.data, "Chat").profile.fontSize, 11, "this character's own settings copied")
T.eq(rawget(F.DB.char.data, "Chat").history[1], "hi", "and its history")
-- Taken over again: what Fathom has for the character stays.
_G.ChinwagCharDB.history = { "newer standalone" }
F.Takeover.Copy(m)
T.eq(rawget(F.DB.char.data, "Chat").history[1], "hi", "character data Fathom has is kept")

-- A standalone the player had switched off: settings come along, the
-- module stays off.
T.reset()
T.world.sv = { ChinwagDB = { enabled = false, profile = { fontSize = 15 } } }
T.addon("Fathom_Chat", { enabled = false })
T.world.addons.Chinwag = { meta = {}, enabled = true, loaded = true }
_G.ChinwagDB = T.world.sv.ChinwagDB
F = T.loadAddon("Fathom")
T.login()
T.eq(F.Takeover.Run({ F.Modules.byKey.Chat }), 1, "taken over")
T.check(not F.Modules.IsEnabled("Chat"), "switched-off Chinwag: the module stays off")
T.eq(rawget(F.DB.account.global, "Chat").profile.fontSize, 15, "its settings copied anyway")
-- With Chat on, logout leaves Chinwag's whisper setting alone.
T.reset()
T.addon("Fathom_Chat")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local on = T.world.addons.Fathom_Chat.ns.host:GetDB()
on.oldWhisperMode = "popout"
T.world.cvars.whisperMode = "inline"
T.fire("PLAYER_LOGOUT")
T.eq(T.world.cvars.whisperMode, "inline", "Chat on: whisper setting stays inline at logout")
local lines = {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = text end }
-- One slash pattern (2.17): an unknown command says so and points at help.
SlashCmdList["FATHOM_CHAT"]("xyz")
T.check(lines[#lines]:find("Chinwag|r: Unknown command 'xyz'. Type /chinwag help.", 1, true), "/chinwag unknown command, in Chinwag's name")
SlashCmdList["FATHOM_CHAT"]("help")
T.check(lines[#lines]:find("/chinwag on", 1, true), "/chinwag help lists the commands")
T.done("chat")

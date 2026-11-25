-- Chinwag: replaces the game's chat window with its own windows and tabs.
-- Settings are account-wide, so every character gets the same tabs,
-- channels, colours and window positions. A character can opt out and keep
-- its own. Standalone, they are ChinwagDB and ChinwagCharDB; inside Fathom
-- (the Chat module), FathomDB.global.Chat and the character's module data.
-- Both come from the host (Setup.lua or FathomSetup.lua).

local addonName, ns = ...
local Core, Capture, Windows, Options, UI = ns.Core, ns.Capture, ns.Windows, ns.Options, ns.UI

local db, char
local started = false

local function active() return Core.Active(db, char) end

local function say(words)
    -- A whole sentence after the name, starting with a capital (2.17).
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. UI.hex(UI.ACCENT) .. "Chinwag|r: " .. words:gsub("^%l", string.upper))
end

local applyButtons

local function rebuild()
    if started then
        Windows.Build(active())
        applyButtons()
    end
    Options.Refresh()
end

---------------------------------------------------------------------------
-- The game's chat settings, colours and channels
---------------------------------------------------------------------------

local function maxWindows()
    return (Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxChatWindows)
        or NUM_CHAT_WINDOWS or 10
end

local function importFromGame()
    if not (GetChatWindowInfo and GetChatWindowMessages and GetChatWindowChannels) then return false end
    local p = active()
    local windows, size = Core.ImportFromGame({
        count = maxWindows(),
        combatLog = (COMBATLOG and COMBATLOG.GetID and COMBATLOG:GetID()) or 2,
        windowInfo = GetChatWindowInfo,
        messages = GetChatWindowMessages,
        channels = GetChatWindowChannels,
    })
    if not windows then return false end
    p.needsImport = false
    p.windows = windows
    if size then p.fontSize = math.min(math.max(size, 8), 24) end
    rebuild()
    return true
end

local function applyColors()
    if not (ChangeChatColor and ChatTypeInfo) then return end
    for key, c in pairs(active().colors) do
        if ChatTypeInfo[key] and type(c) == "table" and #c == 3 then
            ChangeChatColor(key, c[1], c[2], c[3])
        end
    end
end

-- Your channels are joined one at a time, JOIN_GAP seconds apart. The
-- server answers a name it won't take with CHAT_MSG_CHANNEL_NOTICE
-- "INVALID_NAME". The game's own text for it ("Invalid channel name")
-- names no channel, and nothing documents that the notice's channel name
-- (arg4, or its base name, arg9) is the name tried. So:
-- * A notice that names a channel (read only when Secret.Readable says it
--   can be) is trusted for that name alone: one we tried in the last
--   NAMED_WINDOW seconds is turned down at once; any other is not ours.
-- * A nameless notice within NAMELESS_WINDOW of a join (well inside the
--   gap, so a late answer to one join isn't put on the next) is a strike
--   against the name just tried, at most one per session. Two sessions
--   with a strike turn it down. A join that worked clears its strikes.
-- A turned-down name goes in p.badChannels, gets one line in chat and is
-- not tried again until the player ticks it again on a tab (Options).
local JOIN_GAP, NAMELESS_WINDOW, NAMED_WINDOW = 3, 1.5, 10
local STRIKES = 2
local joinQueue, joining, pending
local tried, struck = {}, {} -- this session: [key] = { display, at }; [key] = true

local readable = ns.host:Secret().Readable
local NAME = ns.host.isFathom and "Chat" or "Chinwag"

local function joinNext()
    joining = false
    while joinQueue and #joinQueue > 0 do
        local entry = table.remove(joinQueue, 1)
        local p = active()
        local id = GetChannelName(entry.display)
        -- An id we can't read: leave the channel alone this time.
        if readable(id) and not p.badChannels[entry.key] then
            if type(id) == "number" and id > 0 then
                p.channelStrikes[entry.key] = nil -- in it: the name works
            elseif not id or id == 0 then
                pending = { key = entry.key, display = entry.display, at = GetTime() }
                tried[entry.key] = pending
                JoinPermanentChannel(entry.display)
                joining = true
                C_Timer.After(JOIN_GAP, joinNext)
                return
            end
        end
    end
end

local function joinChannels()
    local p = active()
    if not (p.autoJoin and JoinPermanentChannel and GetChannelName) then return end
    local server = EnumerateServerChannels and { EnumerateServerChannels() } or {}
    local queue = {}
    for key, display in pairs(Core.WantedChannels(p, server)) do
        -- Each name at most once a session.
        if not tried[key] then queue[#queue + 1] = { key = key, display = display } end
    end
    table.sort(queue, function(a, b) return a.key < b.key end)
    joinQueue = queue
    -- A chain already running takes the new list; it never runs twice.
    if not joining then joinNext() end
end

local function turnDown(key, display)
    local p = active()
    p.channelStrikes[key] = nil
    if p.badChannels[key] then return end
    p.badChannels[key] = true
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. UI.hex(UI.ACCENT) .. NAME .. "|r: "
        .. ns.host.L["The server won't let you join the channel \"%s\", so %s has stopped trying. Take it off your tab or pick another name; to try it again, tick it again on a tab."]:format(display, NAME))
end

-- The name a notice carries, as a channel key, or nil.
local function namedKey(n)
    if readable(n) and type(n) == "string" and n ~= "" then return Core.ChannelKey(n) end
end

-- CHAT_MSG_CHANNEL_NOTICE. Its text can be secret while chat is locked
-- down: then nothing is read.
local function onChannelNotice(kind, channelName, baseName)
    if not (readable(kind) and kind == "INVALID_NAME") then return end
    local now = GetTime()
    local named = namedKey(channelName) or namedKey(baseName)
    if named then
        local t = tried[named] or tried[namedKey(baseName) or ""]
        if t and now - t.at <= NAMED_WINDOW then
            if pending == t then pending = nil end
            turnDown(t.key, t.display)
        end
        return
    end
    if not pending or now - pending.at > NAMELESS_WINDOW then return end
    local t = pending
    pending = nil
    if struck[t.key] then return end -- one strike a session
    struck[t.key] = true
    local p = active()
    p.channelStrikes[t.key] = (p.channelStrikes[t.key] or 0) + 1
    if p.channelStrikes[t.key] >= STRIKES then turnDown(t.key, t.display) end
end
ns.OnChannelNotice = onChannelNotice -- (the tests call it)
ns.ResetJoinSession = function() tried, struck, pending, joinQueue, joining = {}, {}, nil, nil, false end -- (tests: a new login)

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------

Capture.sink = Windows.Add
Capture.placeEditBox = Windows.PlaceEditBox
Windows.onSettings = function(wi, ti) Options.Open(wi, ti) end
Options.profile = active
Options.charState = function() return char.useOwn and true or false end
Options.setUseOwn = function(on)
    Core.SetUseOwn(db, char, on)
    rebuild()
    applyColors()
end
Options.shareOwn = function()
    Core.ShareOwn(db, char)
    rebuild()
    say("this character's tabs and settings are now shared by all your characters, this one included.")
end
Options.import = function()
    if not importFromGame() then say("couldn't read the game's chat settings.") end
end
Options.changed = rebuild
applyButtons = function()
    -- Not while Chinwag's windows are hidden ("neither"): the buttons would
    -- float on their own where window 1 is.
    if started then Capture.SetGameButtonsShown(active().gameButtons and not Windows.hideAll, Windows.Frame(1)) end
end

Options.lookChanged = function()
    if started then
        Windows.ApplyLook()
        applyButtons()
    end
end
Options.tabChanged = function(wi, ti) if started then Windows.RefreshTab(wi, ti) end end
Options.tabRenamed = function(wi) if started then Windows.Relayout(wi) end end

-- Which chat shows (Fathom's Chat page, roadmap R2.4): Chinwag's windows
-- (db.showWindows) and the game's chat windows (db.hideGame hides them).
-- Applied at once, except that the game's chat windows, once hidden, come
-- back only after a /reload. Returns true in that case.
function ns.ApplyShow()
    if not started then return false end
    Windows.hideAll = db.showWindows == false
    if db.hideGame ~= false then
        Capture.HideGame()
        if Capture.oldWhisperMode and not db.oldWhisperMode then db.oldWhisperMode = Capture.oldWhisperMode end
    end
    rebuild()
    return db.hideGame == false and Capture.GameHidden()
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

local HELP = {
    "/chinwag - open or close the settings",
    "/chinwag import - take the tabs from the game's chat settings (replaces Chinwag's)",
    "/chinwag reset - move the windows back to the bottom left",
    "/chinwag copy - copy the text of the tab you're looking at",
    "/chinwag off - go back to the game's chat window (after /reload)",
    "/chinwag on - use Chinwag again (after /reload)",
}

-- Global names come from the build's prefix (Chinwag or Fathom_Chat), so
-- the two builds never share one.
local PREFIX = ns.host.prefix:upper()
_G["SLASH_" .. PREFIX .. "1"] = "/chinwag"
SlashCmdList[PREFIX] = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" or cmd == "options" or cmd == "settings" then
        if started then Options.Toggle() else say("Chinwag is off. Type /chinwag on, then /reload.") end
    elseif cmd == "import" then
        Options.import()
    elseif cmd == "copy" then
        if started then
            local w = active().windows[1]
            Windows.CopyTab(1, w.selected)
        end
    elseif cmd == "reset" then
        if started then Windows.ResetPositions() end
    elseif cmd == "off" then
        if ns.host.isFathom then
            Fathom.Modules.SetEnabled("Chat", false)
        else
            db.enabled = false
        end
        say("Chinwag is off from the next /reload. The game's chat window comes back.")
    elseif cmd == "on" then
        if ns.host.isFathom then
            Fathom.Modules.SetEnabled("Chat", true)
        else
            db.enabled = true
        end
        say("Chinwag is on from the next /reload.")
    elseif cmd == "help" then
        for _, line in ipairs(HELP) do say(line) end
    else
        -- Chinwag's own name, as every other Chinwag line.
        DEFAULT_CHAT_FRAME:AddMessage("|cff" .. UI.hex(UI.ACCENT) .. "Chinwag|r: "
            .. ns.host.L["Unknown command '%s'. Type /chinwag help."]:format(cmd))
    end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

-- At logout, through the host (inside Fathom that is before the core saves
-- and prunes the module's data).
ns.host:OnLogout(function()
    if not db then return end
    if started then
        -- Saved per character: each character keeps its own chat.
        local p = active()
        char.history = p.keepHistory and Windows.ExportHistory(p.historyHours * 3600) or nil
    end
    -- Switched off in Fathom this session: a module that is off never
    -- loads, so give back the player's own whisper setting now.
    if ns.host.isFathom and db.oldWhisperMode and SetCVar and not Fathom.Modules.IsEnabled("Chat") then
        SetCVar("whisperMode", db.oldWhisperMode)
        db.oldWhisperMode = nil
    end
end)

-- A new theme: build the windows again with its colours (the kit only
-- restyles its own parts, not the colours set from the settings).
ns.host:On("THEME_CHANGED", function()
    if started then rebuild() end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "EDIT_MODE_LAYOUTS_UPDATED")
pcall(events.RegisterEvent, events, "UPDATE_CHAT_WINDOWS")
pcall(events.RegisterEvent, events, "CHAT_MSG_CHANNEL_NOTICE")
-- This addon's files have loaded: set up. From its own ADDON_LOADED, or
-- (inside Fathom) from the core right after it loads the module, as the
-- client may not pass a load-on-demand addon its own ADDON_LOADED when it
-- is loaded during another addon's (Linus, 2026-11-24). The event, when it
-- comes, is during the load and so first; the core's call then does nothing.
-- Inside Fathom a late event does nothing either; a standalone sets up again
-- on every ADDON_LOADED of its own, as before.
local loaded = false
local function onLoaded(fromEvent)
    if loaded and (not fromEvent or ns.host.OnLoaded) then return end
    loaded = true
    ns.setups = (ns.setups or 0) + 1 -- (the tests count them)
    db, char = Core.InitDB(ns.host:GetDB(), ns.host:GetCharDB())
    -- Inside Fathom the module being loaded means it is on (it is
    -- switched off in /fathom, which keeps it from loading at all).
    if ns.host.isFathom then db.enabled = true end
    if not db.enabled and db.oldWhisperMode and SetCVar then
        -- Chinwag is off: give back the player's own whisper setting.
        SetCVar("whisperMode", db.oldWhisperMode)
        db.oldWhisperMode = nil
    end
    if db.enabled then
        started = true
        local p = active()
        if p.keepHistory then
            Windows.ImportHistory(char.history, p.historyHours * 3600)
        end
        -- After the lines are back: "One window", if it was open, gets a
        -- tab for the latest conversations in them; per-person windows
        -- start closed.
        Core.DropPersonWhisperTabs(p, Windows.Conversations)
        Core.SelectGeneral(p)
        char.history = nil
        Windows.hideAll = db.showWindows == false
        if db.hideGame == false and db.oldWhisperMode and SetCVar then
            -- The game's chat kept ("both"): an earlier session set
            -- whispers inline for Chinwag; give back the player's own.
            SetCVar("whisperMode", db.oldWhisperMode)
            db.oldWhisperMode = nil
        end
        Capture.Start(db.hideGame == false)
        if FCF_OpenTemporaryWindow then hooksecurefunc("FCF_OpenTemporaryWindow", Windows.PopOutWhisper) end
        if Capture.oldWhisperMode then db.oldWhisperMode = Capture.oldWhisperMode end
        Windows.Build(active())
        applyButtons()
        -- Switched on in Fathom after login: the login steps now.
        if IsLoggedIn() then
            C_Timer.After(0, Windows.PlaceEditBoxes)
            C_Timer.After(2, applyColors)
            C_Timer.After(5, function()
                if active().needsImport then importFromGame() end
                joinChannels()
            end)
        end
    end
end
if ns.host.OnLoaded then ns.host:OnLoaded(function() onLoaded(false) end) end

events:SetScript("OnEvent", function(_, event, arg1, arg2, ...)
    if event == "ADDON_LOADED" and arg1 == addonName then
        onLoaded(true)
    elseif not started then
        return
    elseif event == "CHAT_MSG_CHANNEL_NOTICE" then
        -- arg4 is the channel name, arg9 its base name (checked with
        -- Secret.Readable before they are read).
        local _, _, channelName, _, _, _, _, baseName = arg2, ...
        onChannelNotice(arg1, channelName, baseName)
    elseif event == "PLAYER_LOGIN" then
        -- Labels made before our fonts loaded can come up blank; set them again.
        C_Timer.After(1, UI.Refont)
    elseif event == "EDIT_MODE_LAYOUTS_UPDATED" or event == "UPDATE_CHAT_WINDOWS" then
        -- The game lays out its (hidden) chat after these; put our input box back.
        C_Timer.After(0, Windows.PlaceEditBoxes)
    elseif event == "PLAYER_ENTERING_WORLD" then
        applyButtons() -- again, in case the game moved them back
        C_Timer.After(0, Windows.PlaceEditBoxes)
        C_Timer.After(1, Windows.PlaceEditBoxes)
        local isLogin, isReload = arg1, arg2
        if isLogin or isReload then
            C_Timer.After(2, applyColors)
            -- Late, so the game's synced chat settings have arrived.
            C_Timer.After(5, function()
                if active().needsImport then importFromGame() end
                joinChannels()
            end)
        end
    end
end)

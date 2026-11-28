-- Chinwag capture: gets every chat line, formatted exactly as the game would,
-- without touching how the game's own chat code runs.
--
-- How (and why it stays out of trouble):
-- * Chinwag has its own hidden "capture" frame. It listens to the chat events
--   (CHAT_MSG_*) and hands each one to the game's own formatter
--   (ChatFrameMixin.MessageEventHandler) with the capture frame as the chat
--   window. So links, class colours, flags, language tags and other addons'
--   chat filters all work, and the game's own chat windows are never written
--   to. Everything that formatter writes, it writes on Chinwag's frame.
-- * The game's chat windows are moved into a hidden frame and stop listening
--   to CHAT_MSG_* (UnregisterEvent, no fields written). They still print the
--   lines that come from elsewhere (system events, slash commands, addons'
--   print()); a hooksecurefunc on their AddMessage picks those up. A hook
--   never changes or taints the game's own code path.
-- * The game's input box stays the game's: Chinwag only moves it under its
--   window (SetParent / SetPoint), so typing, slash commands and macros run
--   exactly as before.
-- * Secret values: the formatter runs in a pcall. If it fails (for example on
--   text the game has made secret), Chinwag shows the bare text instead and
--   never reads it. Channel names are checked with issecretvalue before any
--   string work.

local _, ns = ...
local Core = ns.Core

local Capture = {}
ns.Capture = Capture

local isSecret = ns.host:Secret().IsSecret
Capture.IsSecret = isSecret

local eventGroups -- event -> { group keys }
local idToType -- ChatTypeInfo id -> chat type
local capture -- our hidden capture frame
local current -- the record being built while the formatter runs
local dedupe = Core.NewDeduper()
local hidden -- parent for the game's chat windows
local handledFrames = {} -- Blizzard chat frames we hid and hooked
local watchedFrames = {} -- Blizzard chat frames whose AddMessage we hooked
-- True while the game's chat windows are kept (Fathom's "both" choice,
-- roadmap R2.4): Chinwag still reads every line, but leaves the game's
-- windows, their input box, buttons and whisper setting alone. Hiding them
-- later works at once; showing them again needs a /reload.
local keepGame = false
local editBoxes = {} -- the game's input boxes we moved

Capture.sink = function() end -- set by Chinwag.lua: sink(text, r, g, b, rec)

-- Whispers are formatted by the game's own (hidden) main window, not by
-- Chinwag's frame: that keeps the /r reply target, the whisper sound and the
-- taskbar flash in the game's own secure code. Chinwag picks the line up from
-- that window's AddMessage.
local GAME_FORMATS = { CHAT_MSG_WHISPER = true, CHAT_MSG_BN_WHISPER = true }
Capture.GAME_FORMATS = GAME_FORMATS

local function chatEvents()
    local list, seen = {}, {}
    local function add(e)
        if type(e) == "string" and e:sub(1, 9) == "CHAT_MSG_" and not seen[e] then
            seen[e] = true
            list[#list + 1] = e
        end
    end
    for _, events in pairs(ChatTypeGroup or {}) do
        for _, e in pairs(events) do add(e) end
    end
    add("CHAT_MSG_CHANNEL")
    add("CHAT_MSG_COMMUNITIES_CHANNEL")
    return list
end

local function buildIdMap()
    idToType = {}
    for chatType, info in pairs(ChatTypeInfo or {}) do
        if type(info) == "table" and info.id then idToType[info.id] = chatType end
    end
end

-- Groups of a line printed with a chat type id (or none: an addon print).
local function groupsForId(id)
    if id == nil then return { "ADDON" } end
    if not idToType then buildIdMap() end
    local chatType = idToType[id]
    if not chatType then buildIdMap(); chatType = idToType[id] end
    if not chatType then return { "SYSTEM" } end
    local groups = eventGroups and eventGroups["CHAT_MSG_" .. chatType]
    if groups then return groups end
    if ChatTypeGroup and ChatTypeGroup[chatType] then return { chatType } end
    if chatType:sub(1, 7) == "CHANNEL" then return { "CHANNEL" } end
    return { "SYSTEM" }
end
Capture.GroupsForId = groupsForId

---------------------------------------------------------------------------
-- The capture frame
---------------------------------------------------------------------------

local reported = {}
local secretLine -- below

local function emit(text, r, g, b, rec)
    local ok, err = pcall(Capture.sink, text, r, g, b, rec)
    if not ok and not isSecret(err) then
        -- Never let one bad line stop chat, but report each new error once.
        Capture.lastError = err
        if not reported[tostring(err)] and geterrorhandler then
            reported[tostring(err)] = true
            geterrorhandler()(err)
        end
    end
end

-- The game's formatter calls this (capture:AddMessage(...)). It can also
-- call it later, after the event (a friend-online notice waits for an icon);
-- those lines are routed by their chat type id.
local function captureAddMessage(_, text, r, g, b, id)
    if not current then
        emit(text, r, g, b, { groups = groupsForId(id) })
        return
    end
    current.emitted = true
    emit(text, r, g, b, current.rec)
end

local function updateLanguages()
    if GetDefaultLanguage then capture.defaultLanguage = GetDefaultLanguage() end
    if GetAlternativeDefaultLanguage then capture.alternativeDefaultLanguage = GetAlternativeDefaultLanguage() end
end

-- Events whose first argument is a token ("YOU_LEFT", "FRIEND_ONLINE"),
-- not text: no fallback line for those.
local TOKEN_EVENTS = {
    CHAT_MSG_CHANNEL_NOTICE = true, CHAT_MSG_CHANNEL_NOTICE_USER = true, CHAT_MSG_BN_INLINE_TOAST_ALERT = true,
    CHAT_MSG_IGNORED = true, CHAT_MSG_FILTERED = true, CHAT_MSG_RESTRICTED = true,
}

-- The channel tags the game's chat window puts in front of a line, for
-- when its own line format (CHAT_<TYPE>_GET) is missing.
local TAGS = {
    GUILD = "CHAT_MSG_GUILD", OFFICER = "CHAT_MSG_OFFICER", PARTY = "CHAT_MSG_PARTY",
    PARTY_LEADER = "CHAT_MSG_PARTY_LEADER", RAID = "CHAT_MSG_RAID", RAID_LEADER = "CHAT_MSG_RAID_LEADER",
    RAID_WARNING = "CHAT_MSG_RAID_WARNING", INSTANCE_CHAT = "CHAT_MSG_INSTANCE_CHAT",
    INSTANCE_CHAT_LEADER = "CHAT_MSG_INSTANCE_CHAT_LEADER",
}
Capture.TAGS = TAGS

-- A line as the game's chat window writes it ("[Guild] [Name]: text",
-- "[Name] says: text"), from parts that may be secret: the game's own line
-- format, else the channel tag. Errors when the game refuses to join a
-- secret into a string (the caller has it in a pcall).
-- Lines whose text already names the sender.
local NAMED_IN_TEXT = { TEXT_EMOTE = true, ACHIEVEMENT = true, GUILD_ACHIEVEMENT = true, GUILD_ITEM_LOOTED = true }

secretLine = function(chatType, sender, text)
    if NAMED_IN_TEXT[chatType] then return text end
    if not (isSecret(sender) or (type(sender) == "string" and sender ~= "")) then
        local tag = TAGS[chatType] and _G[TAGS[chatType]]
        if type(tag) == "string" and tag ~= "" then return "[" .. tag .. "] " .. text end
        return text
    end
    local name = sender
    if Ambiguate then
        -- Guild members without their realm, as the game shows them.
        local ok, short = pcall(Ambiguate, sender, chatType == "GUILD" and "guild" or "none")
        if ok and type(short) == "string" then name = short end
    end
    local fmt = _G["CHAT_" .. chatType .. "_GET"]
    if type(fmt) == "string" and fmt:find("%s", 1, true) then
        -- An emote names its sender without brackets ("Bo waves").
        local who = chatType == "EMOTE" and name or ("[" .. name .. "]")
        local ok, head = pcall(string.format, fmt, who)
        if ok and type(head) == "string" then return head .. text end
    end
    local tag = TAGS[chatType] and _G[TAGS[chatType]]
    local head = (type(tag) == "string" and tag ~= "") and ("[" .. tag .. "] ") or ""
    return head .. "[" .. name .. "]: " .. text
end

local function fallbackLine(event, ...)
    local text, sender = ...
    if text == nil or TOKEN_EVENTS[event] then return end
    local chatType = event:sub(10)
    local info = ChatTypeInfo and ChatTypeInfo[chatType] or nil
    local r, g, b = 1, 1, 1
    if info then r, g, b = info.r or 1, info.g or 1, info.b or 1 end
    if not isSecret(text) and not isSecret(sender) and type(sender) == "string" and sender ~= ""
        and type(text) == "string" then
        text = "[" .. sender .. "]: " .. text
    elseif isSecret(text) or isSecret(sender) then
        -- In a boss fight or a rated match the game hides chat from addons:
        -- the text and the sender are secret and the formatter fails. Still
        -- say who wrote it, and where ("[Guild]"), if the game lets addon
        -- code join a secret into a string; if it refuses, the bare text.
        local ok, line = pcall(secretLine, chatType, sender, text)
        if ok then text = line end
    end
    return text, r, g, b
end

-- Lines that belong to a whisper conversation, and who it is with (arg2).
local WHISPER_EVENTS = {
    CHAT_MSG_WHISPER = true, CHAT_MSG_WHISPER_INFORM = true, CHAT_MSG_BN_WHISPER = true,
    CHAT_MSG_BN_WHISPER_INFORM = true, CHAT_MSG_AFK = true, CHAT_MSG_DND = true,
}

local function tagWhisper(rec, event, partner)
    if not WHISPER_EVENTS[event] then return rec end
    if isSecret(partner) then
        rec.whisper = false -- a whisper, but we can't tell from whom
    else
        rec.whisper, rec.whisperName = Core.WhisperKey(partner)
        if rec.whisper == nil then rec.whisper = false end
    end
    return rec
end
Capture.TagWhisper = tagWhisper

local function onChatEvent(event, ...)
    local rec
    if event == "CHAT_MSG_CHANNEL" then
        local channelName = select(9, ...)
        if isSecret(channelName) then
            rec = { channel = false }
        else
            rec = { channel = Core.ChannelKey(channelName) or false }
        end
    else
        rec = { groups = eventGroups[event] or { "SYSTEM" } }
    end
    tagWhisper(rec, event, (select(2, ...)))

    -- The formatter only shows channel lines for channels this "window"
    -- listens to; give it exactly this line's channel.
    local channelName, zoneID = select(9, ...), select(7, ...)
    if not isSecret(channelName) and type(channelName) == "string" then
        capture.channelList = { channelName }
        capture.zoneChannelList = { (not isSecret(zoneID)) and zoneID or 0 }
    else
        capture.channelList = {}
        capture.zoneChannelList = {}
    end

    current = { rec = rec }
    local ok = false
    if ChatFrameMixin and ChatFrameMixin.MessageEventHandler then
        ok = pcall(ChatFrameMixin.MessageEventHandler, capture, event, ...)
    end
    local emitted = current.emitted
    current = nil
    if not ok and not emitted then
        local text, r, g, b = fallbackLine(event, ...)
        if text ~= nil then emit(text, r, g, b, rec) end
    end
end

local function makeCapture()
    capture = CreateFrame("Frame", nil, UIParent)
    capture:SetSize(1, 1)
    capture:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100)
    capture:SetAlpha(0)
    capture:SetID(1) -- the formatter reads window 1's font size
    capture:Show() -- the formatter flashes tabs of hidden windows; ours is "shown"
    capture.AddMessage = captureAddMessage
    capture.channelList, capture.zoneChannelList, capture.messageTypeList = {}, {}, {}
    -- The formatter updates "its" input box on some channel notices; give it
    -- a stand-in so it never touches the game's real one from here.
    local nop = function() end
    capture.editBox = {
        UpdateNewcomerEditBoxHint = nop, UpdateHeader = nop, SetChatType = nop, SetStickyType = nop,
        SetChannelTarget = nop, SetTellTarget = nop,
    }
    capture.UpdateDefaultChatTarget = nop
    updateLanguages()

    for _, e in ipairs(chatEvents()) do
        if not GAME_FORMATS[e] then pcall(capture.RegisterEvent, capture, e) end
    end
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED", "NEUTRAL_FACTION_SELECT_RESULT" }) do
        pcall(capture.RegisterEvent, capture, e)
    end
    capture:SetScript("OnEvent", function(_, event, ...)
        if event:sub(1, 9) == "CHAT_MSG_" then
            onChatEvent(event, ...)
        else
            updateLanguages()
        end
    end)
end

---------------------------------------------------------------------------
-- The game's chat windows
---------------------------------------------------------------------------

local silencedEvents

-- Stop a game chat window from listening to chat lines (Chinwag gets them).
local function silence(frame)
    if not silencedEvents then silencedEvents = chatEvents() end
    local main = frame == DEFAULT_CHAT_FRAME
    for _, e in ipairs(silencedEvents) do
        if main and GAME_FORMATS[e] then
            if not frame:IsEventRegistered(e) then pcall(frame.RegisterEvent, frame, e) end
        elseif frame:IsEventRegistered(e) then
            frame:UnregisterEvent(e)
        end
    end
end

local function isCombatLog(frame)
    return frame == COMBATLOG or (IsCombatLog and IsCombatLog(frame))
end

-- Lines the game's windows still print themselves: system events, slash
-- command output, addons' print().
local function onBlizzardAddMessage(frame, text, r, g, b, id, _, _, event, eventArgs)
    if isCombatLog(frame) then return end -- the combat log isn't chat
    if type(event) == "string" and event:sub(1, 9) == "CHAT_MSG_" then
        if GAME_FORMATS[event] and (frame == DEFAULT_CHAT_FRAME or keepGame) then
            -- Kept game windows: a whisper shown in two of them is one line.
            if keepGame and dedupe(GetTime(), frame, text, id) then return end
            local partner = type(eventArgs) == "table" and eventArgs[2] or nil
            emit(text, r, g, b, tagWhisper({ groups = eventGroups[event] or { "WHISPER" } }, event, partner))
            return
        end
        -- Chinwag already has this line from its own frame. A hidden window
        -- shouldn't print it (we silenced it), but if the game re-registered
        -- an event, silence it again.
        if not keepGame then silence(frame) end
        return
    end
    if dedupe(GetTime(), frame, text, id) then return end
    if r == nil and id == nil then
        r, g, b = 1, 1, 1
        local info = ChatTypeInfo and ChatTypeInfo.SYSTEM
        if info then r, g, b = info.r, info.g, info.b end
    end
    emit(text, r, g, b, { groups = groupsForId(id) })
end

local function takeEditBox(frame)
    local box = frame.editBox or _G[(frame:GetName() or "") .. "EditBox"]
    if box and not editBoxes[box] then
        editBoxes[box] = true
        Capture.placeEditBox(box)
    end
end

-- Hear what a game chat window prints (once per window).
local function watchFrame(frame)
    if not frame or watchedFrames[frame] then return end
    watchedFrames[frame] = true
    hooksecurefunc(frame, "AddMessage", onBlizzardAddMessage)
end

local function handleFrame(frame)
    if not frame or handledFrames[frame] then return end
    handledFrames[frame] = true
    watchFrame(frame)
    frame:SetParent(hidden)
    local tab = _G[(frame:GetName() or "") .. "Tab"]
    if tab then tab:SetParent(hidden) end
    silence(frame)
    -- The game sets a window's message types again on some events; silence
    -- it again right after.
    for _, method in ipairs({ "RegisterForMessages", "AddMessageGroup", "AddSingleMessageType",
        "RemoveMessageGroup", "UnregisterAllMessageGroups", "RemoveAllMessageGroups" }) do
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, silence) end
    end
    takeEditBox(frame)
end

local function eachGameChat(fn)
    for _, name in ipairs(CHAT_FRAMES or {}) do fn(_G[name]) end
    local max = (Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxChatWindows) or NUM_CHAT_WINDOWS or 10
    for i = 1, max do fn(_G["ChatFrame" .. i]) end
end

function Capture.HideGameChat()
    if keepGame then
        -- Kept: only hear what they print.
        eachGameChat(watchFrame)
        return
    end
    eachGameChat(handleFrame)
    for _, name in ipairs({ "GeneralDockManager", "QuickJoinToastButton", "CombatLogQuickButtonFrame_Custom" }) do
        local f = _G[name]
        if f then f:SetParent(hidden) end
    end
end

-- Inline whispers: Chinwag shows whispers in its tabs, and "pop out"
-- whisper windows would land in the hidden frame. (Chinwag.lua keeps the
-- old value and puts it back on /chinwag off.)
local function inlineWhispers()
    if GetCVar and SetCVar and GetCVar("whisperMode") ~= "inline" then
        Capture.oldWhisperMode = GetCVar("whisperMode")
        SetCVar("whisperMode", "inline")
    end
end

-- Hide the game's chat windows now, after they were kept ("both" changed
-- to Chinwag's or neither). Safe at any time: chat windows aren't protected.
function Capture.HideGame()
    if not keepGame or not capture then return end
    keepGame = false
    Capture.HideGameChat()
    inlineWhispers()
end

-- True when the game's chat windows were hidden this session (they come
-- back only after a /reload).
function Capture.GameHidden()
    return next(handledFrames) ~= nil
end

function Capture.KeepsGame() return keepGame end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

-- The game's small chat buttons (chat menu, channels, voice, text to
-- speech). Their own home is inside the game's (hidden) chat window, so when
-- shown they go in a column on the left of Chinwag's window 1 (`anchor`).
-- The voice deafen/mute buttons hang under the channel button by themselves.
local GAME_BUTTONS = { "ChatFrameMenuButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton", "TextToSpeechButtonFrame" }

function Capture.SetGameButtonsShown(on, anchor)
    -- Kept game windows keep their own buttons.
    if not hidden or keepGame then return end
    on = on and anchor ~= nil
    for _, name in ipairs(GAME_BUTTONS) do
        local b = _G[name]
        if b and b.SetParent then b:SetParent(on and UIParent or hidden) end
    end
    if not on then return end
    local menu, channel, speech = _G.ChatFrameMenuButton, _G.ChatFrameChannelButton, _G.TextToSpeechButtonFrame
    if menu and menu.SetPoint then
        menu:ClearAllPoints()
        if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
        menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -2, 0)
    end
    if channel and channel.SetPoint then
        channel:ClearAllPoints()
        if channel.SetClampedToScreen then channel:SetClampedToScreen(true) end
        if menu and menu.SetPoint then
            channel:SetPoint("TOP", menu, "BOTTOM", 0, -2)
        else
            channel:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -2, 0)
        end
    end
    if speech and speech.SetPoint then
        speech:ClearAllPoints()
        if speech.SetClampedToScreen then speech:SetClampedToScreen(true) end
        speech:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", -4, 0)
    end
end

-- keep: leave the game's chat windows as they are (Fathom's "both").
function Capture.Start(keep)
    if capture then return end
    keepGame = keep and true or false
    eventGroups = Core.BuildEventGroups(ChatTypeGroup)
    buildIdMap()
    hidden = CreateFrame("Frame", nil, UIParent)
    hidden:Hide()
    Capture.hidden = hidden
    makeCapture()
    -- Lines the game's main window got before Chinwag started.
    local main = DEFAULT_CHAT_FRAME
    if main and main.GetNumMessages and main.GetMessageInfo then
        for i = 1, tonumber(main:GetNumMessages()) or 0 do
            local ok, text, r, g, b, id = pcall(main.GetMessageInfo, main, i)
            if ok and text ~= nil then emit(text, r, g, b, { groups = groupsForId(id) }) end
        end
    end
    Capture.HideGameChat()
    -- Whisper windows the game opens later, and any window made later.
    if FCF_OpenTemporaryWindow then hooksecurefunc("FCF_OpenTemporaryWindow", Capture.HideGameChat) end
    if FCF_OpenNewWindow then hooksecurefunc("FCF_OpenNewWindow", Capture.HideGameChat) end
    if not keepGame then inlineWhispers() end
end

-- Test hooks.
Capture._onChatEvent = onChatEvent
Capture._onBlizzardAddMessage = onBlizzardAddMessage
function Capture._capture() return capture end

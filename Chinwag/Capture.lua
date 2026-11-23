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

local function isSecret(v)
    return issecretvalue ~= nil and v ~= nil and issecretvalue(v) and true or false
end
Capture.IsSecret = isSecret

local eventGroups -- event -> { group keys }
local idToType -- ChatTypeInfo id -> chat type
local capture -- our hidden capture frame
local current -- the record being built while the formatter runs
local dedupe = Core.NewDeduper()
local hidden -- parent for the game's chat windows
local handledFrames = {} -- Blizzard chat frames we hid and hooked
local editBoxes = {} -- the game's input boxes we moved

Capture.sink = function() end -- set by Chinwag.lua: sink(text, r, g, b, rec)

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

-- The game's formatter calls this (capture:AddMessage(...)).
local function captureAddMessage(_, text, r, g, b)
    if not current then return end
    current.emitted = true
    emit(text, r, g, b, current.rec)
end

local function updateLanguages()
    if GetDefaultLanguage then capture.defaultLanguage = GetDefaultLanguage() end
    if GetAlternativeDefaultLanguage then capture.alternativeDefaultLanguage = GetAlternativeDefaultLanguage() end
end

local function fallbackLine(event, ...)
    local text, sender = ...
    if text == nil then return end
    local chatType = event:sub(10)
    local info = ChatTypeInfo and ChatTypeInfo[chatType] or nil
    local r, g, b = 1, 1, 1
    if info then r, g, b = info.r or 1, info.g or 1, info.b or 1 end
    if not isSecret(text) and not isSecret(sender) and type(sender) == "string" and sender ~= ""
        and type(text) == "string" then
        text = "[" .. sender .. "]: " .. text
    end
    return text, r, g, b
end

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
    updateLanguages()

    for _, e in ipairs(chatEvents()) do pcall(capture.RegisterEvent, capture, e) end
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
    for _, e in ipairs(silencedEvents) do
        if frame:IsEventRegistered(e) then frame:UnregisterEvent(e) end
    end
end

local function isCombatLog(frame)
    return frame == COMBATLOG or (IsCombatLog and IsCombatLog(frame))
end

-- Lines the game's windows still print themselves: system events, slash
-- command output, addons' print().
local function onBlizzardAddMessage(frame, text, r, g, b, id, _, _, event)
    if isCombatLog(frame) then return end -- the combat log isn't chat
    if type(event) == "string" and event:sub(1, 9) == "CHAT_MSG_" then
        -- Shouldn't happen (we silenced it), but if the game re-registered
        -- an event, Chinwag already has this line from its own frame.
        silence(frame)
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

local function handleFrame(frame)
    if not frame or handledFrames[frame] then return end
    handledFrames[frame] = true
    frame:SetParent(hidden)
    local tab = _G[(frame:GetName() or "") .. "Tab"]
    if tab then tab:SetParent(hidden) end
    silence(frame)
    hooksecurefunc(frame, "AddMessage", onBlizzardAddMessage)
    -- The game sets a window's message types again on some events; silence
    -- it again right after.
    for _, method in ipairs({ "RegisterForMessages", "AddMessageGroup", "AddSingleMessageType" }) do
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, silence) end
    end
    takeEditBox(frame)
end

function Capture.HideGameChat()
    for _, name in ipairs(CHAT_FRAMES or {}) do handleFrame(_G[name]) end
    local max = (Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxChatWindows) or NUM_CHAT_WINDOWS or 10
    for i = 1, max do handleFrame(_G["ChatFrame" .. i]) end
    for _, name in ipairs({ "GeneralDockManager", "QuickJoinToastButton", "CombatLogQuickButtonFrame_Custom" }) do
        local f = _G[name]
        if f then f:SetParent(hidden) end
    end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

function Capture.Start()
    if capture then return end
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
    -- Chinwag shows whispers in its tabs; "pop out" whisper windows would land in the hidden frame.
    if GetCVar and SetCVar and GetCVar("whisperMode") ~= "inline" then
        SetCVar("whisperMode", "inline")
    end
end

-- Test hooks.
Capture._onChatEvent = onChatEvent
Capture._onBlizzardAddMessage = onBlizzardAddMessage
function Capture._capture() return capture end

-- Hubbub windows: one or more chat windows, each with tabs. Every tab is a
-- ScrollingMessageFrame (the game's own chat widget), so links, scrolling,
-- fading and text selection behave like the game's chat.

local _, ns = ...
local Core, UI = ns.Core, ns.UI
local color = UI.color

local Windows = {}
ns.Windows = Windows

local HISTORY = 1000 -- lines kept for rebuilding tabs when their filters change
local history, head, count = {}, 0, 0
local frames = {} -- window frames by index

-- Stacking. Every window is in the LOW strata; with equal frame levels the
-- order they overlap in was left to chance (after a /reload a whisper
-- window could draw under the main one). So window i starts at its own
-- level, LEVEL_STEP apart: higher windows above lower ones, with room for
-- each window's children (the bar and tabs +1 to +3, the lines +1, the
-- grip and "to the newest line" button +10, the input box's background).
-- Windows are top-level, so clicking one (its title bar, tabs or buttons;
-- the lines take no clicks) raises it, and a whisper window is raised when
-- it opens or a whisper arrives in it. Each raise lifts a window's level
-- past the others, so a window already in front isn't raised again, and
-- Windows.Build puts every window back at its own level.
local LEVEL_STEP = 20
function Windows.Level(i) return 1 + (i - 1) * LEVEL_STEP end

local topWi -- the window last brought to the front (nil: as built)

-- Brings window wi (not the main one) to the front, if it is shown.
local function raise(wi)
    local f = wi and wi ~= 1 and wi ~= topWi and frames[wi]
    if f and f:IsShown() and f.Raise then
        f:Raise()
        topWi = wi
    end
end
local ownViews = {} -- [view] = true, every Hubbub message view
local profile -- the active settings (set by Windows.Build)

Windows.onSettings = function() end -- (wi, ti) set by Hubbub.lua
-- True when Hubbub's windows are kept hidden ("neither" in Fathom's Chat
-- choice, roadmap R2.4): they are still built and fed, so lines and tabs
-- are there when they show again, and the game's input box still works,
-- in the same place, on its own.
Windows.hideAll = false

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------

-- True for text that would show as nothing: empty, spaces, or only colour
-- codes (some addons and game notices print those). Secret text counts as
-- something; Hubbub can't look inside it.
local function blank(text)
    if type(text) ~= "string" or ns.Capture.IsSecret(text) then return false end
    local bare = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
    return not bare:find("%S")
end
Windows.IsBlank = blank

local seq = 0 -- numbers each line, so a click on its timestamp finds it

local function remember(entry)
    seq = seq + 1
    entry.seq = seq
    head = head % HISTORY + 1
    history[head] = entry
    if count < HISTORY then count = count + 1 end
end

local function eachHistory(fn)
    local start = (head - count) % HISTORY
    for i = 1, count do fn(history[(start + i - 1) % HISTORY + 1]) end
end

function Windows.ClearHistory()
    history, head, count = {}, 0, 0
end

-- Lines to save for next time: no older than maxAge seconds, never secret
-- text (the game won't let that be saved, and Hubbub never reads it).
function Windows.ExportHistory(maxAge, now)
    local out, cutoff = {}, (now or time()) - maxAge
    local secret = ns.Capture.IsSecret
    eachHistory(function(e)
        -- Battle.net names (|K...|k) only work in the session they came from.
        if e.time >= cutoff and type(e.text) == "string" and not secret(e.text) and not e.text:find("|K", 1, true) then
            local rec = e.rec or {}
            -- Player links carry this session's line id (used to report a
            -- line); 0 means "no line" next session.
            local text = e.text:gsub("(|Hplayer:[^:|]*):%d+", "%1:0")
            out[#out + 1] = { text, e.r, e.g, e.b, e.time, rec.groups, rec.channel, rec.whisper, rec.whisperName }
        end
    end)
    return out
end

-- The latest `limit` whisper conversations in the chat history, newest
-- first (Core.Conversations).
function Windows.Conversations(limit)
    local lines = {}
    eachHistory(function(e) lines[#lines + 1] = e end)
    return Core.Conversations(lines, limit)
end

-- Lines saved last time, put back before any new line arrives.
function Windows.ImportHistory(list, maxAge, now)
    if type(list) ~= "table" then return 0 end
    local cutoff, n = (now or time()) - maxAge, 0
    for _, s in ipairs(list) do
        if type(s) == "table" and type(s[1]) == "string" and tonumber(s[5]) and s[5] >= cutoff and not blank(s[1]) then
            local rec
            if s[7] ~= nil then rec = { channel = s[7] } else rec = { groups = type(s[6]) == "table" and s[6] or { "SYSTEM" } } end
            if s[8] ~= nil then rec.whisper, rec.whisperName = s[8], s[9] end
            remember({ text = s[1], r = s[2] or 1, g = s[3] or 1, b = s[4] or 1, time = s[5], rec = rec })
            n = n + 1
        end
    end
    return n
end

---------------------------------------------------------------------------
-- Lines
---------------------------------------------------------------------------

local function join(a, b) return a .. b end

local function display(view, e)
    local text = e.text
    if type(text) == "string" and not ns.Capture.IsSecret(text) then
        text = Core.Linkify(text)
        if profile.timestamps ~= "none" then
            -- The timestamp is a link: click it to copy the line.
            text = "|cff" .. UI.hex(UI.DIM) .. "|H" .. Core.LINE_LINK .. e.seq .. "|h"
                .. date(profile.timestamps, e.time) .. "|h|r " .. text
        end
    elseif ns.Capture.IsSecret(text) and profile.timestamps ~= "none" then
        -- A secret line (chat the game hides in a boss fight) gets its time
        -- too, as plain text with no copy link (it can't be copied), if the
        -- game lets addon code join a secret into a string.
        local stamp = "|cff" .. UI.hex(UI.DIM) .. date(profile.timestamps, e.time) .. "|r "
        local ok, joined = pcall(join, stamp, text)
        if ok then text = joined end
    end
    view:AddMessage(text, e.r, e.g, e.b)
end

local function findLine(n)
    local found
    eachHistory(function(e) if e.seq == n then found = e end end)
    return found
end

-- A tab's lines as plain text (secret lines can't be read, so they're left out).
function Windows.TabText(wi, ti)
    local w = profile and profile.windows[wi]
    local tab = w and w.tabs[ti]
    if not tab then return "" end
    local lines = {}
    local secret = ns.Capture.IsSecret
    eachHistory(function(e)
        if type(e.text) == "string" and not secret(e.text) and Core.Matches(tab, e.rec, profile) then
            local stamp = profile.timestamps ~= "none" and (date(profile.timestamps, e.time) .. " ") or ""
            lines[#lines + 1] = stamp .. Core.PlainText(e.text)
        end
    end)
    return table.concat(lines, "\n")
end

-- "Move to whisper window" from a name's menu in Hubbub: a Hubbub
-- window for that person (the game's own one is hidden).
function Windows.PopOutWhisper(chatType, target, source)
    if not (profile and ownViews[source]) then return end
    if chatType ~= "WHISPER" and chatType ~= "BN_WHISPER" then return end
    if type(target) ~= "string" or ns.Capture.IsSecret(target) then return end
    local key, shown = Core.WhisperKey(target)
    if not key then return end
    local mode = profile.whisperWindows == "combined" and "combined" or "each"
    local wi, ti, made, added = Core.WhisperTarget(profile, mode, key, shown)
    if made then Windows.Build(profile, true) end
    if added then
        profile.windows[wi].selected = ti
        Windows.AddTab(wi)
    end
    raise(wi)
end

function Windows.CopyTab(wi, ti)
    local tab = profile.windows[wi] and profile.windows[wi].tabs[ti]
    if tab then ns.Copy.Show("Copy: " .. tab.name, Windows.TabText(wi, ti), true) end
end

-- Hubbub's own links: web addresses and timestamps. True when handled.
local function ownLink(link)
    if type(link) ~= "string" or ns.Capture.IsSecret(link) then return false end
    local url = link:sub(1, #Core.URL_LINK) == Core.URL_LINK and link:sub(#Core.URL_LINK + 1)
    if url then
        ns.Copy.Show("Web link", url)
        return true
    end
    local n = link:sub(1, #Core.LINE_LINK) == Core.LINE_LINK and tonumber(link:sub(#Core.LINE_LINK + 1))
    if n then
        local e = findLine(n)
        if e and type(e.text) == "string" then ns.Copy.Show("Copy line", Core.PlainText(e.text)) end
        return true
    end
    return false
end
Windows.OwnLink = ownLink

local function safeDisplay(view, e)
    local ok = pcall(display, view, e)
    if not ok then
        Windows.displayFailures = (Windows.displayFailures or 0) + 1 -- (tests)
        pcall(view.AddMessage, view, e.text, e.r, e.g, e.b)
    end
end

-- A new chat line, from Capture.
function Windows.Add(text, r, g, b, rec)
    if text == nil or blank(text) then return end
    local e = { text = text, r = r or 1, g = g or 1, b = b or 1, rec = rec, time = time() }
    remember(e)
    if not profile then return end
    local madeWi, whisperWi, newTi
    if rec and rec.whisper ~= nil and profile.whisperWindows ~= "off" then
        -- Unknown partner (secret name): a tab of its own ("?").
        local wi, ti, made, added = Core.WhisperTarget(profile, profile.whisperWindows,
            Core.WhisperTabKey(rec), rec.whisperName)
        whisperWi = wi
        if made then
            Windows.Build(profile, true) -- the new window replays history, this line included
            madeWi = wi
        elseif added then
            -- A new person's tab in "One window": that window again (its
            -- other tabs keep their unread marks), this line included.
            -- The new tab's view has the line; the window's other tabs still
            -- get it below, unless the whole window was drawn again.
            if Windows.AddTab(wi) then madeWi = wi else newTi = ti end
            local f = frames[wi]
            if f and (ti ~= profile.windows[wi].selected or not f:IsShown()) then
                f.unread[ti] = true
                f.tabs[ti].refresh()
            end
        end
    end
    for wi, w in ipairs(profile.windows) do
        local f = wi ~= madeWi and frames[wi]
        for ti, tab in ipairs(w.tabs) do
            if Core.Matches(tab, rec, profile) and f and f.views[ti] and not (wi == whisperWi and ti == newTi) then
                safeDisplay(f.views[ti], e)
                if ti ~= w.selected or not f:IsShown() then
                    f.unread[ti] = true
                    f.tabs[ti].refresh()
                end
            end
        end
    end
    -- The whisper's window to the front (it may overlap the main one).
    raise(whisperWi)
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------

local LINK_TOOLTIPS = { item = true, spell = true, achievement = true, quest = true, enchant = true,
    talent = true, currency = true, currencyinfo = true, unit = true, mount = true, battlepet = false }

local function makeView(f)
    local v = CreateFrame("ScrollingMessageFrame", nil, f)
    v:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -28)
    v:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 6)
    v:SetJustifyH("LEFT")
    v:SetMaxLines(HISTORY)
    pcall(v.SetIndentedWordWrap, v, true)
    v:SetHyperlinksEnabled(true)
    pcall(v.SetTextCopyable, v, true)
    v:EnableMouseWheel(true)
    v:SetScript("OnMouseWheel", function(self, delta)
        if IsShiftKeyDown() then
            if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
        elseif IsControlKeyDown() then
            if delta > 0 then self:PageUp() else self:PageDown() end
        elseif delta > 0 then
            self:ScrollUp(); self:ScrollUp()
        else
            self:ScrollDown(); self:ScrollDown()
        end
        f.updateEnd()
    end)
    v:SetScript("OnHyperlinkClick", function(self, link, text, button)
        if ownLink(link) then return end
        -- As if the link had been clicked in the game's main chat window. A
        -- right-click opens a menu on the frame it's given, and the game's
        -- window is hidden, so the menu goes on this view; the view lends the
        -- game's input box for "Whisper" (a field on Hubbub's own frame).
        local frame = DEFAULT_CHAT_FRAME
        if button == "RightButton" then
            -- The game's channel menu only offers to move the channel into
            -- new game windows, which Hubbub hides: nothing to show.
            if type(link) == "string" and not ns.Capture.IsSecret(link) and link:sub(1, 8) == "channel:" then return end
            self.editBox = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
            frame = self
        end
        SetItemRef(link, text, button, frame)
    end)
    -- The player menu's "Move to whisper window" treats this view as a game
    -- chat window: give it window 1's id and the one method it calls
    -- (Hubbub opens its own whisper window, see Windows.PopOutWhisper).
    v:SetID(1)
    ownViews[v] = true
    v.ExcludePrivateMessageTarget = function() end
    v:SetScript("OnHyperlinkEnter", function(self, link)
        if ns.Capture.IsSecret(link) or type(link) ~= "string" then return end
        local kind = link:match("^([^:]+)")
        if kind and LINK_TOOLTIPS[kind] then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
        end
    end)
    v:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    v:Hide()
    return v
end

local function tabMenu(f, wi, ti)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        Windows.onSettings(wi, ti)
        return
    end
    MenuUtil.CreateContextMenu(f.tabs[ti], function(_, root)
        local tab = profile.windows[wi].tabs[ti]
        root:CreateTitle(tab.name)
        root:CreateButton("Settings...", function() Windows.onSettings(wi, ti) end)
        root:CreateButton("Copy text...", function() Windows.CopyTab(wi, ti) end)
        root:CreateButton("New tab", function()
            table.insert(profile.windows[wi].tabs, Core.NewTab("New tab", { "SAY" }))
            profile.windows[wi].selected = #profile.windows[wi].tabs
            Windows.Build(profile)
            Windows.onSettings(wi, #profile.windows[wi].tabs)
        end)
        if not (wi == 1 and #profile.windows[wi].tabs == 1) then
            root:CreateButton("Move to a new window", function()
                Core.MoveTab(profile, wi, ti, nil)
                Windows.Build(profile)
            end)
            for other = 1, #profile.windows do
                if other ~= wi then
                    root:CreateButton("Move to window " .. other, function()
                        Core.MoveTab(profile, wi, ti, other)
                        Windows.Build(profile)
                    end)
                end
            end
            root:CreateButton("|cff" .. UI.hex(UI.BAD) .. "Delete tab|r", function()
                Core.DeleteTab(profile, wi, ti)
                Windows.Build(profile)
            end)
        end
    end)
end

local function makeTabButton(f, ti)
    local b = CreateFrame("Button", nil, f.bar)
    b:SetHeight(UI.px(22))
    b.label = UI.text(b, "bodyBold", 12, UI.MUTED, "CENTER")
    b.label:SetPoint("CENTER", 0, 1)
    b.line = UI.fill(b, "ARTWORK", UI.ACCENT)
    b.line:SetPoint("BOTTOMLEFT", 4, 0)
    b.line:SetPoint("BOTTOMRIGHT", -4, 0)
    b.line:SetHeight(2)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnMouseDown", f.toFront)
    b:SetScript("OnDragStart", function() f.startMove() end)
    b:SetScript("OnDragStop", function() f.stopMove() end)
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            tabMenu(f, f.index, ti)
        else
            Windows.Select(f.index, ti)
        end
    end)
    b:SetScript("OnEnter", function() b.hover = true; b.refresh() end)
    b:SetScript("OnLeave", function() b.hover = false; b.refresh() end)
    b.refresh = function()
        local w = profile and profile.windows[f.index]
        local selected = w and w.selected == ti
        b.line:SetShown(selected)
        local hex = UI.MUTED
        if selected or b.hover then hex = UI.INK elseif f.unread[ti] then hex = UI.ACCENT end
        b.label:SetTextColor(color(hex))
    end
    return b
end

---------------------------------------------------------------------------
-- Windows
---------------------------------------------------------------------------

-- The size is saved only after resizing: a move keeps the saved size,
-- which may be bigger than the window drawn on this screen (FitScreen).
local function savePosition(f, withSize)
    local w = profile.windows[f.index]
    local point, _, rel, x, y = f:GetPoint(1)
    w.point = { point, rel, math.floor(x + 0.5), math.floor(y + 0.5) }
    if withSize then
        w.width, w.height = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
    end
    -- A whisper window: the next one opens here, at this size.
    Core.RememberWhisperWindow(profile, f.index, true)
end

-- The screen in UI units (UIParent), never below a window's least size.
local function screenSize()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if type(w) ~= "number" or w ~= w or w <= 0 then w = Core.MAX_SIZE[1] end
    if type(h) ~= "number" or h ~= h or h <= 0 then h = Core.MAX_SIZE[2] end
    return math.max(w, Core.MIN_SIZE[1]), math.max(h, Core.MIN_SIZE[2])
end

Core.ScreenSize = screenSize -- new whisper windows open on the screen

-- A window no bigger than the screen, and its resize grip stopping there.
-- The saved size is kept, so a window made on a bigger screen (or at a
-- smaller UI scale) gets it back there.
function Windows.FitScreen(f)
    local sw, sh = screenSize()
    if f.SetResizeBounds then f:SetResizeBounds(Core.MIN_SIZE[1], Core.MIN_SIZE[2], sw, sh) end
    local w = profile and profile.windows[f.index]
    if w then f:SetSize(math.min(w.width, sw), math.min(w.height, sh)) end
end

local function makeWindow(i)
    local f = CreateFrame("Frame", "HubbubWindow" .. i, UIParent)
    f.index = i
    f.views, f.tabs, f.unread = {}, {}, {}
    f:SetFrameStrata("LOW")
    f:SetFrameLevel(Windows.Level(i)) -- before any child is made
    if f.SetToplevel then f:SetToplevel(true) end
    -- A click on the window raises it (top-level): remember it's in front.
    f.toFront = function() topWi = f.index end
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    -- Positions are Hubbub's (account-wide), not the game's per-character layout cache.
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    Windows.FitScreen(f)
    f.bg = UI.fill(f, "BACKGROUND", UI.BG, 0.55)
    f.bg:SetAllPoints()
    f.borders = UI.border(f, UI.LINE)

    f.bar = CreateFrame("Frame", nil, f)
    f.bar:SetPoint("TOPLEFT", 1, -1)
    f.bar:SetPoint("TOPRIGHT", -1, -1)
    f.bar:SetHeight(UI.px(22)) -- (grows with the text size in windows, as its buttons do)
    f.bar:EnableMouse(true)
    f.bar:RegisterForDrag("LeftButton")
    f.bar:SetScript("OnMouseDown", f.toFront)
    f.barBg = UI.fill(f.bar, "BACKGROUND", UI.SURFACE, 0.8)
    f.barBg:SetAllPoints()

    f.startMove = function()
        if not profile.locked then f:StartMoving() end
    end
    -- withSize: after resizing (the grip), not after a move.
    f.stopMove = function(withSize)
        f:StopMovingOrSizing()
        if f.SetUserPlaced then f:SetUserPlaced(false) end
        savePosition(f, withSize == true)
        if f.index == 1 then Windows.PlaceEditBoxes() end
    end
    f.bar:SetScript("OnDragStart", f.startMove)
    f.bar:SetScript("OnDragStop", function() f.stopMove() end)

    f.settings = UI.glyphButton(f.bar, "...", 22, function()
        local w = profile.windows[f.index]
        Windows.onSettings(f.index, w.selected)
    end)
    f.settings:SetPoint("RIGHT", -2, 2)
    f.close = UI.glyphButton(f.bar, "\195\151", 20, function()
        Core.CloseWindow(profile, f.index)
        Windows.Build(profile)
    end)
    f.close:SetPoint("RIGHT", f.settings, "LEFT", -2, -2)
    f.add = UI.glyphButton(f.bar, "+", 20, function()
        local w = profile.windows[f.index]
        table.insert(w.tabs, Core.NewTab("New tab", { "SAY" }))
        w.selected = #w.tabs
        Windows.Build(profile)
        Windows.onSettings(f.index, #w.tabs)
    end)
    for _, b in ipairs({ f.settings, f.close, f.add }) do b:HookScript("OnMouseDown", f.toFront) end
    -- A new width (the grip) lays the tabs out again in the room there is.
    f:HookScript("OnSizeChanged", function()
        if profile and profile.windows[f.index] and f.tabs then Windows.Relayout(f.index) end
    end)
    -- A hidden window may not have measured its names: shown, it does.
    f:HookScript("OnShow", function()
        if profile and profile.windows[f.index] and f.tabs then Windows.Relayout(f.index) end
    end)

    -- Resize grip.
    f.grip = CreateFrame("Button", nil, f)
    f.grip:SetSize(14, 14)
    f.grip:SetPoint("BOTTOMRIGHT", -1, 1)
    f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    f.grip:SetFrameLevel(f:GetFrameLevel() + 10)
    f.grip:SetScript("OnMouseDown", function()
        f.toFront()
        if not profile.locked then f:StartSizing("BOTTOMRIGHT") end
    end)
    f.grip:SetScript("OnMouseUp", function() f.stopMove(true) end)

    -- Jump to the newest line when scrolled up.
    f.toEnd = CreateFrame("Button", nil, f)
    f.toEnd:SetSize(22, 22)
    f.toEnd:SetPoint("BOTTOMRIGHT", -16, 4)
    f.toEnd:SetFrameLevel(f:GetFrameLevel() + 10)
    f.toEnd:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollEnd-Up")
    f.toEnd:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollEnd-Down")
    f.toEnd:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    f.toEnd:SetScript("OnMouseDown", f.toFront)
    f.toEnd:SetScript("OnClick", function()
        local v = f.views[profile.windows[f.index].selected]
        if v then v:ScrollToBottom() end
        f.updateEnd()
    end)
    f.toEnd:Hide()
    f.updateEnd = function()
        local w = profile and profile.windows[f.index]
        local v = w and f.views[w.selected]
        f.toEnd:SetShown(v ~= nil and not v:AtBottom())
    end
    return f
end

-- The tabs, then "+", from the left; they stop short of the buttons on the
-- right ("...", and the close cross), which widen with a wide font. When
-- the tabs don't fit, the wide ones give way first and their names are cut
-- short ("...").
--
-- A name is measured with its font set again and its width unbounded; if a
-- name still measures nothing (the font isn't ready yet, which can last
-- more than a frame after a window or tab is made), the tabs are laid out
-- again after a few short waits, at most MEASURE_TRIES times, one series
-- per window. A tab's name is always held to its tab.
local MEASURE_WAITS = { 0, 0.1, 0.2, 0.3, 0.4 } -- (seconds between tries)
local layoutTabs
-- f.measuring is the running series' token ({ w = the window's entry, bad =
-- how many names were unmeasured }). A new series (another entry in this
-- frame, or more unmeasured names than before) replaces it, and the old
-- series then just stops.
local function measureLater(f, tok, try)
    if try > #MEASURE_WAITS or not (C_Timer and C_Timer.After) then
        if f.measuring == tok then f.measuring = nil end
        return
    end
    C_Timer.After(MEASURE_WAITS[try], function()
        if f.measuring ~= tok then return end
        local cur = frames[f.index]
        local cw = profile and profile.windows[f.index]
        if cur ~= f or cw ~= tok.w then f.measuring = nil return end
        local bad = layoutTabs(f, tok.w)
        if f.measuring ~= tok then return end -- (a layout began a new series)
        if bad > 0 then measureLater(f, tok, try + 1) else f.measuring = nil end
    end)
end

function layoutTabs(f, w)
    local x = 4
    local right = f.settings:GetWidth() + 2 + 2
    if f.close:IsShown() then right = right + f.close:GetWidth() + 2 end
    local room = (f:GetWidth() or 0) - x - right - 2 - f.add:GetWidth() - 4
    local want, total, bad = {}, 0, 0
    for ti, tab in ipairs(w.tabs) do
        local b = f.tabs[ti] or makeTabButton(f, ti)
        f.tabs[ti] = b
        b.label:SetWordWrap(false)
        -- (set the font again first: a text is never measured before its font)
        UI.setFontKey(b.label, b.label.fontKey, b.label.fontSize, b.label.fixedSize)
        b.label:SetWidth(0) -- (unbounded while measured)
        b.label:SetText(tab.name)
        local lw = UI.LineWidth(b.label)
        if tab.name ~= "" and lw < #tab.name then bad = bad + 1 end
        want[ti] = math.max(40, math.ceil(lw) + 18)
        total = total + want[ti]
    end
    local m = f.measuring
    if bad > 0 and (not m or m.w ~= w or bad > m.bad) then
        m = { w = w, bad = bad }
        f.measuring = m
        measureLater(f, m, 1)
    elseif m and m.w == w then
        m.bad = bad
    end
    -- Too wide: a cap that the wide tabs are cut to, the narrow ones kept.
    local cap
    if total > room and #w.tabs > 0 then
        local sorted = {}
        for ti = 1, #w.tabs do sorted[ti] = want[ti] end
        table.sort(sorted)
        local left, n = room, #sorted
        for i, v in ipairs(sorted) do
            local share = left / (n - i + 1)
            if v > share then cap = math.max(24, math.floor(share)) break end
            left = left - v
        end
    end
    for ti in ipairs(w.tabs) do
        local b = f.tabs[ti]
        local width = cap and math.min(want[ti], cap) or want[ti]
        b:SetWidth(width)
        b.label:SetWordWrap(false)
        b.label:SetWidth(width - 8) -- never wider than its tab
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", f.bar, "BOTTOMLEFT", x, 0)
        x = x + b:GetWidth()
        b:Show()
        b.refresh()
    end
    for ti = #w.tabs + 1, #f.tabs do f.tabs[ti]:Hide() end
    f.add:ClearAllPoints()
    f.add:SetPoint("LEFT", f.bar, "BOTTOMLEFT", x + 2, UI.px(22) / 2)
    return bad
end

local boxes = {} -- [game input box] = Hubbub's background frame behind it

local function boxShown()
    for box in pairs(boxes) do
        if box.IsShown and box:IsShown() then return true end
    end
    return false
end

-- Room at the bottom of window 1 for the input box while it's open inside.
local function setInset(f, only)
    if not (f and profile) then return end
    local inset = (f.index == 1 and profile.editBox == "inside" and boxShown()) and 32 or 6
    for _, v in ipairs(f.views) do
        if not only or v == only then
            v:ClearAllPoints()
            v:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -(UI.px(22) + 6))
            v:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, inset)
        end
    end
    f.toEnd:ClearAllPoints()
    f.toEnd:SetPoint("BOTTOMRIGHT", -16, inset - 2)
end

-- The font for chat lines. A font family, like the game's chat font: the
-- Latin letters (the roman member) in the line font, every other alphabet
-- in the game's chat font for it, so a Russian, Korean or Chinese name in
-- chat still shows. The line font is the game's chat font's own file, or
-- inside Fathom with themeFont on the Text font from Fathom's Fonts and
-- text page (on a Latin client only). Only the face changes: the size is
-- the player's chat text size, and an outline the game's chat font has
-- stays. Returns the line font's file and flags.
local NON_LATIN = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
function Windows.LineFont(p)
    local gameFile, _, flags
    if ChatFontNormal then gameFile, _, flags = ChatFontNormal:GetFont() end
    gameFile = gameFile or STANDARD_TEXT_FONT
    flags = type(flags) == "string" and flags or ""
    if p and p.themeFont and ns.host.isFathom and ns.host.FontFile and not NON_LATIN[GetLocale()] then
        return ns.host:FontFile("body") or gameFile, flags
    end
    return gameFile, flags
end

-- The game chat font's members for the other alphabets: read from the
-- game (ChatFontNormal:GetFontObjectForAlphabet) where it can say; this
-- table (Blizzard_Fonts_Shared, NumberFont_Shadow_Med, which
-- ChatFontNormal inherits) only when it can't.
local OTHERS = {
    { "russian", "Fonts\\ARIALN.TTF" },
    { "korean", "Fonts\\2002.TTF" },
    { "simplifiedchinese", "Fonts\\ARHei.ttf" },
    { "traditionalchinese", _G.WOW_PROJECT_ID == _G.WOW_PROJECT_MAINLINE and "Fonts\\arheiuhk_bd.TTF" or "Fonts\\bHEI01B.TTF" },
}
local function otherFile(alphabet, fallback)
    local chat = ChatFontNormal
    if chat and type(chat.GetFontObjectForAlphabet) == "function" then
        local ok, obj = pcall(chat.GetFontObjectForAlphabet, chat, alphabet)
        if ok and type(obj) == "table" and type(obj.GetFont) == "function" then
            local file = obj:GetFont()
            if type(file) == "string" and file ~= "" then return file end
        end
    end
    return fallback
end

-- A font file the client refuses (not loaded yet) can't be a member: tried
-- first on a hidden font string of Hubbub's own.
local probe
function Windows.Usable(file, size, flags)
    if not probe then
        local holder = CreateFrame("Frame")
        holder:Hide()
        probe = holder:CreateFontString()
    end
    local ok, set = pcall(probe.SetFont, probe, file, size, flags)
    return ok and set ~= false
end

local families = {} -- ["file|size|flags"] = font family made for it
local familyCount = 0
function Windows.LineFamily(file, size, flags)
    if type(CreateFontFamily) ~= "function" then return nil end
    local key = file .. "|" .. size .. "|" .. flags
    if families[key] then return families[key] end
    local members = { { alphabet = "roman", file = file, height = size, flags = flags } }
    for _, m in ipairs(OTHERS) do
        members[#members + 1] = { alphabet = m[1], file = otherFile(m[1], m[2]), height = size, flags = flags }
    end
    familyCount = familyCount + 1
    local ok, family = pcall(CreateFontFamily, ns.host.prefix .. "ChatLineFont" .. familyCount, members)
    if not ok or not family then return nil end
    families[key] = family
    return family
end

-- only: one view to give the look to (a tab just added); the others, and
-- their faded lines, are left as they are.
local function applyLook(f, only)
    setInset(f, only)
    local file, flags = Windows.LineFont(profile)
    if not Windows.Usable(file, profile.fontSize, flags) then
        -- Refused: the game's chat font's own file.
        file = ChatFontNormal and ChatFontNormal:GetFont() or STANDARD_TEXT_FONT
    end
    local family = Windows.LineFamily(file, profile.fontSize, flags)
    for _, v in ipairs(f.views) do
        if not only or v == only then
            if family then v:SetFontObject(family)
            else pcall(v.SetFont, v, file, profile.fontSize, flags) end
            v:SetShadowColor(0, 0, 0, 0.9)
            v:SetShadowOffset(1, -1)
            v:SetFading(profile.fade)
            v:SetTimeVisible(profile.fadeAfter)
            v:SetFadeDuration(3)
        end
    end
    f.bg:SetColorTexture(color(UI.BG, profile.bgAlpha))
    f.barBg:SetColorTexture(color(UI.SURFACE, math.min(1, profile.bgAlpha + 0.25)))
    f.grip:SetShown(not profile.locked)
end

-- Shows tab `ti` of window `wi`.
function Windows.Select(wi, ti)
    local w, f = profile.windows[wi], frames[wi]
    if not (w and f and w.tabs[ti]) then return end
    w.selected = ti
    f.unread[ti] = nil
    for i, v in ipairs(f.views) do v:SetShown(i == ti and i <= #w.tabs) end
    for i = 1, #w.tabs do f.tabs[i].refresh() end
    f.updateEnd()
end

local function replay(view, tab)
    view:Clear()
    eachHistory(function(e)
        if Core.Matches(tab, e.rec, profile) then safeDisplay(view, e) end
    end)
end

-- (Re)draws every window from the settings: after login, a settings change,
-- moving tabs between windows, or switching profiles.
-- onlyNew: just draw windows that aren't up yet (a new whisper window), so
-- the others keep their scroll position and unread marks.
local function draw(wi, keepUnread)
    local w = profile.windows[wi]
    local f = frames[wi] or makeWindow(wi)
    frames[wi] = f
    f:ClearAllPoints()
    local pt = w.point
    f:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
    Windows.FitScreen(f)
    f.close:SetShown(wi ~= 1)
    if not keepUnread then f.unread = {} end
    for ti, tab in ipairs(w.tabs) do
        f.views[ti] = f.views[ti] or makeView(f)
        replay(f.views[ti], tab)
    end
    for ti = #w.tabs + 1, #f.views do
        f.views[ti]:Clear()
        f.views[ti]:Hide()
    end
    layoutTabs(f, w)
    applyLook(f)
    f:SetShown(not Windows.hideAll)
    Windows.Select(wi, w.selected)
end

-- A tab added at the end of window `wi`: only its view is made and filled;
-- the other views are not cleared and drawn again, so the lines that have
-- faded in the open tab stay faded. A spare view (left by a tab that was
-- removed or moved) is reused. Falls back to drawing the whole window when
-- there are fewer views than tabs before this one; returns true then.
function Windows.AddTab(wi)
    local f, w = frames[wi], profile and profile.windows[wi]
    local ti = w and #w.tabs or 0
    if not (f and w) or ti < 1 or #f.views < ti - 1 then
        Windows.Redraw(wi)
        return true
    end
    local v = f.views[ti] or makeView(f)
    f.views[ti] = v
    replay(v, w.tabs[ti])
    layoutTabs(f, w)
    applyLook(f, v)
    Windows.Select(wi, w.selected)
end

-- Draws window `wi` again (a tab added), keeping its unread marks.
function Windows.Redraw(wi)
    if profile and profile.windows[wi] then draw(wi, true) end
end

function Windows.Build(p, onlyNew)
    profile = p
    for wi in ipairs(profile.windows) do
        local f = frames[wi]
        if not (onlyNew and f and (f:IsShown() or Windows.hideAll)) then draw(wi) end
    end
    for wi = #profile.windows + 1, #frames do frames[wi]:Hide() end
    -- Every window back at its own level (raises only ever lift them).
    for wi = 1, #profile.windows do
        local f = frames[wi]
        if f and f:IsShown() then f:SetFrameLevel(Windows.Level(wi)) end
    end
    topWi = nil
    Windows.PlaceEditBoxes()
end

-- Look only (font, background, fading, lock, input box spot); no replay.
function Windows.ApplyLook()
    for wi = 1, #profile.windows do
        if frames[wi] then applyLook(frames[wi]) end
    end
    Windows.PlaceEditBoxes()
end

-- Rebuilds one tab's lines after its filter changed.
function Windows.RefreshTab(wi, ti)
    local f, w = frames[wi], profile.windows[wi]
    if f and w and w.tabs[ti] and f.views[ti] then
        replay(f.views[ti], w.tabs[ti])
        layoutTabs(f, w)
        Windows.Select(wi, w.selected)
    end
end

-- Tab names changed: lay the tab bar out again (no replay).
function Windows.Relayout(wi)
    local f, w = frames[wi], profile.windows[wi]
    if f and w then layoutTabs(f, w) end
end

function Windows.ResetPositions()
    for i, w in ipairs(profile.windows) do
        w.point = { "BOTTOMLEFT", "BOTTOMLEFT", 32 + (i - 1) * 40, 95 + (i - 1) * 40 }
        w.width, w.height = 440, 190
    end
    Windows.Build(profile)
end

function Windows.Frame(wi) return frames[wi] end

-- A new UI scale or screen size: every window fits the screen again.
local screenEvents = CreateFrame("Frame")
pcall(screenEvents.RegisterEvent, screenEvents, "UI_SCALE_CHANGED")
pcall(screenEvents.RegisterEvent, screenEvents, "DISPLAY_SIZE_CHANGED")
screenEvents:SetScript("OnEvent", function()
    if not profile then return end
    for wi = 1, #profile.windows do
        if frames[wi] then Windows.FitScreen(frames[wi]) end
    end
end)

---------------------------------------------------------------------------
-- The game's input box, under window 1
---------------------------------------------------------------------------

-- Where the box goes (profile.editBox): "below" window 1, "above" it, or
-- "inside" its bottom edge. Below and above swap when there is no room on
-- screen for the box.
local function boxSpot(f)
    local where = profile and profile.editBox or "below"
    if where == "inside" then return "inside" end
    local bottom, top = f:GetBottom(), f:GetTop()
    local screen = UIParent:GetTop()
    if where == "below" and type(bottom) == "number" and bottom < 34 then return "above" end
    if where == "above" and type(top) == "number" and type(screen) == "number" and top > screen - 34 then
        return "below"
    end
    return where
end
Windows.BoxSpot = boxSpot

local placing = false -- true while Hubbub itself anchors a box
local placedAt = {} -- [box] = first anchor Hubbub gave it

local function placeBox(box)
    local f = frames[1]
    if not f then return end
    placing = true
    local spot = boxSpot(f)
    -- With Hubbub's windows hidden the box hangs from UIParent, still
    -- anchored where window 1 is (a hidden frame keeps its place).
    local parent = Windows.hideAll and UIParent or f
    box:SetParent(parent)
    -- Just above the window's lines, so the box (often at a high level of
    -- its own) never shows through a whisper window on top.
    if box.SetFrameLevel then box:SetFrameLevel(f:GetFrameLevel() + 2) end
    box:ClearAllPoints()
    if spot == "above" then
        box:SetPoint("BOTTOMLEFT", f, "TOPLEFT", -4, 0)
        box:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 4, 0)
        placedAt[box] = "BOTTOMLEFT"
    elseif spot == "inside" then
        -- Stops short of the resize grip in the corner.
        box:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -2, -1)
        box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, -1)
        placedAt[box] = "BOTTOMLEFT"
    else
        box:SetPoint("TOPLEFT", f, "BOTTOMLEFT", -4, 0)
        box:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 4, 0)
        placedAt[box] = "TOPLEFT"
    end
    placing = false
    -- The resize grip stays on top of the box, so dragging it resizes, but
    -- under the next window up.
    if f.grip and box.GetFrameLevel then
        local level = f:GetFrameLevel()
        f.grip:SetFrameLevel(math.min(level + LEVEL_STEP - 1, math.max(level + 10, box:GetFrameLevel() + 5)))
    end
    -- Our flat look in place of the game's border art (alpha only; the game
    -- still shows and hides those textures as it likes).
    local name = box:GetName()
    if name then
        for _, part in ipairs({ "Left", "Right", "Mid", "FocusLeft", "FocusRight", "FocusMid" }) do
            local t = _G[name .. part]
            if t then t:SetAlpha(0) end
        end
    end
    if not boxes[box] then
        -- In the game's "IM" chat style an idle box stays on screen, faded.
        -- Hubbub hides it whenever the game closes it; Enter (or any way
        -- of starting to type) shows it again, as the game does.
        if type(box.Deactivate) == "function" then
            hooksecurefunc(box, "Deactivate", function(self) self:Hide() end)
        end
        if box.HasFocus and not box:HasFocus() then box:Hide() end
        -- A separate frame of ours behind the box (fields on our own frame only).
        local bg = CreateFrame("Frame", nil, f)
        boxes[box] = bg
        UI.fill(bg, "BACKGROUND", UI.SURFACE, 0.92):SetAllPoints()
        UI.border(bg, UI.LINE2)
        bg:SetHeight(26)
        bg:SetShown(box:IsShown())
        box:HookScript("OnShow", function()
            bg:Show()
            placeBox(box) -- the game may have moved it while hidden
            setInset(frames[1])
        end)
        box:HookScript("OnHide", function()
            bg:Hide()
            setInset(frames[1])
        end)
        -- If anything else anchors the box (the game's layout after a
        -- reload, another addon), put it back where Hubbub keeps it.
        hooksecurefunc(box, "SetPoint", function()
            if placing then return end
            C_Timer.After(0, function()
                -- Already where Hubbub keeps it: leave it be, so Hubbub never
                -- trades moves back and forth with another addon every frame.
                local point, rel = box:GetPoint(1)
                if box:GetNumPoints() == 2 and rel == frames[1] and point == placedAt[box]
                    and box:GetParent() == (Windows.hideAll and UIParent or frames[1]) then return end
                placeBox(box)
            end)
        end)
    end
    local bg = boxes[box]
    bg:SetParent(parent)
    bg:SetFrameLevel(f:GetFrameLevel() + 1) -- behind the box
    bg:ClearAllPoints()
    if spot == "above" then
        bg:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
        bg:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 2)
    elseif spot == "inside" then
        bg:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
        bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 1)
    else
        bg:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2)
        bg:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2)
    end
end

function Windows.PlaceEditBox(box)
    boxes[box] = boxes[box] or false
    placeBox(box)
end

function Windows.PlaceEditBoxes()
    for box in pairs(boxes) do placeBox(box) end
end

-- Test hook: Hubbub's background frame behind a game input box.
function Windows._boxBackground(box) return boxes[box] end

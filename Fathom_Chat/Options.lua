-- Chinwag settings window: what each chat tab shows, the look, whispers and
-- history, and shared or per-character settings. One tab each (R2.3), so
-- the window stays short enough for the largest window size and UI scale.

local _, ns = ...
local Core, UI = ns.Core, ns.UI
local L = ns.host.L

local Options = {}
ns.Options = Options

-- Set by Chinwag.lua.
Options.profile = function() end -- the active settings
Options.charState = function() end -- returns useOwn
Options.setUseOwn = function() end
Options.shareOwn = function() end
Options.import = function() end
Options.changed = function() end -- rebuild everything
Options.lookChanged = function() end

local f -- the window
local state = { wi = 1, ti = 1 } -- the chat tab being set up

local WIDTH = 640
local PAD = 16 -- the window's side and bottom margins
local PANEL_W = WIDTH - 2 * PAD
local ROW_W = 380 -- a settings row (label left, its control right)
local MIN_LIST = 180 -- the least height for the list of what a chat tab shows

local function currentTab()
    local p = Options.profile()
    local w = p.windows[state.wi]
    return w and w.tabs[state.ti], w
end

-- Lays frames out left to right, wrapping at `width`. Returns the height used.
local function flow(items, parent, x0, y0, width, gapY)
    local x, y, rowH = 0, 0, 0
    gapY = gapY or 6
    for _, item in ipairs(items) do
        if item:IsShown() then
            local w, h = item:GetWidth(), item:GetHeight()
            if item.newRow and x > 0 then x, y, rowH = 0, y + rowH + gapY, 0 end
            if x > 0 and x + w > width then x, y, rowH = 0, y + rowH + gapY, 0 end
            item:ClearAllPoints()
            item:SetPoint("TOPLEFT", parent, "TOPLEFT", x0 + x, -(y0 + y))
            x = x + w + 6
            rowH = math.max(rowH, h)
        end
    end
    return y + rowH
end

---------------------------------------------------------------------------
-- Colour swatches (the game's chat colours, kept for every character)
---------------------------------------------------------------------------

local function swatch(parent, key)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(14, UI.px(20))
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("CENTER")
    b.tex:SetSize(12, 12)
    b.refresh = function()
        local info = ChatTypeInfo and ChatTypeInfo[key]
        if info then b.tex:SetColorTexture(info.r or 1, info.g or 1, info.b or 1) end
    end
    b:SetScript("OnClick", function()
        local info = ChatTypeInfo and ChatTypeInfo[key]
        if not (info and ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow and ChangeChatColor) then return end
        local r, g, bl = info.r, info.g, info.b
        local colors = Options.profile().colors
        local saved = colors[key]
        local function apply(nr, ng, nb)
            ChangeChatColor(key, nr, ng, nb)
            b.tex:SetColorTexture(nr, ng, nb)
        end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = bl, hasOpacity = false,
            swatchFunc = function()
                local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                apply(nr, ng, nb)
                colors[key] = { nr, ng, nb }
            end,
            cancelFunc = function()
                apply(r, g, bl)
                colors[key] = saved
            end,
        })
    end)
    b:SetScript("OnEnter", function()
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Colour (all characters)"])
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.refresh()
    return b
end

---------------------------------------------------------------------------
-- List rows: [check] Label ............ [colour]
---------------------------------------------------------------------------

local LIST_W = PANEL_W - 14
local COL_W = math.floor((LIST_W - 2 * 6) / 3) -- three aligned columns

local function listRow(parent, label, get, set, colorKey)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(COL_W, UI.px(20))
    local hover = UI.fill(b, "BACKGROUND", UI.LINE, 0.6)
    hover:SetAllPoints()
    hover:Hide()
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", 2, 0)
    local boxBg = UI.fill(box, "BACKGROUND", UI.SURFACE2)
    boxBg:SetAllPoints()
    UI.border(box, UI.LINE2)
    local tick = box:CreateTexture(nil, "ARTWORK")
    tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    tick:SetPoint("CENTER", 0, 0)
    tick:SetSize(16, 16)
    tick:SetVertexColor(UI.color(UI.ON_ACCENT))
    b.label = UI.text(b, "body", 12, UI.INK)
    b.label:SetPoint("LEFT", box, "RIGHT", 7, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", colorKey and -20 or -2, 0)
    b.label:SetWordWrap(false)
    b.label:SetText(label)
    local sw = colorKey and swatch(b, colorKey) or nil
    if sw then sw:SetPoint("RIGHT", -2, 0) end
    b.IsOn = function() return get() and true or false end
    b.refresh = function()
        local on = b.IsOn()
        boxBg:SetColorTexture(UI.color(on and UI.ACCENT or UI.SURFACE2))
        tick:SetShown(on)
        if sw then sw.refresh() end
    end
    b.setLabel = function(_, words) b.label:SetText(words) end
    b:SetScript("OnClick", function()
        set(not b.IsOn())
        b.refresh()
    end)
    b:SetScript("OnEnter", function() hover:Show() end)
    b:SetScript("OnLeave", function()
        if not b:IsMouseOver() then hover:Hide() end -- still on the row's swatch
    end)
    if sw then sw:HookScript("OnLeave", function() if not b:IsMouseOver() then hover:Hide() end end) end
    b.refresh()
    return b
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

local leftWidgets = {} -- everything on the settings pages that redraws
local typeItems = {}
local channelPool = {}
local tabPool = {}
local panels = {} -- one per settings tab; panels[n].items stack top to bottom
local layout -- sizes the window from what its pages hold

local function relabel(chip, words)
    chip.label:SetText(words)
    chip:SetWidth(math.max(20, 16 + chip.label:GetStringWidth()))
end

-- A font string's text height as drawn (wrapped at its width).
local function textHeight(fs)
    local h = fs.GetStringHeight and tonumber(fs:GetStringHeight())
    return math.ceil(h or tonumber(fs:GetHeight()) or 14)
end

-- A note's height: its wrapped text, or the longest of the texts it can
-- show (item.alts), and at least item.min (grown with the text size, 2.20).
-- Set on the note, so it holds its text.
local function noteHeight(item)
    local fs = item.widget
    local h = textHeight(fs)
    if item.alts then
        local words = fs:GetText()
        for _, alt in ipairs(item.alts) do
            fs:SetText(alt)
            h = math.max(h, textHeight(fs))
        end
        fs:SetText(words)
    end
    h = math.max(h, UI.px(item.min or 14))
    fs:SetHeight(h)
    return h
end

local SHARE_OWN = L["This character uses its own tabs and settings."]
local SHARE_ALL = L["Every character on this account shares these tabs and settings."]

local function refreshLeft()
    local p = Options.profile()
    for _, w in ipairs(leftWidgets) do if w.refresh then w.refresh() end end
    f.fontValue:SetText(tostring(p.fontSize))
    f.alphaValue:SetText(math.floor(p.bgAlpha * 100 + 0.5) .. "%")
    f.historyValue:SetText(Core.HistoryLabel(p.historyHours))
    f.historyValue:SetTextColor(UI.color(p.keepHistory and UI.INK or UI.DIM))
    local own = Options.charState()
    f.shareNote:SetText(own and SHARE_OWN or SHARE_ALL)
    f.share:SetShown(own)
    layout()
end

local refreshRight

local function knownChannels(tab)
    local list, seen = {}, {}
    local function add(key, display)
        -- Not retail's server channels that Forever doesn't have (Core.HiddenChannel).
        if key and not seen[key] and not Core.HiddenChannel(key) then
            seen[key] = true
            list[#list + 1] = { key = key, display = display }
        end
    end
    if GetChannelList then
        local raw = { GetChannelList() }
        for i = 1, #raw, 3 do
            local key, display = Core.ChannelKey(raw[i + 1])
            add(key, display)
        end
    end
    for key, display in pairs(tab.channels) do add(key, type(display) == "string" and display or key) end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

-- The row of chat tab chips at the top of the Chat tabs page.
local function refreshTabPicker()
    local p = Options.profile()
    local items, n = {}, 0
    local chat = panels[1]
    for wi, w in ipairs(p.windows) do
        for ti, t in ipairs(w.tabs) do
            n = n + 1
            local chip = tabPool[n]
            if not chip then
                chip = UI.chip(chat, "", function() return false end, function() end)
                tabPool[n] = chip
            end
            local label = (#p.windows > 1 and (wi .. ": ") or "") .. t.name
            relabel(chip, label)
            chip.IsOn = function() return state.wi == wi and state.ti == ti end
            chip:SetScript("OnClick", function()
                f.nameBox:ClearFocus() -- finish the old tab's name first
                state.wi, state.ti = wi, ti
                refreshRight()
            end)
            chip.refresh()
            chip:Show()
            items[#items + 1] = chip
        end
    end
    for i = n + 1, #tabPool do tabPool[i]:Hide() end
    f.tabChips = tabPool -- (the tests read them)
    chat.pickerH = flow(items, chat, 0, 0, PANEL_W)
    layout()
end

refreshRight = function()
    local p = Options.profile()
    if not p.windows[state.wi] then state.wi = 1 end
    if not p.windows[state.wi].tabs[state.ti] then state.ti = 1 end
    local tab = currentTab()
    refreshTabPicker()
    if not f.nameBox:HasFocus() then f.nameBox:SetText(tab.name) end
    f.deleteTab:SetEnabled(not (state.wi == 1 and #p.windows[1].tabs == 1))
    f.deleteTab:SetAlpha(f.deleteTab:IsEnabled() and 1 or 0.4)

    -- What it shows.
    local list = {}
    f.allChannels.refresh()
    list[#list + 1] = f.channelsTitle
    list[#list + 1] = f.allChannels
    local chans = knownChannels(tab)
    f.channelRows = channelPool -- (the tests read them)
    for i, c in ipairs(chans) do
        local chip = channelPool[i]
        if not chip then
            local row
            -- (row is still nil while listRow draws it the first time)
            row = listRow(f.content, "", function() return row and row.isOn and row.isOn() end,
                function() if row and row.toggle then row.toggle() end end)
            chip = row
            channelPool[i] = chip
        end
        chip:setLabel(c.display)
        chip.isOn = function() return tab.allChannels or tab.channels[c.key] ~= nil end
        chip.toggle = function()
            if tab.allChannels then return end
            if tab.channels[c.key] then
                tab.channels[c.key] = nil
            else
                tab.channels[c.key] = c.display
                -- Ticked again: a name the server turned down is tried again.
                p.badChannels[c.key] = nil
                p.channelStrikes[c.key] = nil
            end
            Options.tabChanged(state.wi, state.ti)
        end
        chip:SetAlpha(tab.allChannels and 0.5 or 1)
        chip.refresh()
        chip:Show()
        list[#list + 1] = chip
    end
    for i = #chans + 1, #channelPool do channelPool[i]:Hide() end
    if #chans == 0 then list[#list + 1] = f.noChannels end
    f.noChannels:SetShown(#chans == 0)
    for _, item in ipairs(typeItems) do
        if item.refresh then item.refresh() end
        list[#list + 1] = item
    end
    local used = flow(list, f.content, 4, 0, LIST_W, 2)
    f.content:SetHeight(used + 10)
    f.scroll:SetVerticalScroll(math.min(f.scroll:GetVerticalScroll(), math.max(0, used + 10 - f.scroll:GetHeight())))
end

-- Sizes from what is there, so bigger text or more chat tabs make the
-- window taller instead of spilling out of it. Each settings page stacks
-- its rows; the Chat tabs page gets the same height, its list taking what
-- the chips, name and buttons leave (at least MIN_LIST).
local NAME_GAP, LIST_GAP, BUTTONS_GAP = 12, 12, 10
layout = function()
    if not f then return end
    local body = 0
    for n = 2, #panels do
        local panel, y = panels[n], 0
        for _, item in ipairs(panel.items) do
            local w = item.widget
            if w:IsShown() then
                w:ClearAllPoints()
                w:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -y)
                y = y + (item.text and noteHeight(item) or w:GetHeight()) + item.gap
            end
        end
        panel.contentHeight = y
        body = math.max(body, y)
    end
    local chat = panels[1]
    local nameY = (chat.pickerH or 20) + NAME_GAP
    local fixed = nameY + f.nameBox:GetHeight() + LIST_GAP + BUTTONS_GAP + f.newTab:GetHeight()
    body = math.max(body, fixed + UI.px(MIN_LIST))
    f.nameLabel:ClearAllPoints()
    f.nameLabel:SetPoint("LEFT", f.nameBox, "LEFT", -48, 0)
    f.nameBox:ClearAllPoints()
    f.nameBox:SetPoint("TOPLEFT", chat, "TOPLEFT", 48, -nameY)
    f.scroll:ClearAllPoints()
    f.scroll:SetPoint("TOPLEFT", chat, "TOPLEFT", 0, -(nameY + f.nameBox:GetHeight() + LIST_GAP))
    f.scroll:SetSize(PANEL_W, body - fixed)
    chat.contentHeight = body
    local top = f.tabsTop + f.bar:GetHeight() + UI.TAB_GAP
    for _, panel in ipairs(panels) do
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -top)
        panel:SetHeight(body)
    end
    f.body = body
    f:SetHeight(top + body + PAD)
end

local function pick(n)
    for i, panel in ipairs(panels) do panel:SetShown(i == n) end
end

local function build()
    f = UI.window("ChinwagOptions", WIDTH, 480)
    f:SetFrameStrata("DIALOG")

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(26, 26)
    logo:SetPoint("TOPLEFT", 14, -12)
    local title = UI.text(f, "head", 20, UI.INK)
    title:SetText("Chinwag")
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    local sub = UI.text(f, "body", 12, UI.MUTED)
    sub:SetText(L["Settings"])
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    local close = UI.glyphButton(f, "\195\151", 24, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)
    local rule = UI.fill(f, "ARTWORK", UI.LINE)
    rule:SetPoint("TOPLEFT", 1, -48)
    rule:SetPoint("TOPRIGHT", -1, -48)
    rule:SetHeight(1)

    -- The pages, under a row of tabs.
    local labels = { L["Chat tabs"], L["Look"], L["Whispers and history"], L["Shared settings"] }
    for n = 1, #labels do
        local panel = CreateFrame("Frame", nil, f)
        panel:SetWidth(PANEL_W)
        panel:SetHeight(1)
        panel.items = {}
        panels[n] = panel
    end
    f.panels = panels
    f.tabChips = tabPool
    f.tabsTop = 56
    f.bar = UI.Tabs(f, labels, pick)
    f.bar:SetPoint("TOPLEFT", PAD, -f.tabsTop)
    f.bar:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.bar:Fit(PANEL_W)
    f.bar.onRefit = function() layout() end -- new fonts: measure again

    -- Settings rows, added top to bottom on their page; layout() places them.
    local page
    local function place(widget, gap, text)
        page.items[#page.items + 1] = { widget = widget, gap = gap or 8, text = text }
    end
    -- A wrapped note, at least `min` tall (its old fixed height); `alts`:
    -- the texts it can show, so it is as tall as the longest.
    local function note(words, size, colour, min, alts)
        local t = UI.text(page, "body", size or 11, colour or UI.DIM)
        t:SetWidth(ROW_W)
        t:SetJustifyV("TOP")
        t:SetText(words)
        place(t, 8, true)
        local item = page.items[#page.items]
        item.min, item.alts = min, alts
        noteHeight(item)
        return t
    end
    local function stepper(label, onMinus, onPlus)
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(ROW_W, UI.px(22))
        row.label = UI.text(row, "body", 12.5, UI.INK)
        row.label:SetPoint("LEFT")
        row.label:SetText(label)
        local plus = UI.glyphButton(row, "+", 20, onPlus, true)
        plus:SetPoint("RIGHT")
        local value = UI.text(row, "mono", 12, UI.INK, "CENTER")
        value:SetWidth(44)
        value:SetPoint("RIGHT", plus, "LEFT", -4, 0)
        local minus = UI.glyphButton(row, "-", 20, onMinus, true)
        minus:SetPoint("RIGHT", value, "LEFT", -4, 0)
        place(row)
        return value
    end
    -- A label and a row of chips, one per value of profile[key].
    local function choice(label, key, values, words, after)
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(ROW_W, UI.px(22))
        row.label = UI.text(row, "body", 12.5, UI.INK)
        row.label:SetPoint("LEFT")
        row.label:SetText(label)
        local prev
        for i = #values, 1, -1 do
            local value = values[i]
            local chip = UI.chip(row, words[i],
                function() return Options.profile()[key] == value end,
                function()
                    Options.profile()[key] = value
                    for _, w in ipairs(leftWidgets) do if w.refresh then w.refresh() end end
                    after()
                end)
            if prev then chip:SetPoint("RIGHT", prev, "LEFT", -4, 0) else chip:SetPoint("RIGHT") end
            prev = chip
            leftWidgets[#leftWidgets + 1] = chip
        end
        place(row)
    end
    -- enabledWhen(): greys the toggle out (and ignores clicks) while it
    -- returns false, saying why (whyNot) in its tooltip, as Kit.Render does.
    local function toggle(label, key, after, enabledWhen, whyNot)
        local t = UI.toggle(page, label, ROW_W,
            function() return Options.profile()[key] end,
            function(on)
                if enabledWhen and not enabledWhen() then return end
                Options.profile()[key] = on; (after or Options.lookChanged)()
            end)
        if enabledWhen then
            local draw = t.refresh
            t.refresh = function()
                draw()
                UI.SetEnabled(t, enabledWhen(), whyNot)
            end
            if whyNot then UI.SetTip(t, function() return t.offWhy end) end
        end
        leftWidgets[#leftWidgets + 1] = t
        place(t)
        return t
    end

    -- Look.
    page = panels[2]
    f.fontValue = stepper(L["Text size"], function()
        local p = Options.profile(); p.fontSize = math.max(8, p.fontSize - 1); refreshLeft(); Options.lookChanged()
    end, function()
        local p = Options.profile(); p.fontSize = math.min(24, p.fontSize + 1); refreshLeft(); Options.lookChanged()
    end)
    f.alphaValue = stepper(L["Background"], function()
        local p = Options.profile(); p.bgAlpha = math.max(0, p.bgAlpha - 0.1); refreshLeft(); Options.lookChanged()
    end, function()
        local p = Options.profile(); p.bgAlpha = math.min(1, p.bgAlpha + 0.1); refreshLeft(); Options.lookChanged()
    end)
    choice(L["Time"], "timestamps", { "none", "%H:%M", "%H:%M:%S" }, { L["Off"], "12:34", "12:34:56" },
        function() Options.changed() end)
    choice(L["Input box"], "editBox", { "below", "above", "inside" }, { L["Below"], L["Above"], L["Inside"] },
        function() Options.lookChanged() end)
    toggle(L["Fade old lines after 2 minutes"], "fade")
    toggle(L["Lock windows"], "locked")
    toggle(L["Show the game's chat buttons"], "gameButtons")
    -- Inside Fathom only: a standalone Chinwag has no Fonts and text page.
    if ns.host.isFathom then
        local t = toggle(L["Chat text in {name}'s Text font"], "themeFont")
        UI.SetTip(t, L["The font picked for Text on the Fonts and text page of /fathom, at your chat text size. Letters it doesn't have (Cyrillic, Korean, Chinese) show in the game's chat font. Untick it for the game's chat font."])
    end
    f.timestampTip = note(L["Turn off the game's own chat timestamps (Options > Social) if you use Chinwag's, or lines show the time twice."], nil, nil, 44)
    place(UI.button(page, L["Reset window positions"], function() ns.Windows.ResetPositions() end))

    -- Whispers and history.
    page = panels[3]
    local wRow = CreateFrame("Frame", nil, page)
    wRow:SetSize(ROW_W, UI.px(46))
    wRow.label = UI.text(wRow, "body", 12.5, UI.INK)
    wRow.label:SetPoint("TOPLEFT", 0, -3)
    wRow.label:SetText(L["Whispers"])
    local prev
    for i = 1, 3 do
        local mode = ({ "off", "each", "combined" })[i]
        local chip = UI.chip(wRow, ({ L["In tabs"], L["Own windows"], L["One window"] })[i],
            function() return Options.profile().whisperWindows == mode end,
            function()
                local p = Options.profile()
                if p.whisperWindows == mode then return end
                -- Open conversations move to the new windows now; from "In
                -- tabs", the latest few get windows.
                Core.SetWhisperMode(p, mode, ns.Windows and ns.Windows.Conversations)
                Options.changed()
                if f.whispersOnly then f.whispersOnly.refresh() end
            end)
        if prev then chip:SetPoint("LEFT", prev, "RIGHT", 4, 0) else chip:SetPoint("BOTTOMLEFT") end
        prev = chip
        leftWidgets[#leftWidgets + 1] = chip
    end
    place(wRow, 14)
    -- A display filter (Core.Matches): the tabs' own lists are left as they
    -- are, so turning it off shows whispers in them again.
    f.whispersOnly = toggle(L["Show whispers only in the whisper window"], "whispersOnlyInWindow",
        function() Options.changed() end,
        function() return Options.profile().whisperWindows ~= "off" end,
        L["Needs whispers in their own windows or one window."])
    toggle(L["Keep chat history between sessions"], "keepHistory", function() end)
    f.historyValue = stepper(L["Keep it for"], function()
        local p = Options.profile(); p.historyHours = Core.HistoryStep(p.historyHours, -1); refreshLeft()
    end, function()
        local p = Options.profile(); p.historyHours = Core.HistoryStep(p.historyHours, 1); refreshLeft()
    end)
    f.historyValue:SetWidth(60)
    toggle(L["Join my channels on every character"], "autoJoin", function() end)

    -- Shared settings.
    page = panels[4]
    f.shareNote = note(SHARE_ALL, 12, UI.MUTED, 32, { SHARE_OWN, SHARE_ALL })
    local own = UI.toggle(page, L["Own settings for this character"], ROW_W,
        function() return Options.charState() end,
        function(on) Options.setUseOwn(on); refreshLeft(); refreshRight() end)
    leftWidgets[#leftWidgets + 1] = own
    place(own)
    f.share = UI.button(page, L["Share these with all characters"], function()
        Options.shareOwn()
        refreshLeft()
    end)
    place(f.share)
    place(UI.button(page, L["Take tabs from the game's chat"], function()
        Options.import()
        state.wi, state.ti = 1, 1
        refreshLeft(); refreshRight()
    end))

    -- Chat tabs: pick one, name it, and choose what it shows.
    local chat = panels[1]
    f.nameLabel = UI.text(chat, "body", 12.5, UI.INK)
    f.nameLabel:SetText(L["Name"])
    f.nameBox = UI.textBox(chat, 260)
    f.nameBox:SetMaxLetters(24)
    f.nameBox:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        local tab = currentTab()
        local words = self:GetText()
        if tab and words:find("%S") then
            tab.name = words
            Options.tabRenamed(state.wi)
            refreshTabPicker()
        end
    end)
    f.nameBox:SetScript("OnEditFocusLost", function(self)
        local tab = currentTab()
        if tab then
            tab.name = tab.name:gsub("^%s+", ""):gsub("%s+$", "")
            if tab.name == "" then tab.name = L["Tab"] end
            self:SetText(tab.name)
            Options.tabRenamed(state.wi)
            refreshTabPicker()
        end
    end)

    f.scroll = CreateFrame("ScrollFrame", nil, chat)
    UI.fill(f.scroll, "BACKGROUND", UI.SURFACE, 0.6):SetAllPoints()
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.content:SetSize(PANEL_W - 10, 10)
    f.scroll:SetScrollChild(f.content)
    f.scroll:EnableMouseWheel(true)
    f.scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, f.content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)

    local function sectionTitle(words)
        local holder = CreateFrame("Frame", nil, f.content)
        holder:SetSize(LIST_W, UI.px(20))
        local t = UI.text(holder, "bodyBold", 12, UI.ACCENT)
        t:SetPoint("BOTTOMLEFT", 0, 2)
        t:SetText(words)
        holder.newRow = true
        return holder
    end
    f.channelsTitle = sectionTitle(L["Channels"])
    f.allChannels = UI.toggle(f.content, L["All channels"], LIST_W - 4,
        function() local t = currentTab(); return t and t.allChannels end,
        function(on)
            local t = currentTab()
            t.allChannels = on
            refreshRight()
            Options.tabChanged(state.wi, state.ti)
        end)
    f.allChannels.newRow = true
    f.noChannels = UI.text(f.content, "body", 11.5, UI.DIM)
    f.noChannels:SetText(L["You aren't in any channels."])
    -- FontStrings in flow() need IsShown/GetWidth/GetHeight; they have them.

    f.typeRows = {}
    for _, section in ipairs(Core.SECTIONS) do
        typeItems[#typeItems + 1] = sectionTitle(L[section.title])
        for _, def in ipairs(section.types) do
            local key = def.key
            local colorKey = (ChatTypeInfo and ChatTypeInfo[key] and ChangeChatColor) and key or nil
            local row = listRow(f.content, L[def.label],
                function() local t = currentTab(); return t and t.types[key] end,
                function(on)
                    local t = currentTab()
                    t.types[key] = on or nil
                    Options.tabChanged(state.wi, state.ti)
                end, colorKey)
            f.typeRows[key] = row
            typeItems[#typeItems + 1] = row
        end
    end

    f.newTab = UI.button(chat, L["New tab"], function()
        local p = Options.profile()
        local w = p.windows[state.wi]
        table.insert(w.tabs, Core.NewTab(L["New tab"], { "SAY" }))
        state.ti = #w.tabs
        w.selected = state.ti
        Options.changed()
        refreshRight()
    end)
    f.newTab:SetPoint("TOPLEFT", f.scroll, "BOTTOMLEFT", 0, -BUTTONS_GAP)
    f.deleteTab = UI.button(chat, L["Delete tab"], function()
        if Core.DeleteTab(Options.profile(), state.wi, state.ti) then
            state.ti = math.max(1, state.ti - 1)
            Options.changed()
            refreshRight()
        end
    end)
    f.deleteTab:SetPoint("LEFT", f.newTab, "RIGHT", 8, 0)
    local hint = UI.text(chat, "body", 11, UI.DIM, "RIGHT")
    hint:SetPoint("TOPRIGHT", f.scroll, "BOTTOMRIGHT", 0, -(BUTTONS_GAP + 6))
    hint:SetText(L["Right-click a tab in chat for more."])

    f:SetScript("OnShow", function() refreshLeft(); refreshRight() end)
    f.bar:Select(1) -- the window is kept, so later it opens on the last page picked
end

Options.tabChanged = function() end -- (wi, ti), set by Chinwag.lua
Options.tabRenamed = function() end -- (wi)

-- Opens the settings; from a chat tab's gear, on the Chat tabs page with
-- that tab picked.
function Options.Open(wi, ti)
    if not f then build() end
    if wi then
        f.nameBox:ClearFocus()
        state.wi, state.ti = wi, ti or 1
        f.bar:Select(1)
    end
    if f:IsShown() then refreshLeft(); refreshRight() else f:Show() end
end

function Options.Toggle()
    if f and f:IsShown() then f:Hide() else Options.Open() end
end

function Options.Refresh()
    if f and f:IsShown() then refreshLeft(); refreshRight() end
end

-- The window once built, and its pages (tests).
function Options.Frame() return f end


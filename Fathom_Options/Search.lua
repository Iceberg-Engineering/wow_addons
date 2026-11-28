-- Fathom_Options: the search box over the side list. Typing finds settings
-- on every page and section: their label, tooltip, choices and the
-- page's and section's names. The results take the page's place, as
-- "Page > Section > Setting"; a click opens that page and section, scrolls
-- the setting into view and flashes it. Esc or the clear button goes back
-- to the page that was open.
--
-- It reads the pages' entries (the lists modules give AddSettingsPage),
-- never their built frames, so pages stay unbuilt until opened. Entry
-- lists, labels, tooltips and choices given as functions are asked on
-- each search. Nothing here is protected, so it works in combat.

local _, ns = ...
local F = Fathom
local Kit = F.Kit
local L = F.L
local Options = ns.Options

local Search = {}
ns.Search = Search
Options.Search = Search -- (tests)

Search.MAX = 50       -- results listed; the rest are counted
Search.DELAY = 0.15   -- seconds after the last key before searching
Search.FLASH = 1.2    -- seconds a found setting is lit

-- What a result can be: an entry that changes something.
local SETTING = { toggle = true, slider = true, dropdown = true, input = true, key = true, colour = true, button = true }
local SEP = " > "

---------------------------------------------------------------------------
-- Matching: lower case, accents and colour codes dropped, every word of
-- the query somewhere in the entry's words.
---------------------------------------------------------------------------

local FOLD = {}
for plain, letters in pairs({
    a = "àáâãäåāăąÀÁÂÃÄÅĀĂĄ", c = "çćčÇĆČ", d = "ďđðĎĐÐ", e = "èéêëēėęěÈÉÊËĒĖĘĚ",
    i = "ìíîïīįÌÍÎÏĪĮ", l = "łĺľŁĹĽ", n = "ñńňÑŃŇ", o = "òóôõöøōőÒÓÔÕÖØŌŐ",
    r = "řŕŘŔ", s = "śšşŚŠŞ", t = "ťţŤŢ", u = "ùúûüūůűÙÚÛÜŪŮŰ", y = "ýÿÝŸ", z = "źżžŹŻŽ",
}) do
    for ch in letters:gmatch("[\192-\223][\128-\191]") do FOLD[ch] = plain end
end
FOLD["ß"], FOLD["æ"], FOLD["Æ"], FOLD["œ"], FOLD["Œ"] = "ss", "ae", "ae", "oe", "oe"

local function fold(text)
    text = tostring(text or "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    text = text:gsub("[\192-\223][\128-\191]", FOLD)
    return text:lower()
end
Search.Fold = fold

-- A string, or what a function given in its place returns (nil when it
-- fails: a tooltip function may want the control it belongs to).
local function said(v)
    if type(v) == "function" then
        local ok, r = pcall(v)
        v = ok and r or nil
    end
    if type(v) == "string" or type(v) == "number" then return tostring(v) end
end

local function choiceWords(e)
    local list = e.choices
    if type(list) == "function" then
        local ok, r = pcall(list)
        list = ok and r or nil
    end
    local out = {}
    if type(list) == "table" then
        for _, ch in ipairs(list) do
            local t = type(ch) == "table" and said(ch.text)
            if t then out[#out + 1] = t end
        end
    end
    return table.concat(out, " ")
end

-- Every setting on every page, in side list order: { page, title, tab,
-- tabTitle, index, label, entry, words }. A page drawn by its own code
-- (no entries) is one result, found by its name.
function Search.Index()
    Options.Collect()
    local out = {}
    for _, key in ipairs(Options.order) do
        local page = Options.pages[key]
        local entries = page.entries
        if type(entries) == "function" then
            local ok, r = pcall(entries)
            entries = ok and r or nil
        end
        local before = #out
        if type(entries) == "table" then
            local tab, tabTitle = nil, nil
            for i, e in ipairs(entries) do
                if type(e) == "table" and e.type == "tab" then
                    tab, tabTitle = (tab or 0) + 1, said(e.text)
                elseif type(e) == "table" and SETTING[e.type] then
                    local label = said(e.label)
                    if label and label ~= "" then
                        out[#out + 1] = { page = key, title = page.title, tab = tab, tabTitle = tabTitle,
                            index = i, label = label, entry = e,
                            words = fold(table.concat({ page.title or "", tabTitle or "", label,
                                said(e.tip) or "", e.type == "dropdown" and choiceWords(e) or "" }, " ")) }
                    end
                end
            end
        end
        -- A page with no settings to list (drawn by its own code, as
        -- Larder's, or only words, as About) is found by its name.
        if #out == before then
            out[#out + 1] = { page = key, title = page.title, label = page.title, words = fold(page.title) }
        end
    end
    return out
end

-- The results for a query (all of them, in order).
function Search.Find(query)
    local terms = {}
    for w in fold(query):gmatch("%S+") do terms[#terms + 1] = w end
    if #terms == 0 then return nil end
    local found = {}
    for _, r in ipairs(Search.Index()) do
        local all = true
        for _, w in ipairs(terms) do
            if not r.words:find(w, 1, true) then all = false break end
        end
        if all then found[#found + 1] = r end
    end
    return found
end

-- Greyed on its page (enabledWhen false), so shown dimmed.
local function greyed(r)
    local when = r.entry and r.entry.enabledWhen
    if not when then return false end
    local ok, on = pcall(when)
    return ok and not on
end

---------------------------------------------------------------------------
-- The box and the results
---------------------------------------------------------------------------

local box, hint, clear, results, content, heading, more
local rows = {}
local active = false -- results showing
local previous       -- the page open before the search
local quiet = false  -- text set by code, not typed
local typed = 0      -- each key press; the search runs for the last
local bodyW = 549

-- The setting's offset down its page's content (it may sit in a section
-- panel, which sits on the content).
local function offset(content_, w)
    local y, f = 0, w
    while f and f ~= content_ do
        local p = { f:GetPoint(1) }
        y = y + (-(tonumber(p[#p]) or 0))
        local rel = type(p[2]) == "table" and p[2] or f:GetParent()
        f = rel
    end
    return y
end

-- Light a setting up for a moment: an accent border and a light tint on a
-- frame of Fathom's own just above the control, so the control's own
-- backgrounds can't hide it (and it takes no clicks).
local function flash(page, w)
    local content_ = page.content
    if not content_ then return end
    local lit = page.searchFlash
    if not lit then
        lit = CreateFrame("Frame", nil, content_)
        Kit.Fill(lit, "accent", "OVERLAY", 0.12):SetAllPoints()
        Kit.Border(lit, "accent")
        lit:EnableMouse(false)
        page.searchFlash = lit
    end
    lit:SetFrameLevel((w.GetFrameLevel and w:GetFrameLevel() or content_:GetFrameLevel() or 0) + 5)
    lit:ClearAllPoints()
    lit:SetPoint("TOPLEFT", w, "TOPLEFT", -6, 3)
    lit:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 6, -3)
    lit:SetAlpha(1)
    lit:Show()
    local mine = (lit.round or 0) + 1
    lit.round = mine
    local steps, n = 12, 0
    local function fade()
        if lit.round ~= mine then return end
        n = n + 1
        if n >= steps then lit:Hide() return end
        lit:SetAlpha(1 - n / steps)
        C_Timer.After(Search.FLASH / steps, fade)
    end
    C_Timer.After(Search.FLASH / steps, fade)
end

local function setText(words)
    quiet = true
    box:SetText(words)
    quiet = false
end

local function showHint()
    if not box then return end
    local empty = (box:GetText() or "") == ""
    hint:SetShown(empty and not box:HasFocus())
    clear:SetShown(not empty)
end

-- Leave the results (a page was picked, the search cleared or the window
-- closed). restore: open the page that was open before. keepFocus: the
-- box keeps the keys (the player emptied it and may type again).
function Search.Leave(restore, keepFocus)
    if not active then return end
    active = false
    typed = typed + 1 -- a search still waiting is dropped
    results:Hide()
    setText("")
    if not keepFocus then box:ClearFocus() end
    showHint()
    local back = previous
    previous = nil
    if restore then Options.Show(back) end
end

-- Open a result: its page and section, scrolled to it, lit up.
local function scrollTo(page, w)
    local top = offset(page.content, w)
    page.frame:ScrollIntoView(math.max(0, top - 8), top + (w:GetHeight() or 0) + 8)
end

function Search.Open(r)
    Search.Leave()
    local fresh = not (Options.pages[r.page] and Options.pages[r.page].frame)
    Options.Show(r.page, r.tab)
    local page = Options.pages[r.page]
    local w = page and page.controls and r.index and page.controls[r.index]
    if not w then return end
    scrollTo(page, w)
    flash(page, w)
    -- A page built just now is measured once more on the next frame
    -- (Options.Show), which can move the setting: scroll to it again then.
    if fresh then
        C_Timer.After(0, function()
            if page.frame:IsShown() then scrollTo(page, w) end
        end)
    end
end

local function row(i)
    local b = rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, content)
    b.bg = Kit.Fill(b, "surface2")
    b.bg:SetAllPoints()
    b.bg:Hide()
    b.label = Kit.Text(b, "body", 12.5, "text")
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetJustifyH("LEFT")
    b:SetScript("OnEnter", function(self) self.bg:Show() end)
    b:SetScript("OnLeave", function(self) self.bg:Hide() end)
    b:SetScript("OnClick", function(self) if self.result then Search.Open(self.result) end end)
    rows[i] = b
    return b
end

-- Show the results for the words in the box.
function Search.Run(query)
    local found = Search.Find(query)
    if not found then return Search.Leave(true, true) end
    if not active then
        previous = Options.Current()
        active = true
        for _, page in pairs(Options.pages) do
            if page.frame then page.frame:Hide() end
        end
        Kit.ClosePicker()
    end
    results:Show()
    local width = math.max(200, (content:GetWidth() or (bodyW - 24)) - 24)
    Kit.FontAgain(heading)
    heading:SetWidth(width)
    if #found == 0 then
        heading:SetText(L["No settings match. Try fewer or shorter words."])
    elseif #found == 1 then
        heading:SetText(L["1 setting found"])
    else
        heading:SetText((L["%d settings found"]):format(#found))
    end
    local y = 8 + math.ceil(heading:GetStringHeight() or 14) + 8
    local muted = Kit.hex("muted")
    local shown = math.min(#found, Search.MAX)
    for i = 1, shown do
        local r, b = found[i], row(i)
        local path = r.title or ""
        if r.tabTitle then path = path .. SEP .. r.tabTitle end
        local words = r.label
        if r.label ~= r.title or r.tabTitle then
            words = ("|cff%s%s%s|r%s"):format(muted, path, SEP, r.label)
        end
        b.result = r
        Kit.FontAgain(b.label)
        b.label:SetWidth(width - 16)
        b.label:SetText(words)
        local h = math.max(Kit.px(24), math.ceil(b.label:GetStringHeight() or 14) + 8)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 12, -y)
        b:SetSize(width, h)
        b:SetAlpha(greyed(r) and Kit.GREYED or 1)
        b.bg:Hide()
        b:Show()
        y = y + h + 2
    end
    for i = shown + 1, #rows do rows[i]:Hide() end
    if #found > shown then
        Kit.FontAgain(more)
        more:SetWidth(width)
        more:SetText((L["%d more. Add a word to narrow the search."]):format(#found - shown))
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", 12, -(y + 4))
        more:Show()
        y = y + 4 + math.ceil(more:GetStringHeight() or 14)
    else
        more:Hide()
    end
    content:SetHeight(y + 12)
    results:Update()
    results:ScrollTo(0)
    Search.found = found -- (tests)
end

function Search.IsActive() return active end
function Search.Box() return box end
function Search.Rows() return rows end

-- The box (in the side list's top, NAV wide) and the results area (on the
-- page's place in body).
function Search.Attach(window, nav, body, navWidth)
    box = Kit.Input(nav, navWidth - 16, { maxLetters = 64, commitOnBlur = false })
    box:SetPoint("TOPLEFT", 8, -6)
    box:SetTextInsets(6, 24, 0, 0)
    -- Keys go to the box only while it has focus: it never takes the
    -- player's key bindings otherwise.
    box:EnableKeyboard(false)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function(self)
        self:EnableKeyboard(true)
        self:SetFocus()
    end)
    box:SetScript("OnEditFocusGained", function(self)
        self:EnableKeyboard(true)
        showHint()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:EnableKeyboard(false)
        showHint()
    end)
    -- Esc drops a search still waiting, empties the box and goes back.
    box:SetScript("OnEscapePressed", function(self)
        typed = typed + 1
        if active then
            Search.Leave(true)
        elseif (self:GetText() or "") ~= "" then
            setText("")
        end
        self:ClearFocus()
        showHint()
    end)
    -- Enter searches at once (not waiting for the pause) and opens the
    -- first result.
    box:SetScript("OnEnterPressed", function(self)
        typed = typed + 1
        self:ClearFocus()
        if (self:GetText() or "") == "" then return end
        Search.Run(self:GetText())
        local first = active and Search.found and Search.found[1]
        if first then Search.Open(first) end
    end)
    box:SetScript("OnTextChanged", function(self)
        showHint()
        if quiet then return end
        typed = typed + 1
        local mine = typed
        if (self:GetText() or "") == "" then
            -- Emptied by typing: back to the page, but the box keeps
            -- focus so the next letter starts a new search.
            Search.Leave(true, true)
            return
        end
        C_Timer.After(Search.DELAY, function()
            if mine == typed then Search.Run(self:GetText() or "") end
        end)
    end)
    hint = Kit.Text(box, "body", 12, "dim")
    hint:SetPoint("LEFT", 7, 0)
    hint:SetPoint("RIGHT", -24, 0)
    hint:SetWordWrap(false)
    hint:SetText(L["Search settings"])
    clear = Kit.Button(box, "×", function()
        Search.Leave(true)
        setText("")
        box:ClearFocus()
        showHint()
    end, { width = 20, height = 20, plain = true, tooltip = L["Clear the search"] })
    clear:SetPoint("RIGHT", -1, 0)
    showHint()

    bodyW = Options.BODY_W
    results, content = Kit.Scroll(body)
    results:SetPoint("TOPLEFT")
    content:SetWidth(bodyW - 23)
    heading = Kit.Text(content, "head", 13, "text")
    heading:SetPoint("TOPLEFT", 12, -8)
    more = Kit.Text(content, "body", 12, "muted")
    results:Hide()
    Search.results, Search.heading = results, heading -- (tests)

    -- Closing the window leaves the search, focus and all.
    window:HookScript("OnHide", function()
        box:ClearFocus()
        typed = typed + 1 -- a search still waiting is dropped
        if not active and (box:GetText() or "") ~= "" then
            setText("")
            showHint()
        end
        if active then
            active = false
            results:Hide()
            setText("")
            previous = nil
            showHint()
        end
    end)
    -- New fonts: the results are measured again.
    F.bus.On("THEME_CHANGED", function()
        if active and box then Search.Run(box:GetText() or "") end
    end)
end

-- The window's height changed (Options.Fit).
function Search.Fit()
    if results then results:SetSize(bodyW, Options.ViewHeight()) results:Update() end
end

-- Fathom_Options: the settings window. Loaded by /fathom (or the AddOns
-- settings list) and never before, so it costs nothing until opened.
--
-- Left: a list of pages (General, one per loaded module that registered a
-- page, About) that scrolls; under the open page, its sections (the page's
-- tabs) as indented entries. Right: the page, built the first time it is
-- shown, which scrolls when it is taller than the window. The window's
-- height comes from the screen (Options.Fit). Controls read settings
-- through functions, so after PROFILE_CHANGED a refresh is enough; after
-- THEME_CHANGED the kit restyles every widget.

local _, ns = ...
local F = Fathom
local Kit = F.Kit -- the core's widget kit (Fathom/Kit.lua), already themed

local Options = {}
ns.Options = Options
Options.MIN_HEIGHT, Options.MAX_HEIGHT = 550, 720
Options.HEIGHT = Options.MIN_HEIGHT -- the window's height now (Options.Fit)

local WIDTH, NAV = 720, 170
local TITLE, GAP, BAR = 29, 8, 36 -- the title bar, the gap over a page, the reload bar's room
local BODY_W = WIDTH - NAV - 1
local NAV_X, NAV_W = 8, NAV - 12 - 8 - 4 -- page entries (left of the nav's scrollbar)
local SUB_X, SUB_W = NAV_X + 12, NAV_W - 12 -- a page's sections, indented
local window, nav, navScroll, navContent, body
local pages, order = {}, {}   -- [key] = { title, build, frame, controls }
Options.pages = pages -- for tests
Options.order = order -- the pages in side list order (Search.lua)
Options.BODY_W = BODY_W
-- The search box's room over the side list (Search.lua).
local function searchRoom() return Kit.px(22) + 12 end
Options.SearchRoom = searchRoom
local navButtons, subButtons = {}, {}
Options.navButtons, Options.subButtons = navButtons, subButtons -- (tests)
local current
local needsReload = false

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------


-- Profile names to pick from, after a first "none" choice (value false).
local function profileChoices(none)
    return function()
        local list = { { value = false, text = none } }
        for _, name in ipairs(F.Profiles.List()) do list[#list + 1] = { value = name, text = name } end
        return list
    end
end

local function activeText(w)
    local now = F.DB.activeName or F.DB.ActiveProfileName()
    local nextName, why = F.DB.ActiveProfileName()
    if nextName ~= now then
        w:SetText(("Active profile: %s (%s after combat)"):format(now, nextName))
    else
        w:SetText(("Active profile: %s (%s)"):format(now, F.Profiles.WHY[why] or why))
    end
end

-- A changed choice: say so if it couldn't be made, then show the result.
local function result(ok, why)
    if not ok and why then F.Print(why .. ".") end
    Options.Refresh()
end

local ROLE_WORDS = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local managed -- the profile the Manage section acts on

local function profilesEntries()
    local P = F.Profiles
    local assign = function() return F.DB.account.assign end
    local entries = {
        { type = "text", text = "", refresh = activeText },
        { type = "text", text = "", refresh = function(w)
            w:SetText(F.DB.Held() and F.L["|cffe8c23dYour saved settings are from a newer {name} (or couldn't be updated), so changes here last only until you log out.|r"] or "")
        end },
        { type = "text", text = "The first that applies is used: this character's choice, then your spec's, then your role's, then the account default. Each profile keeps its own theme and settings for unit frames and other parts that follow the profile." },
        { type = "header", text = "Which profile is used" },
        { type = "dropdown", label = "This character uses", choices = profileChoices("Follow the rules below"),
            get = function() return F.DB.char.override or false end,
            set = function(v) result(P.SetCharacter(v or nil)) end },
        { type = "dropdown", label = "Your current spec uses", choices = profileChoices("No spec profile"),
            get = function()
                local key = F.DB.SpecKey()
                return key and rawget(assign().spec, key) or false
            end,
            set = function(v) result(P.SetSpec(v or nil)) end },
    }
    for _, role in ipairs(P.ROLES) do
        entries[#entries + 1] = { type = "dropdown", label = ROLE_WORDS[role] .. " role uses", choices = profileChoices("No role profile"),
            get = function() return rawget(assign().role, role) or false end,
            set = function(v) result(P.SetRole(role, v or nil)) end }
    end
    entries[#entries + 1] = { type = "toggle", label = "In a group, use the role I was given (not my spec's)",
        get = function() return assign().useGroupRole end,
        set = function(on) result(P.SetUseGroupRole(on)) end }
    entries[#entries + 1] = { type = "dropdown", label = "Account default", choices = function()
            local list = {}
            for _, name in ipairs(P.List()) do list[#list + 1] = { value = name, text = name } end
            return list
        end,
        get = function() return rawget(assign(), "account") or "Default" end,
        set = function(v) result(P.SetAccount(v)) end }
    entries[#entries + 1] = { type = "header", text = "Manage profiles" }
    entries[#entries + 1] = { type = "dropdown", label = "Profile", choices = function()
            local list = {}
            for _, name in ipairs(P.List()) do list[#list + 1] = { value = name, text = name } end
            return list
        end,
        get = function()
            if not (managed and F.DB.ProfileExists(managed)) then managed = F.DB.activeName or "Default" end
            return managed
        end,
        set = function(v) managed = v end }
    entries[#entries + 1] = { type = "button", label = "New profile", onClick = function()
        Options.Prompt("Name for the new profile (all settings at their defaults)", "", function(name)
            local ok, why = P.Create(name)
            if ok then managed = why end
            return ok, why
        end)
    end }
    entries[#entries + 1] = { type = "button", label = "Copy this profile", onClick = function()
        local from = managed or "Default"
        Options.Prompt("Name for the copy of " .. from, from .. " copy", function(name)
            local ok, why = P.Create(name, from)
            if ok then managed = why end
            return ok, why
        end)
    end }
    entries[#entries + 1] = { type = "button", label = "Rename this profile", onClick = function()
        local old = managed or "Default"
        Options.Prompt("New name for " .. old, old, function(name)
            local ok, why = P.Rename(old, name)
            if ok then managed = why end
            return ok, why
        end)
    end }
    entries[#entries + 1] = { type = "button", label = "Export this profile", onClick = function()
        Options.ShowExport(managed or "Default")
    end }
    entries[#entries + 1] = { type = "button", label = "Import a profile", onClick = function()
        Options.ShowImport()
    end }
    entries[#entries + 1] = { type = "button", label = "Delete this profile", onClick = function()
        local name = managed or "Default"
        Options.Prompt(("Delete %s? Anything set to use it goes back to the next rule. Type its name to confirm."):format(name), "", function(typed)
            if strtrim(typed or "") ~= name then return false, "type " .. name .. " to delete it" end
            local ok, why = P.Delete(name)
            if ok then managed = nil end
            return ok, why
        end)
    end }
    return entries
end

local function themeChoices()
    local list = {}
    for _, t in ipairs(F.Themes.List()) do list[#list + 1] = { value = t.key, text = t.name } end
    return list
end

local function sizeChoices()
    local out = {}
    for _, x in ipairs(F.Themes.WINDOW_SCALES) do
        local pct = math.floor(x * 100 + 0.5)
        out[#out + 1] = { value = x, text = pct == 100 and "100% (normal)" or (pct .. "%") }
    end
    return out
end

-- The theme the active profile asks for (F.theme changes only out of
-- combat).
local function chosenTheme()
    return F.Themes.Find(F.DB.ActiveProfile().theme) or "raidsage"
end

local function generalEntries()
    local entries = {
        { type = "header", text = "Look" },
        -- Shows the chosen theme; in combat it changes when combat ends.
        { type = "dropdown", label = "Theme (saved in the active profile)", choices = themeChoices,
            get = chosenTheme, set = function(v)
                F.Themes.Set(v)
                Options.Refresh()
            end,
            refresh = function(w)
                local key = chosenTheme()
                if F.theme and key ~= F.theme.key then
                    local t = F.Themes.builtin[key]
                    w.label:SetText(("Theme (changes to %s when combat ends)"):format(t and t.name or key))
                else
                    w.label:SetText("Theme (saved in the active profile)")
                end
            end },
        -- UX-08: for everyone on the account (your eyes and screen, not
        -- your spec); text and controls grow together.
        { type = "dropdown", label = "Window size (all characters)", choices = sizeChoices,
            get = function() return F.Themes.WindowScale() end,
            set = function(v) F.Themes.SetWindowScale(v) end },
        { type = "toggle", label = "Minimap button (all characters)",
            get = function() return F.MinimapButton.IsShown() end,
            set = function(on)
                local had = F.MinimapButton.AnyWayBack()
                F.MinimapButton.SetShown(on)
                -- Where Fathom is still reached (roadmap R4.3).
                if on then
                    F.MinimapButton.SayIfUnseen()
                elseif had then
                    F.MinimapButton.SayHidden()
                end
            end },
        { type = "text", text = "", refresh = function(w)
            w:SetText(("Profile: %s. Pick and manage profiles on the Profiles page."):format(F.DB.activeName or F.DB.ActiveProfileName()))
        end },
        { type = "header", text = "Modules" },
        { type = "text", text = "Modules you switch off are never loaded and cost nothing. Switching one off takes effect after a reload." },
    }
    -- Only installed modules get a switch; the rest are named on one line.
    local later = {}
    for _, m in ipairs(F.Modules.list) do
        if not F.Modules.IsInstalled(m) then
            later[#later + 1] = m.title
        else
            -- The status follows the title on the switch's own line, dimmed.
            entries[#entries + 1] = { type = "toggle", label = m.title, module = m,
                get = function() return F.Modules.IsEnabled(m.key) end,
                set = function(on)
                    -- Switched on and waiting to be opened: load it so its
                    -- page is listed.
                    if F.Modules.SetEnabled(m.key, on) == "ready" then F.Modules.LoadReady() end
                    Options.Refresh()
                end,
                -- One line: the status word, the reason (which can be long)
                -- as a tooltip.
                refresh = function(w)
                    local _, word, reason = F.Modules.StatusText(m.key)
                    local r, g, b = Kit.color("muted")
                    w.label:SetText(("%s  |cff%02x%02x%02x%s%s|r"):format(m.title,
                        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5),
                        word, reason and " (?)" or ""))
                    w.tip = reason and (word .. ": " .. reason) or nil
                    if not w.tipHooked then
                        w.tipHooked = true
                        w:SetScript("OnEnter", function(self) if self.tip then Kit.ShowTip(self, self.tip) end end)
                        w:SetScript("OnLeave", function() Kit.HideTip() end)
                    end
                end }
            -- What the part changes, under its switch's label (R2.9, UX
            -- R2UX-05): the sentence the wizard and welcome prompt show.
            entries[#entries + 1] = { type = "text", text = F.Modules.Describe(m), indent = 38, describes = m.key }
        end
    end
    if #later > 0 then
        entries[#entries + 1] = { type = "text", text = "Coming in a later version: " .. table.concat(later, ", ") .. "." }
    end
    return entries
end

---------------------------------------------------------------------------
-- Themes page (roadmap 2.18): copy a theme, change its colours and fonts,
-- delete it. Custom themes are account-wide; a profile picks one by name.
---------------------------------------------------------------------------

local TOKEN_WORDS = {
    bg = "Window background", surface = "Panels", surface2 = "Raised panels", line = "Lines",
    line2 = "Strong lines", control = "Edges of buttons and boxes", tint = "Highlight tint", text = "Text",
    muted = "Quiet text", dim = "Faint text", accent = "Accent", accentHi = "Accent under the mouse",
    onAccent = "Text on the accent", warn = "Warning", bad = "Bad (errors, interrupted)", good = "Good",
    health = "Health", mana = "Mana",
    heal = "Incoming heals (yours, when split)", healOther = "Others' incoming heals", absorb = "Absorb shields",
    healAbsorb = "Heal absorbs",
}
local FONT_ROLES = {
    { key = "body", label = "Text" }, { key = "bodyBold", label = "Bold text" },
    { key = "head", label = "Headings" }, { key = "mono", label = "Numbers" },
}
local editing -- the theme the Themes page edits

local function edited()
    if not (editing and F.Themes.Find(editing)) then editing = chosenTheme() end
    return F.Themes.Find(editing)
end
local function builtinName(key)
    local t = F.Themes.builtin[key]
    return t and t.name or key
end

-- Edit another theme: a picker still open belongs to the old one.
local function editTheme(key)
    Kit.ClosePicker()
    editing = key
end

-- A built-in theme can't change: offer to copy it, then edit the copy.
local function askCopy(then_)
    local from = edited()
    Options.Prompt(("%s is built in, so it can't be changed. Name for your own copy"):format(builtinName(from)),
        builtinName(from) .. " copy", function(name)
            local made, why = F.Themes.Copy(from, name)
            if not made then return nil, why end
            editTheme(made)
            if then_ then then_(made) end
            Options.Refresh()
            return made
        end)
end

-- Run change(themeKey) on the edited theme, copying a built-in first.
local function change(fn)
    local key = edited()
    if F.Themes.builtin[key] then return askCopy(fn) end
    fn(key)
end

-- Colours that may be see-through (backgrounds); text and bars stay solid.
local ALPHA = { bg = true, surface = true, surface2 = true, tint = true, heal = true, healOther = true, absorb = true, healAbsorb = true }

local function themesEntries()
    local T = F.Themes
    local entries = {
        { type = "text", text = "Make your own look: copy a theme, then change its colours and fonts. Your themes are shared by all your characters; each profile picks the theme it uses." },
        { type = "dropdown", label = "Theme", choices = themeChoices,
            get = edited, set = function(v) editTheme(v); Options.Refresh() end },
        { type = "text", text = "", refresh = function(w)
            local key = edited()
            local custom = rawget(F.DB.account.themes, key)
            local inUse = key == chosenTheme() and " You are using it." or ""
            local later = InCombatLockdown() and " Changes show when combat ends." or ""
            if custom then
                w:SetText(("Based on %s. Right-click a colour to put back %s's.%s%s"):format(
                    builtinName(custom.base or "raidsage"), builtinName(custom.base or "raidsage"), inUse, later))
            else
                w:SetText(("%s is built in. Changing anything first makes your own copy.%s%s"):format(builtinName(key), inUse, later))
            end
        end },
        { type = "button", label = "Use this theme", onClick = function()
            T.Set(edited())
            Options.Refresh()
        end },
        { type = "button", label = "Copy this theme", onClick = function()
            local from = edited()
            Options.Prompt("Name for the copy of " .. builtinName(from), builtinName(from) .. " copy", function(name)
                local made, why = T.Copy(from, name)
                if made then editTheme(made); Options.Refresh() end
                return made, why
            end)
        end },
        { type = "button", label = "Delete this theme", onClick = function()
            local key = edited()
            if T.builtin[key] then
                F.Print(builtinName(key) .. " is built in and can't be deleted.")
                return
            end
            Options.Prompt(("Delete %s? Profiles using it go back to RaidSage. Type its name to confirm."):format(key), "", function(typed)
                if strtrim(typed or "") ~= key then return false, "type " .. key .. " to delete it" end
                editTheme(nil)
                T.Delete(key)
                Options.Refresh()
                return true
            end)
        end },
        { type = "header", text = "Colours" },
    }
    for _, token in ipairs(T.TOKENS) do
        entries[#entries + 1] = { type = "colour", label = TOKEN_WORDS[token] or token, alpha = ALPHA[token],
            get = function() return T.Get(edited(), token) end,
            -- What a click edits: the theme shown now, never a built-in.
            bind = function()
                local key = edited()
                if not T.builtin[key] then return key end
            end,
            locked = function(retry) askCopy(function() retry() end) end,
            set = function(col, key) T.SetValueLive(key, token, col) end,
            reset = function(key) T.ResetValue(key, token) end,
            tip = function()
                local key = edited()
                if T.builtin[key] then return "Click to make your own copy and change it" end
                local custom = rawget(F.DB.account.themes, key)
                return ("Click to change it, right-click to put back %s's"):format(builtinName(custom and custom.base or "raidsage"))
            end }
    end
    entries[#entries + 1] = { type = "header", text = "Fonts" }
    entries[#entries + 1] = { type = "text", text = "", refresh = function(w)
        w:SetText(F.Themes.AnyChosenFont() and "Fonts chosen on the Fonts and text page are used over these." or F.L["Fonts and text sizes for all of {name}: on the Fonts and text page."])
    end }
    for _, role in ipairs(FONT_ROLES) do
        entries[#entries + 1] = { type = "dropdown", label = role.label, choices = T.FontChoices,
            get = function() return T.Resolve(edited()).fonts[role.key] end,
            set = function(file) change(function(key) T.SetValue(key, "fonts", { [role.key] = file }) end) end }
    end
    return entries
end

-- Fonts and text page (roadmap 2.23): one place for the fonts and text
-- sizes of all of Fathom, for every character.
local function fontChoices()
    local out = { { value = "", text = "From the theme" } }
    for _, ch in ipairs(F.Themes.FontChoices()) do out[#out + 1] = ch end
    return out
end

local function frameTextChoices()
    local out = {}
    for _, x in ipairs(F.Themes.FRAME_TEXT_SCALES) do
        local pct = math.floor(x * 100 + 0.5)
        out[#out + 1] = { value = x, text = pct == 100 and "100% (normal)" or (pct .. "%") }
    end
    return out
end

local function windowTextChoices()
    local out = {}
    for _, x in ipairs(F.Themes.WINDOW_TEXT_SCALES) do
        local pct = math.floor(x * 100 + 0.5)
        out[#out + 1] = { value = x, text = pct == 100 and "100% (normal)" or (pct .. "%") }
    end
    return out
end

local function textEntries()
    local T = F.Themes
    local entries = {
        { type = "text", text = F.L["For all of {name} and all your characters. A font left on \"From the theme\" follows the theme each profile uses. Changes made in combat show when it ends."] },
        { type = "tab", text = "Fonts" },
        { type = "header", text = "Fonts" },
    }
    for _, role in ipairs(FONT_ROLES) do
        entries[#entries + 1] = { type = "dropdown", label = role.label, choices = fontChoices,
            get = function() return T.ChosenFont(role.key) or "" end,
            set = function(file) T.SetChosenFont(role.key, file) end }
    end
    entries[#entries + 1] = { type = "dropdown", label = "Text outline", choices = T.OUTLINES,
        tip = F.L["An outline around all of {name}'s text. Text that has its own outline, such as the counts on icons, keeps it, made thick or sharp with those choices."],
        get = function() return T.OutlineSetting() end,
        set = function(v) T.SetOutline(v) end }
    entries[#entries + 1] = { type = "button", label = "Use the theme's fonts", onClick = function()
        T.ResetFonts()
        Options.Refresh()
    end }
    if F.GameFonts.Available() then
        entries[#entries + 1] = { type = "toggle", label = "Use these fonts for the game's text too",
            tip = F.L["The game's own windows, quest text and tooltips, and addons that use the game's fonts, in the fonts above at their own sizes. Letters of other alphabets (Cyrillic, Korean, Chinese) may not show while it is on. Chat, names over heads and damage numbers are left alone. Changes made in combat show when it ends."],
            get = function() return F.GameFonts.IsOn() end,
            set = function(on) F.GameFonts.Set(on) end }
    end
    entries[#entries + 1] = { type = "tab", text = "Sizes" }
    entries[#entries + 1] = { type = "header", text = "Sizes" }
    entries[#entries + 1] = { type = "dropdown", label = F.L["Text on {name}'s frames (unit frames, bars, minimap)"], choices = frameTextChoices,
        tip = F.L["The text on {name}'s frames in the world: unit, party and raid frames, cast bars, action buttons, the XP and reputation bars, and the minimap's text and buttons. Bars and buttons grow with their text. Windows have their own sizes below."],
        get = function() return T.FrameTextSetting() end,
        set = function(v) T.SetFrameText(v) end }
    entries[#entries + 1] = { type = "dropdown", label = "Text in windows", choices = windowTextChoices,
        tip = F.L["Only the text and the rows it sits in grow, not the whole window. Takes effect after a /reload."],
        get = function() return T.WindowTextSetting() end,
        set = function(v)
            if T.SetWindowText(v) then F.Print(F.L["The new text size shows after a /reload."]) end
            Options.Refresh() -- the reload bar
        end }
    entries[#entries + 1] = { type = "dropdown", label = "Window size (windows and their text)", choices = sizeChoices,
        get = function() return T.WindowScale() end,
        set = function(v) T.SetWindowScale(v) end }
    return entries
end

local function aboutEntries()
    return {
        { type = "header", text = F.NAME .. " " .. F.VERSION },
        { type = "text", text = "A lightweight, modular replacement for the game's UI." },
        { type = "text", text = "Chat commands:\n" .. table.concat(F.HelpLines(), "\n") },
        { type = "text", text = "MIT licence, Iceberg Engineering AB. Fonts under the SIL Open Font License." },
    }
end

local function addPage(key, title, entries, build, host, onChange)
    local page = pages[key]
    if page and page.frame then return end -- built already; a later spec waits for /reload
    pages[key] = { key = key, title = title, entries = entries, build = build, host = host, onChange = onChange }
end

-- Module pages registered through host:AddSettingsPage, then the page
-- order: General, modules in list order, About.
local function collectModulePages()
    -- Modules that load when opened register their page as they load.
    F.Modules.LoadReady()
    for key, spec in pairs(F.settingsPages) do
        addPage(key, spec.title, spec.options, spec.build, F.hosts[key], spec.onChange)
    end
    wipe(order)
    for key in pairs(pages) do
        if key ~= "general" and key ~= "profiles" and key ~= "themes" and key ~= "text" and key ~= "about" then order[#order + 1] = key end
    end
    table.sort(order, function(a, b)
        local ma, mb = F.Modules.byKey[a], F.Modules.byKey[b]
        local oa, ob = ma and ma.order or 99, mb and mb.order or 99
        if oa ~= ob then return oa < ob end
        return a < b
    end)
    table.insert(order, 1, "text")
    table.insert(order, 1, "themes")
    table.insert(order, 1, "profiles")
    table.insert(order, 1, "general")
    order[#order + 1] = "about"
end
Options.Collect = collectModulePages
function Options.Current() return current end

-- The window's height: 85% of the screen's, in the window's own units (so
-- a bigger window size still fits), at most 720. Never under 550 while 95%
-- of the screen has room for it.
function Options.WindowHeight()
    local screen = UIParent:GetHeight() or 0
    if screen <= 0 then screen = 768 end
    local room = screen / (Kit.windowScale() or 1)
    local h = math.min(Options.MAX_HEIGHT, room * 0.85)
    h = math.max(h, math.min(Options.MIN_HEIGHT, room * 0.95))
    return math.floor(h)
end
-- What a page shows without scrolling, and the side list.
function Options.ViewHeight() return Options.HEIGHT - TITLE - GAP - BAR end
function Options.NavHeight() return Options.HEIGHT - TITLE - 1 - searchRoom() end

local relayoutPage -- (below)
local function buildPage(page)
    local scroll, content = Kit.Scroll(body)
    scroll:SetPoint("TOPLEFT")
    scroll:SetSize(BODY_W, Options.ViewHeight())
    content:SetWidth(WIDTH - NAV - 24)
    page.frame, page.content = scroll, content
    local height
    if page.build then
        local ok, h = pcall(page.build, content, Kit, page.host)
        if not ok then
            geterrorhandler()(h)
            local fs = Kit.Text(content, "body", 12, "bad")
            fs:SetPoint("TOPLEFT", 12, -12)
            fs:SetText("This page failed to build. Check for errors.")
            h = 40
        end
        height = tonumber(h) or 400
        page.controls = {}
    else
        local db = page.host and function() return page.host:GetDB() end or function() return {} end
        -- A data page tells its module about each change: onChange(host, key, value).
        local changed = page.onChange and function(k, v) page.onChange(page.host, k, v) end
        -- Long pages are split into tabs, listed as sections in the side
        -- list (nav). The picked one is kept until /reload (opts.tab is for
        -- a rebuilt page), sizes the scroll area and opens at its top.
        local opts = { tab = page.tab, nav = true, onTab = function(n, total)
            page.tab = n
            content:SetHeight(total + 12)
            scroll:Update()
            scroll:ScrollTo(0)
        end }
        local ok, h, controls, layout = pcall(Kit.Render, content, page.entries or {}, db, changed, opts)
        if not ok then
            geterrorhandler()(h)
            local fs = Kit.Text(content, "body", 12, "bad")
            fs:SetPoint("TOPLEFT", 12, -12)
            fs:SetText("This page failed to build. Check for errors.")
            h, controls, layout = 40, {}, nil
        end
        height, page.controls, page.layout = h, controls, layout
    end
    content:SetHeight(height + 12)
    scroll:Update()
    -- A new page width (the scroll area resized) wraps texts differently.
    page.laidWidth = content:GetWidth()
    content:HookScript("OnSizeChanged", function(_, w)
        if w == page.laidWidth then return end
        page.laidWidth = w
        relayoutPage(page)
    end)
end

-- Measure and place a page's controls again: every control sizes from its
-- text, so new fonts (applied live), a new page width or a text that
-- changed move what is under it. Only the page showing: a hidden one is
-- laid out when it is shown (Options.Show refreshes it).
function relayoutPage(page)
    if not (page and page.layout and page.content and page.frame and page.frame:IsShown()) then return end
    local ok, h = Kit.Call(page.layout.Relayout)
    if not ok or type(h) ~= "number" then return end
    page.content:SetHeight(h + 12) -- (a new height updates the scroll area)
end

local function refreshPage(page)
    if not page or not page.controls then return end
    for i, w in pairs(page.controls) do
        local e = page.entries and page.entries[i]
        if e and e.refresh then Kit.Call(e.refresh, w) end
        if w.Refresh then Kit.Call(w.Refresh, w) end
    end
    relayoutPage(page)
end

-- The reload bar shows while a loaded module is switched off (it unloads
-- only on /reload), while a new text size in windows waits for one, and
-- while a game frame asked back waits for one (Which.Waiting; R2.9). When
-- that frame is the only reason, the bar says its note.
local GENERIC = "Some changes take effect after a reload."
local function updateReload()
    local other = false
    for _, m in ipairs(F.Modules.list) do
        if F.Modules.IsLoaded(m.key) and not F.Modules.IsEnabled(m.key) then other = true end
    end
    local T = F.Themes
    if T.WindowTextSetting() ~= T.WindowText() then other = true end
    local frames = F.Which.Waiting()
    needsReload = other or #frames > 0
    if window and window.reloadBar then
        window.reloadBar.words:SetText((not other and #frames == 1) and frames[1] or GENERIC)
        window.reloadBar:SetShown(needsReload)
    end
end

function Options.Refresh()
    if not (window and window:IsShown()) then return end
    for _, page in pairs(pages) do refreshPage(page) end
    updateReload()
end

-- Show a page (by key), and optionally one of its sections (tab number).
function Options.Show(key, tab)
    -- Picking a page leaves search results (Search.lua).
    if ns.Search then ns.Search.Leave() end
    -- A question belongs to the page it was asked on.
    if window and window.prompt and key ~= current then window.prompt:Hide() end
    if key ~= current then Kit.ClosePicker() end
    collectModulePages()
    key = pages[key] and key or current or "general"
    for k, page in pairs(pages) do
        if page.frame then page.frame:SetShown(k == key) end
    end
    local page = pages[key]
    if not page.frame then
        buildPage(page)
        -- The game loads a font file the first time it is used, and text
        -- measured in that frame can come out wrong: measure once more on
        -- the next frame.
        C_Timer.After(0, function() relayoutPage(page) end)
    end
    local tabs = page.controls and page.controls.tabs
    if tab and tabs and tab ~= tabs.selected then
        Kit.ClosePicker()
        tabs:Select(tab)
    end
    page.frame:Show()
    refreshPage(page)
    current = key
    Options.LayoutNav(true)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

-- A page's entry in the side list: its title wraps onto a second line
-- rather than running past the button, and the button grows to hold it.
local function pageButton(i)
    local b = navButtons[i]
    if b then return b end
    -- Which page it opens is set on each layout (b.key); the click is set once.
    b = Kit.Button(navContent, "", function(self) Options.Show(self.key) end, { width = NAV_W, height = 24 })
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetWidth(NAV_W - 18)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(true)
    -- The current page: an accent bar and border as well as the colour.
    b.mark = Kit.Fill(b, "accent", "ARTWORK")
    b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:SetWidth(3)
    navButtons[i] = b
    return b
end

-- A section of the open page (one of its tabs), indented under it: muted
-- text, the picked one in the accent colour with an accent bar.
local function subButton(i)
    local s = subButtons[i]
    if s then return s end
    s = CreateFrame("Button", nil, navContent)
    s:SetWidth(SUB_W)
    s.label = Kit.Text(s, "body", 12, "muted")
    s.label:SetPoint("LEFT", 10, 0)
    s.label:SetWidth(SUB_W - 14)
    s.label:SetWordWrap(true)
    s.mark = Kit.Fill(s, "accent", "ARTWORK")
    s.mark:SetPoint("TOPLEFT"); s.mark:SetPoint("BOTTOMLEFT"); s.mark:SetWidth(Kit.px(3))
    s:SetScript("OnClick", function(self) Options.Show(self.key, self.index) end)
    s:SetScript("OnEnter", function(self) self.label:SetTextColor(Kit.color("text")) end)
    s:SetScript("OnLeave", function(self) self.label:SetTextColor(Kit.color(self.label.token)) end)
    subButtons[i] = s
    return s
end

-- As tall as its (wrapped) label, and never under min. Measured on every
-- layout, so a wide font that wraps a title onto two lines grows it.
local function fitHeight(f, min, pad)
    local h = math.max(Kit.px(min), math.ceil(f.label:GetStringHeight() or 0) + pad)
    f:SetHeight(h)
    return h
end

-- keepInView: scroll the list to what is open (on a page or section
-- change, not a restyle, which leaves the list where the player put it).
function Options.LayoutNav(keepInView)
    local y, used, focus = 8, 0, nil
    for i, key in ipairs(order) do
        local page = pages[key]
        local b = pageButton(i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", NAV_X, -y)
        b:SetLabel(page.title)
        local h = fitHeight(b, 24, 12)
        local selected = key == current
        b.mark:SetShown(selected)
        b.borderToken = selected and "accent" or "control"
        Kit.SetBorder(b.border, b.borderToken)
        b.label:SetTextColor(Kit.color(selected and "accent" or "text"))
        b.key = key
        b:Show()
        b.top, b.bottom = y, y + h
        y = y + h + 4
        if selected then focus = b end
        local tabs = selected and page.controls and page.controls.tabs
        if tabs and tabs.labels then
            for n, words in ipairs(tabs.labels) do
                used = used + 1
                local s = subButton(used)
                s:ClearAllPoints()
                s:SetPoint("TOPLEFT", SUB_X, -y)
                s.label:SetText(words)
                local sh = fitHeight(s, 20, 6)
                local on = n == tabs.selected
                s.mark:SetShown(on)
                s.label.token = on and "accent" or "muted"
                s.label:SetTextColor(Kit.color(s.label.token))
                s.key, s.index = key, n
                s:Show()
                s.top, s.bottom = y, y + sh
                y = y + sh + 2
                if on then focus = s end
            end
            y = y + 4
        end
    end
    for i = #order + 1, #navButtons do navButtons[i]:Hide() end
    for i = used + 1, #subButtons do subButtons[i]:Hide() end
    navContent:SetHeight(y + 4)
    navScroll:Update()
    -- Keep what is open in view (a page picked near the bottom, or one
    -- whose sections run past it).
    if keepInView and focus then navScroll:ScrollIntoView(focus.top - 8, focus.bottom + 8) end
end

-- Size the window from the screen, and everything in it from the window.
function Options.Fit()
    if not window then return end
    Options.HEIGHT = Options.WindowHeight()
    window:SetHeight(Options.HEIGHT)
    navScroll:SetSize(NAV, Options.NavHeight())
    navScroll:Update()
    body:SetSize(BODY_W, Options.ViewHeight())
    for _, page in pairs(pages) do
        if page.frame then
            page.frame:SetSize(BODY_W, Options.ViewHeight())
            page.frame:Update()
            relayoutPage(page)
        end
    end
    if window:IsShown() and #order > 0 then Options.LayoutNav() end
    if ns.Search then ns.Search.Fit() end
end

local function createWindow()
    window = Kit.Window("FathomOptionsWindow", F.NAME, WIDTH, Options.WindowHeight())
    nav = CreateFrame("Frame", nil, window)
    nav:SetPoint("TOPLEFT", 1, -TITLE)
    nav:SetPoint("BOTTOMLEFT", 1, 1)
    nav:SetWidth(NAV)
    Kit.Fill(nav, "surface"):SetAllPoints()
    -- The side list scrolls (the wheel, or its bar) when its pages and
    -- sections are taller than the window.
    navScroll, navContent = Kit.Scroll(nav)
    navScroll:SetPoint("TOPLEFT", 0, -searchRoom())
    navContent:SetWidth(NAV - 12)
    body = CreateFrame("Frame", nil, window)
    body:SetPoint("TOPLEFT", nav, "TOPRIGHT", 0, -GAP)
    -- The search box over the side list; its results take the page's place.
    if ns.Search then ns.Search.Attach(window, nav, body, NAV) end

    local bar = CreateFrame("Frame", nil, window)
    bar:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetHeight(34)
    Kit.Fill(bar, "tint"):SetAllPoints()
    local reload = Kit.Button(bar, "Reload now", function() ReloadUI() end, { primary = true })
    reload:SetPoint("RIGHT", -8, 0)
    -- One line, stopping short of the button.
    local words = Kit.Text(bar, "body", 12, "text")
    words:SetPoint("LEFT", 12, 0)
    words:SetPoint("RIGHT", reload, "LEFT", -8, 0)
    words:SetWordWrap(false)
    words:SetText(GENERIC)
    bar.words = words
    bar:SetShown(needsReload)
    window.reloadBar = bar

    addPage("general", "General", generalEntries())
    addPage("profiles", "Profiles", profilesEntries())
    addPage("themes", "Themes", themesEntries())
    addPage("text", "Fonts and text", textEntries())
    addPage("about", "About", aboutEntries())

    F.bus.On("THEME_CHANGED", function()
        Options.Refresh()
        if window:IsShown() then Options.LayoutNav() end
    end)
    F.bus.On("PROFILE_CHANGED", function() Options.Refresh() end)
    -- A frame's choice changed, on a page or from chat: what depends on it
    -- greys out or comes back, and a colour picker open for it closes.
    F.bus.On("WHICH_CHANGED", function()
        Kit.ClosePicker()
        Options.Refresh()
    end)
    F.bus.On("MODULE_LOADED", function() Options.Refresh() end)
    F.bus.On("SETTINGS_PAGE_ADDED", function() if window:IsShown() then Options.Show(current) end end)
    -- A new window size changes how much of the screen the window may use.
    F.bus.On("SIZES_CHANGED", function() if window:IsShown() then Options.Fit() end end)
    -- So does a new UI scale or screen (the window's own events).
    window:RegisterEvent("UI_SCALE_CHANGED")
    window:RegisterEvent("DISPLAY_SIZE_CHANGED")
    window:SetScript("OnEvent", function(self) if self:IsShown() then Options.Fit() end end)
    Options.Fit()
end

-- A small box asking for a new profile's name.
-- A small box asking for a name (or a confirmation). onOK(text) returns
-- true, or false and a reason shown in the box.
function Options.Prompt(question, initial, onOK)
    if not window.prompt then
        local p = CreateFrame("Frame", nil, window)
        p:SetSize(340, 140)
        p:SetPoint("CENTER")
        p:SetFrameLevel(window:GetFrameLevel() + 20)
        p:EnableMouse(true)
        Kit.Fill(p, "surface2"):SetAllPoints()
        Kit.Border(p, "accent")
        local label = Kit.Text(p, "body", 12, "text")
        label:SetPoint("TOPLEFT", 12, -10)
        label:SetWidth(316)
        local input = Kit.Input(p, 316, { commitOnBlur = false, onCommit = function() p.ok:Click() end,
            onCancel = function() p:Hide() end })
        input:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -8)
        p.input = input
        p.ok = Kit.Button(p, "OK", function()
            local ok, why = p.onOK(input:GetText() or "")
            if ok then
                p:Hide()
                Options.Refresh()
            else
                p.label:SetText(p.question .. "\n|cffff6b6b" .. tostring(why) .. "|r")
                p:Fit()
                input:SetFocus() -- Enter let go of the box; keep typing
            end
        end, { primary = true })
        p.ok:SetPoint("BOTTOMRIGHT", -12, 8)
        local cancel = Kit.Button(p, "Cancel", function() p:Hide() end)
        cancel:SetPoint("RIGHT", p.ok, "LEFT", -8, 0)
        p.label = label
        -- Tall enough for the question (and a refusal under it).
        function p:Fit() self:SetHeight((label:GetStringHeight() or 16) + 90) end
        window.prompt = p
        window:HookScript("OnHide", function() p:Hide(); Kit.ClosePicker() end)
    end
    local p = window.prompt
    p.question, p.onOK = question, onOK
    p.label:SetText(question)
    p:Fit()
    p.input:SetText(initial or "")
    p:Show()
    p.input:SetFocus()
end

-- A box for a profile string: export shows one to copy, import takes one
-- pasted, says what it holds, then asks for a name (roadmap 2.11).
local function textPanel()
    if window.textPanel then return window.textPanel end
    local p = CreateFrame("Frame", nil, window)
    p:SetSize(460, 300)
    p:SetPoint("CENTER")
    p:SetFrameLevel(window:GetFrameLevel() + 18)
    p:EnableMouse(true)
    Kit.Fill(p, "surface2"):SetAllPoints()
    Kit.Border(p, "accent")
    p.label = Kit.Text(p, "body", 12, "text")
    p.label:SetPoint("TOPLEFT", 12, -10)
    p.label:SetWidth(436)
    local well = CreateFrame("Frame", nil, p)
    well:SetClipsChildren(true)
    p.well = well
    Kit.Fill(well, "surface"):SetAllPoints()
    Kit.Border(well, "control")
    -- The box scrolls inside the well (wheel, or the cursor moving).
    local scroll = CreateFrame("ScrollFrame", nil, well)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -6, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    -- Room past the limit, so a too-long paste is reported, not cut short.
    box:SetMaxLetters(F.Share.MAX_INPUT * 2)
    box:SetWidth(424)
    scroll:SetScrollChild(box)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local v = math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * 30))
        self:SetVerticalScroll(v)
    end)
    box:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top, height = scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
        y = -(y or 0)
        if y < top then scroll:SetVerticalScroll(y)
        elseif y + (h or 0) > top + height then scroll:SetVerticalScroll(y + (h or 0) - height) end
    end)
    Kit.setFont(box, "mono", Kit.sized(10))
    box:SetTextColor(Kit.color("text"))
    box:SetScript("OnEscapePressed", function() p:Hide() end)
    box:SetScript("OnTextChanged", function(self, user)
        if p.readOnly and user then self:SetText(p.fixed or "") self:HighlightText() end
        if not p.readOnly and user then p.decoded = nil; p:Status() end
    end)
    well:EnableMouse(true)
    well:SetScript("OnMouseDown", function() box:SetFocus() end)
    p.box = box
    p.status = Kit.Text(p, "body", 12, "muted")
    p.status:SetWidth(436)
    p.layout = Kit.Toggle(p, "Also use its frame positions (in your current Edit Mode layout)",
        function() return p.withLayout end, function(on) p.withLayout = on end, 436)
    p.close = Kit.Button(p, "Close", function() p:Hide() end)
    p.close:SetPoint("BOTTOMRIGHT", -12, 8)
    p.go = Kit.Button(p, "Import", function() p:Go() end, { primary = true })
    p.go:SetPoint("RIGHT", p.close, "LEFT", -8, 0)
    -- From the measured heights: the label on top, then the box, then the
    -- status, the frame-positions switch and the buttons. The box keeps its
    -- size (as at 100%: 52 from the top, 76 from the bottom); the panel
    -- grows around it. A line for the status is always kept free, so the
    -- box doesn't move as the status comes and goes.
    p.WELL_H = 300 - 52 - 76
    function p:Layout()
        local top = math.max(52, 10 + math.ceil(self.label:GetStringHeight() or 16) + 8)
        local y = 8 + self.close:GetHeight() + 8 -- from the bottom
        self.layout:ClearAllPoints()
        if self.layout:IsShown() then
            self.layout:SetPoint("BOTTOMLEFT", 12, y)
            y = y + self.layout:GetHeight() + 2
        end
        local words = self.status:GetText()
        local statusH = Kit.px(14)
        if words and words ~= "" then statusH = math.max(statusH, math.ceil(self.status:GetStringHeight() or 0)) end
        local bottom = math.max(76, y + statusH + 6)
        self.well:ClearAllPoints()
        self.well:SetPoint("TOPLEFT", 12, -top)
        self.well:SetPoint("BOTTOMRIGHT", -12, bottom)
        self.status:ClearAllPoints()
        self.status:SetPoint("TOPLEFT", self.well, "BOTTOMLEFT", 0, -6)
        self:SetHeight(top + self.WELL_H + bottom)
        self.wellTop, self.wellBottom = top, bottom -- (tests)
    end
    function p:Status()
        local d = self.decoded
        if self.readOnly then
            self.status:SetText("")
        elseif d then
            self.status:SetText(F.Share.Describe(d))
        else
            self.status:SetText(self.why and ("|cffff6b6b" .. self.why .. "|r") or "")
        end
        self.layout:SetShown(not self.readOnly and d ~= nil and (d.layout ~= nil or d.preset ~= nil))
        self.layout:Refresh()
        self.go:SetShown(not self.readOnly)
        self.go:SetLabel(d and "Import" or "Check")
        self:Layout()
    end
    function p:Go()
        if not self.decoded then
            local d, why = F.Share.Decode(self.box:GetText() or "")
            self.decoded, self.why = d, why
            return self:Status()
        end
        local d, withLayout = self.decoded, self.withLayout
        -- A name the profile rules accept, from the string's own.
        local suggested
        for i = 1, 9 do
            local try = i == 1 and d.name or i == 2 and (d.name .. " (imported)") or ("%s (imported %d)"):format(d.name, i - 1)
            if F.Profiles.CheckName(try) then suggested = try break end
        end
        self:Hide()
        Options.Prompt(("Name for the imported profile (%s)"):format(F.Share.Describe(d)), suggested, function(name)
            local made, why = F.Share.Import(d, name, { layout = withLayout })
            if not made then return false, why end
            managed = made
            F.Print(("imported %s. Pick it on the Profiles page to use it."):format(made))
            return true
        end)
    end
    window.textPanel = p
    window:HookScript("OnHide", function() p:Hide() end)
    return p
end

function Options.ShowExport(name)
    local str, why = F.Share.Export(name, { layout = true })
    if not str then
        F.Print(why .. ".")
        return
    end
    local p = textPanel()
    p.readOnly, p.fixed, p.decoded, p.why = true, str, nil, nil
    p.label:SetText(("%s, with your theme and frame positions. Press Ctrl+C to copy it, then share it anywhere."):format(name))
    p.box:SetText(str)
    p:Status()
    p:Show()
    p.box:SetFocus()
    p.box:HighlightText()
end

function Options.ShowImport()
    local p = textPanel()
    p.readOnly, p.fixed, p.decoded, p.why, p.withLayout = false, nil, nil, nil, false
    p.label:SetText(F.L["Paste a {name} profile string (Ctrl+V), then Check. Nothing changes until you import it as a new profile."])
    p.box:SetText("")
    p:Status()
    p:Show()
    p.box:SetFocus()
end

function Options.PromptNewProfile()
    Options.Prompt("Name for the new profile", "", function(name) return F.Profiles.Create(name) end)
end

function F.OpenOptions(page)
    if not window then createWindow() else Options.Fit() end
    window:Show()
    -- What changed while it was closed (a frame asked back from chat).
    updateReload()
    Options.Show(page)
end

function F.ToggleOptions(page)
    if window and window:IsShown() and (not page or page == current) then
        window:Hide()
    else
        F.OpenOptions(page)
    end
end

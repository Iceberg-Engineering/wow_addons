-- One layout check for every settings page (roadmap R3.5; replaces the
-- "fits" checks each module's suite once copied). With every module on,
-- each page and each of its sections is opened from the side list at 90%,
-- 100% and 130% text in windows, and:
--   - no row overlaps the next, and nothing is wider than the page;
--   - a label fits its row on one line;
--   - the scroll range is what the content needs past the view, and the
--     first control of a section shows without scrolling;
--   - the side list holds every page, each title inside its entry, and
--     scrolls to keep the open entry in view;
--   - at 100% each section of a page with sections fits the smallest
--     window (550 px) without scrolling, with 30 px to spare (real fonts
--     are wider than the mock's): sections stay short, and the scrollbar
--     is for bigger text and smaller screens. A section whose tab says
--     scrolls = true (each action bar's tab: one tab per bar, as the
--     maintainer asked) is meant to be taller: there, at 100% in the
--     smallest window, it shows its scrollbar, scrolls exactly as far as
--     its content needs, and its first control shows without scrolling.
--     Every other check above holds for it too. Such tabs are listed by
--     name below, so no other page can opt out unnoticed.
-- The window's height comes from the screen. A table of every section's
-- height is printed.
local T = dofile("tests/lib/wow.lua")

local MODULES = { "Fathom_Units", "Fathom_Group", "Fathom_ActionBars", "Fathom_Bags", "Fathom_Minimap",
    "Fathom_Tooltip", "Fathom_DataBars", "Fathom_Skins", "Fathom_Chat", "Fathom_LFG", "Fathom_Larder", "Fathom_Gear", "Fathom_QoL" }

-- Every module installed and on, on a screen `screen` high.
local function boot(text, screen)
    T.reset()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    T.installGameTooltips()
    T.installMinimap()
    T.installDataBars()
    T.installMicroBags()
    -- Enough of the group finder for Huddle.
    _G.C_LFGList = setmetatable({}, { __index = function() return function() return nil end end })
    _G.C_LFGList.GetAvailableCategories = function() return { 2 } end
    _G.C_LFGList.GetLfgCategoryInfo = function() return { name = "Dungeons" } end
    _G.C_LFGList.GetAvailableActivities = function() return {} end
    _G.C_LFGList.GetSearchResults = function() return 0, {} end
    UIParent.height = screen
    T.addon("Fathom_Options")
    for _, name in ipairs(MODULES) do T.addon(name) end
    T.world.sv = { FathomDB = { windowText = text } }
    local F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    SlashCmdList.FATHOM("")
    return F, T.world.addons.Fathom_Options.ns.Options
end

-- Where a control sits in the page: its x and its y down the content.
local function place(w)
    local p = w.points[1]
    if not p then return nil end
    if type(p[2]) == "table" then
        local panel = p[2].points[1]
        return p[4], -(panel and panel[3] or 0) - p[5]
    end
    return p[2], -p[3]
end
local function height(w)
    if w.kind == "FontString" then return w:GetStringHeight() end
    return w:GetHeight()
end

local rows = {} -- [page/section] = { [text] = height }
local order = {}
local function record(name, text, h)
    if not rows[name] then
        rows[name] = {}
        order[#order + 1] = name
    end
    rows[name][text] = h
end

-- The page as open now: rows, widths, labels and the scroll range.
local function checkPage(Options, page, name, text)
    local view = Options.ViewHeight()
    local content, scroll = page.content, page.frame
    local total = content:GetHeight()
    record(name, text, total)
    T.eq(scroll:GetHeight(), view, name .. ": the scroll area is the view's height")
    local _, max = scroll.bar:GetMinMaxValues()
    T.eq(max, math.max(0, total - view), ("%s at %d%%: scrolls as far as the content needs"):format(name, text * 100))
    T.eq(scroll.bar:IsShown(), total > view, ("%s at %d%%: a scrollbar only when it is needed"):format(name, text * 100))
    T.eq(scroll:GetVerticalScroll(), 0, name .. ": opens at its top")
    local list = {}
    for i, w in pairs(page.controls or {}) do
        if type(i) == "number" and w:IsVisible() then
            local x, y = place(w)
            if x then list[#list + 1] = { w = w, i = i, x = x, y = y, h = height(w), e = page.entries[i] } end
        end
    end
    table.sort(list, function(a, b) return a.y < b.y end)
    local width = content:GetWidth()
    local what = function(r) return ("%s at %d%%: %s"):format(name, text * 100, tostring(r.e.label or r.e.text or r.e.type):sub(1, 40)) end
    for n, r in ipairs(list) do
        local nextRow = list[n + 1]
        if nextRow then
            T.check(r.y + r.h <= nextRow.y + 0.001, what(r) .. (" doesn't overlap the next row (%d + %d > %d)"):format(r.y, r.h, nextRow.y))
        end
        T.check(r.y + r.h <= total, what(r) .. " inside the scroll range")
        T.check(r.x + r.w:GetWidth() <= width + 0.001, what(r) .. (" no wider than the page (%d + %d > %d)"):format(r.x, r.w:GetWidth(), width))
        local label = r.w.label
        if label and label.GetStringWidth and r.e.type ~= "button" then
            -- Switches and colours: the label sits after the knob or chip,
            -- inside the row. Dropdowns and sliders: over the control.
            local inset = (r.e.type == "toggle" and 38) or (r.e.type == "colour" and 40) or nil
            local room = inset and (r.w:GetWidth() - inset) or (width - r.x)
            T.check(label:GetStringWidth() <= room + 0.001,
                what(r) .. (": the label fits its row (%d of %d px)"):format(label:GetStringWidth(), room))
        end
    end
    local firstOfSection
    for _, r in ipairs(list) do
        if type(r.w.points[1][2]) == "table" then firstOfSection = firstOfSection or r end
    end
    firstOfSection = firstOfSection or list[1]
    if firstOfSection then
        T.check(firstOfSection.y + firstOfSection.h <= view, what(firstOfSection) .. ": first control shows without scrolling")
    end
    return total
end

-- The side list as it is now: every entry inside it, titles inside their
-- entries, the open one in view.
local function checkNav(Options, name, text)
    local navView = Options.NavHeight()
    local entries = {}
    for _, b in ipairs(Options.navButtons) do if b:IsShown() then entries[#entries + 1] = b end end
    for _, s in ipairs(Options.subButtons) do if s:IsShown() then entries[#entries + 1] = s end end
    local navContent, navScroll
    local bottom, focus = 0, nil
    for _, b in ipairs(entries) do
        navContent = navContent or b:GetParent()
        bottom = math.max(bottom, b.bottom)
        T.check(b.label:GetStringHeight() <= b:GetHeight(), ("nav at %d%%: %s inside its entry"):format(text * 100, b.label.text))
        T.check(b.label:GetWidth() <= b:GetWidth() - 10, ("nav at %d%%: %s wraps inside its entry"):format(text * 100, b.label.text))
        if b.mark:IsShown() and (not focus or b.top > focus.top) then focus = b end
    end
    navScroll = navContent:GetParent()
    T.check(bottom <= navContent:GetHeight(), ("nav at %d%%, %s: every entry inside the list"):format(text * 100, name))
    local _, max = navScroll.bar:GetMinMaxValues()
    T.eq(max, math.max(0, navContent:GetHeight() - navView), ("nav at %d%%, %s: scrolls as far as it needs"):format(text * 100, name))
    local top = navScroll:GetVerticalScroll()
    T.check(focus and focus.top >= top and focus.bottom <= top + navView,
        ("nav at %d%%, %s: the open entry in view"):format(text * 100, name))
end

local SMALLEST_VIEW -- a page's view in the smallest window (550 px)
-- The only sections allowed to scroll in the smallest window at 100%.
local SCROLLING = { ["Action bars"] = true }
local scrollingSeen = 0
-- The tab entries of a page, in order (tab n's entry).
local function tabEntries(page)
    local list = {}
    for _, e in ipairs(page.entries or {}) do
        if e.type == "tab" then list[#list + 1] = e end
    end
    return list
end
for _, text in ipairs({ 0.9, 1, 1.3 }) do
    -- A 768-high screen (UI scale 1): the window is 652 px.
    local F, Options = boot(text, 768)
    T.eq(F.Kit.textScale(), text, ("%d%% text in windows"):format(text * 100))
    T.eq(Options.HEIGHT, 652, "the window is 85% of the screen")
    SMALLEST_VIEW = Options.MIN_HEIGHT - (Options.HEIGHT - Options.ViewHeight())
    -- Every page is listed: General, Profiles, Themes, Fonts and text, a
    -- page per module and About.
    local listed = 0
    for _, b in ipairs(Options.navButtons) do if b:IsShown() then listed = listed + 1 end end
    T.eq(listed, 4 + #MODULES + 1, ("%d%%: every page in the side list"):format(text * 100))
    for i, b in ipairs(Options.navButtons) do
        if not b:IsShown() then break end
        b:Click()
        local page
        for _, p in pairs(Options.pages) do if p.title == b.label.text then page = p end end
        T.check(page and page.frame:IsShown(), b.label.text .. " opens from the side list (" .. i .. ")")
        local tabs = page.controls and page.controls.tabs
        if tabs then
            for n, words in ipairs(tabs.labels) do
                Options.subButtons[n]:Click()
                T.eq(tabs.selected, n, page.title .. ": " .. words .. " opens from the side list")
                local name = page.title .. " / " .. words
                local h = checkPage(Options, page, name, text)
                checkNav(Options, name, text)
                local tabEntry = tabEntries(page)[n]
                if text == 1 and tabEntry and tabEntry.scrolls then
                    -- Checked in the smallest window below.
                    T.check(SCROLLING[page.title], name .. ": a scrolling section on a page listed as allowed")
                    scrollingSeen = scrollingSeen + 1
                elseif text == 1 then
                    T.check(h <= SMALLEST_VIEW - 30, ("%s fits the smallest window at 100%%, 30 px to spare (%d of %d px)"):format(name, h, SMALLEST_VIEW - 30))
                end
            end
        else
            checkPage(Options, page, page.title, text)
            checkNav(Options, page.title, text)
        end
    end
end

T.eq(scrollingSeen, 12, "the scrolling sections: the Action bars page's twelve bar tabs")

-- The scrolling sections in the smallest window (550 px, a 647 px screen)
-- at 100%: each shows its scrollbar, scrolls exactly as far as its content
-- needs, opens at its top with its first control in view (checkPage), and
-- the wheel scrolls it to its end.
do
    local F2, Options = boot(1, 647)
    T.eq(Options.HEIGHT, 550, "(the smallest window)")
    T.eq(Options.ViewHeight(), SMALLEST_VIEW, "(its view)")
    local seen = 0
    for _, b in ipairs(Options.navButtons) do
        if b:IsShown() and SCROLLING[b.label.text] then
            b:Click()
            local page
            for _, p in pairs(Options.pages) do if p.title == b.label.text then page = p end end
            local tabs = page.controls.tabs
            local entries = tabEntries(page)
            for n, words in ipairs(tabs.labels) do
                if entries[n].scrolls then
                    Options.subButtons[n]:Click()
                    local name = page.title .. " / " .. words .. " (smallest window)"
                    local h = checkPage(Options, page, name, 1)
                    T.check(h > SMALLEST_VIEW, ("%s: taller than the view (%d of %d px)"):format(name, h, SMALLEST_VIEW))
                    T.check(page.frame.bar:IsShown(), name .. ": its scrollbar shows")
                    for _ = 1, 40 do page.frame.scripts.OnMouseWheel(page.frame, -1) end
                    T.eq(page.frame:GetVerticalScroll(), h - SMALLEST_VIEW, name .. ": the wheel scrolls to its end")
                    -- No reset here: the next tab must open at its top on
                    -- its own (the Kit resets the scroll on a tab switch).
                    seen = seen + 1
                end
            end
        end
    end
    T.eq(seen, 12, "every scrolling section checked in the smallest window")
    T.check(F2 ~= nil, "(booted)")
end

-- The heights, for the record (the view is 579 px in this window, 477 in
-- the smallest).
local out = { ("%-42s %6s %6s %6s"):format("page / section", "90%", "100%", "130%") }
for _, name in ipairs(order) do
    local r = rows[name]
    out[#out + 1] = ("%-42s %6s %6s %6s"):format(name:sub(1, 42), r[0.9] or "", r[1] or "", r[1.3] or "")
end
io.write(table.concat(out, "\n"), "\n")

-- The window's height from the screen: 85% of it, at most 720, at least
-- 550 while the screen has room; in the window's own units, so a bigger
-- window size still fits; and fitted again when the size changes.
local F, Options = boot(1, 1080)
local win = _G.FathomOptionsWindow
T.eq(win:GetHeight(), 720, "a tall screen: at most 720")
T.eq(Options.ViewHeight(), 720 - 29 - 8 - 36, "the view: the window less its title bar, gap and reload bar")
Options.Show("Units")
local units = Options.pages.Units
T.eq(units.frame:GetHeight(), Options.ViewHeight(), "a page's scroll area as tall as the view")
F.Themes.SetWindowScale(1.25)
T.eq(win:GetHeight(), 720, "a bigger window size on a tall screen: still 720 (864 of 1080 px)")
UIParent.height = 768
F.Themes.SetWindowScale(1.25)
T.eq(win:GetHeight(), 550, "on a 768 screen at 125%: 550 (688 px of 768), as before")
T.eq(units.frame:GetHeight(), Options.ViewHeight(), "the page's scroll area follows")
T.eq(Options.subButtons[1]:GetParent():GetParent():GetHeight(), Options.NavHeight(), "and the side list's")
UIParent.height = 500
win:Hide()
F.OpenOptions()
T.eq(win:GetHeight(), 380, "a small screen: 95% of it (500 px at 125% is 400), so the window fits")
UIParent.height = 1000
F.Themes.SetWindowScale(1)
T.eq(win:GetHeight(), 720, "back to 100%: 720 again")
-- A new UI scale or screen while the window is open: fitted again (the
-- window's own events); while it is closed, at the next open.
UIParent.height = 768
T.fire("UI_SCALE_CHANGED")
T.eq(win:GetHeight(), 652, "a new UI scale: fitted to the screen again")
T.eq(units.frame:GetHeight(), Options.ViewHeight(), "the page with it")
UIParent.height = 1080
T.fire("DISPLAY_SIZE_CHANGED")
T.eq(win:GetHeight(), 720, "a new screen size: fitted again")
win:Hide()
UIParent.height = 768
T.fire("UI_SCALE_CHANGED")
T.eq(win:GetHeight(), 720, "closed: nothing done")
F.OpenOptions()
T.eq(win:GetHeight(), 652, "until it opens")

-- On a small screen at 130% the side list scrolls, and keeps the open page
-- in view.
F, Options = boot(1.3, 600)
local navScroll = Options.navButtons[1]:GetParent():GetParent()
T.check(navScroll.bar:IsShown(), "the side list scrolls when its pages don't fit")
Options.Show("about")
local about = Options.navButtons[#Options.navButtons]
T.eq(about.label.text, "About", "About last")
T.check(navScroll:GetVerticalScroll() > 0, "opening the last page scrolls the side list")
T.check(about.bottom <= navScroll:GetVerticalScroll() + Options.NavHeight(), "so its entry shows")
Options.Show("general")
T.eq(navScroll:GetVerticalScroll(), 0, "and back up for the first")
navScroll.scripts.OnMouseWheel(navScroll, -1)
local wheeled = navScroll:GetVerticalScroll()
T.check(wheeled > 0, "the mouse wheel scrolls the side list")
-- A restyle leaves the side list where the player scrolled it.
F.Themes.Set("neutral")
T.eq(F.theme.key, "neutral", "a new theme")
T.eq(navScroll:GetVerticalScroll(), wheeled, "the side list stays where it was scrolled")
-- The open section's bar grows with the text (3 px at 100%).
Options.Show("Units", 1)
T.eq(Options.subButtons[1].mark:GetWidth(), F.Kit.px(3), "the open section's bar grows with the text")
T.eq(F.Kit.px(3), 4, "4 px at 130%")
-- An open drop-down list closes when the page under it scrolls (it would
-- float over the title or the side list), not when the side list does.
local units = Options.pages.Units
T.check(units.frame.bar:IsShown(), "Player scrolls here")
local drop
for i, e in ipairs(units.entries) do
    local w = units.controls[i]
    if e.type == "dropdown" and w and w:IsVisible() and not drop then drop = w end
end
local list = F.Kit.DropdownPopup
drop.button:Click()
T.check(list() and list():IsShown(), "a list open on the page")
navScroll.scripts.OnMouseWheel(navScroll, 1)
T.check(list():IsShown(), "scrolling the side list leaves it open")
units.frame.scripts.OnMouseWheel(units.frame, 1)
T.check(list():IsShown(), "a wheel that moves nothing (already at the top) leaves it open")
units.frame.scripts.OnMouseWheel(units.frame, -1)
T.check(not list():IsShown(), "scrolling the page closes it")
drop.button:Click()
units.frame.bar:SetValue(0)
units.frame.bar.scripts.OnValueChanged(units.frame.bar, 0)
T.check(not list():IsShown(), "and so does dragging the page's bar")
-- A long title wraps onto two lines and its entry grows to hold it.
local group
for _, b in ipairs(Options.navButtons) do if b.label.text == "Party and raid frames" then group = b end end
T.check(group:GetHeight() > F.Kit.px(24), "a long title at 130% makes its entry taller")
T.check(group.label:GetStringHeight() > F.Kit.px(14), "on two lines")
-- No protected calls from the settings window in combat.
T.enterCombat()
T.world.secureCalls = {}
Options.Show("Group", 3)
Options.Show("Units", 2)
F.Themes.SetWindowScale(1.1)
T.eq(#T.world.secureCalls, 0, "no protected calls from the settings window in combat")
T.leaveCombat()
T.done("page_budget")

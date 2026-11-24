-- 2.20: the text size in windows, apart from the window size. Account-wide,
-- used from the next login (layouts are worked out when a window is built).
local T = dofile("tests/lib/wow.lua")

local F = T.loadAddon("Fettle")
T.login()
local Kit, Th = F.Kit, F.Themes
local function said(words)
    for _, line in ipairs(T.world.printed) do if line:find(words, 1, true) then return true end end
    return false
end

T.eq(Th.WindowText(), 1, "100% by default")
T.eq(Kit.px(26), 26, "heights as they are")
T.eq(Th.SetWindowText(1.3), true, "a new size waits for a reload")
T.eq(Th.WindowText(), 1, "the size in use doesn't change before it")
T.eq(Th.WindowTextSetting(), 1.3, "the saved size does")
T.eq(Th.SetWindowText(1.04), false, "back to the size in use: nothing waits")
T.eq(Th.WindowTextSetting(), 1, "the nearest offered size is kept")
Th.SetWindowText(1.3)

-- The settings page entry says when it waits.
SlashCmdList.FETTLE("")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
T.eq(sv.FettleDB.windowText, 1.3, "saved account-wide")

-- Next login: the text and the rows that hold it grow; the window doesn't.
T.reset()
T.world.sv = sv
F = T.loadAddon("Fettle")
T.login()
Kit, Th = F.Kit, F.Themes
T.eq(Th.WindowText(), 1.3, "used after the login")
local win = Kit.Window("TextSizeWindow", "Test", 300, 200)
T.eq(win:GetScale(), 1, "the window keeps its size")
local fs = Kit.Text(win, "body", 12, "text")
T.check(math.abs(select(2, fs:GetFont()) - 15.6) < 0.01, "text 30% bigger")
local toggle = Kit.Toggle(win, "Thing", function() return false end, function() end, 200)
T.eq(toggle:GetHeight(), Kit.px(22), "a toggle row grows with it")
T.eq(Kit.px(22), 29, "rounded up to whole pixels")
local button = Kit.Button(win, "Go", function() end)
T.eq(button:GetHeight(), 32, "buttons too")
local m = Kit.text(win, "player", 12)
T.check(math.abs(select(2, m:GetFont()) - 15.6) < 0.01, "players' text (names, notes) too")
-- A settings page lays out around the bigger rows.
local page = CreateFrame("Frame", nil, win)
page:SetWidth(400)
local h = Kit.Render(page, {
    { type = "toggle", label = "One", get = function() return true end, set = function() end },
    { type = "toggle", label = "Two", get = function() return true end, set = function() end },
}, function() return {} end)
T.eq(h, 2 * Kit.px(26), "rows spaced for the bigger text")
local tabs = Kit.Tabs(page, { "A", "B" })
T.eq(tabs:GetHeight(), Kit.px(26), "tab rows too")

-- The size in use stays the login's until the next one, whatever is saved.
Th.SetWindowText(1)
T.eq(Kit.textScale(), 1.3, "the kit keeps the login's size after a change")
Th.SetWindowText(1.3)
T.eq(Kit.textScale(), 1.3, "and after changing back")

-- Every kit control that holds text, at 130%.
T.eq(Kit.button(win, "Go", function() end):GetHeight(), 32, "a flat button: 24 -> 32")
T.eq(Kit.chip(win, "Tank", function() end, function() end):GetHeight(), 26, "a chip: 20 -> 26")
T.eq(Kit.textBox(win, 100):GetHeight(), 29, "a text box: 22 -> 29")
T.eq(Kit.numberBox(win, 40):GetHeight(), 26, "a number box: 20 -> 26")
T.eq(Kit.toggle(win, "On", 200, function() end, function() end):GetHeight(), 26, "a flat toggle: 20 -> 26")
local function size(f) return select(2, f:GetFont()) end
local function near(a, b) return a ~= nil and math.abs(a - b) < 0.01 end
local input = Kit.Input(win, 100)
T.check(near(size(input), 15.6), "an input box's text grows")
tabs:Fit(400)
Kit.Restyle()
T.check(near(size(input), 15.6), "and keeps its size after a restyle")
T.check(near(size(tabs.buttons[1].label), 16.25), "tab labels keep the bigger size after a restyle")
T.check(near(size(fs), 15.6), "so does plain text")

-- The dropdown's list: rows as tall as the text, spaced by that.
local picked
local dd = Kit.Dropdown(win, "Pick", function() return { { value = 1, text = "One" }, { value = 2, text = "Two" }, { value = 3, text = "Three" } } end,
    function() return picked end, function(v) picked = v end)
dd.button.scripts.OnClick(dd.button, "LeftButton")
local popup = Kit.DropdownPopup()
T.eq(select(3, popup.rows[2]:GetPoint(1)), -1 - Kit.px(22), "second row one row (29 px) down")
T.eq(select(3, popup.rows[3]:GetPoint(1)), -1 - 2 * Kit.px(22), "third row two down")
T.eq(popup:GetHeight(), 3 * Kit.px(22) + 2, "the list holds its rows")
T.eq(popup.rows[1]:GetHeight(), Kit.px(22), "each row as tall as the step")
popup:Hide()

-- Kit.Render: a header and a dropdown take their bigger heights.
local page2 = CreateFrame("Frame", nil, win)
page2:SetWidth(400)
h = Kit.Render(page2, {
    { type = "header", text = "Head" },
    { type = "dropdown", label = "Pick", choices = { { value = 1, text = "One" } }, get = function() return 1 end, set = function() end },
}, function() return {} end)
T.eq(h, Kit.px(26) + Kit.px(50), "header 26 -> 34, dropdown 50 -> 65")

-- Smaller than normal: text shrinks, rows keep their height.
Th.SetWindowText(0.9)
T.reset()
T.world.sv = { FettleDB = { windowText = 0.9 } }
F = T.loadAddon("Fettle")
T.login()
T.eq(F.Kit.px(22), 22, "rows never shrink")
fs = F.Kit.Text(F.Kit.Window("Small", "S", 100, 100), "body", 10, "text")
T.check(math.abs(select(2, fs:GetFont()) - 9) < 0.01, "text 10% smaller")

-- A damaged saved size is cleared.
T.reset()
T.world.sv = { FettleDB = { windowText = "big" } }
F = T.loadAddon("Fettle")
T.login()
T.eq(rawget(F.DB.account, "windowText"), nil, "damaged size removed")
T.eq(F.Themes.WindowText(), 1, "normal size used")

-- Window size and text size don't multiply in the font: the window's
-- scale grows the whole window, the text size only the font.
T.reset()
T.world.sv = { FettleDB = { windowText = 1.3, windowScale = 1.25 } }
F = T.loadAddon("Fettle")
T.login()
win = F.Kit.Window("BothSizes", "Both", 300, 200)
fs = F.Kit.Text(win, "body", 12, "text")
T.eq(F.Themes.WindowScale(), 1.25, "window size 125%")
T.eq(win:GetScale(), 1.25, "the window scaled")
T.check(math.abs(select(2, fs:GetFont()) - 12 * 1.3) < 0.01, "the font 12 x 1.3, not x 1.25 again")

-- A standalone build has no Fettle core: its text stays at 100%, whatever
-- a Fettle on the same account saved.
T.reset()
T.world.sv = { FettleDB = { windowText = 1.3 }, LarderCharDB = { windowText = 1.3 } }
local sns = {}
-- The standalone's load order (Larder/Larder.toc; Shared/ is Fettle/Kit.lua
-- and Standalone/Host.lua).
for _, file in ipairs({ "Fettle/Kit.lua", "Fettle/Secret.lua", "Standalone/Host.lua", "Fettle_Larder/Defaults.lua", "Larder/Setup.lua",
    "Fettle_Larder/Data.lua", "Fettle_Larder/Core.lua", "Fettle_Larder/Buff.lua", "Fettle_Larder/Larder.lua",
    "Fettle_Larder/UI.lua", "Fettle_Larder/Config.lua", "Fettle_Larder/Indicator.lua", "Fettle_Larder/Minimap.lua" }) do
    assert(loadfile(file))("Larder", sns)
end
_G.FettleDB, _G.LarderCharDB = T.world.sv.FettleDB, T.world.sv.LarderCharDB
T.fire("ADDON_LOADED", "Larder")
T.login()
T.eq(sns.UI.textScale(), 1, "the standalone's text size is 100%")
T.eq(sns.UI.px(24), 24, "its rows keep their height")
fs = sns.UI.text(UIParent, "body", 12)
T.eq(select(2, fs:GetFont()), 12, "and its fonts their size")

-- The settings page: a new size waits for a /reload, and says so.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options")
F = T.loadAddon("Fettle")
T.login()
SlashCmdList.FETTLE("")
local Options = T.world.addons.Fettle_Options.ns.Options
Options.Show("text")
local entry
for _, e in ipairs(Options.pages.text.entries) do if e.label == "Text in windows" then entry = e end end
T.check(entry ~= nil, "a Text in windows entry")
T.check(entry.tip:find("Takes effect after a /reload.", 1, true), "its tip says it takes effect after a /reload")
local bar = _G.FettleOptionsWindow.reloadBar
T.check(not bar:IsShown(), "no reload bar before a change")
entry.set(1.2)
T.check(said("The new text size shows after a /reload."), "the change says it shows after a /reload")
T.check(bar:IsShown(), "and the reload bar shows")
T.world.printed = {}
entry.set(1)
T.check(not said("after a /reload"), "back to the size in use: nothing to say")
T.check(not bar:IsShown(), "and no reload bar")
-- At 100% the import box is where it always was.
Options.ShowImport()
local tp100 = _G.FettleOptionsWindow.textPanel
T.eq(tp100.wellTop, 52, "import box 52 px from the top at 100%")
T.eq(tp100.wellBottom, 76, "and 76 from the bottom")
T.eq(tp100:GetHeight(), 300, "the panel 300 px")
tp100:Hide()

---------------------------------------------------------------------------
-- Layouts at 130%. The mock measures text at half the font size a
-- character, wrapped at the width set, and a line at about 1.12 x the size.
---------------------------------------------------------------------------
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.sv = { FettleDB = { windowText = 1.3 } }
T.addon("Fettle_Options")
T.addon("Fettle_Larder")
T.addon("Fettle_LFG")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
Kit = F.Kit
T.eq(Kit.textScale(), 1.3, "130% in use")

-- Larder's settings: toggles stacked by their real heights, a wrapped label
-- taking two lines, and Rebuild now under the help, never on it.
local lns = T.world.addons.Fettle_Larder.ns
lns.ShowConfig()
local cfg = lns.GetConfigFrame()
local wrapped = false
for i = 1, #cfg.checks - 1 do
    local a, b = cfg.checks[i], cfg.checks[i + 1]
    local ay, by = select(3, a:GetPoint(1)), select(3, b:GetPoint(1))
    T.check(ay - by >= a:GetHeight(), "Larder toggle " .. i .. " doesn't run into the next")
    T.check(a:GetHeight() >= a.label:GetStringHeight(), "Larder toggle " .. i .. " holds its label")
    if a:GetHeight() > Kit.px(20) then wrapped = true end
end
T.check(wrapped, "a long label wraps and its row grows")
local header = cfg.settings.header
local bottom = -select(3, header:GetPoint(1)) + header:GetStringHeight()
for _, help in ipairs({ cfg.hp, cfg.mp, cfg.buff }) do
    if (help:GetText() or "") ~= "" then bottom = bottom + 6 + help:GetStringHeight() end
end
bottom = bottom + 6 + cfg.settings.noteRoom -- the waiting note's line, kept free
local point, _, ry = cfg.rebuild:GetPoint(1)
T.eq(point, "BOTTOMRIGHT", "Rebuild now stays at the bottom")
T.eq(ry, 12, "12 px up, as at 100%")
local pageTop = cfg.headerY + 32
local rebuildTop = cfg:GetHeight() - pageTop - 1 - 12 - cfg.rebuild:GetHeight()
T.check(rebuildTop >= bottom, "Rebuild now sits under the Currently using lines and the note")
-- The waiting note coming and going moves nothing.
local before = cfg:GetHeight()
local realState = lns.GetState
lns.GetState = function() local r = realState() return r, true end
lns.OnUpdated()
T.check((cfg.note:GetText() or "") ~= "", "the waiting note shows")
T.eq(cfg:GetHeight(), before, "the window keeps its height with the note")
lns.GetState = realState
lns.OnUpdated()
T.eq(cfg:GetHeight(), before, "and without it")
-- The header rule under the wrapped subtitle; the tabs and pages under it.
local subBottom = 8 + cfg.word:GetStringHeight() + 2 + cfg.sub:GetStringHeight()
T.check(cfg.sub:GetStringHeight() > Kit.px(14), "Larder's subtitle wraps at 130%")
local ruleY = -select(3, cfg.headerRule:GetPoint(1))
T.check(ruleY >= subBottom, "Larder's header rule sits below the subtitle")
T.eq(-select(3, cfg.tabBar:GetPoint(1)), ruleY + 1, "the tab bar under the rule")
T.eq(-select(3, cfg.pages.settings:GetPoint(1)), ruleY + 32, "and the pages under the tabs")
-- The About cards: as tall as their text, one under the other.
for _, e in ipairs(cfg.others) do
    T.check(e.card:GetHeight() >= 10 + e.title:GetStringHeight() + 4 + e.line:GetStringHeight() + 4 + e.url:GetStringHeight(),
        "the About card holds its text")
    T.eq(select(2, e.line:GetPoint(1)), e.title, "the line under the title")
    T.eq(select(2, e.url:GetPoint(1)), e.line, "the address under the line")
end
T.eq(select(2, cfg.sub:GetPoint(1)), cfg.word, "Larder's subtitle under the title")
T.check(cfg.sub:GetWidth() > 0, "with a width, so it wraps")

-- The No XP buff reminder is in the world, not a window: its text keeps
-- its size.
lns.ReminderReason = function() return nil end
lns.RefreshReminder()
local reminder = lns.GetReminderFrame()
T.check(reminder and reminder:IsShown(), "the reminder shows")
T.eq(select(2, reminder.text:GetFont()), 13, "its title isn't scaled")
T.eq(select(2, reminder.sub:GetFont()), 10.5, "nor its line")
Kit.Refont()
T.eq(select(2, reminder.text:GetFont()), 13, "not after a refont")
T.eq(select(2, reminder.sub:GetFont()), 10.5, "(its line too)")
Kit.Restyle()
T.eq(select(2, reminder.text:GetFont()), 13, "nor after a restyle")
local fixedText = Kit.text(UIParent, "body", 12, "text", nil, { fixed = true })
Kit.Refont()
T.eq(select(2, fixedText:GetFont()), 12, "Kit.text with fixed keeps 12 after a refont")

-- Huddle: chip rows a chip's height apart, and the subtitle under the
-- title, stopping before the buttons.
_G.C_LFGList = setmetatable({}, { __index = function() return function() return nil end end })
_G.C_LFGList.GetAvailableCategories = function() return { 2 } end
_G.C_LFGList.GetLfgCategoryInfo = function() return { name = "Dungeons" } end
_G.C_LFGList.GetAvailableActivities = function() return {} end
_G.C_LFGList.GetSearchResults = function() return 0, {} end
_G.Fettle_LFG_Toggle()
local hns = T.world.addons.Fettle_LFG.ns
local hf = hns.Browser.GetFrame()
T.check(hf ~= nil, "Huddle opens")
local firstMood = 3 + #hns.Core.ROLE_ORDER + 1
local m1, m3 = hf.chips[firstMood], hf.chips[firstMood + 2]
T.eq(m1:GetHeight(), Kit.px(20), "chips 26 px at 130%")
T.eq(select(3, m1:GetPoint(1)) - select(3, m3:GetPoint(1)), m1:GetHeight() + 4, "Huddle's mood chips: rows a chip and a gap apart")
T.check(hf:GetHeight() >= 548, "Huddle's window at least its normal height")
T.eq(select(2, hf.sub:GetPoint(1)) ~= nil, true, "Huddle's subtitle anchored under the title")
T.eq(select(2, hf.sub:GetPoint(2)), hf.listButton, "and stops before the buttons")
-- The header rule under the title and subtitle; the list page under it.
local hSubBottom = 8 + hf.word:GetStringHeight() + 2 + hf.sub:GetStringHeight()
local hRule = -select(3, hf.headerRule:GetPoint(1))
T.check(hSubBottom > 46, "at 130% Huddle's title and subtitle reach past -46")
T.check(hRule >= hSubBottom, "Huddle's header rule sits below the subtitle")
T.eq(hRule, 46 + hf.headerShift, "moved down by the shift")
T.eq(select(3, hf.browse:GetPoint(1)), -hf.headerShift, "the list page moves down with it")
-- Near me as tall as a chip; sidebar headings a heading's step above what
-- they head, and tall enough for their text.
T.eq(hf.near:GetHeight(), Kit.px(20), "Near me 26 px at 130%")
local side = hf.chips[1]:GetParent()
local hy = select(3, side.headings[1]:GetPoint(1))
local cy = select(3, hf.chips[1]:GetPoint(1))
T.eq(hy - cy, Kit.px(18), "Huddle: a heading 24 px above its chips")
T.check(hy - cy >= side.headings[1]:GetStringHeight(), "room for the heading's text")
T.eq(select(3, side.headings[2]:GetPoint(1)), cy - Kit.px(34), "the next heading 45 px under the chips")
hns.Listing.Open()
local lp = hns.Listing.GetPage()
T.check(lp ~= nil, "the listing page opens")
local c1, c3 = lp.chips[1], lp.chips[3]
T.eq(select(3, c1:GetPoint(1)) - select(3, c3:GetPoint(1)), c1:GetHeight() + 4, "the listing's mood chips: a chip and a gap apart")
T.eq(select(3, lp:GetPoint(1)), -hf.headerShift, "the listing page under the header rule too")
local lside = c1:GetParent()
local ly1 = select(3, lside.headings[1]:GetPoint(1))
T.eq(ly1 - select(3, lp.category:GetPoint(1)), Kit.px(18), "Listing: a heading 24 px above its control")
T.eq(select(3, lside.headings[2]:GetPoint(1)) - select(3, c1:GetPoint(1)), Kit.px(18), "and above its chips")
hns.Listing.Close()

-- The welcome prompt: rows under the wrapped intro, a row (34 px) apart,
-- and the window as tall as what it holds.
-- The settings window: nav buttons a button's height (32 px) and a gap
-- apart; the import panel stacks its text by measured heights.
SlashCmdList.FETTLE("")
local OW = _G.FettleOptionsWindow
local OptionsNS = T.world.addons.Fettle_Options.ns.Options
local navs = OptionsNS.navButtons
T.check(#navs >= 2, "nav buttons found")
T.eq(navs[1]:GetHeight(), Kit.px(24), "nav buttons 32 px tall")
T.eq(select(3, navs[1]:GetPoint(1)) - select(3, navs[2]:GetPoint(1)), Kit.px(24) + 4, "and 36 px apart")
OptionsNS.ShowImport()
local tp = OW.textPanel
tp.why = nil
tp:Status()
local box0 = { tp.wellTop, tp.wellBottom, tp:GetHeight() }
tp.why = "Not a profile string."
tp:Status()
T.eq(tp.wellTop, box0[1], "the import box doesn't move as a one-line status comes (top)")
T.eq(tp.wellBottom, box0[2], "(bottom)")
T.eq(tp:GetHeight(), box0[3], "(panel)")
tp.why = ("That isn't a Fettle profile string. "):rep(4)
tp:Status()
local closeTop = 8 + tp.close:GetHeight()
T.eq(select(2, tp.status:GetPoint(1)), tp.well, "the status under the box")
T.check(tp.wellBottom - 6 - tp.status:GetStringHeight() >= closeTop + 6, "and above the buttons, however many lines")
T.check(tp.wellTop >= 10 + tp.label:GetStringHeight(), "the box starts under the label")
T.eq(tp:GetHeight() - tp.wellTop - tp.wellBottom, 300 - 52 - 76, "the box keeps its size; the panel grows")
tp:Hide()

F.ShowWelcome({ { key = "LFG", title = "Huddle", optIn = "a group finder." },
    { key = "Larder", title = "Larder", optIn = "food macros." } })
local ww = _G.FettleWelcomeWindow
local introBottom = 42 + ww.intro:GetStringHeight()
T.check(ww.intro:GetStringHeight() > 19 * 2, "the intro wraps at its width")
-- Rows sit in a scroll area under the intro: their place in the window
-- is the area's top plus theirs in it.
T.eq(select(3, ww.scroll:GetPoint(1)), -ww.rowTop, "the rows' area starts at the first row's place")
local r1y = ww.rowTop - select(3, ww.rows[1]:GetPoint(1))
local r2y = ww.rowTop - select(3, ww.rows[2]:GetPoint(1))
T.check(r1y >= introBottom, "the first row sits under the intro")
T.eq(ww.view, ww.listHeight, "two parts: no scrolling")
local r1note = ww.rows[1].note
T.eq(select(2, r1note:GetPoint(1)), ww.rows[1], "each part's text hangs under its switch")
T.check(r2y >= r1y + ww.rows[1]:GetHeight() + r1note:GetStringHeight(), "the next row under that text")
T.check(ww:GetHeight() >= r2y + ww.rows[2]:GetHeight() + ww.rows[2].note:GetStringHeight() + ww.note:GetStringHeight() + ww.go:GetHeight(),
    "the window holds rows, their texts, the note and buttons")
F.ShowTakeover({ { key = "LFG", title = "Huddle" } })
local tw = _G.FettleTakeoverWindow
T.check(tw.rowTop >= 42 + tw.intro:GetStringHeight(), "the takeover's first row under its intro")
T.eq(tw.rowStep, Kit.px(26), "and its rows 34 px apart")
local np, nx, ny = tw.note:GetPoint(1)
T.eq(np, "BOTTOMLEFT", "the takeover note anchored from the bottom")
T.eq(nx, 16, "at the left margin")
T.eq(ny, 12 + tw.go:GetHeight() + 14, "just above the buttons (58 px at 130%)")
T.eq(tw:GetHeight(), tw.rowTop + tw.rowStep + math.max(72, 8 + tw.note:GetStringHeight() + 14 + tw.go:GetHeight() + 12),
    "the takeover window as tall as its intro, row, note and buttons")

-- The share box: its numbers at the text size.
T.check(near(select(2, tp.box:GetFont()), 13), "the profile string box 10 -> 13")

-- Kit window parts at 130%.
local kw = Kit.Window("TextSizeKitWindow", "Kit", 300, 200)
T.eq(kw.titleBar:GetHeight(), Kit.px(28), "title bar 28 -> 37")
T.eq(Kit.Swatch(kw, "Colour", function() return { 1, 1, 1, 1 } end, function() end):GetHeight(), Kit.px(22), "a swatch 22 -> 29")
T.eq(Kit.Slider(kw, "Size", function() return 1 end, function() end, { min = 0, max = 2, step = 0.1 }):GetHeight(), Kit.px(40), "a slider 40 -> 52")
local function rendered(entry)
    local pg = CreateFrame("Frame", nil, kw)
    pg:SetWidth(400)
    return Kit.Render(pg, { entry }, function() return {} end)
end
T.eq(rendered({ type = "slider", label = "S", min = 0, max = 1, step = 0.1, get = function() return 0 end, set = function() end }),
    Kit.px(46), "Render: a slider row 46 -> 60")
T.eq(rendered({ type = "colour", label = "C", get = function() return { 1, 1, 1, 1 } end, set = function() end }),
    Kit.px(24), "a colour row 24 -> 32")
T.eq(rendered({ type = "button", label = "B", onClick = function() end }), Kit.px(30), "a button row 30 -> 39")

-- Chinwag at 130%: its notes as tall as their wrapped text, and the copy
-- box's fallback font sized.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.ChatFrame1 = _G.DEFAULT_CHAT_FRAME
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" } }
_G.ChatFrameMixin = {}
T.world.sv = { FettleDB = { windowText = 1.3 } }
T.addon("Fettle_Chat")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local cns = T.world.addons.Fettle_Chat.ns
T.eq(cns.UI.textScale(), 1.3, "Chinwag's kit at 130%")
cns.Options.Open()
local co = _G.ChinwagOptions
T.check(co ~= nil, "Chinwag's settings open")
local note, ctip = co.shareNote, co.timestampTip
T.check(note:GetHeight() >= note:GetStringHeight(), "the share note holds its text")
T.check(note:GetHeight() >= F.Kit.px(32), "and is never under its old height, grown")
T.check(ctip:GetHeight() >= ctip:GetStringHeight(), "the timestamp tip holds its text")
T.check(ctip:GetStringHeight() > 44, "which wraps past the old 44 px at 130%")
local setFont = cns.UI.setFont
cns.UI.setFont = function() end -- the theme's font not taken
cns.Copy.Show("Chat", "Hello")
cns.UI.setFont = setFont
local copyBox = cns.Copy.Frame().box
T.eq((copyBox:GetFont()), STANDARD_TEXT_FONT, "the copy box falls back to the game font")
T.check(near(select(2, copyBox:GetFont()), 12.5 * 1.3), "at the text size")

T.done("textsize")

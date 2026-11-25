-- Settings controls grow to fit their text (a player's report with a wide
-- monospace font): buttons as wide as their label, texts as tall as they
-- wrap with what follows placed under them, dropdowns as wide as their
-- longest choice, side-list entries as tall as their wrapped title, and
-- all of it measured again when fonts or sizes change live.
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local Kit, Th = F.Kit, F.Themes
local mono = Th.FONTS.mono
-- The monospace font draws each letter 1.6 times as wide as the others.
T.world.fontWidths[mono] = 1.6

-- The y offset a control was placed at (TOPLEFT, x, y or TOPLEFT, rel, TOPLEFT, x, y).
local function top(w)
    local p = { w:GetPoint(1) }
    return -p[#p]
end

---------------------------------------------------------------------------
-- The kit
---------------------------------------------------------------------------

local win = Kit.Window("FitWindow", "Fit", 500, 400)
local b = Kit.Button(win, "Use the theme's fonts", function() end)
local before = b:GetWidth()
T.check(before >= b.label:GetStringWidth() + 24, "a button holds its label")
-- A wide bold font chosen live: the button grows with its label.
Th.SetChosenFont("bodyBold", mono)
T.eq(b.label:GetFont(), mono, "the label took the new font")
T.check(b:GetWidth() > before, "a wide label widens the button")
T.check(b:GetWidth() >= b.label:GetStringWidth() + 24, "and the button still holds it")
Th.ResetFonts()
T.eq(b:GetWidth(), before, "back to its width with the theme's font")
-- A button with a set width keeps it.
local fixed = Kit.Button(win, "A very long label indeed", function() end, { width = 60 })
Th.SetChosenFont("bodyBold", mono)
T.eq(fixed:GetWidth(), 60, "a set width is kept")
Th.ResetFonts()

-- A dropdown is as wide as its longest choice, up to the page.
local long = "A choice with a great many words in it"
local dd = Kit.Dropdown(win, "Pick", function() return { { value = 1, text = "One" }, { value = 2, text = long } } end,
    function() return 1 end, function() end, 120, 400)
T.check(dd.button:GetWidth() >= #long * 6 + 30, "wide enough for the longest choice")
T.eq(dd:GetWidth(), dd.button:GetWidth(), "the control as wide as its button")
local capped = Kit.Dropdown(win, "Pick", function() return { { value = 1, text = long .. long .. long } } end,
    function() return 1 end, function() end, 120, 300)
T.eq(capped.button:GetWidth(), 300, "but never wider than the page")
local short = Kit.Dropdown(win, "Pick", function() return { { value = 1, text = "A" } } end,
    function() return 1 end, function() end, 200, 400)
T.eq(short.button:GetWidth(), 200, "short choices keep the least width")
-- The button's label is held between its anchors, and GetStringWidth
-- stops at that width: measured on one line, the width stays put on a
-- second measure instead of creeping (or never growing).
local first = dd.button:GetWidth()
dd:Fit()
dd:Fit()
T.eq(dd.button:GetWidth(), first, "measuring again keeps the same width")
-- A long title wraps at the page's width and the control grows down.
local titled = Kit.Dropdown(win, ("A long title for a dropdown "):rep(3), function() return { { value = 1, text = "One" } } end,
    function() return 1 end, function() end, 120, 200)
T.eq(titled.label:GetWidth(), 200, "a long title wraps at the page's width")
T.check(titled.label:GetStringHeight() > 14, "onto several lines")
T.eq(titled:GetHeight(), titled.label:GetStringHeight() + 6 + titled.button:GetHeight(), "the control holds title and button")
-- A plain glyph button stays square, whatever its font.
local close = Kit.Button(win, "x", function() end, { width = 24, plain = true })
T.eq(close:GetHeight(), Kit.px(24), "a close button keeps its height")
-- A button measures again when shown.
local shown = Kit.Button(win, "Go", function() end)
shown.label:SetText("A much longer label")
shown:Hide()
shown:Show()
T.check(shown:GetWidth() >= #"A much longer label" * 6 + 24, "a button re-measures when shown")

-- A slider's long label wraps short of its value; a field's label keeps
-- room for the box.
local sl = Kit.Slider(win, ("Slider label words "):rep(5), function() return 1.25 end, function() end,
    { min = 0.5, max = 2, step = 0.05, format = "%.2f", width = 200 })
sl:Fit(200)
-- (The value is in the numbers font, the wide one here: "2.00" is 4 x 5.5 x 1.6.)
T.eq(sl.label:GetWidth(), 200 - math.ceil(4 * 5.5 * 1.6) - 8, "the label stops short of the widest value")
T.check(sl.label:GetStringHeight() > 14, "and wraps")
T.eq(sl:GetHeight(), sl.label:GetStringHeight() + 26, "the bar goes under it")
local fd = Kit.Field(win, ("Field label words "):rep(5), function() return "" end, function() end, 300)
fd:Fit(300)
T.eq(fd.label:GetWidth(), 300 - 90, "the label leaves the box 80 px")
T.check(fd:GetHeight() > Kit.px(24), "the row grows for the wrapped label")
local fd2 = Kit.Field(win, "Name", function() return "" end, function() end, 300)
fd2:Fit(300)
T.eq(fd2.label:GetWidth(), 4 * 6.25 + 1, "a short label takes only its width")

---------------------------------------------------------------------------
-- Kit.Render: each control under the real height of the one before
---------------------------------------------------------------------------

local page = CreateFrame("Frame", nil, win)
page:SetWidth(324) -- 300 for the controls
local intro = ("Words that wrap. "):rep(10)
local y, controls, layout = Kit.Render(page, {
    { type = "text", text = intro },
    { type = "header", text = "Fonts" },
    { type = "button", label = "Go" },
}, function() return {} end)
local text, head = controls[1], controls[2]
local textH = text:GetStringHeight()
T.check(textH > 14, "the intro wraps onto several lines")
T.eq(top(head), textH + 6 + 10, "the heading starts under the intro's real height")
T.check(type(layout) == "table" and layout.Relayout, "a layout to run again")
-- Laying out twice changes nothing.
local before1 = { top(head), top(controls[3]), controls[3]:GetWidth() }
T.eq(layout.Relayout(), y, "the same height")
T.eq(layout.Relayout(), y, "and again")
T.eq(top(head), before1[1], "the heading stays put")
T.eq(top(controls[3]), before1[2], "the button stays put")
T.eq(controls[3]:GetWidth(), before1[3], "and keeps its width")

-- A longer intro: the heading moves down on a relayout.
text:SetText(intro .. intro)
local h2 = layout.Relayout()
T.eq(top(head), text:GetStringHeight() + 6 + 10, "a longer intro pushes the next control down")
T.check(h2 > y, "and the page grows")

-- The same page in a wider font wraps onto more lines: measured again.
text:SetText(intro)
layout.Relayout()
local narrowTop = top(head)
Th.SetChosenFont("body", mono)
T.eq(text:GetFont(), mono, "the intro took the wide font")
layout.Relayout()
T.check(top(head) > narrowTop, "the wider font's extra lines move the heading down")
T.eq(top(head), text:GetStringHeight() + 6 + 10, "still right under the intro")
Th.ResetFonts()
layout.Relayout()
T.eq(top(head), narrowTop, "and back up with the theme's font")

-- A narrower page wraps more too (a resize).
page:SetWidth(224)
layout.Relayout()
T.eq(text:GetWidth(), 200, "the text follows the page's width")
T.check(top(head) > narrowTop, "and its extra lines move the heading down")
page:SetWidth(324)
layout.Relayout()

-- A wrapping toggle label makes its row taller.
local page2 = CreateFrame("Frame", nil, win)
page2:SetWidth(224)
local _, c2 = Kit.Render(page2, {
    { type = "toggle", label = ("Long switch label "):rep(6), get = function() return true end, set = function() end },
    { type = "toggle", label = "Next", get = function() return true end, set = function() end },
}, function() return {} end)
T.check(c2[1]:GetHeight() > Kit.px(22), "a wrapped toggle label grows its row")
T.eq(top(c2[2]), c2[1]:GetHeight() + 4, "the next switch goes under it")

-- A dropdown and a slider with wrapped labels push what follows down.
local page3 = CreateFrame("Frame", nil, win)
page3:SetWidth(224)
local _, c3 = Kit.Render(page3, {
    { type = "dropdown", label = ("Long dropdown title "):rep(4), choices = { { value = 1, text = "One" } }, get = function() return 1 end, set = function() end },
    { type = "slider", label = ("Long slider label "):rep(4), min = 1, max = 10, get = function() return 1 end, set = function() end },
    { type = "toggle", label = "After", get = function() return true end, set = function() end },
}, function() return {} end)
T.check(c3[1]:GetHeight() > Kit.px(44), "the wrapped dropdown title grows it")
T.eq(top(c3[2]), c3[1]:GetHeight() + 6, "the slider goes under it")
T.check(c3[2]:GetHeight() > Kit.px(40), "the wrapped slider label grows it")
T.eq(top(c3[3]), c3[1]:GetHeight() + 6 + c3[2]:GetHeight() + 6, "the switch goes under both")

---------------------------------------------------------------------------
-- The settings window: the Fonts and text page and the side list
---------------------------------------------------------------------------

C_AddOns.LoadAddOn("Fathom_Options")
F.OpenOptions("text")
local Options = T.world.addons.Fathom_Options.ns.Options
local tp = Options.pages.text
local introW = tp.controls[1]
local function panelTop()
    local p = { tp.controls[3]:GetParent():GetPoint(1) }
    return -p[#p]
end
local resetB
for i, e in ipairs(tp.entries) do
    if e.type == "button" then resetB = tp.controls[i] end
end
T.eq(panelTop(), introW:GetStringHeight() + 6 + 6, "the sections start under the intro")
local introLines = introW:GetStringHeight()
local resetW = resetB:GetWidth()
local contentH = tp.content:GetHeight()
-- Choosing the wide font on this page applies at once: the page is laid
-- out again, the intro's extra lines push the sections down and the
-- button grows to its label.
for _, role in ipairs({ "body", "bodyBold", "head" }) do Th.SetChosenFont(role, mono) end
T.check(introW:GetStringHeight() > introLines, "the intro wraps onto more lines")
T.eq(panelTop(), introW:GetStringHeight() + 6 + 6, "the sections moved under it at once")
T.check(resetB:GetWidth() > resetW, "the button grew with its label")
T.check(resetB:GetWidth() >= resetB.label:GetStringWidth() + 24, "and holds it")
T.check(tp.content:GetHeight() > contentH, "the scroll area grew")

-- The side list: a title that wraps makes its entry taller.
local navB
for _, nb in ipairs(Options.navButtons) do
    if nb:IsShown() and nb.label:GetStringHeight() > 14 then navB = nb end
end
T.check(navB ~= nil, "a page title wraps in the wide font")
T.check(navB:GetHeight() >= navB.label:GetStringHeight() + 12, "its entry grows to hold both lines")
for i = 2, #Options.navButtons do
    local prev, nb = Options.navButtons[i - 1], Options.navButtons[i]
    if nb:IsShown() then T.check(nb.top >= prev.bottom, "entries never overlap") end
end
Th.ResetFonts()
T.eq(panelTop(), introLines + 6 + 6, "back with the theme's fonts")
T.eq(resetB:GetWidth(), resetW, "the button too")

-- A resize lays the open page out again: a narrower page wraps the intro
-- onto more lines and the sections move under it.
local wideTop = panelTop()
UIParent.height = 600
Options.Fit()
T.eq(panelTop(), wideTop, "a new height: the sections stay under the intro")
T.eq(tp.content:GetHeight(), tp.layout.Relayout() + 12, "the scroll area holds the page")
tp.frame:SetWidth(300)
T.check(introW:GetStringHeight() > introLines, "a narrower page wraps the intro onto more lines")
T.eq(panelTop(), introW:GetStringHeight() + 6 + 6, "the sections moved under it")
T.check(panelTop() > wideTop, "further down than before")
Options.Fit()
T.eq(panelTop(), wideTop, "back at the window's width")

-- Only the page showing is laid out; a hidden one is laid out when shown.
local gp = Options.pages.general
F.OpenOptions("general")
local calls = 0
local real = tp.layout.Relayout
tp.layout.Relayout = function(...) calls = calls + 1 return real(...) end
Th.SetChosenFont("body", mono)
T.eq(calls, 0, "a hidden page waits")
F.OpenOptions("text")
T.check(calls > 0, "and is laid out when shown")
T.eq(panelTop(), introW:GetStringHeight() + 6 + 6, "with the new font")
tp.layout.Relayout = real
Th.ResetFonts()
T.check(gp.layout ~= nil, "(the General page has a layout too)")

T.done("options_fit")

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

-- A new window height (a resize) lays the open page out again.
local calls = 0
local real = tp.layout.Relayout
tp.layout.Relayout = function(...) calls = calls + 1 return real(...) end
UIParent.height = 600
Options.Fit()
T.check(calls > 0, "a resize lays the page out again")
tp.layout.Relayout = real

T.done("options_fit")

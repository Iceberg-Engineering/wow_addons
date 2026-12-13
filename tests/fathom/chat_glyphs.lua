-- The chat window's glyph buttons ("...", the close cross, "+") fit their
-- glyph in any font (a player's screenshot with JetBrains Mono: "..." ran
-- past the window's right edge), and fit again when the font changes.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.ChatFrame1 = _G.DEFAULT_CHAT_FRAME
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" } }
_G.ChatFrameMixin = {}
T.addon("Fathom_Chat")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Chat.ns
local Th = F.Themes
local mono = Th.FONTS.mono
T.world.fontWidths[mono] = 1.6 -- a wide monospace font

local f = ns.Windows.Frame(1)
T.check(f and f.settings, "window 1 has its settings button")
local s, close, add = f.settings, f.close, f.add
local function holds(b)
    return b:GetWidth() >= b.label:GetUnboundedStringWidth() + 4
end

-- The theme's font: never under the sizes given, and each glyph fits.
-- (The mock draws every character half its size wide, so "..." is wider
-- here than in a real font.)
T.check(s:GetWidth() >= 22 and close:GetWidth() >= 20 and add:GetWidth() >= 20, "never under the size given")
T.eq(s:GetHeight(), 22, "the height given")
local base = { s:GetWidth(), close:GetWidth(), add:GetWidth() }
-- A glyph narrower than the size keeps the size.
local small = F.Kit.glyphButton(UIParent, "x", 24, function() end)
T.eq(small:GetWidth(), 24, "a narrow glyph keeps its square")
T.check(holds(s), "\"...\" fits in the theme's font")
T.check(holds(close) and holds(add), "the cross and plus too")

-- A wide bold font chosen live: the buttons widen to their glyph.
Th.SetChosenFont("bodyBold", mono)
T.eq(s.label:GetFont(), mono, "the glyph took the wide font")
T.check(s:GetWidth() > base[1], "the settings button widens")
T.check(holds(s), "and holds \"...\"")
T.check(holds(close) and holds(add), "the cross and plus hold theirs")
T.eq(s:GetHeight(), 22, "its height stays")
-- It grows leftwards from the window's right edge, and the close button
-- stays beside it.
local p = { s:GetPoint(1) }
T.eq(p[1], "RIGHT", "still anchored by its right side (grows inwards)")
T.eq(p[2], -2, "two pixels in from the edge")
local cp = { close:GetPoint(1) }
T.eq(cp[2], s, "close stays anchored to the settings button")
T.eq(cp[3], "LEFT", "on its left")
local ap = { add:GetPoint(1) }
T.eq(ap[1], "LEFT", "the add button grows rightwards from the tabs")

-- Back to the theme's font: back to the given sizes.
Th.ResetFonts()
T.eq(s:GetWidth(), base[1], "back to its width")
T.eq(close:GetWidth(), base[2], "close too")
T.eq(add:GetWidth(), base[3], "and plus")

-- Kit.Refont (a font file loaded late) measures them again too.
T.world.fontWidths[Th.Font("bodyBold")] = 3
F.Kit.Refont()
T.check(s:GetWidth() > base[1] and holds(s), "Refont measures again")
T.world.fontWidths[Th.Font("bodyBold")] = nil
F.Kit.Refont()
T.eq(s:GetWidth(), base[1], "and back")

-- A boxed button (Larder's and Chat's -/+) keeps 8 px round its glyph.
local boxed = F.Kit.glyphButton(UIParent, "+++", 10, function() end, true)
T.eq(boxed:GetWidth(), math.ceil(boxed.label:GetUnboundedStringWidth()) + 8, "a boxed glyph gets 8 px of room")
-- A client without GetUnboundedStringWidth: the plain width is used.
local old = F.Kit.glyphButton(UIParent, "x", 10, function() end)
old.label.GetUnboundedStringWidth = false -- (an older client has no such method)
old.label.GetStringWidth = function() return 77 end
old:setLabel("......")
T.eq(old:GetWidth(), 77 + 4, "falls back to GetStringWidth")

-- Restyles run in no fixed order: the button sets its glyph's font itself
-- before measuring, so either order gives the same width.
local realPairs = pairs
local function ordered(buttonsFirst)
    _G.pairs = function(t)
        local keys = {}
        for k in realPairs(t) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            local ka = type(a) == "table" and rawget(a, "kind") == "Button" and 0 or 1
            local kb = type(b) == "table" and rawget(b, "kind") == "Button" and 0 or 1
            if buttonsFirst then return ka < kb end
            return ka > kb
        end)
        local i = 0
        return function()
            i = i + 1
            local k = keys[i]
            if k ~= nil then return k, t[k] end
        end
    end
end
local widths = {}
for n, first in ipairs({ true, false }) do
    ordered(first)
    Th.SetChosenFont("bodyBold", mono)
    _G.pairs = realPairs
    widths[n] = s:GetWidth()
    T.check(holds(s), (first and "buttons" or "labels") .. " restyled first: the glyph fits")
    ordered(first)
    Th.ResetFonts()
    _G.pairs = realPairs
    T.eq(s:GetWidth(), base[1], "and back")
end
T.eq(widths[1], widths[2], "the same width in either order")

-- The tabs stop short of "..." and the close cross, however wide those
-- grow: at the smallest window, with long tab names and a wide font.
local profile = ns.Options.profile()
local w1 = profile.windows[1]
local saved = w1.tabs
w1.tabs = {}
for i = 1, 4 do w1.tabs[i] = ns.Core.NewTab("A long tab name " .. i, { "SAY" }) end
Th.SetChosenFont("bodyBold", mono)
f:SetWidth(220)
ns.Windows.Relayout(1)
local function rightOf(b)
    local p = { b:GetPoint(1) }
    return p[4] + b:GetWidth()
end
local last = f.tabs[#w1.tabs]
local addP = { add:GetPoint(1) }
local addRight = addP[4] + add:GetWidth()
local buttonsLeft = f:GetWidth() - 2 - 2 - s:GetWidth() - (close:IsShown() and close:GetWidth() + 2 or 0)
T.check(rightOf(last) <= addP[4], "the tabs end before +")
T.check(addRight <= buttonsLeft, "and + before the buttons on the right")
T.check(last:GetWidth() < 40 + #"A long tab name 4" * 10, "long tabs were cut")
T.eq(last.label:GetWidth(), last:GetWidth() - 8, "their names cut short inside them")
-- A wider window gives the names their room back.
f:SetWidth(2000)
T.eq(last.label:GetWidth(), last:GetWidth() - 8, "wide enough again: names held to their tabs, not cut")
T.check(last.label:GetUnboundedStringWidth() <= last.label:GetWidth(), "and whole")

-- A long name whose first measurement comes back 0 (the font isn't ready):
-- the name never draws wider than its tab, and the next frame gives the
-- tab its real width.
w1.tabs = { ns.Core.NewTab("Mira Ashvale", { "SAY" }) }
f:SetWidth(440)
T.world.fontWidths[mono] = 0
ns.Windows.Relayout(1)
local tabB = f.tabs[1]
T.eq(tabB:GetWidth(), 40, "unmeasured: the tab is at its minimum")
T.check(tabB.label:GetWidth() > 0 and tabB.label:GetWidth() <= tabB:GetWidth(), "its name is held inside it")
T.eq(tabB.label:GetWidth(), tabB:GetWidth() - 8, "bound to the tab less its margin")
T.world.fontWidths[mono] = 1.6
T.advance(0.1)
T.eq(tabB:GetWidth(), math.ceil(#"Mira Ashvale" * 6 * 1.6) + 18, "next frame: the tab has its full width")
T.eq(tabB.label:GetWidth(), tabB:GetWidth() - 8, "and the name is still held to it")
-- The looks are a bounded series: a name that measures 0 for ever is looked
-- at a few times (at most 5) and then left alone.
local afterCalls = 0
local realAfter = C_Timer.After
C_Timer.After = function(...) afterCalls = afterCalls + 1 return realAfter(...) end
T.world.fontWidths[mono] = 0
ns.Windows.Relayout(1)
T.eq(afterCalls, 1, "an unmeasured name asks for a look")
T.advance(5)
T.eq(afterCalls, 5, "the series stops at its cap of 5 looks")
T.advance(5)
T.eq(afterCalls, 5, "and no timer is scheduled after that")
T.eq(tabB:GetWidth(), 40, "still unmeasured after the series: minimum, name held inside")
-- A layout while a series runs doesn't start a second one.
afterCalls = 0
ns.Windows.Relayout(1)
ns.Windows.Relayout(1)
ns.Windows.Relayout(1)
T.advance(0.05)
ns.Windows.Relayout(1)
T.advance(5)
T.eq(afterCalls, 5, "layouts during a series don't double it")
-- The name measures 0 for the first 3 looks, then right: the tab gets its
-- full width, and nothing more is scheduled.
afterCalls = 0
ns.Windows.Relayout(1)
T.world.fontWidths[mono] = 0
T.advance(0) -- (first look: still 0)
T.advance(0.1) -- (second)
T.advance(0.2) -- (third)
T.world.fontWidths[mono] = 1.6
T.advance(0.3) -- (fourth: measures right)
T.eq(tabB:GetWidth(), math.ceil(#"Mira Ashvale" * 6 * 1.6) + 18, "measured after 3 looks: the tab ends at full width")
local seenCalls = afterCalls
T.advance(5)
T.eq(afterCalls, seenCalls, "and no further look is scheduled")
T.eq(seenCalls, 4, "four looks were made, no more")
-- A window shown again measures its names.
T.world.fontWidths[mono] = 1.6
f:Hide()
T.advance(5)
tabB:SetWidth(40)
f:Show()
T.eq(tabB:GetWidth(), math.ceil(#"Mira Ashvale" * 6 * 1.6) + 18, "a window shown again measures its tabs")
-- A series for one window's entry, and another entry takes the frame (a
-- profile switch) while its names are unmeasured too: the new entry gets
-- its own full series.
T.world.fontWidths[mono] = 0
ns.Windows.Relayout(1)
T.advance(0.05)
local pSw = ns.Core.Sanitize({})
pSw.windows[1].tabs = { ns.Core.NewTab("Kris Dunmore", { "SAY" }) }
ns.Windows.Build(pSw)
T.advance(0.2)
T.world.fontWidths[mono] = 1.6
T.advance(5)
T.eq(f.tabs[1]:GetWidth(), math.ceil(#"Kris Dunmore" * 6 * 1.6) + 18, "a profile switched to mid-series still gets its tab at full width")
ns.Windows.Build(profile)
-- A tab added late in a series gets the whole series, not what is left.
w1.tabs = { ns.Core.NewTab("Mira Ashvale", { "SAY" }) }
T.world.fontWidths[mono] = 0
ns.Windows.Relayout(1)
T.advance(0)
T.advance(0.1)
T.advance(0.2)
T.advance(0.3) -- (the series is on its last look)
w1.tabs[2] = ns.Core.NewTab("Nia Brightwat", { "SAY" })
ns.Windows.Relayout(1)
T.advance(0.6) -- (a leftover last look alone would have ended by now)
T.world.fontWidths[mono] = 1.6
T.advance(5)
T.eq(f.tabs[2]:GetWidth(), math.ceil(#"Nia Brightwat" * 6 * 1.6) + 18, "a tab added late gets the full series")
w1.tabs = { ns.Core.NewTab("Mira Ashvale", { "SAY" }) }
T.world.fontWidths[mono] = 0
ns.Windows.Relayout(1)
T.advance(5)
-- The look is dropped when the window is not the same any more (another
-- profile was switched to) by the time it comes.
afterCalls = 0
ns.Windows.Relayout(1)
T.eq(afterCalls, 1, "asked again for a new layout")
local p2 = ns.Core.Sanitize({})
T.world.fontWidths[mono] = 1.6 -- (the new profile measures fine: no look of its own)
ns.Windows.Build(p2)
local widthSets = 0
local realSetWidth = tabB.SetWidth
tabB.SetWidth = function(...) widthSets = widthSets + 1 return realSetWidth(...) end
T.advance(0.1)
T.eq(widthSets, 0, "after a profile switch the look does nothing to the old tabs")
tabB.SetWidth = nil
ns.Windows.Build(profile)
C_Timer.After = realAfter
T.world.fontWidths[mono] = 1.6

-- The tab's name has its font set again just before it is measured (a text
-- is never measured before its font).
do
    w1.tabs = { ns.Core.NewTab("Mira Ashvale", { "SAY" }) }
    ns.Windows.Relayout(1)
    local label = f.tabs[1].label
    label:SetFont("Fonts\\FRIZQT__.TTF", 7, "") -- (not the theme's font)
    local seen
    local realWidth = label.GetUnboundedStringWidth
    label.GetUnboundedStringWidth = function(self, ...)
        seen = { self:GetFont() }
        return realWidth(self, ...)
    end
    ns.Windows.Relayout(1)
    label.GetUnboundedStringWidth = nil
    T.check(seen and seen[1] ~= "Fonts\\FRIZQT__.TTF" and seen[2] ~= 7, "the font is set before the name is measured")
end

-- A Battle.net whisper tab (its name a |K...|k escape): the unbounded width
-- comes back tiny, GetStringWidth is the real one. The tab gets its full
-- width at once and starts no series of looks.
T.world.fontWidths[mono] = 1.6
local bnetName = "|Kq1|k"
w1.tabs = { ns.Core.NewTab(bnetName, { "SAY" }) }
afterCalls = 0
ns.Windows.Relayout(1)
local tabBn = f.tabs[1]
T.check(tabBn.label:GetUnboundedStringWidth() < #bnetName, "the mock's unbounded width of a |K name is tiny")
local bnReal = #bnetName * 6 * 1.6
T.eq(tabBn:GetWidth(), math.ceil(bnReal) + 18, "a Battle.net whisper tab has its full width at once")
T.eq(afterCalls, 0, "and starts no series of looks")
T.advance(5)
T.eq(tabBn:GetWidth(), math.ceil(bnReal) + 18, "and keeps it")
w1.tabs = saved
Th.ResetFonts()
ns.Windows.Relayout(1)

T.done("chat_glyphs")

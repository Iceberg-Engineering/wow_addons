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

T.done("chat_glyphs")

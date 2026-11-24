-- Fonts and text size for all of Fettle (roadmap 2.23).
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options")
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local Th = F.Themes
local units = T.world.addons.Fettle_Units.ns
local player = units.frames.player
local mono = Th.FONTS.mono

-- Defaults: the theme's fonts, normal size.
T.eq(Th.Font("body"), Th.builtin.raidsage.fonts.body, "body font from the theme")
T.eq(Th.ChosenFont("body"), nil, "nothing chosen")
T.eq(Th.FrameText(), 1, "frame text at 100%")
T.eq(player.name.font[1], Th.builtin.raidsage.fonts.bodyBold, "unit frame name in the theme's bold font")
T.eq(player.name.font[2], 12, "at its normal size")

-- A chosen font is used over every theme's, at once.
local changed = 0
F.bus.On("THEME_CHANGED", function() changed = changed + 1 end)
T.check(Th.SetChosenFont("bodyBold", mono), "a font chosen")
T.eq(changed, 1, "everything restyles")
T.eq(Th.Font("bodyBold"), mono, "used for bold text")
T.eq(player.name.font[1], mono, "unit frame name restyled")
Th.Set("neutral")
T.eq(Th.Font("bodyBold"), mono, "and kept over another theme")
T.eq(Th.Font("body"), Th.builtin.neutral.fonts.body, "unchosen roles follow the theme")
Th.Set("raidsage")
-- Only offered fonts; unknown roles refused.
T.check(not Th.SetChosenFont("bodyBold", "Interface\\AddOns\\Evil\\x.ttf"), "a file Fettle doesn't offer is refused")
T.check(not Th.SetChosenFont("title", mono), "an unknown role is refused")
F.DB.account.fonts.head = "Interface\\AddOns\\Evil\\x.ttf" -- a hand-edited file
T.eq(Th.Font("head"), Th.builtin.raidsage.fonts.head, "an unknown saved file is ignored")
T.eq(Th.ChosenFont("head"), nil, "and not shown as chosen")
F.DB.account.fonts.head = nil
-- "" follows the theme again.
Th.SetChosenFont("bodyBold", "")
T.eq(Th.ChosenFont("bodyBold"), nil, "back to the theme")

-- Frame text size: unit frames and cast bars, not the windows.
Th.SetFrameText(1.25)
T.eq(Th.FrameText(), 1.25, "frame text 125%")
T.eq(player.name.font[2], 15, "name 12 -> 15")
T.eq(player.healthText.font[2], 14, "health text 11 -> 14")
T.eq(units.casts.player.name.font[2], 14, "cast bar text too")
T.eq(Th.WindowScale(), 1, "window size untouched")
Th.SetFrameText(1.4)
T.eq(Th.FrameText(), 1.5, "the nearest offered size")
Th.SetFrameText(1)

-- The settings page.
SlashCmdList.FETTLE("")
local Options = T.world.addons.Fettle_Options.ns.Options
Options.Show("text")
local page = Options.pages.text
T.check(page ~= nil, "Fonts and text page")
local dd
for i, e in ipairs(page.entries) do
    if e.label == "Numbers" then dd = page.controls[i] end
end
T.check(dd ~= nil, "a font dropdown per role")
local byLabel = {}
for i, e in ipairs(page.entries) do if e.label then byLabel[e.label] = e end end
byLabel["Bold text"].set(mono)
T.eq(Th.ChosenFont("bodyBold"), mono, "the page sets the font")
T.eq(byLabel["Bold text"].get(), mono, "and shows it")
T.eq(byLabel["Text"].get(), "", "unchosen shows From the theme")
T.eq(byLabel["Text"].choices()[1].text, "From the theme", "first choice follows the theme")
byLabel["Text on frames (unit frames, cast bars)"].set(0.9)
T.eq(Th.FrameText(), 0.9, "the page sets the frame text size")
byLabel["Use the theme's fonts"].onClick()
T.eq(next(F.DB.account.fonts), nil, "reset clears every chosen font")
local view = Options.HEIGHT - 29 - 8 - 36
T.check(page.content.height <= view, ("page fits (%d of %d px)"):format(page.content.height, view))

-- Account-wide and kept; damaged values repaired.
Th.SetChosenFont("mono", Th.FONTS.body)
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
T.eq(sv.FettleDB.fonts.mono, Th.FONTS.body, "chosen font saved")
T.eq(sv.FettleDB.frameText, 0.9, "frame text size saved")
T.reset()
T.world.sv = sv
sv.FettleDB.fonts = "broken"
sv.FettleDB.frameText = "big"
F = T.loadAddon("Fettle")
T.login()
T.check(type(F.DB.account.fonts) == "table", "damaged fonts repaired")
T.eq(F.Themes.FrameText(), 1, "damaged size back to normal")
T.done("fonts")

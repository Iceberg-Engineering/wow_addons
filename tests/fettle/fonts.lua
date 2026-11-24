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

-- Large text never spills out of small frames: target of target (24 px)
-- and the focus cast bar (16 px).
Th.SetFrameText(1.5)
local tot = units.frames.targettarget
T.check(tot.name.font[2] <= tot:HealthHeight() - 2, ("target-of-target name fits its bar (%d px)"):format(tot.name.font[2]))
T.eq(player.name.font[2], 18, "on a big frame it grows in full")
local fcb = units.casts.focus
T.check(fcb.name.font[2] <= 16 - 4, "focus cast bar text fits its bar")
local cpn = units.casts.player.name
local right
for _, pt in ipairs(cpn.points) do if pt[1] == "RIGHT" then right = pt end end
T.eq(right[4], -60, "cast bar name leaves room for the bigger time text")
Th.SetFrameText(1)
T.eq(player.name.font[2], 12, "back to normal: no rounding of the asked size")

-- The cap only limits growth: at 100% a small frame keeps its normal text
-- size, and a bigger text size never makes text smaller than normal.
do
    local ps = player:Settings()
    local h, ph, sp = ps.height, ps.powerHeight, ps.showPower
    ps.height, ps.powerHeight, ps.showPower = 20, 30, true
    player:Style()
    T.eq(player.name.font[2], 12, "small frame at 100%: name keeps 12")
    Th.SetFrameText(1.5)
    T.eq(player.name.font[2], 12, "small frame at 150%: name no smaller than 12")
    Th.SetFrameText(1)
    ps.height, ps.powerHeight, ps.showPower = h, ph, sp
    player:Style()
    local cs = units.casts.player:Settings()
    local ch = cs.height
    cs.height = 8
    units.casts.player:Style()
    T.eq(units.casts.player.name.font[2], 11, "8 px cast bar at 100%: name keeps 11")
    T.eq(units.casts.player.time.font[2], 10, "8 px cast bar at 100%: time keeps 10")
    cs.height = ch
    units.casts.player:Style()
end

-- In combat a change waits, and then everything changes together.
T.enterCombat()
Th.SetChosenFont("bodyBold", mono)
Th.SetFrameText(1.25)
T.eq(Th.FrameTextSetting(), 1.25, "saved at once")
T.eq(Th.FrameText(), 1, "in use only after combat")
player:Style()
T.eq(player.name.font[1], Th.builtin.raidsage.fonts.bodyBold, "a restyle in combat keeps the font in use")
T.eq(player.name.font[2], 12, "and the size")
T.leaveCombat()
T.eq(player.name.font[1], mono, "after combat: the new font")
T.eq(player.name.font[2], 15, "and size")
Th.ResetFonts()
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
local frameEntry = byLabel["Text on Fettle's frames (unit frames, bars, minimap)"]
T.check(frameEntry ~= nil, "the frame text size names what it affects")
T.check(frameEntry.tip:find("XP and reputation bars", 1, true) and frameEntry.tip:find("minimap", 1, true),
    "its tooltip names the data bars and the minimap")
frameEntry.set(0.9)
T.eq(Th.FrameText(), 0.9, "the page sets the frame text size")
byLabel["Bold text"].set(mono)
byLabel["Use the theme's fonts"].onClick()
T.eq(next(F.DB.account.fonts), nil, "reset clears every chosen font")
T.eq(player.name.font[1], Th.builtin.raidsage.fonts.bodyBold, "and the frames go back to the theme's font")
byLabel["Window size (windows and their text)"].set(1.1)
T.eq(Th.WindowScale(), 1.1, "the page sets the window size")
Th.SetWindowScale(1)
-- Settings windows use the chosen fonts too.
Th.SetChosenFont("head", mono)
local headerFound
local function findHeader(frame)
    for _, child in ipairs(frame.children or {}) do
        if child.font and child.font[1] == mono and child.text == "Fonts" then headerFound = true end
        findHeader(child)
    end
    for _, r in ipairs(frame.regions or {}) do
        if r.font and r.font[1] == mono and r.text == "Fonts" then headerFound = true end
    end
end
findHeader(page.content)
T.check(headerFound, "a settings page heading in the chosen heading font")
Th.ResetFonts()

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
T.eq(rawget(F.DB.account, "frameText"), nil, "the damaged value is cleared")
-- Defaults aren't saved.
F.Themes.SetFrameText(1)
F.Themes.ResetFonts()
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
T.eq(T.world.sv.FettleDB.frameText, nil, "normal size not saved")
T.eq(T.world.sv.FettleDB.fonts, nil, "no chosen fonts: nothing saved")
T.done("fonts")

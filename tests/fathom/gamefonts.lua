-- The game's own text in Fathom's fonts (Fathom/GameFonts.lua): an opt-in
-- switch on the Fonts and text page. The game's shared font objects take
-- the fonts in use (chosen or the theme's), keeping their size and
-- outline; off gives each its own file back. Only FontObject:SetFont is
-- called on them, out of combat.
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

local FRIZ, ARIALN = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF"
local function font(name, file, size, flags)
    local o = T.newObject("Font", name)
    o.font = { file, size, flags }
    _G[name] = o
    return o
end
local normal = font("GameFontNormal", FRIZ, 12, "")
local large = font("GameFontNormalLarge", FRIZ, 16, "")
local chat = font("ChatFontNormal", ARIALN, 14, "")
local quest = font("QuestFont", FRIZ, 13, "")
local tipText = font("GameTooltipText", FRIZ, 12, "")
local numbers = font("NumberFont_Outline_Med", ARIALN, 13, "OUTLINE")
local header = font("GameTooltipHeaderText", FRIZ, 14, "")
-- Not a font object: never touched.
_G.SystemFont_Small = { GetFont = function() return FRIZ, 10, "" end, SetFont = function() error("touched") end }

T.addon("Fathom_Options")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local Th, G = F.Themes, F.GameFonts

-- Off by default: nothing changes.
T.check(not G.IsOn(), "off by default")
T.eq(normal.font[1], FRIZ, "the game's font left alone")
T.eq(chat.font[1], ARIALN, "chat font left alone")

-- On: each object in the font for its role, at its own size and outline.
local mono = Th.FONTS.mono
Th.SetChosenFont("body", mono)
T.eq(normal.font[1], FRIZ, "a chosen font alone doesn't change the game's text")
G.Set(true)
T.check(G.IsOn(), "switched on")
T.eq(normal.font[1], mono, "GameFontNormal in the chosen Text font")
T.eq(normal.font[2], 12, "at its own size")
T.eq(chat.font[1], mono, "chat font object too")
T.eq(chat.font[2], 14, "chat at its own size")
T.eq(quest.font[1], mono, "quest text")
T.eq(tipText.font[1], mono, "tooltip text")
T.eq(large.font[1], Th.Font("head"), "large text in the Headings font")
T.eq(header.font[1], Th.Font("bodyBold"), "tooltip header in the Bold text font")
T.eq(numbers.font[1], Th.Font("mono"), "numbers in the Numbers font")
T.eq(numbers.font[3], "OUTLINE", "keeping their outline")
T.eq(numbers.font[2], 13, "and size")

-- A font change follows (THEME_CHANGED).
Th.SetChosenFont("body", Th.FONTS.bodyBold)
T.eq(normal.font[1], Th.FONTS.bodyBold, "a new Text font reaches the game's text")
-- A size the game changed later is kept.
quest.font[2] = 15
Th.Set("neutral")
T.eq(quest.font[2], 15, "the game's own size change kept")
T.eq(quest.font[1], Th.FONTS.bodyBold, "chosen font kept over another theme")
Th.SetChosenFont("body", "")
T.eq(normal.font[1], Th.builtin.neutral.fonts.body, "following the theme's Text font again")
Th.Set("raidsage")

-- Off: every object gets its own file back, size and outline as they are.
G.Set(false)
T.eq(normal.font[1], FRIZ, "GameFontNormal back to its own file")
T.eq(chat.font[1], ARIALN, "chat back to its own file")
T.eq(numbers.font[1], ARIALN, "numbers back")
T.eq(numbers.font[3], "OUTLINE", "outline kept")
T.eq(quest.font[2], 15, "size as the game left it")
-- Off stays off: a theme change touches nothing.
normal.font[1] = "Fonts\\SomeOtherAddon.ttf"
Th.Set("neutral")
T.eq(normal.font[1], "Fonts\\SomeOtherAddon.ttf", "off: another addon's font left alone")
Th.Set("raidsage")
normal.font[1] = FRIZ

-- In combat: waits for the end of combat.
T.world.combat = true
G.Set(true)
T.eq(normal.font[1], FRIZ, "nothing changes in combat")
T.world.combat = false
T.fire("PLAYER_REGEN_ENABLED")
T.eq(normal.font[1], Th.Font("body"), "changed when combat ends")

-- The originals are captured before the first change only: a second
-- apply never takes Fathom's own font as the original.
Th.SetChosenFont("body", mono)
Th.SetChosenFont("body", "")
G.Set(false)
T.eq(normal.font[1], FRIZ, "the real original given back after several changes")

-- Never a field written on a game font object.
for _, o in ipairs({ normal, large, chat, quest, tipText, numbers, header }) do
    for k in pairs(o) do
        T.check(k == "font" or k == "kind" or k == "name" or k == "textColor" or rawget(T.newObject("Font"), k) ~= nil,
            "only the mock's own fields on " .. o.name .. " (" .. tostring(k) .. ")")
    end
end

-- The switch on the Fonts and text page, after the font choices.
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("text")
local page = Options.pages.text
local switch, at, fontsAt
for i, e in ipairs(page.entries) do
    if e.label == "Use these fonts for the game's text too" then switch, at = e, i end
    if e.label == "Numbers" then fontsAt = i end
end
T.check(switch ~= nil and switch.type == "toggle", "a switch on the Fonts and text page")
T.check(at and fontsAt and at > fontsAt, "under the font choices")
T.check(switch.tip:find("Names over heads", 1, true) ~= nil, "its tooltip says what stays the game's")
T.check(not switch.get(), "shows off")
switch.set(true)
T.check(G.IsOn() and switch.get(), "the switch turns it on")
T.eq(normal.font[1], Th.Font("body"), "and the game's text changes")
switch.set(false)
T.eq(normal.font[1], FRIZ, "and back")

-- Saved account-wide; a damaged value repaired; off on non-Latin clients.
G.Set(true)
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
T.eq(sv.FathomDB.gameFonts, true, "switch saved")
T.reset()
local function fresh()
    normal = font("GameFontNormal", FRIZ, 12, "")
end
fresh()
T.world.sv = sv
F = T.loadAddon("Fathom")
T.login()
T.check(F.GameFonts.IsOn(), "on after a /reload")
T.eq(normal.font[1], F.Themes.Font("body"), "applied at login")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
sv = T.world.sv
sv.FathomDB.gameFonts = "yes"
T.reset()
fresh()
T.world.sv = sv
F = T.loadAddon("Fathom")
T.login()
T.check(not F.GameFonts.IsOn(), "a damaged value reads as off")
T.eq(rawget(F.DB.account, "gameFonts"), nil, "and is cleared")
T.eq(normal.font[1], FRIZ, "nothing changed")

T.reset()
fresh()
T.world.sv = { FathomDB = { gameFonts = true } }
_G.GetLocale = function() return "koKR" end
F = T.loadAddon("Fathom")
T.login()
T.check(not F.GameFonts.Available(), "not offered on a Korean client")
T.check(not F.GameFonts.IsOn(), "and never on there")
T.eq(normal.font[1], FRIZ, "the game's font kept")
T.done("gamefonts")

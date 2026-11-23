-- Tests for the theme system (roadmap 1.7).
local T = dofile("tests/lib/wow.lua")

local changes = {}
local ns = T.loadAddon("Fettle")
ns.bus.On("THEME_CHANGED", function(_, t) changes[#changes + 1] = t.key end)

-- Default theme, every token present in both built-ins.
T.eq(ns.theme.key, "raidsage", "RaidSage by default")
for key, theme in pairs(ns.Themes.builtin) do
    for _, token in ipairs(ns.Themes.TOKENS) do
        T.check(type(theme[token]) == "table" and #theme[token] == 4, key .. " defines " .. token)
    end
    T.check(theme.fonts.body and theme.fonts.head and theme.fonts.mono, key .. " defines fonts")
end
T.eq(rawget(FettleDB.profiles.Default, "theme"), nil, "default theme not stored")

-- Switching theme fires THEME_CHANGED and is stored in the profile.
ns.Themes.Set("neutral")
T.eq(ns.theme.key, "neutral", "switched to Neutral")
T.eq(changes[#changes], "neutral", "THEME_CHANGED fired")
T.eq(ns.DB.ActiveProfile().theme, "neutral", "stored in the active profile")

-- The theme follows the profile.
ns.DB.CreateProfile("Raid")
SlashCmdList.FETTLE("profile Raid")
T.eq(ns.theme.key, "raidsage", "new profile uses the default theme")
SlashCmdList.FETTLE("profile -")
T.eq(ns.theme.key, "neutral", "back to the profile's theme")

-- Resolved themes are copies: changing one doesn't change the built-in.
ns.theme.accent[1] = 0
T.check(ns.Themes.builtin.neutral.accent[1] ~= 0, "built-in theme not changed through ns.theme")
ns.Themes.Apply(true)

-- Custom themes: copy, change, use, delete.
T.eq(ns.Themes.Copy("raidsage", "Mine"), "Mine", "copy made")
T.check(select(2, ns.Themes.Copy("raidsage", "Mine")):find("already exists", 1, true), "duplicate name refused")
T.check(not ns.Themes.Copy("raidsage", "  "), "empty name refused")
T.check(not ns.Themes.Copy("raidsage", "Neutral"), "built-in name refused")
ns.Themes.Set("Mine")
T.eq(ns.theme.key, "Mine", "custom theme in use")
T.eq(ns.theme.accent[1], 1, "custom theme starts as its source")
ns.Themes.SetValue("Mine", "accent", { 0, 1, 0, 1 })
T.eq(ns.theme.accent[2], 1, "changed token applied at once")
T.eq(changes[#changes], "Mine", "THEME_CHANGED on token change")
local list = ns.Themes.List()
T.eq(list[#list].key, "Mine", "custom themes listed after built-ins")
ns.Themes.Delete("Mine")
T.eq(ns.theme.key, "raidsage", "deleting the theme in use falls back to RaidSage")
T.eq(ns.Themes.Resolve("nope").key, "raidsage", "unknown theme name gives RaidSage")

-- Custom themes and the theme choice survive logout.
ns.Themes.Copy("neutral", "Night")
ns.Themes.Set("Night")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
T.reset()
T.world.sv = sv
ns = T.loadAddon("Fettle")
T.eq(ns.theme.key, "Night", "theme choice restored")
T.eq(ns.theme.custom, true, "custom theme restored")

-- /fettle theme.
SlashCmdList.FETTLE("theme Neutral")
T.eq(ns.theme.key, "neutral", "/fettle theme switches, any case")
SlashCmdList.FETTLE("theme nope")
T.check(T.world.printed[#T.world.printed]:find("no theme called nope", 1, true), "unknown theme reported")

-- Fonts fall back to the game font when a file is refused.
local fs = CreateFrame("Frame"):CreateFontString()
fs.SetFont = function(self, file, size) if file:find("Figtree") then return false end self.font = file; self.size = size; return true end
ns.Themes.Set("raidsage")
ns.Themes.SetFont(fs, "body", 14)
T.eq(fs.font, STANDARD_TEXT_FONT, "fallback font used")
T.eq(fs.size, 14, "size kept")

T.done("theme")

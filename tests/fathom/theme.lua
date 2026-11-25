-- Tests for the theme system (roadmap 1.7).
local T = dofile("tests/lib/wow.lua")

local changes = {}
local ns = T.loadAddon("Fathom")
ns.bus.On("THEME_CHANGED", function(_, t) changes[#changes + 1] = t.key end)

-- Default theme, every token present in both built-ins.
T.eq(ns.theme.key, "raidsage", "RaidSage by default")
for key, theme in pairs(ns.Themes.builtin) do
    for _, token in ipairs(ns.Themes.TOKENS) do
        T.check(type(theme[token]) == "table" and #theme[token] == 4, key .. " defines " .. token)
    end
    T.check(theme.fonts.body and theme.fonts.head and theme.fonts.mono, key .. " defines fonts")
end
T.eq(rawget(FathomDB.profiles.Default, "theme"), nil, "default theme not stored")

-- Contrast (WCAG): text tokens at least 4.5:1 and control edges at least
-- 3:1 against the window and both raised surfaces, in every built-in.
local contrast = T.contrast
for key, theme in pairs(ns.Themes.builtin) do
    for _, back in ipairs({ "bg", "surface", "surface2" }) do
        for _, fore in ipairs({ "text", "muted", "dim" }) do
            T.check(contrast(theme[fore], theme[back]) >= 4.5, ("%s %s on %s at least 4.5:1"):format(key, fore, back))
        end
        T.check(contrast(theme.control, theme[back]) >= 3, ("%s control on %s at least 3:1"):format(key, back))
    end
end

-- Heal prediction you can see (R3.7, R3UX-02), in every built-in. The
-- thresholds (DESIGN.md, "Heal prediction you can see"):
--   3:1 (WCAG 1.4.11, non-text contrast) where a shape alone must carry
--     the meaning: each overlay against the empty bar, the 1 px edge (bg)
--     against health and both heal colours, the stripes against the fill
--     they pattern;
--   1.5:1 (R3UX-02's floor) between colours that also have that edge:
--     your and others' heals against every colour a health bar takes from
--     the theme (health, good, warn, bad), against each other, and the heal
--     absorb over each of them. 3:1 there is out of reach for a mid-bright
--     health colour (a heal would have to be near black or past white), so
--     the edge does the work and the colours only need to differ.
-- Overlays are measured as drawn: blended at their alpha over the empty
-- bar (surface), the heal absorb over the health colour under it.
local over = T.over
local function drawn(c, back) return over(c, c[4] or 1, back) end
-- Hue in degrees (nil for a grey: too little colour to have one).
local function hue(c)
    local r, g, b = c[1], c[2], c[3]
    local hi, lo = math.max(r, g, b), math.min(r, g, b)
    if hi - lo < 0.08 then return nil end
    local h
    if hi == r then h = ((g - b) / (hi - lo)) % 6
    elseif hi == g then h = (b - r) / (hi - lo) + 2
    else h = (r - g) / (hi - lo) + 4 end
    return h * 60
end
local function green(c) local h = hue(c) return h ~= nil and h >= 75 and h <= 165 end
local function red(c) local h = hue(c) return h ~= nil and (h <= 20 or h >= 340) end
T.check(green({ 0.37, 0.69, 0.35 }) and red({ 0.55, 0.17, 0.17 }) and not green({ 0.87, 0.98, 1 }), "the hue test tells green and red")
local HEALTHS = { "health", "good", "warn", "bad" }
-- The game's long-standing class colours (RAID_CLASS_COLORS; 12.x fills it
-- from client data, not the UI source, and the mock's are all white).
local CLASS_COLOURS = {
    DEATHKNIGHT = { 0.77, 0.12, 0.23 }, DEMONHUNTER = { 0.64, 0.19, 0.79 }, DRUID = { 1, 0.49, 0.04 },
    EVOKER = { 0.2, 0.58, 0.5 }, HUNTER = { 0.67, 0.83, 0.45 }, MAGE = { 0.25, 0.78, 0.92 },
    MONK = { 0, 1, 0.6 }, PALADIN = { 0.96, 0.55, 0.73 }, PRIEST = { 1, 1, 1 }, ROGUE = { 1, 0.96, 0.41 },
    SHAMAN = { 0, 0.44, 0.87 }, WARLOCK = { 0.53, 0.53, 0.93 }, WARRIOR = { 0.78, 0.61, 0.43 },
}
for key, theme in pairs(ns.Themes.builtin) do
    local surface = theme.surface
    local edge = theme.bg
    local heal, other = drawn(theme.heal, surface), drawn(theme.healOther, surface)
    local absorb = drawn(theme.absorb, surface)
    local function at(ratio, a, b, what)
        T.check(contrast(a, b) >= ratio, ("%s %s at least %s:1 (%.2f)"):format(key, what, ratio, contrast(a, b)))
    end
    for _, token in ipairs({ "heal", "healOther", "absorb" }) do
        at(3, drawn(theme[token], surface), surface, token .. " against the empty bar")
    end
    at(3, edge, theme.health, "edge against health")
    at(3, edge, heal, "edge against your heals")
    at(3, edge, other, "edge against others' heals")
    at(3, edge, absorb, "absorb stripes against the absorb")
    -- Heals and a shield are close in colour (about 1.2:1), so the edge
    -- that ends all heals carries the difference: at least 3:1 against
    -- both sides of it.
    at(3, edge, heal, "heals edge against your heals (heals meeting a shield)")
    at(3, edge, other, "heals edge against others' heals (heals meeting a shield)")
    at(3, edge, absorb, "heals edge against the absorb after it")
    -- Health in a reaction colour, or a class colour (on by default): any
    -- colour at all, so the edge alone carries the difference there.
    for _, h in ipairs(HEALTHS) do at(3, edge, theme[h], "edge against health in " .. h) end
    for class, c in pairs(CLASS_COLOURS) do at(3, edge, c, "edge against " .. class .. " health") end
    at(1.5, heal, other, "your heals against others'")
    for _, h in ipairs(HEALTHS) do
        local health = theme[h]
        at(1.5, heal, health, "heal against " .. h)
        at(1.5, other, health, "healOther against " .. h)
        local healAbsorb = drawn(theme.healAbsorb, health)
        at(1.5, healAbsorb, health, "healAbsorb over " .. h)
        at(3, theme.text, healAbsorb, "heal absorb hatching over the heal absorb on " .. h)
        -- No green on green, no red against green.
        for _, pair in ipairs({ { "heal", heal }, { "healOther", other }, { "absorb", absorb }, { "healAbsorb", healAbsorb } }) do
            local name, c = pair[1], pair[2]
            T.check(not (green(health) and green(c)), ("%s %s and %s not green on green"):format(key, h, name))
            T.check(not ((green(health) and red(c)) or (red(health) and green(c))),
                ("%s %s and %s not a red-green pair"):format(key, h, name))
        end
    end
    -- Dispel colours (ready for 3.4): marks on a frame, 3:1 on every panel.
    for _, kind in ipairs(ns.ColourBlind.DISPEL_ORDER) do
        local c = ns.ColourBlind.DISPEL[kind].colour
        for _, back in ipairs({ "bg", "surface", "surface2" }) do
            at(3, c, theme[back], kind .. " dispel colour on " .. back)
        end
    end
end

-- Switching theme fires THEME_CHANGED and is stored in the profile.
ns.Themes.Set("neutral")
T.eq(ns.theme.key, "neutral", "switched to Neutral")
T.eq(changes[#changes], "neutral", "THEME_CHANGED fired")
T.eq(ns.DB.ActiveProfile().theme, "neutral", "stored in the active profile")

-- The theme follows the profile.
ns.DB.CreateProfile("Raid")
SlashCmdList.FATHOM("profile Raid")
T.eq(ns.theme.key, "raidsage", "new profile uses the default theme")
SlashCmdList.FATHOM("profile -")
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
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
T.reset()
T.world.sv = sv
ns = T.loadAddon("Fathom")
T.eq(ns.theme.key, "Night", "theme choice restored")
T.eq(ns.theme.custom, true, "custom theme restored")

-- /fathom theme.
SlashCmdList.FATHOM("theme Neutral")
T.eq(ns.theme.key, "neutral", "/fathom theme switches, any case")
SlashCmdList.FATHOM("theme nope")
T.check(T.world.printed[#T.world.printed]:find("No theme called nope", 1, true), "unknown theme reported")
local function last() return T.world.printed[#T.world.printed] end
SlashCmdList.FATHOM('theme copy raidsage "Late Night"')
T.check(rawget(ns.DB.account.themes, "Late Night") ~= nil, "/fathom theme copy with a quoted name")
T.check(last():find("Made Late Night from RaidSage", 1, true), "and says so")
SlashCmdList.FATHOM('theme "Late Night"')
T.eq(ns.theme.key, "Late Night", "a quoted name is used")
SlashCmdList.FATHOM("theme copy raidsage")
T.check(last():find("Usage", 1, true), "copy with a word missing prints usage")
SlashCmdList.FATHOM("theme copy raidsage Delete")
T.check(last():find("command word", 1, true), "command words refused as names")
SlashCmdList.FATHOM("theme copy raidsage neutral")
T.check(last():find("already exists", 1, true), "a built-in's name refused, any case")
SlashCmdList.FATHOM("theme copy raidsage a|b")
T.check(ns.Themes.Find("a|b") == nil and last():find("can't have |", 1, true), "| refused")
SlashCmdList.FATHOM("theme copy raidsage List")
T.check(last():find("command word", 1, true), "list is a command word")
SlashCmdList.FATHOM("theme copy raidsage EDIT")
T.check(last():find("command word", 1, true), "edit too")
SlashCmdList.FATHOM("theme list")
T.check(last():find("themes: RaidSage, Neutral, Late Night", 1, true), "theme list names them")
SlashCmdList.FATHOM("theme copy raidsage " .. ("x"):rep(49))
T.check(last():find("too long", 1, true), "long names refused")
SlashCmdList.FATHOM("theme delete neutral")
T.check(last():find("Built-in", 1, true), "built-ins can't be deleted")
SlashCmdList.FATHOM('theme delete "Late Night"')
T.check(rawget(ns.DB.account.themes, "Late Night") == nil, "/fathom theme delete")
T.eq(ns.theme.key, "raidsage", "back to RaidSage")
SlashCmdList.FATHOM("theme help")
T.check(last():find("delete", 1, true), "help lists the subcommands")
-- Reset one value.
ns.Themes.Copy("neutral", "R")
ns.Themes.SetValue("R", "bad", { 1, 0, 0, 1 })
ns.Themes.SetValue("R", "fonts", { head = ns.Themes.FONTS.mono })
ns.Themes.Set("R")
local changedN = 0
ns.bus.On("THEME_CHANGED", function() changedN = changedN + 1 end)
ns.Themes.ResetValue("R", "bad")
T.eq(changedN, 1, "resetting a value of the theme in use applies it")
T.eq(ns.theme.bad[1], ns.Themes.builtin.neutral.bad[1], "on screen too")
ns.Themes.ResetValue("R", "fonts", "head")
T.check(ns.DB.account.themes.R.bad == nil and ns.DB.account.themes.R.fonts == nil, "ResetValue clears what it stored")
ns.Themes.Delete("R")
T.eq(ns.Themes.Get("neutral", "accent"), ns.Themes.builtin.neutral.accent, "Get reads one value")

-- Fonts fall back to the game font when a file is refused.
local fs = CreateFrame("Frame"):CreateFontString()
fs.SetFont = function(self, file, size) if file:find("Figtree") then return false end self.font = file; self.size = size; return true end
ns.Themes.Set("raidsage")
ns.Themes.SetFont(fs, "body", 14)
T.eq(fs.font, STANDARD_TEXT_FONT, "fallback font used")
T.eq(fs.size, 14, "size kept")

-- Review fixes (#19).
T.reset()
ns = T.loadAddon("Fathom")
local fired = 0
ns.bus.On("THEME_CHANGED", function() fired = fired + 1 end)
-- Copy: names in any case, unknown names refused, only differences stored.
T.eq(ns.Themes.Copy("Neutral", "Blue"), "Blue", "copy from a built-in by display name")
T.eq(ns.Themes.Resolve("Blue").accent[3], ns.Themes.builtin.neutral.accent[3], "copy is of the right theme")
T.check(not ns.Themes.Copy("doesnotexist", "Y"), "copy from an unknown theme refused")
T.check(not ns.Themes.Copy("raidsage", "blue"), "custom names collide case-insensitively")
local stored = 0
for _ in pairs(FathomDB.themes.Blue) do stored = stored + 1 end
T.eq(stored, 1, "unchanged copy stores only its base")
-- SetValue: validation, differences only, fonts merged.
T.check(not ns.Themes.SetValue("neutral", "accent", { 1, 0, 0, 1 }), "built-ins can't be changed")
T.check(not ns.Themes.SetValue("Nope", "accent", { 1, 0, 0, 1 }), "unknown themes can't be changed")
T.check(not ns.Themes.SetValue("Blue", "accent", "red"), "wrong kind refused")
T.check(not ns.Themes.SetValue("Blue", "name", "x"), "derived keys refused")
fired = 0
T.check(ns.Themes.SetValue("Blue", "useClassColours", false), "flag set")
T.eq(fired, 0, "no event for a theme not in use")
T.check(ns.Themes.SetValue("Blue", "fonts", { head = "Fonts\\MORPHEUS.ttf" }), "one font set")
local blue = ns.Themes.Resolve("Blue")
T.eq(blue.fonts.head, "Fonts\\MORPHEUS.ttf", "font changed")
T.check(blue.fonts.mono ~= nil, "other fonts kept")
ns.Themes.SetValue("Blue", "accent", ns.Themes.builtin.neutral.accent)
T.check(FathomDB.themes.Blue.accent == nil, "value equal to the base removed")
-- Copy from a custom theme keeps everything it stores.
ns.Themes.Copy("blue", "Blue2")
local blue2 = ns.Themes.Resolve("Blue2")
T.eq(blue2.useClassColours, false, "copy of a custom keeps flags")
T.eq(blue2.fonts.head, "Fonts\\MORPHEUS.ttf", "copy of a custom keeps fonts")
-- Exactly one event per Set; none for a same-theme profile switch.
fired = 0
ns.Themes.Set("neutral")
T.eq(fired, 1, "one THEME_CHANGED per switch")
ns.DB.CreateProfile("Other").theme = "neutral"
SlashCmdList.FATHOM("profile Other")
T.eq(fired, 1, "no event when the new profile has the same theme")
-- In combat the switch waits.
T.enterCombat()
SlashCmdList.FATHOM("theme raidsage")
T.eq(fired, 1, "no THEME_CHANGED in combat")
T.check(T.world.printed[#T.world.printed]:find("after combat", 1, true), "says after combat")
T.leaveCombat()
T.eq(fired, 2, "THEME_CHANGED after combat")
T.eq(ns.theme.key, "raidsage", "theme switched after combat")
-- A forced apply in combat survives a later unforced one.
ns.Themes.Copy("raidsage", "Mine2")
ns.Themes.Set("Mine2")
fired = 0
T.enterCombat()
ns.Themes.SetValue("Mine2", "accent", { 0, 1, 0, 1 })
ns.Themes.Copy("raidsage", "Unrelated")
T.leaveCombat()
T.eq(fired, 1, "edit made in combat applied after combat")
T.eq(ns.theme.accent[2], 1, "edited colour in use")
ns.Themes.Set("raidsage")
-- Delete clears the theme in profiles that aren't active too.
SlashCmdList.FATHOM("profile -")
ns.DB.GetProfile("Other").theme = "Blue2"
ns.Themes.Delete("Blue2")
T.check(rawget(ns.DB.GetProfile("Other"), "theme") == nil, "inactive profile's theme cleared")
-- A profile naming a theme that is created later picks it up.
ns.DB.ActiveProfile().theme = "Later"
ns.Themes.Apply()
T.eq(ns.theme.key, "raidsage", "missing theme gives RaidSage")
ns.Themes.Copy("neutral", "Later")
T.eq(ns.theme.key, "Later", "creating the named theme applies it")
-- A valid font is kept; fonts warm before modules load.
local fs2 = CreateFrame("Frame"):CreateFontString()
ns.Themes.SetFont(fs2, "mono", 11)
T.eq(fs2.font[1], ns.theme.fonts.mono, "valid font kept")
T.check(not pcall(ns.DB.RegisterDefaults, "theme", "profile", {}), "module key theme reserved")
-- Non-Latin clients use the game's font.
T.reset()
_G.GetLocale = function() return "ruRU" end
ns = T.loadAddon("Fathom")
T.eq(ns.theme.fonts.body, STANDARD_TEXT_FONT, "ruRU uses the game font")
do
    local files = {}
    for _, ch in ipairs(ns.Themes.FONT_CHOICES) do files[#files + 1] = ch.value end
    T.eq(table.concat(files, " "), STANDARD_TEXT_FONT .. " Fonts\\ARIALN.TTF Fonts\\MORPHEUS_CYR.TTF Fonts\\SKURRI_CYR.TTF",
        "the game's font and its Cyrillic fonts are offered there, none of Fathom's")
end
ns.DB.account.themes.Morph = { base = "raidsage", fonts = { head = "Fonts\\MORPHEUS.ttf", body = "Fonts\\ARIALN.TTF" } }
T.eq(ns.Themes.Resolve("Morph").fonts.head, STANDARD_TEXT_FONT, "a Latin-only game font saved elsewhere shows as the game's font")
T.eq(ns.Themes.Resolve("Morph").fonts.body, "Fonts\\ARIALN.TTF", "Arial Narrow, which has Cyrillic, is kept")
ns.DB.account.themes.Lat = { base = "raidsage", fonts = { head = "Interface\\AddOns\\Fathom\\media\\fonts\\JetBrainsMono-Regular.ttf" } }
T.eq(ns.Themes.Resolve("Lat").fonts.head, STANDARD_TEXT_FONT, "a bundled font saved elsewhere shows as the game's font")
T.login()
T.reset()
_G.GetLocale = function() return "koKR" end
ns = T.loadAddon("Fathom")
T.eq(#ns.Themes.FONT_CHOICES, 1, "on a Korean client only the game's font is offered")
ns.DB.account.themes.Morph = { base = "raidsage", fonts = { head = "Fonts\\ARIALN.TTF" } }
T.eq(ns.Themes.Resolve("Morph").fonts.head, STANDARD_TEXT_FONT, "and a saved Latin game font shows as the game's font")
T.login()

T.done("theme")

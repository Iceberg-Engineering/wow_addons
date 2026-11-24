-- Fettle core: themes (docs/fettle/DESIGN.md, "Themes").
--
-- A theme is a flat table of colour tokens ({ r, g, b, a }), font files and
-- a few numbers. Two ship: RaidSage (the default, matching the other
-- Iceberg addons) and Neutral. Players copy one into a custom theme and
-- change tokens; the active profile picks the theme by name. Changing it
-- fires THEME_CHANGED and modules restyle their frames.
-- Fonts are under the SIL Open Font License (media/fonts/OFL-*.txt).

local _, ns = ...

local Themes = {}
ns.Themes = Themes

local MEDIA = "Interface\\AddOns\\" .. ns.ADDON .. "\\media\\"
Themes.MEDIA = MEDIA
Themes.WHITE = "Interface\\Buttons\\WHITE8x8"

-- "RRGGBB" (and alpha) to { r, g, b, a }.
local function hex(h, a)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end
Themes.hex = hex

local FONTS = {
    body = MEDIA .. "fonts\\Figtree-Regular.ttf",
    bodyBold = MEDIA .. "fonts\\Figtree-SemiBold.ttf",
    head = MEDIA .. "fonts\\FamiljenGrotesk-SemiBold.ttf",
    mono = MEDIA .. "fonts\\JetBrainsMono-Regular.ttf",
}
-- The bundled fonts cover Latin scripts only. On Cyrillic and CJK clients
-- every theme uses the game's own font, which has those glyphs.
local NON_LATIN = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
if NON_LATIN[GetLocale()] then
    for k in pairs(FONTS) do FONTS[k] = STANDARD_TEXT_FONT end
end
Themes.FONTS = FONTS

-- Token names every theme defines. Modules may rely on all of them.
-- line and line2 are decorative rules; control is the edge of something you
-- can click or type in (at least 3:1 against bg, surface and surface2).
-- text, muted and dim are at least 4.5:1 against those three
-- (tests/fettle/theme.lua checks both).
-- Heal prediction (R3.7): heal is a near-white cyan and healOther a dark
-- teal, off green so they never sit green on green against health, and
-- healAbsorb violet, not red, so no red-green pair forms over a green
-- health bar; tests/fettle/theme.lua checks the contrasts and hues (see
-- DESIGN.md, "Heal prediction you can see").
Themes.TOKENS = {
    "bg", "surface", "surface2", "line", "line2", "control", "tint", "text", "muted", "dim",
    "accent", "accentHi", "onAccent", "warn", "bad", "good", "health", "mana",
    "heal", "healOther", "absorb", "healAbsorb",
}

Themes.builtin = {
    raidsage = {
        name = "RaidSage",
        bg = hex("15100B", 0.92), surface = hex("1D1610"), surface2 = hex("251C14"),
        line = hex("33281C"), line2 = hex("4A3A28"), control = hex("7D6A51"), tint = hex("3A2208"),
        text = hex("F3E9D8"), muted = hex("BFAE94"), dim = hex("9A8C77"),
        accent = hex("FF8000"), accentHi = hex("FF9A33"), onAccent = hex("1A0D00"),
        warn = hex("E8C33D"), bad = hex("F26B63"), good = hex("7BC96F"),
        health = hex("5FAF5A"), mana = hex("3D7DD8"),
        heal = hex("DDFAFF"), healOther = hex("2E7A8F", 0.9), absorb = hex("F0F4FF", 0.9), healAbsorb = hex("6B2D8C", 0.85),
        fonts = FONTS, fontSize = 12, edge = 1, useClassColours = true,
    },
    neutral = {
        name = "Neutral",
        bg = hex("101112", 0.9), surface = hex("17191B"), surface2 = hex("1F2225"),
        line = hex("2A2D31"), line2 = hex("3A3E43"), control = hex("6A7077"), tint = hex("24303A"),
        text = hex("E6E8EA"), muted = hex("A6ABB0"), dim = hex("868C92"),
        accent = hex("4DA3FF"), accentHi = hex("7AB9FF"), onAccent = hex("06121F"),
        warn = hex("E8C33D"), bad = hex("E5534B"), good = hex("57AB5A"),
        health = hex("3FAE4A"), mana = hex("2F6FD0"),
        heal = hex("DDFAFF"), healOther = hex("2E7A8F", 0.9), absorb = hex("F0F4FF", 0.9), healAbsorb = hex("6B2D8C", 0.85),
        fonts = { body = STANDARD_TEXT_FONT, bodyBold = STANDARD_TEXT_FONT, head = STANDARD_TEXT_FONT, mono = FONTS.mono },
        fontSize = 12, edge = 1, useClassColours = true,
    },
}
Themes.order = { "raidsage", "neutral" }

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

local function equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Keys Resolve sets itself; never stored in a custom theme.
local DERIVED = { name = true, key = true, custom = true, base = true }

-- The stored key of a theme name: built-ins in any case, custom themes by
-- exact name, then case-insensitively. nil when there is no such theme.
function Themes.Find(name)
    if type(name) ~= "string" then return nil end
    local lower = name:lower()
    if Themes.builtin[lower] then return lower end
    local themes = ns.DB.account and ns.DB.account.themes
    if not themes then return nil end
    if rawget(themes, name) then return name end
    for key in pairs(themes) do
        if type(key) == "string" and key:lower() == lower then return key end
    end
end

-- Is v a colour, { r, g, b[, a] } with each part 0 to 1?
local function isColour(c)
    if type(c) ~= "table" then return false end
    for i = 1, 4 do
        local x = c[i]
        if i <= 3 and type(x) ~= "number" then return false end
        if x ~= nil and (type(x) ~= "number" or x ~= x or x < 0 or x > 1) then return false end
    end
    return true
end
Themes.IsColour = isColour

-- Can a custom theme over `base` store v under key? Colour tokens must be
-- colours, numbers (text size, edge) 1 to 32, switches booleans, the fonts
-- a table of the base's font roles (each one checked by Resolve). Keys the
-- base doesn't have, and the keys Resolve sets itself, never are.
function Themes.ValidValue(base, key, v)
    if DERIVED[key] then return false end
    local want = base[key]
    if want == nil then return false end
    if key == "fonts" then return type(v) == "table" end
    if type(want) == "table" then return isColour(v) end
    if type(want) == "number" then
        return type(v) == "number" and v == v and v >= 1 and v <= 32
    end
    return type(v) == type(want)
end

-- A font file a custom theme stores for a role: a string, for a role the
-- base has.
local function validFont(base, which, file)
    return base.fonts[which] ~= nil and type(file) == "string" and #file > 0
end

-- Drop stored theme values that don't fit their base (DB.Repair, at
-- login): a bad colour or font would stop windows and Edit Mode's
-- overlays drawing. Adds what it removed to fixed.
function Themes.Repair(themes, fixed)
    for name, custom in pairs(themes) do
        if type(custom) == "table" then
            local b = rawget(custom, "base")
            if b ~= nil and not Themes.builtin[b] then
                custom.base = nil
                fixed[#fixed + 1] = "themes." .. tostring(name) .. ".base"
            end
            local base = Themes.builtin[custom.base] or Themes.builtin.raidsage
            for k, v in pairs(custom) do
                if k ~= "base" and not Themes.ValidValue(base, k, v) then
                    custom[k] = nil
                    fixed[#fixed + 1] = "themes." .. tostring(name) .. "." .. tostring(k)
                elseif k == "fonts" then
                    for which, file in pairs(v) do
                        if not validFont(base, which, file) then
                            v[which] = nil
                            fixed[#fixed + 1] = "themes." .. tostring(name) .. ".fonts." .. tostring(which)
                        end
                    end
                end
            end
        end
    end
end

-- The full theme table for a name: a built-in, or a custom theme laid over
-- its base. Unknown names give RaidSage. Always a fresh copy. Stored values
-- that don't fit the base (Themes.ValidValue) are passed over.
function Themes.Resolve(name)
    local builtin = Themes.builtin[name]
    if builtin then
        local t = copy(builtin)
        t.key = name
        return t
    end
    local custom = ns.DB.account and rawget(ns.DB.account.themes, name)
    if type(custom) == "table" then
        local base = Themes.builtin[custom.base] or Themes.builtin.raidsage
        local t = copy(base)
        for k, v in pairs(custom) do
            if Themes.ValidValue(base, k, v) then
                if k == "fonts" then
                    for which, file in pairs(v) do
                        if validFont(base, which, file) then
                            -- A bundled font saved on a Latin client is the
                            -- game's font here when this client needs it.
                            if NON_LATIN[GetLocale()] and file:sub(1, #MEDIA) == MEDIA then
                                file = STANDARD_TEXT_FONT
                            end
                            t.fonts[which] = file
                        end
                    end
                else
                    t[k] = copy(v)
                end
            end
        end
        t.name, t.key, t.custom = name, name, true
        return t
    end
    local t = copy(Themes.builtin.raidsage)
    t.key = "raidsage"
    return t
end

-- Built-ins first, then custom themes alphabetically.
function Themes.List()
    local out = {}
    for _, key in ipairs(Themes.order) do out[#out + 1] = { key = key, name = Themes.builtin[key].name } end
    local custom = {}
    for name in pairs(ns.DB.account.themes) do custom[#custom + 1] = name end
    table.sort(custom)
    for _, name in ipairs(custom) do out[#out + 1] = { key = name, name = name, custom = true } end
    return out
end

-- Make ns.theme match the active profile. A change (or force) fires
-- THEME_CHANGED, out of combat: restyling may touch secure frames.
local pendingForce = false -- builds up while calls wait for combat to end
function Themes.Apply(force)
    pendingForce = pendingForce or force or false
    ns.combat.Run(function()
        local forced = pendingForce
        pendingForce = false
        local key = Themes.Find(ns.DB.ActiveProfile().theme) or "raidsage"
        if not forced and ns.theme and ns.theme.key == key then return end
        ns.theme = Themes.Snapshot(Themes.Resolve(key))
        ns.bus.Fire("THEME_CHANGED", ns.theme)
    end, "theme")
end

-- Use a theme in the active profile. Returns false for unknown names.
function Themes.Set(name)
    local key = Themes.Find(name)
    if not key then return false end
    ns.DB.ActiveProfile().theme = key
    Themes.Apply(true)
    return true
end

-- Copy a theme (built-in or custom) into a new custom theme, which stores
-- only what differs from its base. Returns the new name, or nil and a
-- reason.
Themes.MAX_NAME = 48
-- Words /fettle theme uses itself, so a theme can't be called that.
local RESERVED = { help = true, list = true, copy = true, delete = true, edit = true }

-- The naming rules for a custom theme (the theme editor, /fettle theme
-- copy and imported themes): returns the name trimmed, or nil and a
-- reason. Whether the name is taken is checked apart.
function Themes.CheckName(newName)
    newName = type(newName) == "string" and strtrim(newName) or ""
    if newName == "" then return nil, "a theme needs a name" end
    if #newName > Themes.MAX_NAME then return nil, "that name is too long" end
    if RESERVED[newName:lower()] then return nil, "pick another name (" .. newName .. " is a command word)" end
    if newName:find("|", 1, true) then return nil, "a name can't have | in it" end
    return newName
end

function Themes.Copy(from, newName)
    local why
    newName, why = Themes.CheckName(newName)
    if not newName then return nil, why end
    -- Find matches built-ins in any case (their keys are their names).
    if Themes.Find(newName) then return nil, "a theme called " .. newName .. " already exists" end
    local source = Themes.Find(from)
    if not source then return nil, "no theme called " .. tostring(from) end
    local custom
    if Themes.builtin[source] then
        custom = { base = source }
    else
        custom = copy(rawget(ns.DB.account.themes, source))
    end
    ns.DB.account.themes[newName] = custom
    Themes.Apply() -- a profile may already name it
    return newName
end

-- Change one value of a custom theme. Colours are { r, g, b, a }; fonts
-- merge key by key; a value equal to the base's is removed. Returns false
-- for unknown or built-in themes and values of the wrong kind.
function Themes.SetValue(name, key, value, later)
    local custom = rawget(ns.DB.account.themes, name)
    if not custom or DERIVED[key] then return false end
    local base = Themes.builtin[custom.base] or Themes.builtin.raidsage
    local want = base[key]
    if want == nil or type(value) ~= type(want) then return false end
    if key == "fonts" then
        for which, file in pairs(value) do
            if base.fonts[which] == nil or type(file) ~= "string" then return false end
        end
        local fonts = custom.fonts or {}
        for which, file in pairs(value) do
            fonts[which] = file ~= base.fonts[which] and file or nil
        end
        custom.fonts = next(fonts) and fonts or nil
    elseif type(want) == "table" then
        if #value < 3 then return false end
        for i = 1, 4 do
            if value[i] ~= nil and type(value[i]) ~= "number" then return false end
        end
        local colour = { value[1], value[2], value[3], value[4] or 1 }
        custom[key] = not equal(colour, want) and colour or nil
    else
        if value == want then custom[key] = nil else custom[key] = value end
    end
    if not later and ns.theme and ns.theme.key == name then Themes.Apply(true) end
    return true
end

-- Changes made while dragging in the colour picker: stored at once,
-- applied to the screen at most every 0.1 s.
local applySoon
function Themes.SetValueLive(name, key, value)
    if not Themes.SetValue(name, key, value, true) then return false end
    if ns.theme and ns.theme.key == name and not applySoon then
        applySoon = true
        C_Timer.After(0.1, function()
            applySoon = false
            Themes.Apply(true)
        end)
    end
    return true
end

-- One value of a theme, without copying the whole theme. Read-only: it
-- may be the stored table itself.
function Themes.Get(name, key)
    local custom = rawget(ns.DB.account.themes, name)
    if type(custom) == "table" then
        local v = custom[key]
        if v ~= nil then return v end
        local base = Themes.builtin[custom.base] or Themes.builtin.raidsage
        return base[key]
    end
    local builtin = Themes.builtin[name] or Themes.builtin.raidsage
    return builtin[key]
end

-- Put one value of a custom theme back to its base's (a font role when
-- which is given).
function Themes.ResetValue(name, key, which)
    local custom = rawget(ns.DB.account.themes, name)
    if not custom or DERIVED[key] then return false end
    if key == "fonts" then
        if custom.fonts and which then custom.fonts[which] = nil end
        if not which or (custom.fonts and next(custom.fonts) == nil) then custom.fonts = nil end
    else
        custom[key] = nil
    end
    if ns.theme and ns.theme.key == name then Themes.Apply(true) end
    return true
end

-- Font files offered in the theme editor.
-- On clients where every bundled font is the game's (non-Latin), only
-- that one is offered.
Themes.FONT_CHOICES = {}
do
    local seen = {}
    for _, ch in ipairs({
        { value = STANDARD_TEXT_FONT, text = "The game's font" },
        { value = FONTS.body, text = "Figtree" },
        { value = FONTS.bodyBold, text = "Figtree SemiBold" },
        { value = FONTS.head, text = "Familjen Grotesk" },
        { value = FONTS.mono, text = "JetBrains Mono" },
    }) do
        if not seen[ch.value] then
            seen[ch.value] = true
            Themes.FONT_CHOICES[#Themes.FONT_CHOICES + 1] = ch
        end
    end
end

function Themes.Delete(name)
    if not rawget(ns.DB.account.themes, name) then return false end
    ns.DB.account.themes[name] = nil
    for _, profile in pairs(ns.DB.account.profiles) do
        if type(profile) == "table" and rawget(profile, "theme") == name then profile.theme = nil end
    end
    Themes.Apply()
    return true
end

-- Set a font string's font from the theme, falling back to the game's font
-- when the file is refused (missing or not loaded yet).
function Themes.SetFont(fs, which, size, flags)
    local t = ns.theme or Themes.builtin.raidsage
    local file = Themes.Font(which)
    size = size or t.fontSize
    if not fs:SetFont(file, size, flags or "") then
        fs:SetFont(STANDARD_TEXT_FONT, size, flags or "")
    end
end

local warmed
local function warmFonts()
    if warmed then return end
    warmed = true
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(1, 1)
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100)
    f:SetAlpha(0)
    for _, file in pairs(FONTS) do
        local fs = f:CreateFontString(nil, "OVERLAY")
        if not fs:SetFont(file, 12, "") then fs:SetFont(STANDARD_TEXT_FONT, 12, "") end
        fs:SetPoint("TOPLEFT")
        fs:SetText(ns.NAME .. " 0123")
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(1, function() self:Hide() end)
    end)
end

-- Before modules load, so their first font strings get the theme fonts.
local previous = ns.OnDBReady
function ns.OnDBReady()
    if previous then previous() end
    warmFonts()
    -- Set at once, even in combat (a /reload in combat): nothing has
    -- styled anything yet, so there is nothing to restyle.
    ns.theme = Themes.Snapshot(Themes.Resolve(Themes.Find(ns.DB.ActiveProfile().theme) or "raidsage"))
    ns.bus.Fire("THEME_CHANGED", ns.theme)
end

ns.bus.On("PROFILE_CHANGED", function() Themes.Apply() end)

-- The widget kit (Kit.lua, the one kit for the settings window and every
-- module) draws with the active theme and restyles every widget it made on
-- THEME_CHANGED, before any module's own handler runs.
ns.bus.On("THEME_CHANGED", function() if ns.Kit then ns.Kit.Restyle() end end)
-- Window size (UX-08), account-wide: it's about your eyes and screen, not
-- your spec. It scales whole windows (text, controls and spacing
-- together), so every layout keeps its proportions. The text size in
-- windows (below, roadmap 2.20) grows the text alone.
-- (The settings window takes its height from the screen and the window
-- size, so it fits at 125% too: Fettle_Options/Options.lua, WindowHeight.)
Themes.WINDOW_SCALES = { 0.8, 0.9, 1, 1.1, 1.25 }
local function nearest(list, v)
    if type(v) ~= "number" or v ~= v then return 1 end
    local best = list[1]
    for _, x in ipairs(list) do
        if math.abs(x - v) < math.abs(best - v) then best = x end
    end
    return best
end
Themes.Nearest = nearest

-- The window size in use.
function Themes.WindowScale()
    local a = ns.DB.account
    return nearest(Themes.WINDOW_SCALES, a and a.windowScale)
end

-- Set it (the nearest offered size is used). Fires SIZES_CHANGED, which
-- resizes open windows at once.
function Themes.SetWindowScale(v)
    ns.DB.account.windowScale = nearest(Themes.WINDOW_SCALES, v)
    ns.bus.Fire("SIZES_CHANGED", Themes.WindowScale())
end

-- Text size in windows (roadmap 2.20), apart from the window size and
-- account-wide like it: the kit grows every font and the heights that hold
-- text (Kit.px), and settings pages lay out around them. Layouts are
-- worked out when a window is built, so the size in use is the one at
-- login; a change shows after a /reload.
Themes.WINDOW_TEXT_SCALES = { 0.9, 1, 1.1, 1.2, 1.3 }
local textInUse
function Themes.WindowTextSetting()
    local a = ns.DB.account
    return nearest(Themes.WINDOW_TEXT_SCALES, a and a.windowText)
end
function Themes.WindowText()
    return textInUse or 1
end
-- Returns true when the new size waits for a /reload.
function Themes.SetWindowText(v)
    ns.DB.account.windowText = nearest(Themes.WINDOW_TEXT_SCALES, v)
    return Themes.WindowTextSetting() ~= Themes.WindowText()
end
local beforeText = ns.OnDBReady
function ns.OnDBReady()
    textInUse = Themes.WindowTextSetting()
    if beforeText then beforeText() end
end

function Themes.WireKit(Kit)
    Kit.theme = function() return ns.theme or Themes.builtin.raidsage end
    Kit.setFont = Themes.SetFont
    Kit.windowScale = Themes.WindowScale
    Kit.textScale = Themes.WindowText
end

ns.bus.On("SIZES_CHANGED", function() if ns.Kit then ns.Kit.Resize() end end)

-- Fonts and text size for all of Fettle (roadmap 2.23), account-wide like
-- the window size. A font chosen here is used over every theme's; one left
-- unset follows the theme. Only the files Fettle offers are taken.
Themes.FONT_ROLES = { "body", "bodyBold", "head", "mono" }
local ROLE = { body = true, bodyBold = true, head = true, mono = true }
local function offered(file)
    for _, ch in ipairs(Themes.FONT_CHOICES) do
        if ch.value == file then return true end
    end
end

-- The account's chosen fonts (offered files only), by role.
local function chosenNow()
    local out = {}
    local chosen = ns.DB.account and rawget(ns.DB.account, "fonts")
    if type(chosen) ~= "table" then return out end
    for which in pairs(ROLE) do
        local file = chosen[which]
        if type(file) == "string" and offered(file) then out[which] = file end
    end
    return out
end

-- The font file in use for a role. What is in use changes only when the
-- theme is applied (out of combat), so every frame changes together: a
-- choice made in combat waits, like a theme change.
function Themes.Font(which)
    which = ROLE[which] and which or "body"
    local t = ns.theme or Themes.builtin.raidsage
    local chosen = t.chosenFonts or chosenNow()
    return chosen[which] or t.fonts[which] or t.fonts.body
end

-- The font chosen for a role (saved, even if not applied yet), or nil when
-- it follows the theme.
function Themes.ChosenFont(which)
    return ROLE[which] and chosenNow()[which] or nil
end

function Themes.AnyChosenFont()
    return next(chosenNow()) ~= nil
end

-- Choose a font for a role (nil or "" follows the theme again). Every
-- window and frame restyles (after combat).
function Themes.SetChosenFont(which, file)
    if not ROLE[which] then return false end
    if file == "" then file = nil end
    if file ~= nil and not offered(file) then return false end
    ns.DB.account.fonts[which] = file
    Themes.Apply(true)
    return true
end

function Themes.ResetFonts()
    wipe(ns.DB.account.fonts)
    Themes.Apply(true)
end

-- Text on Fettle's frames in the world (unit frames, cast bars, action
-- buttons, data bars, the minimap), apart from the window size: these frames are laid out around
-- their text, so they need no reflow.
Themes.FRAME_TEXT_SCALES = { 0.8, 0.9, 1, 1.1, 1.25, 1.5 }
-- The saved size (what the settings page shows).
function Themes.FrameTextSetting()
    local a = ns.DB.account
    return nearest(Themes.FRAME_TEXT_SCALES, a and a.frameText)
end
-- The size in use (changes when the theme is applied, as fonts do).
function Themes.FrameText()
    local t = ns.theme
    return t and t.frameText or Themes.FrameTextSetting()
end

function Themes.SetFrameText(v)
    ns.DB.account.frameText = nearest(Themes.FRAME_TEXT_SCALES, v)
    Themes.Apply(true)
end

-- What is in use, taken with the theme when it is applied.
function Themes.Snapshot(t)
    t.chosenFonts = chosenNow()
    t.frameText = Themes.FrameTextSetting()
    return t
end

-- /fettle scale <percent>
local function pct(x) return math.floor(x * 100 + 0.5) end
ns.AddCommand("scale", "/fettle scale [percent]", "say or set the size of Fettle's windows", function(arg)
    local n = tonumber((arg or ""):match("^(%d+)%%?$"))
    if not n and strtrim(arg or "") ~= "" then return ns.Usage("scale") end
    if not n then
        local words = {}
        for _, x in ipairs(Themes.WINDOW_SCALES) do words[#words + 1] = pct(x) .. "%" end
        ns.Print(("Window size: %d%%. Choose %s."):format(pct(Themes.WindowScale()), table.concat(words, ", ")))
        return
    end
    Themes.SetWindowScale(n / 100)
    ns.Print(("Window size set to %d%%."):format(pct(Themes.WindowScale())))
end)

-- /fettle theme [name]: list themes, or use one in the active profile.
-- /fettle theme copy <from> <name>, delete <name>, help. Names with spaces
-- go in quotes.
local function themeName(key)
    return Themes.builtin[key] and Themes.builtin[key].name or key
end

local THEME_HELP = {
    "/fettle theme - say which theme is used and list them",
    "/fettle theme <name> - use a theme in the active profile",
    "/fettle theme copy <from> <name> - make your own theme from one (change it in /fettle, Themes); put names with spaces in quotes",
    "/fettle theme delete <name> - delete one of your own themes",
}

ns.AddCommand("theme", "/fettle theme [name or help]", "say which theme is used, or use another (help lists more)", function(arg)
    arg = arg or ""
    local w = ns.SplitWords and ns.SplitWords(arg) or {}
    local sub = w[1] and w[1]:lower()
    if arg == "" or sub == "list" then
        local names = {}
        for _, t in ipairs(Themes.List()) do names[#names + 1] = t.name end
        ns.Print("Theme: " .. ns.theme.name .. " (themes: " .. table.concat(names, ", ") .. ").")
        return
    elseif sub == "help" then
        for _, line in ipairs(THEME_HELP) do ns.Print(line) end
        return
    elseif sub == "copy" then
        if #w ~= 3 then return ns.Print("Usage: /fettle theme copy <from> <name>.") end
        local name, why = Themes.Copy(w[2], w[3])
        if not name then return ns.Print(why .. ".") end
        return ns.Print(("Made %s from %s. Change it in /fettle, Themes, or use it now: /fettle theme %s"):format(
            name, themeName(Themes.Find(w[2])), name:find(" ") and ('"' .. name .. '"') or name))
    elseif sub == "delete" then
        if #w ~= 2 then return ns.Print("Usage: /fettle theme delete <name>.") end
        local key = Themes.Find(w[2])
        if key and Themes.builtin[key] then return ns.Print("built-in themes can't be deleted.") end
        if not key or not Themes.Delete(key) then return ns.Print("no theme called " .. w[2] .. ".") end
        return ns.Print("deleted " .. key .. ".")
    end
    -- A name (quoted, or several words as typed).
    local name = (#w == 1 and w[1]) or strtrim(arg)
    if not Themes.Set(name) then
        ns.Print("no theme called " .. name .. ". /fettle theme help lists what you can do.")
        return
    end
    ns.Print("Theme set to " .. themeName(Themes.Find(name)) .. (InCombatLockdown() and " (after combat)." or "."))
end)

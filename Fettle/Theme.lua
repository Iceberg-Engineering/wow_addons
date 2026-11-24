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
Themes.TOKENS = {
    "bg", "surface", "surface2", "line", "line2", "control", "tint", "text", "muted", "dim",
    "accent", "accentHi", "onAccent", "warn", "bad", "good", "health", "mana",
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

-- The full theme table for a name: a built-in, or a custom theme laid over
-- its base. Unknown names give RaidSage. Always a fresh copy.
function Themes.Resolve(name)
    local builtin = Themes.builtin[name]
    if builtin then
        local t = copy(builtin)
        t.key = name
        return t
    end
    local custom = ns.DB.account and rawget(ns.DB.account.themes, name)
    if type(custom) == "table" then
        local t = copy(Themes.builtin[custom.base] or Themes.builtin.raidsage)
        for k, v in pairs(custom) do
            if not DERIVED[k] then
                if k == "fonts" and type(v) == "table" then
                    for which, file in pairs(v) do t.fonts[which] = file end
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
        ns.theme = Themes.Resolve(key)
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
function Themes.Copy(from, newName)
    newName = type(newName) == "string" and strtrim(newName) or ""
    if newName == "" then return nil, "a theme needs a name" end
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
function Themes.SetValue(name, key, value)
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
    if ns.theme and ns.theme.key == name then Themes.Apply(true) end
    return true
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
    local file = t.fonts[which or "body"] or t.fonts.body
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
    ns.theme = Themes.Resolve(Themes.Find(ns.DB.ActiveProfile().theme) or "raidsage")
    ns.bus.Fire("THEME_CHANGED", ns.theme)
end

ns.bus.On("PROFILE_CHANGED", function() Themes.Apply() end)

-- The widget kit (Kit.lua, the one kit for the settings window and every
-- module) draws with the active theme and restyles every widget it made on
-- THEME_CHANGED, before any module's own handler runs.
ns.bus.On("THEME_CHANGED", function() if ns.Kit then ns.Kit.Restyle() end end)
-- Text size and window size (UX-08), account-wide: they're about your
-- eyes and screen, not your spec. Choices are kept to sizes the windows are
-- laid out for.
Themes.TEXT_SIZES = { 0.9, 1, 1.1, 1.2, 1.3 }
-- (At 125% the settings window still fits a 768-high screen.)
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

-- The text size and window scale in use.
function Themes.Sizes()
    local a = ns.DB.account
    if not a then return 1, 1 end
    return nearest(Themes.TEXT_SIZES, a.textSize), nearest(Themes.WINDOW_SCALES, a.windowScale)
end

-- Set either (nil keeps it); the nearest allowed size is used. Fires
-- SIZES_CHANGED, which resizes open windows at once.
function Themes.SetSizes(text, window)
    local a = ns.DB.account
    if text ~= nil then a.textSize = nearest(Themes.TEXT_SIZES, text) end
    if window ~= nil then a.windowScale = nearest(Themes.WINDOW_SCALES, window) end
    ns.bus.Fire("SIZES_CHANGED", Themes.Sizes())
end

function Themes.WireKit(Kit)
    Kit.theme = function() return ns.theme or Themes.builtin.raidsage end
    Kit.setFont = function(fs, which, size, flags)
        local text = Themes.Sizes()
        Themes.SetFont(fs, which, math.floor((size or 12) * text + 0.5), flags)
    end
    Kit.windowScale = function() return select(2, Themes.Sizes()) end
end

ns.bus.On("SIZES_CHANGED", function() if ns.Kit then ns.Kit.Resize() end end)

-- /fettle textsize <percent>, /fettle scale <percent>
local function sizeCommand(which, list, arg)
    local n = tonumber((arg or ""):match("^(%d+)%%?$"))
    local words = {}
    for _, x in ipairs(list) do words[#words + 1] = math.floor(x * 100 + 0.5) .. "%" end
    if not n then
        local text, window = Themes.Sizes()
        local now = which == "text" and text or window
        ns.Print(("%s size: %d%%. Choose %s."):format(which == "text" and "Text" or "Window",
            math.floor(now * 100 + 0.5), table.concat(words, ", ")))
        return
    end
    if which == "text" then Themes.SetSizes(n / 100, nil) else Themes.SetSizes(nil, n / 100) end
    local text, window = Themes.Sizes()
    ns.Print(("%s size set to %d%%."):format(which == "text" and "Text" or "Window",
        math.floor((which == "text" and text or window) * 100 + 0.5)))
end
ns.commands = ns.commands or {}
ns.commands.textsize = function(arg) sizeCommand("text", Themes.TEXT_SIZES, arg) end
ns.commands.scale = function(arg) sizeCommand("window", Themes.WINDOW_SCALES, arg) end

-- /fettle theme [name]: list themes, or use one in the active profile.
ns.commands = ns.commands or {}
ns.commands.theme = function(name)
    if name == "" then
        local names = {}
        for _, t in ipairs(Themes.List()) do names[#names + 1] = t.key end
        ns.Print("theme: " .. ns.theme.name .. " (themes: " .. table.concat(names, ", ") .. ")")
        return
    end
    if not Themes.Set(name) then
        ns.Print("no theme called " .. name .. ".")
        return
    end
    local key = Themes.Find(name)
    ns.Print("theme: " .. (Themes.builtin[key] and Themes.builtin[key].name or key)
        .. (InCombatLockdown() and " (after combat)" or ""))
end

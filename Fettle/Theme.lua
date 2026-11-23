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

-- Token names every theme defines. Modules may rely on all of them.
Themes.TOKENS = {
    "bg", "surface", "surface2", "line", "line2", "tint", "text", "muted", "dim",
    "accent", "accentHi", "onAccent", "warn", "bad", "good", "health", "mana",
}

Themes.builtin = {
    raidsage = {
        name = "RaidSage",
        bg = hex("15100B", 0.92), surface = hex("1D1610"), surface2 = hex("251C14"),
        line = hex("33281C"), line2 = hex("4A3A28"), tint = hex("3A2208"),
        text = hex("F3E9D8"), muted = hex("BFAE94"), dim = hex("8C7F6B"),
        accent = hex("FF8000"), accentHi = hex("FF9A33"), onAccent = hex("1A0D00"),
        warn = hex("E8C33D"), bad = hex("F26B63"), good = hex("7BC96F"),
        health = hex("5FAF5A"), mana = hex("3D7DD8"),
        fonts = FONTS, fontSize = 12, edge = 1, useClassColours = true,
    },
    neutral = {
        name = "Neutral",
        bg = hex("101112", 0.9), surface = hex("17191B"), surface2 = hex("1F2225"),
        line = hex("2A2D31"), line2 = hex("3A3E43"), tint = hex("24303A"),
        text = hex("E6E8EA"), muted = hex("A6ABB0"), dim = hex("7A8086"),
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

-- The full theme table for a name: a built-in, or a custom theme laid over
-- its base. Unknown names give RaidSage.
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
            if k ~= "base" then t[k] = copy(v) end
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

-- Make ns.theme match the active profile; fire THEME_CHANGED if it changed
-- (or force).
function Themes.Apply(force)
    local name = ns.DB.ActiveProfile().theme
    local before = ns.theme
    ns.theme = Themes.Resolve(name)
    if force or not before or before.key ~= ns.theme.key then
        ns.bus.Fire("THEME_CHANGED", ns.theme)
    end
end

function Themes.Set(name)
    ns.DB.ActiveProfile().theme = name
    Themes.Apply(true)
end

-- Copy a theme (built-in or custom) into a new custom theme. Returns the
-- new name, or nil and a reason.
function Themes.Copy(from, newName)
    newName = newName and strtrim(newName) or ""
    if newName == "" then return nil, "a theme needs a name" end
    if Themes.builtin[newName:lower()] or rawget(ns.DB.account.themes, newName) then
        return nil, "a theme called " .. newName .. " already exists"
    end
    local source = Themes.Resolve(from)
    local custom = { base = Themes.builtin[from] and from or (rawget(ns.DB.account.themes, from) or {}).base or "raidsage" }
    for _, token in ipairs(Themes.TOKENS) do custom[token] = copy(source[token]) end
    custom.fontSize, custom.edge = source.fontSize, source.edge
    ns.DB.account.themes[newName] = custom
    return newName
end

-- Change one value of a custom theme and re-apply when it is in use.
function Themes.SetValue(name, key, value)
    local custom = rawget(ns.DB.account.themes, name)
    if not custom then return false end
    custom[key] = copy(value)
    if ns.theme and ns.theme.key == name then Themes.Apply(true) end
    return true
end

function Themes.Delete(name)
    if not rawget(ns.DB.account.themes, name) then return false end
    ns.DB.account.themes[name] = nil
    for _, profile in pairs(ns.DB.account.profiles) do
        if type(profile) == "table" and rawget(profile, "theme") == name then profile.theme = "raidsage" end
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

local previous = ns.OnDBReady
function ns.OnDBReady()
    if previous then previous() end
    Themes.Apply(true)
end

ns.bus.On("PROFILE_CHANGED", function() Themes.Apply() end)

-- Load each font file once, out of sight, so the first window that uses
-- them shows the right font.
ns.On("PLAYER_LOGIN", function()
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
end)

-- /fettle theme [name]: list themes, or use one in the active profile.
ns.commands = ns.commands or {}
ns.commands.theme = function(name)
    if name == "" then
        local names = {}
        for _, t in ipairs(Themes.List()) do names[#names + 1] = t.key end
        ns.Print("theme: " .. ns.theme.name .. " (themes: " .. table.concat(names, ", ") .. ")")
        return
    end
    local key = Themes.builtin[name:lower()] and name:lower() or name
    if not Themes.builtin[key] and not rawget(ns.DB.account.themes, key) then
        ns.Print("no theme called " .. name .. ".")
        return
    end
    Themes.Set(key)
    ns.Print("theme: " .. ns.theme.name)
end

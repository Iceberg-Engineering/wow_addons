-- Fathom core: themes (docs/fathom/DESIGN.md, "Themes").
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

-- The game's own fonts, which every client ships (Blizzard_Fonts_Shared
-- names each of them in its font families, for every alphabet). Friz
-- Quadrata, Morpheus and Skurri have Latin letters only; the Russian
-- client has Cyrillic versions, and Arial Narrow has both. Korean and
-- Chinese clients get none of these: the game's font is theirs.
local GAME_FONTS = {
    { value = "Fonts\\FRIZQT__.TTF", text = "Friz Quadrata" },
    { value = "Fonts\\ARIALN.TTF", text = "Arial Narrow" },
    { value = "Fonts\\MORPHEUS.ttf", text = "Morpheus" },
    { value = "Fonts\\skurri.ttf", text = "Skurri" },
}
if GetLocale() == "ruRU" then
    GAME_FONTS = {
        { value = "Fonts\\ARIALN.TTF", text = "Arial Narrow" },
        { value = "Fonts\\MORPHEUS_CYR.TTF", text = "Morpheus" },
        { value = "Fonts\\SKURRI_CYR.TTF", text = "Skurri" },
    }
elseif NON_LATIN[GetLocale()] then
    GAME_FONTS = {}
end

-- A font file as a key: the client ignores case and takes / for \.
local function fontKey(file)
    return (file:gsub("/", "\\"):lower())
end
-- Latin-only files (Fathom's own and the game's Latin fonts): saved on a
-- Latin client, they show as the game's font on a non-Latin one.
local LATIN_ONLY_GAME = {
    [fontKey("Fonts\\FRIZQT__.TTF")] = true, [fontKey("Fonts\\ARIALN.TTF")] = true,
    [fontKey("Fonts\\MORPHEUS.ttf")] = true, [fontKey("Fonts\\skurri.ttf")] = true,
}
local function latinOnly(file)
    return file:sub(1, #MEDIA) == MEDIA or LATIN_ONLY_GAME[fontKey(file)] == true
end

-- The game's font on each client language (STANDARD_TEXT_FONT, set in
-- Blizzard_Fonts_Shared's Fonts.xml): a theme or choice saved with one of
-- these on another client keeps "the game's font" here, unless this client
-- offers that file as a font of its own.
local GAME_FONT_ALIAS = {
    [fontKey("Fonts\\FRIZQT__.TTF")] = true,      -- Latin clients
    [fontKey("Fonts\\FRIZQT___CYR.TTF")] = true,  -- ruRU
    [fontKey("Fonts\\2002.TTF")] = true,          -- koKR
    [fontKey("Fonts\\ARKai_T.ttf")] = true,       -- zhCN
    [fontKey("Fonts\\blei00d.TTF")] = true,       -- zhTW
}

-- Font files offered in the font menus (Themes.FONT_CHOICES, kept as the
-- same table; Themes.FontChoices() brings it up to date first): the game's
-- font, Fathom's bundled fonts, the game's other fonts, then fonts other
-- addons share through LibSharedMedia-3.0 (by name). Each file once.
-- offeredFile maps a file's key to the file. When another addon shares a
-- font, the list is only marked out of date (dirty) and built again when
-- next read, or on the next frame: a pack of hundreds of fonts is one
-- rebuild, not one per font.
Themes.FONT_CHOICES = {}
local offeredFile = {}
local dirty = true
local buildChoices -- below
local function current()
    if dirty then buildChoices() end
end
-- The offered file for a saved one (nil when it isn't offered now).
local function offered(file)
    if type(file) ~= "string" then return nil end
    current()
    local key = fontKey(file)
    return offeredFile[key] or (GAME_FONT_ALIAS[key] and STANDARD_TEXT_FONT) or nil
end
Themes.Offered = offered
function Themes.FontChoices()
    current()
    return Themes.FONT_CHOICES
end

-- Token names every theme defines. Modules may rely on all of them.
-- line and line2 are decorative rules; control is the edge of something you
-- can click or type in (at least 3:1 against bg, surface and surface2).
-- text, muted and dim are at least 4.5:1 against those three
-- (tests/fathom/theme.lua checks both).
-- Heal prediction (R3.7): heal is a near-white cyan and healOther a dark
-- teal, off green so they never sit green on green against health, and
-- healAbsorb violet, not red, so no red-green pair forms over a green
-- health bar; tests/fathom/theme.lua checks the contrasts and hues (see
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
                            -- A Latin-only font saved on a Latin client is
                            -- the game's font here when this client needs it.
                            if NON_LATIN[GetLocale()] and not offered(file) and latinOnly(file) then
                                file = STANDARD_TEXT_FONT
                            end
                            -- A file not offered now (a shared font whose
                            -- addon is off) leaves the base's; it stays
                            -- saved, and comes back with that addon.
                            t.fonts[which] = offered(file) or t.fonts[which]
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
-- Words /fathom theme uses itself, so a theme can't be called that.
local RESERVED = { help = true, list = true, copy = true, delete = true, edit = true }

-- The naming rules for a custom theme (the theme editor, /fathom theme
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

-- Fonts other addons share through LibSharedMedia-3.0, when one of them
-- has loaded it. Optional: Fathom carries no copy of the library.
local function sharedMedia()
    local stub = _G.LibStub
    if stub == nil then return nil end
    local ok, lib = pcall(stub, "LibSharedMedia-3.0", true)
    return ok and type(lib) == "table" and lib or nil
end

-- Fill Themes.FONT_CHOICES (see offered, above). Each choice names its
-- file as its font too, so a menu can show it in itself. The game's font
-- comes first, so on non-Latin clients, where every bundled font is the
-- game's, that one entry stands for them.
function buildChoices()
    dirty = false
    local list = Themes.FONT_CHOICES
    wipe(list)
    wipe(offeredFile)
    local function add(file, text, shared)
        if type(file) ~= "string" or file == "" or type(text) ~= "string" then return end
        local key = fontKey(file)
        if offeredFile[key] then return end
        offeredFile[key] = file
        list[#list + 1] = { value = file, text = text, font = file, shared = shared or nil }
    end
    add(STANDARD_TEXT_FONT, "The game's font")
    add(FONTS.body, "Figtree")
    add(FONTS.bodyBold, "Figtree SemiBold")
    add(FONTS.head, "Familjen Grotesk")
    add(FONTS.mono, "JetBrains Mono")
    for _, ch in ipairs(GAME_FONTS) do add(ch.value, ch.text) end
    local media = sharedMedia()
    if not (media and type(media.List) == "function" and type(media.Fetch) == "function") then return end
    local ok, names = pcall(media.List, media, "font")
    if not ok or type(names) ~= "table" then return end
    local shared = {}
    for _, name in ipairs(names) do
        local got, file = pcall(media.Fetch, media, "font", name, true)
        if got and type(name) == "string" and type(file) == "string" then
            shared[#shared + 1] = { name = name, file = file, lower = name:lower() }
        end
    end
    table.sort(shared, function(a, b)
        if a.lower ~= b.lower then return a.lower < b.lower end
        return a.name < b.name
    end)
    -- (| starts an escape in game text: shown as itself.)
    for _, s in ipairs(shared) do add(s.file, (s.name:gsub("|", "||")), true) end
end
buildChoices()

-- The font file in use for each role, from a theme as applied.
local function inUse(t)
    local out = {}
    for _, which in ipairs({ "body", "bodyBold", "head", "mono" }) do
        out[which] = fontKey((t.chosenFonts and t.chosenFonts[which]) or t.fonts[which] or t.fonts.body)
    end
    return out
end

-- Offer the fonts shared now. A saved font that is offered only now (its
-- addon shared it after Fathom loaded), or no longer, is put in use: the
-- theme is applied again (after combat).
function Themes.RefreshFonts()
    buildChoices()
    if not (ns.theme and ns.DB.account) then return end
    local now = inUse(Themes.Snapshot(Themes.Resolve(ns.theme.key)))
    local was = inUse(ns.theme)
    for which, key in pairs(now) do
        if was[which] ~= key then return Themes.Apply(true) end
    end
end

-- Listen to the library once it is there: at load when an addon before
-- this one carried it, else when the addon carrying it loads. Fathom's
-- own fonts are shared too (on Latin clients, where they are its own),
-- named "<addon>: <font>".
local hooked
local function hookSharedMedia()
    if hooked then return end
    local media = sharedMedia()
    if not (media and type(media.RegisterCallback) == "function") then return end
    hooked = true
    if not NON_LATIN[GetLocale()] and type(media.Register) == "function" then
        for _, f in ipairs({ { "body", "Figtree" }, { "bodyBold", "Figtree SemiBold" },
            { "head", "Familjen Grotesk" }, { "mono", "JetBrains Mono" } }) do
            pcall(media.Register, media, "font", ns.NAME .. ": " .. f[2], FONTS[f[1]], media.LOCALE_BIT_western)
        end
    end
    local pending
    pcall(media.RegisterCallback, Themes, "LibSharedMedia_Registered", function(_, mediatype)
        if mediatype ~= "font" then return end
        dirty = true
        if pending then return end
        pending = true
        C_Timer.After(0, function()
            pending = false
            Themes.RefreshFonts()
        end)
    end)
    Themes.RefreshFonts()
end
hookSharedMedia()
ns.On("ADDON_LOADED", function() if not hooked then hookSharedMedia() end end)

function Themes.Delete(name)
    if not rawget(ns.DB.account.themes, name) then return false end
    ns.DB.account.themes[name] = nil
    for _, profile in pairs(ns.DB.account.profiles) do
        if type(profile) == "table" and rawget(profile, "theme") == name then profile.theme = nil end
    end
    Themes.Apply()
    return true
end

-- Set a font string's font from the theme, with the account's outline. A
-- refused file (missing, or not loaded yet) falls back to the theme's own
-- font for the role, then to the game's font.
function Themes.SetFont(fs, which, size, flags)
    local t = ns.theme or Themes.builtin.raidsage
    local file = Themes.Font(which)
    size = size or t.fontSize
    flags = fs.kitOnAccent and Themes.OnAccentFlags() or Themes.OutlineFlags(flags)
    if fs:SetFont(file, size, flags) then return end
    local own = t.fonts and (t.fonts[which] or t.fonts.body)
    if own and own ~= file and fs:SetFont(own, size, flags) then return end
    fs:SetFont(STANDARD_TEXT_FONT, size, flags)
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
-- size, so it fits at 125% too: Fathom_Options/Options.lua, WindowHeight.)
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

-- Fonts and text size for all of Fathom (roadmap 2.23), account-wide like
-- the window size. A font chosen here is used over every theme's; one left
-- unset follows the theme. Only the files Fathom offers are taken; a saved
-- file not offered this session (a shared font whose addon is off) is
-- kept but not used, so the role follows the theme until it is back.
Themes.FONT_ROLES = { "body", "bodyBold", "head", "mono" }
local ROLE = { body = true, bodyBold = true, head = true, mono = true }

-- The account's chosen fonts (offered files only), by role.
local function chosenNow()
    local out = {}
    local chosen = ns.DB.account and rawget(ns.DB.account, "fonts")
    if type(chosen) ~= "table" then return out end
    for which in pairs(ROLE) do
        local file = chosen[which]
        out[which] = offered(file)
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
    if file ~= nil then
        file = offered(file)
        if not file then return false end
    end
    ns.DB.account.fonts[which] = file
    Themes.Apply(true)
    return true
end

function Themes.ResetFonts()
    wipe(ns.DB.account.fonts)
    Themes.Apply(true)
end

-- Text on Fathom's frames in the world (unit frames, cast bars, action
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

-- An outline on all of Fathom's text (account-wide, like the fonts), given
-- by Themes.SetFont (Themes.OutlineFlags). "none" is the look without the
-- setting.
Themes.OUTLINES = {
    { value = "none", text = "None", flags = "" },
    { value = "outline", text = "Outline", flags = "OUTLINE" },
    { value = "thick", text = "Thick outline", flags = "THICKOUTLINE" },
    { value = "mono", text = "Monochrome", flags = "MONOCHROME" },
}
local OUTLINE_FLAGS = {}
for _, o in ipairs(Themes.OUTLINES) do OUTLINE_FLAGS[o.value] = o.flags end
-- The saved outline (what the settings page shows); anything unknown is
-- "none".
function Themes.OutlineSetting()
    local v = ns.DB.account and rawget(ns.DB.account, "outline")
    return OUTLINE_FLAGS[v] and v or "none"
end
-- The outline in use (changes when the theme is applied, as fonts do).
function Themes.Outline()
    local t = ns.theme
    return t and t.outline or Themes.OutlineSetting()
end
-- The flags for text that asks for these (nil or "" for none), with the
-- outline in use: text asking for none takes its flags; under "thick",
-- text asking for OUTLINE gets THICKOUTLINE; under "mono", MONOCHROME is
-- added to what the text asked for, as "OUTLINE, MONOCHROME" (flags
-- separated by commas).
-- None and Outline leave text with flags of its own as it asked.
function Themes.OutlineFlags(flags)
    local outline = Themes.Outline()
    if flags == nil or flags == "" then return OUTLINE_FLAGS[outline] or "" end
    if outline ~= "thick" and outline ~= "mono" then return flags end
    local parts, mono = {}, false
    for part in flags:gmatch("[^,]+") do
        part = strtrim(part):upper()
        if part == "MONOCHROME" then mono = true end
        if outline == "thick" and part == "OUTLINE" then part = "THICKOUTLINE" end
        if part ~= "" then parts[#parts + 1] = part end
    end
    if outline == "mono" and not mono then parts[#parts + 1] = "MONOCHROME" end
    return table.concat(parts, ", ")
end

-- The flags for dark text on an accent fill (a primary button, a selected
-- chip or tab; the kit marks such text with fs.kitOnAccent, Kit.OnAccent):
-- no outline, whatever the setting, as a black outline buries dark letters
-- on orange. Monochrome is no outline and stays.
function Themes.OnAccentFlags()
    return Themes.Outline() == "mono" and "MONOCHROME" or ""
end

function Themes.SetOutline(v)
    if not OUTLINE_FLAGS[v] then return false end
    ns.DB.account.outline = v
    Themes.Apply(true)
    return true
end

-- What is in use, taken with the theme when it is applied.
function Themes.Snapshot(t)
    t.chosenFonts = chosenNow()
    t.frameText = Themes.FrameTextSetting()
    t.outline = Themes.OutlineSetting()
    return t
end

-- /fathom scale <percent>
local function pct(x) return math.floor(x * 100 + 0.5) end
ns.AddCommand("scale", "/fathom scale [percent]", "say or set the size of {name}'s windows", function(arg)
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

-- /fathom theme [name]: list themes, or use one in the active profile.
-- /fathom theme copy <from> <name>, delete <name>, help. Names with spaces
-- go in quotes.
local function themeName(key)
    return Themes.builtin[key] and Themes.builtin[key].name or key
end

local THEME_HELP = {
    "/fathom theme - say which theme is used and list them",
    "/fathom theme <name> - use a theme in the active profile",
    "/fathom theme copy <from> <name> - make your own theme from one (change it in /fathom, Themes); put names with spaces in quotes",
    "/fathom theme delete <name> - delete one of your own themes",
}

ns.AddCommand("theme", "/fathom theme [name or help]", "say which theme is used, or use another (help lists more)", function(arg)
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
        if #w ~= 3 then return ns.Print("Usage: /fathom theme copy <from> <name>.") end
        local name, why = Themes.Copy(w[2], w[3])
        if not name then return ns.Print(why .. ".") end
        return ns.Print(("Made %s from %s. Change it in /fathom, Themes, or use it now: /fathom theme %s"):format(
            name, themeName(Themes.Find(w[2])), name:find(" ") and ('"' .. name .. '"') or name))
    elseif sub == "delete" then
        if #w ~= 2 then return ns.Print("Usage: /fathom theme delete <name>.") end
        local key = Themes.Find(w[2])
        if key and Themes.builtin[key] then return ns.Print("built-in themes can't be deleted.") end
        if not key or not Themes.Delete(key) then return ns.Print("no theme called " .. w[2] .. ".") end
        return ns.Print("deleted " .. key .. ".")
    end
    -- A name (quoted, or several words as typed).
    local name = (#w == 1 and w[1]) or strtrim(arg)
    if not Themes.Set(name) then
        ns.Print("no theme called " .. name .. ". /fathom theme help lists what you can do.")
        return
    end
    ns.Print("Theme set to " .. themeName(Themes.Find(name)) .. (InCombatLockdown() and " (after combat)." or "."))
end)

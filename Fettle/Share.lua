-- Fettle core: profile import and export strings (roadmap 2.11;
-- docs/fettle/DESIGN.md, "Import/export").
--
-- A string is "!FTL1!" and then the payload as CBOR, deflated and in
-- base64 (C_EncodingUtil). The payload carries the profile's own values
-- (never defaults), the custom theme it uses if any, and optionally the
-- positions of the active Edit Mode layout.
--
-- Importing never trusts the string: it is capped in size before anything
-- else, every step runs in pcall, and only known shapes are kept: module
-- settings are checked against the module's defaults when it is loaded
-- (and otherwise kept only as plain data), theme colours must be colours
-- and fonts one of the offered files, positions anchor points and numbers.
-- Nothing is written until Import is called with what Decode returned.

local _, ns = ...

local Share = {}
ns.Share = Share

Share.PREFIX = "!FTL1!"
-- Real strings are a few KB at most; the caps are well above that and
-- low enough that a hostile string can't make much work.
Share.MAX_INPUT = 16 * 1024     -- the string as pasted
Share.MAX_DATA = 64 * 1024      -- after decompressing
Share.MAX_NODES = 5000          -- values in one payload
local MAX_DEPTH = 8
local MAX_STRING = 512

local E = function() return C_EncodingUtil end

local function deflate()
    return Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate
end

-- Can this client make and read strings at all?
function Share.Available()
    local enc = E()
    return enc and enc.SerializeCBOR and enc.DeserializeCBOR and enc.CompressString and enc.DecompressString
        and enc.EncodeBase64 and enc.DecodeBase64 and true or false
end

-- A plain copy of stored values: no metatables, so no defaults.
local function rawCopy(v, depth)
    if type(v) ~= "table" then return v end
    if (depth or 0) > MAX_DEPTH then return nil end
    local out = {}
    for k, x in next, v do out[k] = rawCopy(x, (depth or 0) + 1) end
    return out
end

---------------------------------------------------------------------------
-- Export
---------------------------------------------------------------------------

-- opts.layout: also carry the active Edit Mode layout's positions.
-- Returns the string, or nil and a reason.
function Share.Export(name, opts)
    opts = opts or {}
    if not Share.Available() then return nil, "this game version can't make export strings" end
    local profile = ns.DB.GetProfile(name)
    if not profile then return nil, "no profile called " .. tostring(name) end
    local data = { v = 1, kind = "profile", name = name, profile = rawCopy(profile) }
    local themeKey = rawget(profile, "theme")
    local custom = type(themeKey) == "string" and rawget(ns.DB.account.themes, themeKey)
    if type(custom) == "table" then data.theme = rawCopy(custom) end
    if opts.layout and ns.EditMode then
        local key = ns.EditMode.ActiveLayoutKey()
        local layout = key and rawget(ns.DB.account.layouts, key)
        if type(layout) == "table" and next(layout) then data.layout = rawCopy(layout) end
        -- The layout preset the frames with no saved place sit by (wizard).
        local preset = ns.EditMode.Preset()
        if preset ~= "DPS" then data.preset = preset end
    end
    local enc = E()
    local ok, out = pcall(function()
        local cbor = enc.SerializeCBOR(data)
        local packed = enc.CompressString(cbor, deflate()) -- default level
        return Share.PREFIX .. enc.EncodeBase64(packed)
    end)
    if not ok or type(out) ~= "string" then return nil, "the profile couldn't be packed" end
    return out
end

---------------------------------------------------------------------------
-- Checking an imported payload
---------------------------------------------------------------------------

-- Plain data only (strings, numbers, booleans, tables of them), within
-- limits. Returns a clean copy or nil.
local function plain(v, budget, depth)
    local t = type(v)
    if t == "number" then return (v == v and v > -1e9 and v < 1e9) and v or nil end -- no NaN, inf or absurd sizes
    if t == "boolean" then return v end
    if t == "string" then return #v <= MAX_STRING and v or nil end
    if t ~= "table" or depth > MAX_DEPTH then return nil end
    local out = {}
    for k, x in pairs(v) do
        budget.n = budget.n - 1
        if budget.n < 0 then return nil end
        if (type(k) == "string" and #k <= 64) or (type(k) == "number" and k == math.floor(k) and k >= 1 and k <= 1000) then
            out[k] = plain(x, budget, depth + 1)
        end
    end
    return out
end

local function isList(d)
    return type(d) == "table" and rawget(d, 1) ~= nil
end

-- Keep the keys of v that the defaults know, with the defaults' types.
local function againstDefaults(v, defaults, budget, depth)
    if type(v) ~= "table" or depth > MAX_DEPTH then return nil end
    local out = {}
    for k, x in pairs(v) do
        budget.n = budget.n - 1
        if budget.n < 0 then return nil end
        -- Explicit lookups: a default of false is still a default.
        local d
        if type(k) == "string" then
            d = rawget(defaults, k)
            if d == nil then d = rawget(defaults, "*") end
            if d == nil then d = rawget(defaults, "?") end
        end
        if d ~= nil then
            if type(d) == "table" and type(x) == "table" then
                if isList(d) or next(d) == nil then
                    out[k] = plain(x, budget, depth + 1) -- a list (or open table) is one value
                else
                    out[k] = againstDefaults(x, d, budget, depth + 1)
                end
            elseif type(d) == type(x) then
                out[k] = plain(x, budget, depth + 1)
            end
        end
    end
    return out
end

local function cleanProfile(p, budget)
    if type(p) ~= "table" then return nil end
    local out, modules = {}, {}
    local known = ns.DB.ACCOUNT.profiles["?"]
    -- Only modules Fettle knows that keep their settings in the profile.
    local profileModules = {}
    for _, m in ipairs(ns.Modules.list) do
        if m.scope == "profile" then profileModules[m.key] = true end
    end
    for k, v in pairs(p) do
        if k == "theme" then
            if type(v) == "string" and v:match("^[^|]+$") and #v <= 48 and v ~= "?" and v ~= "*" and strtrim(v) == v then
                out.theme = v
            end
        elseif profileModules[k] and type(v) == "table" then
            local defaults = rawget(known, k)
            local clean = type(defaults) == "table" and next(defaults) ~= nil
                and againstDefaults(v, defaults, budget, 1) or plain(v, budget, 1)
            if clean then
                out[k] = clean
                modules[#modules + 1] = k
            end
        end
    end
    table.sort(modules)
    return out, modules
end

local function isColour(c)
    if type(c) ~= "table" then return false end
    for i = 1, 4 do
        local x = c[i]
        if i <= 3 and type(x) ~= "number" then return false end
        if x ~= nil and (type(x) ~= "number" or x ~= x or x < 0 or x > 1) then return false end
    end
    return true
end

local function cleanTheme(t)
    if type(t) ~= "table" then return nil end
    local Themes = ns.Themes
    local out = { base = Themes.builtin[t.base] and t.base or "raidsage" }
    for _, token in ipairs(Themes.TOKENS) do
        if isColour(t[token]) then
            local c = t[token]
            out[token] = { c[1], c[2], c[3], c[4] or 1 }
        end
    end
    if type(t.fonts) == "table" then
        local allowed = {}
        for _, ch in ipairs(Themes.FONT_CHOICES or {}) do allowed[ch.value] = true end
        local fonts = {}
        for which in pairs(Themes.FONTS) do
            if allowed[t.fonts[which]] then fonts[which] = t.fonts[which] end
        end
        if next(fonts) then out.fonts = fonts end
    end
    for _, key in ipairs({ "fontSize", "edge" }) do
        if type(t[key]) == "number" and t[key] >= 1 and t[key] <= 32 then out[key] = t[key] end
    end
    if type(t.useClassColours) == "boolean" then out.useClassColours = t.useClassColours end
    return out
end

local POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}
local function cleanLayout(l)
    if type(l) ~= "table" then return nil end
    local out, n = {}, 0
    for k, p in pairs(l) do
        if type(k) == "string" and #k <= 64 and type(p) == "table" and POINTS[p[1]]
            and type(p[2]) == "number" and type(p[3]) == "number"
            and math.abs(p[2]) <= 5000 and math.abs(p[3]) <= 5000 then
            local scale = type(p[4]) == "number" and ns.EditMode.ClampScale(p[4]) or 1
            out[k] = { p[1], p[2], p[3], scale }
            n = n + 1
            if n > 500 then break end
        end
    end
    return next(out) and out or nil
end

-- Read a pasted string. Returns { name, profile, modules, theme, themeName,
-- layout } (all checked) or nil and a reason. Writes nothing.
function Share.Decode(text)
    if type(text) ~= "string" then return nil, "paste a Fettle string" end
    if #text > Share.MAX_INPUT then return nil, "that string is too long" end
    text = text:gsub("%s+", "")
    if text:sub(1, #Share.PREFIX) ~= Share.PREFIX then return nil, "that isn't a Fettle profile string" end
    if not Share.Available() then return nil, "this game version can't read import strings" end
    local enc = E()
    local ok, data = pcall(function()
        local packed = enc.DecodeBase64(text:sub(#Share.PREFIX + 1))
        if type(packed) ~= "string" then return nil end
        local cbor = enc.DecompressString(packed, deflate())
        if type(cbor) ~= "string" or #cbor > Share.MAX_DATA then return nil end
        return enc.DeserializeCBOR(cbor)
    end)
    if not ok or type(data) ~= "table" then return nil, "that string is damaged or incomplete" end
    if data.v ~= 1 or data.kind ~= "profile" then return nil, "that string is from a newer Fettle, or isn't a profile" end
    if type(data.profile) ~= "table" then return nil, "that string is damaged or incomplete" end
    local budget = { n = Share.MAX_NODES }
    local profile, modules = cleanProfile(data.profile, budget)
    if not profile or budget.n < 0 then return nil, "that string holds more than a profile can" end
    -- Short enough for " (imported)" to fit the profile name limit.
    local name = type(data.name) == "string" and data.name:match("^[^|]+$") and strtrim(data.name:sub(1, 36)) or ""
    if name == "" then name = "Imported" end
    local result = { name = name, profile = profile, modules = modules, theme = cleanTheme(data.theme),
        layout = cleanLayout(data.layout) }
    -- A layout preset (the wizard's), only one Fettle knows.
    if type(data.preset) == "string" and ns.Wizard then
        for _, pr in ipairs(ns.Wizard.PRESETS) do
            if pr.key == data.preset and pr.key ~= "DPS" then result.preset = pr.key end
        end
    end
    result.themeName = profile.theme
    -- A theme only travels with a profile that uses a custom one.
    if result.theme and (not profile.theme or ns.Themes.builtin[profile.theme:lower()]) then result.theme = nil end
    return result
end

-- What a decoded string holds, in words.
function Share.Describe(d)
    local parts = {}
    parts[#parts + 1] = #d.modules > 0 and ("settings for " .. table.concat(d.modules, ", ")) or "no module settings"
    if d.theme then
        parts[#parts + 1] = "its own theme, " .. tostring(d.themeName)
    elseif d.themeName then
        parts[#parts + 1] = "the " .. tostring(d.themeName) .. " theme"
    end
    if d.layout then
        local n = 0
        for _ in pairs(d.layout) do n = n + 1 end
        parts[#parts + 1] = ("positions for %d frame%s"):format(n, n == 1 and "" or "s")
    end
    if d.preset then parts[#parts + 1] = "the " .. d.preset .. " layout" end
    return ("Profile %s: %s."):format(d.name, table.concat(parts, "; "))
end

---------------------------------------------------------------------------
-- Import
---------------------------------------------------------------------------

-- A theme name not taken yet, from the one asked for.
local function freeThemeName(name)
    local try, n = name, 1
    while ns.Themes.Find(try) or ns.Themes.builtin[try:lower()] do
        n = n + 1
        try = ("%s %d"):format(name, n)
    end
    return try
end

-- Make a new profile from what Decode returned. opts.layout: write the
-- positions into the active Edit Mode layout. Returns the profile name, or
-- nil and a reason.
function Share.Import(d, name, opts)
    opts = opts or {}
    if type(d) ~= "table" or type(d.profile) ~= "table" then return nil, "nothing to import" end
    local ok, made = ns.Profiles.Create(name)
    if not ok then return nil, made end
    local p = ns.DB.GetProfile(made)
    for k, v in pairs(d.profile) do
        if k ~= "theme" then rawset(p, k, rawCopy(v)) end
    end
    local themeKey = d.themeName
    if d.theme then
        -- The string's own theme, as a new custom theme (never over yours).
        local themeName = freeThemeName(d.themeName)
        ns.DB.account.themes[themeName] = rawCopy(d.theme)
        themeKey = themeName
    end
    if themeKey and ns.Themes.Find(themeKey) then p.theme = ns.Themes.Find(themeKey) end
    if opts.layout and (d.layout or d.preset) and ns.EditMode then
        local key = ns.EditMode.ActiveLayoutKey()
        if key then
            -- The string's preset first (it wipes saved moves), then its moves.
            if d.preset then ns.EditMode.ApplyPreset(d.preset) end
            local layout = ns.DB.GetLayout(key)
            for k, pos in pairs(d.layout or {}) do layout[k] = { pos[1], pos[2], pos[3], pos[4] } end
            ns.EditMode.PlaceAll()
        end
    end
    return made
end

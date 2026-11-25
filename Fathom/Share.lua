-- Fathom core: profile import and export strings (roadmap 2.11;
-- docs/fathom/DESIGN.md, "Import/export").
--
-- A string is "!FTL1!" and then the payload as CBOR, deflated and in
-- base64 (C_EncodingUtil). The payload carries the profile's own values
-- (never defaults), the custom theme it uses if any, and optionally the
-- positions of the active Edit Mode layout.
--
-- Importing never trusts the string: it is capped in size before anything
-- else, its inflated size is worked out (and capped) before the game
-- inflates it, every step runs in pcall, and only known shapes are kept:
-- module settings are checked against the module's defaults and clamped to
-- its limits when it is loaded (and otherwise kept only as plain data,
-- checked when the module loads), theme colours must be colours and fonts
-- one of the offered files (under Fonts\ or Interface\AddOns\), theme
-- names follow the theme editor's rules, positions anchor points and
-- numbers. Nothing is written until Import is called with what Decode
-- returned.

local _, ns = ...

local Share = {}
ns.Share = Share

Share.PREFIX = "!FTL1!"
-- Real strings are a few KB at most; the caps are well above that and
-- low enough that a hostile string can't make much work.
Share.MAX_INPUT = 16 * 1024     -- the string as pasted
Share.MAX_PACKED = 12 * 1024    -- after base64, before inflating
Share.MAX_DATA = 64 * 1024      -- after inflating (checked before the game inflates it)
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
-- Inflated size (roadmap R2.5)
---------------------------------------------------------------------------

-- How many bytes a deflate stream (RFC 1951) inflates to, worked out by
-- reading its codes without making the output, and stopping as soon as it
-- passes `limit`. C_EncodingUtil.DecompressString has no size limit, so
-- this runs first. Returns the size, or nil (too big, or not a stream).
-- Plain arithmetic, no bit library, so it runs in the tests too.
local LBASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEXT = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DBASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
    4097, 6145, 8193, 12289, 16385, 24577 }
local DEXT = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local CLORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

-- A canonical Huffman code from code lengths (lengths[0 .. n - 1]).
local function huffman(lengths, n)
    local count, offs, symbol = {}, {}, {}
    for len = 0, 15 do count[len] = 0 end
    for sym = 0, n - 1 do count[lengths[sym]] = count[lengths[sym]] + 1 end
    local left = 1
    for len = 1, 15 do
        left = left * 2 - count[len]
        if left < 0 then error("over-subscribed code") end
    end
    offs[1] = 0
    for len = 1, 14 do offs[len + 1] = offs[len] + count[len] end
    for sym = 0, n - 1 do
        local len = lengths[sym]
        if len ~= 0 then
            symbol[offs[len]] = sym
            offs[len] = offs[len] + 1
        end
    end
    return { count = count, symbol = symbol }
end

local fixedLit, fixedDist
local function fixedCodes()
    if not fixedLit then
        local l = {}
        for i = 0, 143 do l[i] = 8 end
        for i = 144, 255 do l[i] = 9 end
        for i = 256, 279 do l[i] = 7 end
        for i = 280, 287 do l[i] = 8 end
        fixedLit = huffman(l, 288)
        local d = {}
        for i = 0, 29 do d[i] = 5 end
        fixedDist = huffman(d, 30)
    end
    return fixedLit, fixedDist
end

local function inflatedSize(data, start, limit)
    local pos, buf, nbits = start, 0, 0
    local function bits(n)
        while nbits < n do
            local b = data:byte(pos)
            if not b then error("out of input") end
            pos = pos + 1
            buf = buf + b * 2 ^ nbits
            nbits = nbits + 8
        end
        local p = 2 ^ n
        local v = buf % p
        buf = (buf - v) / p
        nbits = nbits - n
        return v
    end
    local function decode(h)
        local code, first, index = 0, 0, 0
        for len = 1, 15 do
            code = code + bits(1)
            local count = h.count[len]
            if code - count < first then return h.symbol[index + (code - first)] end
            index = index + count
            first = (first + count) * 2
            code = code * 2
        end
        error("bad code")
    end
    local out = 0
    repeat
        local last = bits(1)
        local kind = bits(2)
        if kind == 0 then
            buf, nbits = 0, 0 -- to the next byte
            local a, b, c, d = data:byte(pos, pos + 3)
            if not d then error("out of input") end
            local len, nlen = a + b * 256, c + d * 256
            if len + nlen ~= 65535 then error("bad stored block") end
            if pos + 4 + len - 1 > #data then error("out of input") end
            pos = pos + 4 + len
            out = out + len
        elseif kind == 3 then
            error("bad block type")
        else
            local lit, dist
            if kind == 1 then
                lit, dist = fixedCodes()
            else
                local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
                if nlen > 286 or ndist > 30 then error("bad counts") end
                local lengths = {}
                for i = 0, 18 do lengths[i] = 0 end
                for i = 1, ncode do lengths[CLORDER[i]] = bits(3) end
                local lencode = huffman(lengths, 19)
                lengths = {}
                local i = 0
                while i < nlen + ndist do
                    local sym = decode(lencode)
                    if sym < 16 then
                        lengths[i] = sym
                        i = i + 1
                    else
                        -- 16: the last length again; 17, 18: zeros.
                        if sym == 16 and i == 0 then error("repeat with no length") end
                        local len = sym == 16 and lengths[i - 1] or 0
                        local rep
                        if sym == 16 then
                            rep = 3 + bits(2)
                        elseif sym == 17 then
                            rep = 3 + bits(3)
                        else
                            rep = 11 + bits(7)
                        end
                        if i + rep > nlen + ndist then error("too many lengths") end
                        for _ = 1, rep do
                            lengths[i] = len
                            i = i + 1
                        end
                    end
                end
                if lengths[256] == 0 then error("no end code") end
                local dl = {}
                for j = 0, ndist - 1 do dl[j] = lengths[nlen + j] end
                lit, dist = huffman(lengths, nlen), huffman(dl, ndist)
            end
            while true do
                local sym = decode(lit)
                if sym < 256 then
                    out = out + 1
                elseif sym == 256 then
                    break
                else
                    sym = sym - 257
                    if sym >= 29 then error("bad length") end
                    local len = LBASE[sym + 1] + bits(LEXT[sym + 1])
                    local dsym = decode(dist)
                    if dsym >= 30 then error("bad distance") end
                    local back = DBASE[dsym + 1] + bits(DEXT[dsym + 1])
                    if back > out then error("distance too far back") end
                    out = out + len
                end
                if out > limit then error("too big") end
            end
        end
        if out > limit then error("too big") end
    until last == 1
    return out
end

-- Does `packed`, a deflate stream, inflate to at most limit bytes? Read as
-- raw deflate (Enum.CompressionMethod.Deflate) and, when it starts with
-- one, behind a zlib or gzip header too. Returns false when any reading
-- passes the limit, true when one parses within it, and nil when none
-- parses (a format this reader doesn't know: Decode then falls back to the
-- encoded cap and the size check after inflating).
function Share.InflatedSizeWithin(packed, limit)
    if type(packed) ~= "string" then return nil end
    local starts = { 1 }
    local b1, b2, b3, flags = packed:byte(1, 4)
    if b1 and b2 and b1 % 16 == 8 and (b1 * 256 + b2) % 31 == 0 and math.floor(b2 / 32) % 2 == 0 then
        starts[#starts + 1] = 3 -- zlib, no preset dictionary
    end
    if b1 == 31 and b2 == 139 and b3 == 8 and flags then
        local at = 11
        local function flag(n) return math.floor(flags / 2 ^ n) % 2 == 1 end
        if flag(2) then
            local x1, x2 = packed:byte(at, at + 1)
            at = at + 2 + (x1 or 0) + (x2 or 0) * 256
        end
        for _, n in ipairs({ 3, 4 }) do
            if flag(n) then
                local zero = packed:find("\0", at, true)
                at = zero and zero + 1 or #packed + 1
            end
        end
        if flag(1) then at = at + 2 end
        starts[#starts + 1] = at
    end
    local parsed = nil
    for _, at in ipairs(starts) do
        local ok, size = pcall(inflatedSize, packed, at, limit)
        if ok then
            parsed = true
        elseif type(size) == "string" and size:find("too big", 1, true) then
            return false
        end
    end
    return parsed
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
    -- schema: the saved-settings schema the profile is at, so a later
    -- Fathom runs the profile steps it is missing (DB.MigrateProfile).
    -- Older readers ignore it; v stays 1.
    local data = { v = 1, kind = "profile", name = name, profile = rawCopy(profile), schema = ns.DB.SCHEMA }
    -- The data bars' choice in full (roadmap R4.3): its default changed in
    -- schema 3, so a value left out would read as the old default
    -- ("Fathom's", or hidden) in an older Fathom. Written into every
    -- profile while the module is loaded, and otherwise into a profile
    -- that holds data bar settings (one that holds none reads as the
    -- reader's own default, as any untouched profile does).
    local bars = data.profile.DataBars
    if ns.DB.ACCOUNT.profiles["?"].DataBars or type(bars) == "table" then
        bars = type(bars) == "table" and bars or {}
        data.profile.DataBars = bars
        for key, v in pairs(ns.DB.DATABARS_CHOICE) do
            if bars[key] == nil then bars[key] = v end
        end
    end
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

-- Keep the keys of v that the defaults know, with the defaults' types;
-- numbers are clamped to the module's limits ([dotted path] = { min, max }).
local function againstDefaults(v, defaults, budget, depth, limits, path)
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
            local here = path and (path .. "." .. k) or k
            if type(d) == "table" and type(x) == "table" then
                if isList(d) or next(d) == nil then
                    out[k] = plain(x, budget, depth + 1) -- a list (or open table) is one value
                else
                    out[k] = againstDefaults(x, d, budget, depth + 1, limits, here)
                end
            elseif type(d) == type(x) then
                local clean = plain(x, budget, depth + 1)
                local lim = limits and limits[here]
                if lim and type(clean) == "number" then clean = ns.DB.ClampTo(clean, lim) end
                out[k] = clean
            end
        end
    end
    return out
end

local function cleanProfile(p, budget)
    if type(p) ~= "table" then return nil end
    local out, modules = {}, {}
    local known = ns.DB.ACCOUNT.profiles["?"]
    -- Only modules Fathom knows that keep their settings in the profile.
    local profileModules = {}
    for _, m in ipairs(ns.Modules.list) do
        if m.scope == "profile" then profileModules[m.key] = true end
    end
    for k, v in pairs(p) do
        if k == "theme" then
            -- The theme editor's naming rules (and never a wildcard key).
            if type(v) == "string" and ns.Themes.CheckName(v) == v and v ~= "?" and v ~= "*" then
                out.theme = v
            end
        elseif profileModules[k] and type(v) == "table" then
            local defaults = rawget(known, k)
            local clean = type(defaults) == "table" and next(defaults) ~= nil
                and againstDefaults(v, defaults, budget, 1, ns.DB.limits[k]) or plain(v, budget, 1)
            if clean then
                out[k] = clean
                modules[#modules + 1] = k
            end
        end
    end
    table.sort(modules)
    return out, modules
end

local function cleanTheme(t)
    if type(t) ~= "table" then return nil end
    local Themes = ns.Themes
    local out = { base = Themes.builtin[t.base] and t.base or "raidsage" }
    for _, token in ipairs(Themes.TOKENS) do
        if Themes.IsColour(t[token]) then
            local c = t[token]
            out[token] = { c[1], c[2], c[3], c[4] or 1 }
        end
    end
    -- A font travels only when it is a game or addon file (under Fonts\ or
    -- Interface\AddOns\) that this client offers now (Themes.Offered: the
    -- game's fonts, Fathom's, and those other addons share here). Any
    -- other file, or a shared font this player doesn't have, is dropped:
    -- the role keeps the base theme's font.
    if type(t.fonts) == "table" then
        local fonts = {}
        for which in pairs(Themes.FONTS) do
            local file = t.fonts[which]
            local key = type(file) == "string" and file:gsub("/", "\\"):lower() or ""
            local place = key:sub(1, 6) == "fonts\\" or key:sub(1, 17) == "interface\\addons\\"
            if place and not key:find("..", 1, true) then fonts[which] = Themes.Offered(file) end
        end
        if next(fonts) then out.fonts = fonts end
    end
    for _, key in ipairs({ "fontSize", "edge" }) do
        if type(t[key]) == "number" and t[key] >= 1 and t[key] <= 32 then out[key] = t[key] end
    end
    if type(t.useClassColours) == "boolean" then out.useClassColours = t.useClassColours end
    return out
end

local function cleanLayout(l)
    if type(l) ~= "table" then return nil end
    local out, n = {}, 0
    for k, p in pairs(l) do
        if type(k) == "string" and #k <= 64 and ns.DB.ValidPosition(p) then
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
    if type(text) ~= "string" then return nil, ns.L["paste a {name} string"] end
    if #text > Share.MAX_INPUT then return nil, "that string is too long" end
    text = text:gsub("%s+", "")
    if text:sub(1, #Share.PREFIX) ~= Share.PREFIX then return nil, ns.L["that isn't a {name} profile string"] end
    if not Share.Available() then return nil, "this game version can't read import strings" end
    local enc = E()
    local ok, data = pcall(function()
        local packed = enc.DecodeBase64(text:sub(#Share.PREFIX + 1))
        -- The encoded size first, then the size it inflates to, worked out
        -- without inflating it: the game's inflate has no limit, and a
        -- small string can inflate a thousand times over. A stream the
        -- reader can't follow is inflated anyway, bounded only by the
        -- encoded cap (about 12 MB at worst), and checked after.
        if type(packed) ~= "string" or #packed > Share.MAX_PACKED then return nil end
        if Share.InflatedSizeWithin(packed, Share.MAX_DATA) == false then return nil end
        local cbor = enc.DecompressString(packed, deflate())
        if type(cbor) ~= "string" or #cbor > Share.MAX_DATA then return nil end
        return enc.DeserializeCBOR(cbor)
    end)
    if not ok or type(data) ~= "table" then return nil, "that string is damaged or incomplete" end
    if data.v ~= 1 or data.kind ~= "profile" then return nil, ns.L["that string is from a newer {name}, or isn't a profile"] end
    if type(data.profile) ~= "table" then return nil, "that string is damaged or incomplete" end
    -- A string from before the schema went in carries none: schema 1.
    ns.DB.MigrateProfile(data.profile, data.schema)
    local budget = { n = Share.MAX_NODES }
    local profile, modules = cleanProfile(data.profile, budget)
    if not profile or budget.n < 0 then return nil, "that string holds more than a profile can" end
    -- Short enough for " (imported)" to fit the profile name limit.
    local name = type(data.name) == "string" and data.name:match("^[^|]+$") and strtrim(data.name:sub(1, 36)) or ""
    if name == "" then name = "Imported" end
    local result = { name = name, profile = profile, modules = modules, theme = cleanTheme(data.theme),
        layout = cleanLayout(data.layout) }
    -- A layout preset (the wizard's), only one Fathom knows.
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

-- A theme name not taken yet, from the one asked for, held to the theme
-- editor's rules (a name that breaks them becomes "Imported"); a number
-- added to make it free still fits the length limit.
local function freeThemeName(name)
    name = ns.Themes.CheckName(name) or "Imported"
    local try, n = name, 1
    while ns.Themes.Find(try) or ns.Themes.builtin[try:lower()] do
        n = n + 1
        local suffix = " " .. n
        try = strtrim(name:sub(1, ns.Themes.MAX_NAME - #suffix)) .. suffix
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

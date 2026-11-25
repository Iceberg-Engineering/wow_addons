-- The standalone host: the same calls Fathom's core gives a module
-- (docs/fathom/DESIGN.md, "Host interface"), for the standalone builds of
-- Fathom modules (Larder, Huddle, Chinwag). The build copies this file into
-- each standalone as Shared/Host.lua; the addon's Setup.lua calls
-- ns.NewStandaloneHost once.
--
-- Differences from Fathom's host, by design:
--   - one settings table per scope, no profiles: PROFILE_CHANGED never fires
--   - one fixed theme (RaidSage) using the addon's bundled fonts:
--     THEME_CHANGED never fires
--   - AddMovable places the frame at its default position (no Edit Mode)
--   - AddSettingsPage only records the page; the addon shows its own window
--   - Kit() is the same widget kit as Fathom's (copied in as Shared/Kit.lua)
--     and Secret() the same secret check (Shared/Secret.lua)
-- Saved settings keep the format the addon always had: missing keys are
-- filled in from the defaults (tables as fresh copies), so existing players'
-- files load unchanged. Once a session each table is first checked against
-- its defaults' shape, as Fathom's core does (DB.Conform): a value of the
-- wrong type, or a number that isn't finite, goes back to its default, and
-- one line says what was reset. Numbers are also clamped to the limits
-- the addon declares (opts.limits, as Fathom's NewHost), before its first
-- read.

local addonName, ns = ...

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\media\\"

local function hex(h, a)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a or 1 }
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local NON_LATIN = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
local function font(file)
    return NON_LATIN[GetLocale()] and STANDARD_TEXT_FONT or (MEDIA .. "fonts\\" .. file)
end

-- RaidSage, as in Fathom's Theme.lua (same tokens, so modules never check).
local THEME = {
    key = "raidsage", name = "RaidSage",
    bg = hex("15100B", 0.92), surface = hex("1D1610"), surface2 = hex("251C14"),
    line = hex("33281C"), line2 = hex("4A3A28"), control = hex("7D6A51"), tint = hex("3A2208"),
    text = hex("F3E9D8"), muted = hex("BFAE94"), dim = hex("9A8C77"),
    accent = hex("FF8000"), accentHi = hex("FF9A33"), onAccent = hex("1A0D00"),
    warn = hex("E8C33D"), bad = hex("F26B63"), good = hex("7BC96F"),
    health = hex("5FAF5A"), mana = hex("3D7DD8"),
    heal = hex("DDFAFF"), healOther = hex("2E7A8F", 0.9), absorb = hex("F0F4FF", 0.9), healAbsorb = hex("6B2D8C", 0.85),
    fonts = {
        body = font("Figtree-Regular.ttf"), bodyBold = font("Figtree-SemiBold.ttf"),
        head = font("FamiljenGrotesk-SemiBold.ttf"), mono = font("JetBrainsMono-Regular.ttf"),
    },
    fontSize = 12, edge = 1, useClassColours = true,
}

local Host = {}
Host.__index = Host

-- Text a player reads, as Fathom's: L["English text"] (the English until a
-- translation exists; roadmap 2.17), with "{name}" as this addon's name.
local L = setmetatable({}, { __index = function(t, k)
    if type(k) ~= "string" then return k end
    local text = k:find("{name}", 1, true) and (k:gsub("{name}", function() return addonName end)) or k
    rawset(t, k, text) -- made once
    return text
end })

local function fill(t, defaults)
    for k, v in pairs(defaults or {}) do
        if t[k] == nil then t[k] = copy(v) end
    end
    return t
end

local function isList(d)
    return type(d) == "table" and rawget(d, 1) ~= nil
end

-- Remove stored values whose type differs from their default's (and
-- numbers that aren't finite), so fill puts the default back. Free-form
-- maps (a default of {} or a list) are only checked for being tables; keys
-- the defaults don't know are kept. limits: [dotted path] = { min, max,
-- whole } clamps numbers (whole: a count, held to whole numbers). Adds
-- what it changed to fixed.
-- A number held to one limit, as Fathom's DB.ClampTo.
local function clampTo(v, lim)
    local c = math.min(math.max(v, lim[1]), lim[2])
    if lim[3] then c = math.max(math.floor(c), lim[1]) end
    return c
end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function conform(t, defaults, path, fixed, limits)
    if type(defaults) ~= "table" then return end
    for k, v in pairs(t) do
        local d = rawget(defaults, k)
        if d ~= nil then
            local here = path and (path .. "." .. tostring(k)) or tostring(k)
            if type(v) ~= type(d) or (type(v) == "number" and not finite(v)) then
                t[k] = nil
                fixed[#fixed + 1] = here
            elseif type(d) == "table" and not isList(d) and next(d) ~= nil then
                conform(v, d, here, fixed, limits)
            elseif type(v) == "number" and limits and limits[here] then
                local c = clampTo(v, limits[here])
                if c ~= v then
                    t[k] = c
                    fixed[#fixed + 1] = here
                end
            end
        end
    end
end

-- Number limits: the valid entries copied (finite, min not above max),
-- as Fathom's DB.CopyLimits.
local function copyLimits(limits)
    local out = {}
    for path, lim in pairs(type(limits) == "table" and limits or {}) do
        if type(path) == "string" and type(lim) == "table" and finite(lim[1]) and finite(lim[2])
            and lim[1] <= lim[2] then
            out[path] = { lim[1], lim[2], lim[3] and true or nil }
        end
    end
    return out
end

local function savedTable(var)
    local t = _G[var]
    if type(t) ~= "table" then
        t = {}
        _G[var] = t
    end
    return t
end

-- opts: key, title, scope ("character" or "global"), savedVar (account
-- table), charVar (character table), charRoot (GetCharDB is charVar
-- itself), defaults, dataDefaults, limits ({ [dotted path] = { min, max,
-- whole } } for the settings).
function ns.NewStandaloneHost(opts)
    assert(opts.scope ~= "character" or opts.charVar, "character scope needs charVar")
    assert(opts.scope == "character" or opts.savedVar, "global scope needs savedVar")
    local host = setmetatable({
        key = opts.key, title = opts.title or addonName, scope = opts.scope or "global",
        prefix = addonName, isFathom = false, opts = opts, L = L, limits = copyLimits(opts.limits),
        subscribers = {}, ready = {}, queue = {}, byKey = {}, pages = {}, logout = {},
    }, Host)
    ns.hostFrame = ns.hostFrame or CreateFrame("Frame")
    local frame = ns.hostFrame
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("PLAYER_LOGOUT")
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGOUT" then
            for _, fn in ipairs(host.logout) do host:Call(fn) end
        elseif event == "PLAYER_LOGIN" then
            local list = host.ready
            host.ready = {}
            for _, fn in ipairs(list) do host:Call(fn) end
            host:Fire("READY")
        else
            host:Flush()
        end
    end)
    -- Use each theme font once, out of sight, so the files are loaded before
    -- a window first shows text (text set while a font loads can stay blank).
    host:OnReady(function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(1, 1)
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100)
        f:SetAlpha(0)
        for which in pairs(THEME.fonts) do
            local fs = f:CreateFontString(nil, "OVERLAY")
            host:SetFont(fs, which, 12)
            fs:SetPoint("TOPLEFT")
            fs:SetText(addonName .. " 0123")
        end
        C_Timer.After(2, function() f:Hide() end)
    end)
    return host
end

-- Check a saved table once a session, and say what was reset (one line a
-- session).
function Host:Checked(t, defaults, limits)
    self.checked = self.checked or setmetatable({}, { __mode = "k" })
    if self.checked[t] then return t end
    self.checked[t] = true
    local fixed = {}
    conform(t, defaults, nil, fixed, limits)
    self:Report(fixed)
    return t
end

-- Say what was reset, in one line, at most once a session; later repairs
-- are made silently (as Fathom's DB.NoteRepair and DB.ReportRepairs).
function Host:Report(fixed)
    if #fixed > 0 and not self.reported then
        self.reported = true
        -- As Fathom's: at most eight names, whole sentences for translators.
        local named = {}
        for i = 1, math.min(#fixed, 8) do named[i] = fixed[i] end
        local text = table.concat(named, ", ")
        if #fixed > 8 then
            self:Print(L["Some saved settings were damaged and have been reset: %s and %d more."]:format(text, #fixed - 8))
        else
            self:Print(L["Some saved settings were damaged and have been reset: %s."]:format(text))
        end
    end
end

-- Settings: read the saved table each time (it only exists from the
-- addon's ADDON_LOADED on).
function Host:GetDB()
    local o = self.opts
    local t = savedTable(self.scope == "character" and o.charVar or o.savedVar)
    return fill(self:Checked(t, o.defaults, self.limits), o.defaults)
end

-- As Fathom's: add or change limits later. Stored values are clamped now
-- (and said, as a repair); when one changed, the addon's LIMITS_CHANGED
-- handlers (its redraw) run after READY and out of combat, once however
-- many clamps come before.
function Host:SetLimits(limits)
    for path, lim in pairs(copyLimits(limits)) do self.limits[path] = lim end
    local o = self.opts
    local t = _G[self.scope == "character" and o.charVar or o.savedVar]
    if type(t) ~= "table" then return end
    local fixed = {}
    conform(t, o.defaults, nil, fixed, self.limits)
    self:Report(fixed)
    if #fixed > 0 and not self.redrawQueued then
        self.redrawQueued = true
        self:OnReady(function()
            self:RunOutOfCombat(function()
                self.redrawQueued = nil
                self:Fire("LIMITS_CHANGED")
            end, "limits")
        end)
    end
end

-- Per-character data (history, caches): the sub-table "data" of the
-- character table when there is one, else of the account table. So no
-- setting may be called "data". opts.charRoot: the character table itself
-- (Chinwag, whose ChinwagCharDB always held its data at the top).
function Host:GetCharDB()
    local o = self.opts
    if o.charRoot then return fill(self:Checked(savedTable(o.charVar), o.dataDefaults), o.dataDefaults) end
    local root = savedTable(o.charVar or o.savedVar)
    root.data = type(root.data) == "table" and root.data or {}
    return fill(self:Checked(root.data, o.dataDefaults), o.dataDefaults)
end

function Host:Theme() -- luacheck: ignore 212
    return THEME
end

-- The widget kit (Shared/Kit.lua, the same file as Fathom's), drawing with
-- this build's one theme.
function Host:Kit()
    local Kit = ns.Kit
    if Kit and not Kit.hosted then
        Kit.hosted = true
        Kit.theme = function() return THEME end
        Kit.setFont = function(fs, which, size) self:SetFont(fs, which, size) end
    end
    return Kit
end

-- The one secret-value check (Shared/Secret.lua, the same file as
-- Fathom's Secret.lua).
function Host:Secret() -- luacheck: ignore 212
    return ns.Secret
end

-- max caps only growth from the frame text size, as in Fathom's host; the
-- standalone has no text size, so text is always the size asked for.
function Host:SetFont(fs, which, size, flags, max) -- luacheck: ignore 212
    local file = THEME.fonts[which or "body"] or THEME.fonts.body
    size = size or THEME.fontSize
    if not fs:SetFont(file, size, flags or "") then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end

-- The font file for a role, from this build's one theme.
function Host:FontFile(which) -- luacheck: ignore 212
    return THEME.fonts[which or "body"] or THEME.fonts.body
end

local WHITE = { 1, 1, 1, 1 }
function Host:Color(name) -- luacheck: ignore 212
    local c = THEME[name]
    if type(c) ~= "table" then c = WHITE end
    return c[1], c[2], c[3], c[4] or 1
end

-- As Fathom's: a keyed slider takes its range from the limits (written
-- into the caller's option table); one with no limit makes its own range
-- that setting's limit.
function Host:AddSettingsPage(spec)
    local page = {}
    for k, v in pairs(spec) do page[k] = v end
    page.key, page.title = self.key, page.title or self.title
    self.pages[self.key] = page
    local late
    for _, o in ipairs(type(spec.options) == "table" and spec.options or {}) do
        if type(o) == "table" and o.type == "slider" and type(o.key) == "string" then
            local lim = self.limits[o.key]
            if lim then
                o.min, o.max = lim[1], lim[2]
            elseif type(o.min) == "number" and type(o.max) == "number" then
                late = late or {}
                late[o.key] = { o.min, o.max }
            end
        end
    end
    self.lateLimits = late
    if late then self:SetLimits(late) end
end

function Host:AddMovable(frame, key, opts) -- luacheck: ignore 212
    opts = opts or {}
    -- x and y are screen offsets, as in Fathom: divide by the frame's scale.
    local scale = opts.scale or 1
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint(opts.point or "CENTER", UIParent, opts.point or "CENTER", (opts.x or 0) / scale, (opts.y or 0) / scale)
    return { key = key, frame = frame }
end

-- Callbacks: every one runs protected, as in Fathom.
function Host:Call(fn, ...) -- luacheck: ignore 212
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
    return ok
end

function Host:On(event, fn)
    local list = self.subscribers[event] or {}
    self.subscribers[event] = list
    list[#list + 1] = fn
end

function Host:Off(event)
    self.subscribers[event] = nil
end

-- A handler that calls Off during Fire stops the rest of that event's
-- handlers, as Fathom's bus skips removed ones.
function Host:Fire(event, ...)
    local list = self.subscribers[event]
    if not list then return end
    for i = 1, #list do
        if self.subscribers[event] ~= list then return end
        self:Call(list[i], self, ...)
    end
end

function Host:OnReady(fn)
    if IsLoggedIn() then
        self:Call(fn)
    else
        self.ready[#self.ready + 1] = fn
    end
end

-- Save at logout, as in Fathom (there, before the core saves).
function Host:OnLogout(fn)
    self.logout[#self.logout + 1] = fn
end

-- The combat queue, as in Fathom: a repeated key replaces the queued call;
-- running a key out of combat drops a stale queued one.
function Host:RunOutOfCombat(fn, key)
    if not InCombatLockdown() then
        if key and self.byKey[key] then
            self.byKey[key].fn = nil
            self.byKey[key] = nil
        end
        self:Call(fn)
        return true
    end
    if key and self.byKey[key] then
        self.byKey[key].fn = fn
        return false
    end
    local entry = { fn = fn, key = key }
    self.queue[#self.queue + 1] = entry
    if key then self.byKey[key] = entry end
    return false
end

function Host:Flush()
    local i = 1
    while i <= #self.queue do
        if InCombatLockdown() then break end
        local entry = self.queue[i]
        if entry.key and self.byKey[entry.key] == entry then self.byKey[entry.key] = nil end
        local fn = entry.fn
        entry.fn = nil
        if fn then self:Call(fn) end
        i = i + 1
    end
    local rest = {}
    for j = i, #self.queue do rest[#rest + 1] = self.queue[j] end
    self.queue = rest
end

-- No separate text size in a standalone.
function Host:FrameTextScale() -- luacheck: ignore 212
    return 1
end

-- Whole sentences, as Fathom's: the first letter is a capital (2.17).
function Host:Print(...)
    if select("#", ...) == 0 then return print("|cffff8000" .. self.title .. "|r:") end
    local first = ...
    if type(first) == "string" then first = first:gsub("^%l", string.upper) end
    print("|cffff8000" .. self.title .. "|r:", first, select(2, ...))
end

-- Fettle core: the host a module talks to (docs/fettle/DESIGN.md, "Host
-- interface"). Module code never reaches for core internals or its own
-- saved variables; the standalone builds (Chinwag, Huddle, Larder) provide
-- the same calls from Standalone/Host.lua, so one module source runs in both.
--
-- In a module's first file:
--   local _, ns = ...
--   ns.host = Fettle.NewHost("Chat", { defaults = {...}, dataDefaults = {...} })

local _, ns = ...

local Host = {}
Host.__index = Host

ns.hosts = {}
ns.settingsPages = {} -- [moduleKey] = page spec, rendered by Fettle_Options

function ns.NewHost(key, opts)
    opts = opts or {}
    local m = ns.Modules.byKey[key]
    assert(m, "unknown Fettle module " .. tostring(key))
    local host = setmetatable({
        key = key,
        scope = m.scope,
        prefix = m.addon, -- for global names (bindings, slash commands): unique per build
        title = m.title,
        isFettle = true,
        L = ns.L, -- text a player reads: host.L["English text"] (2.17)
    }, Host)
    ns.DB.RegisterDefaults(key, m.scope, opts.defaults, opts.dataDefaults)
    ns.hosts[key] = host
    return host
end

-- This module's settings for its scope (profile, global or character).
-- Profile-scoped modules read it again after PROFILE_CHANGED.
function Host:GetDB()
    return ns.DB.ModuleDB(self.key, self.scope)
end

-- Per-character data (history, caches), whatever the scope.
function Host:GetCharDB()
    return ns.DB.ModuleData(self.key)
end

-- The active theme table (docs/fettle/DESIGN.md, "Themes"). Read-only.
function Host:Theme() -- luacheck: ignore 212
    return ns.theme or ns.FALLBACK_THEME_GET()
end

-- The widget kit (Fettle/Kit.lua): one for the settings window and every
-- module, following the active theme.
function Host:Kit() -- luacheck: ignore 212
    return ns.Kit
end

-- Register a settings page; Fettle_Options renders it. Either data:
--   spec = { title, options = { { type = "toggle", label, key = "a.b" }, ... },
--            onChange = function(host, key, value) end }
-- or code: spec = { title, build = function(parent, kit, host) return height end }
function Host:AddSettingsPage(spec)
    local page = {}
    for k, v in pairs(spec) do page[k] = v end
    page.key = self.key
    page.title = page.title or self.title
    ns.settingsPages[self.key] = page
    -- The sliders' ranges are the limits of those settings: stored and
    -- imported numbers are clamped to them (DB.SetLimits).
    local limits
    for _, o in ipairs(type(spec.options) == "table" and spec.options or {}) do
        if type(o) == "table" and o.type == "slider" and type(o.key) == "string"
            and type(o.min) == "number" and type(o.max) == "number" then
            limits = limits or {}
            limits[o.key] = { o.min, o.max }
        end
    end
    if limits then ns.DB.SetLimits(self.key, limits) end
    ns.bus.Fire("SETTINGS_PAGE_ADDED", self.key)
end

-- Subscribe to READY, PROFILE_CHANGED or THEME_CHANGED: fn(host, ...).
function Host:On(event, fn)
    ns.bus.On(event, fn, self)
end

function Host:Off(event)
    ns.bus.Off(event, self)
end

-- Run fn once the player is in the world (now, if already logged in).
local readyQueue = {}
function Host:OnReady(fn) -- luacheck: ignore 212
    if IsLoggedIn() then
        ns.bus.Call(fn)
    else
        readyQueue[#readyQueue + 1] = fn
    end
end

-- Let the player move frame in Edit Mode. key is unique within the module;
-- opts = { label, point, x, y, scale } (the default position), and presets
-- ([preset] = { point, x, y }, the wizard's layout presets). The bridge
-- positions the frame from the active Edit Mode layout from now on.
function Host:AddMovable(frame, key, opts)
    return ns.EditMode.Add(self.key, frame, self.key .. "." .. key, opts)
end

-- Save at logout: fn runs before the core prunes and saves (DB.OnShutdown,
-- which runs each one protected). Never save from a module's own
-- PLAYER_LOGOUT handler.
function Host:OnLogout(fn) -- luacheck: ignore 212
    ns.DB.OnShutdown(fn)
end

function Host:RunOutOfCombat(fn, key)
    return ns.combat.Run(fn, key and (self.key .. ":" .. key))
end

-- Set a font string's font from the theme ("body", "bodyBold", "head", "mono").
-- For text on frames in the world only (unit frames, cast bars; Kit
-- windows scale as a whole instead): the size follows the account's frame
-- text size (Themes.FrameText, roadmap 2.23). max: the most the text may
-- grow to (the bar it sits on), so large sizes never spill out of a small
-- frame.
function Host:SetFont(fs, which, size, flags, max) -- luacheck: ignore 212
    local t = ns.theme or ns.Themes.builtin.raidsage
    size = size or t.fontSize
    local asked = size
    local scale = ns.Themes.FrameText()
    if scale ~= 1 then size = math.floor(size * scale + 0.5) end
    -- max caps only the growth from the frame text size: text never ends
    -- up smaller than the size asked for.
    if max and max > 0 and size > max then size = math.max(max, math.min(asked, size)) end
    ns.Themes.SetFont(fs, which, size, flags)
end

-- The account's text size for frames in the world, as a factor.
function Host:FrameTextScale() -- luacheck: ignore 212
    return ns.Themes.FrameText()
end

function Host:Print(...) -- luacheck: ignore 212
    ns.Print(...)
end

-- A colour from the theme as r, g, b, a (white for unknown names).
local WHITE = { 1, 1, 1, 1 }
function Host:Color(name)
    local c = self:Theme()[name]
    if type(c) ~= "table" then c = WHITE end
    return c[1], c[2], c[3], c[4] or 1
end

ns.On("PLAYER_LOGIN", function()
    local list = readyQueue
    readyQueue = {}
    for _, fn in ipairs(list) do ns.bus.Call(fn) end
    ns.bus.Fire("READY")
end)

-- Before the first Themes.Apply (only during the core's own load).
function ns.FALLBACK_THEME_GET()
    if not ns.fallbackTheme then ns.fallbackTheme = ns.Themes.Resolve("raidsage") end
    return ns.fallbackTheme
end

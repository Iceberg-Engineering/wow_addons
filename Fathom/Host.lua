-- Fathom core: the host a module talks to (docs/fathom/DESIGN.md, "Host
-- interface"). Module code never reaches for core internals or its own
-- saved variables; the standalone builds (Chinwag, Huddle, Larder) provide
-- the same calls from Standalone/Host.lua, so one module source runs in both.
--
-- In a module's first file:
--   local _, ns = ...
--   ns.host = Fathom.NewHost("Chat", { defaults = {...}, dataDefaults = {...},
--                                      limits = { ["a.b"] = { min, max } } })

local _, ns = ...

local Host = {}
Host.__index = Host

ns.hosts = {}
ns.settingsPages = {} -- [moduleKey] = page spec, rendered by Fathom_Options

local copyLimits = ns.DB.CopyLimits

-- opts.limits: the module's number limits, the ranges of its sliders,
-- { [dotted path] = { min, max, whole } } (whole: a count, held to whole
-- numbers). They are known before the module reads its settings for the
-- first time, so a huge number in a profile (an import, a hand-edited
-- file) is clamped before anything is drawn with it.
function ns.NewHost(key, opts)
    opts = opts or {}
    local m = ns.Modules.byKey[key]
    assert(m, "unknown " .. ns.NAME .. " module " .. tostring(key))
    local host = setmetatable({
        key = key,
        scope = m.scope,
        prefix = m.addon, -- for global names (bindings, slash commands): unique per build
        title = m.title,
        isFathom = true,
        L = ns.L, -- text a player reads: host.L["English text"] (2.17)
    }, Host)
    if opts.limits then ns.DB.limits[key] = copyLimits(opts.limits) end
    ns.DB.RegisterDefaults(key, m.scope, opts.defaults, opts.dataDefaults) -- checks against both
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

-- The active theme table (docs/fathom/DESIGN.md, "Themes"). Read-only.
function Host:Theme() -- luacheck: ignore 212
    return ns.theme or ns.FALLBACK_THEME_GET()
end

-- The widget kit (Fathom/Kit.lua): one for the settings window and every
-- module, following the active theme.
function Host:Kit() -- luacheck: ignore 212
    return ns.Kit
end

-- The one secret-value check (Fathom/Secret.lua): IsSecret, Readable,
-- NoneSecret, Plain, Number. The standalone host gives the same file.
function Host:Secret() -- luacheck: ignore 212
    return ns.Secret
end

-- Add or change number limits after NewHost, { [dotted path] = { min, max, whole } }.
-- Stored values are clamped now; when one changed, the module's
-- LIMITS_CHANGED handlers (its redraw) run, after READY and out of
-- combat, once however many clamps come before, so nothing stays drawn at
-- the old size. Limits belong in NewHost (opts.limits); this is the
-- backstop for any found later.
function Host:SetLimits(limits)
    local merged = copyLimits(ns.DB.limits[self.key])
    for path, lim in pairs(copyLimits(limits)) do merged[path] = lim end
    if ns.DB.SetLimits(self.key, merged) and not self.redrawQueued then
        self.redrawQueued = true
        self:OnReady(function()
            self:RunOutOfCombat(function()
                self.redrawQueued = nil
                ns.bus.FireOwner(self, "LIMITS_CHANGED")
            end, "limits")
        end)
    end
end

-- Register a settings page; Fathom_Options renders it. Either data:
--   spec = { title, options = { { type = "toggle", label, key = "a.b" }, ... },
--            onChange = function(host, key, value) end }
-- or code: spec = { title, build = function(parent, kit, host) return height end }
-- A slider with a key takes its range from the module's limits (NewHost's
-- opts.limits), so the two never differ: its min and max are written into
-- the caller's option table. One whose key has no limit uses its own min
-- and max, which become that setting's limit (Host:SetLimits).
function Host:AddSettingsPage(spec)
    local page = {}
    for k, v in pairs(spec) do page[k] = v end
    page.key = self.key
    page.title = page.title or self.title
    ns.settingsPages[self.key] = page
    local known = ns.DB.limits[self.key] or {}
    local late
    for _, o in ipairs(type(spec.options) == "table" and spec.options or {}) do
        if type(o) == "table" and o.type == "slider" and type(o.key) == "string" then
            local lim = known[o.key]
            if lim then
                o.min, o.max = lim[1], lim[2]
            elseif type(o.min) == "number" and type(o.max) == "number" then
                late = late or {}
                late[o.key] = { o.min, o.max }
            end
        end
    end
    self.lateLimits = late -- a test checks every module declares its own up front
    if late then self:SetLimits(late) end
    ns.bus.Fire("SETTINGS_PAGE_ADDED", self.key)
end

-- Subscribe to READY, PROFILE_CHANGED, THEME_CHANGED or LIMITS_CHANGED
-- (this module only: a limit clamped a stored setting, so redraw):
-- fn(host, ...).
function Host:On(event, fn)
    ns.bus.On(event, fn, self)
end

function Host:Off(event)
    ns.bus.Off(event, self)
end

-- Run fn once this module's files have loaded: the core calls it right
-- after its LoadAddOn of the module returns (Modules.Load). Modules set up
-- there rather than on their own ADDON_LOADED alone: the client may not
-- pass that event to a module loaded during the core's own ADDON_LOADED
-- (seen in game, Linus 2026-11-24). Already loaded: now.
function Host:OnLoaded(fn)
    if ns.Modules.IsLoaded(self.key) then return ns.CallWithStack(fn) end
    self.loadedFns = self.loadedFns or {}
    self.loadedFns[#self.loadedFns + 1] = fn
end

-- The core: the module's files have loaded; run what it asked for.
function ns.RunLoaded(key)
    local h = ns.hosts[key]
    local list = h and h.loadedFns
    if not list then return end
    h.loadedFns = nil
    for _, fn in ipairs(list) do ns.CallWithStack(fn) end
end

-- Run fn protected; an error goes to the error handler with the stack where
-- it happened (a module's setup error doesn't stop the other modules).
function ns.CallWithStack(fn)
    local ok, err = xpcall(fn, function(e)
        local trace = debugstack and debugstack(2) or (debug and debug.traceback and debug.traceback("", 2)) or ""
        return tostring(e) .. "\n" .. trace
    end)
    if not ok then geterrorhandler()(err) end
    return ok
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

-- Where a movable of this module goes now: point, x, y, scale (its
-- Edit Mode position, else its preset place or default).
function Host:MovablePosition(key)
    return ns.EditMode.Position(self.key .. "." .. key)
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
-- For text on frames in the world only (unit frames, cast bars, data bars,
-- the minimap; Kit windows scale as a whole instead): the size follows the account's frame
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

-- The font file in use for a role ("body", "bodyBold", "head", "mono"):
-- the font chosen on the Fonts and text page, else the theme's. For text
-- a module sizes itself (chat lines at the player's chat size).
function Host:FontFile(which) -- luacheck: ignore 212
    return ns.Themes.Font(which)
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

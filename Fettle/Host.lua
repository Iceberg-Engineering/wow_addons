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
    return ns.theme or ns.FALLBACK_THEME
end

-- Register a settings page; Fettle_Options renders it.
-- spec = { title = "...", build = function(parent, kit, host) end }
function Host:AddSettingsPage(spec)
    local page = {}
    for k, v in pairs(spec) do page[k] = v end
    page.key = self.key
    page.title = page.title or self.title
    ns.settingsPages[self.key] = page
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

function Host:RunOutOfCombat(fn, key)
    return ns.combat.Run(fn, key and (self.key .. ":" .. key))
end

function Host:Print(...) -- luacheck: ignore 212
    ns.Print(...)
end

-- A colour from the theme as r, g, b, a.
function Host:Color(name)
    local c = self:Theme()[name] or { 1, 1, 1, 1 }
    return c[1], c[2], c[3], c[4] or 1
end

ns.On("PLAYER_LOGIN", function()
    local list = readyQueue
    readyQueue = {}
    for _, fn in ipairs(list) do ns.bus.Call(fn) end
    ns.bus.Fire("READY")
end)

-- Until the theme system lands (roadmap 1.7), modules get this.
ns.FALLBACK_THEME = {
    name = "RaidSage",
    bg = { 0.082, 0.063, 0.043, 0.92 },
    panel = { 0.12, 0.094, 0.067, 0.95 },
    border = { 0.25, 0.2, 0.15, 1 },
    text = { 0.953, 0.914, 0.847, 1 },
    muted = { 0.65, 0.6, 0.53, 1 },
    accent = { 1, 0.5, 0, 1 },
    font = "Fonts\\FRIZQT__.TTF",
    fontSize = 12,
    edge = 1,
}

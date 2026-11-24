-- Fettle core: saved variables, defaults and profiles.
--
-- FettleDB (account) and FettleCharDB (character) only store values that
-- differ from the defaults. Defaults live in code and are reached through
-- metatables (DB.attach); PLAYER_LOGOUT prunes anything equal to a default
-- so the saved files stay tiny. A defaults table may hold a "*" entry that
-- applies to any key (every profile, every layout).
--
-- Module settings have a scope (docs/fettle/DESIGN.md, "Module scope"):
--   profile    FettleDB.profiles[<active profile>][<module>]
--   global     FettleDB.global[<module>]
--   character  FettleCharDB.char[<module>]

local _, ns = ...

local DB = {}
ns.DB = DB

DB.SCHEMA = 2

DB.ACCOUNT = {
    version = DB.SCHEMA,
    welcomed = false,    -- the first-login welcome was shown (Welcome.lua)
    welcomeOffered = {}, -- [moduleKey] = true once the welcome offered it
    welcomeBlocked = false, -- said once that Fettle_Options can't load for it
    modules = {},        -- [moduleKey] = true/false (account-wide on/off)
    windowScale = 1,     -- Fettle's windows, as a factor (Theme.lua, Themes.WindowScale)
    fonts = {},          -- [body|bodyBold|head|mono] = font file over every theme's (Theme.lua, Themes.Font)
    frameText = 1,       -- text on Fettle's frames in the world, as a factor (Themes.FrameText)
    windowText = 1,      -- text in Fettle's windows, as a factor (Themes.WindowText, from the next login)
    minimap = { hide = false, angle = 165 }, -- the minimap button (Minimap.lua; keep the angle in step)
    global = {},         -- [moduleKey] = settings, for global-scope modules
    profiles = { ["?"] = { theme = "raidsage" } }, -- [profileName][moduleKey] = settings; .theme = theme name
    themes = { ["?"] = {} }, -- [custom theme name] = { base = "raidsage", <token> = value, ... }
    layouts = { ["?"] = {} },  -- [Edit Mode layout name][frameKey] = position
    presets = {},        -- [Edit Mode layout name] = layout preset (EditMode.lua, Wizard.lua)
    assign = {
        account = "Default",
        role = {},       -- [ROLE] = profile name (opt-in per role)
        spec = {},       -- ["CLASS:specIndex"] = profile name
        useGroupRole = false,
    },
}

DB.CHARACTER = {
    version = DB.SCHEMA, -- this file's schema (migrated on its own character's login)
    modules = {},        -- [moduleKey] = true/false, overrides the account setting
    override = false,    -- profile name, or false
    char = {},           -- [moduleKey] = settings, for character-scope modules
    data = {},           -- [moduleKey] = module data (history, caches), not settings
    migrated = {},       -- [standalone name] = true once Fettle took over its settings
    declined = {},       -- [standalone name] = true when the player said keep it
    optInUpgraded = false, -- takeovers from before opt-in modules were kept on (Modules.lua)
}

-- Defaults tables may hold two wildcard entries:
--   ["*"]  applies to any key; reading a missing key creates it.
--   ["?"]  applies to keys that already exist; reading a missing key gives
--          nil, and the entry is kept at logout even when empty. Used for
--          named collections (profiles, layouts) so a typo never creates one.
-- A default that is a list (has [1]) is one value: the saved list replaces
-- it whole, an emptied list is kept, and it is never merged entry by entry.

local function isList(d)
    return type(d) == "table" and rawget(d, 1) ~= nil
end

local function defaultFor(defaults, k, existing)
    if not defaults then return nil end
    local d = rawget(defaults, k)
    if d == nil then d = rawget(defaults, "*") end
    if d == nil and existing then d = rawget(defaults, "?") end
    return d
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
DB.copy = copy

local function equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not equal(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- Give tbl (and its existing sub-tables) default values from `defaults`.
-- Reading a missing key whose default is a table creates that sub-table (a
-- list default is copied), so writes into it are saved. A table that already
-- has these defaults attached is returned at once, so calling this on every
-- read costs nothing.
local attached = setmetatable({}, { __mode = "k" }) -- [tbl] = defaults
local NONE = {} -- the defaults of a module that registered none
local function attach(tbl, defaults)
    if type(defaults) ~= "table" or attached[tbl] == defaults then return tbl end
    attached[tbl] = defaults
    setmetatable(tbl, {
        __index = function(t, k)
            local d = defaultFor(defaults, k, false)
            if type(d) == "table" then
                local sub = isList(d) and copy(d) or attach({}, d)
                rawset(t, k, sub)
                return sub
            end
            return d
        end,
    })
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            local d = defaultFor(defaults, k, true)
            if type(d) == "table" and not isList(d) then attach(v, d) end
        end
    end
    return tbl
end
DB.attach = attach

local function strip(tbl)
    setmetatable(tbl, nil)
    attached[tbl] = nil
    for _, v in pairs(tbl) do
        if type(v) == "table" then strip(v) end
    end
end

-- Defaults tables whose keys are module keys. A module that didn't load
-- this session registered no defaults there.
local MODULE_PARENTS = {}

-- Remove values equal to their default and empty tables; strip metatables.
-- The settings of a module that registered no defaults this session (it
-- didn't load) are kept as they are: without its defaults an emptied list
-- can't be told from an unused table. Only a wholly empty one goes.
local function prune(tbl, defaults)
    setmetatable(tbl, nil)
    attached[tbl] = nil
    for k, v in pairs(tbl) do
        local d = defaultFor(defaults, k, true)
        if isList(d) then
            if type(v) == "table" then setmetatable(v, nil) end
            if equal(v, d) then tbl[k] = nil end
        elseif type(v) == "table" and type(d) ~= "table" and MODULE_PARENTS[defaults] then
            strip(v)
            if next(v) == nil then tbl[k] = nil end
        elseif type(v) == "table" then
            prune(v, type(d) == "table" and d or nil)
            local keep = defaults and rawget(defaults, k) == nil and rawget(defaults, "*") == nil
                and rawget(defaults, "?") ~= nil
            if next(v) == nil and not keep then tbl[k] = nil end
        elseif v == d then
            tbl[k] = nil
        end
    end
    return tbl
end
DB.prune = prune

MODULE_PARENTS[DB.ACCOUNT.global] = true
MODULE_PARENTS[DB.ACCOUNT.profiles["?"]] = true
MODULE_PARENTS[DB.CHARACTER.char] = true
MODULE_PARENTS[DB.CHARACTER.data] = true

-- Register a module's defaults under its scope, so reads fall back to them
-- and logout prunes against them. dataDefaults (optional) are for the
-- module's per-character data table.
function DB.RegisterDefaults(moduleKey, scope, defaults, dataDefaults)
    assert(moduleKey ~= "theme", "\"theme\" is reserved in profiles")
    defaults = defaults or {}
    if scope == "global" then
        DB.ACCOUNT.global[moduleKey] = defaults
    elseif scope == "character" then
        DB.CHARACTER.char[moduleKey] = defaults
    else
        DB.ACCOUNT.profiles["?"][moduleKey] = defaults
    end
    -- Always registered, so a loaded module's data is pruned too.
    DB.CHARACTER.data[moduleKey] = dataDefaults or {}
end

-- Saved sections that must be tables (or, for a few fields, a given type).
-- A damaged file, a hand edit or a downgrade can leave something else there,
-- and then the first read would stop Fettle loading in every session.
local ACCOUNT_TABLES = { "modules", "global", "profiles", "themes", "layouts", "assign", "minimap", "fonts", "presets" }
local ASSIGN_TABLES = { "role", "spec" }
local CHAR_TABLES = { "modules", "char", "data", "migrated", "declined" }

local function repairTables(tbl, keys, path, fixed)
    for _, k in ipairs(keys) do
        local v = rawget(tbl, k)
        if v ~= nil and type(v) ~= "table" then
            rawset(tbl, k, nil)
            fixed[#fixed + 1] = path .. k
        end
    end
end

-- Entries of a named collection (profiles, layouts, themes) must be tables.
local function repairEntries(tbl, path, fixed)
    if type(tbl) ~= "table" then return end
    for k, v in pairs(tbl) do
        if type(v) ~= "table" then
            tbl[k] = nil
            fixed[#fixed + 1] = path .. tostring(k)
        end
    end
end

-- Put wrong-typed sections back to their defaults. This also runs on a
-- file from a newer version (a downgrade): a section whose type a later
-- schema changed is reset, which beats not loading at all. Returns the list of
-- what was reset (empty when the files were fine).
function DB.Repair(account, char)
    local fixed = {}
    repairTables(account, ACCOUNT_TABLES, "", fixed)
    local assign = rawget(account, "assign")
    if assign then
        repairTables(assign, ASSIGN_TABLES, "assign.", fixed)
        local a = rawget(assign, "account")
        if a ~= nil and type(a) ~= "string" then
            assign.account = nil
            fixed[#fixed + 1] = "assign.account"
        end
    end
    repairEntries(rawget(account, "profiles"), "profiles.", fixed)
    repairEntries(rawget(account, "layouts"), "layouts.", fixed)
    -- A saved frame position is { point, x, y, scale }.
    local layouts = rawget(account, "layouts")
    if type(layouts) == "table" then
        for name, layout in pairs(layouts) do
            if type(layout) == "table" then
                repairEntries(layout, "layouts." .. tostring(name) .. ".", fixed)
            end
        end
    end
    repairEntries(rawget(account, "themes"), "themes.", fixed)
    for _, key in ipairs({ "windowScale", "frameText", "windowText" }) do
        local scale = rawget(account, key)
        if scale ~= nil and (type(scale) ~= "number" or scale ~= scale) then
            account[key] = nil
            fixed[#fixed + 1] = key
        end
    end
    repairTables(char, CHAR_TABLES, "character ", fixed)
    local o = rawget(char, "override")
    if o ~= nil and o ~= false and type(o) ~= "string" then
        char.override = nil
        fixed[#fixed + 1] = "character override"
    end
    return fixed
end

-- Schema migrations: DB.MIGRATIONS[n] = { account = fn(file),
-- char = fn(file) } turns schema n - 1 into n. Change DB.SCHEMA and add a
-- step whenever the saved layout changes shape. Each file runs the steps it
-- is missing, in order, before anything (Repair included) reads it; the
-- character file carries its own version because other characters' files
-- only load on their own login. A file with no version counts as schema 1
-- if it holds anything, else (a new, empty file) as the current schema, so
-- a step must not rely on running for an empty file.
--
-- Each step runs on a copy, swapped in only when it succeeds. If one fails,
-- the file is "held": left exactly as it was loaded, so a fixed release can
-- run the step again. A file from a newer version is held too, so an older
-- Fettle never rewrites it. A held file is used for the session from a
-- copy, and nothing changed this session is saved into it.
DB.MIGRATIONS = {}

-- 2 (roadmap 3.2): Fettle_Group got its own raid frames, now on by
-- default, and the game's raid tools panel its own choice (raidTools).
-- Before, the raid choice was the game's (the default, nothing saved) or
-- hidden (raid.hideGame = true), and hidden took the raid tools too. Every
-- profile of a player who had Group on keeps what it showed: hidden stays
-- hidden with the tools hidden too; otherwise the game's raid frames stay.
-- "Had Group on" is read from the account-wide switch or from a profile
-- that holds Group settings (a character-only switch is in another file,
-- so such a profile with no Group settings gets the new defaults).
-- Profiles made from now on get the new defaults.
DB.MIGRATIONS[2] = {
    account = function(file)
        local profiles = rawget(file, "profiles")
        if type(profiles) ~= "table" then return end
        local modules = rawget(file, "modules")
        local groupOn = type(modules) == "table" and modules.Group == true
        for _, p in pairs(profiles) do
            if type(p) == "table" and (type(p.Group) == "table" or groupOn) then
                local g = type(p.Group) == "table" and p.Group or {}
                p.Group = g
                local raid = type(g.raid) == "table" and g.raid or {}
                g.raid = raid
                raid.enabled = false
                if raid.hideGame == true then
                    local tools = type(g.raidTools) == "table" and g.raidTools or {}
                    g.raidTools = tools
                    tools.hideGame = true
                else
                    raid.hideGame = false
                end
            end
        end
    end,
}

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[deepCopy(k)] = deepCopy(x) end
    return out
end

-- The schema a saved table is at (a whole number, 1 or more).
local function storedVersion(tbl)
    local v = rawget(tbl, "version")
    if type(v) == "number" and v >= 1 and v == math.floor(v) and v < math.huge then return v end
    return next(tbl) ~= nil and 1 or DB.SCHEMA
end

-- Migrate one file in place. Returns "ok", "newer" or "failed" (the file
-- is unchanged in the last two cases).
local function migrate(tbl, which)
    local stored = storedVersion(tbl)
    if stored > DB.SCHEMA then return "newer" end
    local work = tbl
    for n = stored + 1, DB.SCHEMA do
        local step = DB.MIGRATIONS[n] and DB.MIGRATIONS[n][which]
        if step then
            local trial = deepCopy(work)
            local ok, err = pcall(step, trial)
            if not ok then
                geterrorhandler()(err)
                return "failed", n
            end
            work = trial
        end
    end
    if work ~= tbl then
        for k in pairs(tbl) do tbl[k] = nil end
        for k, v in pairs(work) do tbl[k] = v end
    end
    tbl.version = DB.SCHEMA
    return "ok"
end
DB.Migrate = migrate

-- The table this session uses for a saved file: the file itself, or a copy
-- when the file is held. Returns the table and whether it is held.
local function load(global, which)
    local result, step = migrate(global, which)
    if result == "ok" then return global, false end
    if result == "newer" then
        ns.Print("saved settings are from a newer version of " .. ns.NAME
            .. ". They are used for this session, but changes you make now won't be saved.")
    else
        ns.Print(("couldn't update saved settings to version %d. They are used for this session as they are, "
            .. "and changes you make now won't be saved, so an update can try again."):format(step))
    end
    return deepCopy(global), true
end

function DB.Init()
    if type(FettleDB) ~= "table" then FettleDB = {} end
    if type(FettleCharDB) ~= "table" then FettleCharDB = {} end
    local account, char
    account, DB.heldAccount = load(FettleDB, "account")
    char, DB.heldChar = load(FettleCharDB, "char")
    local fixed = DB.Repair(account, char)
    if #fixed > 0 then
        ns.Print("some saved settings were damaged and have been reset: " .. table.concat(fixed, ", ") .. ".")
    end
    attach(account, DB.ACCOUNT)
    attach(char, DB.CHARACTER)
    DB.account, DB.char = account, char
    DB.CreateProfile("Default")
end

-- Is either saved file held this session (changes won't be saved)?
function DB.Held()
    return DB.heldAccount or DB.heldChar or false
end

-- Functions to run at logout before settings are pruned (modules saving
-- positions or history). Never write to settings from your own
-- PLAYER_LOGOUT handler: the core's runs first and the tables may already be
-- pruned.
DB.shutdown = {}
function DB.OnShutdown(fn)
    DB.shutdown[#DB.shutdown + 1] = fn
end

-- A held file (see migrations) is a copy and is never saved: the saved
-- variable keeps what was loaded.
function DB.Prune()
    for _, fn in ipairs(DB.shutdown) do
        local ok, err = pcall(fn)
        if not ok then ns.Print("error while saving: " .. tostring(err)) end
    end
    if DB.account and not DB.heldAccount then
        prune(DB.account, DB.ACCOUNT)
        DB.account.version = DB.SCHEMA
        DB.account.profiles = DB.account.profiles or {}
        DB.account.profiles.Default = DB.account.profiles.Default or {}
    end
    if DB.char and not DB.heldChar then
        prune(DB.char, DB.CHARACTER)
        DB.char.version = DB.SCHEMA
    end
end

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------

local function exists(name)
    return type(name) == "string" and rawget(DB.account.profiles, name) ~= nil
end
DB.ProfileExists = exists

-- A profile by name, or nil. Never creates one.
function DB.GetProfile(name)
    local p = type(name) == "string" and rawget(DB.account.profiles, name)
    if type(p) ~= "table" then return nil end
    return attach(p, DB.ACCOUNT.profiles["?"])
end

-- Create an empty profile (all defaults). Returns it, or the existing one.
function DB.CreateProfile(name)
    local p = DB.GetProfile(name)
    if p then return p end
    p = attach({}, DB.ACCOUNT.profiles["?"])
    rawset(DB.account.profiles, name, p)
    return p
end

-- The positions saved for an Edit Mode layout, created when first used
-- (layout names come from the game, never from typing).
function DB.GetLayout(name)
    local l = type(name) == "string" and rawget(DB.account.layouts, name)
    if type(l) ~= "table" then
        l = {}
        rawset(DB.account.layouts, name, l)
    end
    return attach(l, DB.ACCOUNT.layouts["?"])
end

-- The player's spec index, or nil while it is not known (at login, or a
-- character below the level that picks one).
function DB.SpecIndex()
    local get = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or GetSpecialization
    local spec = get and get()
    if issecretvalue(spec) or type(spec) ~= "number" or spec < 1 then return nil end -- secret-ok: checked first
    return spec
end

-- The player's role from their spec, or their assigned group role when the
-- player opted in. Secret-safe: unknown roles read as nil.
function DB.PlayerRole()
    local assign = DB.account.assign
    if assign.useGroupRole and IsInGroup() then
        local role = UnitGroupRolesAssigned("player")
        if not issecretvalue(role) and role ~= "NONE" then return role end -- secret-ok: checked first
    end
    local spec = DB.SpecIndex()
    if spec then
        local info = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo or GetSpecializationInfo
        local role = select(5, info(spec))
        if not issecretvalue(role) and type(role) == "string" then return role end -- secret-ok: checked first
    end
end

function DB.SpecKey()
    local spec = DB.SpecIndex()
    if not spec then return nil end
    local _, class = UnitClass("player")
    if issecretvalue(class) then return nil end
    return class .. ":" .. spec -- secret-ok: checked above
end

-- Which profile applies now. First match wins: character override, spec,
-- role, account default (docs/fettle/DESIGN.md, "Which profile is active").
function DB.ActiveProfileName()
    local account, char = DB.account, DB.char
    if exists(char.override) then return char.override, "character" end
    local specKey = DB.SpecKey()
    local bySpec = specKey and rawget(account.assign.spec, specKey)
    if exists(bySpec) then return bySpec, "spec" end
    local playerRole = DB.PlayerRole()
    local byRole = playerRole and rawget(account.assign.role, playerRole)
    if exists(byRole) then return byRole, "role" end
    if exists(account.assign.account) then return account.assign.account, "account" end
    return "Default", "account"
end

-- The profile modules read now: the one resolved at the last switch
-- (Profiles.lua), which in combat may differ from what ActiveProfileName
-- would pick until combat ends.
function DB.ActiveProfile()
    return DB.GetProfile(DB.activeName) or DB.GetProfile((DB.ActiveProfileName())) or DB.CreateProfile("Default")
end

-- A module's settings table for its scope, with its defaults attached.
-- Fetch it each time you need it rather than keeping it: the active
-- profile can change.
function DB.ModuleDB(moduleKey, scope)
    local parent, defaults
    if scope == "global" then
        parent, defaults = DB.account.global, DB.ACCOUNT.global[moduleKey]
    elseif scope == "character" then
        parent, defaults = DB.char.char, DB.CHARACTER.char[moduleKey]
    else
        parent, defaults = DB.ActiveProfile(), DB.ACCOUNT.profiles["?"][moduleKey]
    end
    local t = rawget(parent, moduleKey)
    if type(t) ~= "table" then
        t = {}
        rawset(parent, moduleKey, t)
    end
    return attach(t, defaults or NONE)
end

-- A module's per-character data (history, caches): not settings, never
-- part of a profile.
function DB.ModuleData(moduleKey)
    local t = rawget(DB.char.data, moduleKey)
    if type(t) ~= "table" then
        t = {}
        rawset(DB.char.data, moduleKey, t)
    end
    return attach(t, DB.CHARACTER.data[moduleKey] or NONE)
end

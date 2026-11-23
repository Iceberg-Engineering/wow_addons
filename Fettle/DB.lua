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

DB.SCHEMA = 1

DB.ACCOUNT = {
    version = DB.SCHEMA,
    modules = {},        -- [moduleKey] = true/false (account-wide on/off)
    global = {},         -- [moduleKey] = settings, for global-scope modules
    profiles = { ["*"] = {} }, -- [profileName][moduleKey] = settings
    layouts = { ["*"] = {} },  -- [Edit Mode layout name][frameKey] = position
    assign = {
        account = "Default",
        role = {},       -- [ROLE] = profile name (opt-in per role)
        spec = {},       -- ["CLASS:specIndex"] = profile name
        useGroupRole = false,
    },
}

DB.CHARACTER = {
    modules = {},        -- [moduleKey] = true/false, overrides the account setting
    override = false,    -- profile name, or false
    char = {},           -- [moduleKey] = settings, for character-scope modules
    migrated = {},       -- [standalone name] = true
}

local function defaultFor(defaults, k)
    if not defaults then return nil end
    local d = defaults[k]
    if d == nil then d = defaults["*"] end
    return d
end

-- Give tbl (and its existing sub-tables) default values from `defaults`.
-- Reading a missing key whose default is a table creates that sub-table, so
-- writes into it are saved.
local function attach(tbl, defaults)
    if type(defaults) ~= "table" then return tbl end
    setmetatable(tbl, {
        __index = function(t, k)
            local d = defaultFor(defaults, k)
            if type(d) == "table" then
                local sub = attach({}, d)
                rawset(t, k, sub)
                return sub
            end
            return d
        end,
    })
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            local d = defaultFor(defaults, k)
            if type(d) == "table" then attach(v, d) end
        end
    end
    return tbl
end
DB.attach = attach

-- Remove values equal to their default and empty tables; strip metatables.
local function prune(tbl, defaults)
    setmetatable(tbl, nil)
    for k, v in pairs(tbl) do
        local d = defaultFor(defaults, k)
        if type(v) == "table" then
            prune(v, type(d) == "table" and d or nil)
            if next(v) == nil then tbl[k] = nil end
        elseif v == d then
            tbl[k] = nil
        end
    end
    return tbl
end
DB.prune = prune

-- Register a module's defaults under its scope, so reads fall back to them
-- and logout prunes against them.
function DB.RegisterDefaults(moduleKey, scope, defaults)
    defaults = defaults or {}
    if scope == "global" then
        DB.ACCOUNT.global[moduleKey] = defaults
    elseif scope == "character" then
        DB.CHARACTER.char[moduleKey] = defaults
    else
        DB.ACCOUNT.profiles["*"][moduleKey] = defaults
    end
end

function DB.Init()
    if type(FettleDB) ~= "table" then FettleDB = {} end
    if type(FettleCharDB) ~= "table" then FettleCharDB = {} end
    local stored = rawget(FettleDB, "version")
    if stored and stored > DB.SCHEMA then
        ns.Print("saved settings are from a newer version; some may be ignored.")
    end
    FettleDB.version = DB.SCHEMA
    attach(FettleDB, DB.ACCOUNT)
    attach(FettleCharDB, DB.CHARACTER)
    if rawget(FettleDB.profiles, "Default") == nil then
        rawset(FettleDB.profiles, "Default", attach({}, DB.ACCOUNT.profiles["*"]))
    end
    DB.account, DB.char = FettleDB, FettleCharDB
end

function DB.Prune()
    if DB.account then
        prune(DB.account, DB.ACCOUNT)
        DB.account.version = DB.SCHEMA
        -- Keep the Default profile entry even when empty.
        DB.account.profiles = DB.account.profiles or {}
        DB.account.profiles.Default = DB.account.profiles.Default or {}
    end
    if DB.char then prune(DB.char, DB.CHARACTER) end
end

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------

local function exists(name)
    return type(name) == "string" and rawget(DB.account.profiles, name) ~= nil
end
DB.ProfileExists = exists

-- The player's role from their spec, or their assigned group role when the
-- player opted in. Secret-safe: unknown roles read as nil.
function DB.PlayerRole()
    local assign = DB.account.assign
    if assign.useGroupRole and IsInGroup() then
        local role = UnitGroupRolesAssigned("player")
        if not issecretvalue(role) and role ~= "NONE" then return role end -- secret-ok: checked first
    end
    local spec = GetSpecialization()
    if spec then
        local role = GetSpecializationRole(spec)
        if not issecretvalue(role) then return role end
    end
end

function DB.SpecKey()
    local spec = GetSpecialization()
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

function DB.ActiveProfile()
    return DB.account.profiles[(DB.ActiveProfileName())]
end

-- A module's settings table for its scope, with its defaults attached.
function DB.ModuleDB(moduleKey, scope)
    local t
    if scope == "global" then
        t = DB.account.global[moduleKey]
    elseif scope == "character" then
        t = DB.char.char[moduleKey]
    else
        t = DB.ActiveProfile()[moduleKey]
    end
    -- Stored tables loaded before the module registered its defaults get
    -- them now.
    do
        local defaults
        if scope == "global" then
            defaults = DB.ACCOUNT.global[moduleKey]
        elseif scope == "character" then
            defaults = DB.CHARACTER.char[moduleKey]
        else
            defaults = DB.ACCOUNT.profiles["*"][moduleKey]
        end
        attach(t, defaults)
    end
    return t
end

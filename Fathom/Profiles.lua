-- Fathom core: which profile is active, and telling modules when it changes.
--
-- The active profile is resolved once and kept in DB.activeName, so a switch
-- (a command, a spec change, a role change) takes effect for everyone at the
-- same moment: out of combat, followed by PROFILE_CHANGED. Until then every
-- module keeps reading the old profile.

local _, ns = ...

local DB = ns.DB

-- Re-resolve the active profile; when it changed, switch and fire
-- PROFILE_CHANGED (after combat). Returns true when the switch happened now.
function ns.SetProfileChanged()
    return ns.combat.Run(function()
        local name = DB.ActiveProfileName()
        if name ~= DB.activeName then
            DB.activeName = name
            ns.bus.Fire("PROFILE_CHANGED", name)
        end
    end, "profile")
end

---------------------------------------------------------------------------
-- Managing profiles (roadmap 2.10). Each returns true (and a name), or
-- false and a reason the player can read. A change that may pick another
-- profile re-resolves at once (or when combat ends).
---------------------------------------------------------------------------

local Profiles = {}
ns.Profiles = Profiles

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

Profiles.MAX_NAME = 48
-- Words /fathom profile uses itself, so a profile can't be called that.
local RESERVED = { ["?"] = true, ["*"] = true, ["-"] = true, help = true, list = true, new = true,
    rename = true, delete = true, account = true, spec = true, role = true, grouprole = true }
local function validName(name)
    name = type(name) == "string" and strtrim(name) or ""
    if name == "" then return nil, "a profile needs a name" end
    if #name > Profiles.MAX_NAME then return nil, "that name is too long" end
    if RESERVED[name:lower()] then return nil, "pick another name (" .. name .. " is a command word)" end
    if name:find("|", 1, true) then return nil, "a name can't have | in it" end
    return name
end

-- An existing profile whose name differs only in capitals, if any.
local function clash(name, except)
    local lower = name:lower()
    for existing in pairs(DB.account.profiles) do
        if type(existing) == "string" and existing ~= except and existing:lower() == lower then return existing end
    end
end

-- Would Create accept this name? Returns the trimmed name, or nil and why.
function Profiles.CheckName(name)
    local n, why = validName(name)
    if not n then return nil, why end
    local taken = clash(n)
    if taken then return nil, "a profile called " .. taken .. " already exists" end
    return n
end


function Profiles.List()
    local names = {}
    for name, p in pairs(DB.account.profiles) do
        if type(name) == "string" and name ~= "?" and type(p) == "table" then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

-- A new profile: all defaults, or a copy of `from`.
function Profiles.Create(name, from)
    local why
    name, why = validName(name)
    if not name then return false, why end
    local taken = clash(name)
    if taken then return false, "a profile called " .. taken .. " already exists" end
    if from ~= nil and not DB.ProfileExists(from) then return false, "no profile called " .. tostring(from) end
    local p = DB.CreateProfile(name)
    if from then
        for k, v in pairs(rawget(DB.account.profiles, from)) do rawset(p, k, copy(v)) end
    end
    return true, name
end

-- Every place on this account (and this character) that names a profile,
-- as { table, key } pairs.
local function references()
    local assign = DB.account.assign
    local refs = { { assign, "account" }, { DB.char, "override" } }
    for k in pairs(assign.spec) do refs[#refs + 1] = { assign.spec, k } end
    for k in pairs(assign.role) do refs[#refs + 1] = { assign.role, k } end
    return refs
end

-- Rename a profile and every assignment to it. (Other characters' own
-- choices live in their own saved file, which loads only on their login;
-- there the old name no longer exists, so the next rule applies until
-- they pick again.)
function Profiles.Rename(old, new)
    local why
    new, why = validName(new)
    if not new then return false, why end
    if not DB.ProfileExists(old) then return false, "no profile called " .. tostring(old) end
    if old == "Default" then return false, "the Default profile keeps its name" end
    if new == old then return true, new end
    local taken = clash(new, old)
    if taken then return false, "a profile called " .. taken .. " already exists" end
    local profiles = DB.account.profiles
    rawset(profiles, new, rawget(profiles, old))
    rawset(profiles, old, nil)
    for _, ref in ipairs(references()) do
        if rawget(ref[1], ref[2]) == old then rawset(ref[1], ref[2], new) end
    end
    -- The same profile under its new name: no switch, just the name.
    if DB.activeName == old then DB.activeName = new end
    ns.SetProfileChanged()
    return true, new
end

-- Delete a profile; assignments to it are cleared, so the next rule
-- applies. Default can't be deleted.
function Profiles.Delete(name)
    if name == "Default" then return false, "the Default profile can't be deleted" end
    if not DB.ProfileExists(name) then return false, "no profile called " .. tostring(name) end
    -- Modules read the profile in use until combat ends: it must stay.
    if name == DB.activeName and InCombatLockdown() then
        return false, "the profile in use can't be deleted in combat"
    end
    rawset(DB.account.profiles, name, nil)
    for _, ref in ipairs(references()) do
        if rawget(ref[1], ref[2]) == name then
            local clear = nil
            if ref[2] == "account" then clear = "Default" elseif ref[2] == "override" then clear = false end
            rawset(ref[1], ref[2], clear)
        end
    end
    ns.SetProfileChanged()
    return true
end

-- Assignments. A false or nil name clears it.
local function assign(t, key, name)
    if name and not DB.ProfileExists(name) then return false, "no profile called " .. tostring(name) end
    rawset(t, key, name or nil)
    ns.SetProfileChanged()
    return true
end

function Profiles.SetAccount(name)
    return assign(DB.account.assign, "account", name or "Default")
end

function Profiles.SetCharacter(name)
    if name and not DB.ProfileExists(name) then return false, "no profile called " .. tostring(name) end
    DB.char.override = name or false
    ns.SetProfileChanged()
    return true
end

-- specKey: "CLASS:index"; nil uses the current spec.
function Profiles.SetSpec(name, specKey)
    specKey = specKey or DB.SpecKey()
    if not specKey then return false, "your spec isn't known yet" end
    return assign(DB.account.assign.spec, specKey, name)
end

Profiles.ROLES = { "TANK", "HEALER", "DAMAGER" }
local ROLE = { TANK = true, HEALER = true, DAMAGER = true }
function Profiles.SetRole(role, name)
    if not ROLE[role] then return false, "the roles are tank, healer and damager" end
    return assign(DB.account.assign.role, role, name)
end

function Profiles.SetUseGroupRole(on)
    DB.account.assign.useGroupRole = on and true or false
    ns.SetProfileChanged()
    return true
end

-- Words for where the active profile came from.
Profiles.WHY = {
    character = "chosen for this character", spec = "chosen for your spec",
    role = "chosen for your role", account = "the account default",
}

local previous = ns.OnDBReady
function ns.OnDBReady()
    DB.activeName = DB.ActiveProfileName()
    if previous then previous() end
end

ns.On("PLAYER_LOGIN", ns.SetProfileChanged)
-- The spec can still be unknown at login, and a plain login fires no spec
-- event afterwards: look again once the world is entered.
local entered = false
ns.On("PLAYER_ENTERING_WORLD", function()
    if entered then return end
    entered = true
    ns.SetProfileChanged()
end)
ns.On("ACTIVE_TALENT_GROUP_CHANGED", ns.SetProfileChanged)
ns.On("PLAYER_SPECIALIZATION_CHANGED", function(_, unit)
    if unit == nil or unit == "player" then ns.SetProfileChanged() end
end)
local function roleChanged()
    if DB.account and DB.account.assign.useGroupRole then ns.SetProfileChanged() end
end
ns.On("PLAYER_ROLES_ASSIGNED", roleChanged)
ns.On("GROUP_ROSTER_UPDATE", roleChanged)

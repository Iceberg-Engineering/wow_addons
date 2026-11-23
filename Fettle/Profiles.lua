-- Fettle core: which profile is active, and telling modules when it changes.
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

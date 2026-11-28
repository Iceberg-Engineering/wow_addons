-- Fathom core: game options (CVars) a module turns off for the player, to
-- hide a game frame without touching the frame (the personal resource bar,
-- 5.8: nameplateShowSelf). The value the player had is kept and always goes
-- back, and the core owns giving it back, since the module that turned it
-- off may not load next time (switched off in Fathom or in the game's AddOns
-- list, failed, out of date).
--
-- Kept where the game keeps the CVar: with the character's data when
-- C_CVar.GetCVarInfo says isStoredServerCharacter, otherwise account-wide,
-- so a CVar one character turned off for the whole account is given back by
-- whichever character logs in without that module.
--
--   KeepCVar.Hide(module, cvar, off)  set cvar to off, keeping the value it
--                                     had (only when it differs, and only the
--                                     first value: the player's own) and the
--                                     value Fathom set
--   KeepCVar.Set                      the same, for a value that isn't "off"
--                                     (the fishing helper's, 5.13); set again
--                                     after the player changed it, it keeps
--                                     the player's new value
--   KeepCVar.Restore(cvar)            set the kept value back, only while the
--                                     CVar still holds Fathom's value (a
--                                     change the player made since wins), and
--                                     forget it
--   KeepCVar.Kept(cvar)               the kept value, or nil
--   KeepCVar.PerCharacter(cvar)       the game keeps it per character
-- Callers run Hide and Restore out of combat (host:RunOutOfCombat). At
-- PLAYER_LOGIN a kept value whose module isn't loaded goes back (out of
-- combat, ns.combat.Run); at logout too when its module was switched off
-- this session and not in combat (a fast path: login catches the rest).

local _, ns = ...

local Keep = {}
ns.KeepCVar = Keep

local function api()
    local C = _G.C_CVar
    return (C and C.GetCVar) or _G.GetCVar, (C and C.SetCVar) or _G.SetCVar
end

function Keep.PerCharacter(cvar)
    local C = _G.C_CVar
    if not (C and C.GetCVarInfo) then return false end
    local ok, _, _, _, character = pcall(C.GetCVarInfo, cvar)
    return ok and character == true
end

-- The store for cvar (made on write), and the other one.
local function stores(cvar)
    local char = ns.DB.char and rawget(ns.DB.char, "keptCVars")
    local account = ns.DB.account and rawget(ns.DB.account, "keptCVars")
    if Keep.PerCharacter(cvar) then return char, account, ns.DB.char end
    return account, char, ns.DB.account
end

-- The kept entry ({ value, module }) wherever it is: the CVar's own store
-- first, then the other (a store moved, or the game changed its scope).
local function find(cvar)
    local own, other = stores(cvar)
    local e = own and own[cvar]
    if type(e) == "table" then return e, own end
    e = other and other[cvar]
    if type(e) == "table" then return e, other end
    return nil
end

function Keep.Kept(cvar)
    local e = find(cvar)
    return e and e.value
end

-- Two spellings of one value ("1" and "1.0" for a volume).
local function same(a, b)
    if a == b then return true end
    local x, y = tonumber(a), tonumber(b)
    return x ~= nil and x == y
end

function Keep.Hide(module, cvar, off)
    local get, set = api()
    if not (get and set) then return false end
    local now = get(cvar)
    if now == nil then return false end -- no such option on this client
    now = tostring(now)
    if now == off then return true end
    local added
    if not find(cvar) then
        local _, _, owner = stores(cvar)
        if not owner then return false end
        local t = rawget(owner, "keptCVars")
        if type(t) ~= "table" then
            t = {}
            rawset(owner, "keptCVars", t)
        end
        t[cvar] = { value = now, module = module, set = off }
        added = t
    else
        -- Kept already: when the CVar no longer holds what Fathom set, the
        -- player (or another addon) changed it since, and that value is
        -- the one to give back.
        local e = find(cvar)
        if e.set ~= nil and not same(now, tostring(e.set)) then e.value = now end
        e.set = off
    end
    if set(cvar, off) == false then
        if added then added[cvar] = nil end -- the game refused: nothing to give back
        return false
    end
    return true
end

Keep.Set = Keep.Hide

function Keep.Restore(cvar)
    local e, store = find(cvar)
    if not e then return false end
    store[cvar] = nil
    local get, set = api()
    -- Kept before Fathom noted its own value (e.set nil): given back as
    -- before. Otherwise only while the CVar still holds Fathom's value.
    if e.set ~= nil and get then
        local now = get(cvar)
        if now ~= nil and not same(tostring(now), tostring(e.set)) then return true end
    end
    if set and e.value ~= nil then set(cvar, e.value) end
    return true
end

-- Every kept CVar whose module passes test(moduleKey): given back.
local function restoreWhere(test, now)
    for _, owner in ipairs({ ns.DB.char, ns.DB.account }) do
        local t = owner and rawget(owner, "keptCVars")
        if type(t) == "table" then
            for cvar, e in pairs(t) do
                if type(e) ~= "table" then
                    t[cvar] = nil
                elseif test(e.module) then
                    if now then
                        Keep.Restore(cvar)
                    else
                        ns.combat.Run(function() Keep.Restore(cvar) end, "keepcvar:" .. cvar)
                    end
                end
            end
        end
    end
end

ns.On("PLAYER_LOGIN", function()
    restoreWhere(function(module) return not ns.Modules.IsLoaded(module) end)
end)

ns.DB.OnShutdown(function()
    if InCombatLockdown() then return end -- the next login gives it back
    restoreWhere(function(module) return not ns.Modules.IsEnabled(module) end, true)
end)
